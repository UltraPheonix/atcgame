#!/usr/bin/env python3
"""Fewer triangles, the same picture. Last step for the models of the rooms, after tools/make_merge.py (tools/make_tower.py, make_floors.py ... call it). A file that is done already is left alone.

  unseen  Faces that no eye can see are taken out: undersides, backs against a wall, what stands inside something else. Nothing is guessed: rays go from every face to places where an eye can be
          (the air of the room that one can look into from where one stands, the catwalk, the air around the tower) and only what none of them reaches is left out. No corner moves, the baked
          light stays as it is. A lamp, the torch and the sun are always in such a place, too, so the shadows lose nothing either.
  behind  Where boards, tiles or boxes only touch and share no corners, the card leaves out single dots along the joint, and no ray finds that. What lies first behind such a joint stays:
          the dark sheet under the boards of a floor, or the sky would sparkle through it.
  pieces  A mesh that fills the room is drawn whole and in full wherever one looks: the large ones are cut in two to five, where that is worth the draw calls.
  shade   What only throws a shadow ("cab__shade") needs no rounded edges: a dot of the shadow map is 9 mm at best. It may differ by ERR mm.
  casts   Models that are put together in the game (desks, chairs, the building at the foot of the tower) get such a mesh as well, "desk__shade", instead of all their faces.

  python3 tools/make_lean.py [tower floors desks out effects | l9.glb ... | airfield --from=DIR] [--again]            needs: pip install meshoptimizer embreex
"""
import os, re, sys, time
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_merge as mm
ROOT = mm.ROOT; ERR = .004; LEFT = 1e-6      # of a million looks one may end on a face that is gone: less than a dot in a picture
CLEAR = {"clear_glass", "case_glass", "water", "shade", "sky_ceiling", "star", "glass_in", "glass_out", "glass_in_low", "glass_out_low"}       # one looks through them
KEEP = {"carpet", "carpet_walk", "star", "sky_ceiling", "lino", "laminate", "epoxy", "rug", "rug_dark", "tile", "concrete"}      # the game reads the light on the floor out of these (tower.gd light_at, floors.gd FLOORS_OF)
ON = re.compile(r"print|engraved|led_|^ph_.*(leaves|plant)")             # printing lies a hair above its surface, leaves are cut out of their picture: nothing hides behind them
SPOTS = np.array([[1, 1, 1], [8, 1, 1], [1, 8, 1], [1, 1, 8], [6, 6, 1], [1, 6, 6], [6, 1, 6]], float); SPOTS /= SPOTS.sum(1)[:, None]

