"""Second half of the wardrobe for tools/make_people.py: hair as a closed shape with strands on top, short beards, shoes, high visibility vests.

Hair seen from the next desk is a shape first and strands second, so every style is a closed volume over the skull (uv2.x = 4 tells the shader to draw
strands on it: uv.x runs across them in metres, uv.y along them) with thin ribbons that only break up its outline.
"""
import copy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import make_people_mesh as M, make_people_cloth as K, make_people_hair as H
from make_people_mesh import IDX, NAMES, Mesh

unit, ss = H.unit, H.ss


def _solid(v, t, s, along, tone=1.0, open_=None, edge=None, name="hair", bone="head", weld=None):
    v = np.asarray(v, float); m = Mesh(name, v, t, None, np.c_[s, along], np.c_[np.full(len(v), 4.0), np.ones(len(v)) if edge is None else edge], np.c_[np.tile((np.ones(len(v)) if open_ is None else open_)[:, None], (1, 3)), np.full(len(v), tone)], bone=bone, weld=weld); m.root = v; return m


class Over:
    """The skull with its hair on: ribbons are combed over this."""
    def __init__(s, sk, lift):
        s.__dict__.update(sk.__dict__); s.v = sk.v + sk.n * lift[:, None]; s.n = M.normals(s.v, s.t); s.tree = BVHTree.FromPolygons(s.v.tolist(), s.t.tolist())
    az_el, near, scatter = H.Skull.az_el, H.Skull.near, H.Skull.scatter


def shape(sk, line, thick, across, taper=.028, tone=1.0, name="hair"):
    """A closed volume over everything above the hairline. thick(az, el, p) in metres, across(p) = coordinate across the strands."""
    az, el = sk.az_el(sk.v); h = sk.v[:, 1] - sk.eye[1] - line(az); W = np.zeros((len(sk.v), len(NAMES))); W[:, IDX["head"]] = 1
    p = K.Piece(sk.v, W, sk.f.tolist()).cut(-h, lambda q: True); p = K.subdivide(p); v = p.v; t = p.tri(); az, el = sk.az_el(v); h = np.maximum(v[:, 1] - sk.eye[1] - line(az), 0)
    base = np.array([sk.near(q)[0] for q in v]); n = np.array([sk.near(q)[1] for q in v]); n = unit(M.smooth(n, p.A(), 4)); k = np.sin(np.clip(h / taper, 0, 1) * np.pi / 2) ** .8; T = thick(az, el, v)
    out = base + n * (.0010 + (T * k))[:, None]; r = _solid(out, t, across(out), out[:, 1] * -1, tone, .55 + .45 * k, np.clip(h / .010, 0, 1), name)
    if (np.einsum("ij,ij->i", M.normals(out, t), n) > 0).mean() < .5: r.t = r.t[:, ::-1]
    r.n = M.normals(out, r.t); a2, e2 = sk.az_el(sk.v); h2 = np.maximum(sk.v[:, 1] - sk.eye[1] - line(a2), 0); return r, Over(sk, .001 + thick(a2, e2, sk.v) * np.sin(np.clip(h2 / taper, 0, 1) * np.pi / 2) ** .8)


def _top(sk): return sk.v[:, 1].max()


def parted(sk, line, rng, part=-30, top=.016, side=.006, count=170, length=.05, strands=True):
    """A man's side parting: combed over from one side, sides back and down."""
    px = np.sin(np.radians(part)) * .075; ty = _top(sk)
    def thick(az, el, v):
        u = ss(25, 55, el); front = ss(75, 20, np.abs(az)); groove = 1 - .75 * np.exp(-((v[:, 0] - sk.c[0] - px) / .006) ** 2) * (v[:, 1] > sk.eye[1] + .05) * (v[:, 2] < sk.c[2] + .02); lump = .9 + .10 * np.sin(across(v) * 210) + .06 * np.sin(across(v) * 90 + 1); return (side + (top - side) * u + .006 * front * u) * groove * lump
    across = lambda v: v[:, 2] + 1.15 * (v[:, 1] - ty)
    m, ov = shape(sk, line, thick, across); out = [m]
    if strands:
        L = H.Locks(); mask = H.scalp_mask(sk, line, .004, sk.v); P, N = ov.scatter(np.maximum(mask, 0), count, rng); az, el = sk.az_el(P)
        for r in np.argsort(P[:, 1]):
            p, n = P[r], N[r]; a, e = az[r], el[r]; u = ss(28, 48, e); front = ss(70, 20, abs(a)); over = 1.0 if (p[0] - sk.c[0]) > px else -1.0
            dr = lambda q, m_, t: np.array([over * 1.0, .1, .55 - .45 * front]) * u + np.array([0, -.62, .85]) * (1 - u)
            path, nn = H.comb(ov, p, n, dr, length * (.6 + .5 * u) * rng.uniform(.8, 1.15), 6, lambda t: .0008 + .0016 * np.sin(np.pi * t) * u, .0002 * (r % 5), rng=rng, wob=.06, line=line); L.ribbon(path, nn, np.array([.7, 1, 1, .95, .7, .4]) * rng.uniform(.010, .016), rng.integers(0, 6), rng.random(), rng.uniform(.85, 1.15), ao0=.8, cup=.05)
        out.append(L.mesh())
    return out


