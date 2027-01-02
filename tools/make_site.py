#!/usr/bin/env python3
"""The builders' machines for field/world/field_site.gd: assets/field/digger.glb (20 t excavator) and roller.glb (tandem roller). Adds their sizes to field/world/field_vehicle_data.gd.
   python3 tools/make_site.py"""
import os, sys, re
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_field_vehicles as F
from make_field_vehicles import *

def hexbox(m, c, size, mat, ang):
    h = np.asarray(size, float) / 2; q = np.array([(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1), (-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)], float) * h
    MV.hexa(m, q @ rot((1, 0, 0), ang).T + np.asarray(c, float), mat)

def track(m, sd):
    """One crawler: an endless belt with cleats round two big wheels, rollers between them."""
    x = sd * 1.18; w = .30; r = .44; zf, zr = -1.62, 1.62
    P = [(.46 + r * np.cos(a), zf - r * np.sin(a)) for a in np.radians(np.linspace(0, 180, 9))] + [(.46 + r * np.cos(a), zr - r * np.sin(a)) for a in np.radians(np.linspace(180, 360, 9))]
    P = np.array(P); n = len(P)
    for k in range(n):
        a, b = P[k], P[(k + 1) % n]; L = np.hypot(*(b - a)); steps = max(1, int(round(L / .19)))
        for q in range(steps):
            c = a + (b - a) * (q + .5) / steps; ang = np.degrees(np.arctan2(b[0] - a[0], b[1] - a[1])); hexbox(m, (x, c[0], c[1]), (w * 2, .055, L / steps * .94), DARK, -ang); hexbox(m, (x, c[0], c[1]), (w * 2 - .04, .11, .045), METAL, -ang)
    for z, rr in ((zf, .36), (zr, .36)): revolve(m, (x, .46, z), (1, 0, 0), [(-.16, .001), (-.16, rr), (.16, rr), (.16, .001)], PAINT, 18, flat=True); revolve(m, (x, .46, z), (sd, 0, 0), [(.17, .14), (.24, .12), (.24, .001)], METAL, 12, flat=True)
    for z in np.linspace(-1.0, 1.0, 6): revolve(m, (x, .22, z), (1, 0, 0), [(-.18, .001), (-.18, .13), (.18, .13), (.18, .001)], DARK, 10, flat=True)
    rbox(m, (x, .47, 0), (.30, .30, 2.9), PAINT, .05, 2)

