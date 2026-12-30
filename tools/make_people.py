"""Builds the tower's four regulars: assets/people/<id>.glb (skinned, near and far detail, face shapes), <id>_skin.png, <id>_relief.png and the shared pictures.

   python3 tools/make_people.py [walter,ingrid,...] [--fast] [--shared]      about three minutes a person; --fast skips the cloth solver, --shared makes only the shared pictures

Needs numpy, scipy, PIL and Blender as a module. The body comes from tools/people_base.npz (MakeHuman base mesh, CC0), everything else is made here:
clothes are cut from the body and draped (make_people_cloth.py), hair is combed over the skull (make_people_hair.py), skin is painted in 3D (make_people_tex.py).
"""
import os, sys, time
import numpy as np
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.spatial import cKDTree
import make_people_base as B, make_people_cast as C, make_people_mesh as M, make_people_cloth as K, make_people_hair as H, make_people_tex as X, make_people_extra as E
from make_people_mesh import IDX, NAMES, Mesh, normals, tris

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "people")
FAST = "--fast" in sys.argv
unit = H.unit; ss = X.ss
ARMS = [n + x for n in ("uarm", "uarmt", "farm", "farmt") for x in "LR"]; HANDS = [n + x for n in ["hand"] + M.FINGERS for x in "LR"]
# material slots of the clothes shader (people/look.gd has the colours): uv2.x
SLOT = {n: i for i, n in enumerate(("top", "rib", "shirt", "trousers", "shoe", "sole", "belt", "metal", "plastic", "foam", "ribbon", "card", "button", "strap", "glassframe", "sock", "vest", "band"))}


class Ctx:
    """One person while they are being made: body, both poses, and helpers that work in both at once."""
    def __init__(s, src, p):
        s.p = p; s.src = src; s.b = M.Body(src, C.shape(src, p)); s.face = M.FaceRig(s.b); nz = {k: w for k, w in p.get("face", {}).items() if k != "SMILE"}; sm = p.get("face", {}).get("SMILE", 0.0)       # a small smile is several muscles
        for k, w in (("MouthLeftPullUp", .55), ("MouthRightPullUp", .55), ("LeftCheekUp", .30), ("RightCheekUp", .30), ("lowerLipUp", .30)): nz[k] = nz.get(k, 0.0) + w * sm
        if nz: d = s.face.deltas(nz, s.b.v); s.b.v = s.b.v + d; s.neutral = d
        s.st, s.si = K.poses(s.b); s.M0 = s.b.pose(s.st); s.M1 = s.b.pose(s.si); s.f = src.f[s.b.body]; W = s.b.W; s.sum = lambda ns: W[:, [IDX[n] for n in ns]].sum(1)
        s.hand = s.sum(HANDS); s.arm = s.sum(ARMS); s.leg = s.sum([n + x for n in ("shin", "foot", "toes") for x in "LR"]); s.foot = s.sum([n + x for n in ("foot", "toes") for x in "LR"]); s.tree = BVHTree.FromPolygons(s.b.v.tolist(), tris(s.f).tolist())
        s.rng = np.random.default_rng(p["age"])
    def P(s, n): return s.b.pos[IDX[n]]
    def ray(s, o, d, tree=None):
        h = (tree or s.tree).ray_cast(Vector(o), Vector(d)); return h[3] if h[0] is not None else None
    def collider(s, keep):
        f = s.f[keep[s.f].all(1)]; u = np.unique(f); m = np.full(len(s.b.v), -1); m[u] = np.arange(len(u)); return s.b.v[u], s.b.W[u], tris(m[f])


class Cloth:
    """A finished garment: rest pose, its change when sitting, weights. Points can be stuck to it."""
    def __init__(s, c, piece, v0, v1): s.c = c; s.f = piece.f; s.W = piece.W; s.v0, s.v1 = v0, v1; s.t = piece.tri(); s.n0, s.n1 = normals(v0, s.t), normals(v1, s.t); s.loops = piece.loops(); s.tree = BVHTree.FromPolygons(v0.tolist(), s.t.tolist())
    def mesh(s, slot, uv, name="cloth"):
        r = M.unlbs(s.v0, s.W, s.c.M0); q = M.unlbs(s.v1, s.W, s.c.M1); return Mesh(name, r, s.t, None, uv, np.tile([SLOT[slot], 0.], (len(r), 1)), W=s.W, shapes={"sit": q - r})
    def stick(s, pts, lift):
        """pts given in the standing pose: nearest place on the cloth, lifted off it. Gives (standing, sitting, weights, normal standing, normal sitting)."""
        a, b, w, na, nb = [], [], [], [], []; lift = np.broadcast_to(np.asarray(lift, float), (len(pts),))
        for p, h in zip(pts, lift):
            q, _, i, _ = s.tree.find_nearest(Vector(p)); t = s.t[i]; x, y, z = s.v0[t]; e0, e1, e2 = y - x, z - x, np.array(q) - x; d00, d01, d11, d20, d21 = e0 @ e0, e0 @ e1, e1 @ e1, e2 @ e0, e2 @ e1; dn = d00 * d11 - d01 * d01 + 1e-18; k1 = np.clip((d11 * d20 - d01 * d21) / dn, 0, 1); k2 = np.clip((d00 * d21 - d01 * d20) / dn, 0, 1); k = np.array([1 - k1 - k2, k1, k2])
            n0, n1 = unit(k @ s.n0[t]), unit(k @ s.n1[t]); a.append(k @ s.v0[t] + n0 * h); b.append(k @ s.v1[t] + n1 * h); w.append(k @ s.W[t]); na.append(n0); nb.append(n1)
        return np.array(a), np.array(b), np.array(w), np.array(na), np.array(nb)


def both(c, slot, v0, v1, W, t, uv=None, name="cloth"):
    """A surface given in both poses."""
    r = M.unlbs(v0, W, c.M0); return Mesh(name, r, t, None, uv, np.tile([SLOT[slot], 0.], (len(r), 1)), W=W, shapes={"sit": M.unlbs(v1, W, c.M1) - r})


def grid(nu, nv, closed=False):
    a = np.arange(nu * nv).reshape(nu, nv); o = []
    for i in range(nu if closed else nu - 1):
        j = (i + 1) % nu
        for k in range(nv - 1): o += [[a[i, k], a[j, k], a[j, k + 1]], [a[i, k], a[j, k + 1], a[i, k + 1]]]
    return np.array(o)


def facing(m, out):
    """Turns a surface over if most of it looks the wrong way. out: rough outward direction per point."""
    n = normals(m.v, m.t)
    if (np.einsum("ij,ij->i", n, out) > 0).mean() < .5: m.t = m.t[:, ::-1]
    m.n = normals(m.v, m.t, m.weld); return m


def band(c, cl, loop, height, slot, thick=.003, pull=0.0, rows=5, away=None, closed=True, lift=0.0, uvs=6.0):
    """A ribbed or plain edge along an open edge of a garment: goes on in the direction the cloth was going, doubles back inside."""
    prof = [(0, 0), (.12, 1), (.5, 1.15), (.88, 1), (1, .3), (.97, -.6), (.5, -.9)][:rows + 2]; res = []
    for v, n in ((cl.v0, cl.n0), (cl.v1, cl.n1)):
        P = v[loop]; N = n[loop]; k = len(loop); I = np.arange(k); a = (I - 2) % k if closed else np.maximum(I - 2, 0); b = (I + 2) % k if closed else np.minimum(I + 2, k - 1); T = unit(P[b] - P[a]); U = unit(np.cross(T, N))
        ctr = np.array([cl.v0[f].mean(0) for f in cl.f[:1]]); q = P + U * .01; dist = cKDTree(v).query(P + U * .02)[0].mean(); dist2 = cKDTree(v).query(P - U * .02)[0].mean(); U = U if dist > dist2 else -U
        for _ in range(6): U = unit(U + (np.roll(U, 1, 0) + np.roll(U, -1, 0)) * .5) if closed else U; N = unit(N + (np.roll(N, 1, 0) + np.roll(N, -1, 0)) * .5) if closed else N
        cen = P.mean(0); ax = unit(U.mean(0)); inw = (cen - P); inw = inw - np.outer(inw @ ax, ax); res.append(np.stack([P + U * height * u + N * (thick * h + lift) + unit(inw) * pull * ss(0, 1, u) for u, h in prof], 1).reshape(-1, 3))
    k, m = len(loop), len(prof); W = np.repeat(cl.W[loop], m, 0); P = cl.v0[loop]; s_ = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; uv = np.stack([np.repeat(s_, m), np.tile([u * height for u, _ in prof], k)], 1) * uvs; q = both(c, slot, res[0], res[1], W, grid(k, m, closed), uv)
    return facing(q, M.unlbs(res[0] + np.repeat(cl.n0[loop], m, 0) * .01, W, c.M0) - q.v)


