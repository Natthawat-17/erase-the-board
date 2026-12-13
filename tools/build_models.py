"""Builds the ERASE THE BOARD low-poly models in Blender (run headless):

    blender -b --factory-startup --python tools/build_models.py

1 Blender unit = 1 Roblox stud. Front of every asset faces -Y. Z is up.
All meshes share ONE tiny palette texture (models/etb_palette.png): every face's
UVs sit inside one colour cell, so recolouring = repainting a cell in the PNG.
Outputs: models/etb_models.blend, models/fbx/*.fbx, models/previews/*.png
"""
import bpy, bmesh, math, os, struct, zlib, json
from mathutils import Matrix, Vector, Euler

OUT = r"D:\roblox\CLEANTHEBOARD\models"
os.makedirs(os.path.join(OUT, "fbx"), exist_ok=True)
os.makedirs(os.path.join(OUT, "previews"), exist_ok=True)

# ---------------------------------------------------------------- palette
PAL = {
    "wood": (226, 158, 66), "wood_dark": (186, 118, 44), "wood_light": (244, 190, 108),
    "teal": (22, 166, 160), "teal_dark": (14, 118, 120), "teal_light": (70, 214, 204),
    "white": (246, 246, 246), "offwhite": (224, 228, 233), "grey": (158, 163, 173),
    "grey_dark": (92, 97, 108), "charcoal": (58, 61, 69), "black": (28, 28, 33),
    "red": (232, 54, 60), "blue": (40, 110, 232), "green": (48, 190, 84),
    "yellow": (255, 204, 40), "cyan": (96, 214, 255), "cyan_light": (190, 240, 255),
    "cream": (252, 238, 204), "cardboard": (206, 156, 98), "purple": (150, 80, 220),
    "pink": (255, 96, 170), "orange": (255, 140, 40), "board": (252, 253, 255),
    # appended later (keep order: cell index = position in this dict)
    "ink_navy": (22, 28, 74), "ink_blue": (44, 82, 196), "ink_violet": (92, 50, 168),
    "indigo": (62, 56, 128), "indigo_dark": (40, 36, 90), "amber": (255, 222, 128),
    "yellow_dark": (222, 158, 22),
    "lavender": (214, 156, 236), "lavender_light": (230, 188, 244), "lavender_pale": (228, 178, 246),
    "robe": (92, 36, 100), "robe_dark": (74, 28, 82), "robe_light": (140, 50, 146),
    "lavender_dark": (180, 120, 206), "ghost_gold": (246, 188, 36), "gem_yellow": (252, 232, 88),
    "iris": (184, 48, 150), "book_purple": (112, 42, 120),
    "lbook_cover": (130, 50, 136), "lbook_dark": (98, 36, 106), "page_cream": (246, 220, 188), "eye_glow": (250, 234, 255),
    "eraser_pink": (242, 82, 140), "eraser_pink_dark": (222, 56, 118), "eraser_cream": (246, 228, 194),
    "crystal": (0, 240, 206), "crystal_light": (150, 255, 236),
}
NAMES = list(PAL)
GRID, CELL = 8, 8


def write_palette(path):
    size = GRID * CELL
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            i = (y // CELL) * GRID + (x // CELL)
            row += bytes(PAL[NAMES[i]] if i < len(NAMES) else (255, 0, 255))
        rows.append(bytes(row))
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def uv_of(color):
    i = NAMES.index(color)
    return ((i % GRID + 0.5) / GRID, 1 - (i // GRID + 0.5) / GRID)


PALETTE_PATH = os.path.join(OUT, "etb_palette.png")
write_palette(PALETTE_PATH)

# ---------------------------------------------------------------- scene reset
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for c in list(bpy.data.collections):
    bpy.data.collections.remove(c)
scene = bpy.context.scene

img = bpy.data.images.load(PALETTE_PATH)
mat = bpy.data.materials.new("ETB_Palette")
mat.use_nodes = True
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = img
tex.interpolation = "Closest"
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.7

FONT = None
# Fredoka One = the font the in-game signs use (Roblox ships it with Studio), so 3D text matches them
import glob
_fredoka = sorted(glob.glob(os.path.expandvars(r"%LOCALAPPDATA%\Roblox\Versions\*\content\fonts\FredokaOne-Regular.ttf")),
                  key=os.path.getmtime, reverse=True)
for p in _fredoka[:1] + [r"C:\Windows\Fonts\arialbd.ttf", r"C:\Windows\Fonts\segoeuib.ttf"]:
    if os.path.exists(p):
        FONT = bpy.data.fonts.load(p)
        break

# ---------------------------------------------------------------- builders
TARGETS = {}  # object name -> bmesh
ASSETS = {}   # asset name -> [object names]


def T(name):
    if name not in TARGETS:
        bm = bmesh.new()
        bm.loops.layers.uv.new("UVMap")
        TARGETS[name] = bm
    return TARGETS[name]


def _finish(bm, color, loc, rot, t):
    uvl = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    u = uv_of(color)
    for f in bm.faces:
        for l in f.loops:
            l[uvl].uv = u
    M = Matrix.Translation(Vector(loc)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    bm.free()
    T(t).from_mesh(me)
    bpy.data.meshes.remove(me)


def box(t, size, loc, color, bevel=None, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel is None:
        bevel = min(0.35, min(size) * 0.14)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, profile=0.5, affect="EDGES")
    _finish(bm, color, loc, rot, t)


def _smooth(bm, limit=0.7):
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) == 2 and e.calc_face_angle() > limit:
            e.smooth = False


def cyl(t, r, depth, loc, color, axis="Z", seg=16):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=depth)
    _smooth(bm)
    rot = {"Z": (0, 0, 0), "X": (0, 90, 0), "Y": (90, 0, 0)}[axis]
    _finish(bm, color, loc, rot, t)


def ball(t, r, loc, color):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=r)
    _smooth(bm, 3)
    _finish(bm, color, loc, (0, 0, 0), t)


def poly(t, pts, thick, loc, color, rot=(0, 0, 0)):
    """pts: 2D outline in the XZ plane; extruded `thick` along Y, centred on loc."""
    bm = bmesh.new()
    a = [bm.verts.new((x, -thick / 2, z)) for x, z in pts]
    b = [bm.verts.new((x, thick / 2, z)) for x, z in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    _finish(bm, color, loc, rot, t)


def text(t, body, size, depth, loc, color, rot=(0, 0, 0)):
    """Upright text facing -Y, centred on loc."""
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = body
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.size = size
    cu.extrude = depth / 2
    cu.resolution_u = 2
    if FONT:
        cu.font = FONT
    ob = bpy.data.objects.new("txt", cu)
    scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.curves.remove(cu)
    bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.radians(90), 4, "X"), verts=bm.verts)
    _finish(bm, color, loc, rot, t)


def cart_icon(t, cx, y, cz, s, color, th=0.25):
    poly(t, [(-0.9 * s, 0.5 * s), (1.0 * s, 0.5 * s), (0.75 * s, -0.35 * s), (-0.6 * s, -0.35 * s)], th, (cx, y, cz), color)
    box(t, (0.7 * s, th, 0.18 * s), (cx - 1.25 * s, y, cz + 0.8 * s), color, 0)
    box(t, (0.18 * s, th, 0.5 * s), (cx - 0.95 * s, y, cz + 0.62 * s), color, 0, rot=(0, -18, 0))
    for dx in (-0.4, 0.55):
        cyl(t, 0.2 * s, th, (cx + dx * s, y, cz - 0.72 * s), color, "Y", 10)


def recycle_icon(t, cx, y, cz, s, color, th=0.3):
    base = [(-0.7, -0.2), (0.1, -0.2), (0.1, -0.48), (0.75, 0), (0.1, 0.48), (0.1, 0.2), (-0.7, 0.2)]
    for k in range(3):
        a = math.radians(90 + 120 * k)
        d = a + math.pi / 2
        pts = []
        for px, pz in base:
            x = px * math.cos(d) - pz * math.sin(d) + 0.82 * math.cos(a)
            z = px * math.sin(d) + pz * math.cos(d) + 0.82 * math.sin(a)
            pts.append((x * s, z * s))
        poly(t, pts, th, (cx, y, cz), color)


# ================================================================ 1. ERASER TOOL
def build_eraser():
    t = "Eraser"
    box(t, (2.3, 1.1, 0.22), (0, 0, 0.11), "charcoal", 0.04)
    box(t, (2.46, 1.26, 0.18), (0, 0, 0.31), "teal", 0.04)
    box(t, (2.4, 1.2, 0.5), (0, 0, 0.65), "white", 0.12)
    for x in (-0.62, 0.62):
        box(t, (0.26, 0.34, 0.42), (x, 0, 1.08), "teal", 0.05)
    box(t, (1.5, 0.34, 0.24), (0, 0, 1.36), "teal", 0.08)
    ASSETS["Eraser"] = [t]


# ================================================================ 2. GIANT WHITEBOARD
WB_WOOD = dict(post="wood", beam="wood", back="wood", back_dark="wood_dark", batten="wood_light",
               feet="wood_light", ledge="wood_light", sign="wood")
WB_TEAL = dict(post="teal", beam="teal", back="teal_dark", back_dark="charcoal", batten="teal",
               feet="grey", ledge="orange", sign="teal")
WB_INDIGO = dict(post="indigo", beam="orange", back="indigo_dark", back_dark="black", batten="indigo",
                 feet="indigo_dark", ledge="orange", sign="indigo")


def build_whiteboard(asset="Whiteboard", W=96, H=40, c=WB_WOOD, title="ERASE THE BOARD", bolts=False):
    f, s = asset + "_Frame", asset + "_Surface"
    mid, px = 6 + H / 2, W / 2 + 2
    box(s, (W, 0.6, H), (0, -0.3, mid), "board", 0)
    # back
    box(f, (W + 2, 1.0, H + 2), (0, 0.5, mid), c["back"], 0.1)
    z = 12
    while z <= 6 + H:
        box(f, (W + 2, 0.16, 0.3), (0, 1.02, z), c["back_dark"], 0)
        z += 7
    for x in (-W / 4, W / 4):
        box(f, (3, 0.8, H + 2), (x, 1.3, mid), c["batten"], 0.15)
    # frame
    for x in (-px, px):
        box(f, (4, 4, H + 10), (x, 0, (H + 10) / 2), c["post"], 0.4)
        box(f, (7, 14, 2.4), (x, 0, 1.2), c["feet"], 0.4)
        if bolts:
            for z in (H + 8, 4.5):
                box(f, (5, 4.8, 5), (x, 0, z), c["feet"], 0.6)
                cyl(f, 0.9, 0.5, (x, -2.45, z), "offwhite", "Y", 10)
    box(f, (W + 14, 4.4, 4), (0, 0, H + 8), c["beam"], 0.4)
    box(f, (W + 8, 3.6, 3), (0, 0, 4.5), c["post"], 0.3)
    # marker ledge
    lw = W * 0.73
    box(f, (lw, 3.2, 0.8), (0, -3.2, 6.4), c["ledge"], 0.15)
    box(f, (lw, 0.4, 0.6), (0, -4.6, 7.0), c["ledge"], 0.1)
    for x, col in ((-26, "red"), (-14, "blue"), (-2, "green")):
        box(f, (7, 1.3, 1.3), (x, -3.2, 7.45), col, 0.25)
        box(f, (1.6, 1.45, 1.45), (x - 3.4, -3.2, 7.45), "charcoal", 0.25)
    box(f, (9, 2.2, 0.8), (22, -3.2, 7.2), "charcoal", 0.15)
    box(f, (9, 2.2, 1.0), (22, -3.2, 8.1), "grey", 0.25)
    # sign
    sz = H + 14.2
    box(f, (48, 1.6, 9.5), (0, -1.6, sz), c["sign"], 0.5)
    box(f, (44.5, 0.5, 6.6), (0, -2.45, sz), "cream", 0.1)
    text(f, title, 5.6, 0.3, (0, -2.75, sz), "black")
    ASSETS[asset] = [f, s]


# ================================================================ 3. INK RECYCLING MACHINE
def build_machine():
    b, c, s = "Machine_Body", "Machine_Conveyor", "SellBin"
    box(b, (15, 11, 1.5), (0, 0, 0.75), "grey_dark", 0.3)
    box(b, (14, 10, 9.5), (0, 0, 6.25), "white", 0.7)
    box(b, (11, 7.5, 0.6), (0, 0, 11.2), "offwhite", 0.2)
    for x in (-2.6, 2.6):
        cyl(b, 1.25, 0.5, (x, 0, 11.7), "grey")
        cyl(b, 0.9, 2.0, (x, 0, 12.7), "teal")
        ball(b, 0.9, (x, 0, 13.7), "teal")
    cyl(b, 0.9, 5.2, (0, 0, 13.7), "teal", "X")
    cyl(b, 1.12, 1.0, (0, 0, 13.7), "teal_dark", "X")
    for x in (-7.3, 7.3):
        box(b, (1.0, 6, 6.5), (x, 0, 6.2), "teal", 0.35)
    # screen
    box(b, (8.4, 0.6, 4.6), (-1.2, -5.1, 5.6), "teal_dark", 0.2)
    box(b, (7.4, 0.3, 3.6), (-1.2, -5.4, 5.6), "cyan", 0.08)
    for x in (-2.4, 0.0):
        box(b, (1.4, 0.2, 1.5), (x, -5.58, 5.2), "cyan_light", 0.05)
    recycle_icon(b, -1.2, -5.1, 9.5, 1.15, "green")
    cyl(b, 0.5, 0.5, (4.4, -5.1, 3.3), "green", "Y", 12)
    cyl(b, 0.5, 0.5, (5.8, -5.1, 3.3), "red", "Y", 12)
    # back vent
    box(b, (7, 0.4, 4), (0, 5.1, 6.5), "grey", 0.12)
    for z in (5.3, 6.1, 6.9, 7.7):
        box(b, (6, 0.3, 0.45), (0, 5.3, z), "grey_dark", 0.05)
    box(b, (1.6, 5.4, 4.2), (7.6, 0, 4.3), "grey_dark", 0.3)
    # conveyor x 8 .. 24.2, belt top z 4.4
    box(c, (16.2, 4, 0.5), (16.1, 0, 4.15), "charcoal", 0.08)
    for i in range(8):
        box(c, (1.5, 3.6, 0.25), (9 + 2 * i, 0, 4.48), "grey", 0.06)
    for y in (-2.25, 2.25):
        box(c, (15, 0.5, 1.1), (15.5, y, 4.1), "grey_dark", 0.1)
        for x in (10, 21):
            box(c, (0.6, 0.6, 3.7), (x, y, 1.85), "grey_dark", 0.08)
    # bin centred x 27
    box(s, (8, 8, 0.6), (27, 0, 0.3), "teal_dark", 0.1)
    for y in (-3.65, 3.65):
        box(s, (8, 0.7, 5), (27, y, 2.5), "teal", 0.12)
        box(s, (8.7, 1.0, 0.7), (27, y * 1.03, 4.9), "teal_dark", 0.15)
    box(s, (0.7, 6.6, 3.6), (23.35, 0, 1.8), "teal", 0.12)
    box(s, (0.7, 6.6, 5), (30.65, 0, 2.5), "teal", 0.12)
    box(s, (1.0, 8.5, 0.7), (30.75, 0, 4.9), "teal_dark", 0.15)
    text(s, "SELL", 2.3, 0.25, (27, -4.05, 2.5), "white")
    ASSETS["InkMachine"] = [b, c, s]


# ================================================================ 4. CONVEYOR CARRIAGE
def build_carriage():
    f, r = "Conveyor_Frame", "Conveyor_Rollers"
    box(f, (22, 6.8, 0.5), (0, 0, 4.3), "grey_dark", 0.1)
    for sy in (-1, 1):
        box(f, (24, 0.9, 2.2), (0, 3.8 * sy, 4.5), "teal", 0.2)
        box(f, (17, 0.25, 1.3), (0, 4.3 * sy, 4.5), "yellow", 0.04)
        a = -8.3
        while a + 2.2 <= 8.5:
            poly(f, [(a, -0.65), (a + 0.9, -0.65), (a + 2.2, 0.65), (a + 1.3, 0.65)], 0.3, (0, 4.33 * sy, 4.5), "black")
            a += 2.2
        for sx in (-1, 1):
            box(f, (2.2, 1.5, 3.0), (11 * sx, 3.9 * sy, 4.5), "teal_light", 0.3)
            for z in (3.6, 5.4):
                cyl(f, 0.24, 0.3, (11 * sx, 4.65 * sy, z), "grey", "Y", 8)
            # leg + caster
            x, y = 9.5 * sx, 3.2 * sy
            box(f, (0.9, 0.9, 1.6), (x, y, 2.9), "grey_dark", 0.12)
            box(f, (1.5, 1.4, 0.3), (x, y, 2.15), "grey", 0.06)
            for dy in (-0.5, 0.5):
                box(f, (0.9, 0.16, 1.3), (x, y + dy, 1.5), "grey", 0.04)
            cyl(f, 1.0, 0.7, (x, y, 1.0), "charcoal", "Y", 16)
            cyl(f, 0.45, 0.86, (x, y, 1.0), "grey", "Y", 10)
    for sx in (-1, 1):
        box(f, (0.9, 6.7, 1.6), (11.55 * sx, 0, 4.3), "teal_dark", 0.15)
    for i in range(10):
        box(r, (1.9, 6.6, 1.0), (-9.9 + 2.2 * i, 0, 5.3), "grey", 0.2)
    ASSETS["ConveyorCarriage"] = [f, r]


