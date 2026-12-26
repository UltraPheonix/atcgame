"""Pictures for tools/make_people.py: skin colour and relief for each person, and the shared pictures for hair, lashes and cloth.

Skin is painted in 3D (every texel knows where on the body it is), so nothing depends on how the skin is unfolded.
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
import make_people_mesh as M
from make_people_mesh import IDX

W, H = 2048, 1024


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ the atlas
HEAD, HANDS, EARS, MOUTH, NECK = (4, 4, 1470, 1016), (1484, 4, 556, 540), (1484, 552, 170, 170), (1484, 730, 170, 286), (1662, 552, 380, 464)
def atlas(src, body_faces):
    """Moves the source's unfolding into our own picture: the face gets the most room, left and right hand share theirs. Returns uv per face corner (0..1, v down) and the area each face is in."""
    fu = src.fuv[body_faces]; uv = src.vt[fu]; c = uv.mean(1); out = np.zeros_like(uv); area = np.full(len(fu), "", dtype="<U6")
    def fit(p, lo, hi, box): x, y, w, h = box; q = (p - lo) / (hi - lo); return np.stack([(x + q[..., 0] * w) / W, (y + q[..., 1] * h) / H], -1)
    # head: turned upright, spread out around the face
    k = (c[:, 0] > .635) & (c[:, 1] > .14) & (c[:, 1] < .83); ctr = np.array([.868, .483])
    def warp(p): d = p - ctr; q = np.stack([-(d[..., 1]), d[..., 0]], -1); r = np.linalg.norm(q, axis=-1, keepdims=True); return q / np.maximum(r, 1e-9) * .37 * (r / .37) ** .74
    q = warp(uv[k]); lo, hi = q.reshape(-1, 2).min(0), q.reshape(-1, 2).max(0); out[k] = fit(q, lo, hi, HEAD); area[k] = "head"
    r = (c[:, 0] > .355) & (c[:, 0] < .56) & (c[:, 1] < .2); l = (c[:, 0] > .565) & (c[:, 0] < .765) & (c[:, 1] < .2) & ~((c[:, 0] > .757) & (c[:, 1] > .136))
    a = uv[r]; out[r] = fit(a * [1, -1], a.reshape(-1, 2).min(0) * [1, 0] + a.reshape(-1, 2).max(0) * [0, -1], a.reshape(-1, 2).max(0) * [1, 0] + a.reshape(-1, 2).min(0) * [0, -1], HANDS); area[r] = "hand"
    b = uv[l]; x0, x1 = b[..., 0].min(), b[..., 0].max(); b = np.stack([x0 + x1 - b[..., 0], b[..., 1]], -1); out[l] = fit(b * [1, -1], b.reshape(-1, 2).min(0) * [1, 0] + b.reshape(-1, 2).max(0) * [0, -1], b.reshape(-1, 2).max(0) * [1, 0] + b.reshape(-1, 2).min(0) * [0, -1], HANDS); area[l] = "hand"
    for s_, (u0, u1) in enumerate(((.01, .08), (.082, .155))):
        e = (c[:, 0] > u0) & (c[:, 0] < u1) & (c[:, 1] > .54) & (c[:, 1] < .64); a = uv[e].copy()
        if s_: a[..., 0] = a[..., 0].min() + a[..., 0].max() - a[..., 0]
        out[e] = fit(a * [1, -1], a.reshape(-1, 2).min(0) * [1, 0] + a.reshape(-1, 2).max(0) * [0, -1], a.reshape(-1, 2).max(0) * [1, 0] + a.reshape(-1, 2).min(0) * [0, -1], EARS); area[e] = "ear"
    m = (c[:, 0] > .757) & (c[:, 1] < .137); a = uv[m]; out[m] = fit(a, a.reshape(-1, 2).min(0), a.reshape(-1, 2).max(0), MOUTH); area[m] = "mouth"
    n = area == ""; a = uv[n]; out[n] = fit(a * [1, -1], np.array([.009, -.974]), np.array([.752, -.138]), NECK); area[n] = "body"
    return out, area


