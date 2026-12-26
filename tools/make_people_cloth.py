"""Clothes for tools/make_people.py: cut from the body, made wider, then draped by Blender's cloth solver in two poses (standing, and sitting at work).

The drape is taken back to the rest pose, so the folds are exactly right in the two poses people spend their time in: the first is the mesh, the second its "sit" shape.
"""
import sys, time
import numpy as np
from scipy.spatial import cKDTree
import make_people_mesh as M
from make_people_mesh import IDX, NAMES, rx, ry, rz

STAND = {}
def poses(body):
    """Two poses: standing with the arms down, and sitting with the hands over a keyboard."""
    st, si = {}, {}
    P = body.pos
    for s, k in (("L", -1), ("R", 1)):
        u = P[IDX["farm" + s]] - P[IDX["uarm" + s]]; f = P[IDX["hand" + s]] - P[IDX["farm" + s]]; th = P[IDX["shin" + s]] - P[IDX["thigh" + s]]; sh = P[IDX["foot" + s]] - P[IDX["shin" + s]]
        # standing
        a = M.align(u, (k * .16, -1, -.03)); st["clav" + s] = rz(k * -4); c = st["clav" + s]; st["uarm" + s] = c.T @ a; b = M.align(a @ f, (k * .06, -1, -.30)); st["farm" + s] = a.T @ b @ a
        t = M.align(th, (k * .06, -1, 0)); st["thigh" + s] = t; st["shin" + s] = t.T @ M.align(t @ sh, (k * .02, -1, .04)) @ t; st["foot" + s] = (st["thigh" + s] @ st["shin" + s]).T
        # sitting at work
        a = M.align(u, (k * .22, -1, -.52)); si["clav" + s] = ry(k * -3); c = si["clav" + s]; si["uarm" + s] = c.T @ a; b = M.align(a @ f, (k * -.10, -.20, -1)); si["farm" + s] = a.T @ b @ a
        t = M.align(th, (k * .20, -.10, -1)); si["thigh" + s] = t; si["shin" + s] = t.T @ M.align(t @ sh, (k * .06, -1, .06)) @ t; si["foot" + s] = (si["thigh" + s] @ si["shin" + s]).T
    si["spine1"] = rx(-3); si["spine2"] = rx(-4); si["neck1"] = rx(-3)
    return st, si


def between(q0, q1, t):
    from scipy.spatial.transform import Rotation as R
    o = {}
    for k in set(q0) | set(q1):
        a = q0.get(k, np.eye(3)); b = q1.get(k, np.eye(3)); o[k] = a @ R.from_rotvec(R.from_matrix(a.T @ b).as_rotvec() * t).as_matrix()
    return o


# ------------------------------------------------------------------ cutting
class Piece:
    def __init__(s, v, W, f): s.v, s.W, s.f = np.asarray(v, float), np.asarray(W, float), [list(map(int, x)) for x in f]

    def compact(s):
        u = sorted({i for f in s.f for i in f}); m = {i: k for k, i in enumerate(u)}; s.v = s.v[u]; s.W = s.W[u]; s.f = [[m[i] for i in f] for f in s.f]; return s

    def cut(s, d, keep=lambda c: True):
        """Removes the part where the field d (one value per vertex) is above 0, splitting faces cleanly along the line. keep: faces it does not touch."""
        V, W, D = list(s.v), list(s.W), list(d); new = {}; out = []
        def mid(a, b):
            k = (min(a, b), max(a, b))
            if k not in new: t = D[a] / (D[a] - D[b]); new[k] = len(V); V.append(V[a] * (1 - t) + V[b] * t); W.append(W[a] * (1 - t) + W[b] * t); D.append(0.0)
            return new[k]
        for f in s.f:
            if not keep(s.v[f].mean(0)): out.append(f); continue
            if all(D[i] > 0 for i in f): continue
            if all(D[i] <= 0 for i in f): out.append(f); continue
            g = []
            for i, a in enumerate(f):
                b = f[(i + 1) % len(f)]
                if D[a] <= 0: g.append(a)
                if D[a] * D[b] < 0: g.append(mid(a, b))
            if len(g) >= 3: out.append(g)
        return Piece(V, W, out).compact()

    def edges_open(s):
        from collections import Counter
        c = Counter(); d = {}
        for f in s.f:
            for i, a in enumerate(f): b = f[(i + 1) % len(f)]; c[(min(a, b), max(a, b))] += 1; d[(min(a, b), max(a, b))] = (a, b)
        return [d[k] for k, n in c.items() if n == 1]

    def loops(s):
        """Open edges chained into rings (closed: first point is not repeated)."""
        nx = {}
        for a, b in s.edges_open(): nx.setdefault(a, []).append(b)
        out = []
        while nx:
            a = next(iter(nx)); r = [a]
            while True:
                l = nx.get(r[-1]);
                if not l: break
                b = l.pop()
                if not l: del nx[r[-1]]
                if b == r[0]: break
                r.append(b)
            out.append(r)
        return sorted(out, key=lambda r: -len(r))

    def A(s):
        import scipy.sparse as sp
        n = len(s.v); r = [f[i] for f in s.f for i in range(len(f))]; c = [f[(i + 1) % len(f)] for f in s.f for i in range(len(f))]
        m = sp.coo_matrix((np.ones(2 * len(r)), (r + c, c + r)), (n, n)).tocsr(); m.data[:] = 1; return sp.diags(1 / np.asarray(m.sum(1)).ravel()) @ m

    def normals(s): t = s.tri(); return M.normals(s.v, t)
    def tri(s): return np.array([[f[0], f[i], f[i + 1]] for f in s.f for i in range(1, len(f) - 1)])


