"""The Haunted Librarian - stylized low-poly Roblox boss for ERASE THE BOARD (World 2).

Builds the boss from the character sheet as separate, rig-ready mesh parts.
Blender 4.0+ (tested on 5.2). Run it either way:
  * Blender GUI: Scripting tab > Open this file > Run Script (builds into the open file).
  * Headless:    blender -b --factory-startup --python tools/build_haunted_librarian.py
                 (also saves models/Haunted_Librarian_Boss.blend, the FBX and preview PNGs).

Conventions (same as tools/build_models.py): 1 Blender unit = 1 Roblox stud, the boss faces
-Y, +Z is up, the body is symmetrical across X = 0 and the ghost-tail tip rests on Z = 0.
The character's LEFT is +X. Every part is its own mesh object whose origin sits on its joint
(Motor6D pivot), parented to the Empty "The_Haunted_Librarian" in the collection
"Haunted_Librarian_Boss". All geometry is built with bmesh (bevelled boxes, lathes, sweeps,
prisms and shells); no raw primitives are left unbevelled.
"""
import bpy, bmesh, math, os, json
from mathutils import Vector, Matrix

COLL_NAME = "Haunted_Librarian_Boss"
ROOT_NAME = "The_Haunted_Librarian"
OUT_DIR = os.environ.get("HL_OUT_DIR", r"D:\roblox\CLEANTHEBOARD\models")
HEADLESS = bpy.app.background
SAVE_BLEND = HEADLESS          # never overwrite the file open in the GUI
EXPORT_FBX = HEADLESS
RENDER_PREVIEWS = HEADLESS
SMOOTH_ANGLE = 35.0
FILE_STEM = "Haunted_Librarian_Boss"

# ---------------------------------------------------------------- materials
def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_srgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def hex_lin(h, a=1.0):
    return tuple(_lin(c) for c in hex_srgb(h)) + (a,)


# name: (base hex, roughness, metallic, emission hex, emission strength)
MAT_SPECS = {
    "Mat_Skin_Lavender": ("#C8A8E9", 0.65, 0.0, None, 0.0),
    "Mat_Robe_Purple": ("#4B246D", 0.85, 0.0, None, 0.0),
    "Mat_Tunic_Dark": ("#2A1E38", 0.85, 0.0, None, 0.0),
    "Mat_Hair_Smoke": ("#6E5D85", 0.75, 0.0, None, 0.0),
    "Mat_Ghost_Tail": ("#A98ED4", 0.55, 0.0, None, 0.0),
    "Mat_Gold_Trim": ("#F2B732", 0.25, 0.85, None, 0.0),
    "Mat_Book_Wood": ("#4A2E1B", 0.70, 0.0, None, 0.0),
    "Mat_Book_Pages": ("#F5E8C7", 0.90, 0.0, None, 0.0),
    "Mat_Glow_WeakPoint": ("#FFEE33", 0.20, 0.0, "#FFEE33", 4.5),
    # extra colours the sheet calls out per part
    "Mat_Hair_Highlight": ("#8A76A6", 0.75, 0.0, None, 0.0),
    "Mat_Hand_Lavender": ("#D8B8FF", 0.65, 0.0, None, 0.0),
    "Mat_Brow_Dark": ("#483A5E", 0.80, 0.0, None, 0.0),
    "Mat_Teeth_White": ("#FFFFFF", 0.45, 0.0, None, 0.0),
    "Mat_Mouth_Dark": ("#241633", 0.90, 0.0, None, 0.0),
    "Mat_Glasses_Rim": ("#D99B26", 0.30, 0.85, None, 0.0),
    "Mat_Lens_Glow": ("#FFEE44", 0.20, 0.0, "#FFEE44", 3.0),
    "Mat_Belt_Leather": ("#5C3A21", 0.70, 0.0, None, 0.0),
}
GHOST_TOP, GHOST_TIP = "#9B7EC4", "#D8C8F0"   # tail fades from top colour to tip colour
GHOST_ATTR = "GhostFade"
MATS = {}


