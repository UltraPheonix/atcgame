"""The business park south of the airport: assets/airfield/fringe.png (R asphalt, G white paint, B shrubs, 0.5 m a pixel) and fringe_cars.json.
Usage: make_fringe.py boxes.json   (boxes: [x, z, width, depth, type, ground y] of every building near the airport, read from world.res)"""
import json, os, sys, numpy as np
from PIL import Image, ImageDraw
import scipy.ndimage as ndi
X0, Z0, W, H, S = -1700.0, 690.0, 3400.0, 620.0, 2.0
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
B = json.load(open(sys.argv[1])); R = np.random.default_rng(5); q = lambda x, z: ((x - X0) * S * 2, (z - Z0) * S * 2)
im = {k: Image.new("L", (int(W * S * 2), int(H * S * 2)), 0) for k in "apg"}; d = {k: ImageDraw.Draw(v) for k, v in im.items()}
def rect(k, x0, z0, x1, z1, v=255): d[k].rectangle([*q(min(x0, x1), min(z0, z1)), *q(max(x0, x1), max(z0, z1))], fill=v)
def line(k, pts, w, v=255):
    d[k].line([q(*p) for p in pts], fill=v, width=max(1, int(round(w * S * 2))), joint="curve")
def dash(pts, w, on, off):
    p = np.array(pts, float); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))]); t = 0
    while t < s[-1]:
        u = np.linspace(t, min(t + on, s[-1]), 3); line("p", list(zip(np.interp(u, s, p[:, 0]), np.interp(u, s, p[:, 1]))), w); t += on + off