# ================================================================ 5. SHOP KIOSK (2 levels)
def build_shop():
    k, st = "Shop_Kiosk", "Shop_Stairs"
    box(k, (29, 17, 0.6), (0, 0, 0.3), "wood_dark", 0.12)
    for x in (-13.4, 13.4):
        for y in (-7.4, 7.4):
            box(k, (1.3, 1.3, 10), (x, y, 5.6), "wood", 0.18)
    box(k, (26.8, 0.6, 9.6), (0, 7.6, 5.4), "wood", 0.08)
    for z in (3.0, 5.4, 7.8):
        box(k, (26.8, 0.14, 0.25), (0, 7.93, z), "wood_dark", 0)
    box(k, (0.6, 14.8, 9.6), (-13.6, 0, 5.4), "wood", 0.08)
    box(k, (0.6, 14.8, 9.6), (13.6, 0, 5.4), "teal_dark", 0.08)
    # counter (gap on the right = staff entrance)
    box(k, (23, 2.2, 3.8), (-1.5, -6.6, 2.5), "teal", 0.2)
    box(k, (23.6, 3.0, 0.5), (-1.5, -6.6, 4.65), "wood_light", 0.12)
    cart_icon(k, -1.5, -7.75, 2.5, 1.0, "white")
    box(k, (2.4, 1.8, 1.1), (6, -6.6, 5.45), "grey", 0.15)
    box(k, (1.7, 0.3, 1.2), (6, -6.1, 6.5), "grey_dark", 0.06, rot=(-15, 0, 0))
    box(k, (1.3, 0.1, 0.8), (6, -6.3, 6.5), "cyan", 0, rot=(-15, 0, 0))
    # interior shelves on the back wall
    for x in (-13, -5, 3, 11):
        box(k, (0.4, 2.2, 8.2), (x, 6.2, 4.7), "grey_dark", 0.06)
    cols = ["red", "blue", "green", "yellow", "purple", "pink", "orange", "teal_light"]
    n = 0
    for z in (3.2, 5.4, 7.6):
        box(k, (24.4, 2.2, 0.35), (-1, 6.2, z), "wood_light", 0.06)
        x = -12.0
        while x <= 10.2:
            if abs((x + 13) % 8) > 0.9 and abs((x + 13) % 8) < 7.1:  # keep clear of uprights
                if n % 3 == 2:
                    box(k, (1.5, 1.4, 1.2), (x, 6.1, z + 0.78), "cardboard", 0.1)
                else:
                    c = cols[n % len(cols)]
                    cyl(k, 0.45, 1.2, (x, 6.1, z + 0.78), c, "Z", 10)
                    cyl(k, 0.22, 0.35, (x, 6.1, z + 1.5), "white", "Z", 8)
                n += 1
            x += 1.7
    # warehouse shelving behind the shop
    for x in (-9.5, 0, 9.5):
        for y in (8.3, 10.1):
            box(k, (0.5, 0.5, 8.6), (x, y, 4.3), "grey_dark", 0.06)
    for z in (0.5, 3.2, 5.9, 8.5):
        box(k, (19.6, 2.4, 0.35), (0, 9.2, z), "grey", 0.06)
    crates = [(-7, 0.5, "cardboard"), (-3.5, 0.5, "cardboard"), (3, 0.5, "blue"), (7, 0.5, "cardboard"),
              (-6.5, 3.2, "blue"), (-2.5, 3.2, "cardboard"), (4, 3.2, "cardboard"), (7.2, 3.2, "teal_light"),
              (-6, 5.9, "cardboard"), (2.5, 5.9, "cardboard"), (6.5, 5.9, "cardboard")]
    for x, z, c in crates:
        box(k, (2.8, 1.9, 1.9), (x, 9.2, z + 1.13), c, 0.15)
    # awning
    for i in range(8):
        x = -10.5 + 3 * i
        a, b2 = ("teal", "white") if i % 2 == 0 else ("white", "teal")
        box(k, (3.0, 3.4, 0.4), (x, -9.5, 9.6), a, 0.05, rot=(15, 0, 0))
        box(k, (3.0, 0.35, 0.9), (x, -11.2, 8.7), b2, 0.1)
    # deck + railings
    box(k, (29.4, 17.4, 0.8), (0, 0, 10.4), "wood", 0.15)
    for i in range(9):
        x = -14 + 3.5 * i
        for y in (-8.2, 8.2):
            box(k, (0.6, 0.6, 3.6), (x, y, 12.6), "wood", 0.08)
    for y in (-4.9, -1.6, 1.6, 4.9):
        box(k, (0.6, 0.6, 3.6), (-14.0, y, 12.6), "wood", 0.08)
    for y in (-4.9, -1.6, 1.7):
        box(k, (0.6, 0.6, 3.6), (14.0, y, 12.6), "wood", 0.08)
    for y in (-8.2, 8.2):
        box(k, (28.8, 0.7, 0.5), (0, y, 14.5), "wood_light", 0.1)
        box(k, (28.4, 0.4, 0.4), (0, y, 12.7), "wood_light", 0.06)
    box(k, (0.7, 16.8, 0.5), (-14.0, 0, 14.5), "wood_light", 0.1)
    box(k, (0.4, 16.4, 0.4), (-14.0, 0, 12.7), "wood_light", 0.06)
    box(k, (0.7, 10.2, 0.5), (14.0, -3.2, 14.5), "wood_light", 0.1)
    box(k, (0.4, 10.0, 0.4), (14.0, -3.2, 12.7), "wood_light", 0.06)
    # roof sign
    for x in (-3, 3):
        box(k, (0.6, 0.6, 2.2), (x, -8.4, 15.6), "wood", 0.08)
    box(k, (8.6, 0.8, 5.8), (0, -8.5, 18.0), "wood", 0.4)
    box(k, (7.6, 0.6, 4.8), (0, -8.9, 18.0), "teal", 0.3)
    cart_icon(k, 0.2, -9.3, 18.0, 1.5, "white")
    # stairs on the right side: 9 steps + landing, y -8 -> 4, x 14.3 .. 18.8
    for i in range(1, 10):
        box(st, (4.3, 1.5, 0.5), (16.55, -8 + 1.3333 * (i - 0.5), 1.08 * i - 0.25), "wood_light", 0.08)
    stringer = [(-8.4, 0), (-6.8, 0), (4.0, 9.2), (4.0, 10.8), (-8.4, 0.9)]
    poly(st, stringer, 0.4, (14.5, 0, 0), "wood", rot=(0, 0, 90))
    poly(st, stringer, 0.4, (18.8, 0, 0), "wood", rot=(0, 0, 90))
    poly(st, [(-6.8, 0), (4.0, 0), (4.0, 9.2)], 0.3, (18.6, 0, 0), "teal", rot=(0, 0, 90))
    box(st, (4.9, 4.7, 0.8), (16.55, 6.25, 10.4), "wood", 0.15)
    for y in (4.3, 8.1):
        box(st, (0.8, 0.8, 10), (18.5, y, 5.0), "wood", 0.12)
    poly(st, [(-8.0, 4.0), (4.0, 13.9), (4.0, 14.5), (-8.0, 4.6)], 0.5, (18.8, 0, 0), "wood_light", rot=(0, 0, 90))
    for y in (-7.3, -3.5, 0.3):
        base = 0.81 * (y + 8) + 0.4
        box(st, (0.5, 0.5, 3.8), (18.8, y, base + 1.9), "wood", 0.07)
    for x, y in ((18.8, 4.1), (18.8, 8.3), (14.6, 8.3)):
        box(st, (0.6, 0.6, 3.6), (x, y, 12.6), "wood", 0.08)
    box(st, (0.6, 4.8, 0.5), (18.8, 6.2, 14.5), "wood_light", 0.1)
    box(st, (4.8, 0.6, 0.5), (16.7, 8.3, 14.5), "wood_light", 0.1)
    ASSETS["ShopKiosk"] = [k, st]


# ================================================================ 6. COMPRESSED INK BLOCK
FACES = [((0, -1, 0), (0, 0, 0)), ((0, 1, 0), (0, 0, 0)), ((-1, 0, 0), (0, 0, 90)),
         ((1, 0, 0), (0, 0, 90)), ((0, 0, 1), (90, 0, 0)), ((0, 0, -1), (90, 0, 0))]


def ribbon(t, loc, rot, color, seed, c0, slope, amp, w, th, lim):
    """Wavy marbling stripe lying on a face (drawn in the XZ plane, then rotated)."""
    n = 12
    top, bot = [], []
    for i in range(n + 1):
        x = -lim + 2 * lim * i / n
        hw = w * (0.6 + 0.4 * math.sin(seed * 1.7 + i * 0.9))
        c = c0 + slope * x + amp * math.sin(seed + i * 0.6) + 0.35 * amp * math.sin(seed * 2.3 + i * 1.5)
        c = max(-lim + hw, min(lim - hw, c))
        top.append((x, c + hw))
        bot.append((x, c - hw))
    poly(t, top + bot[::-1], th, loc, color, rot)


def marble(t, half, center, lim, seed0=0.0):
    for k, (nrm, rot) in enumerate(FACES):
        loc = tuple(center[i] + nrm[i] * half for i in range(3))
        s = seed0 + k * 2.1
        sg = 1 if k % 2 == 0 else -1
        ribbon(t, loc, rot, "ink_blue", s, -0.25 * lim, 0.45 * sg, 0.22 * lim, 0.24 * lim, 0.05, lim)
        ribbon(t, loc, rot, "ink_violet", s + 4.0, 0.45 * lim, 0.35 * sg, 0.18 * lim, 0.13 * lim, 0.08, lim)
        ribbon(t, loc, rot, "black", s + 7.5, -0.65 * lim, 0.25 * sg, 0.12 * lim, 0.08 * lim, 0.11, lim)


def build_inkblock():
    t = "InkBlock"
    h = 1.2
    box(t, (2 * h, 2 * h, 2 * h), (0, 0, h), "ink_navy", 0.16)
    marble(t, h, (0, 0, h), 0.9)
    ASSETS["InkBlock"] = [t]


# ================================================================ 7. INK CARRY BUCKET (worn on the back; +Y = wearer)
def build_bucket():
    t, ink = "Bucket", "Bucket_InkFill"
    box(t, (2.4, 1.7, 0.2), (0, 0, 0.1), "teal_dark", 0.04)
    for y in (-0.77, 0.77):
        box(t, (2.4, 0.16, 1.9), (0, y, 0.95), "teal", 0.03)
        box(t, (2.66, 0.3, 0.26), (0, y * 0.98, 1.84), "teal_light", 0.06)
        box(t, (2.5, 0.1, 0.36), (0, y * 1.13, 0.45), "charcoal", 0.02)
    for x in (-1.12, 1.12):
        box(t, (0.16, 1.7, 1.9), (x, 0, 0.95), "teal", 0.03)
        box(t, (0.3, 1.9, 0.26), (x * 1.03, 0, 1.84), "teal_light", 0.06)
        box(t, (0.1, 1.8, 0.36), (x * 1.1, 0, 0.45), "charcoal", 0.02)
        box(t, (0.1, 0.42, 1.3), (x * 1.1, 0, 1.1), "charcoal", 0.02)
        box(t, (0.22, 0.62, 0.26), (x * 1.11, 0, 1.6), "grey", 0.04)
        # strap loop on top
        for y in (-0.24, 0.24):
            box(t, (0.14, 0.14, 0.55), (x * 1.03, y, 2.2), "charcoal", 0.03)
        box(t, (0.14, 0.62, 0.14), (x * 1.03, 0, 2.5), "charcoal", 0.03)
    box(t, (0.55, 0.16, 0.5), (0, -0.9, 0.45), "grey", 0.04)
    # shoulder straps on the wearer side
    for x in (-0.62, 0.62):
        box(t, (0.36, 0.1, 1.75), (x, 0.93, 1.0), "charcoal", 0.03)
        box(t, (0.42, 0.14, 0.22), (x, 0.94, 1.55), "grey", 0.03)
    # ink inside: separate object so its height can show how full the bucket is
    box(ink, (2.06, 1.36, 1.45), (0, 0, 0.925), "ink_navy", 0)
    ribbon(ink, (0, 0, 1.65), (90, 0, 0), "ink_blue", 1.3, 0.1, 0.2, 0.2, 0.16, 0.04, 0.66)
    ribbon(ink, (0, 0, 1.65), (90, 0, 0), "ink_violet", 5.0, -0.35, -0.1, 0.12, 0.08, 0.06, 0.66)
    ASSETS["InkBucket"] = [t, ink]


# ================================================================ 8. INK SELL PAD (8 x 8 walk-on)
def build_sellpad():
    b, g = "SellPad_Base", "SellPad_Glow"
    box(b, (8, 8, 0.5), (0, 0, 0.25), "teal_dark", 0.12)
    box(b, (8, 8, 0.3), (0, 0, 0.65), "white", 0.1)
    box(b, (7.3, 7.3, 0.2), (0, 0, 0.85), "teal", 0.05)
    text(g, "$", 5.4, 0.12, (0, -0.5, 0.98), "yellow", rot=(-90, 0, 0))
    for x in (-3.45, 3.45):
        for y in (-3.45, 3.45):
            box(b, (1.05, 1.05, 0.3), (x, y, 0.95), "orange", 0.06)
            box(g, (0.8, 0.8, 0.4), (x, y, 1.25), "yellow", 0.1)
    panel = [(-2.75, 0), (2.75, 0), (2.75, 1.6), (2.15, 2.3), (-2.15, 2.3), (-2.75, 1.6)]
    back = [(-2.95, 0), (2.95, 0), (2.95, 1.7), (2.25, 2.5), (-2.25, 2.5), (-2.95, 1.7)]
    poly(b, back, 0.5, (0, 3.72, 0.8), "white")
    poly(b, panel, 0.4, (0, 3.4, 0.9), "teal")
    text(g, "SELL", 1.45, 0.12, (0, 3.17, 2.1), "yellow")
    ASSETS["SellPad"] = [b, g]


# ================================================================ 9. SCAFFOLD LIFT (platform side = -Y, faces the board)
LIFT_H = 44  # tower height; platform floor travels z 1 .. ~40


def build_lift():
    f, p = "Lift_Frame", "Lift_Platform"
    H = LIFT_H
    for x in (-5.4, 5.4):
        box(f, (1.1, 1.1, H), (x, 1.6, H / 2 + 0.6), "teal", 0.15)
        box(f, (2.4, 5.0, 1.0), (x, 0.9, 0.5), "white", 0.25)
        for y in (-1.45, 3.25):
            box(f, (2.5, 0.8, 0.7), (x, y, 0.38), "orange", 0.12)
        box(f, (1.7, 1.7, 1.7), (x, 1.6, H + 0.6), "teal_dark", 0.25)
    box(f, (10.8, 1.2, 1.2), (0, 1.6, H + 0.6), "teal_dark", 0.2)
    box(f, (2.8, 2.0, 1.9), (0, 1.6, H + 1.3), "yellow", 0.3)
    cyl(f, 0.6, 1.8, (0, 1.6, H - 0.3), "charcoal", "X", 12)
    for z in range(12, H - 4, 12):
        box(f, (10.2, 0.3, 0.6), (0, 2.3, z), "teal_dark", 0.06)
    for x in (-0.6, 0.6):
        cyl(f, 0.07, H - 2.2, (x, 1.6, H / 2 + 0.5), "charcoal", "Z", 6)
    # winch at the base
    box(f, (5.2, 2.2, 0.5), (0.6, 1.6, 0.25), "grey_dark", 0.1)
    cyl(f, 0.75, 2.0, (0, 1.6, 1.5), "charcoal", "X", 14)
    for x in (-1.1, 1.1):
        cyl(f, 1.05, 0.2, (x, 1.6, 1.5), "grey", "X", 14)
    box(f, (1.6, 1.8, 1.9), (2.3, 1.6, 1.45), "yellow", 0.25)
    for z in (1.0, 1.45, 1.9):
        box(f, (0.12, 1.2, 0.22), (3.12, 1.6, z), "orange", 0.03)
    # ladder on the right post
    for y in (1.1, 2.1):
        box(f, (0.2, 0.2, H - 2), (6.7, y, H / 2), "yellow", 0.04)
    z = 2.0
    while z < H - 1.5:
        box(f, (0.16, 1.0, 0.16), (6.7, 1.6, z), "yellow", 0)
        z += 1.5
    for z in range(4, H, 8):
        box(f, (0.8, 0.16, 0.16), (6.3, 1.6, z), "yellow", 0)
    # platform (floor top at z 1.0 in the lowest position)
    box(p, (10, 5.2, 0.5), (0, -2.2, 0.75), "wood", 0.08)
    for i in range(7):
        box(p, (0.1, 5.1, 0.04), (-3.75 + 1.25 * i, -2.2, 1.0), "wood_dark", 0)
    box(p, (10.2, 0.3, 0.7), (0, -4.85, 0.75), "wood_dark", 0.08)
    for x in (-4.8, 4.8):
        for y in (-4.6, -2.2, 0.2):
            box(p, (0.3, 0.3, 3.3), (x, y, 2.65), "yellow", 0.06)
        for z in (2.7, 4.2):
            box(p, (0.3, 5.1, 0.3), (x, -2.2, z), "yellow", 0.06)
        # carriage that grips the post
        box(p, (1.8, 1.8, 2.8), (x * 1.125, 1.6, 2.4), "charcoal", 0.2)
        box(p, (1.0, 1.6, 0.5), (x * 1.06, 0.4, 1.25), "charcoal", 0.08)
        poly(p, [(0.3, 1.5), (0.3, 3.4), (1.5, 1.5)], 0.3, (x * 1.1, 0, 0), "grey_dark", rot=(0, 0, 90))
    for z in (2.7, 4.2):
        box(p, (9.9, 0.3, 0.3), (0, 0.2, z), "yellow", 0.06)
    ASSETS["ScaffoldLift"] = [f, p]


# ================================================================ 10. TOOL TIERS
def build_sponge():
    t = "Sponge"
    box(t, (2.2, 1.3, 1.3), (0, 0, 0.65), "yellow", 0.22)
    box(t, (2.3, 1.4, 0.3), (0, 0, 0.65), "teal", 0.05)
    for sy in (-1, 1):
        for x, z, r in ((-0.7, 0.3, 0.12), (-0.25, 1.0, 0.1), (0.2, 0.32, 0.09), (0.65, 1.02, 0.13),
                        (-0.6, 1.05, 0.08), (0.6, 0.3, 0.1), (0.05, 1.05, 0.07)):
            cyl(t, r, 0.012, (x * sy, 0.652 * sy, z), "yellow_dark", "Y", 8)
    for x, y, r in ((-0.7, 0.2, 0.12), (-0.3, -0.25, 0.09), (0.1, 0.25, 0.13), (0.5, -0.2, 0.1),
                    (0.75, 0.25, 0.08), (-0.1, -0.05, 0.07)):
        cyl(t, r, 0.012, (x, y, 1.302), "yellow_dark", "Z", 8)
    for sx in (-1, 1):
        for y, z, r in ((-0.25, 0.3, 0.1), (0.25, 1.0, 0.12)):
            cyl(t, r, 0.012, (1.102 * sx, y, z), "yellow_dark", "X", 8)
    ASSETS["Sponge"] = [t]


def build_giant_eraser():
    t = "GiantEraser"
    box(t, (4.6, 2.0, 0.5), (0, 0, 0.25), "black", 0.06)
    box(t, (4.8, 2.2, 1.0), (0, 0, 1.0), "white", 0.15)
    for x in (-2.2, 2.2):
        box(t, (0.6, 2.36, 1.14), (x, 0, 1.0), "orange", 0.16)
    arch = [(-1.9, 0), (-1.5, 1.15), (1.5, 1.15), (1.9, 0), (1.3, 0), (1.05, 0.65), (-1.05, 0.65), (-1.3, 0)]
    poly(t, arch, 0.6, (0, 0, 1.45), "teal")
    for x in (-1.6, 1.6):
        box(t, (0.9, 0.8, 0.2), (x, 0, 1.55), "teal_dark", 0.05)
    ASSETS["GiantEraser"] = [t]


