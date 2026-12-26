#!/usr/bin/env python3
"""Synthesises the sounds of the airfield teams and the airport's machines into assets/audio/field_*.ogg (no samples, no downloads).

    python3 tools/make_field_audio.py [name ...]     make all, or only the named ones (without "field_")
    python3 tools/make_field_audio.py --check        verify peaks and loop seams of what is on disk

Uses the building blocks of tools/make_audio.py. Everything is mono, because each sound has a place on the airfield; distance and the cab glass
are added by field/sound/field_sound.gd, so these are what somebody standing beside the machine would hear. Loops repeat without a seam.
"""
import os, sys, tempfile, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import make_audio as A
from make_audio import SR, TAU, OUT, PEAK, sec, tt, pnoise, pfilter, pmod, ptone, cconv, bp, lp, hp, noise, adsr, modes, put, fade, norm, soft, signal

S = {}
def sound(ext, loop=False, count=0):
    def deco(f):
        n = f.__name__.rstrip("_")
        if count:
            for i in range(count): S["%s_%d" % (n, i + 1)] = ((lambda i=i: f(i)), ext, loop)
        else: S[n] = (f, ext, loop)
        return f
    return deco
def rn(): return A.rng

def field(x, tail=1.6, mix=.22, echoes=((.29, .20), (.47, .13), (.83, .08))):
    """Open ground: no room, but the terminal, the hangars and the trees answer late and dull."""
    y = np.zeros(len(x) + sec(tail)); y[:len(x)] += x; d = lp(x, 1500)
    for at, g in echoes: put(y, d, at, g)
    n = sec(tail); h = noise(n) * np.exp(-tt(n) / (tail * .22)) * np.minimum(tt(n) / .05, 1); h /= np.sqrt(np.sum(h ** 2)); w = signal.fftconvolve(lp(x, 1100), h)[:len(y)]; y[:len(w)] += w * mix
    return y

def engine(n, rev, cyl=6, load=.6, wob=.012):
    """Diesel, whole turns per loop: firing pulses with uneven cylinders, valve clatter, a turbo above it."""
    rev = round(rev * n / SR) * SR / n; fire = rev * cyl / 2; t = tt(n); drift = pnoise(n, [(.2, 0), (2, -14), (8, -60), (20000, -120)]) * wob; ph = rev * t + drift; x = np.zeros(n); g = rn().uniform(.82, 1.12, cyl)
    k = np.floor((ph * cyl / 2) % cyl).astype(int); fr = (ph * cyl / 2) % 1.0
    x += np.sin(TAU * fr * 1.3) * np.exp(-fr * 4.2) * g[k] * 1.2
    for h, a in [(.5, .22), (1, .30), (1.5, .16), (3, .50), (4.5, .10), (6, .30), (9, .15), (12, .08)]: x += a * np.sin(TAU * h * ph + h * 1.7)
    clat = pnoise(n, [(500, -26), (1400, -4), (2600, 0), (5000, -8), (12000, -30)]) * np.exp(-fr * 9) * g[k]; x += (.12 + .30 * load) * clat
    x += .30 * load * pnoise(n, [(40, -14), (120, 0), (420, -5), (1500, -16), (6000, -38)]); turbo = rev * 61.0
    return x + .035 * load * ptone(n, turbo, pnoise(n, [(.3, 0), (3, -20), (20000, -120)]) * 25) * pmod(n, .6, .3)

@sound("ogg", True)
def plough():
    """Four hundred horsepower at work and seven metres of steel edge on asphalt: roar, scrape, chatter, and snow that leaves the blade like surf."""
    n = sec(11); e = engine(n, 30.0, 6, 1.0)
    grit = pnoise(n, [(300, -26), (900, -7), (1900, 0), (3600, -2), (7000, -10), (15000, -30)]); gate = np.clip(pmod(n, 13, .8), .1, 3) * pmod(n, 1.2, .3); x = .75 * e + .46 * grit * gate
    for f, g in [(214, .22), (353, .16), (588, .11), (941, .07)]: x += g * ptone(n, f, pnoise(n, [(4, 0), (40, -6), (200, -50), (20000, -120)]) * f * .02) * np.clip(pmod(n, 9, .9), 0, 3)
    x += .42 * pnoise(n, [(90, -18), (300, -2), (700, 0), (1800, -6), (6000, -20)]) * pmod(n, 2.4, .5)
    for i in range(46): m = sec(.16); put(x, modes(m, [(168, .05, 1), (402, .035, .7), (990, .018, .45), (2230, .009, .2)]), rn().uniform(0, 11), rn().uniform(.10, .55), True)          # joints in the concrete
    return soft(x * .55, 1.3)

