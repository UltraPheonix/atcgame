"""The small life of the cab: about a hundred scanned things (tools/make_cab_scans.py, Poly Haven, CC0), each where somebody would really have put it.
They are built into the model of the tower, so the light bake reaches them and things of one kind are one draw call. Called by tools/make_interior.py inside the cab frame."""
import json, math, os, random
import numpy as np
from make_tower_lib import *

HERE = os.path.dirname(os.path.abspath(__file__)); D = None; TONE = {}; collide = None; P = None; COUNT = 0
def load():
    global D, TONE
    if D is None and not os.path.exists(HERE + "/cab_scans.npz"): D = {"n": {}}; return D
    if D is None: z = np.load(HERE + "/cab_scans.npz"); D = {k: z[k] for k in z.files}; TONE = json.loads(str(D["tone"])); D["n"] = {}
    return D
def tones(): load(); return {k: v[0] for k, v in TONE.items()}      # how bright each one is, for the bake
def cutouts(): load(); return [k for k, v in TONE.items() if v[1]]

def normals(key):
    """Smooth over edges flatter than 50 degrees, also across the seams of the picture."""
    if key in D["n"]: return D["n"][key]
    V, F = D[key + "|v"], D[key + "|f"]; fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); un = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12); _, w = np.unique(np.round(V * 20000).astype(np.int64), axis=0, return_inverse=True); w = w.ravel()
    at = {}; N = np.empty((len(F), 3, 3), np.float32); W = w[F]
    for i, r in enumerate(W):
        for v in r: at.setdefault(v, []).append(i)
    for i, r in enumerate(W):
        for c, v in enumerate(r): l = at[v]; q = un[l] @ un[i] > .64; s = fn[l][q].sum(0); N[i, c] = s / max(np.linalg.norm(s), 1e-12)
    D["n"][key] = N; return N

def put(sc, key, m, s=1.0):
    """One thing: standing on the origin of m, its front towards +z."""
    global COUNT
    load(); COUNT += 1
    if key + "|v" not in D: print("no scan", key); return
    M = sc.M() @ m @ S(s); A = np.array([list(r) for r in M]); R3 = A[:3, :3]; V = D[key + "|v"] @ R3.T + A[:3, 3]; Nm = np.linalg.inv(R3).T; N = normals(key) @ Nm.T; N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9); F, UV, mi = D[key + "|f"], D[key + "|uv"], D[key + "|m"]
    for i, t in enumerate(D[key + "|t"]):
        q = np.nonzero(mi == i)[0]
        if not len(q): continue
        f = F[q]; u, inv = np.unique(f, return_inverse=True); inv = inv.reshape(f.shape); g = sc.groups[(sc.group, str(t))]; b = g["nv"]
        g["v"].extend(map(tuple, V[u].tolist())); g["nv"] += len(u); g["f"].extend((inv + b).tolist()); g["uv"].extend(map(tuple, UV[f].reshape(-1, 2).tolist())); g["n"].extend(map(tuple, N[q].reshape(-1, 3).tolist()))

def pot(sc, m, r, h, mat):
    sc.lathe([(0, 0), (r * .74, 0), (r * .78, .010), (r, h - .014), (r - .006, h), (r - .024, h), (r - .034, h - .05), (0, h - .05)], mat, m, 44, tess=.12); sc.lathe([(0, h - .045), (r - .034, h - .045)][::-1], "soil", m, 30, tess=0)

