"""Hair, beards, brows and lashes for tools/make_people.py: thin ribbons combed over the skull, each showing a lock of strands from one shared picture.

Ribbon uv: x across, y from root (0) to tip (1), inside one of eight columns of assets/people/hair.png. uv2: x = random number of the lock, y = 0 root .. 1 tip.
"""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import make_people_mesh as M
from make_people_mesh import IDX, Mesh

COLS = 8


def unit(a): a = np.asarray(a, float); return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


class Skull:
    """The head without ears, as something hair can lie on."""
    def __init__(s, body):
        s.b = body; f = body.src.f[body.body]; hw = body.W[:, IDX["head"]] + body.W[:, IDX["neck2"]] + body.W[:, IDX["neck1"]] + body.W[:, IDX["eyeL"]] + body.W[:, IDX["eyeR"]]
        f = f[hw[f].min(1) > .02]; u = np.unique(f); m = np.full(len(body.v), -1); m[u] = np.arange(len(u)); s.idx = u; s.f = m[f]; s.raw = body.v[u]
        s.eye = (body.pos[IDX["eyeL"]] + body.pos[IDX["eyeR"]]) / 2; s.c = s.eye + [0, .025, .085]
        ear = np.zeros(len(body.v))
        for side in "lr":
            for t in ("ear-scale-incr", "ear-wing-incr"):
                if body.src.has(f"ears/{side}-{t}"): i, d = body.src.target(f"ears/{side}-{t}"); q = np.linalg.norm(d, axis=1); ear[i] = np.maximum(ear[i], q / q.max())
        ear = ear[u]; A = M.neighbours(s.f, len(u)); e2 = M.smooth((ear > .16) * 1.0, A, 3) > .06; v = s.raw.copy()
        # fill the hole where the ear was with a surface that keeps the bend of the skull around it
        import scipy.sparse as sp, scipy.sparse.linalg as sl
        L = sp.identity(len(u), format="csr") - A; L2 = (L @ L).tocsr(); fr = np.nonzero(e2)[0]; fx = np.nonzero(~e2)[0]; b2 = sl.spsolve(L2[fr][:, fr].tocsc(), -(L2[fr][:, fx] @ s.raw[fx])); b1 = sl.spsolve(L[fr][:, fr].tocsc(), -(L[fr][:, fx] @ s.raw[fx])); d = b2 - b1; r = np.linalg.norm(d, axis=1)[:, None]; v[fr] = b1 + d * np.minimum(1, .017 / np.maximum(r, 1e-6))
        s.ear = ear; s.v = v; s.t = M.tris(s.f); s.n = M.normals(v, s.t); s.tree = BVHTree.FromPolygons(v.tolist(), s.t.tolist()); s.skin = BVHTree.FromPolygons(s.raw.tolist(), s.t.tolist()); s.rn = M.normals(s.raw, s.t)

    def az_el(s, p): d = p - s.c; return np.degrees(np.arctan2(d[..., 0], -d[..., 2])), np.degrees(np.arctan2(d[..., 1], np.hypot(d[..., 0], d[..., 2])))      # azimuth 0 = face, + = person's right

    def near(s, p, tree=None):
        c, n, i, d = (tree or s.tree).find_nearest(Vector(p)); t = s.t[i]; V = s.v if tree is None else s.raw; N = s.n if tree is None else s.rn
        a, b, e = V[t]; v0, v1, v2 = b - a, e - a, np.array(c) - a; d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1; q = d00 * d11 - d01 * d01 + 1e-18; y = (d11 * d20 - d01 * d21) / q; z = (d00 * d21 - d01 * d20) / q
        nn = unit(N[t[0]] * (1 - y - z) + N[t[1]] * y + N[t[2]] * z); return np.array(c), nn, i

    def scatter(s, dens, n, rng, on="v"):
        """n points on the surface, more where dens (per vertex) is high."""
        V = getattr(s, on); a = np.linalg.norm(np.cross(V[s.t[:, 1]] - V[s.t[:, 0]], V[s.t[:, 2]] - V[s.t[:, 0]]), axis=1) * dens[s.t].mean(1); k = rng.choice(len(a), n * 3, p=a / a.sum()); r = rng.random((n * 3, 2)); fl = r.sum(1) > 1; r[fl] = 1 - r[fl]
        w = np.c_[1 - r.sum(1), r]; p = np.einsum("nk,nki->ni", w, V[s.t[k]]); N = s.n if on == "v" else s.rn; nn = unit(np.einsum("nk,nki->ni", w, N[s.t[k]])); d = np.einsum("nk,nk->n", w, dens[s.t[k]])
        # keep the n that are best spread out
        from scipy.spatial import cKDTree
        keep = []; rad = np.sqrt(a.sum() / 2 / n) * .72; tr = cKDTree(p); dead = np.zeros(len(p), bool)
        for i in range(len(p)):
            if dead[i]: continue
            keep.append(i); dead[tr.query_ball_point(p[i], rad / max(.35, np.sqrt(d[i])))] = True
            if len(keep) >= n: break
        return p[keep], nn[keep]


