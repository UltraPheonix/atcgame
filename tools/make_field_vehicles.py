#!/usr/bin/env python3
"""Builds the airfield teams' vehicles, birds and small things: assets/field/<kind>.glb, assets/field/decals.png, field/world/field_vehicle_data.gd.
   python3 tools/make_field_vehicles.py
Same space, material numbers and GLB layout as tools/make_vehicles.py, so vehicles/vehicle.gdshader paints them. Body shells are rounded with
Blender's Python module (bpy / bmesh): every pressed-steel edge gets a real radius that catches the light."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import make_vehicles as MV
from make_vehicles import (Car, T, hexa, mirrors, rail, seat, PAINT, TRIM, DARK, TIRE, GLASS, METAL, HEAD, REAR, BEACON, INTER, HAZARD, ORANGE, HUB, WHITE,
	DECAL, CANVAS, SKIN, HIVIS, NAVY, MARK, GLOW, GRILLE)
from make_aircraft_lib import Mesh, Node, box, tube, revolve, plate, ellipsoid, write_glb, rot, V, norm

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = os.path.join(ROOT, "assets/field"); MV.OUT = OUT
DECALS = ["SNOW TEAM", "ELECTRICAL", "DE-ICING", "HALDEN AIRFIELD", "HALDEN", "DE-ICING FLUID", "KEEP CLEAR  50 m", "RUNWAY CARE", "H 1", "DANGER  HIGH VOLTAGE"]
AR = []

# ------------------------------------------------------------------ rounded solids from Blender
def solid(m, pts, mat, w=.05, seg=2, **kw):
    """Convex body through pts with rounded edges; big faces keep flat normals (area weighted)."""
    bm = bmesh.new()
    for p in pts: bm.verts.new([float(x) for x in p])
    r = bmesh.ops.convex_hull(bm, input=list(bm.verts)); junk = [g for g in r["geom_interior"] + r["geom_unused"] if isinstance(g, bmesh.types.BMVert)]
    if junk: bmesh.ops.delete(bm, geom=junk, context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=.02, verts=list(bm.verts), edges=list(bm.edges)); bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if w > 0:
        e = [x for x in bm.edges if len(x.link_faces) == 2 and x.calc_face_angle(0) > .17]
        bmesh.ops.bevel(bm, geom=e, offset=w, offset_type="OFFSET", segments=seg, profile=.5, affect="EDGES", clamp_overlap=True)
    bm.normal_update(); n = {}
    for f in bm.faces:
        a = f.calc_area()
        for v in f.verts: n[v] = n.get(v, np.zeros(3)) + np.array(f.normal) * a ** 1.5
    bmesh.ops.triangulate(bm, faces=list(bm.faces)); bm.verts.ensure_lookup_table(); ix = {v: i for i, v in enumerate(bm.verts)}
    m.raw([list(v.co) for v in bm.verts], [n[v] if v in n else (0, 1, 0) for v in bm.verts], [[ix[v] for v in f.verts] for f in bm.faces], mat, **kw); bm.free()

def rbox(m, c, size, mat, w=.05, seg=2, R=None, taper=None, shear=None, **kw):
    h = np.asarray(size, float) / 2; P = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float) * h; t = (P[:, 1] + h[1]) / (2 * h[1])
    if taper is not None: P[:, 0] *= 1 + (taper[0] - 1) * t; P[:, 2] *= 1 + (taper[1] - 1) * t
    if shear is not None: P[:, 0] += shear[0] * t; P[:, 2] += shear[1] * t
    if R is not None: P = P @ np.asarray(R, float).T
    solid(m, P + np.asarray(c, float), mat, min(w, h.min() * .9), seg, **kw)

def decal(m, row, c, w, h, face): MV.decal(m, row, c, min(w, h * AR[row] * 1.12), min(h, w / AR[row] * 1.12) if w / h < AR[row] else h, face)

def cab(c, w, z0, l, y0, h, mat=PAINT, belt=.50, stripes=True):
    """Modern forward-control lorry cab: raked and rounded front, wrap-round windscreen, door cuts, steps, sun visor. Two people sit inside."""
    m = c.m; mid = y0 + (h - y0) * belt; a = w / 2; z1 = z0 + l
    solid(m, [(-a, y0, z0 + .06), (a, y0, z0 + .06), (a, y0, z1), (-a, y0, z1), (-a, mid, z0), (a, mid, z0), (a, mid, z1), (-a, mid, z1)], mat, .11, 3)
    b = a - .10
    solid(m, [(-a + .035, mid - .06, z0 + .05), (a - .035, mid - .06, z0 + .05), (a - .035, mid - .06, z1 - .10), (-a + .035, mid - .06, z1 - .10), (-b, h, z0 + .34), (b, h, z0 + .34), (b, h, z1 - .14), (-b, h, z1 - .14)], GLASS, .07, 2)
    def post(p, q, wx=.05, wz=.06):
        p = V(*p); q = V(*q); o = [(-wx, 0, -wz), (wx, 0, -wz), (wx, 0, wz), (-wx, 0, wz)]; solid(m, [p + V(*k) for k in o] + [q + V(*k) for k in o], mat, .015, 1)
    for sd in (-1, 1):
        post((sd * (a - .04), mid - .05, z0 + .09), (sd * (b - .01), h, z0 + .37)); post((sd * (a - .03), mid - .05, z0 + l * .60), (sd * (b + .0), h, z0 + l * .62), .035, .05); post((sd * (a - .04), mid - .05, z1 - .10), (sd * (b - .01), h, z1 - .14), .05, .10)
        box(m, (sd * (a + .004), (y0 + mid) / 2, z0 + l * .60), (.012, mid - y0 - .12, .025), DARK); box(m, (sd * (a + .02), mid - .20, z0 + l * .70), (.03, .04, .17), DARK, .01)
        for k in range(2): rbox(m, (sd * (a - .10), y0 - .12 - k * .24, z0 + l * .40), (.30, .06, .62), DARK, .015, 1)
        rbox(m, (sd * (a - .01), y0 + .10, z0 + l * .42), (.04, .15, l * .7), DARK, .01, 1)
    rbox(m, (0, h + .05, (z0 + .34 + z1 - .14) / 2), (b * 2 + .10, .17, l - .30), mat, .07, 3); rbox(m, (0, h - .02, z0 + .22), (b * 2 - .1, .05, .26), DARK, .02, 1, R=rot((1, 0, 0), -14))
    solid(m, [(-a - .02, y0 - .20, z0 - .06), (a + .02, y0 - .20, z0 - .06), (a + .02, y0 + .20, z0 - .10), (-a - .02, y0 + .20, z0 - .10), (-a - .02, y0 - .20, z0 + .30), (a + .02, y0 - .20, z0 + .30), (a + .02, y0 + .20, z0 + .30), (-a - .02, y0 + .20, z0 + .30)], DARK, .05, 2)
    rbox(m, (0, y0 + (mid - y0) * .58, z0 + .005), (w * .62, (mid - y0) * .42, .05), GRILLE, .015, 1); box(m, (0, mid - .13, z0 - .0), (w * .30, .05, .04), METAL, .01)
    for x in (-.42, .30): tube(m, (x * w * .5, mid + .02, z0 + .05), (x * w * .5 + .30, mid + .30, z0 + .13), .010, .008, DARK, 5)
    mirrors(m, a, mid + .34, z0 + .16, 1.15)
    for sd in (-1, 1): seat(m, sd * w * .25, mid - .20, z0 + l * .62)

def person_up(m, x, y, z, yaw=0., lean=0., arms=(60, 60), sit=False, mats=(HIVIS, WHITE), fwd=0.):
    """A figure in one piece. arms: degrees forward from hanging. sit: only down to the hips."""
    q = Mesh(); top = mats[0]
    if not sit:
        for sd in (-1, 1): tube(q, (sd * .10, .06, 0), (sd * .10, .92, 0), .066, .09, NAVY, 8); box(q, (sd * .105, .05, -.05), (.10, .10, .28), DARK, .03)
    torso(q, 0, .92, 0, lean, arms, mats)
    M = T(x, y, z, rot((0, 1, 0), yaw)); m.merge(q, M)

def torso(q, x, y, z, lean, arms, mats=(HIVIS, WHITE), look=0.):
    t = Mesh(); top = mats[0]
    ellipsoid(t, (0, 0, 0), (.175, .13, .13), NAVY, 10, 6); solid(t, [(-.165, .0, -.11), (.165, .0, -.11), (.165, .0, .11), (-.165, .0, .11), (-.215, .48, -.12), (.215, .48, -.12), (.215, .50, .10), (-.215, .50, .10)], top, .06, 2)
    tube(t, (0, .52, 0), (0, .64, -.01), .055, .05, SKIN, 8); ellipsoid(t, (0, .73, -.02), (.085, .115, .105), SKIN, 10, 8); ellipsoid(t, (0, .785, -.005), (.105, .085, .12), mats[1], 12, 6); [ellipsoid(t, (sd * .10, .735, .0), (.035, .055, .05), DARK, 8, 6) for sd in (-1, 1)]
    for sd, a in ((-1, arms[0]), (1, arms[1])):
        r = np.radians(a); s = V(sd * .235, .47, 0); e = s + V(sd * .03, -np.cos(r) * .29, -np.sin(r) * .29); r2 = r + .55; h = e + V(-sd * .05, -np.cos(r2) * .27, -np.sin(r2) * .27)
        tube(t, s, e, .058, .050, top, 8); tube(t, e, h, .047, .038, top, 8); ellipsoid(t, s, (.062, .062, .062), top, 8, 6); ellipsoid(t, h, (.042, .05, .048), DARK, 8, 6)
    q.merge(t, T(x, y, z, rot((1, 0, 0), -lean)))

def worklight(m, p, d=(0, -.35, -1)):
    d = norm(d); p = V(*p); rbox(m, p, (.20, .16, .10), DARK, .02, 1); box(m, p + d * .06, (.16, .12, .02), HEAD)

# ------------------------------------------------------------------ the snow convoy
def plough():
    """Runway plough: 6x4 lorry with a 6.6 m blade set at an angle; pulls the sweeper."""
    c = Car("plough"); m = c.m; MV.chassis(m, .5, -3.4, 4.4, .82); cab(c, 2.5, -4.35, 2.15, .92, 3.12)
    # snow gear box, air intake, exhaust, tank body with ballast and grit
    solid(m, [(-1.2, 1.12, -1.95), (1.2, 1.12, -1.95), (1.2, 1.12, 3.55), (-1.2, 1.12, 3.55), (-1.22, 2.35, -1.95), (1.22, 2.35, -1.95), (1.22, 2.35, 3.55), (-1.22, 2.35, 3.55)], PAINT, .09, 3)
    solid(m, [(-1.02, 2.30, -1.75), (1.02, 2.30, -1.75), (1.02, 2.30, 1.0), (-1.02, 2.30, 1.0), (-.86, 2.78, -1.6), (.86, 2.78, -1.6), (.86, 2.70, .9), (-.86, 2.70, .9)], WHITE, .08, 2)
    rbox(m, (0, 2.42, 2.3), (1.9, .18, 2.1), GRILLE, .04, 1)
    for sd in (-1, 1):
        for z in (-1.0, .75, 2.5): rbox(m, (sd * 1.225, 1.72, z), (.03, .86, 1.58), PAINT, .012, 1); box(m, (sd * 1.247, 1.62, z + .60), (.02, .20, .05), DARK)
        box(m, (sd * 1.246, 1.24, .8), (.014, .13, 5.3), HAZARD); decal(m, 0, (sd * 1.250, 1.95, .75), 1.5, .36, "LR"[(sd + 1) // 2]); decal(m, 3, (sd * 1.250, 1.62, -1.0), 1.2, .15, "LR"[(sd + 1) // 2])
        rbox(m, (sd * 1.02, .80, -.05), (.40, .52, 1.6), METAL if sd > 0 else DARK, .10, 3)
        for z, r in ((1.75, .53), (3.0, .53)): rbox(m, (sd * 1.10, 1.10, z), (.46, .04, 1.18), DARK, .015, 1)
    tube(m, (1.0, 1.3, -2.02), (1.0, 3.35, -2.02), .075, .075, METAL, 10); tube(m, (1.0, 2.2, -2.02), (1.0, 3.0, -2.02), .11, .11, DARK, 10); rail(m, [(-1.0, 2.4, 3.45), (-1.0, 3.25, 3.45), (1.0, 3.25, 3.45), (1.0, 2.4, 3.45)], .03)
    worklight(m, (-.8, 3.30, 3.45), (0, -.5, 1)); worklight(m, (.8, 3.30, 3.45), (0, -.5, 1)); worklight(m, (-1.0, 3.32, -3.85)); worklight(m, (1.0, 3.32, -3.85))
    # blade carrier
    for sd in (-1, 1): tube(m, (sd * .5, .62, -4.3), (sd * .55, .50, -5.35), .075, .075, DARK, 8)
    rbox(m, (0, .62, -4.52), (1.6, .60, .16), DARK, .03, 1); tube(m, (0, .95, -4.55), (0, .74, -5.3), .05, .05, METAL, 8)
    b = c.part("blade", (0, .50, -5.30)); R = rot((0, 1, 0), -31); n = 20; u = np.linspace(-1, 1, n)
    k = 9; a = np.linspace(-.05, 1.0, k); G = []
    for x in u:
        hh = 1.02 + .34 * (x * .5 + .5); d = .50 * (hh / 1.02); G.append([(x * 3.35, .06 + hh * t, d * (-.62 * np.sin(t * 2.5) + .50 * t * t) + .10) for t in a])
    G = np.array(G); M = lambda P: np.asarray(P, float) @ R.T + V(0, 0, -5.42)
    b.grid(M(G), ORANGE, orient=M(V(0, 0, -1)) - M(V(0, 0, 0))); b.grid(M(G + V(0, 0, .05)), DARK, orient=M(V(0, 0, 1)) - M(V(0, 0, 0)))
    for x in np.linspace(-3.0, 3.0, 7): hh = 1.02 + .34 * (x / 6.7 + .5); solid(b, M([(x - .03, .10, .02), (x + .03, .10, .02), (x + .03, .10, .34), (x - .03, .10, .34), (x - .03, hh * .9, .12), (x + .03, hh * .9, .12), (x + .03, hh * .8, .34), (x - .03, hh * .8, .34)]), DARK, 0)
    solid(b, M([(-3.35, .0, .03), (3.35, .0, .03), (3.35, .13, .03), (-3.35, .13, .03), (-3.35, .0, .10), (3.35, .0, .10), (3.35, .13, .10), (-3.35, .13, .10)]), DARK, 0)
    tube(b, M(V(-2.9, .52, .36)), M(V(2.9, .56, .36)), .07, .07, METAL, 10); rbox(b, (0, .52, -5.36), (.9, .36, .42), DARK, .05, 2)
    for x in (-3.30, 3.30): hh = 1.1 + .34 * (x / 6.7 + .5); tube(b, M(V(x, hh, .1)), M(V(x, hh + .75, .1)), .016, .016, DARK, 5); solid(b, M([(x - .012, hh + .45, .1), (x + .012, hh + .45, .1), (x - .012, hh + .75, .1), (x + .012, hh + .75, .1), (x, hh + .45, .42), (x, hh + .75, .42)]), ORANGE, 0)
    c.lamps(.98, 1.12, -4.46, 4.50, (.34, .16)); rbox(m, (0, .98, 4.42), (2.4, .30, .10), HAZARD, .02, 1); c.bar((0, 3.40, -3.1), 1.7); c.beacon((-1.0, 3.30, 3.45), (1.0, 3.30, 3.45))
    tube(m, (0, .62, 4.2), (0, .62, 4.75), .07, .07, METAL, 8)
    c.wheel(1.05, -3.25, .53, .32, True); c.wheel(1.05, 1.75, .53, .28, dual=True); c.wheel(1.05, 3.0, .53, .28, dual=True); c.save(len=9.0, w=2.55, h=3.5, hitch=4.75, wb=5.6, mouth=[0., .5, -5.4], blade_w=5.8)

def sweeper():
    """Towed sweeper: a 5.4 m steel brush at an angle under a hood and, behind it, the air blast that dries the runway."""
    c = Car("sweeper"); m = c.m
    solid(m, [(-1.1, .82, -2.2), (1.1, .82, -2.2), (1.1, .82, 4.2), (-1.1, .82, 4.2), (-1.1, 1.10, -2.6), (1.1, 1.10, -2.6), (1.1, 1.10, 4.2), (-1.1, 1.10, 4.2)], DARK, .04, 1)
    for sd in (-1, 1): tube(m, (sd * .8, .92, -2.3), (0, .66, -4.7), .075, .065, DARK, 8)
    # engine housing with fan
    solid(m, [(-1.15, 1.08, 1.0), (1.15, 1.08, 1.0), (1.15, 1.08, 4.25), (-1.15, 1.08, 4.25), (-1.05, 2.45, 1.25), (1.05, 2.45, 1.25), (1.05, 2.45, 4.15), (-1.05, 2.45, 4.15)], PAINT, .11, 3)
    revolve(m, (0, 2.42, 2.4), (0, 1, 0), [(0, .62), (.16, .62), (.18, .56), (.10, .50), (.10, .001)], DARK, 24, flat=True); tube(m, (.8, 2.4, 3.6), (.8, 3.0, 3.6), .07, .07, METAL, 10)
    for sd in (-1, 1):
        rbox(m, (sd * 1.10, 1.70, 2.6), (.05, .85, 2.2), GRILLE, .01, 1, R=rot((0, 0, 1), sd * 4.2)); decal(m, 7, (sd * 1.155, 1.18, 2.6), 2.0, .20, "LR"[(sd + 1) // 2])
        # nozzles of the air blast near the ground
        solid(m, [(sd * .55, .30, 3.35), (sd * 2.65, .14, 3.05), (sd * 2.65, .14, 3.25), (sd * .55, .30, 3.85), (sd * .55, .86, 3.35), (sd * 2.65, .34, 3.05), (sd * 2.65, .34, 3.25), (sd * .55, .86, 3.85)], TRIM, .04, 1)
        tube(m, (sd * .5, 1.1, 3.6), (sd * .9, .62, 3.55), .22, .18, DARK, 12)
    R = rot((0, 1, 0), -24); M = lambda P: np.asarray(P, float) @ R.T + V(0, 0, -.65)
    t = np.linspace(-.35, np.pi * .92, 12); H = np.stack([np.stack([np.full(12, x), .66 + np.sin(t) * .84, -np.cos(t) * .84], -1) for x in np.linspace(-2.75, 2.75, 5)]); m.grid(M(H), PAINT, orient=(0, 1, 0)); m.grid(M(H * V(1, .985, .96)), DARK, orient=(0, -1, 0))
    for x in (-2.75, 2.75): o = np.stack([np.full(12, x), .66 + np.sin(t) * .84, -np.cos(t) * .84], -1); m.cap(M(o), PAINT, M(V(np.sign(x), 0, 0)) - M(V(0, 0, 0))); m.cap(M(o * V(.995, 1, 1)), DARK, M(V(-np.sign(x), 0, 0)) - M(V(0, 0, 0)))
    b = c.part("brush", (0, .60, -.65)); nn = 30; st = 34; rr = np.array([.60 if i % 2 else .52 for i in range(nn)] + [.60 if 0 % 2 else .52])
    P = np.stack([np.stack([np.full(nn + 1, x), .60 + np.sin(np.linspace(0, 2 * np.pi, nn + 1) + k * .35) * rr, np.cos(np.linspace(0, 2 * np.pi, nn + 1) + k * .35) * rr], -1) for k, x in enumerate(np.linspace(-2.68, 2.68, 13))])
    b.grid(M(P), METAL); b.cap(M(P[0][:-1]), DARK, M(V(-1, 0, 0)) - M(V(0, 0, 0))); b.cap(M(P[-1][:-1]), DARK, M(V(1, 0, 0)) - M(V(0, 0, 0)))
    c.meta["axis"] = [float(x) for x in R @ V(1, 0, 0)]
    rbox(m, (0, 1.0, 4.42), (2.5, .34, .10), HAZARD, .02, 1); [box(m, (sd * 1.0, 1.32, 4.32), (.24, .15, .06), REAR, .02) for sd in (-1, 1)]; c.meta["tail"] = [1.0, 1.32, 4.4]; c.beacon((-.9, 2.52, 3.9), (.9, 2.52, 3.9)); worklight(m, (0, 2.55, 4.1), (0, -.6, 1))
    c.wheel(1.0, 1.4, .46, .30, dual=False); c.wheel(1.0, 2.55, .46, .30); c.save(len=9.0, w=5.4, h=3.0, bar=4.7, hitch=4.4)

def sprayer():
    """De-icing sprayer: 6x4 tank lorry; four boom sections unfold to 34 m."""
    c = Car("sprayer"); m = c.m; MV.chassis(m, .5, -3.6, 4.6, .80); cab(c, 2.5, -4.85, 2.05, .88, 2.95)
    n = 30; t = np.linspace(0, 2 * np.pi, n + 1); e = 2.5; cx = np.sign(np.cos(t)) * np.abs(np.cos(t)) ** (2 / e) * 1.22; cy = np.sign(np.sin(t)) * np.abs(np.sin(t)) ** (2 / e) * .88
    pr = [(-2.45, .80), (-2.40, .92), (-2.28, .985), (-2.2, 1.0), (3.45, 1.0), (3.53, .985), (3.65, .92), (3.70, .80)]; P = np.stack([np.stack([cx * r, 2.06 + cy * r, np.full(n + 1, z)], -1) for z, r in pr]); m.grid(P, WHITE); m.cap(P[0][:-1], WHITE, V(0, 0, -1)); m.cap(P[-1][:-1], WHITE, V(0, 0, 1))
    for z in (-1.4, .1, 1.6, 3.0): B = np.stack([np.stack([cx * 1.012, 2.06 + cy * 1.012, np.full(n + 1, z + d)], -1) for d in (-.05, .05)]); m.grid(B, METAL)
    for z in (-.9, .9, 2.5): revolve(m, (0, 2.92, z), (0, 1, 0), [(0, .28), (.12, .28), (.15, .22), (.15, .001)], METAL, 16, flat=True)
    rail(m, [(-.4, 2.92, -1.9), (-.4, 3.42, -1.9), (-.4, 3.42, 3.2), (-.4, 2.92, 3.2)], .025); rail(m, [(.4, 2.92, -1.9), (.4, 3.42, -1.9), (.4, 3.42, 3.2), (.4, 2.92, 3.2)], .025); box(m, (0, 2.95, .65), (.7, .03, 5.0), GRILLE)
    for sd in (-1, 1):
        rbox(m, (sd * 1.08, .92, -.2), (.34, .62, 2.3), PAINT, .05, 2); box(m, (sd * 1.257, .92, -.2), (.012, .10, 2.2), HAZARD); decal(m, 5, (sd * 1.236, 2.20, .65), 3.3, .40, "LR"[(sd + 1) // 2]); decal(m, 3, (sd * 1.232, 1.76, .65), 2.4, .19, "LR"[(sd + 1) // 2])
        for z in (2.2, 3.45): rbox(m, (sd * 1.10, 1.09, z), (.46, .04, 1.15), DARK, .015, 1)
    rbox(m, (0, 1.05, 4.35), (2.3, .75, .85), PAINT, .07, 2); tube(m, (0, .62, 4.95), (0, 1.62, 4.95), .09, .09, DARK, 10)
    def truss(q, x0, x1, y, z, s):
        for dy, dz in ((0, 0), (.36, 0), (.18, .26)): tube(q, (s * x0, y + dy, z + dz), (s * x1, y + dy * .6, z + dz * .6), .032, .024, ORANGE, 6)
        k = 9; X = np.linspace(x0, x1, k)
        for i in range(k - 1):
            f = 1 - .4 * i / k; tube(q, (s * X[i], y, z), (s * X[i + 1], y + .36 * f, z), .016, .016, ORANGE, 4, caps=False); tube(q, (s * X[i], y + .36 * f, z), (s * X[i + 1], y + .18 * f, z + .26 * f), .016, .016, ORANGE, 4, caps=False)
        for x in np.arange(x0 + .5, x1, 1.0): tube(q, (s * x, y, z), (s * x, y - .16, z), .022, .030, DARK, 5)
    for sd, nm in ((-1, "L"), (1, "R")):
        a = c.part("in" + nm, (sd * .75, .78, 5.05)); truss(a, .75, 8.6, .78, 5.05, sd); b = c.part("out" + nm, (sd * 8.7, .78, 5.05)); truss(b, 8.8, 17.0, .78, 5.05, sd); rbox(b, (sd * 17.05, .92, 5.12), (.10, .40, .34), MARK, .02, 1)
    c.lamps(.96, 1.02, -4.98, 4.82, (.32, .16)); rbox(m, (0, .72, 4.84), (2.3, .16, .10), HAZARD, .02, 1); c.bar((0, 3.24, -3.7), 1.6); c.beacon((-.9, 1.62, 4.7), (.9, 1.62, 4.7))
    c.wheel(1.05, -3.75, .52, .32, True); c.wheel(1.05, 2.2, .52, .28, dual=True); c.wheel(1.05, 3.45, .52, .28, dual=True); c.save(len=9.9, w=2.5, h=3.5, wb=6.5, boom=[17., .62, 5.05])

def van():
    """The electricians' high-roof van, side door open on a wall of drawers."""
    c = Car("van"); m = c.m; a = 1.0
    solid(m, [(-a, .42, -2.05), (a, .42, -2.05), (a, .42, 2.85), (-a, .42, 2.85), (-a, 1.22, -2.05), (a, 1.22, -2.05), (a, 1.22, 2.90), (-a, 1.22, 2.90)], PAINT, .10, 3)
    solid(m, [(-.92, .46, -2.82), (.92, .46, -2.82), (a, .46, -1.7), (-a, .46, -1.7), (-.86, .92, -2.88), (.86, .92, -2.88), (a - .02, 1.25, -1.75), (-a + .02, 1.25, -1.75), (-.84, 1.10, -2.55), (.84, 1.10, -2.55)], PAINT, .10, 3)
    solid(m, [(-a + .03, 1.18, -2.0), (a - .03, 1.18, -2.0), (a - .03, 1.18, 2.88), (-a + .03, 1.18, 2.88), (-.83, 2.42, -.75), (.83, 2.42, -.75), (.84, 2.42, 2.78), (-.84, 2.42, 2.78)], PAINT, .13, 3)
    # windscreen and door glass lie just proud of the shell
    def pane(p, off): p = np.array(p, float) + V(*off); m.tris(p, [(0, 1, 2, 3)], GLASS); m.tris(p, [(3, 2, 1, 0)], GLASS)
    pane([(-.88, 1.26, -1.99), (.88, 1.26, -1.99), (.76, 2.24, -1.00), (-.76, 2.24, -1.00)], (0, .012, -.022))
    for sd in (-1, 1):
        pane([(sd * .955, 1.28, -1.72), (sd * .955, 1.28, -.55), (sd * .885, 1.98, -.55), (sd * .885, 1.98, -1.12)], (sd * .032, 0, 0)); box(m, (sd * 1.004, .86, -.48), (.012, .74, .02), DARK); box(m, (sd * 1.004, .86, .95), (.012, .74, .02), DARK); box(m, (sd * 1.012, 1.10, -.62), (.03, .035, .15), DARK, .01)
        box(m, (sd * 1.005, .62, .4), (.012, .10, 4.4), HAZARD); decal(m, 1, (sd * 1.010, .98, 1.85), 1.6, .24, "LR"[(sd + 1) // 2]); rbox(m, (sd * .97, .50, .1), (.10, .14, 3.0), DARK, .03, 1)
    for x in (-.45, .45): pane([(x + .36, 1.35, 2.90), (x - .36, 1.35, 2.90), (x - .34, 2.05, 2.83), (x + .34, 2.05, 2.83)], (0, 0, .03))
    box(m, (0, 1.3, 2.93), (.02, 1.6, .02), DARK); rbox(m, (0, .50, -2.86), (1.86, .30, .16), DARK, .05, 2); rbox(m, (0, .50, 2.94), (1.9, .22, .14), DARK, .04, 2); rbox(m, (0, .80, -2.87), (.95, .16, .04), GRILLE, .01, 1); mirrors(m, .98, 1.42, -1.55, .8)
    # roof rack: ladder, cable drum, lamp box
    for z in (-.4, 1.0, 2.4): tube(m, (-.80, 2.52, z), (.80, 2.52, z), .025, .025, METAL, 6); [tube(m, (sd * .80, 2.40, z), (sd * .80, 2.54, z), .025, .025, METAL, 6) for sd in (-1, 1)]
    for x in (-.62, -.22): rail(m, [(x, 2.58, -.7), (x, 2.58, 2.75)], .03)
    for z in np.arange(-.6, 2.7, .3): rail(m, [(-.62, 2.58, z), (-.22, 2.58, z)], .016)
    rbox(m, (.42, 2.62, 1.2), (.52, .20, 1.7), METAL, .04, 1); c.bar((0, 2.60, -.62), 1.2); c.beacon((.6, 2.46, 2.6)); c.lamps(.74, .80, -2.82, 2.93, (.28, .17)); c.wheel(.86, -1.95, .36, .23, True); c.wheel(.86, 1.75, .36, .23); c.save(len=5.8, w=2.0, h=2.7, wb=3.7)

def deicer():
    """Aircraft de-icing truck: heated tanks and pumps, a turntable with a telescoping boom and an open basket with its operator and nozzle."""
    c = Car("deicer"); m = c.m; MV.chassis(m, .5, -3.4, 4.4, .80); cab(c, 2.45, -4.7, 1.95, .86, 2.75, WHITE)
    solid(m, [(-1.2, 1.05, -2.55), (1.2, 1.05, -2.55), (1.2, 1.05, 1.65), (-1.2, 1.05, 1.65), (-1.2, 2.55, -2.55), (1.2, 2.55, -2.55), (1.2, 2.55, 1.65), (-1.2, 2.55, 1.65)], WHITE, .12, 3)
    solid(m, [(-1.2, 1.05, 1.75), (1.2, 1.05, 1.75), (1.2, 1.05, 4.65), (-1.2, 1.05, 4.65), (-1.2, 2.05, 1.75), (1.2, 2.05, 1.75), (1.2, 2.05, 4.65), (-1.2, 2.05, 4.65)], PAINT, .09, 3)
    for sd in (-1, 1):
        rbox(m, (sd * 1.205, 1.52, 3.2), (.04, .66, 2.4), GRILLE, .01, 1); box(m, (sd * 1.208, 2.36, -.45), (.012, .16, 4.0), ORANGE); decal(m, 2, (sd * 1.212, 1.86, -.45), 2.4, .46, "LR"[(sd + 1) // 2]); decal(m, 6, (sd * 1.212, 1.38, -.45), 1.8, .18, "LR"[(sd + 1) // 2])
        rbox(m, (sd * 1.05, .74, -.5), (.38, .50, 2.2), DARK, .06, 2)
        for z in (-2.85, 3.5): tube(m, (sd * .95, .85, z), (sd * 1.25, .55, z), .06, .06, METAL, 8)
    tube(m, (.75, 2.5, -2.0), (.75, 3.1, -2.0), .13, .12, METAL, 12); tube(m, (.35, 2.5, -2.0), (.35, 2.95, -2.0), .10, .10, METAL, 12); rail(m, [(-1.1, 2.55, 1.5), (-1.1, 3.05, 1.5), (-1.1, 3.05, -2.4), (-1.1, 2.55, -2.4)], .025)
    tube(m, (0, 2.05, 3.55), (0, 2.42, 3.55), .55, .50, DARK, 20)
    t = c.part("turret", (0, 2.42, 3.55)); revolve(t, (0, 2.42, 3.55), (0, 1, 0), [(0, .52), (.12, .52), (.14, .46), (.14, .001)], METAL, 20, flat=True); rbox(t, (0, 2.86, 3.55), (.62, .72, .80), PAINT, .07, 2); [rbox(t, (sd * .36, 3.05, 3.55), (.10, .70, .70), DARK, .03, 1) for sd in (-1, 1)]
    a = c.part("arm", (0, 3.10, 3.55)); solid(a, [(-.20, 2.90, 3.9), (.20, 2.90, 3.9), (.20, 3.34, 3.9), (-.20, 3.34, 3.9), (-.17, 2.95, -2.6), (.17, 2.95, -2.6), (.17, 3.28, -2.6), (-.17, 3.28, -2.6)], WHITE, .05, 2)
    [box(a, (sd * .196, 3.12, .6), (.012, .12, 5.4), ORANGE) for sd in (-1, 1)]; tube(a, (0, 2.86, 2.4), (0, 2.90, 0.2), .07, .05, METAL, 10); tube(a, (.26, 3.30, 3.6), (.24, 3.26, -2.5), .035, .035, DARK, 6)
    s = c.part("tele", (0, 3.10, 3.55)); solid(s, [(-.13, 2.98, 1.0), (.13, 2.98, 1.0), (.13, 3.24, 1.0), (-.13, 3.24, 1.0), (-.12, 2.99, -3.6), (.12, 2.99, -3.6), (.12, 3.22, -3.6), (-.12, 3.22, -3.6)], METAL, .03, 1)
    k = c.part("basket", (0, 3.10, -3.6)); z = -4.35; box(k, (0, 2.60, z), (1.15, .06, 1.05), DARK, .01); rbox(k, (0, 3.0, -3.74), (.5, .8, .14), DARK, .03, 1)
    for x in (-.56, .56):
        rbox(k, (x, 2.98, z), (.05, .72, 1.04), PAINT, .02, 1)
    for zz in (z - .52, z + .52): rbox(k, (0, 2.98, zz), (1.10, .72, .05), PAINT, .02, 1)
    rail(k, [(-.56, 3.66, z - .52), (.56, 3.66, z - .52), (.56, 3.66, z + .52), (-.56, 3.66, z + .52), (-.56, 3.66, z - .52)], .028); [rail(k, [(x, 3.3, zz), (x, 3.66, zz)], .022) for x in (-.56, .56) for zz in (z - .52, z + .52)]
    person_up(k, 0, 2.62, z + .08, arms=(62, 70), mats=(HIVIS, WHITE)); rbox(k, (.30, 3.42, z - .46), (.34, .26, .16), DARK, .03, 1); worklight(k, (-.42, 3.74, z - .52)); worklight(k, (.42, 3.74, z - .52))
    g = c.part("nozzle", (0, 3.52, z - .62)); tube(g, (0, 3.52, z - .50), (0, 3.50, z - 1.35), .045, .035, METAL, 10); tube(g, (0, 3.50, z - 1.30), (0, 3.495, z - 1.52), .075, .095, DARK, 12); tube(g, (.12, 3.46, z - .50), (.10, 3.45, z - 1.30), .028, .028, ORANGE, 8)
    c.lamps(.94, 1.0, -4.82, 4.72, (.32, .16)); rbox(m, (0, .80, 4.72), (2.3, .18, .10), HAZARD, .02, 1); c.bar((0, 3.0, -3.7), 1.5); c.beacon((-.95, 2.12, 4.4), (.95, 2.12, 4.4)); c.wheel(1.03, -3.6, .50, .30, True); c.wheel(1.05, 3.0, .50, .27, dual=True)
    c.save(len=9.5, w=2.5, h=3.9, wb=6.6, boom=[3.10, 3.55, 7.15, 5.5], nozzle=[3.52, float(z - 1.55)])

# ------------------------------------------------------------------ people and things
def kneeler():
    """The electrician at a lamp: one knee down, both hands at the light, tool bag, torch on the helmet."""
    c = Car("kneeler"); m = c.m
    tube(m, (-.11, .44, .02), (-.13, .10, -.06), .092, .072, NAVY, 8); tube(m, (-.13, .085, -.06), (-.12, .075, .40), .068, .055, NAVY, 8); box(m, (-.12, .09, .47), (.10, .15, .11), DARK, .03)      # knee on the ground
    tube(m, (.11, .46, .0), (.14, .52, -.42), .094, .075, NAVY, 8); tube(m, (.14, .52, -.42), (.14, .08, -.40), .072, .056, NAVY, 8); box(m, (.14, .05, -.46), (.10, .10, .28), DARK, .03)
    torso(m, 0, .46, 0, 24, (34, 30)); box(m, (0, 1.24, -.44), (.05, .04, .03), HEAD, .008)
    rbox(m, (.62, .17, -.25), (.34, .30, .52), ORANGE, .05, 2); rbox(m, (.62, .35, -.25), (.06, .08, .34), DARK, .02, 1); rbox(m, (.36, .05, -.62), (.10, .06, .24), METAL, .01, 1); revolve(m, (-.55, .16, -.5), (1, 0, 0), [(-.10, .16), (.10, .16), (.10, .05), (-.10, .05)], DARK, 14, flat=True)
    c.save(h=1.3)

def hydrant():
    c = Car("hydrant"); m = c.m; box(m, (0, .04, 0), (1.5, .08, 1.5), WHITE, .01); revolve(m, (0, .08, 0), (0, 1, 0), [(0, .24), (.05, .24), (.07, .17), (.95, .16), (1.0, .20), (1.06, .20), (1.10, .17), (1.24, .12), (1.30, .001)], TRIM, 20)
    for a in (0, 90, 180): d = rot((0, 1, 0), a) @ V(1, 0, 0); p = V(0, .78, 0); tube(m, p + d * .12, p + d * .33, .085, .085, TRIM, 12); tube(m, p + d * .33, p + d * .40, .11, .11, METAL, 8)
    for x in (-.65, .65):
        for z in (-.65, .65): tube(m, (x, .05, z), (x, .95, z), .06, .06, HAZARD, 10)
    box(m, (0, 1.62, .66), (.02, .5, .02), METAL); decal(m, 8, (0, 1.72, .68), .40, .26, "B"); box(m, (0, 1.72, .665), (.46, .34, .02), TRIM); tube(m, (0, .05, .66), (0, 1.6, .66), .025, .025, METAL, 6); decal(m, 8, (0, 1.72, .652), .40, .26, "F"); c.save()

def bits():
    """What lies on a runway and should not: a strip of tire tread, a bent panel, a bolt and a bag of tools."""
    c = Car("tread"); m = c.m; u = np.linspace(0, 1, 13); P = np.stack([np.stack([np.full(5, 0) + np.linspace(-.16, .16, 5) + .10 * np.sin(x * 3), np.full(5, .02 + .22 * np.sin(x * 3.1) ** 2) + .012 * np.array([0, 1, 1, 1, 0]), np.full(5, (x - .5) * 1.7) + .05 * np.linspace(-1, 1, 5)], -1) for x in u]); m.grid(P, TIRE, orient=(0, 1, 0)); m.grid(P - V(0, .02, 0), TIRE, orient=(0, -1, 0)); c.save()
    c = Car("panel"); m = c.m; plate(m, [(-.45, .03, -.3), (.5, .05, -.32), (.42, .30, .26), (-.38, .06, .34)], .012, WHITE); plate(m, [(-.45, .03, -.3), (-.38, .06, .34), (-.62, .16, .2), (-.6, .14, -.2)], .012, METAL); c.save()

def drone():
    c = Car("drone"); m = c.m; solid(m, [(-.09, -.04, -.17), (.09, -.04, -.17), (.09, -.04, .17), (-.09, -.04, .17), (-.07, .06, -.13), (.07, .06, -.13), (.07, .06, .13), (-.07, .06, .13)], WHITE, .025, 2); ellipsoid(m, (0, -.07, -.13), (.045, .045, .05), DARK, 10, 8)
    for a in (45, 135, 225, 315): d = rot((0, 1, 0), a) @ V(0, 0, -1); tube(m, d * .08, d * .30 + V(0, .03, 0), .016, .013, WHITE, 6); tube(m, d * .30, d * .30 + V(0, .065, 0), .022, .022, DARK, 8); revolve(m, d * .30 + V(0, .07, 0), (0, 1, 0), [(0, .155), (.004, .155), (.004, .001)], GRILLE, 16, flat=True); revolve(m, d * .30 + V(0, .07, 0), (0, -1, 0), [(0, .155), (.0, .001)], GRILLE, 16, flat=True)
    for sd in (-1, 1): rail(m, [(sd * .06, -.03, -.09), (sd * .12, -.16, -.09), (sd * .12, -.16, .09), (sd * .06, -.03, .09)], .008, DARK)
    c.save()

def bird(name, span, L, body, neck, beak):
    """Bird in flight. COLOR = (zone, 0, 0, how far out on the wing / 255); UV2.x = x at rest: the shader bends the wings. Zones: 0 back, 1 belly, 2 head, 3 wing tip, 4 beak, 5 tail, 6 legs."""
    b = Node("body"); m = b.mesh; r = body
    st = [(-L * .5 - neck, r * .10, .02), (-L * .5 - neck * .9, r * .42, .02), (-L * .5 - neck * .72, r * .46, .02), (-L * .5 - neck * .45, r * (.34 if neck > .2 else .6), .01), (-L * .36, r * .62, 0), (-L * .18, r * .98, 0), (L * .05, r, 0), (L * .24, r * .72, .01), (L * .40, r * .30, .02), (L * .5, r * .10, .02)]
    n = 10; t = np.linspace(0, 2 * np.pi, n + 1); P = np.stack([np.stack([np.cos(t) * q, y + np.sin(t) * q * .92, np.full(n + 1, z)], -1) for z, q, y in st]); zone = np.where(np.sin(t) > (-.1 if name == "goose" else .15), 0, 1); Z = np.stack([np.where(np.arange(len(st)) == i, 0, 0)[i] + (np.full(n + 1, 2) if i < 4 else zone) for i in range(len(st))])
    m.grid(P, 0); m.c[-1][:, 0] = Z.reshape(-1)
    tube(m, (0, .015, st[0][0] + .01), (0, .0, st[0][0] - beak), r * .16, r * .05, 4, 6)
    for sd in (-1, 1):
        plate(m, [(0, .02, L * .34), (sd * r * .95, .02, L * .62), (0, .02, L * .66)], .008, 5); h = span / 2
        # leading and trailing edge along the half span, a small hand kink as in gulls
        s = np.linspace(0, 1, 7); lead = np.array([-.10, -.16, -.20, -.19, -.13, -.04, .10]) * L * 1.15; chord = np.array([.46, .45, .42, .36, .28, .18, .04]) * L * 1.0
        for up in (1, -1):
            Q = np.stack([np.stack([np.full(3, sd * (r * .5 + (h - r * .5) * k)), np.array([.028, .034 * (1 - k * .6), .02]) + (0 if up > 0 else -.012), np.array([lead[i], lead[i] + chord[i] * .4, lead[i] + chord[i]])], -1) for i, k in enumerate(s)])
            m.grid(Q, 0, orient=(0, up, 0)); nn = m.c[-1]; k = np.abs(m.p[-1][:, 0]) / h; nn[:, 0] = np.where(k > .80, 3, 0 if up > 0 else 1); nn[:, 3] = np.clip(k * 255, 0, 255)
    write_glb(os.path.join(OUT, name + ".glb"), [b], name); print(name, m.ntri())

def decal_sheet():
    from PIL import Image, ImageDraw, ImageFont
    import glob
    f = [p for p in glob.glob("/usr/share/fonts/**/*.[to]tf", recursive=True) if "Italic" not in p and any(k in p for k in ("Inter-Bold", "Inter-SemiBold", "Carlito-Bold", "LiberationSans-Bold", "DejaVuSans-Bold"))]; f.sort(key=lambda p: [k in p for k in ("Inter", "Carlito", "Liberation", "DejaVu")].index(True)); f = f[0]
    W, H = 1024, 96; im = Image.new("L", (W, H * 16), 0); d = ImageDraw.Draw(im)
    for i, s in enumerate(DECALS):
        ft = ImageFont.truetype(f, 88); b = d.textbbox((0, 0), s, font=ft); t = Image.new("L", (b[2] - b[0] + 8, b[3] - b[1] + 8), 0); ImageDraw.Draw(t).text((4 - b[0], 4 - b[1]), s, font=ft, fill=255); im.paste(t.resize((W - 16, H - 14), Image.LANCZOS), (8, i * H + 7)); AR.append((b[2] - b[0]) / (b[3] - b[1]))
    im.save(os.path.join(OUT, "decals.png"))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); decal_sheet()
    for f in (plough, sweeper, sprayer, van, deicer, kneeler, hydrant, bits, drone): f()
    bird("gull", 1.25, .46, .075, .05, .05); bird("goose", 1.65, .62, .115, .30, .07)
    def g(v): return "[" + ", ".join(map(g, v)) + "]" if isinstance(v, (list, tuple)) else ("%.3f" % v if isinstance(v, float) else str(v))
    with open(os.path.join(ROOT, "field/world/field_vehicle_data.gd"), "w") as fh:
        fh.write("class_name FieldVehicleData\nextends RefCounted\n## Generated by tools/make_field_vehicles.py. Metres, front at -Z.\nconst D := {\n" + "".join('\t"%s": {%s},\n' % (k, ", ".join('"%s": %s' % (a, g(b)) for a, b in v.items())) for k, v in MV.META.items()) + "}\n")
    for k, v in MV.META.items(): print(k, v["tris"])
