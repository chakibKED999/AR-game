"""Construit les exemples des tests Flutter depuis le modèle et les règles Python."""

from pathlib import Path
import json
from backend.game import catalog, apply_shot, new_round
from backend.vision import Detector

root = Path(__file__).resolve().parents[1]
photo = (root / "backend/tests/pause.png").read_bytes()
state = new_round("a" * 32, ["cup", "bottle", "bowl"])
result = apply_shot(state, Detector().predict(photo))
payload = {"games": [catalog()], "active": state, "shot": result}
(root / "test/fixture.json").write_text(
    json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
)