class Locks:
    def __init__(s, name="hair"): s.name = name; s.v, s.t, s.n, s.uv, s.uv2, s.col, s.root = [], [], [], [], [], [], []; s.k = 0

    def ribbon(s, path, nrm, width, col, rnd, tone=1.0, flat=.35, ao0=.45, cup=.0, tip=1.0):
        """path (k,3), nrm (k,3) outward, width in metres (a number or one per point)."""
        path = np.asarray(path); k = len(path); d = np.gradient(path, axis=0); d = unit(d); side = unit(np.cross(d, nrm)); w = np.broadcast_to(np.asarray(width, float), (k,)); t = np.linspace(0, 1, k); u0 = col / COLS + .004; u1 = (col + 1) / COLS - .004
        for j, q in enumerate((-1, 0, 1)):
            p = path + side * (w * q / 2)[:, None] - nrm * (w * cup * abs(q))[:, None]; s.v.append(p); s.n.append(unit(nrm + side * q * flat)); s.uv.append(np.c_[np.full(k, u0 + (u1 - u0) * j / 2), 1 - t * tip]); s.uv2.append(np.c_[np.full(k, rnd), t]); a = ao0 + (1 - ao0) * ss(0, .5, t); s.col.append(np.c_[a, a, a, np.full(k, tone)]); s.root.append(np.tile(path[0], (k, 1)))
        for j in range(2):
            a = s.k + j * k + np.arange(k - 1); b = a + k; s.t.append(np.c_[a, a + 1, b]); s.t.append(np.c_[b, a + 1, b + 1])
        s.k += 3 * k

    def mesh(s, bone="head"):
        m = Mesh(s.name, np.concatenate(s.v), np.concatenate(s.t), np.concatenate(s.n), np.concatenate(s.uv), np.concatenate(s.uv2), np.concatenate(s.col), bone=bone); m.root = np.concatenate(s.root); return m


def hairline(pts):
    """pts: {azimuth 0..180: height above the eyes}. Gives a smooth function of the (unsigned) azimuth."""
    from scipy.interpolate import PchipInterpolator
    a = sorted(pts); f = PchipInterpolator(a, [pts[k] for k in a]); return lambda az: f(np.clip(np.abs(az), a[0], a[-1]))


def scalp_mask(sk, line, soft=.006, V=None):
    v = sk.raw if V is None else V; az, _ = sk.az_el(v); return ss(-soft, soft, v[:, 1] - sk.eye[1] - line(az))


def comb(sk, p, n, direction, length, steps, lift, layer, gravity=0.0, rng=None, wob=.0, stick=1.0, line=None):
    """line: the hairline, which hair may not cross over the face.
    Follows the combing direction over the skull. lift(t): distance from the scalp in metres. direction(p, n, t) -> wanted direction."""
    out, nn = [], []; q = np.array(p, float); ds = length / (steps - 1); ph = rng.random(3) * 6.28 if rng is not None else np.zeros(3); d = None
    for i in range(steps):
        t = i / (steps - 1); c, m, _ = sk.near(q); h = (q - c) @ m; want = lift(t) + layer
        off = q - c; dist = np.linalg.norm(off); inside = off @ m < 0
        if inside or dist < want: q = c + m * want
        elif stick > 0: q = c + (off / max(dist, 1e-6) * dist * (1 - stick) + (m * want) * stick) if dist < .03 else q
        if line is not None:
            a, _ = sk.az_el(q); low = sk.eye[1] + line(a) + .003
            if abs(a) < 68 and q[1] < low: q = q + [0, low - q[1], 0]; c, m, _ = sk.near(q); q = c + m * max(want, (q - c) @ m)
        out.append(q.copy()); nn.append(m)
        g = unit(direction(q, m, t)); g = g - m * (g @ m) * (1 if stick > .5 else .35); g = unit(g + np.array([0, -1, 0]) * gravity * t + np.sin(ph + t * 5) * wob); d = g if d is None else unit(d * .45 + g * .55); q = q + d * ds
    return np.array(out), unit(np.array(nn))


