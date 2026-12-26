# Third part of tools/make_world.py (executed inside it): trees, buildings, props, lights, traffic paths.
SC = {}                                                    # name -> description for the bake script
def emit(name, arr, **kw):
    a = np.ascontiguousarray(arr, "<f4"); a.tofile(os.path.join(CACHE, name + ".f32")); SC[name] = dict(n=int(a.shape[0]), stride=int(a.shape[1]), **kw); log(name, a.shape)
def ground(x, z): return height(x, z) - drop(x, z)
def xform(x, y, z, sx, sy, sz, yaw):
    """12 floats per instance, rows of the 3x4 matrix. yaw in radians about +Y."""
    c, s = np.cos(yaw), np.sin(yaw); o = np.zeros_like(x)
    return np.stack([c * sx, o, s * sz, x, o, sy, o, y, -s * sx, o, c * sz, z], -1)
def sector(x, z, n): return np.minimum((np.mod(np.arctan2(x, -z), 2 * np.pi) / (2 * np.pi) * n).astype(int), n - 1)

# ------------------------------------------------------------------ trees
def scatter_trees(R):
    pts = []                                               # x, z, kind (0-7 single, 8-13 clump), height scale
    def pick(n, r0, r1):
        r = np.sqrt(R.random(n) * (r1 ** 2 - r0 ** 2) + r0 ** 2); a = R.random(n) * 2 * np.pi; return (r * np.sin(a)).astype(F), (-r * np.cos(a)).astype(F)
    def info(x, z):
        h = height(x, z); e = 12.0; sl = np.hypot(height(x + e, z) - height(x - e, z), height(x, z + e) - height(x, z - e)) / (2 * e); return h, shore(x, z), sl
    def natural(x, z, h, n):
        au = sstep(0.05, 0.55, fbm(x, z, 520, 4, 141)); co = sstep(-0.15, 0.25, fbm(x, z, 2100, 4, 143) + 0.6 * sstep(220, 700, h)); r = R.random(n); q = R.random(n)
        k = np.where(r < co * 0.8, np.where(q < .7, 5, 6), np.where(q < .15 + au * .55, np.choose(R.integers(0, 3, n), [1, 3, 4]), np.where(q < .85, np.where(R.random(n) < .55, 0, 2), 3)))
        c = np.where(r < co * 0.8, np.where(q < .3, 12, 13), np.where(q < au * .8, np.where(R.random(n) < .5, 10, 11), np.where(R.random(n) < .5, 8, 9))); return k, c
    def ok_paths(x, z):
        m = (airport_dist(x, z) > 60) & ~((z < -1200) & (x > -2560) & (x < 2700) & (z > -1600)) & ~((x > 2300) & (x < 2600) & (z < 760) & (z > -1600)) & ~((np.abs(z + 600) < 620) & (x < -2350) & (x > -4600)); return m & (seg_dist(x, z, highway()[::3]) > 26)
    # hedgerow and field trees
    x, z = pick(900000, 900, 7500); m = ok_paths(x, z); x, z = x[m], z[m]; _, f2, e, _ = fields(x, z); m = (e < 4) & (f2 > .25); x, z = x[m], z[m]; h, sd, sl = info(x, z)
    m = (sd > 40) & (h < 210) & (sl < .16) & (city_density(x, z) < .14) & (R.random(len(x)) < np.clip(6000 / np.hypot(x, z), .35, 1) * .9); x, z, h = x[m], z[m], h[m]; k, _ = natural(x, z, h, len(x)); k = np.where(R.random(len(x)) < .45, 7, k); pts.append((x, z, k, R.uniform(.55, .95, len(x)))); log("hedge", len(x))
    # woods: single trees close by, woodland cards further out
    x, z = pick(420000, 900, 4200); m = ok_paths(x, z); x, z = x[m], z[m]; h, sd, sl = info(x, z); f = forest(x, z, h, sd, sl); m = R.random(len(x)) < f * .62; x, z, h = x[m], z[m], h[m]; k, _ = natural(x, z, h, len(x)); pts.append((x, z, k, R.uniform(.75, 1.15, len(x)))); log("woods", len(x))
    x, z = pick(560000, 2600, 14500); m = ok_paths(x, z) & (seg_dist(x, z, highway()[::3]) > 45); x, z = x[m], z[m]; h, sd, sl = info(x, z); f = forest(x, z, h, sd, sl); r = np.hypot(x, z)
    toward = np.clip(-( (height(x * 1.004, z * 1.004) - h) / np.maximum(r * .004, 1)) * -1 * 6 + .55, .22, 1)   # slopes facing the tower matter most
    m = (f > .5) & (R.random(len(x)) < toward * np.clip((6500 / r) ** 1.0, .3, 1) * .62); x, z, h, r = x[m], z[m], h[m], r[m]; _, c = natural(x, z, h, len(x)); pts.append((x, z, c, R.uniform(.8, 1.15, len(x)))); log("wood cards", len(x))
    # gardens, parks, streets
    x, z = pick(260000, 900, 7600); m = ok_paths(x, z); x, z = x[m], z[m]; cd = city_density(x, z); h, sd, sl = info(x, z); r = np.hypot(x, z); m = (cd > .1) & (sd > 25) & (rect_dist(x, z, 2900, 4700, 1690, 2700) > 20) & (R.random(len(x)) < sstep(.75, .3, cd) * .30 * np.clip(4500 / r, .4, 1)); x, z, h = x[m], z[m], h[m]
    k = np.choose(R.integers(0, 8, len(x)), [0, 0, 1, 2, 3, 4, 7, 5]); pts.append((x, z, k, R.uniform(.45, .85, len(x)))); log("gardens", len(x))
    # islands and the shore west of the airport
    for ix, iz, a, b, ang, ih in ISLANDS:
        n = int(a * b * .034) if ih > 12 else 6
        if n < 8: continue
        x = ix + R.uniform(-a, a, n) * 1.3; z = iz + R.uniform(-a, a, n) * 1.3; sd = shore(x, z); m = (sd > 14 + R.random(n) * 14) & (np.hypot(x - LIGHTHOUSE[0], z - LIGHTHOUSE[1]) > 200); x, z = x[m].astype(F), z[m].astype(F)
        pts.append((x, z, np.choose(R.integers(0, 6, len(x)), [6, 6, 5, 3, 0, 7]), R.uniform(.5, .9, len(x))))
    # landscaped belt between the airport and the town, broken by the access roads
    x = R.uniform(-2300, 2300, 620).astype(F); z = (712 + R.normal(0, 7, 620) + 14 * np.sin(x / 190)).astype(F); m = (np.abs(x - 420) > 38) & (gnoise(x / 260, z / 260, 9) > -.28); pts.append((x[m], z[m], np.choose(R.integers(0, 7, m.sum()), [0, 2, 3, 7, 7, 1, 4]), R.uniform(.4, .7, m.sum())))
    X = np.concatenate([p[0] for p in pts]).astype(F); Z = np.concatenate([p[1] for p in pts]).astype(F); K = np.concatenate([p[2] for p in pts]).astype(int); S = np.concatenate([p[3] for p in pts]).astype(F)
    y = ground(X, Z); m = height(X, Z) > SEA + 1.2; X, Z, K, S, y = X[m], Z[m], K[m], S[m], y[m]
    clump = K >= 8; w = np.where(clump, 60, 18) * S; hh = np.where(clump, 20, 18) * S; tint = R.random(len(X)); r = np.hypot(X, Z); y = y - np.where(clump, 1.0, .15)
    A = np.concatenate([xform(X, y, Z, w, hh, w, np.zeros_like(X)), np.stack([K.astype(F), tint, R.random(len(X)), (R.random(len(X)) < .5) * 1.0], -1)], 1).astype(F)
    # draw order inside a chunk is front to back so early depth rejection works
    o = np.argsort(r); A, X, Z, r = A[o], X[o], Z[o], r[o]; s = sector(X, Z, 12); band = np.where(r < 2600, 0, 1); counts = []
    ch = [np.nonzero((s == i) & (band == b))[0] for b in (0, 1) for i in range(12)]; counts = [len(c) for c in ch]; emit("trees", A[np.concatenate(ch)], chunks=counts, near=12)

