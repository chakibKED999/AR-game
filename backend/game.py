"""Règles du jeu, indépendantes du réseau et de la base de données."""

from dataclasses import dataclass

GAME_ID = "constellation"
GAME_NAME = "Chasse aux étoiles"
TARGET_COUNT = 3
MAX_SHOTS = 8
BASE = 100
BONUS = 50


@dataclass(frozen=True)
class Target:
    key: str
    label: str
    coco_id: int
    hint: str


# Indices contigus des sorties COCO de YOLOX, dans l'ordre de images/targets.png.
TARGETS = (
    Target("laptop", "PC portable", 63, "Ouvre l’écran et montre aussi le clavier."),
    Target("mouse", "Souris", 64, "Approche-toi et laisse le contour bien visible."),
    Target("keyboard", "Clavier", 66, "Vise un clavier externe, vu légèrement du dessus."),
    Target("cup", "Tasse", 41, "Tourne l’anse de la tasse vers le côté."),
    Target("bottle", "Bouteille", 39, "Cadre toute la bouteille, du fond au bouchon."),
    Target("bowl", "Bol", 45, "Place-toi un peu au-dessus pour voir le bord du bol."),
    Target("book", "Livre", 73, "Ferme le livre et montre son dos ou une pile de livres."),
    Target("chair", "Chaise", 56, "Recule pour inclure le dossier et les pieds."),
    Target("backpack", "Sac à dos", 24, "Pose le sac debout, face à l’objectif."),
)
BY_KEY = {t.key: t for t in TARGETS}
BY_CLASS = {t.coco_id: t.key for t in TARGETS}


class GameError(Exception):
    def __init__(self, message: str, status: int = 409):
        super().__init__(message)
        self.status = status


def catalog() -> dict:
    return {
        "id": GAME_ID, "name": GAME_NAME, "maxShots": MAX_SHOTS,
        "base": BASE, "bonus": BONUS, "targetCount": TARGET_COUNT,
        "targets": [
            {"id": t.key, "name": t.label, "hint": t.hint, "sprite": index}
            for index, t in enumerate(TARGETS)
        ],
    }


def new_round(round_id: str, targets: list[str]) -> dict:
    if (len(set(targets)) != TARGET_COUNT or len(targets) != TARGET_COUNT
            or not set(targets).issubset(BY_KEY)):
        raise GameError("Choisis trois objets différents du catalogue.", 422)
    return {
        "id": round_id, "gameId": GAME_ID, "name": GAME_NAME,
        "targets": targets, "found": [], "attempts": 0, "points": 0,
        "bonus": 0, "status": "playing", "stars": [], "constellation": "",
    }


def constellation(stars: list[dict]) -> str:
    """Le cadrage détermine le dessin et le nom de la constellation."""
    if len(stars) < TARGET_COUNT:
        return ""
    left, center, right = sorted(stars, key=lambda p: p["x"])
    if right["x"] - left["x"] < .18:
        return "Le Phare"
    if center["y"] < min(left["y"], right["y"]) - .08:
        return "Le Sommet"
    if center["y"] > max(left["y"], right["y"]) + .08:
        return "Le Croissant"
    if abs(left["y"] - right["y"]) < .12:
        return "La Ceinture"
    return "La Comète"


def apply_shot(state: dict, detections: list[dict]) -> dict:
    """Une étoile par classe. Un doublon ne rapporte jamais de points."""
    if state["status"] != "playing":
        raise GameError("Cette partie est déjà terminée.")
    seen = {item["id"]: item for item in detections}
    hits = [key for key in state["targets"] if key in seen and key not in state["found"]]
    stars = list(state["stars"])
    for key in hits:
        x1, y1, x2, y2 = seen[key]["box"]
        stars.append({"id": key, "x": round((x1 + x2) / 2, 4), "y": round((y1 + y2) / 2, 4)})
    extra = BONUS * max(0, len(hits) - 1)
    awarded = BASE * len(hits) + extra
    found = state["found"] + hits
    attempts = state["attempts"] + 1
    status = "playing"
    if len(found) == TARGET_COUNT:
        status = "won"
    elif attempts >= MAX_SHOTS:
        status = "finished"
    updated = {
        **state, "found": found, "attempts": attempts, "status": status,
        "points": state["points"] + awarded, "bonus": state["bonus"] + extra,
        "stars": stars, "constellation": constellation(stars),
    }
    return {"round": updated, "detections": detections, "hits": hits,
            "awarded": awarded, "extra": extra}
