"""Prints and textures for the new cab interior: assets/tower/atlas2.png (nameplate, newspapers, notes, labels) and a calmer carpet.
Run: python3 tools/make_interior_tex.py. tools/make_interior.py reads RECT2 from here."""
import os, random, sys
A2W, A2H = 2048, 1536
RECT2 = {"news": (0, 0, 560, 780), "news2": (570, 0, 520, 730), "note": (1100, 0, 940, 520), "nameplate": (1100, 530, 640, 130), "tbl": (1100, 670, 760, 70), "scenes": (1100, 750, 900, 250),
         "wake": (0, 790, 330, 470), "roster2": (340, 790, 330, 470), "wx2": (680, 790, 330, 470), "label0": (1100, 1010, 300, 110), "label1": (1410, 1010, 300, 110), "label2": (1720, 1010, 300, 110), "label3": (1100, 1130, 300, 110),
         "n_ramp": (0, 1290, 250, 60), "n_flow": (260, 1290, 250, 60), "n_sys": (520, 1290, 250, 60), "board2": (780, 1290, 700, 90), "rackc": (1490, 1290, 250, 60)}


def main():
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont, ImageFilter
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import make_tower_tex as mt
    root = mt.ROOT; S = 2; im = Image.new("RGB", (A2W * S, A2H * S), (206, 200, 188)); d = ImageDraw.Draw(im); R = random.Random(5)
    def F(n, s): return ImageFont.truetype({"b": root + "/assets/fonts/B612-Bold.ttf", "r": root + "/assets/fonts/B612-Regular.ttf", "m": root + "/assets/fonts/B612Mono-Regular.ttf"}[n], int(s * S))
    def txt(x, y, s, n, size, col=(28, 27, 26), a="la"): d.text((x * S, y * S), s, font=F(n, size), fill=col, anchor=a)
    def box(x0, y0, x1, y1, f=None, o=None, w=1.0): d.rectangle([x0 * S, y0 * S, x1 * S, y1 * S], fill=f, outline=o, width=int(w * S))
    def line(x0, y0, x1, y1, c, w=1.0): d.line([x0 * S, y0 * S, x1 * S, y1 * S], fill=c, width=max(1, int(w * S)))
    def bg(n, c): x, y, w, h = RECT2[n]; box(x - 3, y - 3, x + w + 3, y + h + 3, c); return x, y, w, h
    def lorem(x, y, w, n, step=9.0, col=(96, 92, 86)):
        for i in range(n): line(x, y + i * step, x + (w if i % 7 != 6 else w * R.uniform(.3, .8)), y + i * step, col, 2.4)
    # two newspapers
    for n, name, head, sub, side in (("news", "HALDEN BAY COURIER", ("BIG JETS ARE", "COMING"), "Second runway opens after two years of work", ("WEATHER", "Fog late,", "then sun")), ("news2", "THE HARBOUR POST", ("ALL SAFE AFTER", "STORM LANDING"), "Tower crew praised for calm night", ("SPORT", "Gulls win", "4 to 1"))):
        x, y, w, h = bg(n, (228, 222, 208)); txt(x + w / 2, y + 40, name, "b", 34, a="mm"); line(x + 20, y + 66, x + w - 20, y + 66, (40, 38, 36), 2); line(x + 20, y + 71, x + w - 20, y + 71, (40, 38, 36), 1)
        for i, t in enumerate(head): txt(x + 22, y + 88 + i * 52, t, "b", 46)
        txt(x + 22, y + 200, sub, "r", 18, (70, 66, 60)); pw, ph = int(w * .60), int(h * .27); p = mt.photo(780, 520).resize((pw * S, ph * S), Image.LANCZOS).convert("L").convert("RGB"); im.paste(p, (int((x + 22) * S), int((y + 232) * S)))
        cx = x + 22 + pw + 16; cw = w - pw - 60; lorem(cx, y + 238, cw, int(ph / 9)); yy = y + 232 + ph + 18; c3 = (w - 44 - 32) / 3
        for i in range(2): lorem(x + 22 + i * (c3 + 16), yy, c3, int((h - (yy - y) - 24) / 9))
        bx = x + 22 + 2 * (c3 + 16); box(bx, yy, bx + c3, yy + 120, (210, 202, 184)); [txt(bx + c3 / 2, yy + 26 + i * 34, t, "b" if i == 0 else "r", 20 if i == 0 else 19, a="mm") for i, t in enumerate(side)]; lorem(bx, yy + 136, c3, int((h - (yy - y) - 160) / 9))
    # the first banknote, framed
    x, y, w, h = bg("note", (244, 240, 228)); nx, ny, nw, nh = x + 90, y + 70, w - 180, h - 190; box(nx, ny, nx + nw, ny + nh, (198, 214, 190), (72, 104, 84), 3)
    for i in range(46): t = i / 45; d.arc([(nx + 40 + t * 180) * S, (ny + 20 + t * 40) * S, (nx + nw - 40 - t * 180) * S, (ny + nh - 20 - t * 40) * S], 0, 360, fill=(150, 178, 150), width=S)
    box(nx + 14, ny + 14, nx + nw - 14, ny + nh - 14, None, (72, 104, 84), 1.4); d.ellipse([(nx + nw / 2 - 92) * S, (ny + nh / 2 - 100) * S, (nx + nw / 2 + 92) * S, (ny + nh / 2 + 100) * S], fill=(222, 230, 212), outline=(72, 104, 84), width=3 * S)
    cx, cy = nx + nw / 2, ny + nh / 2; k = lambda P: d.polygon([((cx + a * .9) * S, (cy - b * .9) * S) for a, b in P], fill=(66, 96, 78)); k([(-70, -6), (-60, 6), (40, 8), (74, 0), (40, -10), (-50, -10)]); k([(-62, 0), (-78, 34), (-64, 34), (-42, 4)]); k([(-6, -2), (30, -2), (-10, -52), (-24, -52)]); k([(0, 4), (24, 5), (-6, 34), (-16, 34)])
    for ax, ay in ((nx + 62, ny + 46), (nx + nw - 62, ny + 46), (nx + 62, ny + nh - 46), (nx + nw - 62, ny + nh - 46)): txt(ax, ay, "20", "b", 46, (58, 88, 70), "mm")
    txt(nx + 110, cy, "TWENTY", "b", 26, (58, 88, 70), "lm"); txt(nx + nw - 110, cy, "CROWNS", "b", 26, (58, 88, 70), "rm"); mt.write(d, 0, 0, "", 10, (0, 0, 0)); txt(x + w / 2, y + h - 74, "The first landing fee", "b", 34, (60, 54, 46), "mm"); txt(x + w / 2, y + h - 36, "one small twin, one grass runway, one mug of coffee", "r", 20, (110, 100, 86), "mm")
    # brass plates
    x, y, w, h = bg("nameplate", (190, 152, 88)); box(x + 8, y + 8, x + w - 8, y + h - 8, None, (92, 66, 30), 2); txt(x + w / 2, y + h / 2 - 14, "AIRPORT OWNER", "b", 48, (44, 30, 12), "mm"); txt(x + w / 2, y + h / 2 + 32, "and still on shift", "r", 21, (74, 52, 22), "mm")
    x, y, w, h = bg("tbl", (34, 33, 32)); txt(x + w / 2, y + h / 2, "HALDEN BAY  LIVE", "b", 34, (206, 170, 104), "mm"); line(x + 20, y + h / 2, x + 170, y + h / 2, (206, 170, 104), 1.4); line(x + w - 170, y + h / 2, x + w - 20, y + h / 2, (206, 170, 104), 1.4)
    x, y, w, h = bg("scenes", (190, 152, 88)); box(x + 8, y + 8, x + w - 8, y + h - 8, None, (92, 66, 30), 1.6); txt(x + w / 2, y + 36, "ROOM LIGHT", "b", 30, (44, 30, 12), "mm")
    for i, t in enumerate(("DAY", "EVENING", "NIGHT", "RED")): txt(x + w * (.14 + .24 * i), y + h - 34, t, "b", 27, (44, 30, 12), "mm")
    for n, a, b in (("label0", "FIRST RADIO", "18 hours per battery"), ("label1", "FIRST MUG", "chipped, not retired"), ("label2", "FIRST EARNINGS", "framed the same night"), ("label3", "THE HUT", "still standing by the runway")): x, y, w, h = bg(n, (190, 152, 88)); txt(x + w / 2, y + 38, a, "b", 28, (44, 30, 12), "mm"); txt(x + w / 2, y + 78, b, "r", 18, (74, 52, 22), "mm")
    for n, t in (("n_ramp", "RAMP"), ("n_flow", "FLOW"), ("n_sys", "SYSTEMS"), ("rackc", "RACK C")): x, y, w, h = bg(n, (24, 30, 36)); txt(x + w / 2, y + h / 2, t, "b", 26, (226, 230, 230), "mm")
    x, y, w, h = bg("board2", (216, 214, 206)); box(x, y, x + 14, y + h, (206, 60, 40)); txt(x + 34, y + 30, "POWER BOARD 2", "b", 30, a="lm"); txt(x + 34, y + 64, "second generator, second battery, new desks and screens", "r", 18, (90, 88, 84), "lm")
    # clipboards
    def sheet(n, title, rows, cols):
        x, y, w, h = bg(n, (240, 238, 230)); txt(x + w / 2, y + 34, title, "b", 21, a="mm"); y0 = y + 62; rh = (h - 84) / len(rows)
        for i, r in enumerate(rows):
            if i % 2 == 0: box(x + 14, y0 + i * rh, x + w - 14, y0 + (i + 1) * rh, (224, 226, 222))
            for c, t in zip(cols, r): txt(x + c, y0 + (i + .5) * rh, t, "b" if i == 0 else "r", 15.5, a="lm")
        box(x + 14, y0, x + w - 14, y0 + len(rows) * rh, None, (70, 70, 68), 1.2)
    sheet("wake", "WAKE: WAIT BEHIND", [("IN FRONT", "BEHIND", "WAIT"), ("Super", "Heavy", "2 min"), ("Super", "Large", "3 min"), ("Super", "Small", "4 min"), ("Heavy", "Large", "2 min"), ("Heavy", "Small", "3 min"), ("Boeing 757", "Small", "2 min"), ("Same path", "crossing", "2 min")], (24, 140, 250))
    sheet("roster2", "WHO SITS WHERE", [("DESK", "EARLY", "LATE"), ("Delivery", "Jo", "Ana"), ("Ground", "Sam", "Theo"), ("Tower", "you", "you"), ("Approach", "Ines", "Kai"), ("Kettle", "Theo", "Sam")], (24, 130, 235))
    sheet("wx2", "DAILY CHECKS", [("WHAT", "DONE"), ("Radios, both sets", "0605"), ("Crash phone", "0610"), ("Lights, all steps", "0615"), ("Signal lamp", "0620"), ("Generator, 5 min", "0640"), ("Clocks", "0641"), ("Biscuits", "low!")], (24, 240))
    im = im.resize((A2W, A2H), Image.LANCZOS); a = np.asarray(im).astype(np.float32); a += np.random.default_rng(2).normal(0, 1.6, a.shape[:2])[..., None]; Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(mt.OUT + "/atlas2.png")
    # carpet: long low-contrast tiles laid like bricks, woven in warm charcoal with a few blue and ochre threads
    n = 1024; rng = np.random.default_rng(12); yy, xx = np.mgrid[0:n, 0:n]; row = yy // 256; xs = (xx + (row % 2) * 512 + row * 170) % n; tile = rng.random((4, 2))[row, xs // 512]
    lo = mt.blur(rng.random((n, n)), 1.5); lo = (lo - lo.min()) / np.ptp(lo); rib = .5 + .5 * np.sin(yy * 2 * np.pi / 12 + 1.2 * np.sin(xs * 2 * np.pi / 512)); streak = mt.nd.gaussian_filter1d(rng.random((n, n)), 14, axis=1, mode="wrap"); streak = (streak - streak.mean()) / streak.std()
    seam = np.minimum(np.minimum(xs % 512, 511 - xs % 512), np.minimum(yy % 256, 255 - yy % 256)); sm = np.clip(seam / 2.2, 0, 1); h = lo * .8 + rib * .4; big = mt.fbm(n, 5, rng); c = (.60 + .26 * (h - .55) + .045 * (tile - .5) + .035 * streak + .12 * (big - .5)) * (.84 + .16 * sm)
    blu = mt.nd.gaussian_filter1d((rng.random((n, n)) > .996).astype(float), 9, axis=1, mode="wrap") * 9; och = mt.nd.gaussian_filter1d((rng.random((n, n)) > .9975).astype(float), 8, axis=1, mode="wrap") * 9
    mt.save("carpet2", np.dstack([c + och * .16 - blu * .04, c * .985 + och * .09 + blu * .02, c * .97 + blu * .12]), .95 + 0 * c, h * (.4 + .6 * sm), 2.4)
    # grain: potting soil and cork
    n = 512; q = mt.blur(rng.random((n, n)), 2.2); q = (q - q.mean()) / q.std(); f = mt.blur(rng.random((n, n)), .8); f = (f - f.mean()) / f.std(); big = mt.fbm(n, 6, rng); mt.save("grain", np.clip(.62 + q * .13 + f * .05 + .2 * (big - .5), 0, 1), .95 + 0 * q, q + .3 * f, .9); mt.imports()

if __name__ == "__main__": main()
