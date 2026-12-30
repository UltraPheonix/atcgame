"""Body shapes for the tower's people. Reads the MakeHuman base mesh, shape targets, joints and weights (all CC0 1.0, see CREDITS.md).

   python3 tools/make_people_base.py <path to makehuman/data>     packs what make_people.py uses into tools/people_base.npz

Units: metres, y up. In here a person faces +z and their left hand is at +x, as in the source; the exporter turns them round.
"""
import json, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__)); PACK = os.path.join(HERE, "people_base.npz")
FACE = ["nose", "mouth", "eyes", "head", "chin", "cheek", "ears", "neck", "eyebrows", "forehead", "asym"]
BODY = ["torso", "stomach", "armslegs", "hip", "breast", "buttocks", "pelvis"]


def read_obj(p):
    v, vt, faces, fuv, fg, groups, cur = [], [], [], [], [], [], -1
    for l in open(p):
        if l.startswith("v "): v.append([float(x) for x in l.split()[1:4]])
        elif l.startswith("vt "): vt.append([float(x) for x in l.split()[1:3]])
        elif l.startswith("g "):
            n = l[2:].strip()
            if n not in groups: groups.append(n)
            cur = groups.index(n)
        elif l.startswith("f "):
            c = [q.split("/") for q in l.split()[1:]]
            if len(c) == 3: c.append(c[-1])
            faces.append([int(q[0]) - 1 for q in c]); fuv.append([int(q[1]) - 1 for q in c]); fg.append(cur)
    return np.array(v, np.float32) * .1, np.array(vt, np.float32), np.array(faces, np.int32), np.array(fuv, np.int32), np.array(fg, np.int16), groups


def read_target(p):
    i, d = [], []
    for l in open(p):
        if l[0] == "#" or not l.strip(): continue
        a = l.split(); i.append(int(a[0])); d.append([float(x) for x in a[1:4]])
    return np.array(i, np.int32), np.array(d, np.float32).reshape(-1, 3) * .1


def read_bvh(p):
    """Rest offsets are not needed, only the rotations: {joint: (frames, 3)} in degrees, with the channel order."""
    L = open(p).read().split("\n"); names, order, chans, i = [], [], [], 0
    while not L[i].startswith("MOTION"):
        a = L[i].split()
        if a and a[0] in ("ROOT", "JOINT"): names.append(a[1])
        if a and a[0] == "CHANNELS": chans.append(a[2:])
        i += 1
    nf = int(L[i + 1].split()[1]); M = np.array([[float(x) for x in L[i + 3 + k].split()] for k in range(nf)])
    out, c = {}, 0
    for n, ch in zip(names, chans):
        rot = [(j, x[0]) for j, x in enumerate(ch) if x.endswith("rotation")]; out[n] = (np.stack([M[:, c + j] for j, _ in rot], 1), "".join(x for _, x in rot)); c += len(ch)
    return out