# ------------------------------------------------------------------ buildings
def scatter_buildings(R):
    B = {"box": [], "gable": []}; lights = []; red = []
    def add(kind, x, z, w, h, d, yaw, typ, col, lit=.35, y=None, sink=1.5):
        gy = float(ground(np.array([x], F), np.array([z], F))[0]) if y is None else y
        B[kind].append(np.concatenate([xform(np.array([x]), np.array([gy - sink]), np.array([z]), np.array([w]), np.array([h + sink]), np.array([d]), np.array([yaw]))[0], [col[0], col[1], col[2], 1.0], [R.random(), typ, sink / (h + sink), lit]])); return gy
    WALL = [(.74, .70, .62), (.66, .60, .52), (.58, .37, .28), (.62, .42, .32), (.80, .78, .73), (.55, .52, .48), (.70, .62, .47), (.50, .33, .26)]
    ROOF = [(.42, .22, .16), (.36, .20, .15), (.28, .27, .27), (.33, .30, .28), (.47, .26, .18)]
    ca, sa = np.cos(np.radians(18)), np.sin(np.radians(18)); yaw0 = -np.radians(18)
    uu, vv = np.meshgrid(np.arange(-150, 110), np.arange(-160, 110)); u = (uu.ravel() + .5) * 104 + 52; v = (vv.ravel() + .5) * 84 + 42
    x = CITY[0] + u * ca - v * sa; z = CITY[1] + u * sa + v * ca
    x, z = x.astype(F), z.astype(F); m = (np.hypot(x, z) < 15500); x, z = x[m], z[m]; cd = city_density(x, z); sd = shore(x, z); hw = seg_dist(x, z, highway()[::2]); m = (cd > .13) & (sd > 55) & (rect_dist(x, z, 2900, 4700, 1690, 2700) > 45) & (hw > 62) & (airport_dist(x, z) > 85) & ~((z < 1300) & (np.abs(x) < 1650)); x, z, cd = x[m], z[m], cd[m]
    rd = np.minimum.reduce([seg_dist(x, z, p) for w, p in ROADS]); log("blocks", len(x))
    for bx, bz, c, rr in zip(x.tolist(), z.tolist(), cd.tolist(), rd.tolist()):
        dc = np.hypot(bx - CITY[0], bz - CITY[1]); r = np.hypot(bx, bz)
        def at(du, dv): return bx + du * ca - dv * sa, bz + du * sa + dv * ca
        if rr < 14 and c < .5: continue
        if c > .70 and dc < 900:
            px, pz = at(0, 0); wc = WALL[R.integers(0, 8)]; add("box", px, pz, 86, R.uniform(9, 22), 66, yaw0, 1, wc, .5)
            for s in (-1, 1):
                if R.random() < .72 * np.exp(-(dc / 620) ** 2) + .18:
                    h = 42 + 215 * R.random() ** 1.7 * np.exp(-(dc / 520) ** 2) + 25 * R.random(); w = R.uniform(24, 38); d = R.uniform(26, 44); px, pz = at(s * 21, R.uniform(-9, 9)); t = R.choice([2, 3, 3, 3, 1]); g = R.uniform(.35, .62); col = (g * .92, g, g * 1.08) if t == 3 else WALL[R.integers(0, 8)]
                    gy = add("box", px, pz, w, h, d, yaw0, t, col, R.uniform(.3, .6))
                    if h > 95: add("box", px, pz, w * .55, h + R.uniform(6, 16), d * .55, yaw0, 5, (.45, .46, .47), 0); red.append((px, gy + h + 16, pz)); 
                    if h > 160: add("box", px, pz, 1.2, h + 48, 1.2, yaw0, 5, (.6, .6, .6), 0); red.append((px, gy + h + 48, pz))
        elif c > .42:
            for q in range(R.integers(3, 6)):
                px, pz = at((q % 2 - .5) * 48 + R.uniform(-5, 5), (q // 2 - .8) * 25 + R.uniform(-3, 3)); h = R.uniform(9, 17) + 24 * max(0, c - .42) * R.random() * 3; add("box", px, pz, R.uniform(26, 42), h, R.uniform(13, 18), yaw0, R.choice([1, 1, 2]), WALL[R.integers(0, 8)], .45)
        else:
            keep = 1.0 if r < 4200 else np.clip(4200 / r, .38, 1) 
            for q in range(10):
                if R.random() > keep * np.clip((c - .10) / .14, 0.25, .95): continue
                px, pz = at((q % 5 - 2) * 19.5 + R.uniform(-2, 2), (-1 if q < 5 else 1) * 21 + R.uniform(-3, 3))
                if R.random() < .06: add("box", px, pz, 24, R.uniform(6, 11), 14, yaw0, 1, WALL[R.integers(0, 8)], .4)
                else: add("gable", px, pz, R.uniform(9, 13), R.uniform(6.2, 8.8), R.uniform(8, 10), yaw0 + (R.random() < .3) * np.pi / 2 + R.normal(0, .05), 0, WALL[R.integers(0, 8)], .4)
    # airport fringe: hotels, freight sheds, car parks
    for px in np.arange(-1420, 1500, 118):
        if abs(px - 430) < 72: continue
        k = R.random(); pz = 830 + R.uniform(-12, 12)
        if abs(px) < 620 and k < .55: add("box", px, pz, R.uniform(52, 74), R.uniform(24, 41), 19, R.uniform(-.05, .05), R.choice([1, 2, 2]), [(.80, .79, .76), (.60, .63, .66), (.72, .66, .57)][R.integers(0, 3)], .55)
        else: add("box", px, pz, R.uniform(74, 100), R.uniform(9, 14), R.uniform(42, 60), 0, 4, [(.60, .62, .63), (.50, .53, .56), (.64, .62, .58), (.34, .41, .48), (.55, .47, .40)][R.integers(0, 5)], .15)
        if R.random() < .8 and px > -1300: add("box", px + R.uniform(-10, 10), 1190 + R.uniform(-10, 10), R.uniform(50, 88), R.uniform(8, 13), R.uniform(30, 46), 0, 4, [(.58, .59, .60), (.45, .48, .50), (.62, .58, .52)][R.integers(0, 3)], .15)
    # harbour: sheds, stacks of containers, tanks as squat boxes
    for px, pz, w, h, d in [(3130, 2160, 210, 14, 70), (3180, 2360, 60, 26, 60), (3700, 2560, 240, 16, 60), (4050, 2560, 200, 13, 55), (4420, 2560, 120, 19, 60), (3150, 1840, 150, 12, 50)]: add("box", px, pz, w, h, d, 0, 4, (.66, .68, .69), .15)
    CC = [(.62, .20, .14), (.16, .30, .47), (.75, .42, .13), (.24, .42, .30), (.70, .69, .66), (.45, .16, .18), (.13, .40, .50), (.80, .72, .30)]
    for px in np.arange(3330, 4290, 13.4):
        if int((px - 3330) / 13.4) % 9 == 8: continue
        for pz in np.arange(1772, 1940, 2.62):
            if int((pz - 1772) / 2.62) % 9 > 6 or gnoise(np.array([px / 90]), np.array([pz / 40]), 4)[0] < -.22: continue
            n = R.integers(1, 6); c = CC[R.integers(0, 8)]; add("box", px, pz, 12.2, 2.6 * n, 2.44, 0, 5, tuple(np.array(c) * R.uniform(.8, 1.1)), 0, -2.6, 0)
    for px in np.arange(3480, 4560, 13.4):
        for pz in np.arange(2290, 2345, 2.62):
            if R.random() < .45: continue
            c = CC[R.integers(0, 8)]; add("box", px, pz, 12.2, 2.6 * R.integers(1, 4), 2.44, 0, 5, tuple(np.array(c) * R.uniform(.8, 1.1)), 0, -2.6, 0)
    # farmsteads
    k = 0
    while k < 130:
        a = R.uniform(0, 2 * np.pi); r = R.uniform(2700, 11500); px, pz = np.array([r * np.sin(a)], F), np.array([-r * np.cos(a)], F)
        if shore(px, pz)[0] < 120 or city_density(px, pz)[0] > .1 or height(px, pz)[0] > 170 or forest(px, pz, height(px, pz), shore(px, pz), px * 0)[0] > .2 or (abs(pz[0] + 600) < 500 and px[0] < 0): continue
        k += 1; yw = R.uniform(0, np.pi); add("gable", px[0], pz[0], 12, 7.6, 9, yw, 0, WALL[R.integers(0, 8)], .5)
        for q in range(R.integers(1, 4)): add("gable", px[0] + R.uniform(-45, 45), pz[0] + R.uniform(-45, 45), R.uniform(18, 34), R.uniform(6, 10), R.uniform(11, 15), yw + R.choice([0, np.pi / 2]), 4, [(.42, .30, .24), (.55, .56, .55), (.38, .42, .38)][R.integers(0, 3)], .05)
    for kind, L in B.items():
        A = np.array(L, F); r = np.hypot(A[:, 3], A[:, 11]); s = sector(A[:, 3], A[:, 11], 8); o = np.lexsort((r, s)); A = A[o]; emit("b_" + kind, A, chunks=[int((s == i).sum()) for i in range(8)])
    np.save(os.path.join(CACHE, "red.npy"), np.array(red)); np.save(os.path.join(CACHE, "blocks.npy"), np.stack([x, z, cd], 1))

# ------------------------------------------------------------------ props: one merged vertex-coloured mesh
class Mesh:
    def __init__(s): s.P, s.N, s.C, s.I = [], [], [], []; s.lines = []; s.n = 0
    def quad(s, a, b, c, d, col):
        a, b, c, d = map(np.asarray, (a, b, c, d)); n = np.cross(b - a, d - a).astype(float); L = np.linalg.norm(n); n = n / L if L > 0 else np.array([0, 1, 0]); s.P += [a, b, c, d]; s.N += [n] * 4; s.C += [col] * 4; k = s.n; s.I += [k, k + 2, k + 1, k, k + 3, k + 2]; s.n += 4  # clockwise = front in Godot
    def beam(s, p0, p1, w, h, col, w1=None, h1=None):
        """box beam between two points; w across, h along the 'up-ish' axis"""
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float); d = p1 - p0; d /= np.linalg.norm(d); up = np.array([0, 1, 0]) if abs(d[1]) < .95 else np.array([0, 0, 1.]); r = np.cross(d, up); r /= np.linalg.norm(r); u = np.cross(r, d); w1 = w if w1 is None else w1; h1 = h if h1 is None else h1
        a = [p0 + r * sx * w / 2 + u * sy * h / 2 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; b = [p1 + r * sx * w1 / 2 + u * sy * h1 / 2 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for i in range(4): j = (i + 1) % 4; s.quad(a[i], b[i], b[j], a[j], col)
        s.quad(a[0], a[1], a[2], a[3], col); s.quad(b[3], b[2], b[1], b[0], col)
    def box(s, c, size, col, yaw=0.0):
        c = np.asarray(c, float); hx = size[0] / 2; d = np.array([np.cos(yaw), 0, -np.sin(yaw)]); s.beam(c - d * hx, c + d * hx, size[2], size[1], col)
    def cyl(s, c, r0, r1, h, col, n=14, cap=True):
        c = np.asarray(c, float); a = np.linspace(0, 2 * np.pi, n + 1); q = lambda r, y, t: c + np.array([np.cos(t) * r, y, np.sin(t) * r])
        for i in range(n):
            s.quad(q(r0, 0, a[i + 1]), q(r0, 0, a[i]), q(r1, h, a[i]), q(r1, h, a[i + 1]), col)
            if cap: s.quad(c + [0, h, 0], q(r1, h, a[i + 1]), q(r1, h, a[i]), c + [0, h, 0], col)
    def save(s, name):
        d = os.path.join(CACHE, name); np.array(s.P, "<f4").tofile(d + ".pos"); np.array(s.N, "<f4").tofile(d + ".nrm"); np.array(s.C, "<f4").tofile(d + ".col"); np.array(s.I, "<i4").tofile(d + ".idx"); SC.setdefault("meshes", []).append(name); log(name, s.n, "verts")

def hwy_profile():
    """Highway centreline with road height: on the ground, rising to 46 m over the shipping channel."""
    p = highway().astype(F); mid = np.mean(BRIDGE, 0); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))]); i = np.argmin(np.hypot(p[:, 0] - mid[0], p[:, 1] - mid[1])); d = np.abs(s - s[i])
    deck = np.where(d < 1650, 46 * (1 - (d / 1650) ** 2), -99); g = ndi.uniform_filter1d(height(p[:, 0], p[:, 1]), 9); y = np.maximum(g + .5, deck); return p, y - drop(p[:, 0], p[:, 1]), s, s[i], deck > g + 1.0

