"""API HTTP JSON de Luma. L'identité vient uniquement du jeton Firebase."""

import hashlib
from contextlib import asynccontextmanager
from typing import Annotated

import firebase_admin
from fastapi import Depends, FastAPI, Header, Path, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from google.api_core.exceptions import GoogleAPICallError
from pydantic import BaseModel, ConfigDict, Field

from .game import GAME_ID, GameError, catalog
from .store import Games, connect, verify
from .vision import MAX_BYTES, Detector, decode_photo


@asynccontextmanager
async def lifespan(app):
    app.state.detector = Detector()
    firebase, db = connect()
    app.state.firebase = firebase
    app.state.games = Games(db)
    try:
        yield
    finally:
        db.close()
        firebase_admin.delete_app(firebase)


app = FastAPI(title="Luma", version="1.0", lifespan=lifespan)


def error(message, status):
    return JSONResponse({"detail": message}, status_code=status)


@app.middleware("http")
async def limit_body(request: Request, call_next):
    if request.method == "POST":
        length = request.headers.get("content-length", "")
        if not length.isdecimal():
            return error("Taille du message requise.", 411)
        if int(length) > 6 * 1024 * 1024:
            return error("Photo trop volumineuse.", 413)
    return await call_next(request)


@app.exception_handler(GameError)
async def game_error(request, exc):
    return error(str(exc), exc.status)


@app.exception_handler(RequestValidationError)
async def bad_input(request, exc):
    # Ne jamais renvoyer le corps des requêtes contenant les photos.
    return error("Vérifie les données de la partie ou la taille de la photo.", 422)


@app.exception_handler(GoogleAPICallError)
async def db_error(request, exc):
    return error("Firebase est indisponible. Réessaie dans un instant.", 503)


def player(request: Request, authorization: Annotated[str, Header()] = "") -> str:
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise GameError("Connexion requise.", 401)
    return verify(request.app.state.firebase, token)


Uid = Annotated[str, Depends(player)]
RoundId = Annotated[str, Path(pattern="^[0-9a-f]{32}$")]


class Start(BaseModel):
    model_config = ConfigDict(extra="forbid")
    gameId: str
    targets: list[str] = Field(min_length=3, max_length=3)


class Photo(BaseModel):
    model_config = ConfigDict(extra="forbid")
    image: str = Field(min_length=1, max_length=((MAX_BYTES + 2) // 3) * 4)


@app.get("/health")
def health():
    return {"status": "ok", "model": "YOLOX-S", "game": GAME_ID}


@app.get("/v1/games")
def games(request: Request, uid: Uid):
    return {"games": [catalog()], "active": request.app.state.games.current(uid)}


@app.post("/v1/rounds")
def start(body: Start, request: Request, uid: Uid):
    if body.gameId != GAME_ID:
        raise GameError("Jeu inconnu.", 404)
    return request.app.state.games.start(uid, body.targets)


@app.post("/v1/rounds/{round_id}/shots")
def submit(round_id: RoundId, body: Photo, request: Request, uid: Uid):
    data = decode_photo(body.image)
    return request.app.state.games.shot(
        uid, round_id, hashlib.sha256(data).hexdigest(),
        lambda: request.app.state.detector.predict(data),
    )


@app.post("/v1/rounds/{round_id}/finish")
def finish(round_id: RoundId, request: Request, uid: Uid):
    return request.app.state.games.finish(uid, round_id)
