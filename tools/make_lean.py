#!/usr/bin/env python3
"""Fewer triangles, the same picture. Last step for the models of the rooms, after tools/make_merge.py (tools/make_tower.py, make_floors.py ... call it). A file that is done already is left alone.

  unseen  Faces that no eye can see are taken out: undersides, backs against a wall, what stands inside something else. Nothing is guessed: rays go from every face to places where an eye can be
          (the air of the room that one can look into from where one stands, the catwalk, the air around the tower) and only what none of them reaches is left out. No corner moves, the baked
          light stays as it is. A lamp, the torch and the sun are always in such a place, too, so the shadows lose nothing either.
  shade   What only throws a shadow ("cab__shade") needs no rounded edges: a dot of the shadow map is 9 mm at best. It may differ by ERR mm.
  casts   Models that are put together in the game (desks, chairs, the building at the foot of the tower) get such a mesh as well, "desk__shade", instead of all their faces.

  python3 tools/make_lean.py [tower floors desks | l9.glb ...] [--again]            needs: pip install meshoptimizer embreex
"""
import os, re, sys, time
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_merge as mm
ROOT = mm.ROOT; ERR = .004; LEFT = 1e-6      # of a million looks one may end on a face that is gone: less than a dot in a picture
CLEAR = {"clear_glass", "case_glass", "water", "shade", "sky_ceiling", "star", "glass_in", "glass_out", "glass_in_low", "glass_out_low"}       # one looks through them
KEEP = {"carpet", "carpet_walk", "star", "sky_ceiling"}                   # the game reads the light on the floor out of these (tower.gd light_at)
ON = re.compile(r"print|engraved|led_|^ph_.*(leaves|plant)")             # printing lies a hair above its surface, leaves are cut out of their picture: nothing hides behind them
SPOTS = np.array([[1, 1, 1], [8, 1, 1], [1, 8, 1], [1, 1, 8], [6, 6, 1], [1, 6, 6], [6, 1, 6]], float); SPOTS /= SPOTS.sum(1)[:, None]

class Air:
    """Where an eye can be, and what stands in its way."""
    def __init__(s, solid, feet, seed=1):
        from embreex import rtcore_scene as rs; from embreex.mesh_construction import TriangleMesh
        s.scene = rs.EmbreeScene(); s.keep = TriangleMesh(s.scene, solid.astype(np.float32)); s.rng = np.random.default_rng(seed); p = solid.reshape(-1, 3); s.lo, s.hi = p.min(0) - .5, p.max(0) + .5
        out = s._shell(20000); at = s._standing(feet); one = np.concatenate([at, out[:4000]]); more = s.rng.uniform(s.lo, s.hi, (240000, 3)); ok = s._reached(more, one); more = more[ok & s._wide(more, .05)]
        s.eyes = np.concatenate([at, more]); s.out = out; s.stand = at; print(f"    {len(at)} places to stand, {len(more)} more where a head fits, {len(out)} around the tower")
    def hit(s, a, d, far): return s.scene.run(a.astype(np.float32), d.astype(np.float32), dists=np.asarray(far, np.float32), query="INTERSECT") >= 0
    def free(s, a, b, cut=.0015): d = b - a; l = np.maximum(np.linalg.norm(d, axis=1), 1e-6); return ~s.hit(a, d / l[:, None], np.maximum(l - cut, 1e-4))
    def _dirs(s, n): d = s.rng.normal(size=(n, 3)); return d / np.linalg.norm(d, axis=1)[:, None]
    def _wide(s, p, r, n=24): return ~np.any([s.hit(p, np.repeat(d[None], len(p), 0), np.full(len(p), r)) for d in s._dirs(n)], axis=0)
    def _shell(s, n): # all around, near and far; not below the ground
        c, r = (s.lo + s.hi) / 2, np.linalg.norm(s.hi - s.lo) / 2; d = s._dirs(n); return c + d * (r * s.rng.uniform(1.0, 6.0, n))[:, None]
    def _standing(s, feet): # a person fits there: free down to his knees, and room around the head
        o = []
        for y, size in feet:
            for e in (1.15, 1.45, 1.68, 1.9): q = np.column_stack([s.rng.uniform(-size, size, 6000), np.full(6000, y + e), s.rng.uniform(-size, size, 6000)]); q = q[~s.hit(q, np.repeat([[0., -1., 0.]], len(q), 0), np.full(len(q), e - .55))]; o.append(q[s._wide(q, .22)])
        return np.concatenate(o)
    def _reached(s, p, seeds, tries=40):
        ok = np.zeros(len(p), bool)
        for _ in range(tries): k = np.nonzero(~ok)[0]; ok[k[s.free(seeds[s.rng.integers(len(seeds), size=len(k))], p[k])]] = True
        return ok