def props(R):
    M = Mesh(); red = [tuple(r) for r in np.load(os.path.join(CACHE, "red.npy"))]; L = []         # L: thin lines p0, p1, radius
    con, steel, white = (.62, .61, .58), (.55, .57, .59), (.82, .82, .80)
    p, y, s, sm, up = hwy_profile(); idx = np.nonzero(up)[0]; idx = np.arange(idx[0], idx[-1] + 1)
    P3 = np.stack([p[:, 0], y, p[:, 1]], -1); t = np.gradient(P3, axis=0); t[:, 1] = 0; t /= np.linalg.norm(t, axis=1, keepdims=True); side = np.stack([-t[:, 2], np.zeros(len(t)), t[:, 0]], -1)
    for a, b in zip(idx[:-1], idx[1:]):
        for w0, w1, y0, y1, col in ((-14, 14, 0, 0, (.30, .30, .31)), (14, 14, 0, -3.4, con), (14, 9, -3.4, -3.8, con), (9, -9, -3.8, -3.8, con), (-9, -14, -3.8, -3.4, con), (-14, -14, -3.4, 0, con)):
            f = lambda i, w, dy: P3[i] + side[i] * w + np.array([0, dy, 0]); M.quad(f(a, w0, y0), f(a, w1, y1), f(b, w1, y1), f(b, w0, y0), col)
        for w in (-14, 14, 0): M.beam(P3[a] + side[a] * w + [0, .6, 0], P3[b] + side[b] * w + [0, .6, 0], .35, 1.1, con)
    at = lambda d: np.array([np.interp(sm + d, s, P3[:, k]) for k in range(3)]); sd_ = side[np.argmin(np.abs(s - sm))]
    for d in np.arange(-1620, 1621, 60):
        if abs(d) < 640: continue
        q = at(d); g = float(ground(np.array([q[0]], F), np.array([q[2]], F))[0])
        if q[1] - g > 5:
            for w in (-7, 7): M.beam(q + sd_ * w + [0, -3.6, 0], np.array([*(q + sd_ * w)])[[0, 1, 2]] * [1, 0, 1] + [0, min(g, -9), 0], 3.2, 2.2, con)
    for d in (-330, 330):                                  # cable-stayed main span, 660 m, two 168 m pylons
        q = at(d); top = 158.0
        for w in (-1, 1):
            foot = q * [1, 0, 1] + sd_ * w * 24 + [0, -9, 0]; knee = q * [1, 0, 1] + sd_ * w * 18.5 + [0, q[1] - 5, 0]; head = q * [1, 0, 1] + sd_ * w * 3.0 + [0, top * .80, 0]
            M.beam(foot, knee, 6.5, 8.5, con, 5.5, 7); M.beam(knee, head, 5.5, 7, con, 4, 5.5)
        M.beam(q * [1, 0, 1] + [0, top * .78, 0], q * [1, 0, 1] + [0, top, 0], 6.5, 6.5, con, 5, 5); M.beam(q + sd_ * 19 + [0, -6, 0], q - sd_ * 19 + [0, -6, 0], 5, 4, con); red += [(q[0], top + 2, q[2]), tuple(q * [1, 0, 1] + sd_ * 13 + [0, 82, 0]), tuple(q * [1, 0, 1] - sd_ * 13 + [0, 82, 0])]
        M.box(q * [1, 0, 1] + [0, -5.5, 0], (62, 3.5, 24), con, np.arctan2(-sd_[2], sd_[0]))
        for k in range(1, 17):
            for sg in (-1, 1):
                for w in (-1, 1): L.append((q * [1, 0, 1] + [0, top * (.80 + .0115 * k), 0], at(d + sg * k * 19.4) + sd_ * w * 13.6, .14))
    # container cranes
    def crane(x, z, up_boom, face=-1, col=(.72, .74, .76)):
        y = -2.6; h = 46.0; f = face
        for dx in (-9, 9):
            for dz in (0, 26): M.beam((x + dx, y, z - f * dz), (x + dx, y + h, z - f * dz), 1.5, 1.5, col)
            M.beam((x + dx, y + 14, z), (x + dx, y + 14, z - f * 26), 1.2, 1.8, col); M.beam((x + dx, y + h, z + f * 2), (x + dx, y + h, z - f * 28), 1.3, 2.2, col); M.beam((x + dx, y + 14, z), (x + dx, y + h, z - f * 26), .8, .8, col)
        for dz in (0, 26):
            for yy in (14, h): M.beam((x - 9, y + yy, z - f * dz), (x + 9, y + yy, z - f * dz), 1.2, 1.6, col)
        A = np.array([x, y + h + 24, z - f * 4]); M.beam((x - 6, y + h, z), A - [2, 0, 0], 1.0, 1.0, col); M.beam((x + 6, y + h, z), A + [2, 0, 0], 1.0, 1.0, col); M.beam((x, y + h, z - f * 26), A, .9, .9, col)
        hinge = np.array([x, y + h + 1, z + f * 2]); tip = hinge + (np.array([0, 47, f * 21]) if up_boom else np.array([0, .5, f * 52]))
        for dx in (-3.2, 3.2): M.beam(hinge + [dx, 0, 0], tip + [dx, 0, 0], .9, 2.2, col); M.beam(hinge + [dx, 0, 0], (x + dx, y + h + 1, z - f * 44), .9, 2.2, col)
        for k in np.linspace(.15, 1, 7): c = hinge + (tip - hinge) * k; M.beam(c - [3.2, 0, 0], c + [3.2, 0, 0], .5, .8, col)
        M.box((x, y + h + 4.5, z - f * 33), (10, 6, 13), (.80, .80, .78)); L.append((A, hinge + (tip - hinge) * .55, .16)); L.append((A, hinge + (tip - hinge) * .95, .16)); L.append((A, (x, y + h + 1, z - f * 43), .16)); red.append(tuple(A + [0, 1, 0])); red.append(tuple(tip))
    for i, (cx, ub) in enumerate(((3420, 1), (3560, 0), (3650, 0), (3860, 1), (4010, 0), (4210, 1))): crane(cx, 1716, ub, -1, (.80, .33, .22) if i in (1, 2) else (.74, .77, .80))
    crane(3900, 2244, 1, 1, (.24, .40, .58)); crane(4300, 2276, 1, -1, (.24, .40, .58))
    # lighthouse
    lx, lz = LIGHTHOUSE; ly = float(ground(np.array([lx], F), np.array([lz], F))[0]) - 1
    for k in range(5): r0, r1 = 4.3 - k * .42, 4.3 - (k + 1) * .42; M.cyl((lx, ly + k * 5.6, lz), r0, r1, 5.6, white if k % 2 == 0 else (.62, .14, .11), 18, False)
    M.cyl((lx, ly + 28, lz), 3.4, 3.4, .7, (.25, .25, .26), 18); M.cyl((lx, ly + 28.7, lz), 1.7, 1.7, 3.0, (.35, .40, .42), 12); M.cyl((lx, ly + 31.7, lz), 2.1, .2, 1.9, (.62, .14, .11), 12); M.box((lx + 14, ly + 2.4, lz + 6), (12, 5.5, 7), white, .4); SC["lighthouse"] = [lx, ly + 30.2, lz]
    # radio mast on the ridge behind the bridge, turbines on the southern ridge
    mx, mz = -5200.0, -9300.0; my = float(ground(np.array([mx], F), np.array([mz], F))[0]); 
    for k in range(9): M.beam((mx, my + k * 20, mz), (mx, my + k * 20 + 20, mz), 2.4, 2.4, (.78, .77, .74) if k % 2 else (.70, .22, .16)); red.append((mx, my + k * 20 + 20, mz)) if k % 3 == 2 else None
    for a in range(3):
        for f in (.5, .95): q = np.array([mx + 90 * np.cos(a * 2.09), 0, mz + 90 * np.sin(a * 2.09)]); q[1] = float(ground(q[:1].astype(F), q[2:].astype(F))[0]); L.append(((mx, my + 180 * f, mz), q, .06))
    tb = []
    for x, z in TURBINES: g = float(ground(np.array([x], F), np.array([z], F))[0]); M.cyl((x, g - 2, z), 2.3, 1.35, 100, white, 12, False); M.box((x, g + 99, z + 1), (3.6, 3.8, 11), white); tb.append((x, g + 99, z - 5.4)); red.append((x, g + 103, z))
    SC["turbines"] = tb
    # breakwater and a few piers
    for k in range(60): u = k / 59; q = np.array([4900 + 900 * u, 0, 2150 - 380 * np.sin(u * 2.2)]); M.box((q[0], -5.6 + R.uniform(-.4, .4), q[2]), (22, 5.2, 13 + R.uniform(-3, 3)), (.40, .39, .37), R.uniform(-.3, .3))
    for px in (5080, 5180, 5280): M.box((px, -4.6, 2590 + (px - 5080) * .55), (5, .8, 240), (.45, .41, .36), 0.0)
    M.save("props"); 
    ln = Mesh(); P, N, U, I = [], [], [], []
    for a, b, r in L:
        a, b = np.asarray(a, float), np.asarray(b, float); d = (b - a) / np.linalg.norm(b - a); k = len(P); P += [a, a, b, b]; N += [d] * 4; U += [(-1, r, 0), (1, r, 0), (-1, r, 0), (1, r, 0)]; I += [k, k + 1, k + 2, k + 1, k + 3, k + 2]
    d = os.path.join(CACHE, "lines"); np.array(P, "<f4").tofile(d + ".pos"); np.array(N, "<f4").tofile(d + ".nrm"); np.array([(u[0] * .5 + .5, u[1], 0) for u in U], "<f4").tofile(d + ".col"); np.array(I, "<i4").tofile(d + ".idx"); SC["meshes"].append("lines")
    ships(); return red

