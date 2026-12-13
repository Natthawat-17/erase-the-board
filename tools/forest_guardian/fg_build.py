"""Forest Guardian build pipeline (Blender 5.2, headless).

    blender -b --factory-startup --python tools/forest_guardian/fg_build.py -- <stage>

Stages (each loads the previous stage's .blend from models/ForestGuardian/work):
    high     sculpted high-detail model (voxel-remeshed unions + numpy displacement), leaf atlas
    preview  quick Cycles turnaround of the high model (work/preview_*.png)
    low      Roblox game meshes (<= 19.6k tris per MeshPart), origins on the R6 joints, UVs
    bake     4K Base Color / Normal / Roughness / AO for the Body and Crown texture sets
    rig      R6-named armature, rigid skinning, baked Idle (48f) and Walk (24f) actions
    export   FBX files, Roblox 1K maps, UV layout images, native .blend
    render   orthographic turnaround, close-ups and beauty render
Set FG_FAST=1 for a coarse, quick look-dev pass.
"""
import sys, os, json, math, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import fg_lib, fg_parts
importlib.reload(fg_lib)
importlib.reload(fg_parts)
from fg_lib import *
from fg_parts import *
import bpy, bmesh
import numpy as np
from mathutils import Vector, Matrix, Quaternion

FAST = os.environ.get("FG_FAST") == "1"
WORK = os.path.join(OUT, "work")
TEX4K = os.path.join(OUT, "textures", "4K")
os.makedirs(WORK, exist_ok=True)
T0 = time.time()
REPORT = {}


def log(*a):
    print(f"[FG {time.time() - T0:7.1f}s]", *a, flush=True)


def stage_blend(stage):
    return os.path.join(WORK, f"fg_{stage}.blend")


def open_stage(stage):
    bpy.ops.wm.open_mainfile(filepath=stage_blend(stage))


def save_stage(stage):
    bpy.ops.wm.save_as_mainfile(filepath=stage_blend(stage), compress=False)
    log("saved", stage_blend(stage))


def get_coll(name, hide=False):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    c.hide_render = hide
    c.hide_viewport = hide
    return c


def reset_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    sc.render.fps = 24


def setup_gpu(scene):
    scene.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA"):
            try:
                prefs.compute_device_type = kind
                prefs.get_devices()
                if any(d.type == kind for d in prefs.devices):
                    for d in prefs.devices:
                        d.use = d.type == kind
                    scene.cycles.device = "GPU"
                    return kind
            except Exception:
                continue
    except Exception:
        pass
    scene.cycles.device = "CPU"
    return "CPU"


# ------------------------------------------------------------------ materials
def _node(nt, kind, loc=(0, 0), **props):
    n = nt.nodes.new(kind)
    n.location = loc
    for k, v in props.items():
        setattr(n, k, v)
    return n