def make_material(name, spec):
    hexc, rough, metal, emit, strength = spec
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        mat.use_nodes = True          # deprecated (always on) in Blender 5
    except Exception:
        pass
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (320, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Base Color"].default_value = hex_lin(hexc)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = hex_lin(emit)
        bsdf.inputs["Emission Strength"].default_value = strength
    if name == "Mat_Ghost_Tail":   # vertex-colour fade + soft ghost glow (base colour kept for FBX)
        col = nt.nodes.new("ShaderNodeVertexColor")
        col.layer_name = GHOST_ATTR
        col.location = (-260, 0)
        nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(col.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 0.35
    mat.diffuse_color = hex_lin(hexc)   # viewport / Workbench colour
    mat.metallic, mat.roughness = metal, rough
    return mat


# ---------------------------------------------------------------- bmesh helpers
def Tm(x, y=0.0, z=0.0):
    return Matrix.Translation(Vector(x) if not isinstance(x, (int, float)) else Vector((x, y, z)))


def Rm(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def Sm(x, y, z):
    return Matrix.Diagonal((x, y, z, 1.0))


def paint(bm, idx):
    for f in bm.faces:
        f.material_index = idx
    return bm


def xform(bm, M):
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts[:])
    return bm


def append(dst, src):
    vm = {v: dst.verts.new(v.co) for v in src.verts}
    for f in src.faces:
        dst.faces.new([vm[v] for v in f.verts]).material_index = f.material_index
    src.free()


def bevel_all(bm, offset, segs=2):
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=offset, offset_type="OFFSET", segments=segs,
                    profile=0.5, affect="EDGES", clamp_overlap=True, material=-1)


def rounded_box(sx, sy, sz, bevel=0.0, segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
    if bevel > 0:
        bevel_all(bm, bevel, segs)
    return bm


def _plane(plane, a, b, d):
    if plane == "XZ":
        return (a, d, b)
    if plane == "XY":
        return (a, b, d)
    return (d, a, b)  # "YZ"


def prism(outline, d0, d1, plane="XZ", bevel=0.0, segs=1):
    """Extrude a simple 2D polygon (a, b) between depths d0..d1."""
    bm = bmesh.new()
    f = [bm.verts.new(_plane(plane, a, b, d0)) for a, b in outline]
    k = [bm.verts.new(_plane(plane, a, b, d1)) for a, b in outline]
    bm.faces.new(f)
    bm.faces.new(list(reversed(k)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((f[i], f[j], k[j], k[i]))
    if bevel > 0:
        bevel_all(bm, bevel, segs)
    return bm


def ring_prism(outer, inner, d0, d1, plane="XZ"):
    """A flat frame between two loops with the same point count."""
    bm = bmesh.new()
    lv = [[bm.verts.new(_plane(plane, a, b, d)) for a, b in loop] for loop, d in
          ((outer, d0), (inner, d0), (outer, d1), (inner, d1))]
    of, inf, ob, inb = lv
    n = len(outer)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((of[i], of[j], inf[j], inf[i]))
        bm.faces.new((ob[i], inb[i], inb[j], ob[j]))
        bm.faces.new((of[i], ob[i], ob[j], of[j]))
        bm.faces.new((inf[i], inf[j], inb[j], inb[i]))
    return bm


def lathe(profile, segs, vfun=None, ysc=1.0, closed=False, start=-math.pi / 2):
    """Revolve (r, z) points around Z. Returns (bm, bands): bands[i] = faces between ring i and i+1.
    The first vertex of every ring faces -Y; even `segs` keeps it mirror-symmetric across X."""
    bm = bmesh.new()
    rings = []
    for i, (r, z) in enumerate(profile):
        if r <= 1e-6 and not closed:
            rings.append([bm.verts.new((0.0, 0.0, z))])
            continue
        ring = []
        for k in range(segs):
            th = start + 2 * math.pi * k / segs
            rr, zz = vfun(th, i, r, z) if vfun else (r, z)
            ring.append(bm.verts.new((rr * math.cos(th), rr * math.sin(th) * ysc, zz)))
        rings.append(ring)
    n = len(rings)
    pairs = [(i, i + 1) for i in range(n - 1)] + ([(n - 1, 0)] if closed else [])
    bands = []
    for a, b in pairs:
        A, B = rings[a], rings[b]
        fs = []
        for k in range(segs):
            k2 = (k + 1) % segs
            if len(A) == 1:
                fs.append(bm.faces.new((A[0], B[k], B[k2])))
            elif len(B) == 1:
                fs.append(bm.faces.new((A[k], A[k2], B[0])))
            else:
                fs.append(bm.faces.new((A[k], A[k2], B[k2], B[k])))
        bands.append(fs)
    if not closed:
        if len(rings[0]) > 1:
            bm.faces.new(rings[0])
        if len(rings[-1]) > 1:
            bm.faces.new(rings[-1])
    return bm, bands


def torus(R, r, segu=16, segv=6):
    bm = bmesh.new()
    g = [[bm.verts.new(((R + r * math.cos(2 * math.pi * j / segv)) * math.cos(2 * math.pi * i / segu),
                        (R + r * math.cos(2 * math.pi * j / segv)) * math.sin(2 * math.pi * i / segu),
                        r * math.sin(2 * math.pi * j / segv))) for j in range(segv)] for i in range(segu)]
    for i in range(segu):
        for j in range(segv):
            i2, j2 = (i + 1) % segu, (j + 1) % segv
            bm.faces.new((g[i][j], g[i2][j], g[i2][j2], g[i][j2]))
    return bm


def spline(points, radii, sub=3):
    """Catmull-Rom resample of a control polyline (and its radii)."""
    P = [Vector(p) for p in points]
    n = len(P)
    out, rad = [], []
    for i in range(n - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, n - 1)]
        for s in range(sub):
            t = s / sub
            out.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t))
            rad.append(radii[i] + (radii[i + 1] - radii[i]) * t)
    out.append(P[-1])
    rad.append(radii[-1])
    return out, rad


def sweep(points, radii, segs=8, sub=3, hint=(1.0, 0.0, 0.0), flat=(1.0, 1.0), rmod=None):
    """Tapered tube along a smooth path (parallel-transport frames). radius 0 = pointed tip."""
    pts, rad = spline(points, radii, sub) if sub > 1 else ([Vector(p) for p in points], list(radii))
    n = len(pts)
    T = []
    for i in range(n):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)])
        T.append(t.normalized())
    h = Vector(hint)
    N = h - h.dot(T[0]) * T[0]
    if N.length < 1e-4:
        N = Vector((0.0, 0.0, 1.0)) - T[0].z * T[0]
    N.normalize()
    bm = bmesh.new()
    rings = []
    for i in range(n):
        if i:
            N = (N - N.dot(T[i]) * T[i]).normalized()
        B = T[i].cross(N)
        if rad[i] <= 1e-6:
            rings.append([bm.verts.new(pts[i])])
            continue
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            r = rad[i] * (rmod(i, a) if rmod else 1.0)
            ring.append(bm.verts.new(pts[i] + N * (math.cos(a) * r * flat[0]) + B * (math.sin(a) * r * flat[1])))
        rings.append(ring)
    for a in range(n - 1):
        A, Bq = rings[a], rings[a + 1]
        for k in range(segs):
            k2 = (k + 1) % segs
            if len(A) == 1:
                bm.faces.new((A[0], Bq[k], Bq[k2]))
            elif len(Bq) == 1:
                bm.faces.new((A[k], A[k2], Bq[0]))
            else:
                bm.faces.new((A[k], A[k2], Bq[k2], Bq[k]))
    if len(rings[0]) > 1:
        bm.faces.new(rings[0])
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    return bm


def shell(rows_o, rows_i, matfn, closed_u=False, rims=("top", "bot")):
    """Thick surface from an outer and an inner vertex grid (rows x columns), rims included.
    Returns (bm, outer vertex grid, inner vertex grid)."""
    bm = bmesh.new()
    O = [[bm.verts.new(p) for p in row] for row in rows_o]
    I = [[bm.verts.new(p) for p in row] for row in rows_i]
    nI, nJ = len(O), len(O[0])
    js = range(nJ) if closed_u else range(nJ - 1)

    def quad(vs, kind, i, j):
        bm.faces.new(vs).material_index = matfn(kind, i, j, nI, nJ)

    for i in range(nI - 1):
        for j in js:
            j2 = (j + 1) % nJ
            quad((O[i][j], O[i][j2], O[i + 1][j2], O[i + 1][j]), "out", i, j)
            quad((I[i][j], I[i + 1][j], I[i + 1][j2], I[i][j2]), "in", i, j)
    for j in js:
        j2 = (j + 1) % nJ
        if "top" in rims:
            quad((O[0][j], I[0][j], I[0][j2], O[0][j2]), "top", 0, j)
        if "bot" in rims:
            quad((O[-1][j], O[-1][j2], I[-1][j2], I[-1][j]), "bot", nI - 1, j)
    if not closed_u:
        for i in range(nI - 1):
            quad((O[i][0], O[i + 1][0], I[i + 1][0], I[i][0]), "edge", i, 0)
            quad((O[i][-1], I[i][-1], I[i + 1][-1], O[i + 1][-1]), "edge", i, nJ - 1)
    return bm, O, I


