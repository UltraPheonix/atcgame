"""The snowy range behind the land of tools/make_world.py (executed inside it; needs its stage "height"). The land ends 31.5 km from the tower; this is a ring behind it,
from the west over the north to the north-east, with pictures of its own: assets/world/range.png (colour, alpha = snow) and range_n.png (slopes). Everything else stays as it is.
The summits are as high as the least heights of sim/nav.gd allow: `least` below says the same as min_altitude there, and tests/fixed_traffic_test.gd (_land) compares both with what was built.
Then: tools/gd.sh raw --headless --script res://world/bake_world.gd -- <repo>/tools/cache/world <repo>/assets/world/world.res range"""
RA0, RA1, RR0, RR1 = -93.0, 24.0, 31150.0, 42500.0      # azimuth (degrees) and distance the pictures cover: the same numbers are in world/range.gdshader
RSPOKES, RRINGS, NM = 6144, 128, 1852.0

def least(x, z):
    """Least height for planes, feet, only where the range may stand."""
    e, n = x / NM, -z / NM; m = np.full(np.shape(x), 3000.0, F); far = e * e + n * n > 16.6 ** 2
    m = np.where((n > 16) & (e < 9), 5000, m); m = np.where(((e < -8) & (n > 14)) | ((e < -17) & (n > 5)), 5000, m); m = np.where(((e < -12) & (n > 11)) | ((e < -17) & (n > 8)), 6000, m)
    m = np.where((e < -6) & (e > -12) & (n > 13.5), 7500, m); m = np.where((e < -5) & (e > -12) & (n > 15.5), 9500, m)
    return np.where(far, m, 2500)

