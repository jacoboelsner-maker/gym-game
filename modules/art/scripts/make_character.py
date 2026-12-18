"""Generate the cartoon base character for gym-game.

Output: output/character/gym_character.glb (+ .blend)
 - one skinned mesh, Godot humanoid bone names (retargets Mixamo/any humanoid anims)
 - shape keys named exactly like CartoonBodyStats.NAMES in the body-morph module:
   fat, chest, shoulders, back, arms, forearms, core, glutes, quads, calves, neck
   plus face_blink and face_angry for comedy reactions.

Run:  blender --background --python scripts/make_character.py
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C

VOXEL = 0.011          # remesh resolution (m). Smaller = more polys.
TARGET_TRIS = 14000    # decimate target for the body
MUSCLE_SCALE = 1.4     # global multiplier for every muscle key (not fat). Bigger = more cartoon.

# --------------------------------------------------------------- body plan
# Cartoon proportions: ~1.84 m tall, big head, mitten hands, chunky shoes.
# All +X parts are mirrored to -X. Character faces -Y.
SHOULDER = (0.21, 0.0, 1.38)
ELBOW = (0.48, 0.0, 1.37)
WRIST = (0.73, 0.0, 1.36)
HIP = (0.105, 0.0, 0.90)
KNEE = (0.11, -0.01, 0.49)
ANKLE = (0.11, 0.0, 0.10)


def mirror(p):
    return (-p[0], p[1], p[2])


def build_body_bmesh():
    bm = bmesh.new()
    S = C.bm_sphere
    for sx in (1, -1):
        m = lambda p: (p[0] * sx, p[1], p[2])
        # legs
        S(bm, 1.0, m((0.11, -0.035, 0.055)), (0.068, 0.145, 0.065), 20, 12)     # shoe
        C.bm_capsule_between(bm, m(ANKLE), m(KNEE), 0.048, 0.064)
        S(bm, 1.0, m((0.11, 0.018, 0.33)), (0.058, 0.058, 0.11))                # calf belly
        C.bm_capsule_between(bm, m(KNEE), m((0.10, 0.0, 0.86)), 0.072, 0.105)
        # arms (T-pose, palms down)
        C.bm_capsule_between(bm, m(SHOULDER), m(ELBOW), 0.058, 0.046)
        C.bm_capsule_between(bm, m(ELBOW), m(WRIST), 0.046, 0.036)
        S(bm, 1.0, m((0.80, -0.004, 1.355)), (0.068, 0.048, 0.026), 16, 10)     # mitten hand
        C.bm_capsule_between(bm, m((0.755, -0.03, 1.352)), m((0.80, -0.072, 1.352)), 0.018, 0.016)  # thumb
        S(bm, 1.0, m((0.205, 0.0, 1.375)), (0.075, 0.075, 0.07))                # shoulder ball
        # head bits
        S(bm, 1.0, m((0.152, 0.0, 1.655)), (0.022, 0.04, 0.052), 12, 8)        # ear
    S(bm, 1.0, (0, 0.0, 0.93), (0.19, 0.13, 0.12), 24, 14)       # pelvis
    S(bm, 1.0, (0, -0.005, 1.07), (0.165, 0.12, 0.16), 24, 14)   # belly
    S(bm, 1.0, (0, 0.0, 1.26), (0.205, 0.125, 0.15), 24, 14)     # chest
    S(bm, 1.0, (0, 0.01, 1.36), (0.23, 0.10, 0.065), 24, 12)     # shoulder girdle
    C.bm_capsule_between(bm, (0, 0.012, 1.38), (0, 0.01, 1.54), 0.055, 0.052)  # neck
    S(bm, 1.0, (0, -0.01, 1.665), (0.15, 0.155, 0.17), 28, 18)   # cranium
    S(bm, 1.0, (0, -0.035, 1.575), (0.11, 0.11, 0.08), 24, 12)   # jaw
    S(bm, 1.0, (0, -0.172, 1.625), (0.03, 0.03, 0.034), 12, 8)   # nose
    S(bm, 1.0, (0, 0.012, 1.725), (0.158, 0.165, 0.125), 28, 16) # hair volume
    return bm


def build_face_bmesh():
    """Separate cartoon features (not remeshed): eyes, pupils, brows, mouth."""
    bm = bmesh.new()
    for sx in (1, -1):
        m = lambda p: (p[0] * sx, p[1], p[2])
        C.bm_sphere(bm, 1.0, m((0.056, -0.142, 1.672)), (0.044, 0.026, 0.054), 16, 10, mat=0)
        C.bm_sphere(bm, 1.0, m((0.054, -0.166, 1.666)), (0.017, 0.008, 0.023), 12, 8, mat=1)
        C.bm_capsule_between(bm, m((0.022, -0.153, 1.738)), m((0.098, -0.132, 1.748)), 0.011, 0.010, 10, mat=2)
    # mouth: a tiny smile made of 3 short capsules
    C.bm_capsule_between(bm, (-0.038, -0.142, 1.565), (-0.012, -0.148, 1.556), 0.007, 0.007, 8, mat=1)
    C.bm_capsule_between(bm, (-0.012, -0.148, 1.556), (0.012, -0.148, 1.556), 0.007, 0.007, 8, mat=1)
    C.bm_capsule_between(bm, (0.012, -0.148, 1.556), (0.038, -0.142, 1.565), 0.007, 0.007, 8, mat=1)
    return bm


BODY_MATS = ["skin", "hair", "shorts", "shoes", "sole"]
FACE_MATS = ["eye_white", "pupil", "brow"]


def cut_material_borders(obj):
    """Slice clean straight edges where materials change, so borders aren't jagged."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    def cut(co, no, keep):
        geom = [f for f in bm.faces if keep(f.calc_center_median())]
        edges = list({e for f in geom for e in f.edges})
        verts = list({v for f in geom for v in f.verts})
        bmesh.ops.bisect_plane(bm, geom=verts + edges + geom, plane_co=co, plane_no=no)
    cut((0, 0, 0.024), (0, 0, 1), lambda c: c.z < 0.06)
    cut((0, 0, 0.115), (0, 0, 1), lambda c: c.z < 0.2)
    cut((0, 0, 0.66), (0, 0, 1), lambda c: 0.55 < c.z < 0.8)
    cut((0, 0, 1.005), (0, 0, 1), lambda c: 0.9 < c.z < 1.1 and abs(c.x) < 0.3)
    cut((0, -0.118, 0), (0, 1, 0), lambda c: 1.62 < c.z < 1.82)
    cut((0, 0, 1.775), (0, 0, 1), lambda c: c.y < -0.08 and 1.7 < c.z < 1.85)
    cut((0, 0, 1.66), (0, 0, 1), lambda c: 1.6 < c.z < 1.72)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(obj.data)
    bm.free()