def subdivide(p, n=1):
    import bpy, bmesh
    for _ in range(n):
        me = bpy.data.meshes.new("t"); me.from_pydata(p.v.tolist(), [], p.f); o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o)
        for b in range(p.W.shape[1]):
            if p.W[:, b].max() > 1e-4:
                g = o.vertex_groups.new(name=str(b))
                for i in np.nonzero(p.W[:, b] > 1e-4)[0]: g.add([int(i)], float(p.W[i, b]), "REPLACE")
        m = o.modifiers.new("s", "SUBSURF"); m.levels = 1; m.boundary_smooth = "ALL"; dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); q = e.to_mesh()
        v = np.empty(len(q.vertices) * 3); q.vertices.foreach_get("co", v); W = np.zeros((len(q.vertices), len(NAMES))); names = [int(g.name) for g in o.vertex_groups]
        for i, x in enumerate(q.vertices):
            for g in x.groups: W[i, names[g.group]] = g.weight
        f = [list(x.vertices) for x in q.polygons]; e.to_mesh_clear(); bpy.data.objects.remove(o); bpy.data.meshes.remove(me); W /= np.maximum(W.sum(1), 1e-9)[:, None]; p = Piece(v.reshape(-1, 3), W, f)
    return p


# ------------------------------------------------------------------ draping
class Skin4:
    """Fast skinning with the four strongest bones."""
    def __init__(s, v, W): i = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, i, 1); s.i = i; s.w = w / np.maximum(w.sum(1), 1e-9)[:, None]; s.v = v
    def at(s, m, v=None): A = np.einsum("vk,vkij->vij", s.w, m[s.i][:, :, :3, :]); x = s.v if v is None else v; return np.einsum("vij,vj->vi", A[:, :, :3], x) + A[:, :, 3]


