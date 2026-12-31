#!/usr/bin/env python3
"""Stands in for voice_host in tests/voices_soak_test.gd: the same questions and answers, clips of the right length, but no engine behind it.
It takes HALDEN_WORK seconds for every second of speech (one line at a time, urgent ones first)."""
import array, heapq, math, os, select, sys, time

def arg(n, d=""): return sys.argv[sys.argv.index(n) + 1] if n in sys.argv else d

out, work = arg("--out", "."), float(os.environ.get("HALDEN_WORK", "0.2"))
def tell(*a): os.write(1, ("\t".join(str(x) for x in a) + "\n").encode())
tell("ready", 2, 54, 24000, 5)
jobs, dead, n, rest = [], set(), 0, b""
while True:
    r = select.select([0], [], [], 0 if jobs else 1.0)[0]
    if r:
        d = os.read(0, 65536)
        if not d: break
        rest += d
        *lines, rest = rest.split(b"\n")
        for l in lines:
            p = l.decode("utf8", "replace").split("\t")
            if p[0] == "say" and len(p) == 10:
                old = [j for j in jobs if j[2] == p[1]]
                if old: jobs = [j for j in jobs if j[2] != p[1]]; heapq.heapify(jobs)
                n += 1; heapq.heappush(jobs, (int(p[2]), old[0][1] if old else n, p[1], float(p[4]), p[9], old[0][5] if old else time.time()))
            elif p[0] == "drop" and any(j[2] == p[1] for j in jobs):
                jobs = [j for j in jobs if j[2] != p[1]]; heapq.heapify(jobs); tell("fail", p[1], "dropped")
            elif p[0] == "quit": sys.exit(0)
        continue
    if not jobs: continue
    _, _, key, tempo, text, since = heapq.heappop(jobs)
    t0 = time.time(); secs = max(0.4, len(text.split()) / (2.95 * tempo) + 0.25 * text.count(","))
    time.sleep(secs * work)
    a = array.array("h", (int(9000 * math.sin(i * 0.06) * (0.3 + 0.7 * abs(math.sin(i / 2400)))) for i in range(int(secs * 24000)))).tobytes()
    head = b"RIFF" + (len(a) + 48).to_bytes(4, "little") + b"WAVEfmt " + (16).to_bytes(4, "little") + b"\1\0\1\0" + (24000).to_bytes(4, "little") + (48000).to_bytes(4, "little") + b"\2\0\x10\0lvl " + (4).to_bytes(4, "little") + (150).to_bytes(4, "little") + b"data" + len(a).to_bytes(4, "little")
    open(f"{out}/{key}.part.wav", "wb").write(head + a); os.replace(f"{out}/{key}.part.wav", f"{out}/{key}.wav")
    tell("done", key, "%.3f" % secs, int((time.time() - t0) * 1000), int((t0 - since) * 1000))