# ------------------------------------------------------------------ the styles
def cap(sk, mask, offset=.0012, tone=.8, name="hair"):
    """A closed layer right on the scalp, so no skin shows between the locks. Drawn with the densest column."""
    keep = mask[sk.f].min(1) > .55; f = sk.f[keep]; az, el = sk.az_el(sk.v); u = np.unique(f); v = sk.v + sk.n * offset
    m = Mesh(name, v, M.tris(f), sk.n, np.c_[(COLS - 1 + .06 + .88 * ((az * .05) % 1)) / COLS, .55 + .3 * np.sin(el * .09)], np.c_[np.full(len(v), .5), np.full(len(v), .15)], np.c_[np.full((len(v), 3), .55), np.full(len(v), tone)], bone="head"); m.root = v; return m


def style_parted(sk, line, rng, part=-32, length=.055, count=330, gray=1.0, thin=0.0):
    """Short hair with a side parting, combed over and back; sides combed back and down."""
    L = Locks(); mask = scalp_mask(sk, line, .005, sk.v); az, el = sk.az_el(sk.v); dens = mask * (1 - thin * ss(55, 80, el)); P, N = sk.scatter(np.maximum(dens, 0), count, rng); az, el = sk.az_el(P); order = np.argsort(-P[:, 1] * 0 + (np.abs(az) < 60) * 1.0 + el * .01)     # low layers first
    px = np.sin(np.radians(part)) * .075 if True else 0
    for r, i in enumerate(order):
        p, n = P[i], N[i]; a, e = az[i], el[i]; top = ss(28, 48, e); front = ss(70, 20, abs(a)); side = np.sign(a) or 1; over = 1.0 if (p[0] - sk.c[0]) > px else -1.0
        def dr(q, m, t, over=over, top=top, side=side, front=front): up = np.array([over * 1.0, .10 + .35 * front, .55 - .25 * front]); dn = np.array([0, -.62, .85]); return up * top + dn * (1 - top)
        ln = length * (.55 + .55 * top) * rng.uniform(.8, 1.15); lf = lambda t, top=top, front=front: .002 + top * (.010 + .008 * front) * np.sin(np.pi * min(t * 1.1, 1) ** .8) + .001
        path, nn = comb(sk, p, n, dr, ln, 6, lf, .0006 * (r % 9), rng=rng, wob=.10); w = np.array([.85, 1, 1, .95, .8, .55]) * rng.uniform(.013, .019)
        L.ribbon(path, nn, w, rng.integers(0, 6), rng.random(), rng.uniform(.82, 1.12), ao0=.55, cup=.10)
    return [cap(sk, mask, tone=.85), L.mesh()]