def hull(M, L, W, D, F_, col, boot=(.45, .13, .11), n=22):
    """Ship hull along +x, waterline at y=0, D freeboard; returns deck outline."""
    xs = np.linspace(-.5, .5, n); w = np.array([W / 2 * min(1, max(.0, (1 - max(0, (u - .28) / .22) ** 2.2)) ) * (min(1, .82 + (u + .5) * 1.6)) for u in xs]); fl = np.array([D * (1 + .35 * max(0, (u - .3) / .2) ** 2) for u in xs]); X = xs * L
    for i in range(n - 1):
        for s in (1, -1):
            for y0, y1, k0, k1, c in ((-2.5, .8, .93, .95, boot), (.8, 99, .95, 1.0, col)):
                ya0, ya1 = y0, min(y1, 99); a = lambda j, y, k: np.array([X[j] + (0 if k < 1 else L * .012 * max(0, xs[j] / .5) ** 3), fl[j] if y == 99 else y, s * w[j] * k])
                q = [a(i, y0, k0), a(i + 1, y0, k0), a(i + 1, y1, k1), a(i, y1, k1)]; M.quad(*(q if s > 0 else q[::-1]), c)
        M.quad([X[i], fl[i], w[i]], [X[i + 1], fl[i + 1], w[i + 1]], [X[i + 1], fl[i + 1], -w[i + 1]], [X[i], fl[i], -w[i]], (.36, .22, .19))
    M.quad([X[0], -2.5, -w[0] * .9], [X[0], -2.5, w[0] * .9], [X[0], fl[0], w[0]], [X[0], fl[0], -w[0]], col)

