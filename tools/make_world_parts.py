# Second half of tools/make_world.py (executed inside it): colour maps, terrain mesh, scattered instances.

# ------------------------------------------------------------------ land use
def fields(x, z):
    """Patchwork of fields: returns id hash, second hash, distance to the nearest field edge (m), direction coordinate for rows."""
    reg = np.floor((gnoise(x / 5200, z / 5200, 101) + 1) * 2.0); best = None
    wx = x + 160 * fbm(x, z, 1900, 2, 102); wz = z + 160 * fbm(x, z, 1900, 2, 103)
    a = np.radians(17 + reg * 23).astype(F); u, v = wx * np.cos(a) + wz * np.sin(a), -wx * np.sin(a) + wz * np.cos(a)
    W, H = 330.0, 230.0
    row = np.floor(v / H); off = hash01(row, reg, 1) * W; ui = np.floor((u + off) / W)
    fu, fv = (u + off) - ui * W, v - row * H
    h = hash01(ui, row, reg)
    split = h > 0.45; cut = W * (0.35 + 0.3 * hash01(ui, row, 7)); side = (fu > cut) & split
    e = np.minimum(np.minimum(fu, W - fu), np.minimum(fv, H - fv)); e = np.where(split, np.minimum(e, np.abs(fu - cut)), e)
    return hash01(ui, row, reg, side), hash01(ui, row, side, 33), e, np.where(h > 0.7, u, v)

def city_density(x, z):
    """0..1: how built up it is (0.3 houses, 0.6 blocks, >0.8 downtown)."""
    d = np.hypot((x - CITY[0]) * 0.95, z - CITY[1]); c = 1.05 * np.exp(-(d / 1150) ** 2) + 0.42 * np.exp(-(d / 3000) ** 2)
    for sx, sz, r, w in SUBURBS: c = np.maximum(c, 0.42 * w * sstep(1.15, 0.55, np.hypot(x - sx, z - sz) / r + 0.35 * fbm(x, z, 700, 3, 111)))
    # the strip just south of the airport: hotels, logistics
    c = np.maximum(c, 0.45 * sstep(1500, 900, np.abs(x)) * sstep(700, 760, z) * sstep(1250, 1100, z))
    c = c * sstep(40, 110, airport_dist(x, z)) 
    return c.astype(F)

def forest(x, z, h, sd, slope):
    """0..1 woodland probability."""
    n = fbm(x, z, 1700, 5, 121, 0.55)
    north = sstep(-3000, -5200, z + 0.12 * x)
    f = sstep(0.10, 0.20, n + 0.55 * north + 0.35 * sstep(150, 320, h) + 1.2 * sstep(0.12, 0.3, slope) - 0.12)
    f = f * (1 - sstep(0.14, 0.24, city_density(x, z)))
    f = f * sstep(1250, 1050, h + 90 * fbm(x, z, 700, 3, 122))                 # tree line
    f = f * sstep(18, 60, sd) * sstep(260, 700, airport_dist(x, z))
    # nothing tall under the approach paths
    f = f * np.where((x < -2350) & (np.abs(z + 600) < 700), sstep(-4300, -5400, x), 1)
    return f.astype(F)

