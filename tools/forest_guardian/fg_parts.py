"""Forest Guardian part definitions in DESIGN space (upright, before the forward lean).

Every body part is a union of primitives (rounded boxes, bark slabs, moss blobs, root tubes)
that is voxel-remeshed into one smooth surface; masks (moss, roots, knots, runes, face) are
evaluated on the remeshed vertices to drive the sculpted displacement and the colours.
"""
import math
import numpy as np
from fg_lib import rounded_box, ellipsoid, tube, wrap_path, Rm

LEAN_K = 0.12                    # forward lean: torso shear per stud above the hips
HEAD_EXTRA = 0.08


def expand_moss(moss, seed):
    """Break each moss ellipsoid into a cluster of flatter, jittered blobs (irregular outline)."""
    rng = np.random.default_rng(seed)
    out = []
    for c, r in moss:
        c = np.array(c, np.float64)
        r = np.array(r, np.float64)
        thin = int(np.argmin(r))
        out.append((tuple(c), tuple(r * np.where(np.arange(3) == thin, 0.75, 0.72))))
        for _ in range(4):
            off = rng.uniform(-0.55, 0.55, 3) * r
            off[thin] = 0.0
            sc = rng.uniform(0.38, 0.62, 3)
            sc[thin] = rng.uniform(0.55, 0.85)
            out.append((tuple(c + off), tuple(r * sc)))
    return out


def lean(co, group):
    co = co.copy()
    if group == "torso":
        co[:, 1] -= LEAN_K * np.maximum(0.0, co[:, 2] - 2.0)
    elif group == "arm":
        co[:, 1] -= LEAN_K * (3.9 - 2.0)
    elif group == "head":
        co[:, 1] -= LEAN_K * (4.3 - 2.0) + HEAD_EXTRA
    return co


def lean_point(p, group):
    return tuple(lean(np.array([p], np.float32), group)[0])


# Joint pivots (Motor6D / bone heads) in design space and the lean group they follow.
PIVOTS_DESIGN = {
    "HumanoidRootPart": ((0.0, 0.0, 3.0), "torso"),
    "Torso": ((0.0, 0.0, 3.0), "torso"),
    "Head": ((0.0, -0.03, 4.3), "torso"),
    "Crown": ((0.0, -0.05, 5.45), "head"),
    "Left Arm": ((1.95, 0.0, 3.9), "arm"),
    "Right Arm": ((-1.95, 0.0, 3.9), "arm"),
    "Left Leg": ((0.68, 0.0, 1.95), "none"),
    "Right Leg": ((-0.68, 0.0, 1.95), "none"),
}


def pivot(name):
    p, g = PIVOTS_DESIGN[name]
    return lean_point(p, g)


# ------------------------------------------------------------------ runes (2D, u = x, v = z)
CHEST_STROKES = [
    ([(0.0, 4.08), (0.1, 3.96), (0.0, 3.84), (-0.1, 3.96)], True),
    ([(0.0, 3.75), (0.165, 3.55), (0.0, 3.35), (-0.165, 3.55)], True),
    ([(0.0, 3.35), (0.165, 3.15), (0.0, 2.95), (-0.165, 3.15)], True),
    ([(-0.2, 2.85), (0.2, 2.85), (-0.2, 2.45), (0.2, 2.45)], False),
]


def forearm_strokes(xc, zc=2.72, s=0.23):
    return [([(xc - s, zc - s * 0.9), (xc - s, zc + s * 0.9), (xc, zc - 0.05),
              (xc + s, zc + s * 0.9), (xc + s, zc - s * 0.9)], False)]


# ------------------------------------------------------------------ body parts
def _add_tube(prims, tubes, pts, radii, segs=12, sub=6):
    bm, P, R = tube(pts, radii, segs=segs, sub=sub)
    prims.append(bm)
    tubes.append((P, R))


