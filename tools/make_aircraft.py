#!/usr/bin/env python3
"""Generates assets/aircraft/<TYPE>.glb (L0, L1, L2: one mesh each, the moving parts numbered, their pivots as nodes under L0), cockpit window textures and aircraft/aircraft_data.gd.
   python3 tools/make_aircraft.py [TYPE ...]        see make_aircraft_specs.py for shapes and make_aircraft_lib.py for the mesh toolkit"""
import os, re, sys, json
import numpy as np
from scipy.interpolate import Akima1DInterpolator, PchipInterpolator
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_aircraft_lib import *
from make_aircraft_specs import S
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = ROOT + '/assets/aircraft'

# material ids, shared with aircraft/aircraft_paint.gdshader
FUS, WING, METAL, TAIL, NAC, DARK, TIRE, STRUT, HUB, EXH, FAN, SPIN, GLASS, WLET, BELLY, LENS, HST, PROP, BLUR, BOOT, CHROME, DUCT, CASC, PYL, SLAT = range(25)
TABLE = {}
for m_ in re.finditer(r'"(\w{4})": \{"name".*?"len": ([\d.]+), "span": ([\d.]+), "height": ([\d.]+).*?"nose": ([\d.]+), "nose_gear": ([\d.]+)', open(ROOT + '/core/aircraft_types.gd').read()):
    TABLE[m_[1]] = dict(zip(('len', 'span', 'height', 'nose', 'nose_gear'), map(float, m_.groups()[1:])))

def smooth(t): t = np.clip(t, 0, 1); return t * t * (3 - 2 * t)

# ---------------------------------------------------------------- fuselage
class Fus:
    def __init__(s, sp):
        s.sp = sp; s.C = sp['C']; s.L = sp.get('Lf', sp['L']); s.n = sp.get('n', 2.0); s.hump = sp.get('hump')
        if 'rows' in sp: rows = [(x, t - s.C, b - s.C, w) for x, t, b, w in sp['rows']]; s.x0 = rows[0][0]; s.L = rows[-1][0]
        else: rows = sp['nose'] + sp['tail']; s.x0 = 0.0
        a = np.array(rows, float); s.rows = a; k = s.T(a[:, 0])
        # Akima keeps the constant section flat and the nose free of ripples
        s.top_, s.bot_, s.hw_ = [Akima1DInterpolator(k, a[:, i], method='makima') for i in (1, 2, 3)]
        if s.hump:
            hx = [0, 1, 2, 3, 4, 5, 5.8, 6.6, 7.5, 9, 11, 14, s.hump[0], (s.hump[0] * 2 + s.hump[1]) / 3, (s.hump[0] + s.hump[1] * 2) / 3, s.hump[1], s.L]
            hm = [-.95, .47, 1.08, 1.6, 1.98, 2.35, 2.62, 2.84, 3.0, 3.14, 3.22, 3.25, 3.25, 3.25, 3.25, 3.25, 3.25]
            hu = [-.95, .47, 1.10, 1.66, 2.20, 2.75, 3.32, 3.86, 4.18, 4.42, 4.53, 4.55, 4.55, 4.22, 3.62, 3.1, 1.5]
            hr = [.0, .9, 1.25, 1.5, 1.68, 1.80, 1.86, 1.92, 1.97, 2.02, 2.05, 2.05, 2.05, 2.05, 2.05, 2.05, 1.0]
            kk = s.T(np.array(hx, float)); s.hm, s.hu, s.hr = [Akima1DInterpolator(kk, v, method='makima') for v in (hm, hu, hr)]
    def T(s, x): x = np.asarray(x, float); return np.sqrt(np.maximum(x - s.x0, 0)) - np.sqrt(np.maximum(s.L - x, 0))
    def top(s, x):
        t = s.top_(s.T(x)); return np.maximum(t, s.hu(s.T(x))) if s.hump else t
    def bot(s, x): return s.bot_(s.T(x))
    def hw(s, x): return s.hw_(s.T(x))
    def ring(s, x, phi):
        """Lateral and height (relative to C) of the section at x for polar angles phi (0 = top)."""
        sp, cp = np.sin(phi), np.cos(phi); b = float(s.bot(x)); w = max(float(s.hw(x)), 1e-4)
        if s.hump and x < s.hump[1] + .01:
            k = s.T(x); t = min(float(s.hm(k)), float(s.top_(k)) if x > 20 else 9); up = float(s.hu(k)); ru = max(float(s.hr(k)), 1e-3)
            yc = .5 * (t + b) + .2 * (t - b); a_up = t - yc; a_dn = yc - b
            r = 1 / np.sqrt((sp / w) ** 2 + (cp / np.where(cp > 0, max(a_up, 1e-4), max(a_dn, 1e-4))) ** 2)
            c = up - ru - yc; q = ru * ru - (c * sp) ** 2; r2 = np.where(q > 0, c * cp + np.sqrt(np.maximum(q, 0)), 0)
            k2 = .10; r = np.where(r2 > 0, np.logaddexp(r / k2, np.maximum(r2, 0) / k2) * k2 - k2 * .69 * np.exp(-np.abs(r - r2) / k2), r)
            r = np.maximum(r, 1e-4) if x > .01 else r * 0 + 1e-4
            return r * sp, yc + r * cp
        t = float(s.top(x)); yc = (t + b) / 2; hh = max((t - b) / 2, 1e-4); n = s.n
        r = (np.abs(sp / w) ** n + np.abs(cp / hh) ** n) ** (-1 / n)
        return r * sp, yc + r * cp
    def phi_at(s, x, h):
        phi = np.linspace(0, np.pi, 721); l, hh = s.ring(x, phi); return float(np.interp(-h, -hh, phi))
    def phi_lat(s, x, lat):
        phi = np.linspace(0, np.pi / 2, 721); l, hh = s.ring(x, phi); return float(np.interp(lat, l, phi))
    def arc(s, lat, h):
        """Signed distance along the skin from the level h = 0 (relative to C), up positive; arrays along phi 0..pi."""
        d = np.concatenate([[0], np.cumsum(np.hypot(np.diff(lat), np.diff(h)))]); return np.interp(0, -h, d) - d
    def stations(s, q):
        nose, mid, tl = [(46, 2.0, 30), (18, 6.0, 12), (7, 20.0, 5)][q]
        if 'rows' in s.sp: return np.unique(np.concatenate([np.linspace(s.x0, s.L, [60, 24, 10][q]), s.rows[:, 0] if q < 2 else s.rows[::3, 0]]))
        xn = s.sp['nose'][-1][0]; xt = s.sp['tail'][0][0]
        a = xn * np.linspace(0, 1, nose + 1) ** 1.75; b = np.linspace(xn, xt, max(2, int((xt - xn) / mid) + 1)); c = np.linspace(xt, s.L, tl + 1)
        if s.hump: b = np.unique(np.concatenate([b, np.linspace(s.hump[0] - 1, s.hump[1] + 1, [20, 10, 4][q])]))
        return np.unique(np.round(np.concatenate([a, b, c]), 4))
    def surface(s, q):
        half = [40, 14, 6][q]; X = s.stations(q); phi = np.linspace(0, np.pi, half + 1)
        P = np.zeros((len(X), 2 * half + 1, 3)); A = np.zeros(P.shape[:2])
        for i, x in enumerate(X):
            l, h = s.ring(x, phi); a = s.arc(l, h)
            P[i, :half + 1] = np.stack([l, h + s.C, np.full_like(l, x)], -1); A[i, :half + 1] = a
            P[i, half:] = np.stack([-l[::-1], h[::-1] + s.C, np.full_like(l, x)], -1); A[i, half:] = a[::-1]
        return P, A