def ships():
    R = np.random.default_rng(77); CC = [(.62, .20, .14), (.16, .30, .47), (.75, .42, .13), (.24, .42, .30), (.70, .69, .66), (.45, .16, .18), (.13, .40, .50)]
    M = Mesh(); hull(M, 212, 32, 11, 0, (.13, .20, .30)); M.box((-78, 24, 0), (15, 27, 29), (.86, .86, .83)); M.box((-78, 39, 0), (11, 4, 33), (.80, .81, .80)); M.box((-92, 26, 0), (9, 20, 10), (.16, .28, .42)); M.beam((92, 12, 0), (92, 30, 0), .8, .8, (.8, .8, .78))
    for bx in np.arange(-58, 84, 13.4):
        for bz in np.arange(-13.5, 13.6, 2.7):
            h = R.integers(3, 7); 
            for lv in range(h): M.box((bx, 12.4 + lv * 2.62, bz), (12.2, 2.55, 2.45), CC[R.integers(0, 7)])
    M.save("ship_container")
    M = Mesh(); hull(M, 128, 21, 9, 0, (.86, .87, .87), (.12, .24, .40)); M.box((-6, 13.5, 0), (104, 9, 19.5), (.88, .88, .87)); M.box((-2, 20, 0), (84, 4.5, 18), (.84, .85, .85)); M.box((34, 24, 0), (13, 4, 21), (.88, .88, .87)); M.beam((-24, 22, 0), (-27, 33, 0), 8, 9, (.12, .24, .40)); 
    for k in (0, 1): M.box((-6, 13.6 + 3.1 * k, 0), (98, 1.1, 19.8), (.10, .13, .16))
    M.save("ship_ferry")
    M = Mesh(); hull(M, 176, 28, 9.5, 0, (.42, .13, .11), (.16, .16, .17)); M.box((-70, 20, 0), (16, 21, 24), (.86, .85, .80)); M.box((-82, 22, 0), (6, 16, 8), (.20, .34, .26))
    for k in np.arange(-44, 70, 27): M.box((k, 10.6, 0), (19, 2.4, 17), (.45, .32, .25)); M.beam((k + 13, 10, 0), (k + 13, 27, 0), 2, 2, (.80, .70, .40)); M.beam((k + 13, 25, 0), (k + 1, 15, 3), 1, 1.2, (.80, .70, .40))
    M.save("ship_bulk")
    M = Mesh(); hull(M, 11, 3.4, 1.2, 0, (.90, .90, .88), (.14, .22, .34), 9); M.beam((.8, 1, 0), (.8, 15.5, 0), .16, .16, (.8, .8, .8)); w = (.93, .92, .88)
    for sgn in (1, -1):
        a, b, c = np.array([.6, 2.2, .02 * sgn]), np.array([-4.8, 2.4, .5 + .02 * sgn]), np.array([.7, 15.2, .1 + .02 * sgn]); d, e, f = np.array([5.3, 1.5, .02 * sgn]), np.array([1.2, 2.2, .7 + .02 * sgn]), np.array([1.0, 13.6, .1 + .02 * sgn])
        for t in ((a, b, c), (d, e, f)): t = t if sgn > 0 else t[::-1]; M.quad(t[0], t[1], t[2], t[2], w)
    M.save("boat_sail")
    M = Mesh(); 
    for k in range(3): a = k * 2 * np.pi / 3; d = np.array([np.sin(a), np.cos(a), 0]); q = np.array([np.cos(a), -np.sin(a), 0]); M.beam(d * 1, d * 12, 1.5, 3.2, (.86, .86, .84), 1.0, 2.6); M.beam(d * 12, d * 56, 1.0, 2.6, (.86, .86, .84), .2, .5)
    M.cyl((0, 0, 0), 1.9, 1.9, .1, (.86, .86, .84)); M.save("rotor")