def cfg_torso():
    prims, tubes = [], []
    prims.append(rounded_box((0, 0, 3.12), (2.7, 1.5, 2.3), 0.24))
    prims.append(rounded_box((0, 0, 3.85), (2.9, 1.5, 0.9), 0.3))
    prims.append(rounded_box((0, -0.03, 4.33), (1.0, 0.9, 0.3), 0.12))
    for sx in (1, -1):
        prims.append(rounded_box((0.86 * sx, -0.77, 3.2), (0.72, 0.14, 1.65), 0.06, Rm(4 * sx, "Y")))
        prims.append(rounded_box((0.95 * sx, -0.79, 3.98), (0.78, 0.12, 0.55), 0.05, Rm(-3 * sx, "Y")))
        prims.append(rounded_box((1.4 * sx, 0.05, 3.0), (0.13, 1.05, 1.75), 0.05, Rm(3 * sx, "X")))
        prims.append(rounded_box((0.88 * sx, 0.78, 3.0), (0.62, 0.13, 1.5), 0.05, Rm(-3 * sx, "Y")))
        prims.append(rounded_box((0.72 * sx, 0.79, 3.92), (0.92, 0.12, 0.6), 0.05))
        prims.append(rounded_box((1.0 * sx, -0.74, 2.25), (0.75, 0.12, 0.45), 0.05, Rm(-5 * sx, "Y")))
    prims.append(rounded_box((0, 0.8, 3.3), (0.95, 0.13, 1.7), 0.05))
    for sx in (1, -1):
        _add_tube(prims, tubes, [(1.32 * sx, -0.6, 4.2), (1.42 * sx, -0.64, 3.5), (1.37 * sx, -0.62, 2.8),
                                 (1.3 * sx, -0.68, 2.05)], [0.075, 0.07, 0.065, 0.05])
    _add_tube(prims, tubes, [(-1.28, 0.72, 2.3), (-0.45, 0.82, 2.16), (0.4, 0.81, 2.27), (1.28, 0.72, 2.15)],
              [0.06, 0.07, 0.065, 0.055])
    moss = []
    for sx in (1, -1):
        moss += [((0.95 * sx, 0.0, 4.27), (0.55, 0.72, 0.16)),
                 ((0.62 * sx, -0.75, 4.13), (0.24, 0.1, 0.2)),
                 ((1.4 * sx, -0.3, 3.62), (0.1, 0.35, 0.4)),
                 ((1.05 * sx, -0.8, 2.5), (0.28, 0.1, 0.16)),
                 ((0.78 * sx, -0.84, 4.0), (0.07, 0.05, 0.12))]
    moss += [((0.0, 0.45, 4.3), (0.6, 0.35, 0.14)), ((0.5, 0.84, 3.55), (0.45, 0.1, 0.38)),
             ((-0.55, 0.83, 2.65), (0.35, 0.1, 0.3)), ((-0.2, 0.86, 3.95), (0.3, 0.08, 0.2))]
    moss = expand_moss(moss, len(prims))
    for c, r in moss:
        prims.append(ellipsoid(c, r, u=20, v=12))
    return dict(name="Torso", high="High_Torso", group="torso", seed=11, voxel=0.011,
                prims=prims, tubes=tubes, moss=moss, aniso=(3.4, 3.4, 1.25),
                knots=[((-0.95, 0.86, 3.1), 0.12), ((1.05, -0.84, 2.95), 0.1), ((1.45, 0.3, 2.5), 0.09)],
                rune=dict(strokes=CHEST_STROKES, width=0.062, plane_y=-0.75, axis=1))