def assign_body_materials(obj):
    me = obj.data
    for p in me.polygons:
        c = p.center
        ax = abs(c.x)
        mi = 0
        if c.z < 0.024:
            mi = 4
        elif c.z < 0.115 and ax < 0.2:
            mi = 3
        elif 0.66 < c.z < 1.005 and ax < 0.25:
            mi = 2
        elif c.z > 1.66 and (c.y > -0.118 or c.z > 1.775) and not (ax > 0.135 and c.z < 1.71):
            mi = 1
        p.material_index = mi


# --------------------------------------------------------------- armature
BONES = [
    # name, head, tail, parent
    ("Hips", (0, 0, 0.93), (0, 0, 1.03), None),
    ("Spine", (0, 0, 1.03), (0, 0, 1.15), "Hips"),
    ("Chest", (0, 0, 1.15), (0, 0, 1.28), "Spine"),
    ("UpperChest", (0, 0, 1.28), (0, 0.01, 1.43), "Chest"),
    ("Neck", (0, 0.01, 1.43), (0, 0.005, 1.54), "UpperChest"),
    ("Head", (0, 0.005, 1.54), (0, 0, 1.84), "Neck"),
]
for side, sx in (("Left", 1), ("Right", -1)):
    m = lambda p, sx=sx: (p[0] * sx, p[1], p[2])
    BONES += [
        (side + "Shoulder", m((0.04, 0.005, 1.38)), m(SHOULDER), "UpperChest"),
        (side + "UpperArm", m(SHOULDER), m(ELBOW), side + "Shoulder"),
        (side + "LowerArm", m(ELBOW), m(WRIST), side + "UpperArm"),
        (side + "Hand", m(WRIST), m((0.87, 0.0, 1.355)), side + "LowerArm"),
        (side + "UpperLeg", m(HIP), m(KNEE), "Hips"),
        (side + "LowerLeg", m(KNEE), m(ANKLE), side + "UpperLeg"),
        (side + "Foot", m(ANKLE), m((0.11, -0.10, 0.03)), side + "LowerLeg"),
        (side + "Toes", m((0.11, -0.10, 0.03)), m((0.11, -0.175, 0.03)), side + "Foot"),
    ]


