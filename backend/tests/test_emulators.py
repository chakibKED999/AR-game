"""Test d’intégration exclusivement sur les émulateurs de la machine locale."""

import base64
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import os
from pathlib import Path
from uuid import uuid4

import httpx
from fastapi.testclient import TestClient
from PIL import Image

from backend.main import app
import pytest

pytestmark = pytest.mark.skipif(os.getenv("LUMA_LOCAL") != "1", reason="Émulateurs requis")
AUTH = "http://127.0.0.1:19099/identitytoolkit.googleapis.com/v1/accounts:"
DB = "http://127.0.0.1:18080/v1/projects/demo-luma-sem/databases/(default)/documents/"


def account(client, name):
    credentials = {"email": f"{uuid4().hex}@example.com", "password": uuid4().hex,
                   "returnSecureToken": True}
    signup = client.post(AUTH + "signUp?key=local", json=credentials)
    signup.raise_for_status()
    login = client.post(AUTH + "signInWithPassword?key=local", json=credentials)
    login.raise_for_status()
    data = login.json()
    auth = {"Authorization": "Bearer " + data["idToken"]}
    uid = data["localId"]
    document = {"fields": {
        key: {"stringValue": value}
        for key, value in {"firstName": name, "lastName": "Test", "email": data["email"]}.items()
    }}
    client.patch(DB + "users/" + uid, headers=auth, json=document).raise_for_status()
    return uid, auth


def test_full_round():
    with TestClient(app) as api, httpx.Client(timeout=25) as db:
        assert api.get("/v1/games").status_code == 401
        assert api.get("/v1/games", headers={"Authorization": "Bearer fake"}).status_code == 401
        uid, auth = account(db, "Nour")
        _, other = account(db, "Sami")
        user = DB + "users/" + uid
        board = DB + "leaderboard/" + uid
        assert db.get(user, headers=other).status_code == 403
        assert db.patch(board, headers=auth, json={"fields": {}}).status_code == 403
        assert db.patch(user, headers=auth, json={"fields": {}}).status_code == 403
        assert api.get("/v1/games", headers=auth).json()["active"] is None
        request = {"gameId": "constellation", "targets": ["cup", "bottle", "bowl"]}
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
        assert a == b and a["awarded"] == 400 and a["round"]["status"] == "won"
        assert api.post(url + "/finish", headers=auth).json()["points"] == 400
        assert api.get("/v1/games", headers=auth).json()["active"] is None
        score = db.get(board, headers=other).raise_for_status().json()["fields"]
        collection = db.get(user, headers=auth).json()["fields"]["unlocked"]["arrayValue"]["values"]
        assert collection == [{"stringValue": "Le Sommet"}]
        assert "email" not in score and score["points"]["integerValue"] == "400"
        assert score["played"]["integerValue"] == "1"
        history = user + "/history/" + state["id"]
        assert db.get(history, headers=other).status_code == 403
        record = db.get(history, headers=auth).json()["fields"]
        assert record["attempts"]["integerValue"] == "2" and "endedAt" in record
        assert "image" not in record
        new = api.post("/v1/rounds", json=request, headers=auth).json()
        end = "/v1/rounds/" + new["id"] + "/finish"
        assert api.post(end, headers=auth).json()["attempts"] == 0
        assert api.get("/v1/games", headers=auth).json()["active"] is None
        # Une partie terminée à la main doit conserver uniquement les points acquis.
        start = {"gameId": "constellation", "targets": ["cup", "laptop", "chair"]}
        second = api.post("/v1/rounds", headers=auth, json=start).json()
        path = "/v1/rounds/" + second["id"]
        first = api.post(path + "/shots", headers=auth, json={"image": image}).json()
        assert first["awarded"] == 100 and first["hits"] == ["cup"]
        api.post(path + "/shots", headers=auth, json=miss).raise_for_status()
        old = api.post(path + "/shots", headers=auth, json={"image": image}).json()
        assert old["awarded"] == 0 and old["round"]["attempts"] == 2
        assert api.post(path + "/finish", headers=auth).json()["points"] == 100
        assert api.post(path + "/finish", headers=auth).json()["points"] == 100
        total = db.get(board, headers=auth).json()["fields"]
        assert total["points"]["integerValue"] == "500" and total["played"]["integerValue"] == "2"