def cfg_head():
    prims, tubes = [], []
    prims.append(rounded_box((0, -0.05, 4.92), (1.45, 1.3, 1.25), 0.16))
    prims.append(rounded_box((0, -0.68, 5.26), (1.32, 0.2, 0.16), 0.07))
    prims.append(rounded_box((0, -0.69, 4.4), (0.9, 0.1, 0.14), 0.04))
    for sx in (1, -1):
        prims.append(ellipsoid((0.42 * sx, -0.67, 4.86), (0.24, 0.08, 0.12)))
        _add_tube(prims, tubes, [(0.72 * sx, -0.45, 5.5), (0.77 * sx, -0.35, 5.0), (0.73 * sx, -0.4, 4.45)],
                  [0.055, 0.05, 0.035], segs=10)
    moss = []
    for sx in (1, -1):
        moss += [((0.74 * sx, 0.05, 5.0), (0.07, 0.45, 0.35)), ((0.6 * sx, -0.64, 4.42), (0.13, 0.1, 0.1))]
    moss += [((0.0, 0.6, 4.9), (0.5, 0.08, 0.35))]
    moss = expand_moss(moss, len(prims))
    for c, r in moss:
        prims.append(ellipsoid(c, r, u=20, v=12))
    return dict(name="Head", high="High_Head", group="head", seed=23, voxel=0.009,
                prims=prims, tubes=tubes, moss=moss, aniso=(3.8, 3.8, 1.6),
                knots=[((-0.6, 0.62, 5.2), 0.08)], face=True)


def cfg_arm(sx):
    X = 1.95 * sx
    prims, tubes = [], []
    prims.append(rounded_box((X, 0, 3.15), (1.05, 1.15, 2.3), 0.2))
    prims.append(rounded_box((X, -0.03, 2.02), (1.14, 1.22, 0.3), 0.12))
    prims.append(rounded_box((X, -0.06, 1.82), (1.0, 1.05, 0.32), 0.14))
    prims.append(rounded_box((X + 0.53 * sx, 0.0, 3.2), (0.12, 0.72, 1.6), 0.05, Rm(3, "X")))
    prims.append(rounded_box((X, 0.58, 3.25), (0.7, 0.12, 1.4), 0.05, Rm(2 * sx, "Y")))
    prims.append(rounded_box((X, -0.58, 3.68), (0.62, 0.12, 0.8), 0.05))
    prims.append(rounded_box((X - 0.53 * sx, 0.0, 3.4), (0.1, 0.6, 1.0), 0.04))
    for dx in (-0.33, -0.11, 0.11, 0.33):
        x = X + dx
        sgn = 1 if dx > 0 else -1
        _add_tube(prims, tubes, [(x, -0.22, 1.82), (x, -0.45, 1.56), (x + 0.03 * sgn, -0.46, 1.33),
                                 (x + 0.01 * sgn, -0.33, 1.17)], [0.15, 0.14, 0.115, 0.07])
    _add_tube(prims, tubes, [(X - 0.45 * sx, -0.3, 1.95), (X - 0.6 * sx, -0.5, 1.78), (X - 0.58 * sx, -0.6, 1.58),
                             (X - 0.5 * sx, -0.56, 1.45)], [0.13, 0.115, 0.09, 0.05])
    _add_tube(prims, tubes, [(X + 0.3 * sx, 0.45, 1.8), (X + 0.35 * sx, 0.55, 1.6), (X + 0.3 * sx, 0.5, 1.45)],
              [0.11, 0.09, 0.05])
    _add_tube(prims, tubes, wrap_path(X, 0.0, 0.535, 0.585, 1.98, 2.24, 1.15, 0.6 if sx > 0 else 2.5),
              [0.055] * 37, segs=10, sub=2)
    _add_tube(prims, tubes, wrap_path(X, 0.0, 0.53, 0.58, 3.45, 3.85, 1.0, 2.0 if sx > 0 else 4.0),
              [0.05] * 37, segs=10, sub=2)
    _add_tube(prims, tubes, [(X + 0.55 * sx, 0.15, 4.15), (X + 0.59 * sx, 0.2, 3.4), (X + 0.57 * sx, 0.05, 2.7),
                             (X + 0.56 * sx, 0.18, 2.1)], [0.065, 0.06, 0.06, 0.045])
    moss = [((X, 0.0, 4.3), (0.62, 0.66, 0.17)), ((X + 0.03 * sx, -0.53, 4.08), (0.42, 0.13, 0.26)),
            ((X + 0.53 * sx, 0.0, 4.05), (0.13, 0.52, 0.26)), ((X, 0.55, 4.0), (0.4, 0.12, 0.3)),
            ((X - 0.15 * sx, -0.6, 3.84), (0.08, 0.06, 0.13)), ((X + 0.2 * sx, -0.59, 3.88), (0.07, 0.05, 0.11)),
            ((X + 0.58 * sx, -0.2, 3.82), (0.05, 0.07, 0.12)), ((X, 0.52, 2.1), (0.3, 0.12, 0.15))]
    moss = expand_moss(moss, len(prims))
    for c, r in moss:
        prims.append(ellipsoid(c, r, u=20, v=12))
    name = "Left Arm" if sx > 0 else "Right Arm"
    return dict(name=name, high="High_LeftArm" if sx > 0 else "High_RightArm", group="arm",
                seed=31 if sx > 0 else 37, voxel=0.011, prims=prims, tubes=tubes, moss=moss,
                aniso=(3.6, 3.6, 1.3),
                knots=[((X + 0.54 * sx, -0.25, 2.6), 0.1), ((X, 0.58, 2.45), 0.12)],
                rune=dict(strokes=forearm_strokes(X), width=0.066, plane_y=-0.575, axis=1))