def ribbon(c, cl, path, width, slot, lift=.002, thick=.0012, uvs=1.0, flatten=True):
    """A flat strip lying on a garment along a path given in the standing pose."""
    path = np.asarray(path, float); d = unit(np.gradient(path, axis=0)); a0, a1, w, n0, n1 = cl.stick(path, lift); side = unit(np.cross(d, n0)); wd = np.broadcast_to(np.asarray(width, float), (len(path),))[:, None]; L = cl.stick(a0 - side * wd / 2, lift); R = cl.stick(a0 + side * wd / 2, lift); W = [L[2], w, w, R[2]] if False else None
    k = len(path); out0, out1, ww = [], [], []
    for A, N, o in ((0, 3, out0), (1, 4, out1)):
        l, r, n = L[A], R[A], (L[N] + R[N]); n = unit(n); mid = (l + r) / 2; hw = np.linalg.norm(r - l, axis=1)[:, None]; r2 = mid + unit(r - l) * wd / 2; l2 = mid - unit(r - l) * wd / 2; o.append(np.stack([l2 - n * .002, l2 + n * thick * .6, l2 + unit(r - l) * wd * .08 + n * thick, r2 - unit(r - l) * wd * .08 + n * thick, r2 + n * thick * .6, r2 - n * .002], 1).reshape(-1, 3))
    W = np.repeat((L[2] + R[2]) / 2, 6, 0); s_ = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]; uv = np.stack([np.tile([0, .02, .1, .9, .98, 1], k), np.repeat(s_ * uvs, 6)], 1); q = both(c, slot, out0[0], out1[0], W, grid(k, 6), uv); return facing(q, M.unlbs(out0[0] + np.repeat((L[3] + R[3]) / 2, 6, 0) * .01, W, c.M0) - q.v)


def disc(c, cl, p, r, h, slot, seg=12):
    """A button."""
    a0, a1, w, n0, n1 = cl.stick([p], .0015); t = []; vs = []
    for a, n in ((a0[0], n0[0]), (a1[0], n1[0])):
        x = unit(np.cross(n, [0, 1, 0])); y = np.cross(n, x); an = np.arange(seg) * 2 * np.pi / seg; ring = np.outer(np.cos(an), x) + np.outer(np.sin(an), y); vs.append(np.concatenate([a + ring * r, a + ring * r + n * h, a + ring * r * .74 + n * h * 1.05, a + ring * r * .66 + n * h * .55, [a + n * h * .55]]))
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(3): q = k * seg; t += [[q + i, q + j, q + seg + j], [q + i, q + seg + j, q + seg + i]]
        t.append([3 * seg + i, 3 * seg + j, 4 * seg])
    W = np.tile(w[0], (len(vs[0]), 1)); m = both(c, slot, vs[0], vs[1], W, np.array(t)); return facing(m, np.tile(M.unlbs(a0 + n0 * .01, w, c.M0)[0] - M.unlbs(a0, w, c.M0)[0], (len(vs[0]), 1)))


def tube(path, r, seg=8, closed=False, squash=1.0, caps=True):
    path = np.asarray(path, float); k = len(path); d = unit(np.gradient(path, axis=0) if not closed else np.roll(path, -1, 0) - np.roll(path, 1, 0)); up = np.array([0, 0, 1.0]) if abs(d[0][2]) < .8 else np.array([0, 1.0, 0]); r = np.broadcast_to(np.asarray(r, float), (k,)); v = []; x = unit(np.cross(d[0], up))
    for i in range(k): x = unit(x - d[i] * (x @ d[i])); y = np.cross(d[i], x); an = np.arange(seg) * 2 * np.pi / seg; v.append(path[i] + np.outer(np.cos(an) * r[i], x) + np.outer(np.sin(an) * r[i] * squash, y))
    v = np.concatenate(v); t = []
    for i in range(k if closed else k - 1):
        j = (i + 1) % k
        for s_ in range(seg): q = (s_ + 1) % seg; t += [[i * seg + s_, j * seg + s_, j * seg + q], [i * seg + s_, j * seg + q, i * seg + q]]
    if caps and not closed: v = np.concatenate([v, [path[0], path[-1]]]); n = k * seg; t += [[n, s_, (s_ + 1) % seg] for s_ in range(seg)] + [[n + 1, (k - 1) * seg + (s_ + 1) % seg, (k - 1) * seg + s_] for s_ in range(seg)]
    return v, np.array(t)
def spline(p, n):
    from scipy.interpolate import CubicSpline
    p = np.asarray(p, float); s_ = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]; return CubicSpline(s_, p)(np.linspace(0, s_[-1], n))
def lathe(prof, seg, m, o):
    """prof: (radius, height) pairs; m columns: x, axis, z."""
    an = np.arange(seg) * 2 * np.pi / seg; v = np.concatenate([o + np.outer(np.cos(an) * r, m[0]) + np.outer(np.sin(an) * r, m[2]) + h * m[1] for r, h in prof]); return v, grid_ring(len(prof), seg)
def grid_ring(k, seg):
    t = []
    for i in range(k - 1):
        for s_ in range(seg): q = (s_ + 1) % seg; t += [[i * seg + s_, (i + 1) * seg + s_, (i + 1) * seg + q], [i * seg + s_, (i + 1) * seg + q, i * seg + q]]
    return np.array(t)
def solid(v, t, slot, bone=None, W=None, ctr=None, name="cloth", uv=None):
    """A hard thing. ctr: a point inside it, to get the outside right."""
    v = np.asarray(v, float); m = Mesh(name, v, t, None, uv if uv is not None else v[:, :2] * 4, np.tile([SLOT[slot], 0.], (len(v), 1)), bone=bone, W=W); vol = np.einsum("ij,ij->", np.cross(v[t[:, 0]] - v.mean(0), v[t[:, 1]] - v.mean(0)), v[t[:, 2]] - v.mean(0))
    if vol < 0: m.t = m.t[:, ::-1]
    m.n = normals(m.v, m.t); return m


# ------------------------------------------------------------------ garments
def fabric_uv(c, p, v0, W):
    """Metres along and around each part, measured in the standing pose."""
    arm = W[:, [IDX[n] for n in ARMS]].sum(1) > .5; leg = W[:, [IDX[n + x] for n in ("thigh", "shin", "foot") for x in "LR"]].sum(1) > .6; uv = np.zeros((len(v0), 2)); ang = np.arctan2(v0[:, 0], -(v0[:, 2] - .0)); uv[:, 0] = ang * .155; uv[:, 1] = -v0[:, 1]
    for x in "LR":
        s_ = v0[:, 0] * (-1 if x == "L" else 1) > 0
        for sel, a, b_, r in ((arm & s_, "uarm", "hand", .052), (leg & s_, "thigh", "foot", .075)):
            G = c.M0; o = (G[IDX[a + x]] @ np.r_[c.P(a + x), 1])[:3]; e = (G[IDX[b_ + x]] @ np.r_[c.P(b_ + x), 1])[:3]; ax = unit(e - o); q = v0[sel] - o; h = q @ ax; rad = q - np.outer(h, ax); fx = unit(np.cross(ax, [0, 0, 1])); fy = np.cross(ax, fx); uv[sel, 0] = np.arctan2(rad @ fx, rad @ fy) * r; uv[sel, 1] = h
    return uv


def neckline(c, drop=.0, tilt=.55):
    n = c.P("neck1"); return lambda v: np.minimum((v[:, 1] - (n[1] - .012 - drop)) - tilt * (v[:, 2] - n[2]), .086 + .5 * drop - np.hypot(v[:, 0], np.minimum(v[:, 2] - n[2], 0) * .8))


def bridge(v, amount):
    """Moves points out to the convex outline of the body at their height."""
    from scipy.spatial import ConvexHull
    out = v.copy(); idx = np.nonzero(amount > .01)[0]
    for y in np.arange(v[idx, 1].min(), v[idx, 1].max() + .012, .012):
        near = idx[np.abs(v[idx, 1] - y) < .013]; me = idx[np.abs(v[idx, 1] - y) <= .006]
        if len(near) < 8 or not len(me): continue
        P = v[near][:, [0, 2]]; hl = P[ConvexHull(P).vertices]; c = hl.mean(0); a = np.arctan2(*(hl - c).T); o = np.argsort(a); g = np.linspace(-np.pi, np.pi, 181); q = np.r_[hl[o], hl[o][:1]]; pts = np.concatenate([q[i] + (q[i + 1] - q[i]) * np.linspace(0, 1, 24)[:, None] for i in range(len(q) - 1)]); an = np.arctan2(*(pts - c).T); k = np.argsort(an); r = np.interp(np.arctan2(*(v[me][:, [0, 2]] - c).T), an[k], np.linalg.norm(pts - c, axis=1)[k], period=2 * np.pi); d = v[me][:, [0, 2]] - c; l = np.linalg.norm(d, axis=1); f = 1 + (np.maximum(r / np.maximum(l, 1e-6), 1) - 1) * amount[me]; out[me[:, None], [0, 2]] = c + d * f[:, None]
    return out


