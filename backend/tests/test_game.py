import base64
from pathlib import Path

import pytest

from backend.coop import LobbyManager
from backend.game import BOSS_MAX_HP, GameError, apply_finish, apply_shot, new_round, phase_for_hp
from backend.vision import Detector, decode_photo, prepare

TRIO = ["cup", "bottle", "bowl"]


def item(key, x=.5, y=.5, category="catalyst"):
    return {"id": key, "category": category, "confidence": 0.9, "box": [x - .1, y - .1, x + .1, y + .1]}


@pytest.mark.parametrize("targets", [["cup"], ["cup"] * 3, ["cup", "bowl", "ghost"]])
def test_invalid_targets(targets):
    with pytest.raises(GameError):
        new_round("x", targets)


def test_score_duplicate_and_boss_phases():
    first = new_round("x", TRIO)
    assert first["bossHp"] == BOSS_MAX_HP and first["phase"] == 1
    result = apply_shot(first, [item("chair"), item("cup"), item("cup")])
    assert result["awarded"] == 100
    assert result["aiDamage"] == 180
    assert result["round"]["bossHp"] == 820
    retry = apply_shot(result["round"], [item("cup")])
    assert retry["awarded"] == 0 and retry["round"]["attempts"] == 2
    combo = apply_shot(retry["round"], [item("bowl"), item("bottle")])
    assert combo["extra"] == 50
    assert combo["round"]["points"] == 350
    assert combo["round"]["phase"] == 2
    assert len(combo["round"]["stars"]) == 3


def test_boss_three_stages_and_finish_bonuses():
    assert phase_for_hp(900, 1000) == 1
    assert phase_for_hp(500, 1000) == 2
    assert phase_for_hp(250, 1000) == 3

    state = new_round("x", TRIO, timed=True, mode="coop", party_size=2)
    assert state["bossMaxHp"] > BOSS_MAX_HP
    won = apply_finish(
        state,
        victory=True,
        imps_slain=4,
        parries=2,
        duration_sec=95,
        coop_players=2,
    )
    assert won["status"] == "won"
    assert won["bossHp"] == 0
    assert "Bellbreaker" in won["badgesEarned"]
    assert "Solar Speedrunner" in won["badgesEarned"]
    assert "Oath of Co-op" in won["badgesEarned"]
    assert "Imp Slayer" in won["badgesEarned"]
    assert "Iron Parry" in won["badgesEarned"]
    assert won["points"] > 500


def test_coop_lobby_lifecycle():
    mgr = LobbyManager()
    room = mgr.create("u1", "Nour A.", TRIO, timed=True)
    assert len(room.code) == 6
    joined = mgr.join(room.code, "u2", "Sami B.")
    assert len(joined.players) == 2
    assert joined.boss_max_hp > BOSS_MAX_HP
    assert len(mgr.list_open()) == 1


def test_refuse_invalid_image():
    with pytest.raises(GameError):
        decode_photo("???")
    with pytest.raises(GameError):
        prepare(decode_photo(base64.b64encode(b"not a photo").decode()))


def test_real_model_and_room_geometry():
    model = Detector()
    analysis = model.predict(Path(__file__).with_name("pause.png").read_bytes())
    detections = analysis["detections"]
    room = analysis["room"]
    assert {d["id"] for d in detections} >= set(TRIO)
    assert "doorway" in room and len(room["doorway"]["box"]) == 4
    assert room["peekSide"] in ("left", "right")
    for d in detections:
        left, top, right, bottom = d["box"]
        assert 0 <= left < right <= 1 and 0 <= top < bottom <= 1
    result = apply_shot(new_round("x", TRIO), analysis)
    assert result["round"]["points"] == 400
    assert result["aiDamage"] == 700
    assert result["round"]["phase"] == 3

    office = model.predict(Path(__file__).with_name("bureau.png").read_bytes())["detections"]
    study = model.predict(Path(__file__).with_name("lecture.png").read_bytes())["detections"]
    assert {"laptop", "mouse", "keyboard", "book"} <= {d["id"] for d in office}
    assert {"backpack", "chair"} <= {d["id"] for d in study}
