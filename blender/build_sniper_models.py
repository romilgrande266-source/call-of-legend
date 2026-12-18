"""
Call of Legends: builds the 10 sniper skins as separate 3D rifles in Blender and exports each as a .glb.

Run in Blender 3.6 or newer, either:
  - Scripting tab > New > paste this file > set OUT_DIR below > Run Script
  - or from a terminal: blender --background --python build_sniper_models.py

Coordinates: every position is written in Godot's space (x right, y up, -z forward, muzzle at -z), the same
numbers used in scripts/sniper_models.gd. G() converts them to Blender's Z-up space, so the barrel ends up
along Blender +Y, and the glTF exporter turns it into -Z for Godot.

Node names (GunPivot, Magazine/MagMesh, Pump/BoltMesh, Muzzle) match what WeaponRig expects.
"""
import bpy
import math
import os
from mathutils import Vector

OUT_DIR = os.path.join(os.path.expanduser("~"), "CallOfLegends", "models")  # <- set to your project's models folder

PI = math.pi
ALONG = (PI / 2, 0.0, 0.0)  # cylinders and rings that run along the barrel

# Receiver width, height, length, barrel length, stock length (same as SHAPES in sniper_models.gd).
SKINS = [
    {"id": "railgun", "glow": "4fc3ff", "body": "2b3440", "core": "e6f7ff", "shape": (0.060, 0.080, 0.32, 0.80, 0.26), "mag": "box"},
    {"id": "bio_crystal", "glow": "b04dff", "body": "2a2236", "core": "f1d9ff", "shape": (0.058, 0.080, 0.30, 0.74, 0.28), "mag": "crystal"},
    {"id": "toxic", "glow": "7dff2a", "body": "27331f", "core": "eaffd0", "shape": (0.064, 0.090, 0.30, 0.70, 0.24), "mag": "box"},
    {"id": "inferno", "glow": "ff7a1a", "body": "2e2420", "core": "fff0c2", "shape": (0.058, 0.076, 0.28, 0.78, 0.26), "mag": "box"},
    {"id": "frost", "glow": "9fe6ff", "body": "d6eefa", "core": "f2fbff", "shape": (0.078, 0.098, 0.34, 0.76, 0.30), "mag": "ice"},
    {"id": "laser", "glow": "ff2b2b", "body": "2a2a2e", "core": "ffd6d6", "shape": (0.046, 0.062, 0.34, 0.86, 0.24), "mag": "box"},
    {"id": "gauss", "glow": "2f8cff", "body": "252b36", "core": "dbeaff", "shape": (0.056, 0.074, 0.30, 0.90, 0.26), "mag": "box"},
    {"id": "cyber", "glow": "2de0d0", "body": "1f2c2e", "core": "d5fff9", "shape": (0.062, 0.084, 0.30, 0.74, 0.27), "mag": "box"},
    {"id": "void", "glow": "8a2be2", "body": "1d1729", "core": "ead6ff", "shape": (0.060, 0.080, 0.29, 0.72, 0.25), "mag": "orb"},
    {"id": "solar", "glow": "ffd24a", "body": "ece6d6", "core": "fff6d0", "shape": (0.060, 0.070, 0.31, 0.92, 0.28), "mag": "box"},
]


def G(x, y, z):
    """Godot-space point to Blender space (Godot -z forward becomes Blender +y)."""
    return Vector((x, -z, y))


def hex_rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def _set(node, names, value):
    for n in names:
        if n in node.inputs:
            node.inputs[n].default_value = value
            return


def mat(name, rgb, rough=0.4, metal=0.7, emit=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    _set(bsdf, ["Base Color"], (*rgb, 1.0))
    _set(bsdf, ["Roughness"], rough)
    _set(bsdf, ["Metallic"], metal)
    if emit is not None:
        _set(bsdf, ["Emission Color", "Emission"], (*emit, 1.0))
        _set(bsdf, ["Emission Strength"], strength)
    return m


def _finish(obj, parent, material, bevel):
    obj.data.update()
    obj.data.materials.append(material)
    if bevel > 0.0:
        b = obj.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
    obj.parent = parent
    return obj


def box(name, size, pos, m, parent, bevel=0.0015):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=G(*pos))
    o = bpy.context.active_object
    o.name = name
    sx, sy, sz = size
    for v in o.data.vertices:  # Godot height is Blender Z, Godot length is Blender Y
        v.co = Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    return _finish(o, parent, m, min(bevel, min(size) * 0.25))


def cyl(name, r, h, pos, m, parent, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=h, location=G(*pos), rotation=rot)
    o = bpy.context.active_object
    o.name = name
    return _finish(o, parent, m, 0.0)


