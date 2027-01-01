"""hear_voices.py: an ear for the natural voices. Speaks lines with many speakers, lets a speech recogniser write down what it hears, and lists
every word that did not come across. Not needed to play or to build; run it after a change of radio/sounds.txt, words.txt or the engine.

  python3 -I tools/hear_voices.py HOST_DIR ASR_PROGRAM ASR_MODEL OUT [speakers]      e.g. 16,21,26   default: all that speak English well
  HOST_DIR     vendor/voices
  ASR_PROGRAM  sherpa-onnx-offline from the PyPI package sherpa-onnx-bin
  ASR_MODEL    folder with model.int8.onnx and tokens.txt of sherpa-onnx-nemo-parakeet_tdt_ctc_110m-en-36000-int8 (releases of k2-fsa/sherpa-onnx)
"""
import json, os, re, subprocess, sys, wave

LINES = ["Halden Tower, good morning, Meridian two fourteen, holding short of runway two seven left at Alfa one, fully ready.",
         "Aurelia six niner heavy, wind two six zero at one niner, runway two seven right, cleared to land.",
         "Harborlink three eleven, push back approved, expect taxiway Kilo, then Golf and Juliett.",
         "Skylark five zero five, climb and maintain five thousand, contact departure one two four point three five.",
         "Novus eighty one, turn right heading three four zero, vectors for the I L S approach, runway two seven right.",
         "Tower, Skyhawk seven two Hotel Bravo, short final, we have smoke in the cabin, request the fire crew.",
         "Bellwether four two, go around, truck on the runway, climb straight ahead to three thousand.",
         "Sunterra six thirty, squawk four five two one, Quebec is current, altimeter three zero one two."]
SAME = {"alfa": "alpha", "juliett": "juliet", "juliette": "juliet", "nineer": "nine", "niner": "nine", "center": "centre", "ils": "ils", "aurelia": "aurelia", "takeoff": "take", "ok": "okay", "maintained": "maintain", "skyhawk": "skyhawk", "halden": "halden"}
UNITS = {"zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90}


def words(t):
    t = re.sub(r"\b([ils]) ([ils]) ([ils])\b", r"\1\2\3", t.lower().replace("push back", "pushback").replace("take off", "takeoff").replace("-", " "))
    return [SAME.get(w, w) for w in re.findall(r"[a-z']+|\d", t)]


def missed(want, got):
    n, m = len(want), len(got)
    c = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1): c[i][0] = i
    for j in range(m + 1): c[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1): c[i][j] = min(c[i - 1][j - 1] + (want[i - 1] != got[j - 1]), c[i - 1][j] + 1, c[i][j - 1] + 1)
    out, i, j = [], n, m
    while i > 0:
        if j > 0 and c[i][j] == c[i - 1][j - 1] + (want[i - 1] != got[j - 1]):
            if want[i - 1] != got[j - 1]: out.append(f"{want[i - 1]}>{got[j - 1]}")
            i, j = i - 1, j - 1
        elif c[i][j] == c[i - 1][j] + 1: out.append(f"{want[i - 1]}>-"); i -= 1
        else: j -= 1
    return out[::-1], c[n][m]


def main():
    host, asr, model, out = sys.argv[1:5]
    speakers = [int(x) for x in sys.argv[5].split(",")] if len(sys.argv) > 5 else list(range(0, 45))
    os.makedirs(out, exist_ok=True)
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "radio")
    lst = os.path.join(out, "words.lst")
    with open(lst, "w", encoding="utf8") as f:
        for n in ("sounds.txt", "words.txt"): f.write(open(os.path.join(root, n), encoding="utf8").read() + "\n")
    mac = sys.platform == "darwin"
    exe = os.path.join(host, "mac/voice_host.bin" if mac else "linux/voice_host")
    jobs = [(s, k % len(LINES)) for k, s in enumerate(speakers)] if "--all" not in sys.argv else [(s, k) for s in speakers for k in range(len(LINES))]
    todo = "".join(f"say\ts{s}_{k}\t1\t{s}\t1.2\t1\t1\t0.03\t0.10:0.25\t{LINES[k]}\n" for s, k in jobs if not os.path.exists(f"{out}/s{s}_{k}.wav"))
    subprocess.run([exe, "--model", os.path.join(host, "model"), "--out", out, "--words", lst, "--threads", "2", "--finish"], input=todo.encode(), stdout=subprocess.DEVNULL, check=False)
    env = dict(os.environ, LD_LIBRARY_PATH=os.path.join(host, "linux"))
    small = []
    for s, k in jobs:                                             # the recogniser wants 16 kHz; it resamples by itself
        p = f"{out}/s{s}_{k}.wav"
        if os.path.exists(p): small.append(p)
        else: print("NOTHING SPOKEN", s, k)
    heard = []
    for i in range(0, len(small), 5):                             # a few at a time: all together need too much memory
        r = subprocess.run([asr, f"--nemo-ctc-model={model}/model.int8.onnx", f"--tokens={model}/tokens.txt", "--num-threads=2"] + small[i:i + 5], env=env, capture_output=True, text=True)
        got = [json.loads(l)["text"] for l in (r.stdout + r.stderr).split("\n") if l.startswith("{") and '"text"' in l]
        if len(got) != len(small[i:i + 5]): sys.exit(f"the recogniser failed ({r.returncode}): {r.stderr[-600:]}")
        heard += got
    total = wrong = 0
    count = {}
    for p, h in zip(small, heard):
        s, k = os.path.basename(p)[1:-4].split("_")
        want, got = words(LINES[int(k)]), words(h)
        m, n = missed(want, got)
        w = wave.open(p); total += len(want); wrong += n
        for x in m: count[x] = count.get(x, 0) + 1
        print(f"{s:>3} line {k}  {w.getnframes() / w.getframerate():4.1f} s  {n} of {len(want)} wrong  {' '.join(m)}")
    print(f"{len(small)} clips, {total} words, {wrong} not heard as written ({100 * wrong / max(total, 1):.1f} %)")
    print("most often:", ", ".join(f"{a} {b}x" for a, b in sorted(count.items(), key=lambda x: -x[1])[:25]))


main()