def zipper(bm, outer, inner, center, mat):
    """Triangulate the flat ring between two star-shaped loops (used to cut the mouth)."""
    cx, cz = center

    def ang(v):
        return math.atan2(v.co.z - cz, v.co.x - cx)

    O = sorted(outer, key=ang)
    I = sorted(inner, key=ang)
    a0 = ang(O[0])
    k0 = next((k for k, v in enumerate(I) if ang(v) >= a0), 0)
    I = I[k0:] + I[:k0]

    def unwrap(v):
        a = ang(v)
        while a < a0 - 1e-9:
            a += 2 * math.pi
        return a

    ao = [unwrap(v) for v in O] + [a0 + 2 * math.pi]
    ai = [unwrap(v) for v in I]
    ai.append(ai[0] + 2 * math.pi)
    O, I = O + [O[0]], I + [I[0]]
    nO, nI = len(O) - 1, len(I) - 1
    i = j = 0
    while i < nO or j < nI:
        if j < nI and (i >= nO or ai[j + 1] <= ao[i + 1]):
            f = bm.faces.new((O[i], I[j], I[j + 1]))
            j += 1
        else:
            f = bm.faces.new((O[i], I[j], O[i + 1]))
            i += 1
        f.material_index = mat


def hash01(k):
    return (math.sin(k * 12.9898 + 78.233) * 43758.5453) % 1.0


def almond(a, b, n=8):
    """Pointed eye shape (two parabolic arcs), a = half width, b = half height."""
    pts = []
    for k in range(n + 1):
        x = a * math.cos(math.pi * k / n)
        pts.append((x, b * (1 - (x / a) ** 2)))
    for k in range(1, n):
        x = -a * math.cos(math.pi * k / n)
        pts.append((x, -b * (1 - (x / a) ** 2)))
    return pts


class Part:
    """One output mesh object; geometry is authored in world space, origin = joint."""

    def __init__(self, name, origin):
        self.name, self.origin = name, Vector(origin)
        self.bm = bmesh.new()
        self.mats = []

    def m(self, matname):
        if matname not in self.mats:
            self.mats.append(matname)
        return self.mats.index(matname)

    def add(self, piece, mat=None, M=None):
        if mat is not None:
            paint(piece, self.m(mat))
        if M is not None:
            xform(piece, M)
        append(self.bm, piece)


# ---------------------------------------------------------------- shared anatomy
HEAD_C = Vector((0.0, 0.0, 3.20))
HEAD_HALF = Vector((0.675, 0.65, 0.675))     # 1.35 wide, 1.30 deep, 1.35 tall
HEAD_R = 0.22                                # bevel radius of the head
FACE_Y = HEAD_C.y - HEAD_HALF.y              # flat front of the face (-0.65)
MOUTH_W, MOUTH_TOP, MOUTH_CORNER, MOUTH_BOT = 0.20, 2.925, 2.955, 2.78


def mouth_top(u):
    return MOUTH_TOP + (MOUTH_CORNER - MOUTH_TOP) * u * u


def mouth_outline():
    us = [-1.0, -2 / 3, -1 / 3, 0.0, 1 / 3, 2 / 3, 1.0]
    top = [(MOUTH_W * u, mouth_top(u)) for u in us]
    bot = [(MOUTH_W * u, MOUTH_CORNER - (MOUTH_CORNER - MOUTH_BOT) * (1 - u * u) ** 0.8)
           for u in (2 / 3, 1 / 3, 0.0, -1 / 3, -2 / 3)]
    return top + bot


def head_sdf(p):
    q = p - HEAD_C
    b = HEAD_HALF - Vector((HEAD_R, HEAD_R, HEAD_R))
    d = Vector((abs(q.x) - b.x, abs(q.y) - b.y, abs(q.z) - b.z))
    outside = Vector((max(d.x, 0.0), max(d.y, 0.0), max(d.z, 0.0))).length
    return outside + min(max(d.x, d.y, d.z), 0.0) - HEAD_R


def head_surface(direction):
    """Point + normal where a ray from the head centre leaves the rounded head box."""
    d = direction.normalized()
    lo, hi = 0.0, 2.0
    for _ in range(40):
        mid = (lo + hi) / 2
        if head_sdf(HEAD_C + d * mid) < 0:
            lo = mid
        else:
            hi = mid
    p = HEAD_C + d * lo
    e = 1e-3
    n = Vector((head_sdf(p + Vector((e, 0, 0))) - head_sdf(p - Vector((e, 0, 0))),
                head_sdf(p + Vector((0, e, 0))) - head_sdf(p - Vector((0, e, 0))),
                head_sdf(p + Vector((0, 0, e))) - head_sdf(p - Vector((0, 0, e))))).normalized()
    return p, n


# ---------------------------------------------------------------- 1. Head
def build_head():
    p = Part("Head", (0.0, 0.0, 2.55))
    skin, dark = p.m("Mat_Skin_Lavender"), p.m("Mat_Mouth_Dark")

    hb = paint(rounded_box(*(2 * HEAD_HALF), HEAD_R, 3), skin)
    xform(hb, Tm(HEAD_C))
    hb.normal_update()
    front = max((f for f in hb.faces if f.normal.y < -0.999), key=lambda f: f.calc_area())
    corners = list(front.verts)
    bmesh.ops.delete(hb, geom=[front], context="FACES_ONLY")
    # cut the open grin into the flat face, then push a cavity into the head
    mo = mouth_outline()
    cx, cz = 0.0, 2.87
    lip = [hb.verts.new((x, FACE_Y, z)) for x, z in mo]
    zipper(hb, corners, lip, (cx, cz), skin)
    back = [hb.verts.new((cx + (x - cx) * 0.8, FACE_Y + 0.09, cz + (z - cz) * 0.72)) for x, z in mo]
    n = len(lip)
    for k in range(n):
        k2 = (k + 1) % n
        hb.faces.new((lip[k], lip[k2], back[k2], back[k])).material_index = dark
    hb.faces.new(back).material_index = dark
    p.add(hb)

    # upper teeth tucked just behind the lip line
    us = [-0.8, -0.4, 0.0, 0.4, 0.8]
    top = [(MOUTH_W * u * 0.96, mouth_top(u) + 0.01) for u in us]
    bot = [(MOUTH_W * u * 0.96, mouth_top(u) - 0.05) for u in reversed(us)]
    p.add(prism(top + bot, FACE_Y + 0.012, FACE_Y + 0.05, "XZ"), "Mat_Teeth_White")

    # thick brows, inner ends dipped for a mischievous look
    brow = [(0.085, 3.43), (0.25, 3.468), (0.42, 3.478), (0.43, 3.522), (0.25, 3.532), (0.08, 3.482)]
    for s in (1, -1):
        pts = [(s * x, z) for x, z in brow]
        if s < 0:
            pts.reverse()
        p.add(prism(pts, FACE_Y + 0.03, FACE_Y - 0.04, "XZ", bevel=0.014, segs=1), "Mat_Brow_Dark")

    # small button nose between the lenses
    p.add(rounded_box(0.085, 0.07, 0.09, 0.028, 2), "Mat_Skin_Lavender", Tm(0.0, FACE_Y - 0.012, 3.045))

    # pointed ears, tips tilted outward
    ear = [(-0.09, -0.12), (0.05, -0.13), (0.11, -0.02), (0.10, 0.10), (0.05, 0.20), (0.03, 0.28),
           (-0.04, 0.16), (-0.10, 0.02)]
    for s in (1, -1):
        e = prism(ear, -0.05, 0.05, "YZ", bevel=0.03, segs=1)
        p.add(e, "Mat_Skin_Lavender", Tm(s * 0.70, -0.06, 3.10) @ Rm(s * 18, "Y"))
    return p


