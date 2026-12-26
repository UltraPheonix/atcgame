#!/usr/bin/env python3
"""Synthesises the sounds of the tower's own machinery into assets/audio/sys_*.wav|ogg (no samples, no downloads).

    python3 tools/make_system_audio.py [name ...]     make all, or only the named ones (without "sys_")
    python3 tools/make_system_audio.py --check        verify peaks and loop seams of what is on disk

Uses the building blocks of tools/make_audio.py. Loops are periodic by construction. Everything is mono, because each sound has a place in
the building. The mains here is 50 Hz, so transformers hum at 100. The catalogue is systems/effects/sounds.gd.
"""
import os, sys, tempfile, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import make_audio as A
from make_audio import SR, TAU, OUT, PEAK, sec, tt, pnoise, pfilter, pmod, ptone, cconv, bp, lp, hp, noise, adsr, modes, put, room, wet, fade, norm, signal

S = {}
def sound(ext, loop=False):
    def deco(f): S[f.__name__.rstrip("_")] = (f, ext, loop); return f
    return deco
def rn(): return A.rng

PLANT = None
def plant_room(x, mix=.3, tail=.10):
    """Concrete walls, steel cabinets: brighter and longer than the carpeted cab."""
    global PLANT
    if PLANT is None: A.rng = np.random.default_rng(77); PLANT = room(0.75, 1.8, 5200)
    return fade(wet(x, PLANT, mix), .0004, tail)
def below(x): return pfilter(x, [(20, -6), (45, 0), (140, -1), (320, -7), (900, -18), (3000, -34), (12000, -60)])      # through a concrete floor

# ---------------------------------------------------------------- things that run (loops)
def _blades(n, f, amp, width=.0011):
    d = pnoise(n, [(0.1, 0), (1, -6), (3, -60), (20000, -120)]) * f * width
    return amp * ptone(n, f, d) * pmod(n, 1.4, .22)

@sound("ogg", True)
def rack():
    """A row of 1U servers: many small fast fans a few hertz apart, so they beat against each other."""
    n = sec(12); x = .55 * pnoise(n, [(60, -30), (180, -13), (500, -5), (1100, 0), (2600, -3), (5200, -11), (9000, -22), (16000, -42)]) * pmod(n, .5, .05)
    for f, g in [(231, .16), (236, .14), (242.5, .11), (229, .10), (462, .13), (471, .10), (485, .07), (693, .06), (707, .05), (1155, .035), (1180, .03), (1848, .02), (3240, .008)]: x += _blades(n, f, g * 1.5)
    ir = room(.5, 1.2, 5200); return cconv(x, ir)

@sound("ogg", True)
def cooling():
    """Computer room air conditioner: a compressor (50 Hz family, slightly lumpy) under a wide rush of air."""
    n = sec(14); x = .9 * pnoise(n, [(25, -10), (55, -1), (95, 0), (220, -5), (520, -10), (1300, -17), (3200, -28), (8000, -44), (16000, -62)]) * pmod(n, .3, .07)
    lump = 1 + .16 * ptone(n, 24.6, phase=0) + .08 * ptone(n, 8.2, phase=1)
    x += lump * (.55 * ptone(n, 49.2) + .42 * ptone(n, 98.4) + .22 * ptone(n, 147.6) + .16 * ptone(n, 196.8) + .10 * ptone(n, 295.2) + .05 * ptone(n, 393.6)); x += _blades(n, 171, .16) + _blades(n, 342, .05)
    return x

@sound("ogg", True)
def transformer():
    n = sec(8); x = .012 * pnoise(n, [(80, -10), (400, 0), (2000, -14), (8000, -40)])
    for h, g in [(1, 1.0), (2, .52), (3, .40), (4, .17), (5, .11), (6, .10), (8, .04), (10, .025)]: x += g * ptone(n, 100 * h) * pmod(n, .35, .06)
    return x

@sound("ogg", True)
def ups():
    """Battery cabinet: rectifier hum, a small fan, and the faint whistle of the inverter."""
    n = sec(8); x = .42 * pnoise(n, [(80, -22), (260, -6), (700, 0), (1900, -7), (5000, -20), (14000, -48)]); x += _blades(n, 306, .16) + _blades(n, 612, .05)
    for h, g in [(1, .55), (2, .20), (3, .28), (5, .14), (7, .09), (9, .05), (11, .04)]: x += g * ptone(n, 100 * h)
    return x + .030 * ptone(n, 7800, pnoise(n, [(.2, 0), (2, -20), (9, -80), (20000, -120)]) * 9)

