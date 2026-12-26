"""Real-time Co-op Lobby & Authoritative Boss AI state manager for local Wi-Fi & online play."""

from __future__ import annotations

import asyncio
import math
import random
import socket
import time
from dataclasses import dataclass, field
from typing import Any
from uuid import uuid4

from fastapi import WebSocket

from .game import BOSS_MAX_HP, GameError, STAGE_NAMES, TARGET_COUNT, BY_KEY, phase_for_hp


def local_ipv4_addresses() -> list[str]:
    """Return non-loopback IPv4 addresses on this machine for local Wi-Fi co-op."""
    ips: list[str] = []
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            addr = info[4][0]
            if addr and not addr.startswith("127.") and addr not in ips:
                ips.append(addr)
    except OSError:
        pass
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("192.0.2.1", 80))
            primary = s.getsockname()[0]
            if primary and not primary.startswith("127."):
                if primary in ips:
                    ips.remove(primary)
                ips.insert(0, primary)
    except OSError:
        pass
    return ips


@dataclass
class LobbyRoom:
    code: str
    host_uid: str
    host_name: str
    targets: list[str]
    timed: bool = False
    status: str = "waiting"  # waiting | fighting | won | failed
    boss_hp: int = BOSS_MAX_HP
    boss_max_hp: int = BOSS_MAX_HP
    phase: int = 1
    boss_action: str = "peeking"
    boss_x: float = 0.0
    boss_z: float = -4.6
    weakpoint_open: bool = False
    stagger_until: float = 0.0
    started_at: float = 0.0
    players: dict[str, dict[str, Any]] = field(default_factory=dict)
    imps: list[dict[str, Any]] = field(default_factory=list)
    room_geo: dict[str, Any] = field(
        default_factory=lambda: {
            "doorway": {"box": [0.34, 0.08, 0.72, 0.90], "confidence": 0.55},
            "wallCover": [0.0, 0.05, 0.34, 0.95],
            "peekSide": "left",
            "coverBoxes": [],
        }
    )
    sockets: dict[str, WebSocket] = field(default_factory=dict)
    ai_task: asyncio.Task[None] | None = None
    imp_seq: int = 0
    created_at: float = field(default_factory=time.time)

    def snapshot(self) -> dict[str, Any]:
        return {
            "code": self.code,
            "hostUid": self.host_uid,
            "hostName": self.host_name,
            "targets": self.targets,
            "timed": self.timed,
            "status": self.status,
            "bossHp": self.boss_hp,
            "bossMaxHp": self.boss_max_hp,
            "phase": self.phase,
            "stageName": STAGE_NAMES[self.phase],
            "bossAction": self.boss_action,
            "bossX": round(self.boss_x, 3),
            "bossZ": round(self.boss_z, 3),
            "weakpointOpen": self.weakpoint_open,
            "imps": self.imps,
            "room": self.room_geo,
            "players": list(self.players.values()),
            "playerCount": len(self.players),
        }