def build_squeegee():
    t = "Squeegee"
    cyl(t, 0.2, 0.6, (0, 0, 0.3), "charcoal", "Z", 10)
    cyl(t, 0.14, 4.4, (0, 0, 2.8), "teal", "Z", 10)
    for z in (1.3, 3.1):
        cyl(t, 0.2, 0.3, (0, 0, z), "white", "Z", 10)
    poly(t, [(-0.2, 0), (0.2, 0), (0.55, 0.55), (-0.55, 0.55)], 0.4, (0, 0, 4.85), "teal")
    box(t, (1.2, 0.5, 0.3), (0, 0, 5.5), "teal", 0.06)
    box(t, (4.4, 0.34, 0.36), (0, 0, 5.72), "charcoal", 0.05)
    box(t, (4.3, 0.12, 0.3), (0, 0, 6.0), "black", 0.02)
    for x in (-2.25, 2.25):
        box(t, (0.3, 0.44, 0.5), (x, 0, 5.78), "yellow", 0.06)
    ASSETS["Squeegee"] = [t]


def build_vacuum():  # nozzle points -Y
    t, k = "Vacuum", "Vacuum_Tank"
    box(t, (1.3, 2.2, 1.3), (0, 0, 2.3), "white", 0.18)
    box(t, (1.42, 0.9, 1.42), (0, 1.35, 2.3), "teal", 0.2)
    for z in (2.0, 2.3, 2.6):
        box(t, (0.9, 0.08, 0.14), (0, 1.82, z), "charcoal", 0.02)
    box(t, (1.2, 0.5, 1.2), (0, -1.3, 2.3), "teal", 0.1)
    box(t, (0.9, 0.9, 0.7), (0, -1.9, 2.3), "charcoal", 0.1)
    box(t, (1.5, 0.6, 0.85), (0, -2.55, 2.3), "charcoal", 0.1)
    box(t, (1.25, 0.06, 0.6), (0, -2.86, 2.3), "black", 0)
    box(t, (0.9, 1.0, 0.22), (0, 0.3, 3.03), "teal", 0.06)
    for sx in (-1, 1):
        for z in (2.1, 2.35, 2.6):
            box(t, (0.06, 0.7, 0.1), (0.66 * sx, 0.4, z), "charcoal", 0)
    cyl(t, 0.68, 0.25, (0, -0.4, 1.62), "charcoal", "Z", 12)
    cyl(t, 0.68, 0.3, (0, -0.4, 0.35), "charcoal", "Z", 12)
    cyl(k, 0.58, 1.05, (0, -0.4, 1.0), "blue", "Z", 12)
    box(t, (0.6, 0.7, 1.7), (0, 1.05, 0.95), "charcoal", 0.12, rot=(-12, 0, 0))
    box(t, (0.26, 0.3, 0.5), (0, 0.52, 1.4), "orange", 0.06, rot=(-12, 0, 0))
    box(t, (0.3, 1.4, 0.24), (0, 0.5, 0.3), "charcoal", 0.06)
    ASSETS["InkVacuum"] = [t, k]


# ================================================================ 11. ZONE GATE (opening 16 wide x 15.5 tall)
def build_gate():
    f, g, lk, sg = "ZoneGate_Frame", "ZoneGate_Glow", "ZoneGate_Lock", "ZoneGate_SignText"
    box(f, (25, 1.2, 0.2), (0, 0, 0.1), "grey_dark", 0.04)
    for x in (-10.5, 10.5):
        box(f, (4.4, 4.4, 2.0), (x, 0, 1.0), "offwhite", 0.35)
        box(f, (3.4, 3.4, 14.4), (x, 0, 9.2), "teal", 0.3)
        box(f, (1.6, 0.3, 8.0), (x, -1.75, 7.2), "teal_dark", 0.08)
        for z in (4.2, 7.2, 10.2):
            cyl(f, 0.28, 0.3, (x, -1.95, z), "grey", "Y", 8)
        box(f, (0.8, 3.0, 13.4), (x * 0.81, 0, 8.7), "orange", 0.15)
        box(f, (4.2, 4.2, 1.2), (x, 0, 16.7), "orange", 0.3)
        box(f, (2.4, 0.4, 2.4), (x, -1.8, 13.4), "orange", 0.3)
        box(g, (1.8, 0.4, 1.8), (x, -2.0, 13.4), "cream", 0.25)
    box(f, (17.4, 3.0, 1.0), (0, 0, 16.0), "teal_dark", 0.15)
    header = [(-12.8, 0), (12.8, 0), (12.8, 1.5), (11, 3.3), (-11, 3.3), (-12.8, 1.5)]
    poly(f, header, 3.6, (0, 0, 16.5), "orange")
    box(f, (18, 3.8, 0.4), (0, 0, 16.75), "white", 0.08)
    poly(f, [(-5.5, 0), (5.5, 0), (6.4, 1.8), (5.5, 3.8), (-5.5, 3.8), (-6.4, 1.8)], 1.0, (0, -1.7, 18.4), "orange")
    poly(f, [(-5, 0.35), (5, 0.35), (5.75, 1.8), (5, 3.45), (-5, 3.45), (-5.75, 1.8)], 0.4, (0, -2.2, 18.4), "teal_dark")
    text(sg, "ZONE 2", 1.9, 0.14, (0, -2.45, 20.7), "white")
    for i in range(6):
        box(sg, (0.8, 0.14, 0.5), (-2.5 + i, -2.42, 19.3), "yellow" if i < 3 else "grey_dark", 0.05)
    # two sliding doors (each: frame + separate glass so the glass can be see-through)
    for sx, name in ((-1, "ZoneGate_DoorL"), (1, "ZoneGate_DoorR")):
        cx = 4.05 * sx
        box(name + "_Glass", (7.3, 0.3, 14.5), (cx, 0, 7.75), "amber", 0)
        for dx in (-3.8, 3.8):
            box(name, (0.5, 0.6, 15.3), (cx + dx, 0, 7.85), "orange", 0.1)
        for z in (0.45, 15.25):
            box(name, (8.1, 0.6, 0.5), (cx, 0, z), "orange", 0.1)
    hexa = [(1.9 * math.cos(math.radians(30 + 60 * k)), 1.9 * math.sin(math.radians(30 + 60 * k))) for k in range(6)]
    poly(lk, hexa, 0.6, (0, -0.4, 7.6), "orange")
    box(lk, (1.25, 0.25, 0.95), (0, -0.82, 7.25), "white", 0.08)
    for x in (-0.4, 0.4):
        box(lk, (0.2, 0.25, 0.7), (x, -0.82, 7.95), "white", 0.04)
    box(lk, (1.0, 0.25, 0.2), (0, -0.82, 8.35), "white", 0.04)
    cyl(lk, 0.16, 0.05, (0, -0.96, 7.25), "charcoal", "Y", 8)
    ASSETS["ZoneGate"] = [f, g, lk, sg, "ZoneGate_DoorL", "ZoneGate_DoorL_Glass", "ZoneGate_DoorR", "ZoneGate_DoorR_Glass"]


# ================================================================ 12. JETPACK (worn on the back; +Y = wearer, -Y = exterior)
def cone(t, r1, r2, depth, loc, color, seg=12):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth)
    _smooth(bm)
    _finish(bm, color, loc, (0, 0, 0), t)


def build_jetpack():
    t, g = "Jetpack", "Jetpack_Glow"
    for x in (-1.05, 1.05):
        cyl(t, 0.5, 0.18, (x, 0, 0.09), "orange", "Z", 12)
        cone(t, 0.46, 0.3, 0.5, (x, 0, 0.43), "charcoal")
        cyl(t, 0.45, 1.7, (x, 0, 1.55), "white", "Z", 12)
        cyl(t, 0.47, 0.9, (x, 0, 1.7), "teal", "Z", 12)
        cyl(t, 0.475, 0.16, (x, 0, 1.05), "orange", "Z", 12)
        ball(t, 0.45, (x, 0, 2.4), "white")
        cyl(t, 0.14, 0.14, (x, 0, 2.88), "charcoal", "Z", 8)
    box(t, (1.5, 0.8, 1.8), (0, 0, 1.6), "white", 0.15)
    box(t, (0.95, 0.08, 0.5), (0, -0.42, 2.0), "charcoal", 0.03)
    for i in range(4):
        box(g, (0.15, 0.05, 0.3), (-0.3 + 0.2 * i, -0.465, 2.0), "cyan", 0.01)
    box(t, (0.62, 0.08, 0.42), (0, -0.42, 1.25), "orange", 0.03)
    for dx in (-0.12, 0.08):
        box(t, (0.07, 0.04, 0.26), (dx, -0.465, 1.25), "white", 0, rot=(0, 25, 0))
    arch = [(-0.5, 0), (-0.4, 0.42), (0.4, 0.42), (0.5, 0), (0.32, 0), (0.26, 0.25), (-0.26, 0.25), (-0.32, 0)]
    poly(t, arch, 0.24, (0, 0, 2.48), "orange")
    for x in (-0.42, 0.42):
        box(t, (0.3, 0.1, 1.7), (x, 0.44, 1.6), "charcoal", 0.03)
        box(t, (0.36, 0.14, 0.2), (x, 0.45, 1.0), "grey", 0.03)
    ASSETS["Jetpack"] = [t, g]


# ================================================================ 13. PHASE 3 MODELS (front = -Y)
def tube(t, r_out, r_in, depth, loc, color, seg=16):
    """Hollow ring standing on the Z axis."""
    bm = bmesh.new()
    rings = []
    for r, z in ((r_out, -depth / 2), (r_out, depth / 2), (r_in, depth / 2), (r_in, -depth / 2)):
        rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z)) for i in range(seg)])
    for k in range(4):
        a, b = rings[k], rings[(k + 1) % 4]
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _smooth(bm)
    _finish(bm, color, loc, (0, 0, 0), t)


def strut(t, x, a, b, w, color):
    """Square bar in the YZ plane from a=(y, z) to b=(y, z) at the given x."""
    dy, dz = b[0] - a[0], b[1] - a[1]
    box(t, (w, w, math.hypot(dy, dz)), (x, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2), color, 0.04,
        rot=(math.degrees(math.atan2(-dy, dz)), 0, 0))


def star_pts(n, r_out, r_in, cx=0.0, cz=0.0, turn=90.0):
    return [(cx + (r_out if k % 2 == 0 else r_in) * math.cos(math.radians(turn + 180 * k / n)),
             cz + (r_out if k % 2 == 0 else r_in) * math.sin(math.radians(turn + 180 * k / n))) for k in range(2 * n)]


BOLT = [(0.15, 1.0), (-0.5, -0.12), (-0.05, -0.12), (-0.2, -1.0), (0.5, 0.14), (0.05, 0.14)]


def build_sticker():  # rare find: octagon, 3 studs wide, stands upright, gold face toward -Y
    t = "GoldSticker"
    cz = 1.62

    def octa(r):
        return [(r * math.cos(math.radians(22.5 + 45 * k)), cz + r * math.sin(math.radians(22.5 + 45 * k))) for k in range(8)]

    poly(t, octa(1.62), 0.26, (0, 0, 0), "orange")
    poly(t, octa(1.4), 0.1, (0, -0.13, 0), "yellow")
    poly(t, octa(1.45), 0.06, (0, 0.13, 0), "charcoal")
    ca, sa = math.cos(math.radians(40)), math.sin(math.radians(40))
    ex, ez = -0.2, cz + 0.1
    box(t, (1.5, 0.06, 0.74), (ex, -0.19, ez), "yellow_dark", 0.02, rot=(0, -40, 0))
    box(t, (1.3, 0.08, 0.54), (ex, -0.2, ez), "amber", 0.02, rot=(0, -40, 0))
    box(t, (0.16, 0.1, 0.54), (ex - 0.3 * ca, -0.2, ez - 0.3 * sa), "teal", 0, rot=(0, -40, 0))
    box(t, (0.04, 0.1, 0.54), (ex + 0.1 * ca, -0.2, ez + 0.1 * sa), "yellow_dark", 0, rot=(0, -40, 0))
    poly(t, star_pts(5, 0.42, 0.19, 0.62, cz - 0.55), 0.06, (0, -0.19, 0), "yellow_dark")
    poly(t, star_pts(5, 0.27, 0.12, 0.62, cz - 0.55), 0.08, (0, -0.2, 0), "amber")
    for sx, sz, r in ((-0.72, 0.72, 0.26), (-0.35, -0.9, 0.2)):
        poly(t, star_pts(4, r, r * 0.32, sx, cz + sz), 0.08, (0, -0.2, 0), "teal")
    for ang, d in ((62, 0.95), (42, 1.02), (22, 0.95)):
        a = math.radians(ang)
        box(t, (0.3, 0.08, 0.09), (d * math.cos(a) + 0.1, -0.2, cz + d * math.sin(a) + 0.05), "amber", 0.02, rot=(0, -ang, 0))
    ASSETS["GoldSticker"] = [t]


def build_drone():  # eraser pad faces the board (-Y); propellers are separate meshes so they can spin
    t, g, k = "Drone", "Drone_Glow", "Drone_Tank"
    BZ = 3.0
    box(t, (2.2, 2.6, 1.5), (0, 0, BZ), "white", 0.3)
    box(t, (2.27, 0.4, 1.3), (0, -0.7, BZ), "orange", 0.1)
    box(t, (1.5, 0.12, 0.8), (0, -1.27, BZ - 0.02), "charcoal", 0.04)
    eye = [(-0.22, 0), (-0.22, 0.2), (-0.12, 0.32), (0.12, 0.32), (0.22, 0.2), (0.22, 0), (0.12, 0), (0.12, 0.17),
           (0.06, 0.22), (-0.06, 0.22), (-0.12, 0.17), (-0.12, 0)]
    for sx in (-1, 1):
        poly(g, [(x + sx * 0.36, z + BZ - 0.2) for x, z in eye], 0.06, (0, -1.34, 0), "cyan")
    box(t, (0.6, 1.7, 0.12), (0, 0.1, BZ + 0.75), "orange", 0.04)
    props = []
    i = 0
    for sx in (-1, 1):
        for sy in (-1, 1):
            i += 1
            cx, cy, z = sx * 2.1, sy * 1.5, BZ + 0.35
            box(t, (1.3, 0.34, 0.26), (sx * 1.45, sy * 1.22, BZ + 0.2), "teal", 0.06, rot=(0, 0, sx * sy * 21))
            tube(t, 0.95, 0.78, 0.4, (cx, cy, z), "teal")
            tube(t, 0.99, 0.8, 0.1, (cx, cy, z + 0.22), "orange")
            box(t, (1.6, 0.08, 0.06), (cx, cy, z - 0.14), "charcoal", 0)
            box(t, (0.08, 1.6, 0.06), (cx, cy, z - 0.14), "charcoal", 0)
            cyl(t, 0.14, 0.26, (cx, cy, z - 0.04), "charcoal", "Z", 8)
            p = "Drone_Prop%d" % i
            box(p, (1.45, 0.24, 0.05), (cx, cy, z + 0.12), "charcoal", 0.02)
            box(p, (0.24, 1.45, 0.05), (cx, cy, z + 0.12), "charcoal", 0.02)
            cyl(p, 0.13, 0.12, (cx, cy, z + 0.14), "orange", "Z", 8)
            props.append(p)
    box(k, (1.3, 1.0, 1.1), (0, 1.0, BZ - 1.1), "ink_blue", 0.12)
    box(t, (1.42, 1.12, 0.22), (0, 1.0, BZ - 0.5), "charcoal", 0.05)
    box(t, (0.7, 0.25, 0.9), (0, 1.55, BZ - 0.95), "charcoal", 0.05)
    ball(t, 0.3, (0, -0.7, BZ - 0.85), "orange")
    strut(t, 0, (-0.7, BZ - 0.85), (-1.5, 1.35), 0.28, "grey")
    cyl(t, 0.27, 0.5, (0, -1.5, 1.35), "orange", "X", 10)
    strut(t, 0, (-1.5, 1.35), (-1.95, 0.7), 0.26, "charcoal")
    box(t, (2.6, 0.3, 0.95), (0, -2.05, 0.6), "orange", 0.08)
    box(t, (2.7, 0.4, 1.05), (0, -2.38, 0.6), "charcoal", 0.1)
    ASSETS["EraserDrone"] = [t, g, k] + props


def build_cart():  # ride-on cleaner: wide felt bar in front (-Y), ink tank at the back
    t, g, k = "Cart", "Cart_Glow", "Cart_Tank"
    for x in (-2.2, 2.2):
        for y in (-1.9, 2.7):
            cyl(t, 1.1, 0.9, (x, y, 1.1), "charcoal", "X", 14)
            cyl(t, 0.62, 0.98, (x, y, 1.1), "orange", "X", 12)
            cyl(t, 0.22, 1.04, (x, y, 1.1), "charcoal", "X", 8)
            box(t, (1.15, 2.7, 0.35), (x * 0.98, y, 2.42), "teal", 0.12)
    box(t, (3.6, 7.6, 1.3), (0, 0.4, 1.75), "teal", 0.25)
    box(t, (3.7, 4.0, 0.5), (0, 0.6, 2.5), "white", 0.12)
    box(t, (3.2, 2.4, 1.0), (0, -2.1, 2.8), "teal", 0.3)
    box(t, (1.2, 2.2, 0.1), (0, -2.1, 3.32), "white", 0.03)
    box(t, (1.2, 0.12, 0.5), (0, -3.42, 1.85), "charcoal", 0.04)
    for x in (-1.15, 1.15):
        box(t, (0.9, 0.08, 0.7), (x, -3.4, 2.0), "charcoal", 0.05)
        box(g, (0.66, 0.1, 0.46), (x, -3.44, 2.0), "cyan", 0.05)
        box(t, (0.5, 0.1, 0.3), (x * 1.15, 4.22, 1.9), "orange", 0.04)
    box(t, (3.0, 2.6, 0.2), (0, 0.2, 2.78), "charcoal", 0.05)
    box(t, (2.3, 2.0, 0.55), (0, 1.3, 3.1), "charcoal", 0.18)
    box(t, (2.3, 0.55, 2.3), (0, 2.2, 4.3), "charcoal", 0.2)
    box(t, (1.4, 0.5, 0.7), (0, 2.25, 5.7), "charcoal", 0.18)
    strut(t, 0, (-1.4, 3.1), (-0.75, 4.7), 0.3, "grey")
    cyl(t, 0.16, 2.8, (0, -0.75, 4.75), "orange", "X", 10)
    for x in (-1.35, 1.35):
        cyl(t, 0.2, 0.5, (x, -0.75, 4.75), "charcoal", "X", 10)
    box(t, (3.2, 1.9, 0.9), (0, 3.4, 2.75), "white", 0.2)
    cyl(t, 1.08, 0.25, (0, 3.4, 3.3), "charcoal", "Z", 14)
    cyl(k, 1.0, 2.2, (0, 3.4, 4.5), "orange", "Z", 14)
    cyl(t, 1.06, 0.25, (0, 3.4, 5.7), "charcoal", "Z", 14)
    cyl(t, 0.45, 0.3, (0, 3.4, 5.95), "charcoal", "Z", 10)
    for x in (-0.55, 0.55):
        strut(t, x, (-3.1, 2.9), (-4.3, 3.6), 0.3, "grey")
        strut(t, x, (-4.3, 3.6), (-5.5, 1.6), 0.3, "grey")
    cyl(t, 0.32, 1.6, (0, -4.3, 3.6), "orange", "X", 10)
    cyl(t, 0.32, 1.6, (0, -3.1, 2.9), "orange", "X", 10)
    box(t, (1.8, 0.7, 0.8), (0, -5.5, 1.5), "white", 0.12)
    box(t, (8.0, 0.9, 1.7), (0, -5.95, 1.05), "teal", 0.2)
    box(t, (8.2, 0.7, 1.9), (0, -6.6, 1.05), "charcoal", 0.15)
    ASSETS["CleanerCart"] = [t, g, k]