@sound("ogg", True)
def vent():
    """Conditioned air coming out of the cab ceiling."""
    n = sec(16); return pnoise(n, [(30, -16), (80, -5), (170, 0), (420, -3), (950, -8), (2100, -17), (4800, -30), (12000, -54)]) * pmod(n, .22, .10) + .05 * _blades(n, 118, 1.0) + .02 * _blades(n, 236, 1.0)

def _diesel(n, f, hard=1.0, wob=0.0):
    """Six cylinders at f revolutions a second (three firings per turn). n must hold whole numbers of cycles for a loop."""
    t = tt(n); ph = f * t if np.isscalar(f) else np.cumsum(f) / SR; k = np.floor(ph * 3).astype(int); frac = ph * 3 - k; g = np.array([1.0, .90, 1.05, .94, 1.08, .97])[k % 6]
    boom = np.exp(-frac * 5.5) * np.sin(TAU * frac * 1.45) * g; knock = np.exp(-frac * 26) * np.exp(-((frac - .04) / .05) ** 2) * g
    tick = np.exp(-((ph * 6) % 1.0) * 30) * .5
    x = 1.1 * lp(boom, 240) + hard * (.55 * bp(knock * noise(n), 700, 3200) + .16 * bp(tick * noise(n), 1800, 6500))
    for h, a in [(.5, .10), (1, .20), (1.5, .16), (3, .55), (6, .34), (9, .14), (12, .08)]: x += a * np.sin(TAU * h * ph + h)
    return x

@sound("ogg", True)
def generator():
    n = sec(8)      # 25 turns a second; the noise in it is cross-faded over the seam
    y = _diesel(n * 2, 25.0); m = n // 2; k = sec(.4); r = np.linspace(0, 1, k); a = y[m:m + n].copy(); a[-k:] = a[-k:] * (1 - r) + y[m - k:m] * r
    fan = .10 * _blades(n, 175, 1.0) + .16 * pnoise(n, [(60, -14), (200, 0), (700, -4), (2200, -14), (9000, -40)])
    alt = .10 * ptone(n, 300) + .06 * ptone(n, 600) + .03 * ptone(n, 900)
    return cconv(a * .9 + fan + alt, room(.6, 2.0, 3200))

@sound("ogg", True)
def rattle():
    """A blower bearing on its way out: rubs once a turn, with a loose panel answering."""
    n = sec(6); x = np.zeros(n); f = 8.2
    for i in range(int(6 * f)):
        g = rn().uniform(.45, 1.0) * (1 + .5 * np.sin(i * .41)); put(x, modes(sec(.09), [(310, .013, 1), (742, .010, .8), (1630, .007, .5), (2890, .005, .25)]), i / f + rn().uniform(-.006, .006), g, True)
        if rn().random() < .3: m = sec(.05); put(x, bp(noise(m), 1200, 5200) * adsr(m, .003, .014), i / f + .03, .35 * g, True)
    sq = ptone(n, 1380, pnoise(n, [(.5, 0), (6, -4), (30, -50), (20000, -120)]) * 24) * np.maximum(pmod(n, 5, .9) - .75, 0); return x + .20 * sq

@sound("ogg", True)
def whine():
    """One server fan that has lost its bearing."""
    n = sec(6); d = pnoise(n, [(.3, 0), (3, -8), (12, -50), (20000, -120)]) * 11; am = 1 + .45 * ptone(n, 38.5)
    return am * (ptone(n, 616, d) + .55 * ptone(n, 1232, d * 2) + .30 * ptone(n, 1848, d * 3) + .14 * ptone(n, 3080, d * 5)) + .30 * pnoise(n, [(300, -22), (1500, 0), (4000, -8), (12000, -40)])

@sound("ogg", True)
def alarm():
    """The alarm panel: a small dull sounder behind a steel plate, two short notes and a rest."""
    n = sec(1.6); x = np.zeros(n)
    for at, f in [(.02, 988), (.20, 784)]:
        m = sec(.15); t = tt(m); y = np.tanh(1.6 * np.sin(TAU * f * t)) + .22 * np.sin(TAU * 2 * f * t) + .10 * np.sin(TAU * 3.01 * f * t); put(x, y * np.minimum(1, np.minimum(t / .004, (t[-1] - t) / .03)), at, .8, True)
    return cconv(bp(x, 380, 4200), room(.32, 1.0, 4200))