# ---------------------------------------------------------------- 2. Glasses
def build_glasses():
    p = Part("Glasses", (0.0, -0.66, 3.18))
    ly, lz, lx = -0.705, 3.20, 0.25
    for s in (1, -1):
        p.add(torus(0.19, 0.028, 16, 5), "Mat_Glasses_Rim", Tm(s * lx, ly, lz) @ Rm(90, "X"))
        lens, _ = lathe([(0.0, -0.0125), (0.18, -0.0125), (0.18, 0.0125), (0.0, 0.0125)], 16)
        p.add(lens, "Mat_Lens_Glow", Tm(s * lx, ly, lz) @ Rm(90, "X"))
        arm = [(s * 0.435, ly, lz + 0.02), (s * 0.60, -0.665, lz + 0.04), (s * 0.70, -0.45, lz + 0.04),
               (s * 0.715, -0.15, lz + 0.02), (s * 0.70, 0.02, lz - 0.04)]
        p.add(sweep(arm, [0.018] * 5, segs=5, sub=2), "Mat_Glasses_Rim")
    bridge = [(-0.075, ly, lz + 0.02), (0.0, ly - 0.012, lz + 0.055), (0.075, ly, lz + 0.02)]
    p.add(sweep(bridge, [0.022] * 3, segs=5, sub=2), "Mat_Glasses_Rim")
    return p


# ---------------------------------------------------------------- 3. Hair + smoke bun
HAIR_N = 24
# lowest elevation of the hair per |column| (0 = centre front, 12 = back): parted bangs with
# pointed tips in front, above the ears at the sides, down to the nape at the back
HAIR_EL_MIN = [0.74, 0.55, 0.45, 0.36, 0.30, 0.22, 0.13, 0.02, -0.30, -0.64, -0.74, -0.88, -0.80]
HAIR_TS = [0.0, 0.15, 0.35, 0.6, 0.85, 1.0]
HAIR_EL_TOP = 1.30


def build_hair():
    p = Part("Hair_Bun", (0.0, 0.0, 3.20))
    hair, hi = p.m("Mat_Hair_Smoke"), p.m("Mat_Hair_Highlight")

    # hair cap: a thick shell that hugs the rounded head, with ridged locks
    O, I = [], []
    for t in HAIR_TS:
        ro, ri = [], []
        for j in range(HAIR_N):
            jj = min(j, HAIR_N - j)
            az = 2 * math.pi * j / HAIR_N
            el = HAIR_EL_MIN[jj] + (HAIR_EL_TOP - HAIR_EL_MIN[jj]) * t
            s, n = head_surface(Vector((math.cos(el) * math.sin(az), -math.cos(el) * math.cos(az), math.sin(el))))
            ridge = 1.0 if jj % 2 == 1 else 0.0
            off = 0.07 + 0.08 * t + 0.04 * (1 - math.cos(az)) / 2 + 0.025 * ridge * (1 - 0.6 * t)
            ro.append(s + n * off)
            ri.append(s - n * 0.03)
        O.append(ro)
        I.append(ri)

    def hair_mat(kind, i, j, nI, nJ):
        az = 2 * math.pi * (j + 0.5) / nJ
        if kind == "out" and i == 2 and math.cos(az) > -0.2:
            return hi                           # cartoon shine band across the front and sides
        return hair

    cap, Ov, Iv = shell(O, I, hair_mat, closed_u=True, rims=("top",))
    # close the crown with fans to an outer and an inner pole (keeps the shell watertight)
    po = cap.verts.new(HEAD_C + Vector((0, 0, HEAD_HALF.z + 0.17)))
    pi_ = cap.verts.new(HEAD_C + Vector((0, 0, HEAD_HALF.z - 0.03)))
    for j in range(HAIR_N):
        j2 = (j + 1) % HAIR_N
        cap.faces.new((Ov[-1][j], Ov[-1][j2], po)).material_index = hair
        cap.faces.new((Iv[-1][j2], Iv[-1][j], pi_)).material_index = hair
    p.add(cap)

    # two curled side locks framing the cheeks
    for s in (1, -1):
        lock = [(s * 0.60, -0.50, 3.52), (s * 0.69, -0.52, 3.28), (s * 0.715, -0.52, 3.05),
                (s * 0.74, -0.50, 2.88), (s * 0.81, -0.47, 2.78), (s * 0.87, -0.43, 2.80)]
        p.add(sweep(lock, [0.10, 0.095, 0.08, 0.06, 0.035, 0.0], segs=7, sub=3), "Mat_Hair_Smoke")

    # three-tier swirling smoke bun (onion-shaped tiers with a twisted three-lobe swirl)
    tiers = [(Vector((0.0, 0.06, 4.03)), 0.42, 0.20, 0.0), (Vector((0.0, 0.05, 4.28)), 0.29, 0.15, 1.3),
             (Vector((0.0, 0.04, 4.46)), 0.18, 0.11, 2.6)]
    angs = [-90, -55, -20, 15, 50, 90]
    for c, R, h, ph in tiers:
        prof = [(R * math.cos(math.radians(a)) * (1 - 0.15 * math.sin(math.radians(a))), h * math.sin(math.radians(a)))
                for a in angs]

        def vf(th, i, r, z, ph=ph):
            a = math.radians(angs[i])
            return r * (1 + 0.13 * math.sin(3 * th + 3.0 * math.sin(a) + ph)), z

        tb, bands = lathe(prof, 12, vfun=vf)
        paint(tb, hair)
        for f in bands[3]:
            f.material_index = hi
        p.add(tb, None, Tm(c))
    # curling wispy tip
    tip = [(0.0, 0.04, 4.48), (-0.02, 0.04, 4.60), (-0.09, 0.05, 4.70), (-0.19, 0.06, 4.73),
           (-0.27, 0.06, 4.67), (-0.28, 0.05, 4.59)]
    p.add(sweep(tip, [0.12, 0.10, 0.075, 0.05, 0.028, 0.0], segs=7, sub=3), "Mat_Hair_Highlight")
    # two little smoke curls drifting off the bun
    for path, rr in (([(0.32, 0.10, 4.12), (0.43, 0.12, 4.22), (0.45, 0.12, 4.34), (0.39, 0.11, 4.40)], 0.045),
                     ([(-0.24, 0.12, 4.33), (-0.33, 0.14, 4.41), (-0.33, 0.13, 4.51), (-0.27, 0.12, 4.55)], 0.035)):
        p.add(sweep(path, [rr, rr * 0.8, rr * 0.5, 0.0], segs=6, sub=2), "Mat_Hair_Smoke")
    return p


