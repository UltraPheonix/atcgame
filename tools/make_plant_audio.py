#!/usr/bin/env python3
"""Synthesises the sounds of the hand-worked things in systems/room into assets/plant/*.ogg (no samples, no downloads).

    python3 tools/make_plant_audio.py [name ...]     make all, or only the named ones
    python3 tools/make_plant_audio.py --check        verify peaks and loop seams

Who plays what: systems/room/effects.gd. Building blocks from tools/make_audio.py. Loops are periodic by construction, everything is mono.
"""
import os, sys, tempfile, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import make_audio as A
from make_audio import SR, TAU, sec, tt, pnoise, pfilter, pmod, ptone, cconv, bp, lp, hp, adsr, modes, put, room, wet, fade, norm

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "plant"); PEAK = 10 ** (-3 / 20); S = {}
def sound(loop=False):
    def deco(f): S[f.__name__] = (f, loop); return f
    return deco
def hall(x, mix=.28, t=.7): return fade(wet(x, room(t, 1.7, 5000), mix), .0005, .06)
def cab(x, mix=.18): return fade(wet(x, room(.32, 1.4, 5500), mix), .0005, .05)
def knock(ms, length, click=.5, band=(1500, 7000)):
    n = sec(length); x = modes(n, ms); x += click * bp(A.noise(n), *band) * np.exp(-tt(n) / .0022); return x
def scrape(length, lo, hi, shape):
    n = sec(length); t = np.linspace(0, 1, n); return bp(A.noise(n), lo, hi) * np.interp(t, *shape) * (1 + .5 * lp(A.noise(n), 40) * 8)

SHEET = [(168, .9, .10), (241, .7, .13), (388, .5, .10), (612, .34, .08), (903, .25, .06), (1430, .16, .05), (2210, .10, .035)]     # a thin steel door: (Hz, how loud, how long)
@sound()
def panel_open():
    x = np.zeros(sec(1.0)); put(x, knock([(1350, .5, .03), (2600, .5, .02), (4100, .3, .012)], .2, .8), .02, .5); put(x, knock([(900, .4, .03), (1900, .5, .02)], .2, .6), .11, .45); put(x, knock(SHEET, .5, .25), .15, .55)
    put(x, scrape(.45, 500, 2600, ([0, .2, .7, 1], [0, .05, .03, 0])), .2); put(x, bp(modes(sec(.4), [(410, .4, .12), (1230, .2, .10)]), 300, 3000), .32, .10); return hall(x)
@sound()
def panel_close():
    x = np.zeros(sec(1.0)); put(x, scrape(.28, 400, 2200, ([0, .5, 1], [0, .03, .05])), 0); put(x, knock(SHEET, .7, .5), .27, 1.0); put(x, knock(SHEET, .4, .2), .305, .28); put(x, knock([(1250, .5, .03), (2450, .6, .02), (3900, .3, .012)], .2, .9), .40, .5); return hall(x, .34)
@sound()
def drawer():
    x = np.zeros(sec(.8)); put(x, scrape(.46, 700, 5200, ([0, .1, .7, 1], [0, .06, .045, 0])), 0)
    for i in range(22): put(x, knock([(2300 + 90 * (i % 5), .3, .006), (5200, .2, .004)], .03, .5), .03 + i * .019, .05 + .02 * (i % 3))
    put(x, knock([(210, .8, .05), (540, .5, .04), (1500, .4, .025), (3100, .2, .015)], .2, .6), .47, .7); return hall(x)
@sound()
def fridge_open():
    x = np.zeros(sec(.8)); put(x, scrape(.10, 300, 3600, ([0, .2, 1], [0, .30, 0])), .01); put(x, knock([(92, 1, .07), (160, .5, .05), (420, .2, .03)], .3, .15), .02, .5)
    for t, f in ((.22, 3100), (.27, 2650), (.33, 3420), (.42, 2900)): put(x, modes(sec(.25), [(f, .5, .05), (f * 1.52, .3, .03), (f * 2.3, .15, .02)]), t, .07)       # bottles in the door
    return cab(x)
@sound()
def fridge_close():
    x = np.zeros(sec(.7)); put(x, scrape(.08, 200, 1800, ([0, .8, 1], [0, .12, 0])), 0); put(x, knock([(74, 1, .08), (131, .8, .06), (290, .3, .04), (610, .1, .02)], .4, .12), .075, 1.0)
    for t, f in ((.09, 2900), (.115, 3350), (.16, 2650)): put(x, modes(sec(.25), [(f, .5, .05), (f * 1.52, .3, .03)]), t, .09)
    return cab(x)