def build_chargepad():  # 10 x 8 floor station, two sockets (drone + robot), screen at the back
    b, g = "ChargePad", "ChargePad_Glow"
    box(b, (10, 8, 0.8), (0, 0, 0.4), "teal", 0.3)
    box(b, (9.2, 7.2, 0.5), (0, 0, 0.95), "white", 0.2)
    box(b, (8.2, 4.8, 0.14), (0, -0.9, 1.24), "charcoal", 0.04)
    for sx in (-1, 1):
        cx, cy = sx * 2.1, -0.9
        box(b, (3.3, 3.3, 0.1), (cx, cy, 1.33), "teal_dark", 0.03)
        for d in (-1.56, 1.56):
            box(g, (3.3, 0.18, 0.08), (cx, cy + d, 1.41), "cyan", 0)
            box(g, (0.18, 3.3, 0.08), (cx + d, cy, 1.41), "cyan", 0)
        poly(g, BOLT, 0.08, (cx, cy, 1.41), "cyan", rot=(-90, 0, 0))
        box(b, (0.8, 0.8, 2.6), (sx * 3.7, 1.9, 2.4), "orange", 0.12)
        box(g, (0.25, 0.08, 1.7), (sx * 3.7, 1.48, 2.5), "cyan", 0.02)
        box(g, (1.6, 0.08, 0.22), (sx * 3.2, -4.01, 0.4), "cyan", 0.02)
    box(b, (6.4, 1.8, 1.5), (0, 2.6, 1.9), "white", 0.3)
    box(b, (3.8, 0.6, 2.6), (0, 2.7, 3.9), "white", 0.2)
    box(b, (3.2, 0.1, 2.0), (0, 2.38, 3.9), "charcoal", 0.05)
    poly(g, [(x * 0.75, z * 0.75 + 3.9) for x, z in BOLT], 0.08, (0, 2.31, 0), "cyan")
    for i in range(3):
        box(b, (2.2, 0.08, 0.14), (0, 3.52, 1.6 + 0.3 * i), "charcoal", 0)
    ASSETS["ChargePad"] = [b, g]


def build_garage():  # hollow hangar 24 x 18, door opening 14 wide x 7.4 tall in front (-Y), helipad roof
    t, gl, g = "Garage", "Garage_Glass", "Garage_Glow"
    W, D, H = 24, 18, 9
    box(t, (W, D, 0.4), (0, 0, 0.2), "grey", 0.05)
    box(t, (W, 1, H), (0, D / 2 - 0.5, H / 2), "offwhite", 0.1)
    box(t, (W + 0.3, 1.15, 2.2), (0, D / 2 - 0.5, 1.1), "wood_dark", 0.05)
    for sx in (-1, 1):
        box(t, (1, D, H), (sx * (W / 2 - 0.5), 0, H / 2), "offwhite", 0.1)
        box(t, (1.15, D + 0.3, 2.2), (sx * (W / 2 - 0.5), 0, 1.1), "wood_dark", 0.05)
        box(t, (5, 1, H), (sx * 9.5, -D / 2 + 0.5, H / 2), "offwhite", 0.1)
        box(t, (5.15, 1.15, 2.2), (sx * 9.5, -D / 2 + 0.5, 1.1), "wood_dark", 0.05)
        box(t, (1.0, 1.5, 7.6), (sx * 7.3, -8.6, 3.8), "orange", 0.15)
        box(t, (0.7, 0.4, 1.2), (sx * 10.3, -9.15, 5.2), "charcoal", 0.08)
        box(g, (0.45, 0.3, 0.9), (sx * 10.3, -9.3, 5.2), "cream", 0.05)
        box(t, (0.4, 7.6, 3.0), (sx * 12.1, 0, 5.4), "orange", 0.1)
        box(gl, (0.3, 7.0, 2.4), (sx * 12.2, 0, 5.4), "cyan", 0.03)
        for y in (-1.2, 1.2):
            box(t, (0.36, 0.25, 2.4), (sx * 12.22, y, 5.4), "orange", 0)
        box(t, (2.0, 4.0, 1.2), (sx * 11.3, 2.5, H + 2.2), "teal", 0.2)
    box(t, (14, 1, 1.6), (0, -8.5, H - 0.8), "offwhite", 0.1)
    box(t, (15.6, 1.5, 1.0), (0, -8.6, 7.9), "orange", 0.2)
    box(t, (13.6, 0.6, 0.08), (0, -8.6, 0.44), "yellow", 0)
    box(t, (26, 20, 1.4), (0, 0, H + 0.7), "teal", 0.35)
    box(t, (24.6, 18.6, 0.5), (0, 0, H + 1.55), "teal_dark", 0.1)
    box(t, (11, 11, 0.12), (0, 0, H + 1.86), "charcoal", 0.03)
    tube(t, 3.9, 3.3, 0.1, (0, 0, H + 1.97), "orange", 24)
    text(t, "H", 4.4, 0.1, (0, 0, H + 1.97), "white", rot=(-90, 0, 0))
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(t, (1.2, 0.2, 0.06), (sx * 4.7, sy * 5.2, H + 1.95), "white", 0)
            box(t, (0.2, 1.2, 0.06), (sx * 5.2, sy * 4.7, H + 1.95), "white", 0)
    # robot sign over the door
    sz = H + 0.9
    box(t, (3.6, 0.5, 3.0), (0, -10.0, sz), "orange", 0.25)
    box(t, (3.0, 0.5, 2.4), (0, -10.1, sz), "charcoal", 0.2)
    box(t, (1.7, 0.12, 1.2), (0, -10.38, sz - 0.1), "white", 0.2)
    for x in (-0.4, 0.4):
        box(t, (0.28, 0.06, 0.28), (x, -10.46, sz), "charcoal", 0.05)
        box(t, (0.2, 0.1, 0.5), (x * 2.45, -10.38, sz - 0.1), "white", 0.05)
    box(t, (0.7, 0.06, 0.14), (0, -10.46, sz - 0.42), "charcoal", 0.02)
    box(t, (0.12, 0.1, 0.35), (0, -10.38, sz + 0.65), "white", 0.02)
    ball(t, 0.14, (0, -10.38, sz + 0.88), "white")
    # ventilation fan on the back wall
    box(t, (4, 0.4, 4), (0, 9.1, 5.4), "charcoal", 0.15)
    cyl(t, 1.6, 0.3, (0, 9.25, 5.4), "black", "Y", 14)
    for a in (0, 45, 90, 135):
        box(t, (0.75, 0.1, 2.9), (0, 9.42, 5.4), "orange", 0.05, rot=(0, a, 0))
    cyl(t, 0.4, 0.2, (0, 9.45, 5.4), "charcoal", "Y", 10)
    cyl(t, 0.35, 1.6, (-7.5, 7.5, H + 2.5), "teal", "Z", 10)
    box(t, (1.0, 0.7, 0.5), (-7.5, 7.3, H + 3.4), "teal", 0.1)
    ASSETS["CrewGarage"] = [t, gl, g]


# ================================================================ 20. LOBBY (sheets 1 + 4; entrance faces -Y)
def _merge(bm, color, M, t):
    uvl = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    u = uv_of(color)
    for f in bm.faces:
        for l in f.loops:
            l[uvl].uv = u
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    bm.free()
    T(t).from_mesh(me)
    bpy.data.meshes.remove(me)


def flat(t, pts, z0, z1, color):
    """pts: 2D outline in the XY plane, extruded from z0 up to z1."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y, z0)) for x, y in pts]
    b = [bm.verts.new((x, y, z1)) for x, y in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    _merge(bm, color, Matrix.Identity(4), t)


def slab3(t, pts, thick, color):
    """pts: 3D outline (any tilt); thickened straight up by `thick`."""
    bm = bmesh.new()
    a = [bm.verts.new(p) for p in pts]
    b = [bm.verts.new((p[0], p[1], p[2] + thick)) for p in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _merge(bm, color, Matrix.Identity(4), t)


def beam(t, a, b, w, h, color, bevel=0.1):
    """Bar from 3D point a to b, w wide and h tall."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=Vector((d.length, w, h)), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, profile=0.5, affect="EDGES")
    M = Matrix.Translation((a + b) / 2) @ d.to_track_quat("X", "Z").to_matrix().to_4x4()
    _merge(bm, color, M, t)


def octagon(hx, hy, c):
    return [(-hx + c, -hy), (hx - c, -hy), (hx, -hy + c), (hx, hy - c), (hx - c, hy), (-hx + c, hy), (-hx, hy - c), (-hx, -hy + c)]


def arch_pts(w, h, seg=10):
    r = w / 2
    pts = [(-r, 0.0)]
    for k in range(seg + 1):
        a = math.pi - math.pi * k / seg
        pts.append((r * math.cos(a), h - r + r * math.sin(a)))
    pts.append((r, 0.0))
    return pts


def arch_frame(w, h, f):
    inner = arch_pts(w - 2 * f, h - f)
    return arch_pts(w, h) + list(reversed(inner))


def chevron(cx, cy, w, th):
    return [(cx - w / 2, cy), (cx, cy + w * 0.36), (cx + w / 2, cy), (cx + w / 2, cy - th), (cx, cy + w * 0.36 - th), (cx - w / 2, cy - th)]


def eraser_icon(t, loc, s, rot):
    """White eraser block with an orange sleeve, tilted; faces -Y before `rot`."""
    box(t, (2.2 * s, 0.3, 1.1 * s), loc, "white", 0.08, rot=rot)
    M = Euler([math.radians(a) for a in rot]).to_matrix()
    off = M @ Vector((-0.62 * s, -0.04, 0))
    box(t, (0.95 * s, 0.38, 1.14 * s), (loc[0] + off.x, loc[1] + off.y, loc[2] + off.z), "orange", 0.08, rot=rot)


LOBBY = dict(hx=60, hy=50, c=22, P=2.0, H=26.0, front=-34.0)


def build_lobby_shell():
    fl, wl, tr, gl, ce = "Lobby_Floor", "Lobby_Walls", "Lobby_Trim", "Lobby_Glass", "Lobby_Ceiling"
    hx, hy, c, P, H, FY = (LOBBY[k] for k in ("hx", "hy", "c", "P", "H", "front"))
    V = octagon(hx, hy, c)
    TH = 2.0

    # ---- floor: low entry strip at the front, raised platform behind it
    flat(fl, octagon(hx + TH, hy + TH, c + 0.8), -1.0, 0.0, "grey")
    xf = hx - c + (FY + hy)   # the platform front corner sits on the chamfer wall
    plat = [(-xf, FY), (xf, FY), (hx, -hy + c), (hx, hy - c), (hx - c, hy), (-hx + c, hy), (-hx, hy - c), (-hx, -hy + c)]
    flat(fl, plat, 0.0, P, "offwhite")
    box(fl, (2 * xf, 0.5, 0.5), (0, FY - 0.05, P - 0.25), "teal", 0.05)          # platform lip
    # inlays (sit just above the floor)
    cy = 6.0
    tube(fl, 22.0, 20.4, 0.12, (0, cy, P + 0.03), "white", 40)
    tube(fl, 18.6, 16.8, 0.12, (0, cy, P + 0.03), "teal", 40)
    cyl(fl, 16.8, 0.08, (0, cy, P + 0.02), "white", "Z", 40)
    for k in range(3):
        flat(fl, chevron(0, -29.0 + 4.2 * k, 9.0, 1.7), P, P + 0.07, "white")
    # entry steps (4 x 0.5) + cheeks
    SW = 30.0
    for k in range(3):
        z = P - 0.5 * (k + 1)
        box(fl, (SW, 1.4, 0.5), (0, FY - 0.7 - 1.4 * k, z + 0.25), "offwhite", 0.06)
        box(fl, (SW, 0.14, 0.2), (0, FY - 1.4 * (k + 1) - 0.02, z + 0.4), "teal", 0)
    for sx in (-1, 1):
        cheek = [(0.3, 0), (0.3, P + 1.4), (-1.2, P + 1.4), (-5.6, 1.2), (-5.6, 0)]
        poly(fl, cheek, 1.6, (sx * (SW / 2 + 0.8), FY, 0), "offwhite", rot=(0, 0, 90))
        beam(tr, (sx * (SW / 2 + 0.8), FY - 1.2, P + 1.5), (sx * (SW / 2 + 0.8), FY - 5.6, 1.3), 1.8, 0.5, "orange", 0.12)
        box(tr, (1.8, 1.7, 0.5), (sx * (SW / 2 + 0.8), FY - 0.4, P + 1.5), "orange", 0.12)

    # ---- walls: one box per octagon edge, plus fixtures placed in each wall's own frame
    def frame(i):
        ax, ay = V[i]
        bx, by = V[(i + 1) % 8]
        L = math.hypot(bx - ax, by - ay)
        d = Vector(((bx - ax) / L, (by - ay) / L, 0))
        m = Vector(((ax + bx) / 2, (ay + by) / 2, 0))
        n = Vector((-d.y, d.x, 0))
        if n.dot(-m) < 0:
            n = -n
        return m, d, n, L, math.degrees(math.atan2(d.y, d.x))

    def put(i, u, inset, z):
        m, d, n, L, ang = frame(i)
        p = m + d * u + n * inset
        return (p.x, p.y, z), (0, 0, ang)

    def wbox(t, i, u, w, depth, z0, h, color, bevel=0.1):
        loc, rot = put(i, u, depth / 2, z0 + h / 2)
        box(t, (w, depth, h), loc, color, bevel, rot=rot)

    def niche(i, u, w, h, z0):
        loc, rot = put(i, u, 0.25, z0)
        poly(wl, arch_frame(w, h, 0.9), 0.5, loc, "offwhite", rot=rot)
        loc, rot = put(i, u, 0.08, z0)
        poly(wl, arch_pts(w - 1.6, h - 0.8), 0.16, loc, "grey", rot=rot)

    def window(i, u, w, z0, h=3.6):
        wbox(tr, i, u, w, 0.35, z0, h, "teal", 0.1)
        wbox(gl, i, u, w - 1.0, 0.45, z0 + 0.5, h - 1.0, "cyan", 0.04)
        wbox(tr, i, u, 0.45, 0.55, z0, h, "teal", 0.05)

    HW = H + 2.0
    for i in range(8):
        m, d, n, L, ang = frame(i)
        p = m - n * (TH / 2)
        box(wl, (L + 1.6, TH, HW + 1), (p.x, p.y, (HW - 1) / 2), "white", 0, rot=(0, 0, ang))
        wbox(wl, i, 0, L, 0.4, 0.0, P + 1.3, "grey", 0.08)                    # skirting
        wbox(tr, i, 0, L, 0.7, H - 2.0, 1.6, "orange", 0.15)                  # top band
        wbox(tr, i, 0, L, 0.3, H - 7.6, 0.4, "teal", 0.05)                    # line under the windows
    WZ = H - 6.8
    # back wall: big arch + windows + pilasters
    niche(4, 0, 26.0, 17.0, P)
    for u in (-27, 27):
        window(4, u, 15.0, WZ)
    for u in (-16.5, 16.5):
        wbox(tr, 4, u, 1.8, 0.9, P, H - P - 2, "orange", 0.15)
    # side walls: three bays each
    for i in (2, 6):
        for u in (-18.5, 0, 18.5):
            niche(i, u, 10.0, 11.0, P)
            window(i, u, 13.0, WZ)
        for u in (-9.25, 9.25):
            wbox(tr, i, u, 1.6, 0.9, P, H - P - 2, "orange", 0.15)
    # chamfers: back ones get a niche + window, front ones a window only
    for i in (3, 5):
        niche(i, 0, 9.0, 10.0, P)
        window(i, 0, 14.0, WZ)
    for i in (1, 7):
        window(i, 0, 14.0, WZ)
    # front wall: entrance arch with glass doors
    loc, rot = put(0, 0, 0.3, 0.0)
    poly(tr, arch_frame(22.0, 16.0, 1.3), 0.6, loc, "teal", rot=rot)
    loc, rot = put(0, 0, 0.1, 0.0)
    poly(gl, arch_pts(19.4, 14.7), 0.2, loc, "cyan", rot=rot)
    wbox(tr, 0, 0, 0.6, 0.5, 0.0, 14.6, "teal", 0.05)
    wbox(tr, 0, 0, 19.4, 0.5, 9.0, 0.6, "teal", 0.05)
    for u in (-27, 27):
        window(0, u, 15.0, WZ)
    # corner pillars
    for i in range(8):
        x, y = V[i]
        v = Vector((-x, -y, 0)).normalized()
        px, py = x + v.x * 0.9, y + v.y * 0.9
        ang = math.degrees(math.atan2(v.y, v.x))
        box(tr, (3.0, 3.6, H), (px, py, H / 2), "orange", 0.3, rot=(0, 0, ang))
        box(wl, (3.6, 4.2, P + 1.8), (px, py, (P + 1.8) / 2), "grey", 0.2, rot=(0, 0, ang))
        box(tr, (3.6, 4.2, 1.2), (px, py, H - 0.6), "orange", 0.25, rot=(0, 0, ang))

    # ---- ceiling: sloped ring from the wall tops up to a flat octagon
    ZC = H + 7.0
    O = octagon(hx + 2.6, hy + 2.6, c + 1.1)
    I = octagon(hx - 22, hy - 20, c - 9)
    for i in range(8):
        j = (i + 1) % 8
        slab3(ce, [(O[i][0], O[i][1], H), (O[j][0], O[j][1], H), (I[j][0], I[j][1], ZC), (I[i][0], I[i][1], ZC)], 1.0, "teal")
    flat(ce, octagon(hx - 21.6, hy - 19.6, c - 8.8), ZC, ZC + 1.0, "teal_dark")
    for i in range(8):
        j = (i + 1) % 8
        vi = Vector((V[i][0], V[i][1], H - 0.5))
        ii = Vector((I[i][0], I[i][1], ZC - 0.5))
        beam(tr, vi, ii, 2.4, 1.6, "orange", 0.2)                               # rafters
        beam(ce, ii, (I[j][0], I[j][1], ZC - 0.4), 1.6, 1.0, "white", 0.15)     # ring beam
        mid_o = (Vector((V[i][0], V[i][1], H)) + Vector((V[j][0], V[j][1], H))) / 2
        mid_i = (Vector((I[i][0], I[i][1], ZC)) + Vector((I[j][0], I[j][1], ZC))) / 2
        beam(ce, mid_o + Vector((0, 0, -0.2)), mid_i + Vector((0, 0, -0.2)), 1.0, 0.8, "white", 0.1)
    tube(ce, 17.0, 15.6, 0.6, (0, cy, ZC - 0.3), "white", 40)
    for i in range(8):
        ii = Vector((I[i][0], I[i][1], ZC - 0.35))
        cen = Vector((0, cy, ZC - 0.35))
        beam(tr, ii, cen + (ii - cen).normalized() * 16.6, 1.6, 0.9, "orange", 0.15)
    ASSETS["LobbyShell"] = [fl, wl, tr, gl, ce]


