"""Shared helpers for the gym-game art scripts (Blender 4.2+ / 5.x).

Everything is built from code, so the assets can be regenerated any time.
Units are meters. Blender is Z-up; characters face -Y (glTF/Godot front +Z).
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

# ---------------------------------------------------------------- palette
# Saturated, flat colors that read well under a 2-3 band toon shader.
PALETTE = {
    "skin":        (0.96, 0.72, 0.55),
    "skin_dark":   (0.55, 0.36, 0.24),
    "hair":        (0.24, 0.15, 0.09),
    "shorts":      (0.13, 0.36, 0.86),
    "shoes":       (0.95, 0.95, 0.95),
    "sole":        (0.92, 0.25, 0.20),
    "eye_white":   (1.00, 1.00, 1.00),
    "pupil":       (0.04, 0.04, 0.06),
    "brow":        (0.18, 0.11, 0.07),
    "steel":       (0.62, 0.65, 0.70),
    "chrome":      (0.85, 0.87, 0.90),
    "frame":       (0.17, 0.18, 0.21),
    "rubber":      (0.09, 0.09, 0.10),
    "accent":      (1.00, 0.78, 0.10),
    "pad":         (0.85, 0.16, 0.17),
    "belt":        (0.12, 0.12, 0.13),
    "screen":      (0.20, 0.95, 0.55),
    "plate_25":    (0.90, 0.17, 0.15),   # red
    "plate_20":    (0.13, 0.40, 0.92),   # blue
    "plate_15":    (1.00, 0.80, 0.10),   # yellow
    "plate_10":    (0.20, 0.75, 0.30),   # green
    "plate_5":     (0.95, 0.95, 0.95),   # white
    "plate_iron":  (0.22, 0.22, 0.24),
}

# Materials that glow a little (exported as emissive).
EMISSIVE = {"screen": 2.0}
# Materials that are a bit shiny (low roughness, metallic) - only a hint for Godot.
METALLIC = {"steel": 0.8, "chrome": 1.0}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.objects, bpy.data.armatures):
        for block in list(coll):
            coll.remove(block)


def material(name):
    """Get or create a flat toon-palette material called `name`."""
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    rgb = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.35 if name in METALLIC else 0.9
    bsdf.inputs["Metallic"].default_value = METALLIC.get(name, 0.0)
    if name in EMISSIVE:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = EMISSIVE[name]
    mat.diffuse_color = (*rgb, 1.0)
    return mat


def new_object(name, bm, mat_names, parent=None):
    """Turn a bmesh into an object. `mat_names` is the list of slot materials."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    for m in mat_names:
        me.materials.append(material(m))
    if parent:
        obj.parent = parent
    return obj


def set_active(obj, select_only=True):
    if select_only:
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def shade(obj, smooth=True, angle_deg=40.0):
    """Smooth shading with sharp edges past `angle_deg` (keeps hard-surface crisp)."""
    me = obj.data
    for p in me.polygons:
        p.use_smooth = smooth
    if smooth and angle_deg < 180:
        set_active(obj)
        try:   # Blender 4.1+: marks sharp edges directly, no extra modifier
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle_deg))
        except Exception:
            me.use_auto_smooth = True          # Blender 3.x / 4.0
            me.auto_smooth_angle = math.radians(angle_deg)


def ensure_uvs(obj, angle_deg=66.0):
    """Give a mesh UVs (Smart UV Project) so Godot can build tangents and you can add decals."""
    if obj.type != "MESH" or obj.data.uv_layers:
        return
    set_active(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle_deg), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")


def apply_modifiers(obj):
    set_active(obj)
    for m in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def bevel(obj, width=0.004, segments=2, angle_deg=35.0):
    m = obj.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle_deg)
    m.harden_normals = False
    apply_modifiers(obj)


def join(objs, name):
    objs = [o for o in objs if o]
    set_active(objs[0])
    for o in objs[1:]:
        o.select_set(True)
    bpy.ops.object.join()
    out = bpy.context.view_layer.objects.active
    out.name = name
    out.data.name = name
    return out


# ------------------------------------------------------------ bmesh shapes
def _mat_index(bm_faces, idx):
    for f in bm_faces:
        f.material_index = idx


def bm_box(bm, size, center=(0, 0, 0), mat=0):
    sx, sy, sz = size
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    bmesh.ops.scale(bm, vec=Vector((sx, sy, sz)), verts=verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=verts)
    faces = {f for v in verts for f in v.link_faces}
    _mat_index(faces, mat)
    return verts


def bm_cylinder(bm, radius, depth, center=(0, 0, 0), axis="Z", segments=16, mat=0,
                radius2=None):
    """Cylinder (or cone if radius2) along an axis, centered on `center`."""
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                                radius1=radius, radius2=radius if radius2 is None else radius2,
                                depth=depth)
    verts = res["verts"]
    rot = {"Z": Matrix.Identity(3),
           "X": Matrix.Rotation(math.radians(90), 3, "Y"),
           "Y": Matrix.Rotation(math.radians(90), 3, "X")}[axis]
    bmesh.ops.rotate(bm, verts=verts, cent=Vector((0, 0, 0)), matrix=rot)
    bmesh.ops.translate(bm, vec=Vector(center), verts=verts)
    faces = {f for v in verts for f in v.link_faces}
    _mat_index(faces, mat)
    return verts