def top(c, spec):
    """The outer garment of the upper body."""
    b = c.b; f = c.f; hip = c.P("hips"); sel = (c.hand[f].max(1) < .95) & (c.leg[f].max(1) < .01) & (c.sum(["head"])[f].max(1) < .5); p = K.Piece(b.v, b.W, f[sel]).compact(); hem = hip[1] + spec["hem"]; nd = neckline(c, spec.get("neck", 0.0))
    p = p.cut(hem - p.v[:, 1], lambda q: abs(q[0]) < .3); p = p.cut(nd(p.v), lambda q: abs(q[0]) < .13)
    for x in "LR": e, w = c.P("farm" + x), c.P("hand" + x); a = unit(w - e); ln = np.linalg.norm(w - e); p = p.cut((p.v - e) @ a - ln * spec["sleeve"], lambda q, e=e, a=a: (q - e) @ a > -.05 and abs(q[0]) > .2 and q[0] * e[0] > 0)
    p = K.subdivide(p); A = p.A(); arm = p.W[:, [IDX[n] for n in ARMS]].sum(1); torso = 1 - arm; c0 = M.lbs(p.v, p.W, c.M0); c0 = M.smooth(c0, A, spec.get("smooth", 34), .5, np.clip(torso, .28, 1)); belly = ss(hip[1] + .30, hip[1] + .06, c0[:, 1]) * torso
    c0 = bridge(c0, torso * ss(hip[1] + .16, hip[1] + .06, c0[:, 1]))
    c0 = c0 + normals(c0, p.tri()) * (spec["ease"] + spec["loose"] * (torso * (.5 + .5 * belly) + arm * .6))[:, None]
    if spec.get("open"):            # cut open down the front, with a v at the neck
        vy = c.P("spine3")[1] - spec["open"]; w = .004 + .30 * np.maximum(0, c0[:, 1] - vy); q = K.Piece(c0, p.W, p.f); fr = c0[:, 2] < c.P("spine2")[2]; d = np.where(fr, w - np.abs(c0[:, 0]), -1.0); pin0 = p.v; q = q.cut(d, lambda z: z[2] < c.P("spine2")[2] and abs(z[0]) < .16); p = K.Piece(M.unlbs(q.v, q.W, c.M0), q.W, q.f); c0 = q.v; A = p.A(); arm = p.W[:, [IDX[n] for n in ARMS]].sum(1); torso = 1 - arm; belly = ss(hip[1] + .30, hip[1] + .06, c0[:, 1]) * torso
    nk = np.clip(1 + nd(M.unlbs(c0, p.W, c.M0)) / .035, 0, 1) * (np.abs(c0[:, 0]) < .15); hm = np.clip(1 - (c0[:, 1] - hem) / .03, 0, 1) * torso; pin = np.maximum(nk, hm * spec.get("hempin", .5))
    if spec.get("open"): ed = np.unique(np.concatenate([np.array(l) for l in p.loops()])); front = (np.abs(c0[:, 0]) < .12) & (c0[:, 2] < c.P("spine2")[2]); dist = cKDTree(c0[ed][front[ed]]).query(c0)[0]; pin = np.maximum(pin, ss(.035, .0, dist) * front * .8)
    grow = spec.get("grow", .05) * (.35 + .65 * np.maximum(arm, belly * .8))
    if FAST: r = [(c0, None), (M.lbs(M.unlbs(c0, p.W, c.M0), p.W, c.M1), None)]
    else: r = K.drape(b, p, c0, (c.st, c.si), c.collider((c.hand < .5) & (c.leg < .3) & (c.sum(["head"]) < .6)), pin, steps=(46, 58), grow=grow, bend=spec.get("bend", .10), gap=spec.get("gap", .005), leash=spec.get("leash", .035), seed=c.p["age"], log=c.p["id"] + " top")
    cl = Cloth(c, p, r[0][0], r[1][0]); cl.nd = nd; cl.hem = hem; ms = [cl.mesh(spec["slot"], fabric_uv(c, p, cl.v0, p.W))]; L = cl.loops
    for l in L:
        P = cl.v0[l]; m = P.mean(0)
        if spec.get("open") and len(l) == max(len(q) for q in L): cl.front = l; eg = spec.get("edge", ("rib", .021)); ms.append(band(c, cl, l, eg[1], eg[0], .0022, uvs=1.0)); continue
        if abs(m[0]) > .16: ms.append(band(c, cl, l, spec["cuff"][0], spec["cuff"][1], spec["cuff"][3], spec["cuff"][2], uvs=1.0))
        elif m[1] > hip[1] + .25 and spec.get("collar") == "crew": ms.append(band(c, cl, l, .019, "rib", .0026, .004, uvs=1.0))
        elif m[1] < hip[1] + .2 and spec.get("hemband"): ms.append(band(c, cl, l, .05, "rib", .0022, .006, uvs=1.0))
    return cl, ms


def turned(c, spec, cl):
    """Rolled up sleeves: three soft turns of cloth around the arm."""
    ms = []
    for l in cl.loops:
        P = cl.v0[l]
        if abs(P[:, 0].mean()) < .16: continue
        for k, (h, th, pl) in enumerate(((.034, .0050, -.002), (.030, .0085, -.004))): m = band(c, cl, l, -h if False else h, "top", th, pl + .003 * k, uvs=1.0); ms.append(m)
    return ms


def shirt_front(c, spec):
    """The bit of shirt that shows in the opening of a jumper or cardigan."""
    b = c.b; f = c.f; n = c.P("neck1"); s3 = c.P("spine3"); nd = neckline(c, .004); sel = (np.abs(b.v[f][:, :, 0]).max(1) < .17) & (b.v[f][:, :, 1].min(1) > s3[1] - spec["depth"]) & (c.sum(["head"])[f].max(1) < .3); p = K.Piece(b.v, b.W, f[sel]).compact(); vy = n[1] - spec.get("v", .075)
    p = p.cut(nd(p.v), lambda q: abs(q[0]) < .13); p = K.subdivide(p); p = p.cut(np.where(p.v[:, 2] < n[2], .55 * np.maximum(0, p.v[:, 1] - vy) - np.abs(p.v[:, 0]), -1), lambda q: q[2] < n[2] and abs(q[0]) < .07); A = p.A(); v0 = M.smooth(M.lbs(p.v, p.W, c.M0), A, 14, .5); v0 = v0 + normals(v0, p.tri()) * .0055; v1 = M.lbs(M.unlbs(v0, p.W, c.M0), p.W, c.M1); cl = Cloth(c, p, v0, v1); return cl, [cl.mesh("shirt", fabric_uv(c, p, v0, p.W))]


def collar(c, spec, cl, slot="shirt"):
    """A shirt collar: stands up around the neck, folds over and comes to rest on whatever is below it. band: only the part that stands."""
    n = c.P("neck1"); nd = .55; gap = np.radians(spec.get("gap", 13)); th = np.linspace(gap, 2 * np.pi - gap, 61); ax = lambda y: np.array([0, y, n[2] - .30 * (y - n[1])]); hs, hb, hf = spec.get("stand", .030), spec.get("back", .040), spec.get("point", .066); s3, n1 = IDX["spine3"], IDX["neck1"]
    floor_ = BVHTree.FromPolygons(np.r_[M.unlbs(cl.v0, cl.W, c.M0), c.b.v].tolist(), np.r_[cl.t, tris(c.f[c.sum(["head"])[c.f].max(1) < .3]) + len(cl.v0)].tolist()); A, B_ = [], []
    for a in th:
        d = np.array([np.sin(a), 0, -np.cos(a)]); front = (1 + np.cos(a)) / 2; yb = n[1] - .016 + nd * .072 * (.5 - front) - .010 * front; st = hs * (1 - .25 * front ** 4)
        def R(y): r = c.ray(ax(y), d); return r if r is not None and r < .16 else .066
        r0, r1 = R(yb), min(R(yb + st * .7), R(yb) + .004); low = ax(yb) + d * (r0 + .006); hi = ax(yb + st) + d * (r1 + .0075); A.append([low, low * .5 + hi * .5 + d * .0005, hi, hi + d * .0022 + [0, .0010, 0]]); B_.append((hi + d * .0046, d, hb + (hf - hb) * front ** 3))
    A = np.array(A)
    if not spec.get("band"):
        F = []
        for p, d, fall in B_:
            row = [p]; k = 6
            for i in range(k):
                q = row[-1] + (d * np.sin(np.radians(26 + 6 * i)) - np.array([0, np.cos(np.radians(26 + 6 * i)), 0])) * fall / k; h = floor_.ray_cast(Vector(q + [0, .07, 0]), Vector((0, -1, 0)), .075); lift = .0075
                if h[0] is not None and h[0][1] + lift > q[1]: q = np.array([q[0], h[0][1] + lift, q[2]]); g = q - row[-1]; q = row[-1] + g / np.linalg.norm(g) * fall / k
                row.append(q)
            F.append(row)
        F = np.array(F)
        for _ in range(9): F[1:-1] = F[1:-1] * .5 + (F[2:] + F[:-2]) * .25
        for i in range(len(F)):          # after smoothing nothing may dip into what it lies on
            for j in range(1, F.shape[1]):
                h = floor_.ray_cast(Vector(F[i, j] + [0, .07, 0]), Vector((0, -1, 0)), .085)
                if h[0] is not None: F[i, j, 1] = max(F[i, j, 1], h[0][1] + .0062)
        und = F[:, ::-1] * 1.0; und[:, :, 1] -= .0022; A = np.concatenate([A, F, und[:, :3]], 1)
    v = A.reshape(-1, 3); k = A.shape[1]; w = np.zeros((len(v), len(NAMES))); w[:, s3] = .72; w[:, n1] = .28; g = np.linspace(0, 1, len(th)); uv = np.stack([np.repeat(g * .42, k), np.tile(np.linspace(0, .12, k), len(th))], 1)
    m = Mesh("cloth", v, grid(len(th), k), None, uv, np.tile([SLOT[slot], 0.], (len(v), 1)), W=w, shapes={}); out = v - ax(0) * [1, 0, 1]; out[:, 1] = .02; return facing(m, out)