def crop(sk, line, rng, height=.0055, layers=6):
    """Very short hair: thin layers with tight curls in them (uv2.x = 2), thinning out towards the edge."""
    W = np.zeros((len(sk.raw), len(NAMES))); W[:, IDX["head"]] = 1; az, el = sk.az_el(sk.raw); h = sk.raw[:, 1] - sk.eye[1] - line(az); p = K.subdivide(K.Piece(sk.raw, W, sk.f.tolist()).cut(-h - .004, lambda q: True)); v0 = p.v; t = p.tri(); N = M.normals(v0, t); c = np.array([sk.near(q, sk.skin)[0] for q in v0]); n = np.array([sk.near(q, sk.skin)[1] for q in v0]); n = unit(M.smooth(n, p.A(), 2))
    if np.einsum("ij,ij->i", N, n).mean() < 0: t = t[:, ::-1]
    az, el = sk.az_el(v0); h = np.maximum(v0[:, 1] - sk.eye[1] - line(az) + .004, 0); side = ss(45, 85, np.abs(az)); a = np.clip(ss(0, .007, h) * (1 - side) + ss(0, .040, h) ** .7 * side, 0, 1); out = []
    dd = unit(v0 - sk.c); rh = 2 * .095 * np.sin(np.arccos(np.clip(dd[:, 1], -1, 1)) / 2); hz = np.maximum(np.hypot(dd[:, 0], dd[:, 2]), 1e-6); uv = np.c_[dd[:, 0] / hz * rh, dd[:, 2] / hz * rh] + .5
    for k in range(layers): q = (k + .4) / layers; v = c + n * (.0006 + height * q * (.35 + .65 * a))[:, None]; m = Mesh("hair", v, t, n, uv, np.c_[np.full(len(v), 2.0), np.full(len(v), q)], np.c_[np.full((len(v), 3), .5 + .5 * q), a], bone="head"); m.root = v; out.append(m)
    return out


def swept(sk, line, rng, top=.022, side=.011, count=200, length=.07):
    """Short, full hair brushed back from the face, a little over the ears."""
    ty = _top(sk)
    def across(v): x = v[:, 0] - sk.c[0]; return x + np.clip(x / .06, -1, 1) * (ty - v[:, 1]) * .8 - np.clip(x / .06, -1, 1) * .25 * (v[:, 2] - sk.c[2])
    def thick(az, el, v): u = ss(5, 60, el); f = np.exp(-(((np.abs(az) - 14) / 26) ** 2)) * ss(35, 55, el); s_ = across(v); return (side + (top - side) * u + .006 * f) * (.92 + .08 * np.sin(s_ * 170 + 1.2 * np.sin(v[:, 2] * 60)) + .05 * np.sin(s_ * 71))
    m, ov = shape(sk, line, thick, across, taper=.022); L = H.Locks(); mask = H.scalp_mask(sk, line, .004, sk.v); P, N = ov.scatter(np.maximum(mask, 0), count, rng); az, el = sk.az_el(P)
    for r in np.argsort(P[:, 1]):
        p, n = P[r], N[r]; s0 = np.sign(p[0] - sk.c[0]) or 1; u = ss(20, 60, el[r]); dr = lambda q, m_, t: np.array([s0 * .25, -.15, 1.0]) * u + np.array([0, -.75, .55]) * (1 - u)
        path, nn = H.comb(ov, p, n, dr, length * rng.uniform(.7, 1.15), 7, lambda t: .0008 + .003 * np.sin(np.pi * t) * u, .0002 * (r % 5), rng=rng, wob=.12, line=line); L.ribbon(path, nn, np.array([.6, 1, 1, 1, .9, .7, .35]) * rng.uniform(.011, .017), rng.integers(0, 6), rng.random(), rng.uniform(.85, 1.15), ao0=.8, cup=.06)
    return [m, L.mesh()]