class Air:
    """Where an eye can be, and what stands in its way. outer: it may also be outside and look at the walls from there; the floors below are only drawn while one is in them."""
    def __init__(s, solid, feet, outer, seed=1):
        from embreex import rtcore_scene as rs; from embreex.mesh_construction import TriangleMesh
        s.scene = rs.EmbreeScene(); s.keep = TriangleMesh(s.scene, solid.astype(np.float32)); s.rng = np.random.default_rng(seed); s.tri = solid; s.n = np.cross(solid[:, 1] - solid[:, 0], solid[:, 2] - solid[:, 0]); s.n /= np.maximum(np.linalg.norm(s.n, axis=1), 1e-12)[:, None]; p = solid.reshape(-1, 3); s.lo, s.hi = p.min(0) - .5, p.max(0) + .5
        out = s._shell(20000); at = s._standing(feet); one = np.concatenate([at, out[:4000]]); more = s.rng.uniform(s.lo, s.hi, (240000, 3)); ok = s._reached(more, one); ok &= s._wide(more, .05)
        if not outer: y, size = feet[0]; a = np.arange(8) * np.pi / 4; ok &= (more[:, [0]] * np.sin(a) - more[:, [2]] * np.cos(a)).max(1) < size; out = at
        more = more[ok]
        s.eyes = np.concatenate([at, more]); s.out = out; s.stand = at; print(f"    {len(at)} places to stand, {len(more)} more where a head fits, {len(out)} around the tower")
    def hit(s, a, d, far): return s.scene.run(a.astype(np.float32), d.astype(np.float32), dists=np.asarray(far, np.float32), query="INTERSECT") >= 0
    def free(s, a, b, cut=.0015): d = b - a; l = np.maximum(np.linalg.norm(d, axis=1), 1e-6); return ~s.hit(a, d / l[:, None], np.maximum(l - cut, 1e-4))
    def first(s, q, d, far=60.): # the face a look or the light ends on, or -1: like the card it goes on through everything that shows its back
        out = np.full(len(q), -1); go = np.arange(len(q)); q = q + 0.; left = np.broadcast_to(np.asarray(far, float), (len(q),)) + 0.
        for _ in range(12):
            r = s.scene.run(q[go].astype(np.float32), d[go].astype(np.float32), dists=left[go].astype(np.float32), query="INTERSECT"); h = r >= 0; go, r = go[h], r[h]; slope = (s.n[r] * d[go]).sum(1); front = slope < 0; out[go[front]] = r[front]
            go, r, slope = go[~front], r[~front], slope[~front]; l = np.clip(((s.tri[r, 0] - q[go]) * s.n[r]).sum(1) / np.maximum(slope, 1e-9), 0, 60) + 2e-4; q[go] += d[go] * l[:, None]; left[go] -= l; go = go[left[go] > 1e-4]
            if not len(go): break
        return out
    def sees(s, a, b, cut=.0015): d = b - a; l = np.maximum(np.linalg.norm(d, axis=1), 1e-6); return s.first(a, d / l[:, None], np.maximum(l - cut, 1e-4)) < 0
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
            d = air._dirs(len(todo)); d *= np.sign((d * n).sum(1))[:, None]; far = np.exp(rng.uniform(np.log(.06), np.log(6), len(todo))); q = p + d * far[:, None]; ok = air.sees(q, p)
            k = np.nonzero(ok)[0]; ok[k] = False
            for _ in range(3): kk = k[~ok[k]]; ok[kk] |= air.sees(air.eyes[rng.integers(len(air.eyes), size=len(kk))], q[kk])
            k = np.nonzero(ok)[0]; ok[k] = air._wide(q[k], .03, 12)
        else:
            e = pick(air.eyes) if r % 6 == 0 else pick(air.out) if r % 6 == 3 else air.eyes[tree.query(p, k=[int(rng.integers(1, 40))], workers=4)[1][:, 0]]; ok = np.zeros(len(todo), bool); f = ((e - p) * n).sum(1) > 0; ok[f] = air.sees(e[f], p[f])
        todo = todo[~ok]; calm = calm + 1 if was - len(todo) <= max(2, was * 2e-6) else 0
        if calm > 60: break
    o = np.zeros(len(tri), bool); o[todo] = True; print(f"    {len(todo)} of {len(tri)} faces are never seen ({r + 1} rounds)"); return o

def looks(tri, air, n, seed):
    """A person looks around: n million looks from places where an eye can be, half of them from where he stands or walks. True for every face such a look ends on."""
    from concurrent.futures import ThreadPoolExecutor
    def million(r):
        rng = np.random.default_rng((seed, r)); q = (air.stand, air.eyes, air.stand, air.out)[r % 4]; e = q[rng.integers(len(q), size=1000000)]; d = rng.normal(size=(1000000, 3)); d /= np.linalg.norm(d, axis=1)[:, None]
        if r % 4 == 3 and air.out is not air.stand: c = (air.lo + air.hi) / 2 + rng.uniform(-.5, .5, e.shape) * (air.hi - air.lo) - e; d = c / np.linalg.norm(c, axis=1)[:, None]      # from outside towards the tower, not into the sky
        i = air.first(e, d); i = i[i >= 0]; return np.bincount(i, minlength=len(tri)), len(i)
    with ThreadPoolExecutor(4) as x: l = list(x.map(million, range(n)))
    return sum(h for h, _ in l), sum(k for _, k in l)

