#!/usr/bin/env python3
"""Synthesises every sound in Halden Tower into assets/audio/ (numpy + scipy + ffmpeg, no samples, no downloads).

    python3 tools/make_audio.py [name ...]     make all sounds, or only the named ones
    python3 tools/make_audio.py --check        verify peaks, loop seams and folder size of what is on disk

Loops are periodic by construction: noise is shaped in the frequency domain, tones have whole numbers of cycles, events
and reverberation wrap around the end. Peaks are at -3 dBFS after encoding. The catalogue is audio/sounds.gd.
The spoken words of the runway alarm come from espeak-ng (a machine voice, as on the real equipment).
"""
import os, re, subprocess, sys, tempfile
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
PEAK = 10 ** (-3 / 20)
TAU = 2 * np.pi
rng = np.random.default_rng(1)

# ---------------------------------------------------------------- building blocks
def db(x): return 10 ** (x / 20)
def sec(s): return int(round(s * SR))
def tt(n): return np.arange(n) / SR

def curve(n, pts):
    """Magnitude response over rfft bins from [(Hz, dB), ...], interpolated on a log-frequency axis."""
    f = np.fft.rfftfreq(n, 1 / SR); f[0] = f[1]
    x = np.log([p[0] for p in pts]); y = [p[1] for p in pts]
    m = 10 ** (np.interp(np.log(f), x, y) / 20); m[0] = 0
    return m

def pnoise(n, pts):
    """Noise with the given spectrum that repeats seamlessly after n samples, unit RMS."""
    k = n // 2 + 1
    s = curve(n, pts) * np.exp(1j * rng.uniform(0, TAU, k)) * np.sqrt(rng.exponential(1.0, k))
    x = np.fft.irfft(s, n)
    return x / np.sqrt(np.mean(x ** 2))

def pfilter(x, pts):
    """Circular filtering: keeps loops seamless."""
    return np.fft.irfft(np.fft.rfft(x) * curve(len(x), pts), len(x))

def pmod(n, fmax, depth):
    """Slow periodic random gain around 1 (depth 0..1)."""
    k = max(2, int(fmax * n / SR)); s = np.zeros(n // 2 + 1, complex)
    s[1:k + 1] = rng.normal(size=k) + 1j * rng.normal(size=k)
    x = np.fft.irfft(s, n); x /= np.max(np.abs(x)) + 1e-9
    return 1 + depth * x

def ptone(n, f, fm=None, phase=None):
    """Sine with a whole number of cycles in n samples; fm = zero-mean periodic frequency deviation in Hz."""
    f = max(1, round(f * n / SR)) * SR / n
    p = TAU * f * tt(n) + (rng.uniform(0, TAU) if phase is None else phase)
    if fm is not None: p = p + TAU * np.cumsum(fm - np.mean(fm)) / SR
    return np.sin(p)

def cconv(x, ir):
    """Circular convolution, for reverberation inside loops."""
    n = len(x); h = np.zeros(n)
    for i in range(0, len(ir), n):
        s = ir[i:i + n]; h[:len(s)] += s
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h), n)

def bp(x, lo, hi, order=2): return signal.sosfilt(signal.butter(order, [lo, hi], "band", fs=SR, output="sos"), x)
def lp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, "low", fs=SR, output="sos"), x)
def hp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, "high", fs=SR, output="sos"), x)
def noise(n): return rng.normal(size=n)
def adsr(n, a, d): return (1 - np.exp(-tt(n) / a)) * np.exp(-tt(n) / d)

def modes(n, ms):
    """Struck object: [(Hz, decay s, gain)]."""
    t = tt(n); x = np.zeros(n)
    for f, d, g in ms: x += g * np.exp(-t / d) * np.sin(TAU * f * t + rng.uniform(0, 0.6))
    return x

def ring(x):
    """Lets a truncated decay die out instead of clicking."""
    n = len(x); k = n // 3; w = np.ones(n); w[-k:] = 0.5 + 0.5 * np.cos(np.pi * np.arange(k) / k); return x * w

def put(x, y, at, g=1.0, wrap=False):
    i = max(0, int(at * SR)) if not wrap else int(at * SR)
    if wrap:
        idx = (i + np.arange(len(y))) % len(x); np.add.at(x, idx, y * g); return
    m = min(len(y), len(x) - i)
    if m > 0: x[i:i + m] += y[:m] * g

def room(t60, size=1.0, bright=6000.0, pre=0.004):
    """Small synthetic room impulse response: early reflections, then a decaying diffuse tail that darkens."""
    n = sec(t60 * 1.2); h = np.zeros(n); h[0] = 1.0
    for _ in range(14):
        d = pre + rng.exponential(0.008 * size); i = sec(d)
        if i < n: h[i] += rng.choice([-1, 1]) * 0.45 * np.exp(-d * 40 / size)
    tail = noise(n) * np.exp(-6.9 * tt(n) / t60); tail = lp(tail, bright, 1); tail[:sec(pre)] = 0
    dark = lp(tail, bright / 5, 1); w = np.linspace(0, 1, n)
    return h + 0.11 * (tail * (1 - w) + dark * w * 1.6)

def wet(x, ir, mix=0.35):
    y = signal.fftconvolve(x, ir)
    y[:len(x)] = y[:len(x)] * mix + x * (1 - mix); y[len(x):] *= mix
    return y

def fade(x, a=0.002, b=0.02):
    x = np.array(x, float); na, nb = sec(a), sec(b)
    ramp = lambda k: 0.5 - 0.5 * np.cos(np.pi * np.arange(k) / max(k, 1))
    if x.ndim == 2: x[:na] *= ramp(na)[:, None]; x[-nb:] *= ramp(nb)[::-1][:, None]
    else: x[:na] *= ramp(na); x[-nb:] *= ramp(nb)[::-1]
    return x

def soft(x, d=1.0): return np.tanh(x * d) / np.tanh(d)
def norm(x): return x / (np.max(np.abs(x)) + 1e-12)
def stereo(l, r): return np.stack([l, r], 1)

SOUNDS = {}
def sound(ext, loop=False):
    def deco(f): SOUNDS[f.__name__.rstrip("_")] = (f, ext, loop); return f
    return deco

# ---------------------------------------------------------------- engines
def _fan(n, bpf, shaft, width, count, tilt):
    """Fan tone with weak side tones at shaft order: the audible 'whine' of a high-bypass engine."""
    drift = pnoise(n, [(0.1, 0), (3, -6), (8, -60), (20000, -120)])
    x = np.zeros(n)
    for h in range(1, count + 1):
        for k, g in [(0, 1.0), (-1, 0.22), (1, 0.22), (-2, 0.1), (2, 0.1)]:
            x += g * tilt ** (h - 1) * ptone(n, h * bpf + k * shaft, drift * width * h) * pmod(n, 5, 0.35)
    return x

@sound("ogg", True)
def jet_idle():
    n = sec(9)
    low = pnoise(n, [(20, -30), (60, -6), (160, 0), (500, -7), (1500, -15), (5000, -26), (16000, -48)])
    hiss = pnoise(n, [(300, -40), (1200, -12), (2600, 0), (5200, -4), (9000, -16), (18000, -40)])
    x = 0.55 * low * pmod(n, 2.5, 0.18) + 0.16 * hiss * pmod(n, 4, 0.12)
    x += 0.16 * _fan(n, 1180, 49, 2.2, 3, 0.55)            # fan
    x += 0.035 * _fan(n, 6350, 118, 6.0, 1, 0.5)           # core compressor, far up
    x += 0.10 * ptone(n, 49, pmod(n, 2, 0.2) - 1) + 0.05 * ptone(n, 98)
    return x