# ---------------------------------------------------------------- 4. Torso, robe, capelet
def gap_shell(profile, ysc, thick, trim_w, n_mid, matfn, teeth=False, raise_trim=0.02, raise_hem=0.0):
    """Open-front shell. profile rows (r, z, half-gap angle) top -> bottom; phi = 0 is the front (-Y).
    Two narrow columns at each front edge form the raised trim."""
    rows_o, rows_i = [], []
    nI = len(profile)
    for i, (r, z, g) in enumerate(profile):
        dphi = trim_w / r
        mids = [g + dphi + (2 * math.pi - 2 * g - 2 * dphi) * k / n_mid for k in range(1, n_mid)]
        phis = [g, g + dphi] + mids + [2 * math.pi - g - dphi, 2 * math.pi - g]
        nJ = len(phis)
        ro, ri = [], []
        for j, ph in enumerate(phis):
            dr = raise_trim if (j <= 1 or j >= nJ - 2) else 0.0
            zz = z
            if i == nI - 1:
                dr += raise_hem
                if teeth and 2 <= j <= nJ - 3 and (j - 2) % 2 == 1:
                    zz -= 0.12 + 0.10 * hash01(min(j, nJ - 1 - j))
                    dr += 0.03
            ro.append(Vector(((r + dr) * math.sin(ph), -(r + dr) * ysc * math.cos(ph), zz)))
            ri.append(Vector(((r - thick) * math.sin(ph), -(r - thick) * ysc * math.cos(ph), zz)))
        rows_o.append(ro)
        rows_i.append(ri)
    return shell(rows_o, rows_i, matfn)[0]


COAT = [(0.34, 2.60, 0.20), (0.52, 2.52, 0.22), (0.64, 2.40, 0.25), (0.63, 2.22, 0.27), (0.57, 2.05, 0.29),
        (0.53, 1.90, 0.30), (0.56, 1.72, 0.33), (0.63, 1.52, 0.38), (0.71, 1.32, 0.45), (0.79, 1.14, 0.53),
        (0.86, 0.98, 0.60)]
COAT_YSC = 0.78
CAPE = [(0.30, 2.74, 0.30), (0.56, 2.68, 0.40), (0.80, 2.56, 0.425), (0.94, 2.40, 0.46), (0.965, 2.33, 0.48),
        (0.98, 2.28, 0.49)]
CAPE_YSC = 0.62


def build_torso():
    p = Part("Torso_Robe", (0.0, 0.0, 2.05))
    robe, gold, tunic = p.m("Mat_Robe_Purple"), p.m("Mat_Gold_Trim"), p.m("Mat_Tunic_Dark")

    # inner tunic with a lightly ragged hem; its underside cones up so the tail can emerge
    tun_prof = [(0.0, 2.62), (0.30, 2.60), (0.42, 2.48), (0.50, 2.32), (0.48, 2.12), (0.45, 1.95), (0.47, 1.80),
                (0.52, 1.60), (0.60, 1.38), (0.67, 1.18), (0.72, 1.06), (0.50, 1.10), (0.0, 1.30)]

    tseg = 20

    def tun_vf(th, i, r, z):
        if i == 10:
            k = round((th + math.pi / 2) / (2 * math.pi / tseg))
            return r, z - (0.07 if k % 2 else 0.0)
        return r, z

    tb, _ = lathe(tun_prof, tseg, vfun=tun_vf, ysc=0.72)
    p.add(tb, "Mat_Tunic_Dark")

    # brown belt cinching the coat, round gold buckle
    belt, _ = lathe([(0.50, 1.84), (0.555, 1.84), (0.575, 1.86), (0.575, 1.94), (0.555, 1.96), (0.50, 1.96)],
                    20, ysc=COAT_YSC, closed=True)
    p.add(belt, "Mat_Belt_Leather")
    buckle, _ = lathe([(0.0, -0.015), (0.09, -0.015), (0.09, 0.005), (0.075, 0.02), (0.035, 0.02), (0.03, 0.03),
                       (0.0, 0.03)], 12)
    p.add(buckle, "Mat_Gold_Trim", Tm(0.0, -0.445, 1.90) @ Rm(90, "X"))

    # open-front flared coat with gold lapel trim and a tattered hem
    def coat_mat(kind, i, j, nI, nJ):
        if kind == "edge":
            return gold
        if kind in ("out", "bot") and (j == 0 or j == nJ - 2):
            return gold
        return robe

    p.add(gap_shell(COAT, COAT_YSC, 0.045, 0.075, 20, coat_mat, teeth=True))

    # wide shoulder capelet with gold edging
    def cape_mat(kind, i, j, nI, nJ):
        if kind in ("edge", "bot"):
            return gold
        if kind == "out" and (j == 0 or j == nJ - 2 or i == nI - 2):
            return gold
        return robe

    p.add(gap_shell(CAPE, CAPE_YSC, 0.05, 0.07, 18, cape_mat, raise_trim=0.015, raise_hem=0.015))
    return p


# ---------------------------------------------------------------- 5. Ghost tail
def build_tail():
    p = Part("Ghost_Tail", (0.0, 0.0, 1.45))
    pts = [(0, 0.00, 1.62), (0, -0.03, 1.30), (0, -0.05, 1.00), (0, 0.00, 0.74), (0, 0.11, 0.50),
           (0, 0.25, 0.30), (0, 0.39, 0.15), (0, 0.50, 0.06), (0, 0.60, 0.00)]
    rad = [0.40, 0.41, 0.37, 0.30, 0.22, 0.145, 0.085, 0.04, 0.0]
    tail = sweep(pts, rad, segs=12, sub=2, hint=(1, 0, 0), flat=(1.0, 0.85),
                 rmod=lambda i, a: 1 + 0.045 * math.sin(3 * a + 0.8 * i))
    zmin = min(v.co.z for v in tail.verts)
    xform(tail, Tm(0, 0, -zmin))          # tip rests exactly on Z = 0
    p.add(tail, "Mat_Ghost_Tail")
    return p