@sound()
def cover():
    x = np.zeros(sec(.35)); put(x, knock([(820, .6, .02), (1700, .6, .015), (3300, .4, .010), (5600, .2, .006)], .15, .7, (2000, 9000)), .01, .5); put(x, knock([(760, .7, .025), (1560, .6, .018), (2900, .4, .012)], .15, .6, (2000, 8000)), .10, .9); return cab(x)
@sound()
def take():
    x = np.zeros(sec(.45)); put(x, scrape(.16, 600, 4200, ([0, .3, 1], [0, .08, 0])), 0); put(x, knock([(310, .7, .03), (720, .5, .025), (1850, .3, .015)], .2, .4), .12, .5); return hall(x, .2)
@sound()
def slot():
    """A module slides along its rails and the plug at the back takes hold."""
    x = np.zeros(sec(1.1)); put(x, scrape(.42, 900, 6200, ([0, .15, .8, 1], [0, .05, .07, .02])), 0); put(x, knock([(138, .9, .07), (265, .8, .06), (590, .5, .045), (1340, .4, .03), (2700, .25, .02)], .4, .7), .43, 1.0)
    put(x, knock([(1500, .5, .02), (3300, .5, .012)], .1, .8), .60, .42); put(x, knock([(1420, .5, .02), (3100, .5, .012)], .1, .8), .70, .40); return hall(x)
@sound()
def page():
    n = sec(.55); t = np.linspace(0, 1, n); flut = np.interp(t, [0, .12, .35, .6, .85, 1], [0, .5, .22, .6, .25, 0]); x = bp(A.noise(n), 900, 9000) * flut * (1 + .7 * np.clip(lp(A.noise(n), 60) * 9, -1, 1)) * .3
    put(x, knock([(180, .3, .02), (420, .2, .015)], .1, .1), .40, .25); return cab(x, .12)
@sound()
def click():
    x = np.zeros(sec(.16)); put(x, knock([(1900, .5, .008), (3700, .5, .005), (6200, .3, .003)], .06, .8, (2500, 11000)), .004, .9); put(x, knock([(1500, .4, .008), (2900, .4, .005)], .05, .5), .05, .35); return cab(x, .10)
@sound()
def kettle_click():
    x = np.zeros(sec(.3)); put(x, knock([(640, .7, .02), (1450, .6, .012), (3000, .4, .008)], .12, .7), .004, .9); put(x, knock([(240, .4, .03), (900, .3, .012)], .12, .2), .035, .4); return cab(x)
@sound()
def ding():
    """The lift has come: two struck bars."""
    n = sec(2.2); x = np.zeros(n)
    for t, f, g in ((0, 988, 1.0), (.42, 784, .9)): m = sec(1.7); put(x, modes(m, [(f, 1, .55), (f * 2.76, .28, .20), (f * 5.40, .10, .07), (f * 1.003, .5, .5)]) * (1 - np.exp(-tt(m) / .0012)), t, g)
    return fade(wet(x, room(.6, 1.6, 5000), .2), .001, .2)
@sound()
def ping():
    n = sec(1.8); x = modes(n, [(2093, 1, .42), (2093 * 2.71, .22, .14), (2100, .5, .4), (5200, .08, .03)]) * (1 - np.exp(-tt(n) / .0008)); return fade(wet(x, room(.35, 1.4, 6000), .16), .0005, .2)
@sound()
def spray():
    """Windscreen washer: a small gear pump, water on glass, a few drops afterwards."""
    n = sec(2.0); t = tt(n); env = np.interp(t, [0, .05, .9, 1.1, 2.0], [0, 1, 1, .1, 0]); whirr = sum(g * np.sin(TAU * f * t + 1.5 * np.sin(TAU * 7 * t)) for f, g in ((210, .30), (420, .22), (840, .10), (1260, .06))) * np.interp(t, [0, .06, .9, 1.0, 2], [0, 1, 1, 0, 0])
    x = whirr * .35 + bp(A.noise(n), 1600, 9000) * env * .22 * (1 + .5 * np.clip(lp(A.noise(n), 30) * 10, -1, 1))
    for i in range(26): put(x, modes(sec(.05), [(A.rng.uniform(1400, 3800), .5, .006)]), A.rng.uniform(.2, 1.9), .10)
    return cab(x)

