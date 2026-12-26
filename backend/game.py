"""Game rules for Elden Ring Mobile (Eclipse: Veyr, the Hollow Bell), decoupled from HTTP and DB."""

from dataclasses import dataclass

GAME_ID = "eclipse_boss"
GAME_NAME = "Eclipse: Veyr, the Hollow Bell"
TARGET_COUNT = 3
MAX_SHOTS = 8
BASE = 100
BONUS = 50
BOSS_MAX_HP = 1000
TIMED_LIMIT_SEC = 180
TIMED_BONUS = 200
VICTORY_BONUS = 300


@dataclass(frozen=True)
class Target:
    key: str
    label: str
    coco_id: int
    hint: str
    power: str


# Contiguous COCO classes supported by the server's pre-trained YOLOX-S model.
TARGETS = (
    Target("laptop", "Rune Slate", 63, "Frame an open laptop to attune Arcane Lightning.", "Arcane Surge"),
    Target("mouse", "Rune Talisman", 64, "Capture a computer mouse close up for Crit Focus.", "Eclipse Focus"),
    Target("keyboard", "Sigil Board", 66, "Aim slightly from above at an external keyboard.", "Arrow Volley"),
    Target("cup", "Sacred Chalice", 41, "Turn the mug handle sideways to refill Stamina.", "Mana Renewal"),
    Target("bottle", "Crimson Flask", 39, "Frame the full bottle to restore Crimson Health.", "Flask Heal"),
    Target("bowl", "Cinder Basin", 45, "Angle slightly above a bowl to ignite Flame Power.", "Ember Pyromancy"),
    Target("book", "Ancient Tome", 73, "Show a closed book spine or stack of books.", "Poise Shatter"),
    Target("chair", "Iron Throne Cover", 56, "Step back to frame a chair's backrest and legs.", "Cover Anchor"),
    Target("backpack", "Tarnished Pack", 24, "Place a backpack upright facing the camera.", "Shield Fortify"),
)
BY_KEY = {t.key: t for t in TARGETS}
BY_CLASS = {t.coco_id: t.key for t in TARGETS}

# Additional room-environment COCO classes detected automatically for AR cover & imp spawns.
COCO_COVER_CLASSES = {
    56: "chair",
    57: "couch",
    58: "potted plant",
    59: "bed",
    60: "dining table",
    62: "tv",
    72: "refrigerator",
    74: "clock",
    75: "vase",
}

STAGE_NAMES = {
    1: "Stage I · Threshold Stalker",
    2: "Stage II · Bell of Cinders",
    3: "Stage III · Eclipse Unchained",
}


class GameError(Exception):
    def __init__(self, message: str, status: int = 409):
        super().__init__(message)
        self.status = status


def catalog() -> dict:
    return {
        "id": GAME_ID,
        "name": GAME_NAME,
        "maxShots": MAX_SHOTS,
        "base": BASE,
        "bonus": BONUS,
        "targetCount": TARGET_COUNT,
        "bossMaxHp": BOSS_MAX_HP,
        "timedLimitSec": TIMED_LIMIT_SEC,
        "stages": [
            {"stage": 1, "name": STAGE_NAMES[1], "hpThreshold": 100},
            {"stage": 2, "name": STAGE_NAMES[2], "hpThreshold": 66},
            {"stage": 3, "name": STAGE_NAMES[3], "hpThreshold": 33},
        ],
        "targets": [
            {
                "id": t.key,
                "name": t.label,
                "hint": t.hint,
                "power": t.power,
                "sprite": index,
            }
            for index, t in enumerate(TARGETS)
        ],
    }


def phase_for_hp(boss_hp: int, boss_max_hp: int) -> int:
    if boss_max_hp <= 0:
        return 3
    ratio = boss_hp / boss_max_hp
    if ratio > 0.66:
        return 1
    if ratio > 0.33:
        return 2
    return 3


def new_round(
    round_id: str,
    targets: list[str],
    *,
    mode: str = "solo",
    weapon: str = "bow",
    timed: bool = False,
    coop_code: str = "",
    party_size: int = 1,
) -> dict:
    if (
        len(set(targets)) != TARGET_COUNT
        or len(targets) != TARGET_COUNT
        or not set(targets).issubset(BY_KEY)
    ):
        raise GameError("Choose 3 distinct relic catalysts from the catalog.", 422)
    if mode not in ("solo", "coop"):
        raise GameError("Invalid battle mode.", 422)
    if weapon not in ("bow", "fire", "blade"):
        raise GameError("Invalid starting weapon.", 422)
    scaled_hp = int(BOSS_MAX_HP * (1 + 0.55 * max(0, party_size - 1)))
    return {
        "id": round_id,
        "gameId": GAME_ID,
        "name": GAME_NAME,
        "mode": mode,
        "weapon": weapon,
        "timed": bool(timed),
        "coopCode": coop_code,
        "coopPlayers": max(1, party_size),
        "targets": targets,
        "found": [],
        "attempts": 0,
        "points": 0,
        "bonus": 0,
        "status": "playing",
        "bossHp": scaled_hp,
        "bossMaxHp": scaled_hp,
        "phase": 1,
        "impsSlain": 0,
        "parries": 0,
        "durationSec": 0,
        "badgesEarned": [],
        "stars": [],
        "room": {
            "doorway": {"box": [0.34, 0.08, 0.72, 0.90], "confidence": 0.5},
            "wallCover": [0.0, 0.05, 0.34, 0.95],
            "peekSide": "left",
            "coverBoxes": [],
        },
        "constellation": STAGE_NAMES[1],
    }


