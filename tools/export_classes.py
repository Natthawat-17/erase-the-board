"""Exports the six class characters from the user's Cleaner.blend as ONE FBX for Roblox.

    blender -b "D:/Downloads/Cleaner.blend" --python tools/export_classes.py

The source file has 221 loose meshes with flat material colours and no UVs, which Roblox would import without any
colour. So every character is merged into one mesh and every face gets UVs pointing at its colour's swatch in
models/class_palette.png (same trick as etb_palette.png). Materials with emission >= 0.8 (cyan/violet/star glows) go
into a separate <Name>_Glow mesh so the game can make it Neon.
Outputs: models/fbx/ClassSet.fbx, models/class_palette.png, models/previews/ClassSet_*.png
Meshes: Class_Cleaner, Class_Engineer, Class_InkAlchemist, Class_InkCollector, Class_MechaPilot, Class_VoidEraser (+ _Glow)
"""
import bpy, bmesh, math, os, struct, zlib
from mathutils import Vector

OUT = r"D:\roblox\CLEANTHEBOARD\models"
os.makedirs(os.path.join(OUT, "fbx"), exist_ok=True)
os.makedirs(os.path.join(OUT, "previews"), exist_ok=True)
ROOTS = ["Cleaner", "Engineer", "InkAlchemist", "InkCollector", "MechaPilot", "VoidEraser"]
GLOW_MIN = 0.8
GRID, CELL = 8, 8


def to_srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * (c ** (1 / 2.4)) - 0.055


def mat_info(m):
    bs = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    col = tuple(bs.inputs["Base Color"].default_value[:3])
    em = bs.inputs["Emission Strength"].default_value if "Emission Strength" in bs.inputs else 0
    return col, em


# palette: one cell per distinct sRGB colour
cells = {}
mat_cell, mat_glow = {}, {}
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    col, em = mat_info(m)
    rgb = tuple(min(255, max(0, round(to_srgb(c) * 255))) for c in col)
    if rgb not in cells:
        cells[rgb] = len(cells)
    mat_cell[m.name] = cells[rgb]
    mat_glow[m.name] = em >= GLOW_MIN
assert len(cells) <= GRID * GRID, len(cells)


def write_palette(path):
    size = GRID * CELL
    order = sorted(cells, key=cells.get)
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            i = (y // CELL) * GRID + (x // CELL)
            row += bytes(order[i] if i < len(order) else (255, 0, 255))
        rows.append(bytes(row))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


PAL_PATH = os.path.join(OUT, "class_palette.png")
write_palette(PAL_PATH)

img = bpy.data.images.load(PAL_PATH)
pm = bpy.data.materials.new("ETB_ClassPalette")
pm.use_nodes = True
bsdf = next(n for n in pm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
tex = pm.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = img
tex.interpolation = "Closest"
pm.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.7


def uv_of(i):
    return ((i % GRID + 0.5) / GRID, 1 - (i // GRID + 0.5) / GRID)


def descendants(o):
    out = []
    for c in o.children:
        out.append(c)
        out += descendants(c)
    return out


new_objs = {}
report = {}
for name in ROOTS:
    root = bpy.data.objects[name + "_root"]
    parts = {False: bmesh.new(), True: bmesh.new()}
    for g in parts.values():
        g.loops.layers.uv.new("UVMap")
    for o in descendants(root):
        if o.type != "MESH":
            continue
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.transform(bm, matrix=o.matrix_world, verts=bm.verts)
        if o.matrix_world.determinant() < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        for f in bm.faces:
            slot = o.material_slots[f.material_index].material if f.material_index < len(o.material_slots) else None
            mname = slot.name if slot else None
            cell = mat_cell.get(mname, 0)
            glow = mat_glow.get(mname, False)
            tgt = parts[glow]
            vs = [tgt.verts.new(v.co) for v in f.verts]
            nf = tgt.faces.new(vs)
            nf.smooth = f.smooth
            uv = tgt.loops.layers.uv.active
            for l in nf.loops:
                l[uv].uv = uv_of(cell)
        bm.free()
    for glow, bm in parts.items():
        if not bm.faces:
            bm.free()
            continue
        # move the origin to the character's root so every mesh sits at its own spot
        bmesh.ops.translate(bm, vec=-root.matrix_world.translation, verts=bm.verts)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new("Class_" + name + ("_Glow" if glow else ""))
        bm.to_mesh(mesh)
        tris = len(mesh.polygons)
        bm.free()
        mesh.materials.append(pm)
        ob = bpy.data.objects.new(mesh.name, mesh)
        ob.location = root.matrix_world.translation
        bpy.context.scene.collection.objects.link(ob)
        new_objs[mesh.name] = ob
        d = ob.dimensions
        report[mesh.name] = {"tris": tris, "size": [round(d.x, 2), round(d.y, 2), round(d.z, 2)]}

# remove the source objects so only the merged meshes export
for o in list(bpy.data.objects):
    if o.name not in new_objs:
        bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.object.select_all(action="DESELECT")
for o in new_objs.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = next(iter(new_objs.values()))
path = os.path.join(OUT, "fbx", "ClassSet.fbx")
bpy.ops.export_scene.fbx(
    filepath=path, use_selection=True, object_types={"MESH"}, path_mode="COPY", embed_textures=True,
    apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="EDGE", use_triangles=True, bake_anim=False,
)

# preview: all six side by side, front view
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"
sh.color_type = "TEXTURE"
sh.show_shadows = False
sc.display.render_aa = "8"
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("W")
w.color = (0.82, 0.85, 0.9)
sc.world = w
cd = bpy.data.cameras.new("C")
cd.type = "ORTHO"
cd.ortho_scale = 38
cd.clip_end = 2000
cam = bpy.data.objects.new("C", cd)
sc.collection.objects.link(cam)
cam.location = (15, -100, 3.2)
cam.rotation_euler = (math.radians(90), 0, 0)
sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = 2000, 420
sc.render.filepath = os.path.join(OUT, "previews", "ClassSet_front.png")
bpy.ops.render.render(write_still=True)
print("CLASS_REPORT", report, "colours", len(cells), "fbx", os.path.getsize(path))