def cone(name, r, h, pos, m, parent, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=r, radius2=0.0, depth=h, location=G(*pos), rotation=rot)
    o = bpy.context.active_object
    o.name = name
    return _finish(o, parent, m, 0.0)


def ring(name, r, pos, m, parent):
    bpy.ops.mesh.primitive_torus_add(major_radius=r * 0.85, minor_radius=r * 0.15, location=G(*pos), rotation=ALONG)
    o = bpy.context.active_object
    o.name = name
    return _finish(o, parent, m, 0.0)


def ball(name, r, pos, m, parent):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=16, ring_count=8, location=G(*pos))
    o = bpy.context.active_object
    o.name = name
    return _finish(o, parent, m, 0.0)


def empty(name, pos=(0.0, 0.0, 0.0), parent=None):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    e.location = G(*pos)
    e.parent = parent
    return e


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    for mt in list(bpy.data.materials):
        if mt.users == 0:
            bpy.data.materials.remove(mt)


def signature(s, piv, w, l, tip, rear, dark, lit):
    """The part that makes each skin look like its own rifle."""
    sid = s["id"]
    if sid == "railgun":
        for side in (-1, 1):
            cyl("Coil", 0.012, 0.22, (side * 0.04, 0.04, -0.12), lit, piv, rot=ALONG)
            box("BipodLeg", (0.008, 0.1, 0.008), (side * 0.012, -0.08, tip + 0.3), dark, piv)
        box("TopRail", (0.012, 0.012, 0.42), (0.0, 0.1, -0.2), dark, piv)
        ring("MuzzleHalo", 0.024, (0.0, 0.045, tip), lit, piv)
    elif sid == "bio_crystal":
        for i in range(5):
            a = i * 2 * PI / 5
            cone("Shard", 0.012, 0.05, (math.cos(a) * 0.03, 0.13 + math.sin(a) * 0.03, -0.06), lit, piv)
        for side in (-1, 1):
            cyl("Vine", 0.004, 0.25, (side * (w * 0.5 + 0.004), 0.02, -0.05), lit, piv, rot=ALONG)
        cone("StockShard", 0.012, 0.06, (0.02, 0.1, rear + 0.12), lit, piv)
    elif sid == "toxic":
        cyl("Canister", 0.03, 0.1, (0.0, -0.06, -0.08), lit, piv)
        for z in (-0.22, -0.34, -0.46):
            cyl("Vent", 0.02, 0.03, (0.0, 0.045, z), dark, piv, rot=ALONG)
    elif sid == "inferno":
        for i in range(4):
            box("Fin", (0.05, 0.012, 0.02), (0.0, 0.06, -0.22 - i * 0.1), lit, piv)
        for side in (-1, 1):
            box("Slit", (0.004, 0.02, 0.18), (side * (w * 0.5 + 0.002), 0.04, -0.05), lit, piv)
    elif sid == "frost":
        ice = mat("Ice", (0.85, 0.95, 1.0), 0.08, 0.1)
        box("IceShell", (w * 1.15, s["shape"][1] * 1.1, l * 0.8), (0.0, 0.04, -0.05), ice, piv, bevel=0.006)
        for i in range(4):
            cone("Icicle", 0.008, 0.06, (-0.03 + i * 0.02, -0.02, -0.2 - i * 0.05), lit, piv, rot=(PI, 0.0, 0.0))
    elif sid == "laser":
        cyl("Emitter", 0.008, 0.06, (0.0, 0.1, -0.2), lit, piv, rot=ALONG)
        beam = mat("Beam", hex_rgb(s["glow"]), 0.3, 0.0, emit=hex_rgb(s["glow"]), strength=6.0)
        box("Beam", (0.003, 0.003, 0.5), (0.0, 0.045, tip - 0.25), beam, piv, bevel=0.0)
    elif sid == "gauss":
        for i in range(4):
            ring("Coil", 0.02, (0.0, 0.045, -0.3 - i * 0.12), lit, piv)
    elif sid == "cyber":
        for side in (-1, 1):
            box("Plate", (0.006, 0.05, 0.18), (side * (w * 0.5 + 0.002), 0.04, -0.1), lit, piv)
        box("Chip", (0.04, 0.005, 0.1), (0.0, -0.006, -0.08), lit, piv)
    elif sid == "void":
        ball("Orb", 0.026, (0.0, 0.1, -0.2), lit, piv)
        for i in range(2):
            ring("Tendril", 0.03, (0.0, 0.04, -0.08 - i * 0.16), lit, piv)
    elif sid == "solar":
        gold = mat("Gold", (1.0, 0.82, 0.3), 0.25, 1.0, emit=(1.0, 0.82, 0.3), strength=1.8)
        ring("GoldRing", 0.02, (0.0, 0.045, tip + 0.12), gold, piv)
        ball("SunCore", 0.02, (w * 0.5 + 0.005, 0.04, -0.05), lit, piv)
        for i in range(6):
            a = i * 2 * PI / 6
            cyl("Crown", 0.003, 0.03, (math.cos(a) * 0.02, 0.045 + math.sin(a) * 0.02, tip + 0.02), gold, piv, rot=ALONG)