def bake_cockpit(name, fus, panes):
    """Signed distance (metres) to the glass in (x, arc) space, plus the flat pane normal: rgb = normal of the right side, a = 0.5 + d / 0.24."""
    from scipy.spatial import cKDTree
    pts = []
    corners = []
    for p in panes:
        c = []
        for k, x, v in p:
            ph = fus.phi_lat(x, v) if k == 't' else fus.phi_at(x, v); l, h = fus.ring(x, np.array([ph])); c.append((float(l[0]), float(h[0]) + fus.C, x))
        corners.append(np.array(c))
    allc = np.vstack(corners); x0 = allc[:, 2].min() - .22; x1 = allc[:, 2].max() + .22
    W, H = 512, 256; X = np.linspace(x0, x1, W); phi = np.linspace(0, 2.2, 400)
    rows = [fus.ring(x, phi) for x in X]; arcs = [fus.arc(l, h) for l, h in rows]
    s1 = max(a.max() for a in arcs) + .02; s0 = min(np.interp(-(c[:, 1].min() - fus.C), -rows[W // 2][1], arcs[W // 2]) for c in corners) - .30
    SS = np.linspace(s1, s0, H); G = np.zeros((H, W, 3)); PH = np.zeros((H, W))
    for i in range(W):
        ph = np.interp(-SS, -arcs[i], phi); l, h = fus.ring(X[i], ph); G[:, i] = np.stack([l, h + fus.C, np.full(H, X[i])], -1); PH[:, i] = ph
    XX = np.tile(X, (H, 1)); mask = np.zeros((H, W), bool); sd = np.full((H, W), 9.0); nrm = np.zeros((H, W, 3)); nrm[..., 1] = 1
    best = np.full((H, W), 9.0)
    for c in corners:
        # polygon in (x, phi) with edges following the straight 3D line between corners
        poly = []
        for k in range(len(c)):
            for t in np.linspace(0, 1, 24, endpoint=False):
                p = c[k] * (1 - t) + c[(k + 1) % len(c)] * t; t_, b_ = float(fus.top(p[2])), float(fus.bot(p[2]))
                l, h = fus.ring(p[2], phi); a = np.arctan2(l, h - p[1] + fus.C + 0) if False else phi
                yc = None
                # nearest angle on the ring to the point direction from the section middle
                m = (h.max() + h.min()) / 2; ang = np.arctan2(l, h - m); pa = np.arctan2(p[0], p[1] - fus.C - m); poly.append((p[2], float(np.interp(pa, ang, phi))))
        poly = np.array(poly); ins = np.zeros((H, W), bool); j = len(poly) - 1
        for i in range(len(poly)):
            a, b = poly[i], poly[j]; cr = (a[1] > PH) != (b[1] > PH)
            with np.errstate(divide='ignore', invalid='ignore'): ins ^= cr & (XX < (b[0] - a[0]) * (PH - a[1]) / (b[1] - a[1] + 1e-12) + a[0])
            j = i
        ring3 = []
        for x, ph in poly:
            l, h = fus.ring(x, np.array([ph])); ring3.append((l[0], h[0] + fus.C, x))
        ring3 = np.array(ring3); dd = np.vstack([ring3 * (1 - t) + np.roll(ring3, -1, 0) * t for t in (0, .25, .5, .75)])
        dist = cKDTree(dd).query(G.reshape(-1, 3))[0].reshape(H, W); d = np.where(ins, dist, -dist)
        # rounded pane corners
        d = d - .0
        ce = c.mean(0); _, _, vt = np.linalg.svd(c - ce); n = vt[2]; n = n if n @ (ce - np.array([0, fus.C, ce[2] + 1.0])) > 0 else -n
        up = -d < best; best = np.where(up, -d, best); nrm[up] = n
        sd = np.minimum(sd, -d) if len(corners) == 1 else np.where(-d < sd, -d, sd)
    from PIL import Image
    a = np.clip(.5 - sd / .24, 0, 1); img = np.dstack([nrm * .5 + .5, a]); Image.fromarray((img * 255 + .5).astype('u1'), 'RGBA').save(f'{OUT}/cockpit_{name}.png', optimize=True)
    return [round(float(v), 4) for v in (x0, x1, s0, s1)]

# ---------------------------------------------------------------- wings and tails
def foil(f, tc, camber, side):
    f = np.asarray(f, float); t = 5 * tc * (.2969 * np.sqrt(f) - .126 * f - .3516 * f ** 2 + .2843 * f ** 3 - .1036 * f ** 4) + .0012 * f
    c = camber * (4 * f * (1 - f) + 1.3 * np.maximum(f - .55, 0) * (1 - f) * 4)
    return c + side * t

class Lift:
    """Wing-like surface. rows: (span coordinate, LE point xyz, chord, t/c, cant deg, incidence deg)."""
    def __init__(s, rows, camber=0.0): s.rows = rows; s.camber = camber; s.u = np.array([r[0] for r in rows])
    def at(s, u, f, side):
        r = s.rows; i = int(np.clip(np.searchsorted(s.u, u, side='right') - 1, 0, len(r) - 2)); t = (u - s.u[i]) / (s.u[i + 1] - s.u[i])
        a, b = r[i], r[i + 1]; le = a[1] * (1 - t) + b[1] * t; c, tc, cant, inc = [a[k] * (1 - t) + b[k] * t for k in range(2, 6)]
        cr = np.radians(cant); th = V(-np.sin(cr), np.cos(cr), 0); ir = np.radians(inc); cd = V(0, 0, np.cos(ir)) - th * np.sin(ir); td = th * np.cos(ir) + V(0, 0, np.sin(ir))
        f = np.asarray(f, float); z = foil(f, tc, s.camber, side)
        return le + np.multiply.outer(f * c, cd) + np.multiply.outer(z * c, td)
    def chord(s, u): return float(np.interp(u, s.u, [r[2] for r in s.rows]))

def lift_mesh(L, U, regions, q, mat_of, spoil=(), slat=None, tip=True, root_cap=False):
    """regions: list of dict(name, u0, u1, f) cut out as moving parts. Returns body mesh, {name: (mesh, A, B)} with hinge line points."""
    fr = {0: [0, .003, .010, .022, .045, .08, .12, .19, .28, .38, .48, .58, .68, .78, .88, .95, 1], 1: [0, .012, .045, .12, .28, .5, .75, 1], 2: [0, .06, .35, 1]}[q]
    cut = sorted(set([r['f'] for r in regions] + [x['f0'] for x in spoil] + ([.12, .045] if slat else [])))
    base = [f for f in fr if all(abs(f - c) > .022 or f in (0, 1) for c in cut)]; fs = np.array(sorted(base + cut)); n = len(fs)
    cols = [(1, f) for f in fs[::-1]] + [(-1, f) for f in fs[1:]]
    U = np.unique(np.round(np.concatenate([U, [r['u0'] for r in regions], [r['u1'] for r in regions], [x['u0'] for x in spoil], [x['u1'] for x in spoil], list(slat) if slat else []]), 4))
    P = np.zeros((len(U), len(cols), 3))
    for i, u in enumerate(U):
        P[i, :n] = L.at(u, fs[::-1], 1); P[i, n - 1:] = L.at(u, fs, -1)[0:]
    F = np.array([f * sd for sd, f in cols])
    dj = np.gradient(P, axis=1); di = np.gradient(P, axis=0); N = norm(np.cross(dj, di))
    flip = np.sum(N[len(U) // 2, n // 2] * (P[len(U) // 2, n // 2] - P[len(U) // 2, -(n // 2)])) < 0
    if flip: N = -N
    a, b = len(U) - 1, len(cols) - 1; ci, cj = np.meshgrid(np.arange(a), np.arange(b), indexing='ij'); um = (U[:-1] + U[1:]) / 2; fm = (F[:-1] + F[1:]) / 2
    fm[n - 2] = max(fm[n - 2], 1e-3); fm[n - 1] = min(fm[n - 1], -1e-3) # LE cells
    owner = np.full((a, b), -1)
    for k, r in enumerate(regions):
        owner[((um[ci] > r['u0']) & (um[ci] < r['u1']) & (np.abs(fm[cj]) > r['f']))] = k
    mats = np.vectorize(lambda i, j: mat_of(um[i], fm[j]))(ci, cj)
    ARC = np.tile(F, (len(U), 1))
    def emit(m, sel, mat, off=0.0, P_=None, rev=False):
        i, j = ci[sel], cj[sel]; w = b + 1; v0 = i * w + j; T = np.concatenate([np.stack([v0, v0 + 1, v0 + w], -1), np.stack([v0 + 1, v0 + w + 1, v0 + w], -1)])
        if len(T) == 0: return
        Q = ((P if P_ is None else P_) + N * off).reshape(-1, 3); fnn = np.cross(Q[T[0, 1]] - Q[T[0, 0]], Q[T[0, 2]] - Q[T[0, 0]])
        fnn = np.cross(Q[T[:, 1]] - Q[T[:, 0]], Q[T[:, 2]] - Q[T[:, 0]]); sg = np.sum(np.einsum('ij,ij->i', fnn, N.reshape(-1, 3)[T[:, 0]]))
        if (sg < 0) != rev: T = T[:, ::-1]
        m.raw(Q, N.reshape(-1, 3) * (-1 if rev else 1), T, mat, ARC)
    body = Mesh(); parts = {}
    for mt in np.unique(mats): emit(body, (owner == -1) & (mats == mt), int(mt))
    def ring_af(i, f, inset=0.0):
        """airfoil section outline aft of fraction f at station i: upper from hinge to TE then lower back."""
        up = [j for j in range(n) if F[j] >= f - 1e-6][::-1]; lo = [j for j in range(n, 2 * n - 1) if -F[j] >= f - 1e-6]; return P[i, up + lo]
    for k, r in enumerate(regions):
        i0 = int(np.argmin(abs(U - r['u0']))); i1 = int(np.argmin(abs(U - r['u1']))); m = Mesh(); f = r['f']; ju = int(np.argmin(abs(F[:n] - f))); jl = n - 1 + int(np.argmin(abs(-F[n - 1:] - f)))
        sel = owner == k; pm = int(np.bincount(mats[sel].astype(int)).argmax()); gap = min(.018, .15 * (U[i1] - U[i0]))
        P2 = P.copy(); span = lambda i, o: P[i] + (P[o] - P[i]) * gap / max(np.linalg.norm(P[o, 0] - P[i, 0]), 1e-6)
        P2[i0] = span(i0, i0 + 1); P2[i1] = span(i1, i1 - 1); cg = .012 if q == 0 else .004
        P2[:, ju] = P2[:, ju] * (1 - cg * 4) + P2[:, ju - 1] * cg * 4; P2[:, jl] = P2[:, jl] * (1 - cg * 4) + P2[:, jl + 1] * cg * 4
        emit(m, sel, pm, P_=P2)
        idx = range(i0, i1 + 1)
        if q < 2:
            up, lo = P2[i0:i1 + 1, ju], P2[i0:i1 + 1, jl]; mid = (up + lo) / 2; th = np.linalg.norm(up - lo, axis=1); fw = norm(P[i0:i1 + 1, n - 1] - mid)
            ang = np.linspace(np.pi / 2, -np.pi / 2, 5 if q == 0 else 3); nose = np.stack([mid + (up - mid) * np.sin(t) + fw * (th * .45 * np.cos(t))[:, None] for t in ang], 1); m.grid(nose, pm, orient=fw.mean(0))
            for i, d in ((i0, -1), (i1, 1)):
                jj = [j for j in range(n) if j <= ju][::-1] + [j for j in range(n, 2 * n - 1) if j >= jl]; m.cap(P2[i, jj], pm, norm(P[i1, ju] - P[i0, ju]) * d)
                up2 = [j for j in range(n) if j <= ju][::-1]; body.cap(P[i, jj], DARK, norm(P[i1, ju] - P[i0, ju]) * -d)
            cove = np.stack([P[i0:i1 + 1, ju], P[i0:i1 + 1, jl]], 1); body.grid(cove, DARK, orient=-fw.mean(0))
        parts[r['name']] = (m, (P[i0, ju] + P[i0, jl]) / 2, (P[i1, ju] + P[i1, jl]) / 2)
    for x in spoil:
        i0 = int(np.argmin(abs(U - x['u0']))); i1 = int(np.argmin(abs(U - x['u1']))); j1 = int(np.argmin(abs(F[:n] - x['f0']))); j0 = int(np.argmin(abs(F[:n] - x['f1']))); m = Mesh()
        sel = (ci >= i0) & (ci < i1) & (cj >= j0) & (cj < j1); emit(m, sel, WING, .010); emit(m, sel, DARK, .002, rev=True)
        e = [P[i0:i1 + 1, j0], P[i0, j0:j1 + 1], P[i1, j0:j1 + 1]]; en = [N[i0:i1 + 1, j0], N[i0, j0:j1 + 1], N[i1, j0:j1 + 1]]; dirs = [P[i0, j0] - P[i0, j1], P[i0, j0] - P[i1, j0], P[i1, j0] - P[i0, j0]]
        for ln, nn, d in zip(e, en, dirs): m.grid(np.stack([ln + nn * .010, ln + nn * .002]), WING, orient=d)
        parts[x['name']] = (m, P[i0, j1], P[i1, j1])
    if slat:
        i0 = int(np.argmin(abs(U - slat[0]))); i1 = int(np.argmin(abs(U - slat[1]))); m = Mesh(); fj = fm[cj]
        sel = (ci >= i0) & (ci < i1) & (fj < .12) & (fj > -.045); emit(m, sel, SLAT, .012); emit(m, sel, DARK, .003, rev=True); parts['slat'] = (m, P[i0, n - 1], P[i1, n - 1])
    if tip:
        e = P[-1]; k = n; mid = (e[:n][::-1] + e[n - 1:]) / 2; ring = np.stack([e[:n][::-1], mid + (P[-1] - P[-2]).mean(0) * .02 / max(np.linalg.norm((P[-1] - P[-2]).mean(0)), 1e-6), e[n - 1:]]); body.grid(ring, int(mats[-1, n // 2]), orient=(P[-1] - P[-2]).mean(0), arc=np.stack([fs, fs * 0, -fs]))
    return body, parts

def wing_rows(w, half):
    """Expands the wing table to stations including the wingtip device. half = half span from the type table."""
    st = w['st']; b = st[-1][0]; rows = []
    def h(y):
        k = max(y - w['y0'], 0) if w.get('flat_in') else y - w['y0']; return w['h0'] + k * np.tan(np.radians(w['dih'])) + w['flex'] * max(0, (y - w['y0']) / (b - w['y0'])) ** 2
    ys = sorted(set([s[0] for s in st] + list(np.round(np.linspace(st[1][0], b, 9), 3)) if w['flex'] else [s[0] for s in st]))
    for y in ys:
        x, c, tc = [np.interp(y, [s[0] for s in st], [s[k] for s in st]) for k in (1, 2, 3)]; rows.append([y, V(y, h(y), x), c, tc, w['dih'] * (0 if y == 0 else 1), 3.2 - 3.6 * y / b])
    y1, x1, c1, tc1 = st[-1]; h1 = h(b); t_ = w['tip']; out = half - y1 - .02; dih = np.degrees(np.arctan2(h(b) - h(b - .5), .5)); u = y1
    if t_['kind'] in ('sharklet', 'blended'):
        out -= .03; k = .80 if t_['kind'] == 'sharklet' else .62; pts = [V(y1, h1), V(y1 + out * k, h1 + out * k * np.tan(np.radians(dih + 2))), V(y1 + out, h1 + t_['h'])]; pv = pts[0]
        for t in np.linspace(0, 1, 11)[1:]:
            p = pts[0] * (1 - t) ** 2 + 2 * pts[1] * t * (1 - t) + pts[2] * t * t; d = 2 * (1 - t) * (pts[1] - pts[0]) + 2 * t * (pts[2] - pts[1]); u += np.linalg.norm(p - pv); pv = p
            c = c1 + (t_['chord'] - c1) * t ** .85; rows.append([u, V(p[0], p[1], x1 + t_['sweep'] * t ** 1.25 + (c1 - c) * .06), c, tc1 * (1 - .25 * t), np.degrees(np.arctan2(d[1], d[0])), 0])
    elif t_['kind'] == 'raked':
        for t in np.linspace(0, 1, 9)[1:]:
            c = c1 + (t_['chord'] - c1) * t ** .82; rows.append([y1 + out * t, V(y1 + out * t, h1 + out * t * np.tan(np.radians(dih)) + t_['rise'] * t ** 2, x1 + t_['sweep'] * t ** 1.22), c, tc1 * (1 - .15 * t), dih, 0])
    else:
        for t in (.35, .62, .83, .96, 1.0):
            k = np.sqrt(max(0, 1 - t * t)) * .72 + .28; rows.append([y1 + out * t, V(y1 + out * t, h1 + out * t * np.tan(np.radians(dih)), x1 + c1 * (1 - k) * .55), c1 * k, tc1 * (.45 + .55 * k), dih, 0])
    return rows, y1

def hinge_frame(A, B, down=0.0, aft=0.0):
    x = norm(B - A); z = norm(V(0, 0, 1) - x * x[2]); y = np.cross(z, x); M = np.eye(4); M[:3, 0] = x; M[:3, 1] = y; M[:3, 2] = z; M[:3, 3] = A - y * down + z * aft; return M

def flip_frame(M):
    """Hinge frame of the mirrored part; its X axis still points to +X so the same angle moves both sides the same way."""
    x = M[:3, 0] * (1, -1, -1); x = np.array([M[0, 0], -M[1, 0], -M[2, 0]]); o = M[:3, 3] * (-1, 1, 1); z = M[:3, 2] * (-1, 1, 1); z = norm(z); y = np.cross(z, x); R = np.eye(4); R[:3, 0] = x; R[:3, 1] = y; R[:3, 2] = z; R[:3, 3] = o; return R

# ---------------------------------------------------------------- the aircraft
class Build:
    def __init__(s, name, q):
        s.name = name; s.q = q; s.sp = S[name]; s.T = TABLE[name]; s.fus = Fus(s.sp); s.body = Mesh(); s.nodes = []; s.wells = Mesh(); s.meta = {}
        s.n = [48, 20, 10][q]
    def node(s, name, M, mesh, parent=None):
        nd = Node(name, M, mesh); (parent.kids if parent else s.nodes).append(nd); return nd
    def pair(s, name, M, mesh, lod=0):
        """Adds right and mirrored left part, or bakes both into the body when this LOD does not animate it."""
        if s.q > lod: s.body.merge(mesh); s.body.merge(mirror(mesh)); return
        s.node(name + '_R', M, mesh); s.node(name + '_L', flip_frame(M), mirror(mesh))

    def fuselage(s):
        P, A = s.fus.surface(s.q); n = P.shape[1]; ga = s.sp.get('ga')
        s.body.grid(P, FUS, arc=A)
        ring = P[-1][:-1]; s.body.cap(ring, EXH if not ga else FUS, V(0, 0, 1))
        if ga: s.body.cap(P[0][:-1], FUS, V(0, 0, -1))
        f = s.sp['fair'] if 'fair' in s.sp else None
        if f:
            k = [40, 16, 6][s.q]; na = [28, 12, 6][s.q]; t = np.linspace(0, 1, k + 1); X = f['x0'] + t * (f['x1'] - f['x0']); G = []
            for ti, x in zip(t, X):
                e = smooth(ti / .28) * smooth((1 - ti) / .36); fb = s.fus.C + float(s.fus.bot(x)); fw = float(s.fus.hw(x)); sp = f.get('sponson'); cy = s.fus.C - s.sp['R'] * (.42 if not sp else .62)
                w = fw * .55 + (f['w'] - fw * .55) * e ** .6; bt = fb + .12 + (f['bot'] - fb - .12) * e ** .7; up = s.sp['R'] * (.55 if not sp else .32) * (.5 + .5 * e); n_ = 2.7 if not sp else 2.4
                a = np.linspace(0, 2 * np.pi, na * 2 + 1); sa, ca = np.sin(a), np.cos(a); hh = np.where(ca > 0, up, cy - bt); r = (np.abs(sa / w) ** n_ + np.abs(ca / hh) ** n_) ** (-1 / n_)
                G.append(np.stack([r * sa, cy + r * ca, np.full_like(a, x)], -1))
            s.body.grid(np.array(G), BELLY)
            s.body.cap(G[0][:-1], BELLY, V(0, 0, -1)); s.body.cap(G[-1][:-1], BELLY, V(0, 0, 1))
        L = s.sp['L']
        if s.q == 0:
            def blade(x, up, hgt=.32, c=.34):
                y = s.fus.C + float(s.fus.top(x) if up else s.fus.bot(x)); d = 1 if up else -1
                if not up and f and f['x0'] + 1 < x < f['x1'] - 1: y = min(y, f['bot'] + .01)
                plate(s.body, [(0, y - .03 * d, x), (0, y - .03 * d, x + c), (0, y + hgt * d, x + c * .95), (0, y + hgt * d, x + c * .55)], .03, BELLY)
            if not ga:
                k = min(1.0, L / 38.0) ** (.5 if L > 20 else .9)
                for x, up in ((.235, 1), (.47, 1), (.70, 1), (.20, 0), (.27, 0), (.66, 0), (.74, 0)): blade(x * L, up, .30 * k, .36 * k)
                if L > 25: ellipsoid(s.body, (0, s.fus.C + float(s.fus.top(L * .36)) + .01, L * .36), (.10, .05, .22), BELLY) # GPS dome
                for sd in (-1, 1): # pitot probes
                    x = .075 * L if L < 45 else 3.4; l, h = s.fus.ring(x, np.array([s.fus.phi_at(x, -.25 * s.sp['R'])])); tube(s.body, (sd * l[0], h[0] + s.fus.C, x), (sd * (l[0] + .09), h[0] + s.fus.C - .02, x - .02), .012, .012, STRUT, 6); tube(s.body, (sd * (l[0] + .09), h[0] + s.fus.C - .02, x), (sd * (l[0] + .09), h[0] + s.fus.C - .02, x - .16), .012, .008, METAL, 6)
        if s.name in ('A321', 'A333', 'B789', 'B77W') and s.q < 2: # satcom radome
            x = L * (.60 if s.name != 'A321' else .55); y = s.fus.C + s.sp['R']; k = 1.0 if L > 50 else .8
            ellipsoid(s.body, (0, y - .06, x), (.62 * k, .34 * k, 1.7 * k), FUS, [20, 10][s.q], [14, 6][s.q])

    def add_lift(s, L, span, regions, mat_of, names, spoil=(), slat=None, res=(3.2, 1.2, .45), down=.0, lod=1):
        k = max(2, int(span * res[s.q] ** .5 * (1.6 if s.q == 0 else .9)) + 1)
        U = np.linspace(L.u[0], L.u[-1], k) if s.q == 0 else np.linspace(L.u[0], L.u[-1], max(3, k // 2)); U = np.concatenate([U, L.u if s.q < 1 else L.u[::2], L.u[-1:]])
        if s.q == 2: U = np.unique(np.concatenate([L.u[[0, 1]], [np.interp(.4, np.linspace(0, 1, len(L.u)), L.u)], L.u[-3:-2], L.u[-1:]])); regions = []; spoil = (); slat = None
        body, parts = lift_mesh(L, U, regions, s.q, mat_of, spoil, slat); return body, parts

    def wing(s):
        w = s.sp['wing']; rows, y1 = wing_rows(w, s.T['span'] / 2); L = Lift(rows, .012 if not s.sp.get('ga') else .02); s.W = L; q = s.q; boot = w.get('boot'); slat = w['slat']
        fl = w['flaps']; regions = [dict(name='flap%d' % (i + 1), u0=a, u1=b, f=f) for i, (a, b, f, _) in enumerate(fl)] + [dict(name='ail', u0=w['ail'][0], u1=w['ail'][1], f=w['ail'][2])]
        hf = {i: f[2] for i, f in enumerate(fl)}; spoil = []
        for i, (a, b, f0) in enumerate(w['spoil']):
            fh = [f for f in fl if f[0] <= a + .01 and f[1] >= b - .01]; spoil.append(dict(name='spl', u0=a, u1=b, f0=f0, f1=(fh[0][2] if fh else .7)))
        wl = w['tip']['kind'] in ('sharklet', 'blended')
        def mat_of(u, f):
            if wl and u > y1 + .55: return WLET
            if boot and abs(f) < .07: return BOOT
            if abs(f) < .045 and not boot: return METAL
            return WING
        body, parts = s.add_lift(L, y1, regions, mat_of, None, spoil if q < 2 else (), slat if q == 0 else None)
        s.meta['tracks'] = []
        for y, sz in w['tracks']:
            if q == 2: break
            i = [k for k, f in enumerate(fl) if f[0] <= y <= f[1] + .25]; nm = 'flap%d' % (i[0] + 1) if i else None; f = fl[i[0]][2] if i else .72
            c = L.chord(y); p0 = L.at(y, .60 if c < 5 else .66, -1); p1 = L.at(y, 1.0, -1); L_ = np.linalg.norm(p1 - p0) + sz * .55; r = sz * .17; d = norm(p1 - p0 + V(0, -.02 * c, 0)); ctr = p0 + d * L_ / 2 - V(0, r * .55, 0); nn = [12, 6][q]; kk = [16, 6][q]
            t = np.linspace(-1, 1, kk + 1); hx = L.at(y, f, -1)[2]; pr = np.sqrt(np.maximum(0, 1 - np.abs(t) ** 2.4)) * (1 - .18 * t); ca, sa = circle(nn); up = norm(np.cross(d, V(1, 0, 0))); up = up if up[1] > 0 else -up
            G = np.stack([ctr + d * (a * L_ / 2) + np.outer(ca * r * .62 * b, V(1, 0, 0)) + np.outer(sa * r * 1.25 * b, up) for a, b in zip(t, pr)]); zc = (ctr + np.outer(t * L_ / 2, d))[:, 2]; cutk = int(np.searchsorted(zc, hx + .1 * sz)); cutk = min(max(cutk, 2), kk - 1)
            body.grid(G[:cutk + 1], WING, orient='vol'); (parts[nm][0] if nm in parts else body).grid(G[cutk:], WING)
            if nm in parts: parts[nm][0].cap(G[cutk][:-1], DARK, -d)
        s.body.merge(body); s.body.merge(mirror(body))
        for k, (m, A, B) in parts.items():
            if k == 'slat': s.pair('slat', hinge_frame(A, B), m); continue
            if k.startswith('flap'): c = L.chord(fl[int(k[4]) - 1][0]); s.pair(k, hinge_frame(A, B, down=.045 * c), m, 1)
            elif k == 'spl': s.pair('spl', hinge_frame(A, B), m, 1)
            else: s.pair(k, hinge_frame(A, B), m)
        tp = L.rows[-1]; y1i = [r for r in L.rows if r[0] <= y1 + .01][-1]
        s.tip_le = y1i[1]; s.meta['tip'] = [round(float(v), 3) for v in L.at(L.u[-1], .75, 1)]; s.meta['nav'] = [round(float(v), 3) for v in (L.at(y1 + (.12 if wl else (L.u[-1] - y1) * .55), .02, 1))]
        kn = np.array((.06, .035, .14)) * (1 if s.sp['L'] > 20 else .5)
        if q == 0: ellipsoid(s.body, V(*s.meta['nav']) + (0, 0, -.01), kn, LENS, 10, 6, ex=1); ellipsoid(s.body, V(*s.meta['nav']) * (-1, 1, 1), kn, LENS, 10, 6, ex=0)
        s.meta['wing'] = [round(float(L.at(y1 * .55, .3, 1)[k]), 3) for k in range(3)]; s.meta['flap_end'] = [round(float(v), 3) for v in L.at(fl[-1][1], 1.0, 1)]
        s.meta['wing_root'] = [round(float(v), 3) for v in L.at(w['st'][1][0] + .45, .03, 1)]

    def tails(s):
        sp = s.sp; f = sp['fin']; h = sp['hstab']; q = s.q; (h0, x0, c0, t0), (h1, x1, c1, t1) = f['st']; ht = s.T['height']; tt = h.get('ttail'); ga = sp.get('ga')
        if tt: h1t = h1
        else: h1t = ht
        h1 = h1t if not tt else h1; rows = [[h0, V(0, h0, x0), c0, t0, 90, 0]]; tipd = .16 if not ga else .06
        for t in np.linspace(0, 1, 5)[1:]: rows.append([h0 + (h1 - tipd - h0) * t, V(0, h0 + (h1 - tipd - h0) * t, x0 + (x1 - x0) * t), c0 + (c1 - c0) * t, t0 + (t1 - t0) * t, 90, 0])
        sl = (x1 - x0) / (h1 - h0)
        for a, k in ((.5, .95), (.85, .82), (1.0, .66)): rows.append([h1 - tipd + tipd * a, V(0, h1 - tipd + tipd * a, x1 + c1 * (1 - k) * .75 + sl * tipd * a), c1 * k, t1 * k, 90, 0])
        L = Lift(rows); ft = s.fus.C + float(s.fus.top(min(x0 + c0 * f['rud'], s.fus.L - .1))); r0 = ft + (.12 if not ga else .02); s.F = L
        body, parts = s.add_lift(L, h1 - h0, [dict(name='rudder', u0=max(r0, h0 + .05), u1=h1 - tipd - (.05 if not tt else .5), f=f['rud'])], lambda u, ff: (METAL if not tt or not sp['wing'].get('boot') else BOOT) if abs(ff) < .035 and not ga else TAIL, None)
        s.body.merge(body); R = parts.get('rudder')
        if R:
            if q == 0:
                M = hinge_frame(R[1], R[2]); s.node('rudder', M, R[0])
            else: s.body.merge(R[0])
        if f['dorsal'] and q < 2: # fillet ahead of the fin
            dx, dh = f['dorsal']; b0 = s.fus.C + float(s.fus.top(dx + .3)); le = lambda hh: x0 + (x1 - x0) * (hh - h0) / (h1 - h0); rr = []
            for t in np.linspace(0, 1, 9 if q == 0 else 5):
                hh = (b0 - .35) + (dh - b0 + .35) * t; xl = le(hh) - (le(b0) - dx) * (1 - t) ** 1.9 * (1 if t else 1); xe = le(hh) + c0 * .16; ch = xe - xl; rr.append([hh, V(0, hh, xl), ch, min(.16, .42 / ch * (sp['L'] / 38) ** .5 * (1 - .35 * t)), 90, 0])
            b2, _ = lift_mesh(Lift(rr), np.array([r[0] for r in rr]), [], q, lambda u, ff: TAIL); s.body.merge(b2)
        (y0, hx0, hc0, a0), (y1, hx1, hc1, a1) = h['st']; dih = np.tan(np.radians(h['dih'])); rows = []; tipd = .12 if not ga else .05
        for t in np.linspace(0, 1, 4): y = y0 + (y1 - tipd - y0) * t; rows.append([y, V(y, h['h0'] + (y - y0) * dih, hx0 + (hx1 - hx0) * t), hc0 + (hc1 - hc0) * t, a0 + (a1 - a0) * t, h['dih'], 0])
        for a, k in ((.6, .92), (1.0, .7)): y = y1 - tipd + tipd * a; rows.append([y, V(y, h['h0'] + (y - y0) * dih, hx1 + hc1 * (1 - k) * .7), hc1 * k, a1 * k, h['dih'], 0])
        L = Lift(rows); s.H = L; fw = float(np.interp(hx0 + hc0 * .8, s.fus.stations(0), [float(s.fus.hw(x)) for x in s.fus.stations(0)])) if not tt else .1
        u0 = max(y0 + .05, fw * .9 + .06); body, parts = s.add_lift(L, y1 - y0, [dict(name='elev', u0=u0, u1=y1 - tipd - .06, f=h['elev'])], lambda u, ff: (BOOT if h.get('boot') else METAL) if abs(ff) < .045 and not ga else HST, None)
        s.body.merge(body); s.body.merge(mirror(body))
        for k, (m, A, B) in parts.items(): s.pair(k, hinge_frame(A, B), m)
        if tt: ellipsoid(s.body, (0, h['h0'], tt[0] + tt[1] / 2 + .15), (tt[2] * .8, tt[2] * .85, tt[1] / 2 + .25), TAIL, [20, 10, 6][q], [14, 8, 4][q])
        s.meta['fin_top'] = [0, round(ht, 3), round(x1 + c1 * .5, 3)]; s.meta['fin'] = [round(v, 3) for v in (h0, x0, c0, h1, x1, c1)]; s.meta['hstab'] = [round(v, 3) for v in (h['h0'], hx0, hc0, y1, hx1, hc1)]

    def engine(s, i, e, side):
        q = s.q; n = s.n; R, L = e['R'], e['L']; c = V(side * e['y'], e['h'], e['x']); ax = norm(V(-side * .018 if not e.get('rear') else 0, -.022 if not e.get('rear') else -.03, 1)); Rh = .865 * R; Rx = e['Rx']; Rf = .84 * R; tf = min(.30 * L, .85 * R); idx = i
        flat = e.get('flat', 1.0)
        def warp(P):
            if flat == 1.0: return P
            d = P - c; t = d @ ax; ce = c + t[..., None] * ax; o = P - ce; k = 1 - (1 - flat) * (1 - smooth((t / L - .45) / .5)); low = o[..., 1] < 0
            o = o.copy(); o[..., 1] = np.where(low, o[..., 1] * (k if np.ndim(k) else k), o[..., 1]); o[..., 0] *= 1 + (1 - k) * .16; return ce + o
        up = V(0, 1, 0); rv = dict(n=n, up=up, warp=warp); lip = .045 * R
        def outer(t): # t in 0..1 of L
            t = np.asarray(t, float); a = Rh + (R - Rh) * np.sqrt(np.clip(1 - (1 - np.clip(t / .30, 0, 1)) ** 2.3, 0, 1)); b = R + (Rx - R) * np.clip((t - .42) / .58, 0, 1) ** 1.65; return np.where(t < .30, a, b)
        ts = [np.array([0, .004, .012, .028, .055, .10, .17, .25, .34, .44, .55]), np.array([0, .02, .06, .16, .32, .55]), np.array([0, .10, .35])][q]
        nk = [4, 2, 1][q]
        pr = [(t * L, float(outer(t))) for t in ts]
        if q == 2: revolve(s.body, c, ax, pr + [(L, Rx)], NAC, **rv)
        else: revolve(s.body, c, ax, pr[:nk + 1], METAL, **rv); revolve(s.body, c, ax, pr[nk:], NAC, **rv)
        inn = [[(0, Rh), (.006 * L, Rh - .02 * R), (.02 * L, Rh - .045 * R), (.05 * L, .805 * R), (.12 * L, .795 * R), (tf, Rf), (tf + .12, Rf)], [(0, Rh), (.03 * L, .81 * R), (tf, Rf)], [(0, Rh), (tf, Rf)]][q]; kk = [3, 1, 0][q]
        if kk: revolve(s.body, c, ax, inn[:kk + 1], METAL, inside=True, **rv)
        revolve(s.body, c, ax, inn[kk:], DUCT, inside=True, **rv)
        # fan
        if q == 0:
            revolve(s.body, c, ax, [(tf + .10, Rf), (tf + .11, .01)], DARK, n=n, up=up, inside=False, flat=True) if False else s.body.cap(revolve(Mesh(), c, ax, [(tf + .16, Rf), (tf + .17, Rf)], DARK, n=n, up=up)[0][:-1], DARK, -ax)
            M = np.eye(4); u = norm(np.cross(ax, up)); M[:3, 0] = -u; M[:3, 2] = ax; M[:3, 1] = np.cross(ax, -u); M[:3, 3] = c + ax * tf; fm = Mesh(); nb = e['blades']; rr = np.linspace(.26, .985, 5) * Rf
            for b in range(nb):
                a0 = 2 * np.pi * b / nb; G = []
                for r in rr:
                    k = (r / Rf - .26) / .72; tw = np.radians(28 + 34 * k); w = 2 * np.pi * rr[2] / nb * 1.05 * (.75 + .5 * k); bow = .10 * np.sin(k * np.pi) + .12 * k; row = []
                    for v in (-.5, 0, .5):
                        da = v * w * np.sin(tw) / r + bow * .6; dz = v * w * np.cos(tw) + .02 * np.cos(v * np.pi); row.append((np.cos(a0 + da) * r, np.sin(a0 + da) * r, dz))
                    G.append(row)
                G = np.array(G) @ M[:3, :3].T + M[:3, 3]; T_ = np.array([(k * 3 + j, k * 3 + j + 1, k * 3 + j + 3) for k in range(4) for j in range(2)] + [(k * 3 + j + 1, k * 3 + j + 4, k * 3 + j + 3) for k in range(4) for j in range(2)]); Q = G.reshape(-1, 3); fn = np.cross(Q[T_[:, 1]] - Q[T_[:, 0]], Q[T_[:, 2]] - Q[T_[:, 0]]); vn = weld_normals(Q, T_, fn)
                fm.raw(Q, vn, T_, FAN, np.tile(rr[:, None] / Rf, (1, 3))); fm.raw(Q, -vn, T_[:, ::-1], FAN, np.tile(rr[:, None] / Rf, (1, 3)))
            sr = .30 * Rf; prf = [(-.50 * sr * 2.0 * (1 - k) + .04, sr * np.sin(k * np.pi / 2) ** .9) for k in np.linspace(0, 1, 9)]; spm = Mesh(); ca = np.linspace(0, 1, 33)
            revolve(spm, M[:3, 3], ax, prf, SPIN, n=32, up=up, arc=np.stack([ca + k * .9 for k in np.linspace(0, 1, 9)])); fm.merge(spm); fm.arc[-1] = spm.arc[0]
            s.node('fan_%d' % idx, M, fm)
            d = Mesh(); PB = revolve(Mesh(), c + ax * (tf - .03), ax, [(0, .28 * Rf), (.02, Rf * .99)], BLUR, n=n, up=up); d.grid(PB, BLUR, orient=-ax, arc=np.stack([np.full(n + 1, .28), np.ones(n + 1)])); sp2 = Mesh(); revolve(sp2, M[:3, 3], ax, prf, BLUR, n=24, up=up); d.merge(sp2); s.node('fanblur_%d' % idx, M, d)
        else:
            m = Mesh(); PB = revolve(Mesh(), c + ax * (tf - .02), ax, [(-.35 * Rf if q == 1 else 0, .01), (0, .28 * Rf), (.02, Rf)], BLUR, n=n, up=up); s.body.grid(PB, BLUR, orient=-ax, arc=np.stack([np.zeros(n + 1), np.full(n + 1, .28), np.ones(n + 1)]))
        # rear cowl = reverser sleeve
        if q < 2:
            tr = np.linspace(.55, 1, [9, 4][q]); chev = e.get('chev', 0); m = Mesh(); nn = n if not (chev and q == 0) else chev * 8
            prf = [(t * L, float(outer(t))) for t in tr] + [(L - .002, Rx - .022)] + [((1 - .30 * k) * L, Rx - .022 + .02 * k) for k in (.5, 1)]
            def wp(P):
                P = warp(P)
                if chev and q == 0:
                    j = np.arange(P.shape[1]); tri = 1 - np.abs(((j / 8.0) % 1) * 2 - 1); k0 = len(tr) - 1
                    for r, amt in ((k0, .16), (k0 + 1, .16), (k0 - 1, .05)): P[r] = P[r] + np.outer(tri * amt * R / 1.6 * 1.3, ax) - np.outer(tri * 0, ax)
                return P
            nr = len(tr); Pm = revolve(Mesh(), c, ax, prf, NAC, n=nn, up=up, warp=wp); m.grid(Pm[:nr], NAC, orient='vol'); m.grid(Pm[nr - 1:nr + 1], METAL, orient=ax); m.grid(Pm[nr:], DARK, inside=True)
            M = np.eye(4); M[:3, 3] = c + ax * .55 * L; u = norm(np.cross(ax, up)); M[:3, 0] = -u; M[:3, 2] = ax; M[:3, 1] = np.cross(ax, -u)
            if q == 0:
                s.node('rev_%d' % idx, M, m); revolve(s.body, c, ax, [(.54 * L, float(outer(.54)) * .99), (.55 * L, float(outer(.6)) * .93), (.80 * L, float(outer(.85)) * .93)], CASC, **rv)
            else: s.body.merge(m)
            Rb = Rx - .02; co = e['core']; t0 = .72 * L
            if co:
                Lc, r0, r1 = co; ring = revolve(Mesh(), c, ax, [(t0, Rb), (t0 + .001, r0 * 1.0)], DARK, n=n, up=up); s.body.grid(ring, DARK, orient=ax)
                revolve(s.body, c, ax, [(t0, r0 * .98), (L, r0 * 1.02), (L + Lc * .35, r0 * .97), (L + Lc * .7, (r0 + r1) / 2), (L + Lc, r1), (L + Lc, r1 - .015)], EXH, n=n, up=up); revolve(s.body, c, ax, [(L + Lc, r1 - .015), (L + Lc * .6, r1 - .01)], DARK, inside=True, n=n, up=up)
                rp = r1 * .66; ring = revolve(Mesh(), c, ax, [(L + Lc * .62, r1), (L + Lc * .62 + .001, rp * .9)], DARK, n=n, up=up); s.body.grid(ring, DARK, orient=ax); revolve(s.body, c, ax, [(L + Lc * .6, rp), (L + Lc, rp), (L + Lc + e['plug'] * .5, rp * .62), (L + Lc + e['plug'] * .92, .05), (L + Lc + e['plug'], .005)], EXH, n=max(12, n // 2), up=up); end = L + Lc
            else:
                ring = revolve(Mesh(), c, ax, [(.70 * L, Rb + .02), (.701 * L, .02)], DARK, n=n, up=up); s.body.grid(ring, DARK, orient=ax); revolve(s.body, c, ax, [(.7 * L, Rx * .42), (.9 * L, Rx * .36), (L + e['plug'] * .2, .10), (L + e['plug'] * .4, .01)], EXH, n=max(12, n // 2), up=up); end = L
        else: end = L; s.body.cap(revolve(Mesh(), c, ax, [(L, Rx), (L + .01, Rx)], EXH, n=n, up=up)[0][:-1], DARK, ax)
        # pylon
        if e.get('rear'):
            x = e['x'] + L * .28; ch = L * .52; W = s.sp['W']; st = [[0, V(W * .6, e['h'] - .10, x - .1), ch * 1.15, .10, 0, 0], [1, V(e['y'] - .55 * R, e['h'], x), ch, .12, 0, 0]]; b, _ = lift_mesh(Lift(st), np.array([0, 1.0]), [], min(q + 1, 2), lambda u, f: PYL, tip=False)
            s.body.merge(b if side > 0 else mirror(b))
        else:
            W = s.W; y = e['y']; xl = float(W.at(y, 0, 1)[2]); ch = W.chord(y); xa = e['x'] + .20 * L; xb = xl + ch * .68; xe = e['x'] + end; k = [16, 7, 3][q]; G = []
            for t in np.linspace(0, 1, k + 1):
                x = xa + (xb - xa) * t; tz = (x - e['x']); on = float(outer(min(tz / L, 1))) if tz < L else Rx * np.clip(1 - (tz - L) / 1.0, 0, 1)
                ctop = e['h'] + on * .97; f = (x - xl) / ch; whl = float(W.at(y, min(max(f, .0), 1), -1)[1]) + .06 * min(1, max(f, 0) * 8)
                g = smooth((x - xa) / (xl - xa + 1e-6)); top = ctop - .05 + (whl - ctop + .05) * g ** 1.15 if x < xl else whl
                if tz < L * .9: bot = e['h']
                else:
                    b0 = e['h'] + (e['core'][1] if e['core'] else Rx * .8) * .8; u = np.clip((x - (e['x'] + L * .9)) / (xb - e['x'] - L * .9), 0, 1); bot = b0 + (whl - .02 - b0) * u ** 1.25
                w_ = (.20 + .055 * R) * (R / 1.4) ** .5 * np.sqrt(np.clip(np.sin(np.pi * np.clip(t * .97 + .03, 0, 1)) ** .7, .02, 1)); top = max(top, bot + .02); mh, hh = (top + bot) / 2, (top - bot) / 2
                a = np.linspace(0, 2 * np.pi, [17, 9, 5][q]); sa, ca = np.sin(a), np.cos(a); r = (np.abs(sa) ** 5 + np.abs(ca) ** 5) ** (-1 / 5.0); G.append(np.stack([side * y + w_ * r * sa, mh + hh * r * ca, np.full_like(a, x)], -1))
            s.body.grid(np.array(G), PYL)
        if q == 0 and not e.get('rear') and R > 1.0: # inboard strake
            sd = -side; a = np.radians(42); o = c + V(sd * np.sin(a), np.cos(a), 0) * R * .985; d = V(sd * np.sin(a), np.cos(a), 0); plate(s.body, [o + ax * L * .30, o + ax * L * .62, o + ax * L * .60 + d * .32 * R * .7, o + ax * L * .50 + d * .32 * R * .7], .02, NAC)

    def props(s):
        p = s.sp['prop']; q = s.q; sides = (0,) if p.get('single') else (-1, 1)
        for i, sd in enumerate(sides):
            c = V(sd * p['y'], p['h'], p['x']); ax = V(0, 0, 1.0); M = np.eye(4); M[:3, 3] = c; m = Mesh(); nb = p['blades']; R = p['R']; single = p.get('single')
            sr = .30 if not single else .17; sl = .62 if not single else .28
            for b in range(nb):
                a0 = 2 * np.pi * b / nb; rr = np.linspace(.12, 1, [9, 5, 3][q]) * R; G = []
                for r in rr:
                    k = r / R; w = (.30 if not single else .17) * (.55 + .9 * np.sin(np.clip((k - .05) * 1.12, 0, 1) * np.pi) ** .7 * (1 - .30 * k)) * (1 if k < .97 else .55); tw = np.radians(72 - 50 * k ** .7); sw = (.10 * k ** 3 * R if not single else 0); th = w * (.20 - .15 * k); row = []
                    for v, t in ((-.5, 0), (-.2, 1), (.25, .8), (.5, 0), (.25, -.35), (-.2, -.45), (-.5, 0)):
                        la = v * w * np.cos(tw) - t * th * .5 * np.sin(tw) + sw; lz = v * w * np.sin(tw) * -1 - t * th * .5 * np.cos(tw); row.append((np.cos(a0) * r - np.sin(a0) * la, np.sin(a0) * r + np.cos(a0) * la, lz))
                    G.append(row)
                m.grid(np.array(G) + c, PROP, arc=np.tile(rr[:, None] / R, (1, 7)))
            n = [28, 14, 8][q]; prf = [(-sl * (1 - k) + .12, sr * np.sin(k * np.pi / 2) ** .8) for k in np.linspace(0, 1, [9, 5, 3][q])] + [(.2, sr)]; revolve(m, c, ax, prf, NAC if not single else FUS, n=n, up=V(0, 1, 0))
            s.node('prop_%d' % (i + 1), M, m)
            d = Mesh(); PB = revolve(Mesh(), c, ax, [(0, .1 * R), (.004, R)], BLUR, n=[48, 24, 12][q], up=V(0, 1, 0)); d.grid(PB, BLUR, orient=V(0, 0, -1), arc=np.stack([np.full(PB.shape[1], .1), np.ones(PB.shape[1])])); s.node('propdisc_%d' % (i + 1), M, d)
            if not single: # turboprop nacelle under the high wing
                x0, x1, hw, hh = p['nac']; G = []; k = [26, 12, 5][q]; wl = float(s.W.at(p['y'], .3, -1)[1])
                for t in np.linspace(0, 1, k + 1):
                    x = x0 + (x1 - x0) * t; g = smooth(t / .16) ** .5; e = smooth((t - .55) / .45); w_ = hw * (.60 + .40 * g) * (1 - .82 * e); top = c[1] + .33 + (wl + .16 - c[1] - .33) * smooth(t / .42); bot = c[1] - (.34 + (hh - .34) * g) * (1 - e) + (wl - .06 - c[1]) * e
                    if x > s.W.at(p['y'], .55, 1)[2]: top = min(top, float(s.W.at(p['y'], min(1, (x - 10.72) / 2.6), 1)[1]) - .03 if x < 13.3 else wl)
                    top = max(top, bot + .05); a = np.linspace(0, 2 * np.pi, [33, 17, 7][q]); sa, ca = np.sin(a), np.cos(a); r = (np.abs(sa) ** 2.8 + np.abs(ca) ** 2.8) ** (-1 / 2.8); G.append(np.stack([c[0] + w_ * r * sa, (top + bot) / 2 + (top - bot) / 2 * r * ca, np.full_like(a, x)], -1))
                s.body.grid(np.array(G), NAC); s.body.cap(G[0][:-1], NAC, V(0, 0, -1))
                if q < 2: # chin intake and exhaust
                    ellipsoid(s.body, (c[0], c[1] - .46, x0 + .20), (.24, .11, .26), DARK, 16, 6); tube(s.body, (c[0] + sd * .40, c[1] + .06, x0 + 2.3), (c[0] + sd * .62, c[1] + .04, x0 + 2.62), .17, .15, EXH, 14)
        if s.sp.get('ga'):
            for sd in (-1, 1): s.body.cap(np.stack([sd * .19 + circle(12, .085)[0][:-1], 1.24 + circle(12, .085)[1][:-1], np.full(12, .293)], -1), DARK, V(0, 0, -1))
            if q < 2: tube(s.body, (.18, .78, 1.0), (.2, .60, 1.14), .035, .035, EXH, 8)

    def wheel(s, m, c, d, w):
        n = [28, 14, 8][s.q]; R = d / 2; ri = .56 * R; h = w / 2
        pr = [(-h * .62, ri), (-h * .9, ri * 1.14), (-h, R * .80), (-h * .86, R * .95), (-h * .5, R), (h * .5, R), (h * .86, R * .95), (h, R * .80), (h * .9, ri * 1.14), (h * .62, ri)] if s.q == 0 else [(-h * .7, ri), (-h, R * .85), (-h * .5, R), (h * .5, R), (h, R * .85), (h * .7, ri)] if s.q == 1 else [(-h, R), (h, R)]
        revolve(m, c, V(1, 0, 0), pr, TIRE, n=n)
        if s.q == 2: m.cap(revolve(Mesh(), c, V(1, 0, 0), [(-h, R), (-h + .01, R)], TIRE, n=n)[0][:-1], HUB, V(-1, 0, 0)); m.cap(revolve(Mesh(), c, V(1, 0, 0), [(h, R), (h + .01, R)], TIRE, n=n)[0][:-1], HUB, V(1, 0, 0)); return
        for sd in (-1, 1):
            pr = [(sd * h * .62, ri), (sd * h * .42, ri * .92), (sd * h * .30, ri * .55), (sd * h * .62, ri * .42), (sd * h * .66, .005)]; P = revolve(Mesh(), c, V(1, 0, 0), pr, HUB, n=n); a = np.stack([np.linspace(0, 1, n + 1)] * 5); m.grid(P, HUB, orient=V(sd, 0, 0), arc=a)

    def leg(s, name, y, x, d, w, lat, axles, ax, top, axis, parent_steer=False, door=True, single_side=False):
        """One gear leg with its wheels. y lateral, x aft, top = height of the trunnion."""
        q = s.q; R = d / 2; M = np.eye(4); X = norm(axis); Z = V(0, 0, 1) if abs(X[2]) < .5 else V(0, 1, 0) * 0 + V(1, 0, 0) * (1 if X[2] < 0 else -1); Z = Z if abs(X[2]) >= .5 else V(0, 0, 1); Y = np.cross(Z, X); M[:3, 0] = X; M[:3, 1] = Y; M[:3, 2] = Z; M[:3, 3] = V(y, top, x); g = Mesh(); low = Mesh(); r = .085 * d + .035; ns = [16, 8, 6][q]; hb = R + .02
        sg = np.sign(y) or 1; joint = R + (top - R) * .42; ofs = 0.0
        tube(g, (y, joint, x), (y, top, x), r, r * 1.12, STRUT, ns); L = low if parent_steer else g; tube(L, (y, R * .92, x), (y, joint + .05, x), r * .66, r * .66, CHROME if q == 0 else STRUT, ns)
        hw = lat / 2
        if q == 0:
            for a, b in (((y, joint - .02, x + r), (y, (joint + R) / 2 + .05, x + r + .16 * d + .06)), ((y, R + .12 * d, x + r), (y, (joint + R) / 2 + .05, x + r + .16 * d + .06))): tube(L, a, b, .022 + .012 * d, .022 + .012 * d, STRUT, 6)
            for hz in (.25, .6): tube(L, (y + r * .9, joint + .02, x - r * .6), (y + r * .8, R * 1.1, x - r * .6), .010, .010, DARK, 5, caps=False)
        if q < 2:
            if abs(X[2]) > .5: tube(g, (y, joint + (top - joint) * .2, x), (y - sg * (top - joint) * .85, top - .02, x + .02), r * .45, r * .45, STRUT, 8)
            else: tube(g, (y, joint + .03, x - r), (y, top - .02, x - (top - joint) * .9), r * .45, r * .45, STRUT, 8)
        if axles > 1:
            half = ax * (axles - 1) / 2; box(L, (y, R, x), (r * 1.7, r * 1.7, 2 * half + .2), STRUT, .03 if q == 0 else 0)
        nd = s.node(name, M, g); nd.y = y; par = nd
        if parent_steer:
            Ms = np.eye(4); Ms[:3, 3] = V(y, R, x); par = Node(name.replace('gear', 'steer'), Ms, low); nd.add(par)
        for a in range(axles):
            xa = x + (a - (axles - 1) / 2) * ax; wm = Mesh()
            if lat > 0:
                tube(L, (y - hw, R, xa), (y + hw, R, xa), r * .55, r * .55, STRUT, 8, caps=False)
                for sd in (-1, 1): s.wheel(wm, V(y + sd * hw, R, xa), d, w)
            else:
                s.wheel(wm, V(y + sg * (.0 if y == 0 else .02), R, xa), d, w)
            if q == 0: Mw = np.eye(4); Mw[:3, 3] = V(y, R, xa); par.add(Node('wheel_%s%d' % (name[5:], a), Mw, wm))
            else: L.merge(wm)
        if door and q < 2 and y != 0:
            yo = y + sg * (r + .06 + .06 * d); zt = top + .02; plate(g, [(yo, zt, x - .42 * d), (yo, zt, x + .42 * d), (yo - sg * .02, R + .62 * d, x + .36 * d), (yo - sg * .02, R + .62 * d, x - .36 * d)], .03, BELLY)
        return nd

    def gears(s):
        sp = s.sp; q = s.q; m, n = sp['main'], sp['ngear']; ga = sp.get('ga'); x = sp['mlg']; xn = sp['nlg']; mt = {}
        nd, nw, nl = n['d'], n['w'], n['lat']; bt = s.fus.C + float(s.fus.bot(xn)); s.meta['wheel_r'] = [round(m['d'] / 2, 3), round(nd / 2, 3)]
        if ga: # Skyhawk: spring steel legs, fixed
            for sd in (-1, 1):
                pts = [V(sd * .42, .68, x - .05), V(sd * .75, .60, x - .03), V(sd * 1.02, .43, x), V(sd * (m['y'] - .12), m['d'] / 2 + .01, x)]
                for a, b in zip(pts[:-1], pts[1:]): tube(s.body, a, b, .035, .032, FUS, [10, 6, 4][q])
                w = Mesh(); s.wheel(w, V(sd * m['y'], m['d'] / 2, x), m['d'], m['w']); M = np.eye(4); M[:3, 3] = V(sd * m['y'], m['d'] / 2, x)
                if q == 0: s.node('wheel_%s0' % ('R' if sd > 0 else 'L'), M, w)
                else: s.body.merge(w)
                if q < 2: ellipsoid(s.body, (sd * m['y'], .30, x + .06), (.105, .17, .40), FUS, 14, 10) # wheel fairing
                a = V(sd * .50, .70, 2.42); b = s.W.at(2.55, .33, -1) * (sd, 1, 1); d = norm(b - a); lx = V(0, 0, 1); u = norm(np.cross(d, lx)); ca, sa = circle([12, 8, 4][q]); G = np.stack([p + np.outer(ca * .055, norm(np.cross(u, d))) + np.outer(sa * .018, u) for p in (a, b)]); s.body.grid(G, FUS) # wing strut
            M = np.eye(4); M[:3, 3] = V(0, nd / 2, xn); g = Mesh(); tube(g, (0, nd / 2, xn), (0, .80, xn + .10), .035, .045, STRUT, 10); 
            if q < 2: ellipsoid(g, (0, .24, xn + .07), (.085, .15, .34), FUS, 14, 10); box(g, (0, .36, xn + .02), (.17, .06, .10), STRUT)
            w = Mesh(); s.wheel(w, V(0, nd / 2, xn), nd, nw); st = s.node('steer_N', M, g)
            if q == 0: st.add(Node('wheel_N0', M.copy(), w))
            else: g.merge(w)
            s.meta['gear'] = [[round(m['y'], 3), x], [round(-m['y'], 3), x]]; return
        s.leg('gear_N', 0, xn, nd, nw, nl, 1, 0, bt + .22 * sp['R'] / 2 + .15, V(1, 0, 0), parent_steer=True)
        if q < 2:
            wd = max(nl + nw + .12, .30) / 2; ln = max(nd * 1.9, (bt - nd * .3) * 1.05); x0 = xn - ln * .85; dl = min(ln, xn - .6); hb = lambda xx: s.fus.C + float(s.fus.bot(xx))
            s.wells.tris([(-wd, hb(x0) - .012, x0), (wd, hb(x0) - .012, x0), (wd, hb(xn + .25) - .012, xn + .25), (-wd, hb(xn + .25) - .012, xn + .25)], [(0, 1, 2, 3)], DARK)
            for sd, nm in ((1, 'R'), (-1, 'L')):
                dh = max(.32, nd * .75); D = Mesh(); plate(D, [(sd * wd, hb(x0) + .02, x0), (sd * wd, hb(xn - .1) + .02, xn - .1), (sd * (wd + .05), hb(xn - .1) - dh, xn - .15), (sd * (wd + .05), hb(x0) - dh, x0 + .1)], .025, BELLY); s.wells.merge(D)
        def main(name, y, xx):
            rear_wing = abs(y) < 4.4 or sp['wing']['h0'] < 3; top = float(s.W.at(abs(y), min(.95, max(.2, (xx - float(s.W.at(abs(y), 0, 1)[2])) / s.W.chord(abs(y)))), -1)[1]) + .06
            if s.name == 'AT76': top = 1.28
            sg = np.sign(y); return s.leg(name, y, xx, m['d'], m['w'], m['lat'], m['axles'], m.get('ax', 0), top, V(0, 0, -sg))
        dx = m.get('dx', 0)
        for sd, nm in ((1, 'R'), (-1, 'L')): main('gear_' + nm, sd * m['y'], x + dx)
        pos = [[m['y'], x + dx], [-m['y'], x + dx]]
        if 'body' in m:
            b = m['body']
            for sd, nm in ((1, 'BR'), (-1, 'BL')): s.leg('gear_' + nm, sd * b['y'], x + b['dx'], m['d'], m['w'], m['lat'], m['axles'], m['ax'], sp['fair']['bot'] + .35, V(1, 0, 0), door=False); pos.append([sd * b['y'], x + b['dx']])
        s.meta['gear'] = [[round(a, 3), round(b, 3)] for a, b in pos]
        if q < 2: # open wells in the belly under each main leg
            for sd in (-1, 1):
                y0 = sp['main']['y']; f = sp.get('fair'); 
                if f: s.wells.tris([(sd * .25, f['bot'] - .012, x - .75 * m['d']), (sd * min(y0 * .55, f['w'] * .72), f['bot'] - .006, x - .75 * m['d']), (sd * min(y0 * .55, f['w'] * .72), f['bot'] - .006, x + .75 * m['d']), (sd * .25, f['bot'] - .012, x + .75 * m['d'])], [(0, 1, 2, 3) if sd > 0 else (3, 2, 1, 0)], DARK) if False else None

    def lights(s):
        sp = s.sp; m = s.meta; r = lambda v: [round(float(k), 3) for k in v]; L = sp['L']; C = s.fus.C; xt = L * .43; bx = sp['fair']['x0'] + (sp['fair']['x1'] - sp['fair']['x0']) * .55 if 'fair' in sp else 3.2
        ga = sp.get('ga')
        m['beacon'] = [r((0, C + float(s.fus.top(xt)) + .07, xt)) if not ga else r((0, s.T['height'] - .02, 7.75)), r((0, (sp['fair']['bot'] if 'fair' in sp else .6) - .06, bx))]
        if ga: m['beacon'] = m['beacon'][:1]
        m['tail'] = r((0, C + float(s.fus.top(s.fus.L - .05)) - .12, s.fus.L + .03)) if not ga else r((0, 1.24, 7.99)); m['logo'] = 1
        m['taxi'] = r((0, sp['nlg'] and max(1.0, .62 * (C + float(s.fus.bot(sp['nlg'])))), sp['nlg'] - .16)) if not ga else r((0, 1.02, .30))
        ld = s.meta['wing_root']; m['land'] = [ld, [-ld[0], ld[1], ld[2]]] if sp['wing']['land'] else [[.24, m['taxi'][1] + .2, m['taxi'][2]], [-.24, m['taxi'][1] + .2, m['taxi'][2]]] if not ga else [m['taxi']]
        if s.q == 0:
            for b in m['beacon']: kb = 1 if L > 20 else .5; ellipsoid(s.body, V(*b) - (0, .02 if b[1] > C else -.02, 0), (.075 * kb, .075 * kb, .10 * kb), LENS, 12, 8, ex=3)
            ellipsoid(s.body, V(*m['tail']), (.05, .05, .06), LENS, 10, 6, ex=2)

    def run(s):
        s.fuselage(); s.wing(); s.tails()
        for i, e in enumerate(s.sp.get('eng', [])):
            for side in (-1, 1): s.engine(i * 2 + (1 if side < 0 else 2), e, side)
        if 'prop' in s.sp: s.props()
        s.gears(); s.lights()
        r = Node('L%d' % s.q); r.add(Node('body', None, s.body)); 
        if s.wells.count: r.add(Node('wells', None, s.wells))
        r.kids += s.nodes; return r

# Every part that moves has a number (COLOR.a of its vertices). One level of detail is one mesh; aircraft_paint.gdshader turns the parts by the uniform "pose".
PARTS = ['body', 'wells', 'rudder'] + [a + b for a in ('flap1', 'flap2', 'ail', 'spl', 'slat', 'elev') for b in ('_R', '_L')] + [a + str(i) for i in range(1, 5) for a in ('fan_', 'fanblur_', 'rev_')] + ['prop_1', 'prop_2'] \
    + ['gear_N', 'steer_N', 'gear_R', 'gear_L', 'gear_BR', 'gear_BL', 'wheel_N0'] + ['wheel_%s%d' % (a, i) for a in ('R', 'L') for i in range(3)] + ['wheel_B%s%d' % (a, i) for a in ('R', 'L') for i in range(2)]

def joined(r):
    """A tree of parts as one mesh; the level with everything on it (L0) keeps the pivots as empty nodes, the discs of a turning propeller (glassy) stay meshes of their own."""
    out = Node(r.name)
    def walk(n, up):
        for k in n.kids:
            if k.name.startswith('propdisc'): up.add(Node(k.name, k.M, k.mesh)); continue
            i = PARTS.index(k.name); m = k.mesh; o = out.mesh; o.p += m.p; o.n += m.n; o.rest += m.rest; o.arc += m.arc; o.t += [t + o.count for t in m.t]
            for c in m.c: c = c.copy(); c[:, 3] = i; o.c.append(c)
            o.count += m.count; e = Node(k.name, k.M); walk(k, e if r.name == 'L0' else up)
            if r.name == 'L0': up.add(e)
    walk(r, out); return out

def tri(n): return n.mesh.ntri() + sum(tri(k) for k in n.kids)
def bounds(n):
    b = [a for a in ([np.concatenate(n.mesh.p)] if n.mesh.count else [])]
    for k in n.kids: b += bounds(k)
    return b
def shift_all(n, dz):
    n.M = n.M.copy(); n.M[2, 3] += dz; n.mesh.p = [p + (0, 0, dz) for p in n.mesh.p]
    for k in n.kids: shift_all(k, dz)

def main():
    os.makedirs(OUT, exist_ok=True); want = sys.argv[1:] or list(S); path = ROOT + '/tools/cache/aircraft_meta.json'; os.makedirs(os.path.dirname(path), exist_ok=True); meta = json.load(open(path)) if os.path.exists(path) else {}
    for name in want:
        lods = []; tr = []
        for q in range(3):
            b = Build(name, q); r = b.run(); lods.append(r); tr.append(tri(r))
            if q == 0:
                P = np.vstack(bounds(r)); lo, hi = P.min(0), P.max(0); m = b.meta; sp = S[name]; T = TABLE[name]
                print(f"{name} len {hi[2]-lo[2]:.2f}/{T['len']}  span {hi[0]-lo[0]:.2f}/{T['span']}  height {hi[1]:.2f}/{T['height']}  low {lo[1]:.2f}", end='  ')
                m['ck'] = bake_cockpit(name, b.fus, sp['cockpit']); xs = np.linspace(b.fus.x0, b.fus.L, 25)
                m.update(L=sp['L'], mlg=sp['mlg'], nlg=sp['nlg'], C=sp['C'], R=sp['R'], W=sp['W'], win=sp['win'], doors=sp['doors'], cargo=sp['cargo'], udeck=sp.get('udeck', 0), nosedoor=sp.get('nosedoor', 0), fair=[sp['fair'][k] for k in ('x0', 'x1', 'w', 'bot')] if 'fair' in sp else [0, 0, 0, 0])
                m['eng'] = [[round(v, 3) for v in (sd * e['y'], e['h'], e['x'], e['R'], e['L'] + (e['core'][0] if e.get('core') else 0))] for e in sp.get('eng', []) for sd in (-1, 1)]
                if 'prop' in sp: p = sp['prop']; m['prop'] = [[sd * p['y'], p['h'], p['x'], p['R']] for sd in ((0,) if p.get('single') else (-1, 1))]
                m['flap_deg'] = [f[3] for f in sp['wing']['flaps']]; m['chord'] = round(b.W.chord(sp['wing']['st'][2][0]), 2)
        for r in lods: shift_all(r, -S[name]['mlg'])
        write_glb(f'{OUT}/{name}.glb', [joined(r) for r in lods], name); m['tris'] = tr; meta[name] = m; print('tris', tr, os.path.getsize(f'{OUT}/{name}.glb') // 1024, 'KB', flush=True)
    json.dump(meta, open(path, 'w'))
    with open(ROOT + '/aircraft/aircraft_data.gd', 'w') as f:
        f.write('class_name AircraftData\nextends RefCounted\n## Generated by tools/make_aircraft.py. Positions are [x right, y up, z aft of the NOSE TIP]; subtract mlg from z for the model origin (main gear).\n\n## The number of every part, as in COLOR.a of the vertices.\nconst PARTS := %s\nconst D := {\n' % json.dumps(PARTS))
        for k in S:
            if k in meta: f.write('\t"%s": %s,\n' % (k, json.dumps(meta[k])))
        f.write('}\n')
if __name__ == '__main__': main()