def digger():
    c = Car("digger"); m = c.m; track(m, -1); track(m, 1); rbox(m, (0, .70, 0), (2.0, .34, 1.5), PAINT, .06, 2); revolve(m, (0, .86, 0), (0, 1, 0), [(0, .78), (.16, .78), (.16, .001)], DARK, 24, flat=True)
    h = c.part("house", (0, 1.02, 0))
    rbox(h, (0, 1.16, .35), (2.5, .26, 3.5), DARK, .05, 2); rbox(h, (.72, 1.78, .55), (1.06, 1.0, 2.2), PAINT, .12, 3); rbox(h, (-.72, 1.66, 1.05), (1.06, .78, 1.3), PAINT, .10, 3)
    solid(h, [(-1.24, 1.06, 1.55), (1.24, 1.06, 1.55), (1.10, 1.06, 2.40), (-1.10, 1.06, 2.40), (-1.24, 2.16, 1.55), (1.24, 2.16, 1.55), (1.06, 2.10, 2.42), (-1.06, 2.10, 2.42)], TRIM, .16, 3)        # counterweight
    for z in (.1, .5, .9): rbox(h, (1.256, 1.82, z), (.02, .52, .26), GRILLE, .005, 1)
    tube(h, (.78, 2.25, 1.2), (.78, 2.72, 1.2), .06, .06, METAL, 10); rail(h, [(.30, 2.28, -.4), (.30, 2.95, -.4), (.30, 2.95, 1.3), (.30, 2.28, 1.3)], .022)
    # cab on the left: dark glass all round, yellow pillars and roof, somebody inside
    solid(h, [(-1.22, 1.28, -1.28), (-.28, 1.28, -1.28), (-.28, 1.28, .36), (-1.22, 1.28, .36), (-1.22, 1.72, -1.34), (-.28, 1.72, -1.34), (-.28, 1.72, .36), (-1.22, 1.72, .36)], PAINT, .06, 2)
    solid(h, [(-1.19, 1.70, -1.30), (-.31, 1.70, -1.30), (-.31, 1.70, .32), (-1.19, 1.70, .32), (-1.17, 2.78, -1.02), (-.33, 2.78, -1.02), (-.33, 2.78, .30), (-1.17, 2.78, .30)], GLASS, .05, 2); rbox(h, (-.75, 2.84, -.36), (.96, .13, 1.46), PAINT, .05, 2)
    for x in (-1.19, -.31):
        for (z0, z1) in ((-1.29, -1.01), (.30, .29)): tube(h, (x, 1.70, z0), (x, 2.80, z1), .035, .035, PAINT, 6)
    tube(h, (-1.20, 1.70, -.45), (-1.18, 2.80, -.42), .028, .028, PAINT, 6); person_up(h, -.75, 1.40, -.25, sit=True, arms=(50, 50)); seat(h, -.75, 1.62, -.15); worklight(h, (-1.05, 2.96, -1.0)); worklight(h, (-.45, 2.96, -1.0)); mirrors(h, .30, 2.2, -1.2, .7)
    # arm: boom with its knee, stick, bucket. Pivots are in vehicle space, so that the game can turn one after the other.
    A = V(.18, 1.72, -.95); K = V(.18, 4.55, -3.35); B = V(.18, 4.30, -5.75); D = V(.18, 1.62, -5.20)
    def limb(q, p0, p1, w, h0, h1, mat=PAINT):
        p0, p1 = V(*p0), V(*p1); d = norm(p1 - p0); u = norm(np.cross(d, V(1, 0, 0))); e = V(w / 2, 0, 0); solid(q, [p0 - e - u * h0, p0 + e - u * h0, p0 + e + u * h0, p0 - e + u * h0, p1 - e - u * h1, p1 + e - u * h1, p1 + e + u * h1, p1 - e + u * h1], mat, .04, 2)
    def ram(q, p0, p1, t=.55, r=.075): p0, p1 = V(*p0), V(*p1); k = p0 + (p1 - p0) * t; tube(q, p0, k, r, r, PAINT, 10); tube(q, k, p1, r * .55, r * .55, METAL, 10)
    def pin(q, p, w, r=.11): revolve(q, p, (1, 0, 0), [(-w / 2, .001), (-w / 2, r), (w / 2, r), (w / 2, .001)], METAL, 14, flat=True)
    b = c.part("boom", A); limb(b, A, K, .46, .20, .36); limb(b, K, B, .42, .36, .17); pin(b, A, .62, .15); pin(b, B, .56)
    for sd in (-1, 1): ram(b, A + V(sd * .36, -.38, -.55), A + (K - A) * .56 + V(sd * .36, 0, 0))
    ram(b, K + V(0, .42, .35), B + V(0, .62, .25), .5); decal_box(b, K)
    s = c.part("stick", B); limb(s, B + V(0, .52, .22), D, .34, .20, .12); pin(s, D, .46, .09); ram(s, B + V(0, -.15, -.24), D + V(0, .52, -.34), .6, .06)
    k = c.part("bucket", D); prof = np.array([(.10, -.20), (.18, .28), (-.10, .62), (-.55, .62), (-.95, .25), (-1.08, -.30)]); w = .56       # (y, z) from the pivot, mouth towards the cab
    for sd in (-1, 1):
        q = np.array([(D[0] + sd * w, D[1] + y, D[2] - z) for y, z in prof]); m2 = list(range(len(q))); k.tris(q + V(sd * .012, 0, 0), [tuple(m2 if sd > 0 else m2[::-1])], METAL); k.tris(q - V(sd * .012, 0, 0), [tuple(m2[::-1] if sd > 0 else m2)], METAL)
    P = np.stack([np.stack([np.full(len(prof), D[0] + x), D[1] + prof[:, 0], D[2] - prof[:, 1]], -1) for x in (-w, w)]); k.grid(P, TRIM); k.grid(P + (np.array([D[0], D[1] - .45, D[2] - .25]) - P) * np.array([0, .03, .03]), METAL, inside=True)
    for x in np.linspace(-w + .08, w - .08, 5): rbox(k, (D[0] + x, D[1] - 1.14, D[2] + .30), (.09, .22, .07), METAL, .015, 1)
    c.beacon((-.75, 2.92, .10)); c.meta["head"] = [.45, 2.96, -1.05]; c.meta["tail"] = [.9, 1.6, 2.42]; c.save(len=9.0, w=3.0, h=3.0, arm=[[float(x) for x in p] for p in (A, B, D)])