@sound("ogg", True)
def brush():
    """A steel brush of seven metres, eleven turns a second, and the air blower behind it."""
    n = sec(9); f = 11.0; t = tt(n); am = .62 + .30 * np.sin(TAU * f * t) + .16 * np.sin(TAU * 2 * f * t + 1); x = pnoise(n, [(200, -28), (700, -10), (1700, -1), (3300, 0), (6500, -5), (12000, -18)]) * am * pmod(n, 3, .2)
    whine = sum(g * ptone(n, h * 372, pnoise(n, [(.4, 0), (4, -18), (20000, -120)]) * 5) for h, g in [(1, .20), (2, .11), (3, .05), (4, .025)])
    return x * .7 + whine + .55 * pnoise(n, [(50, -16), (160, 0), (420, -2), (1100, -9), (4000, -24)]) + .28 * engine(n, 27.0, 6, .6)

@sound("ogg", True)
def truck():
    n = sec(10); x = .85 * engine(n, 21.0, 6, .5); x += .30 * pnoise(n, [(60, -20), (250, -5), (800, 0), (1600, -7), (4500, -24)]) * pmod(n, .8, .25); return soft(x * .6, 1.1)

@sound("ogg", True)
def sprayer():
    """Seventy nozzles hiss, a pump beats."""
    n = sec(9); hiss = pnoise(n, [(600, -34), (2000, -12), (4200, -1), (7500, 0), (13000, -8), (18000, -22)]) * pmod(n, 2, .12); drops = np.zeros(n)
    for i in range(900): m = sec(.006); put(drops, bp(noise(m), 1500, 9000) * np.exp(-tt(m) / .0014), rn().uniform(0, 9), rn().uniform(.1, .7), True)
    pump = sum(g * ptone(n, 24.5 * h) for h, g in [(2, .5), (4, .30), (6, .18), (8, .10)]); return .62 * hiss + .30 * drops + .34 * pump + .32 * engine(n, 19.0, 6, .4)

@sound("ogg", True)
def deice():
    """Hot fluid at pressure against a wing: a dense jet, slaps of it on metal, hydraulics whining underneath."""
    n = sec(9); jet = pnoise(n, [(180, -24), (600, -8), (1500, 0), (3400, -2), (7000, -8), (14000, -24)]) * pmod(n, 5, .28); x = .72 * jet
    for i in range(130): m = sec(.12); put(x, bp(noise(m), 260, 1900) * adsr(m, .006, .028), rn().uniform(0, 9), rn().uniform(.2, .95), True)
    hyd = ptone(n, 312, pnoise(n, [(.4, 0), (3, -12), (20000, -120)]) * 6) * .16 + ptone(n, 624, None) * .06; return x + hyd * pmod(n, .5, .5) + .26 * engine(n, 17.5, 6, .35)

@sound("ogg", False, 3)
def bang(i):
    """A flash-bang cartridge thirty metres up: a crack that is over in two milliseconds, then the airport answers."""
    n = sec(.5); t = tt(n); x = np.zeros(n); m = sec(.0032); u = np.linspace(0, 1, m); x[:m] += np.sin(np.pi * u) * (1 - 1.9 * u) * 3.2; k = sec(.05); x[:k] += noise(k) * np.exp(-tt(k) / .0045) * 1.4
    x += 1.1 * np.sin(TAU * (68 - 22 * t) * t) * np.exp(-t / .055) + .5 * lp(noise(n), 420) * np.exp(-t / .10) * 2.2; put(x, x[:sec(.2)].copy() * .55, .011 + .006 * i)          # off the ground
    return fade(soft(field(x, 3.2, .42, ((.21 + .05 * i, .36), (.46, .25), (.78 + .1 * i, .17), (1.31, .10), (1.9, .05))), 1.6), .0001, .5)

@sound("ogg")
def whistle():
    """The rocket on its way up."""
    n = sec(1.0); t = tt(n); f = 1750 + 1500 * np.sin(np.pi * np.minimum(t / .95, 1) ** .7) + 60 * np.sin(TAU * 23 * t); ph = TAU * np.cumsum(f) / SR; e = np.interp(t, [0, .02, .2, .8, 1.0], [0, 1, .75, .35, 0]); x = (np.sin(ph) + .35 * np.sin(2 * ph) + .15 * np.sin(3 * ph)) * e * .55 + bp(noise(n), 900, 6000) * e * .5
    k = sec(.09); x[:k] += lp(noise(k), 900) * np.exp(-tt(k) / .02) * 2.0; return fade(field(x, .7, .15), .0005, .2)

