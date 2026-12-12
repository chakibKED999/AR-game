"""Accès privé aux profils, aux parties et au classement via Firebase Admin."""

import os
from uuid import uuid4

import firebase_admin
from firebase_admin import auth, credentials
from google.auth.credentials import AnonymousCredentials
from google.cloud import firestore

from .game import GameError, apply_shot, new_round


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
        raise RuntimeError("En mode cloud, retirer les variables des émulateurs.")
    app = firebase_admin.initialize_app()
    if not app.project_id or app.project_id.startswith("demo-"):
        raise RuntimeError("Configurer Firebase Admin ou utiliser LUMA_LOCAL=1.")
    return app, firestore.Client(project=app.project_id, credentials=app.credential.get_credential())


def verify(app, token: str) -> str:
    try:
        claims = auth.verify_id_token(token, app=app)
    except (ValueError, auth.InvalidIdTokenError) as exc:
        raise GameError("Session invalide ou expirée. Reconnecte-toi.", 401) from exc
    if not claims.get("email") or "/" in claims["uid"]:
        raise GameError("Compte e-mail requis.", 403)
    return claims["uid"]


def profile(ref, transaction=None) -> dict:
    values = ref.get(transaction=transaction).to_dict()
    if not values:
        raise GameError("Complète ton profil pour jouer.", 409)
    return values


class Games:
    def __init__(self, db):
        self.db = db

    def user(self, uid):
        return self.db.collection("users").document(uid)

    def current(self, uid):
        return profile(self.user(uid)).get("active")

    def start(self, uid, targets):
        ref = self.user(uid)
        state = new_round(uuid4().hex, targets)

        @firestore.transactional
        def create(tx):
            active = profile(ref, tx).get("active")
            if active:
                return active
            tx.update(ref, {"active": state})
            return state

        return create(self.db.transaction())

    def _complete(self, tx, ref, data, state):
        # Ces écritures réussissent ou échouent ensemble, même en cas de requêtes concurrentes.
        changes = {"active": firestore.DELETE_FIELD}
        if state["status"] == "won":
            changes["unlocked"] = firestore.ArrayUnion([state["constellation"]])
        tx.update(ref, changes)
        if not state["attempts"]:
            return
        ref_score = self.db.collection("leaderboard").document(ref.id)
        nickname = f"{data['firstName'].strip()} {data['lastName'].strip()[0]}."
        tx.set(ref_score, {
            "nickname": nickname,
            "points": firestore.Increment(state["points"]),
            "played": firestore.Increment(1),
            "won": firestore.Increment(int(state["status"] == "won")),
        }, merge=True)
        tx.set(ref.collection("history").document(state["id"]), {
            **state, "endedAt": firestore.SERVER_TIMESTAMP,
        })

    def finish(self, uid, round_id):
        ref = self.user(uid)

        @firestore.transactional
        def end(tx):
            data = profile(ref, tx)
            active = data.get("active")
            if not active or active["id"] != round_id:
                previous = ref.collection("history").document(round_id).get(transaction=tx)
                if previous.exists:
                    return previous.to_dict()
                raise GameError("Partie introuvable.", 404)
            state = {**active, "status": "finished"}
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
                raise GameError("Cette partie n’est plus active.")
            if cached and cached["round"]["attempts"] < active["attempts"]:
                # Un ancien cliché ne doit jamais faire régresser l’interface.
                cached.update(round=active, hits=[], awarded=0, extra=0)
            return data, cached

        _, previous = check()
        if previous:
            return previous
        # L'inférence reste en dehors de la transaction (latence et relances).
        objects = detect()

        @firestore.transactional
        def record(tx):
            data, cached = check(tx)
            if cached:
                return cached
            result = apply_shot(data["active"], objects)
            state = result["round"]
            if state["status"] == "playing":
                tx.update(ref, {"active": state})
            else:
                self._complete(tx, ref, data, state)
            tx.create(receipt, result)
            return result

        return record(self.db.transaction())