def back(sk, line, rng, knot=(-.022, .012), thick_=.007, count=170, tail=0.0, bun=True):
    """Drawn back into a low bun, or a ponytail when tail (metres) is given. knot: height above the middle of the skull, distance from it."""
    kp = sk.near(sk.c + np.array([0, knot[0], .3]))[0] + np.array([0, .002, knot[1]]); ax = unit(kp - sk.c); xa = unit(np.cross([0, 1, 0], ax)); ya = np.cross(ax, xa)
    def ang(v): d = v - sk.c; return np.arctan2(d @ xa, d @ ya)
    across = lambda v: ang(v) * .085
    def thick(az, el, v): return (thick_ + .004 * ss(30, 70, el)) * (.94 + .06 * np.sin(ang(v) * 23) + .04 * np.sin(ang(v) * 9 + 2))
    m, ov = shape(sk, line, thick, across, taper=.020)
    # the seam of the angle lies under the knot, at the nape: triangles across it get their own corners
    a = ang(m.v); q = a[m.t]; bad = np.nonzero(np.ptp(q, axis=1) > np.pi)[0]; extra = []; cols = []
    for f in bad:
        for j in range(3):
            i = m.t[f, j]
            if a[i] < 0: extra.append(i); m.t[f, j] = len(m.v) + len(extra) - 1
    if extra:
        e = np.array(extra); m.v = np.r_[m.v, m.v[e]]; m.n = np.r_[m.n, m.n[e]]; uv = m.uv[e].copy(); uv[:, 0] += 2 * np.pi * .085; m.uv = np.r_[m.uv, uv]; m.uv2 = np.r_[m.uv2, m.uv2[e]]; m.col = np.r_[m.col, m.col[e]]; m.W = np.r_[m.W, m.W[e]]; m.root = m.v
    d = np.linalg.norm(m.v - kp, axis=1); m.uv[:, 1] = d; out = [m]; L = H.Locks(); mask = H.scalp_mask(sk, line, .004, sk.v); P, N = ov.scatter(np.maximum(mask, 0), count, rng)
    for r in np.argsort(np.linalg.norm(P - kp, axis=1)):
        p, n = P[r], N[r]; ln = min(np.linalg.norm(p - kp) * 1.05, .20); path, nn = H.comb(ov, p, n, lambda q, m_, t: unit(kp - q) + np.array([0, .12 * (1 - t), 0]), ln, 8, lambda t: .0006 + .0010 * np.sin(np.pi * t), .0002 * (r % 5), rng=rng, wob=.02, line=line); L.ribbon(path, nn, np.array([.5, .9, 1, 1, .9, .8, .6, .4]) * rng.uniform(.010, .016), rng.integers(0, 5), rng.random(), rng.uniform(.88, 1.12), ao0=.85, cup=.05)
    if bun and not tail:
        # a coil: a thick rope wound one and a half times, plus a filled middle
        pts, rad = [], []
        for t in np.linspace(0, 1, 46): an = t * 2 * np.pi * 1.55 + .5; R = .027 * (1 - .72 * t ** 1.4); pts.append(kp + xa * np.cos(an) * R + ya * np.sin(an) * R * .95 + ax * (.004 + .017 * t)); rad.append(.0125 * min(1, .55 + t * 6, (1 - t) * 8 + .5))
        out.append(rope(np.array(pts), np.array(rad), 12, twist=3.0)); out.append(ball(kp + ax * .006, .030, (xa, ya, ax), (.96, .92, .55)))
    if tail:
        c0 = kp + ax * .004; path = np.array([c0, c0 + ax * .030 + [0, .008, 0], c0 + ax * .052 + [0, -.022, 0], c0 + ax * .050 + [0, -.022 - tail * .40, 0], c0 + ax * .030 + [0, -.022 - tail * .78, 0], c0 + ax * .022 + [0, -.022 - tail, 0]])
        from scipy.interpolate import CubicSpline
        g = np.linspace(0, 1, 24); q = CubicSpline(np.linspace(0, 1, 6), path)(g); rd = np.interp(g, [0, .06, .2, .5, .8, 1], [.008, .011, .019, .021, .015, .003]); out.append(rope(q, rd, 14, twist=.5, flat=.8))
        out.append(_band(q[1], unit(q[2] - q[0]), .0125))
        for k in range(46):
            a0 = rng.random() * 6.283; i0 = rng.integers(1, 8); n = rng.integers(10, 15); j = np.clip(np.arange(i0, i0 + n), 0, 23); T_ = unit(np.gradient(q, axis=0))[j]; X_ = unit(np.cross(T_, [1, 0, 0.0])); Y_ = np.cross(T_, X_); nr = unit(np.cos(a0) * X_ + np.sin(a0) * Y_ * .8); L.ribbon(q[j] + nr * (rd[j] + .0012)[:, None], nr, .011, rng.integers(0, 6), rng.random(), rng.uniform(.85, 1.15), ao0=.9)
    for k in range(14):       # a few hairs that got away, at the temples and the neck
        s0 = 1 if k % 2 else -1; a = rng.choice([rng.uniform(62, 78), rng.uniform(150, 178)]); y = line(a) + .004; d = np.array([np.sin(np.radians(a)) * s0, 0, -np.cos(np.radians(a))]); p, n, _ = sk.near(sk.c + d * .2 + [0, y - .025, 0]); front = a < 100
        path, nn = H.comb(sk, p, n, lambda q, m_, t: np.array([0, -.9, .35]) if front else np.array([s0 * .2, .5, .6]), rng.uniform(.03, .05) if front else .025, 6, lambda t: .0015 + .005 * t, .0008, gravity=.6, rng=rng, wob=.3, stick=.6); L.ribbon(path, nn, .005, 6, rng.random(), 1.0, ao0=.8)
    out.append(L.mesh()); return out


