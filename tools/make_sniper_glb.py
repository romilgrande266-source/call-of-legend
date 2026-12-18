#!/usr/bin/env python3
"""Writes models/sniper_<id>.glb for the 10 sniper skins, straight from Python (no Blender needed).

Positions and rotations are already in Godot space, so the files load in res://models/ unchanged.
Blender can open them too (File > Import > glTF 2.0) if you want to edit them there.

Run from the project root:
    python3 tools/make_sniper_glb.py models
"""
import json
import math
import os
import struct
import sys

import numpy as np

PI = math.pi
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "models"

# Receiver width, height, length, barrel length, stock length (same as SHAPES in sniper_models.gd).
SKINS = [
    {"id": "railgun", "glow": "4fc3ff", "body": "2b3440", "shape": (0.060, 0.080, 0.32, 0.80, 0.26), "mag": "box"},
    {"id": "bio_crystal", "glow": "b04dff", "body": "2a2236", "shape": (0.058, 0.080, 0.30, 0.74, 0.28), "mag": "crystal"},
    {"id": "toxic", "glow": "7dff2a", "body": "27331f", "shape": (0.064, 0.090, 0.30, 0.70, 0.24), "mag": "box"},
    {"id": "inferno", "glow": "ff7a1a", "body": "2e2420", "shape": (0.058, 0.076, 0.28, 0.78, 0.26), "mag": "box"},
    {"id": "frost", "glow": "9fe6ff", "body": "d6eefa", "shape": (0.078, 0.098, 0.34, 0.76, 0.30), "mag": "ice"},
    {"id": "laser", "glow": "ff2b2b", "body": "2a2a2e", "shape": (0.046, 0.062, 0.34, 0.86, 0.24), "mag": "box"},
    {"id": "gauss", "glow": "2f8cff", "body": "252b36", "shape": (0.056, 0.074, 0.30, 0.90, 0.26), "mag": "box"},
    {"id": "cyber", "glow": "2de0d0", "body": "1f2c2e", "shape": (0.062, 0.084, 0.30, 0.74, 0.27), "mag": "box"},
    {"id": "void", "glow": "8a2be2", "body": "1d1729", "shape": (0.060, 0.080, 0.29, 0.72, 0.25), "mag": "orb"},
    {"id": "solar", "glow": "ffd24a", "body": "ece6d6", "shape": (0.060, 0.070, 0.31, 0.92, 0.28), "mag": "box"},
]

QI = (0.0, 0.0, 0.0, 1.0)  # identity rotation (quaternion x, y, z, w)


def qx(a):
    return (math.sin(a / 2), 0.0, 0.0, math.cos(a / 2))


def qz(a):
    return (0.0, 0.0, math.sin(a / 2), math.cos(a / 2))


ALONG = qx(PI / 2)  # Y -> Z: cylinders and rings that run along the barrel


def hex_rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# ---------- primitives: lists of (a, b, c, outward_normal) in local space ----------

def _quad(a, b, c, d, n):
    return [(a, b, c, n), (a, c, d, n)]


def t_box(sx, sy, sz):
    half = (sx / 2, sy / 2, sz / 2)
    out = []
    for ax in range(3):
        o1, o2 = [i for i in range(3) if i != ax]
        for s in (-1.0, 1.0):
            n = [0.0, 0.0, 0.0]
            n[ax] = s

            def pt(u, v, ax=ax, s=s, o1=o1, o2=o2):
                p = [0.0, 0.0, 0.0]
                p[ax] = s * half[ax]
                p[o1] = u * half[o1]
                p[o2] = v * half[o2]
                return tuple(p)

            out += _quad(pt(-1, -1), pt(1, -1), pt(1, 1), pt(-1, 1), tuple(n))
    return out


def t_cyl(r, h, seg=16):
    out = []
    for i in range(seg):
        a0 = 2 * PI * i / seg
        a1 = 2 * PI * (i + 1) / seg
        am = (a0 + a1) / 2
        p0 = (r * math.cos(a0), -h / 2, r * math.sin(a0))
        p1 = (r * math.cos(a1), -h / 2, r * math.sin(a1))
        q0 = (p0[0], h / 2, p0[2])
        q1 = (p1[0], h / 2, p1[2])
        out += _quad(p0, p1, q1, q0, (math.cos(am), 0.0, math.sin(am)))
        out.append(((0.0, h / 2, 0.0), q0, q1, (0.0, 1.0, 0.0)))
        out.append(((0.0, -h / 2, 0.0), p1, p0, (0.0, -1.0, 0.0)))
    return out