def raster(uv, f3, vals, w=W, h=H):
    """Interpolates per-corner values over the picture. uv (n,3,2) 0..1, vals (n,3,k)."""
    k = vals.shape[-1]; img = np.zeros((h, w, k), np.float32); hit = np.zeros((h, w), bool); idx = np.full((h, w), -1, np.int32); P = uv * [w, h] - .5
    for i in range(len(P)):
        a, b, c = P[i]; x0, y0 = np.floor(P[i].min(0)).astype(int); x1, y1 = np.ceil(P[i].max(0)).astype(int); x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, w - 1), min(y1, h - 1); d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9 or x1 < x0 or y1 < y0: continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1)); u = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d; v = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d; ok = (u >= -.02) & (v >= -.02) & (u + v <= 1.02)
        if not ok.any(): continue
        yy, xx = Y[ok], X[ok]; img[yy, xx] = vals[i, 0] + np.outer(u[ok], vals[i, 1] - vals[i, 0]) + np.outer(v[ok], vals[i, 2] - vals[i, 0]); hit[yy, xx] = True; idx[yy, xx] = i
    return img, hit, idx


def noise3(p, scale, seed=0, octaves=1, gain=.5):
    """Smooth value noise in space, about -1..1. p (...,3) metres, scale = size of a blob in metres."""
    rng = np.random.default_rng(seed); out = 0; amp = 1; tot = 0
    for o in range(octaves):
        g = rng.random((32, 32, 32), np.float32) * 2 - 1; q = p / (scale / 2 ** o) + 57.3; out = out + amp * nd.map_coordinates(g, [q[..., i] for i in range(3)], order=1, mode="grid-wrap"); tot += amp; amp *= gain
    return out / tot


# ------------------------------------------------------------------ skin
def masks(body):
    """Soft areas of the face, taken from which vertices the source's own shape tools move."""
    src = body.src; n = len(body.v); r = {}
    def m(*ts):
        o = np.zeros(n)
        for t in ts:
            if src.has(t): i, d = src.target(t); q = np.linalg.norm(d, axis=1); o[i] = np.maximum(o[i], q / q.max())
        return o
    r["lips"] = m("mouth/mouth-lowerlip-volume-incr", "mouth/mouth-upperlip-volume-incr"); r["nose"] = m("nose/nose-point-width-incr", "nose/nose-flaring-incr"); r["cheek"] = m("cheek/l-cheek-volume-incr", "cheek/r-cheek-volume-incr"); r["ear"] = m("ears/l-ear-scale-incr", "ears/r-ear-scale-incr"); r["bag"] = m("eyes/l-eye-bag-incr", "eyes/r-eye-bag-incr"); r["lid"] = m("eyes/l-eye-height2-incr", "eyes/r-eye-height2-incr"); r["chin"] = m("chin/chin-prominent-incr"); r["brow"] = m("eyebrows/eyebrows-trans-up")
    return r