def placket(c, cl, y0, y1, slot, buttons, off=0.0, lift=.0015, step=.085):
    """The buttoned strip down the front."""
    n = 26; z = cl.v0[:, 2].min() - .02; pts = np.array([[off, y, 0] for y in np.linspace(y0, y1, n)]); P = []
    for p in pts: h = cl.tree.ray_cast(Vector((p[0], p[1], z)), Vector((0, 0, 1))); P.append(np.array(h[0]) if h[0] is not None else np.array([p[0], p[1], z + .02]))
    ms = [ribbon(c, cl, P, .030, slot, lift, .0016, 1.0)]
    for k in range(int((y0 - y1) / step)):
        y = y0 - .018 - k * step; h = cl.tree.ray_cast(Vector((off, y, z)), Vector((0, 0, 1)))
        if h[0] is not None: ms.append(disc(c, cl, np.array(h[0]), .0056, .0052, buttons))
    return ms


def trousers(c, spec):
    b = c.b; f = c.f; hip = c.P("hips"); sel = (c.foot[f].max(1) < .9) & (c.arm[f].max(1) < .05) & (c.hand[f].max(1) < .02) & (b.v[f][:, :, 1].max(1) < hip[1] + .22); p = K.Piece(b.v, b.W, f[sel]).compact(); wy = hip[1] + spec.get("waist", .055); p = p.cut(p.v[:, 1] - wy)
    for x in "LR": e, w = c.P("shin" + x), c.P("foot" + x); a = unit(w - e); ln = np.linalg.norm(w - e); p = p.cut((p.v - e) @ a - ln * spec.get("length", .985), lambda q, e=e: q[1] < .3 and q[0] * e[0] > 0)
    p = K.subdivide(p); A = p.A(); c0 = M.lbs(p.v, p.W, c.M0); up = ss(.55, .85, c0[:, 1] / hip[1]); c0 = bridge(c0, ss(hip[1] - .055, hip[1] - .01, c0[:, 1]) * .8); c0 = M.smooth(c0, A, 26, .5, .35 + .65 * up); low = ss(.62, .10, c0[:, 1] / hip[1]); c0 = c0 + normals(c0, p.tri()) * (.008 + spec["cut"] * (.35 + .65 * low) * (1 - .6 * ss(.93, 1.04, c0[:, 1] / hip[1])))[:, None]; pin = np.maximum(np.clip(1 - (wy - c0[:, 1]) / .03, 0, 1), .35 * ss(.10, .05, c0[:, 1]))
    if FAST: r = [(c0, None), (M.lbs(M.unlbs(c0, p.W, c.M0), p.W, c.M1), None)]
    else: r = K.drape(b, p, c0, (c.st, c.si), c.collider((c.arm < .1) & (c.hand < .1) & (b.v[:, 1] < hip[1] + .25)), pin, steps=(40, 54), grow=.012 + .05 * low * (1 - .3 * up), bend=.14, leash=.030, seed=c.p["age"] + 7, log=c.p["id"] + " trousers")
    cl = Cloth(c, p, r[0][0], r[1][0]); ms = [cl.mesh("trousers", fabric_uv(c, p, cl.v0, p.W))]
    for l in cl.loops:
        m = cl.v0[l].mean(0)
        if m[1] > hip[1] - .1: ms.append(band(c, cl, l, .0, "trousers", .003, uvs=1.0) if False else band(c, cl, l, .012, spec.get("belt", "trousers"), .003, uvs=1.0)); wl = l
        else: ms.append(band(c, cl, l, .010, "trousers", .0012, uvs=1.0))
    if spec.get("belt"):
        P = cl.v0[wl]; k = len(wl); q0 = P - [0, .034, 0]; I = np.r_[np.arange(k), 0]; ms.append(ribbon(c, cl, q0[I] if cl.v0[wl][:, 1].std() < .02 else P[I], .034, "belt", .0035, .0025, 1.0)); fr = min(P, key=lambda z: z[2]); h = cl.tree.ray_cast(Vector((0, fr[1] - .034, fr[2] - .05)), Vector((0, 0, 1)))
        if h[0] is not None:
            a0, a1, w, n0, n1 = cl.stick([np.array(h[0])], .007); vs = []
            for a, n in ((a0[0], n0[0]), (a1[0], n1[0])): x = unit(np.cross([0, 1, 0], n)); y = np.cross(n, x); an = np.arange(20) * 2 * np.pi / 20; sq = lambda t: np.sign(t) * np.abs(t) ** .45; path = a + np.outer(sq(np.cos(an)) * .021, x) + np.outer(sq(np.sin(an)) * .019, y); vv, tt = tube(path, .0022, 6, True); vs.append(vv)
            ms.append(facing(both(c, "metal", vs[0], vs[1], np.tile(w[0], (len(vs[0]), 1)), tt), vs[0] - vs[0].mean(0)))
    return cl, ms


def shoes(c, spec):
    ms = []
    for x in "LR": ms += E.shoe(c, x, SLOT["shoe"], SLOT["sole"], spec.get("boot", 0.0)) + E.sock(c, x, SLOT["sock"])
    return ms


# ------------------------------------------------------------------ things people wear on themselves
def headset(c, sk, spec, hair):
    """Light office headset: band over the hair, soft pads, a thin arm to the corner of the mouth."""
    ms = []; hv = np.concatenate([m.v for m in hair]) if hair else sk.v; e = sk.eye; ears = []; ht = cKDTree(hv)
    for s_, sg in (("l", -1), ("r", 1)):
        i, d = c.src.target(f"ears/{s_}-ear-scale-incr"); q = np.linalg.norm(d, axis=1); P = c.b.v[i[q > q.max() * .35]]; ears.append(np.array([P[:, 0].min() if sg < 0 else P[:, 0].max(), np.percentile(P[:, 1], 45), np.percentile(P[:, 2], 40)]))
    L, R = ears; mid = (L + R) / 2; topy = hv[np.abs(hv[:, 2] - mid[2] - .005) < .02][:, 1].max(); w = (R[0] - L[0]) / 2 + spec.get("wide", .006); h = topy + .006 - mid[1]; a = np.linspace(np.pi, 0, 33); sup = lambda x, p: np.sign(x) * np.abs(x) ** p
    path = np.stack([sup(np.cos(a), .82) * w, mid[1] + sup(np.sin(a), .86) * h, np.full(33, mid[2] + .004)], 1); one = spec.get("one"); v, t = tube(path, .0058, 8, squash=.42); ms.append(solid(v, t, "plastic", "head")); v, t = tube(path[7:26] * [1, 1, 1] - [0, .0052, 0] * np.ones((19, 1)), .0068, 8, squash=.55); ms.append(solid(v, t, "foam", "head"))
    for k, (E, sg) in enumerate(((L, -1), (R, 1))):
        ax = unit(np.array([sg * 1.0, .0, .06])); xz = unit(np.cross([0, 1, 0], ax)); m = (xz, ax, np.cross(xz, ax)); o = np.array([sg * (w - .004), E[1], E[2]])
        if one == ("L" if sg < 0 else "R"):      # the free side only has a small pad above the ear
            v, t = lathe([(0, -.006), (.010, -.005), (.012, 0), (.010, .005), (0, .006)], 14, m, o + [0, .045, 0] - ax * .008); ms.append(solid(v, t, "foam", "head")); continue
        v, t = lathe([(0, -.012), (.018, -.013), (.027, -.010), (.030, -.003), (.028, .004), (.021, .006), (0, .006)], 26, m, o); ms.append(solid(v, t, "foam", "head")); v, t = lathe([(.0, .005), (.021, .005), (.0225, .010), (.019, .0145), (.012, .016), (0, .0155)], 26, m, o); ms.append(solid(v, t, "plastic", "head")); v, t = lathe([(0, .0157), (.008, .0162), (.0085, .0155), (0, .015)], 20, m, o); ms.append(solid(v, t, "metal", "head"))
        v, t = tube([o + ax * .010 + [0, y, 0] for y in np.linspace(.0, .052, 5)], .0042, 8, squash=.6); ms.append(solid(v, t, "plastic", "head"))
        if (one is None and sg == spec.get("mic", -1)) or one is not None:
            lip = c.lip + [sg * .036, -.012, -.004]; pt = spline([o + ax * .012, o + ax * .014 + [0, -.018, -.020], (o + ax * .012) * .45 + lip * .55 + [sg * .010, -.012, .006], lip + [sg * .012, -.002, .010], lip], 18); v, t = tube(pt, np.linspace(.0024, .0015, 18), 7); ms.append(solid(v, t, "plastic", "head")); dd = unit(pt[-1] - pt[-3]); v, t = tube([lip - dd * .008, lip - dd * .006, lip, lip + dd * .010, lip + dd * .013], [.003, .0062, .0072, .0062, .002], 12); ms.append(solid(v, t, "foam", "head"))
    return ms


