"""CPU inference with pre-trained YOLOX-S plus room cover & doorway geometry analysis."""

import base64
import binascii
import hashlib
from io import BytesIO
from pathlib import Path
from threading import BoundedSemaphore

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps

from .game import BY_CLASS, COCO_COVER_CLASSES, GameError

MODEL = Path(__file__).with_name("models") / "yolox_s.onnx"
SHA256 = "c5c2d13e59ae883e6af3b45daea64af4833a4951c92d116ec270d9ddbe998063"
MAX_BYTES = 4 * 1024 * 1024
SIZE = 640
THRESHOLD = 0.38


def decode_photo(value: str) -> bytes:
    try:
        data = base64.b64decode(value, validate=True)
    except (ValueError, binascii.Error) as exc:
        raise GameError("Invalid photo encoding.", 422) from exc
    if not data or len(data) > MAX_BYTES:
        raise GameError("Photo must be under 4 MB.", 413)
    return data


def prepare(data: bytes) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    try:
        with Image.open(BytesIO(data), formats=("JPEG", "PNG")) as photo:
            if min(photo.size) < 64 or photo.width * photo.height > 12_000_000:
                raise GameError("Unsupported photo dimensions.", 422)
            image = ImageOps.exif_transpose(photo).convert("RGB")
            scale = SIZE / max(image.size)
            w, h = (max(1, int(x * scale)) for x in image.size)
            resized = image.resize((w, h), Image.Resampling.BILINEAR)
    except (OSError, ValueError, SyntaxError, Image.DecompressionBombError) as exc:
        raise GameError("Unreadable JPEG or PNG image. Please retake the photo.", 422) from exc
    rgb = np.asarray(resized, dtype=np.uint8)
    # Official YOLOX ONNX export expects raw BGR float32 with 114 letterbox padding.
    padded = np.full((SIZE, SIZE, 3), 114, dtype=np.float32)
    padded[:h, :w] = rgb[:, :, ::-1]
    return np.ascontiguousarray(padded.transpose(2, 0, 1)[None]), np.array([w, h]), rgb


def grid() -> tuple[np.ndarray, np.ndarray]:
    points, strides = [], []
    for stride in (8, 16, 32):
        axis = np.arange(SIZE // stride)
        points.append(np.stack(np.meshgrid(axis, axis), axis=-1).reshape(-1, 2))
        strides.append(np.full((len(points[-1]), 1), stride))
    return np.concatenate(points), np.concatenate(strides)


GRID, STRIDES = grid()


def analyze_room_geometry(rgb: np.ndarray) -> dict:
    """Detect tall doorway/threshold apertures and wall cover edges for AR monster occlusion."""
    h, w, _ = rgb.shape
    gray = (0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]) / 255.0
    mean_luma = float(gray.mean())

    # Vertical Sobel-like edge energy highlights doorframes & wall corners.
    gx = np.abs(gray[:, 2:] - gray[:, :-2])
    col_edges = gx[int(h * 0.12): int(h * 0.88), :].mean(axis=0)
    col_dark = 1.0 - gray[int(h * 0.15): int(h * 0.85), :].mean(axis=0)

    # Scan candidate doorway bands (~22% to 45% width).
    best_score = -1.0
    best_span = (0.35, 0.72)
    win = max(12, int(w * 0.28))
    step = max(4, w // 40)
    for left in range(0, max(1, w - win), step):
        right = min(w - 3, left + win)
        interior_dark = float(col_dark[left:right].mean())
        frame_energy = float(col_edges[max(0, left - 4):min(len(col_edges), left + 6)].mean()
                             + col_edges[max(0, right - 6):min(len(col_edges), right + 4)].mean())
        score = interior_dark * 0.6 + frame_energy * 2.2
        if score > best_score:
            best_score = score
            best_span = (round(left / w, 4), round(right / w, 4))

    door_x1, door_x2 = best_span
    doorway = {
        "box": [door_x1, 0.08, door_x2, 0.90],
        "confidence": round(min(0.95, max(0.45, best_score * 1.15)), 4),
    }

    # Wall occluder lies beside the doorway so Veyr can peek and step out from behind cover.
    if (door_x1 + door_x2) * 0.5 >= 0.5:
        wall_cover = [0.0, 0.05, max(0.18, door_x1), 0.95]
        peek_side = "left"
    else:
        wall_cover = [min(0.82, door_x2), 0.05, 1.0, 0.95]
        peek_side = "right"

    return {
        "doorway": doorway,
        "wallCover": wall_cover,
        "peekSide": peek_side,
        "lightLevel": round(mean_luma, 3),
    }


def detections(rows: np.ndarray, size: np.ndarray) -> list[dict]:
    classes = rows[:, 5:].argmax(axis=1)
    scores = rows[:, 4] * rows[np.arange(len(rows)), classes + 5]
    result = []
    selected = set()
    for index in np.argsort(-scores):
        if scores[index] < THRESHOLD:
            break
        cls_id = int(classes[index])
        key = BY_CLASS.get(cls_id)
        category = "catalyst" if key else None
        if not key and cls_id in COCO_COVER_CLASSES:
            key = COCO_COVER_CLASSES[cls_id]
            category = "cover"
        if not key or key in selected:
            continue
        center = (rows[index, :2] + GRID[index]) * STRIDES[index]
        half = np.exp(rows[index, 2:4]) * STRIDES[index] / 2
        lo = np.clip((center - half) / size, 0, 1)
        hi = np.clip((center + half) / size, 0, 1)
        if np.any(hi <= lo):
            continue
        result.append({
            "id": key,
            "category": category,
            "confidence": round(float(scores[index]), 4),
            "box": np.concatenate([lo, hi]).round(4).tolist(),
        })
        selected.add(key)
    return result


class Detector:
    def __init__(self):
        if not MODEL.is_file() or hashlib.sha256(MODEL.read_bytes()).hexdigest() != SHA256:
            raise RuntimeError("YOLOX-S model missing or corrupted. See installation guide.")
        options = ort.SessionOptions()
        options.intra_op_num_threads = 2
        self.model = ort.InferenceSession(
            str(MODEL), sess_options=options, providers=["CPUExecutionProvider"]
        )
        self.capacity = BoundedSemaphore(2)

    def predict(self, data: bytes) -> dict:
        if not self.capacity.acquire(timeout=3):
            raise GameError("Server busy. Try again in a moment.", 503)
        try:
            tensor, size, rgb = prepare(data)
            output = self.model.run(["output"], {"images": tensor})[0]
            objs = detections(output[0], size)
            room = analyze_room_geometry(rgb)
            return {"detections": objs, "room": room}
        finally:
            self.capacity.release()