def apply_shot(state: dict, analysis: dict | list[dict]) -> dict:
    """Validate camera scan with backend AI, update AR room cover, and damage Veyr."""
    if state["status"] != "playing":
        raise GameError("This hunt has already ended.")

    if isinstance(analysis, list):
        detections = analysis
        room_info = {}
    else:
        detections = analysis.get("detections", [])
        room_info = analysis.get("room", {})

    seen = {item["id"]: item for item in detections}
    hits = [key for key in state["targets"] if key in seen and key not in state["found"]]
    stars = list(state["stars"])
    for key in hits:
        x1, y1, x2, y2 = seen[key]["box"]
        stars.append({"id": key, "x": round((x1 + x2) / 2, 4), "y": round((y1 + y2) / 2, 4)})

    cover_boxes = [
        {"id": item["id"], "box": item["box"], "confidence": item["confidence"]}
        for item in detections
        if item.get("category") == "cover" or item["id"] in ("chair", "couch", "bed", "dining table", "tv")
    ]
    room_state = dict(state.get("room", {}))
    if room_info.get("doorway"):
        room_state["doorway"] = room_info["doorway"]
    if room_info.get("wallCover"):
        room_state["wallCover"] = room_info["wallCover"]
    if room_info.get("peekSide"):
        room_state["peekSide"] = room_info["peekSide"]
    if cover_boxes:
        room_state["coverBoxes"] = cover_boxes

    extra = BONUS * max(0, len(hits) - 1)
    awarded = BASE * len(hits) + extra
    ai_damage = 180 * len(hits) + (80 * max(0, len(hits) - 1))
    if not hits and cover_boxes:
        # Room cover detected even if chosen catalyst wasn't found yet: minor stagger & anchor.
        ai_damage = 35

    found = state["found"] + hits
    attempts = state["attempts"] + 1
    boss_hp = max(0, state.get("bossHp", BOSS_MAX_HP) - ai_damage)
    boss_max_hp = state.get("bossMaxHp", BOSS_MAX_HP)
    phase = phase_for_hp(boss_hp, boss_max_hp)

    status = "playing"
    if boss_hp == 0:
        status = "won"
    elif attempts >= MAX_SHOTS and len(found) == 0:
        # Player can still finish combat via weapons/imps even after scans, or end on 8 scans if desired.
        status = "playing"

    updated = {
        **state,
        "found": found,
        "attempts": attempts,
        "status": status,
        "points": state["points"] + awarded,
        "bonus": state["bonus"] + extra,
        "bossHp": boss_hp,
        "phase": phase,
        "stars": stars,
        "room": room_state,
        "constellation": STAGE_NAMES[phase],
    }
    return {
        "round": updated,
        "detections": detections,
        "hits": hits,
        "awarded": awarded,
        "extra": extra,
        "aiDamage": ai_damage,
        "room": room_state,
    }


def apply_finish(
    state: dict,
    *,
    victory: bool = False,
    boss_hp: int | None = None,
    imps_slain: int = 0,
    parries: int = 0,
    duration_sec: int = 0,
    coop_players: int = 1,
) -> dict:
    """Finalize combat outcome, compute timed/combat/badge bonuses securely server-side."""
    if state["status"] != "playing":
        return state

    clamped_imps = max(0, min(imps_slain, 50))
    clamped_parries = max(0, min(parries, 30))
    clamped_dur = max(0, min(duration_sec, 3600))
    clamped_players = max(1, min(coop_players, 8))

    remaining_hp = state.get("bossHp", BOSS_MAX_HP)
    if boss_hp is not None:
        remaining_hp = max(0, min(remaining_hp, int(boss_hp)))
    if victory:
        remaining_hp = 0

    won = remaining_hp == 0
    phase = 3 if won else phase_for_hp(remaining_hp, state.get("bossMaxHp", BOSS_MAX_HP))

    combat_bonus = clamped_imps * 25 + clamped_parries * 35
    if won:
        combat_bonus += VICTORY_BONUS
        if state.get("timed") and 0 < clamped_dur <= TIMED_LIMIT_SEC:
            combat_bonus += TIMED_BONUS
        if clamped_players > 1:
            combat_bonus += 100

    badges: list[str] = []
    if won:
        badges.append("Bellbreaker")
    if len(state.get("found", [])) >= TARGET_COUNT:
        badges.append("Relic Seeker")
    if won and state.get("timed") and 0 < clamped_dur <= TIMED_LIMIT_SEC:
        badges.append("Solar Speedrunner")
    if won and clamped_players > 1:
        badges.append("Oath of Co-op")
    if clamped_imps >= 3:
        badges.append("Imp Slayer")
    if clamped_parries >= 2:
        badges.append("Iron Parry")

    # Ensure zero-attempt zero-combat cancellation produces 0 points and doesn't pollute leaderboard.
    has_activity = state.get("attempts", 0) > 0 or won or clamped_imps > 0 or clamped_parries > 0
    final_points = state.get("points", 0) + (combat_bonus if has_activity else 0)

    return {
        **state,
        "status": "won" if won else "finished",
        "bossHp": remaining_hp,
        "phase": phase,
        "constellation": "Veyr Felled" if won else STAGE_NAMES[phase],
        "impsSlain": clamped_imps,
        "parries": clamped_parries,
        "durationSec": clamped_dur,
        "coopPlayers": clamped_players,
        "points": final_points,
        "bonus": state.get("bonus", 0) + (combat_bonus if has_activity else 0),
        "badgesEarned": badges,
    }