def glasses(c, sk, spec):
    ms = []; e = sk.eye; r = c.eyer
    for sg in (-1, 1):
        o = np.array([sg * abs(c.P("eyeR")[0]) * 1.03, e[1] - .0035, c.P("eyeR")[2] - r - .0125]); a = np.arange(28) * 2 * np.pi / 28; sq = lambda x, p: np.sign(x) * np.abs(x) ** p; rim = o + np.stack([sq(np.cos(a), .80) * .0245, sq(np.sin(a), .80) * .0180 - .001, .0035 * (np.cos(a) * sg > 0) * np.cos(a) ** 2], 1); v, t = tube(rim, .00115, 6, True, 1.5); ms.append(solid(v, t, "glassframe", "head"))
        lens = np.concatenate([rim, [o + [0, 0, -.0015]]]); ms.append(Mesh("lens", lens, np.array([[i, (i + 1) % 28, 28] for i in range(28)]), np.tile([0, 0, -1.0], (29, 1)), np.zeros((29, 2)), bone="head"))
        hinge = o + [sg * .0245, .004, .003]; ear = [q for q in (np.array([sg * (abs(hinge[0]) + .006), e[1] + .001, e[2] + .078]),)][0]; w = c.templ; pt = spline([hinge, hinge + [sg * .004, .0, .006], [sg * max(w, abs(hinge[0]) + .004), e[1] + .003, e[2] + .05], [sg * (w + .001), e[1] - .001, e[2] + .088], [sg * (w - .001), e[1] - .022, e[2] + .108]], 16); v, t = tube(pt, .0014, 6, squash=1.6); ms.append(solid(v, t, "glassframe", "head"))
    br = c.bridge; a = np.array([-abs(c.P("eyeR")[0]) * 1.03 + .0240, e[1] + .002, c.P("eyeR")[2] - r - .0125]); pt = spline([a, [a[0] * .5, br[1] + .003, min(a[2], br[2] - .003) - .001], [0, br[1] + .0045, br[2] - .0035], [-a[0] * .5, br[1] + .003, min(a[2], br[2] - .003) - .001], a * [-1, 1, 1]], 13); v, t = tube(pt, .0014, 6); ms.append(solid(v, t, "glassframe", "head")); return ms


def lanyard(c, cl, spec):
    """A ribbon from behind the neck down to a card on the chest."""
    n = c.M0[IDX["spine3"]] @ np.r_[c.P("neck1"), 1]; n = n[:3]; y0 = n[1]; low = y0 - spec.get("drop", .30); ms = []; z = cl.v0[:, 2].min() - .05; end = np.array(cl.tree.ray_cast(Vector((0, low, z)), Vector((0, 0, 1)))[0])
    for sg in (-1, 1):
        P = []
        for t in np.linspace(0, 1, 30):
            if t < .36: a = np.radians(178 - (178 - 62) * t / .36); p = n + np.array([sg * np.sin(a) * .088, .0 + .014 * -np.cos(a), -np.cos(a) * .085 + .0])
            else: k = (t - .36) / .64; q = n + np.array([sg * np.sin(np.radians(62)) * .088, -.006, -np.cos(np.radians(62)) * .085]); p = q * (1 - k) + (end + [sg * .004, 0, 0]) * k; p[0] = sg * (.004 + (abs(q[0]) - .004) * (1 - k) ** 1.15); h = cl.tree.ray_cast(Vector((p[0], p[1], z)), Vector((0, 0, 1))); p = np.array(h[0]) if h[0] is not None else p
            P.append(p)
        P = np.array(P); P = M.smooth(P, M.neighbours(np.array([[i, i + 1, i + 1, i] for i in range(29)]), 30), 3, .5, np.r_[0, np.ones(28), 0]); ms.append(ribbon(c, cl, P, .012, "ribbon", spec.get("lift", .0045), .0008, 1.0))
    a0, a1, w, n0, n1 = cl.stick([end - [0, .012, 0]], .007); box = []; rng = np.array([[-1, 1], [1, 1], [1, -1], [-1, -1]])
    vs = []
    for a, nn in ((a0[0], n0[0]), (a1[0], n1[0])):
        nn = unit(nn * [1, .25, 1]); x = unit(np.cross([0, 1, 0], nn)); x = -x if x[0] < 0 else x; y = np.array([0, 1.0, 0]) - nn * nn[1]; y = unit(y); fr = [a + x * .027 * i + y * (.043 * j - .052) + nn * .0012 for i, j in rng]; bk = [p - nn * .0022 for p in fr]; cv, ct = tube([a + y * .012, a + y * .002, a - y * .010], [.002, .004, .0025], 8); vs.append((np.array(fr + bk), cv))
    t = np.array([[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6], [0, 4, 5], [0, 5, 1], [1, 5, 6], [1, 6, 2], [2, 6, 7], [2, 7, 3], [3, 7, 4], [3, 4, 0]]); sp = t.ravel(); uv8 = np.array([[1, 0], [0, 0], [0, 1], [1, 1]] * 2, float); q = both(c, "card", vs[0][0][sp], vs[1][0][sp], np.tile(w[0], (36, 1)), np.arange(36).reshape(-1, 3), uv8[sp]); q.uv[6:] = [.04, .04]
    fn = np.cross(q.v[q.t[0, 1]] - q.v[q.t[0, 0]], q.v[q.t[0, 2]] - q.v[q.t[0, 0]]); out = M.unlbs(a0 + n0 * .01, w, c.M0)[0] - M.unlbs(a0, w, c.M0)[0]
    if fn @ out < 0: q.t = q.t[:, ::-1]
    q.n = normals(q.v, q.t); q.uv[:6, 0] = 1 - q.uv[:6, 0] if unit(np.cross([0, 1, 0], n0[0]))[0] < 0 else q.uv[:6, 0]; ms.append(q); ms.append(facing(both(c, "metal", vs[0][1], vs[1][1], np.tile(w[0], (len(vs[0][1]), 1)), ct), vs[0][1] - vs[0][1].mean(0))); return ms


def watch(c, spec):
    x = spec["arm"]; a, b = c.P("farm" + x), c.P("hand" + x); d = unit(b - a); o = b - d * .030; f = c.P("f21" + x) - c.P("f51" + x); up = unit(np.cross(d, unit(f - d * (f @ d)))); up = up if up[1] > 0 else -up; s_ = np.cross(d, up); an = np.arange(26) * 2 * np.pi / 26; P = []
    for t in an: q = np.cos(t) * up + np.sin(t) * s_; h = c.tree.ray_cast(Vector(o + q * .08), Vector(-q)); P.append(np.array(h[0]) + q * .0018)
    P = np.array(P); v = np.concatenate([P + d * w + unit(P - o) * h for w, h in ((-.0095, -.001), (-.009, .0012), (.009, .0012), (.0095, -.001))]).reshape(4, 26, 3).transpose(1, 0, 2).reshape(-1, 3); W = np.zeros((1, len(NAMES))); W[0, IDX["farmt" + x]] = .8; W[0, IDX["hand" + x]] = .2; m = Mesh("cloth", v, grid(26, 4, True), None, v[:, :2] * 8, np.tile([SLOT["strap"], 0.], (len(v), 1)), W=np.tile(W, (len(v), 1))); ms = [facing(m, v - o)]
    top_ = P[0]; r = spec.get("r", .0185); mm = (d, up, s_); v, t = lathe([(r, -.003), (r * 1.06, .001), (r * 1.06, .0055), (r * .93, .0078), (r * .88, .0070)], 28, mm, top_); ms.append(solid(v, t, "metal", W=np.tile(W, (len(v), 1)))); v, t = lathe([(r * .885, .0071), (r * .4, .0071), (0, .0071)], 28, mm, top_); ms.append(solid(v, t, "plastic", W=np.tile(W, (len(v), 1)))); ms[-1] = facing(ms[-1], np.tile(up, (len(v), 1))); return ms