# ---------------------------------------------------------------- things that happen
def _slam(size, bright=1.0):
    """Contactor armature hitting its magnet: plate, chatter, cabinet."""
    n = sec(.5); x = np.zeros(n); put(x, A._tap([(92 / size, .040, 1.6), (178 / size, .030, 1.2), (410 / size, .018, .9), (960 / size, .010, .7 * bright), (2300, .006, .45 * bright), (3900, .004, .22 * bright)], .3, .8 * bright, (900, 6000)), .002)
    for at, g in [(.017, .45), (.031, .22), (.043, .10)]: put(x, A._tap([(430 / size, .010, .7), (1250, .006, .7 * bright), (2700, .004, .4 * bright)], .06, .5 * bright), at * size ** .3, g)
    put(x, modes(sec(.45), [(143 / size, .11, .28), (227 / size, .085, .20), (365 / size, .06, .10)]), .003); return x

@sound("wav")
def relay_1(): x = np.zeros(sec(.3)); put(x, A._tap([(1700, .004, 1), (3300, .003, .6), (640, .007, .8), (290, .010, .5)], .06, .7), .002); put(x, A._tap([(2100, .003, .6), (900, .005, .4)], .04, .4), .013, .35); return plant_room(x, .18, .05)
@sound("wav")
def relay_2(): x = np.zeros(sec(.3)); put(x, A._tap([(1480, .005, 1), (2900, .003, .6), (560, .008, .8), (250, .012, .5)], .06, .7), .002); put(x, A._tap([(1900, .003, .6), (800, .005, .4)], .04, .4), .017, .3); return plant_room(x, .18, .05)
@sound("wav")
def contactor(): x = np.zeros(sec(1.0)); put(x, _slam(1.0), .01); return plant_room(x, .26, .25)

@sound("wav")
def breaker_trip():
    """Loud, dry and sudden: a spring let go."""
    x = np.zeros(sec(.8)); put(x, A._tap([(310, .022, 1.4), (820, .014, 1.2), (1900, .008, 1.0), (3600, .006, .8), (6100, .004, .4)], .2, 1.5, (1500, 10000)), .002); put(x, A._tap([(520, .012, .8), (2400, .006, .8), (4700, .004, .4)], .1, .8), .021, .5); put(x, modes(sec(.5), [(186, .09, .4), (264, .07, .25)]), .003); return plant_room(x, .24, .2)

@sound("ogg")
def power_down():
    """The mains fails: every contactor in the building lets go within a tenth of a second and the hum dies."""
    n = sec(3.2); t = tt(n); x = np.zeros(n)
    for at, s, g in [(.012, 1.9, 1.0), (.030, 1.2, .55), (.052, 1.45, .6), (.079, 1.0, .35), (.118, 1.1, .30)]: put(x, _slam(s, .7), at, g)
    b = np.exp(-t / .16) * np.sin(TAU * np.cumsum(58 - 22 * np.minimum(t / .4, 1)) / SR); x += 1.7 * b * (1 - np.exp(-t / .004))
    f = 100 * np.exp(-t / .9); ph = np.cumsum(f) / SR; x += np.exp(-t / .42) * .20 * (np.sin(TAU * ph) + .5 * np.sin(TAU * 2 * ph) + .3 * np.sin(TAU * 3 * ph))
    for at in (.31, .58, .97): put(x, A._tap([(1500, .004, .8), (620, .008, .7)], .05, .4), at, .07)      # small relays give up later
    return plant_room(x, .34, .5)

@sound("ogg")
def power_up():
    """Power returns: a contactor closes and the transformers groan as they fill."""
    n = sec(2.8); t = tt(n); x = np.zeros(n); put(x, _slam(1.5, .8), .01, 1.0); put(x, _slam(1.0, .8), .19, .45)
    g = np.exp(-t / .55) * (1 - np.exp(-t / .02)); ph = 50 * t; x += .55 * g * (np.tanh(2.2 * np.sin(TAU * ph)) + .5 * np.sin(TAU * 2 * ph) + .35 * np.sin(TAU * 4 * ph) + .2 * np.sin(TAU * 6 * ph)); return plant_room(x, .28, .6)

@sound("wav")
def flicker():
    """Lights dip: ballasts buzz, something in the ceiling ticks."""
    n = sec(.55); t = tt(n); e = np.interp(t, [0, .02, .10, .13, .24, .28, .55], [0, 1, .5, .9, .35, .5, 0]); x = e * bp(np.sign(np.sin(TAU * 100 * t)) + .4 * noise(n), 180, 3800) * .5
    for at in (.02, .13, .27): put(x, A._tap([(2300, .003, 1), (980, .005, .6)], .04, .5), at, .5)
    return A.tower_room(x, .2)