def drape(body, piece, cloth0, poses_, collider, pin, steps=(60, 70), iters=14, stretch=1.0, squash=.35, bend=.10, gap=.004, grow=0.0, gravity=1.6, friction=.35, seed=0, leash=.035, pull=.004, extra=None, log=""):
    """cloth0: the garment as cut, already in the first pose (its lengths, times 1 + grow, are the fabric). The body moves poses_[0] -> poses_[1].
    pin: 0..1 per point: how firmly it follows plain skinning. leash: how far a point may stray from there, in metres. Gives one result per pose (world) and its skin matrices.
    A plain position based solver: every step moves the points, then repairs lengths, bends and contacts a few times."""
    import scipy.sparse as sp
    t0 = time.time(); n = len(piece.v); E = {}; Q = set()
    for f in piece.f:
        k = len(f)
        for i in range(k): a, b = f[i], f[(i + 1) % k]; E.setdefault((min(a, b), max(a, b)), []).append(f)
        if k == 4: Q.add((min(f[0], f[2]), max(f[0], f[2]))); Q.add((min(f[1], f[3]), max(f[1], f[3])))
    e = np.array(list(E)); q = np.array(list(Q)); A = piece.A(); bends = []
    nb = [set() for _ in range(n)]
    for a, b in e: nb[a].add(b); nb[b].add(a)
    inface = set(map(tuple, e)) | Q
    for v in range(n):          # straight on through every point: the pair of neighbours that lie opposite each other
        l = list(nb[v]); d = cloth0[l] - cloth0[v]; d /= np.linalg.norm(d, axis=1)[:, None] + 1e-9; c = d @ d.T
        for i in range(len(l)):
            j = int(c[i].argmin())
            if c[i, j] < -.6 and l[i] < l[j] and (l[i], l[j]) not in inface: bends.append((l[i], l[j]))
    bends = np.array(sorted(set(bends)))
    C = np.concatenate([e, q, bends]); g = np.broadcast_to(np.asarray(grow, float), (n,)); rest = np.linalg.norm(cloth0[C[:, 0]] - cloth0[C[:, 1]], axis=1); rest[:len(e) + len(q)] *= 1 + (g[C[:len(e) + len(q), 0]] + g[C[:len(e) + len(q), 1]]) / 2
    ks = np.r_[np.full(len(e), stretch), np.full(len(q), stretch * .35), np.full(len(bends), bend)]; kc = np.r_[np.full(len(e), squash), np.full(len(q), squash * .5), np.full(len(bends), bend)]
    m = len(C); I = sp.csr_matrix((np.r_[-np.ones(m), np.ones(m)], (np.r_[C[:, 0], C[:, 1]], np.r_[np.arange(m), np.arange(m)])), (n, m)); val = np.asarray(sp.csr_matrix((np.r_[ks, ks], (np.r_[C[:, 0], C[:, 1]], np.r_[np.arange(m), np.arange(m)])), (n, m)).sum(1)).ravel(); inv = (1.25 / np.maximum(val, .5))[:, None]
    cv, cW, ct = collider; bs = Skin4(cv, cW); ps = Skin4(piece.v, piece.W); rng = np.random.default_rng(seed)
    M0 = body.pose(poses_[0]); base = M.unlbs(cloth0, piece.W, M0); goal = Skin4(base, piece.W)
    x = cloth0.copy() + rng.normal(0, .0006, (n, 3)); old = x.copy(); out = []; pk = np.clip(pin, 0, 1)[:, None]; dt = 1 / 60; lz = np.broadcast_to(np.asarray(leash, float), (n,))[:, None]
    for stage, cnt in enumerate(steps):
        for st in range(cnt):
            if stage == 0: Mt = M0; t = 0
            else:
                t = min(1.0, (st + 1) / (cnt * .55)); t = t * t * (3 - 2 * t); Mt = body.pose(between(poses_[stage - 1], poses_[stage], t))
            if stage == 0 and st > 0: pass
            else:
                bv = bs.at(Mt); bn = M.normals(bv, ct); G = goal.at(Mt); tree = cKDTree(bv)
            damp = .93 if st < cnt * .75 else .80; vel = (x - old) * damp; sp_ = np.linalg.norm(vel, axis=1)[:, None]; vel *= np.minimum(1, .012 / np.maximum(sp_, 1e-9)); old = x.copy(); x = x + vel; x[:, 1] -= gravity * dt * dt * .5
            _, near = tree.query(x, k=4)
            for it in range(iters):
                d = x[C[:, 1]] - x[C[:, 0]]; l = np.maximum(np.linalg.norm(d, axis=1), 1e-9); r = (l - rest) / l; k = np.where(r > 0, ks, kc); x = x - (I @ (d * (r * k * .5)[:, None])) * inv
                if it % 3 == 2 or it == iters - 1:
                    dv = x[:, None, :] - bv[near]; w = 1 / (np.einsum("nki,nki->nk", dv, dv) + 1e-6); w /= w.sum(1)[:, None]; nn = np.einsum("nk,nki->ni", w, bn[near]); nn /= np.linalg.norm(nn, axis=1)[:, None] + 1e-9; h = np.einsum("nk,nki,ni->n", w, dv, nn); push = np.clip(gap - h, 0, .02); x = x + nn * push[:, None]
                    hit = push > 0; mv = x - old; tan = mv - nn * np.einsum("ni,ni->n", mv, nn)[:, None]; x[hit] -= tan[hit] * friction * .3
                if it % 4 == 3:
                    dg = G - x; far = np.linalg.norm(dg, axis=1)[:, None]; x = x + dg * np.maximum(np.maximum(pk * .8, pull), 1 - np.minimum(1, lz / np.maximum(far, 1e-6)))
            if extra is not None: x = extra(x, Mt, t if stage else 0)
        y = x.copy()
        for _ in range(2): y = y + (A @ y - y) * .35 * (1 - pk * .5)
        out.append((y, Mt)); print(f"  drape {log} {stage}: {n} points, stretch {np.percentile(np.linalg.norm(y[e[:, 0]] - y[e[:, 1]], axis=1) / rest[:len(e)], [2, 50, 98]).round(3)}, {time.time() - t0:.0f} s", flush=True)
    return out
