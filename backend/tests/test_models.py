"""Verify generated glTF 2.0 binary (.glb) 3D models for AR combat."""

import json
from pathlib import Path
import struct

import pytest

MODELS_DIR = Path(__file__).resolve().parents[2] / "assets" / "ar" / "models"


@pytest.mark.parametrize(
    "filename,expected_nodes",
    [
        ("veyr_boss.glb", {"VeyrRoot", "Torso", "BellHelm", "EclipseCore", "LeftArm", "RightArm"}),
        ("imp_demon.glb", {"ImpRoot", "ImpBody", "ImpHead", "ImpLeftArm", "ImpRightArm"}),
        ("eclipse_bow.glb", {"BowRoot", "BowBody", "ArrowNode"}),
    ],
)
def test_glb_structure(filename, expected_nodes):
    path = MODELS_DIR / filename
    assert path.is_file()
    raw = path.read_bytes()
    magic, version, total_len = struct.unpack("<III", raw[:12])
    assert magic == 0x46546C67  # "glTF"
    assert version == 2
    assert total_len == len(raw)

    j_len, j_type = struct.unpack("<II", raw[12:20])
    assert j_type == 0x4E4F534A  # "JSON"
    gltf = json.loads(raw[20 : 20 + j_len].decode("utf-8"))
    node_names = {n["name"] for n in gltf["nodes"]}
    assert expected_nodes <= node_names
    assert len(gltf["meshes"]) >= 1
    assert len(gltf["materials"]) >= 1

    b_off = 20 + j_len
    b_len, b_type = struct.unpack("<II", raw[b_off : b_off + 8])
    assert b_type == 0x004E4942  # "BIN\0"
    assert b_off + 8 + b_len == total_len