def _spin(ln, down):
    n = sec(ln); t = tt(n); k = np.exp(-t / (ln * .30)) if down else 1 - np.exp(-t / (ln * .22)); x = np.zeros(n)
    for f, g in [(236, .5), (242, .4), (471, .3), (485, .2), (700, .12), (1180, .06)]: x += g * k ** 1.3 * np.sin(TAU * np.cumsum(f * (.12 + .88 * k)) / SR + rn().uniform(0, 6))
    air = noise(n); x += 1.1 * k ** 2.2 * (bp(air, 500, 4200) * k + lp(air, 700) * (1 - k)); return x * (np.interp(t, [0, .04, ln], [0, 1, 1]) if not down else 1)
@sound("ogg")
def fan_down(): return plant_room(_spin(4.6, True), .22, .8)
@sound("ogg")
def fan_up():
    x = _spin(3.4, False); x[:] *= np.interp(tt(len(x)), [0, 2.0, 3.4], [1, 1, 0]); return plant_room(x, .22, .5)      # fades into the rack loop

@sound("wav")
def server_beep(): n = sec(.24); t = tt(n); return plant_room(np.tanh(1.4 * np.sin(TAU * 1046 * t)) * np.interp(t, [0, .004, .11, .13, .24], [0, 1, 1, 0, 0]), .16, .05)
@sound("wav")
def ups_beep(): n = sec(.7); t = tt(n); y = np.sin(TAU * 2480 * t) + .25 * np.sin(TAU * 4960 * t); return plant_room(y * np.interp(t, [0, .003, .20, .215, .31, .313, .51, .525, .7], [0, 1, 1, 0, 0, 1, 1, 0, 0]), .20, .1)

def _starter(n, t, rate):
    """Starter motor whine, dragged down each time a cylinder comes up against compression."""
    ph = np.cumsum(rate) / SR; load = .5 + .5 * np.cos(TAU * ph); f = 330 * (1 - .20 * load) * np.minimum(1, .4 + t / .25); w = TAU * np.cumsum(f) / SR
    y = (np.sin(w) + .6 * np.sin(2 * w) + .4 * np.sin(3 * w) + .25 * np.sin(5 * w)) * (.55 + .45 * load) * .4; y += .9 * lp(noise(n), 260) * load ** 3 + .35 * bp(noise(n), 500, 2600) * load ** 2; return y

@sound("ogg")
def gen_crank():
    n = sec(3.05); t = tt(n); x = np.zeros(n); put(x, _slam(.8, 1.2), .0, .9); return plant_room(x + _starter(n, t, 7.4 + .5 * np.sin(TAU * .4 * t)) * np.interp(t, [0, .05, .12, 2.98, 3.05], [0, 0, 1, 1, .6]), .26, .06)

@sound("ogg")
def gen_start():
    """It catches: a few uneven firings, then up to speed. The generator loop fades in underneath."""
    n = sec(5.2); t = tt(n); f = np.interp(t, [0, .35, 1.1, 3.0, 5.2], [5.5, 9, 14, 24, 25.0]); x = _diesel(n, f) * np.interp(t, [0, .06, .5, 1.2, 3.4, 5.2], [0, .8, 1.15, 1.0, .8, 0]); miss = lp((noise(n) > 0).astype(float), 7, 1); x *= np.where(t < .8, .45 + 1.1 * miss, 1)
    put(x, lp(noise(sec(.5)), 160) * adsr(sec(.5), .01, .10), .10, 1.8); return plant_room(x, .26, .6)

@sound("ogg")
def gen_fail():
    """Cranks, coughs twice and gives up."""
    n = sec(2.6); t = tt(n); x = _starter(n, t, np.interp(t, [0, 1.2, 1.5], [7.0, 4.5, .5])) * np.interp(t, [0, 1.15, 1.45, 2.6], [1, .8, 0, 0])
    for at, g in [(.18, .9), (.62, .7), (1.32, .35)]: put(x, lp(noise(sec(.3)), 220) * adsr(sec(.3), .006, .05), at, 2.0 * g); put(x, bp(noise(sec(.16)), 500, 2600) * adsr(sec(.16), .004, .03), at, .5 * g)
    put(x, _slam(.8, .9), 1.62, .5); return plant_room(x, .28, .4)

@sound("ogg")
def gen_stop():
    n = sec(3.6); t = tt(n); f = np.interp(t, [0, .3, 2.2, 2.6, 3.6], [25, 21, 4.5, 1, .5]); x = _diesel(n, f, .7) * np.interp(t, [0, .3, 1.6, 2.35, 2.6, 3.6], [.9, .8, .55, .35, 0, 0]); put(x, A._tap([(120, .05, 1.2), (310, .03, .8)], .3, .4), 2.55, .5); return plant_room(x, .26, .4)