def _voice(n, f, amp, bright, rough=0.0, formants=((1900, 500, 1.0), (3300, 700, .6))):
    """A bird's syrinx: a buzzing source whose pitch f(t) moves, through a short throat."""
    ph = TAU * np.cumsum(f) / SR; x = sum(np.sin(h * ph + h) * bright ** (h - 1) for h in range(1, 13) if np.max(f) * h < 15000); t = tt(n)
    if rough: x = x * (1 - rough * .5 + rough * .5 * np.sin(TAU * 74 * t + 2 * np.sin(TAU * 11 * t))) + rough * .25 * bp(noise(n), 1500, 6000) * np.std(x)
    y = .35 * x + sum(g * bp(x, max(60, c - w / 2), c + w / 2, 1) for c, w, g in formants); return y * amp

@sound("ogg", False, 5)
def gull(i):
    """Herring gulls: the long call (kyow kyow kyow), a single mew, a short alarm (gag-ag-ag)."""
    r = rn(); out = np.zeros(sec(3.4)); base = r.uniform(.92, 1.10)
    def kyow(at, d, top, g, rough=.25):
        n = sec(d); u = tt(n) / d; f = base * (top * .74 + top * .40 * np.exp(-((u - .20) / .16) ** 2) - top * .22 * u); put(out, _voice(n, f, np.interp(u, [0, .06, .22, .7, 1], [0, .8, 1, .5, 0]), .78, rough), at, g)
    if i in (0, 3):
        at = 0.0
        for k in range(6 + i): d = .30 - .018 * k; kyow(at, d, 1240 - 26 * k, (.55 + .45 * np.sin(np.pi * (k + 1) / 8))); at += d + .055
    elif i == 1: kyow(0, .62, 1090, 1.0, .12); kyow(.85, .55, 1020, .7, .12)
    elif i == 2:
        for k in range(7): kyow(k * .135 + (.25 if k > 3 else 0), .085, 860 + 30 * (k % 3), .8, .7)
    else: kyow(0, .42, 1330, .8); kyow(.5, .40, 1290, 1.0); kyow(1.35, .75, 1050, .6, .1)
    k = np.nonzero(np.abs(out) > 1e-6)[0][-1] + 1; return fade(field(out[:k], .8, .16, ((.31, .10), (.55, .06))), .001, .3)

@sound("ogg", False, 4)
def goose(i):
    """Greylags in flight: a deep first note that breaks upwards into the honk; two or three birds talk at once."""
    r = rn(); out = np.zeros(sec(3.0)); at = 0.0
    for k in range([3, 5, 4, 7][i]):
        b = r.uniform(.90, 1.12); d = r.uniform(.24, .36); n = sec(d); u = tt(n) / d; f = b * np.where(u < .34, 300 + 40 * u, 505 - 85 * (u - .34)) * (1 + .008 * np.sin(TAU * 31 * tt(n))); f = lp(f - f[0], 90, 1) + f[0]
        put(out, _voice(n, f, np.interp(u, [0, .05, .30, .38, .60, 1], [0, .55, .60, 1, .75, 0]), .86, .35, ((880, 420, 1.3), (1750, 600, .9), (2900, 800, .35))), at, r.uniform(.45, 1.0)); at += d * r.uniform(.55, 1.25)
    k = np.nonzero(np.abs(out) > 1e-6)[0][-1] + 1; return fade(field(out[:k], .8, .16, ((.31, .10), (.55, .06))), .001, .3)

@sound("ogg")
def flutter():
    """A whole flock gets up at once."""
    n = sec(2.6); x = np.zeros(n)
    for b in range(34):
        at = rn().exponential(.30); rate = rn().uniform(7, 11); far = rn().uniform(.25, 1.0)
        while at < 2.2: m = sec(.07); put(x, bp(noise(m), 260, rn().uniform(1500, 3800)) * np.sin(np.pi * np.linspace(0, 1, m)) ** 1.6, at, far * np.exp(-at / 1.1) * .5); at += 1 / rate * rn().uniform(.9, 1.1)
    return fade(x + .3 * lp(noise(n), 500) * np.interp(tt(n), [0, .1, .6, 2.6], [0, 1, .5, 0]), .004, .5)

@sound("ogg", True)
def hum():
    """Two big transformers side by side, slightly out of step, and their fans."""
    n = sec(10); x = .10 * pnoise(n, [(80, -14), (300, 0), (900, -6), (3000, -22), (9000, -46)])
    for h, g in [(1, 1.0), (2, .60), (3, .42), (4, .20), (5, .15), (6, .13), (8, .06), (10, .03)]: x += g * ptone(n, 100 * h) * pmod(n, .3, .10) + .35 * g * ptone(n, 100 * h + .4) * pmod(n, .2, .2)
    return x

