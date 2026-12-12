import base64
from pathlib import Path

import pytest

from backend.game import GameError, apply_shot, new_round
from backend.vision import Detector, decode_photo, prepare

TRIO = ["cup", "bottle", "bowl"]


def item(key, x=.5, y=.5):
    return {"id": key, "box": [x - .1, y - .1, x + .1, y + .1]}


@pytest.mark.parametrize("targets", [["cup"], ["cup"] * 3, ["cup", "bowl", "ghost"]])
def test_invalid_targets(targets):
    with pytest.raises(GameError):
        new_round("x", targets)


def test_score_and_duplicate_objects():
    first = new_round("x", TRIO)
    result = apply_shot(first, [item("chair"), item("cup"), item("cup")])
    assert result["awarded"] == 100
    retry = apply_shot(result["round"], [item("cup")])
    assert retry["awarded"] == 0 and retry["round"]["attempts"] == 2
    combo = apply_shot(retry["round"], [item("bowl"), item("bottle")])
    assert combo["extra"] == 50
    assert combo["round"]["points"] == 350 and combo["round"]["status"] == "won"
    assert combo["round"]["constellation"] == "Le Phare"
    assert len(combo["round"]["stars"]) == 3
    with pytest.raises(GameError):
        apply_shot(combo["round"], [])


def test_end_on_eighth_miss():
    state = new_round("x", TRIO)
    for _ in range(8):
        state = apply_shot(state, [])["round"]
    assert state["status"] == "finished" and state["points"] == 0


@pytest.mark.parametrize("y,title", [(.2, "Le Sommet"), (.5, "La Ceinture"), (.8, "Le Croissant")])
def test_composition(y, title):
    result = apply_shot(new_round("x", TRIO), [
        item("bottle", .5, y), item("bowl", .8), item("cup", .2)
    ])
    assert result["round"]["constellation"] == title
    assert result["round"]["stars"][1] == {"id": "bottle", "x": .5, "y": y}


def test_refuse_invalid_image():
    with pytest.raises(GameError):
        decode_photo("???")
    with pytest.raises(GameError):
        prepare(decode_photo(base64.b64encode(b"not a photo").decode()))


def test_real_model():
    model = Detector()
    detections = model.predict(Path(__file__).with_name("pause.png").read_bytes())
    assert {d["id"] for d in detections} == set(TRIO)
    for d in detections:
        left, top, right, bottom = d["box"]
        assert 0 <= left < right <= 1 and 0 <= top < bottom <= 1
    result = apply_shot(new_round("x", TRIO), detections)
    assert result["round"]["points"] == 400
    assert result["round"]["constellation"] == "Le Sommet"
    office = model.predict(Path(__file__).with_name("bureau.png").read_bytes())
    study = model.predict(Path(__file__).with_name("lecture.png").read_bytes())
    assert {"laptop", "mouse", "keyboard", "book"} <= {d["id"] for d in office}
    assert {"backpack", "chair"} <= {d["id"] for d in study}