# ---------------------------------------------------------------- 6. Arms
SLEEVE = [(0.0, 0.08), (0.15, 0.07), (0.19, 0.0), (0.185, -0.20), (0.17, -0.40), (0.19, -0.56), (0.25, -0.70),
          (0.285, -0.755), (0.31, -0.80), (0.32, -0.85), (0.285, -0.875), (0.24, -0.81), (0.12, -0.67), (0.0, -0.67)]


def arm_pieces(p):
    """Left arm hanging straight down from a shoulder at the origin; palm faces -Y, thumb +X."""
    robe, gold, dark = p.m("Mat_Robe_Purple"), p.m("Mat_Gold_Trim"), p.m("Mat_Tunic_Dark")
    out = []
    sl, bands = lathe(SLEEVE, 12)
    for bi, fs in enumerate(bands):
        for f in fs:
            f.material_index = gold if 7 <= bi <= 10 else (dark if bi >= 11 else robe)
    out.append(sl)
    # chunky C-grip hand: palm forward, fingers curled toward the palm, thumb on the outer side
    hand = p.m("Mat_Hand_Lavender")
    out.append(paint(xform(rounded_box(0.25, 0.13, 0.27, 0.05, 2), Tm(0, 0, -0.92)), hand))
    for x, ln in ((-0.09, 0.15), (-0.03, 0.18), (0.03, 0.18), (0.09, 0.15)):
        f = rounded_box(0.054, 0.062, ln, 0.022, 1)
        out.append(paint(xform(f, Tm(x, 0, -1.04) @ Rm(-35, "X") @ Tm(0, 0, -ln / 2 + 0.015)), hand))
    th = rounded_box(0.062, 0.066, 0.15, 0.025, 1)
    out.append(paint(xform(th, Tm(0.115, -0.01, -0.86) @ Rm(-22, "X") @ Rm(-42, "Y") @ Tm(0, 0, -0.06)), hand))
    ghost = p.m("Mat_Ghost_Tail")
    for path, rr in (([(0.10, 0.12, -0.84), (0.15, 0.17, -0.95), (0.11, 0.22, -1.06), (0.03, 0.22, -1.12)], 0.05),
                     ([(-0.12, 0.10, -0.83), (-0.17, 0.14, -0.92), (-0.16, 0.20, -1.00), (-0.10, 0.24, -1.04)], 0.04)):
        out.append(paint(sweep(path, [rr, rr * 0.75, rr * 0.45, 0.0], segs=6, sub=2), ghost))
    return out


def build_arm(name, side):
    p = Part(name, (side * 0.68, 0.0, 2.38))
    M = Tm(0.68, 0.0, 2.38) @ Rm(-50, "Y")      # A-pose: 50 degrees out from the body
    if side < 0:
        M = Sm(-1, 1, 1) @ M
    for piece in arm_pieces(p):
        p.add(piece, None, M)
    return p


# ---------------------------------------------------------------- 7. Key necklace
def build_necklace():
    p = Part("Key_Necklace", (0.0, -0.42, 2.45))
    for s in (1, -1):
        chain = [(s * 0.25, -0.22, 2.50), (s * 0.17, -0.335, 2.38), (s * 0.085, -0.385, 2.26), (s * 0.022, -0.395, 2.185)]
        pts, _ = spline(chain, [0, 0, 0, 0], 3)
        rad = [0.016 if i % 2 == 0 else 0.010 for i in range(len(pts))]   # beaded links
        p.add(sweep(pts, rad, segs=5, sub=1), "Mat_Gold_Trim")
    ky = -0.39
    p.add(torus(0.05, 0.015, 12, 5), "Mat_Gold_Trim", Tm(0.0, ky, 2.13) @ Rm(90, "X"))
    p.add(rounded_box(0.026, 0.026, 0.15, 0.008, 1), "Mat_Gold_Trim", Tm(0.0, ky, 2.005))
    p.add(rounded_box(0.05, 0.026, 0.026, 0.007, 1), "Mat_Gold_Trim", Tm(0.03, ky, 1.955))
    p.add(rounded_box(0.035, 0.026, 0.022, 0.006, 1), "Mat_Gold_Trim", Tm(0.025, ky, 1.995))
    p.add(rounded_box(0.045, 0.034, 0.02, 0.006, 1), "Mat_Gold_Trim", Tm(0.0, ky, 2.07))
    return p


# ---------------------------------------------------------------- 8. Chest brooch (weak point)
def teardrop(bm, R):
    for v in bm.verts:
        if v.co.z < 0:
            f = min(-v.co.z / R, 1.0)
            v.co.x *= 1 - 0.45 * f
            v.co.z *= 1.6
    return bm


def build_brooch():
    o = Vector((-0.32, -0.45, 2.28))
    p = Part("WeakPoint_ChestBrooch", o)
    M = Tm(o) @ Rm(-24.6, "Z")   # face along the coat's surface normal there
    face = Rm(90, "X")           # lathe/torus axis +Z -> faces -Y
    p.add(teardrop(xform(torus(0.088, 0.02, 16, 5), face), 0.09), "Mat_Gold_Trim", M)
    plate, _ = lathe([(0.0, -0.012), (0.095, -0.012), (0.095, 0.012), (0.0, 0.012)], 16)
    p.add(teardrop(xform(plate, Tm(0, 0.028, 0) @ face), 0.09), "Mat_Gold_Trim", M)
    gem, _ = lathe([(0.0, -0.01), (0.072, 0.0), (0.075, 0.012), (0.045, 0.04), (0.0, 0.048)], 8)
    p.add(teardrop(xform(gem, face), 0.075), "Mat_Glow_WeakPoint", M)
    return p


# ---------------------------------------------------------------- 9/10. Spell book + eye (weak point)
BOOK_O = Vector((0.95, -0.75, 1.85))
BOOK_M = Tm(BOOK_O) @ Rm(-15, "Z") @ Rm(-10, "X")   # spine toward the players, top leaning back
BOOK_HALF_OPEN = math.radians(55)                     # covers 110 degrees apart
BW, BH, BT = 0.60, 0.84, 0.06                         # cover width, height, thickness


