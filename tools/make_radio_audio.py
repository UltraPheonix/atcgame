#!/usr/bin/env python3
"""Synthesises what stands behind a voice on the radio or the telephone, into assets/audio/air_* (no samples, no downloads).

    python3 tools/make_radio_audio.py [name ...]     make all, or only the named ones (without "air_")
    python3 tools/make_radio_audio.py --check        verify level, peaks and loop seams of what is on disk

Uses the building blocks of tools/make_audio.py. All mono. The loops are cockpits, cabs and rooms as the microphone of that person hears
them; the narrow band, the noise and the distance are added while the game runs (radio/speaker.gd). Every loop has the same loudness
(-20 dB RMS), so that one number in the game sets how loud it is behind any voice.
"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import make_audio as A
from make_audio import SR, TAU, OUT, sec, tt, pnoise, pfilter, pmod, ptone, cconv, bp, lp, hp, noise, modes, put, fade, norm, soft, signal
from make_field_audio import engine

S = {}; RMS = 10 ** (-20 / 20)
def sound(ext, loop=False, count=0):
    def deco(f):
        n = f.__name__.rstrip("_")
        for i in range(max(count, 1)): S["%s_%d" % (n, i + 1) if count else n] = ((lambda i=i: f(i)) if count else f, ext, loop)
        return f
    return deco
def rn(): return A.rng
WANDER = [(.2, 0), (3, -18), (20000, -120)]

# ---------------------------------------------------------------- behind the voice, loops
@sound("ogg", True)
def jet():
    """Airliner cockpit: air rushing past the nose, avionics fans, a trace of the 400 Hz supply. No engine to be heard."""
    n = sec(7); x = pnoise(n, [(60, -16), (200, -2), (500, 0), (1100, -4), (2400, -9), (5000, -20), (12000, -40)]) * pmod(n, 1.4, .10)
    x += .20 * pnoise(n, [(300, -30), (700, -3), (1500, 0), (2600, -6), (6000, -30)])
    for f, g in [(400, .10), (800, .05), (1200, .04), (1176, .05), (2010, .02)]: x += g * ptone(n, f, pnoise(n, WANDER) * f * .0008)
    return x
@sound("ogg", True)
def heavy():
    """Wide body: the same air, deeper and further away, more fans."""
    n = sec(7); x = pnoise(n, [(50, -8), (160, 0), (380, -1), (900, -8), (2000, -15), (5000, -28), (12000, -46)]) * pmod(n, .9, .08)
    for f, g in [(400, .08), (586, .07), (1172, .05), (1800, .03)]: x += g * ptone(n, f, pnoise(n, WANDER) * f * .0010)
    return x + .10 * pnoise(n, [(500, -20), (1300, 0), (3000, -8), (8000, -34)])
@sound("ogg", True)
def biz():
    """Small jet: thin walls, loud air."""
    n = sec(7); x = pnoise(n, [(80, -20), (250, -5), (800, 0), (1900, -2), (3500, -9), (9000, -30)]) * pmod(n, 1.8, .13)
    for f, g in [(400, .07), (913, .08), (1830, .05)]: x += g * ptone(n, f, pnoise(n, WANDER) * f * .002)
    return x
@sound("ogg", True)
def prop():
    """Turboprop: six blades at 100 passes a second, two engines not quite together, everything that is screwed on hums along."""
    n = sec(8); x = .55 * pnoise(n, [(80, -12), (250, -3), (700, -4), (1600, -10), (4000, -24), (12000, -44)]); w = pnoise(n, WANDER)
    for f0 in (100.0, 100.5):
        for h, g in [(1, .9), (2, .75), (3, .52), (4, .38), (5, .24), (6, .17), (8, .10), (10, .07), (13, .04)]: x += g * .8 * ptone(n, f0 * h, w * .25 * h)
    return x + .10 * ptone(n, 1460, w * 6)
@sound("ogg", True)
def piston():
    """Four cylinders in front of the feet, 2350 turns: firing, propeller, valves, a rattling panel."""
    n = sec(8); f = 78.25; f = round(f * n / SR) * SR / n; t = tt(n); w = pnoise(n, WANDER); ph = f * t + w * .02; k = np.floor(ph % 4).astype(int); fr = ph % 1.0; g = np.array([1.0, .86, .95, .80])
    x = np.sin(TAU * fr * 1.4) * np.exp(-fr * 3.6) * g[k] * 1.5
    for h, a in [(1, .8), (1.5, .16), (2, .62), (3, .46), (4, .32), (5, .24), (6, .17), (8, .12), (11, .07)]: x += a * np.sin(TAU * h * ph + h * 1.3)
    clat = pnoise(n, [(500, -22), (1300, -2), (2400, 0), (4500, -8), (12000, -30)]); x += .55 * clat * np.exp(-fr * 7) * g[k]
    x += .30 * pnoise(n, [(200, -10), (600, 0), (1500, -4), (4000, -16)])
    for i in range(38): put(x, modes(sec(.05), [(1130, .010, 1), (1890, .006, .6), (2760, .004, .4)]), rn().uniform(0, 8), rn().uniform(.08, .30), True)
    return soft(x * .5, 1.2)
@sound("ogg", True)
def rotor():
    """Helicopter: gearbox whine and a voice that shakes with the blades (the shaking itself is done in the game)."""
    n = sec(6); t = tt(n); f = round(26.0 * n / SR) * SR / n; am = .55 + .45 * np.maximum(0, np.sin(TAU * f * t)) ** 2
    x = pnoise(n, [(60, -6), (200, 0), (700, -3), (1800, -8), (5000, -22)]) * am
    for q, g in [(612, .22), (1224, .12), (1690, .10), (2380, .06)]: x += g * ptone(n, q, pnoise(n, WANDER) * q * .002)
    return x
@sound("ogg", True)
def car():
    """Pick-up of the airfield team: diesel through the bulkhead, blower on two, the odd squeak of the dashboard."""
    n = sec(8); x = lp(engine(n, 15.0, 4, .35), 900) * 1.1 + .55 * pnoise(n, [(90, -16), (300, -3), (900, 0), (2000, -6), (5000, -20)])
    for i in range(9): f = rn().uniform(1500, 2300); m = sec(.07); put(x, np.sin(TAU * f * tt(m)) * np.exp(-tt(m) / .02), rn().uniform(0, 8), rn().uniform(.10, .30), True)
    return x
@sound("ogg", True)
def truck():
    """Cab of a fire engine or a snow plough under way."""
    n = sec(8); return lp(engine(n, 27.0, 6, .9), 1500) + .5 * pnoise(n, [(60, -8), (200, 0), (700, -4), (1800, -9), (5000, -24)]) * pmod(n, 1.6, .15)
@sound("ogg", True)
def siren():
    """The same cab with the siren on the roof."""
    n = sec(8); t = tt(n); f = 820 + 430 * (.5 - .5 * np.cos(TAU * t / 4.0)); s = np.tanh(2.2 * np.sin(TAU * np.cumsum(f - np.mean(f) + round(np.mean(f) * 8) / 8) / SR))
    return truck() * .8 + .55 * lp(cconv(s, np.exp(-tt(sec(.09)) / .02) * noise(sec(.09)) * .12 + np.eye(1, sec(.09))[0]), 2300)
@sound("ogg", True)
def office():
    """A quiet office at the other end of the telephone: ventilation, somebody typing far away."""
    n = sec(9); x = pnoise(n, [(60, -6), (150, 0), (500, -8), (1600, -18), (5000, -34)]) * .8
    for b in range(4):
        at = rn().uniform(0, 9)
        for i in range(int(rn().integers(5, 13))): put(x, modes(sec(.03), [(rn().uniform(1700, 2600), .004, 1), (640, .006, .6)]), at, rn().uniform(.15, .40), True); at += rn().uniform(.09, .24)
    return x
@sound("ogg", True)
def yard():
    """Somebody who telephones outside: wind in the microphone, an engine across the apron."""
    n = sec(9); return pnoise(n, [(40, -2), (110, 0), (300, -9), (1000, -18), (4000, -34)]) * np.clip(pmod(n, 1.1, .75), .2, 2) + .30 * lp(engine(n, 12.0, 6, .4), 700) + .12 * pnoise(n, [(300, -14), (1100, 0), (2500, -4), (7000, -20)])
@sound("ogg", True)
def chime():
    """Behind a crew in trouble: the triple chime of the warning panel, well away from the microphone, every seven seconds."""
    n = sec(7); x = np.zeros(n); k = np.zeros(sec(1.2)); t = tt(len(k))
    for f, g, d in [(1046, 1, .30), (2093, .35, .16), (3139, .12, .09)]: k += g * np.exp(-t / d) * np.sin(TAU * f * t)
    k *= np.minimum(t / .003, 1)
    for i in range(3): put(x, k, .4 + .42 * i, 1.0, True)
    return cconv(x, A.room(.18, .5, 3500))
# ---------------------------------------------------------------- the radio itself
@sound("ogg", True)
def crackle():
    """A signal at the edge of the range: the carrier tears for a moment, again and again."""
    n = sec(6); x = pnoise(n, [(250, -24), (500, -3), (1200, 0), (2700, -2), (3500, -18), (8000, -50)]); g = np.zeros(n)
    for i in range(34): m = sec(rn().uniform(.008, .075)); put(g, np.hanning(m) ** .4, rn().uniform(0, 6), rn().uniform(.3, 1.0), True)
    return x * np.minimum(g, 1.2)
@sound("ogg", True)
def squeal():
    """Two carriers on one frequency: their difference is a tone that hunts up and down, and both voices drown in it."""
    n = sec(5); t = tt(n); f = 780 + 230 * pfilter(pnoise(n, [(.2, 0), (1.2, -3), (4, -40), (20000, -120)]), [(20000, 0)]) + 14 * np.sin(TAU * 27 * t); f = f - np.mean(f) + round(np.mean(f) * 5) / 5
    p = TAU * np.cumsum(f) / SR; return np.tanh(2.4 * np.sin(p) + .7 * np.sin(2 * p + .6) + .5 * pnoise(n, [(400, -10), (1200, 0), (3000, -6), (8000, -40)]))
@sound("wav", False, 3)
def key(i):
    """The button goes down: a click and the first breath of the carrier."""
    n = sec(.085); x = bp(noise(n), 450, 3000) * np.interp(tt(n), [0, .003, .022, .085], [0, .55, .22, 0]); put(x, modes(sec(.03), [(760 + 130 * i, .0028, 1), (1900 + 210 * i, .0016, .6)]), .004, 1.3); return fade(x, .0005, .02)
@sound("wav", False, 3)
def tail(i):
    """The button goes up: the receiver hears nothing but noise until the squelch shuts it, an eighth of a second later."""
    d = [.105, .135, .165][i]; n = sec(d + .04); x = bp(noise(n), 380, 3300, 3) * np.interp(tt(n), [0, .004, .012, d, d + .006, d + .04], [0, .5, 1, .80, .05, 0]); put(x, modes(sec(.02), [(620 + 90 * i, .002, 1)]), d, 1.0); return fade(x, .0008, .02)
@sound("wav", False, 2)
def lift(i):
    """A handset leaves its cradle or goes back into it, heard in the line."""
    n = sec(.20); x = np.zeros(n); put(x, modes(sec(.08), [(410, .010, 1), (980, .006, .8), (2150, .003, .5)]), .008, 1); put(x, modes(sec(.06), [(690, .006, 1), (1540, .004, .6)]), .062 + .03 * i, .55); return fade(bp(x, 280, 3500) + .02 * bp(noise(n), 400, 3000), .001, .05)
@sound("ogg", True)
def hum():
    """An old copper line: mains hum and a little frying."""
    n = sec(5); x = sum(g * ptone(n, f) for f, g in [(120, .5), (180, .8), (300, .55), (420, .30), (540, .2), (660, .1)]) + .35 * pnoise(n, [(300, -10), (1200, 0), (3000, -6), (6000, -30)])
    for i in range(60): m = sec(.002); put(x, noise(m) * np.exp(-tt(m) / .0004), rn().uniform(0, 5), rn().uniform(.5, 2), True)
    return x
@sound("ogg")
def gong():
    """Before an announcement in the hall."""
    n = sec(1.7); x = np.zeros(n)
    for at, f in [(0, 659.3), (.42, 523.3)]: m = sec(1.25); t = tt(m); put(x, (np.sin(TAU * f * t) + .28 * np.sin(TAU * 2 * f * t) * np.exp(-t / .2) + .08 * np.sin(TAU * 3.01 * f * t) * np.exp(-t / .1)) * np.exp(-t / .38) * np.minimum(t / .004, 1), at)
    return fade(x, .001, .1)

# ---------------------------------------------------------------- output
def write(name, x, ext, loop):
    x = np.asarray(x, float); x = x - x.mean(); path = os.path.join(OUT, "air_" + name + "." + ext)
    if loop:
        x = pfilter(x, [(8, -60), (40, -6), (70, 0), (9000, 0), (16000, -30)]); q = np.abs(x) / np.std(x) + np.abs(x - np.roll(x, 1)) / np.std(np.diff(x)); x = np.roll(x, -int(np.argmin(np.convolve(q, np.ones(9) / 9, "same"))))
        x = x / np.sqrt(np.mean(x ** 2)) * RMS; x = np.where(np.abs(x) > .5, np.sign(x) * (.5 + .35 * np.tanh((np.abs(x) - .5) / .35)), x)
    else: x = norm(x) * A.PEAK
    if ext == "wav": A.wavfile.write(path, SR, (x * 32767).astype(np.int16)); return path
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, "x.wav"); A.wavfile.write(w, SR, x.astype(np.float32)); subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "1", "-map_metadata", "-1", path], check=True)
    return path

def check():
    bad = 0; total = 0
    for name, (f, ext, loop) in S.items():
        path = os.path.join(OUT, "air_" + name + "." + ext)
        if not os.path.exists(path): print("MISSING", name); bad += 1; continue
        total += os.path.getsize(path); y = A.decode(path); pk = 20 * np.log10(np.max(np.abs(y))); rms = 20 * np.log10(np.sqrt(np.mean(y ** 2))); ok = pk < -.3 and y.shape[1] == 1; msg = "%-10s %5.2fs peak %5.1f rms %6.1f %4d KB" % (name, len(y) / SR, pk, rms, os.path.getsize(path) // 1000)
        if loop: a, b = np.nan_to_num(A.seam(y)); msg += "  seam x%.2f slope x%.2f" % (a, b); ok = ok and a < 1.4 and b < 2.2 and abs(rms + 20) < 1.0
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
