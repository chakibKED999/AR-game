"""HTTP JSON & WebSocket API for Elden Ring Mobile. Identity relies strictly on Firebase tokens."""

import hashlib
from contextlib import asynccontextmanager
from typing import Annotated

import firebase_admin
from fastapi import Depends, FastAPI, Header, Path, Query, Request, WebSocket, WebSocketDisconnect
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from google.api_core.exceptions import GoogleAPICallError
from pydantic import BaseModel, ConfigDict, Field

from .coop import LobbyManager, local_ipv4_addresses
from .game import GAME_ID, GameError, catalog
from .store import Games, connect, profile, verify
from .vision import MAX_BYTES, Detector, decode_photo


@asynccontextmanager
async def lifespan(app):
    app.state.detector = Detector()
    firebase, db = connect()
    app.state.firebase = firebase
    app.state.games = Games(db)
    app.state.lobbies = LobbyManager()
    try:
        yield
    finally:
        for room in app.state.lobbies.rooms.values():
            if room.ai_task:
                room.ai_task.cancel()
        db.close()
        firebase_admin.delete_app(firebase)


app = FastAPI(title="Elden Ring Mobile", version="2.0", lifespan=lifespan)


def error(message, status):
    return JSONResponse({"detail": message}, status_code=status)


@app.middleware("http")
async def limit_body(request: Request, call_next):
    if request.method == "POST":
        length = request.headers.get("content-length", "")
        if not length.isdecimal():
            return error("Content-Length required.", 411)
        if int(length) > 6 * 1024 * 1024:
            return error("Photo payload too large.", 413)
    return await call_next(request)


@app.exception_handler(GameError)
async def game_error(request, exc):
    return error(str(exc), exc.status)


@app.exception_handler(RequestValidationError)
async def bad_input(request, exc):
    # Never echo back image payloads in validation error responses.
    return error("Check hunt inputs or photo dimensions.", 422)


@app.exception_handler(GoogleAPICallError)
async def db_error(request, exc):
    return error("Firebase is temporarily unavailable. Try again.", 503)


def player(request: Request, authorization: Annotated[str, Header()] = "") -> str:
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise GameError("Sign in required.", 401)
    return verify(request.app.state.firebase, token)


Uid = Annotated[str, Depends(player)]
RoundId = Annotated[str, Path(pattern="^[0-9a-f]{32}$")]
LobbyCode = Annotated[str, Path(pattern="^[A-Za-z0-9]{4,10}$")]


class Start(BaseModel):
    model_config = ConfigDict(extra="forbid")
    gameId: str
    targets: list[str] = Field(min_length=3, max_length=3)
    mode: str = "solo"
    weapon: str = "bow"
    timed: bool = False
    coopCode: str = ""
    partySize: int = Field(default=1, ge=1, le=4)


class Photo(BaseModel):
    model_config = ConfigDict(extra="forbid")
    image: str = Field(min_length=1, max_length=((MAX_BYTES + 2) // 3) * 4)


class FinishBody(BaseModel):
    model_config = ConfigDict(extra="forbid")
    victory: bool = False
    bossHp: int | None = Field(default=None, ge=0, le=5000)
    impsSlain: int = Field(default=0, ge=0, le=50)
    parries: int = Field(default=0, ge=0, le=30)
    durationSec: int = Field(default=0, ge=0, le=3600)
    coopPlayers: int = Field(default=1, ge=1, le=4)


class LobbyCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    targets: list[str] = Field(min_length=3, max_length=3)
    weapon: str = "bow"
    timed: bool = False


class LobbyJoin(BaseModel):
    model_config = ConfigDict(extra="forbid")
    weapon: str = "bow"


def _nickname(games: Games, uid: str) -> str:
    data = profile(games.user(uid))
    return f"{data['firstName'].strip()} {data['lastName'].strip()[0]}."


@app.get("/health")
def health():
    return {"status": "ok", "model": "YOLOX-S", "game": GAME_ID}


@app.get("/v1/server-info")
def server_info():
    return {"hosts": local_ipv4_addresses(), "port": 18000, "game": GAME_ID}


@app.get("/v1/games")
def games(request: Request, uid: Uid):
    return {"games": [catalog()], "active": request.app.state.games.current(uid)}


@app.post("/v1/rounds")
def start(body: Start, request: Request, uid: Uid):
    if body.gameId != GAME_ID:
        raise GameError("Unknown game.", 404)
    return request.app.state.games.start(
        uid,
        body.targets,
        mode=body.mode,
        weapon=body.weapon,
        timed=body.timed,
        coop_code=body.coopCode,
        party_size=body.partySize,
    )


@app.post("/v1/rounds/{round_id}/shots")
def submit(round_id: RoundId, body: Photo, request: Request, uid: Uid):
    data = decode_photo(body.image)
    return request.app.state.games.shot(
        uid,
        round_id,
        hashlib.sha256(data).hexdigest(),
        lambda: request.app.state.detector.predict(data),
    )


@app.post("/v1/rounds/{round_id}/finish")
def finish(round_id: RoundId, request: Request, uid: Uid, body: FinishBody | None = None):
    payload = body or FinishBody()
    return request.app.state.games.finish(
        uid,
        round_id,
        victory=payload.victory,
        boss_hp=payload.bossHp,
        imps_slain=payload.impsSlain,
        parries=payload.parries,
        duration_sec=payload.durationSec,
        coop_players=payload.coopPlayers,
    )


@app.get("/v1/lobbies")
def list_lobbies(request: Request, uid: Uid):
    return {"lobbies": request.app.state.lobbies.list_open(), "hosts": local_ipv4_addresses()}


@app.post("/v1/lobbies")
def create_lobby(body: LobbyCreate, request: Request, uid: Uid):
    nick = _nickname(request.app.state.games, uid)
    room = request.app.state.lobbies.create(
        uid, nick, body.targets, weapon=body.weapon, timed=body.timed
    )
    return room.snapshot()


@app.post("/v1/lobbies/{code}/join")
def join_lobby(code: LobbyCode, body: LobbyJoin, request: Request, uid: Uid):
    nick = _nickname(request.app.state.games, uid)
    room = request.app.state.lobbies.join(code, uid, nick, weapon=body.weapon)
    return room.snapshot()


@app.websocket("/v1/coop/ws/{code}")
async def coop_ws(websocket: WebSocket, code: str, token: str = Query("")):
    try:
        uid = verify(websocket.app.state.firebase, token)
        room = websocket.app.state.lobbies.get(code)
        if uid not in room.players:
            nick = _nickname(websocket.app.state.games, uid)
            room = websocket.app.state.lobbies.join(code, uid, nick)
    except GameError:
        await websocket.close(code=4401)
        return

    await websocket.accept()
    room.sockets[uid] = websocket
    await websocket.app.state.lobbies.broadcast(room, {"type": "state", "lobby": room.snapshot()})
    try:
        while True:
            msg = await websocket.receive_json()
            if isinstance(msg, dict):
                await websocket.app.state.lobbies.handle_message(room, uid, msg)
    except WebSocketDisconnect:
        pass
    finally:
        room.sockets.pop(uid, None)
        await websocket.app.state.lobbies.broadcast(room, {"type": "state", "lobby": room.snapshot()})