def things(sc, ns, cab):
    global collide, P
    collide, P = ns["collide"], ns["props"]; H = .735; YL = .68; rr = random.Random(5); ye = .68 + .62 * math.sin(math.radians(26))
    def on(h, key, t, y, z, ry=0, s=1.0, tilt=None): put(sc, key, face(h) @ T(t, y, z) @ RY(ry) @ (tilt or T()), s)
    slope = lambda t, s: T(t, YL + s * math.sin(math.radians(26)), -(6.40 + s * math.cos(math.radians(26)))) @ RX(26)      # lying on the slope of a desk, feet towards the chair
    # ---- on the oak ring under the windows
    on(0, "binocular", -.16, H, -6.90, 35); on(0, "calathea2", .08, H, -6.96, 20, .72); on(0, "signal", -.68, H, -6.94, -12)
    on(315, "calathea", -2.42, H, -6.92, 10, .80); on(315, "thermos", -1.93, H, -6.95, 40, .9); on(315, "succulent", -2.12, H, -6.93); on(315, "books", 2.32, H, -6.96); on(315, "fern", 2.62, H, -6.95, 70, .42)
    on(45, "books2", -2.60, H, -6.96); on(45, "succulent", 2.60, H, -6.94, 60)
    on(90, "plant2", -2.36, H, -6.90, 0, .62); on(90, "magnifier", 1.36, H + .012, -6.90, 40, .8, RX(-90) @ T(0, -.12, 0)); on(90, "radio_set", 1.82, H, -6.94, -8, .86); on(90, "notebook", .98, H, -6.86, 12, .8)
    on(270, "firstaid", -1.86, H, -6.94, 0, .62); on(270, "pad_a4", -1.04, H, -6.90, 8); on(270, "pen_blue", -1.02, H + .014, -6.86, 50); on(270, "succulent", 2.60, H, -6.94, 120)
    # ---- on the desks
    on(315, "stapler", 1.72, YL, -6.24, 160, .62); on(315, "sticky", .66, YL, -6.24, 12); on(315, "pencil", 1.02, YL, -6.21, 60); on(315, "teacup", 1.94, YL, -6.22, 200, .9)
    on(45, "pen_red", 1.20, YL, -6.25, 65); on(45, "sticky", 1.32, YL, -6.22, -14); on(45, "duck", .44, ye, -7.01, 170, .28); on(45, "watch", 1.50, YL, -6.20, 80, .9); on(45, "pencils", 1.02, ye, -7.01); put(sc, "eraser", face(45) @ T(1.18, YL, -6.36) @ RY(20))
    on(270, "thermos2", 2.24, YL, -6.24, 30, .82); on(270, "sticky", 1.86, YL, -6.26, 20); on(270, "pen_blue", .40, YL, -6.24, 70); on(270, "banana", 2.05, YL, -6.24, 40, .9); on(270, "spectacles", -.10, YL, -6.27, 20, .9)
    # ---- the kitchen
    K = .90; on(135, "cutting", .31, K, -6.82, 90, .95); on(135, "croissant", .29, K + .036, -6.74, 30, .85); on(135, "croissant", .33, K + .036, -6.90, -20, .85); on(135, "cleaner", 1.07, K, -7.02, 10, .9); on(135, "teapot", 1.28, K, -7.02, 150); on(135, "saucer", 1.19, K, -6.80); on(135, "teacup", 1.19, K + .012, -6.80, 220); on(135, "saucer", 1.35, K, -6.76); on(135, "teacup", 1.35, K + .012, -6.76, 130); on(135, "sugar", 2.02, K, -6.98)
    on(135, "bowl", 2.27, K, -6.92, 0, .95)
    for i, (a, r, k) in enumerate(((20, .062, "apple"), (140, .066, "apple"), (255, .060, "lime"), (80, .070, "lime"), (200, .075, "apple"))): x, z = r * math.cos(math.radians(a)), r * math.sin(math.radians(a)); on(135, k, 2.27 + x, K + .024 + (.045 if i > 3 else 0), -6.92 + z, a * 2, .82)
    on(135, "bananas", 2.27, K + .070, -6.94, 60, .85); on(135, "jug", -.32, K, -7.00, 200, .9); on(135, "plate", -1.26, K, -6.82, 0, 1.2); on(135, "cake", -1.26, K + .016, -6.82, 40, .85); on(135, "thermos", -1.25, K, -7.05, 20, .8); on(135, "plate", .16, K, -7.02); on(135, "plate", .16, K + .008, -7.02, 20); on(135, "plate", .16, K + .016, -7.02, 45)
    on(135, "stool", 2.10, 0, -6.22, 20, .92); collide((-.2, -.1, -.2), (.2, .70, .2), face(135) @ T(2.10, 0, -6.22))
    # ---- the corner to rest in: sofa, low table, two armchairs, cushions
    on(225, "sofa", -.80, 0, -6.68, 0); collide((-1.70, -.2, -7.1), (.10, .44, -6.30), face(225)); collide((-1.70, .3, -7.1), (.10, .70, -6.86), face(225))
    on(225, "pillow1", -1.44, .42, -6.78, 24, .72, RX(-14)); on(225, "pillow2", -.16, .42, -6.78, -22, .72, RX(-14)); on(225, "lowtable", -.80, .012, -5.54, 90); collide((-1.40, -.1, -5.84), (-.20, .40, -5.24), face(225))
    TY = .40; on(225, "notebook_shut", -1.10, TY, -5.62, 30); on(225, "teacup", -.55, TY + .012, -5.44, 60); on(225, "saucer", -.55, TY, -5.44); on(225, "spectacles", -.86, TY, -5.40, -30, .9); on(225, "books2", -.98, TY + .001, -5.50, 90, .8, RZ(90) @ T(.0, -.115, 0)) if False else None
    for t, a in ((-1.52, 200), (.02, 162)): on(225, "armchair", t, .012, -4.72, a, .92); collide((-.34, -.1, -.38), (.34, .70, .38), face(225) @ T(t, 0, -4.72) @ RY(a))
    q = face(202.5) @ Vector((0, 0, -6.98)); put(sc, "pachira", T(q.x, .31, q.z) @ RY(40), .98); pot(sc, T(*q), .235, .372, "terracotta"); collide((q.x - .22, 0, q.z - .22), (q.x + .22, 1.0, q.z + .22))
    q = face(112.5) @ Vector((0, 0, -7.03)); put(sc, "calathea", T(q.x, .31, q.z) @ RY(-40), 1.35); pot(sc, T(*q), .215, .362, "plastic_white"); collide((q.x - .2, 0, q.z - .2), (q.x + .2, 1.0, q.z + .2))
    with sc.at(face(225)): put(sc, "pachira2", T(2.05, .30, -6.52) @ RY(160), 1.05); pot(sc, T(2.05, 0, -6.52), .215, .36, "enamel_green"); collide((1.85, -.2, -6.72), (2.25, 1.0, -6.32))
    for h in (67.5, 292.5):      # a plant in a tall pot where two desks meet, low enough to look over
        q = face(h) @ Vector((0, 0, -6.81)); pot(sc, T(*q), .185, .50, "plastic_black" if h > 90 else "terracotta"); put(sc, "calathea" if h < 90 else "fern", T(q.x, .44, q.z) @ RY(h * 3), .88 if h < 90 else .58); collide((q.x - .18, 0, q.z - .18), (q.x + .18, .8, q.z + .18))
    # ---- shelves in the wall towards the stair (their front looks north)
    f = ns["SZ0"] - .12; Z = f - .125; s1, s2, s3, s4 = (v + .013 for v in cab.SHELVES[1:5]); sh = lambda key, x, y, a=0, s=1.0, dz=0: put(sc, key, T(x, y, Z + dz) @ RY(180 + a), s)
    sh("suitcase2", 1.24, s1, 0, .92); sh("basket", 1.69, s1, 0, .72); sh("cassette", 1.60, s1 + .087, 10, .8) if False else None
    sh("books", 1.12, s2); sh("books2", 1.32, s2, 0, 1, .01); sh("torch", 1.60, s2, 24, .95); sh("firstaid", 1.76, s2 + .001, 0, .34) if False else sh("alarmclock", 1.79, s2, 100, 1.0)
    sh("mantel", 1.23, s3, 0, .95); sh("bino2", 1.60, s3, 70, .85); sh("compass", 1.80, s3, -20, 1.2)
    sh("horse", 1.10, s4, 30, 1.0); sh("frame", 1.32, s4, 108, 1.0); sh("succulent", 1.58, s4, 0, .95); sh("books2", 1.80, s4, 0, 1, .01)
    sh("fern", 1.30, cab.WH + .04, 30, .55); sh("calathea2", 1.70, cab.WH + .04, 80, .8)
    # ---- coats and lockers
    z0 = ns["SZ1"] + .03; put(sc, "lifejacket", T(-.695, .66, z0 + .150) @ RY(4), .95); put(sc, "suitcase", T(-.28, .4625, z0 + .225) @ RY(-10), .95); put(sc, "boombox", T(1.24, 1.886, z0 + .25) @ RY(6), .68); put(sc, "basket", T(.52, 1.886, z0 + .24), .85); put(sc, "firstaid", T(.86, 1.886, z0 + .24) @ RY(-6), .60)
    put(sc, "postcards", T(.705, 1.22, z0 + .4335), .42); put(sc, "wetfloor", T(1.86, 0, z0 + .24) @ RY(100), .85); collide((1.70, -.1, z0 + .08), (2.02, .5, z0 + .40))
    # ---- round table where the shift begins
    B = T(-4.62, .741, 1.72); put(sc, "plate", B @ T(.10, 0, -.24)); put(sc, "croissant", B @ T(.10, .012, -.24) @ RY(50), .8); put(sc, "teacup", B @ T(-.36, 0, .28) @ RY(30)); put(sc, "notebook", B @ T(.30, 0, .10) @ RY(-60), .75); put(sc, "pen_blue", B @ T(.32, .017, .10) @ RY(-20)); put(sc, "sugar", B @ T(-.18, 0, -.20) @ RY(90), .9)
    # ---- on the deck: armchair of the deputy, what lies on the cupboard and the side table
    y = .54; put(sc, "lounger", T(2.26, y, -1.66) @ RY(-28), .92); collide((-.36, -.1, -.40), (.36, .62, .40), T(2.26, y, -1.66) @ RY(-28)); put(sc, "spectacles", T(2.44, y + .46, -.94) @ RY(30), .9); put(sc, "notebook_shut", T(2.50, y + .46, -.76) @ RY(-60))
    with sc.at(T(-2.70, y + .568, -.98) @ RY(90)): put(sc, "mantel", T(-.24, 0, -.02), .9); put(sc, "succulent", T(.74, 0, .06) @ RY(50), .85); put(sc, "magnifier", T(.02, .012, .10) @ RY(60) @ RX(-90) @ T(0, -.12, 0), .7)
    # ---- fire point, cameras under the ceiling
    put(sc, "alarm", T(-1.47, .80, 7.036) @ RY(180), .95)
    for h, t, k, a in ((90, -2.0, "camera1", 150), (270, 2.0, "camera2", 215), (180, 2.0, "camera1", 160)): on(h, k, t, 3.30, -6.60, a, 1.0)
    print("scanned things:", COUNT)