def suns(tri, air, n, seed):
    """The same for the light: n million rays of a sun that stands anywhere above the ground, through any place of the room."""
    hit = np.zeros(len(tri), int); all = 0
    for r in range(n // 4):
        rng = np.random.default_rng((seed, r, 1)); p = rng.uniform(air.lo, air.hi, (1000000, 3)); d = rng.normal(size=p.shape); d[:, 1] = -np.abs(d[:, 1]); d /= np.linalg.norm(d, axis=1)[:, None]; i = air.first(p - d * 30, d, 80.); i = i[i >= 0]; hit += np.bincount(i, minlength=len(tri)); all += len(i)
    return hit, all

def proof(tri, gone, air, rays):
    """What unseen() missed is found by looking around, until a fresh look finds nothing worth a word any more."""
    corner = np.unique(np.round(tri.reshape(-1, 3), 4), axis=0, return_inverse=True)[1].reshape(-1, 3)
    for turn in range(80):
        hit, seen = rays(tri, air, 40, 100 + turn); bad = hit[gone].sum(); new = gone & (hit > 0); print(f"    {bad} of {seen} {rays.__name__} end on one of {new.sum()} faces that were to go: they and their neighbours stay", flush=True)
        if bad <= seen * LEFT: return gone
        k = np.zeros(corner.max() + 1, bool); k[corner[new]] = True; gone = gone & ~k[corner].any(1)
    raise SystemExit("too much would be taken out")

def behind(tri, gone, air, turns=48):
    """True for every face that was to go and lies first behind a joint between faces that stay."""
    c = np.unique(np.round(tri.reshape(-1, 3), 4), axis=0, return_inverse=True)[1].reshape(-1, 3); n = air.n; size = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1); back = np.zeros(len(tri), bool)
    stay = np.nonzero(~gone & (size > 1e-9))[0]; e = np.sort(np.concatenate([c[stay][:, [k, (k + 1) % 3]] for k in range(3)]), axis=1); _, j, many = np.unique(e[:, 0].astype(np.int64) * (c.max() + 1) + e[:, 1], return_inverse=True, return_counts=True)
    at = np.nonzero(many[j.reshape(-1)] == 1)[0]; f, k = stay[at % len(stay)], at // len(stay); a, b = tri[f, k], tri[f, (k + 1) % 3]      # an edge with one face only
    for _ in range(turns):
        p = a + (b - a) * air.rng.uniform(.03, .97, (len(f), 1)); d = air._dirs(len(f)); d *= -np.sign((d * n[f]).sum(1))[:, None]; ok = air.free(p - d * .06, p, .002); q, d = p[ok] + d[ok] * 2e-4, d[ok]
        x = air.first(q, d); x = x[x >= 0]; back[x[gone[x]]] = True
    print(f"    {back.sum()} of them lie behind a joint and stay"); return back

def light(p, i, err=ERR, small=.02):
    """The same shape with fewer faces; nothing moves further than err."""
    import meshoptimizer as mo
    u, f, n, lab = mm.islands(p, i); lo = np.full((n, 3), 9e9); hi = -lo
    for a in range(3): np.minimum.at(lo[:, a], lab, u[:, a]); np.maximum.at(hi[:, a], lab, u[:, a])
    f = f[(hi - lo).max(1)[lab[f[:, 0]]] >= small]; f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])].reshape(-1).astype(np.uint32); u = np.ascontiguousarray(u, np.float32); o = np.zeros_like(f); k = mo.simplify(o, f, u, target_index_count=0, target_error=err, options=4)
    v, j = np.unique(o[:k], return_inverse=True); return u[v], j.reshape(-1).astype(np.uint32)

def far(p, i, err):
    """For what stands fifty metres away and more, where a dot of the shadow is 8 to 15 cm: err for buildings, much less for masts, posts and rails, which would vanish."""
    lo, hi = sizes(p, i); thin = np.sort(hi - lo, axis=1)[:, 1] < 8 * err; f = i.reshape(-1, 3); l = [light(p, f[k].reshape(-1), e, 0) for k, e in ((thin, err / 6), (~thin, err)) if k.any()]
    l = [q for q in l if len(q[1])]; k = np.cumsum([0] + [len(q[0]) for q in l]); return np.concatenate([q[0] for q in l]), np.concatenate([q[1] + o for q, o in zip(l, k)]).astype(np.uint32)

def cut(p, gone): # one primitive without these faces
    t = p["i"].reshape(-1, 3)[~gone]; u, i = np.unique(t, return_inverse=True); return {**{k: v[u] for k, v in p.items() if k != "i"}, "i": i.reshape(-1).astype(np.uint32)}

def sizes(tri_p, i): # lowest and highest corner of the island of every face, and the islands
    u, f, n, lab = mm.islands(tri_p, i); lo = np.full((n, 3), 9e9); hi = -lo
    for a in range(3): np.minimum.at(lo[:, a], lab, u[:, a]); np.maximum.at(hi[:, a], lab, u[:, a])
    l = lab[f[:, 0]]; return lo[l], hi[l]