def unseen(tri, air, most=700):
    """True for every triangle that no eye sees from its front."""
    from scipy.spatial import cKDTree
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]; nrm = np.cross(e1, e2); size = np.linalg.norm(nrm, axis=1); nrm /= np.maximum(size, 1e-12)[:, None]; todo = np.arange(len(tri)); rng = air.rng; tree = cKDTree(air.eyes); calm = 0
    pick = lambda q: q[rng.integers(len(q), size=len(todo))]
    for r in range(most):
        if not len(todo): break
        w = SPOTS[r % 7] if r < 28 else rng.dirichlet((1, 1, 1)); p = np.einsum("j,ijk->ik", w, tri[todo]); n = nrm[todo]; was = len(todo)
        if r % 3 == 2: # away from the face in any direction, and from a place on that way to a known eye: finds what one sees through a gap
            d = air._dirs(len(todo)); d *= np.sign((d * n).sum(1))[:, None]; far = np.exp(rng.uniform(np.log(.06), np.log(6), len(todo))); q = p + d * far[:, None]; ok = air.free(q, p)
            k = np.nonzero(ok)[0]; ok[k] = False
            for _ in range(3): kk = k[~ok[k]]; ok[kk] |= air.free(air.eyes[rng.integers(len(air.eyes), size=len(kk))], q[kk])
            k = np.nonzero(ok)[0]; ok[k] = air._wide(q[k], .03, 12)
        else:
            e = pick(air.eyes) if r % 6 == 0 else pick(air.out) if r % 6 == 3 else air.eyes[tree.query(p, k=[int(rng.integers(1, 40))], workers=4)[1][:, 0]]; ok = np.zeros(len(todo), bool); f = ((e - p) * n).sum(1) > 0; ok[f] = air.free(e[f], p[f])
        todo = todo[~ok]; calm = calm + 1 if was - len(todo) <= max(2, was * 2e-6) else 0
        if calm > 60: break
    o = np.zeros(len(tri), bool); o[todo] = True; print(f"    {len(todo)} of {len(tri)} faces are never seen ({r + 1} rounds)"); return o

def looks(tri, air, n, seed):
    """A person looks around: n million looks from places where an eye can be, half of them from where he stands or walks. True for every face such a look ends on."""
    front = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); rng = np.random.default_rng(seed); hit = np.zeros(len(tri), int); seen = 0; inside = 0
    for r in range(n):
        q = (air.stand, air.eyes, air.stand, air.out)[r % 4]; e = q[rng.integers(len(q), size=1000000)]; d = rng.normal(size=(1000000, 3)); d /= np.linalg.norm(d, axis=1)[:, None]
        if r % 4 == 3: c = (air.lo + air.hi) / 2 + rng.uniform(-.5, .5, e.shape) * (air.hi - air.lo) - e; d = c / np.linalg.norm(c, axis=1)[:, None]      # from outside towards the tower, not into the sky
        i = air.scene.run(e.astype(np.float32), d.astype(np.float32), query="INTERSECT"); k = i >= 0; i, d = i[k], d[k]; k = (front[i] * d).sum(1) < 0; seen += k.sum(); inside += (~k).sum(); hit += np.bincount(i[k], minlength=len(tri))
    return hit, seen, inside

def light(p, i, err=ERR, small=.02):
    """The same shape with fewer faces; nothing moves further than err."""
    import meshoptimizer as mo
    u, f, n, lab = mm.islands(p, i); lo = np.full((n, 3), 9e9); hi = -lo
    for a in range(3): np.minimum.at(lo[:, a], lab, u[:, a]); np.maximum.at(hi[:, a], lab, u[:, a])
    f = f[(hi - lo).max(1)[lab[f[:, 0]]] >= small]; f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])].reshape(-1).astype(np.uint32); u = np.ascontiguousarray(u, np.float32); o = np.zeros_like(f); k = mo.simplify(o, f, u, target_index_count=0, target_error=err, options=4)
    v, j = np.unique(o[:k], return_inverse=True); return u[v], j.reshape(-1).astype(np.uint32)

def cut(p, gone): # one primitive without these faces
    t = p["i"].reshape(-1, 3)[~gone]; u, i = np.unique(t, return_inverse=True); return {**{k: v[u] for k, v in p.items() if k != "i"}, "i": i.reshape(-1).astype(np.uint32)}