def build_armature():
    arm = bpy.data.armatures.new("GymRig")
    obj = bpy.data.objects.new("GymRig", arm)
    bpy.context.scene.collection.objects.link(obj)
    C.set_active(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for name, h, t, parent in BONES:
        b = arm.edit_bones.new(name)
        b.head, b.tail = Vector(h), Vector(t)
        if parent:
            b.parent = eb[parent]
            b.use_connect = (Vector(eb[parent].tail) - Vector(h)).length < 1e-4
        eb[name] = b
    # simple roll fix: arms roll so local Z points up-ish, legs forward
    for name, b in eb.items():
        if "Arm" in name or "Hand" in name or "Shoulder" in name:
            b.align_roll(Vector((0, 0, 1)))
        else:
            b.align_roll(Vector((0, -1, 0)))
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


# ------------------------------------------------------------ shape keys
def falloff(p, center, radii):
    d2 = sum(((p[i] - center[i]) / radii[i]) ** 2 for i in range(3))
    if d2 >= 1.0:
        return 0.0
    return (1.0 - d2) ** 2


def dir_factor(n, direction, lo):
    if direction is None:
        return 1.0
    d = Vector(direction).normalized()
    t = (n.dot(d) - lo) / (1.0 - lo)
    return max(0.0, min(1.0, t))


# Each bulge: (center[+X side], radii, amplitude m, direction or None, dir_lo, extra_vector)
# extra_vector (optional) adds a plain move (e.g. sag) scaled by the same weight.
KEYS = {
    "chest": [
        ((0.08, -0.12, 1.285), (0.13, 0.12, 0.085), 0.085, (0.2, -1, 0.3), -0.1, None),
        ((0.16, -0.06, 1.33), (0.08, 0.08, 0.07), 0.040, (0.5, -1, 0.3), -0.2, None),
    ],
    "shoulders": [
        ((0.215, 0.0, 1.39), (0.11, 0.12, 0.11), 0.095, (1, 0, 0.5), -0.4, None),
    ],
    "back": [
        ((0.15, 0.06, 1.22), (0.09, 0.12, 0.17), 0.080, (0.8, 0.8, 0), -0.1, None),
        ((0.075, 0.12, 1.28), (0.13, 0.09, 0.14), 0.060, (0, 1, 0), 0.0, None),
        ((0.085, 0.035, 1.43), (0.11, 0.09, 0.07), 0.060, (0.3, 0.4, 1), -0.2, None),
    ],
    "arms": [
        ((0.345, -0.01, 1.39), (0.11, 0.08, 0.08), 0.095, (0, -0.7, 0.7), -0.2, None),
        ((0.33, 0.02, 1.37), (0.13, 0.08, 0.08), 0.060, (0, 1, -0.2), 0.0, None),
    ],
    "forearms": [
        ((0.56, 0.0, 1.368), (0.11, 0.07, 0.07), 0.050, None, -1.0, None),
        ((0.53, -0.01, 1.375), (0.06, 0.06, 0.06), 0.025, (0, -0.4, 1), -0.2, None),
    ],
    "glutes": [
        ((0.08, 0.10, 0.88), (0.12, 0.12, 0.12), 0.090, (0.2, 1, -0.2), -0.1, None),
    ],
    "quads": [
        ((0.12, -0.03, 0.70), (0.11, 0.12, 0.23), 0.090, (0.4, -1, 0), -0.5, None),
        ((0.075, -0.045, 0.565), (0.055, 0.055, 0.07), 0.035, (-0.4, -1, 0), -0.2, None),
    ],
    "calves": [
        ((0.11, 0.035, 0.35), (0.08, 0.08, 0.12), 0.070, (0, 1, 0), -0.3, None),
    ],
    "neck": [
        ((0.0, 0.015, 1.46), (0.10, 0.10, 0.08), 0.050, (0, 0, -1), -0.9, None),
        ((0.10, 0.03, 1.425), (0.10, 0.08, 0.07), 0.050, (0.3, 0.3, 1), -0.2, None),
    ],
    "fat": [
        ((0.0, -0.12, 1.02), (0.21, 0.17, 0.18), 0.170, (0, -1, -0.2), -0.3, (0, 0, -0.03)),
        ((0.17, 0.02, 1.00), (0.085, 0.13, 0.085), 0.060, (1, 0, 0), -0.2, (0, 0, -0.01)),
        ((0.09, -0.11, 1.235), (0.095, 0.085, 0.075), 0.040, (0, -1, -0.4), 0.0, (0, 0, -0.012)),
        ((0.0, 0.0, 1.12), (0.29, 0.21, 0.33), 0.035, None, -1.0, None),
        ((0.08, 0.10, 0.88), (0.12, 0.11, 0.12), 0.045, (0, 1, -0.2), -0.2, None),
        ((0.12, 0.0, 0.72), (0.12, 0.12, 0.22), 0.035, None, -1.0, None),
        ((0.33, 0.01, 1.37), (0.13, 0.075, 0.075), 0.028, (0, 0.3, -1), -0.3, (0, 0, -0.008)),
        ((0.0, -0.07, 1.53), (0.115, 0.095, 0.06), 0.035, (0, -0.6, -1), -0.4, None),
    ],
}

ABS_BUMPS = [(x, z) for x in (0.035,) for z in (1.15, 1.09, 1.03)]


def compute_key(obj, name, body_mask):
    me = obj.data
    out = [Vector((0, 0, 0)) for _ in me.vertices]
    for v in me.vertices:
        if not body_mask[v.index]:
            continue
        p = v.co
        sx = 1.0 if p.x >= 0 else -1.0
        pm = Vector((abs(p.x), p.y, p.z))
        nm = Vector((v.normal.x * sx, v.normal.y, v.normal.z))
        delta = Vector((0, 0, 0))
        if name == "core":
            # six-pack: three rows of bumps per side, plus a slightly tighter waist
            reg = falloff(pm, (0.0, -0.11, 1.09), (0.11, 0.12, 0.14)) * dir_factor(nm, (0, -1, 0), 0.0)
            bump = 0.0
            for bx, bz in ABS_BUMPS:
                bump = max(bump, falloff(pm, (bx, -0.12, bz), (0.03, 0.08, 0.027)))
            delta += nm * (0.014 * bump * reg - 0.008 * reg)
            w = falloff(pm, (0.15, -0.02, 1.06), (0.07, 0.12, 0.09)) * dir_factor(nm, (1, -0.3, 0), -0.1)
            delta += nm * (-0.012 * w)
        else:
            for center, radii, amp, direction, lo, extra in KEYS[name]:
                w = falloff(pm, center, radii) * dir_factor(nm, direction, lo)
                if w <= 0:
                    continue
                if name == "neck":
                    # keep the jaw/chin out of it, or the neck crumples into the face
                    w *= max(0.0, min(1.0, (1.515 - pm.z) / 0.04))
                delta += nm * (amp * w * (1.0 if name == "fat" else MUSCLE_SCALE))
                if extra:
                    delta += Vector(extra) * w
        delta.x *= sx   # back from mirrored space
        out[v.index] = delta
    # smooth the delta field so bulges blend without creases
    nbrs = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nbrs[a].append(b)
        nbrs[b].append(a)
    for _ in range(8):
        new = []
        for i, d in enumerate(out):
            if not body_mask[i] or not nbrs[i]:
                new.append(d)
                continue
            avg = sum((out[j] for j in nbrs[i]), Vector((0, 0, 0))) / len(nbrs[i])
            new.append(d.lerp(avg, 0.5))
        out = new
    return out


def add_shape_keys(obj, body_mask, face_groups):
    obj.shape_key_add(name="Basis", from_mix=False)
    order = ["fat", "chest", "shoulders", "back", "arms", "forearms", "core",
             "glutes", "quads", "calves", "neck"]
    for name in order:
        deltas = compute_key(obj, name, body_mask)
        sk = obj.shape_key_add(name=name, from_mix=False)
        for i, d in enumerate(deltas):
            sk.data[i].co = obj.data.vertices[i].co + d
        sk.slider_max = 1.5   # lets the game push past "max" for steroid gags
        print("shape key", name)
    # face_blink: squash eyes vertically onto their centre line
    sk = obj.shape_key_add(name="face_blink", from_mix=False)
    for eye_verts, cz in face_groups["eyes"]:
        for i in eye_verts:
            co = obj.data.vertices[i].co
            sk.data[i].co = Vector((co.x, co.y, cz + (co.z - cz) * 0.08))
    # face_angry: brows tilt down to the middle, mouth flattens
    sk = obj.shape_key_add(name="face_angry", from_mix=False)
    for i in face_groups["brows"]:
        co = obj.data.vertices[i].co
        t = max(0.0, 1.0 - abs(co.x) / 0.10)
        sk.data[i].co = co + Vector((0, -0.004 * t, -0.022 * t))
    for i in face_groups["mouth"]:
        co = obj.data.vertices[i].co
        sk.data[i].co = Vector((co.x, co.y, 1.556 + (co.z - 1.556) * -0.6))


# -------------------------------------------------------------------- main
def main():
    C.reset_scene()
    out = os.path.join(C.out_dir(), "character")

    # 1. blocky union of primitives -> voxel remesh -> smooth -> decimate
    body = C.new_object("GymCharacter", build_body_bmesh(), [])
    rm = body.modifiers.new("Remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = VOXEL
    sm = body.modifiers.new("Smooth", "SMOOTH")
    sm.factor = 0.6
    sm.iterations = 6
    C.apply_modifiers(body)
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    if tris > TARGET_TRIS:
        dm = body.modifiers.new("Decimate", "DECIMATE")
        dm.ratio = TARGET_TRIS / tris
        C.apply_modifiers(body)
    print("body tris", sum(len(p.vertices) - 2 for p in body.data.polygons))
    cut_material_borders(body)
    body.data.validate()
    for m in BODY_MATS:
        body.data.materials.append(C.material(m))
    assign_body_materials(body)
    for p in body.data.polygons:
        p.use_smooth = True

    # 2. rig + automatic weights
    rig = build_armature()
    C.set_active(body)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    # 3. face features, weighted 100% to Head, joined into the body mesh
    face = C.new_object("Face", build_face_bmesh(), FACE_MATS)
    for p in face.data.polygons:
        p.use_smooth = True
    vg = face.vertex_groups.new(name="Head")
    vg.add(list(range(len(face.data.vertices))), 1.0, "REPLACE")
    n_body = len(body.data.vertices)
    body = C.join([body, face], "GymCharacter")
    body.parent = rig
    C.ensure_uvs(body)
    # 4. shape keys
    me = body.data
    body_mask = [i < n_body for i in range(len(me.vertices))]
    slot = {m.name: i for i, m in enumerate(me.materials)}
    vmat = {}
    for p in me.polygons:
        for vi in p.vertices:
            vmat[vi] = me.materials[p.material_index].name
    eyes = []
    for sx in (1, -1):
        idx = [i for i in range(n_body, len(me.vertices))
               if vmat.get(i) in ("eye_white", "pupil") and me.vertices[i].co.x * sx > 0
               and me.vertices[i].co.z > 1.6]
        eyes.append((idx, 1.672))
    brows = [i for i in range(n_body, len(me.vertices)) if vmat.get(i) == "brow"]
    mouth = [i for i in range(n_body, len(me.vertices))
             if vmat.get(i) == "pupil" and me.vertices[i].co.z < 1.6]
    add_shape_keys(body, body_mask, {"eyes": eyes, "brows": brows, "mouth": mouth})

    # 5. export
    C.save_blend(os.path.join(out, "gym_character.blend"))
    C.export_glb(os.path.join(out, "gym_character.glb"), [rig, body], with_skin=True, with_morphs=True)
    print("verts", len(me.vertices), "tris", sum(len(p.vertices) - 2 for p in me.polygons))


if __name__ == "__main__":
    main()
