"""Class OUTFITS: the six class characters cut into body pieces so they can be worn by a player's rig.

    blender -b "D:/Downloads/Cleaner.blend" --python tools/export_class_outfits.py

The source file has 221 loose meshes with flat material colours and no UVs, which Roblox would import without any
colour. So every character is merged into one mesh and every face gets UVs pointing at its colour's swatch in
models/class_palette.png (same trick as etb_palette.png). Materials with emission >= 0.8 (cyan/violet/star glows) go
into a separate <Name>_Glow mesh so the game can make it Neon.
Outputs: models/fbx/ClassOutfits.fbx (+ the same models/class_palette.png). Meshes: Out_<Class>_<Part>[_Glow], Part = Head Torso ArmL ArmR LegL LegR.
Every piece keeps the class-local coordinates (feet at the origin, front -Y) and all classes overlap at the origin: the game puts
each piece on the matching limb (ServerScriptService.Core.Outfit).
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



PARTS = ["Head", "Torso", "ArmL", "ArmR", "LegL", "LegR", "Cape"]

# Void Eraser: the staff rested on the RIGHT shoulder; the player holds the cleaning tool in the right hand, so the staff is
# mirrored to the LEFT side, moved down into the left hand (stick bottom near the knee) and becomes part of ArmL (swings with it).
# (Moved 0.8 to the front so it is held in front of the big sleeve instead of inside it.)
STAFF_DX, STAFF_DY, STAFF_DZ = -0.43, -0.8, -2.09
def moved_staff(cls, name):
    return cls == "VoidEraser" and "_Staff" in name

# Capes become their own piece (Out_<Class>_Cape) so the game can swing them (OutfitMotion on the client).
CAPES = {"VoidEraser": ("_Torso_DPURPLE", "_Torso_LPURPLE", "_Torso_PURPLE")}
def is_cape(cls, name):
    return any(name.endswith(t) or (t + ".") in name for t in CAPES.get(cls, ()))


def part_of(cls, name):
    for tag, part in (("_Head", "Head"), ("_Torso", "Torso"), ("_ArmL", "ArmL"), ("_ArmR", "ArmR"), ("_LegL", "LegL"), ("_LegR", "LegR"),
                      ("_Hose", "Torso"), ("_Staff", "Torso")):
        if tag in name:
            return part
    # the Cleaner has plain names
    side = "L" if name.endswith("_L") else ("R" if name.endswith("_R") else "")
    base = name.rsplit("_", 1)[0] if side else name
    if side:
        if base.startswith(("Sleeve", "Forearm", "Glove")):
            return "Arm" + side
        return "Leg" + side
    if base.startswith(("Head", "Hair", "Ears", "Face", "Cap")):
        return "Head"
    return "Torso"


def descendants(o):
    out = []
    for c in o.children:
        out.append(c)
        out += descendants(c)
    return out


pieces = {}
count = {}
for cls in ROOTS:
    root = bpy.data.objects[cls + "_root"]
    rt = root.matrix_world.translation.copy()
    bms = {}
    for o in descendants(root):
        if o.type != "MESH":
            continue
        part = part_of(cls, o.name)
        mirror = moved_staff(cls, o.name)
        if mirror:
            part = "ArmL"
        elif is_cape(cls, o.name):
            part = "Cape"
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.transform(bm, matrix=o.matrix_world, verts=bm.verts)
        if o.matrix_world.determinant() < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        for f in bm.faces:
            slot = o.material_slots[f.material_index].material if f.material_index < len(o.material_slots) else None
            mname = slot.name if slot else None
            glow = mat_glow.get(mname, False)
            key = (part, glow)
            if key not in bms:
                t = bmesh.new()
                t.loops.layers.uv.new("UVMap")
                bms[key] = t
            tgt = bms[key]
            if mirror:
                vs = [tgt.verts.new(Vector((-(v.co.x - rt.x) + STAFF_DX, v.co.y - rt.y + STAFF_DY, v.co.z - rt.z + STAFF_DZ))) for v in reversed(f.verts)]
            else:
                vs = [tgt.verts.new(v.co - rt) for v in f.verts]
            nf = tgt.faces.new(vs)
            nf.smooth = f.smooth
            uv = tgt.loops.layers.uv.active
            for l in nf.loops:
                l[uv].uv = uv_of(mat_cell.get(mname, 0))
        bm.free()
    for (part, glow), bm in sorted(bms.items(), key=lambda kv: (PARTS.index(kv[0][0]), kv[0][1])):
        bmesh.ops.triangulate(bm, faces=bm.faces)
        nm = "Out_%s_%s%s" % (cls, part, "_Glow" if glow else "")
        mesh = bpy.data.meshes.new(nm)
        bm.to_mesh(mesh)
        count[nm] = len(mesh.polygons)
        bm.free()
        mesh.materials.append(pm)
        ob = bpy.data.objects.new(nm, mesh)
        bpy.context.scene.collection.objects.link(ob)
        pieces[nm] = ob

for o in list(bpy.data.objects):
    if o.name not in pieces:
        bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.object.select_all(action="DESELECT")
for o in pieces.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = next(iter(pieces.values()))
path = os.path.join(OUT, "fbx", os.environ.get("OUTFIT_FBX", "ClassOutfits.fbx"))
bpy.ops.export_scene.fbx(
    filepath=path, use_selection=True, object_types={"MESH"}, path_mode="COPY", embed_textures=True,
    apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="EDGE", use_triangles=True, bake_anim=False,
)
print("OUTFIT_REPORT", len(pieces), "pieces; tris", sum(count.values()), "biggest", max(count.items(), key=lambda kv: kv[1]), "fbx", os.path.getsize(path))
print("OUTFIT_PARTS", {c: sorted(n.split("_", 2)[2] for n in pieces if n.startswith("Out_%s_" % c)) for c in ROOTS})