def stage_range():
    px = 28.0; X0, Z0, nx, nz = -43000.0, -43000.0, int(61000 / px), int(43000 / px); x, z = np.meshgrid(X0 + (np.arange(nx, dtype=F) + 0.5) * px, Z0 + (np.arange(nz, dtype=F) + 0.5) * px)
    r = np.hypot(x, z); az = np.degrees(np.arctan2(x, -z)); land = np.maximum(height(np.clip(x, -31900, 31900), np.clip(z, -31900, 31900)), SEA + 4.0); log("range raster", x.shape)
    land = lerp(land, np.minimum(land, 380), sstep(31900, 36000, r))      # beyond its own pictures the land is only guessed
    # how high it may be: 700 feet of room under each least height, and no cliff where a lower one begins
    m = least(x, z); cap = np.full(x.shape, 1e9, F)
    for f in np.unique(m): cap = np.minimum(cap, (f - 700) * 0.3048 + 0.8 * px * ndi.distance_transform_edt(m != f).astype(F))
    # a crooked line of summits: groups of them, and saddles between
    wob = fbm(az / 9.0, az * 0 + 3.3, 1.0, 3, 301); high = sstep(-45, -37, az) * sstep(-14, -25, az); tab = np.arange(-95.0, 25.0, 0.5); out = ndi.gaussian_filter1d(np.interp(tab, [-90, -76, -68, -62, -55, -50, -44, -38, -30, -16, -8, 20], [36300, 36100, 36600, 38200, 38000, 36000, 33900, 34900, 35500, 35300, 33600, 33400]), 4)
    mid = np.interp(az, tab, out).astype(F) + (450 + 950 * high) * wob      # high: the massif between the two routes; in the west it stands behind the place where planes turn onto the base leg
    d = r - mid; body = np.where(d < 0, np.exp(-np.abs(d / 2700.0) ** 1.7), np.exp(-(d / 3300.0) ** 2))
    ends = sstep(-80, -63, az + 3 * wob) * sstep(17, 4, az + 3 * wob); group = lerp(0.94, 0.92, high) + 0.34 * fbm(az / 6.5, az * 0 + 9.1, 1.0, 2, 305)
    wx, wz = x + 1300 * gnoise(x / 5200, z / 5200, 311), z + 1300 * gnoise(x / 5200, z / 5200, 312); R = ridged(wx, wz, 5600, 8, 313, 0.52); lo, hi = np.percentile(R[body > 0.5], [5, 99.6]); R = np.clip((R - lo) / (hi - lo), 0, 1.03)
    top = np.minimum(cap, lerp(2690, 1400, sstep(-27, -14.5, az))) - 40 * (1 - R)      # the massif comes down to the east by itself, not at the edge of its area
    shape = np.clip(lerp(0.56, 0.42, high) + lerp(0.47, 0.60, high) * R ** 1.15, 0, 1.0) * np.clip(group, 0.62, 1.0)
    h = land + np.maximum(top * shape - land * 0.55, 0) * body * ends; h = np.maximum(h, land * sstep(38500, 33500, r))
    log("eroding", h.max()); e = erode(h, px, 160); k = np.clip(body * 2.2, 0, 1) * ends; rough = (ridged(x, z, 380, 3, 317) - 0.5) * 60 * k; h = lerp(h, e + rough, k); log("eroded", h.max())
    h = -np.logaddexp(-h / 14.0, -cap / 14.0) * 14.0
    # it grows out of the land: under it where that ends, over it a few hundred metres behind
    join = sstep(31480, 32600, r); h = lerp(land - 26 * sstep(31560, 31200, r), h, join).astype(F)
    np.savez(os.path.join(CACHE, "range.npz"), h=h, x0=X0, z0=Z0, px=px); log("range", h.max(), "room under the least heights, feet", float((m - h / 0.3048)[(r > 31500) & (ends > 0)].min()))
    at = lambda im, X, Z: ndi.map_coordinates(im, [(Z - Z0) / px - 0.5, (X - X0) / px - 0.5], order=1, mode="nearest").astype(F)
    # pictures: along the horizon and outwards
    W, H = 4096, 512; A, Q = np.meshgrid(np.radians(RA0 + (np.arange(W, dtype=F) + 0.5) / W * (RA1 - RA0)), RR0 + (np.arange(H, dtype=F) + 0.5) / H * (RR1 - RR0)); X, Z = Q * np.sin(A), -Q * np.cos(A)
    gz, gx = np.gradient(h, px); hb = ndi.gaussian_filter(h, 240 / px); y, sx, sz, hi_ = at(h, X, Z), at(gx, X, Z), at(gz, X, Z), at(h - hb, X, Z); slope = np.hypot(sx, sz); a = np.degrees(A)
    def c3(r_, g_, b_): return np.array([r_, g_, b_], F)
    fine = fbm(X, Z, 420, 4, 131); big = fbm(X, Z, 1400, 3, 132); c = lerp(c3(.36, .39, .20), c3(.40, .33, .22), sstep(250, 700, y + 90 * big)[..., None]) * (1 + 0.22 * fine + 0.12 * big)[..., None]
    wood = sstep(0.35, 0.65, sstep(820, 640, y + 90 * fbm(X, Z, 700, 3, 122)) * (0.75 + 0.5 * big)); tree = lerp(c3(.125, .175, .115), c3(.40, .33, .15), (sstep(0.1, 0.55, fbm(X, Z, 900, 4, 141)) * 0.45)[..., None]) * (0.85 + 0.3 * hash01(np.floor(X / 31), np.floor(Z / 31), 5))[..., None]; c = lerp(c, tree, wood[..., None])
    line = 760 + 260 * sstep(-45, -37, a) * sstep(-11, -17, a); hh = y + 120 * fbm(X, Z, 900, 4, 151)      # the snow begins higher on the high mountain, as on the one before it
    rock = np.maximum(sstep(0.60, 0.92, slope), sstep(-40, 150, hh - line)); c = lerp(c, lerp(c3(.40, .385, .36), c3(.29, .285, .285), sstep(-0.3, 0.5, fine)[..., None]) * (1 + 0.12 * fine)[..., None], rock[..., None])
    # steep faces show their rock, but the summits are white
    snow = sstep(0, 260, hh - line + 170 * np.clip(sz * 1.2, -0.6, 0.6) + np.clip(-hi_, -60, 150) * 1.2) * (1 - 0.92 * sstep(0.62, 1.02, slope + 0.16 * fine + 0.10 * big - 0.50 * sstep(1350, 2200, y))); c = lerp(c, c3(.90, .92, .95), (snow * 0.95)[..., None]); c = lerp(c.mean(-1, keepdims=True), c, 0.84)
    u8 = lambda v: (np.clip(v, 0, 1) * 255 + 0.5).astype(np.uint8); q = np.sqrt(1 + slope ** 2)
    save_png(Image.fromarray(np.concatenate([u8(c), u8(snow)[..., None]], -1), "RGBA"), os.path.join(OUT, "range.png")); save_png(Image.fromarray(np.stack([u8(-sx / q * 0.5 + 0.5), u8(-sz / q * 0.5 + 0.5), u8(sx * 0)], -1)), os.path.join(OUT, "range_n.png"))
    sys.path.insert(0, os.path.join(ROOT, "tools")); import make_world_tex as T
    T.write_import("range.png"); T.write_import("range_n.png", normal=True)
    # the mesh: like the land, but with finer spokes, because it is the skyline
    rr = np.linspace(31200.0, 41800.0, RRINGS + 1).astype(F); th = np.arange(RSPOKES) * 2 * np.pi / RSPOKES; R_, T_ = np.meshgrid(rr, th); X, Z = (R_ * np.sin(T_)).astype(F), (-R_ * np.cos(T_)).astype(F); a = np.degrees(np.arctan2(X, -Z)); inside = (a > RA0 + 1.0) & (a < RA1 - 1.0)
    y = np.where(inside, at(h, X, Z), -400.0); Y = y - drop(X, Z); el = (Y - 82) / R_; seen = el > np.maximum.accumulate(el, 1) - 0.0008      # slopes that look away from the tower need few of them
    t = land_triangles(land_error(Y, X * 0, X * 0, X, Z, RSPOKES, RRINGS, np.where(seen, 2.8, 50.0)), RSPOKES, RRINGS); t[..., 0] %= RSPOKES; k = t[..., 0] * (RRINGS + 1) + t[..., 1]
    P = np.stack([X, Y, Z], -1).reshape(-1, 3); k = k[y.ravel()[k].min(1) > -300]; f = np.cross(P[k[:, 1]] - P[k[:, 0]], P[k[:, 2]] - P[k[:, 0]]); up = f[:, 1] > 0; k[up] = k[up][:, ::-1]
    N = np.stack([-at(gx, X, Z), np.ones_like(X), -at(gz, X, Z)], -1).reshape(-1, 3); N /= np.linalg.norm(N, axis=-1, keepdims=True); used = np.unique(k); mp = np.full(len(P), -1, np.int64); mp[used] = np.arange(len(used))
    save_mesh("range_00", P[used], N[used], mp[k].ravel()); P[k].astype("<f4").tofile(os.path.join(CACHE, "range.tri")); log("range triangles", len(k), "vertices", len(used))