def cover_frame(side):
    """Local (u along the cover, w out of its outer face, v up) -> book space."""
    d = Vector((side * math.sin(BOOK_HALF_OPEN), math.cos(BOOK_HALF_OPEN), 0.0))
    n = Vector((side * math.cos(BOOK_HALF_OPEN), -math.sin(BOOK_HALF_OPEN), 0.0))
    return Matrix(((d.x, n.x, 0, 0), (d.y, n.y, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))


EYE_LOCAL = Vector((0.04 + BW / 2, BT, 0.0))       # centre of the right cover's outer face


def eye_origin():
    return BOOK_M @ cover_frame(1) @ EYE_LOCAL


def build_book():
    p = Part("SpellBook", BOOK_O)
    for side in (1, -1):
        F = BOOK_M @ cover_frame(side)
        p.add(rounded_box(BW, BT, BH, 0.02, 2), "Mat_Book_Wood", F @ Tm(0.04 + BW / 2, BT / 2, 0))
        pages = [(0.05, 0.0), (0.62, 0.0), (0.62, -0.075), (0.50, -0.10), (0.32, -0.125), (0.16, -0.12),
                 (0.08, -0.08), (0.05, -0.03)]
        p.add(prism(pages, -BH / 2 + 0.035, BH / 2 - 0.035, "XY"), "Mat_Book_Pages", F)
        # chunky gold corner brackets wrapping the outer corners
        for sv in (1, -1):
            L = [(0.0, 0.0), (-0.19, 0.0), (-0.19, -0.055), (-0.055, -0.055), (-0.055, -0.19), (0.0, -0.19)]
            pts = [(0.652 + a, sv * (BH / 2 + 0.012 + b)) for a, b in L]
            if sv < 0:
                pts.reverse()
            p.add(prism(pts, -0.02, BT + 0.025, "XZ", bevel=0.01, segs=1), "Mat_Gold_Trim", F)
    spine, _ = lathe([(0.0, -BH / 2 - 0.01), (0.075, -BH / 2 - 0.01), (0.075, BH / 2 + 0.01), (0.0, BH / 2 + 0.01)], 10)
    p.add(spine, "Mat_Book_Wood", BOOK_M)
    for v in (-0.26, 0.26):
        band, _ = lathe([(0.0, -0.03), (0.086, -0.03), (0.086, 0.03), (0.0, 0.03)], 10)
        p.add(band, "Mat_Gold_Trim", BOOK_M @ Tm(0, 0, v))
    # one page lifting out of the gutter
    arc = [(0.0, 0.10), (0.02, 0.24), (0.08, 0.36), (0.18, 0.44)]
    a_out, a_in = [], []
    for i, (x, y) in enumerate(arc):
        a, b = Vector(arc[max(i - 1, 0)]), Vector(arc[min(i + 1, len(arc) - 1)])
        t = (b - a).normalized()
        nrm = Vector((-t.y, t.x))
        a_out.append((x + nrm.x * 0.006, y + nrm.y * 0.006))
        a_in.append((x - nrm.x * 0.006, y - nrm.y * 0.006))
    p.add(prism(a_out + list(reversed(a_in)), -BH / 2 + 0.07, BH / 2 - 0.07, "XY"), "Mat_Book_Pages", BOOK_M)
    return p


def build_book_eye():
    o = eye_origin()
    p = Part("WeakPoint_BookEye", o)
    M = BOOK_M @ cover_frame(1) @ Tm(EYE_LOCAL)        # eye local: x along cover, y out, z up
    p.add(ring_prism(almond(0.20, 0.13), almond(0.155, 0.085), -0.01, 0.035, "XZ"), "Mat_Gold_Trim", M)
    p.add(prism(almond(0.16, 0.09), -0.01, 0.018, "XZ"), "Mat_Glow_WeakPoint", M)
    slit = [(0.03 * (1 - math.cos(math.pi * k / 8) ** 2), 0.075 * math.cos(math.pi * k / 8)) for k in range(9)]
    slit += [(-x, z) for x, z in reversed(slit[1:-1])]
    p.add(prism(slit, 0.0, 0.03, "XZ"), "Mat_Mouth_Dark", M)
    # small gold rays fanning out of the lid, perpendicular to its outline
    for x in (-0.12, -0.06, 0.0, 0.06, 0.12):
        zt = 0.13 * (1 - (x / 0.20) ** 2)
        phi = math.degrees(math.atan(2 * 0.13 * x / 0.04))
        ln = 0.06 if x == 0.0 else (0.045 if abs(x) < 0.1 else 0.035)
        for sz in (1, -1):
            ray = [(-0.014, 0.0), (0.014, 0.0), (0.0, ln * sz)]
            if sz < 0:
                ray.reverse()
            p.add(prism(ray, -0.005, 0.03, "XZ"), "Mat_Gold_Trim", M @ Tm(x, 0.0, sz * (zt - 0.008)) @ Rm(phi * sz, "Y"))
    return p


# ---------------------------------------------------------------- scene assembly
def clear_previous():
    coll = bpy.data.collections.get(COLL_NAME)
    if coll:
        for ob in list(coll.all_objects):
            data = ob.data if ob.type == "MESH" else None
            bpy.data.objects.remove(ob, do_unlink=True)
            if data is not None and data.users == 0:
                bpy.data.meshes.remove(data)
        for child in list(coll.children_recursive):
            bpy.data.collections.remove(child)
        bpy.data.collections.remove(coll)
    cube = bpy.data.objects.get("Cube")    # factory-startup default cube only
    if cube and cube.type == "MESH" and len(cube.data.vertices) == 8 and not cube.children:
        me = cube.data
        bpy.data.objects.remove(cube, do_unlink=True)
        if me.users == 0:
            bpy.data.meshes.remove(me)
    for name in ("HL_Camera", "HL_Key_Light", "HL_Rim_Light", "HL_PreviewCam"):
        ob = bpy.data.objects.get(name)
        if ob:
            bpy.data.objects.remove(ob, do_unlink=True)


def smooth_by_angle(me, deg):
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    if hasattr(me, "set_sharp_from_angle"):          # Blender 4.1+
        me.set_sharp_from_angle(angle=math.radians(deg))
    else:                                            # Blender 4.0
        me.use_auto_smooth = True
        me.auto_smooth_angle = math.radians(deg)


def finalize(part, coll, root):
    bm = part.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if "Mat_Ghost_Tail" in part.mats:
        gi = part.mats.index("Mat_Ghost_Tail")
        lay = bm.loops.layers.color.new(GHOST_ATTR)
        top, tip = hex_srgb(GHOST_TOP), hex_srgb(GHOST_TIP)
        for f in bm.faces:
            for lp in f.loops:
                if f.material_index == gi:
                    t = max(0.0, min(1.0, lp.vert.co.z / 1.1))   # 0 at the tip -> 1 near the robe
                    lp[lay] = tuple(tip[c] + (top[c] - tip[c]) * t for c in range(3)) + (1.0,)
                else:
                    lp[lay] = (1.0, 1.0, 1.0, 1.0)
    for v in bm.verts:
        v.co -= part.origin
    me = bpy.data.meshes.new(part.name)
    bm.to_mesh(me)
    stats = {"tris": sum(len(f.verts) - 2 for f in bm.faces),
             "non_manifold_edges": sum(1 for e in bm.edges if len(e.link_faces) != 2)}
    # signed volume of every connected island: negative = inside-out
    seen, neg = set(), 0
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        stack, vol = [f0], 0.0
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            vs = [v.co for v in f.verts]
            for k in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[k].cross(vs[k + 1])) / 6.0
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        neg += vol < 0
    stats["inverted_islands"] = neg
    bm.free()
    for name in part.mats:
        me.materials.append(MATS[name])
    smooth_by_angle(me, SMOOTH_ANGLE)
    me.update()
    ob = bpy.data.objects.new(part.name, me)
    ob.location = part.origin
    coll.objects.link(ob)
    ob.parent = root
    return ob, stats