def curve(pts, step=12.0):
    p = np.array(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); o = []
    for i in range(1, len(p) - 2):
        n = max(2, int(np.hypot(*(p[i + 1] - p[i])) / step)); t = np.linspace(0, 1, n, endpoint=False)[:, None]
        o.append(.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t ** 2 + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return np.vstack(o + [p[-2][None]])
main = curve([(-2900, 2300), (-2200, 1500), (-1500, 1120), (-600, 960), (400, 930), (1400, 1050), (2200, 1500), (2700, 2050)])
link = curve([(560, 935), (440, 900), (420, 820), (420, 730), (420, 640)]); slip = curve([(-1500, 1120), (-1250, 1010), (-900, 965), (-600, 960)])
mz = lambda x: np.interp(x, main[:, 0], main[:, 1])
cars = []
def bay(x0, x1, z, up, fill, y):
    """one row of 5 m stalls along x, open towards the aisle"""
    n = int((x1 - x0) / 2.6)
    if n < 2: return
    for i in range(n + 1): line("p", [(x0 + i * 2.6, z), (x0 + i * 2.6, z + (5 if up else -5))], .13, 220)
    for i in range(n):
        if (i + 2) % 14 == 0: rect("g", x0 + i * 2.6 + .3, z, x0 + i * 2.6 + 2.3, z + (5 if up else -5)); rect("a", x0 + i * 2.6 + .3, z, x0 + i * 2.6 + 2.3, z + (5 if up else -5), 0); continue
        if R.random() < fill: cars.append([round(x0 + (i + .5) * 2.6 + R.uniform(-.15, .15), 2), round(y, 2), round(z + (2.5 if up else -2.5) + R.uniform(-.2, .2), 2), int(up) ^ int(R.random() < .2)])
road_z = 768.0
B.sort()
for bx, bz, bw, bd, t, by in B:
    front = bz < 1000; hw, hd = bw / 2, bd / 2
    if bz > 1260: continue
    if front:                                                        # first row faces the airport across a service road
        x0, x1 = bx - min(56, hw + 14), bx + min(56, hw + 14); z0 = road_z + 9; z1 = bz + hd + (34 if t == 4 else 40)
        rect("a", x0, bz - hd - 26 if t != 4 else z0, x1, z1); rect("a", bx - 5, road_z, bx + 5, bz)
        if t == 4:                                                   # shed: lorry yard on the far side, staff cars in front
            bay(x0 + 2, bx - 7, z0 + 1, True, .7, by); bay(bx + 7, x1 - 2, z0 + 1, True, .55, by)
            for i in range(int(bw / 7) + 1): line("p", [(bx - hw + i * 7, bz + hd), (bx - hw + i * 7, bz + hd + 15)], .15, 230)
        else:
            z = bz - hd - 25; bay(x0 + 2, bx - 7, z, True, .8, by); bay(bx + 7, x1 - 2, z, True, .7, by); bay(x0 + 2, x1 - 2, bz - hd - 3, False, .55, by)
            z = bz + hd + 7; bay(x0 + 2, x1 - 2, z, True, .75, by); bay(x0 + 2, x1 - 2, z + 16, True, .5, by); bay(x0 + 2, x1 - 2, z + 31, False, .35, by)
            rect("g", bx - hw, bz - hd - 2.6, bx - 5, bz - hd); rect("g", bx + 5, bz - hd - 2.6, bx + hw, bz - hd)
        line("g", [(x0, road_z + 7), (bx - 6, road_z + 7)], 1.6); line("g", [(bx + 6, road_z + 7), (x1, road_z + 7)], 1.6)
        for x in (x0 - 1, x1 + 1): line("g", [(x, z0), (x, z1)], 1.4)
        line("a", [(bx, z1 - 3), (bx, mz(bx))], 7)
    else:                                                            # second row turns its yard to the main road
        x0, x1 = bx - min(54, hw + 12), bx + min(54, hw + 12); z0, z1 = bz - hd - 38, bz + hd + 10
        rect("a", x0, z0, x1, z1); line("a", [(bx, z0 + 4), (bx, mz(bx))], 7.5)
        for i in range(int(bw / 7) + 1): line("p", [(bx - hw + i * 7, bz - hd), (bx - hw + i * 7, bz - hd - 15)], .15, 230)
        bay(x0 + 2, bx - 7, z0 + 1, True, .6, by); bay(bx + 7, x1 - 2, z0 + 1, True, .45, by); line("g", [(x0, z0 - 2), (bx - 6, z0 - 2)], 1.6); line("g", [(bx + 6, z0 - 2), (x1, z0 - 2)], 1.6)
sr = [(-1500, road_z), (1500, road_z)]
for k, w in (("a", 0),): pass
for p, w in ((link, 22), (slip, 9), (main, 25)): line("a", p, w); line("g", p, 0)
line("a", sr, 7.4); line("a", [(-1500, road_z), (-1500, mz(-1500))], 7.4); line("a", [(1500, road_z), (1500, mz(1500))], 7.4)
# paint on the roads goes on last, and wipes whatever stall lines ran into them
wipe = Image.new("L", im["p"].size, 0); dw = ImageDraw.Draw(wipe)
for p, w in ((link, 23), (slip, 10), (main, 26), (sr, 8.5)): dw.line([q(*c) for c in p], fill=255, width=int(w * S * 2), joint="curve")
for k in "pg": im[k].paste(0, mask=wipe)
def off(p, o):
    p = np.array(p, float); t = np.gradient(p, axis=0); t /= np.hypot(t[:, 0], t[:, 1])[:, None]; return p + np.stack([-t[:, 1], t[:, 0]], 1) * o
for p in (main, link):
    for o in (-10.6, -1.2, 1.2, 10.6): line("p", off(p, o), .2)
    for o in (-6, 6): dash(off(p, o), .18, 3, 9)
line("g", main, 1.7); line("a", main, 1.7, 0)
dash(sr, .14, 2.5, 5)
for o in (-3.4, 3.4): line("p", off(sr, o), .13)
R8 = [np.asarray(im[k].resize((int(W * S), int(H * S)), Image.BOX)) for k in "apg"]
clear = [c for c in cars if np.hypot(main[:, 0] - c[0], main[:, 1] - c[2]).min() > 19 and np.hypot(link[:, 0] - c[0], link[:, 1] - c[2]).min() > 17]
Image.fromarray(np.stack(R8, -1)).save(os.path.join(ROOT, "assets/airfield/fringe.png"), optimize=True); json.dump(clear, open(os.path.join(ROOT, "assets/airfield/fringe_cars.json"), "w")); print("cars", len(clear), "asphalt", R8[0].mean() / 255)
