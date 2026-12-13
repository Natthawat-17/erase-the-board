# Blender (background): Haunted Library models sculpted by Claude -> models/fbx/<name>.fbx
# usage: blender -b --factory-startup --python tools/build_library_models.py
# Low-poly, flat colours (one material per colour, no textures). Blender units = metres; front = -Y.
import bpy, bmesh, math, os

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "models", "fbx")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgb, emit=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = 0.8
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*rgb, 1)
        b.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = (*rgb, 1)
    return m


def obj_from_bm(name, bm, material):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material)
    return o


def curved_slab(name, x0, x1, depth, thick, lift, segs, material, z0=0.0):
    """A page block from x0 to x1 (Y = depth, centred), top curving up by `lift` toward the spine side (x near 0)."""
    bm = bmesh.new()
    rows = []
    for i in range(segs + 1):
        t = i / segs
        x = x0 + (x1 - x0) * t
        # rise near the spine (|x| small), with a soft roll at the outer edge
        s = 1 - abs(x) / max(abs(x0), abs(x1))
        z = z0 + lift * (math.sin(s * math.pi * 0.5) ** 1.5)
        rows.append((x, z))
    vs_top, vs_bot = [], []
    for x, z in rows:
        vs_top.append((bm.verts.new((x, -depth / 2, z + thick)), bm.verts.new((x, depth / 2, z + thick))))
        vs_bot.append((bm.verts.new((x, -depth / 2, z0)), bm.verts.new((x, depth / 2, z0))))
    for i in range(segs):
        a, b = vs_top[i], vs_top[i + 1]
        bm.faces.new((a[0], b[0], b[1], a[1]))  # top
        c, d = vs_bot[i], vs_bot[i + 1]
        bm.faces.new((c[1], d[1], d[0], c[0]))  # bottom
        bm.faces.new((c[0], d[0], b[0], a[0]))  # front side
        bm.faces.new((a[1], b[1], d[1], c[1]))  # back side
    for idx in (0, segs):
        t, b = vs_top[idx], vs_bot[idx]
        f = bm.faces.new((b[0], t[0], t[1], b[1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj_from_bm(name, bm, material)


def box(name, size, loc, material, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    o = obj_from_bm(name, bm, material)
    o.location = loc
    o.rotation_euler = rot
    return o


def export(name):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".fbx")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_UNITS", axis_forward="-Z", axis_up="Y", mesh_smooth_type="FACE")
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects}
    print("EXPORTED", path, tris)


# ---------------------------------------------------------------------------------------------------------------------
# GiantBook: open spell book lying on the stage, pages facing up. 10 m wide (spine along Y at x = 0), 7 m deep.
# Asymmetric marker for orientation checks: the bookmark ribbon hangs out of the FRONT (-Y) edge on the RIGHT page (+X).
reset()
COVER = mat("Book_Cover", (0.20, 0.05, 0.32))
PAGE = mat("Book_Page", (0.93, 0.88, 0.76))
EDGE = mat("Book_PageEdge", (0.80, 0.72, 0.58))
GOLD = mat("Book_Gold", (0.95, 0.62, 0.12))
RIBBON = mat("Book_Ribbon", (0.75, 0.10, 0.35))

W, DEP = 10.0, 7.0
# covers: two thin slabs angled slightly up toward the spine
for side, nm in ((-1, "Book_CoverL"), (1, "Book_CoverR")):
    o = box(nm, (W / 2 + 0.25, DEP + 0.5, 0.18), (side * (W / 4 + 0.05), 0, 0.09), COVER)
# spine block under the middle
box("Book_Spine", (0.9, DEP + 0.5, 0.5), (0, 0, 0.1), COVER)
# page blocks (thick stacks) with curved tops
# pages (v3): each page is a FLAT slab that slopes up toward the spine (a shallow V, like an open book), so each page
# can carry one flat erasable board. Rise at the spine = PAGE_RISE over the page width (4.7 m): ~7.3 degrees.
# tools/build_library.luau uses the same numbers (PAGE_RISE / PAGE_RUN) to tilt the boards.
PAGE_RISE = 0.0  # v4: flat again (the book stands upright with ONE board across both pages)
curved_slab("Book_PagesL", -W / 2 + 0.15, -0.08, DEP - 0.2, 0.55, PAGE_RISE, 1, EDGE, 0.18)
curved_slab("Book_PagesR", 0.08, W / 2 - 0.15, DEP - 0.2, 0.55, PAGE_RISE, 1, EDGE, 0.18)
curved_slab("Book_PageL", -W / 2 + 0.2, -0.1, DEP - 0.3, 0.04, PAGE_RISE, 1, PAGE, 0.18 + 0.56)
curved_slab("Book_PageR", 0.1, W / 2 - 0.2, DEP - 0.3, 0.04, PAGE_RISE, 1, PAGE, 0.18 + 0.56)
# gold corner caps on the covers
for sx in (-1, 1):
    for sy in (-1, 1):
        box("Book_Corner", (0.6, 0.6, 0.22), (sx * (W / 2 - 0.1), sy * (DEP / 2 + 0.05), 0.09), GOLD)
# bookmark ribbon: right page, hanging out of the front edge
box("Book_Ribbon", (0.35, 1.4, 0.04), (2.2, -DEP / 2 - 0.4, 0.5), RIBBON, (math.radians(-35), 0, 0))
export("LibraryGiantBook")