def rope(path, rad, seg, twist=0.0, flat=1.0, tone=1.0):
    """A thick lock of hair along a path."""
    k = len(path); T = unit(np.gradient(path, axis=0)); x = unit(np.cross(T[0], [0.3, 1, .1])); v, s, al = [], [], np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]; ln = []
    for i in range(k):
        x = unit(x - T[i] * (x @ T[i])); y = np.cross(T[i], x); an = np.arange(seg + 1) * 2 * np.pi / seg; rr = rad[i] * (1 + .07 * np.sin(an * 3 + i * .15 * twist) + .05 * np.sin(an * 5 + 1)); v.append(path[i] + np.outer(np.cos(an) * rr, x) + np.outer(np.sin(an) * rr * flat, y)); s.append(an * .016 + twist * al[i] * .3); ln.append(np.full(seg + 1, al[i]))
    v = np.concatenate(v); g = seg + 1; t = []
    for i in range(k - 1):
        for j in range(seg): a = i * g + j; t += [[a, a + g, a + g + 1], [a, a + g + 1, a + 1]]
    weld = np.concatenate([np.r_[np.arange(seg), 0] + i * seg for i in range(k)]); m = _solid(v, np.array(t), np.concatenate(s), np.concatenate(ln), tone, weld=weld); c = np.repeat(path, g, 0)
    if np.einsum("ij,ij->i", m.n, v - c).mean() < 0: m.t = m.t[:, ::-1]; m.n = -m.n
    return m


def ball(c, r, ax, sc):
    n, k = 16, 10; v, s, al = [], [], []
    for i in range(k + 1):
        for j in range(n + 1): a = np.pi * i / k; b = 2 * np.pi * j / n; v.append(c + r * (ax[0] * np.sin(a) * np.cos(b) * sc[0] + ax[1] * np.sin(a) * np.sin(b) * sc[1] + ax[2] * np.cos(a) * sc[2])); s.append(b * .02); al.append(a * r)
    t = [];  g = n + 1
    for i in range(k):
        for j in range(n): a = i * g + j; t += [[a, a + g, a + g + 1], [a, a + g + 1, a + 1]]
    m = _solid(np.array(v), np.array(t), np.array(s), np.array(al), .9); m.n = unit((np.array(v) - c) / 1.0); ff = np.cross(m.v[m.t[:, 1]] - m.v[m.t[:, 0]], m.v[m.t[:, 2]] - m.v[m.t[:, 0]])
    if np.einsum("ij,ij->i", ff, m.n[m.t[:, 0]]).mean() < 0: m.t = m.t[:, ::-1]
    return m


def _band(c, ax, r): x = unit(np.cross(ax, [1, 0, .2])); y = np.cross(ax, x); an = np.linspace(0, 2 * np.pi, 15); return rope(c + np.outer(np.cos(an), x) * r + np.outer(np.sin(an), y) * r, np.full(15, .0028), 6, tone=.35)