def t_cone(r, h, seg=4):
    out = []
    apex = (0.0, h / 2, 0.0)
    for i in range(seg):
        a0 = 2 * PI * i / seg
        a1 = 2 * PI * (i + 1) / seg
        am = (a0 + a1) / 2
        p0 = (r * math.cos(a0), -h / 2, r * math.sin(a0))
        p1 = (r * math.cos(a1), -h / 2, r * math.sin(a1))
        out.append((p0, p1, apex, (h * math.cos(am), r, h * math.sin(am))))
        out.append(((0.0, -h / 2, 0.0), p1, p0, (0.0, -1.0, 0.0)))
    return out


def t_torus(major, minor, seg=24, tube=8):
    def P(i, j):
        th = 2 * PI * i / seg
        ph = 2 * PI * j / tube
        n = (math.cos(ph) * math.cos(th), math.sin(ph), math.cos(ph) * math.sin(th))
        r_here = major + minor * math.cos(ph)
        return (r_here * math.cos(th), minor * math.sin(ph), r_here * math.sin(th)), n

    out = []
    for i in range(seg):
        for j in range(tube):
            cs = [P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)]
            n = tuple(sum(c[1][k] for c in cs) / 4 for k in range(3))
            out += _quad(cs[0][0], cs[1][0], cs[2][0], cs[3][0], n)
    return out


def t_sphere(r, seg=12, rings=8):
    def P(i, j):
        th = 2 * PI * i / seg
        ph = PI * j / rings
        n = (math.sin(ph) * math.cos(th), math.cos(ph), math.sin(ph) * math.sin(th))
        return tuple(r * c for c in n), n

    out = []
    for i in range(seg):
        for j in range(rings):
            cs = [P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)]
            n = tuple(sum(c[1][k] for c in cs) / 4 for k in range(3))
            out += _quad(cs[0][0], cs[1][0], cs[2][0], cs[3][0], n)
    return out


def ring(r):
    """A ring like the Godot TorusMesh used for the muzzle halo and the coils: inner 0.7r, outer r."""
    return t_torus(r * 0.85, r * 0.15)


def flat_arrays(tris):
    """Flat-shaded triangles. Each triangle is turned to face its outward normal, so no winding mistakes."""
    pos, nor = [], []
    for a, b, c, nref in tris:
        A = np.array(a, np.float64)
        B = np.array(b, np.float64)
        C = np.array(c, np.float64)
        n = np.cross(B - A, C - A)
        length = np.linalg.norm(n)
        if length < 1e-12:
            continue
        n = n / length
        if np.dot(n, np.array(nref, np.float64)) < 0:
            B, C = C, B
            n = -n
        pos += [A, B, C]
        nor += [n, n, n]
    if not pos:
        return np.zeros((0, 3), np.float32), np.zeros((0, 3), np.float32)
    return np.array(pos, np.float32), np.array(nor, np.float32)


# ---------- minimal glTF 2.0 binary writer ----------

class Gltf:
    def __init__(self):
        self.buf = bytearray()
        self.views = []
        self.acc = []
        self.meshes = []
        self.mats = []
        self.nodes = []

    def _push(self, arr, typ):
        while len(self.buf) % 4:
            self.buf.append(0)
        data = arr.tobytes()
        off = len(self.buf)
        self.buf += data
        self.views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": 34962})
        self.acc.append({
            "bufferView": len(self.views) - 1, "componentType": 5126, "count": len(arr), "type": typ,
            "min": arr.min(axis=0).tolist(), "max": arr.max(axis=0).tolist(),
        })
        return len(self.acc) - 1

    def material(self, rgb, rough, metal, emit=None, strength=0.0):
        m = {"pbrMetallicRoughness": {
            "baseColorFactor": [rgb[0], rgb[1], rgb[2], 1.0],
            "metallicFactor": metal, "roughnessFactor": rough}}
        if emit is not None:
            m["emissiveFactor"] = [emit[0], emit[1], emit[2]]
            m["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": strength}}
        self.mats.append(m)
        return len(self.mats) - 1

    def mesh(self, tris, mat):
        pos, nor = flat_arrays(tris)
        if len(pos) == 0:
            return None
        attrs = {"POSITION": self._push(pos, "VEC3"), "NORMAL": self._push(nor, "VEC3")}
        self.meshes.append({"primitives": [{"attributes": attrs, "material": mat, "mode": 4}]})
        return len(self.meshes) - 1

    def node(self, name, pos=(0.0, 0.0, 0.0), rot=QI, mesh=None, children=()):
        n = {"name": name}
        if any(abs(v) > 1e-9 for v in pos):
            n["translation"] = [float(v) for v in pos]
        if tuple(rot) != QI:
            n["rotation"] = [float(v) for v in rot]
        if mesh is not None:
            n["mesh"] = mesh
        if children:
            n["children"] = list(children)
        self.nodes.append(n)
        return len(self.nodes) - 1

    def save(self, path, root):
        doc = {
            "asset": {"version": "2.0", "generator": "CallOfLegends make_sniper_glb.py"},
            "scene": 0, "scenes": [{"nodes": [root]}],
            "nodes": self.nodes, "meshes": self.meshes, "materials": self.mats,
            "accessors": self.acc, "bufferViews": self.views,
            "buffers": [{"byteLength": len(self.buf)}],
        }
        if any("extensions" in m for m in self.mats):
            doc["extensionsUsed"] = ["KHR_materials_emissive_strength"]
        js = json.dumps(doc, separators=(",", ":")).encode()
        js += b" " * (-len(js) % 4)
        bn = bytes(self.buf)
        bn += b"\x00" * (-len(bn) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bn)))
            f.write(struct.pack("<I4s", len(js), b"JSON"))
            f.write(js)
            f.write(struct.pack("<I4s", len(bn), b"BIN\x00"))
            f.write(bn)


