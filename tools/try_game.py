#!/usr/bin/env python3
"""Starts a finished game and sees whether it comes up: on a Mac, on Windows, and the Windows version on Linux with wine.
   python3 -I tools/try_game.py GAME [--window] [--wine PROGRAM] [--no-voices]
GAME is "Halden Tower.app" or "Halden Tower.exe". Without --window it starts without a picture (a computer without a graphics card can do that).
It must say that the airport stands and must not report a script error; the voices must speak a line that is really a sound; and the helper must end with the game.
Saved games of this computer are not touched: the game gets a home folder of its own."""
import argparse, os, re, shutil, struct, subprocess, sys, tempfile, time, wave
WAIT = 900
a = argparse.ArgumentParser(); a.add_argument("game"); a.add_argument("--window", action="store_true"); a.add_argument("--wine"); a.add_argument("--no-voices", action="store_true"); a = a.parse_args()
game = os.path.abspath(a.game)
if game.endswith(".app"): exe, voices, helper = game + "/Contents/MacOS/Halden Tower", game + "/Contents/Resources/voices", "voice_host.bin"
else: exe, voices, helper = game, os.path.join(os.path.dirname(game), "voices"), "voice_host.exe"
pre = [a.wine] if a.wine else []
def there(p): return "Z:" + p.replace("/", "\\") if a.wine else p          # wine shows the disk of Linux as Z:
home = tempfile.mkdtemp(prefix="halden-try-"); env = dict(os.environ, HOME=home, APPDATA=home, XDG_DATA_HOME=home); bad = []
if a.wine: env["HOME"] = os.environ["HOME"]
def say(*w): print(*w, flush=True)

# ---- the game
log = os.path.join(home, "game.log")
arg = ["--log-file", there(log), "--audio-driver", "Dummy"] + ([] if a.window else ["--headless"]) + ([] if a.no_voices else ["--", "--voice"])
heard = os.path.join(home, "said.txt")          # what it says aloud too: the log of a finished game may lag behind until something goes wrong
t0 = time.time(); p = subprocess.Popen(pre + [exe] + arg, env=env, stdin=subprocess.DEVNULL, stdout=open(heard, "wb"), stderr=subprocess.STDOUT); text = ""; stands = 0
while time.time() - t0 < WAIT:
    text = "\n".join(open(f, encoding="utf-8", errors="replace").read() for f in (log, heard) if os.path.exists(f))
    if not stands and re.search(r"^Start: built", text, re.M): stands = time.time(); say("the airport stands after %.0f s" % (stands - t0))
    if stands and time.time() - stands > 15: break
    if p.poll() is not None: bad.append("the game ended by itself, code %s" % p.returncode); break
    time.sleep(0.5)
if not stands: bad.append("the start page did not come within %d s" % (time.time() - t0))
if p.poll() is None:
    p.terminate()
    try: p.wait(20)
    except subprocess.TimeoutExpired: p.kill(); p.wait()
wrong = [l for l in text.splitlines() if re.search(r"SCRIPT ERROR|Parse Error|module failed|cannot be started|Natural voices:", l)]
bad += wrong[:20]
if bad: say("---- the last lines of the game"); say("\n".join(text.splitlines()[-40:]))

# ---- the voices
if not a.no_voices:
    out = os.path.join(home, "Zoë 测试"); os.mkdir(out)
    h = subprocess.Popen(pre + [os.path.join(voices, helper), "--model", there(voices), "--out", there(out), "--threads", "2", "--receipts"], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    h.stdin.write("say\tone\t1\t16\t1.2\t1\t1\t0.03\t0.10:0.25\tMeridian two one four, Halden Tower, runway two seven left, cleared for takeoff.\n".encode()); h.stdin.flush(); t0 = time.time(); last = b""
    while time.time() - t0 < 180:
        last = h.stdout.readline()
        if not last or last.startswith((b"done\t", b"fail\t", b"done ", b"fail ")): break
    say("the voice says:", last.decode(errors="replace").strip()); w = os.path.join(out, "one.wav")
    if not os.path.exists(w): bad.append("nothing was spoken")
    else:
        with wave.open(w) as f: n = f.getnframes(); s = struct.unpack("<%dh" % n, f.readframes(n)); sec = n / f.getframerate()
        loud = (sum(x * x for x in s) / max(1, n)) ** 0.5
        say("%.1f s of speech, loudness %d" % (sec, loud))
        if not 2 < sec < 12 or loud < 300: bad.append("that is not a spoken line")
    h.stdin.close()          # what happens when the game ends, in whatever way
    try: h.wait(20)
    except subprocess.TimeoutExpired: h.kill(); bad.append("the helper stays when the game is gone")
shutil.rmtree(home, ignore_errors=True)
if bad: say("NOT GOOD:"); say("\n".join(bad)); sys.exit(1)
say("good")
