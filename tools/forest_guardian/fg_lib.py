"""Shared helpers for the Forest Guardian build (Blender 5.2, numpy).

Conventions (same as the other ERASE THE BOARD models): 1 Blender unit = 1 Roblox stud, +Z up,
the character faces -Y, the character's LEFT is +X. FBX import maps Blender (x, y, z) to
Roblox (-x, z, y), so Blender -Y (front) becomes Roblox -Z (LookVector).
"""
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Matrix

OUT = os.environ.get("FG_OUT", r"D:\roblox\CLEANTHEBOARD\models\ForestGuardian")

# ------------------------------------------------------------------ palette (from the brief)
HEX = {
    "deep_bark": "#241A17", "main_bark": "#38251B", "warm_bark": "#5A3824",
    "deep_fol": "#203817", "main_fol": "#315A1F", "moss_hi": "#467B27",
    "gold": "#D99A24", "pale_gold": "#F1D46A",
}


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def lin(h):
    return np.array([_lin(c) for c in srgb(h)], np.float32)


C = {k: lin(v) for k, v in HEX.items()}          # linear colours for colour attributes


def to_srgb(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def to_lin(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.04045, x / 12.92, np.power((x + 0.055) / 1.055, 2.4))


# ------------------------------------------------------------------ noise (vectorised numpy)
def _h(ix, iy, iz, s):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ ((s * 2654435761) & 0xFFFFFFFF)
    h = (h ^ (h >> 13)) * 1274126177
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF).astype(np.float32) * (1.0 / 16777216.0)


def vnoise(p, s=0):
    """Smooth value noise in [-1, 1]. p: (N, 3)."""
    pf = np.floor(p)
    f = (p - pf).astype(np.float32)
    i = pf.astype(np.int64)
    u = f * f * (3.0 - 2.0 * f)
    out = np.zeros(len(p), np.float32)
    for dx in (0, 1):
        wx = u[:, 0] if dx else 1.0 - u[:, 0]
        for dy in (0, 1):
            wy = u[:, 1] if dy else 1.0 - u[:, 1]
            for dz in (0, 1):
                wz = u[:, 2] if dz else 1.0 - u[:, 2]
                out += wx * wy * wz * _h(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, s)
    return out * 2.0 - 1.0


def fbm(p, octaves=4, s=0, lac=2.03, gain=0.5):
    a, tot, norm = 1.0, np.zeros(len(p), np.float32), 0.0
    for o in range(octaves):
        tot += a * vnoise(p * (lac ** o), s + o * 17)
        norm += a
        a *= gain
    return tot / norm


def worley(p, s=0, chunk=250000):
    """Returns F1, F2 and a per-cell random id in [0, 1)."""
    n = len(p)
    F1 = np.empty(n, np.float32)
    F2 = np.empty(n, np.float32)
    ID = np.empty(n, np.float32)
    for a in range(0, n, chunk):
        q = p[a:a + chunk]
        i = np.floor(q).astype(np.int64)
        f1 = np.full(len(q), 1e9, np.float32)
        f2 = f1.copy()
        cid = np.zeros(len(q), np.float32)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    cx, cy, cz = i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz
                    fx = cx + 0.1 + 0.8 * _h(cx, cy, cz, s + 1)
                    fy = cy + 0.1 + 0.8 * _h(cx, cy, cz, s + 2)
                    fz = cz + 0.1 + 0.8 * _h(cx, cy, cz, s + 3)
                    d = (fx - q[:, 0]) ** 2 + (fy - q[:, 1]) ** 2 + (fz - q[:, 2]) ** 2
                    d = d.astype(np.float32)
                    m1 = d < f1
                    f2 = np.where(m1, f1, np.minimum(f2, d))
                    cid = np.where(m1, _h(cx, cy, cz, s + 4), cid)
                    f1 = np.where(m1, d, f1)
        F1[a:a + chunk] = np.sqrt(f1)
        F2[a:a + chunk] = np.sqrt(f2)
        ID[a:a + chunk] = cid
    return F1, F2, ID


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    if np.ndim(t) == 1 and np.ndim(a) == 2 or np.ndim(t) == 1 and np.ndim(b) == 2:
        t = t[:, None]
    return a + (b - a) * t


