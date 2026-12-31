"""The land mesh of tools/make_world.py (executed inside it). Rings and spokes round the tower are the places a vertex may stand on, but flat fields, water meadows and
even slopes keep only a few of them. A vertex goes when nobody at the airport can see that it is gone: the line of the land moves by less than EYE of its distance
(a quarter of a pixel), and the light on it hardly changes. Triangles halve along their longest side, so no cracks can open anywhere."""
EYE = 0.00025            # height against distance, radians
LIGHT = 0.045            # change of the normal, where the shader still uses it: beyond 5.9 km it reads a picture of them
SPOKES, RINGS, TILE = 1536, 512, 64
WEDGES, HEART = 6, 1500.0      # pieces the land is drawn in, so that those behind the back drop out; the middle is a piece of its own

def land_error(Y, NX, NZ, X, Z, SPOKES=SPOKES, RINGS=RINGS, loose=1.0):
    """How much each vertex is missed where the triangle over it stays whole, 1 = just seen; includes everything finer below it."""
    R = np.hypot(X, Z); m = np.maximum(np.abs(X), np.abs(Z)); tol = np.maximum(R, 500.0) * EYE * loose; near = np.where(m < 5950, 1.0, 0.15) / LIGHT; H = np.maximum(Y + drop(X, Z), -13.0) - drop(X, Z)
    dry = Y + drop(X, Z) > -11.5; n = SPOKES; E = np.zeros_like(H)
    def own(i, j, i0, j0, i1, j1):
        i0 = i0 % n; i1 = i1 % n; e = np.abs(H[i, j] - 0.5 * (H[i0, j0] + H[i1, j1])) / tol[i, j]
        l = np.hypot(NX[i, j] - 0.5 * (NX[i0, j0] + NX[i1, j1]), NZ[i, j] - 0.5 * (NZ[i0, j0] + NZ[i1, j1])) * near[i, j]
        return np.where(dry[i, j] | dry[i0, j0] | dry[i1, j1], np.maximum(e, l), e)
    def below(i, j, steps, e):
        for di, dj in steps: ok = (j + dj >= 0) & (j + dj <= RINGS); e = np.maximum(e, np.where(ok, E[(i + di) % n, np.clip(j + dj, 0, RINGS)], 0))
        return e
    s = 1
    while s < TILE:
        h = s // 2; quarters = [(-h, -h), (-h, h), (h, -h), (h, h)] if s > 1 else []
        i, j = np.meshgrid(np.arange(0, n, 2 * s), np.arange(s, RINGS + 1, 2 * s), indexing="ij"); E[i, j] = below(i, j, quarters, own(i, j, i, j - s, i, j + s))      # middle of a side along a spoke
        i, j = np.meshgrid(np.arange(s, n, 2 * s), np.arange(0, RINGS + 1, 2 * s), indexing="ij"); E[i, j] = below(i, j, quarters, own(i, j, i - s, j, i + s, j))      # and along a ring
        i, j = np.meshgrid(np.arange(s, n, 2 * s), np.arange(s, RINGS + 1, 2 * s), indexing="ij"); d = np.where((i // (2 * s) + j // (2 * s)) % 2 == 0, s, -s)          # middle of a square: its diagonals lie like a chess board
        E[i, j] = below(i, j, [(-s, 0), (s, 0), (0, -s), (0, s)], own(i, j, i - s, j - d, i + s, j + d)); s *= 2
    return E

def land_triangles(E, SPOKES=SPOKES, RINGS=RINGS):
    p, q = [a.ravel() for a in np.meshgrid(np.arange(SPOKES // TILE), np.arange(RINGS // TILE), indexing="ij")]; i0, j0, i1, j1 = p * TILE, q * TILE, (p + 1) * TILE, (q + 1) * TILE; ev = (p + q) % 2 == 0
    # hypotenuse a b, corner c
    A = np.where(ev[:, None], np.stack([i0, j0], -1), np.stack([i1, j0], -1)); B = np.where(ev[:, None], np.stack([i1, j1], -1), np.stack([i0, j1], -1))
    C1 = np.where(ev[:, None], np.stack([i1, j0], -1), np.stack([i1, j1], -1)); C2 = np.where(ev[:, None], np.stack([i0, j1], -1), np.stack([i0, j0], -1))
    a = np.concatenate([A, B]); b = np.concatenate([B, A]); c = np.concatenate([C1, C2]); out = []
    while len(a):
        s = a + b; can = (s % 2 == 0).all(1); m = s // 2; cut = can & (E[m[:, 0] % SPOKES, m[:, 1]] > 1.0); out.append(np.stack([a[~cut], b[~cut], c[~cut]], 1))
        a, b, c, m = a[cut], b[cut], c[cut], m[cut]; a, b, c = np.concatenate([c, b]), np.concatenate([a, c]), np.concatenate([m, m])
    return np.concatenate(out)

def stage_land():
    r = np.concatenate([[0.0, 200.0, 400.0], np.geomspace(560.0, 31500.0, RINGS - 2)]).astype(F); th = np.arange(SPOKES) * 2 * np.pi / SPOKES
    R, A = np.meshgrid(r, th); x, z = (R * np.sin(A)).astype(F), (-R * np.cos(A)).astype(F); h = height(x, z); e = np.maximum(4.0, R * 0.006).astype(F)
    hx = (height(x + e, z) - height(x - e, z)) / (2 * e); hz = (height(x, z + e) - height(x, z - e)) / (2 * e); N = np.stack([-hx, np.ones_like(h), -hz], -1); N /= np.linalg.norm(N, axis=-1, keepdims=True); Y = h - drop(x, z)
    t = land_triangles(land_error(Y, N[..., 0], N[..., 2], x, z)); t[..., 0] %= SPOKES; k = t[..., 0] * (RINGS + 1) + t[..., 1]; k[t[..., 1] == 0] = 0      # the middle is one point
    P = np.stack([x, Y, z], -1).reshape(-1, 3); N = N.reshape(-1, 3); hh = h.ravel(); k = k[(hh[k].max(1) > -11.5) & (k[:, 0] != k[:, 1]) & (k[:, 1] != k[:, 2]) & (k[:, 2] != k[:, 0])]
    f = np.cross(P[k[:, 1]] - P[k[:, 0]], P[k[:, 2]] - P[k[:, 0]]); up = f[:, 1] > 0; k[up] = k[up][:, ::-1]; log("land triangles", len(k), "thin ones", int((np.abs(f[:, 1]) < 1e-3).sum()))      # clockwise from above, as Godot wants it
    c = P[k].mean(1); w = ((np.arctan2(c[:, 0], -c[:, 2]) / (2 * np.pi) + 0.5 / WEDGES) % 1.0 * WEDGES).astype(int) + 1; w[np.hypot(P[k][..., 0], P[k][..., 2]).max(1) < HEART] = 0; count = []
    for s in range(WEDGES + 1):
        q = k[w == s]; used = np.unique(q); mp = np.full(len(P), -1, np.int64); mp[used] = np.arange(len(used)); save_mesh("terrain_%02d" % s, P[used], N[used], mp[q].ravel()); count.append(int(len(used)))
    log("land vertices", sum(count), count); return count
