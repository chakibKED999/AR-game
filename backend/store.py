"""Private Firebase Admin access to Tarnished profiles, rounds, badges, stats & leaderboard."""

import os
from uuid import uuid4

import firebase_admin
from firebase_admin import auth, credentials
from google.auth.credentials import AnonymousCredentials
from google.cloud import firestore

from .game import GameError, apply_finish, apply_shot, new_round


class LocalCredential(credentials.Base):
    def get_credential(self):
        return AnonymousCredentials()


def connect():
    local = os.getenv("LUMA_LOCAL") == "1"
    if local:
        project = "demo-luma-sem"
        os.environ["FIREBASE_AUTH_EMULATOR_HOST"] = "127.0.0.1:19099"
        os.environ["FIRESTORE_EMULATOR_HOST"] = "127.0.0.1:18080"
        app = firebase_admin.initialize_app(LocalCredential(), {"projectId": project})
        return app, firestore.Client(project=project, credentials=AnonymousCredentials())
    if os.getenv("FIREBASE_AUTH_EMULATOR_HOST") or os.getenv("FIRESTORE_EMULATOR_HOST"):
        raise RuntimeError("In cloud mode, remove emulator environment variables.")
    app = firebase_admin.initialize_app()
    if not app.project_id or app.project_id.startswith("demo-"):
        raise RuntimeError("Configure Firebase Admin or set LUMA_LOCAL=1.")
    return app, firestore.Client(project=app.project_id, credentials=app.credential.get_credential())


def verify(app, token: str) -> str:
    try:
        claims = auth.verify_id_token(token, app=app)
    except (ValueError, auth.InvalidIdTokenError) as exc:
        raise GameError("Session invalid or expired. Please sign in again.", 401) from exc
    if not claims.get("email") or "/" in claims["uid"]:
        raise GameError("Email account required.", 403)
    return claims["uid"]


def profile(ref, transaction=None) -> dict:
    values = ref.get(transaction=transaction).to_dict()
    if not values:
        raise GameError("Complete your Tarnished profile to play.", 409)
    return values


class Games:
    def __init__(self, db):
        self.db = db

    def user(self, uid):
        return self.db.collection("users").document(uid)

    def current(self, uid):
        return profile(self.user(uid)).get("active")

    def start(
        self,
        uid,
        targets,
        *,
        mode: str = "solo",
        weapon: str = "bow",
        timed: bool = False,
        coop_code: str = "",
        party_size: int = 1,
    ):
        ref = self.user(uid)
        state = new_round(
            uuid4().hex,
            targets,
            mode=mode,
            weapon=weapon,
            timed=timed,
            coop_code=coop_code,
            party_size=party_size,
        )

        @firestore.transactional
        def create(tx):
            active = profile(ref, tx).get("active")
            if active:
                return active
            tx.update(ref, {"active": state})
            return state

        return create(self.db.transaction())

    def _complete(self, tx, ref, data, state):
        changes: dict = {"active": firestore.DELETE_FIELD}
        badges = state.get("badgesEarned") or []
        if badges:
            changes["unlocked"] = firestore.ArrayUnion(badges)
        has_activity = (
            state.get("attempts", 0) > 0
            or state.get("status") == "won"
            or state.get("impsSlain", 0) > 0
            or state.get("parries", 0) > 0
        )
        if has_activity:
            if state.get("status") == "won":
                changes["stats.bossesSlain"] = firestore.Increment(1)
            if state.get("impsSlain", 0) > 0:
                changes["stats.impsSlain"] = firestore.Increment(state["impsSlain"])
            if state.get("attempts", 0) > 0:
                changes["stats.scansVerified"] = firestore.Increment(state["attempts"])
            if state.get("parries", 0) > 0:
                changes["stats.parries"] = firestore.Increment(state["parries"])
        tx.update(ref, changes)

        if not has_activity:
            return
        ref_score = self.db.collection("leaderboard").document(ref.id)
        nickname = f"{data['firstName'].strip()} {data['lastName'].strip()[0]}."
        tx.set(
            ref_score,
            {
                "nickname": nickname,
                "points": firestore.Increment(state["points"]),
                "played": firestore.Increment(1),
                "won": firestore.Increment(int(state["status"] == "won")),
            },
            merge=True,
        )
        tx.set(
            ref.collection("history").document(state["id"]),
            {**state, "endedAt": firestore.SERVER_TIMESTAMP},
        )

    def finish(
        self,
        uid,
        round_id,
        *,
        victory: bool = False,
        boss_hp: int | None = None,
        imps_slain: int = 0,
        parries: int = 0,
        duration_sec: int = 0,
        coop_players: int = 1,
    ):
        ref = self.user(uid)

        @firestore.transactional
        def end(tx):
            data = profile(ref, tx)
            active = data.get("active")
            if not active or active["id"] != round_id:
                previous = ref.collection("history").document(round_id).get(transaction=tx)
                if previous.exists:
                    return previous.to_dict()
                raise GameError("Hunt not found.", 404)
            state = apply_finish(
                active,
                victory=victory,
                boss_hp=boss_hp,
                imps_slain=imps_slain,
                parries=parries,
                duration_sec=duration_sec,
                coop_players=coop_players,
            )
            self._complete(tx, ref, data, state)
            return state

        return end(self.db.transaction())

    def shot(self, uid, round_id, digest, detect):
        ref = self.user(uid)
        receipt = ref.collection("receipts").document(f"{round_id}_{digest}")

        def check(tx=None):
            data = profile(ref, tx)
            active = data.get("active")
            cached = receipt.get(transaction=tx).to_dict()
            if not active or active["id"] != round_id:
                if cached and cached["round"]["status"] != "playing":
                    return data, cached
                raise GameError("This hunt is no longer active.")
            if cached and cached["round"]["attempts"] < active["attempts"]:
                cached.update(round=active, hits=[], awarded=0, extra=0)
            return data, cached

        _, previous = check()
        if previous:
            return previous
        # Inference runs outside Firestore transaction to avoid long locks or retries.
        analysis = detect()

        @firestore.transactional
        def record(tx):
            data, cached = check(tx)
            if cached:
                return cached
            result = apply_shot(data["active"], analysis)
            state = result["round"]
            if state["status"] == "playing":
                tx.update(ref, {"active": state})
            else:
                state = apply_finish(state, victory=(state["status"] == "won"))
                result["round"] = state
                self._complete(tx, ref, data, state)
            tx.create(receipt, result)
            return result

        return record(self.db.transaction())