def _math(nt, op, a, b=None, c=None, loc=(0, 0)):
    m = _node(nt, "ShaderNodeMath", loc, operation=op)
    for i, x in enumerate((a, b, c)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            m.inputs[i].default_value = x
        else:
            nt.links.new(x, m.inputs[i])
    return m.outputs[0]


def new_material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        bpy.data.materials.remove(mat)
    mat = bpy.data.materials.new(name)
    try:
        mat.use_nodes = True
    except Exception:
        pass
    mat.node_tree.nodes.clear()
    return mat


def make_vertex_material():
    """High-poly material: colour/roughness from point attributes + fine wood-fibre bump."""
    mat = new_material("M_FG_Sculpt")
    nt = mat.node_tree
    L = nt.links
    out = _node(nt, "ShaderNodeOutputMaterial", (900, 0))
    bsdf = _node(nt, "ShaderNodeBsdfPrincipled", (600, 0))
    L.new(bsdf.outputs[0], out.inputs["Surface"])

    def attr(name, y):
        a = _node(nt, "ShaderNodeAttribute", (-900, y))
        a.attribute_name = name
        a.attribute_type = "GEOMETRY"
        return a

    a_col, a_r, a_b, a_v = attr("Col", 300), attr("Rough", 100), attr("BarkMask", -100), attr("VarMask", -300)
    tc = _node(nt, "ShaderNodeTexCoord", (-1100, -500))
    mp = _node(nt, "ShaderNodeMapping", (-900, -500))
    mp.inputs["Scale"].default_value = (55.0, 55.0, 5.0)
    L.new(tc.outputs["Object"], mp.inputs["Vector"])
    fib = _node(nt, "ShaderNodeTexNoise", (-700, -500))
    fib.inputs["Scale"].default_value = 1.0
    fib.inputs["Detail"].default_value = 8.0
    fib.inputs["Roughness"].default_value = 0.62
    L.new(mp.outputs[0], fib.inputs["Vector"])
    fine = _node(nt, "ShaderNodeTexNoise", (-700, -750))
    fine.inputs["Scale"].default_value = 150.0
    fine.inputs["Detail"].default_value = 4.0
    L.new(tc.outputs["Object"], fine.inputs["Vector"])
    h = _math(nt, "ADD", _math(nt, "MULTIPLY", fib.outputs["Fac"], 0.7), _math(nt, "MULTIPLY", fine.outputs["Fac"], 0.3))
    h = _math(nt, "MULTIPLY", h, a_b.outputs["Fac"])
    bump = _node(nt, "ShaderNodeBump", (300, -300))
    bump.inputs["Strength"].default_value = 0.9
    bump.inputs["Distance"].default_value = 0.012
    L.new(h, bump.inputs["Height"])
    L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    v = _math(nt, "MULTIPLY_ADD", fib.outputs["Fac"], 0.28, -0.14)
    v = _math(nt, "ADD", _math(nt, "MULTIPLY", v, a_v.outputs["Fac"]), 1.0)
    vm = _node(nt, "ShaderNodeVectorMath", (300, 200), operation="MULTIPLY")
    L.new(a_col.outputs["Color"], vm.inputs[0])
    L.new(v, vm.inputs[1])
    L.new(vm.outputs[0], bsdf.inputs["Base Color"])
    L.new(a_r.outputs["Fac"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.0
    mat.diffuse_color = (0.15, 0.09, 0.06, 1.0)
    return mat


def make_textured_material(name, color_img, normal_img, rough_img, ao_img=None):
    mat = new_material(name)
    nt = mat.node_tree
    L = nt.links
    out = _node(nt, "ShaderNodeOutputMaterial", (700, 0))
    bsdf = _node(nt, "ShaderNodeBsdfPrincipled", (400, 0))
    L.new(bsdf.outputs[0], out.inputs["Surface"])
    ic = _node(nt, "ShaderNodeTexImage", (-400, 300))
    ic.image = color_img
    if ao_img is not None:
        ia = _node(nt, "ShaderNodeTexImage", (-400, 550))
        ia.image = ao_img
        mix = _node(nt, "ShaderNodeVectorMath", (0, 350), operation="MULTIPLY")
        L.new(ic.outputs["Color"], mix.inputs[0])
        L.new(ia.outputs["Color"], mix.inputs[1])
        L.new(mix.outputs[0], bsdf.inputs["Base Color"])
    else:
        L.new(ic.outputs["Color"], bsdf.inputs["Base Color"])
    inn = _node(nt, "ShaderNodeTexImage", (-400, -300))
    inn.image = normal_img
    nm = _node(nt, "ShaderNodeNormalMap", (0, -300))
    L.new(inn.outputs["Color"], nm.inputs["Color"])
    L.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    ir = _node(nt, "ShaderNodeTexImage", (-400, 0))
    ir.image = rough_img
    L.new(ir.outputs["Color"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


# ------------------------------------------------------------------ leaf atlas (procedural, 4x4 variants)
def leaf_row_colors():
    rows = [lerp(C["deep_fol"], C["main_fol"], 0.12), lerp(C["deep_fol"], C["main_fol"], 0.62),
            lerp(C["main_fol"], C["moss_hi"], 0.3), lerp(C["main_fol"], C["moss_hi"], 0.82)]
    return [np.asarray(r, np.float32) for r in rows]


def make_leaf_atlas(size):
    T = size // LEAF_TILES
    yy, xx = np.mgrid[0:T, 0:T].astype(np.float32)
    a = (xx + 0.5) / T
    b = (yy + 0.5) / T
    t = (b - 0.04) / 0.92
    w = leaf_width(t) * 0.45 * 0.98
    dx = np.abs(a - 0.5)
    inside = ((t >= 0) & (t <= 1) & (dx <= w)).astype(np.float32)
    rel = np.clip(dx / np.maximum(w, 1e-4), 0, 1)
    mid_w = 0.0045 + 0.007 * (1 - np.clip(t, 0, 1))
    midrib = np.exp(-(dx / mid_w) ** 2)
    ph = (t - rel * 0.22) * 8.5
    vein = np.exp(-((ph - np.round(ph)) / 0.055) ** 2) * (rel > 0.06) * np.sqrt(np.clip(1 - rel, 0, 1))
    edge = sstep(0.72, 1.0, rel)
    pts = np.stack([a.ravel() * 38, b.ravel() * 38, np.zeros(a.size, np.float32)], 1)
    rows = leaf_row_colors()
    colj = [0.9, 0.96, 1.03, 1.09]
    col = np.zeros((size, size, 4), np.float32)
    nrm = np.zeros((size, size, 4), np.float32)
    rgh = np.zeros((size, size, 4), np.float32)
    height = (1 - rel ** 2) * 0.55 * inside - 0.55 * midrib * inside - 0.28 * vein * inside
    gy, gx = np.gradient(height * T * 0.0035)
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    for j in range(LEAF_TILES):
        for i in range(LEAF_TILES):
            nz = vnoise(pts + np.array([i * 13.1, j * 7.7, i + j * 4], np.float32), 70 + i + 4 * j).reshape(T, T)
            base = rows[j] * colj[i]
            if i % 2:
                base = lerp(base, C["moss_hi"], 0.08) if j < 3 else lerp(base, C["main_fol"], 0.1)
            c = base[None, None, :] * (0.9 + 0.12 * nz[..., None])
            c = lerp(c.reshape(-1, 3), (base * 1.35)[None, :], (midrib * 0.55 + vein * 0.3).ravel()).reshape(T, T, 3)
            c = c * (1 - 0.28 * edge[..., None])
            c = np.where(inside[..., None] > 0, c, base[None, None, :] * 0.85)
            ys, xs = slice(j * T, (j + 1) * T), slice(i * T, (i + 1) * T)
            col[ys, xs, :3] = to_srgb(c)
            col[ys, xs, 3] = 1.0
            nrm[ys, xs, :3] = n * 0.5 + 0.5
            nrm[ys, xs, 3] = 1.0
            r = 0.6 + 0.08 * nz - 0.06 * midrib
            rgh[ys, xs, :3] = r[..., None]
            rgh[ys, xs, 3] = 1.0
    ic = save_image("FG_Leaves_BaseColor", col, os.path.join(TEX4K, "FG_Leaves_BaseColor.png"))
    inn = save_image("FG_Leaves_Normal", nrm, os.path.join(TEX4K, "FG_Leaves_Normal.png"), non_color=True)
    ir = save_image("FG_Leaves_Roughness", rgh, os.path.join(TEX4K, "FG_Leaves_Roughness.png"), non_color=True)
    ao = np.ones((size, size, 4), np.float32)
    for j in range(LEAF_TILES):
        for i in range(LEAF_TILES):
            ys, xs = slice(j * T, (j + 1) * T), slice(i * T, (i + 1) * T)
            ao[ys, xs, :3] = (1 - 0.18 * edge - 0.12 * (1 - np.clip(t, 0, 1)) ** 4)[..., None]
    ia = save_image("FG_Leaves_AO", ao, os.path.join(TEX4K, "FG_Leaves_AO.png"), non_color=True)
    return ic, inn, ir, ia


# ------------------------------------------------------------------ sculpt fields
def box_mask(x, lo, hi, soft):
    return sstep(lo - 0.0, lo + soft, x) * sstep(hi, hi - soft, x)


def surface_fields(p, n, cfg):
    s = cfg["seed"]
    an = np.array(cfg.get("aniso", (3.4, 3.4, 1.25)), np.float32)
    F1, F2, cid = worley(p * an, s)
    e = F2 - F1
    crack = 1 - sstep(0.012, 0.095, e)
    plate = np.power(sstep(0.0, 0.38, e), 0.6)
    G1, G2, gid = worley(p * an * 2.3, s + 50)
    crack2 = 1 - sstep(0.01, 0.075, G2 - G1)
    low = fbm(p * 1.3, 3, s + 7)
    grain = vnoise(p * np.array([34, 34, 3.0], np.float32), s + 9)
    fibre = vnoise(p * np.array([70, 70, 4.0], np.float32), s + 31)
    hb = (0.02 * plate + 0.012 * (cid - 0.5) - 0.036 * crack - 0.012 * crack2 + 0.005 * grain
          + 0.0025 * fibre + 0.012 * low)
    kn = np.zeros(len(p), np.float32)
    ring = np.zeros(len(p), np.float32)
    for c, r in cfg.get("knots", []):
        d = np.linalg.norm(p - np.array(c, np.float32), axis=1)
        k = np.exp(-(d / r) ** 2)
        kn = np.maximum(kn, k)
        ring = np.maximum(ring, k * (0.5 + 0.5 * np.sin(d / r * 22.0)))
    hb = hb * (1 - kn) + kn * (0.03 + 0.006 * ring)
    crack = crack * (1 - kn)
    # roots
    root = np.zeros(len(p), np.float32)
    if cfg.get("tubes"):
        dr = dist_tubes(p, cfg["tubes"])
        root = sstep(0.025, -0.006, dr)
    hr = 0.006 * vnoise(p * 22.0, s + 11) + 0.004 * grain
    # moss: blobs, upper-facing patches and some seams
    up = n[:, 2]
    m_blob = np.zeros(len(p), np.float32)
    if cfg.get("moss"):
        dm = dist_ellipsoids(p, cfg["moss"]) + 0.03 * vnoise(p * 9.0, s + 13)
        m_blob = sstep(0.04, -0.005, dm)
    patch = fbm(p * 1.6, 3, s + 15)
    m_up = sstep(0.55, 0.85, up) * sstep(0.05, 0.3, patch)
    m_seam = crack * sstep(0.15, 0.45, fbm(p * 1.1, 2, s + 17)) * 0.85 * (1 - root)
    m_geo = np.maximum(m_blob, m_up)
    hm = 0.008 + 0.02 * fbm(p * 6.0, 4, s + 19) + 0.01 * vnoise(p * 28.0, s + 21)
    h = lerp(hb, hr, root)
    h = lerp(h, hm, m_geo)
    # colours
    bark_t = np.clip(plate * (0.3 + 0.7 * cid) + 0.15 * low + 0.12 * grain + 0.08 * fibre, 0, 1)
    bc = lerp(C["main_bark"][None, :], C["warm_bark"][None, :], bark_t)
    bc = lerp(bc, C["deep_bark"][None, :], np.clip(crack * 0.95 + crack2 * 0.5 + kn * ring * 0.5, 0, 1))
    rc = lerp(C["main_bark"][None, :], C["warm_bark"][None, :], np.clip(0.5 + 0.3 * vnoise(p * 6.0, s + 25), 0, 1))
    mt = np.clip(0.5 + 0.5 * fbm(p * 9.0, 3, s + 23), 0, 1)
    mc = lerp(C["deep_fol"][None, :], C["main_fol"][None, :], sstep(0.2, 0.6, mt))
    mc = lerp(mc, C["moss_hi"][None, :], sstep(0.55, 0.85, mt) * np.clip(0.45 + 0.55 * up, 0, 1))
    m = np.clip(np.maximum(m_geo, m_seam), 0, 1)
    col = lerp(bc, rc, root)
    col = lerp(col, mc, m)
    rough = 0.86 + 0.07 * crack
    rough = lerp(rough, np.full(len(p), 0.8, np.float32), root)
    rough = lerp(rough, np.full(len(p), 0.95, np.float32), m)
    bark = 1 - m
    # runes: flat carved bed with an inset groove for the gold inlay
    if cfg.get("rune"):
        R = cfg["rune"]
        front = ((n[:, R["axis"]] < -0.55) & (np.abs(p[:, 1] - R["plane_y"]) < 0.09)).astype(np.float32)
        d = dist_segments_2d(p[:, 0], p[:, 2], R["strokes"])
        bed = sstep(0.18, 0.11, d) * front
        groove = sstep(R["width"] / 2 + 0.026, R["width"] / 2 + 0.01, d) * front
        h = lerp(h, 0.002 * grain, bed)
        h = lerp(h, np.full(len(p), -0.032, np.float32), groove)
        col = lerp(col, lerp(C["main_bark"][None, :], C["warm_bark"][None, :], 0.25 + 0.1 * grain), bed * 0.85)
        col = lerp(col, (C["deep_bark"] * 0.8)[None, :], groove)
        bark = bark * (1 - bed * 0.7)
        rough = lerp(rough, np.full(len(p), 0.8, np.float32), bed)
    # face: deep-set rectangular eye sockets and a recessed mouth
    if cfg.get("face"):
        front = ((n[:, 1] < -0.5) & (p[:, 1] < -0.6)).astype(np.float32)
        ax = np.abs(p[:, 0])
        sock = box_mask(ax, 0.13, 0.57, 0.022) * box_mask(p[:, 2], 4.99, 5.19, 0.022) * front
        mouth = box_mask(ax, -1.0, 0.34, 0.02) * box_mask(p[:, 2], 4.46, 4.67, 0.02) * front
        faceamp = front * box_mask(ax, -1.0, 0.7, 0.1) * box_mask(p[:, 2], 4.3, 5.35, 0.08)
        h = h * (1 - 0.45 * faceamp)
        h = lerp(h, np.full(len(p), -0.11, np.float32), sock)
        h = lerp(h, np.full(len(p), -0.10, np.float32), mouth)
        col = lerp(col, (C["deep_bark"] * 0.55)[None, :], np.maximum(sock, mouth))
        bark = bark * (1 - np.maximum(sock, mouth))
    return dict(h=h.astype(np.float32), col=col.astype(np.float32), rough=rough.astype(np.float32),
                bark=bark.astype(np.float32), var=np.ones(len(p), np.float32))


def write_attrs(me, col, rough, bark, var):
    set_point_attr(me, "Col", col, "COLOR")
    set_point_attr(me, "Rough", rough)
    set_point_attr(me, "BarkMask", bark)
    set_point_attr(me, "VarMask", var)


def recalc_normals(me):
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.update()


def build_body_part(cfg, coll_high, coll_base, mat):
    bm = bmesh.new()
    for pr in cfg["prims"]:
        bm_append(bm, pr)
    ob = bm_to_object(bm, cfg["high"], coll_high)
    remesh(ob, cfg["voxel"] * (2.2 if FAST else 1.0), 0.5, 6)
    base = bpy.data.objects.new("Base_" + cfg["name"], ob.data.copy())
    coll_base.objects.link(base)
    me = ob.data
    p = get_co(me)
    n = get_normals(me)
    f = surface_fields(p, n, cfg)
    set_co(me, lean(p + n * f["h"][:, None], cfg["group"]))
    write_attrs(me, f["col"], f["rough"], f["bark"], f["var"])
    me.materials.append(mat)
    smooth_all(me)
    set_co(base.data, lean(get_co(base.data), cfg["group"]))
    ob["fg_part"] = cfg["name"]
    base["fg_part"] = cfg["name"]
    log(cfg["high"], "tris", tri_count(me))
    REPORT.setdefault("high_tris", {})[cfg["high"]] = tri_count(me)
    return ob


def decor_object(name, V, F, col, rough, coll, mat, part):
    me = mesh_from_np(name, V, F)
    recalc_normals(me)
    n = len(me.vertices)
    write_attrs(me, col, np.full(n, rough, np.float32), np.zeros(n, np.float32), np.zeros(n, np.float32))
    me.materials.append(mat)
    smooth_all(me)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob["fg_part"] = part
    return ob


def bm_arrays(bm):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.verts.index_update()
    V = np.array([tuple(v.co) for v in bm.verts], np.float32)
    F = np.array([[v.index for v in f.verts] for f in bm.faces], np.int32)
    bm.free()
    return V, F


def build_runes(cfg, coll, mat):
    R = cfg["rune"]
    Vs, Fs, Cs, off = [], [], [], 0
    for k, (pts, closed) in enumerate(R["strokes"]):
        w = R["width"] * (0.82 if (cfg["name"] == "Torso" and k == 0) else 1.0)
        V, F, c = stroke_solid(pts, closed, w, lambda u, v, i: (u, R["plane_y"] + i, v))
        Vs.append(V)
        Fs.append(F + off)
        Cs.append(c)
        off += len(V)
    V = lean(np.concatenate(Vs), cfg["group"])
    c = np.concatenate(Cs)
    col = lerp(C["gold"][None, :], C["pale_gold"][None, :], c * 0.6)
    name = {"Torso": "High_Runes_Chest", "Left Arm": "High_Runes_LeftArm", "Right Arm": "High_Runes_RightArm"}[cfg["name"]]
    return decor_object(name, V, np.concatenate(Fs), col, 0.42, coll, mat, cfg["name"])


def build_eyes_teeth(coll, mat):
    bm = bmesh.new()
    for sx in (1, -1):
        bm_append(bm, rounded_box((0.35 * sx, -0.63, 5.09), (0.36, 0.08, 0.13), 0.025, segs=3))
    V, F = bm_arrays(bm)
    t = sstep(5.05, 5.15, V[:, 2])
    col = lerp(C["gold"][None, :], C["pale_gold"][None, :], 0.35 * t)
    eyes = decor_object("High_Eyes", lean(V, "head"), F, col, 0.38, coll, mat, "Head")
    bm = bmesh.new()
    rng = np.random.default_rng(5)
    for x in np.linspace(-0.26, 0.26, 6):
        L = rng.uniform(0.085, 0.11)
        b2, _, _ = tube([(x, -0.63, 4.665), (x + 0.006, -0.655, 4.665 - L * 0.5), (x, -0.665, 4.665 - L)],
                        [0.042, 0.03, 0.011], segs=10, sub=5)
        bm_append(bm, b2)
    for x in np.linspace(-0.21, 0.21, 5):
        L = rng.uniform(0.07, 0.095)
        b2, _, _ = tube([(x, -0.63, 4.47), (x - 0.006, -0.655, 4.47 + L * 0.5), (x, -0.665, 4.47 + L)],
                        [0.04, 0.028, 0.01], segs=10, sub=5)
        bm_append(bm, b2)
    V, F = bm_arrays(bm)
    tip = np.clip(np.minimum(np.abs(V[:, 2] - 4.665), np.abs(V[:, 2] - 4.47)) / 0.1, 0, 1)
    col = lerp(lerp(C["warm_bark"][None, :], C["main_fol"][None, :], 0.5), C["moss_hi"][None, :], tip)
    teeth = decor_object("High_Teeth", lean(V, "head"), F, col, 0.7, coll, mat, "Head")
    return eyes, teeth


def build_twigs(coll, mat, segs=14, sub=8, name="High_Twigs"):
    bm = bmesh.new()
    for pts, rs, fork, frs in TWIGS:
        b2, _, _ = tube(pts, rs, segs=segs, sub=sub)
        bm_append(bm, b2)
        if fork:
            b2, _, _ = tube(fork, frs, segs=max(6, segs - 4), sub=sub)
            bm_append(bm, b2)
    V, F = bm_arrays(bm)
    V = lean(V, "head")
    nz = vnoise(V * 9.0, 91)
    col = lerp(C["main_bark"][None, :], C["warm_bark"][None, :], np.clip(0.45 + 0.35 * nz, 0, 1))
    me = mesh_from_np(name, V, F)
    recalc_normals(me)
    n = len(me.vertices)
    write_attrs(me, col, np.full(n, 0.85, np.float32), np.ones(n, np.float32), np.ones(n, np.float32))
    if mat:
        me.materials.append(mat)
    smooth_all(me)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob["fg_part"] = "Crown"
    return ob


def leaf_frames(P, N, rng, lo_alpha=12, hi_alpha=50, roll=35):
    K = len(P)
    r = rng.normal(size=(K, 3)).astype(np.float32)
    r -= N * (r * N).sum(1, keepdims=True)
    r /= np.maximum(np.linalg.norm(r, axis=1, keepdims=True), 1e-6)
    al = np.radians(rng.uniform(lo_alpha, hi_alpha, K)).astype(np.float32)[:, None]
    d = r * np.cos(al) + N * np.sin(al)
    ln = N - d * (N * d).sum(1, keepdims=True)
    ln /= np.maximum(np.linalg.norm(ln, axis=1, keepdims=True), 1e-6)
    be = np.radians(rng.uniform(-roll, roll, K)).astype(np.float32)[:, None]
    ln = ln * np.cos(be) + np.cross(d, ln) * np.sin(be)
    return d.astype(np.float32), ln.astype(np.float32)


def twig_cluster_leaves(rng, per_tip, lmin, lmax):
    O, D, Nn, Ls = [], [], [], []
    for tip, dirv in twig_tips():
        tip = np.array(lean_point(tuple(tip), "head"), np.float32)
        for _ in range(per_tip):
            rv = rng.normal(size=3)
            rv /= np.linalg.norm(rv)
            d = dirv * 0.75 + rv * 0.85
            d /= np.linalg.norm(d)
            nn = np.cross(d, rng.normal(size=3))
            nn /= np.linalg.norm(nn)
            O.append(tip - d * 0.03)
            D.append(d)
            Nn.append(nn)
            Ls.append(rng.uniform(lmin, lmax))
    return (np.array(O, np.float32), np.array(D, np.float32), np.array(Nn, np.float32),
            np.array(Ls, np.float32))


def crown_weight(c, nrm):
    w = np.ones(len(c), np.float32)
    under = nrm[:, 2] < -0.35
    w[under] = 0.3
    w[under & (np.abs(c[:, 0]) < 1.05) & (c[:, 1] < 0.4)] = 0.0
    return w


def leaf_rows(N, off, maxoff, rng):
    sc = 0.36 + 0.3 * N[:, 2] + 0.25 * off / maxoff + rng.normal(0, 0.18, len(N))
    return np.clip(np.floor(sc * 4), 0, 3).astype(np.float32)


# ------------------------------------------------------------------ stage: high
def stage_high():
    reset_scene()
    coll_high = get_coll("FG_High")
    coll_base = get_coll("FG_Base", hide=True)
    mat = make_vertex_material()
    leaf_imgs = make_leaf_atlas(1024 if FAST else 4096)
    leaf_mat = make_textured_material("M_FG_Leaf", leaf_imgs[0], leaf_imgs[1], leaf_imgs[2])
    log("leaf atlas done")
    for cfg in (cfg_torso(), cfg_head(), cfg_arm(1), cfg_arm(-1), cfg_leg(1), cfg_leg(-1)):
        build_body_part(cfg, coll_high, coll_base, mat)
        if cfg.get("rune"):
            build_runes(cfg, coll_high, mat)
    build_eyes_teeth(coll_high, mat)
    rng = np.random.default_rng(7)
    ccfg = cfg_crown(rng)
    core = build_body_part_crown(ccfg, coll_high, coll_base, mat)
    build_twigs(coll_high, mat)
    # leaves on the crown + clusters on the twig tips
    K = 5000 if FAST else 19000
    P, N = sample_surface(core.data, K, rng, crown_weight)
    off = rng.uniform(0.0, 0.07, K).astype(np.float32)
    d, ln = leaf_frames(P, N, rng)
    O = P + N * off[:, None] - d * 0.02
    Ls = rng.uniform(0.13, 0.21, K).astype(np.float32)
    rows = leaf_rows(N, off, 0.07, rng)
    cols = rng.integers(0, 4, K).astype(np.float32)
    tO, tD, tN, tL = twig_cluster_leaves(rng, 12, 0.12, 0.19)
    O = np.concatenate([O, tO])
    d = np.concatenate([d, tD])
    ln = np.concatenate([ln, tN])
    Ls = np.concatenate([Ls, tL])
    rows = np.concatenate([rows, np.full(len(tO), 3, np.float32)])
    cols = np.concatenate([cols, rng.integers(0, 4, len(tO)).astype(np.float32)])
    V, F, uv = build_leaves(O, d, ln, Ls, rows, cols, nseg=6)
    me = mesh_from_np("High_CrownLeaves", V, F, uv)
    me.materials.append(leaf_mat)
    smooth_all(me)
    ob = bpy.data.objects.new("High_CrownLeaves", me)
    coll_high.objects.link(ob)
    ob["fg_part"] = "Crown"
    REPORT.setdefault("high_tris", {})["High_CrownLeaves"] = tri_count(me)
    REPORT["high_total_tris"] = sum(tri_count(o.data) for o in coll_high.objects if o.type == "MESH")
    log("high total tris", REPORT["high_total_tris"])
    save_stage("high")


def build_body_part_crown(cfg, coll_high, coll_base, mat):
    bm = bmesh.new()
    for pr in cfg["prims"]:
        bm_append(bm, pr)
    ob = bm_to_object(bm, cfg["high"], coll_high)
    remesh(ob, cfg["voxel"] * (1.8 if FAST else 1.0), 0.5, 6)
    base = bpy.data.objects.new("Base_Crown", ob.data.copy())
    coll_base.objects.link(base)
    me = ob.data
    p = get_co(me)
    n = get_normals(me)
    s = cfg["seed"]
    h = 0.035 * fbm(p * 2.0, 3, s) + 0.016 * vnoise(p * 8.0, s + 1) + 0.006 * vnoise(p * 25.0, s + 2)
    t = np.clip(0.5 + 0.5 * fbm(p * 3.0, 3, s + 3), 0, 1)
    col = lerp((C["deep_fol"] * 0.8)[None, :], C["main_fol"][None, :], t * 0.75)
    set_co(me, lean(p + n * h[:, None], "head"))
    nv = len(p)
    write_attrs(me, col, np.full(nv, 0.92, np.float32), np.zeros(nv, np.float32), np.ones(nv, np.float32))
    me.materials.append(mat)
    smooth_all(me)
    set_co(base.data, lean(get_co(base.data), "head"))
    ob["fg_part"] = "Crown"
    base["fg_part"] = "Crown"
    REPORT.setdefault("high_tris", {})[cfg["high"]] = tri_count(me)
    return ob


# ------------------------------------------------------------------ studio + renders
def setup_studio(scene, samples=64):
    for n in ("FG_Floor", "FG_Key", "FG_Fill", "FG_Rim", "FG_Top", "FG_Face", "FG_Cam"):
        ob = bpy.data.objects.get(n)
        if ob:
            bpy.data.objects.remove(ob, do_unlink=True)
    coll = get_coll("FG_Studio")
    setup_gpu(scene)
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.render.film_transparent = False
    w = scene.world or bpy.data.worlds.new("FG_World")
    scene.world = w
    try:
        w.use_nodes = True
    except Exception:
        pass
    bg = next((nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND"), None)
    if bg is None:
        bg = w.node_tree.nodes.new("ShaderNodeBackground")
        out = next((nd for nd in w.node_tree.nodes if nd.type == "OUTPUT_WORLD"), None) or \
            w.node_tree.nodes.new("ShaderNodeOutputWorld")
        w.node_tree.links.new(bg.outputs[0], out.inputs[0])
    bg.inputs["Color"].default_value = (0.2, 0.2, 0.205, 1.0)
    bg.inputs["Strength"].default_value = 0.3
    me = bpy.data.meshes.new("FG_Floor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=40.0)
    bm.to_mesh(me)
    bm.free()
    fm = new_material("M_FG_Floor")
    nt = fm.node_tree
    b = _node(nt, "ShaderNodeBsdfPrincipled")
    o = _node(nt, "ShaderNodeOutputMaterial", (300, 0))
    nt.links.new(b.outputs[0], o.inputs[0])
    b.inputs["Base Color"].default_value = (0.21, 0.21, 0.215, 1.0)
    b.inputs["Roughness"].default_value = 0.85
    me.materials.append(fm)
    fl = bpy.data.objects.new("FG_Floor", me)
    coll.objects.link(fl)
    for name, loc, energy, size, color in (("FG_Key", (-5.5, -7.5, 9.0), 1500, 5.0, (1.0, 0.97, 0.92)),
                                           ("FG_Fill", (7.0, -6.0, 3.5), 420, 7.0, (0.92, 0.96, 1.0)),
                                           ("FG_Rim", (3.0, 8.0, 8.0), 900, 4.0, (1.0, 1.0, 1.0)),
                                           ("FG_Top", (0.0, -1.0, 14.0), 300, 6.0, (1.0, 1.0, 1.0)),
                                           ("FG_Face", (0.0, -9.0, 4.2), 260, 3.0, (1.0, 0.98, 0.95))):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, 3.6)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        coll.objects.link(lo)
    cd = bpy.data.cameras.new("FG_Cam")
    cam = bpy.data.objects.new("FG_Cam", cd)
    coll.objects.link(cam)
    scene.camera = cam
    return cam


def shoot(scene, cam, path, target, direction, ortho=None, lens=60, dist=30.0, res=(1000, 1100)):
    cd = cam.data
    dv = Vector(direction).normalized()
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    else:
        cd.type = "PERSP"
        cd.lens = lens
    cd.clip_start = 0.05
    cd.clip_end = 200
    cam.location = Vector(target) + dv * dist
    cam.rotation_euler = (-dv).to_track_quat("-Z", "Y").to_euler()
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.filepath = path
    scene.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    log("rendered", os.path.basename(path))
    return path


def show_only(colls):
    for c in bpy.data.collections:
        if c.name.startswith("FG_") and c.name != "FG_Studio":
            on = c.name in colls
            c.hide_render = not on
            c.hide_viewport = not on


def stage_preview():
    open_stage("high")
    sc = bpy.context.scene
    cam = setup_studio(sc, samples=32)
    show_only({"FG_High"})
    tgt = (0, -0.1, 3.75)
    for tag, d in (("front", (0, -1, 0.05)), ("left", (1, 0, 0.05)), ("back", (0, 1, 0.05)),
                   ("threeq", (-0.75, -1, 0.3))):
        shoot(sc, cam, os.path.join(WORK, f"preview_{tag}.png"), tgt, d, ortho=8.6, res=(800, 900))


# ------------------------------------------------------------------ stage: low (Roblox game meshes)
TRI_MAX = 19600                     # Roblox MeshPart limit is 20k triangles
BODY = ["Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg"]
HIGH_OF = {"Torso": "High_Torso", "Head": "High_Head", "Left Arm": "High_LeftArm", "Right Arm": "High_RightArm",
           "Left Leg": "High_LeftLeg", "Right Leg": "High_RightLeg", "Crown": "High_CrownCore"}
SOURCES = {"Torso": ["High_Torso", "High_Runes_Chest"], "Head": ["High_Head", "High_Eyes", "High_Teeth"],
           "Left Arm": ["High_LeftArm", "High_Runes_LeftArm"], "Right Arm": ["High_RightArm", "High_Runes_RightArm"],
           "Left Leg": ["High_LeftLeg"], "Right Leg": ["High_RightLeg"],
           "Crown": ["High_CrownCore", "High_CrownLeaves", "High_Twigs"]}
PIVOT_OF = {"HumanoidRootPart": "HumanoidRootPart", "Torso": "Torso", "Head": "Head", "Crown": "Crown",
            "CrownLeaves": "Crown", "Left Arm": "Left Arm", "Right Arm": "Right Arm", "Left Leg": "Left Leg",
            "Right Leg": "Right Leg"}


def select_only(objs, active=None):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


def make_low(name, budget, coll):
    base = bpy.data.objects["Base_" + name]
    high = bpy.data.objects[HIGH_OF[name]]
    v = math.sqrt(mesh_area(base.data) / (budget / 2.0 * 0.95))
    ob = None
    for it in range(7):
        if ob is not None:
            me = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            bpy.data.meshes.remove(me)
        ob = bpy.data.objects.new(name, base.data.copy())
        coll.objects.link(ob)
        remesh(ob, v)
        tris = tri_count(ob.data)
        if budget * 0.86 <= tris <= budget:
            break
        v *= math.sqrt(tris / (budget * 0.93))
    sw = ob.modifiers.new("Shrinkwrap", "SHRINKWRAP")
    sw.target = high
    sw.wrap_method = "NEAREST_SURFACEPOINT"
    apply_modifiers(ob)
    smooth_all(ob.data)
    log("low", name, "tris", tri_count(ob.data), "voxel", round(v, 4))
    return ob


def set_origin(ob, p):
    p = np.array(p, np.float32)
    co = get_co(ob.data)
    set_co(ob.data, co - p)
    ob.location = Vector(tuple(p))


def unwrap(objs, margin=0.003):
    select_only(objs)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=margin, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=False)
    try:
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=margin, rotate=True)
    except Exception as e:
        log("pack_islands skipped:", e)
    bpy.ops.object.mode_set(mode="OBJECT")


def stage_low():
    open_stage("high")
    coll = get_coll("FG_Low")
    lows = {}
    for name in BODY:
        lows[name] = make_low(name, TRI_MAX, coll)
    crown = make_low("Crown", TRI_MAX - 1400, coll)
    # Roblox crown leaves: real leaf geometry, double-sided (MeshParts are single-sided)
    rng = np.random.default_rng(17)
    K = 925
    P, N = sample_surface(crown.data, K, rng, crown_weight)
    off = rng.uniform(0.0, 0.05, K).astype(np.float32)
    d, ln = leaf_frames(P, N, rng, 15, 55, 30)
    O = P + N * off[:, None] - d * 0.03
    Ls = rng.uniform(0.27, 0.37, K).astype(np.float32)
    rows = leaf_rows(N, off, 0.05, rng)
    cols = rng.integers(0, 4, K).astype(np.float32)
    tO, tD, tN, tL = twig_cluster_leaves(rng, 5, 0.2, 0.28)
    V, F, uv = build_leaves(np.concatenate([O, tO]), np.concatenate([d, tD]), np.concatenate([ln, tN]),
                            np.concatenate([Ls, tL]),
                            np.concatenate([rows, np.full(len(tO), 3, np.float32)]),
                            np.concatenate([cols, rng.integers(0, 4, len(tO)).astype(np.float32)]),
                            nseg=3, double_sided=True)
    me = mesh_from_np("CrownLeaves", V, F, uv)
    smooth_all(me)
    leaves = bpy.data.objects.new("CrownLeaves", me)
    coll.objects.link(leaves)
    # low twigs joined into the crown mesh
    tw = build_twigs(coll, None, segs=7, sub=3, name="Crown_Twigs")
    select_only([crown, tw], crown)
    bpy.ops.object.join()
    crown = bpy.data.objects["Crown"]
    smooth_all(crown.data)
    # HumanoidRootPart (invisible root box, R6 size)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((2.0, 1.0, 2.0)), verts=bm.verts[:])
    hrp = bm_to_object(bm, "HumanoidRootPart", coll)
    hp = pivot("HumanoidRootPart")
    set_co(hrp.data, get_co(hrp.data) + np.array(hp, np.float32))
    all_lows = [lows[n] for n in BODY] + [crown, leaves, hrp]
    for ob in all_lows:
        set_origin(ob, pivot(PIVOT_OF[ob.name]))
    unwrap([lows[n] for n in BODY], 0.0025)
    unwrap([crown], 0.004)
    unwrap([hrp], 0.01)
    # placeholder materials (filled after the bake)
    for ob, m in [(lows[n], "FG_Body") for n in BODY] + [(crown, "FG_Crown"), (leaves, "FG_Leaves"), (hrp, "FG_Root")]:
        mat = bpy.data.materials.get(m) or bpy.data.materials.new(m)
        ob.data.materials.clear()
        ob.data.materials.append(mat)
    lm = bpy.data.materials["FG_Leaves"]
    lm2 = bpy.data.materials["M_FG_Leaf"]
    leaves.data.materials[0] = lm2
    bpy.data.materials.remove(lm)
    lm2.name = "FG_Leaves"
    REPORT["low_tris"] = {o.name: tri_count(o.data) for o in all_lows}
    REPORT["low_total_tris"] = sum(REPORT["low_tris"].values())
    log("low tris", REPORT["low_tris"])
    save_stage("low")


# ------------------------------------------------------------------ stage: bake
PASSES = [("BaseColor", "DIFFUSE", {"COLOR"}, False, (0.2, 0.13, 0.1, 1.0)),
          ("Normal", "NORMAL", None, True, (0.5, 0.5, 1.0, 1.0)),
          ("Roughness", "ROUGHNESS", None, True, (0.85, 0.85, 0.85, 1.0)),
          ("AO", "AO", None, True, (1.0, 1.0, 1.0, 1.0))]
SETS = {"Body": BODY, "Crown": ["Crown"]}


def bake_target_material(img):
    mat = new_material("FG_BakeTarget")
    nt = mat.node_tree
    n = _node(nt, "ShaderNodeTexImage")
    n.image = img
    nt.nodes.active = n
    n.select = True
    return mat


def stage_bake():
    open_stage("low")
    sc = bpy.context.scene
    dev = setup_gpu(sc)
    log("bake device", dev)
    res = 1024 if FAST else 4096
    margin = max(4, res // 256)
    if sc.world is None:
        sc.world = bpy.data.worlds.new("FG_World")
    sc.world.light_settings.distance = 0.6
    low_coll = bpy.data.collections["FG_Low"]
    for ob in low_coll.objects:              # lows must not occlude AO rays cast from the high surface
        ob.visible_diffuse = ob.visible_glossy = ob.visible_shadow = False
        ob.visible_transmission = ob.visible_volume_scatter = False
    sc.render.bake.use_pass_direct = False
    sc.render.bake.use_pass_indirect = False
    keep = {ob.name: list(ob.data.materials) for ob in low_coll.objects}
    for set_name, parts in SETS.items():
        ext, maxd = (0.08, 0.3) if set_name == "Body" else (0.28, 0.7)
        for pname, btype, pf, noncolor, fill in PASSES:
            img = bpy.data.images.new(f"FG_{set_name}_{pname}_bake", res, res, alpha=False, float_buffer=True)
            if noncolor:
                img.colorspace_settings.name = "Non-Color"
            img.generated_color = fill
            mat = bake_target_material(img)
            sc.cycles.samples = 128 if btype == "AO" else 4
            for part in parts:
                low = bpy.data.objects[part]
                low.data.materials.clear()
                low.data.materials.append(mat)
                srcs = [bpy.data.objects[s] for s in SOURCES[part]]
                select_only(srcs + [low], low)
                kw = dict(type=btype, use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=maxd,
                          margin=margin, use_clear=False, target="IMAGE_TEXTURES")
                if pf:
                    kw["pass_filter"] = pf
                bpy.ops.object.bake(**kw)
            a = image_np(img)
            if not noncolor:
                a[..., :3] = to_srgb(a[..., :3])
            a[..., 3] = 1.0
            path = os.path.join(TEX4K, f"FG_{set_name}_{pname}.png")
            save_image(f"FG_{set_name}_{pname}", a, path, non_color=noncolor)
            bpy.data.images.remove(img)
            log("baked", set_name, pname)
    for name, mats in keep.items():
        ob = bpy.data.objects[name]
        ob.data.materials.clear()
        for m in mats:
            ob.data.materials.append(m)
    for ob in low_coll.objects:
        ob.visible_diffuse = ob.visible_glossy = ob.visible_shadow = True
        ob.visible_transmission = ob.visible_volume_scatter = True
    bm = bpy.data.materials.get("FG_BakeTarget")
    if bm:
        bpy.data.materials.remove(bm)
    assign_final_materials(use_ao=True)
    save_stage("bake")


def load_img(path, non_color):
    img = bpy.data.images.load(path, check_existing=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def assign_final_materials(use_ao):
    for set_name in ("Body", "Crown"):
        g = lambda p, nc: load_img(os.path.join(TEX4K, f"FG_{set_name}_{p}.png"), nc)
        mat = make_textured_material("FG_" + set_name + "_tmp", g("BaseColor", False), g("Normal", True),
                                     g("Roughness", True), g("AO", True) if use_ao else None)
        old = bpy.data.materials.get("FG_" + set_name)
        if old:
            old.user_remap(mat)
            bpy.data.materials.remove(old)
        mat.name = "FG_" + set_name


# ------------------------------------------------------------------ stage: rig + animation
BONES = ["HumanoidRootPart", "Torso", "Head", "Crown", "Left Arm", "Right Arm", "Left Leg", "Right Leg"]
BONE_PARENT = {"Torso": "HumanoidRootPart", "Head": "Torso", "Crown": "Head", "Left Arm": "Torso",
               "Right Arm": "Torso", "Left Leg": "Torso", "Right Leg": "Torso"}
MESH_BONE = {"HumanoidRootPart": "HumanoidRootPart", "Torso": "Torso", "Head": "Head", "Crown": "Crown",
             "CrownLeaves": "Crown", "Left Arm": "Left Arm", "Right Arm": "Right Arm", "Left Leg": "Left Leg",
             "Right Leg": "Right Leg"}
IDLE_FRAMES, WALK_FRAMES = 48, 24


def Rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def Ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def Rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


# Blender axes: forward = -Y, character's left = +X, up = +Z.
#   limb swings forward by +a  -> Rx(-a);  head nods forward by +a -> Rx(+a)
#   yaw toward the character's left by +a -> Rz(+a);  crown side sway by +a -> Ry(+a)
def idle_pose(f):
    w = 2 * math.pi * f / IDLE_FRAMES
    return {"Torso": (Matrix.Identity(3), Vector((0, 0, 0.02 * math.sin(w)))),
            "Head": (Rz(0.5 * math.sin(w + math.pi / 2)) @ Rx(1.0 * math.sin(w)), Vector()),
            "Crown": (Ry(1.0 * math.sin(w)), Vector())}


def walk_pose(f):
    w = 2 * math.pi * f / WALK_FRAMES
    return {"Left Leg": (Rx(-22 * math.sin(w)), Vector()),
            "Right Leg": (Rx(-22 * math.sin(w + math.pi)), Vector()),
            "Left Arm": (Rx(-16 * math.sin(w + math.pi)), Vector()),
            "Right Arm": (Rx(-16 * math.sin(w)), Vector()),
            "Torso": (Rz(2 * math.sin(w + math.pi / 2)), Vector((0, 0, 0.03 * (1 - math.cos(2 * w))))),
            # head and crown stay stable: a small counter-yaw and a lagging nod/sway (follow-through)
            "Head": (Rz(-1.2 * math.sin(w + math.pi / 2 - 0.35)) @ Rx(0.4 * math.sin(2 * w - 0.6)), Vector()),
            "Crown": (Ry(0.6 * math.sin(w - 0.5)) @ Rx(0.3 * math.sin(2 * w - 1.0)), Vector())}


def build_action(rig, name, frames, pose_fn):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = act
    for f in range(frames + 1):          # frames 0..N-1 are the loop, frame N repeats frame 0
        pose = pose_fn(f % frames)
        for b in BONES:
            pb = rig.pose.bones[b]
            pb.rotation_mode = "QUATERNION"
            R, t = pose.get(b, (Matrix.Identity(3), Vector()))
            B = rig.data.bones[b].matrix_local.to_3x3()
            pb.rotation_quaternion = (B.inverted() @ R @ B).to_quaternion()
            pb.location = B.inverted() @ t
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("location", frame=f)
    act.use_frame_range = True
    act.frame_start = 0
    act.frame_end = frames
    try:
        act.use_cyclic = True
    except Exception:
        pass
    return act


def stage_rig():
    open_stage("bake")
    sc = bpy.context.scene
    sc.render.fps = 24
    bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"
    coll = get_coll("FG_Rig")
    arm = bpy.data.armatures.new("ForestGuardian_Rig")
    rig = bpy.data.objects.new("ForestGuardian_Rig", arm)
    coll.objects.link(rig)
    arm.display_type = "STICK"
    select_only([rig])
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    tails = {"HumanoidRootPart": (0, 0, 0.6), "Torso": (0, 0, 1.2), "Head": (0, 0, 0.9), "Crown": (0, 0, 1.0),
             "Left Arm": (0, 0, -1.9), "Right Arm": (0, 0, -1.9), "Left Leg": (0, 0, -1.7), "Right Leg": (0, 0, -1.7)}
    for b in BONES:
        e = eb.new(b)
        h = Vector(pivot(b))
        e.head = h
        e.tail = h + Vector(tails[b])
        e.roll = 0.0
    for b, p in BONE_PARENT.items():
        eb[b].parent = eb[p]
        eb[b].use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for mname, bname in MESH_BONE.items():
        ob = bpy.data.objects[mname]
        for vg in list(ob.vertex_groups):
            ob.vertex_groups.remove(vg)
        vg = ob.vertex_groups.new(name=bname)
        vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = rig
        mw = ob.matrix_world.copy()
        ob.parent = rig
        ob.matrix_world = mw
    idle = build_action(rig, "Idle", IDLE_FRAMES, idle_pose)
    walk = build_action(rig, "Walk", WALK_FRAMES, walk_pose)
    rig.animation_data.action = idle
    sc.frame_start, sc.frame_end, sc.frame_current = 0, IDLE_FRAMES, 0
    # sanity: sample a pose and check the walk leg swing at frame 6
    rig.animation_data.action = walk
    sc.frame_set(6)
    lm = rig.pose.bones["Left Leg"].matrix
    tip = lm @ Vector((0, rig.data.bones["Left Leg"].length, 0))
    REPORT["walk_f6_left_foot"] = [round(c, 3) for c in tip]
    sc.frame_set(0)
    rig.animation_data.action = idle
    REPORT["actions"] = {a.name: [a.frame_range[0], a.frame_range[1]] for a in bpy.data.actions}
    save_stage("rig")


# ------------------------------------------------------------------ stage: export
FBX_DIR = os.path.join(OUT, "fbx")
FBX_TEX = os.path.join(FBX_DIR, "textures")


def downsample(a, f):
    h, w, c = a.shape
    return a.reshape(h // f, f, w // f, f, c).mean(axis=(1, 3))


def roblox_maps():
    """1K maps for SurfaceAppearance: ColorMap = BaseColor x AO, NormalMap, RoughnessMap."""
    out = {}
    for set_name in ("Body", "Crown", "Leaves"):
        src = lambda p: image_np(bpy.data.images.load(os.path.join(TEX4K, f"FG_{set_name}_{p}.png"), check_existing=True))
        base = src("BaseColor")
        f = max(1, base.shape[0] // 1024)
        ao = src("AO")[..., :3]
        lin_c = to_lin(base[..., :3]) * np.power(np.clip(ao, 0, 1), 0.85)
        col = np.ones((base.shape[0] // f, base.shape[1] // f, 4), np.float32)
        col[..., :3] = to_srgb(downsample(lin_c, f))
        nrm = downsample(src("Normal")[..., :3] * 2 - 1, f)
        nrm /= np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-6)
        nm = np.ones_like(col)
        nm[..., :3] = nrm * 0.5 + 0.5
        rg = np.ones_like(col)
        rg[..., :3] = downsample(src("Roughness")[..., :3], f)
        out[set_name] = (save_image(f"RBX_{set_name}_ColorMap", col, os.path.join(FBX_TEX, f"FG_{set_name}_ColorMap.png")),
                         save_image(f"RBX_{set_name}_NormalMap", nm, os.path.join(FBX_TEX, f"FG_{set_name}_NormalMap.png"), True),
                         save_image(f"RBX_{set_name}_RoughnessMap", rg, os.path.join(FBX_TEX, f"FG_{set_name}_RoughnessMap.png"), True))
    return out


def uv_layout_png(objs, path, size=2048):
    img = np.zeros((size, size, 4), np.float32)
    img[..., :3] = 0.07
    img[..., 3] = 1.0
    palette = [(0.95, 0.75, 0.3), (0.5, 0.85, 0.45), (0.45, 0.7, 0.95), (0.95, 0.5, 0.45), (0.8, 0.55, 0.95),
               (0.4, 0.9, 0.85), (0.9, 0.9, 0.9)]
    for k, ob in enumerate(objs):
        me = ob.data
        nl = len(me.loops)
        uv = np.empty(nl * 2, np.float32)
        me.uv_layers.active.data.foreach_get("uv", uv)
        uv = np.nan_to_num(uv.reshape(-1, 2), nan=0.0, posinf=0.0, neginf=0.0)
        ls = np.empty(len(me.polygons), np.int32)
        lt = np.empty(len(me.polygons), np.int32)
        me.polygons.foreach_get("loop_start", ls)
        me.polygons.foreach_get("loop_total", lt)
        nxt = np.arange(nl) + 1
        nxt[ls + lt - 1] = ls
        a, b = uv, uv[nxt]
        n = np.clip(np.ceil(np.max(np.abs(b - a), axis=1) * size) + 1, 1, size * 2).astype(np.int64)
        rep = np.repeat(np.arange(nl), n)
        start = np.repeat(np.cumsum(n) - n, n)
        t = (np.arange(n.sum()) - start) / np.repeat(np.maximum(n - 1, 1), n)
        pts = a[rep] + (b[rep] - a[rep]) * t[:, None]
        px = np.clip((pts * size).astype(np.int64), 0, size - 1)
        img[px[:, 1], px[:, 0], :3] = palette[k % len(palette)]
    save_image(os.path.basename(path), img, path)


def fbx_export(path, objs, actions_mode, action=None, frames=None):
    sc = bpy.context.scene
    rig = bpy.data.objects.get("ForestGuardian_Rig")
    if rig and action is not None:
        rig.animation_data.action = action
    if frames:
        sc.frame_start, sc.frame_end = frames
    select_only(objs)
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"ARMATURE", "MESH"},
        apply_scale_options="FBX_SCALE_ALL", global_scale=1.0, axis_forward="-Z", axis_up="Y",
        mesh_smooth_type="FACE", use_triangles=True, use_mesh_modifiers=True, use_tspace=True,
        add_leaf_bones=False, primary_bone_axis="Y", secondary_bone_axis="X", armature_nodetype="NULL",
        use_armature_deform_only=False,
        bake_anim=actions_mode != "none", bake_anim_use_all_bones=True, bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=actions_mode == "all", bake_anim_force_startend_keying=True,
        bake_anim_step=1.0, bake_anim_simplify_factor=0.0,
        path_mode="COPY", embed_textures=True, colors_type="NONE")
    log("exported", os.path.basename(path), round(os.path.getsize(path) / 1e6, 1), "MB")
    return path


def stage_export():
    open_stage("rig")
    sc = bpy.context.scene
    os.makedirs(FBX_TEX, exist_ok=True)
    bad = {}
    for ob in bpy.data.objects:                 # repair NaN UVs (leaf-tip vertices) before export
        if ob.type != "MESH" or not ob.data.uv_layers:
            continue
        me = ob.data
        a = np.empty(len(me.loops) * 2, np.float32)
        me.uv_layers.active.data.foreach_get("uv", a)
        k = int((~np.isfinite(a)).sum())
        if not k:
            continue
        uv = a.reshape(-1, 2)
        if len(me.loops) == len(me.polygons) * 3:            # leaf meshes: all triangles
            tri = uv.reshape(-1, 3, 2)
            good_u = np.where(np.isfinite(tri[..., 0]), tri[..., 0], np.nan)
            tile_u = np.floor(np.nanmax(good_u, axis=1, keepdims=True) * LEAF_TILES)
            fix = (tile_u + 0.5) / LEAF_TILES
            tri[..., 0] = np.where(np.isfinite(tri[..., 0]), tri[..., 0], np.broadcast_to(fix, tri[..., 0].shape))
            uv = tri.reshape(-1, 2)
        uv = np.nan_to_num(uv, nan=0.0, posinf=0.0, neginf=0.0)
        me.uv_layers.active.data.foreach_set("uv", uv.ravel())
        bad[ob.name] = k
    REPORT["nan_uv_fixed"] = bad
    log("nan uv components fixed", bad)
    maps = roblox_maps()
    log("roblox 1K maps written")
    lows = [bpy.data.objects[n] for n in BODY]
    uv_dir = os.path.join(OUT, "textures", "uv_layout")
    uv_layout_png(lows, os.path.join(uv_dir, "FG_Body_UVLayout.png"))
    uv_layout_png([bpy.data.objects["Crown"]], os.path.join(uv_dir, "FG_Crown_UVLayout.png"))
    uv_layout_png([bpy.data.objects["CrownLeaves"]], os.path.join(uv_dir, "FG_Leaves_UVLayout.png"))
    # export materials point at the 1K Roblox maps (embedded in the FBX and copied to fbx/textures)
    saved = {}
    for set_name in ("Body", "Crown", "Leaves"):
        c, n, r = maps[set_name]
        mat = make_textured_material("FGX_" + set_name, c, n, r)
        orig = bpy.data.materials["FG_" + set_name]
        saved[set_name] = orig
        for ob in bpy.data.objects:
            if ob.type == "MESH" and ob.data.materials and ob.data.materials[0] == orig and ob.name in MESH_BONE:
                ob.data.materials[0] = mat
        mat.name = "FG_" + set_name + "_RBX"
    rig = bpy.data.objects["ForestGuardian_Rig"]
    meshes = [bpy.data.objects[n] for n in MESH_BONE]
    os.makedirs(FBX_DIR, exist_ok=True)
    REPORT["fbx"] = [
        fbx_export(os.path.join(FBX_DIR, "ForestGuardian.fbx"), [rig] + meshes, "all"),
        fbx_export(os.path.join(FBX_DIR, "ForestGuardian_Idle.fbx"), [rig] + meshes, "active",
                   bpy.data.actions["Idle"], (0, IDLE_FRAMES)),
        fbx_export(os.path.join(FBX_DIR, "ForestGuardian_Walk.fbx"), [rig] + meshes, "active",
                   bpy.data.actions["Walk"], (0, WALK_FRAMES)),
    ]
    # restore the 4K preview materials for the native project
    for set_name, orig in saved.items():
        mat = bpy.data.materials["FG_" + set_name + "_RBX"]
        for ob in meshes:
            if ob.data.materials and ob.data.materials[0] == mat:
                ob.data.materials[0] = orig
    rig.animation_data.action = bpy.data.actions["Idle"]
    sc.frame_start, sc.frame_end = 0, IDLE_FRAMES
    highs = [o for o in bpy.data.collections["FG_High"].objects if o.type == "MESH"]
    select_only(highs)
    hp = os.path.join(FBX_DIR, "ForestGuardian_HighDetail.fbx")
    bpy.ops.export_scene.fbx(filepath=hp, use_selection=True, object_types={"MESH"},
                             apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="FACE", use_triangles=False,
                             colors_type="LINEAR", path_mode="COPY", embed_textures=False, bake_anim=False)
    log("exported high detail", round(os.path.getsize(hp) / 1e6, 1), "MB")
    REPORT["fbx"].append(hp)
    save_stage("export")
    try:
        bpy.ops.file.make_paths_relative()
    except Exception:
        pass
    final = os.path.join(OUT, "ForestGuardian.blend")
    bpy.ops.wm.save_as_mainfile(filepath=final, compress=True)
    REPORT["blend"] = final


# ------------------------------------------------------------------ stage: render
REN = os.path.join(OUT, "renders")


def stage_render():
    open_stage("export")
    sc = bpy.context.scene
    cam = setup_studio(sc, samples=24 if FAST else 160)
    rig = bpy.data.objects.get("ForestGuardian_Rig")
    if rig:
        rig.animation_data.action = None
        for pb in rig.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
    os.makedirs(REN, exist_ok=True)
    show_only({"FG_High"})
    full_c = (0, -0.15, 3.85)
    big = (1500, 1650) if not FAST else (700, 770)
    for tag, d in (("front", (0, -1, 0)), ("left", (1, 0, 0)), ("back", (0, 1, 0)), ("right", (-1, 0, 0))):
        shoot(sc, cam, os.path.join(REN, f"ortho_{tag}.png"), full_c, d, ortho=8.4, res=big)
    hy = pivot("Head")[1]
    cl = (1200, 1200) if not FAST else (600, 600)
    shots = [
        ("closeup_face", (0, hy - 0.75, 4.85), (0.12, -1, 0.08), 4.2, 85),
        ("closeup_crown", (0, -0.25, 6.35), (-0.55, -1, 0.75), 9.5, 70),
        ("closeup_chest_runes", (0, -0.95, 3.25), (0.08, -1, 0.05), 4.6, 85),
        ("closeup_forearm_rune", (1.95, -0.85, 2.72), (0.3, -1, 0.05), 3.0, 85),
        ("closeup_bark", (0.5, 0.7, 3.15), (0.35, 1, 0.1), 4.6, 85),
        ("closeup_hands", (1.95, -0.55, 1.6), (0.55, -1, 0.15), 3.4, 85),
        ("closeup_feet", (0.68, -0.55, 0.35), (0.4, -1, 0.5), 3.8, 85),
    ]
    for tag, tgt, d, dist, lens in shots:
        shoot(sc, cam, os.path.join(REN, tag + ".png"), tgt, d, lens=lens, dist=dist, res=cl)
    shoot(sc, cam, os.path.join(REN, "beauty_studio.png"), (0, -0.1, 3.7), (-0.62, -1, 0.22), lens=70, dist=24,
          res=(1600, 2000) if not FAST else (640, 800))
    # Roblox game mesh with the baked maps, for comparison
    show_only({"FG_Low"})
    hrp = bpy.data.objects.get("HumanoidRootPart")
    if hrp:
        hrp.hide_render = True
    shoot(sc, cam, os.path.join(REN, "game_mesh_front.png"), full_c, (0, -1, 0), ortho=8.4, res=big)
    shoot(sc, cam, os.path.join(REN, "game_mesh_threequarter.png"), (0, -0.1, 3.7), (-0.62, -1, 0.22), lens=70,
          dist=24, res=(1200, 1500) if not FAST else (640, 800))
    REPORT["renders"] = sorted(os.listdir(REN))


# ------------------------------------------------------------------ stage: roblox kit
RBX = os.path.join(OUT, "roblox")
# Roblox axes: X right, Y up, character faces -Z, character's LEFT is -X.
# Blender (x, y, z) -> Roblox (-x, z, y).


def b2r(p):
    return (-p[0], p[2], p[1])


def rx(d):
    t = math.radians(d)
    c, s = math.cos(t), math.sin(t)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ry(d):
    t = math.radians(d)
    c, s = math.cos(t), math.sin(t)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rz(d):
    t = math.radians(d)
    c, s = math.cos(t), math.sin(t)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


# Standard R6 Motor6D orientations (C0 and C1 share them), so stock R6 animations bend the same way.
JOINT_ORI = {"Torso": rx(-90) @ rz(180), "Head": rx(-90) @ rz(180), "Right Arm": ry(90), "Left Arm": ry(-90),
             "Right Leg": ry(90), "Left Leg": ry(-90), "Crown": np.eye(3)}
JOINT_NAME = {"Torso": "RootJoint", "Head": "Neck", "Right Arm": "Right Shoulder", "Left Arm": "Left Shoulder",
              "Right Leg": "Right Hip", "Left Leg": "Left Hip", "Crown": "Crown"}
POSE_TREE = {"HumanoidRootPart": ["Torso"], "Torso": ["Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg"],
             "Head": ["Crown"]}


# Roblox world-axis versions of the brief's formulas (same as idle_pose / walk_pose in Blender):
#   limb forward swing +a -> rx(+a); head nod forward +a -> rx(-a); yaw to the character's left -> ry(+a);
#   crown side sway -> rz(+a); body up -> +Y.
def rbx_idle(f):
    w = 2 * math.pi * f / IDLE_FRAMES
    return {"Torso": (np.eye(3), (0.0, 0.02 * math.sin(w), 0.0)),
            "Head": (ry(0.5 * math.sin(w + math.pi / 2)) @ rx(-1.0 * math.sin(w)), (0, 0, 0)),
            "Crown": (rz(1.0 * math.sin(w)), (0, 0, 0))}


def rbx_walk(f):
    w = 2 * math.pi * f / WALK_FRAMES
    return {"Left Leg": (rx(22 * math.sin(w)), (0, 0, 0)),
            "Right Leg": (rx(22 * math.sin(w + math.pi)), (0, 0, 0)),
            "Left Arm": (rx(16 * math.sin(w + math.pi)), (0, 0, 0)),
            "Right Arm": (rx(16 * math.sin(w)), (0, 0, 0)),
            "Torso": (ry(2 * math.sin(w + math.pi / 2)), (0.0, 0.03 * (1 - math.cos(2 * w)), 0.0)),
            "Head": (ry(-1.2 * math.sin(w + math.pi / 2 - 0.35)) @ rx(-0.4 * math.sin(2 * w - 0.6)), (0, 0, 0)),
            "Crown": (rz(0.6 * math.sin(w - 0.5)) @ rx(-0.3 * math.sin(2 * w - 1.0)), (0, 0, 0))}


def joint_transform(name, R, off):
    O = JOINT_ORI[name]
    return O.T @ R @ O, O.T @ np.array(off, np.float64)


def cf12(rot, pos):
    v = [pos[0], pos[1], pos[2]] + [rot[i][j] for i in range(3) for j in range(3)]
    return [0.0 if abs(x) < 1e-12 else float(x) for x in v]


def anim_frames(kind):
    n, fn = (IDLE_FRAMES, rbx_idle) if kind == "Idle" else (WALK_FRAMES, rbx_walk)
    frames = []
    for f in range(n + 1):                       # last key repeats frame 0 -> exact loop length
        poses = {}
        for name, (R, off) in fn(f % n).items():
            rot, pos = joint_transform(name, R, off)
            poses[name] = cf12(rot, pos)
        frames.append((f / 24.0, poses))
    return frames


def kfs_rbxmx(name, kind, path):
    frames = anim_frames(kind)
    ref = [0]

    def nref():
        ref[0] += 1
        return f"RBX{ref[0]:05d}"

    def cf_xml(v):
        keys = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
        return "".join(f"<{k}>{x:.9g}</{k}>" for k, x in zip(keys, v))

    ident = cf12(np.eye(3), (0, 0, 0))

    def pose_xml(pname, poses, ind):
        v = poses.get(pname, ident)
        kids = "".join(pose_xml(c, poses, ind + 1) for c in POSE_TREE.get(pname, []))
        return (f'<Item class="Pose" referent="{nref()}"><Properties>'
                f'<string name="Name">{pname}</string><CoordinateFrame name="CFrame">{cf_xml(v)}</CoordinateFrame>'
                f'<token name="EasingDirection">0</token><token name="EasingStyle">0</token>'
                f'<float name="Weight">1</float></Properties>{kids}</Item>')

    body = "".join(
        f'<Item class="Keyframe" referent="{nref()}"><Properties><string name="Name">Keyframe</string>'
        f'<float name="Time">{t:.9g}</float></Properties>{pose_xml("HumanoidRootPart", poses, 0)}</Item>'
        for t, poses in frames)
    prio = 0 if kind == "Idle" else 1
    xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
           'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
           f'<Item class="KeyframeSequence" referent="{nref()}"><Properties>'
           f'<string name="Name">{name}</string><bool name="Loop">true</bool>'
           f'<token name="Priority">{prio}</token></Properties>{body}</Item></roblox>')
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(xml)
    return path


def lua_num(x):
    s = f"{x:.6f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def stage_roblox():
    open_stage("export")
    os.makedirs(RBX, exist_ok=True)
    rig = bpy.data.objects.get("ForestGuardian_Rig")
    if rig and rig.animation_data:
        rig.animation_data.action = None
        for pb in rig.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
    # rigid parts FBX (no armature): the 3D Importer brings these in as MeshParts whose pivots sit on the joints
    maps = {s: [bpy.data.images.load(os.path.join(FBX_TEX, f"FG_{s}_{m}.png"), check_existing=True)
                for m in ("ColorMap", "NormalMap", "RoughnessMap")] for s in ("Body", "Crown", "Leaves")}
    for imgs in maps.values():
        for im in imgs[1:]:
            im.colorspace_settings.name = "Non-Color"
    meshes = [bpy.data.objects[n] for n in MESH_BONE]
    swap = {}
    for s, (c, n, r) in maps.items():
        mat = make_textured_material(f"FG_{s}_RBX", c, n, r)
        for ob in meshes:
            if ob.data.materials and ob.data.materials[0].name == "FG_" + s:
                swap[ob.name] = ob.data.materials[0]
                ob.data.materials[0] = mat
    for ob in meshes:
        for m in ob.modifiers:
            m.show_viewport = m.show_render = False
    select_only(meshes)
    parts = os.path.join(RBX, "ForestGuardian_Parts.fbx")
    bpy.ops.export_scene.fbx(filepath=parts, use_selection=True, object_types={"MESH"},
                             apply_scale_options="FBX_SCALE_ALL", axis_forward="-Z", axis_up="Y",
                             mesh_smooth_type="FACE", use_triangles=True, use_mesh_modifiers=False,
                             use_tspace=True, bake_anim=False, path_mode="COPY", embed_textures=True,
                             colors_type="NONE")
    log("exported", parts, round(os.path.getsize(parts) / 1e6, 1), "MB")
    REPORT["parts_fbx"] = parts
    # KeyframeSequences (standalone files)
    REPORT["kfs"] = [kfs_rbxmx("ForestGuardian_Idle", "Idle", os.path.join(RBX, "ForestGuardian_Idle.rbxmx")),
                     kfs_rbxmx("ForestGuardian_Walk", "Walk", os.path.join(RBX, "ForestGuardian_Walk.rbxmx"))]
    # Setup script with the same baked poses embedded
    piv = {n: b2r(pivot(PIVOT_OF[n])) for n in ("HumanoidRootPart", "Torso", "Head", "Crown", "Left Arm",
                                                  "Right Arm", "Left Leg", "Right Leg")}
    lines = ["local PIVOTS = {"]
    for n, p in piv.items():
        lines.append(f'\t["{n}"] = Vector3.new({lua_num(p[0])}, {lua_num(p[1])}, {lua_num(p[2])}),')
    lines.append("}")
    lines.append("local ANIM_DATA = {")
    for kind in ("Idle", "Walk"):
        lines.append(f"\t{kind} = {{")
        for t, poses in anim_frames(kind):
            ps = ", ".join(f'["{k}"] = {{{", ".join(lua_num(x) for x in v)}}}' for k, v in poses.items())
            lines.append(f"\t\t{{{lua_num(t)}, {{{ps}}}}},")
        lines.append("\t},")
    lines.append("}")
    tpl = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "setup_template.luau"), encoding="utf-8").read()
    out = tpl.replace("--[[DATA]]", "\n".join(lines))
    sp = os.path.join(RBX, "ForestGuardian_Setup.luau")
    with open(sp, "w", encoding="utf-8") as fh:
        fh.write(out)
    REPORT["setup"] = sp
    REPORT["pivots_roblox"] = {k: [round(float(c), 4) for c in v] for k, v in piv.items()}


# ------------------------------------------------------------------ main
def main():
    stage = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "high"
    fn = globals().get("stage_" + stage)
    if fn is None:
        raise SystemExit("unknown stage " + stage)
    fn()
    REPORT["_stage"] = stage
    REPORT["_seconds"] = round(time.time() - T0, 1)
    with open(os.path.join(WORK, f"report_{stage}.json"), "w") as fh:
        json.dump(REPORT, fh, indent=1)
    print("FG_REPORT " + json.dumps(REPORT))


main()