# ---------- one rifle ----------

def build_skin(s, path):
    g = Gltf()
    w, h, l, bar, stk = s["shape"]
    body = hex_rgb(s["body"])
    glow = hex_rgb(s["glow"])
    metal = g.material(body, 0.4, 0.75)
    dark = g.material(tuple(c * 0.65 for c in body), 0.6, 0.3)
    lit = g.material(glow, 0.3, 0.0, emit=glow, strength=2.2)
    glass = g.material(glow, 0.1, 0.0, emit=glow, strength=1.6)
    glove = g.material((0.2, 0.188, 0.165), 0.84, 0.0)
    tip = -0.1 - bar
    rear = -0.02 + l * 0.5
    kids = []

    def part(name, tris, m, pos=(0.0, 0.0, 0.0), rot=QI):
        kids.append(g.node(name, pos, rot, g.mesh(tris, m)))

    # receiver, stock, grip and barrel
    part("Body", t_box(w, h, l), metal, (0.0, 0.04, -0.02))
    part("Stock", t_box(0.05, 0.11, stk), dark, (0.0, 0.02, rear + stk * 0.5))
    part("Cheek", t_box(0.05, 0.022, 0.12), dark, (0.0, 0.082, rear + 0.07))
    part("Grip", t_box(0.04, 0.11, 0.05), dark, (0.0, -0.05, 0.06))
    part("Barrel", t_cyl(0.013, bar), metal, (0.0, 0.045, -0.1 - bar * 0.5), ALONG)
    part("MuzzleBrake", t_cyl(0.018, 0.07), dark, (0.0, 0.045, tip - 0.02), ALONG)

    # scope
    part("MountFront", t_box(0.02, 0.028, 0.05), dark, (0.0, 0.095, -0.12))
    part("MountRear", t_box(0.02, 0.028, 0.05), dark, (0.0, 0.095, 0.02))
    part("Scope", t_cyl(0.024, 0.36), dark, (0.0, 0.13, -0.06), ALONG)
    part("ScopeFrontLens", t_cyl(0.021, 0.012), glass, (0.0, 0.13, -0.245), ALONG)
    part("ScopeRearLens", t_cyl(0.021, 0.012), glass, (0.0, 0.13, 0.125), ALONG)
    part("ScopeTurret", t_cyl(0.008, 0.024), dark, (0.0, 0.158, -0.06))

    # gloved hands
    part("FrontHand", t_box(0.064, 0.062, 0.086), glove, (0.0, -0.03, -0.42))
    part("RearHand", t_box(0.064, 0.062, 0.086), glove, (0.0, -0.06, 0.06))

    # bolt
    kids.append(g.node("Pump", children=[
        g.node("BoltMesh", (0.04, 0.04, -0.1), QI, g.mesh(t_box(0.05, 0.012, 0.012), metal)),
        g.node("BoltKnob", (0.07, 0.04, -0.1), qz(PI / 2), g.mesh(t_cyl(0.01, 0.03), metal)),
    ]))

    # reload prop: a different shape per skin
    if s["mag"] == "crystal":
        mag_tris, mag_mat = t_cone(0.028, 0.1), lit
    elif s["mag"] == "ice":
        mag_tris, mag_mat = t_box(0.034, 0.1, 0.05), g.material((0.8, 0.94, 1.0), 0.08, 0.1)
    elif s["mag"] == "orb":
        mag_tris, mag_mat = t_sphere(0.032), lit
    else:
        mag_tris, mag_mat = t_box(0.034, 0.1, 0.05), lit
    kids.append(g.node("Magazine", children=[
        g.node("MagMesh", (0.0, -0.05, -0.06), QI, g.mesh(mag_tris, mag_mat))]))

    # the part that makes each skin its own rifle
    sid = s["id"]
    if sid == "railgun":
        for side in (-1.0, 1.0):
            part("Coil", t_cyl(0.012, 0.22), lit, (side * 0.04, 0.04, -0.12), ALONG)
            part("BipodLeg", t_box(0.008, 0.1, 0.008), dark, (side * 0.012, -0.08, tip + 0.3))
        part("TopRail", t_box(0.012, 0.012, 0.42), dark, (0.0, 0.1, -0.2))
        part("MuzzleHalo", ring(0.024), lit, (0.0, 0.045, tip), ALONG)
    elif sid == "bio_crystal":
        for i in range(5):
            a = i * 2 * PI / 5
            part("Shard", t_cone(0.012, 0.05), lit, (math.cos(a) * 0.03, 0.13 + math.sin(a) * 0.03, -0.06))
        for side in (-1.0, 1.0):
            part("Vine", t_cyl(0.004, 0.25), lit, (side * (w * 0.5 + 0.004), 0.02, -0.05), ALONG)
        part("StockShard", t_cone(0.012, 0.06), lit, (0.02, 0.1, rear + 0.12))
    elif sid == "toxic":
        part("Canister", t_cyl(0.03, 0.1), lit, (0.0, -0.06, -0.08))
        for z in (-0.22, -0.34, -0.46):
            part("Vent", t_cyl(0.02, 0.03), dark, (0.0, 0.045, z), ALONG)
    elif sid == "inferno":
        for i in range(4):
            part("Fin", t_box(0.05, 0.012, 0.02), lit, (0.0, 0.06, -0.22 - i * 0.1))
        for side in (-1.0, 1.0):
            part("Slit", t_box(0.004, 0.02, 0.18), lit, (side * (w * 0.5 + 0.002), 0.04, -0.05))
    elif sid == "frost":
        ice = g.material((0.85, 0.95, 1.0), 0.08, 0.1)
        part("IceShell", t_box(w * 1.15, h * 1.1, l * 0.8), ice, (0.0, 0.04, -0.05))
        for i in range(4):
            part("Icicle", t_cone(0.008, 0.06), lit, (-0.03 + i * 0.02, -0.02, -0.2 - i * 0.05), qx(PI))
    elif sid == "laser":
        part("Emitter", t_cyl(0.008, 0.06), lit, (0.0, 0.1, -0.2), ALONG)
        beam = g.material(glow, 0.3, 0.0, emit=glow, strength=6.0)
        part("Beam", t_box(0.003, 0.003, 0.5), beam, (0.0, 0.045, tip - 0.25))
    elif sid == "gauss":
        for i in range(4):
            part("Coil", ring(0.02), lit, (0.0, 0.045, -0.3 - i * 0.12), ALONG)
    elif sid == "cyber":
        for side in (-1.0, 1.0):
            part("Plate", t_box(0.006, 0.05, 0.18), lit, (side * (w * 0.5 + 0.002), 0.04, -0.1))
        part("Chip", t_box(0.04, 0.005, 0.1), lit, (0.0, -0.006, -0.08))
    elif sid == "void":
        part("Orb", t_sphere(0.026), lit, (0.0, 0.1, -0.2))
        for i in range(2):
            part("Tendril", ring(0.03), lit, (0.0, 0.04, -0.08 - i * 0.16), ALONG)
    elif sid == "solar":
        gold = g.material((1.0, 0.82, 0.3), 0.25, 1.0, emit=(1.0, 0.82, 0.3), strength=1.8)
        part("GoldRing", ring(0.02), gold, (0.0, 0.045, tip + 0.12), ALONG)
        part("SunCore", t_sphere(0.02), lit, (w * 0.5 + 0.005, 0.04, -0.05))
        for i in range(6):
            a = i * 2 * PI / 6
            part("Crown", t_cyl(0.003, 0.03), gold,
                 (math.cos(a) * 0.02, 0.045 + math.sin(a) * 0.02, tip + 0.02), ALONG)

    root = g.node("GunPivot", children=kids)
    g.save(path, root)


def check(path):
    """Reads the file back and checks the header, the JSON chunk and every buffer view range."""
    data = open(path, "rb").read()
    magic, version, length = struct.unpack("<III", data[:12])
    assert magic == 0x46546C67 and version == 2 and length == len(data), path
    jlen, jtype = struct.unpack("<I4s", data[12:20])
    assert jtype == b"JSON", path
    doc = json.loads(data[20:20 + jlen])
    binlen = struct.unpack("<I4s", data[20 + jlen:28 + jlen])[0]
    for v in doc["bufferViews"]:
        assert v["byteOffset"] + v["byteLength"] <= binlen, path
    return len(doc["nodes"]), len(doc["meshes"])


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for s in SKINS:
        path = os.path.join(OUT_DIR, "sniper_%s.glb" % s["id"])
        build_skin(s, path)
        nodes, meshes = check(path)
        print("wrote %s  (nodes %d, meshes %d, %d bytes)" % (path, nodes, meshes, os.path.getsize(path)))


if __name__ == "__main__":
    main()