class LobbyManager:
    def __init__(self) -> None:
        self.rooms: dict[str, LobbyRoom] = {}

    def _cleanup(self) -> None:
        now = time.time()
        expired = [
            c for c, r in self.rooms.items()
            if not r.sockets and (now - r.created_at) > 1800
        ]
        for c in expired:
            room = self.rooms.pop(c, None)
            if room and room.ai_task:
                room.ai_task.cancel()

    def create(
        self,
        uid: str,
        nickname: str,
        targets: list[str],
        weapon: str = "bow",
        timed: bool = False,
    ) -> LobbyRoom:
        self._cleanup()
        if (
            len(set(targets)) != TARGET_COUNT
            or len(targets) != TARGET_COUNT
            or not set(targets).issubset(BY_KEY)
        ):
            raise GameError("Choose 3 distinct relic catalysts.", 422)
        code = uuid4().hex[:6].upper()
        while code in self.rooms:
            code = uuid4().hex[:6].upper()
        room = LobbyRoom(
            code=code,
            host_uid=uid,
            host_name=nickname,
            targets=list(targets),
            timed=bool(timed),
        )
        room.players[uid] = {
            "uid": uid,
            "nickname": nickname,
            "weapon": weapon if weapon in ("bow", "fire", "blade") else "bow",
            "hp": 100,
            "mana": 100,
            "damageDealt": 0,
            "impsSlain": 0,
            "parries": 0,
            "ready": True,
        }
        self.rooms[code] = room
        return room

    def list_open(self) -> list[dict[str, Any]]:
        self._cleanup()
        return [
            {
                "code": r.code,
                "hostName": r.host_name,
                "status": r.status,
                "playerCount": len(r.players),
                "timed": r.timed,
                "targets": r.targets,
            }
            for r in self.rooms.values()
            if r.status in ("waiting", "fighting") and len(r.players) < 4
        ]

    def get(self, code: str) -> LobbyRoom:
        room = self.rooms.get(code.upper())
        if not room:
            raise GameError("Co-op lobby not found.", 404)
        return room

    def join(self, code: str, uid: str, nickname: str, weapon: str = "bow") -> LobbyRoom:
        room = self.get(code)
        if uid not in room.players and len(room.players) >= 4:
            raise GameError("This co-op lobby is full (4 players max).", 409)
        if uid not in room.players:
            room.players[uid] = {
                "uid": uid,
                "nickname": nickname,
                "weapon": weapon if weapon in ("bow", "fire", "blade") else "bow",
                "hp": 100,
                "mana": 100,
                "damageDealt": 0,
                "impsSlain": 0,
                "parries": 0,
                "ready": True,
            }
            # Scale boss HP fairly when new players join before/early in fight.
            new_max = int(BOSS_MAX_HP * (1 + 0.55 * max(0, len(room.players) - 1)))
            if new_max > room.boss_max_hp:
                delta = new_max - room.boss_max_hp
                room.boss_max_hp = new_max
                room.boss_hp = min(new_max, room.boss_hp + delta)
        return room

    async def broadcast(self, room: LobbyRoom, payload: dict[str, Any]) -> None:
        dead: list[str] = []
        for uid, ws in list(room.sockets.items()):
            try:
                await ws.send_json(payload)
            except Exception:
                dead.append(uid)
        for uid in dead:
            room.sockets.pop(uid, None)

    async def start_fight(self, room: LobbyRoom, uid: str) -> None:
        if room.status == "fighting":
            return
        if uid != room.host_uid:
            return
        room.status = "fighting"
        room.started_at = time.monotonic()
        room.boss_action = "emerging"
        room.boss_z = -4.2
        if not room.imps:
            self._spawn_imp(room)
        await self.broadcast(room, {"type": "state", "lobby": room.snapshot()})
        if room.ai_task is None or room.ai_task.done():
            room.ai_task = asyncio.create_task(self._run_boss_ai(room))

    def _spawn_imp(self, room: LobbyRoom) -> None:
        if len(room.imps) >= (1 + room.phase):
            return
        room.imp_seq += 1
        side = -1.1 if room.imp_seq % 2 == 1 else 1.1
        cover_boxes = room.room_geo.get("coverBoxes") or []
        cover_id = cover_boxes[room.imp_seq % len(cover_boxes)]["id"] if cover_boxes else "couch"
        room.imps.append({
            "id": f"imp_{room.imp_seq}",
            "x": round(side + random.uniform(-0.35, 0.35), 2),
            "z": round(-3.4 + random.uniform(-0.4, 0.4), 2),
            "hp": 90 + (room.phase - 1) * 35,
            "maxHp": 90 + (room.phase - 1) * 35,
            "coverId": cover_id,
        })

    async def handle_message(self, room: LobbyRoom, uid: str, msg: dict[str, Any]) -> None:
        kind = msg.get("type")
        player = room.players.get(uid)
        if not player:
            return

        if kind == "start_battle":
            await self.start_fight(room, uid)
            return

        if kind == "room_sync":
            geo = msg.get("room")
            if isinstance(geo, dict):
                room.room_geo.update(geo)
                await self.broadcast(room, {"type": "state", "lobby": room.snapshot()})
            return

        if room.status != "fighting":
            return

        if kind == "attack":
            weapon = msg.get("weapon", player.get("weapon", "bow"))
            weakpoint = bool(msg.get("weakpoint"))
            base_dmg = {"bow": 48, "fire": 65, "blade": 58}.get(weapon, 40)
            if weakpoint and (room.weakpoint_open or room.phase >= 2):
                base_dmg = int(base_dmg * 1.9)
            if time.monotonic() < room.stagger_until:
                base_dmg = int(base_dmg * 1.35)
            dmg = max(10, min(base_dmg, 220))
            room.boss_hp = max(0, room.boss_hp - dmg)
            room.phase = phase_for_hp(room.boss_hp, room.boss_max_hp)
            room.weakpoint_open = room.phase >= 2
            player["damageDealt"] += dmg

            if room.boss_hp == 0:
                room.status = "won"
                room.boss_action = "defeated"
            await self.broadcast(
                room,
                {
                    "type": "ally_action",
                    "uid": uid,
                    "nickname": player["nickname"],
                    "weapon": weapon,
                    "damage": dmg,
                    "weakpoint": weakpoint,
                    "lobby": room.snapshot(),
                },
            )

        elif kind == "imp_hit":
            imp_id = msg.get("impId")
            dmg = max(15, min(int(msg.get("damage", 50)), 140))
            for imp in list(room.imps):
                if imp["id"] == imp_id:
                    imp["hp"] = max(0, imp["hp"] - dmg)
                    if imp["hp"] == 0:
                        room.imps.remove(imp)
                        player["impsSlain"] += 1
                    break
            await self.broadcast(room, {"type": "state", "lobby": room.snapshot()})

        elif kind == "parry":
            if room.boss_action in ("telegraph", "slam"):
                player["parries"] += 1
                room.boss_action = "staggered"
                room.stagger_until = time.monotonic() + 3.0
                room.weakpoint_open = True
                await self.broadcast(
                    room,
                    {
                        "type": "parry_success",
                        "uid": uid,
                        "nickname": player["nickname"],
                        "lobby": room.snapshot(),
                    },
                )

        elif kind == "ai_scan_hit":
            dmg = max(0, min(int(msg.get("damage", 0)), 450))
            room.boss_hp = max(0, room.boss_hp - dmg)
            room.phase = phase_for_hp(room.boss_hp, room.boss_max_hp)
            if dmg >= 150:
                room.boss_action = "staggered"
                room.stagger_until = time.monotonic() + 3.5
                room.weakpoint_open = True
            if room.boss_hp == 0:
                room.status = "won"
                room.boss_action = "defeated"
            await self.broadcast(
                room,
                {
                    "type": "ally_action",
                    "uid": uid,
                    "nickname": player["nickname"],
                    "weapon": "scan",
                    "damage": dmg,
                    "weakpoint": True,
                    "lobby": room.snapshot(),
                },
            )

    async def _run_boss_ai(self, room: LobbyRoom) -> None:
        """Periodic authoritative boss AI loop driving 3 stages, doorway peeks & imp spawns."""
        tick = 0
        try:
            while room.status == "fighting" and room.sockets:
                await asyncio.sleep(0.6)
                if room.status != "fighting":
                    break
                tick += 1
                now = time.monotonic()
                if now < room.stagger_until:
                    continue

                speed = 0.22 + (room.phase - 1) * 0.12
                cycle = tick % (10 - room.phase)

                if cycle in (0, 1):
                    room.boss_action = "peeking"
                    side = -1.0 if room.room_geo.get("peekSide") == "left" else 1.0
                    room.boss_x = side * 0.65
                    room.boss_z = -4.7
                    room.weakpoint_open = room.phase >= 2
                elif cycle in (2, 3, 4):
                    room.boss_action = "emerging"
                    room.boss_x *= 0.5
                    room.boss_z = min(-1.95, room.boss_z + speed * 2.2)
                elif cycle == 5:
                    room.boss_action = "telegraph"
                    room.weakpoint_open = True
                elif cycle == 6:
                    room.boss_action = "slam"
                    # Broadcast incoming shockwave to players so clients can block/dodge.
                    await self.broadcast(
                        room,
                        {"type": "boss_attack", "phase": room.phase, "damage": 14 + room.phase * 6},
                    )
                else:
                    room.boss_action = "retreating"
                    room.boss_z = max(-4.4, room.boss_z - speed * 1.8)
                    room.boss_x = math.sin(tick * 0.7) * 0.85

                if tick % max(5, 11 - room.phase * 2) == 0:
                    self._spawn_imp(room)

                for imp in room.imps:
                    imp["z"] = min(-1.4, imp["z"] + 0.16 * room.phase)

                await self.broadcast(room, {"type": "state", "lobby": room.snapshot()})
        except asyncio.CancelledError:
            return