def bob(sk, line, rng, end=-.112, count=150, part=-.020):
    """Chin length hair from a parting, falling straight and turning in a little at the ends."""
    cy = sk.eye[1] + .030; yend = sk.eye[1] + end; zc = sk.c[2] + .012; nu, nv, nf = 23, 10, 9; ears = .010; f0 = line(0); out = []; L = H.Locks(); wide = np.abs(sk.v[:, 0]).max()
    def col(sd, u):
        """One strand path: up and over from the parting, then down."""
        P = []; k = min(u / .5, 1.0); a = np.radians(90 + 90 * max(0.0, (u - .5) / .5)); z0 = (sk.eye[2] + .010) * (1 - k) + zc * k; z1 = (sk.eye[2] + .040) * (1 - k ** .8) + zc * k ** .8; T = .003 + .011 * ss(0, .12, u); mx = 0.0
        for i in range(nv):
            th = np.radians(94) * i / (nv - 1); s_ = np.sin(th); z = z0 + (z1 - z0) * min(1, s_ * 1.0); o = np.array([part * (1 - s_) , cy, z]); d = np.array([sd * np.sin(a) * s_, np.cos(th), -np.cos(a) * s_]); h = sk.tree.ray_cast(Vector(o), Vector(unit(d)))
            r = h[3] if h[0] is not None else .09; q = o + unit(d) * (r + T * (.55 + .45 * s_) * (1 - .6 * np.exp(-(th / .16) ** 2))); P.append(q)
        q = P[-1].copy(); hz = unit(np.array([sd * np.sin(a), 0, -np.cos(a)]))
        for i in range(1, nf + 1):
            t = i / nf; y = q[1] + (yend - q[1]) * t; tuck = -.016 * t ** 2.2 + .004 * np.sin(np.pi * t); p = np.array([q[0], y, q[2]]) + hz * tuck; h = sk.tree.ray_cast(Vector((0, y, zc if u >= .5 else q[2])), Vector(hz)); r = h[3] if h[0] is not None else 0; P.append(p)
        return np.array(P)
    for sd in (-1, 1):
        us = np.linspace(0, 1, nu); G = np.array([col(sd, u) for u in us]); G[0] = G[0] * .999; inn = G[0].copy(); hz = np.array([sd, 0, 0]); fall = ss(cy + .02, cy - .03, inn[:, 1]); inn = inn - hz * (.012 * fall)[:, None] + np.array([0, 0, .012]) * fall[:, None]; G = np.concatenate([inn[None], G]); lo = G[:, -1:] * 1.0; ctr = np.array([0, 0, zc]); inw = ctr - lo; inw[..., 1] = 0; G = np.concatenate([G, lo + unit(inw) * .012 + [0, .004, 0]], 1); n_u, n_v = G.shape[:2]
        G = G + 0; wv = 1 + 0 * G[..., :1]; s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(G[:, nv + 2], axis=0), axis=1))]; al = np.concatenate([np.zeros((n_u, 1)), np.cumsum(np.linalg.norm(np.diff(G, axis=1), axis=2), axis=1)], 1); t = []
        c = G.copy(); c[..., 0] = 0; c[..., 2] = zc; o = unit(G - c); G = G + o * (.0016 * np.sin(s * 330 + sd) * ss(0, .05, al.T).T)[..., None] if False else G + o * ((.0014 * np.sin(s * 330 + sd))[:, None] * ss(.02, .08, al))[..., None]
        for i in range(n_u - 1):
            for j in range(n_v - 1): a = i * n_v + j; t += [[a, a + n_v, a + n_v + 1], [a, a + n_v + 1, a + 1]]
        m = _solid(G.reshape(-1, 3), np.array(t), np.repeat(s, n_v) + (.5 if sd > 0 else 0), al.ravel(), 1.0)
        if np.einsum("ij,ij->i", m.n, o.reshape(-1, 3)).mean() < 0: m.t = m.t[:, ::-1]; m.n = -m.n
        out.append(m)
        from scipy.interpolate import interp1d
        F = interp1d(np.linspace(0, 1, nu), G[1:, :-1], axis=0)
        for k in range(count // 2):
            u = rng.random() ** .85 * .99; pt = F(u); c = pt.copy(); c[:, 0] = 0; c[:, 2] = zc; nr = unit(pt - c); j0 = rng.integers(0, 7); q = pt[j0:] + nr[j0:] * (.0010 + .0006 * (k % 4)); ex = rng.uniform(-.010, .009); q[-1] = q[-1] + [0, ex, 0]
            if len(q) > 11: q = q[:: 1]
            w = np.interp(np.linspace(0, 1, len(q)), [0, .2, .8, 1], [.5, 1, 1, .55]) * rng.uniform(.009, .015); L.ribbon(q, nr[j0:], w, rng.integers(0, 6), rng.random(), rng.uniform(.85, 1.15), ao0=.85, cup=.05)
    out.append(shape(sk, line, lambda a, e, q: np.full(len(q), .0012), lambda q: q[:, 2] + 1.15 * (q[:, 1] - _top(sk)), tone=.8)[0]); out.append(L.mesh()); return out


def beard(c, vid_mask, height, layers=6, name="fuzz", shapes=None):
    """A short full beard or moustache: thin layers over the skin that fade out at the edge. vid_mask: 0..1 per vertex of the body."""
    f = c.f; keep = vid_mask[f].max(1) > .04; q = f[keep]; u = np.unique(q); mp = np.full(len(c.b.v), -1); mp[u] = np.arange(len(u)); t0 = M.tris(mp[q]); N = M.normals(c.b.v, M.tris(f))[u]; v0 = c.b.v[u]; a = vid_mask[u]; out = []; rh = np.c_[v0[:, 0] + v0[:, 2] * .7 * np.sign(v0[:, 0]), v0[:, 1]] + .5
    for k in range(layers):
        h = (k + .35) / layers; v = v0 + N * (height * h * (.25 + .75 * a))[:, None] + np.array([0, -1, -.1]) * (height * .5 * h * h * a)[:, None]
        m = Mesh(name, v, t0, N, rh, np.c_[np.full(len(v), 2.0), np.clip(1.02 - (1 - h) * 1.0 + (1 - a) * .75, 0, 1.2) if False else np.full(len(v), h)], np.c_[np.full((len(v), 3), .55 + .45 * h), a], bone="head"); m.root = v0; m.W = c.b.W[u]; m.vid = u; out.append(m)
    return out


# ------------------------------------------------------------------ shoes
def shoe(c, x, tag, tagsole, boot=0.0, Mesh=Mesh):
    """A plain shoe from heel to toe: sections over a sole. boot: extra height of the shaft."""
    b = c.b; fs = b.W[:13380][:, [IDX["foot" + x], IDX["toes" + x]]].sum(1); V = b.v[:13380][fs > .6]; low = V[V[:, 1] < .05]; ank = c.P("foot" + x); heel = low[low[:, 2] > np.percentile(low[:, 2], 90)].mean(0); toe = low[low[:, 2] < np.percentile(low[:, 2], 8)].mean(0); d = unit((toe - heel) * [1, 0, 1]); sd = np.array([-d[2], 0, d[0]]); al = (low - heel) @ d; L0, L1 = al.min() - .012, al.max() + .020; ln = L1 - L0; mid = np.median((low - heel) @ sd); wd = np.ptp((low - heel) @ sd) * .5 + .004
    O = heel * [1, 0, 1] + d * L0 + sd * mid; ns, na = 25, 17; so = .022; t = (np.linspace(0, 1, ns) ** .9); g = np.linspace(0, 1, ns)
    w = wd * np.interp(g, [0, .03, .08, .2, .38, .55, .70, .82, .91, .97, 1], [.30, .50, .64, .70, .70, .84, 1.0, .97, .80, .50, .18]); h = np.interp(g, [0, .04, .12, .30, .42, .55, .70, .85, .95, 1], [.050, .070, .074, .080, .074, .056, .043, .034, .026, .012]) + boot * ss(.42, .30, g); bend = sd * 0; in_ = (1 if x == "L" else -1); cur = in_ * .006 * np.sin(np.pi * np.clip((g - .35) / .65, 0, 1)) ; P = []
    for i in range(ns):
        an = np.linspace(0, np.pi, na); cx, sy = np.cos(an), np.sin(an); ex = np.interp(g[i], [0, .35, .7, 1], [.75, .85, .62, .62]); r = np.sign(cx) * np.abs(cx) ** ex * w[i] * (1 - .34 * sy ** 2 * ss(.62, .38, g[i])); P.append(O + d * (ln * g[i]) + np.outer(r + cur[i], sd) + np.outer(so - .004 + sy ** (.62 + .3 * ss(.5, .8, g[i])) * h[i], [0, 1.0, 0]))
    G = np.array(P); tr = []
    for i in range(ns - 1):
        for j in range(na - 1): a = i * na + j; tr += [[a, a + na, a + na + 1], [a, a + na + 1, a + 1]]
    v = G.reshape(-1, 3); gg = np.repeat(g, na); aa = np.tile(np.linspace(0, np.pi, na), ns)
    for e, i0 in ((0, 0), (ns - 1, (ns - 1) * na)): v = np.r_[v, [G[e].mean(0)]]; q = len(v) - 1; tr += [[q, i0 + j, i0 + j + 1] for j in range(na - 1)] if e == 0 else [[q, i0 + j + 1, i0 + j] for j in range(na - 1)]
    out = []; ball_ = ln * .70 + L0; tw = lambda P_: ss(.60, .74, ((P_ - O) @ d) / ln)
    def finish(v, tr, slot, up=None): W = np.zeros((len(v), len(NAMES))); k = tw(v); W[:, IDX["foot" + x]] = 1 - k; W[:, IDX["toes" + x]] = k; m = Mesh("cloth", v, np.array(tr), None, np.c_[(v - O) @ d, (v - O) @ sd + v[:, 1]], np.tile([slot, 0.], (len(v), 1)), W=W); ctr = O + np.outer((v - O) @ d, d) + [0, .03, 0]; m.t = m.t[:, ::-1] if np.einsum("ij,ij->i", m.n, v - ctr).mean() < 0 else m.t; m.n = M.normals(m.v, m.t); return m
    out.append(finish(v, tr, tag))
    # laces: five short bars over the instep
    for k in range(5):
        u = .46 + .045 * k; i = u * (ns - 1); i0 = int(i); q = G[i0] * (1 - i + i0) + G[i0 + 1] * (i - i0); a = q[na // 2 - 3]; b_ = q[na // 2 + 3]; m0 = q[na // 2] + [0, .0022, 0]; rp = np.array([a, (a + m0) / 2 + [0, .0012, 0], m0, (b_ + m0) / 2 + [0, .0012, 0], b_]); r = .0017; vv = []
        for z in rp: vv += [z + d * r, z + [0, r * 1.6, 0], z - d * r]
        tt = []
        for z in range(4): a_ = z * 3; tt += [[a_, a_ + 3, a_ + 4], [a_, a_ + 4, a_ + 1], [a_ + 1, a_ + 4, a_ + 5], [a_ + 1, a_ + 5, a_ + 2]]
        m = finish(np.array(vv), tt, tag if boot else tagsole); m.n = np.tile([0, 1.0, 0], (len(m.v), 1)); out.append(m)
    # the sole
    ring = np.concatenate([G[:, 0], G[::-1, -1]]); ring = ring * [1, 0, 1]; cen = O + np.outer((ring - O) @ d, d); of = unit(ring - cen + d * np.r_[np.where(g < .05, -1, np.where(g > .95, 1, 0)), np.where(g[::-1] < .05, -1, np.where(g[::-1] > .95, 1, 0))][:, None] * .02); u = np.r_[g, g[::-1]]; lift = .010 * ss(.86, 1.0, u); arch = .006 * ss(.28, .36, u) * ss(.60, .50, u); k = len(ring); rows = [ring + of * o + np.outer(y + lift * w_ + arch * a_, [0, 1, 0]) for o, y, w_, a_ in ((-.004, so + .003, .3, 0), (.0025, so + .002, .3, 0), (.0035, so - .006, .5, 0), (.002, .0015, 1, 1), (-.006, 0.0, 1, 1))]; r = np.stack(rows, 1).reshape(-1, 3); tt = []
    for i in range(k):
        j = (i + 1) % k
        for q in range(4): a = i * 5 + q; b_ = j * 5 + q; tt += [[a, b_, b_ + 1], [a, b_ + 1, a + 1]]
    for i in range(1, ns - 1): a, b_ = i * 5 + 4, (k - 1 - i) * 5 + 4; a2, b2 = a + 5, b_ - 5; tt += [[a, a2, b2], [a, b2, b_]]
    out.append(finish(r, tt, tagsole)); return out


def sock(c, x, slot):
    """What shows between shoe and trousers when somebody sits."""
    a = c.P("foot" + x); k = c.P("shin" + x); ax = unit(k - a); X_ = unit(np.cross(ax, [0, 0, 1.0])); Y_ = np.cross(ax, X_); rows = []; hs = np.linspace(-.02, .16, 7); n = 14
    for h in hs:
        o = a + ax * h
        for j in range(n): q = X_ * np.cos(2 * np.pi * j / n) + Y_ * np.sin(2 * np.pi * j / n); r = c.tree.ray_cast(Vector(o + q * .12), Vector(-q)); rows.append(o + q * ((.12 - r[3]) if r[0] is not None and .02 < .12 - r[3] < .09 else .036) + q * .0022)
    v = np.array(rows); t = []
    for i in range(6):
        for j in range(n): e = (j + 1) % n; t += [[i * n + j, (i + 1) * n + j, (i + 1) * n + e], [i * n + j, (i + 1) * n + e, i * n + e]]
    W = np.zeros((len(v), len(NAMES))); w = ss(.02, .06, (v - a) @ ax); W[:, IDX["shin" + x]] = w; W[:, IDX["foot" + x]] = 1 - w; m = Mesh("cloth", v, np.array(t), None, np.c_[np.tile(np.arange(n) * .016, 7), v[:, 1]], np.tile([slot, 0.], (len(v), 1)), W=W)
    if np.einsum("ij,ij->i", m.n, v - a - np.outer((v - a) @ ax, ax)).mean() < 0: m.t = m.t[:, ::-1]; m.n = -m.n
    return [m]


# ------------------------------------------------------------------ vest
def vest(c, over, slot, bandslot, helpers, SLOT):
    """A high visibility vest over whatever is worn: loose, open in front, two bright bands round and one over each shoulder. over: the finished Cloth below it."""
    Cloth, ribbon, band = helpers; b = c.b; hip = c.P("hips"); n = c.P("neck1"); sh = c.P("uarmR")[0]; v0, v1 = over.v0, over.v1; f = over.f; V = v0
    p = K.Piece(np.c_[v0], over.W, f); p2 = K.Piece(np.c_[v1], over.W, f); idx = np.arange(len(v0)); W = np.c_[over.W, v1]     # the sitting place rides along as extra columns while cutting
    q = K.Piece(v0, W, f); arm = over.W[:, [IDX[k + s] for k in ("uarm", "uarmt", "farm", "farmt") for s in "LR"]].sum(1); q = q.cut(arm - .42); rho = np.hypot(q.v[:, 0], (q.v[:, 2] - n[2]) * .9); q = q.cut(np.minimum(np.where(q.v[:, 2] > n[2], .088, .105) - rho, q.v[:, 1] - n[1] + np.where(q.v[:, 2] > n[2] + .02, .07, .12))); fr = q.v[:, 2] < c.P("spine2")[2]; y = q.v[:, 1]; q = q.cut(np.where(fr, .012 + .16 * np.maximum(0, y - (n[1] - .20)) - np.abs(q.v[:, 0]), -1), lambda z: z[2] < c.P("spine2")[2] and abs(z[0]) < .12); q = q.cut(hip[1] - .06 - q.v[:, 1])
    a0, a1, w = q.v, q.W[:, -3:], q.W[:, :-3]; A = q.A(); t = q.tri(); s0 = M.smooth(a0, A, 14); s1 = M.smooth(a1, A, 14); s0 = s0 + M.normals(s0, t) * .011; s1 = s1 + M.normals(s1, t) * .011
    def clear(s, v, tri): tr = BVHTree.FromPolygons(v.tolist(), tri.tolist()); o = s.copy(); 
    for s, v in ((s0, v0), (s1, v1)):
        tr = BVHTree.FromPolygons(v.tolist(), over.t.tolist())
        for i in range(len(s)):
            h, nn, _, dd = tr.find_nearest(Vector(s[i])); g = (Vector(s[i]) - h).dot(nn)
            if g < .006: s[i] += np.array(nn) * (.006 - g)
    w = w / np.maximum(w.sum(1), 1e-9)[:, None]; q = K.Piece(s0, w, q.f); cl = Cloth(c, q, s0, s1); uv = np.c_[np.arctan2(s0[:, 0], -s0[:, 2]) * .16, -s0[:, 1]]; ms = [cl.mesh(slot, uv)]
    for l in cl.loops: ms.append(band(c, cl, l, .006, slot, .0016, uvs=1.0))
    low = cl.v0[:, 1].min()
    for yb in (low + .11, low + .24):
        pts = []
        for an in np.linspace(np.radians(7), 2 * np.pi - np.radians(7), 60):
            d = np.array([np.sin(an), 0, -np.cos(an)]); h = cl.tree.ray_cast(Vector(np.array([0, yb, hip[2] - .02]) + d * .45), Vector(-d)); pts.append(np.array(h[0]) if h[0] is not None else None)
        pts = np.array([z for z in pts if z is not None]); ms.append(ribbon(c, cl, pts, .048, bandslot, .0016, .0008, 1.0))
    return cl, ms