class Source:
    """Reads either the MakeHuman folder or the packed file, and remembers which targets were used."""
    def __init__(s, folder=None):
        folder = folder or os.environ.get("MH_DATA")
        s.folder = folder; s.used = {}
        if folder:
            s.v, s.vt, s.f, s.fuv, s.fg, s.groups = read_obj(folder + "/3dobjs/base.obj")
            sk = json.load(open(folder + "/rigs/default.mhskel")); wt = json.load(open(folder + "/rigs/default_weights.mhw"))["weights"]
            s.meta = {"bones": {k: [b["head"], b["tail"], b["parent"]] for k, b in sk["bones"].items()}, "joints": sk["joints"], "face": json.load(open(folder + "/poseunits/face-poseunits.json"))["framemapping"]}
            s.w = {k: (np.array([x[0] for x in l], np.int32), np.array([x[1] for x in l], np.float32)) for k, l in wt.items()}
            s.facepose = {k: v for k, v in read_bvh(folder + "/poseunits/face-poseunits.bvh").items() if np.abs(v[0]).max() > 1e-4}
        else:
            z = np.load(PACK, allow_pickle=False); s.z = z; s.v, s.vt, s.f, s.fuv, s.fg = z["v"], z["vt"], z["f"], z["fuv"], z["fg"]
            m = json.loads(str(z["meta"])); s.groups = m["groups"]; s.meta = m
            s.w = {k: (z["wi_" + k], z["ww_" + k]) for k in m["weights"]}; s.facepose = {k: (z["fp_" + k], o) for k, o in m["fp"].items()}

    def has(s, n): return os.path.exists(f"{s.folder}/targets/{n}.target") if s.folder else "ti_" + n in s.z.files

    def target(s, n):
        if n in s.used: return s.used[n]
        if s.folder: r = read_target(s.folder + "/targets/" + n + ".target")
        else: r = (s.z["ti_" + n], s.z["td_" + n].astype(np.float32) * 1e-4)
        s.used[n] = r; return r

    def save(s):
        d = {"v": s.v, "vt": s.vt, "f": s.f, "fuv": s.fuv, "fg": s.fg, "meta": json.dumps(dict(s.meta, groups=s.groups, weights=list(s.w), fp={k: v[1] for k, v in s.facepose.items()}))}
        for k, (i, w) in s.w.items(): d["wi_" + k] = i; d["ww_" + k] = w
        for k, (r, _) in s.facepose.items(): d["fp_" + k] = r.astype(np.float32)
        for n, (i, t) in s.used.items(): d["ti_" + n] = i.astype(np.uint16); d["td_" + n] = np.clip(np.round(t * 1e4), -32767, 32767).astype(np.int16)   # tenths of a millimetre
        np.savez_compressed(PACK, **d); print("packed", len(s.used), "targets,", os.path.getsize(PACK) // 1024, "KB")


def macro(src, v, gender, age, muscle, weight, height, race, prop=.6, cup=.5, firm=.5):
    """gender 0 woman..1 man, age in years, the others 0..1 with .5 average; race: weights of the three source types."""
    a = np.clip((age - 25) / 65, 0, 1); ages = {"young": 1 - a, "old": a}; G = {"male": gender, "female": 1 - gender}
    tri = lambda x, lo, mid, hi: {lo: max(0, 1 - 2 * x), mid: 1 - abs(2 * x - 1), hi: max(0, 2 * x - 1)}
    M = tri(muscle, "minmuscle", "averagemuscle", "maxmuscle"); W = tri(weight, "minweight", "averageweight", "maxweight")
    def add(n, w):
        if w > .004 and not src.has(n): print('  shape not in the pack, left out:', n, round(float(w), 3)); return
        if w > .004: i, d = src.target(n); v[i] += d * w
    for g, gw in G.items():
        for ag, aw in ages.items():
            for r, rw in race.items(): add(f"macrodetails/{r}-{g}-{ag}", gw * aw * rw)
            for m, mw in M.items():
                for q, qw in W.items():
                    k = gw * aw * mw * qw; add(f"macrodetails/universal-{g}-{ag}-{m}-{q}", k)
                    if height > .5: add(f"macrodetails/height/{g}-{ag}-{m}-{q}-maxheight", k * (2 * height - 1))
                    else: add(f"macrodetails/height/{g}-{ag}-{m}-{q}-minheight", k * (1 - 2 * height))
                    if prop > .5: add(f"macrodetails/proportions/{g}-{ag}-{m}-{q}-idealproportions", k * (2 * prop - 1))
                    if g == "female":
                        for c, cw in tri(cup, "mincup", "averagecup", "maxcup").items():
                            for fz, fw in tri(firm, "minfirmness", "averagefirmness", "maxfirmness").items():
                                n = f"breast/{g}-{ag}-{m}-{q}-{c}-{fz}"
                                if k * cw * fw > .004 and src.has(n): add(n, k * cw * fw)


def detail(src, v, d):
    """{"nose/nose-hump": +.4} uses the -incr / -decr pair (or the pairs named in ENDS); l- and r- are added for paired parts."""
    ENDS = [("incr", "decr"), ("up", "down"), ("out", "in"), ("forward", "backward"), ("convex", "concave"), ("uncompress", "compress")]
    for n, w in d.items():
        for side in (["l-", "r-"] if n.split("/")[0] in ("eyes", "ears", "cheek", "armslegs") and not n.endswith("-height") else [""]):
            a, b = n.split("/"); base = f"{a}/{side}{b}"; hit = False
            if src.has(base):
                i, t = src.target(base); v[i] += t * w; continue
            for p, q in ENDS:
                k = f"{base}-{p if w >= 0 else q}"
                if src.has(k): i, t = src.target(k); v[i] += t * abs(w); hit = True; break
            if not hit and w: print("no target", n, w)


def joints(src, v):
    J = src.meta["joints"]; return {k: v[np.array(i)].mean(0) for k, i in J.items()}


if __name__ == "__main__":
    sys.argv = [sys.argv[0], *sys.argv[1:]]
    import make_people_cast as C
    s = Source(sys.argv[1])
    for p in C.CAST: C.shape(s, p)
    s.save()