def build_lobby_railing():  # sheet 4 #1: 8 studs long, 3.6 tall
    t = "LobbyRailing"
    box(t, (8.0, 1.2, 0.6), (0, 0, 0.3), "offwhite", 0.1)
    R = 0.28
    for x in (-3.3, 3.3):
        cyl(t, R, 2.9, (x, 0, 2.05), "orange", "Z", 10)
        ball(t, R, (x, 0, 3.5), "orange")
        cyl(t, R + 0.1, 0.25, (x, 0, 0.7), "orange", "Z", 10)
    cyl(t, R, 6.6, (0, 0, 3.5), "orange", "X", 10)
    cyl(t, R * 0.8, 6.6, (0, 0, 2.1), "orange", "X", 10)
    ASSETS["LobbyRailing"] = [t]


def build_lobby_planter():  # sheet 4 #2: 4 x 4 pot
    t = "LobbyPlanter"
    box(t, (4.0, 4.0, 3.0), (0, 0, 1.5), "white", 0.2)
    box(t, (4.08, 4.08, 0.5), (0, 0, 1.25), "teal", 0.05)
    box(t, (4.3, 4.3, 0.5), (0, 0, 3.0), "offwhite", 0.12)
    box(t, (3.5, 3.5, 0.2), (0, 0, 3.2), "wood_dark", 0)
    leaf = [(-0.8, 0), (0.8, 0), (1.15, 2.2), (0, 4.0), (-1.15, 2.2)]
    for k in range(6):
        a = 60 * k + 15
        r = 0.9
        poly(t, leaf, 0.5, (r * math.sin(math.radians(a)), -r * math.cos(math.radians(a)), 3.2), "green", rot=(42, 0, a))
    for k in range(3):
        a = 120 * k + 70
        poly(t, [(-0.6, 0), (0.6, 0), (0.75, 2.4), (0, 4.2), (-0.75, 2.4)], 0.5,
             (0.25 * math.sin(math.radians(a)), -0.25 * math.cos(math.radians(a)), 3.2), "green", rot=(14, 0, a))
    ASSETS["LobbyPlanter"] = [t]


def build_lobby_banner():  # sheet 4 #3: hangs from a wall bar, 5 wide x 10 tall, wall behind (+Y)
    t = "LobbyBanner"
    cyl(t, 0.22, 6.2, (0, -0.9, 10.3), "grey", "X", 8)
    for x in (-3.0, 3.0):
        box(t, (0.7, 1.5, 0.9), (x, -0.5, 10.3), "grey", 0.12)
    flag = [(-2.5, 10.3), (2.5, 10.3), (2.5, 2.2), (0, 0.6), (-2.5, 2.2)]
    poly(t, flag, 0.22, (0, -0.9, 0), "teal")
    tip = [(-2.5, 3.5), (0, 1.9), (2.5, 3.5), (2.5, 2.2), (0, 0.6), (-2.5, 2.2)]
    for y in (-1.03, -0.77):
        poly(t, tip, 0.06, (0, y, 0), "orange")
    stripe = [(-2.5, 4.3), (0, 2.7), (2.5, 4.3), (2.5, 3.8), (0, 2.2), (-2.5, 3.8)]
    for y in (-1.03, -0.77):
        poly(t, stripe, 0.06, (0, y, 0), "white")
    eraser_icon(t, (0.1, -1.08, 7.1), 1.3, (0, -35, 0))
    ASSETS["LobbyBanner"] = [t]


def build_lobby_ringlight():  # sheet 4 #4: 28-stud ring hanging 6 studs under its ceiling mount (top = z 0)
    t, g = "LobbyRingLight", "LobbyRingLight_Glow"
    tube(t, 14.0, 11.6, 1.3, (0, 0, -6.6), "teal", 40)
    tube(t, 14.15, 13.85, 0.5, (0, 0, -6.2), "teal_dark", 40)
    tube(g, 13.5, 12.1, 0.5, (0, 0, -7.15), "cream", 40)
    cyl(t, 1.4, 0.5, (0, 0, -0.25), "grey", "Z", 12)
    for k in range(3):
        a = math.radians(120 * k + 90)
        beam(t, (0.6 * math.cos(a), 0.6 * math.sin(a), -0.4), (12.8 * math.cos(a), 12.8 * math.sin(a), -6.0), 0.3, 0.3, "grey", 0.05)
        ball(t, 0.4, (12.8 * math.cos(a), 12.8 * math.sin(a), -6.0), "grey")
    ASSETS["LobbyRingLight"] = [t, g]


# ================================================================ 21. LOBBY PLAY SET (sheet 2; one FBX, meshes spread along X)
def _shift(names, dx):
    for n in names:
        bm = T(n)
        bmesh.ops.translate(bm, vec=Vector((dx, 0, 0)), verts=bm.verts)


def build_play_set():
    made = []

    # ---- 1. play board: 26 wide, ~17.5 tall, screen faces -Y. The white bar under QUEUE is left
    #         blank: the game draws the live player count on it.
    b, g = "Play_Board", "Play_Board_Glow"
    box(b, (26, 3.2, 1.2), (0, 0, 0.6), "teal_dark", 0.2)
    box(g, (14, 0.25, 0.45), (0, -1.6, 0.6), "cyan", 0.05)
    for sx in (-1, 1):
        box(b, (4.6, 3.6, 2.2), (sx * 11.4, 0, 1.3), "offwhite", 0.35)
        box(b, (3.8, 2.8, 1.1), (sx * 11.4, 0, 2.9), "orange", 0.25)
        box(b, (2.6, 2.0, 10.2), (sx * 11.3, 0, 8.4), "teal", 0.3)
        box(g, (0.55, 0.25, 6.0), (sx * 11.3, -1.0, 8.4), "cyan", 0.08)
        box(b, (3.6, 2.4, 1.7), (sx * 10.9, 0, 14.3), "orange", 0.3)
    box(b, (23.4, 1.5, 12.8), (0, 0, 8.4), "white", 0.5)
    box(b, (20.6, 0.4, 10.6), (0, -0.75, 8.4), "teal_dark", 0.25)
    box(b, (19.6, 0.2, 9.6), (0, -0.95, 8.4), "teal", 0.15)
    box(b, (21.5, 0.3, 11.2), (0, 0.8, 8.4), "grey", 0.15)                      # plain back
    hexa = [(-3.6, 0), (-2.4, 1.9), (2.4, 1.9), (3.6, 0), (2.4, -1.9), (-2.4, -1.9)]
    poly(b, hexa, 1.9, (0, 0, 15.5), "teal")
    eraser_icon(b, (0.15, -1.05, 15.5), 1.25, (0, -30, 0))
    y = -1.12
    text(b, "ERASE", 3.5, 0.35, (-1.7, y, 11.35), "white")
    text(b, "THE", 1.25, 0.3, (-6.2, y, 8.6), "white")
    text(b, "BOARD", 3.1, 0.35, (1.6, y, 8.55), "orange")
    eraser_icon(b, (7.6, y, 11.7), 1.2, (0, -32, 0))
    box(b, (11.6, 0.3, 1.3), (0, -1.05, 6.0), "teal_dark", 0.3)
    text(b, "QUEUE", 0.9, 0.2, (0, -1.22, 6.0), "white")
    box(b, (11.6, 0.3, 1.5), (0, -1.05, 4.5), "white", 0.3)
    made += [b, g]

    # ---- 2. four party pads: stand radius 7, name sign on a post at the back
    for i, name in enumerate(("SOLO", "DUO", "TRIO", "SQUAD")):
        p, pg = f"Play_Pad{i + 1}", f"Play_Pad{i + 1}_Glow"
        cone(p, 8.2, 7.6, 0.7, (0, 0, 0.35), "grey", 28)
        for k in range(6):
            a = math.radians(60 * k + 30)
            box(p, (2.8, 1.3, 0.55), (7.55 * math.cos(a), 7.55 * math.sin(a), 0.5), "orange", 0.12, rot=(0, 0, 60 * k + 120))
        tube(p, 7.3, 6.1, 0.3, (0, 0, 0.8), "teal", 28)
        tube(pg, 6.1, 5.4, 0.26, (0, 0, 0.8), "cyan", 28)
        cyl(p, 5.4, 0.3, (0, 0, 0.78), "white", "Z", 28)
        text(p, str(i + 1), 7.4, 0.12, (0, 0.1, 0.96), "teal", rot=(-90, 0, 0))
        box(p, (0.75, 0.75, 5.6), (0, 7.7, 3.3), "teal", 0.1)
        box(p, (1.6, 1.6, 0.5), (0, 7.7, 0.85), "teal_dark", 0.12)
        box(p, (7.2, 0.8, 2.7), (0, 7.7, 6.8), "orange", 0.35)
        box(p, (6.5, 0.3, 2.05), (0, 7.25, 6.8), "teal_dark", 0.25)
        text(p, name, 1.35 if len(name) < 5 else 1.2, 0.2, (0, 7.05, 6.8), "white")
        _shift([p, pg], 44 + 22 * i)
        made += [p, pg]

    # ---- 3. spawn pad: radius 7, glowing centre
    s, sg = "Play_Spawn", "Play_Spawn_Glow"
    cone(s, 7.0, 6.4, 0.7, (0, 0, 0.35), "grey", 28)
    for k in range(8):
        a = math.radians(45 * k)
        box(s, (2.6, 1.4, 0.6), (6.3 * math.cos(a), 6.3 * math.sin(a), 0.55), "orange" if k % 2 == 0 else "white", 0.12, rot=(0, 0, 45 * k + 90))
    tube(s, 5.7, 4.6, 0.34, (0, 0, 0.8), "teal", 28)
    tube(sg, 4.6, 4.0, 0.3, (0, 0, 0.8), "cyan_light", 28)
    cyl(sg, 4.0, 0.24, (0, 0, 0.77), "cyan", "Z", 28)
    _shift([s, sg], 136)
    made += [s, sg]

    # ---- 4. queue status sign: 10 x 3.4, blank dark face for live text, faces -Y, centred on its origin
    q = "Play_QueueSign"
    for sx in (-1, 1):
        box(q, (1.3, 1.0, 1.9), (sx * 5.2, 0, 0), "orange", 0.25)
    box(q, (10, 0.8, 3.4), (0, 0, 0), "white", 0.55)
    box(q, (9.2, 0.3, 2.6), (0, -0.35, 0), "teal_dark", 0.4)
    box(q, (2.2, 0.5, 0.4), (0, 0, 1.75), "teal", 0.1)
    box(q, (2.2, 0.5, 0.4), (0, 0, -1.75), "teal", 0.1)
    _shift([q], 156)
    made += [q]
    ASSETS["LobbyPlaySet"] = made


# ================================================================ 22. LOBBY SIGN SET (sheet 5; one FBX, meshes spread along X)
def build_sign_set():
    made = []

    # ---- 1. logo sign: 24 wide, ~14.5 tall, stands on two legs, faces -Y
    t = "Sign_Logo"
    for sx in (-1, 1):
        box(t, (1.7, 1.5, 3.6), (sx * 6.5, 0, 2.3), "white", 0.25)
        box(t, (2.6, 2.2, 0.9), (sx * 6.5, 0, 0.45), "orange", 0.25)
    outer = [(-12, 7.5), (-10, 11.8), (10, 11.8), (12, 7.5), (10, 3.2), (-10, 3.2)]
    inner = [(-10.9, 7.5), (-9.4, 11.0), (9.4, 11.0), (10.9, 7.5), (9.4, 4.0), (-9.4, 4.0)]
    poly(t, outer, 1.2, (0, 0, 0), "teal")
    poly(t, inner, 0.5, (0, -0.55, 0), "white")
    y = -0.95
    text(t, "ERASE", 3.3, 0.4, (0.3, y, 9.15), "teal")
    text(t, "THE", 1.15, 0.3, (-6.5, y, 5.95), "charcoal")
    text(t, "BOARD", 3.0, 0.4, (1.5, y, 5.75), "orange")
    for sx in (-1, 1):
        for k, a in enumerate((-28, 0, 28)):
            box(t, (1.2, 0.3, 0.36), (sx * 9.2, y + 0.1, 7.5 + 0.75 * (k - 1) * 1.0), "orange", 0.08, rot=(0, -sx * a, 0))
        for z in (10.3, 4.7):
            cyl(t, 0.3, 0.3, (sx * 8.7, -0.85, z), "grey", "Y", 8)
    # eraser sitting on top, with three sparks
    rot = (0, -20, 0)
    M = Euler([math.radians(a) for a in rot]).to_matrix()
    c = Vector((-3.4, 0, 12.75))
    box(t, (4.8, 1.5, 2.2), c, "white", 0.3, rot=rot)
    o = c + M @ Vector((1.6, 0, 0))
    box(t, (2.0, 1.62, 2.32), o, "orange", 0.3, rot=rot)
    for k, a in enumerate((60, 35, 10)):
        box(t, (1.3, 0.35, 0.38), (1.2 + 0.9 * k, 0, 14.3 - 0.75 * k), "orange", 0.08, rot=(0, -a, 0))
    made += [t]

    # ---- 2. hanging mascot: eraser buddy inside a ring; ceiling mount at z = 0, faces -Y
    m = "Sign_Mascot"
    cyl(m, 1.2, 0.5, (0, 0, -0.25), "grey", "Z", 10)
    box(m, (0.45, 0.45, 1.5), (0, 0, -1.2), "teal", 0.08)
    RC, RR, N = -6.3, 4.3, 20
    for k in range(N):
        a = 2 * math.pi * (k + 0.5) / N
        col = "cream" if k % 5 == 2 else ("orange" if k % 10 == 7 else "teal")
        box(m, (2 * math.pi * RR / N + 0.25, 0.75, 0.75), (RR * math.cos(a), 0, RC + RR * math.sin(a)), col, 0.12,
            rot=(0, -math.degrees(a) - 90, 0))
    box(m, (0.9, 0.9, 0.9), (0, 0, RC + RR), "grey", 0.15)
    box(m, (0.25, 0.25, 0.9), (0, 0, RC + 2.5), "grey", 0)
    bz = RC - 0.2
    box(m, (3.1, 2.1, 3.6), (0, 0, bz), "white", 0.45)
    box(m, (3.16, 2.16, 1.15), (0, 0, bz + 1.35), "orange", 0.3)
    box(m, (3.16, 2.16, 0.95), (0, 0, bz - 1.4), "teal", 0.3)
    for sx in (-1, 1):
        ball(m, 0.24, (sx * 0.62, -1.02, bz + 0.2), "black")
        box(m, (0.42, 0.06, 0.24), (sx * 1.05, -1.07, bz - 0.2), "pink", 0.02)
        box(m, (1.1, 0.6, 0.55), (sx * 1.95, 0, bz - 0.1), "white", 0.15, rot=(0, -sx * 35, 0))
        box(m, (0.95, 1.0, 0.55), (sx * 0.75, 0, bz - 2.1), "orange", 0.15)
    smile = [(-0.42, 0)] + [(0.42 * math.cos(math.pi + math.pi * k / 8), 0.36 * math.sin(math.pi + math.pi * k / 8)) for k in range(1, 8)] + [(0.42, 0)]
    poly(m, smile, 0.08, (0, -1.07, bz - 0.25), "black")
    _shift([m], 30)
    made += [m]

    # ---- 3. floor arrow: one chevron inlay, points +Y
    a_ = "Sign_Arrow"
    flat(a_, chevron(0, 0, 6.4, 2.4), 0.0, 0.1, "white")
    flat(a_, chevron(0, -0.38, 5.3, 1.55), 0.1, 0.18, "orange")
    _shift([a_], 46)
    made += [a_]

    # ---- 4. wall category signs: 11 x 3, bracket on the left, wall behind (+Y)
    def icon_play(t, cx, y, cz):
        poly(t, [(-0.6, 0.85), (0.85, 0), (-0.6, -0.85)], 0.2, (cx, y, cz), "orange")

    def icon_shop(t, cx, y, cz):
        cart_icon(t, cx + 0.2, y, cz + 0.05, 0.72, "orange", 0.2)

    def icon_garage(t, cx, y, cz):
        cyl(t, 0.62, 0.2, (cx, y, cz), "orange", "Y", 12)
        for k in range(6):
            box(t, (0.4, 0.2, 2.05), (cx, y, cz), "orange", 0, rot=(0, 30 * k, 0))
        cyl(t, 0.26, 0.24, (cx, y, cz), "white", "Y", 10)

    def icon_trophy(t, cx, y, cz):
        cup = [(-0.75, 0.85), (0.75, 0.85), (0.5, -0.05), (0.16, -0.3), (0.16, -0.58), (0.55, -0.58), (0.55, -0.88),
               (-0.55, -0.88), (-0.55, -0.58), (-0.16, -0.58), (-0.16, -0.3), (-0.5, -0.05)]
        poly(t, cup, 0.2, (cx, y, cz), "orange")

    signs = (("Sign_Play", "PLAY", 1.35, icon_play), ("Sign_Shop", "SHOP", 1.35, icon_shop),
             ("Sign_Garage", "GARAGE", 1.15, icon_garage), ("Sign_Leaderboard", "LEADERBOARD", 0.74, icon_trophy))
    for i, (t, word, size, icon) in enumerate(signs):
        for z in (-0.75, 0.75):
            box(t, (1.0, 1.1, 0.95), (-5.3, 0.25, z), "grey", 0.15)
        poly(t, [(-4.9, 1.5), (3.9, 1.5), (5.1, 0), (3.9, -1.5), (-4.9, -1.5)], 0.6, (0, 0, 0), "teal")
        poly(t, [(-4.5, 1.12), (3.65, 1.12), (4.5, 0), (3.65, -1.12), (-4.5, -1.12)], 0.3, (0, -0.3, 0), "white")
        icon(t, -3.2, -0.5, 0)
        text(t, word, size, 0.2, (0.75, -0.52, 0), "teal")
        _shift([t], 60 + 14 * i)
        made += [t]
    ASSETS["LobbySignSet"] = made