def cfg_leg(sx):
    X = 0.68 * sx
    prims, tubes = [], []
    prims.append(rounded_box((X, 0, 1.15), (1.15, 1.2, 1.7), 0.2))
    prims.append(rounded_box((X, -0.08, 0.24), (1.3, 1.42, 0.48), 0.16))
    prims.append(rounded_box((X, -0.6, 0.95), (0.6, 0.12, 0.9), 0.05))
    prims.append(rounded_box((X + 0.58 * sx, 0.0, 1.15), (0.12, 0.75, 1.2), 0.05, Rm(2, "X")))
    prims.append(rounded_box((X, 0.6, 1.4), (0.7, 0.12, 1.0), 0.05, Rm(-2 * sx, "Y")))
    for dx in (-0.42, -0.14, 0.14, 0.42):
        x = X + dx
        _add_tube(prims, tubes, [(x, -0.55, 0.2), (x + dx * 0.15, -0.85, 0.15), (x + dx * 0.3, -1.06, 0.11),
                                 (x + dx * 0.4, -1.2, 0.065)], [0.15, 0.13, 0.1, 0.05])
    for dx in (-0.3, 0.3):
        _add_tube(prims, tubes, [(X + dx, 0.55, 0.2), (X + dx * 1.25, 0.82, 0.12), (X + dx * 1.4, 1.0, 0.065)],
                  [0.13, 0.09, 0.05])
    _add_tube(prims, tubes, [(X + 0.62 * sx, -0.1, 0.2), (X + 0.85 * sx, -0.15, 0.12), (X + 1.0 * sx, -0.2, 0.065)],
              [0.12, 0.09, 0.05])
    _add_tube(prims, tubes, wrap_path(X, 0.0, 0.575, 0.6, 0.55, 0.95, 1.1, 1.0 if sx > 0 else 3.2),
              [0.06] * 37, segs=10, sub=2)
    _add_tube(prims, tubes, [(X + 0.58 * sx, 0.2, 1.95), (X + 0.61 * sx, 0.1, 1.3), (X + 0.6 * sx, 0.2, 0.6)],
              [0.065, 0.06, 0.05])
    moss = [((X, -0.58, 1.75), (0.45, 0.16, 0.28)), ((X + 0.04 * sx, -0.66, 1.2), (0.3, 0.1, 0.22)),
            ((X + 0.58 * sx, 0.0, 1.7), (0.1, 0.45, 0.3)), ((X, -0.62, 0.47), (0.42, 0.18, 0.08)),
            ((X - 0.05 * sx, 0.62, 1.0), (0.33, 0.1, 0.28)), ((X + 0.1 * sx, -0.68, 1.5), (0.06, 0.05, 0.1))]
    moss = expand_moss(moss, len(prims))
    for c, r in moss:
        prims.append(ellipsoid(c, r, u=20, v=12))
    name = "Left Leg" if sx > 0 else "Right Leg"
    return dict(name=name, high="High_LeftLeg" if sx > 0 else "High_RightLeg", group="none",
                seed=41 if sx > 0 else 43, voxel=0.011, prims=prims, tubes=tubes, moss=moss,
                aniso=(3.6, 3.6, 1.3), knots=[((X + 0.58 * sx, -0.28, 0.75), 0.09)])