def decal_box(b, K): rbox(b, (K[0], K[1] + .30, K[2] - .02), (.30, .05, .22), METAL, .01, 1)

def roller():
    c = Car("roller"); m = c.m
    for i, z in enumerate((-1.62, 1.62)):
        d = c.part("w%d" % i, (0, .66, z)); u = np.linspace(0, 1, 2); revolve(d, (0, .66, z), (1, 0, 0), [(-.92, .30), (-.92, .62), (-.88, .66), (.88, .66), (.92, .62), (.92, .30)], METAL, 40)
        for sd in (-1, 1): revolve(d, (0, .66, z), (sd, 0, 0), [(.86, .60), (.86, .001)], DARK, 24, flat=True); [rbox(d, np.array((sd * .88, .66, z)) + rot((1, 0, 0), a) @ V(0, .36, 0), (.04, .40, .12), TRIM, .01, 1, R=rot((1, 0, 0), a)) for a in (0, 72, 144, 216, 288)]
        for sd in (-1, 1): rbox(m, (sd * 1.02, .92, z), (.13, .80, .62), PAINT, .05, 2)
        rbox(m, (0, 1.42, z), (2.16, .26, .78), PAINT, .07, 2); tube(m, (-.9, 1.36, z - .62), (.9, 1.36, z - .62), .035, .035, METAL, 8); rbox(m, (0, 1.20, z + (.72 if i else -.72)), (1.8, .10, .06), DARK, .01, 1)
    solid(m, [(-.86, .80, -1.0), (.86, .80, -1.0), (.86, .80, 1.25), (-.86, .80, 1.25), (-.86, 1.62, -1.0), (.86, 1.62, -1.0), (.80, 1.72, 1.25), (-.80, 1.72, 1.25)], PAINT, .10, 3); [rbox(m, (sd * .865, 1.22, .55), (.02, .46, .9), GRILLE, .005, 1) for sd in (-1, 1)]
    rbox(m, (0, .72, .0), (1.2, .30, 1.6), DARK, .05, 2); box(m, (0, 1.64, -.35), (1.7, .05, 1.2), DARK, .01); seat(m, .22, 1.92, -.15); rbox(m, (.22, 2.12, -.72), (.5, .36, .14), DARK, .04, 2); tube(m, (.22, 2.28, -.66), (.22, 2.36, -.58), .19, .19, DARK, 16); person_up(m, .22, 1.66, -.15, sit=True, arms=(55, 55))
    for x in (-.82, .82):
        for z in (-.85, .75): tube(m, (x, 1.60, z), (x * .96, 3.02, z * .92), .038, .038, PAINT, 8)
    rbox(m, (0, 3.07, -.04), (1.86, .09, 1.95), PAINT, .04, 2); rail(m, [(-.84, 2.15, -.85), (-.84, 2.15, .75)], .025); rail(m, [(.84, 2.15, -.85), (.84, 2.15, .75)], .025)
    c.lamps(.78, 1.42, -2.03, 2.03, (.18, .14)); c.beacon((0, 3.13, .6)); c.w.append(.66); c.save(len=4.6, w=2.2, h=3.1, wb=3.2)

if __name__ == "__main__":
    F.decal_sheet = None
    for f in (digger, roller): f()
    def g(v): return "[" + ", ".join(map(g, v)) + "]" if isinstance(v, (list, tuple)) else ("%.3f" % v if isinstance(v, float) else str(v))
    p = os.path.join(ROOT, "field/world/field_vehicle_data.gd"); s = open(p).read()
    for k in ("digger", "roller"):
        line = '\t"%s": {%s},\n' % (k, ", ".join('"%s": %s' % (a, g(b)) for a, b in MV.META[k].items())); s = re.sub(r'\t"%s": .*\n' % k, "", s); s = s.rstrip()[:-1] + line + "}\n"; print(k, MV.META[k]["tris"])
    open(p, "w").write(s)