def build():
    clear_previous()
    for name, spec in MAT_SPECS.items():
        MATS[name] = make_material(name, spec)
    scene = bpy.context.scene
    coll = bpy.data.collections.new(COLL_NAME)
    scene.collection.children.link(coll)
    root = bpy.data.objects.new(ROOT_NAME, None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.5
    coll.objects.link(root)

    builders = [build_head, build_glasses, build_hair, build_torso, build_tail,
                lambda: build_arm("LeftArm", 1), lambda: build_arm("RightArm", -1),
                build_necklace, build_brooch, build_book, build_book_eye]
    objs, report = [], {}
    for b in builders:
        part = b()
        part.bm.faces.index_update()     # used by the inside-out island check
        ob, st = finalize(part, coll, root)
        objs.append(ob)
        st["origin"] = [round(c, 3) for c in ob.location]
        report[ob.name] = st
    bpy.context.view_layer.update()
    pts = [ob.matrix_world @ Vector(c) for ob in objs for c in ob.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    report["_total_tris"] = sum(v["tris"] for k, v in report.items() if not k.startswith("_"))
    report["_bounds_min"] = [round(c, 3) for c in lo]
    report["_bounds_max"] = [round(c, 3) for c in hi]
    return objs, root, lo, hi, report


def add_camera(lo, hi):
    scene = bpy.context.scene
    cd = bpy.data.cameras.new("HL_Camera")
    cd.lens = 50
    cam = bpy.data.objects.new("HL_Camera", cd)
    scene.collection.objects.link(cam)
    center = (lo + hi) / 2
    d = Vector((0.55, -1.0, 0.25)).normalized()
    dist = (hi - lo).length * 1.55
    cam.location = center + d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    for name, loc, energy in (("HL_Key_Light", (3.0, -4.0, 6.0), 4.0), ("HL_Rim_Light", (-3.0, 4.0, 5.0), 2.0)):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        lo_ = bpy.data.objects.new(name, ld)
        lo_.location = loc
        lo_.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lo_)
    return cam


def frame_viewports():
    """GUI only: frame the boss in every 3D view."""
    if HEADLESS:
        return
    root = bpy.data.objects.get(ROOT_NAME)
    for ob in bpy.context.view_layer.objects:
        ob.select_set(ob.name in bpy.data.collections[COLL_NAME].all_objects)
    bpy.context.view_layer.objects.active = root
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == "VIEW_3D":
                region = next((r for r in area.regions if r.type == "WINDOW"), None)
                if region:
                    with bpy.context.temp_override(window=win, area=area, region=region):
                        bpy.ops.view3d.view_selected()


def render_previews(objs, lo, hi):
    scene = bpy.context.scene
    prev_cam = scene.camera
    os.makedirs(os.path.join(OUT_DIR, "previews"), exist_ok=True)
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light, sh.color_type = "STUDIO", "MATERIAL"
    sh.show_shadows, sh.show_cavity, sh.show_object_outline = False, True, True
    scene.display.render_aa = "8"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.0
    if scene.world is None:
        scene.world = bpy.data.worlds.new("HL_World")
    scene.world.color = (0.82, 0.85, 0.9)
    cd = bpy.data.cameras.new("HL_PreviewCam")
    cd.type = "ORTHO"
    cam = bpy.data.objects.new("HL_PreviewCam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    center = (lo + hi) / 2
    size = hi - lo
    files = []
    for tag, d, res in (("front", (0, -1, 0.08), (900, 1000)), ("side", (1, 0, 0.06), (900, 1000)),
                        ("back", (0, 1, 0.08), (900, 1000)), ("threequarter", (0.8, -1, 0.4), (1000, 1000)),
                        ("face", (0.15, -1, 0.1), (900, 900))):
        dv = Vector(d).normalized()
        scene.render.resolution_x, scene.render.resolution_y = res
        if tag == "face":
            c = Vector((0.0, -0.3, 3.45))
            cd.ortho_scale = 2.4
        else:
            c = center
            cd.ortho_scale = max(size.x, size.y, size.z) * 1.12
        cam.location = c + dv * 30
        cam.rotation_euler = (-dv).to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(OUT_DIR, "previews", f"{FILE_STEM}_{tag}.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        files.append(path)
    scene.camera = prev_cam
    bpy.data.objects.remove(cam, do_unlink=True)
    return files


def export_fbx(objs):
    os.makedirs(os.path.join(OUT_DIR, "fbx"), exist_ok=True)
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, "fbx", FILE_STEM + ".fbx")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"},
                             apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="EDGE",
                             use_triangles=True, bake_anim=False, colors_type="SRGB")
    return path


def main():
    objs, root, lo, hi, report = build()
    cam = add_camera(lo, hi)
    frame_viewports()
    if RENDER_PREVIEWS:
        try:
            report["_previews"] = render_previews(objs, lo, hi)
        except Exception as e:  # headless GPU may be unavailable
            report["_render_error"] = str(e)
    if EXPORT_FBX:
        try:
            report["_fbx"] = export_fbx(objs)
        except Exception as e:
            report["_fbx_error"] = str(e)
    if SAVE_BLEND:
        path = os.path.join(OUT_DIR, FILE_STEM + ".blend")
        bpy.ops.wm.save_as_mainfile(filepath=path)
        report["_blend"] = path
    print("HL_REPORT " + json.dumps(report))
    return report


main()