def bm_tube(bm, r_out, r_in, depth, center=(0, 0, 0), axis="Z", segments=24, mat=0):
    """A ring / washer (weight plate, collar) along an axis."""
    verts_all = []
    outer, inner = [], []
    for ring_r, store in ((r_out, outer), (r_in, inner)):
        for zsign in (-1, 1):
            row = []
            for i in range(segments):
                a = 2 * math.pi * i / segments
                row.append(bm.verts.new((ring_r * math.cos(a), ring_r * math.sin(a), zsign * depth / 2)))
            store.append(row)
    faces = []
    n = segments
    for i in range(n):
        j = (i + 1) % n
        o0, o1 = outer
        i0, i1 = inner
        faces.append(bm.faces.new((o0[i], o0[j], o1[j], o1[i])))      # outer wall
        faces.append(bm.faces.new((i0[j], i0[i], i1[i], i1[j])))      # inner wall
        faces.append(bm.faces.new((o1[i], o1[j], i1[j], i1[i])))      # top
        faces.append(bm.faces.new((o0[j], o0[i], i0[i], i0[j])))      # bottom
    for row in outer + inner:
        verts_all += row
    rot = {"Z": Matrix.Identity(3),
           "X": Matrix.Rotation(math.radians(90), 3, "Y"),
           "Y": Matrix.Rotation(math.radians(90), 3, "X")}[axis]
    bmesh.ops.rotate(bm, verts=verts_all, cent=Vector((0, 0, 0)), matrix=rot)
    bmesh.ops.translate(bm, vec=Vector(center), verts=verts_all)
    _mat_index(faces, mat)
    return verts_all


def bm_sphere(bm, radius, center=(0, 0, 0), scale=(1, 1, 1), segments=16, rings=10, mat=0):
    res = bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    verts = res["verts"]
    bmesh.ops.scale(bm, vec=Vector(scale), verts=verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=verts)
    faces = {f for v in verts for f in v.link_faces}
    _mat_index(faces, mat)
    return verts


def bm_capsule_between(bm, p0, p1, r0, r1, segments=16, mat=0):
    """Tapered capsule from p0 (radius r0) to p1 (radius r1)."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    length = d.length
    res = bmesh.ops.create_cone(bm, cap_ends=False, segments=segments, radius1=r0, radius2=r1, depth=length)
    verts = list(res["verts"])
    verts += bm_sphere(bm, r0, (0, 0, -length / 2), segments=segments, rings=8)
    verts += bm_sphere(bm, r1, (0, 0, length / 2), segments=segments, rings=8)
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
    bmesh.ops.rotate(bm, verts=verts, cent=Vector((0, 0, 0)), matrix=rot)
    bmesh.ops.translate(bm, vec=(p0 + p1) / 2, verts=verts)
    faces = {f for v in verts for f in v.link_faces}
    _mat_index(faces, mat)
    return verts


# ------------------------------------------------------------- collisions
def add_collision_box(parent, size, center, name_suffix="-colonly"):
    """Invisible box Godot turns into a collision shape on import (name suffix rule)."""
    bm = bmesh.new()
    bm_box(bm, size, center)
    obj = new_object(parent.name + "_box" + name_suffix, bm, [])
    return _as_collider(obj, parent)


def _as_collider(obj, parent):
    obj.parent = parent
    obj.display_type = "WIRE"
    obj.hide_render = True
    return obj


def add_collision_convex(parent, src_bm_builder, name_suffix="-convcolonly"):
    bm = bmesh.new()
    src_bm_builder(bm)
    obj = new_object(parent.name + "_hull" + name_suffix, bm, [])
    return _as_collider(obj, parent)


# ------------------------------------------------------------------ export
def export_glb(path, objects=None, with_skin=False, with_morphs=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if objects is not None:
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        for o in objects:
            o.select_set(True)
    kwargs = dict(filepath=path, export_format="GLB", use_selection=objects is not None,
                  export_apply=not (with_skin or with_morphs), export_yup=True,
                  export_skins=with_skin, export_morph=with_morphs,
                  export_morph_normal=with_morphs, export_animations=False,
                  export_materials="EXPORT")
    try:
        bpy.ops.export_scene.gltf(**kwargs)
    except TypeError:
        kwargs.pop("export_morph_normal")
        bpy.ops.export_scene.gltf(**kwargs)
    print("exported", path)


def save_blend(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    print("saved", path)


def out_dir():
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.normpath(os.environ.get("GYM_ART_OUT", os.path.join(here, "..", "output")))