class Paint:
    def __init__(s, body, faces, uv, area, seed):
        """faces: quads of the visible skin; uv per corner."""
        s.b = body; tq = np.concatenate([np.c_[faces[:, 0], faces[:, 1], faces[:, 2]], np.c_[faces[:, 0], faces[:, 2], faces[:, 3]]]); tu = np.concatenate([uv[:, [0, 1, 2]], uv[:, [0, 2, 3]]]); ta = np.concatenate([area, area]); s.tq, s.tu, s.ta = tq, tu, ta; s.seed = seed
        N = M.normals(body.v, tq); mk = masks(body); s.mk = mk; names = list(mk); V = np.concatenate([body.v[tq], N[tq], np.stack([mk[k][tq] for k in names], -1)], -1); img, s.hit, s.idx = raster(tu, tq, V); s.P = img[..., :3]; s.N = img[..., 3:6]; s.m = {k: img[..., 6 + i] for i, k in enumerate(names)}
        code = {"head": 1, "hand": 2, "ear": 3, "mouth": 4, "body": 5}; tc = np.array([code[a] for a in ta]); s.area = np.where(s.idx >= 0, tc[s.idx], 0); s.eye = (body.pos[IDX["eyeL"]] + body.pos[IDX["eyeR"]]) / 2; s.q = s.P - s.eye      # relative to the middle between the eyes
        s.inner = {k: s.area == c for k, c in code.items()}

    def fill(s, a):
        """Lets colours run over the edges of each piece, so no seam shows."""
        i = nd.distance_transform_edt(~s.hit, return_distances=False, return_indices=True); return a[i[0], i[1]]

    def strokes(s, pts_dirs, base, scale=2):
        """Draws hairs on the skin: list of (point, direction, length m, width px, colour, strength)."""
        from scipy.spatial import cKDTree
        im = Image.new("L", (W * scale, H * scale), 0); d = ImageDraw.Draw(im); ok = np.isin(s.ta, ["head", "body", "ear"]); cen = s.b.v[s.tq].mean(1); idx = np.nonzero(ok)[0]; tr = cKDTree(cen[idx])
        for p, dr, ln, wd, st in pts_dirs:
            best = None
            for c in tr.query(p, k=6)[1]:
                t = idx[c]; a, b, e = s.b.v[s.tq[t]]; A = np.stack([b - a, e - a], 1); x, *_ = np.linalg.lstsq(A, p - a, rcond=None); err = max(0, -x[0]) + max(0, -x[1]) + max(0, x.sum() - 1)
                if best is None or err < best[0]: best = (err, t, x, A)
            _, t, x, A = best; ua, ub, ue = s.tu[t]; U = np.stack([ub - ua, ue - ua], 1); dx, *_ = np.linalg.lstsq(A, dr * ln, rcond=None); p0 = ua + U @ x; p1 = p0 + U @ dx
            if np.linalg.norm(p1 - p0) > .03: continue
            S = np.array([W * scale, H * scale]); q0, q1 = p0 * S, p1 * S; qm = q0 * .45 + q1 * .55; d.line([tuple(q0), tuple(qm)], fill=int(255 * st), width=max(1, int(wd * scale))); d.line([tuple(qm), tuple(q1)], fill=int(200 * st), width=max(1, int(wd * scale * .6)))
        return np.asarray(im.resize((W, H), Image.LANCZOS), np.float32) / 255