@sound("wav")
def wiper():
    """One stroke on wet glass: motor, water, a little rubber, the knock at the end."""
    n = sec(1.15); t = tt(n); e = np.interp(t, [0, .06, .85, .95, 1.15], [0, 1, 1, 0, 0]); f = 86 * (1 + .12 * np.sin(np.pi * np.minimum(t / .92, 1)))
    ph = TAU * np.cumsum(f) / SR; x = e * (.30 * np.sin(ph) + .22 * np.sin(2 * ph) + .12 * np.sin(5 * ph) + .06 * np.sin(11 * ph)); x += e * np.sin(np.pi * np.minimum(t / .92, 1)) * (.40 * bp(noise(n), 700, 3000) + .16 * bp(noise(n), 3000, 9000))
    sq = np.sin(TAU * np.cumsum(690 + 130 * np.sin(TAU * 2.1 * t) + 25 * np.sin(TAU * 41 * t)) / SR); x += .10 * sq * np.interp(t, [0, .12, .30, .42, .62, .76, 1.15], [0, 0, 1, .1, .7, 0, 0]); put(x, A._tap([(170, .022, 1), (520, .010, .5)], .1, .3), .93, .45); return A.tower_room(x, .16)

@sound("wav")
def radio_static():
    """The microphone button on a dead radio: a click, a rush of nothing, a click."""
    n = sec(.85); t = tt(n); x = bp(noise(n), 420, 3300) * np.interp(t, [0, .015, .03, .40, .62, .70, .85], [0, .1, 1, .8, .45, 0, 0]) * (1 + .35 * np.sin(TAU * 7 * t + np.sin(TAU * 3 * t)))
    for _ in range(16): m = sec(.005); put(x, noise(m) * np.exp(-tt(m) / .0009), rn().uniform(.04, .6), rn().uniform(1, 3))
    put(x, modes(sec(.03), [(1100, .003, 1), (2400, .002, .6)]), .002, 2.0); put(x, modes(sec(.03), [(760, .004, 1), (1900, .002, .5)]), .70, 1.6); return fade(np.tanh(x * .6), .0005, .04)

# ---------------------------------------------------------------- output
Q = {"alarm": 3, "transformer": 3}
def write(name, x, ext, loop):
    x = np.asarray(x, float); x = x - x.mean()
    if loop: x = pfilter(x, [(8, -60), (22, -3), (30, 0), (20000, 0)])
    x = norm(x) * PEAK; path = os.path.join(OUT, "sys_" + name + "." + ext)
    if ext == "wav": A.wavfile.write(path, SR, np.round(x * 32767).astype(np.int16)); return path
    with tempfile.TemporaryDirectory() as d:
        g = 1.0; best = None; w = os.path.join(d, "x.wav")
        for i in range(6):
            A.wavfile.write(w, SR, (x * g).astype(np.float32)); subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", str(Q.get(name, 4)), "-map_metadata", "-1", path], check=True)
            pk = np.max(np.abs(A.decode(path))); off = abs(20 * np.log10(pk / PEAK))
            if best is None or off < best[0]: best = (off, open(path, "rb").read())
            if off < .15: break
            g *= PEAK / pk
        open(path, "wb").write(best[1])
    return path

def check():
    bad = 0; total = 0
    for name, (f, ext, loop) in S.items():
        path = os.path.join(OUT, "sys_" + name + "." + ext)
        if not os.path.exists(path): print("MISSING", name); bad += 1; continue
        total += os.path.getsize(path); y = A.decode(path); pk = 20 * np.log10(np.max(np.abs(y))); rms = 20 * np.log10(np.sqrt(np.mean(y ** 2))); ok = abs(pk + 3) < .4 and y.shape[1] == 1; msg = "%-14s %5.2fs peak %5.1f rms %6.1f %4d kB" % (name, len(y) / SR, pk, rms, os.path.getsize(path) // 1024)
        if loop: a, b = A.seam(y); msg += "  seam x%.2f slope x%.2f" % (a, b); ok = ok and a < 1.3 and b < 1.5
        print(("ok   " if ok else "BAD  ") + msg); bad += not ok
    print("total %.2f MB, %d problems" % (total / 1e6, bad)); return bad == 0

def main():
    args = sys.argv[1:]
    if args == ["--check"]: sys.exit(0 if check() else 1)
    for name, (f, ext, loop) in S.items():
        if args and name not in args: continue
        A.rng = np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919 % 2 ** 31); write(name, f(), ext, loop)
    sys.exit(0 if check() else 1)
if __name__ == "__main__": main()