# ------------------------------------------------------------------ geometry primitives (bmesh)
def Tm(v):
    return Matrix.Translation(Vector(v))


def Rm(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def bm_append(dst, src):
    vm = [dst.verts.new(v.co) for v in src.verts]
    for f in src.faces:
        try:
            dst.faces.new([vm[v.index] for v in f.verts])
        except ValueError:
            pass
    src.free()


def rounded_box(center, size, bevel, rot=None, segs=3):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts[:])
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, offset_type="OFFSET", segments=segs,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
    M = Tm(center) @ (rot if rot is not None else Matrix.Identity(4))
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts[:])
    bm.verts.index_update()
    return bm


def ellipsoid(center, radii, rot=None, u=24, v=14):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
    bmesh.ops.scale(bm, vec=Vector(radii), verts=bm.verts[:])
    M = Tm(center) @ (rot if rot is not None else Matrix.Identity(4))
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts[:])
    bm.verts.index_update()
    return bm


def catmull(points, sub):
    P = [Vector(p) for p in points]
    out = []
    for i in range(len(P) - 1):
        p0 = P[i - 1] if i > 0 else P[i] * 2 - P[i + 1]
        p1, p2 = P[i], P[i + 1]
        p3 = P[i + 2] if i + 2 < len(P) else P[i + 1] * 2 - P[i]
        for k in range(sub):
            t = k / sub
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(P[-1].copy())
    return out


def interp_radii(radii, n_ctrl, sub):
    out = []
    for i in range(n_ctrl - 1):
        for k in range(sub):
            t = k / sub
            out.append(radii[i] + (radii[i + 1] - radii[i]) * t)
    out.append(radii[-1])
    return out


def tube(points, radii, segs=12, sub=6, tip=True):
    """Closed tube along a Catmull-Rom spline. Returns (bmesh, dense points, dense radii)."""
    pts = catmull(points, sub)
    rs = interp_radii(radii, len(points), sub)
    n = len(pts)
    tangents = []
    for i in range(n):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, n - 1)]
        tangents.append((b - a).normalized())
    ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.9 else Vector((1, 0, 0))
    N = tangents[0].cross(ref).normalized()
    bm = bmesh.new()
    rings = []
    for i in range(n):
        T = tangents[i]
        N = (N - T * N.dot(T)).normalized()
        B = T.cross(N)
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            ring.append(bm.verts.new(pts[i] + (N * math.cos(a) + B * math.sin(a)) * rs[i]))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(segs):
            k2 = (k + 1) % segs
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    c0 = bm.verts.new(pts[0] - tangents[0] * rs[0] * 0.35)
    for k in range(segs):
        bm.faces.new((rings[0][(k + 1) % segs], rings[0][k], c0))
    c1 = bm.verts.new(pts[-1] + tangents[-1] * rs[-1] * (1.2 if tip else 0.35))
    for k in range(segs):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % segs], c1))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.verts.index_update()
    return bm, np.array([tuple(p) for p in pts], np.float32), np.array(rs, np.float32)


def wrap_path(cx, cy, a, b, z0, z1, turns, phase=0.0, n=36):
    """Spiral that follows a rounded-box cross-section (superellipse, exponent 4)."""
    pts = []
    for k in range(n + 1):
        t = k / n
        th = phase + 2 * math.pi * turns * t
        c, s = math.cos(th), math.sin(th)
        r = (abs(c / a) ** 4 + abs(s / b) ** 4) ** -0.25
        pts.append((cx + r * c, cy + r * s, z0 + (z1 - z0) * t))
    return pts


def bm_to_object(bm, name, coll):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    return ob