# ------------------------------------------------------------------ lights and traffic
def scatter_lights(R, red):
    rows = []                                              # x y z size r g b kind(0 steady,1 slow red pulse)
    def lamp(x, z, h, warm, s=1.0, y=None):
        x, z = np.asarray(x, F), np.asarray(z, F); n = len(x); g = ground(x, z) + h if y is None else y; w = R.random(n) < warm; c = np.where(w[:, None], np.array([[1.0, .56, .22]]), np.array([[1.0, .86, .66]])) * R.uniform(.75, 1.1, (n, 1)); rows.append(np.column_stack([x, g, z, np.full(n, s) * R.uniform(.8, 1.15, n), c, np.zeros(n)]))
    for w, pts in ROADS:
        q = smooth_line(pts, 38 if w > 11 else 55); cd = city_density(q[:, 0].astype(F), q[:, 1].astype(F)); r = np.hypot(q[:, 0], q[:, 1]); m = (r < 9000) & ((cd > .12) | (w > 11)) & (R.random(len(q)) < .97); lamp(q[m, 0], q[m, 1], 9.0, .55 if w < 20 else .15, 1.1)
    p, y, s, sm, up = hwy_profile(); r = np.hypot(p[:, 0], p[:, 1]); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True); m = (r < 9500)
    for sg in (-1, 1): q = p + np.stack([-t[:, 1], t[:, 0]], -1) * 15 * sg; k = m & (np.arange(len(p)) % 2 == (sg > 0)); lamp(q[k, 0], q[k, 1], 0, .1, 1.15, y[k] + 11)
    b = np.load(os.path.join(CACHE, "blocks.npy")); r = np.hypot(b[:, 0], b[:, 1])
    for k in range(4):
        m = (R.random(len(b)) < np.clip((b[:, 2] * 1.8), .28, 1) * np.clip(7000 / r, .3, 1)); q = b[m]; ang = np.radians(18); du = R.uniform(-50, 50, len(q)) if k % 2 else np.sign(R.random(len(q)) - .5) * 50; dv = np.sign(R.random(len(q)) - .5) * 41 if k % 2 else R.uniform(-40, 40, len(q)); lamp(q[:, 0] + du * np.cos(ang) - dv * np.sin(ang), q[:, 1] + du * np.sin(ang) + dv * np.cos(ang), 7.5, .62, .85)
    # harbour high masts, quay
    qx, qz = np.meshgrid(np.arange(3150, 4320, 95), (1760, 1900, 2030)); lamp(qx.ravel(), qz.ravel(), 32, .25, 2.0); qx, qz = np.meshgrid(np.arange(3480, 4600, 110), (2275, 2420, 2600)); lamp(qx.ravel(), qz.ravel(), 28, .3, 1.8)
    x = np.arange(-1450, 1500, 46.0); lamp(x, np.full(len(x), 905.0), 9, .1, 1.0); lamp(x, np.full(len(x), 752.0), 9, .1, 1.0)
    # lonely farm and hillside lights far out
    n = 900; a = R.random(n) * 2 * np.pi; q = np.sqrt(R.random(n)) * 19000 + 2600; x, z = (q * np.sin(a)).astype(F), (-q * np.cos(a)).astype(F); m = (shore(x, z) > 80) & (height(x, z) < 420) & (airport_dist(x, z) > 300); lamp(x[m], z[m], 5, .75, .8)
    A = np.concatenate(rows); rd = np.array(red, F); A = np.vstack([A, np.column_stack([rd, np.full(len(rd), 1.7), np.tile([1.0, .06, .03], (len(rd), 1)), np.ones(len(rd)) + R.random(len(rd)) * .9])]).astype(F)
    X = np.concatenate([xform(A[:, 0], A[:, 1], A[:, 2], A[:, 3], A[:, 3], A[:, 3], A[:, 0] * 0), A[:, 4:8]], 1); s = sector(A[:, 0], A[:, 2], 8); o = np.argsort(s, kind="stable"); emit("lights", X[o], chunks=[int((s == i).sum()) for i in range(8)])

