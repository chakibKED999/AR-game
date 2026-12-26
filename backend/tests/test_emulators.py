"""Integration tests against local Firebase Emulators + WebSocket Co-op."""

import base64
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import os
from pathlib import Path
from uuid import uuid4

import httpx
from fastapi.testclient import TestClient
from PIL import Image
import pytest

from backend.main import app

pytestmark = pytest.mark.skipif(os.getenv("LUMA_LOCAL") != "1", reason="Emulators required")
AUTH = "http://127.0.0.1:19099/identitytoolkit.googleapis.com/v1/accounts:"
DB = "http://127.0.0.1:18080/v1/projects/demo-luma-sem/databases/(default)/documents/"


def account(client, name):
    credentials = {
        "email": f"{uuid4().hex}@example.com",
        "password": uuid4().hex,
        "returnSecureToken": True,
    }
    signup = client.post(AUTH + "signUp?key=local", json=credentials)
    signup.raise_for_status()
    login = client.post(AUTH + "signInWithPassword?key=local", json=credentials)
    login.raise_for_status()
    data = login.json()
    token = data["idToken"]
    auth = {"Authorization": "Bearer " + token}
    uid = data["localId"]
    document = {
        "fields": {
            key: {"stringValue": value}
            for key, value in {"firstName": name, "lastName": "Tarnished", "email": data["email"]}.items()
        }
    }
    client.patch(DB + "users/" + uid, headers=auth, json=document).raise_for_status()
    return uid, token, auth


def test_full_round_and_coop_ws():
    with TestClient(app) as api, httpx.Client(timeout=25) as db:
        assert api.get("/v1/games").status_code == 401
        assert api.get("/v1/games", headers={"Authorization": "Bearer fake"}).status_code == 401
        uid, token, auth = account(db, "Nour")
        uid2, token2, other = account(db, "Sami")
        user = DB + "users/" + uid
        board = DB + "leaderboard/" + uid
        assert db.get(user, headers=other).status_code == 403
        assert db.patch(board, headers=auth, json={"fields": {}}).status_code == 403
        assert db.patch(user, headers=auth, json={"fields": {}}).status_code == 403
        assert api.get("/v1/games", headers=auth).json()["active"] is None

        request = {"gameId": "eclipse_boss", "targets": ["cup", "bottle", "bowl"]}
        assert api.post("/v1/rounds", json={**request, "points": 500}, headers=auth).status_code == 422
        state = api.post("/v1/rounds", json=request, headers=auth).json()
        assert api.post("/v1/rounds", json=request, headers=auth).json() == state
        url = "/v1/rounds/" + state["id"]
        assert api.get("/v1/games", headers=auth).json()["active"] == state
        assert api.post(url + "/finish", headers=other).status_code == 404
        assert api.post(url + "/shots", json={"image": "?"}, headers=auth).status_code == 422

        blank = BytesIO()
        Image.new("RGB", (320, 240), "white").save(blank, "JPEG")
        miss = {"image": base64.b64encode(blank.getvalue()).decode()}
        for _ in range(2):
            lost = api.post(url + "/shots", json=miss, headers=auth).json()
            assert lost["round"]["attempts"] == 1 and not lost["hits"]

        image = base64.b64encode(Path(__file__).with_name("pause.png").read_bytes()).decode()

        def send(_):
            return api.post(url + "/shots", json={"image": image}, headers=auth).raise_for_status().json()

        with ThreadPoolExecutor(max_workers=2) as pool:
            a, b = list(pool.map(send, range(2)))
        assert a == b and a["awarded"] == 400 and a["round"]["phase"] == 3

        done = api.post(
            url + "/finish",
            json={"victory": True, "impsSlain": 3, "parries": 2, "durationSec": 80, "coopPlayers": 1},
            headers=auth,
        ).json()
        assert done["status"] == "won"
        assert done["points"] > 400
        assert api.get("/v1/games", headers=auth).json()["active"] is None

        score = db.get(board, headers=other).raise_for_status().json()["fields"]
        assert "email" not in score and int(score["points"]["integerValue"]) == done["points"]
        assert score["played"]["integerValue"] == "1"

        history = user + "/history/" + state["id"]
        assert db.get(history, headers=other).status_code == 403
        record = db.get(history, headers=auth).json()["fields"]
        assert record["attempts"]["integerValue"] == "2" and "endedAt" in record
        assert "image" not in record

        # Co-op Lobby + WebSocket synchronization test
        lobby = api.post(
            "/v1/lobbies",
            json={"targets": ["cup", "bottle", "bowl"], "weapon": "bow", "timed": True},
            headers=auth,
        ).json()
        code = lobby["code"]
        joined = api.post(f"/v1/lobbies/{code}/join", json={"weapon": "fire"}, headers=other).json()
        assert joined["playerCount"] == 2
        with api.websocket_connect(f"/v1/coop/ws/{code}?token={token}") as ws1, \
             api.websocket_connect(f"/v1/coop/ws/{code}?token={token2}") as ws2:
            ws1.receive_json()  # ws1 initial state
            ws1.receive_json()  # ws2 join broadcast
            ws2.receive_json()  # ws2 initial state
            ws1.send_json({"type": "start_battle"})
            msg1 = ws1.receive_json()
            msg2 = ws2.receive_json()
            assert msg1["lobby"]["status"] == "fighting"
            assert msg2["lobby"]["status"] == "fighting"
            ws2.send_json({"type": "attack", "weapon": "fire", "weakpoint": True})
            ev = ws1.receive_json()
            while ev.get("type") != "ally_action":
                ev = ws1.receive_json()
            assert ev["lobby"]["bossHp"] < joined["bossMaxHp"]