def mesh_from_np(name, V, F, uv=None):
    """V (N,3) float, F (M,3) int triangles, uv (M*3, 2) per-loop."""
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(V))
    me.vertices.foreach_set("co", np.ascontiguousarray(V, np.float32).ravel())
    me.loops.add(F.size)
    me.loops.foreach_set("vertex_index", np.ascontiguousarray(F, np.int32).ravel())
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", np.arange(0, F.size, 3, dtype=np.int32))
    me.update(calc_edges=True)
    if uv is not None:
        lay = me.uv_layers.new(name="UVMap")
        lay.data.foreach_set("uv", np.ascontiguousarray(uv, np.float32).ravel())
    return me


def get_co(me):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_co(me, co):
    me.vertices.foreach_set("co", np.ascontiguousarray(co, np.float32).ravel())
    me.update()


def get_normals(me):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.vertex_normals.foreach_get("vector", a)
    return a.reshape(-1, 3)


def set_point_attr(me, name, values, kind="FLOAT"):
    if name in me.attributes:
        me.attributes.remove(me.attributes[name])
    if kind == "COLOR":
        at = me.color_attributes.new(name, "FLOAT_COLOR", "POINT")
        rgba = np.ones((len(values), 4), np.float32)
        rgba[:, :3] = values
        at.data.foreach_set("color", rgba.ravel())
    else:
        at = me.attributes.new(name, "FLOAT", "POINT")
        at.data.foreach_set("value", np.ascontiguousarray(values, np.float32))


def apply_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    name = old.name
    bpy.data.meshes.remove(old)
    me.name = name


