"""Generate mobile-optimized binary glTF 2.0 (.glb) 3D models for Elden Ring Mobile AR.

Builds articulated PBR 3D meshes in assets/ar/models/:
- veyr_boss.glb: Veyr, the Hollow Bell (cathedral bell helm, chained bronze gauntlets,
  solar eclipse chest core, tattered dark cloak, gothic greaves).
- imp_demon.glb: Ash Imp minion (horned gargoyle demon with glowing eyes & claws).
- eclipse_bow.glb: First-person dark bronze recurve bow with radiant golden arrow.
"""

from __future__ import annotations

import json
import math
import struct
from pathlib import Path
from typing import Any

import numpy as np


ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "ar" / "models"


class MeshBuilder:
    """Collects triangle soup and computes smooth or faceted normals for glTF export."""

    def __init__(self) -> None:
        self.positions: list[list[float]] = []
        self.normals: list[list[float]] = []
        self.uvs: list[list[float]] = []
        self.indices: list[int] = []

    def add_mesh(
        self,
        verts: np.ndarray,
        tris: np.ndarray,
        uvs: np.ndarray | None = None,
        transform: np.ndarray | None = None,
    ) -> None:
        if len(verts) == 0 or len(tris) == 0:
            return
        v = np.asarray(verts, dtype=np.float32)
        t = np.asarray(tris, dtype=np.uint32)
        if transform is not None:
            m = np.asarray(transform, dtype=np.float32)
            ones = np.ones((len(v), 1), dtype=np.float32)
            v = (np.hstack([v, ones]) @ m.T)[:, :3]
        n = np.zeros_like(v)
        v0 = v[t[:, 0]]
        v1 = v[t[:, 1]]
        v2 = v[t[:, 2]]
        fn = np.cross(v1 - v0, v2 - v0)
        np.add.at(n, t[:, 0], fn)
        np.add.at(n, t[:, 1], fn)
        np.add.at(n, t[:, 2], fn)
        lens = np.linalg.norm(n, axis=1, keepdims=True)
        n = np.divide(n, np.maximum(lens, 1e-6))

        if uvs is None:
            uv = np.column_stack([v[:, 0] * 0.5 + 0.5, v[:, 1] * 0.5 + 0.5]).astype(np.float32)
        else:
            uv = np.asarray(uvs, dtype=np.float32)

        offset = len(self.positions)
        self.positions.extend(v.tolist())
        self.normals.extend(n.tolist())
        self.uvs.extend(uv.tolist())
        self.indices.extend((t + offset).ravel().tolist())


def mat_trs(
    pos: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_xyz: tuple[float, float, float] = (0.0, 0.0, 0.0),
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> np.ndarray:
    rx, ry, rz = rot_xyz
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    mx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], dtype=np.float32)
    my = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], dtype=np.float32)
    mz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], dtype=np.float32)
    r = mz @ my @ mx
    m = np.eye(4, dtype=np.float32)
    m[:3, :3] = r * np.asarray(scale, dtype=np.float32)[None, :]
    m[:3, 3] = np.asarray(pos, dtype=np.float32)
    return m