def stage_colour():
    H = {k: v for k, v in np.load(os.path.join(CACHE, "height.npz")).items()}
    def c3(r, g, b): return np.array([r, g, b], F)
    PAL = np.array([[.60, .53, .35], [.57, .49, .31], [.41, .33, .25], [.37, .30, .23], [.30, .40, .18], [.33, .43, .20], [.27, .37, .16], [.38, .48, .21], [.25, .35, .15], [.48, .48, .27], [.35, .42, .20], [.31, .39, .19]], F)
    for nme, half, n, hn in (("near", NEAR_HALF, 4096, H["hn"]), ("far", FAR_HALF, 2048, H["hf"])):
        px = 2 * half / n; strip = 512; N0 = hn.shape[0]
        hs = 2 * half / N0; gz, gx = np.gradient(hn, hs); hb = ndi.gaussian_filter(hn, 260 / hs)
        rgb = np.zeros((n, n, 3), np.uint8); mask = np.zeros((n, n, 4), np.uint8)
        # roads drawn once with antialiasing
        SS = 2 if nme == "near" else 1
        rd = Image.new("L", (n * SS, n * SS), 0); dr = ImageDraw.Draw(rd); to = lambda p: [((x + half) / (2 * half) * n * SS, (z + half) / (2 * half) * n * SS) for x, z in p]
        for w, pts in ROADS: dr.line(to(smooth_line(pts)), fill=255, width=max(1, int(round(w / px * SS))), joint="curve")
        dr.line(to(highway()), fill=255, width=max(1, int(round(30 / px * SS))), joint="curve")
        road = np.asarray(rd.resize((n, n), Image.BOX), F) / 255 * (1.0 if nme == "near" else 0.55)
        for j in range(0, n, strip):
            c = (np.arange(n, dtype=F) + 0.5) / n * 2 * half - half; x, z = np.meshgrid(c, c[j:j + strip])
            h = sample(hn, half, x, z); sx, sz = sample(gx, half, x, z), sample(gz, half, x, z); slope = np.hypot(sx, sz)
            sd = shore(x, z); da = airport_dist(x, z); hi = h - sample(hb, half, x, z)
            fine = fbm(x, z, 60 if nme == "near" else 420, 4, 131); big = fbm(x, z, 1400, 3, 132)
            fid, f2, edge, row = fields(x, z)
            col = PAL[np.minimum((fid * len(PAL)).astype(int), len(PAL) - 1)]
            col = col * (0.90 + 0.20 * f2)[..., None]
            if nme == "near": col = col * (1 + 0.035 * np.sin(row * 2 * np.pi / 19) + 0.03 * np.sin(row * 2 * np.pi / 7.3))[..., None]
            col = col * (1 + 0.13 * fine + 0.10 * big)[..., None]
            hedge = np.clip(1.6 - edge / 5.0, 0, 1) * (f2 > 0.25); col = lerp(col, c3(.17, .22, .10), hedge[..., None] * 0.85)
            # rough grassland, heath and moor higher up
            wild = c3(.36, .39, .20) * (1 + 0.22 * fine + 0.15 * big)[..., None]; heath = c3(.40, .33, .22) * (1 + 0.25 * fine)[..., None]
            wild = lerp(wild, heath, sstep(-0.1, 0.5, fine * 0.6 + big + sstep(250, 700, h))[..., None])
            w = np.maximum(sstep(190, 300, h + 60 * big), np.maximum(sstep(0.10, 0.2, slope), sstep(170, 40, sd))); col = lerp(col, wild, w[..., None])
            # woods, early October
            fo = forest(x, z, h, sd, slope)
            autumn = sstep(0.05, 0.55, fbm(x, z, 520, 4, 141) + 0.22 * fbm(x, z, 40, 2, 142) * (nme == "near")); conif = sstep(-0.15, 0.25, fbm(x, z, 2100, 4, 143) + 0.6 * sstep(220, 700, h))
            tcol = lerp(c3(.215, .265, .125), lerp(c3(.40, .33, .15), c3(.43, .27, .13), sstep(0.3, 0.8, f2)[..., None]), (autumn * 0.75)[..., None]); tcol = lerp(tcol, c3(.125, .175, .115), (conif * 0.85)[..., None])
            speck = hash01(np.floor(x / 11), np.floor(z / 11), 5) if nme == "near" else hash01(np.floor(x / 31.25), np.floor(z / 31.25), 5)
            tcol = tcol * (0.72 + 0.5 * speck + 0.15 * fine)[..., None]
            fo2 = sstep(0.35, 0.65, fo + 0.25 * fine); col = lerp(col, tcol, fo2[..., None])
            # rock, scree and snow on the mountains
            hh = h + 130 * fbm(x, z, 900, 4, 151); rock = np.maximum(sstep(0.62, 0.95, slope), sstep(1050, 1350, hh)); rc = lerp(c3(.40, .385, .36), c3(.30, .29, .285), sstep(-0.3, 0.5, fine)[..., None]) * (1 + 0.12 * fine)[..., None]
            col = lerp(col, rc, rock[..., None])
            north_face = np.clip(sz * 1.2, -0.6, 0.6)                     # slopes facing north keep more snow (sz>0 rises to the south)
            snow = sstep(1180, 1480, hh + 190 * north_face + np.clip(-hi, -60, 160) * 1.3) * sstep(1.35, 0.75, slope)
            col = lerp(col, c3(.90, .92, .95), (snow * 0.95)[..., None])
            # towns
            cd = city_density(x, z) * (sd > 6); town = sstep(0.10, 0.26, cd + 0.05 * fine)
            ca, sa = np.cos(np.radians(18)), np.sin(np.radians(18)); u, v = (x - CITY[0]) * ca + (z - CITY[1]) * sa, -(x - CITY[0]) * sa + (z - CITY[1]) * ca
            bu, bv = np.abs((u / 104) % 1 - 0.5) * 104, np.abs((v / 84) % 1 - 0.5) * 84; st = np.minimum(52 - bu, 42 - bv); street = np.clip(1.4 - st / 6.5, 0, 1) if nme == "near" else np.full(x.shape, 0.16, F)
            yard = lerp(c3(.31, .37, .20), c3(.47, .455, .43), sstep(0.30, 0.62, cd + 0.12 * (hash01(np.floor(u / 26), np.floor(v / 21), 3) - 0.5))[..., None]) * (0.9 + 0.25 * hash01(np.floor(u / 13), np.floor(v / 14), 9))[..., None]
            yard = lerp(yard, c3(.35, .35, .355), street[..., None] * 0.85); col = lerp(col, yard, town[..., None])
            ind = rect_dist(x, z, 2900, 4700, 1690, 2700) < 6; col = np.where((ind & (sd > 0))[..., None], c3(.44, .435, .42) * (0.92 + 0.16 * hash01(np.floor(x / 60), np.floor(z / 40), 4))[..., None], col)
            col = lerp(col, c3(.335, .335, .34), (road[j:j + strip] * (sd > 0) * (da > 0))[..., None])
            # shore: sand and shingle, dark wet line, seawall rock at the airport
            sand = sstep(30, 12, sd + 14 * fine) * (sd > -40); col = lerp(col, lerp(c3(.63, .57, .44), c3(.42, .40, .37), sstep(-0.1, 0.35, big + fine * 0.5)[..., None]) * (0.95 + 0.2 * fine)[..., None], sand[..., None])
            col = lerp(col, c3(.27, .26, .23), (sstep(4.5, 0.5, sd) * 0.7)[..., None])
            sea_side = ((z < -1300) | (x > 2350)) & (da < 260); wallc = c3(.43, .42, .40) * (0.62 + 0.75 * hash01(np.floor(x / 2.9), np.floor(z / 2.9), 8))[..., None]; col = np.where((sea_side & (sd < 45))[..., None], wallc, col)
            # airfield grass: colour comes mostly from the shader, keep the macro variation here
            air = c3(.335, .39, .185) * (1 + 0.07 * fine + 0.12 * big)[..., None]; col = lerp(col, air, (sstep(70, 45, da) * (1 - sea_side * (sd < 45)))[..., None])
            col = lerp(col.mean(-1, keepdims=True), col, 0.84)
            rgb[j:j + strip] = np.clip(col * 255 + 0.5, 0, 255).astype(np.uint8)
            light = np.clip(town * (0.25 + cd * 0.9) + road[j:j + strip] * 0.5 * (sd > 0), 0, 1)
            nx, nz = -sx, -sz; q = np.sqrt(1 + nx * nx + nz * nz)
            if nme == "far": mask[j:j + strip] = (np.stack([nx / q * 0.5 + 0.5, nz / q * 0.5 + 0.5, fo2, snow], -1) * 255 + 0.5).astype(np.uint8)
            else: mask[j:j + strip] = (np.stack([fo2, np.clip(light, 0, 1), np.clip(sand + rock, 0, 1), np.where(da < 70, 1.0, 0.0)], -1) * 255 + 0.5).astype(np.uint8)
        log(nme, "colour done")
        save_png(Image.fromarray(rgb), os.path.join(OUT, "land_%s.png" % nme)); m = Image.fromarray(mask, "RGBA")
        if nme == "near": m = Image.merge("RGBA", [c.resize((2048, 2048), Image.BOX) for c in m.split()])   # per channel: PIL premultiplies RGBA
        save_png(m, os.path.join(OUT, "mask_%s.png" % nme))
        Image.fromarray(rgb).resize((1024, 1024), Image.BOX).save(os.path.join(CACHE, "prevc_%s.png" % nme))
    # sea: R = depth (sqrt, 0..40 m), G = distance to the shore (0..400 m), B = shelter (0 open sea .. 1 calm bay)
    n = 2048; x, z = grid(16000.0, n); sd = shore(x, z); h = sample(H["hf"], FAR_HALF, x, z)
    land = _sd["near"]
    fetch = ndi.gaussian_filter((sd > 0).astype(F), 150); shel = np.clip(fetch * 2.2, 0, 1)
    dep = np.sqrt(np.clip((SEA - finish_height(x, z, np.zeros_like(x) + 5, sd)) / 40, 0, 1))
    im = np.stack([dep, np.clip(-sd / 400, 0, 1), shel], -1); save_png(Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8)), os.path.join(OUT, "sea.png"))
    sys.path.insert(0, os.path.join(ROOT, "tools")); import make_world_tex as T
    for f in ("land_near.png", "land_far.png", "mask_near.png", "mask_far.png", "sea.png"): T.write_import(f, vram=(f != "sea.png" and f != "mask_far.png"))

