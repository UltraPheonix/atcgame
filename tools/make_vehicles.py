#!/usr/bin/env python3
"""Builds the airport ground vehicles: assets/vehicles/<kind>.glb, decals.png and vehicles/vehicle_data.gd.
   python3 tools/make_vehicles.py
Vehicle space: front = -Z, wheels on y = 0, metres. COLOR = (material, occlusion or decal row, u, v)."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_aircraft_lib import Mesh, Node, box, tube, revolve, plate, ellipsoid, mirror, write_glb, rot, V, norm

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = os.path.join(ROOT, "assets/vehicles")
PAINT, TRIM, DARK, TIRE, GLASS, METAL, HEAD, REAR, BEACON, INTER, HAZARD, ORANGE, BAG, HUB, WHITE, DECAL, CANVAS, SKIN, HIVIS, NAVY, CHECK, MARK, GLOW, GRILLE, BELT = range(25)
DECALS = ["FOLLOW ME", "FIRE", "OPERATIONS", "HALDEN", "HALDEN FUELS", "GALLEY SERVICE", "RESCUE", "AVIATION FUEL  JET A-1", "NO STEP", "APRON SHUTTLE"]
META = {}

def T(x, y, z, R=None):
    M = np.eye(4); M[:3, 3] = (x, y, z)
    if R is not None: M[:3, :3] = R
    return M

class Car:
    """One vehicle: body mesh plus wheels and other named parts."""
    def __init__(s, name): s.name = name; s.b = Node("body"); s.parts = [s.b]; s.m = s.b.mesh; s.w = []; s.meta = {}
    def part(s, name, pivot=(0, 0, 0)):
        n = Node(name, T(*pivot)); s.parts.append(n); return n.mesh
    def wheel(s, x, z, r, w=.28, steer=False, dual=False):
        for sd in (-1, 1):
            n = Node(("ws_%d" if steer else "wr_%d") % len(s.w), T(sd * x, r, z)); s.w.append(r); s.parts.append(n); m = n.mesh
            for k in ((0, -1.12) if dual else (0,)):
                cx = sd * (x + k * w); h = w / 2
                revolve(m, (cx, r, z), (1, 0, 0), [(-h, r * .62), (-h, r * .90), (-h * .72, r), (h * .72, r), (h, r * .90), (h, r * .62)], TIRE, n=20)
                revolve(m, (cx, r, z), (sd, 0, 0), [(h * .88, r * .63), (h * .45, r * .52), (h * .40, r * .26), (h * .85, r * .22), (h * .85, .001)], HUB, n=16, flat=True)
                revolve(m, (cx, r, z), (-sd, 0, 0), [(h * .8, r * .63), (h * .8, .001)], DARK, n=12, flat=True)
        s.arch(x, z, r)
    def arch(s, x, z, r):
        t = np.linspace(-.12, np.pi + .12, 14); q = np.stack([r + np.sin(t) * r * 1.18, z + np.cos(t) * r * 1.18], -1)
        for sd in (-1, 1): # dark lip and liner above the tyre
            P = np.stack([np.stack([np.full(len(t), sd * (x + dx)), q[:, 0], q[:, 1]], -1) for dx in (-.16, .165)]); s.m.grid(P, DARK, inside=True); s.m.grid(P, DARK)
            c = V(sd * (x + .165), r, z); o = P[1]; i = c + (o - c) * .93; s.m.grid(np.stack([i, o]), DARK, orient=(sd, 0, 0))
    def lamps(s, x, y, zf, zr, size=(.26, .15)):
        for sd in (-1, 1):
            box(s.m, (sd * x, y, zf), (size[0], size[1], .07), HEAD, .02); box(s.m, (sd * x, y, zr), (size[0] * .8, size[1], .06), REAR, .015); box(s.m, (sd * (x - size[0]), y, zr), (size[0] * .5, size[1], .05), MARK, .01)
        s.meta.update(head=[x, y, zf - .05], tail=[x, y, zr + .05])
    def beacon(s, *pos):
        for p in pos: revolve(s.m, p, (0, 1, 0), [(0, .085), (.13, .080), (.17, .05), (.18, .001)], BEACON, n=12); box(s.m, (p[0], p[1] - .02, p[2]), (.2, .05, .2), DARK)
        s.meta.setdefault("beacon", []).extend([list(map(float, (p[0], p[1] + .09, p[2]))) for p in pos])
    def bar(s, c, w):
        box(s.m, c, (w, .13, .28), BEACON, .04); box(s.m, (c[0], c[1] - .09, c[2]), (w * .8, .05, .2), DARK)
        s.meta.setdefault("beacon", []).extend([[c[0] - w * .4, c[1], c[2]], [c[0] + w * .4, c[1], c[2]]])
    def save(s, **meta):
        write_glb(os.path.join(OUT, s.name + ".glb"), s.parts, s.name); s.meta.update(meta); s.meta["tris"] = int(sum(n.mesh.ntri() for n in s.parts)); s.meta["wheel_r"] = float(s.w[0]) if s.w else .3; META[s.name] = s.meta

def hexa(m, p, mat, **kw):
    """p: 4 bottom corners then 4 top corners, both going round."""
    P = np.asarray(p, float); cc = P.mean(0); ff = []
    for f in [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]:
        q = P[list(f)]; n = np.cross(q[1] - q[0], q[2] - q[0]); ff.append(f if n @ (q.mean(0) - cc) > 0 else f[::-1])
    m.tris(P, ff, mat, **kw)

def glasshouse(m, w0, w1, y0, y1, zf0, zf1, zr0, zr1, posts=(), roof=PAINT, pillar=PAINT, over=.05, t=.055, rear_glass=True):
    """Cab upper half: dark glass, pillars and a chamfered roof. zf0/zf1: windscreen foot/top; zr0/zr1: rear foot/top."""
    a = w0 / 2; b = w1 / 2
    hexa(m, [(-a, y0, zf0), (a, y0, zf0), (a, y0, zr0), (-a, y0, zr0), (-b, y1, zf1), (b, y1, zf1), (b, y1, zr1), (-b, y1, zr1)], GLASS)
    def post(p, q, wx=t, wz=t):
        p = np.asarray(p, float); q = np.asarray(q, float); o = [(-wx, 0, -wz), (wx, 0, -wz), (wx, 0, wz), (-wx, 0, wz)]; hexa(m, [p + V(*k) for k in o] + [q + V(*k) for k in o], pillar)
    for sd in (-1, 1):
        post((sd * a, y0, zf0), (sd * b, y1, zf1)); post((sd * a, y0, zr0), (sd * b, y1, zr1))
        for f in posts: post((sd * a, y0, zf0 + (zr0 - zf0) * f), (sd * b, y1, zf1 + (zr1 - zf1) * f), .035, .045)
    if not rear_glass: hexa(m, [(-a, y0, zr0 - .03), (a, y0, zr0 - .03), (a, y0, zr0 + .04), (-a, y0, zr0 + .04), (-b, y1, zr1 - .03), (b, y1, zr1 - .03), (b, y1, zr1 + .04), (-b, y1, zr1 + .04)], pillar)
    box(m, (0, y1 + .05, (zf1 + zr1) / 2), (w1 + over * 2, .13, zr1 - zf1 + over * 3), roof, .045)

def mirrors(m, x, y, z, s=1.0):
    for sd in (-1, 1): tube(m, (sd * x, y, z), (sd * (x + .22 * s), y + .05, z - .10), .018, .018, DARK, 6); box(m, (sd * (x + .25 * s), y + .02, z - .11), (.12 * s, .36 * s, .10), DARK, .03)

def decal(m, row, c, w, h, face):
    """Text panel: face is 'L' (-x), 'R' (+x), 'F' (-z), 'B' (+z) or 'T' (top, reads from behind)."""
    r = {"L": (0, 0, 1), "R": (0, 0, -1), "F": (-1, 0, 0), "B": (1, 0, 0), "T": (1, 0, 0)}[face]; u = (0, 1, 0) if face != "T" else (0, 0, -1)
    r = V(*r) * w / 2; u = V(*u) * h / 2; c = V(*c); P = [c - r - u, c + r - u, c + r + u, c - r + u]; n = np.cross(r, u)
    m.raw(P, [n] * 4, [(0, 1, 2), (0, 2, 3)], DECAL, ao=row * 10, ex=np.array([0, 255, 255, 0]), ex2=np.array([255, 255, 0, 0]))

def rail(m, pts, r=.022, mat=METAL):
    for a, b in zip(pts[:-1], pts[1:]): tube(m, a, b, r, r, mat, 6, caps=False)

def seat(m, x, y, z): box(m, (x, y, z), (.48, .12, .48), INTER, .03); box(m, (x, y + .34, z + .24), (.46, .62, .12), INTER, .04)

# ------------------------------------------------------------------ vehicles
def tug():
    c = Car("tug"); m = c.m
    box(m, (0, .62, .05), (2.05, .62, 4.5), PAINT, .07); box(m, (0, .60, -2.28), (2.15, .72, .28), DARK, .05); box(m, (0, .60, 2.34), (2.15, .72, .26), DARK, .05)
    box(m, (0, 1.05, -1.25), (1.98, .34, 1.9), PAINT, .08); box(m, (0, 1.02, 1.75), (1.98, .30, 1.05), PAINT, .07); box(m, (0, .98, .25), (1.96, .22, 2.0), PAINT, .05)
    box(m, (0, 1.235, -1.25), (1.2, .03, 1.2), GRILLE); box(m, (0, .66, -2.43), (1.7, .22, .02), HAZARD); box(m, (0, .66, 2.48), (1.7, .22, .02), HAZARD)
    for sd in (-1, 1): box(m, (sd * 1.035, .60, -.02), (.02, .20, 1.5), TRIM)
    glasshouse(m, 1.62, 1.46, 1.08, 1.98, -.32, -.12, 1.16, 1.10, (.55,), PAINT, DARK)
    seat(m, -.38, 1.0, .72); seat(m, .38, 1.0, .72)
    for z in (-2.45, 2.5): tube(m, (0, .42, z), (0, .72, z), .05, .05, METAL, 8); box(m, (0, .42, z), (.3, .06, .22), METAL)
    mirrors(m, .85, 1.45, -.2, .9); c.lamps(.82, .92, -2.44, 2.49, (.24, .13)); c.beacon((.45, 2.06, .5)); c.wheel(.88, -1.42, .47, .34, True); c.wheel(.88, 1.42, .47, .34)
    b = c.part("towbar", (0, .42, -2.5)); tube(b, (0, .42, -2.5), (0, .40, -3.9), .055, .055, ORANGE, 10); box(b, (0, .40, -4.0), (.55, .10, .16), DARK, .02)
    for sd in (-1, 1): tube(b, (sd * .24, .40, -4.0), (sd * .24, .38, -4.28), .04, .03, METAL, 8); tube(b, (sd * .38, .19, -3.1), (sd * .30, .19, -3.1), .19, .19, TIRE, 14)
    tube(b, (-.38, .19, -3.1), (.38, .19, -3.1), .025, .025, METAL, 6); tube(b, (0, .19, -3.1), (0, .42, -3.1), .03, .03, METAL, 6)
    c.save(len=5.0, w=2.15, h=2.2, hitch=2.6, front=4.2)

def tug_heavy():
    c = Car("tug_heavy"); m = c.m
    box(m, (0, .78, 0), (3.0, .84, 7.6), PAINT, .10); box(m, (0, .74, -3.86), (3.1, .95, .30), DARK, .06); box(m, (0, .74, 3.86), (3.1, .95, .30), DARK, .06)
    box(m, (0, 1.32, 1.65), (2.9, .30, 4.2), PAINT, .08); box(m, (0, 1.48, 1.7), (2.2, .05, 2.9), GRILLE); box(m, (-.9, 1.62, 2.9), (.18, .5, .18), DARK, .04); box(m, (0, 1.28, -2.0), (2.9, .22, 3.3), PAINT, .07)
    for z in (-4.03, 4.03): box(m, (0, .82, z), (2.6, .28, .02), HAZARD); tube(m, (0, .45, z), (0, .85, z), .07, .07, METAL, 8)
    glasshouse(m, 2.5, 2.3, 1.38, 2.42, -3.35, -3.10, -.95, -1.05, (.5,), PAINT, DARK); seat(m, -.6, 1.4, -2.0); seat(m, .6, 1.4, -2.0)
    for sd in (-1, 1): box(m, (sd * 1.51, .78, .1), (.02, .26, 2.4), TRIM); decal(m, 3, (sd * 1.525, .79, .1), 1.7, .20, "LR"[(sd + 1) // 2])
    mirrors(m, 1.28, 1.9, -3.0); c.lamps(1.2, 1.10, -4.04, 4.04, (.32, .16)); c.beacon((.8, 2.5, -2.0), (-.8, 2.5, -2.0)); c.wheel(1.22, -2.35, .68, .46, True); c.wheel(1.22, 2.35, .68, .46)
    b = c.part("towbar", (0, .6, -4.1)); tube(b, (0, .60, -4.1), (0, .55, -6.4), .08, .08, ORANGE, 10); box(b, (0, .55, -6.5), (.8, .14, .2), DARK, .02)
    for sd in (-1, 1): tube(b, (sd * .36, .55, -6.5), (sd * .36, .52, -6.9), .055, .04, METAL, 8); tube(b, (sd * .55, .27, -5.2), (sd * .42, .27, -5.2), .27, .27, TIRE, 16)
    tube(b, (-.55, .27, -5.2), (.55, .27, -5.2), .035, .035, METAL, 6); tube(b, (0, .27, -5.2), (0, .57, -5.2), .04, .04, METAL, 6)
    c.save(len=8.1, w=3.1, h=2.6, hitch=4.1, front=6.8)

def truck_cab(c, w=2.4, z0=-4.2, l=2.0, y0=.55, h=2.55, mat=PAINT):
    """Forward-control lorry cab with its front face at z0."""
    m = c.m; mid = y0 + (h - y0) * .50
    box(m, (0, (y0 + mid) / 2, z0 + l / 2), (w, mid - y0, l), mat, .09); glasshouse(m, w - .06, w - .22, mid - .03, h, z0 + .06, z0 + .26, z0 + l - .08, z0 + l - .10, (.62,), mat, mat, rear_glass=False)
    box(m, (0, y0 + .10, z0 - .02), (w + .04, .34, .16), DARK, .05); box(m, (0, y0 + (mid - y0) * .62, z0 - .005), (w * .55, .22, .03), GRILLE); mirrors(m, w / 2, mid + .35, z0 + .22, 1.1)
    for sd in (-1, 1): box(m, (sd * (w / 2 + .005), mid - .16, z0 + 1.05), (.03, .04, .16), DARK); box(m, (sd * w * .46, y0 - .10, z0 + 1.0), (.3, .08, .6), DARK)
    for sd in (-1, 1): seat(m, sd * .6, mid - .15, z0 + 1.15)

def chassis(m, w, z0, z1, y=.72): 
    for sd in (-1, 1): box(m, (sd * w, y, (z0 + z1) / 2), (.12, .24, z1 - z0), DARK)
    box(m, (0, y - .12, (z0 + z1) / 2), (w * 2.4, .06, (z1 - z0) * .9), DARK)

def fuel():
    c = Car("fuel"); m = c.m; chassis(m, .5, -3.6, 4.7); truck_cab(c, 2.45, -5.0, 2.0)
    n = 28; t = np.linspace(0, 2 * np.pi, n + 1); e = 2.6; cx = np.sign(np.cos(t)) * np.abs(np.cos(t)) ** (2 / e) * 1.22; cy = np.sign(np.sin(t)) * np.abs(np.sin(t)) ** (2 / e) * .92
    prof = [(-2.55, .90), (-2.50, .97), (-2.40, 1.0), (4.10, 1.0), (4.20, .97), (4.25, .90)]
    P = np.stack([np.stack([cx * r, 2.02 + cy * r, np.full(n + 1, z)], -1) for z, r in prof]); m.grid(P, WHITE); m.cap(P[0][:-1], WHITE, V(0, 0, -1)); m.cap(P[-1][:-1], WHITE, V(0, 0, 1))
    for z in (-1.0, .85, 2.7): revolve(m, (0, 2.90, z), (0, 1, 0), [(0, .30), (.12, .30), (.14, .26), (.14, .001)], METAL, 16, flat=True)
    box(m, (0, 2.95, .85), (.7, .03, 5.8), GRILLE); rail(m, [(-.42, 2.95, -2.0), (-.42, 3.45, -2.0), (-.42, 3.45, 3.7), (-.42, 2.95, 3.7)]); rail(m, [(.42, 2.95, -2.0), (.42, 3.45, -2.0), (.42, 3.45, 3.7), (.42, 2.95, 3.7)])
    for sd in (-1, 1):
        box(m, (sd * 1.08, .86, .1), (.36, .72, 2.1), PAINT, .04); box(m, (sd * 1.265, .86, .1), (.02, .56, 1.85), GRILLE); decal(m, 4, (sd * 1.235, 2.22, .85), 4.4, .52, "LR"[(sd + 1) // 2]); decal(m, 7, (sd * 1.232, 1.80, .85), 3.4, .20, "LR"[(sd + 1) // 2])
        for z in (-3.0,): tube(m, (sd * .95, .8, z), (sd * .95, .8, z + 1.0), .28, .28, METAL, 14)
    box(m, (0, 1.18, 4.52), (2.3, 1.0, .55), PAINT, .05); revolve(m, (0, 1.3, 4.5), (0, 0, 1), [(.32, .42), (.36, .42), (.36, .12), (.40, .12), (.40, .001)], TIRE, 20, flat=True); box(m, (0, .62, 4.80), (2.3, .16, .12), HAZARD)
    c.lamps(.92, .86, -5.06, 4.86, (.30, .17)); c.beacon((.8, 2.68, -3.6), (-.8, 2.68, -3.6)); c.wheel(1.03, -3.75, .50, .30, True); c.wheel(1.05, 2.35, .50, .27, dual=True); c.wheel(1.05, 3.55, .50, .27, dual=True); c.save(len=9.8, w=2.5, h=3.5)

def baggage():
    c = Car("baggage"); m = c.m
    box(m, (0, .58, -.55), (1.30, .56, 1.45), PAINT, .08); box(m, (0, .94, -.75), (1.10, .18, .95), PAINT, .06); box(m, (0, .56, .80), (1.30, .44, 1.0), PAINT, .06); box(m, (0, .36, .1), (1.2, .1, 1.0), DARK); box(m, (0, .55, -1.33), (1.36, .30, .14), DARK, .04); box(m, (0, .72, -1.29), (.8, .24, .02), GRILLE)
    seat(m, 0, .82, .62); tube(m, (0, .85, .02), (0, 1.12, .18), .03, .03, DARK, 6); revolve(m, (0, 1.13, .19), (0, .85, .5), [(-.02, .17), (.0, .19), (.02, .17)], DARK, 14, flat=True)
    for x in (-.58, .58): rail(m, [(x, .8, -.12), (x, 1.92, .0)], .03, DARK); rail(m, [(x, .7, 1.2), (x, 1.92, 1.12)], .03, DARK)
    box(m, (0, 1.95, .54), (1.34, .07, 1.36), PAINT, .03); hexa(m, [(-.55, 1.0, -.14), (.55, 1.0, -.14), (.55, 1.0, -.12), (-.55, 1.0, -.12), (-.55, 1.88, -.02), (.55, 1.88, -.02), (.55, 1.88, 0), (-.55, 1.88, 0)], GLASS)
    tube(m, (0, .42, 1.3), (0, .42, 1.5), .04, .04, METAL, 8); c.lamps(.48, .74, -1.30, 1.31, (.17, .12)); c.beacon((0, 2.02, .54)); c.wheel(.56, -.72, .33, .22, True); c.wheel(.56, .82, .33, .24); c.save(len=2.9, w=1.4, h=2.2, hitch=1.45)

def cart():
    c = Car("cart"); m = c.m
    box(m, (0, .50, 0), (1.55, .12, 2.9), DARK, .02); box(m, (0, .60, 0), (1.55, .06, 2.9), METAL)
    for x in (-.74, .74):
        for z in (-1.40, 1.40): tube(m, (x, .6, z), (x, 1.92, z), .03, .03, METAL, 6)
    hexa(m, [(-.80, 1.90, -1.5), (.80, 1.90, -1.5), (.80, 1.90, 1.5), (-.80, 1.90, 1.5), (-.62, 2.05, -1.48), (.62, 2.05, -1.48), (.62, 2.05, 1.48), (-.62, 2.05, 1.48)], CANVAS)
    for z in (-1.42, 1.42): box(m, (0, 1.26, z), (1.45, 1.28, .03), CANVAS)
    r = np.random.default_rng(4); y = [.63] * 5
    for k in range(17):
        i = k % 5; s = (r.uniform(.42, .62), r.uniform(.24, .34), r.uniform(.42, .54)); sd = r.choice((-1, 1)); box(m, (sd * r.uniform(.26, .38), y[i] + s[1] / 2, -1.08 + i * .54), s, BAG, .04, ao=int(r.integers(0, 255))); y[i] += s[1] * (1.0 if k > 9 else .98)
    tube(m, (0, .42, -1.45), (0, .40, -2.05), .035, .035, METAL, 8); c.wheel(.62, -.95, .24, .16, True); c.wheel(.62, .95, .24, .16); c.save(len=2.9, w=1.6, h=2.05, hitch=1.5, bar=2.05)

def dolly():
    c = Car("dolly"); m = c.m; box(m, (0, .46, 0), (1.9, .14, 3.3), PAINT, .03)
    for z in np.linspace(-1.4, 1.4, 9): tube(m, (-.85, .55, z), (.85, .55, z), .045, .045, METAL, 8)
    x = [-.78, .78, .78, -.78]; hexa(m, [(-.62, .62, -1.45), (.78, .62, -1.45), (.78, .62, 1.45), (-.62, .62, 1.45), (-.98, 1.10, -1.45), (.78, 1.10, -1.45), (.78, 1.10, 1.45), (-.98, 1.10, 1.45)], METAL)
    box(m, (-.10, 1.64, 0), (1.76, 1.08, 2.9), METAL, .03)
    for z in (-1.46, 1.46): box(m, (-.1, 1.62, z), (1.5, .95, .02), CANVAS)
    for z in (-.72, .72): box(m, (.785, 1.45, z), (.02, 1.3, 1.2), CANVAS); box(m, (-.985, 1.65, z), (.02, .85, 1.2), CANVAS)
    tube(m, (0, .42, -1.6), (0, .40, -2.35), .04, .04, METAL, 8); c.wheel(.72, -1.1, .22, .16, True); c.wheel(.72, 1.1, .22, .16); c.save(len=3.3, w=1.95, h=2.2, hitch=1.7, bar=2.35)

def bus():
    c = Car("bus"); m = c.m; w = 3.0; a = w / 2; z0 = -6.9; z1 = 6.9
    box(m, (0, .74, 0), (w, .86, 13.8), PAINT, .10); box(m, (0, 2.86, 0), (w, .40, 13.8), PAINT, .12); box(m, (0, .33, 0), (w * .96, .16, 11.5), DARK)
    hexa(m, [(-a + .03, 1.10, z0 + .10), (a - .03, 1.10, z0 + .10), (a - .03, 1.10, z1 - .06), (-a + .03, 1.10, z1 - .06), (-a + .06, 2.72, z0 + .20), (a - .06, 2.72, z0 + .20), (a - .06, 2.72, z1 - .08), (-a + .06, 2.72, z1 - .08)], GLASS)
    for sd in (-1, 1):
        for z in (-6.70, -5.55, -3.75, -2.2, -.7, .8, 2.3, 4.1, 5.5, 6.75): box(m, (sd * (a - .03), 1.90, z), (.07, 1.66, .14 if abs(z) < 6.6 else .26), PAINT)
        for z in (-4.65, .05, 4.8): # doors
            for k in (-.44, .44): box(m, (sd * (a - .005), 1.60, z + k), (.03, 2.25, .80), DARK, .01); box(m, (sd * (a + .012), 1.66, z + k), (.02, 1.95, .64), GLASS)
        box(m, (sd * (a + .006), .80, 0), (.015, .16, 13.4), TRIM); decal(m, 9, (sd * (a + .012), 2.88, 0), 3.6, .26, "LR"[(sd + 1) // 2])
    box(m, (0, 3.14, 1.5), (1.9, .20, 3.2), WHITE, .06); box(m, (0, 3.12, -3.8), (1.6, .16, 1.6), WHITE, .05); box(m, (0, 2.70, z0 - .005), (2.0, .24, .03), GLOW); mirrors(m, a, 2.2, z0 + .1, 1.4)
    for z in np.linspace(-5, 5, 9): tube(m, (.5, 1.0, z), (.5, 2.7, z), .02, .02, MARK, 6, caps=False)
    c.lamps(1.18, .74, z0 - .02, z1 + .02, (.36, .20)); c.beacon((1.0, 3.10, -6.2)); c.wheel(1.30, -4.9 + 1.55, .48, .30, True); c.wheel(1.30, 3.35, .48, .30); c.save(len=13.8, w=3.0, h=3.3)

def fire():
    c = Car("fire"); m = c.m; w = 3.0; a = w / 2
    box(m, (0, 1.30, .85), (w, 1.10, 9.8), PAINT, .08); box(m, (0, 2.45, 1.75), (2.9, 1.25, 7.9), PAINT, .10); box(m, (0, .78, .5), (2.6, .30, 10.4), DARK); chassis(m, .55, -4.5, 5.6, .85)
    hexa(m, [(-1.35, .85, -5.75), (1.35, .85, -5.75), (1.5, .85, -3.4), (-1.5, .85, -3.4), (-1.38, 1.65, -5.95), (1.38, 1.65, -5.95), (1.5, 1.65, -3.4), (-1.5, 1.65, -3.4)], PAINT)
    glasshouse(m, 2.86, 2.60, 1.62, 3.05, -5.90, -5.20, -2.55, -2.45, (.30, .66), PAINT, PAINT, rear_glass=False); box(m, (0, .85, -5.88), (2.9, .36, .30), DARK, .06); box(m, (0, 1.35, -5.93), (1.3, .22, .06), GRILLE)
    for sd in (-1, 1):
        for z in (-.9, .55, 2.0, 4.45): box(m, (sd * 1.462, 2.40, z), (.02, 1.0, 1.32), METAL); [box(m, (sd * 1.476, 2.0 + k * .16, z), (.01, .02, 1.28), DARK) for k in range(6)]
        box(m, (sd * 1.508, 1.42, .9), (.02, .24, 9.5), TRIM); decal(m, 1, (sd * 1.522, 1.42, -2.45), 1.2, .36, "LR"[(sd + 1) // 2]); seat(m, sd * .7, 1.7, -4.2)
    decal(m, 1, (0, 1.95, 5.76), 1.4, .42, "B"); box(m, (0, 1.05, 5.80), (2.7, .40, .06), HAZARD); decal(m, 6, (0, 1.50, -5.99), 1.2, .24, "F")
    # roof turret, bumper turret, ladder
    tube(m, (0, 3.10, -1.9), (0, 3.40, -1.9), .22, .20, METAL, 14); tube(m, (0, 3.50, -1.75), (0, 3.62, -4.6), .16, .09, TRIM, 12); box(m, (0, 3.46, -1.85), (.6, .30, .6), PAINT, .06); tube(m, (.0, .95, -6.02), (.0, 1.05, -6.75), .09, .06, METAL, 10); box(m, (0, .92, -6.05), (.36, .30, .3), PAINT, .05)
    for x in (.70, 1.05): rail(m, [(x, 3.18, -.6), (x, 3.18, 5.2)], .03)
    for z in np.arange(-.5, 5.2, .38): rail(m, [(.70, 3.18, z), (1.05, 3.18, z)], .018)
    mirrors(m, 1.42, 2.3, -5.55, 1.4); c.lamps(1.14, 1.22, -5.98, 5.80, (.36, .22)); c.bar((0, 3.22, -4.6), 2.3); c.beacon((1.25, 3.10, 5.4), (-1.25, 3.10, 5.4)); c.wheel(1.24, -3.85, .69, .48, True); c.wheel(1.24, 1.85, .69, .48); c.wheel(1.24, 3.55, .69, .48); c.save(len=11.9, w=3.0, h=3.6)

def pickup(name, follow):
    c = Car(name); m = c.m
    box(m, (0, .74, .02), (1.90, .52, 5.35), PAINT, .11); box(m, (0, 1.08, -1.92), (1.78, .26, 1.35), PAINT, .10); box(m, (0, .50, 0), (1.80, .20, 4.7), DARK, .03)
    if follow:
        glasshouse(m, 1.72, 1.44, 1.10, 1.76, -1.28, -.62, 2.35, 2.05, (.38, .68), PAINT, PAINT); box(m, (0, 1.02, .55), (1.80, .22, 3.8), PAINT, .06)
        box(m, (0, 2.16, .9), (1.56, .50, .16), DARK, .03); decal(m, 0, (0, 2.16, .99), 1.44, .40, "B"); decal(m, 0, (0, 2.16, .81), 1.44, .40, "F")
        for sd in (-1, 1): box(m, (sd * .957, .80, .1), (.012, .30, 4.6), CHECK); tube(m, (sd * .5, 1.84, .9), (sd * .5, 1.95, .9), .03, .03, DARK, 6)
        c.bar((0, 1.95, -.1), 1.2)
    else:
        glasshouse(m, 1.72, 1.44, 1.10, 1.76, -1.28, -.62, .72, .60, (.52,), PAINT, PAINT); box(m, (0, 1.02, -.3), (1.80, .22, 2.1), PAINT, .06)
        for sd in (-1, 1): box(m, (sd * .88, 1.12, 1.72), (.10, .34, 1.95), PAINT, .03); box(m, (sd * .957, .84, -.1), (.012, .16, 4.4), TRIM); decal(m, 2, (sd * .965, 1.0, -.25), 1.25, .17, "LR"[(sd + 1) // 2])
        box(m, (0, 1.12, 2.66), (1.80, .34, .08), PAINT, .03); box(m, (0, 1.00, 1.7), (1.6, .03, 1.8), DARK); box(m, (0, 1.16, 1.0), (1.5, .34, .5), METAL, .03); [tube(m, (x, 1.02, 1.9), (x, 1.62, 1.9), .10, .02, ORANGE, 8) for x in (-.45, -.1, .3)]
        for sd in (-1, 1): rail(m, [(sd * .82, 1.28, .82), (sd * .72, 1.88, .82)], .03, DARK)
        rail(m, [(-.72, 1.88, .82), (.72, 1.88, .82)], .03, DARK); c.bar((0, 1.95, .1), 1.3)
    box(m, (0, .60, -2.70), (1.88, .30, .14), DARK, .04); box(m, (0, .60, 2.72), (1.88, .24, .12), DARK, .04); box(m, (0, .92, -2.665), (1.0, .20, .03), GRILLE); mirrors(m, .88, 1.18, -.95, .6)
    for sd in (-1, 1): seat(m, sd * .4, .85, -.05); box(m, (sd * .957, 1.02, .15), (.015, .03, .14), DARK)
    c.lamps(.76, .92, -2.665, 2.70, (.30, .15)); c.wheel(.82, -1.72, .39, .25, True); c.wheel(.82, 1.72, .39, .25); c.save(len=5.5, w=1.95, h=2.1)

def belt():
    c = Car("belt"); m = c.m
    box(m, (0, .66, .3), (2.0, .42, 4.0), PAINT, .06); box(m, (-.62, .98, -.6), (.70, .30, 1.6), PAINT, .05); box(m, (-.62, 1.0, 1.4), (.72, .62, 1.3), PAINT, .06); seat(m, -.62, .95, .42); tube(m, (-.62, 1.1, -.1), (-.62, 1.35, .05), .03, .03, DARK, 6)
    revolve(m, (-.62, 1.36, .06), (0, .85, .5), [(-.02, .17), (0, .19), (.02, .17)], DARK, 12, flat=True); rail(m, [(-.95, .9, .8), (-.95, 2.0, .8), (-.28, 2.0, .8), (-.28, .9, .8)], .03, DARK)
    b = c.part("boom", (.36, 1.0, 3.2)); L = 7.4; z1 = 3.6
    box(b, (.36, 1.08, z1 - L / 2), (.92, .16, L), PAINT, .02); box(b, (.36, 1.17, z1 - L / 2), (.70, .04, L - .1), BELT)
    for x in (-.10, .82): box(b, (x, 1.22, z1 - L / 2), (.05, .16, L), METAL)
    for z in (z1, z1 - L): tube(b, (-.02, 1.09, z), (.74, 1.09, z), .09, .09, DARK, 12)
    rail(b, [(.88, 1.2, 2.9), (.88, 1.95, 2.9), (.88, 1.95, -3.2), (.88, 1.2, -3.2)], .022, TRIM); r = np.random.default_rng(2)
    for z in (1.9, .3, -1.5, -2.6): box(b, (.36, 1.34, z), (r.uniform(.42, .56), .28, r.uniform(.5, .66)), BAG, .04, ao=int(r.integers(0, 255)))
    c.lamps(.80, .72, -1.75, 2.34, (.18, .12)); c.beacon((-.62, 2.06, .8)); c.wheel(.88, -1.05, .36, .24, True); c.wheel(.88, 1.6, .36, .24); c.save(len=7.4, w=2.05, h=2.2, reach=6.8)

def gpu():
    c = Car("gpu"); m = c.m; box(m, (0, .98, 0), (1.55, 1.10, 2.8), PAINT, .07); box(m, (0, .42, 0), (1.3, .14, 2.9), DARK)
    for sd in (-1, 1): box(m, (sd * .782, 1.02, .35), (.02, .62, 1.5), GRILLE); box(m, (sd * .782, 1.05, -.92), (.02, .5, .55), TRIM)
    box(m, (0, 1.15, -1.41), (.8, .45, .02), DARK); box(m, (-.2, 1.22, -1.425), (.2, .10, .01), GLOW); box(m, (0, .75, 1.41), (1.2, .25, .02), HAZARD); tube(m, (.45, 1.5, .8), (.45, 1.85, .8), .05, .05, METAL, 10)
    tube(m, (0, .42, -1.45), (0, .38, -2.3), .04, .04, METAL, 8); c.beacon((-.4, 1.58, -.9)); c.wheel(.66, -.95, .27, .18, True); c.wheel(.66, .95, .27, .18); c.meta.update(tail=[.6, .7, 1.45]); c.save(len=2.9, w=1.6, h=1.7)

def stairs():
    c = Car("stairs"); m = c.m; w = 2.1
    box(m, (0, .62, .9), (w, .40, 6.2), PAINT, .05); truck_cab(c, 2.1, -2.95 - .0, 1.35, .42, 1.62); box(m, (0, .75, 3.9), (1.7, .20, .6), METAL)
    f = c.part("flight", (0, .85, 3.9)); n = 15; top = 3.4; z0 = 4.1; z1 = -1.7
    for i in range(n): k = (i + 1) / n; box(f, (0, .60 + (top - .60) * k, z0 + (z1 - z0) * k + .15), (1.5, .05, .42), METAL)
    for sd in (-1, 1):
        x = sd * .80; hexa(f, [(x - .04, .50, z0), (x + .04, .50, z0), (x + .04, .50, z0 + .5), (x - .04, .50, z0 + .5), (x - .04, top - .1, z1), (x + .04, top - .1, z1), (x + .04, top - .1, z1 + .5), (x - .04, top - .1, z1 + .5)], WHITE)
        hexa(f, [(x - .025, .85, z0 + .2), (x + .025, .85, z0 + .2), (x + .025, 1.75, z0 + .2), (x - .025, 1.75, z0 + .2), (x - .025, top + .15, z1 + .1), (x + .025, top + .15, z1 + .1), (x + .025, top + 1.05, z1 + .1), (x - .025, top + 1.05, z1 + .1)], TRIM)
        rail(f, [(x, 1.78, z0 + .2), (x, top + 1.08, z1 + .1), (x, top + 1.08, z1 - 1.5)], .03)
        for k in np.linspace(0, 1, 5): tube(f, (sd * .62, .62, 3.2 - k * 4.4), (sd * .62, .62 + (top - .8) * (.12 + .82 * k), 3.2 - k * 4.4), .045, .045, METAL, 6)
        box(f, (x, top + .55, z1 - .75), (.05, 1.0, 1.5), TRIM)
    box(f, (0, top - .06, z1 - .75), (1.75, .10, 1.7), METAL, .02); box(f, (0, top - .02, z1 - 1.62), (1.7, .16, .12), DARK, .03)
    c.lamps(.82, .66, -2.99, 4.02, (.22, .13)); c.beacon((0, 1.75, -2.3)); c.wheel(.90, -1.75, .36, .24, True); c.wheel(.88, 2.6, .36, .24); c.save(len=7.2, w=2.1, h=4.5, sill=3.4, reach=3.35)

def catering():
    c = Car("catering"); m = c.m; chassis(m, .5, -3.0, 4.2, .74); truck_cab(c, 2.4, -4.5, 1.75)
    b = c.part("box", (0, 1.05, 0)); box(b, (0, 2.25, .95), (2.45, 2.35, 6.3), WHITE, .06); box(b, (0, 1.12, -3.0), (2.3, .10, 1.6), METAL, .02); box(b, (0, 1.75, 4.12), (2.2, 1.2, .03), PAINT); box(b, (0, 2.10, -2.215), (1.6, 1.95, .03), GRILLE)
    for sd in (-1, 1): rail(b, [(sd * 1.1, 1.15, -2.25), (sd * 1.1, 2.2, -2.25), (sd * 1.1, 2.2, -3.75), (sd * 1.1, 1.15, -3.75)], .03, TRIM); box(b, (sd * 1.232, 1.38, .95), (.02, .34, 6.1), PAINT); decal(b, 5, (sd * 1.235, 2.45, .95), 4.4, .55, "LR"[(sd + 1) // 2])
    for sd in (-1, 1): # scissor arms: unit height, stretched by the script
        s = c.part("lift", (0, 1.0, 0)) if sd < 0 else s; hexa(s, [(sd * .9 - .05, 1.0, -1.8), (sd * .9 + .05, 1.0, -1.8), (sd * .9 + .05, 1.0, -1.5), (sd * .9 - .05, 1.0, -1.5), (sd * .9 - .05, 2.0, 3.2), (sd * .9 + .05, 2.0, 3.2), (sd * .9 + .05, 2.0, 3.5), (sd * .9 - .05, 2.0, 3.5)], METAL)
        hexa(s, [(sd * .78 - .05, 1.0, 3.2), (sd * .78 + .05, 1.0, 3.2), (sd * .78 + .05, 1.0, 3.5), (sd * .78 - .05, 1.0, 3.5), (sd * .78 - .05, 2.0, -1.8), (sd * .78 + .05, 2.0, -1.8), (sd * .78 + .05, 2.0, -1.5), (sd * .78 - .05, 2.0, -1.5)], METAL)
    for sd in (-1, 1):
        for z in (-2.3, 3.6): tube(m, (sd * 1.12, .06, z), (sd * 1.12, .8, z), .05, .05, METAL, 8); box(m, (sd * 1.12, .05, z), (.3, .06, .3), DARK)
    c.lamps(.90, .82, -4.56, 4.22, (.28, .16)); c.beacon((.7, 2.68, -3.6)); c.wheel(1.0, -3.4, .48, .29, True); c.wheel(1.0, 2.7, .48, .26, dual=True); c.save(len=8.8, w=2.45, h=3.5, floor=1.17, reach=3.8)

def loader():
    c = Car("loader"); m = c.m; box(m, (0, .62, 0), (3.3, .42, 8.6), PAINT, .06); box(m, (-1.38, 1.6, -3.4), (.60, 1.6, 1.3), PAINT, .06)
    d = c.part("deck", (0, .95, 0)); box(d, (0, 1.05, .6), (2.9, .22, 6.6), PAINT, .03)
    for z in np.linspace(-2.4, 3.6, 16): tube(d, (-1.3, 1.17, z), (1.3, 1.17, z), .05, .05, METAL, 8)
    for sd in (-1, 1): box(d, (sd * 1.48, 1.22, .6), (.08, .22, 6.6), HAZARD); rail(d, [(sd * 1.5, 1.2, -2.6), (sd * 1.5, 2.2, -2.6), (sd * 1.5, 2.2, .4), (sd * 1.5, 1.2, .4)], .03, TRIM)
    s = c.part("lift", (0, .85, 0))
    for sd in (-1, 1):
        x = sd * 1.15; hexa(s, [(x - .07, .85, -2.4), (x + .07, .85, -2.4), (x + .07, .85, -2.0), (x - .07, .85, -2.0), (x - .07, 1.85, 3.0), (x + .07, 1.85, 3.0), (x + .07, 1.85, 3.4), (x - .07, 1.85, 3.4)], TRIM); x = sd * .98; hexa(s, [(x - .07, .85, 3.0), (x + .07, .85, 3.0), (x + .07, .85, 3.4), (x - .07, .85, 3.4), (x - .07, 1.85, -2.4), (x + .07, 1.85, -2.4), (x + .07, 1.85, -2.0), (x - .07, 1.85, -2.0)], TRIM)
    c.lamps(1.45, .70, -4.34, 4.34, (.24, .14)); c.beacon((-1.38, 2.42, -3.4)); c.wheel(1.40, -3.0, .42, .34, True); c.wheel(1.40, 2.9, .42, .34); c.save(len=8.6, w=3.3, h=2.6, floor=1.2, reach=2.75)

def cone():
    c = Car("cone"); m = c.m; box(m, (0, .025, 0), (.40, .05, .40), DARK, .01); revolve(m, (0, .05, 0), (0, 1, 0), [(0, .155), (.22, .115)], ORANGE, 12, flat=True); revolve(m, (0, .05, 0), (0, 1, 0), [(.22, .115), (.40, .080)], WHITE, 12, flat=True); revolve(m, (0, .05, 0), (0, 1, 0), [(.40, .080), (.70, .030), (.71, .001)], ORANGE, 12, flat=True); c.save()

def chock():
    c = Car("chock"); m = c.m
    for z in (-.62, .62): hexa(m, [(-.32, 0, z - .16), (.32, 0, z - .16), (.32, 0, z + .16), (-.32, 0, z + .16), (-.32, .22, z - .03), (.32, .22, z - .03), (.32, .22, z + .03), (-.32, .22, z + .03)], HAZARD)
    c.save()

def person():
    c = Car("person"); m = c.m
    for sd, nm in ((-1, "leg_L"), (1, "leg_R")): # pivot at the hip
        l = c.part(nm, (sd * .09, .92, 0)); tube(l, (sd * .10, .06, 0), (sd * .095, .50, .01), .062, .072, NAVY, 8); tube(l, (sd * .095, .48, .01), (sd * .085, .92, 0), .075, .095, NAVY, 8); box(l, (sd * .105, .05, -.05), (.10, .10, .28), DARK, .03)
    ellipsoid(m, (0, .92, 0), (.175, .12, .12), NAVY, 10, 6); hexa(m, [(-.165, .92, -.11), (.165, .92, -.11), (.165, .92, .11), (-.165, .92, .11), (-.215, 1.42, -.12), (.215, 1.42, -.12), (.215, 1.42, .11), (-.215, 1.42, .11)], HIVIS); ellipsoid(m, (0, 1.43, 0), (.21, .07, .11), HIVIS, 10, 6)
    tube(m, (0, 1.45, 0), (0, 1.56, 0), .055, .05, SKIN, 8); ellipsoid(m, (0, 1.65, -.005), (.085, .115, .105), SKIN, 10, 8); ellipsoid(m, (0, 1.70, .01), (.10, .085, .115), WHITE, 10, 6); [ellipsoid(m, (sd * .10, 1.655, .01), (.035, .055, .05), DARK, 8, 6) for sd in (-1, 1)]
    for sd, nm in ((-1, "arm_L"), (1, "arm_R")): # pivot at the shoulder, hanging down
        a = c.part(nm, (sd * .235, 1.40, 0)); tube(a, (sd * .235, 1.40, 0), (sd * .275, 1.13, .01), .055, .048, HIVIS, 8); tube(a, (sd * .275, 1.14, .01), (sd * .285, .88, -.05), .045, .036, NAVY, 8); ellipsoid(a, (sd * .287, .84, -.06), (.035, .055, .04), SKIN, 8, 6); tube(a, (sd * .287, .83, -.06), (sd * .287, .42, -.10), .022, .026, GLOW, 8)
    c.save()

def decals():
    from PIL import Image, ImageDraw, ImageFont
    import glob
    f = [p for p in glob.glob("/usr/share/fonts/**/*.[to]tf", recursive=True) if "Italic" not in p and any(k in p for k in ("Inter-Bold", "Inter-SemiBold", "Carlito-Bold", "LiberationSans-Bold", "DejaVuSans-Bold"))]; f.sort(key=lambda p: [k in p for k in ("Inter", "Carlito", "Liberation", "DejaVu")].index(True)); f = f[0]
    W, H = 1024, 96; im = Image.new("L", (W, H * 16), 0); d = ImageDraw.Draw(im)
    for i, s in enumerate(DECALS):
        ft = ImageFont.truetype(f, 88); b = d.textbbox((0, 0), s, font=ft); t = Image.new("L", (b[2] - b[0] + 8, b[3] - b[1] + 8), 0); ImageDraw.Draw(t).text((4 - b[0], 4 - b[1]), s, font=ft, fill=255); im.paste(t.resize((W - 16, H - 14), Image.LANCZOS), (8, i * H + 7)); DECAL_AR.append((b[2] - b[0]) / (b[3] - b[1]))
    im.save(os.path.join(OUT, "decals.png")); print("font", os.path.basename(f))
DECAL_AR = []

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); decals()
    _d = decal
    def decal(m, row, c, w, h, face): _d(m, row, c, min(w, h * DECAL_AR[row] * 1.12), min(h, w / DECAL_AR[row] * 1.12) if w / h < DECAL_AR[row] else h, face) # keep letter proportions
    for f in (tug, tug_heavy, fuel, baggage, cart, dolly, bus, fire, belt, gpu, stairs, catering, loader, cone, chock, person): f()
    pickup("ops", False); pickup("follow", True)
    def g(v): return "[" + ", ".join(map(g, v)) + "]" if isinstance(v, (list, tuple)) else ("%.3f" % v if isinstance(v, float) else str(v))
    with open(os.path.join(ROOT, "vehicles/vehicle_data.gd"), "w") as fh:
        fh.write("class_name VehicleData\nextends RefCounted\n## Generated by tools/make_vehicles.py. Metres, front at -Z.\nconst D := {\n" + "".join('\t"%s": {%s},\n' % (k, ", ".join('"%s": %s' % (a, g(b)) for a, b in v.items())) for k, v in META.items()) + "}\n")
    for k, v in META.items(): print(k, v["tris"])