@sound("ogg", True)
def jet_taxi():
    n = sec(9)
    low = pnoise(n, [(20, -26), (55, -4), (130, 0), (450, -4), (1400, -12), (5000, -25), (16000, -48)])
    hiss = pnoise(n, [(400, -36), (1500, -10), (3000, 0), (6000, -5), (10000, -18), (18000, -44)])
    x = 0.65 * low * pmod(n, 3, 0.22) + 0.17 * hiss * pmod(n, 5, 0.15)
    return x + 0.15 * _fan(n, 1540, 62, 3.0, 3, 0.5) + 0.03 * _fan(n, 7100, 131, 8.0, 1, 0.5) + 0.10 * ptone(n, 62)

@sound("ogg", True)
def jet_takeoff():
    n = sec(10)
    roar = pnoise(n, [(18, -22), (45, -3), (110, 0), (260, -2), (700, -8), (1800, -16), (5000, -28), (16000, -52)])
    # jet noise crackles: sharp compressions, soft expansions
    crackle = np.maximum(roar - 0.9, 0) ** 1.6; crackle = pfilter(crackle, [(30, -20), (400, 0), (2500, 0), (7000, -14), (16000, -40)])
    x = roar * pmod(n, 3.5, 0.28) + 0.55 * crackle / np.std(crackle) * pmod(n, 6, 0.4) * 0.5
    x += 0.10 * pnoise(n, [(500, -30), (2000, -3), (4000, 0), (8000, -10), (16000, -36)])
    shaft = 84.0; buzz = np.zeros(n); wob = pnoise(n, [(0.1, 0), (2, -4), (6, -60), (20000, -120)])
    for k in range(3, 34): # buzz-saw tones at every shaft order, uneven like real blades
        buzz += rng.uniform(0.2, 1.0) * np.exp(-((k - 11) / 10.0) ** 2) * ptone(n, k * shaft, wob * 0.25 * k) * pmod(n, 3, 0.4)
    return soft((x + 0.12 * buzz) * 0.30, 1.4)

@sound("ogg", True)
def jet_flyby():
    n = sec(10)
    air = pnoise(n, [(20, -34), (70, -8), (180, -1), (420, 0), (1000, -5), (2500, -13), (6000, -26), (16000, -50)])
    x = 0.9 * air * pmod(n, 1.6, 0.25) + 0.13 * _fan(n, 2150, 71, 4.0, 2, 0.4) * pmod(n, 1.2, 0.4)
    return x + 0.35 * pnoise(n, [(25, -10), (60, 0), (120, -6), (300, -30), (20000, -90)]) * pmod(n, 2, 0.4)

@sound("ogg", True)
def reverse_thrust():
    n = sec(8)
    x = pnoise(n, [(20, -16), (60, 0), (150, 1), (420, 0), (900, -5), (2200, -13), (6000, -25), (16000, -50)])
    flutter = 1 + 0.35 * pnoise(n, [(3, -20), (9, 0), (17, 0), (30, -30), (20000, -120)]) * 0.5
    x = x * flutter * pmod(n, 4, 0.3)
    x += 0.10 * _fan(n, 1720, 74, 5.0, 2, 0.6)
    return soft(x * 0.30, 1.5)

@sound("ogg", True)
def turboprop():
    n = sec(9); x = np.zeros(n)
    for bpf, g in [(119.0, 1.0), (119.56, 0.34)]:          # two propellers, almost in step: the far one is quieter
        wob = pnoise(n, [(0.1, 0), (1.5, -4), (5, -60), (20000, -120)]) * 0.10
        ph = rng.uniform(0, TAU, 16)
        for h in range(1, 15): x += g * h ** -1.15 * (1.0 if h > 1 else 1.3) * ptone(n, h * bpf, wob * h, ph[h]) * pmod(n, 3, 0.15)
    x *= 0.5
    x += 0.35 * pnoise(n, [(30, -20), (120, 0), (400, -4), (1400, -10), (4000, -20), (14000, -44)]) * pmod(n, 5, 0.25)
    chop = 1 + 0.5 * np.sin(TAU * round(119 * n / SR) / n * np.arange(n))
    x += 0.10 * pnoise(n, [(500, -20), (1800, 0), (4200, -4), (9000, -22), (16000, -44)]) * chop
    return x + 0.05 * _fan(n, 3050, 160, 5.0, 2, 0.5)