def magazine(s, piv, lit):
    mag = empty("Magazine", parent=piv)
    pos = (0.0, -0.05, -0.06)
    kind = s["mag"]
    if kind == "crystal":
        cone("MagMesh", 0.028, 0.1, pos, lit, mag)
    elif kind == "ice":
        box("MagMesh", (0.034, 0.1, 0.05), pos, mat("IceMag", (0.8, 0.94, 1.0), 0.08, 0.1), mag)
    elif kind == "orb":
        ball("MagMesh", 0.032, pos, lit, mag)
    else:
        box("MagMesh", (0.034, 0.1, 0.05), pos, lit, mag)


def build_skin(s):
    clear_scene()
    w, h, l, bar, stk = s["shape"]
    body = hex_rgb(s["body"])
    glow = hex_rgb(s["glow"])
    metal = mat("Body", body, 0.4, 0.75)
    dark = mat("Dark", tuple(c * 0.65 for c in body), 0.6, 0.3)
    lit = mat("Glow", glow, 0.3, 0.0, emit=glow, strength=2.2)
    glass = mat("Lens", glow, 0.1, 0.0, emit=glow, strength=1.6)
    glove = mat("Glove", (0.2, 0.188, 0.165), 0.84, 0.0)
    tip = -0.1 - bar  # barrel tip, Godot z
    rear = -0.02 + l * 0.5

    piv = empty("GunPivot")
    box("Body", (w, h, l), (0.0, 0.04, -0.02), metal, piv)
    box("Stock", (0.05, 0.11, stk), (0.0, 0.02, rear + stk * 0.5), dark, piv)
    box("Cheek", (0.05, 0.022, 0.12), (0.0, 0.082, rear + 0.07), dark, piv)
    box("Grip", (0.04, 0.11, 0.05), (0.0, -0.05, 0.06), dark, piv)
    cyl("Barrel", 0.013, bar, (0.0, 0.045, -0.1 - bar * 0.5), metal, piv, rot=ALONG)
    cyl("MuzzleBrake", 0.018, 0.07, (0.0, 0.045, tip - 0.02), dark, piv, rot=ALONG)

    box("MountFront", (0.02, 0.028, 0.05), (0.0, 0.095, -0.12), dark, piv)
    box("MountRear", (0.02, 0.028, 0.05), (0.0, 0.095, 0.02), dark, piv)
    cyl("Scope", 0.024, 0.36, (0.0, 0.13, -0.06), dark, piv, rot=ALONG)
    cyl("ScopeFrontLens", 0.021, 0.012, (0.0, 0.13, -0.245), glass, piv, rot=ALONG)
    cyl("ScopeRearLens", 0.021, 0.012, (0.0, 0.13, 0.125), glass, piv, rot=ALONG)
    cyl("ScopeTurret", 0.008, 0.024, (0.0, 0.158, -0.06), dark, piv)

    box("FrontHand", (0.064, 0.062, 0.086), (0.0, -0.03, -0.42), glove, piv, bevel=0.008)
    box("RearHand", (0.064, 0.062, 0.086), (0.0, -0.06, 0.06), glove, piv, bevel=0.008)

    pump = empty("Pump", parent=piv)
    box("BoltMesh", (0.05, 0.012, 0.012), (0.04, 0.04, -0.1), metal, pump)
    cyl("BoltKnob", 0.01, 0.03, (0.07, 0.04, -0.1), metal, pump, rot=(0.0, PI / 2, 0.0))

    magazine(s, piv, lit)
    signature(s, piv, w, l, tip, rear, dark, lit)
    empty("Muzzle", (0.0, 0.045, tip - 0.06), piv)


def export(s):
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects["GunPivot"]
    path = os.path.join(OUT_DIR, "sniper_%s.glb" % s["id"])
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("exported", path)


def main():
    for s in SKINS:
        build_skin(s)
        export(s)
    print("done:", OUT_DIR)


main()
