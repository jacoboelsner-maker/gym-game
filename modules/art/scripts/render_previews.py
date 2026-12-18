"""Render preview images of the generated assets (Cycles, CPU).

Run after build: blender --background --python scripts/render_previews.py
Writes output/previews/*.png
"""
import math
import os
import sys
import bpy
from mathutils import Vector, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C

# copied from body-morph/body_stats.gd PRESETS
PRESETS = {
    "skinny": {"fat": 0.02, "core": 0.1},
    "average": {"fat": 0.3, "chest": 0.25, "shoulders": 0.25, "back": 0.25, "arms": 0.25, "forearms": 0.25, "core": 0.2, "glutes": 0.3, "quads": 0.3, "calves": 0.3, "neck": 0.2},
    "dad_bod": {"fat": 0.9, "chest": 0.2, "shoulders": 0.2, "back": 0.2, "arms": 0.25, "forearms": 0.35, "core": 0.0, "glutes": 0.2, "quads": 0.3, "calves": 0.3, "neck": 0.2},
    "gym_bro": {"fat": 0.12, "chest": 0.95, "shoulders": 0.85, "back": 0.6, "arms": 1.0, "forearms": 0.6, "core": 0.7, "glutes": 0.1, "quads": 0.05, "calves": 0.0, "neck": 0.5},
    "bodybuilder": {"fat": 0.03, "chest": 1.0, "shoulders": 1.0, "back": 1.0, "arms": 1.0, "forearms": 0.9, "core": 1.0, "glutes": 0.8, "quads": 1.0, "calves": 0.9, "neck": 0.8},
    "strongman": {"fat": 0.75, "chest": 0.85, "shoulders": 0.9, "back": 1.0, "arms": 0.8, "forearms": 1.0, "core": 0.2, "glutes": 0.9, "quads": 0.95, "calves": 0.8, "neck": 1.0},
}


def setup_render(res=(1600, 800), samples=24):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("W") if not sc.world else sc.world
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.82, 0.86, 0.92, 1)
    bg.inputs[1].default_value = 0.9
    sc.view_settings.view_transform = "Standard"
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = Euler((math.radians(50), math.radians(10), math.radians(-30)))
    sc.collection.objects.link(sun)
    # floor
    bpy.ops.mesh.primitive_plane_add(size=40)
    floor = bpy.context.active_object
    m = bpy.data.materials.new("floor")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.55, 0.6, 1)
    floor.data.materials.append(m)


def camera(loc, target, lens=50):
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = lens
    bpy.context.scene.collection.objects.link(cam)
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def render(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("rendered", path)


def rot(rig, bone, axis, deg):
    """Rotate a pose bone around a WORLD axis (rest pose space)."""
    import mathutils
    b = rig.pose.bones[bone]
    b.rotation_mode = "QUATERNION"
    q = mathutils.Quaternion(axis, math.radians(deg))
    rest = b.bone.matrix_local.to_quaternion()
    b.rotation_quaternion = rest.inverted() @ q @ rest


def character_lineup(out):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(out, "character", "gym_character.blend"))
    rig = bpy.data.objects["GymRig"]
    body = bpy.data.objects["GymCharacter"]
    setup_render((2400, 900))
    names = list(PRESETS)
    for i, pname in enumerate(names):
        if i == 0:
            r, b = rig, body
        else:
            r = rig.copy(); r.data = rig.data.copy()
            b = body.copy(); b.data = body.data.copy()
            bpy.context.scene.collection.objects.link(r)
            bpy.context.scene.collection.objects.link(b)
            b.parent = r
            b.modifiers["Armature"].object = r
        r.location.x = (i - (len(names) - 1) / 2) * 1.0
        r.rotation_euler.z = math.radians(-20)
        for kb in b.data.shape_keys.key_blocks[1:]:
            kb.value = PRESETS[pname].get(kb.name, 0.0)
        # relaxed pose (arms down) so we also see the skinning work
        rot(r, "LeftUpperArm", (0, 1, 0), 62)
        rot(r, "RightUpperArm", (0, 1, 0), -62)
        rot(r, "LeftLowerArm", (0, 0, 1), 15)
        rot(r, "RightLowerArm", (0, 0, 1), -15)
        if pname == "gym_bro":
            b.data.shape_keys.key_blocks["face_angry"].value = 1.0
        if pname == "dad_bod":
            b.data.shape_keys.key_blocks["face_blink"].value = 1.0
    camera((0, -6.4, 1.5), (0, 0, 0.95), lens=40)
    render(os.path.join(out, "previews", "character_presets.png"))


def character_pose_test(out):
    """Bend elbows, knees and spine to check the automatic weights."""
    bpy.ops.wm.open_mainfile(filepath=os.path.join(out, "character", "gym_character.blend"))
    rig = bpy.data.objects["GymRig"]
    body = bpy.data.objects["GymCharacter"]
    setup_render((1200, 1000))
    for kb in body.data.shape_keys.key_blocks[1:]:
        kb.value = PRESETS["bodybuilder"].get(kb.name, 0.0)
    rot = lambda *a: globals()["rot"](rig, *a)
    # double-biceps flex: upper arms stay, forearms up 100 degrees
    rot("LeftLowerArm", (0, 1, 0), -100)
    rot("RightLowerArm", (0, 1, 0), 100)
    rot("LeftUpperLeg", (1, 0, 0), 35)
    rot("LeftLowerLeg", (1, 0, 0), -60)
    rot("Spine", (1, 0, 0), 10)
    rot("Head", (0, 0, 1), 15)
    rig.rotation_euler.z = math.radians(-25)
    camera((0, -4.2, 1.3), (0, 0, 1.0), lens=45)
    render(os.path.join(out, "previews", "character_pose_test.png"))


def equipment_showcase(out):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(out, "equipment", "gym_equipment.blend"))
    setup_render((1800, 1000))
    camera((4.2, -6.5, 3.6), (0.3, 0.6, 0.5), lens=35)
    render(os.path.join(out, "previews", "equipment.png"))


if __name__ == "__main__":
    out = C.out_dir()
    what = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
    if "all" in what or "character" in what:
        character_lineup(out)
        character_pose_test(out)
    if ("all" in what or "equipment" in what) and os.path.exists(os.path.join(out, "equipment", "gym_equipment.blend")):
        equipment_showcase(out)