# ================================================================ 23. LOBBY FIXTURE SET (sheet 3; one FBX, meshes spread along X)
def _absorb(dst, src, M):
    """Move everything built in the temp target `src` into `dst`, transformed by M."""
    bm = TARGETS.pop(src)
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    bm.free()
    T(dst).from_mesh(me)
    bpy.data.meshes.remove(me)


def gear_icon(t, cx, y, cz, s, color, hole, th=0.2):
    cyl(t, 0.7 * s, th, (cx, y, cz), color, "Y", 16)
    for k in range(4):
        box(t, (0.5 * s, th, 2.2 * s), (cx, y, cz), color, 0, rot=(0, 45 * k, 0))
    cyl(t, 0.3 * s, th + 0.04, (cx, y, cz), hole, "Y", 10)


def build_fixture_set():
    made = []

    # ---- 1. shop counter: 18.6 wide x 8.6 deep (+ awning), ~15 tall with the sign, open front faces -Y
    s, g = "Fix_Shop", "Fix_Shop_Glow"
    box(s, (18.6, 8.6, 0.9), (0, 0, 0.45), "orange", 0.2)
    box(s, (17.6, 7.8, 0.3), (0, 0, 1.0), "teal", 0.08)
    box(s, (15.2, 5.6, 0.12), (0, 0.3, 1.2), "grey_dark", 0)                    # inside floor
    box(s, (15.4, 2.2, 3.0), (0, -2.8, 2.6), "white", 0.2)                      # counter
    box(s, (13.6, 0.2, 1.7), (0, -3.92, 2.6), "offwhite", 0.08)
    box(s, (16.0, 2.9, 0.4), (0, -2.8, 4.3), "offwhite", 0.12)
    box(g, (12.0, 0.2, 0.3), (0, -3.95, 1.45), "amber", 0.05)
    for sx in (-1, 1):
        box(s, (1.8, 1.8, 8.9), (sx * 8.1, -2.9, 5.55), "white", 0.25)          # front pillar
        box(s, (2.3, 2.3, 0.9), (sx * 8.1, -2.9, 1.6), "orange", 0.2)
        box(s, (1.0, 5.6, 8.9), (sx * 8.3, 0.9, 5.55), "grey", 0.15)            # side wall
        box(g, (0.7, 0.5, 1.0), (sx * 8.1, -3.9, 7.6), "amber", 0.15)           # lamp
        box(s, (0.95, 0.4, 1.3), (sx * 8.1, -3.82, 7.6), "orange", 0.12)
    box(s, (17.4, 0.8, 8.9), (0, 3.6, 5.55), "grey", 0.15)                      # back wall
    box(s, (15.4, 0.3, 6.6), (0, 3.1, 5.9), "charcoal", 0.1)
    box(s, (14.2, 1.5, 0.35), (0, 2.3, 5.6), "wood", 0.08)                      # shelf + stock
    for x, w, h, c in ((-5.2, 1.6, 1.4, "cardboard"), (-3.3, 1.3, 1.0, "teal"), (-0.4, 1.5, 1.2, "cardboard"),
                       (1.6, 1.2, 1.5, "orange"), (4.6, 1.7, 1.1, "cardboard")):
        box(s, (w, 1.1, h), (x, 2.3, 5.78 + h / 2), c, 0.1)
    box(s, (1.7, 1.5, 0.8), (-4.2, -2.8, 4.9), "charcoal", 0.12)                # till
    box(s, (1.1, 0.9, 0.75), (-4.2, -2.5, 5.6), "charcoal", 0.1, rot=(-20, 0, 0))
    box(g, (0.75, 0.06, 0.4), (-4.2, -2.93, 5.75), "cyan", 0.02, rot=(-20, 0, 0))
    box(s, (1.7, 1.5, 1.3), (3.0, -2.8, 5.15), "cardboard", 0.1)
    box(s, (1.3, 1.3, 1.0), (4.9, -2.7, 5.0), "cardboard", 0.1, rot=(0, 0, 14))
    box(s, (1.2, 1.2, 0.9), (3.4, -2.8, 6.25), "wood_light", 0.1, rot=(0, 0, -10))
    box(s, (19.4, 9.4, 1.2), (0, 0, 10.6), "teal_dark", 0.25)                   # roof
    box(s, (19.8, 9.8, 0.4), (0, 0, 10.2), "white", 0.1)
    box(s, (12.5, 6.0, 0.6), (0, 0.4, 11.4), "orange", 0.2)
    n, x0, x1 = 9, -9.9, 9.9                                                    # striped awning
    w = (x1 - x0) / n
    for k in range(n):
        c = "teal" if k % 2 == 0 else "white"
        xa, xb = x0 + k * w, x0 + (k + 1) * w
        slab3(s, [(xa, -4.6, 10.6), (xb, -4.6, 10.6), (xb, -7.6, 8.6), (xa, -7.6, 8.6)], 0.4, c)
        box(s, (w - 0.06, 0.4, 1.1), ((xa + xb) / 2, -7.6, 8.35), c, 0.16)
    tmp = "_tmp_sign"                                                           # tilted SHOP sign on the roof
    box(tmp, (10.6, 1.0, 3.1), (1.3, 0, 0), "orange", 0.4)
    box(tmp, (9.6, 0.3, 2.2), (1.3, -0.45, 0), "teal_dark", 0.3)
    text(tmp, "SHOP", 1.9, 0.25, (1.3, -0.64, 0), "white")
    box(tmp, (3.5, 1.2, 3.1), (-5.3, 0, -0.35), "white", 0.45)
    cart_icon(tmp, -5.15, -0.66, -0.3, 0.8, "orange", 0.2)
    _absorb(s, tmp, Matrix.Translation((0, -3.6, 13.35)) @ Matrix.Rotation(math.radians(-4), 4, "Y"))
    for x in (-3.0, 4.0):
        box(s, (0.6, 0.6, 1.5), (x, -3.5, 11.55), "grey", 0.08)
    made += [s, g]

    # ---- 2. garage bay: 23 wide x 10 deep, ~13.5 tall, open front faces -Y; robot + drone parked inside
    a, ag = "Fix_Garage", "Fix_Garage_Glow"
    box(a, (22.8, 9.8, 0.8), (0, 0, 0.4), "orange", 0.2)
    box(a, (22.0, 9.2, 0.4), (0, 0, 0.95), "white", 0.1)
    box(a, (17.4, 7.6, 0.12), (0, 0.2, 1.2), "grey_dark", 0)
    for sx in (-1, 1):
        box(a, (2.2, 8.2, 8.4), (sx * 9.8, 0.3, 5.35), "teal", 0.2)             # side wall
        box(a, (2.7, 1.4, 8.4), (sx * 9.8, -4.0, 5.35), "offwhite", 0.25)       # front post
        box(a, (3.1, 1.8, 1.3), (sx * 9.8, -4.0, 1.8), "orange", 0.25)
        box(a, (3.1, 1.8, 1.1), (sx * 9.8, -4.0, 9.0), "orange", 0.25)
        box(ag, (0.5, 0.2, 4.6), (sx * 9.8, -4.72, 5.4), "cyan", 0.08)
        box(a, (0.5, 5.0, 1.4), (sx * 10.75, 0.3, 5.4), "white", 0.1, rot=(-25, 0, 0))   # slanted side stripe
    box(a, (20.0, 0.8, 8.4), (0, 3.9, 5.35), "offwhite", 0.15)                  # back wall
    box(a, (17.4, 0.3, 7.7), (0, 3.4, 5.3), "charcoal", 0.1)
    gear_icon(a, 0, 4.36, 5.4, 1.5, "teal", "offwhite", 0.2)                    # gear on the outside back
    box(a, (23.0, 10.0, 1.3), (0, 0, 10.2), "white", 0.3)                       # roof
    box(a, (23.4, 10.4, 0.45), (0, 0, 9.8), "orange", 0.1)
    box(a, (19.0, 7.0, 0.5), (0, 0.4, 11.05), "teal", 0.15)
    box(ag, (15.0, 0.4, 0.25), (0, -3.4, 9.5), "cyan_light", 0.05)              # ceiling light strip
    sign = [(-7.4, 0), (-6.3, 2.0), (6.3, 2.0), (7.4, 0), (6.3, -2.0), (-6.3, -2.0)]
    inner = [(-6.7, 0), (-5.9, 1.5), (5.9, 1.5), (6.7, 0), (5.9, -1.5), (-5.9, -1.5)]
    poly(a, sign, 1.0, (0, -4.9, 11.7), "orange")
    poly(a, inner, 0.4, (0, -5.3, 11.7), "teal_dark")
    gear_icon(a, -4.3, -5.56, 11.7, 1.0, "white", "teal_dark", 0.2)
    text(a, "GARAGE", 1.55, 0.25, (1.2, -5.56, 11.7), "white")
    # robot (left)
    rx, ry = -4.6, 0.4
    box(a, (2.6, 2.0, 0.7), (rx, ry, 1.6), "grey_dark", 0.2)
    box(a, (2.2, 1.7, 2.3), (rx, ry, 3.1), "white", 0.3)
    box(a, (1.2, 0.2, 0.8), (rx, ry - 0.86, 3.2), "orange", 0.08)
    box(a, (0.6, 0.6, 0.4), (rx, ry, 4.4), "grey", 0.08)
    box(a, (2.9, 2.1, 2.0), (rx, ry, 5.55), "white", 0.4)
    box(a, (2.2, 0.2, 1.25), (rx, ry - 1.0, 5.55), "teal_dark", 0.1)
    for sx in (-1, 1):
        box(ag, (0.42, 0.1, 0.5), (rx + sx * 0.5, ry - 1.1, 5.65), "cyan", 0.08)
        box(a, (0.55, 0.8, 1.9), (rx + sx * 1.45, ry, 3.2), "teal", 0.15, rot=(0, -sx * 12, 0))
        box(a, (0.4, 0.5, 0.9), (rx + sx * 1.6, ry, 5.55), "orange", 0.1)
    box(a, (0.16, 0.16, 0.8), (rx, ry, 6.9), "grey", 0)
    ball(a, 0.25, (rx, ry, 7.4), "orange")
    # drone on a stand (right)
    dx, dy, dz = 3.2, 0.4, 5.4
    cyl(a, 1.1, 0.3, (dx, dy, 1.4), "teal", "Z", 12)
    box(a, (0.35, 0.35, 3.4), (dx, dy, 3.2), "grey", 0.05)
    box(a, (2.0, 1.6, 0.8), (dx, dy, dz), "white", 0.25)
    box(a, (0.9, 0.2, 0.45), (dx, dy - 0.8, dz), "teal_dark", 0.06)
    box(ag, (0.35, 0.08, 0.2), (dx, dy - 0.9, dz), "cyan", 0.03)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(a, (1.5, 0.22, 0.2), (dx + sx * 1.3, dy + sy * 0.9, dz + 0.1), "grey", 0.04, rot=(0, 0, sx * sy * 32))
            cyl(a, 0.2, 0.5, (dx + sx * 1.9, dy + sy * 1.3, dz + 0.3), "charcoal", "Z", 8)
            cyl(a, 0.85, 0.08, (dx + sx * 1.9, dy + sy * 1.3, dz + 0.6), "teal_light", "Z", 12)
    for x, y, w, h, z0, r in ((6.9, 1.6, 1.9, 1.6, 1.26, 8), (5.9, -1.0, 1.6, 1.3, 1.26, -12), (7.0, 1.5, 1.3, 1.0, 2.86, -6)):
        box(a, (w, w * 0.85, h), (x, y, z0 + h / 2), "cardboard", 0.1, rot=(0, 0, r))
    _shift([a, ag], 30)
    made += [a, ag]

    # ---- 3. leaderboard wall panel: 20 x 11 (+ crown), wall behind (+Y), centred on its origin.
    #         The dark screen (17 x 6.4, centre z = -1.0) is left blank: the game draws the live ranks on it.
    l, lg = "Fix_Leaderboard", "Fix_Leaderboard_Glow"
    box(l, (19.2, 0.4, 10.2), (0, 0.45, 0), "grey", 0.1)
    poly(l, octagon(10, 5.5, 1.3), 0.9, (0, 0, 0), "white")
    poly(l, octagon(9.4, 4.9, 1.1), 0.5, (0, -0.4, 0), "teal")
    box(l, (17.0, 0.3, 6.4), (0, -0.6, -1.0), "teal_dark", 0.2)
    text(l, "LEADERBOARD", 1.3, 0.2, (0, -0.72, 3.45), "white")
    for sx in (-1, 1):
        box(lg, (0.5, 0.3, 4.4), (sx * 8.95, -0.7, -1.0), "amber", 0.1)
        for sz in (-1, 1):
            box(l, (1.7, 1.1, 1.7), (sx * 9.3, 0, sz * 4.8), "offwhite", 0.3, rot=(0, 45, 0))
            cyl(l, 0.28, 1.2, (sx * 9.3, 0, sz * 4.8), "grey", "Y", 8)
    box(l, (8.0, 1.0, 0.6), (0, -0.1, -5.45), "orange", 0.15)
    box(l, (5.2, 1.0, 0.7), (0, -0.1, 5.6), "yellow_dark", 0.15)
    crown = [(-2.3, 0), (-2.8, 2.0), (-1.3, 1.0), (0, 2.5), (1.3, 1.0), (2.8, 2.0), (2.3, 0)]
    poly(l, crown, 0.7, (0, -0.1, 5.85), "yellow")
    for x, z in ((-2.8, 7.85), (0, 8.35), (2.8, 7.85)):
        ball(l, 0.32, (x, -0.1, z), "amber")
    _shift([l, lg], 58)
    made += [l, lg]
    ASSETS["LobbyFixtureSet"] = made


def build_decor_set():
    """Sheet 4 leftovers in one FBX: ceiling panel light, bench, wall panel. All face -Y; origin at the mount / floor."""
    made = []

    # ---- 5. ceiling light (panel): hangs from z = 0, glowing diffuser underneath
    l, lg = "Decor_PanelLight", "Decor_PanelLight_Glow"
    for sx in (-1, 1):
        box(l, (1.3, 1.3, 0.3), (sx * 5.5, 0, -0.15), "grey", 0.08)
        cyl(l, 0.2, 3.2, (sx * 5.5, 0, -1.8), "grey", "Z", 8)
    box(l, (14.0, 3.4, 1.1), (0, 0, -3.95), "teal", 0.3)
    box(l, (14.4, 3.8, 0.3), (0, 0, -3.5), "white", 0.1)
    box(lg, (12.6, 2.2, 0.2), (0, 0, -4.58), "cyan_light", 0.05)
    made += [l, lg]

    # ---- 6. bench / seating block: three orange cushions on a layered base, 12 wide, 3 tall
    b = "Decor_Bench"
    box(b, (11.4, 3.2, 0.8), (0, 0, 0.4), "grey", 0.15)
    box(b, (11.7, 3.5, 0.3), (0, 0, 1.0), "teal", 0.08)
    box(b, (12.0, 3.7, 0.9), (0, 0, 1.6), "white", 0.25)
    for k in (-1, 0, 1):
        box(b, (3.8, 3.2, 1.0), (k * 3.95, 0, 2.55), "orange", 0.35)
    _shift([b], 20)
    made += [b]

    # ---- 7. wall panel: 12 x 6.6, teal screen with orange chevrons and the eraser mark, wall behind (+Y)
    w = "Decor_WallPanel"
    box(w, (12.0, 0.8, 6.6), (0, 0.4, 0), "grey", 0.25)
    box(w, (10.8, 0.4, 5.4), (0, -0.1, 0), "teal", 0.2)
    for sx in (-1, 1):
        poly(w, [(sx * 5.2, -2.5), (sx * 4.1, -2.5), (sx * 3.2, 2.5), (sx * 5.2, 2.5)], 0.2, (0, -0.4, 0), "orange")
        for sz in (-1, 1):
            cyl(w, 0.22, 0.3, (sx * 5.7, -0.1, sz * 2.9), "offwhite", "Y", 8)
    eraser_icon(w, (0, -0.55, 0), 1.6, (0, -30, 0))
    _shift([w], 40)
    made += [w]
    ASSETS["LobbyDecorSet"] = made


# ================================================================ 24. GHOST LIBRARIAN (character sheet; floats, faces -Y, wisp tip at z ~0)
def ellip(t, r, loc, color, rot=(0, 0, 0), seg=(14, 10)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg[0], v_segments=seg[1], radius=1)
    bmesh.ops.scale(bm, vec=Vector(r), verts=bm.verts)
    _smooth(bm, 3)
    _finish(bm, color, loc, rot, t)