def cfg_crown(rng):
    prims = []
    cc, cs = np.array((0.0, 0.12, 6.05)), np.array((4.6, 3.0, 1.75))
    prims.append(rounded_box(tuple(cc), tuple(cs), 0.42))
    for sx in (1, -1):
        prims.append(ellipsoid((1.02 * sx, -0.25, 5.15), (0.5, 0.58, 0.45)))
        prims.append(ellipsoid((1.5 * sx, 0.35, 5.3), (0.55, 0.75, 0.4)))
    lumps = []
    half = cs / 2
    tries = 0
    while len(lumps) < 46 and tries < 2000:
        tries += 1
        face = rng.choice(["top", "top", "top", "front", "back", "left", "right"])
        u, v = rng.uniform(-0.95, 0.95, 2)
        if face == "top":
            p = cc + (u * half[0], v * half[1], half[2])
        elif face in ("front", "back"):
            p = cc + (u * half[0], -half[1] if face == "front" else half[1], v * half[2])
        else:
            p = cc + (half[0] if face == "left" else -half[0], u * half[1], v * half[2])
        if p[2] < 5.5 and abs(p[0]) < 1.0 and p[1] < -0.6:
            continue                    # keep the face clear under the front edge
        r = rng.uniform(0.18, 0.36)
        lumps.append((tuple(p), (r, r, r * rng.uniform(0.6, 0.85))))
    for c, r in lumps:
        prims.append(ellipsoid(c, r, u=18, v=10))
    return dict(name="Crown", high="High_CrownCore", group="head", seed=53, voxel=0.02, prims=prims)


TWIGS = [
    ([(-1.7, -0.8, 6.65), (-1.88, -0.92, 7.05), (-2.05, -1.0, 7.4), (-2.2, -1.04, 7.75)], [0.11, 0.085, 0.055, 0.025],
     [(-1.96, -0.96, 7.22), (-1.8, -1.04, 7.5), (-1.72, -1.1, 7.7)], [0.055, 0.04, 0.02]),
    ([(1.7, -0.8, 6.65), (1.88, -0.92, 7.05), (2.05, -1.0, 7.4), (2.2, -1.04, 7.75)], [0.11, 0.085, 0.055, 0.025],
     [(1.96, -0.96, 7.22), (1.8, -1.04, 7.5), (1.72, -1.1, 7.7)], [0.055, 0.04, 0.02]),
    ([(-1.45, 1.1, 6.7), (-1.62, 1.28, 7.1), (-1.78, 1.5, 7.5)], [0.1, 0.07, 0.025],
     [(-1.68, 1.34, 7.22), (-1.52, 1.44, 7.45)], [0.048, 0.02]),
    ([(1.38, 1.2, 6.7), (1.55, 1.38, 7.08), (1.68, 1.6, 7.46)], [0.1, 0.07, 0.025],
     [(1.6, 1.45, 7.2), (1.46, 1.6, 7.4)], [0.048, 0.02]),
    ([(0.35, 0.5, 6.8), (0.42, 0.6, 7.12), (0.5, 0.74, 7.36)], [0.075, 0.05, 0.02], None, None),
]


def twig_tips():
    """(tip point, direction) for every twig/fork end, for the leaf clusters."""
    out = []
    for pts, _, fork, _ in TWIGS:
        for P in (pts, fork):
            if P:
                a, b = np.array(P[-2]), np.array(P[-1])
                d = b - a
                out.append((b, d / np.linalg.norm(d)))
    return out