def remesh(ob, voxel, smooth_factor=0.0, smooth_iters=0):
    m = ob.modifiers.new("Remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    m.use_smooth_shade = True
    if smooth_iters:
        s = ob.modifiers.new("Smooth", "SMOOTH")
        s.factor = smooth_factor
        s.iterations = smooth_iters
    apply_modifiers(ob)


def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def mesh_area(me):
    return sum(p.area for p in me.polygons)


def smooth_all(me):
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()


# ------------------------------------------------------------------ distance helpers
def dist_tubes(p, tubes):
    """Signed-ish distance from points to a list of (dense pts, dense radii) tubes."""
    d = np.full(len(p), 1e9, np.float32)
    for pts, rs in tubes:
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ab = b - a
            L2 = float(ab @ ab)
            if L2 < 1e-12:
                continue
            # cheap reject: bounding sphere of the segment
            mid = (a + b) * 0.5
            rad = math.sqrt(L2) * 0.5 + max(rs[i], rs[i + 1]) + 0.2
            near = np.einsum("ij,ij->i", p - mid, p - mid) < rad * rad
            if not near.any():
                continue
            q = p[near]
            t = np.clip(((q - a) @ ab) / L2, 0.0, 1.0)
            cl = a + t[:, None] * ab
            dd = np.linalg.norm(q - cl, axis=1) - (rs[i] + (rs[i + 1] - rs[i]) * t)
            d[near] = np.minimum(d[near], dd)
    return d


def dist_ellipsoids(p, blobs):
    """Approximate signed distance to a union of (center, radii) ellipsoids."""
    d = np.full(len(p), 1e9, np.float32)
    for c, r in blobs:
        c = np.array(c, np.float32)
        r = np.array(r, np.float32)
        q = np.linalg.norm((p - c) / r, axis=1)
        d = np.minimum(d, (q - 1.0) * float(r.min()))
    return d


def dist_segments_2d(u, v, strokes):
    """2D distance from (u, v) points to rune strokes (list of (pts2d, closed))."""
    d = np.full(len(u), 1e9, np.float32)
    for pts, closed in strokes:
        P = list(pts) + ([pts[0]] if closed else [])
        for a, b in zip(P[:-1], P[1:]):
            ax, ay = a
            bx, by = b
            dx, dy = bx - ax, by - ay
            L2 = dx * dx + dy * dy
            t = np.clip(((u - ax) * dx + (v - ay) * dy) / L2, 0.0, 1.0)
            d = np.minimum(d, np.hypot(u - (ax + t * dx), v - (ay + t * dy)))
    return d


# ------------------------------------------------------------------ rune strokes (hard-surface inlay)
def stroke_solid(pts2d, closed, width, to3d, top_in=0.004, edge_in=0.012, depth=0.05):
    """Mitred stroke with a crowned top. to3d(u, v, inward) -> Vector. Returns (V, F, colour t)."""
    P = [np.array(p, np.float64) for p in pts2d]
    n = len(P)
    offs = []
    for i in range(n):
        if closed:
            a, b = P[i - 1], P[(i + 1) % n]
            d1 = P[i] - a
            d2 = b - P[i]
        else:
            d1 = P[i] - P[i - 1] if i > 0 else P[1] - P[0]
            d2 = P[i + 1] - P[i] if i < n - 1 else P[-1] - P[-2]
        d1 = d1 / np.linalg.norm(d1)
        d2 = d2 / np.linalg.norm(d2)
        n1 = np.array([-d1[1], d1[0]])
        n2 = np.array([-d2[1], d2[0]])
        m = n1 + n2
        m = m / np.linalg.norm(m)
        k = 1.0 / max(0.35, float(m @ n1))
        offs.append(m * k * width * 0.5)
    # end caps: extend open strokes by half a width so corners read cleanly
    ext = [np.zeros(2)] * n
    if not closed:
        d0 = (P[1] - P[0]) / np.linalg.norm(P[1] - P[0])
        dn = (P[-1] - P[-2]) / np.linalg.norm(P[-1] - P[-2])
        ext = [np.zeros(2) for _ in range(n)]
        ext[0] = -d0 * width * 0.35
        ext[-1] = dn * width * 0.35
    V, cols = [], []
    rows = []
    for i in range(n):
        c = P[i] + ext[i]
        row = []
        for side, inward, col in ((1.0, edge_in, 0.0), (0.0, top_in, 1.0), (-1.0, edge_in, 0.0)):
            q = c + offs[i] * side
            row.append(len(V))
            V.append(tuple(to3d(q[0], q[1], inward)))
            cols.append(col)
        for side in (1.0, -1.0):        # bottom (buried) edge
            q = c + offs[i] * side * 1.1
            row.append(len(V))
            V.append(tuple(to3d(q[0], q[1], inward + depth)))
            cols.append(0.0)
        rows.append(row)          # [L, C, R, Lb, Rb]
    F = []
    segs = n if closed else n - 1
    for i in range(segs):
        a, b = rows[i], rows[(i + 1) % n]
        F += [(a[0], b[0], b[1]), (a[0], b[1], a[1]), (a[1], b[1], b[2]), (a[1], b[2], a[2])]
        F += [(a[3], b[3], b[0]), (a[3], b[0], a[0])]            # left wall
        F += [(a[2], b[2], b[4]), (a[2], b[4], a[4])]            # right wall
        F += [(a[4], b[4], b[3]), (a[4], b[3], a[3])]            # bottom
    if not closed:
        for r, flip in ((rows[0], True), (rows[-1], False)):
            cap = [(r[0], r[1], r[2]), (r[0], r[2], r[4]), (r[0], r[4], r[3])]
            F += [(c, b, a) if flip else (a, b, c) for a, b, c in cap]
    return np.array(V, np.float32), np.array(F, np.int32), np.array(cols, np.float32)


# ------------------------------------------------------------------ leaves
LEAF_TILES = 4                  # 4 x 4 leaf variants in the leaf atlas


def leaf_width(t):
    t = np.clip(np.asarray(t, np.float64), 0.0, 1.0)
    return np.power(np.clip(np.sin(math.pi * np.power(t, 0.8)), 0.0, 1.0), 0.75).astype(np.float32)


def leaf_template(nseg):
    """Leaf in local space: length +Y, width X, normal +Z. Returns verts(t, s), tris, (t, s) per vert."""
    ts = np.linspace(0.03, 1.0, nseg + 1)
    verts = []          # (t, side) side in -1, 0, 1
    for i, t in enumerate(ts):
        if i == nseg:
            verts.append((t, 0.0))
        else:
            verts += [(t, -1.0), (t, 0.0), (t, 1.0)]
    F = []
    for i in range(nseg - 1):
        a, b = 3 * i, 3 * (i + 1)
        F += [(a, b, b + 1), (a, b + 1, a + 1), (a + 1, b + 1, b + 2), (a + 1, b + 2, a + 2)]
    a, tip = 3 * (nseg - 1), 3 * (nseg - 1) + 3
    F += [(a, tip, a + 1), (a + 1, tip, a + 2)]
    return np.array(verts, np.float32), np.array(F, np.int32)


def build_leaves(origins, dirs, normals, lengths, rows, cols, nseg=6, fold=0.18, curl=0.22,
                 double_sided=False, width_ratio=0.52, rng=None):
    """Vectorised leaf instancing. Returns V, F, per-loop UV."""
    tv, tf = leaf_template(nseg)
    t, side = tv[:, 0], tv[:, 1]
    w = leaf_width(t) * side
    k = len(origins)
    L = lengths[:, None]
    W = L * width_ratio * 0.5
    x = w[None, :] * W                                          # across
    y = t[None, :] * L                                          # along
    z = (np.abs(w)[None, :] * W) * fold * 2.0 + (t[None, :] ** 2) * L * (-curl)   # V-fold + curl
    X = np.cross(normals, dirs)
    V = (origins[:, None, :] + X[:, None, :] * x[..., None] + dirs[:, None, :] * y[..., None]
         + normals[:, None, :] * z[..., None])
    nv = len(tv)
    F = (tf[None, :, :] + (np.arange(k) * nv)[:, None, None]).reshape(-1, 3)
    # UVs: tile (col, row) in a 4x4 atlas; leaf drawn along v from 0.04 to 0.96
    u_t = 0.5 + 0.45 * w * 0.98
    v_t = 0.04 + 0.92 * t
    U = (cols[:, None] + u_t[None, :]) / LEAF_TILES
    Vv = (rows[:, None] + v_t[None, :]) / LEAF_TILES
    uv_v = np.stack([U, Vv], -1).reshape(-1, 2)
    Vflat = V.reshape(-1, 3)
    uv = uv_v[F.ravel()]
    if double_sided:
        F2 = F[:, ::-1] + len(Vflat)
        uv2 = uv_v[(F[:, ::-1]).ravel()]
        Vflat = np.concatenate([Vflat, Vflat - np.repeat(normals, nv, 0) * 0.004])
        F = np.concatenate([F, F2])
        uv = np.concatenate([uv, uv2])
    return Vflat.astype(np.float32), F.astype(np.int32), uv.astype(np.float32)


def sample_surface(me, count, rng, weight_fn=None):
    """Area-weighted random points on a mesh. Returns points, face normals."""
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    tri = np.empty(nt * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", tri)
    tri = tri.reshape(-1, 3)
    co = get_co(me)
    a, b, c = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    cr = np.cross(b - a, c - a)
    area = np.linalg.norm(cr, axis=1) * 0.5
    nrm = cr / np.maximum(np.linalg.norm(cr, axis=1, keepdims=True), 1e-9)
    w = area.copy()
    if weight_fn is not None:
        w *= weight_fn((a + b + c) / 3.0, nrm)
    w = w / w.sum()
    idx = rng.choice(nt, size=count, p=w)
    r1 = np.sqrt(rng.random(count))[:, None]
    r2 = rng.random(count)[:, None]
    P = a[idx] * (1 - r1) + b[idx] * (r1 * (1 - r2)) + c[idx] * (r1 * r2)
    return P.astype(np.float32), nrm[idx].astype(np.float32)


# ------------------------------------------------------------------ images
def save_image(name, rgba, path, non_color=False):
    """rgba: (H, W, 4) float32 in display/data space, row 0 = bottom."""
    h, w = rgba.shape[:2]
    img = bpy.data.images.get(name)
    if img is not None:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(name, w, h, alpha=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.ascontiguousarray(rgba, np.float32).ravel())
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    img.filepath = path
    return img


def image_np(img):
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)