def style_bun(sk, line, rng, count=360):
    """Long hair drawn back into a low bun, with a few loose strands."""
    L = Locks(); mask = scalp_mask(sk, line, .005, sk.v); knot = sk.near(sk.c + np.array([0, -.022, .3]))[0] + np.array([0, .002, .016]); P, N = sk.scatter(np.maximum(mask, 0), count, rng); az, el = sk.az_el(P); order = np.argsort(np.linalg.norm(P - knot, axis=1))
    for r, i in enumerate(order):
        p, n = P[i], N[i]; dist = np.linalg.norm(p - knot); ln = min(dist * 1.18, .24)
        def dr(q, m, t, s0=np.sign(p[0] - sk.c[0]) or 1): g = unit(knot - q); return g + np.array([s0 * .10 * (1 - t), .30 * (1 - t), 0])
        path, nn = comb(sk, p, n, dr, ln, 9, lambda t: .0022 + .004 * np.sin(np.pi * t), .0005 * (r % 7), rng=rng, wob=.03); path[-1] = path[-1] * .4 + knot * .6; w = np.array([.9, 1.1, 1.15, 1.1, 1, .9, .8, .65, .5]) * rng.uniform(.014, .021)
        L.ribbon(path, nn, w, rng.integers(0, 5), rng.random(), rng.uniform(.85, 1.12), ao0=.62, cup=.10)
    # the bun: a coil of locks wound around the knot
    back = unit(np.array([0, .12, 1.0])); xa = unit(np.cross([0, 1, 0], back)); ya = np.cross(back, xa)
    for ring, (R, z, cnt, wd) in enumerate(((.031, .000, 9, .024), (.027, .012, 9, .024), (.018, .021, 7, .022), (.008, .025, 4, .018))):
        for k in range(cnt):
            a0 = 6.283 * (k / cnt + rng.random() * .1); a = a0 + np.linspace(0, 2.1 + rng.random() * .5, 9); rr = R * (1 + .07 * np.sin(a * 3 + ring) + rng.normal(0, .03)); pts = knot + np.outer(np.cos(a) * rr, xa) + np.outer(np.sin(a) * rr * .92, ya) + np.outer(z + .004 * np.sin(a * 2 + k), back); nr = unit(np.outer(np.cos(a), xa) + np.outer(np.sin(a), ya) + back * (.25 + ring * .5)); L.ribbon(pts, nr, np.array([.5, .8, 1, 1.05, 1.05, 1.05, 1, .8, .5]) * wd, rng.integers(0, 4), rng.random(), rng.uniform(.85, 1.1), ao0=.6, cup=.25, tip=.8)
    # loose strands at the temples and the neck
    for k in range(26):
        s0 = 1 if k % 2 else -1; a = rng.choice([rng.uniform(55, 80), rng.uniform(150, 178)]); y = line(a) + .004; d = np.array([np.sin(np.radians(a)) * s0, 0, -np.cos(np.radians(a))]); p, n, _ = sk.near(sk.c + d * .2 + [0, y - .025, 0]); front = a < 100
        path, nn = comb(sk, p, n, lambda q, m, t: np.array([0, -.9, .35]) if front else np.array([s0 * .2, .5, .6]), rng.uniform(.035, .07) if front else .03, 7, lambda t: .002 + .008 * t, .001, gravity=.6, rng=rng, wob=.35, stick=.6); L.ribbon(path, nn, .006, 6, rng.random(), 1.0, ao0=.8)
    return [cap(sk, mask, tone=.9), L.mesh()]


def style_bob(sk, line, rng, count=380, part=-18, end=-.115):
    """Chin length hair from a parting on one side, falling over the ears and turning in a little at the ends."""
    L = Locks(); mask = scalp_mask(sk, line, .005, sk.v); P, N = sk.scatter(np.maximum(mask, 0), count, rng); az, el = sk.az_el(P); px = sk.c[0] + np.sin(np.radians(part)) * .07; order = np.argsort(el + rng.normal(0, 6, len(el)))
    yend = sk.eye[1] + end
    for r, i in enumerate(order):
        p, n = P[i], N[i]; s0 = 1.0 if p[0] > px else -1.0; f = ss(110, 40, abs(az[i])); hang = p[1] - yend; ln = np.clip(hang * 1.04 + .045 * ss(35, 75, el[i]), .03, .30) * rng.uniform(.95, 1.04)
        def dr(q, m, t, s0=s0, f=f): h = ss(.62, .30, (q[1] - sk.c[1]) / .1); a, _ = sk.az_el(q); fr = ss(75, 40, abs(a)); return np.array([s0 * (1.0 - h) + s0 * .10 * h * (1 if q[1] > sk.eye[1] - .04 else -1.6), (-.25 - 1.6 * h) * (1 - fr) - .12 * fr, .10 + .75 * fr + (.35 * f if q[1] > sk.eye[1] - .01 else -.10 * f)])
        k = 12; path, nn = comb(sk, p, n, dr, ln, k, lambda t: .003 + .013 * ss(0, .35, t), .0009 * (r / len(order) * 9), gravity=.8, rng=rng, wob=.06, stick=.45, line=line); w = np.interp(np.linspace(0, 1, k), [0, .2, .8, 1], [.8, 1.1, 1.1, .7]) * rng.uniform(.015, .023)
        out = unit((path - sk.c) * [1, .15, 1]); nn = unit(nn * .4 + out * .6); L.ribbon(path, nn, w, rng.integers(0, 6), rng.random(), rng.uniform(.85, 1.12), ao0=.6, cup=.12)
    return [cap(sk, mask, tone=.8), L.mesh()]


