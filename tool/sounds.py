"""Trois motifs courts, synthétisés sans ressources externes."""

from math import exp, pi, sin
from pathlib import Path
from struct import pack
import wave

RATE = 44100


def write(name, melody):
    with wave.open(str(Path(__file__).parents[1] / "sounds" / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "NONE"))
        samples = bytearray()
        for frame in range(int(RATE * (len(melody) * .095 + .45))):
            sample = 0
            for j, freq in enumerate(melody):
                t = frame / RATE - j * .095
                if t >= 0:
                    phase = 2 * pi * freq * t
                    sample += min(1, t * 120) * exp(-10 * t) * (sin(phase) + .15 * sin(2 * phase))
            samples += pack("<h", round(11500 * sample))
        out.writeframes(samples)


write("hit", [659.25, 987.77, 1318.51])
write("miss", [349.23, 261.63])
write("win", [523.25, 659.25, 783.99, 987.77, 1567.98])