def cone_ab(t, a, b, r1, r2, color, seg=12):
    """Cone from point a (radius r1) to point b (radius r2)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=d.length)
    _smooth(bm)
    M = Matrix.Translation((a + b) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    _merge(bm, color, M, t)


def ring(t, r_out, r_in, depth, loc, color, axis="Y", seg=16):
    tube("_tmp_ring", r_out, r_in, depth, (0, 0, 0), color, seg)
    R = {"Y": Matrix.Rotation(math.radians(90), 4, "X"), "X": Matrix.Rotation(math.radians(90), 4, "Y"), "Z": Matrix.Identity(4)}[axis]
    _absorb(t, "_tmp_ring", Matrix.Translation(loc) @ R)


def quad_slab(t, c, thick, color):
    """Quad c (4 points) thickened toward -Y."""
    bm = bmesh.new()
    a = [bm.verts.new(p) for p in c]
    b = [bm.verts.new((p[0], p[1] - thick, p[2])) for p in c]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _merge(bm, color, Matrix.Identity(4), t)


def _lerp_table(tab, z):
    tab = sorted(tab)
    if z <= tab[0][0]:
        return tab[0][1]
    for (z0, v0), (z1, v1) in zip(tab, tab[1:]):
        if z <= z1:
            return v0 + (v1 - v0) * (z - z0) / (z1 - z0)
    return tab[-1][1]


def _catmull(pts, sub, closed=False):
    P = [Vector(p) for p in pts]
    n = len(P)
    if closed:
        ext, segs = [P[-1]] + P + [P[0], P[1]], n
    else:
        ext, segs = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]], n - 1
    out = []
    for i in range(segs):
        p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        for k in range(sub):
            s = k / sub
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s * s + (-p0 + 3 * p1 - 3 * p2 + p3) * s ** 3))
    if not closed:
        out.append(P[-1])
    return out


def sweep(t, pts, radii, color, seg=10, sub=4, closed=False, flat=1.0):
    """Tapered tube along a smooth curve through pts (radii per point, or one number)."""
    path = _catmull(pts, sub, closed)
    m = len(path)
    if isinstance(radii, (int, float)):
        R = [radii] * m
    else:
        R = []
        for j in range(m):
            u = j / sub
            i = min(int(u), len(radii) - 2)
            f = u - i
            R.append(max(0.015, radii[i] * (1 - f) + radii[i + 1] * f))
    tang = []
    for j in range(m):
        d = (path[(j + 1) % m] - path[j - 1]) if closed else (path[min(j + 1, m - 1)] - path[max(j - 1, 0)])
        tang.append(d.normalized())
    norms = []
    if closed:
        c = sum(path, Vector()) / m
        for j in range(m):
            r = path[j] - c
            norms.append((r - tang[j] * r.dot(tang[j])).normalized())
    else:
        ref = Vector((0, 0, 1)) if abs(tang[0].z) < 0.9 else Vector((1, 0, 0))
        nrm = (ref - tang[0] * ref.dot(tang[0])).normalized()
        norms.append(nrm)
        for j in range(1, m):
            nrm = tang[j - 1].rotation_difference(tang[j]) @ nrm
            nrm = (nrm - tang[j] * nrm.dot(tang[j])).normalized()
            norms.append(nrm)
    bm = bmesh.new()
    rings = []
    for j in range(m):
        bn = tang[j].cross(norms[j])
        rings.append([bm.verts.new(path[j] + R[j] * (math.cos(2 * math.pi * k / seg) * norms[j] * flat + math.sin(2 * math.pi * k / seg) * bn))
                      for k in range(seg)])
    for j in range(m if closed else m - 1):
        a, b2 = rings[j], rings[(j + 1) % m]
        for k in range(seg):
            kk = (k + 1) % seg
            bm.faces.new((a[k], a[kk], b2[kk], b2[k]))
    if not closed:
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _smooth(bm, 1.2)
    _merge(bm, color, Matrix.Identity(4), t)


def loft_shell(t, rings, color, thick=0.06, closed=True, smooth=0.6):
    """Cloth-like solid skin through rings of points (same count each); inner side pulled toward each ring's centre."""
    bm = bmesh.new()
    O, I = [], []
    for r in rings:
        c = sum((Vector(p) for p in r), Vector()) / len(r)
        O.append([bm.verts.new(p) for p in r])
        inner = []
        for p in r:
            v = Vector(p) - c
            L = max(v.length, 1e-4)
            inner.append(bm.verts.new(c + v * max(0.05, (L - thick) / L)))
        I.append(inner)
    n = len(rings[0])
    m = n if closed else n - 1
    for i in range(len(rings) - 1):
        for k in range(m):
            j = (k + 1) % n
            bm.faces.new((O[i][k], O[i][j], O[i + 1][j], O[i + 1][k]))
            bm.faces.new((I[i][k], I[i + 1][k], I[i + 1][j], I[i][j]))
    for i in (0, len(rings) - 1):
        for k in range(m):
            j = (k + 1) % n
            bm.faces.new((O[i][k], I[i][k], I[i][j], O[i][j]))
    if not closed:
        for i in range(len(rings) - 1):
            for k in (0, n - 1):
                bm.faces.new((O[i][k], O[i + 1][k], I[i + 1][k], I[i][k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if smooth:
        _smooth(bm, smooth)
    _merge(bm, color, Matrix.Identity(4), t)


def _grow(rings, d):
    """Push every ring point d further from its ring centre."""
    out = []
    for r in rings:
        c = sum((Vector(p) for p in r), Vector()) / len(r)
        out.append([c + (Vector(p) - c) * ((Vector(p) - c).length + d) / max((Vector(p) - c).length, 1e-4) for p in r])
    return out


def egg_head(t, r, loc, color, taper=0.25):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=1)
    for v in bm.verts:
        z = v.co.z
        v.co.x *= r[0] * (1 + taper * min(0.0, z))
        v.co.y *= r[1] * (1 + 0.1 * min(0.0, z))
        v.co.z *= r[2]
    _smooth(bm, 3)
    _finish(bm, color, loc, (0, 0, 0), t)


def voxel_mesh(vox, v, origin):
    """vox: {(i, j, k): (color, target)} -> greedy-merged cube faces, one quad per flat same-colour rectangle."""
    origin = Vector(origin)
    occ = set(vox)
    quads = {}
    for d in range(3):
        ua, va = [a for a in range(3) if a != d]
        for sgn in (-1, 1):
            slices = {}
            for p, cv in vox.items():
                q = list(p)
                q[d] += sgn
                if tuple(q) in occ:
                    continue
                slices.setdefault(p[d], {})[(p[ua], p[va])] = cv
            for s, mask in slices.items():
                done = set()
                for key in sorted(mask):
                    if key in done:
                        continue
                    cv = mask[key]
                    a, b0 = key
                    h = 1
                    while mask.get((a, b0 + h)) == cv and (a, b0 + h) not in done:
                        h += 1
                    wd = 1
                    while all(mask.get((a + wd, b0 + k)) == cv and (a + wd, b0 + k) not in done for k in range(h)):
                        wd += 1
                    for i in range(wd):
                        for k in range(h):
                            done.add((a + i, b0 + k))
                    plane = (s + 0.5 * sgn) * v

                    def P(uu, vv):
                        c = [0.0, 0.0, 0.0]
                        c[d], c[ua], c[va] = plane, uu * v, vv * v
                        return Vector(c) + origin

                    q4 = [P(a - 0.5, b0 - 0.5), P(a + wd - 0.5, b0 - 0.5), P(a + wd - 0.5, b0 + h - 0.5), P(a - 0.5, b0 + h - 0.5)]
                    if (q4[1] - q4[0]).cross(q4[2] - q4[1])[d] * sgn < 0:
                        q4.reverse()
                    quads.setdefault(cv[1], []).append((q4, cv[0]))
    for t, lst in quads.items():
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")
        for q4, col in lst:
            f = bm.faces.new([bm.verts.new(p) for p in q4])
            u = uv_of(col)
            for l in f.loops:
                l[uvl].uv = u
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        me = bpy.data.meshes.new("tmp")
        bm.to_mesh(me)
        bm.free()
        T(t).from_mesh(me)
        bpy.data.meshes.remove(me)


def build_ghost_librarian():
    """Blocky (voxel) version from the user's second sheet: T-pose, 0.25-stud blocks, face details as thin inlays."""
    b, w, g, bk, bg, bo = "Ghost_Body", "Ghost_Wisp", "Ghost_Glow", "Ghost_Book", "Ghost_BookGlow", "Ghost_BookOpen"
    SKIN, GOLD = "lavender_light", "ghost_gold"
    v = 0.25
    V = {}

    def put(i, j, k, col, t=b):
        V[(i, j, k)] = (col, t)

    def fill(x0, x1, y0, y1, z0, z1, col, t=b):
        for i in range(x0, x1 + 1):
            for j in range(y0, y1 + 1):
                for k in range(z0, z1 + 1):
                    put(i, j, k, col, t)

    # ---------------- wisp tail: stepped zig-zag (own mesh)
    for (x0, x1, y0, y1, z0, z1) in ((-3, 3, -2, 2, 6, 9), (-3, 2, -2, 2, 3, 5), (-2, 3, -2, 1, 1, 2), (-1, 3, -1, 1, -1, 0), (0, 3, -1, 1, -2, -2), (1, 3, -1, 0, -3, -3), (2, 4, -1, 0, -4, -4), (4, 5, -1, 0, -3, -3), (5, 5, -1, 0, -2, -2)):
        fill(x0, x1, y0, y1, z0, z1, "lavender", w)

    # ---------------- robe: upper robe, darker ragged lower skirt
    PAT = [0, 3, 1, 4, 2, 0, 4, 1, 3, 2]

    def hem(ix, iy, hx, hy):
        if iy == -hy:
            p = ix + 20
        elif iy == hy:
            p = ix + 50
        elif ix == -hx:
            p = iy + 80
        elif ix == hx:
            p = iy + 110
        else:
            return 9
        return 5 + PAT[(p // 2) % len(PAT)]

    for iz in range(5, 25):
        if iz >= 13:
            hx, hy = 5, 3
        elif iz >= 9:
            hx, hy = 6, 3
        else:
            hx, hy = 6, 4
        for ix in range(-hx, hx + 1):
            for iy in range(-hy, hy + 1):
                if abs(ix) == hx and abs(iy) == hy:
                    continue
                if iz < hem(ix, iy, 6, 4 if iz < 9 else 3):
                    continue
                put(ix, iy, iz, "robe" if iz >= 14 else "robe_dark")
    # front (raised one block): dark centre, thin gold lines with a light strip outside, wide gold tips
    for iz in range(11, 23):
        for ix in range(-3, 4):
            if iz <= 13:
                if ix == 0 or (iz == 11 and abs(ix) == 2):
                    continue
                col = GOLD
            else:
                col = "robe_dark" if abs(ix) <= 1 else (GOLD if abs(ix) == 2 else "robe_light")
            put(ix, -4, iz, col)
    # back: long light sash
    for iz in range(9, 18):
        for ix in range(-1, 2):
            put(ix, 4, iz, "robe_light")

    # ---------------- shoulder cape: gold bottom edge, V opening in front, pointed flap at the back
    for iz in range(21, 25):
        for ix in range(-7, 8):
            for iy in range(-4, 5):
                if abs(ix) == 7 and abs(iy) == 4:
                    continue
                if iy == -4 and abs(ix) <= iz - 22:
                    continue
                edge = iz == 21 and (abs(ix) == 7 or abs(iy) == 4) and not (iy == 4 and abs(ix) <= 5) and not (iy == -4 and abs(ix) <= 2)
                vee = iy == -4 and abs(ix) == iz - 21
                put(ix, iy, iz, GOLD if edge or vee else "robe")
    for iz, wd in ((20, 5), (19, 4), (18, 3), (17, 1)):
        for ix in range(-wd, wd + 1):
            put(ix, 5, iz, GOLD if abs(ix) == wd or iz == 17 else "robe")
    for ix in range(-5, 6):
        put(ix, 5, 21, "robe")
        put(ix, 5, 22, "robe")
    put(-6, 5, 21, GOLD)
    put(6, 5, 21, GOLD)
    for ix in range(-3, 4):                           # collar behind the neck
        for iy in range(1, 4):
            put(ix, iy, 25, "robe_dark")
    # collar gem
    for (ix, iz) in ((0, 22), (-1, 21), (1, 21), (0, 20)):
        put(ix, -5, iz, GOLD)
    put(0, -5, 21, GOLD)
    put(0, -6, 21, "gem_yellow", g)

    # ---------------- sleeves (T-pose, widening bell) and mitten hands with the thumb up
    for s in (-1, 1):
        for k in range(5):
            ix = s * (6 + k)
            top, bot, hy = 21 - k // 2, 18 - k, 2 + k // 3
            for iz in range(bot, top + 1):
                for iy in range(-hy, hy + 1):
                    inner = k == 4 and abs(iy) < hy and bot < iz < top
                    put(ix, iy, iz, "robe_dark" if inner else "robe_light")
        fill(min(s * 11, s * 13), max(s * 11, s * 13), -1, 1, 16, 17, SKIN)
        put(s * 11, -1, 18, SKIN)
        put(s * 12, -1, 18, SKIN)

    # ---------------- head with chamfered corners, neck
    fill(-1, 1, -1, 1, 24, 25, SKIN)
    for ix in range(-4, 5):
        for iy in range(-4, 4):
            for iz in range(26, 34):
                if abs(ix) == 4 and iz in (26, 33):
                    continue
                if abs(ix) == 4 and iy in (-4, 3):
                    continue
                if iz == 26 and iy == -4 and abs(ix) >= 3:
                    continue
                put(ix, iy, iz, SKIN)

    # ---------------- hair (three tones), bangs, side curls, bun with a curl on top
    hair = set()

    def h(i, j, k):
        if (i, j, k) not in V or V[(i, j, k)][0] != SKIN:
            hair.add((i, j, k))

    for ix in range(-6, 7):
        for iy in range(-4, 7):
            for iz in range(24, 38):
                inside = (ix / 6.0) ** 2 + ((iy - 1) / 4.9) ** 2 + ((iz - 31.5) / 4.2) ** 2 <= 1
                if inside and not (iy <= -3 and abs(ix) <= 4 and iz <= 31) and not (iz <= 27 and iy < 1):
                    h(ix, iy, iz)
    for ix in range(-4, 5):                           # bangs across the forehead, swoop to the left
        for iz in (32, 33):
            h(ix, -5, iz)
    for ix in range(-4, 0):
        h(ix, -5, 31)
    h(-4, -5, 30)
    for ix in (3, 4):
        h(ix, -5, 31)
    for s in (-1, 1):                                 # ringlets beside the face, hooking outward
        for iz in range(24, 31):
            h(s * 5, -3, iz)
            h(s * 5, -2, iz)
        h(s * 6, -3, 24)
        h(s * 6, -3, 25)
        h(s * 6, -2, 24)
        for iz in range(28, 32):
            for iy in range(-1, 3):
                h(s * 6, iy, iz)
    for ix in range(-4, 5):                           # back of the head down to the collar
        for iy in range(1, 6):
            for iz in range(25, 31):
                if (ix / 4.7) ** 2 + ((iy - 1) / 4.6) ** 2 <= 1 and not (iz == 25 and (abs(ix) == 4 or iy == 5)):
                    h(ix, iy, iz)
    for ix in range(-4, 5):                           # bun
        for iy in range(-2, 5):
            for iz in range(34, 39):
                if (ix / 4.0) ** 2 + ((iy - 1) / 3.5) ** 2 + ((iz - 36.0) / 2.6) ** 2 <= 1:
                    h(ix, iy, iz)
    for (ix, iz) in ((-1, 38), (0, 38), (0, 39), (1, 39), (2, 39), (3, 39), (3, 38), (4, 38), (4, 37)):
        for iy in (0, 1):
            h(ix, iy, iz)
    for (ix, iz) in ((-5, 34), (-6, 34), (-6, 35), (-7, 35)):
        h(ix, 0, iz)
    for p in hair:                                    # tones in chunky 2-block patches, light on top
        n = ((p[0] // 2) * 7 + (p[1] // 2) * 3 + (p[2] // 2) * 5) % 6
        top = (p[0], p[1], p[2] + 1) not in hair
        put(*p, "lavender_pale" if (top and n < 2) else ("lavender_dark" if n == 5 else "lavender"))

    voxel_mesh(V, v, (0, 0, 0))

    # ---------------- face inlays on the head's front plane (y = -1.125)
    FY = -4.5 * v
    for sx in (-1, 1):
        ex, ez = sx * 0.45, 7.35
        ellip(b, (0.11, 0.03, 0.16), (ex, FY - 0.0, ez), "robe_dark")
        ellip(b, (0.08, 0.03, 0.09), (ex, FY - 0.02, ez - 0.05), "iris")
        ball(b, 0.03, (ex + 0.035, FY - 0.04, ez - 0.03), "white")
        # grumpy: heavy lid over the top of the eye, its edge sloping down toward the nose
        lo_in, lo_out = ez + 0.0, ez + 0.09
        lid = [(-0.15, ez + 0.2), (0.15, ez + 0.2), (0.15, lo_out if sx > 0 else lo_in), (-0.15, lo_in if sx > 0 else lo_out)]
        poly(b, [(x, z - ez) for x, z in lid], 0.04, (ex, FY - 0.06, ez), SKIN)
        beam(b, (ex - 0.15, FY - 0.085, lo_in if sx > 0 else lo_out), (ex + 0.15, FY - 0.085, lo_out if sx > 0 else lo_in), 0.03, 0.035, "robe_dark", 0)
        # angry brow: thick, slanted down toward the middle
        box(b, (0.34, 0.05, 0.075), (ex - sx * 0.02, FY - 0.11, ez + 0.25), "robe_dark", 0, rot=(0, -sx * 22, 0))
        ring(b, 0.3, 0.24, 0.06, (ex, FY - 0.05, ez), GOLD, "Y", 18)
        box(b, (0.36, 0.06, 0.06), (sx * 0.93, FY - 0.03, ez + 0.03), GOLD, 0)
        box(b, (0.06, 0.6, 0.06), (sx * 1.15, FY + 0.3, ez + 0.03), GOLD, 0)
        ellip(b, (0.1, 0.02, 0.05), (sx * 0.68, FY - 0.0, 6.95), "pink")
    box(b, (0.2, 0.06, 0.05), (0, FY - 0.05, 7.38), GOLD, 0)
    # frown: a thin upside-down arc
    frown = [(0.17 * math.cos(math.pi * k / 8), 0.08 * math.sin(math.pi * k / 8)) for k in range(9)]
    frown += [(0.12 * math.cos(math.pi * k / 8), 0.08 * math.sin(math.pi * k / 8) - 0.045) for k in range(8, -1, -1)]
    poly(b, frown, 0.05, (0, FY - 0.0, 6.84), "robe_dark")
    # beauty mark (mole) below the left corner of the mouth (screen right when facing her)
    ball(b, 0.036, (-0.3, FY - 0.0, 6.74), "robe_dark")

    # ---------------- books (0.2-stud blocks): closed, and open showing the pages
    vb = 0.2
    B = {}

    def bput(i, j, k, col, t):
        B[(i, j, k)] = (col, t)

    for ix in range(-3, 4):
        for iz in range(-4, 5):
            bput(ix, -1, iz, "book_purple", bk)
            bput(ix, 1, iz, "book_purple", bk)
    for iz in range(-4, 5):
        bput(-3, 0, iz, "robe_dark", bk)
    for ix in range(-2, 4):
        for iz in range(-3, 4):
            bput(ix, 0, iz, "cream", bk)
    for iy in (-2, 2):
        for cx in (-1, 1):
            for cz in (-1, 1):
                for (ox, oz) in ((0, 0), (-1, 0), (0, -1)):
                    bput(cx * 3 + cx * ox, iy, cz * 4 + cz * oz, GOLD, bk)
    for (ix, iz) in ((0, 1), (-1, 0), (1, 0), (0, -1)):
        bput(ix, -2, iz, GOLD, bk)
    bput(0, -2, 0, GOLD, bk)
    bput(0, -3, 0, "gem_yellow", bg)
    voxel_mesh(B, vb, (5.0, 0, 7.0))

    O = {}
    for ix in range(-7, 8):
        for iz in range(-4, 5):
            O[(ix, 1, iz)] = ("robe_dark" if ix == 0 else "book_purple", bo)
    for ix in list(range(-6, 0)) + list(range(1, 7)):
        for iz in range(-3, 4):
            O[(ix, 0, iz)] = ("cream", bo)
            if abs(ix) in (1, 2) and iz in (-3, 3):
                O.pop((ix, 0, iz))
    for cx in (-1, 1):
        for cz in (-1, 1):
            for (ox, oz) in ((0, 0), (-1, 0), (0, -1)):
                O[(cx * 7 + cx * ox, 0, cz * 4 + cz * oz)] = (GOLD, bo)
    voxel_mesh(O, vb, (8.6, 0, 7.0))
    ASSETS["GhostLibrarian"] = [b, w, g, bk, bg, bo]


# ================================================================ 25. LIVING BOOK (flying book monster; mouth opens to the front -Y)
def build_living_book():
    t, g, w, pg = "LivingBook", "LivingBook_Glow", "LivingBook_Wisp", "LivingBook_Pages"
    COV, DARK, PAGE, GOLD = "lbook_cover", "lbook_dark", "page_cream", "ghost_gold"
    Z0 = 2.0                                   # underside of the lower cover; the wisp hangs below

    # lower jaw: cover + page block bent into a V (dips in the middle like a smile)
    box(t, (4.0, 3.0, 0.32), (0, 0, Z0 + 0.16), COV, 0.1)
    for sx in (-1, 1):
        box(t, (1.9, 2.7, 0.8), (sx * 0.95, 0, Z0 + 0.72), PAGE, 0.08, rot=(0, -sx * 6, 0))
        for k, dz in enumerate((0.2, 0.42)):
            box(t, (1.7, 0.05, 0.05), (sx * 0.95, -1.36, Z0 + 0.5 + dz + 0.1 * sx * 0 + 0.09 * k), "cream", 0, rot=(0, -sx * 6, 0))
        for sy in (-1, 1):
            box(t, (0.62, 0.62, 0.44), (sx * 1.86, sy * 1.36, Z0 + 0.16), GOLD, 0.12)
    # chunky spine at the back = the hinge of the jaw
    box(t, (4.0, 0.5, 1.5), (0, 1.45, Z0 + 0.75), DARK, 0.18)

    # upper jaw: two cover halves tilted up at the outside (V), hinged at the back and pitched open
    tmp = "_tmp_lid"
    for sx in (-1, 1):
        box(tmp, (2.06, 3.0, 0.32), (sx * 1.02, -1.5, 0.16), COV, 0.1, rot=(0, -sx * 16, 0))
        for yy in (-2.86, -0.14):
            box(tmp, (0.62, 0.62, 0.46), (sx * 1.86, yy, 0.16 + 0.53), GOLD, 0.12, rot=(0, -sx * 16, 0))
    box(tmp, (0.62, 3.1, 0.42), (0, -1.5, 0.3), COV, 0.14)            # raised spine ridge along the top
    _absorb(t, tmp, Matrix.Translation((0, 1.5, Z0 + 1.3)) @ Matrix.Rotation(math.radians(-18), 4, "X"))

    # face in the dark gap: glowing angry eyes, little nose, open mouth with tongue
    box(t, (2.2, 1.4, 1.05), (0, -0.62, Z0 + 1.7), DARK, 0.32)
    for sx in (-1, 1):
        eye = [(-0.3, -0.08 * sx), (0.3, 0.08 * sx)] + [(0.3 * math.cos(-math.pi * k / 8), 0.24 * math.sin(-math.pi * k / 8) - 0.03) for k in range(1, 8)]
        poly(g, eye, 0.08, (sx * 0.45, -1.36, Z0 + 1.9), "eye_glow")
        poly(t, [(p[0] * 1.25, p[1] * 1.25) for p in eye], 0.05, (sx * 0.45, -1.33, Z0 + 1.9), "lavender")
    box(t, (0.26, 0.16, 0.22), (0, -1.38, Z0 + 1.72), DARK, 0.06)
    mouth = [(-0.3, 0)] + [(0.3 * math.cos(math.pi + math.pi * k / 8), 0.24 * math.sin(math.pi + math.pi * k / 8)) for k in range(1, 8)] + [(0.3, 0)]
    poly(t, mouth, 0.06, (0, -1.35, Z0 + 1.55), "robe_dark")
    ellip(t, (0.2, 0.05, 0.12), (0, -1.38, Z0 + 1.42), "lavender")

    # ghost wisp under the book (own mesh, for transparency)
    sweep(w, [(0, 0.3, Z0 + 0.15), (0.12, 0.32, Z0 - 0.55), (-0.32, 0.36, Z0 - 1.15), (0.08, 0.4, Z0 - 1.6), (0.38, 0.42, Z0 - 1.75), (0.45, 0.42, Z0 - 1.55)],
          [0.6, 0.46, 0.32, 0.18, 0.08, 0.03], "lavender", seg=12, sub=4)

    # two loose pages flying around (own mesh)
    box(pg, (0.62, 0.08, 0.5), (-2.7, -0.9, Z0 + 0.3), PAGE, 0.03, rot=(20, 15, 28))
    box(pg, (0.55, 0.08, 0.45), (2.75, -0.7, Z0 + 1.0), PAGE, 0.03, rot=(-15, -10, -22))
    ASSETS["LivingBook"] = [t, g, w, pg]


# ================================================================ 26. CRYSTAL ERASER HAMMER (pink eraser head, gold handle, crystal on top; front -Y)
def split_box(t, size, loc, bevel, split_z, col_lo, col_hi):
    """Chamfered box cut by the plane z = split_z (world); faces below get col_lo, above col_hi."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, profile=0.5, affect="EDGES")
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, split_z), plane_no=(0, 0, 1))
    uvl = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    lo, hi = uv_of(col_lo), uv_of(col_hi)
    for f in bm.faces:
        u = lo if f.calc_center_median().z < split_z else hi
        for l in f.loops:
            l[uvl].uv = u
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    bm.free()
    T(t).from_mesh(me)
    bpy.data.meshes.remove(me)


def build_crystal_hammer():
    t, gm = "CrystalHammer", "CrystalHammer_Gem"
    GOLD, PINK, PINK_D, CREAM = "ghost_gold", "eraser_pink", "eraser_pink_dark", "eraser_cream"

    # handle: chamfered octagonal pommel, grip, collar
    cyl(t, 0.38, 0.3, (0, 0, 0.15), GOLD, "Z", 8)
    cone(t, 0.38, 0.27, 0.14, (0, 0, 0.37), GOLD, 8)
    cone(t, 0.27, 0.38, 0.1, (0, 0, -0.05), GOLD, 8)
    cyl(t, 0.22, 1.5, (0, 0, 1.15), GOLD, "Z", 8)
    cone(t, 0.27, 0.36, 0.12, (0, 0, 1.92), GOLD, 8)
    cyl(t, 0.36, 0.26, (0, 0, 2.11), GOLD, "Z", 8)

    # head: cream band below, pink eraser block above, big chamfers
    split_box(t, (3.0, 1.35, 1.72), (0, 0, 3.1), 0.26, 2.86, CREAM, PINK)
    # front engravings: 4-point star in the middle, a lightning zig-zag each side (pointing outward)
    y = -0.69
    poly(t, star_pts(4, 0.44, 0.13), 0.05, (0, y, 3.36), PINK_D)
    zig = [(-0.3, 0.42), (0.05, 0.42), (-0.1, 0.07), (0.28, 0.07), (-0.12, -0.44), (0.0, -0.07), (-0.36, -0.07)]
    for sx in (-1, 1):
        poly(t, [(sx * -x, z) for x, z in zig], 0.05, (sx * 0.92, y, 3.36), PINK_D)

    # crown mount: base plate, two curved side claws, small front/back prongs
    box(t, (1.05, 0.75, 0.16), (0, 0, 4.0), GOLD, 0.05)
    for sx in (-1, 1):
        box(t, (0.24, 0.42, 0.3), (sx * 0.5, 0, 4.2), GOLD, 0.06)
        box(t, (0.2, 0.36, 0.34), (sx * 0.43, 0, 4.48), GOLD, 0.06, rot=(0, sx * 25, 0))
    for sy in (-1, 1):
        box(t, (0.36, 0.2, 0.38), (0, sy * 0.36, 4.22), GOLD, 0.06)

    # crystal: hexagonal, short taper below, tall point above (own mesh for Neon / glow)
    cone(gm, 0.16, 0.4, 0.3, (0, 0, 4.22), "crystal", 6)
    cyl(gm, 0.4, 0.45, (0, 0, 4.6), "crystal", "Z", 6)
    cone(gm, 0.4, 0.03, 0.62, (0, 0, 5.13), "crystal", 6)
    ASSETS["CrystalHammer"] = [t, gm]


BUILDS = [
    ("Eraser", build_eraser), ("Jetpack", build_jetpack), ("Sponge", build_sponge), ("GiantEraser", build_giant_eraser),
    ("Squeegee", build_squeegee), ("InkVacuum", build_vacuum), ("ZoneGate", build_gate),
    ("Whiteboard2", lambda: build_whiteboard("Whiteboard2", 128, 52, WB_TEAL, "ZONE 2", bolts=True)),
    ("Whiteboard3", lambda: build_whiteboard("Whiteboard3", 160, 64, WB_INDIGO, "ZONE 3")),
    ("Whiteboard", build_whiteboard), ("InkMachine", build_machine), ("ConveyorCarriage", build_carriage),
    ("ShopKiosk", build_shop), ("InkBlock", build_inkblock), ("InkBucket", build_bucket), ("SellPad", build_sellpad),
    ("ScaffoldLift", build_lift), ("GoldSticker", build_sticker), ("EraserDrone", build_drone),
    ("CleanerCart", build_cart), ("ChargePad", build_chargepad), ("CrewGarage", build_garage),
    ("LobbyShell", build_lobby_shell), ("LobbyRailing", build_lobby_railing), ("LobbyPlanter", build_lobby_planter),
    ("LobbyBanner", build_lobby_banner), ("LobbyRingLight", build_lobby_ringlight),
    ("LobbyPlaySet", build_play_set), ("LobbySignSet", build_sign_set),
    ("LobbyFixtureSet", build_fixture_set), ("LobbyDecorSet", build_decor_set),
    ("GhostLibrarian", build_ghost_librarian),
    ("LivingBook", build_living_book), ("CrystalHammer", build_crystal_hammer),
]
# set ETB_ONLY=GoldSticker,EraserDrone to rebuild just those (the others' FBX files are left alone)
ONLY = [n for n in os.environ.get("ETB_ONLY", "").split(",") if n]
for _name, _fn in BUILDS:
    if not ONLY or _name in ONLY:
        _fn()

# ---------------------------------------------------------------- bmesh -> objects
report = {}
objects = {}
for asset, names in ASSETS.items():
    col = bpy.data.collections.new(asset)
    scene.collection.children.link(col)
    for name in names:
        bm = TARGETS[name]
        bmesh.ops.triangulate(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        col.objects.link(ob)
        objects[name] = ob
        d = ob.dimensions
        report[name] = {"tris": len(me.polygons), "size_studs": [round(d.x, 2), round(d.y, 2), round(d.z, 2)]}

# ---------------------------------------------------------------- previews (Workbench)
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light = "STUDIO"
sh.color_type = "TEXTURE"
sh.show_shadows = True
sh.show_cavity = True
sh.show_object_outline = True
scene.display.render_aa = "8"
scene.view_settings.view_transform = "Standard"
scene.view_settings.exposure = 0.85
world = bpy.data.worlds.new("W")
world.color = (0.82, 0.85, 0.9)
scene.world = world
scene.render.resolution_x, scene.render.resolution_y = 1000, 760
cam_data = bpy.data.cameras.new("PreviewCam")
cam_data.type = "ORTHO"
cam_data.clip_end = 2000
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def render(asset, tag, direction, names=None):
    names = names or ASSETS[asset]
    for n, ob in objects.items():
        ob.hide_render = n not in names
    pts = [objects[n].matrix_world @ Vector(c) for n in names for c in objects[n].bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    center = (lo + hi) / 2
    d = Vector(direction).normalized()
    cam.location = center + d * 600
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam_data.ortho_scale = (hi - lo).length * 1.08
    tall = (hi.z - lo.z) > 1.5 * max(hi.x - lo.x, hi.y - lo.y)
    scene.render.resolution_x, scene.render.resolution_y = (640, 1100) if tall else (1000, 760)
    if not tall and (hi.z - lo.z) > 0.55 * (hi - lo).length:
        cam_data.ortho_scale *= 1.3
    scene.render.filepath = os.path.join(OUT, "previews", f"{asset}_{tag}.png")
    bpy.ops.render.render(write_still=True)


render_ok = True
try:
    for asset in ASSETS:
        render(asset, "front", (0.75, -1.0, 0.55))
        render(asset, "back", (-0.75, 1.0, 0.55))
except Exception as e:  # headless GPU may be unavailable
    render_ok = False
    report["_render_error"] = str(e)

# the play set is one FBX of several props: also render each prop on its own
if render_ok and "LobbyPlaySet" in ASSETS:
    try:
        for tag, group in (("board", ["Play_Board", "Play_Board_Glow"]), ("board_back", ["Play_Board", "Play_Board_Glow"]),
                           ("pad", ["Play_Pad2", "Play_Pad2_Glow"]), ("spawn", ["Play_Spawn", "Play_Spawn_Glow"]),
                           ("sign", ["Play_QueueSign"])):
            render("LobbyPlaySet", tag, (-0.6, 1.0, 0.45) if tag == "board_back" else (0.45, -1.0, 0.5), group)
    except Exception as e:
        report["_playset_render_error"] = str(e)
if render_ok and "LobbySignSet" in ASSETS:
    try:
        for tag, group in (("logo", ["Sign_Logo"]), ("mascot", ["Sign_Mascot"]), ("arrow", ["Sign_Arrow"]),
                           ("play", ["Sign_Play"]), ("shop", ["Sign_Shop"]), ("garage", ["Sign_Garage"]), ("leaderboard", ["Sign_Leaderboard"])):
            render("LobbySignSet", tag, (0.4, -1.0, 0.35), group)
    except Exception as e:
        report["_signset_render_error"] = str(e)
if render_ok and "LobbyFixtureSet" in ASSETS:
    try:
        for tag, group, d in (("shop", ["Fix_Shop", "Fix_Shop_Glow"], (0.45, -1.0, 0.4)), ("shop_back", ["Fix_Shop", "Fix_Shop_Glow"], (-0.6, 1.0, 0.45)),
                              ("garage", ["Fix_Garage", "Fix_Garage_Glow"], (0.45, -1.0, 0.4)), ("garage_back", ["Fix_Garage", "Fix_Garage_Glow"], (-0.6, 1.0, 0.45)),
                              ("leaderboard", ["Fix_Leaderboard", "Fix_Leaderboard_Glow"], (0.4, -1.0, 0.3))):
            render("LobbyFixtureSet", tag, d, group)
    except Exception as e:
        report["_fixtureset_render_error"] = str(e)
if render_ok and "GhostLibrarian" in ASSETS:
    try:
        ch = ["Ghost_Body", "Ghost_Wisp", "Ghost_Glow"]
        scene.view_settings.exposure = 0.0       # exposure is in stops: 0 shows the palette as-is
        sh.light, sh.show_shadows = "FLAT", False   # true palette colours; cavity keeps the block edges readable
        sh.cavity_type, sh.cavity_ridge_factor, sh.cavity_valley_factor = "WORLD", 0.0, 1.0
        for tag, d in (("straight", (0, -1.0, 0.12)), ("front", (0.75, -1.0, 0.55)), ("side", (1.0, -0.1, 0.1)), ("rear", (0, 1.0, 0.15))):
            render("GhostLibrarian", tag, d, ch)
        render("GhostLibrarian", "books", (0.3, -1.0, 0.25), ["Ghost_Book", "Ghost_BookGlow", "Ghost_BookOpen"])
        scene.view_settings.exposure = 0.85
        sh.light, sh.show_shadows = "STUDIO", True
    except Exception as e:
        report["_ghost_render_error"] = str(e)
for _a in ("LivingBook", "CrystalHammer"):
    if render_ok and _a in ASSETS:
        try:
            for tag, d in (("straight", (0, -1.0, 0.15)), ("side", (1.0, 0.0, 0.12)), ("top", (0.0, -0.15, 1.0))):
                render(_a, tag, d)
        except Exception as e:
            report["_" + _a + "_render_error"] = str(e)
# interior views of the lobby shell (the normal outside views only show its walls)
if render_ok and "LobbyShell" in ASSETS:
    try:
        for n, ob in objects.items():
            ob.hide_render = n not in ASSETS["LobbyShell"]
        sh.show_shadows = False
        cam_data.type = "PERSP"
        cam_data.lens = 16
        scene.render.resolution_x, scene.render.resolution_y = 1280, 760
        for tag, pos, look in (("inside_front", (0, -44, 9), (0, 30, 12)), ("inside_back", (0, 44, 12), (0, -40, 6)),
                               ("inside_side", (-50, -20, 10), (40, 30, 12))):
            cam.location = pos
            cam.rotation_euler = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(OUT, "previews", f"LobbyShell_{tag}.png")
            bpy.ops.render.render(write_still=True)
        objects["Lobby_Ceiling"].hide_render = True
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = 190
        d = Vector((0.0, -0.3, 1.0)).normalized()
        cam.location = Vector((0, 0, 10)) + d * 600
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, "previews", "LobbyShell_cutaway.png")
        bpy.ops.render.render(write_still=True)
    except Exception as e:
        report["_lobby_render_error"] = str(e)
    cam_data.type = "ORTHO"
    sh.show_shadows = True
for ob in objects.values():
    ob.hide_render = False

# ---------------------------------------------------------------- export FBX (each asset at the origin)
export_ok = {}
for asset, names in ASSETS.items():
    for ob in bpy.data.objects:
        ob.select_set(False)
    for n in names:
        objects[n].select_set(True)
    bpy.context.view_layer.objects.active = objects[names[0]]
    path = os.path.join(OUT, "fbx", asset + ".fbx")
    try:
        bpy.ops.export_scene.fbx(
            filepath=path, use_selection=True, object_types={"MESH"}, path_mode="COPY", embed_textures=True,
            apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="EDGE", use_triangles=True, bake_anim=False,
        )
        export_ok[asset] = os.path.getsize(path)
    except Exception as e:
        export_ok[asset] = "ERROR " + str(e)

# ---------------------------------------------------------------- lay assets out side by side and save
x = 0.0
for asset, names in ASSETS.items():
    pts = [Vector(c) for n in names for c in objects[n].bound_box]
    lo, hi = min(p.x for p in pts), max(p.x for p in pts)
    for n in names:
        objects[n].location.x = x - lo
    x += (hi - lo) + 15
img.pack()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "etb_models_partial.blend" if ONLY else "etb_models.blend"))

report["_fbx"] = export_ok
report["_render_ok"] = render_ok
with open(os.path.join(OUT, "report_partial.json" if ONLY else "report.json"), "w") as f:
    json.dump(report, f, indent=1)
print("ETB_REPORT " + json.dumps(report))