@sound("ogg", True)
def drone():
    n = sec(7); x = .10 * pnoise(n, [(400, -20), (1500, 0), (5000, -4), (12000, -22)])
    for f in (173, 181, 188, 196):
        d = pnoise(n, [(.5, 0), (4, -6), (12, -40), (20000, -120)]) * 5
        for h, g in [(1, .5), (2, .42), (3, .30), (4, .24), (6, .15), (8, .10), (12, .05), (16, .03)]: x += g * .5 * ptone(n, f * h, d * h)
    return x

@sound("ogg", True)
def burst():
    """Air that falls out of a cloud and the rain in it: a low roar without any beat, as wide as the horizon."""
    n = sec(16); low = pnoise(n, [(18, -16), (45, -2), (110, 0), (260, -4), (700, -13), (2000, -26), (8000, -50)]) * pmod(n, .5, .30); rain = pnoise(n, [(400, -26), (1500, -6), (3500, 0), (8000, -6), (16000, -24)]) * pmod(n, 1.0, .35); return low + .30 * rain

@sound("ogg", True)
def hydrant():
    n = sec(7); return pnoise(n, [(90, -20), (300, -5), (800, 0), (2200, -5), (6000, -14), (14000, -34)]) * pmod(n, 6, .22) + .22 * ptone(n, 141, pnoise(n, [(2, 0), (20, -20), (20000, -120)]) * 6) + .25 * engine(n, 14.0, 6, .3)

@sound("ogg", True)
def hotline():
    """The direct line: two tones that chase each other for a second and a bit, then a breath. Nobody mistakes it for the desk telephone."""
    n = sec(3.0); t = tt(n); on = np.interp(t, [0, .004, 1.18, 1.21, 3.0], [0, 1, 1, 0, 0]); k = (np.floor(t * 21) % 2).astype(bool); f = np.where(k, 1190.0, 955.0); ph = TAU * np.cumsum(f) / SR; x = (np.sin(ph) + .30 * np.sin(3 * ph) + .10 * np.sin(5 * ph)) * on
    x = x + .22 * bp(x, 2300, 3700); ir = np.zeros(sec(.16)); ir[0] = 1; m = len(ir); ir[1:] += (noise(m) * np.exp(-tt(m) / .028) * .06)[1:]; return cconv(x, ir)

# ---------------------------------------------------------------- output
def write(name, x, ext, loop):
    x = np.asarray(x, float); x = x - x.mean()
    if loop: x = pfilter(x, [(8, -60), (22, -3), (30, 0), (20000, 0)])
    if loop: q = np.abs(x) / np.std(x) + np.abs(x - np.roll(x, 1)) / np.std(np.diff(x)); x = np.roll(x, -int(np.argmin(np.convolve(q, np.ones(9) / 9, "same"))))      # begin where the wave is calm
    x = norm(x) * PEAK; path = os.path.join(OUT, "field_" + name + "." + ext)
    with tempfile.TemporaryDirectory() as d:
        g = 1.0; best = None; w = os.path.join(d, "x.wav")
        for i in range(6):
            A.wavfile.write(w, SR, (x * g).astype(np.float32)); subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "3" if loop else "4", "-map_metadata", "-1", path], check=True)
            pk = np.max(np.abs(A.decode(path))); off = abs(20 * np.log10(pk / PEAK))
            if best is None or off < best[0]: best = (off, open(path, "rb").read())
            if off < .15: break
            g *= PEAK / pk
        open(path, "wb").write(best[1])
    return path

def check():
    bad = 0; total = 0
    for name, (f, ext, loop) in S.items():
        path = os.path.join(OUT, "field_" + name + "." + ext)
        if not os.path.exists(path): print("MISSING", name); bad += 1; continue
        total += os.path.getsize(path); y = A.decode(path); pk = 20 * np.log10(np.max(np.abs(y))); rms = 20 * np.log10(np.sqrt(np.mean(y ** 2))); ok = abs(pk + 3) < .6 and y.shape[1] == 1; msg = "%-12s %5.2fs peak %5.1f rms %6.1f" % (name, len(y) / SR, pk, rms)
        if loop: a, b = A.seam(y); msg += "  seam x%.2f slope x%.2f" % (a, b); ok = ok and a < 1.3 and b < (2.2 if name == "hum" else 1.5)          # a pure tone is steep everywhere
        print(("ok   " if ok else "BAD  ") + msg); bad += not ok
    print("total %.2f MB, %d problems" % (total / 1e6, bad)); return bad == 0

def main():
    args = sys.argv[1:]
    if args == ["--check"]: sys.exit(0 if check() else 1)
    for name, (f, ext, loop) in S.items():
        if args and name not in args and name.rsplit("_", 1)[0] not in args: continue
        A.rng = np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919 % 2 ** 31); write(name, f(), ext, loop)
    sys.exit(0 if check() else 1)
if __name__ == "__main__": main()