def lin(c): c = np.asarray(c, float); return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def srgb(c): c = np.clip(c, 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def skin(p, spec, hair_mask, brow_strokes, beard_mask=None):
    """Returns colour (sRGB, alpha = roughness) and relief (normal map) pictures. spec: look of this person's skin (make_people_cast.py)."""
    P, N, q, m = p.P, p.N, p.q, p.m; age = spec["age"]; dark = spec.get("dark", 0.0); base = lin(spec["tone"]); C = np.ones((H, W, 3)) * base; sd = p.seed
    n1 = noise3(P, .030, sd, 3); n2 = noise3(P, .008, sd + 1, 3); n3 = noise3(P, .0016, sd + 2, 2); face = p.inner["head"] | p.inner["ear"]; hand = p.inner["hand"]
    ax = np.abs(q[..., 0]); y = q[..., 1]; front = ss(.02, -.05, q[..., 2] - .06)
    def mix(col, a): nonlocal C; C = C + (lin(col) - C) * np.clip(a, 0, 1)[..., None]
    def mul(col, a): nonlocal C; C = C * (1 + (np.asarray(col) - 1) * np.clip(a, 0, 1)[..., None])
    red = np.array([1.07, .80, .74]) if not dark else np.array([1.10, .86, .80]); yel = np.array([1.02, .99, .90])
    # blood under the skin: nose, cheeks, ears, chin, knuckles; the forehead is yellower, the jaw cooler
    cheek = np.exp(-(((ax - .040) / .022) ** 2 + ((y + .040) / .020) ** 2)) * front
    mul(red, m["nose"] * .55 + cheek * (.55 + .3 * n1) * spec.get("blush", 1.0) + m["ear"] * .65 * (ax > .055) + p.inner["ear"] * .6 + m["chin"] * .22); mul(yel, ss(.03, .06, y) * front * .8); mul([.93, .97, .99], ss(-.05, -.085, y) * front * (.4 if not spec["man"] else .7))
    mul([.93, .90, .90], (m["bag"] * .5 + np.exp(-(((ax - .031) / .014) ** 2 + ((y + .014) / .006) ** 2)) * .8) * front * (.5 + .010 * max(0, age - 30))); mul([.90, .82, .80], np.exp(-(((ax - .031) / .017) ** 2 + ((y - .006) / .007) ** 2)) * front * .5)
    C *= (1 + .07 * n1 + .045 * n2 + .035 * n3)[..., None]; mul([1.05, .90, .86], np.clip(n1 * .8 + n2 * .5, 0, 1) * .45); mul([.96, 1.0, .97], np.clip(-n1, 0, 1) * .35)
    # the lips: their edge comes from the relief of the source mesh
    lp = np.clip(m["lips"], 0, 1); L = ss(.30, .62, lp) * front; line = np.exp(-((y - p.lip_y) / .0016) ** 2) * L; mix(np.array(spec["lips"]), L * (.72 + .10 * n2)); mul([.45, .30, .28], line * .75)
    # moles and freckles; age spots
    rng = np.random.default_rng(sd); fr = noise3(P, .0032, sd + 5, 1); mul([.72, .60, .52], ss(.60, .78, fr + .25 * n1) * spec.get("freckles", .15) * (face | hand)); sp_ = noise3(P, .010, sd + 6, 1); mul([.80, .70, .60], ss(.62, .75, sp_) * np.clip((age - 45) / 25, 0, 1) * .55 * (ss(.045, .07, y) + hand))
    for _ in range(5):
        t = rng.integers(len(p.tq)); c = p.b.v[p.tq[t]].mean(0); mul([.35, .25, .22], ss(.0013, .0007, np.linalg.norm(P - c, axis=-1)) * .8)
    # hands: knuckles, nails, palms
    if hand.any():
        kn = np.zeros((H, W)); nail = np.zeros((H, W)); B = p.b
        for s_ in "LR":
            for f in range(1, 6):
                for j in (1, 2, 3): kn = np.maximum(kn, np.exp(-(np.linalg.norm(P - B.pos[IDX[f"f{f}{j}{s_}"]], axis=-1) / .011) ** 2))
                tip = B.pos[IDX[f"f{f}3{s_}"]]; pv = B.pos[IDX[f"f{f}2{s_}"]]; ax_ = (tip - pv) / np.linalg.norm(tip - pv); up = np.cross(B.pos[IDX["f51" + s_]] - B.pos[IDX["f21" + s_]], B.pos[IDX["f31" + s_]] - B.pos[IDX["hand" + s_]]); up = up / np.linalg.norm(up) * (1 if up[1] > 0 else -1)
                if f == 1: up = np.cross(ax_, np.cross(up, ax_)); w_ = np.cross(up, ax_); up = up * .55 + w_ * (.83 if (w_ @ (B.pos[IDX["f21" + s_]] - tip)) < 0 else -.83); up /= np.linalg.norm(up)
                d = P - tip; al = d @ ax_; h_ = d @ up; w = np.linalg.norm(d - al[..., None] * ax_ - h_[..., None] * up, axis=-1); L_ = p.tiplen[f"{f}{s_}"]; r_ = p.tiprad[f"{f}{s_}"]; e = np.maximum(np.abs(al - L_ * .66) / (L_ * .36), w / (r_ * .80)); nail = np.maximum(nail, ss(1.06, .94, e) * ((N @ up) > .30))
        mul(red, hand * kn * .55); palm = hand * ss(.1, -.5, N[..., 1] if True else 0); mix(srgb(np.clip(base * (1.15 if not dark else 1.9) * [1.05, .92, .88], 0, 1)), palm * (.35 if not dark else .75)); mix(np.array(spec.get("nail", (.86, .70, .65))), hand * nail * .75); p.nail = nail
        vein = ss(.0, .10, .10 - np.abs(noise3(P, .016, sd + 9, 1))) * hand * ss(.3, .8, N[..., 1]) * (1 - kn); mul([.90, .95, 1.0], vein * .5 * (0 if dark else 1))
    # inside of the mouth
    mo = p.inner["mouth"]; mix((.45, .16, .15), mo * 1.0)
    # hair painted on the skin: scalp under the hair, brows, stubble
    hc = lin(spec["hair"]); C = C + (hc * .8 - C) * np.clip(hair_mask * spec.get("scalp", .55), 0, 1)[..., None]
    if beard_mask is not None:
        st = ss(.05, .75, noise3(P, .0011, sd + 12, 1) * .7 + noise3(P, .0024, sd + 13, 1) * .3 + .35); C = C + (hc * .7 + base * .1 - C) * np.clip(beard_mask * st * spec.get("stubble", .5), 0, 1)[..., None]; C = C + (C * [.80, .86, .92] - C) * np.clip(beard_mask * spec.get("shadow", .5), 0, 1)[..., None]
    C = C + (hc - C) * np.clip(brow_strokes * .92, 0, 1)[..., None]
    # roughness
    R = .52 - .10 * m["nose"] - .06 * ss(.03, .07, y) * front - .16 * L - .05 * n2 + .05 * cheek; R = np.where(hand, .56 - .05 * n2, R); R = np.where(mo, .25, R)
    if hand.any(): R = R - .22 * p.nail * hand
    # relief, metres
    h = np.zeros((H, W)); pore = noise3(P, .0011, sd + 20, 1); rough = m["nose"] * .8 + cheek * .7 + .35; h += -.00006 * ss(.25, .8, pore) * rough * (1 - L) + .00003 * n3
    if hand.any(): cr = np.abs(noise3(P, .0022, sd + 21, 2)); h += hand * (-.00008 * ss(.12, 0, cr) + kn * .0) + hand * p.nail * .00025
    A = np.clip((age - 22) / 40, 0, 1.0); w1 = noise3(P * [1, 1, 1], .020, sd + 22, 2)
    fl = 0.0
    for k in range(4): yy = .036 + .011 * k + .0025 * w1 - .10 * ax ** 1.4; fl = fl + np.exp(-((y - yy) / .0011) ** 2) * (.6 + .4 * np.sin(k * 2.1 + 1))
    h -= .00042 * fl * A * ss(.052, .030, ax) * front * (.6 + .4 * n1)
    dx, dy = ax - .046, y + .001; ang = np.arctan2(dy, dx); rr = np.hypot(dx, dy); cf = np.exp(-((((ang * 3.3 + .35 * w1) % 1) - .5) / .10) ** 2) * ss(.002, .006, rr) * ss(.022, .010, rr) * (np.abs(ang) < 1.0); h -= .00030 * cf * A * front
    h -= .00035 * np.exp(-((y + .0115 + .18 * (ax - .031) ** 2 / .02) / .0010) ** 2) * ss(.018, .008, np.abs(ax - .031)) * front * (.25 + A)
    lc = np.sin(P[..., 0] * 5200 + 2.2 * n2) * .5 + .5; h -= .00007 * lc ** 3 * L; h += .00025 * L
    if beard_mask is not None: h += .00005 * beard_mask * noise3(P, .0011, sd + 12, 1)
    h = np.where(mo, .0002 * n2, h)
    return C, np.clip(R, .2, .9), h


def relief(p, h, strength=1.0):
    """Turns height in metres into a normal map, using how many metres each texel covers."""
    h = p.fill(h); P = p.fill(p.P); ex = np.zeros((H, W)); ey = ex.copy(); ex[:, 1:-1] = np.linalg.norm(P[:, 2:] - P[:, :-2], axis=-1) / 2; ey[1:-1] = np.linalg.norm(P[2:] - P[:-2], axis=-1) / 2; ex = np.clip(ex, .00008, .002); ey = np.clip(ey, .00008, .002)
    gx = np.zeros((H, W)); gy = gx.copy(); gx[:, 1:-1] = (h[:, 2:] - h[:, :-2]) / 2; gy[1:-1] = (h[2:] - h[:-2]) / 2; n = np.stack([-gx / ex * strength, gy / ey * strength, np.ones((H, W))], -1); e = nd.binary_erosion(p.hit, iterations=2); n[~e] = [0, 0, 1]
    n[..., :2] = np.clip(n[..., :2], -.9, .9); n /= np.linalg.norm(n, axis=-1, keepdims=True); return n


# ------------------------------------------------------------------ shared pictures
def hair_picture(path, seed=3):
    """Eight locks side by side, 1024x512. r: brightness of the strand, g: how deep it lies, b: strand direction (.5 = straight), a: cover."""
    rng = np.random.default_rng(seed); w, h, S = 1024, 512, 2; CW = w // 8; out = np.zeros((h, w, 4), np.float32)
    for c in range(8):
        acc = np.zeros((h * S, CW * S)); bri = np.zeros((h * S, CW * S)); dep = np.zeros((h * S, CW * S)); n = [95, 90, 80, 85, 60, 42, 14, 170][c]; Y = np.arange(h * S) / (h * S); X = np.arange(CW * S)
        for k in range(n):
            sp = .47 if c < 7 else .56; x0 = .5 + rng.normal(0, sp * .52) if c < 7 else rng.random() * 1.1 - .05
            if abs(x0 - .5) > sp and c < 7: continue
            end = rng.uniform(.72, 1.02) if c < 7 else 1.1; start = max(0, rng.normal(-.01, .02)); conv = rng.uniform(.0, .35) if c < 7 else 0; bend = rng.normal(0, .035); f = rng.uniform(.6, 1.8); ph = rng.random() * 6.28
            x = (x0 + (.5 - x0) * conv * Y ** 2 + bend * np.sin(Y * 3.0 * f + ph) * Y) * CW * S; wd = rng.uniform(1.4, 2.9) * S * .62 * (1 - .55 * Y ** 3) ; a = ss(0, .02, Y - start + .02) * ss(end, end - .22, Y); z = rng.random(); b = rng.uniform(.62, 1.0) * (.75 + .25 * z)
            for yi in range(h * S):
                if a[yi] <= 0: continue
                lo = int(max(0, x[yi] - wd[yi] - 1)); hi = int(min(CW * S, x[yi] + wd[yi] + 2))
                if hi <= lo: continue
                g = np.clip(1.15 - np.abs(X[lo:hi] - x[yi]) / wd[yi], 0, 1) * a[yi]; on = g * (z >= dep[yi, lo:hi] - .001); acc[yi, lo:hi] = np.maximum(acc[yi, lo:hi], g); bri[yi, lo:hi] = bri[yi, lo:hi] * (1 - on) + b * on * (1 - .18 * np.abs(X[lo:hi] - x[yi]) / wd[yi]) ; dep[yi, lo:hi] = np.maximum(dep[yi, lo:hi], z * on)
        f2 = lambda q: q.reshape(h, S, CW, S).mean((1, 3)); out[:, c * CW:(c + 1) * CW] = np.stack([f2(bri), f2(dep), np.full((h, CW), .5), f2(acc)], -1)
    a = out[..., 3]; i = nd.distance_transform_edt(a < .25, return_distances=False, return_indices=True); out[..., :3] = out[..., :3][i[0], i[1]]; Image.fromarray((np.clip(out, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(path)


def lash_picture(path, seed=5):
    """r: upper lashes, 256x64: x along the lid, y from root to tip."""
    rng = np.random.default_rng(seed); S = 4; im = Image.new("L", (256 * S, 64 * S), 0); d = ImageDraw.Draw(im)
    for k in range(64):
        x = (k + rng.uniform(-.3, .3)) / 64; ln = (.62 + .38 * np.sin(np.pi * np.clip(x, .02, .98)) ** .6) * rng.uniform(.75, 1.0); lean = (x - .42) * 26 + rng.normal(0, 3); pts = [((x * 256 + lean * t ** 1.4) * S, (64 - 62 * ln * t) * S) for t in np.linspace(0, 1, 8)]
        for i in range(7): d.line([pts[i], pts[i + 1]], fill=255, width=max(1, int((2.6 - 2.1 * i / 7) * S * .8)))
    Image.fromarray(np.asarray(im.resize((256, 64), Image.LANCZOS))).save(path)


def from_height(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k; n = np.stack([-gx, gy, np.ones_like(h)], -1); return n / np.linalg.norm(n, axis=-1, keepdims=True)


def cloth_pictures(folder):
    """Four seamless fabrics (rg = relief, b = shade, a = how much light the threads let through at the edges): shirt cotton, fine knit, thick knit, twill. 256x256 each, side by side in one strip for an array."""
    n = 256; Y, X = np.mgrid[0:n, 0:n] / n; rng = np.random.default_rng(1); T = 2 * np.pi; tw = lambda a: .5 + .5 * np.cos(T * a); out = []
    def blur(a, s): return nd.gaussian_filter(a, s, mode="wrap")
    g = rng.normal(0, 1, (n, n)); fib = blur(g, (0.6, 2.2)); fib /= fib.std(); lump = blur(rng.normal(0, 1, (n, n)), 9); lump /= lump.std()
    # cotton: 32 x 32 threads, plain weave
    k = 32; over = ((np.floor(X * k) + np.floor(Y * k)) % 2); h1 = tw(X * k + .5) ** .6 * (.55 + .45 * tw(Y * k / 1 + .5)); h2 = tw(Y * k + .5) ** .6 * (.55 + .45 * tw(X * k + .5)); h = np.where(over > .5, h1, h2 * .92) + .05 * fib; out.append((h, .9 + .1 * h + .015 * lump, 1.0))
    # knits: columns of v shaped stitches
    for c, r, k_ in ((16, 20, 2.6), (6, 8, 7.0)):
        u = X * c % 1; v = (Y * r + .55 * np.abs(u - .5) * 2) % 1; leg = np.exp(-((np.abs(u - .5) - .25) / .17) ** 2); st = np.sin(np.pi * v) ** .55; yarn = np.sin(T * (Y * r * 3 + np.where(u > .5, 1, -1) * X * c * 3)) * .06; h = leg * st + yarn * leg + .05 * fib; out.append((h, .62 + .38 * np.clip(h, 0, 1) + .03 * lump, k_))
    # twill
    k = 40; d = (X * k + Y * k) % 1; h = tw(d + .5) ** .8 * (.8 + .2 * tw(X * k * 1)) + .06 * fib; out.append((h, .86 + .14 * h + .05 * lump + .02 * fib, 1.4))
    im = []
    for h, sh, k in out: nn = from_height(h, k); im.append(np.stack([nn[..., 0] * .5 + .5, nn[..., 1] * .5 + .5, np.clip(sh, 0, 1), np.clip(h, 0, 1)], -1))
    Image.fromarray((np.concatenate(im, 0) * 255 + .5).astype(np.uint8), "RGBA").save(folder + "/cloth.png")


def skin_detail(path, seed=8):
    """A tiling picture of pores and fine lines for close views: rg relief, b shade."""
    n = 512; rng = np.random.default_rng(seed); pts = rng.random((2600, 2)) * n; d = np.full((n, n), 99.0); from scipy.spatial import cKDTree
    q = np.concatenate([pts + [i * n, j * n] for i in (-1, 0, 1) for j in (-1, 0, 1)]); Y, X = np.mgrid[0:n, 0:n]; dd, _ = cKDTree(q).query(np.c_[X.ravel(), Y.ravel()], k=2); f1 = dd[:, 0].reshape(n, n); f2 = dd[:, 1].reshape(n, n); h = ss(0, 3.2, f2 - f1) * .7 - .8 * ss(2.2, .4, f1) + .15 * nd.gaussian_filter(rng.normal(0, 1, (n, n)), 1.2, mode="wrap") * 3
    nn = from_height(nd.gaussian_filter(h, .8, mode="wrap"), .9); Image.fromarray((np.stack([nn[..., 0] * .5 + .5, nn[..., 1] * .5 + .5, np.clip(.75 + .25 * h, 0, 1)], -1) * 255 + .5).astype(np.uint8), "RGB").save(path)