# ---------------------------------------------------------------- loops
@sound(True)
def bell():
    """A 150 mm fire bell: a hammer 14 times a second on a steel gong."""
    n = sec(3.0); x = np.zeros(n); ms = [(1130, 1.0, .9), (2210, .8, .55), (2236, .5, .5), (3680, .55, .30), (5320, .32, .16), (7350, .18, .09), (560, .25, .4)]
    m = sec(1.4); hits = 42
    for i in range(hits): y = modes(m, [(f * (1 + .0006 * ((i * 7) % 5 - 2)), g * (1 + .25 * ((i * 11) % 7 - 3) / 3), d) for f, g, d in ms]) + .5 * bp(A.noise(m), 2500, 9000) * np.exp(-tt(m) / .002); put(x, y, i * 3.0 / hits, .22 * (1 + .08 * ((i * 5) % 3 - 1)), wrap=True)
    return np.tanh(cconv(x, room(.6, 1.5, 6000)) * 1.0)
@sound(True)
def klaxon():
    """The crash alarm heard in the tower: two tones, as the fire station hears them too."""
    n = sec(2.0); t = tt(n); seg = (np.floor(t * 2) % 2); seg = lp(np.concatenate([seg, seg, seg]), 60)[n:2 * n]; f = 2 * np.round(2 * (554 + (740 - 554) * seg) / 2) / 2; ph = TAU * np.cumsum(f) / SR; ph *= np.round(ph[-1] / TAU) * TAU / ph[-1]
    x = sum(g * np.sin(h * ph) for h, g in ((1, 1), (2, .45), (3, .55), (4, .2), (5, .28), (7, .14))); x = np.tanh(x * 1.3); x = pfilter(x, [(100, -30), (380, -6), (700, 0), (1900, 2), (3600, -6), (9000, -30)]); return cconv(x, room(.7, 1.8, 4200))
@sound(True)
def kettle():
    """Water before it boils: the roar of small bubbles that collapse on the hot bottom."""
    n = sec(6); x = pnoise(n, [(50, -24), (140, -8), (320, 0), (760, -2), (1500, -9), (3600, -20), (9000, -40)]) * pmod(n, 3.0, .12); y = np.zeros(n)
    for i in range(520): f = A.rng.uniform(300, 1300); m = sec(.05); put(y, np.sin(TAU * f * tt(m) * (1 + 2.0 * tt(m))) * np.exp(-tt(m) / .008), A.rng.uniform(0, 6), A.rng.uniform(.02, .16), wrap=True)
    return x + y
@sound(True)
def water():
    n = sec(5); x = .6 * pnoise(n, [(150, -30), (500, -10), (1300, 0), (3200, -1), (7000, -8), (15000, -24)]) * pmod(n, 5, .18); y = np.zeros(n)
    for i in range(700): f = A.rng.uniform(450, 2600); m = sec(.03); put(y, np.sin(TAU * f * tt(m) * (1 + 6 * tt(m))) * np.exp(-tt(m) / .005), A.rng.uniform(0, 5), A.rng.uniform(.03, .30), wrap=True)
    steel = modes(sec(.2), [(410, .5, .06), (980, .4, .05), (1730, .3, .04)]); return x + y + .25 * norm(cconv(y, np.pad(steel, (0, n - len(steel)))))
@sound(True)
def microwave():
    n = sec(6); x = .35 * pnoise(n, [(60, -20), (200, -4), (600, 0), (1600, -8), (5000, -26), (12000, -50)])
    for h, g in ((1, 1.0), (2, .42), (3, .5), (4, .15), (5, .22), (7, .10), (9, .05)): x += g * .55 * ptone(n, 100 * h) * pmod(n, .5, .05)
    return x + .10 * ptone(n, 153) + .05 * ptone(n, 12.5 * 2) * .5