def traffic(R):
    """Paths as a small float texture; cars as (path, offset, lane, speed) with a tint."""
    N = 512; rows = []; lens = []
    p, y, s, sm, up = hwy_profile(); m = np.hypot(p[:, 0], p[:, 1]) < 13000; i = np.nonzero(m)[0]; i = np.arange(i[0], i[-1] + 1); P = np.stack([p[i, 0], y[i], p[i, 1]], -1); src = [P]
    for w, pts in (ROADS[0], ROADS[3], ROADS[4], ROADS[5]): q = smooth_line(pts, 30).astype(F); g = ndi.uniform_filter1d(ground(q[:, 0], q[:, 1]), 5) + .5; src.append(np.stack([q[:, 0], g, q[:, 1]], -1))
    for P in src: s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]); u = np.linspace(0, s[-1], N); rows.append(np.stack([np.interp(u, s, P[:, k]) for k in range(3)], -1)); lens.append(float(s[-1]))
    np.array(rows, "<f4").tofile(os.path.join(CACHE, "paths.f32")); SC["paths"] = dict(w=N, h=len(rows), len=lens)
    C = []; COL = [(.80, .80, .79), (.10, .10, .11), (.45, .46, .48), (.60, .61, .63), (.42, .08, .07), (.10, .17, .32), (.72, .70, .62), (.20, .26, .22)]
    for k, (n, v, half) in enumerate(((300, 27, 12), (150, 16, 6), (34, 19, 3), (34, 19, 3), (26, 19, 3))):
        for j in range(n): d = 1 if R.random() < .5 else -1; ln = R.uniform(.3, .95) if half < 7 else R.choice([.35, .62, .9]); tr = R.random() < .12; c = np.array(COL[R.integers(0, 8)]); sz = (2.5, 3.8, 14.0) if tr else (1.85, 1.55, 4.5); C.append([sz[0], 0, 0, 0, 0, sz[1], 0, 0, 0, 0, sz[2], 0, *c, R.random(), k + .5, R.random(), d * ln * half, d * v * R.uniform(.86, 1.12) * (.82 if tr else 1)])
    emit("cars", np.array(C, F))

def stage_scatter():
    R = np.random.default_rng(2024); scatter_trees(R); scatter_buildings(R); red = props(R); scatter_lights(R, red); traffic(R)
    json.dump(SC, open(os.path.join(CACHE, "scatter.json"), "w"))