def make_lathe(
    profile: list[tuple[float, float]],
    segments: int = 24,
    angle_span: float = math.tau,
    angle_offset: float = 0.0,
    wobble: float = 0.0,
    close_loop: bool = True,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rings = len(profile)
    cols = segments + (0 if close_loop and angle_span >= math.tau - 1e-5 else 1)
    verts = []
    uvs = []
    for i, (r, y) in enumerate(profile):
        v_coord = i / max(1, rings - 1)
        for j in range(cols):
            u_coord = j / max(1, segments)
            a = angle_offset + u_coord * angle_span
            rad = max(0.001, r + wobble * math.sin(a * 6 + i * 1.1))
            verts.append([rad * math.cos(a), y, rad * math.sin(a)])
            uvs.append([u_coord, v_coord])
    tris = []
    for i in range(rings - 1):
        for j in range(segments):
            j_next = (j + 1) % cols if cols == segments else j + 1
            a = i * cols + j
            b = (i + 1) * cols + j
            c = (i + 1) * cols + j_next
            d = i * cols + j_next
            tris.append([a, b, c])
            tris.append([a, c, d])
    return np.array(verts, dtype=np.float32), np.array(tris, dtype=np.uint32), np.array(uvs, dtype=np.float32)


def make_sphere(rx: float, ry: float, rz: float, seg_u: int = 16, seg_v: int = 12) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    verts = []
    uvs = []
    for i in range(seg_v + 1):
        v = i / seg_v
        phi = v * math.pi
        for j in range(seg_u + 1):
            u = j / seg_u
            theta = u * math.tau
            x = -rx * math.cos(theta) * math.sin(phi)
            y = ry * math.cos(phi)
            z = rz * math.sin(theta) * math.sin(phi)
            verts.append([x, y, z])
            uvs.append([u, v])
    tris = []
    stride = seg_u + 1
    for i in range(seg_v):
        for j in range(seg_u):
            a = i * stride + j
            b = (i + 1) * stride + j
            c = (i + 1) * stride + (j + 1)
            d = i * stride + (j + 1)
            if i != 0:
                tris.append([a, b, d])
            if i != seg_v - 1:
                tris.append([b, c, d])
    return np.array(verts, dtype=np.float32), np.array(tris, dtype=np.uint32), np.array(uvs, dtype=np.float32)


def make_box(sx: float, sy: float, sz: float) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    faces = [
        ([(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)]),
        ([(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)]),
        ([(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)]),
        ([(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)]),
        ([(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)]),
        ([(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)]),
    ]
    verts, uvs, tris = [], [], []
    for k, quad in enumerate(faces):
        base = k * 4
        verts.extend(quad)
        uvs.extend([(0, 0), (1, 0), (1, 1), (0, 1)])
        tris.extend([[base, base + 1, base + 2], [base, base + 2, base + 3]])
    return np.array(verts, dtype=np.float32), np.array(tris, dtype=np.uint32), np.array(uvs, dtype=np.float32)


def make_cylinder(r_bot: float, r_top: float, height: float, seg: int = 16, cap: bool = True) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    v, t, uv = make_lathe([(r_bot, -height / 2), (r_top, height / 2)], segments=seg)
    if not cap:
        return v, t, uv
    vl, tl, uvl = list(v), list(t), list(uv)
    if r_bot > 1e-4:
        bi = len(vl)
        vl.append([0.0, -height / 2, 0.0])
        uvl.append([0.5, 0.5])
        for j in range(seg):
            tl.append([bi, (j + 1) % seg, j])
    if r_top > 1e-4:
        ti = len(vl)
        vl.append([0.0, height / 2, 0.0])
        uvl.append([0.5, 0.5])
        for j in range(seg):
            tl.append([ti, seg + j, seg + (j + 1) % seg])
    return np.array(vl, dtype=np.float32), np.array(tl, dtype=np.uint32), np.array(uvl, dtype=np.float32)


def make_torus(major: float, minor: float, seg_u: int = 24, seg_v: int = 10) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    verts, uvs, tris = [], [], []
    for i in range(seg_u + 1):
        u = i / seg_u
        a = u * math.tau
        ca, sa = math.cos(a), math.sin(a)
        for j in range(seg_v + 1):
            v = j / seg_v
            b = v * math.tau
            r = major + minor * math.cos(b)
            verts.append([r * ca, minor * math.sin(b), r * sa])
            uvs.append([u, v])
    stride = seg_v + 1
    for i in range(seg_u):
        for j in range(seg_v):
            a = i * stride + j
            b = (i + 1) * stride + j
            c = (i + 1) * stride + (j + 1)
            d = i * stride + (j + 1)
            tris.extend([[a, b, c], [a, c, d]])
    return np.array(verts, dtype=np.float32), np.array(tris, dtype=np.uint32), np.array(uvs, dtype=np.float32)


def make_tattered_shroud(radius: float, length: float, strips: int = 12) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Jagged draped cloth panels radiating downward like Souls boss tattered robes."""
    verts, uvs, tris = [], [], []
    rows = 6
    for s in range(strips):
        ang0 = (s / strips) * math.tau
        span = (math.tau / strips) * 0.88
        base = len(verts)
        for r in range(rows):
            t = r / (rows - 1)
            y = -t * length * (0.72 + 0.28 * ((s * 37) % 5) / 4.0)
            rad = radius + t * 0.28 + 0.04 * math.sin(t * 5.0 + s)
            taper = 1.0 - 0.55 * (t ** 1.4)
            for c in range(3):
                u = c / 2.0
                ang = ang0 + (u - 0.5) * span * taper
                verts.append([rad * math.cos(ang), y, rad * math.sin(ang)])
                uvs.append([u, t])
        for r in range(rows - 1):
            for c in range(2):
                a = base + r * 3 + c
                b = base + (r + 1) * 3 + c
                d = base + (r + 1) * 3 + c + 1
                e = base + r * 3 + c + 1
                tris.extend([[a, b, d], [a, d, e]])
    return np.array(verts, dtype=np.float32), np.array(tris, dtype=np.uint32), np.array(uvs, dtype=np.float32)


class GltfAssembler:
    """Packs named MeshBuilder primitives, materials, and articulated nodes into .glb."""

    def __init__(self) -> None:
        self.materials: list[dict[str, Any]] = []
        self.meshes: list[dict[str, Any]] = []
        self.nodes: list[dict[str, Any]] = []
        self.accessors: list[dict[str, Any]] = []
        self.buffer_views: list[dict[str, Any]] = []
        self.blob = bytearray()

    def add_material(
        self,
        name: str,
        color: tuple[float, float, float, float],
        metallic: float = 0.0,
        roughness: float = 0.7,
        emissive: tuple[float, float, float] = (0.0, 0.0, 0.0),
        double_sided: bool = False,
    ) -> int:
        mat: dict[str, Any] = {
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": list(color),
                "metallicFactor": metallic,
                "roughnessFactor": roughness,
            },
        }
        if any(e > 0 for e in emissive):
            mat["emissiveFactor"] = list(emissive)
        if double_sided:
            mat["doubleSided"] = True
        idx = len(self.materials)
        self.materials.append(mat)
        return idx

    def _push_bytes(self, data: bytes, target: int) -> int:
        while len(self.blob) % 4 != 0:
            self.blob.append(0)
        offset = len(self.blob)
        self.blob.extend(data)
        view_idx = len(self.buffer_views)
        self.buffer_views.append({
            "buffer": 0,
            "byteOffset": offset,
            "byteLength": len(data),
            "target": target,
        })
        return view_idx

    def add_mesh_parts(self, name: str, parts: list[tuple[MeshBuilder, int]]) -> int:
        primitives = []
        for builder, mat_idx in parts:
            if not builder.indices:
                continue
            pos = np.array(builder.positions, dtype=np.float32)
            nrm = np.array(builder.normals, dtype=np.float32)
            uv = np.array(builder.uvs, dtype=np.float32)
            idx = np.array(builder.indices, dtype=np.uint32)

            v_pos = self._push_bytes(pos.tobytes(), 34962)
            v_nrm = self._push_bytes(nrm.tobytes(), 34962)
            v_uv = self._push_bytes(uv.tobytes(), 34962)
            v_idx = self._push_bytes(idx.tobytes(), 34963)

            a_pos = len(self.accessors)
            self.accessors.append({
                "bufferView": v_pos, "componentType": 5126, "count": len(pos),
                "type": "VEC3",
                "min": pos.min(axis=0).tolist(), "max": pos.max(axis=0).tolist(),
            })
            a_nrm = len(self.accessors)
            self.accessors.append({
                "bufferView": v_nrm, "componentType": 5126, "count": len(nrm), "type": "VEC3",
            })
            a_uv = len(self.accessors)
            self.accessors.append({
                "bufferView": v_uv, "componentType": 5126, "count": len(uv), "type": "VEC2",
            })
            a_idx = len(self.accessors)
            self.accessors.append({
                "bufferView": v_idx, "componentType": 5125, "count": len(idx), "type": "SCALAR",
            })
            primitives.append({
                "attributes": {"POSITION": a_pos, "NORMAL": a_nrm, "TEXCOORD_0": a_uv},
                "indices": a_idx,
                "material": mat_idx,
            })
        mesh_idx = len(self.meshes)
        self.meshes.append({"name": name, "primitives": primitives})
        return mesh_idx

    def add_node(
        self,
        name: str,
        mesh_idx: int | None = None,
        translation: tuple[float, float, float] = (0.0, 0.0, 0.0),
        rotation: tuple[float, float, float, float] | None = None,
        children: list[int] | None = None,
    ) -> int:
        node: dict[str, Any] = {"name": name, "translation": list(translation)}
        if rotation is not None:
            node["rotation"] = list(rotation)
        if mesh_idx is not None:
            node["mesh"] = mesh_idx
        if children:
            node["children"] = children
        idx = len(self.nodes)
        self.nodes.append(node)
        return idx

    def write_glb(self, path: Path, root_nodes: list[int]) -> None:
        while len(self.blob) % 4 != 0:
            self.blob.append(0)
        gltf = {
            "asset": {"version": "2.0", "generator": "EldenRingMobile-Builder"},
            "scene": 0,
            "scenes": [{"nodes": root_nodes}],
            "nodes": self.nodes,
            "meshes": self.meshes,
            "materials": self.materials,
            "accessors": self.accessors,
            "bufferViews": self.buffer_views,
            "buffers": [{"byteLength": len(self.blob)}],
        }
        json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(json_bytes) % 4 != 0:
            json_bytes += b" "

        total_len = 12 + 8 + len(json_bytes) + 8 + len(self.blob)
        header = struct.pack("<III", 0x46546C67, 2, total_len)
        j_chunk = struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
        b_chunk = struct.pack("<II", len(self.blob), 0x004E4942) + bytes(self.blob)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(header + j_chunk + b_chunk)


def add_chain_links(builder: MeshBuilder, count: int, start: tuple[float, float, float], step: tuple[float, float, float]) -> None:
    torus = make_torus(0.055, 0.016, seg_u=14, seg_v=7)
    for i in range(count):
        pos = (start[0] + step[0] * i, start[1] + step[1] * i, start[2] + step[2] * i)
        rot = (math.pi / 2, (i % 2) * (math.pi / 2), 0.15)
        builder.add_mesh(*torus, transform=mat_trs(pos=pos, rot_xyz=rot))


def build_veyr_boss(out_path: Path) -> None:
    """Veyr, the Hollow Bell: massive cathedral bell helm, bronze armor, solar eclipse chest."""
    g = GltfAssembler()
    m_bronze = g.add_material("WeatheredBronze", (0.43, 0.34, 0.21, 1.0), metallic=0.82, roughness=0.44)
    m_dark_iron = g.add_material("DarkIron", (0.14, 0.13, 0.14, 1.0), metallic=0.88, roughness=0.52)
    m_cloak = g.add_material("TatteredShroud", (0.07, 0.065, 0.075, 1.0), metallic=0.05, roughness=0.92, double_sided=True)
    m_void = g.add_material("HollowVoid", (0.015, 0.012, 0.015, 1.0), metallic=0.0, roughness=1.0)
    m_eclipse = g.add_material("SolarEclipseCorona", (1.0, 0.72, 0.24, 1.0), metallic=0.2, roughness=0.2, emissive=(1.0, 0.56, 0.12))
    m_eye = g.add_material("EmberEye", (1.0, 0.42, 0.08, 1.0), metallic=0.0, roughness=0.1, emissive=(1.0, 0.48, 0.06))

    # 1. Cathedral Bell Helm (open silhouette + deep shadow + glowing ember eyes + front crack rib)
    bell_bronze = MeshBuilder()
    bell_void = MeshBuilder()
    bell_eyes = MeshBuilder()
    bell_profile = [
        (0.46, -0.34), (0.44, -0.27), (0.37, -0.21), (0.32, -0.05),
        (0.28, 0.16), (0.24, 0.36), (0.18, 0.49), (0.07, 0.56), (0.02, 0.62),
    ]
    bell_bronze.add_mesh(*make_lathe(bell_profile, segments=28, wobble=0.004))
    # Engraved cathedral bands around bell
    for y, r in [(-0.22, 0.41), (0.05, 0.31), (0.29, 0.26)]:
        bell_bronze.add_mesh(*make_torus(r, 0.022, seg_u=28, seg_v=8), transform=mat_trs((0, y, 0)))
    # Top bell crown yoke & hook
    bell_bronze.add_mesh(*make_box(0.22, 0.12, 0.12), transform=mat_trs((0, 0.64, 0)))
    bell_bronze.add_mesh(*make_torus(0.08, 0.022, seg_u=16, seg_v=6), transform=mat_trs((0, 0.74, 0), (math.pi / 2, 0, 0)))
    # Crack ridge + tattered chains dangling from the bell crown
    bell_void.add_mesh(*make_box(0.032, 0.44, 0.09), transform=mat_trs((0.02, -0.04, 0.33), (0.18, 0, 0.12)))
    bell_void.add_mesh(*make_cylinder(0.31, 0.15, 0.45, seg=18), transform=mat_trs((0, -0.14, 0)))
    # Glowing ember eyes peeking from inside the dark bell shadow
    for sx in (-0.085, 0.085):
        bell_eyes.add_mesh(*make_sphere(0.032, 0.022, 0.032, 10, 8), transform=mat_trs((sx, -0.25, 0.25)))
    m_helm = g.add_mesh_parts("BellHelm", [(bell_bronze, m_bronze), (bell_void, m_void), (bell_eyes, m_eye)])

    # 2. Torso + Ragged Cloak + Solar Eclipse Core
    torso_iron = MeshBuilder()
    torso_cloak = MeshBuilder()
    torso_bronze = MeshBuilder()
    torso_iron.add_mesh(*make_cylinder(0.36, 0.48, 0.88, seg=18), transform=mat_trs((0, 0.18, 0)))
    for sx in (-0.48, 0.48):
        torso_bronze.add_mesh(*make_sphere(0.26, 0.21, 0.24, 14, 10), transform=mat_trs((sx, 0.56, 0.02), (0, 0, -sx * 0.4)))
        torso_iron.add_mesh(*make_torus(0.24, 0.03, seg_u=18, seg_v=6), transform=mat_trs((sx, 0.55, 0.02), (0.3, 0, -sx * 0.5)))
    torso_cloak.add_mesh(*make_tattered_shroud(0.49, 1.38, strips=14), transform=mat_trs((0, 0.58, -0.04)))
    add_chain_links(torso_iron, 7, (-0.36, 0.46, 0.28), (0.04, -0.09, 0.01))
    add_chain_links(torso_iron, 7, (0.36, 0.46, 0.28), (-0.04, -0.09, 0.01))
    m_torso = g.add_mesh_parts("Torso", [(torso_iron, m_dark_iron), (torso_bronze, m_bronze), (torso_cloak, m_cloak)])

    # Solar Eclipse Weakpoint Core
    ec_void = MeshBuilder()
    ec_corona = MeshBuilder()
    ec_void.add_mesh(*make_sphere(0.18, 0.18, 0.07, 18, 12))
    ec_corona.add_mesh(*make_torus(0.20, 0.028, seg_u=32, seg_v=10), transform=mat_trs((0, 0, 0), (math.pi / 2, 0, 0)))
    ec_corona.add_mesh(*make_torus(0.24, 0.012, seg_u=32, seg_v=8), transform=mat_trs((0, 0, 0), (math.pi / 2, 0, 0)))
    for k in range(8):
        ang = k * math.pi / 4
        ec_corona.add_mesh(*make_cylinder(0.025, 0.002, 0.16, seg=6), transform=mat_trs((0.26 * math.cos(ang), 0.26 * math.sin(ang), 0), (0, 0, ang - math.pi / 2)))
    m_eclipse_core = g.add_mesh_parts("EclipseCore", [(ec_void, m_void), (ec_corona, m_eclipse)])

    # 3. Left & Right Heavy Chained Gauntlets / Arms
    def make_arm(side: float) -> int:
        arm_b = MeshBuilder()
        arm_i = MeshBuilder()
        arm_b.add_mesh(*make_cylinder(0.14, 0.16, 0.56, seg=12), transform=mat_trs((0, -0.28, 0)))
        arm_b.add_mesh(*make_cylinder(0.17, 0.14, 0.54, seg=12), transform=mat_trs((0, -0.80, 0.14), (0.45, 0, 0)))
        # Heavy gauntleted fist & 4 gothic claws
        arm_i.add_mesh(*make_box(0.22, 0.18, 0.24), transform=mat_trs((0, -1.08, 0.28), (0.45, 0, 0)))
        for c in range(4):
            cx = (c - 1.5) * 0.048
            arm_i.add_mesh(*make_cylinder(0.02, 0.004, 0.22, seg=6), transform=mat_trs((cx, -1.21, 0.36), (0.7, 0, 0)))
        add_chain_links(arm_i, 6, (0, -0.78, 0.16), (side * 0.02, -0.09, -0.03))
        return g.add_mesh_parts(f"Arm_{'L' if side < 0 else 'R'}", [(arm_b, m_bronze), (arm_i, m_dark_iron)])

    m_arm_l = make_arm(-1.0)
    m_arm_r = make_arm(1.0)

    # 4. Left & Right Armored Greaves
    def make_leg() -> int:
        leg_b = MeshBuilder()
        leg_i = MeshBuilder()
        leg_i.add_mesh(*make_cylinder(0.18, 0.21, 0.52, seg=12), transform=mat_trs((0, -0.26, 0)))
        leg_b.add_mesh(*make_cylinder(0.16, 0.19, 0.54, seg=12), transform=mat_trs((0, -0.78, 0)))
        # Gothic cross knee plate
        leg_b.add_mesh(*make_box(0.22, 0.22, 0.08), transform=mat_trs((0, -0.52, 0.18)))
        leg_i.add_mesh(*make_box(0.04, 0.18, 0.03), transform=mat_trs((0, -0.52, 0.22)))
        leg_i.add_mesh(*make_box(0.14, 0.04, 0.03), transform=mat_trs((0, -0.50, 0.22)))
        # Sabaton
        leg_b.add_mesh(*make_box(0.24, 0.14, 0.38), transform=mat_trs((0, -1.04, 0.08)))
        return g.add_mesh_parts("Leg", [(leg_b, m_bronze), (leg_i, m_dark_iron)])

    m_leg = make_leg()

    # Assemble Node Hierarchy
    n_eclipse = g.add_node("EclipseCore", m_eclipse_core, translation=(0.0, 0.24, 0.44))
    n_helm = g.add_node("BellHelm", m_helm, translation=(0.0, 0.96, 0.04))
    n_arm_l = g.add_node("LeftArm", m_arm_l, translation=(-0.62, 0.54, 0.02))
    n_arm_r = g.add_node("RightArm", m_arm_r, translation=(0.62, 0.54, 0.02))
    n_torso = g.add_node("Torso", m_torso, translation=(0.0, 1.15, 0.0), children=[n_helm, n_eclipse, n_arm_l, n_arm_r])
    n_leg_l = g.add_node("LeftLeg", m_leg, translation=(-0.27, 1.10, 0.0))
    n_leg_r = g.add_node("RightLeg", m_leg, translation=(0.27, 1.10, 0.0))
    n_root = g.add_node("VeyrRoot", translation=(0.0, 0.0, 0.0), children=[n_torso, n_leg_l, n_leg_r])

    g.write_glb(out_path, [n_root])


def build_imp_demon(out_path: Path) -> None:
    """Ash Imp: crouched obsidian gargoyle demon with glowing ember eyes & curved horns."""
    g = GltfAssembler()
    m_stone = g.add_material("ObsidianHide", (0.13, 0.12, 0.14, 1.0), metallic=0.25, roughness=0.76)
    m_bone = g.add_material("CharredHorn", (0.28, 0.24, 0.19, 1.0), metallic=0.1, roughness=0.65)
    m_eye = g.add_material("ImpEmberEye", (1.0, 0.56, 0.12, 1.0), metallic=0.0, roughness=0.1, emissive=(1.0, 0.45, 0.05))

    body_b = MeshBuilder()
    body_b.add_mesh(*make_sphere(0.20, 0.24, 0.17, 12, 10), transform=mat_trs((0, 0.22, 0), (0.35, 0, 0)))
    for k in range(4):
        body_b.add_mesh(*make_cylinder(0.03, 0.003, 0.13, seg=6), transform=mat_trs((0, 0.34 - k * 0.09, -0.15), (-0.9, 0, 0)))
    m_body = g.add_mesh_parts("ImpBody", [(body_b, m_stone)])

    head_s = MeshBuilder()
    head_horn = MeshBuilder()
    head_eye = MeshBuilder()
    head_s.add_mesh(*make_sphere(0.15, 0.14, 0.16, 12, 10))
    for sx in (-1.0, 1.0):
        # Long goblin/imp pointed ears + curved horns
        head_s.add_mesh(*make_cylinder(0.04, 0.004, 0.22, seg=6), transform=mat_trs((sx * 0.17, 0.04, -0.02), (0, 0, -sx * 1.1)))
        head_horn.add_mesh(*make_cylinder(0.035, 0.005, 0.19, seg=8), transform=mat_trs((sx * 0.08, 0.15, 0.02), (-0.4, 0, -sx * 0.3)))
        head_eye.add_mesh(*make_sphere(0.024, 0.018, 0.02, 8, 6), transform=mat_trs((sx * 0.055, 0.02, 0.14)))
    m_head = g.add_mesh_parts("ImpHead", [(head_s, m_stone), (head_horn, m_bone), (head_eye, m_eye)])

    claw = MeshBuilder()
    claw.add_mesh(*make_cylinder(0.05, 0.04, 0.32, seg=8), transform=mat_trs((0, -0.16, 0.06), (0.5, 0, 0)))
    claw.add_mesh(*make_cylinder(0.018, 0.002, 0.12, seg=6), transform=mat_trs((0, -0.34, 0.16), (0.9, 0, 0)))
    m_arm = g.add_mesh_parts("ImpArm", [(claw, m_stone)])

    n_head = g.add_node("ImpHead", m_head, translation=(0.0, 0.45, 0.12))
    n_arm_l = g.add_node("ImpLeftArm", m_arm, translation=(-0.21, 0.31, 0.08))
    n_arm_r = g.add_node("ImpRightArm", m_arm, translation=(0.21, 0.31, 0.08))
    n_body = g.add_node("ImpBody", m_body, translation=(0.0, 0.18, 0.0), children=[n_head, n_arm_l, n_arm_r])
    n_root = g.add_node("ImpRoot", translation=(0.0, 0.0, 0.0), children=[n_body])
    g.write_glb(out_path, [n_root])


def build_eclipse_bow(out_path: Path) -> None:
    """First-person dark bronze recurve bow & radiant golden arrow."""
    g = GltfAssembler()
    m_wood = g.add_material("DarkBronzeBow", (0.18, 0.14, 0.11, 1.0), metallic=0.65, roughness=0.42)
    m_gold = g.add_material("GoldenRuneTrim", (0.88, 0.68, 0.25, 1.0), metallic=0.9, roughness=0.25)
    m_arrow = g.add_material("RadiantArrow", (1.0, 0.85, 0.42, 1.0), metallic=0.3, roughness=0.2, emissive=(1.0, 0.72, 0.22))

    bow_limb = MeshBuilder()
    bow_trim = MeshBuilder()
    pts = 16
    for i in range(pts):
        t0 = -1.0 + 2.0 * (i / pts)
        t1 = -1.0 + 2.0 * ((i + 1) / pts)
        y0, z0 = t0 * 0.52, -0.22 * (t0 ** 2)
        y1, z1 = t1 * 0.52, -0.22 * (t1 ** 2)
        mid = (0.0, (y0 + y1) / 2, (z0 + z1) / 2)
        dy, dz = y1 - y0, z1 - z0
        seg_len = math.hypot(dy, dz)
        ang = math.atan2(dz, dy)
        r = 0.022 - 0.01 * abs(t0)
        bow_limb.add_mesh(*make_cylinder(r, r, seg_len * 1.08, seg=8), transform=mat_trs(mid, (-ang, 0, 0)))
    bow_trim.add_mesh(*make_cylinder(0.028, 0.028, 0.18, seg=10), transform=mat_trs((0, 0, 0.01)))
    m_bow = g.add_mesh_parts("Bow", [(bow_limb, m_wood), (bow_trim, m_gold)])

    arr = MeshBuilder()
    arr.add_mesh(*make_cylinder(0.008, 0.008, 0.72, seg=8), transform=mat_trs((0, 0, -0.18), (math.pi / 2, 0, 0)))
    arr.add_mesh(*make_cylinder(0.032, 0.002, 0.12, seg=6), transform=mat_trs((0, 0, -0.58), (-math.pi / 2, 0, 0)))
    m_arr = g.add_mesh_parts("Arrow", [(arr, m_arrow)])

    n_bow = g.add_node("BowBody", m_bow, translation=(0.0, 0.0, 0.0))
    n_arr = g.add_node("ArrowNode", m_arr, translation=(0.0, 0.0, 0.0))
    n_root = g.add_node("BowRoot", translation=(0.0, 0.0, 0.0), children=[n_bow, n_arr])
    g.write_glb(out_path, [n_root])


def main() -> None:
    build_veyr_boss(OUT_DIR / "veyr_boss.glb")
    build_imp_demon(OUT_DIR / "imp_demon.glb")
    build_eclipse_bow(OUT_DIR / "eclipse_bow.glb")
    for name in ("veyr_boss.glb", "imp_demon.glb", "eclipse_bow.glb"):
        size = (OUT_DIR / name).stat().st_size
        print(f"Generated {name}: {size} bytes")


if __name__ == "__main__":
    main()
