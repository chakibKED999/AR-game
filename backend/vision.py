"""Inférence CPU YOLOX-S. Les octets et les pixels restent en mémoire."""

import base64
import binascii
import hashlib
from io import BytesIO
from pathlib import Path
from threading import BoundedSemaphore

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps

from .game import BY_CLASS, GameError

MODEL = Path(__file__).with_name("models") / "yolox_s.onnx"
SHA256 = "c5c2d13e59ae883e6af3b45daea64af4833a4951c92d116ec270d9ddbe998063"
MAX_BYTES = 4 * 1024 * 1024
SIZE = 640
THRESHOLD = 0.40


def decode_photo(value: str) -> bytes:
    try:
        data = base64.b64decode(value, validate=True)
    except (ValueError, binascii.Error) as exc:
        raise GameError("Encodage de la photo invalide.", 422) from exc
    if not data or len(data) > MAX_BYTES:
        raise GameError("La photo doit peser moins de 4 Mo.", 413)
    return data


def prepare(data: bytes) -> tuple[np.ndarray, np.ndarray]:
    try:
        with Image.open(BytesIO(data), formats=("JPEG", "PNG")) as photo:
            if min(photo.size) < 64 or photo.width * photo.height > 12_000_000:
                raise GameError("Dimensions de la photo non prises en charge.", 422)
            image = ImageOps.exif_transpose(photo).convert("RGB")
            scale = SIZE / max(image.size)
            w, h = (max(1, int(x * scale)) for x in image.size)
            resized = image.resize((w, h), Image.Resampling.BILINEAR)
    except (OSError, ValueError, SyntaxError, Image.DecompressionBombError) as exc:
        raise GameError("Image JPEG ou PNG illisible. Reprends la photo.", 422) from exc
    # L'export officiel attend du BGR brut, sans normalisation, avec marge grise.
    padded = np.full((SIZE, SIZE, 3), 114, dtype=np.float32)
    padded[:h, :w] = np.asarray(resized)[:, :, ::-1]
    return np.ascontiguousarray(padded.transpose(2, 0, 1)[None]), np.array([w, h])


def grid() -> tuple[np.ndarray, np.ndarray]:
    points, strides = [], []
    for stride in (8, 16, 32):
        axis = np.arange(SIZE // stride)
        points.append(np.stack(np.meshgrid(axis, axis), axis=-1).reshape(-1, 2))
        strides.append(np.full((len(points[-1]), 1), stride))
    return np.concatenate(points), np.concatenate(strides)


GRID, STRIDES = grid()


def detections(rows: np.ndarray, size: np.ndarray) -> list[dict]:
    classes = rows[:, 5:].argmax(axis=1)
    scores = rows[:, 4] * rows[np.arange(len(rows)), classes + 5]
    result = []
    selected = set()
    # Seule la meilleure boîte de chaque objet jouable est utile à la partie.
    for index in np.argsort(-scores):
        if scores[index] < THRESHOLD:
            break
        key = BY_CLASS.get(int(classes[index]))
        if not key or key in selected:
            continue
        center = (rows[index, :2] + GRID[index]) * STRIDES[index]
        half = np.exp(rows[index, 2:4]) * STRIDES[index] / 2
        lo = np.clip((center - half) / size, 0, 1)
        hi = np.clip((center + half) / size, 0, 1)
        if np.any(hi <= lo):
            continue
        result.append({"id": key, "confidence": round(float(scores[index]), 4),
                       "box": np.concatenate([lo, hi]).round(4).tolist()})
        selected.add(key)
    return result


class Detector:
    def __init__(self):
        if not MODEL.is_file() or hashlib.sha256(MODEL.read_bytes()).hexdigest() != SHA256:
            raise RuntimeError("Modèle YOLOX-S absent ou corrompu. Voir le guide d’installation.")
        options = ort.SessionOptions()
        options.intra_op_num_threads = 2
        self.model = ort.InferenceSession(str(MODEL), sess_options=options,
                                          providers=["CPUExecutionProvider"])
        self.capacity = BoundedSemaphore(2)

    def predict(self, data: bytes) -> list[dict]:
        if not self.capacity.acquire(timeout=3):
            raise GameError("Serveur occupé. Réessaie dans un instant.", 503)
        try:
            tensor, size = prepare(data)
            output = self.model.run(["output"], {"images": tensor})[0]
            return detections(output[0], size)
        finally:
            self.capacity.release()