def eyes(c):
    ms = []; b = c.b
    for s_, sg in (("l", "L"), ("r", "R")):
        P = b.v[np.unique(c.src.f[b.fsel(f"helper-{s_}-eye")])]; o = c.P("eye" + sg); r = c.eyer; n, k = 30, 22; v, uv, w = [], [], []; t = []
        for i in range(k + 1):
            a = np.pi * (i / k) ** 1.25
            for j in range(n):
                q = 2 * np.pi * j / n; d = np.array([np.sin(a) * np.cos(q), np.sin(a) * np.sin(q), -np.cos(a)]); lim = np.arcsin(.0060 / r); bulge = .00075 * ss(lim * 1.12, 0, a) ** .8; v.append(o + d * (r + bulge)); uv.append([d[0] * r / .012, d[1] * r / .012]); w.append([a / np.pi, 0.0])
        for i in range(k):
            for j in range(n): x = (j + 1) % n; t += [[i * n + j, i * n + x, (i + 1) * n + x], [i * n + j, (i + 1) * n + x, (i + 1) * n + j]]
        m = Mesh("eyes", np.array(v), np.array(t), None, np.array(uv), np.array(w), bone="eye" + sg); m.t = m.t[np.linalg.norm(np.cross(m.v[m.t[:, 1]] - m.v[m.t[:, 0]], m.v[m.t[:, 2]] - m.v[m.t[:, 0]]), axis=1) > 1e-12]; ms.append(facing(m, m.v - o))
    return M.join("eyes", ms)


# ------------------------------------------------------------------ light that does not reach everywhere
def occlusion(c, meshes, casters, rays=40, poses=None):
    """Vertex colour: r = open to the windows (sideways and up), g = open to the ceiling, b = open all round, measured sitting at work. poses: measures a list of
    (skin matrices, share of the "sit" shape) instead and returns the results."""
    one = poses is None; res = []
    for Mt, sit in poses or [(c.M1, 1.0)]:
        cv, ct, k = [], [], 0
        for m in casters: v = M.lbs(m.v + m.shapes.get("sit", np.zeros_like(m.v)) * sit, m.W, Mt); cv.append(v); ct.append(m.t + k); k += len(v)
        tr = BVHTree.FromPolygons(np.concatenate(cv).tolist(), np.concatenate(ct).tolist()); i = np.arange(rays) + .5; ph = np.arccos(1 - 2 * i / rays); th = np.pi * (1 + 5 ** .5) * i; D = np.stack([np.cos(th) * np.sin(ph), np.cos(ph), np.sin(th) * np.sin(ph)], 1); wall = np.exp(-((D[:, 1] - .12) / .42) ** 2); ceil = np.clip(D[:, 1], 0, 1) ** 1.2 + .02; got = []
        for m in meshes:
            P = M.lbs(m.v + m.shapes.get("sit", np.zeros_like(m.v)) * sit, m.W, Mt); A = np.einsum("vb,bij->vij", m.W, Mt[:, :3, :3]); N = unit(np.einsum("vij,vj->vi", A, m.n)); key = np.round(P / .0045).astype(int); _, u, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); out = np.zeros((len(u), 3))
            for a, q in enumerate(u):
                n = N[q]; dn = D @ n; o = Vector(P[q] + n * .0025); acc = np.zeros(3); tot = np.zeros(3)
                for r in np.nonzero(dn > .05)[0]:
                    w = np.array([wall[r], ceil[r], 1.0]) * dn[r]; tot += w; h = tr.ray_cast(o, Vector(D[r]), .45)
                    if h[0] is None: acc += w
                    else: acc += w * min(1, h[3] / .45) ** 2 * .6
                out[a] = acc / np.maximum(tot, 1e-6)
            got.append(out[inv])
            if one: m.col = np.c_[out[inv], m.col[:, 3]]
        res.append(got)
    return res


def far_copy(ms, target, name):
    """A lighter copy for a distance: Blender removes points, everything else is read back from the nearest place on the original."""
    m = M.join(name, ms) if len(ms) > 1 else ms[0]
    if len(m.t) <= target: return m
    key = np.round(m.v / 1e-5).astype(np.int64); _, u, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); me = bpy.data.meshes.new("d"); t = inv[m.t]; ok = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2]); t = t[ok]; me.from_pydata(m.v[u].tolist(), [], t.tolist()); lay = me.uv_layers.new(name="u"); src = m.t[ok]
    if len(me.polygons) == len(src): lay.data.foreach_set("uv", m.uv[src].reshape(-1, 2).ravel())
    o = bpy.data.objects.new("d", me); bpy.context.scene.collection.objects.link(o); d = o.modifiers.new("d", "DECIMATE"); d.ratio = target / len(t); d.use_collapse_triangulate = True; e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); q = e.to_mesh(); q.calc_loop_triangles(); V = np.array([x.co[:] for x in q.vertices]); LT = np.array([x.loops[:] for x in q.loop_triangles]); LV = np.array([l.vertex_index for l in q.loops]); UV = np.array([x.uv[:] for x in q.uv_layers[0].data]); e.to_mesh_clear(); bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
    lk = np.c_[LV, np.round(UV * 4096).astype(int)]; _, lu, li = np.unique(lk, axis=0, return_index=True, return_inverse=True); li = li.ravel(); v = V[LV[lu]]; near = cKDTree(m.v).query(v)[1]; r = Mesh(name, v, li[LT], None, UV[lu], None if m.uv2 is None else m.uv2[near], m.col[near], m.W[near], shapes={k: x[near] for k, x in m.shapes.items()}, weld=LV[lu]); r.n = normals(r.v, r.t, r.weld); return r


def far_cloth(ms, total):
    ms = [m for m in ms if len(m.t) > 60 and m.uv2[0, 0] not in (SLOT["button"],)]; n = np.array([len(m.t) for m in ms], float); w = np.array([1.0 if k > 5000 else .55 for k in n]) * n; out = [far_copy([m], max(16, int(total * q / w.sum())), "cloth") for m, q in zip(ms, w)]; return M.join("cloth", out)


def budget(ms, total):
    n = [len(m.t) for m in ms]; big = [i for i, k in enumerate(n) if k > 5000]; rest = sum(n) - sum(n[i] for i in big); left = max(total - rest, 9000); w = {i: n[i] * (1.0 if m_top(ms[i]) else .62) for i in big}; print("  cloth parts:", rest, "+", [n[i] for i in big])
    for i in big: m = ms[i]; ms[i] = far_copy([m], int(left * w[i] / sum(w.values())), m.name); ms[i].shapes = {k: v for k, v in ms[i].shapes.items()}
    return ms
def m_top(m): return m.uv2[0, 0] != SLOT["trousers"]