def rooms(path, feet, again=False):
    """One room or tower: unseen faces out, shadows light."""
    js, out = mm.load(path); extra = js["asset"].setdefault("extras", {}); t0 = time.time(); had = os.path.getsize(path)
    if extra.get("lean") and not again: print("already lean", os.path.basename(path)); return
    print(" ", os.path.basename(path)); group = lambda n: n.partition("__")[0]; mat = lambda n: n.partition("__")[2]
    fixed = [n for n in out if not group(n).startswith(("dyn", "glass", "veil")) and mat(n) not in CLEAR and not ON.search(mat(n))]; tris = lambda n: out[n]["POSITION"][out[n]["i"].reshape(-1, 3)]; names = list(fixed); tri = np.concatenate([tris(n) for n in names]).astype(float); air = Air(tri, feet); gone = unseen(tri, air); at = 0; won = 0
    for turn in range(12): # what the rays missed is found by looking around, until a fresh look finds nothing worth a word any more
        hit, seen, _ = looks(tri, air, 16, 100 + turn); bad = hit[gone].sum(); print(f"    {bad} of {seen} looks end on one of {(hit[gone] > 0).sum()} faces that were to go: they stay", flush=True); gone &= hit == 0
        if bad <= seen * LEFT: break
    else: raise SystemExit("too much would be taken out")
    for n in names:
        k = len(out[n]["i"]) // 3; g = gone[at:at + k]; at += k
        if mat(n) in KEEP or mat(n) in mm.LEAVES or not g.any(): continue
        won += g.sum()
        if g.all(): del out[n]
        else: out[n] = cut(out[n], g)
    for n in [n for n in out if mat(n) == "shade"]:
        t = tris(n).astype(float); was = len(t); g = unseen(t, air); q = cut(out[n], g); p, i = light(q["POSITION"], q["i"]); out[n] = {"POSITION": p, "i": i}; print(f"    {n}: {was} -> {len(i) // 3}")
    extra["lean"] = 1; mm.save(path, js, out); print(f"    {won} faces out, {had // 1024} -> {os.path.getsize(path) // 1024} KB, {time.time() - t0:.0f} s")

def casts(path, groups, quiet, err=.003, again=False, one=None):
    """A light mesh for the shadow of each of these groups. quiet: what throws none. one: all of them together under this name"""
    js, out = mm.load(path); extra = js["asset"].setdefault("extras", {})
    if extra.get("casts") and not again: print("already has its shadows", os.path.basename(path)); return
    sets = {}
    for n in list(out):
        g, _, m = n.partition("__")
        if m == "shade" and (one is None or g == one) and (one is not None or g in groups): del out[n]; continue
        if (groups is None or g in groups) and m not in quiet and not flat(out[n]["POSITION"]): sets.setdefault(one or g, []).append((out[n]["POSITION"], out[n]["i"]))
    for g, l in sets.items():
        k = np.cumsum([0] + [len(p) for p, _ in l]); i = np.concatenate([i + o for (_, i), o in zip(l, k)]); q, j = light(np.concatenate([p for p, _ in l]), i, err); out[g + "__shade"] = {"POSITION": q, "i": j}; print(f"  {os.path.basename(path)} {g}: the shadow of {len(l)} meshes, {len(i) // 3} -> {len(j) // 3} triangles")
    extra["casts"] = 1; mm.save(path, js, out)

def flat(p): # tower/shade.gd flat(): too small or too flat to throw a shadow one could see
    l = np.sort(p.max(0) - p.min(0)); return l[2] < .052 or l[0] < .020 and l[1] < .125 or l[1] < .004 or l[0] < .0015

FEET = {"tower/tower.glb": [(50.0, 7.2), (49.05, 9.2), (45.5, 7.0), (47.7, 4.0)], "floors/l10.glb": [(41.2, 7.2)], "floors/l9.glb": [(36.9, 7.2)], "floors/l8.glb": [(32.6, 7.2)], "floors/lb.glb": [(-36.0, 9.0)], "floors/land11.glb": [(45.5, 7.0)]}      # where one walks: height of the floor, how far from the middle
QUIET = {"shadow", "thread", "opal", "lamp_opal", "brass", "cable_tie", "steel", "clear_glass", "print", "print_brass", "white_line", "coffee"}      # tower/station_desk.gd QUIET, boss/desk_top.gd piece()

def main(what, again):
    A = ROOT + "/assets/"
    for f, feet in FEET.items():
        if f.split("/")[0] in what or os.path.basename(f) in what: rooms(A + f, feet, again)
    if "tower" in what or "chair" in what: casts(A + "tower/tower.glb", {"dyn_chair"}, QUIET, again=again)
    if "desks" in what: casts(A + "tower/station_desk_two.glb", None, QUIET, again=again); casts(A + "boss/boss_desk.glb", {"desk", "chair", "handset", "handset_red", "stick"}, QUIET - {"steel"}, again=again)

if __name__ == "__main__": main([a for a in sys.argv[1:] if not a.startswith("--")] or ["tower", "floors", "desks"], "--again" in sys.argv)