@sound("ogg", True)
def piston():
    # four cylinders, 2400 rpm: 80 firings a second, each a pressure pulse through the exhaust, plus a two-blade propeller
    n = sec(6); k = 480; per = n / k; x = np.zeros(n)
    pulse_n = sec(0.030); t = tt(pulse_n)
    cyl = [1.0, 0.86, 1.08, 0.93]
    base = np.exp(-t / 0.0028) - 0.6 * np.exp(-((t - 0.006) / 0.0022) ** 2)
    for i in range(k):
        y = base * np.sin(TAU * rng.normal(118, 2.5) * t + 0.4) * cyl[i % 4] * rng.normal(1, 0.06)
        idx = (int(i * per + rng.normal(0, 5)) + np.arange(pulse_n)) % n; np.add.at(x, idx, y)
    x = pfilter(x / np.std(x), [(30, -30), (75, -2), (160, 1), (240, -4), (420, 1), (700, -6), (1500, -10), (4000, -24), (15000, -50)])
    x = x / np.std(x)
    prop = sum(h ** -1.3 * ptone(n, 80 * h, None) for h in range(1, 9))
    valve = pnoise(n, [(800, -20), (2500, 0), (5000, -3), (11000, -24), (18000, -50)]) * (1 + 0.8 * np.sign(np.sin(TAU * 240 * n // SR / n * np.arange(n))))
    return x + 0.35 * prop + 0.07 * valve + 0.22 * pnoise(n, [(40, -20), (150, 0), (600, -5), (2500, -18), (12000, -50)])

# ---------------------------------------------------------------- airfield events
def _touchdown(seed_pitch, gap):
    n = sec(1.6); x = np.zeros(n)
    for at, g, f in [(0.02, 1.0, 1.0), (0.02 + gap, 0.8, 1.07), (0.30 + gap, 0.28, 0.8)]:
        m = sec(rng.uniform(0.20, 0.34)); t = tt(m); f0 = 830 * seed_pitch * f
        # rubber slipping on concrete: stick-slip tone that falls as the wheel spins up, with a lot of noise in it
        fr = f0 * (1 - 0.28 * t / t[-1]) * (1 + 0.035 * lp(noise(m), 90, 1) / 0.06)
        ph = np.cumsum(TAU * fr / SR); y = np.sin(ph) + 0.55 * np.sin(2.01 * ph) + 0.3 * np.sin(3.02 * ph) + 0.2 * np.sin(4.05 * ph)
        y = y * (0.55 + 0.45 * lp(np.abs(noise(m)), 160, 1)) + 1.1 * bp(noise(m), 900, 4200)
        put(x, y * adsr(m, 0.006, 0.085), at, 0.5 * g)
        th = sec(0.5); put(x, np.sin(TAU * 46 * tt(th) * (1 - 0.3 * tt(th))) * adsr(th, 0.004, 0.09), at, 0.9 * g)
        put(x, lp(noise(th), 260) * adsr(th, 0.004, 0.10), at, 2.2 * g)
    m = sec(1.5); roll = bp(noise(m), 90, 700) * (1 - np.exp(-tt(m) / 0.05)) * np.exp(-tt(m) / 0.5); put(x, roll, 0.05, 0.5)
    return fade(wet(x, room(0.9, 6, 3000, 0.02), 0.2), 0.001, 0.4)

@sound("wav")
def touchdown_1(): return _touchdown(1.0, 0.055)
@sound("wav")
def touchdown_2(): return _touchdown(0.9, 0.09)
@sound("wav")
def touchdown_3(): return _touchdown(1.14, 0.035)

def _thunder(dist, length, strikes):
    """Sums the pressure waves of a crooked lightning channel: near parts crack, far parts rumble."""
    n = sec(length); x = np.zeros(n); near = dist
    for s in range(strikes):
        p = np.array([0.0, 0.0, 0.0]); d = np.array([rng.normal(0, .3), rng.normal(0, .3), 1.0]); seg = 900
        t0 = rng.uniform(0, 0.35) * s
        ends = np.zeros((seg, 3))
        for i in range(seg):
            d = d + rng.normal(0, 0.55, 3); d[2] = abs(d[2]) * 0.8 + 0.12; d /= np.linalg.norm(d)
            if i > 380: d[0] += 0.75; d /= np.linalg.norm(d)  # runs along the cloud base after the climb
            p = p + d * 9.0; ends[i] = p
        r = np.sqrt((ends[:, 0] + dist) ** 2 + ends[:, 1] ** 2 + ends[:, 2] ** 2); r0 = r.min(); near = min(near, r0)
        for i in range(seg):
            at = int((r[i] - r0) / 343 * SR + (t0 + 0.02) * SR)
            if at >= n - 4: continue
            x[at] += rng.uniform(0.4, 1.0) * (r0 / r[i]) ** 1.2 * rng.choice([1, 1, -1])
    m = sec(0.08); t = tt(m); w = 0.0045 * (1 + dist / 2500)
    nw = (1 - t / w) * np.exp(-t / w)                       # softened N-wave
    x = signal.fftconvolve(x, nw)[:n]
    # air eats the treble; later arrivals travelled further
    a = lp(x, float(np.interp(dist, [300, 1200, 4000], [5200, 1400, 380])), 1); b = lp(x, float(np.interp(dist, [300, 1200, 4000], [700, 320, 150])), 2)
    late = np.clip(tt(n) / 3.0, 0, 1); x = a * (1 - late) + b * late * 1.7
    tail = noise(sec(5)) * np.exp(-tt(sec(5)) / 1.3); tail = lp(tail, 170, 2); tail /= np.sqrt(np.sum(tail ** 2))
    roll = signal.fftconvolve(x, tail)[:n]; gust = np.interp(tt(n), np.arange(0, length + .35, .35), rng.uniform(.25, 1.0, len(np.arange(0, length + .35, .35))) ** 1.5)
    x = x / (np.max(np.abs(x)) + 1e-9) + .55 * roll / np.max(np.abs(roll)) * gust
    x = hp(x, 24); env = np.exp(-np.maximum(tt(n) - length * 0.45, 0) / (length * 0.16))
    return fade(soft(norm(x * env), 2.2), 0.002, 1.5)

@sound("ogg")
def thunder_1(): return _thunder(450, 10, 2)
@sound("ogg")
def thunder_2(): return _thunder(1500, 12, 2)
@sound("ogg")
def thunder_3(): return _thunder(4200, 14, 3)

@sound("ogg")
def crash_boom():
    n = sec(6); t = tt(n)
    x = 2.2 * lp(noise(n), 130) * adsr(n, 0.004, 0.55) * 4 + 1.0 * np.sin(TAU * 38 * t * np.exp(-t * 0.35)) * adsr(n, 0.003, 0.5)
    x += 1.3 * bp(noise(n), 200, 2400) * adsr(n, 0.002, 0.22)
    for _ in range(70): # debris
        m = sec(0.3); f = rng.uniform(300, 3800); y = modes(m, [(f, rng.uniform(.01, .07), 1), (f * 1.53, .03, .6), (f * 2.4, .02, .4)])
        put(x, y, 0.12 + rng.exponential(0.7), rng.uniform(0.02, 0.22))
    x += 0.5 * lp(noise(n), 420) * np.clip(t / 0.8, 0, 1) * np.exp(-t / 1.6)
    return fade(soft(norm(wet(x, room(2.2, 10, 2200, 0.03), 0.35)), 2.0), 0.001, 1.8)

@sound("ogg", True)
def siren():
    # electronic wail through a horn loudspeaker, two cycles of 4 s
    n = sec(8); t = tt(n); u = (t / 4.0) % 1.0
    sweep = np.where(u < 0.42, u / 0.42, 1 - (u - 0.42) / 0.58); sweep = 0.5 - 0.5 * np.cos(np.pi * sweep)
    f = 620 * (1480 / 620) ** sweep; f *= round(np.sum(f) / SR) / (np.sum(f) / SR)
    ph = TAU * np.cumsum(f) / SR
    x = sum(g * np.sin(h * ph + p) for h, g, p in [(1, 1, 0), (2, .35, .4), (3, .5, 1.1), (4, .16, .2), (5, .26, .7), (7, .12, 0)])
    x = pfilter(x, [(100, -50), (450, -8), (900, 0), (2600, 2), (4500, -8), (9000, -34), (20000, -70)])
    return cconv(x, room(1.4, 9, 2600, 0.03)) + 0.03 * pnoise(n, [(40, 0), (200, -4), (900, -20), (12000, -60)])

# ---------------------------------------------------------------- weather
def _wind(n, whistle):
    x = 0.8 * pnoise(n, [(20, -10), (60, 0), (160, -3), (420, -12), (1200, -26), (6000, -56)]) * pmod(n, 0.35, 0.65)
    for f, g in [(210, .5), (330, .42), (520, .30), (760, .22), (1130, .13)]:
        w = pnoise(n, [(f / 2.2, -60), (f / 1.12, -8), (f, 0), (f * 1.12, -8), (f * 2.2, -60)])
        x += g * w * np.maximum(pmod(n, 0.5, 1.1), 0) ** 1.8 * whistle
    return x

@sound("ogg", True)
def wind_glass():
    n = sec(20); c = _wind(n, 1.0); rattle = pnoise(n, [(40, -8), (75, 0), (120, -14), (400, -60)]) * np.maximum(pmod(n, 0.6, 1.2) - 0.7, 0)
    return stereo(c * .6 + _wind(n, .9) * .6 + .5 * rattle, c * .6 + _wind(n, .9) * .6 + .5 * rattle)

@sound("ogg", True)
def wind_outside():
    n = sec(20)
    def one():
        return pnoise(n, [(15, -2), (40, 0), (120, -5), (350, -12), (1000, -19), (3500, -30), (12000, -52)]) * pmod(n, 0.45, 0.6) + 0.35 * pnoise(n, [(200, -30), (700, -4), (1600, 0), (3800, -9), (12000, -38)]) * np.maximum(pmod(n, 0.4, 1.0), 0) ** 1.6
    c = one(); return stereo(c * .5 + one() * .7, c * .5 + one() * .7)

def _rain(n, rate, hiss, big):
    out = []
    kern = []
    for k in range(18): # drops of different size on a glass pane
        m = sec(0.05); s = rng.uniform(0, 1); f = 5200 - 3300 * s; ms = [(f, .0025 + .003 * s, 1), (f * 1.7, .0018, .5), (rng.uniform(320, 2000), .004 + .003 * s, .22 + .4 * big * s), (rng.uniform(180, 900), .004, .16)]
        kern.append(modes(m, ms) + .5 * hp(noise(m), 2500) * np.exp(-tt(m) / .0012))
    common = [(rng.integers(0, n), rng.integers(0, 18), min(rng.pareto(2.2) + .15, 5.0), rng.uniform(0.1, 0.9)) for _ in range(int(rate * n / SR))]
    imp = np.zeros((18, 2, n))
    for at, k, g, pan in common: imp[k, 0, at] += g * np.sqrt(1 - pan); imp[k, 1, at] += g * np.sqrt(pan)
    for c in range(2):
        x = sum(cconv(imp[k, c], kern[k]) for k in range(18))
        x = x / np.std(x) * .8 + hiss * pnoise(n, [(150, -30), (600, -12), (2200, -2), (5500, 0), (10000, -6), (18000, -24)]) * pmod(n, 0.6, 0.25)
        out.append(x)
    return out

@sound("ogg", True)
def rain_light():
    n = sec(14); l, r = _rain(n, 85, 0.16, 0.2); return stereo(np.tanh(l * .5), np.tanh(r * .5))

@sound("ogg", True)
def rain_heavy():
    n = sec(14); l, r = _rain(n, 1500, 0.9, 0.7); low = pnoise(n, [(40, -14), (120, 0), (320, -3), (900, -14), (4000, -40)]) * pmod(n, 0.7, 0.45)
    # water running down the pane and off the roof edge
    g = np.zeros(n)
    for _ in range(220):
        m = sec(rng.uniform(.02, .06)); f = rng.uniform(350, 1100); t = tt(m); put(g, np.sin(TAU * (f * t + f * 4 * t * t)) * np.sin(np.pi * t / t[-1]) ** 2, rng.uniform(0, n / SR), rng.uniform(.1, .5), True)
    return stereo(np.tanh((l + .55 * low + .5 * g) * .5), np.tanh((r + .55 * low + .5 * g) * .5))

# ---------------------------------------------------------------- rooms
def _fans(n, parts):
    x = np.zeros(n)
    for f, g in parts: x += g * ptone(n, f, pnoise(n, [(0.1, 0), (1, -6), (3, -60), (20000, -120)]) * f * 0.0009) * pmod(n, 1.2, 0.2)
    return x

@sound("ogg", True)
def room_tower():
    n = sec(24); ch = []
    air = pnoise(n, [(25, -14), (60, -2), (110, 0), (240, -7), (600, -15), (1600, -25), (5000, -40), (15000, -62)])
    tones = _fans(n, [(59.9, .10), (119.8, .10), (239.6, .03), (418, .018), (836, .010), (1254, .005)])
    for c in range(2):
        x = .6 * air + .7 * pnoise(n, [(25, -14), (70, 0), (220, -6), (700, -15), (2200, -26), (7000, -44), (16000, -66)]) * pmod(n, 0.25, 0.12) + tones
        x += 0.05 * pnoise(n, [(900, -30), (2600, 0), (4200, -4), (9000, -26), (16000, -50)])
        ch.append(x)
    ir = room(0.35, 1.2, 4500)
    for at, g in [(3.1, .10), (9.7, .06), (15.2, .12), (15.31, .07), (21.0, .05)]: # relays and a settling chair somewhere
        m = sec(.06); y = signal.fftconvolve(modes(m, [(rng.uniform(1500, 3200), .004, 1), (rng.uniform(500, 900), .008, .8)]), ir)
        put(ch[0], y, at, g, True); put(ch[1], y, at, g * .7, True)
    return stereo(*ch)

@sound("ogg", True)
def room_radar():
    n = sec(24); ch = []
    tones = _fans(n, [(60, .16), (120, .20), (180, .06), (240, .08), (360, .035), (312, .05), (624, .025), (936, .010), (505, .02), (2020, .004)])
    air = pnoise(n, [(25, -12), (60, 0), (150, -2), (350, -8), (900, -16), (2500, -27), (8000, -46), (16000, -66)])
    for c in range(2): ch.append(.7 * air + .6 * pnoise(n, [(30, -10), (90, 0), (300, -5), (1000, -14), (3500, -28), (12000, -56)]) * pmod(n, 0.3, 0.1) + tones + .06 * pnoise(n, [(1200, -26), (3200, 0), (6200, -6), (14000, -34)]))
    return stereo(*ch)

@sound("ogg", True)
def apron():
    n = sec(28); ch = []
    far = pnoise(n, [(25, -8), (70, 0), (180, -4), (450, -12), (1200, -24), (4000, -44), (14000, -70)]) * pmod(n, 0.3, 0.35)
    apu = pfilter(_fan(n, 1010, 60, 1.5, 2, .4), [(20, -30), (500, 0), (1500, -6), (4000, -30), (20000, -80)])
    ir = room(1.6, 10, 2000, 0.03)
    ev = np.zeros(n)
    for k in range(9): # a reversing vehicle, far away
        m = sec(.34); put(ev, np.sin(TAU * 1240 * tt(m)) * np.minimum(1, np.minimum(tt(m), tt(m)[::-1]) / .01), 7.0 + k * .85, .05, True)
    for at, ln, f in [(1.5, 5.5, 62), (17.0, 7.0, 74)]: # tugs passing
        m = sec(ln); e = np.sin(np.pi * tt(m) / ln) ** 2; t = tt(m); ff = f * (1.06 - .12 * t / ln); ph = TAU * np.cumsum(ff) / SR
        put(ev, e * (sum(np.sin(h * ph) / h for h in range(1, 9)) * .10 + .25 * bp(noise(m), 80, 500)), at, .8, True)
    for at in [4.3, 13.6, 24.4]: m = sec(.4); put(ev, modes(m, [(142, .07, 1), (318, .05, .6), (770, .03, .3)]), at, .16, True) # containers
    ev = pfilter(cconv(ev, ir), [(20, -20), (100, 0), (900, -2), (2500, -14), (8000, -44)])
    for c in range(2): ch.append(far + .10 * apu * pmod(n, .5, .3) + ev * (1.0 if c == 0 else .75) + .4 * pnoise(n, [(25, -8), (80, 0), (250, -7), (900, -20), (5000, -50)]) * pmod(n, .4, .3))
    return stereo(*ch)

# ---------------------------------------------------------------- tower equipment
TOWER = None
def tower_room(x, mix=0.22):
    global TOWER
    if TOWER is None: TOWER = room(0.38, 1.3, 5200)
    return fade(wet(x, TOWER, mix), 0.0005, 0.05)

def _tap(ms, length=0.09, click=0.5, cf=(1800, 7000)):
    m = sec(length); return modes(m, ms) + click * bp(noise(m), *cf) * np.exp(-tt(m) / 0.0016)

@sound("wav")
def printer():
    n = sec(1.9); t = tt(n); x = np.zeros(n); on = (t > .10) & (t < 1.38)
    line = .5 + .5 * signal.square(TAU * 27 * t, .62); line = lp(line, 180, 1)
    motor = signal.sawtooth(TAU * 432 * t) * .35 + np.sin(TAU * 864 * t) * .25 + signal.square(TAU * 216 * t) * .18
    env = lp(on.astype(float), 40, 1)
    x += bp(motor, 250, 5200) * line * env * .5 + bp(noise(n), 1800, 7500) * (.35 + .65 * line) * env * .16 + lp(noise(n), 300) * env * .5
    put(x, _tap([(520, .010, 1), (1350, .006, .7), (2900, .004, .4)]), .07, .5)
    put(x, _tap([(240, .018, 1.3), (880, .012, 1), (2150, .007, .7), (4300, .004, .4)], .12), 1.47, 1.0) # cutter
    m = sec(.22); put(x, bp(noise(m), 2500, 9000) * adsr(m, .01, .05), 1.52, .25)
    return tower_room(x, .2)

def _strip(k):
    # a plastic holder dropped against the next one in a metal bay
    n = sec(.45); x = np.zeros(n); f = [1.0, 1.09, .93][k]
    m = sec(.05); slide = bp(noise(m), 1500, 6000) * np.sin(np.pi * tt(m) / .05) ** 2; put(x, slide, 0, .10)
    for at, g in [(.048, 1.0), (.048 + [.031, .024, .038][k], .42), (.048 + [.062, .058, .070][k], .15)]:
        put(x, _tap([(690 * f, .011, .9), (1480 * f, .009, 1), (2630 * f, .006, .8), (4150 * f, .004, .5), (240, .014, .7)], .1, .8), at, g)
        put(x, modes(sec(.25), [(1930 * f, .05, .05), (3120 * f, .035, .04)]), at, g)
    return tower_room(x)
@sound("wav")
def strip_1(): return _strip(0)
@sound("wav")
def strip_2(): return _strip(1)
@sound("wav")
def strip_3(): return _strip(2)

def _button(f):
    x = np.zeros(sec(.26)); put(x, _tap([(1250 * f, .004, .8), (2700 * f, .0025, .7), (310, .008, .8)], .05, .7), .002); put(x, _tap([(1650 * f, .003, .7), (3400 * f, .002, .5), (380, .006, .4)], .05, .5), .088, .5)
    return tower_room(x, .16)
@sound("wav")
def button_1(): return _button(1.0)
@sound("wav")
def button_2(): return _button(1.08)
@sound("wav")
def button_3(): return _button(.92)

@sound("wav")
def touch_tick():
    x = np.zeros(sec(.09)); put(x, modes(sec(.05), [(1900, .0035, 1), (3300, .002, .3), (260, .006, .5)]), .001); return fade(x, .0005, .03)

@sound("wav")
def key_switch():
    x = np.zeros(sec(.75))
    for at, g in [(.00, .25), (.035, .3), (.06, .22), (.085, .35), (.11, .28)]: put(x, _tap([(rng.uniform(2800, 5200), .003, 1), (rng.uniform(1500, 2400), .004, .5)], .04, .6, (3000, 9000)), at, g)
    put(x, _tap([(410, .016, 1.2), (1120, .010, 1), (2480, .007, .7), (3900, .012, .25)], .14, .9), .19, 1.0); put(x, _tap([(560, .010, .8), (1700, .006, .6)], .08, .5), .225, .4)
    return tower_room(x)

@sound("ogg")
def phone_ring():
    # an old red crash phone: two gongs struck 22 times a second
    n = sec(4.2); x = np.zeros(n); g1 = ring(modes(sec(1.6), [(1385, .42, 1), (2790, .30, .55), (4390, .20, .4), (5230, .15, .22), (7100, .08, .12), (692, .20, .10)])); g2 = ring(modes(sec(1.6), [(1652, .40, 1), (3330, .28, .5), (5120, .18, .4), (6240, .12, .2), (826, .20, .10)]))
    for burst in (0.0, 1.55):
        for k in range(21):
            at = burst + k / 21.5 + rng.normal(0, .0008); put(x, g1 if k % 2 == 0 else g2, at, rng.uniform(.85, 1)); put(x, _tap([(600, .004, 1), (2200, .002, .6)], .03), at, .35)
    x = x / np.max(np.abs(x)); case = modes(sec(.12), [(340, .012, 1), (870, .009, .7)]); x = x * .8 + .35 * norm(signal.fftconvolve(x, case)[:n])
    return tower_room(np.tanh(x * 1.2), .25)

@sound("wav")
def binoculars_1():
    x = np.zeros(sec(.32)); m = sec(.09); put(x, bp(noise(m), 500, 2600) * np.sin(np.pi * tt(m) / .09) ** 2, 0, .22); put(x, _tap([(820, .006, 1), (1900, .004, .7), (3300, .003, .3)], .06, .4), .09, .8); return tower_room(x, .12)
@sound("wav")
def binoculars_2():
    x = np.zeros(sec(.34)); put(x, _tap([(610, .008, 1), (1500, .005, .6), (2700, .003, .3)], .06, .4), .01, .8); m = sec(.12); put(x, bp(noise(m), 400, 2200) * np.sin(np.pi * tt(m) / .12) ** 2, .03, .2); return tower_room(x, .12)

@sound("wav")
def light_gun():
    x = np.zeros(sec(.35)); put(x, _tap([(480, .012, 1), (1320, .008, .8), (2600, .005, .5)], .1, .7), .004); m = sec(.28); put(x, np.sin(TAU * 118 * tt(m)) * adsr(m, .01, .08) + .3 * np.sin(TAU * 236 * tt(m)) * adsr(m, .01, .06), .02, .18); return tower_room(x)

@sound("ogg")
def coffee():
    n = sec(7.5); t = tt(n); x = np.zeros(n)
    put(x, _tap([(700, .006, 1), (1900, .004, .6)], .06), .02, .35)
    e = np.interp(t, [0, .15, .35, 4.9, 5.05, 7.5], [0, 0, 1, .92, 0, 0]); pump = signal.sawtooth(TAU * 60 * t, .3) * .5 + np.sin(TAU * 120 * t) * .7 + .3 * np.sin(TAU * 360 * t)
    x += lp(pump, 900) * e * .16 * (1 + .1 * np.sin(TAU * 1.3 * t)) + bp(noise(n), 700, 5200) * e * .05
    for _ in range(900): # stream into a filling mug: bubbles, resonance rising with the level
        at = .9 + 4.4 * rng.random() ** .95; m = sec(rng.uniform(.012, .035)); u = tt(m); f = rng.uniform(380, 800) + 170 * (at - .9) + rng.exponential(250)
        put(x, np.sin(TAU * (f * u + f * rng.uniform(2, 7) * u * u)) * np.exp(-u / .008) * (1 - np.exp(-u / .001)), at, rng.uniform(.03, .20))
    w = np.interp(t, [.8, 1.1, 5.0, 5.4], [0, 1, 1, 0]); x += bp(noise(n), 900, 6500) * w * .05
    for at, g in [(5.55, .35), (5.86, .3), (6.32, .22), (7.0, .14)]: m = sec(.06); u = tt(m); put(x, np.sin(TAU * (1050 * u + 9000 * u * u)) * np.exp(-u / .010), at, g)
    return tower_room(x, .25)

@sound("wav")
def door_open():
    n = sec(1.15); x = np.zeros(n); put(x, _tap([(330, .020, 1), (980, .012, .9), (2250, .008, .5), (3700, .005, .3)], .15, .7), .01, .8); put(x, _tap([(270, .02, 1), (760, .014, .8), (1840, .007, .5)], .15, .5), .10, .7)
    m = sec(.8); u = tt(m); put(x, lp(noise(m), 420) * np.sin(np.pi * np.clip(u / .8, 0, 1)) ** 1.5, .16, 1.0)
    f = 260 + 40 * np.sin(TAU * 2.1 * u); creak = np.sin(TAU * np.cumsum(f) / SR) * np.maximum(signal.sawtooth(TAU * 31 * u), .55) * np.sin(np.pi * u / .8) ** 3; put(x, bp(creak, 400, 2400), .16, .07)
    return tower_room(x, .3)

@sound("wav")
def door_close():
    n = sec(1.1); x = np.zeros(n); m = sec(.3); put(x, lp(noise(m), 380) * (tt(m) / .3) ** 2, 0, .8)
    k = sec(.5); put(x, np.sin(TAU * 74 * tt(k) * (1 - .25 * tt(k))) * adsr(k, .002, .07), .30, 1.2); put(x, lp(noise(k), 500) * adsr(k, .001, .05), .30, 1.8)
    put(x, _tap([(210, .035, 1), (460, .022, .8), (1150, .012, .5), (2600, .006, .4)], .2, .6), .30, .9); put(x, _tap([(1500, .008, .8), (3100, .005, .6), (640, .012, .6)], .1, .6), .335, .45)
    return tower_room(x, .35)

@sound("wav")
def blind():
    # roller blind: fabric hiss, a ratchet that slows down, the bar touching the sill
    n = sec(1.05); x = np.zeros(n); m = sec(.85); u = tt(m); put(x, bp(noise(m), 500, 4200, 1) * np.sin(np.pi * np.clip(u / .85, 0, 1)) ** .8, 0, .16); at = .02
    while at < .82: put(x, _tap([(1500 * rng.uniform(.96, 1.04), .003, 1), (2900, .002, .5), (520, .005, .5)], .03, .5), at, .22 * rng.uniform(.7, 1)); at += .026 + .03 * at
    put(x, _tap([(260, .02, 1), (720, .01, .7), (1500, .005, .4)], .12, .4), .86, .55); return tower_room(x)

@sound("wav")
def chair():
    n = sec(.8); x = np.zeros(n); m = sec(.5); u = tt(m); put(x, lp(noise(m), 700) * np.sin(np.pi * u / .5) ** 2, .02, .6)
    f = 330 * (1 + .25 * u); put(x, bp(np.sin(TAU * np.cumsum(f) / SR) * np.maximum(signal.sawtooth(TAU * 43 * u), .6), 300, 2600) * np.sin(np.pi * u / .5) ** 2, .1, .12); put(x, _tap([(180, .03, 1), (420, .015, .6)], .15, .2), .42, .35); return tower_room(x)

def _carpet(k):
    n = sec(.42); x = np.zeros(n); f = [1, .94, 1.06, .98, 1.1][k]; gap = [.085, .095, .078, .10, .07][k]
    for at, g in [(.004, 1.0), (.004 + gap, .6)]:
        m = sec(.22); put(x, np.sin(TAU * 82 * f * tt(m) * (1 - .8 * tt(m))) * adsr(m, .004, .028), at, g); put(x, lp(noise(m), 330 * f) * adsr(m, .005, .030), at, 1.9 * g); put(x, bp(noise(m), 900, 3800) * adsr(m, .008, .022), at, .10 * g)
    m = sec(.14); put(x, bp(noise(m), 1400, 5200) * np.sin(np.pi * tt(m) / .14) ** 2, .05, .035)
    return tower_room(x, .14)
def _metal(k):
    n = sec(1.0); x = np.zeros(n); f = [1, 1.05, .95, 1.11, .9][k]
    for at, g in [(.003, 1.0), (.003 + [.09, .08, .1, .085, .095][k], .5)]:
        ms = [(118 * f, .10, .9), (187 * f, .16, .55), (311 * f, .13, .5), (502 * f, .11, .36), (823 * f, .08, .28), (1297 * f, .06, .2), (2070 * f, .04, .14), (3350 * f, .025, .1)]
        put(x, modes(sec(.8), [(a * rng.uniform(.985, 1.015), d, w * rng.uniform(.6, 1.2)) for a, d, w in ms]), at, g * .7); m = sec(.12); put(x, lp(noise(m), 500) * adsr(m, .002, .02), at, 1.3 * g); put(x, bp(noise(m), 2000, 7000) * adsr(m, .001, .006), at, .3 * g)
    return fade(wet(x, room(.9, 2.2, 4200), .3), .0005, .2)
for _k in range(5):
    SOUNDS["footstep_carpet_%d" % (_k + 1)] = ((lambda k: lambda: _carpet(k))(_k), "wav", False)
    SOUNDS["footstep_metal_%d" % (_k + 1)] = ((lambda k: lambda: _metal(k))(_k), "wav", False)

# ---------------------------------------------------------------- radio
@sound("wav")
def squelch_in():
    n = sec(.10); x = bp(noise(n), 400, 3400) * np.interp(tt(n), [0, .004, .035, .06, .10], [0, 1, .7, .12, 0]); put(x, modes(sec(.03), [(900, .003, 1), (2100, .002, .6)]), .001, 1.6); return fade(x, .0005, .02)
@sound("wav")
def squelch_out():
    n = sec(.20); x = bp(noise(n), 350, 3600) * np.interp(tt(n), [0, .012, .02, .10, .118, .20], [0, .1, 1, .85, .05, 0]); put(x, modes(sec(.03), [(700, .003, 1), (1800, .002, .5)]), .11, 1.4); return fade(x, .001, .04)
@sound("wav")
def mic_click():
    x = np.zeros(sec(.06)); put(x, _tap([(1400, .003, 1), (2900, .002, .5), (420, .004, .5)], .04, .4), .001); return fade(x, .0005, .02)
@sound("wav")
def radio_blip():
    # stands in for a voice when the computer cannot speak: a short unintelligible murmur, not a beep
    n = sec(.55); t = tt(n); f0 = 128 + 16 * np.sin(TAU * 2.3 * t) - 26 * t; src = signal.sawtooth(TAU * np.cumsum(f0) / SR); x = np.zeros(n)
    e = np.maximum(np.sin(TAU * 5.6 * t - .4), 0) ** .6 * np.interp(t, [0, .03, .48, .55], [0, 1, .8, 0])
    for f, bw, g in [(520, 90, 1), (1250, 130, .55), (2450, 180, .28)]: b, a = signal.iirpeak(f, f / bw, SR); x += g * signal.lfilter(b, a, src)
    return fade(x * e, .004, .05)
@sound("ogg", True)
def radio_noise():
    n = sec(4); x = pnoise(n, [(200, -30), (400, -3), (1200, 0), (2800, -2), (3600, -16), (8000, -50)]) * pmod(n, 7, .22)
    for _ in range(46): m = sec(.004); put(x, noise(m) * np.exp(-tt(m) / .0008), rng.uniform(0, 4), rng.uniform(1, 5), True)
    return np.tanh(x * .4)
@sound("wav")
def radio_blocked():
    n = sec(1.45); t = tt(n); beat = np.sin(TAU * np.cumsum(640 + 170 * np.sin(TAU * .7 * t) + 9 * np.sin(TAU * 31 * t)) / SR)
    x = np.tanh(3 * beat + .8 * np.sin(TAU * 1310 * t + 2 * beat) + 1.2 * bp(noise(n), 500, 3000) * (1 + .6 * np.sin(TAU * 4.7 * t))); return fade(bp(x, 420, 2900) * (.8 + .2 * np.sin(TAU * 6.1 * t)), .006, .04)

# ---------------------------------------------------------------- alarms
def _speaker(x): return bp(np.tanh(x * 1.3), 350, 5200, 2)
@sound("wav")
def conflict_alert():
    # two tones, high-low, three pairs, from a small console loudspeaker
    x = np.zeros(sec(1.25)); m = sec(.17); t = tt(m); e = np.minimum(1, np.minimum(t, t[::-1]) / .006)
    for i in range(3):
        for j, f in enumerate([1318, 988]): put(x, e * (np.sin(TAU * f * t) + .28 * np.sin(TAU * 2 * f * t + .4) + .22 * np.sin(TAU * 3 * f * t)), .01 + i * .37 + j * .18, .8)
    return tower_room(_speaker(x), .16)
@sound("wav")
def caution_chime():
    x = np.zeros(sec(1.7))
    for at, f, g in [(.0, 784, 1), (.21, 587, .9)]: put(x, ring(modes(sec(1.4), [(f, .34, 1), (2 * f, .20, .3), (3.01 * f, .10, .14), (4.2 * f, .05, .08)])) * (1 - np.exp(-tt(sec(1.4)) / .003)), at + .005, g)
    return tower_room(_speaker(x * .7), .2)
@sound("wav")
def incursion_alarm():
    x = np.zeros(sec(3.1)); m = sec(.24); t = tt(m)
    for i in range(3): f = 700 + 900 * (t / .24) ** 1.4; ph = TAU * np.cumsum(f) / SR; put(x, (np.sin(ph) + .35 * np.sin(2 * ph) + .3 * np.sin(3 * ph)) * np.minimum(1, np.minimum(t, t[::-1]) / .008), .01 + i * .27, .55)
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, "a.wav"); subprocess.run(["espeak-ng", "-v", "en-us+m3", "-s", "165", "-p", "38", "-w", w, "--", "Warning! Runway occupied!"], check=True)
        r, y = wavfile.read(w); y = signal.resample_poly(y.astype(float), SR, r); nz = np.nonzero(np.abs(y) > 200)[0]; y = norm(y[nz[0]:nz[-1]])
    comb = y.copy(); d1 = sec(.0042); comb[d1:] += .55 * y[:-d1]  # slight metallic colour of an old speech chip
    put(x, norm(np.tanh(2.2 * comb)), .92, .95)
    return tower_room(_speaker(x), .16)

# ---------------------------------------------------------------- interface
def _soft(fs, d=.05, length=.25, a=.0015):
    m = sec(length); return ring(modes(m, [(f, d * (1 - .15 * i), g) for i, (f, g) in enumerate(fs)])) * (1 - np.exp(-tt(m) / a))
@sound("wav")
def ui_click(): x = np.zeros(sec(.10)); put(x, modes(sec(.06), [(1500, .005, 1), (2600, .003, .35), (420, .008, .5)]), .001); return fade(x, .0005, .03)
@sound("wav")
def ui_hover(): return fade(_soft([(2300, 1), (3450, .2)], .006, .06, .001), .0005, .02)
@sound("wav")
def ui_confirm(): x = np.zeros(sec(.5)); put(x, _soft([(659, 1), (1318, .25), (1977, .06)], .07, .4), 0, .8); put(x, _soft([(988, 1), (1976, .22), (2964, .05)], .10, .4), .075, 1); return fade(wet(x, room(.4, 1, 6000), .15), .0005, .1)
@sound("wav")
def ui_error(): x = np.zeros(sec(.45)); put(x, _soft([(233, 1), (466, .5), (699, .25), (1165, .08)], .05, .3, .003), 0, 1); put(x, _soft([(196, 1), (392, .5), (588, .25), (980, .08)], .07, .3, .003), .11, 1); return fade(x, .0005, .08)
@sound("wav")
def ui_page(): m = sec(.24); t = tt(m); y = bp(noise(m), 1200, 7000, 1) * np.sin(np.pi * t / .24) ** 2 * (1 + .7 * lp(noise(m), 60, 1) / .05 * .2); x = np.zeros(sec(.3)); put(x, y, 0); put(x, _tap([(900, .004, .5)], .05, .4), .19, .5); return fade(x, .002, .05)
@sound("wav")
def ui_strip(): x = np.zeros(sec(.2)); put(x, _tap([(760, .008, 1), (1650, .006, .8), (2900, .004, .4)], .1, .4), .002); put(x, _tap([(820, .006, 1), (1800, .004, .6)], .08, .3), .034, .35); return fade(x, .0005, .06)
def _sweep(a, b, ln): m = sec(ln); t = tt(m); f = a * (b / a) ** (t / ln); return np.sin(TAU * np.cumsum(f) / SR) * np.sin(np.pi * t / ln) ** 2 + .22 * bp(noise(m), 800, 5000, 1) * np.sin(np.pi * t / ln) ** 2
@sound("wav")
def ui_open(): return fade(_sweep(320, 760, .17), .002, .03)
@sound("wav")
def ui_close(): return fade(_sweep(700, 300, .15), .002, .03)
@sound("wav")
def ui_notice(): return fade(wet(_soft([(880, 1), (1760, .2), (2640, .05)], .16, .8), room(.6, 1, 6000), .2), .0005, .2)
@sound("wav")
def ui_success():
    x = np.zeros(sec(1.1))
    for i, f in enumerate([587, 740, 880]): put(x, _soft([(f, 1), (2 * f, .22), (3 * f, .05)], .16, .9), i * .085, .8)
    return fade(wet(x, room(.7, 1.2, 6000), .2), .0005, .25)

# ---------------------------------------------------------------- music
@sound("ogg", True)
def menu_music():
    """Early morning before the first departure: slow pads, a few soft electric-piano notes, a long hall. 80 s, wraps around."""
    bar = 5.0; n = sec(16 * bar); L = np.zeros(n); R = np.zeros(n); dry = np.zeros(n)
    midi = lambda m: 440 * 2 ** ((m - 69) / 12)
    chords = [(38, [57, 61, 64, 66]), (35, [57, 62, 66, 69]), (43, [59, 62, 66, 69]), (45, [57, 59, 64, 69]), (38, [57, 61, 66, 69]), (42, [57, 61, 64, 68]), (43, [59, 62, 66, 71]), (45, [55, 59, 62, 64])]
    ln = 2 * bar + 4.5; m = sec(ln); t = tt(m); env = np.interp(t, [0, 3.2, 2 * bar, ln], [0, 1, .85, 0]); env = env ** 1.5
    for i, (root, notes) in enumerate(chords):
        at = i * 2 * bar - 1.0
        for v, p in enumerate(notes + [notes[0] + 12]):
            for det, pan in [(-.055, .22), (.0, .5), (.06, .78)]:
                f = midi(p + det * rng.uniform(.6, 1.3)); y = np.zeros(m); ph = rng.uniform(0, TAU, 9); vib = .0009 * f * np.sin(TAU * rng.uniform(.12, .28) * t + ph[0])
                base = TAU * np.cumsum(f + vib) / SR
                for h in range(1, 8): # brightness opens and closes slowly
                    y += np.sin(h * base + ph[h]) * h ** -1.7 * np.exp(-h * (.55 - .30 * np.sin(np.pi * np.clip(t / ln, 0, 1))))
                y *= env * (.20 if v < 4 else .09) * (1 + .10 * np.sin(TAU * rng.uniform(.07, .16) * t + ph[1]))
                put(L, y, at % (n / SR), np.sqrt(1 - pan), True); put(R, y, at % (n / SR), np.sqrt(pan), True)
        b = midi(root); y = (np.sin(TAU * b * t) + .35 * np.sin(TAU * 2 * b * t + .3) + .08 * np.sin(TAU * 3 * b * t)) * env * .36; put(L, y, at % (n / SR), .7, True); put(R, y, at % (n / SR), .7, True)
    def key(p, vel): # electric piano: a decaying FM tine
        k = sec(4.5); u = tt(k); f = midi(p); idx = 1.5 * vel * np.exp(-u / .5); return vel * np.sin(TAU * f * u + idx * np.sin(TAU * f * u) + .18 * vel * np.exp(-u / .05) * np.sin(TAU * 14 * f * u)) * np.exp(-u / 1.25) * (1 - np.exp(-u / .004)) * np.interp(u, [0, 3.8, 4.5], [1, 1, 0])
    song = [(1, 0, 78, .5), (1, 2.5, 76, .4), (2, 1.25, 73, .45), (3, 2.5, 74, .38), (4, .6, 81, .42), (5, 0, 78, .5), (5, 3.1, 74, .36), (6, 2.5, 76, .4), (7, 1.25, 71, .34), (8, 2.5, 69, .34), (9, 0, 78, .5), (9, 2.5, 81, .4), (10, 1.25, 83, .42), (11, 0, 80, .36), (12, 1.25, 78, .45), (12, 3.75, 74, .32), (13, 2.5, 83, .36), (14, 1.25, 76, .4), (15, 0, 74, .34), (15, 2.5, 71, .3)]
    for b_, off, p, v in song:
        put(dry, key(p, v), ((b_ - 1) * bar + off) % (n / SR), .55, True); put(dry, key(p, v * .5), ((b_ - 1) * bar + off + .9375) % (n / SR), .20, True)
    k = sec(4.2); hall = []
    for c in range(2): h = noise(k) * np.exp(-6.9 * tt(k) / 3.8) * (1 - np.exp(-tt(k) / .03)); h = lp(h, 3400, 1); hall.append(h / np.sqrt(np.sum(h ** 2)))
    sea = pnoise(n, [(60, -30), (250, -6), (700, 0), (1800, -8), (6000, -28), (15000, -60)]) * np.maximum(pmod(n, .12, .9), .05)
    l = L + .8 * dry; r = R + .62 * dry
    l = l * .72 + .62 * cconv(L + dry * 1.3, hall[0]) + .022 * sea; r = r * .72 + .62 * cconv(R + dry * 1.3, hall[1]) + .022 * np.roll(sea, sec(.6))
    tone = [(20, -40), (34, -6), (60, 0), (180, 0), (420, -1.5), (3000, -1), (9000, -8), (18000, -24)]
    return stereo(pfilter(l, tone), pfilter(r, tone))

# ---------------------------------------------------------------- output
def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-acodec", "pcm_f32le", "-"], check=True, stdout=subprocess.PIPE).stdout
    ch = int(re.search(rb"channels=(\d+)", subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels", path], check=True, stdout=subprocess.PIPE).stdout).group(1))
    return np.frombuffer(raw, "<f4").reshape(-1, ch).astype(float)

QUALITY = {"menu_music": 5, "radio_noise": 1, "room_tower": 3, "room_radar": 3, "apron": 3}
def write(name, x, ext):
    x = np.asarray(x, float); x = x - np.mean(x, axis=0)
    # nothing useful lives below 22 Hz; removing it circularly keeps loops intact
    x = np.stack([pfilter(c, [(8, -60), (22, -3), (30, 0), (20000, 0)]) for c in np.atleast_2d(x.T)], 1) if SOUNDS[name][2] else x.reshape(len(x), -1)
    x = norm(x) * PEAK; path = os.path.join(OUT, name + "." + ext)
    if ext == "wav": wavfile.write(path, SR, np.round(x * 32767).astype(np.int16)); return path
    with tempfile.TemporaryDirectory() as d:
        g = 1.0
        best = None
        for i in range(9): # lossy coding moves the peaks a little; keep the try that decodes closest to -3 dBFS
            w = os.path.join(d, "x.wav"); wavfile.write(w, SR, (x * g).astype(np.float32))
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", str(QUALITY.get(name, 5)), "-map_metadata", "-1", path], check=True)
            pk = np.max(np.abs(decode(path)))
            off = abs(20 * np.log10(pk / PEAK))
            if best is None or off < best[0]: best = (off, open(path, "rb").read())
            if off < 0.1: break
            g *= (PEAK / pk) ** (1.0 if i < 3 else 0.55)
        with open(path, "wb") as f: f.write(best[1])
    return path

def seam(y):
    """How much the step and the slope across the loop point stand out against the rest of the signal (1 = typical worst case)."""
    z = np.concatenate([y[-3000:], y[:3000]]); d1 = np.abs(np.diff(z, axis=0)).max(1); d2 = np.abs(np.diff(z, 2, axis=0)).max(1)
    k = 2999; far1 = np.concatenate([d1[:k - 40], d1[k + 40:]]); far2 = np.concatenate([d2[:k - 40], d2[k + 40:]])
    return d1[k - 1:k + 2].max() / far1.max(), d2[k - 2:k + 2].max() / far2.max()

def check():
    bad = 0; total = 0
    for name, (f, ext, loop) in sorted(SOUNDS.items()):
        path = os.path.join(OUT, name + "." + ext)
        if not os.path.exists(path): print("MISSING", name); bad += 1; continue
        total += os.path.getsize(path); y = decode(path); pk = 20 * np.log10(np.max(np.abs(y))); rms = 20 * np.log10(np.sqrt(np.mean(y ** 2)))
        msg = "%-18s %5.1fs %dch %4dkB peak %5.1f rms %6.1f" % (name, len(y) / SR, y.shape[1], os.path.getsize(path) // 1024, pk, rms); ok = abs(pk + 3) < 0.3 and not np.any(np.isnan(y))
        if loop:
            a, b = seam(y); l0 = np.sqrt(np.mean(y[:4410] ** 2)); l1 = np.sqrt(np.mean(y[-4410:] ** 2)); msg += "  seam step x%.2f slope x%.2f level %+.1f dB" % (a, b, 20 * np.log10(l0 / l1)); ok = ok and a < 1.3 and b < 1.5
            n0 = LOOP_LEN.get(name); ok = ok and (n0 is None or n0 == len(y))
        print(("ok   " if ok else "BAD  ") + msg); bad += not ok
    print("total %.1f MB, %d problems" % (total / 1e6, bad)); return bad == 0 and total < 25e6

LOOP_LEN = {}
def main():
    args = sys.argv[1:]
    if args == ["--check"]: sys.exit(0 if check() else 1)
    os.makedirs(OUT, exist_ok=True)
    global rng
    for name, (f, ext, loop) in SOUNDS.items():
        if args and not any(name == a or name.startswith(a) for a in args): continue
        rng = np.random.default_rng(abs(hash_name(name))); x = f(); LOOP_LEN[name] = len(x) if loop else None
        if not loop: LOOP_LEN.pop(name)
        p = write(name, x, ext); print("%-20s %6.1f s %6d kB" % (name, len(x) / SR, os.path.getsize(p) // 1024), flush=True)
    sys.exit(0 if args or check() else 1)

def hash_name(s): return int.from_bytes(s.encode()[:7].ljust(7, b"_") + bytes([sum(s.encode()) % 251]), "big") % (2 ** 31)

if __name__ == "__main__": main()