# ------------------------------------------------------------------ one person
def build(src, p):
    t0 = time.time(); c = Ctx(src, p); b = c.b; print(p["name"], flush=True); s = p["wear"]
    le = b.v[np.unique(src.f[b.fsel("helper-r-eye")])]; c.eyer = np.linalg.norm(le - le.mean(0), axis=1).mean() * 1.0; e = (le.max(0) + le.min(0)) / 2; b.pos[IDX["eyeR"]] = e; b.pos[IDX["eyeL"]] = e * [-1, 1, 1]
    sk = H.Skull(b); lt = np.zeros(len(b.v)); lm = X.masks(b)["lips"]; i = np.argsort(-lm)[:60]; mids = b.v[(lm > .3) & (np.abs(b.v[:, 0]) < .004)]; fr = b.v[(np.abs(b.v[:, 0]) < .002) & (b.v[:, 2] < sk.eye[2] - .005) & (np.arange(len(b.v)) < 13380)]
    c.lip = b.v[(lm > .3)].mean(0) * [0, 1, 1]; br = fr[(np.abs(fr[:, 1] - sk.eye[1] - .002) < .006)]; c.bridge = br[br[:, 2].argmin()] if len(br) else sk.eye + [0, 0, -.02]; tm = sk.v[(np.abs(sk.v[:, 1] - sk.eye[1]) < .01) & (np.abs(sk.v[:, 2] - sk.eye[2] - .05) < .01)]; c.templ = np.abs(tm[:, 0]).max() + .002
    # clothes
    cl, ms = top(c, s["top"]); cloth = ms; under = None
    if s["top"].get("turned"): cloth += turned(c, s, cl)
    if s.get("under"): under, m2 = shirt_front(c, s["under"]); cloth += m2
    if s.get("collar"): cloth.append(collar(c, s["collar"], cl, s["collar"].get("slot", "shirt" if s.get("under") else "top")))
    ny = (c.M0[IDX["spine3"]] @ np.r_[c.P("neck1"), 1])[1]
    if s.get("placket"): cloth += placket(c, under or cl, ny - s["placket"][0], (c.P("spine3")[1] - s["under"]["depth"] + .03) if under else cl.hem + .03, "shirt" if under else "top", "button")
    if s["top"].get("open"):
        P = cl.v0[cl.front]; vy = c.P("spine3")[1] - s["top"]["open"]; z = cl.v0[:, 2].min() - .05; full = M.join("t", [ms[1]]); btree = BVHTree.FromPolygons(M.lbs(full.v, full.W, c.M0).tolist(), full.t.tolist())
        for k in range(5):
            y = vy - .012 - k * (vy - cl.hem - .03) / 4.6; h = btree.ray_cast(Vector((0, y, z)), Vector((0, 0, 1)))
            if h[0] is not None: cloth.append(disc(c, cl, np.array(h[0]) + [0, 0, 0], .0095, .0095, "button", 14))
    if s.get("vest"): cloth += E.vest(c, cl, "vest", "band", (Cloth, ribbon, band), SLOT)[1]
    tcl, m3 = trousers(c, s["trousers"]); cloth += m3; cloth += shoes(c, s.get("shoes", {}))
    if s.get("lanyard"): cloth += lanyard(c, cl, s["lanyard"])
    if s.get("watch"): cloth += watch(c, s["watch"])
    # hair
    line = H.hairline(p["hairline"]); rng = np.random.default_rng(p["age"] * 7); hair = {"parted": E.parted, "bun": E.back, "crop": E.crop, "bob": E.bob, "swept": E.swept}[p["style"]](sk, line, rng, **p.get("style_args", {}))
    gear = headset(c, sk, s["headset"], hair) if "headset" in s else []
    if "glasses" in s: gear += glasses(c, sk, s["glasses"])
    lens = [m for m in gear if m.name == "lens"]; cloth += [m for m in gear if m.name != "lens"]
    # skin that shows
    f = c.f; uv, area = X.atlas(src, b.body); V = b.v[f]; keep = area != "body"; nd = cl.nd(b.v)[f].max(1); keep |= (nd > -.045) & (np.abs(V[:, :, 0]).max(1) < .16) & (c.arm[f].max(1) < .5)
    if s.get("under") or s["top"].get("vee"): keep |= (np.abs(V[:, :, 0]).max(1) < .11) & (V[:, :, 2].max(1) < c.P("neck1")[2] + .02) & (V[:, :, 1].min(1) > c.P("neck1")[1] - .16)
    for x in "LR": e_, w_ = c.P("farm" + x), c.P("hand" + x); a = unit(w_ - e_); keep |= (((V - e_) @ a).max(1) > np.linalg.norm(w_ - e_) * s["top"]["sleeve"] - .05) & (V[:, :, 0].mean(1) * e_[0] > 0) & (c.arm[f].min(1) + c.hand[f].min(1) > .8)
    eyehole = area == "mouth"; f, uv, area = f[keep], uv[keep], area[keep]; q = f.ravel(); k = np.c_[q, np.round(uv.reshape(-1, 2) * 8192).astype(int)]; _, ui, inv = np.unique(k, axis=0, return_index=True, return_inverse=True); inv = inv.ravel().reshape(-1, 4); vid = q[ui]; allt = tris(c.f); N = normals(b.v, allt)
    shapes = {n: c.face.deltas(m, b.v) for n, m in M.SHAPES.items()}; skin = Mesh("skin", b.v[vid], tris(inv), N[vid], uv.reshape(-1, 2)[ui], np.c_[lm[vid], np.zeros(len(vid))], W=b.W[vid], shapes={n: d[vid] for n, d in shapes.items()}, weld=np.unique(vid, return_inverse=True)[1]); skin.vid = vid
    seen = {}; thin = np.zeros(len(vid))
    for i, k in enumerate(vid):
        if k not in seen: h = c.tree.ray_cast(Vector(b.v[k] - N[k] * .0008), Vector(-N[k]), .05); seen[k] = np.exp(-(h[3] if h[0] is not None else .05) / .007)
        thin[i] = seen[k]
    skin.uv2 = np.c_[lm[vid], np.clip(thin * 1.6, 0, 1)]
    # inside of the mouth: teeth and tongue
    inner = []
    for g, tag in (("helper-upper-teeth", 0), ("helper-lower-teeth", 0), ("helper-tongue", 1)):
        ff = src.f[b.fsel(g)]; u = np.unique(ff); mp = np.full(len(b.v), -1); mp[u] = np.arange(len(u)); inner.append(facing(Mesh("mouth", b.v[u], tris(mp[ff]), None, b.v[u][:, :2] * 20, np.tile([tag, 0.], (len(u), 1)), W=b.W[u], shapes={n: d[u] for n, d in shapes.items()}), b.v[u] - b.v[u].mean(0) + [0, 0, -.01]))
    # brows, beard, lashes: they move with the skin below them
    fz = H.lashes(b, p["look"].get("lash", 1.0)); mk = X.masks(b); raw = sk.raw; e = sk.eye; ax = np.abs(raw[:, 0]); y = raw[:, 1] - e[1]; bw = p["brow"]; by = bw["y"] + bw.get("arch", .004) * np.sin(np.clip((ax - .012) / .040, 0, 1) * np.pi * .8) - bw.get("tail", .10) * np.maximum(0, ax - .040); half = bw["h"] * np.interp(ax, [.008, .014, .035, .054, .058], [.3, 1, .9, .35, 0]); front = raw[:, 2] < e[2] + .03; brow = ss(1.25, .75, np.abs(y - by) / np.maximum(half, 1e-5)) * (ax > .0085) * (ax < .058) * front
    c.browf = lambda P, N: (lambda ax, y: ss(1.3, .55, np.abs(y - (bw["y"] + bw.get("arch", .004) * np.sin(np.clip((ax - .012) / .040, 0, 1) * np.pi * .8) - bw.get("tail", .10) * np.maximum(0, ax - .040))) / np.maximum(bw["h"] * np.interp(ax, [.008, .014, .035, .054, .058], [.3, 1, .9, .35, 0]), 1e-5)) * (ax > .0085) * (ax < .058) * (P[..., 2] < e[2] + .03))(np.abs(P[..., 0]), P[..., 1] - e[1])
    bd = lambda q, n: H.unit(np.stack([np.sign(q[..., 0]) * np.interp(np.abs(q[..., 0]), [.010, .018, .045], [.35, .9, 1.0]), np.interp(np.abs(q[..., 0]), [.010, .02, .036, .05], [1.2, .55, .10, -.45]), np.zeros_like(q[..., 0])], -1))
    dirs = lambda P_, n_: bd(P_, n_)
    if bw.get("bushy"): fz.append(H.fuzz(sk, sample_mask(sk, brow), rng, bw["bushy"], lambda q: .010, .0045, dirs, lift=.0016))
    beard = None
    if p.get("beard"):
        bs = p["beard"]
        def bm(P_):
            ax = np.abs(P_[..., 0]); y = P_[..., 1] - e[1]; z = P_[..., 2] - e[2]; ly = c.lip[1] - e[1]; jaw = ss(bs.get("top", .030), bs.get("top", .030) - .02, (y - ly) - np.interp(ax, [0, .03, .062, .075], [-.012, -.012, .022, .055])); jaw = jaw * ss(-.075, -.055, y - ly); must = ss(.004, .008, y - ly) * ss(.024 - (.003 if bs.get("must") else 0), .017, y - ly - .10 * ax * bool(bs.get("must"))) * ss(.036, .026, ax); jaw = np.maximum(jaw * ss(.0, .006, np.hypot(ax / 1.9, (y - ly)) - .009) * (0 if bs.get("must") else 1), must * (1.15 if bs.get("must") else 1)); return np.clip(jaw * ss(.095, .075, z), 0, 1)
        beard = bm; mv = bm(raw) * (np.interp(np.arange(len(raw)), [0, 1], [1, 1]))
        if bs.get("shell"): bv = np.zeros(len(b.v)); bv[sk.idx] = mv * (1 - np.clip(mk["lips"][sk.idx] * 1.8, 0, 1)); fz += E.beard(c, bv, bs["shell"])
        if bs.get("count"): fz.append(H.fuzz(sk, sample_mask(sk, mv * (1 - np.clip(mk["lips"][sk.idx] * 1.6, 0, 1))), rng, bs["count"], lambda q: bs["len"] * (1.0 if q[1] < c.lip[1] else .75), .0105, lambda q, n: np.array([np.sign(q[0]) * .35, -1.0, -.15]) if q[1] < c.lip[1] else np.array([np.sign(q[0]) * .9, -.8, -.1]), cols=(3, 4, 5), lift=.0030))
    fuzz = M.join("fuzz", fz); root = np.concatenate([m.root for m in fz]); near = nearest_skin(c, root); fuzz.shapes = {n: np.einsum("nk,nki->ni", near[1], d[near[0]]) for n, d in shapes.items()}; fuzz.W = np.einsum("nk,nkb->nb", near[1], b.W[near[0]])
    cloth = budget(cloth, 31500); eye = eyes(c); hairm = M.join("hair", hair); clothm = M.join("cloth", cloth); mouth = M.join("mouth", inner); print("  triangles near:", {m.name: len(m.t) for m in (skin, mouth, fuzz, eye, hairm, clothm)}, sum(len(m.t) for m in (skin, mouth, fuzz, eye, hairm, clothm)), f"{time.time() - t0:.0f} s", flush=True)
    hold = {m.name: m.col[:, 3].copy() for m in (hairm, fuzz)}; solidhair = [m for m in hair if m.uv2[0, 0] != 2.0][:1] + [m for m in hair if m.uv2[0, 0] != 2.0][1:]; (st_s, st_c), (si_s, si_c) = occlusion(c, [skin, clothm], [skin, clothm] + solidhair, 26 if FAST else 48, [(c.M0, 0.0), (c.M1, 1.0)]); hd = c.sum(HANDS + ["farmL", "farmR", "farmtL", "farmtR"])[skin.vid][:, None]; skin.col = np.c_[si_s * (1 - hd) + np.maximum(st_s, si_s) * hd, skin.col[:, 3]]
    _, wi = np.unique(np.round(clothm.v / 2e-5).astype(np.int64), axis=0, return_inverse=True); wi = wi.ravel(); nb = M.neighbours(wi[clothm.t], wi.max() + 1); cnt = np.bincount(wi)[:, None]
    def calm(x):
        q = np.stack([np.bincount(wi, x[:, k]) for k in range(3)], 1) / cnt
        for _ in range(4): q = q + (nb @ q - q) * .5
        return (.16 + .84 * q)[wi]
    st_c, si_c = calm(st_c), calm(si_c); clothm.col = np.c_[st_c, clothm.col[:, 3]]; clothm.uv2[:, 1] = np.clip((si_c[:, 2] + .06) / (st_c[:, 2] + .06), .05, 1.6); occlusion(c, [eye, mouth], [skin], 40); rc = hairm.col[:, 0:3].copy(); hs = Mesh("x", hairm.v, hairm.t, unit(hairm.n), None, None, None, hairm.W); occlusion(c, [hs], [skin, clothm], 20); hairm.col[:, :3] = hs.col[:, :3] * rc
    print(f"  light {time.time() - t0:.0f} s", flush=True)
    far = [far_copy([Mesh("skin", skin.v, skin.t, skin.n, skin.uv, skin.uv2, skin.col, skin.W, shapes={n: skin.shapes[n] for n in ("jaw", "blinkL", "blinkR", "smile")}, weld=skin.weld)], 3000, "skin"), far_cloth(cloth, 3700), far_copy([hairm], 1300, "hair")]
    far[1].shapes = {"sit": far[1].shapes["sit"]}
    M.write_glb(f"{OUT}/{p['id']}.glb", b, [("face", [skin, mouth, fuzz]), ("eyes", [eye]), ("body", [clothm]), ("hair", [hairm] + ([M.join("lens", lens)] if lens else [])), ("far_face", [far[0]]), ("far_body", [far[1]]), ("far_hair", [far[2]])])
    print("  far:", [len(m.t) for m in far], os.path.getsize(f"{OUT}/{p['id']}.glb") // 1024, "KB", f"{time.time() - t0:.0f} s", flush=True)
    paint(c, sk, p, f, uv, area, line, beard, rng, bd); print(f"  done in {time.time() - t0:.0f} s", flush=True)


def sample_mask(sk, m): return m
def nearest_skin(c, pts):
    t = tris(c.f); I, Q = [], []
    for p in pts: q, _, i, _ = c.tree.find_nearest(Vector(p)); a, b_, e = c.b.v[t[i]]; A = np.stack([b_ - a, e - a], 1); x = np.linalg.lstsq(A, np.array(q) - a, rcond=None)[0]; k = np.clip(np.array([1 - x.sum(), *x]), 0, 1); I.append(t[i]); Q.append(k / k.sum())
    return np.array(I), np.array(Q)


def paint(c, sk, p, f, uv, area, line, beard, rng, bd):
    b = c.b; P = X.Paint(b, f, uv, area, p["age"]); P.lip_y = c.lip[1] - sk.eye[1]; P.tiplen, P.tiprad = {}, {}
    for x in "LR":
        for i in range(1, 6): w = b.W[:, IDX[f"f{i}3{x}"]] > .6; o = c.P(f"f{i}3{x}"); a = unit(o - c.P(f"f{i}2{x}")); d = b.v[w] - o; h = d @ a; P.tiplen[f"{i}{x}"] = h.max(); P.tiprad[f"{i}{x}"] = np.percentile(np.linalg.norm(d - np.outer(h, a), axis=1), 70)
    d = P.P - sk.c; az = np.degrees(np.arctan2(d[..., 0], -d[..., 2])); hm = ss(-.004, .010, P.P[..., 1] - sk.eye[1] - line(az) + .003 * X.noise3(P.P, .006, 4, 2)) * (P.inner["head"] | P.inner["body"])
    bw = p["brow"]; m = c.browf(sk.raw, None); pts, nn = sk.scatter(np.maximum(m, 0), bw.get("n", 520), rng, on="raw"); dr = bd(pts, nn); dr = unit(dr + rng.normal(0, .20, dr.shape)); dr = unit(dr - nn * np.einsum("ij,ij->i", dr, nn)[:, None]); st = [(q, e, rng.uniform(.005, .009), rng.uniform(1.0, 1.7), rng.uniform(.55, .95)) for q, e in zip(pts, dr)]
    s_ = P.strokes(st, None); s_ = np.maximum(s_, .38 * X.nd.gaussian_filter(c.browf(P.P, None) * P.inner["head"], 3)); C_, R, h = X.skin(P, p["look"], hm, s_, None if beard is None else beard(P.P) * P.inner["head"] * (1 - np.clip(P.m["lips"] * 1.5, 0, 1)))
    im = np.concatenate([X.srgb(P.fill(C_)), P.fill(R)[..., None]], -1); X.Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(f"{OUT}/{p['id']}_skin.png"); X.Image.fromarray(((X.relief(P, h) * .5 + .5) * 255 + .5).astype(np.uint8), "RGB").save(f"{OUT}/{p['id']}_relief.png")


IMP = """[remap]

importer="%s"
type="%s"

[params]

"""
def imports():
    """How Godot should store the pictures: packed for the graphics card, with smaller copies for a distance."""
    pic = lambda q, n, extra="": IMP % ("texture", "CompressedTexture2D") + f"compress/mode={q}\ncompress/high_quality=true\ncompress/normal_map={n}\nmipmaps/generate=true\nprocess/fix_alpha_border=true\ndetect_3d/compress_to=0\n" + extra
    todo = {"hair.png": pic(2, 2), "lash.png": pic(2, 2), "pores.png": pic(2, 2), "cloth.png": IMP % ("2d_array_texture", "CompressedTexture2DArray") + "compress/mode=2\ncompress/high_quality=true\nmipmaps/generate=true\nslices/horizontal=1\nslices/vertical=4\n"}
    for p in C.CAST: todo[p["id"] + "_skin.png"] = pic(2, 2); todo[p["id"] + "_relief.png"] = pic(2, 1)
    for f, t in todo.items():
        q = f"{OUT}/{f}.import"
        if os.path.exists(f"{OUT}/{f}") and not os.path.exists(q): open(q, "w").write(t)


def shared(): X.hair_picture(f"{OUT}/hair.png"); X.lash_picture(f"{OUT}/lash.png"); X.cloth_pictures(OUT); X.skin_detail(f"{OUT}/pores.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); bpy.ops.wm.read_factory_settings(use_empty=True); a = [x for x in sys.argv[1:] if not x.startswith("--")]; want = a[0].split(",") if a else [p["id"] for p in C.CAST]; src = B.Source()
    if "--shared" in sys.argv or not a: shared()
    if "--shared" not in sys.argv:
        for p in C.CAST:
            if p["id"] in want: build(src, p)
    imports()