# ------------------------------------------------------------------ meshes
def save_mesh(name, P, N, I, extra=None):
    d = os.path.join(CACHE, name); P.astype("<f4").tofile(d + ".pos"); N.astype("<f4").tofile(d + ".nrm"); I.astype("<i4").tofile(d + ".idx")

def stage_mesh():
    meta = {"terrain": [], "sea": []}; SEC, NS = 1440, 16
    r = [0.0, 220.0, 440.0, 600.0]
    while r[-1] < 31500: r.append(r[-1] + max(9.0, min(r[-1] * 0.0105, 260)))
    r = np.array(r, F); th = np.linspace(0, 2 * np.pi, SEC + 1, dtype=np.float64); log("rings", len(r))
    for s in range(NS):
        a = th[s * SEC // NS:(s + 1) * SEC // NS + 1]; R, A = np.meshgrid(r, a); x, z = (R * np.sin(A)).astype(F), (-R * np.cos(A)).astype(F)
        h = height(x, z); e = np.maximum(4.0, R * 0.006); hx = (height(x + e, z) - height(x - e, z)) / (2 * e); hz = (height(x, z + e) - height(x, z - e)) / (2 * e)
        N = np.stack([-hx, np.ones_like(h), -hz], -1); N /= np.linalg.norm(N, axis=-1, keepdims=True)
        P = np.stack([x, h - drop(x, z), z], -1); na, nr = R.shape
        idx = np.arange(na * nr).reshape(na, nr); a0, b0, c0, d0 = idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]
        q = np.stack([a0, c0, b0, a0, d0, c0], -1).reshape(-1, 6)
        hq = h.ravel()[np.stack([a0, b0, c0, d0], -1).reshape(-1, 4)]; q = q[hq.max(1) > -11.5]
        P, N = P.reshape(-1, 3), N.reshape(-1, 3); used = np.unique(q); mp = np.full(len(P), -1, np.int64); mp[used] = np.arange(len(used))
        save_mesh("terrain_%02d" % s, P[used], N[used], mp[q].ravel()); meta["terrain"].append(int(len(used))); 
    log("terrain verts", sum(meta["terrain"]))
    # sea: coarse polar disc, only where there is water nearby
    SEC2 = 720; r = [1100.0]
    while r[-1] < 62000: r.append(r[-1] + max(40.0, r[-1] * 0.05))
    r = np.array(r, F); th = np.linspace(0, 2 * np.pi, SEC2 + 1); 
    for s in range(8):
        a = th[s * SEC2 // 8:(s + 1) * SEC2 // 8 + 1]; R, A = np.meshgrid(r, a); x, z = (R * np.sin(A)).astype(F), (-R * np.cos(A)).astype(F)
        sd = shore(x, z); far = np.maximum(np.abs(x), np.abs(z)) > 33000; sd = np.where(far, np.where(x > 14000, -500, 500), sd)
        P = np.stack([x, SEA - drop(x, z).astype(F), z], -1); na, nr = R.shape
        idx = np.arange(na * nr).reshape(na, nr); a0, b0, c0, d0 = idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]
        Q = np.stack([a0, b0, c0, d0], -1).reshape(-1, 4); q = np.stack([a0, c0, b0, a0, d0, c0], -1).reshape(-1, 6)
        wet = ndi.minimum_filter(sd, 3).ravel(); q = q[wet[Q].min(1) < np.maximum(60, R.ravel()[Q].max(1) * 0.03)]
        P = P.reshape(-1, 3); used = np.unique(q); mp = np.full(len(P), -1, np.int64); mp[used] = np.arange(len(used))
        N = np.zeros((len(used), 3), F); N[:, 1] = 1; save_mesh("sea_%02d" % s, P[used], N, mp[q].ravel()); meta["sea"].append(int(len(used)))
    json.dump(meta, open(os.path.join(CACHE, "mesh.json"), "w")); log("sea verts", sum(meta["sea"]))

exec(open(os.path.join(ROOT, "tools", "make_world_scatter.py")).read())
