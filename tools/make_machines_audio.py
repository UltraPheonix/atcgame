#!/usr/bin/env python3
"""The noises of the server hall and the plant hall -> assets/machines/audio/*.ogg|wav (made from nothing, no samples).
   python3 tools/make_machines_audio.py [name ...]      Workshop: tools/make_system_audio.py. Who plays them: systems/machines/fx.gd."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import make_system_audio as M
import make_audio as A
from make_audio import SR, TAU, sec, tt, pnoise, pmod, ptone, cconv, bp, lp, hp, noise, adsr, modes, put, room, wet, fade
S = {}
def sound(ext, loop=False):
    def deco(f): S[f.__name__.rstrip("_")] = (f, ext, loop); return f
    return deco
HALL = None
def hall(x, mix=.38, tail=.3):
    """The plant hall: hard walls, five metres high."""
    global HALL
    if HALL is None: HALL = room(1.5, 3.2, 4200)
    return fade(wet(x, HALL, mix), .0004, tail)
def _tap(*a): return A._tap(*a)

@sound("ogg", True)
def pumps():
    """A water pump: motor at 24 turns a second, the vanes, and water rushing through a pipe."""
    n = sec(8); x = .55 * pnoise(n, [(60, -14), (180, -3), (420, 0), (1100, -5), (2600, -13), (6000, -28), (14000, -50)]) * pmod(n, .8, .10)
    for f, g in [(24, .34), (48, .26), (100, .50), (144, .34), (200, .22), (288, .12), (432, .07)]: x += g * ptone(n, f) * pmod(n, .5, .08)
    return cconv(x, room(.9, 2.4, 3600))

@sound("ogg", True)
def chiller():
    """A big refrigerator: screw compressor and two slow fans."""
    n = sec(12); x = .75 * pnoise(n, [(25, -12), (60, -2), (120, 0), (300, -5), (800, -12), (2000, -22), (6000, -40)]) * pmod(n, .3, .08); lump = 1 + .20 * ptone(n, 11.5)
    x += lump * (.60 * ptone(n, 49.25) + .50 * ptone(n, 98.5) + .30 * ptone(n, 197) + .24 * ptone(n, 295.5) + .10 * ptone(n, 591)); x += M._blades(n, 96, .20) + M._blades(n, 192, .08)
    return cconv(x, room(.9, 2.4, 3000))

@sound("ogg", True)
def hall_air():
    """The server hall: a few hundred fans and the air under the floor."""
    n = sec(14); x = pnoise(n, [(50, -16), (130, -4), (300, 0), (800, -2), (1800, -5), (4000, -13), (9000, -28), (16000, -46)]) * pmod(n, .3, .05)
    for f, g in [(186, .16), (191, .13), (228, .12), (233.5, .11), (372, .09), (461, .10), (468, .08), (702, .05), (1150, .03), (2310, .014)]: x += M._blades(n, f, g * 1.3)
    return cconv(x, room(.6, 2.2, 5000))

@sound("wav")
def valve():
    n = sec(.9); x = np.zeros(n); m = sec(.42); t = tt(m); sq = np.sin(TAU * np.cumsum(520 + 160 * np.sin(t * 13)) / SR) * np.sin(np.pi * t / .42) ** 2
    put(x, .16 * bp(sq + .5 * noise(m) * np.sin(np.pi * t / .42), 300, 3000), .02); put(x, modes(sec(.4), [(410, .05, 1), (960, .03, .7), (1830, .018, .4), (3100, .008, .2)]), .43, .8); put(x, _tap([(700, .010, 1), (2300, .004, .5)], .08, .6), .43, .6); return hall(x, .3)

@sound("ogg")
def motor_start():
    """Contactor, then a motor runs up."""
    n = sec(3.0); t = tt(n); x = np.zeros(n); put(x, M._slam(1.0), .01, .9); r = np.clip((t - .03) / .9, 0, 1); f = 24 * (1 - (1 - r) ** 2.2); ph = np.cumsum(f) / SR; e = np.clip((t - .03) / .08, 0, 1) * np.clip((3.0 - t) / 1.2, 0, 1)
    x += e * (.30 * np.sin(TAU * 2 * ph) + .22 * np.sin(TAU * 6 * ph) + .13 * np.sin(TAU * 12 * ph) + (.34 * np.exp(-t / .35) + .10) * np.sin(TAU * 100 * t) + .20 * lp(noise(n), 900) / .2 * r); return hall(x, .34)

@sound("ogg")
def motor_stop():
    n = sec(2.6); t = tt(n); x = np.zeros(n); put(x, M._slam(.9, .8), .01, .7); f = 24 * np.exp(-t / .8); ph = np.cumsum(f) / SR; e = np.exp(-t / .75)
    x += e * (.28 * np.sin(TAU * 2 * ph) + .20 * np.sin(TAU * 6 * ph) + .10 * np.sin(TAU * 12 * ph) + .16 * lp(noise(n), 700) / .2); return hall(x, .34)

@sound("wav")
def buzzer(): n = sec(.45); t = tt(n); x = np.tanh(3 * np.sin(TAU * 100 * t)) * .5 + .3 * bp(np.sign(np.sin(TAU * 100 * t)), 900, 3200); return wet(x * np.minimum(1, np.minimum(t / .004, np.maximum(0, (.33 - t) / .02)).clip(0, 1)), room(.35, 1, 4500), .2)

@sound("ogg")
def hiss():
    n = sec(2.4); t = tt(n); e = np.minimum(1, t / .03) * np.where(t < 1.3, 1, np.exp(-(t - 1.3) / .22)); x = .8 * bp(noise(n), 1500, 9000) * e * (1 + .15 * lp(noise(n), 12) / .04); return hall(x, .22)

@sound("ogg")
def gas():
    """Five bottles open at once: a bang and a roar that slowly runs out."""
    n = sec(9.0); t = tt(n); x = np.zeros(n); put(x, M._slam(1.7), .01, 1.0); e = np.minimum(1, t / .10) * np.exp(-t / 3.4)
    x += e * (.9 * bp(noise(n), 250, 2600) + .55 * bp(noise(n), 2500, 9000) + .35 * lp(noise(n), 160) / .1); return hall(x, .3, .8)

@sound("wav")
def drip():
    n = sec(.7); x = np.zeros(n)
    for at, f, g in [(.01, 900, 1.0), (.13, 1240, .30)]: m = sec(.09); t = tt(m); put(x, np.sin(TAU * np.cumsum(f * (1 + 2.6 * t / .09)) / SR) * np.exp(-t / .020), at, g)
    return hall(x, .45, .2)

@sound("ogg")
def hum():
    n = sec(2.6); t = tt(n); e = np.minimum(1, t / .15) * np.minimum(1, (2.6 - t) / .5); x = sum(g * np.sin(TAU * 100 * h * t) for h, g in [(1, 1), (2, .5), (3, .4), (5, .15)]) * e; return wet(.7 * x, room(.5, 1.4, 3000), .2)

@sound("wav")
def plug(): n = sec(.4); x = np.zeros(n); put(x, _tap([(1250, .007, 1), (2700, .004, .7), (520, .010, .7)], .07, .6), .005, .8); put(x, _tap([(1700, .006, 1), (3600, .003, .6), (780, .008, .6)], .07, .7), .085, 1.0); return wet(x, room(.35, 1.1, 5200), .18)

@sound("ogg")
def static(): n = sec(1.6); t = tt(n); e = np.minimum(1, t / .01) * np.minimum(1, (1.6 - t) / .05); return bp(np.tanh(2 * noise(n) * (1 + .8 * lp(noise(n), 9) / .03)), 380, 3400) * e

def main():
    M.OUT = os.path.join(os.path.dirname(A.OUT), "machines", "audio"); os.makedirs(M.OUT, exist_ok=True)
    for name, (f, ext, loop) in S.items():
        if sys.argv[1:] and name not in sys.argv[1:]: continue
        A.rng = np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) * 104729 % 2 ** 31); path = M.write(name, f(), ext, loop); q = os.path.join(M.OUT, name + "." + ext)
        if path != q and os.path.exists(path): os.replace(path, q)
        y = A.decode(q); msg = "%-12s %5.1f s  peak %5.1f dB  rms %5.1f dB  %4d kB" % (name, len(y) / SR, 20 * np.log10(np.max(np.abs(y))), 20 * np.log10(np.sqrt(np.mean(y ** 2))), os.path.getsize(q) // 1024)
        if loop: a, b = A.seam(y); msg += "  seam x%.2f slope x%.2f" % (a, b)
        print(msg)
if __name__ == "__main__": main()
