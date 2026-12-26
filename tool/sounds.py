"""Dark-fantasy sound effects synthesized cleanly without external assets."""

from math import exp, pi, sin
from pathlib import Path
import random
from struct import pack
import wave

RATE = 44100
SOUNDS_DIR = Path(__file__).parents[1] / "sounds"


def _save(name: str, samples: list[float]) -> None:
    SOUNDS_DIR.mkdir(parents=True, exist_ok=True)
    with wave.open(str(SOUNDS_DIR / f"{name}.wav"), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "NONE"))
        raw = bytearray()
        for val in samples:
            clamped = max(-1.0, min(1.0, val))
            raw += pack("<h", round(32000 * clamped))
        out.writeframes(raw)


def write_chime(name: str, melody: list[float], duration: float = 0.55) -> None:
    total = int(RATE * (len(melody) * 0.11 + duration))
    samples = [0.0] * total
    for frame in range(total):
        acc = 0.0
        for j, freq in enumerate(melody):
            t = frame / RATE - j * 0.11
            if t >= 0:
                p = 2 * pi * freq * t
                env = min(1.0, t * 110.0) * exp(-7.5 * t)
                acc += env * (0.55 * sin(p) + 0.25 * sin(2.0 * p) + 0.10 * sin(2.76 * p))
        samples[frame] = acc * 0.48
    _save(name, samples)


def write_arrow() -> None:
    total = int(RATE * 0.26)
    rng = random.Random(7)
    samples = []
    for i in range(total):
        t = i / RATE
        twang = exp(-28 * t) * sin(2 * pi * (210 - 60 * t) * t) * 0.5
        whoosh = exp(-14 * t) * (rng.random() * 2 - 1) * 0.25
        samples.append(twang + whoosh)
    _save("arrow", samples)


def write_fire() -> None:
    total = int(RATE * 0.42)
    rng = random.Random(19)
    samples = []
    lp = 0.0
    for i in range(total):
        t = i / RATE
        noise = rng.random() * 2 - 1
        lp = lp * 0.85 + noise * 0.15
        env = min(1.0, t * 35) * exp(-6.5 * t)
        boom = sin(2 * pi * (130 - 50 * t) * t) * exp(-10 * t) * 0.4
        samples.append(env * (lp * 0.7 + boom))
    _save("fire", samples)


def write_shield() -> None:
    total = int(RATE * 0.35)
    samples = []
    for i in range(total):
        t = i / RATE
        env = min(1.0, t * 240) * exp(-11 * t)
        clang = (
            0.45 * sin(2 * pi * 540 * t)
            + 0.30 * sin(2 * pi * 812 * t)
            + 0.25 * sin(2 * pi * 1390 * t)
        )
        samples.append(env * clang * 0.7)
    _save("shield", samples)


def write_boss_roar() -> None:
    """Deep cathedral bell toll + low rumble for Veyr phase shifts & attacks."""
    total = int(RATE * 1.15)
    samples = []
    for i in range(total):
        t = i / RATE
        env = min(1.0, t * 40) * exp(-2.8 * t)
        bell = (
            0.50 * sin(2 * pi * 110 * t)
            + 0.32 * sin(2 * pi * 220 * t)
            + 0.18 * sin(2 * pi * 276 * t)
            + 0.10 * sin(2 * pi * 440 * t)
        )
        samples.append(env * bell * 0.65)
    _save("boss_roar", samples)


if __name__ == "__main__":
    write_chime("hit", [523.25, 783.99, 1046.50])
    write_chime("miss", [233.08, 174.61], duration=0.45)
    write_chime("win", [293.66, 440.00, 587.33, 698.46, 880.00], duration=0.85)
    write_arrow()
    write_fire()
    write_shield()
    write_boss_roar()

