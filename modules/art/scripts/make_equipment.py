"""Generate low-poly cartoon gym equipment for gym-game.

Output: output/equipment/<item>.glb (one per item) + gym_equipment.blend (all, laid out)
Each item has invisible collision proxies that Godot builds on import:
  "...-colonly"     -> StaticBody3D + box/trimesh shape  (bench, rack, treadmill)
  "...-convcolonly" -> convex shape                      (loose items: plates, bells, bar)
Loose items have their origin at their centre of mass, furniture at floor centre.

Run:  blender --background --python scripts/make_equipment.py
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C

ITEMS = []   # (root object, list of objects to export)


def item(name, bm, mats, bevel_w=0.0, smooth_angle=35.0, location=(0, 0, 0)):
    obj = C.new_object(name, bm, mats)
    if bevel_w:
        C.bevel(obj, bevel_w, 2, 35)
    C.shade(obj, True, smooth_angle)
    C.ensure_uvs(obj)
    obj["gym_item"] = name
    obj["showcase_location"] = list(location)
    ITEMS.append(obj)
    return obj


def hull(parent, builder):
    return C.add_collision_convex(parent, builder)


# ------------------------------------------------------------------ plates
BUMPERS = [  # kg, radius, thickness, colour
    (25, 0.225, 0.068, "plate_25"),
    (20, 0.225, 0.056, "plate_20"),
    (15, 0.225, 0.046, "plate_15"),
    (10, 0.225, 0.036, "plate_10"),
    (5, 0.16, 0.030, "plate_5"),
]
IRON = [(2.5, 0.10, 0.022)]
HOLE = 0.026


def make_plate(kg, r, t, color, loc):
    bm = bmesh.new()
    C.bm_tube(bm, r, HOLE + 0.03, t, axis="X", segments=28, mat=0)                       # rubber disc
    C.bm_tube(bm, HOLE + 0.032, HOLE, t + 0.006, axis="X", segments=20, mat=1)           # steel hub
    C.bm_tube(bm, r * 0.82, r * 0.74, t + 0.004, axis="X", segments=28, mat=0)           # raised ring (cartoon detail)
    name = "Plate_%skg" % (str(kg).replace(".", "_"))
    obj = item(name, bm, [color, "steel"], 0.004, 40, loc)
    hull(obj, lambda b: C.bm_cylinder(b, r, t, axis="X", segments=12))
    return obj


# ---------------------------------------------------------------- barbell
def make_barbell(loc):
    bm = bmesh.new()
    C.bm_cylinder(bm, 0.0145, 1.31, axis="X", segments=12, mat=1)                         # shaft
    for s in (1, -1):
        C.bm_cylinder(bm, 0.025, 0.44, center=(s * 0.875, 0, 0), axis="X", segments=16, mat=0)  # sleeve
        C.bm_cylinder(bm, 0.040, 0.03, center=(s * 0.64, 0, 0), axis="X", segments=16, mat=0)   # inner collar
        C.bm_cylinder(bm, 0.029, 0.012, center=(s * 1.095, 0, 0), axis="X", segments=16, mat=0)  # end cap
    obj = item("Barbell_20kg", bm, ["chrome", "steel"], 0.002, 40, loc)
    hull(obj, lambda b: C.bm_box(b, (2.2, 0.08, 0.08), (0, 0, 0)))
    obj["sleeve_inner_x"] = 0.655   # where the first plate goes (m from centre)
    obj["sleeve_length"] = 0.44
    return obj


# --------------------------------------------------------------- dumbbells
DUMBBELLS = [(5, 0.048, 0.06), (10, 0.058, 0.075), (15, 0.065, 0.085), (20, 0.072, 0.095), (30, 0.082, 0.11)]


def make_dumbbell(kg, r, head_len, loc):
    bm = bmesh.new()
    grip = 0.13
    C.bm_cylinder(bm, 0.0165, grip + 0.02, axis="X", segments=12, mat=1)                  # chrome handle
    for s in (1, -1):
        cx = s * (grip / 2 + head_len / 2)
        C.bm_cylinder(bm, r, head_len, center=(cx, 0, 0), axis="X", segments=6, mat=0)   # hex head
        C.bm_cylinder(bm, 0.026, 0.012, center=(s * (grip / 2 + 0.004), 0, 0), axis="X", segments=12, mat=1)
    obj = item("Dumbbell_%dkg" % kg, bm, ["rubber", "chrome"], 0.006, 50, loc)
    total = grip + head_len * 2
    hull(obj, lambda b: C.bm_cylinder(b, r, total, axis="X", segments=6))
    return obj


def make_kettlebell(loc):
    bm = bmesh.new()
    C.bm_sphere(bm, 0.105, (0, 0, 0.0), (1, 1, 0.92), 16, 10, mat=0)
    C.bm_cylinder(bm, 0.07, 0.02, center=(0, 0, -0.092), segments=16, mat=0)            # flat base
    # handle: arch of capsules
    pts = [(math.cos(a) * 0.075, 0, 0.06 + math.sin(a) * 0.09) for a in
           [math.radians(d) for d in range(0, 181, 30)]]
    for p0, p1 in zip(pts, pts[1:]):
        C.bm_capsule_between(bm, p0, p1, 0.016, 0.016, 10, mat=0)
    C.bm_cylinder(bm, 0.03, 0.002, center=(0, -0.098, 0.0), axis="Y", segments=12, mat=1)  # colour dot
    obj = item("Kettlebell_16kg", bm, ["frame", "plate_15"], 0.0, 50, loc)
    hull(obj, lambda b: C.bm_sphere(b, 0.11, (0, 0, 0.02), (1, 1, 1.3), 8, 6))
    return obj


# ------------------------------------------------------------- furniture
def make_bench(loc):
    bm = bmesh.new()
    C.bm_box(bm, (1.15, 0.29, 0.085), (0, 0, 0.43), mat=0)                                # pad
    C.bm_box(bm, (1.05, 0.10, 0.02), (0, 0, 0.38), mat=1)                                 # pad board
    C.bm_box(bm, (0.95, 0.07, 0.07), (0, 0, 0.33), mat=1)                                 # spine beam
    for x in (-0.45, 0.45):
        C.bm_box(bm, (0.07, 0.07, 0.30), (x, 0, 0.18), mat=1)                             # legs
        C.bm_box(bm, (0.08, 0.46, 0.06), (x, 0, 0.03), mat=1)                             # feet
        for y in (-0.21, 0.21):
            C.bm_cylinder(bm, 0.03, 0.02, center=(x, y, 0.01), segments=10, mat=2)        # rubber feet
    obj = item("FlatBench", bm, ["pad", "frame", "rubber"], 0.012, 40, loc)
    C.add_collision_box(obj, (1.15, 0.46, 0.47), (0, 0, 0.235))
    obj["sit_height"] = 0.475
    return obj


def make_rack(loc):
    bm = bmesh.new()
    W, D, H, P = 1.22, 1.20, 2.25, 0.075   # width (X), depth (Y), height, post size
    posts = [(sx * W / 2, sy * D / 2) for sx in (-1, 1) for sy in (-1, 1)]
    for x, y in posts:
        C.bm_box(bm, (P, P, H), (x, y, H / 2), mat=0)
        # hole column on the inner face (dark dots = cartoon "holes")
        for i in range(18):
            z = 0.45 + i * 0.075
            C.bm_box(bm, (0.022, 0.006, 0.022), (x - math.copysign(0.0, x), y - math.copysign(P / 2 + 0.001, y), z), mat=3)
    for y in (-D / 2, D / 2):
        C.bm_box(bm, (W + P, P, P), (0, y, H - P / 2), mat=0)                            # top cross
        C.bm_box(bm, (W + P, P * 1.2, 0.05), (0, y, 0.025), mat=1)                       # base rails
    for x in (-W / 2, W / 2):
        C.bm_box(bm, (P, D + P, P), (x, 0, H - P / 2), mat=0)
        C.bm_box(bm, (P * 1.2, D + 0.3, 0.05), (x, 0, 0.025), mat=1)                     # yellow feet
        # J-hooks on the front posts
        C.bm_box(bm, (0.06, 0.12, 0.03), (x, -D / 2 - 0.08, 1.33), mat=1)
        C.bm_box(bm, (0.06, 0.03, 0.07), (x, -D / 2 - 0.13, 1.36), mat=1)
        # safety arms
        C.bm_box(bm, (0.06, D, 0.06), (x * 0.86, 0, 0.78), mat=1)
    C.bm_cylinder(bm, 0.017, W + 0.3, center=(0, -D / 2 - 0.06, H - 0.03), axis="X", segments=12, mat=2)  # pull-up bar
    obj = item("SquatRack", bm, ["frame", "accent", "chrome", "rubber"], 0.008, 40, loc)
    for x, y in posts:
        C.add_collision_box(obj, (P, P, H), (x, y, H / 2))
    for x in (-W / 2, W / 2):
        C.add_collision_box(obj, (0.06, D, 0.06), (x * 0.86, 0, 0.78))
        C.add_collision_box(obj, (0.06, 0.2, 0.08), (x, -D / 2 - 0.1, 1.345))
    C.add_collision_box(obj, (W + P, D + P, P), (0, 0, H - P / 2))
    obj["bar_rest_height"] = 1.38
    obj["bar_rest_y"] = -D / 2 - 0.1
    return obj


def make_treadmill(loc):
    bm = bmesh.new()
    L, Wd = 1.85, 0.82
    C.bm_box(bm, (Wd, L, 0.16), (0, 0.05, 0.10), mat=0)                                  # base
    C.bm_box(bm, (Wd - 0.22, L - 0.35, 0.02), (0, 0.15, 0.19), mat=1)                    # belt
    for s in (1, -1):
        C.bm_box(bm, (0.11, L - 0.3, 0.03), (s * (Wd / 2 - 0.055), 0.15, 0.195), mat=0)  # side rails
        C.bm_capsule_between(bm, (s * 0.36, -0.68, 0.18), (s * 0.33, -0.83, 1.18), 0.03, 0.03, 10, mat=0)  # uprights
        C.bm_capsule_between(bm, (s * 0.33, -0.78, 1.05), (s * 0.33, -0.35, 1.05), 0.022, 0.022, 10, mat=3)  # handrails
    C.bm_box(bm, (Wd, 0.38, 0.20), (0, -0.78, 0.16), mat=4)                              # motor hood
    C.bm_box(bm, (0.78, 0.16, 0.36), (0, -0.86, 1.30), mat=0)                            # console
    C.bm_box(bm, (0.42, 0.02, 0.18), (0, -0.775, 1.32), mat=2)                           # screen
    for i, col in enumerate((5, 6, 5)):
        C.bm_box(bm, (0.06, 0.02, 0.04), (-0.27 + i * 0.27 if i != 1 else 0.27, -0.775, 1.17), mat=col)  # buttons
    obj = item("Treadmill", bm, ["frame", "belt", "screen", "chrome", "accent", "pad", "plate_10"],
               0.012, 40, loc)
    C.add_collision_box(obj, (Wd, L, 0.2), (0, 0.05, 0.10))
    C.add_collision_box(obj, (0.78, 0.25, 0.4), (0, -0.86, 1.3))
    for s in (1, -1):
        C.add_collision_box(obj, (0.06, 0.06, 1.1), (s * 0.34, -0.76, 0.68))
    obj["belt_top_height"] = 0.2
    obj["belt_center"] = [0, 0.15, 0.2]
    obj["belt_size"] = [Wd - 0.22, L - 0.35]
    return obj


# ------------------------------------------------------------------- main
def export_item(obj, out):
    kids = [c for c in obj.children]
    saved = obj.location.copy()
    obj.location = (0, 0, 0)
    bpy.context.view_layer.update()
    C.export_glb(os.path.join(out, obj.name + ".glb"), [obj] + kids)
    obj.location = saved


def main():
    C.reset_scene()
    out = os.path.join(C.out_dir(), "equipment")
    make_rack((0, 1.2, 0))
    make_bench((0, 1.0, 0))
    make_barbell((0, 0.6, 1.38))
    make_treadmill((2.4, 1.0, 0))
    for i, (kg, r, t, col) in enumerate(BUMPERS):
        make_plate(kg, r, t, col, (-1.8 + i * 0.12, -0.6, 0.23))
    for i, (kg, r, t) in enumerate(IRON):
        make_plate(kg, r, t, "plate_iron", (-1.8 + len(BUMPERS) * 0.12, -0.6, 0.23))
    for i, (kg, r, hl) in enumerate(DUMBBELLS):
        make_dumbbell(kg, r, hl, (0.6 + i * 0.0, -0.9 + i * 0.22, 0.1))
    make_kettlebell((1.6, -0.6, 0.1))

    for o in ITEMS:
        export_item(o, out)
    for o in ITEMS:
        o.location = Vector(o["showcase_location"])
    # cosmetic: lay plates and bells in the showcase so they look natural
    C.save_blend(os.path.join(out, "gym_equipment.blend"))
    # one combined file too, handy for dropping everything into a test level
    C.export_glb(os.path.join(out, "_all_equipment.glb"), None)


if __name__ == "__main__":
    main()