def views(feet, seats):
    """Eyes and the five planes of what they see: from the seats to the work in front of them, and from anywhere where one stands to anywhere."""
    rng = np.random.default_rng(3); E, N, W = [], [], []
    def add(eye, yaw, pitch, fov, w):
        cy, sy, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch); f = np.array([sy * cp, sp, -cy * cp]); r = np.array([cy, 0, sy]); u = np.cross(r, f); t = np.tan(np.radians(fov / 2)); h = t * 16 / 9; E.append(eye); N.append([f, f * t + u, f * t - u, f * h + r, f * h - r]); W.append(w)
    for x, y, z, yaw in seats:
        for dy in (-25, -10, 0, 10, 25):
            for dp in (-25, -15): add((x, y, z), np.radians(yaw + dy), np.radians(dp), 69.4, 1.0 / len(seats))
    y, size = feet[0]
    for _ in range(160): a = rng.uniform(0, 2 * np.pi); r = (size - 1.2) * np.sqrt(rng.random()); add((r * np.sin(a), y + 1.68, -r * np.cos(a)), rng.uniform(0, 2 * np.pi), np.radians(rng.uniform(-25, 5)), 60, .05)
    return np.array(E, float), np.array(N), np.array(W) / sum(W)

def pieces(out, feet, seats, least=4000):
    """A large mesh is drawn whole as soon as one corner of it is in the picture, and in full as long as the eye is inside its box. Cut in two to five where that saves more triangles than the draw
    calls cost (DRAW triangles each): an island is never cut in two, unless it is larger than 2.5 m."""
    look = {k: views(feet[k:], seats if k == 0 else ()) for k in {ROOM[g] for g in {n.split("__")[0] for n in out} if g in ROOM}}; more = 0; new = {}
    def cost(t, key, E, N, W):
        o = 0
        for k in np.unique(key): q = t[key == k].reshape(-1, 3); lo, hi = q.min(0), q.max(0); c = np.array([[x, y, z] for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]); d = np.einsum("vpk,vck->vpc", N, c[None] - E[:, None]); o += (W * (d.max(2) >= 0).all(1)).sum() * ((key == k).sum() + DRAW)
        return o
    for n, p in out.items():
        m = n.split("__")[1]; faces = len(p["i"]) // 3
        g = ROOM.get(n.split("__")[0])
        if faces < least or m in KEEP or m in CLEAR or g is None: new[n] = p; continue
        E, N, W = look[g]; up0 = feet[g][0] + 2.6
        t = p["POSITION"][p["i"].reshape(-1, 3)].astype(float); lo, hi = sizes(p["POSITION"], p["i"]); c = (lo + hi) / 2; big = (hi - lo).max(1) > 2.5; c[big] = t[big].mean(1); up = c[:, 1] > up0; z, x = (c[:, 2] < 0).astype(int), (c[:, 0] > 0).astype(int); q = ((np.degrees(np.arctan2(c[:, 0], -c[:, 2])) + 45) // 90 % 4).astype(int)
        ways = [up * 0, z, x, z * 2 + x, q, np.where(up, 9, z), np.where(up, 9, x), np.where(up, 9, z * 2 + x), np.where(up, 9, q), np.where(up, 9 + z, q)]; k = [cost(t, w, E, N, W) for w in ways]; b = int(np.argmin(k)); b = b if k[b] < k[0] * .9 - 1000 else 0
        for i, v in enumerate(np.unique(ways[b])): new[n if i == 0 else f"{n}__{i + 1}"] = cut(p, ways[b] != v)
        more += len(np.unique(ways[b])) - 1
    print(f"    {more} more pieces"); return new

ROOM = {"cab": 0, "radar": 2, "l7": 0, "l8": 0, "l9": 0, "l10": 0, "lb": 0}; DRAW = 6000                  # which of the floors in FEET it is
OUTSIDE = ((-99, 23.7, .02), (23.7, 47.6, .006), (47.6, 99, .006))      # the shaft, the drum with the floors 7 to 10, the cab and its catwalk: from, to, by how much the shadow may be off

def rooms(path, feet, seats=()):
    """One room or tower: unseen faces out, shadows light, large meshes in pieces."""
    js, out = mm.load(path); extra = js["asset"].setdefault("extras", {}); t0 = time.time(); had = os.path.getsize(path)
    if extra.get("lean"): print("already lean", os.path.basename(path)); return
    print(" ", os.path.basename(path)); group = lambda n: n.partition("__")[0]; mat = lambda n: n.split("__")[1]
    fixed = [n for n in out if not group(n).startswith(("dyn", "glass", "veil")) and mat(n) not in CLEAR and not ON.search(mat(n))]; tris = lambda n: out[n]["POSITION"][out[n]["i"].reshape(-1, 3)]; names = list(fixed); tri = np.concatenate([tris(n) for n in names]).astype(float); air = Air(tri, feet, "ext" in {group(n) for n in out}); gone = unseen(tri, air); at = 0; won = 0
    gone = proof(tri, gone, air, looks); gone &= ~behind(tri, gone, air)
    whole = {n: out[n] for n in out if group(n) == "ext"}
    for n in names:
        k = len(out[n]["i"]) // 3; g = gone[at:at + k]; at += k
        if mat(n) in KEEP or mat(n) in mm.LEAVES or not g.any(): continue
        won += g.sum()
        if g.all(): del out[n]
        else: out[n] = cut(out[n], g)
    for n in [n for n in out if mat(n) == "shade"]:
        t = tris(n).astype(float); was = len(t); y = t[:, :, 1]
        air = Air(t, [f for f in feet if y.min() - .5 < f[0] < y.max()], True); g = proof(t, unseen(t, air), air, suns); g &= ~behind(t, g, air)      # alone: the sun comes from outside, and much that hides a wall from us throws no shadow or is not drawn
        q = cut(out[n], g); p, i = light(q["POSITION"], q["i"]); out[n] = {"POSITION": p, "i": i}; print(f"    {n}: {was} -> {len(i) // 3}")
    out = pieces(quarters(outside(out, whole, feet)), feet, seats); extra["lean"] = 1; mm.save(path, js, out); print(f"    {won} faces out, {had // 1024} -> {os.path.getsize(path) // 1024} KB, {time.time() - t0:.0f} s")

def quarters(out, n="cab__shade"):
    """The shadow of the top room in four, north, east, south and west: each split of the sun's map leaves out what cannot throw its shadow into the picture. Every thing stays whole, and what is
    longer than three metres (floor, ceiling, walls) is in the first: a cut through a wall would let the sun in."""
    if n not in out: return out
    p = out[n]; lo, hi = sizes(p["POSITION"], p["i"]); m = (lo + hi) / 2; k = (np.degrees(np.arctan2(m[:, 0], -m[:, 2])) + 45) // 90 % 4; k[(hi - lo).max(1) > 3] = 0
    for s in range(4): out[n + (f"__{s + 1}" if s else "")] = cut(p, k != s)
    return out

def outside(out, whole, feet):
    """The outside of the tower: what hangs far below the cab is a mesh of its own, and three light ones throw the shadow."""
    ext = [n for n in out if n.startswith("ext__")]
    if not ext: return out
    t = np.concatenate([p["POSITION"][p["i"].reshape(-1, 3)] for p in whole.values()]).astype(float); air = Air(t, feet, True); g = proof(t, unseen(t, air), air, suns); g &= ~behind(t, g, air)      # without the rooms in it: they are not always drawn
    lo, hi = sizes(t.reshape(-1, 3).astype(np.float32), np.arange(len(t) * 3, dtype=np.uint32)); mid = (lo + hi)[:, 1] / 2
    for s, (a, b, err) in enumerate(OUTSIDE):
        k = (mid >= a) & (mid < b); q = t[k & ~g].reshape(-1, 3).astype(np.float32); p, i = light(q, np.arange(len(q), dtype=np.uint32), err); out["ext__shade" + (f"__{s + 1}" if s else "")] = {"POSITION": p, "i": i}; print(f"    shadow of the outside from {a} to {b} m: {k.sum()} -> {len(i) // 3}")
    for n in ext: # cut where the lowest of the casters end, by the middle of every thing
        lo, hi = sizes(out[n]["POSITION"], out[n]["i"]); low = (lo + hi)[:, 1] / 2 < OUTSIDE[-1][0]; p = out[n]
        if min(low.sum(), (~low).sum()) > 2000: out[n] = cut(p, low); out[n + "__2"] = cut(p, ~low)
    return out

def casts(path, groups, quiet, err=.003, again=False, one=None, by=light):
    """A light mesh for the shadow of each of these groups. quiet: what throws none. one: all of them together under this name"""
    js, out = mm.load(path); extra = js["asset"].setdefault("extras", {})
    if extra.get("casts") and not again: print("already has its shadows", os.path.basename(path)); return
    sets = {}
    for n in list(out):
        g, _, m = n.partition("__")
        if m == "shade" and (one is None or g == one) and (one is not None or g in groups): del out[n]; continue
        if (groups is None or g in groups) and m not in quiet and not flat(out[n]["POSITION"]): sets.setdefault(one or g, []).append((out[n]["POSITION"], out[n]["i"]))
    for g, l in sets.items():
        k = np.cumsum([0] + [len(p) for p, _ in l]); i = np.concatenate([i + o for (_, i), o in zip(l, k)]); q, j = by(np.concatenate([p for p, _ in l]), i, err); out[g + "__shade"] = {"POSITION": q, "i": j}; print(f"  {os.path.basename(path)} {g}: the shadow of {len(l)} meshes, {len(i) // 3} -> {len(j) // 3} triangles")
    extra["casts"] = 1; mm.save(path, js, out)

def flat(p): # tower/shade.gd flat(): too small or too flat to throw a shadow one could see
    l = np.sort(p.max(0) - p.min(0)); return l[2] < .052 or l[0] < .020 and l[1] < .125 or l[1] < .004 or l[0] < .0015

FEET = {"tower/tower.glb": [(50.0, 7.2), (49.05, 9.2), (45.5, 7.0), (47.7, 4.0)], "floors/l10.glb": [(41.2, 7.2)], "floors/l9.glb": [(36.9, 7.2)], "floors/l8.glb": [(32.6, 7.2)], "floors/l7.glb": [(28.3, 7.2)], "floors/lb.glb": [(-36.0, 9.0)], "floors/land11.glb": [(45.5, 7.0)]}      # where one walks: height of the floor, how far from the middle
SEATS = {"tower/tower.glb": [(1.1, 51.46, -5.48, 15), (-.11, 51.95, -2.2, 0), (-2.3, 51.46, -4.9, -25), (3.9, 51.46, -3.6, 45)]}      # eye and where he looks, degrees
QUIET = {"shadow", "thread", "opal", "lamp_opal", "brass", "cable_tie", "steel", "clear_glass", "print", "print_brass", "white_line", "coffee"}      # tower/station_desk.gd QUIET, boss/desk_top.gd piece()

def main(what, again):
    A = ROOT + "/assets/"
    for f, feet in FEET.items():
        if f.split("/")[0] in what or os.path.basename(f) in what: rooms(A + f, feet, SEATS.get(f, ()))
    if "tower" in what or "chair" in what: casts(A + "tower/tower.glb", {"dyn_chair"}, QUIET, again=again)
    if "out" in what: # nobody comes nearer than thirty metres to the building at the foot; what hangs on the tower is thin
        dull = set(re.findall(r'"(\w+)"', re.search(r"const NO_SHADE := \[(.*?)\]", open(ROOT + "/airfield/af_tower_out.gd").read()).group(1))); casts(A + "tower_out/base.glb", None, dull, .02, again, "base", far); casts(A + "tower_out/skin.glb", None, dull, .006, again, "skin")
    if "airfield" in what: # from tests/airfield_shade_test.gd; nobody comes nearer than fifty metres, where a dot of the shadow is 15 cm; a low sun makes five of every centimetre. The game counts the corners of a face the other way round than the file
        d = next(a.split("=")[1] for a in sys.argv if a.startswith("--from=")); out = {}
        for f in sorted(f for f in os.listdir(d) if f.endswith(".points")): n = f[:-7]; i = np.fromfile(f"{d}/{n}.faces", np.int32).astype(np.uint32).reshape(-1, 3)[:, ::-1].reshape(-1); q, j = far(np.fromfile(f"{d}/{n}.points", np.float32).reshape(-1, 3), i, .03); out[n + "__shade"] = {"POSITION": q, "i": j}; print(f"  {n}: {len(i) // 3} -> {len(j) // 3}")
        mm.save(A + "airfield/shade.glb", {"asset": {"version": "2.0", "generator": "tools/make_lean.py"}}, out)
    if "desks" in what: casts(A + "tower/station_desk_two.glb", None, QUIET, again=again); casts(A + "boss/boss_desk.glb", {"desk", "chair", "handset", "handset_red", "stick"}, QUIET - {"steel"}, again=again)
    if "effects" in what: casts(ROOT + "/systems/effects/wiper.glb", None, set(), again=again); casts(ROOT + "/systems/effects/emergency_light.glb", None, {"sys_lens", "led_green"}, again=again)

if __name__ == "__main__": main([a for a in sys.argv[1:] if not a.startswith("--")] or ["tower", "floors", "desks", "out", "effects"], "--again" in sys.argv)