@sound(True)
def music():
    """A slow night-programme tune out of a small speaker: soft electric piano, bass and brushes. Written for this game."""
    bpm = 84; q = 60 / bpm; bars = 8; n = sec(bars * 4 * q); x = np.zeros(n); hz = lambda m: 440 * 2 ** ((m - 69) / 12)
    def ep(m, d, v):
        k = sec(d + .9); t = tt(k); f = hz(m); y = np.sin(TAU * f * t + 1.1 * v * np.exp(-t / .22) * np.sin(TAU * f * 14 * t) * .25 + .9 * np.exp(-t / .6) * np.sin(TAU * f * t)); return y * np.exp(-t / 1.1) * (1 - np.exp(-t / .004)) * np.interp(t, [0, d, d + .5, d + .9], [1, 1, .1, 0]) * v
    def bass(m, d): k = sec(d + .15); t = tt(k); f = hz(m); return (np.sin(TAU * f * t) + .35 * np.sin(TAU * 2 * f * t) + .12 * np.sin(TAU * 3 * f * t)) * np.exp(-t / .7) * (1 - np.exp(-t / .008)) * np.interp(t, [0, d, d + .15], [1, .9, 0])
    chords = [(38, (60, 64, 65, 69)), (43, (59, 64, 65, 69)), (36, (59, 62, 64, 67)), (45, (61, 64, 67, 71)), (41, (60, 64, 67, 69)), (40, (59, 62, 65, 68)), (45, (60, 64, 67, 71)), (43, (59, 62, 65, 69))]
    tune = {0: ((0, 76, 1.5), (1.5, 74, .5), (2, 72, 1.5)), 1: ((.5, 71, .5), (1, 72, .5), (1.5, 74, 2)), 2: ((0, 71, 2.5), (3, 67, .8)), 3: ((.5, 69, .5), (1, 73, 1), (2.5, 76, 1.2)), 4: ((0, 77, 1.5), (1.5, 76, .5), (2, 72, 1.5)), 5: ((0, 74, 1), (1.5, 71, .5), (2, 68, 1.6)), 6: ((0, 72, 1), (1, 71, .5), (1.5, 69, 2)), 7: ((1, 67, .5), (1.5, 69, .5), (2, 71, .5), (3, 74, .9))}
    sw = lambda b: (b + (.12 if abs(b % 1 - .5) < .01 else 0)) * q
    for b, (root, ch) in enumerate(chords):
        t0 = b * 4 * q
        for at, d, v in ((0, 1.3, .20), (1.5, .4, .13), (2.5, 1.2, .17)):
            for i, m in enumerate(ch): put(x, ep(m, d * q, 1.0), t0 + sw(at) + i * .006, v, wrap=True)
        for at, m in ((0, root), (1.5, root + 7), (2, root + 12), (3.5, root + 5)): put(x, bass(m, .8 * q), t0 + sw(at), .42, wrap=True)
        for at, m, d in tune[b]: put(x, ep(m, d * q, 1.0) , t0 + sw(at), .34, wrap=True)
        for i in range(8):
            k = sec(.10); put(x, hp(A.noise(k), 5000) * np.exp(-tt(k) / (.018 if i % 2 else .03)), t0 + sw(i * .5), .035 if i % 2 else .05, wrap=True)
        for at in (1, 3): k = sec(.25); put(x, bp(A.noise(k), 900, 6000) * np.exp(-tt(k) / .06), t0 + at * q, .10, wrap=True)
    x = np.tanh(norm(x) * 1.5); x = pfilter(x, [(90, -40), (200, -9), (330, 0), (1100, 1), (2600, 3), (4300, -4), (6000, -22), (12000, -60)]); return x + .006 * pnoise(n, [(200, -10), (2000, 0), (5000, -8), (9000, -40)]) * np.max(np.abs(x)) * 8

def write(name, x, loop):
    x = np.asarray(x, float); x = x - x.mean(); x = pfilter(x, [(8, -60), (22, -3), (30, 0), (20000, 0)]) if loop else x; x = norm(x) * PEAK; path = os.path.join(OUT, name + ".ogg")
    with tempfile.TemporaryDirectory() as d:
        g = 1.0; best = None; w = os.path.join(d, "x.wav")
        for i in range(6):
            A.wavfile.write(w, SR, (x * g).astype(np.float32)); subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "3", "-map_metadata", "-1", path], check=True)
            pk = np.max(np.abs(A.decode(path))); off = abs(20 * np.log10(pk / PEAK))
            if best is None or off < best[0]: best = (off, open(path, "rb").read())
            if off < .2: break
            g *= PEAK / pk
        open(path, "wb").write(best[1])

def check():
    bad = 0; total = 0
    for name, (f, loop) in S.items():
        path = os.path.join(OUT, name + ".ogg")
        if not os.path.exists(path): print("MISSING", name); bad += 1; continue
        total += os.path.getsize(path); y = A.decode(path); pk = 20 * np.log10(np.max(np.abs(y))); rms = 20 * np.log10(np.sqrt(np.mean(y ** 2))); ok = abs(pk + 3) < .6; m = "%-13s %5.2f s  peak %5.1f  rms %6.1f  %4d kB" % (name, len(y) / SR, pk, rms, os.path.getsize(path) // 1000)
        if loop: a, b = A.seam(y); m += "  seam x%.2f slope x%.2f" % (a, b); ok = ok and a < 1.4 and b < 1.6
        print(("ok   " if ok else "BAD  ") + m); bad += not ok
    print("total %.2f MB, %d problems" % (total / 1e6, bad)); return bad == 0

def main():
    args = sys.argv[1:]
    if args != ["--check"]:
        for name, (f, loop) in S.items():
            if args and name not in args: continue
            A.rng = np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919 % 2 ** 31); write(name, f(), loop)
    sys.exit(0 if check() else 1)
if __name__ == "__main__": main()