def style_crop(sk, line, rng, height=.0055, shells=7):
    """Very short curly hair: a few thin layers with tight curls in them (uv2.x = 2 tells the shader), fading out at the edges."""
    az, el = sk.az_el(sk.raw); mask = scalp_mask(sk, line, .004); keep = mask[sk.f].max(1) > .05; f = sk.f[keep]; t = M.tris(f); fade = ss(.0, .045, sk.raw[:, 1] - sk.eye[1] - line(az)); fade = np.maximum(fade, ss(60, 25, np.abs(az)) * ss(.0, .012, sk.raw[:, 1] - sk.eye[1] - line(az)))
    out = []; dd = unit(sk.raw - sk.c); rh = 2 * .095 * np.sin(np.arccos(np.clip(dd[:, 1], -1, 1)) / 2); hz = np.maximum(np.hypot(dd[:, 0], dd[:, 2]), 1e-6); uv = np.c_[dd[:, 0] / hz * rh, dd[:, 2] / hz * rh] + .5
    for k in range(shells):
        h = (k + .6) / shells; v = sk.raw + sk.rn * (height * h * (.35 + .65 * fade))[:, None]; a = np.clip(mask * (.25 + .75 * fade), 0, 1); m = Mesh("hair", v, t, sk.rn, uv, np.c_[np.full(len(v), 2.0), np.full(len(v), h)], np.c_[np.full((len(v), 3), .5 + .5 * h), a], bone="head"); m.root = v; out.append(m)
    return out


def fuzz(sk, mask, rng, count, length, width, direction, cols=(5, 6), lift=.0015, tone=1.0, steps=4):
    """Short hairs on the face (brows, beard, moustache). They move with the skin, so roots are kept."""
    L = Locks("fuzz"); P, N = sk.scatter(np.maximum(mask, 0), count, rng, on="raw"); 
    for p, n in zip(P, N):
        d = unit(direction(p, n) + rng.normal(0, .16, 3)); d = unit(d - n * (d @ n)); ln = length(p) * rng.uniform(.75, 1.2); t = np.linspace(0, 1, steps); path = p + np.outer(t * ln, d) + np.outer(lift * np.sin(t * 2.2) + .0003, n) + np.outer(t * t * ln * .15, [0, -1, 0]); L.ribbon(path, np.tile(n, (steps, 1)), width * np.interp(t, [0, .5, 1], [.8, 1, .6]), rng.choice(cols), rng.random(), tone * rng.uniform(.85, 1.15), ao0=.7)
    return L.mesh()


def lashes(body, dark=1.0):
    """Upper and lower lashes on the source's own lash strips. uv: along the lid, and 0 at the lid to 1 at the tips; column 7 is not used, uv2.x = 3 marks them."""
    src = body.src; out = []; skin = BVHTree.FromPolygons(body.v[:13380].tolist(), M.tris(src.f[body.body]).tolist())
    for side, sg in (("l", "L"), ("r", "R")):
        for row in (1, 2):
            f = src.f[body.fsel(f"helper-{side}-eyelashes-{row}")]; u = np.unique(f); m = np.full(len(body.v), -1); m[u] = np.arange(len(u)); v = body.v[u]; e = body.pos[IDX["eye" + sg]]
            r = np.linalg.norm(v - e, axis=1); d = np.array([skin.find_nearest(Vector(p))[3] for p in v]); lo = d < np.percentile(d, 34); a = np.degrees(np.arctan2(v[:, 0] - e[0], .012)); t = np.clip((r - r.min()) / (np.ptp(r) + 1e-9), 0, 1)
            out.append(Mesh("fuzz", v, M.tris(m[f]), unit(v - e), np.c_[(v[:, 0] - e[0]) / .030 * (1 if sg == "R" else -1) + .5, t], np.c_[np.full(len(v), 3.0), t], np.c_[np.full((len(v), 3), .8), np.full(len(v), dark)], bone="head")); out[-1].root = v
    return out
