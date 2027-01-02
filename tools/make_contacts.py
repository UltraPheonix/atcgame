#!/usr/bin/env python3
"""Finds the small things that stand on desks, shelves and floors in the finished rooms and writes where they touch (assets/tower/contacts.json).
tower/contacts.gd lays a soft dark patch under each of them: the baked light knows nothing of a cup on a desk.
Run it again after tools/make_tower.py or tools/make_floors.py:  python3 tools/make_contacts.py [--only=floors/l7,...]   (needs numpy and scipy; the other levels keep what they have)"""
import json, os, struct, sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import make_merge

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
LEVELS = {"tower/tower": {"12": 50.0, "11": 45.5}, "floors/l10": {"10": 41.2}, "floors/l9": {"9": 36.9}, "floors/l8": {"8": 32.6}, "floors/l7": {"7": 28.3}, "floors/lb": {"B": -36.0}}
HIGH = {"12": 4.2, "11": 3.6, "10": 3.4, "9": 3.4, "8": 3.4, "7": 3.4, "B": 5.0}      # ceiling above the floor
SKIP = ("glass", "out", "sky", "ext", "roof", "shade")
MOST = 70                                                                  # patches on one level

def meshes(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); bin_ = b[28 + n:]
    def acc(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; t = {5126: "f4", 5123: "u2", 5125: "u4", 5121: "u1"}[a["componentType"]]; k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0); s = v.get("byteStride", 0) or np.dtype(t).itemsize * k
        r = np.lib.stride_tricks.as_strided(np.frombuffer(bin_, "u1", s * (a["count"] - 1) + np.dtype(t).itemsize * k, o), (a["count"], np.dtype(t).itemsize * k), (s, 1)); return np.ascontiguousarray(r).view("<" + t).reshape(a["count"], k)
    for nd in j["nodes"]:
        if "mesh" not in nd or nd["name"].startswith("dyn"): continue
        off = np.array(nd.get("translation", [0, 0, 0]))
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            v = acc(p["attributes"]["POSITION"]).astype(float) + off; t = acc(p["indices"]).astype(int).reshape(-1, 3)
            if "__fam_" not in nd["name"]: yield nd["name"], v, t; continue
            who = acc(p["attributes"]["COLOR_0"])[:, 3][t[:, 0]]                      # one by one the materials that tools/make_merge.py put together
            room, fam = nd["name"].split("__fam_"); fam = fam.split("__")[0]; one = make_merge.families()[fam]; who = np.round(who * (255 if who.dtype.kind == "f" else 255 / np.iinfo(who.dtype).max)).astype(int)
            for k in np.unique(who): u, i = np.unique(t[who == k], return_inverse=True); yield room + "__" + one[k], v[u], i.reshape(-1, 3)

def rect(p):
    """smallest rectangle around points on the ground: centre, size, turn"""
    best = None
    for a in np.radians(np.arange(0, 90, 3)):
        c, s = np.cos(a), np.sin(a); q = p @ np.array([[c, -s], [s, c]]); lo, hi = q.min(0), q.max(0); ar = np.prod(hi - lo + 1e-4)
        if best is None or ar < best[0] - 1e-6: m = (lo + hi) / 2; best = (ar, np.array([c * m[0] - s * m[1], s * m[0] + c * m[1]]) if False else np.array([[c, -s], [s, c]]) @ m, hi - lo, a)
    return best[1:]

def run():
    dst = os.path.join(ROOT, "assets/tower/contacts.json"); only = next((a.split("=")[1].split(",") for a in sys.argv if a.startswith("--only=")), None); out = json.load(open(dst)) if only else {}
    for f, lv in LEVELS.items():
        if only and f not in only: continue
        parts = []; tops = []
        for name, v, t in meshes(os.path.join(ROOT, "assets", f + ".glb")):
            if any(name.startswith(s) or ("__" + s) in name for s in SKIP): continue
            _, inv = np.unique(np.round(v, 4), axis=0, return_inverse=True); inv = inv.ravel(); w = inv[t]; n = inv.max() + 1
            g = coo_matrix((np.ones(len(w) * 2), (np.r_[w[:, 0], w[:, 1]], np.r_[w[:, 1], w[:, 2]])), shape=(n, n)); _, lab = connected_components(g, directed=False); lt = lab[w[:, 0]]
            tri = v[t]; nr = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]); ar = np.linalg.norm(nr, axis=1) / 2; up = (np.abs(nr[:, 1]) > 0.995 * 2 * ar) & (ar > 0.004); tops.append(tri[up])
            o = np.argsort(lt); cut = np.r_[0, np.flatnonzero(np.diff(lt[o])) + 1, len(o)]
            for a, b in zip(cut[:-1], cut[1:]):
                p = v[np.unique(t[o[a:b]])]; lo, hi = p.min(0), p.max(0); d = hi - lo
                if 0.02 < max(d[0], d[2]) < 0.62 and min(d[0], d[2]) > 0.012 and 0.004 < d[1] < 1.3: parts.append((lo, hi, p, name))
        tops = np.concatenate(tops)
        for lid, y0 in lv.items():
            top = tops[(tops[:, :, 1].min(1) > y0 - 0.03) & (tops[:, :, 1].max(1) < y0 + HIGH[lid])]; ty = top[:, 0, 1]; found = []
            for lo, hi, p, name in parts:
                if not y0 - 0.03 < lo[1] < y0 + 2.1: continue
                foot = p[p[:, 1] < lo[1] + max(0.004, min(0.03, (hi[1] - lo[1]) * 0.25))][:, [0, 2]]; c = foot.mean(0); k = np.flatnonzero((np.abs(ty - lo[1]) < 0.007))
                if len(foot) < 3 or not len(k): continue
                w = np.sort(np.ptp(foot, axis=0)); high = hi[1] - lo[1]
                if high > 0.3 and w[0] < 0.05 and w[1] > 0.3 or high > 0.5 and w[1] < 0.14 and name.endswith(("oak", "oak_mid", "oak_slat", "walnut")): continue      # doors and slats belong to the furniture, their shade is baked
                a, b, d = (top[k][:, i][:, [0, 2]] for i in range(3)); cr = lambda u, w_: u[:, 0] * w_[:, 1] - u[:, 1] * w_[:, 0]; s1, s2, s3 = cr(b - a, c - a), cr(d - b, c - b), cr(a - d, c - d)
                hit = ((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0)); area = np.abs(cr(b - a, d - a)) / 2
                hit &= area > max(0.006, 0.8 * np.prod(np.ptp(foot, axis=0)))            # it stands on something wider than itself
                if hit.any(): found.append([ty[k[np.flatnonzero(hit)[0]]], hi[1], foot, name])
            # what overlaps on the same surface is one thing (cup and handle, foot and stem)
            more = True
            while more:
                more = False
                for i in range(len(found)):
                    for j_ in range(len(found) - 1, i, -1):
                        A, B = found[i], found[j_]
                        if abs(A[0] - B[0]) < 0.01 and (A[2].min(0) - 0.004 < B[2].max(0)).all() and (B[2].min(0) - 0.004 < A[2].max(0)).all() and (np.ptp(np.r_[A[2], B[2]], axis=0) < 0.7).all():
                            found[i] = [A[0], max(A[1], B[1]), np.r_[A[2], B[2]], A[3]]; del found[j_]; more = True
            l = []
            for y, h, foot, name in found:
                m, s, a = rect(foot); high = h - y
                if high < 0.012 or max(s) < 0.035: continue
                edge = float(np.clip(0.22 * high, 0.010, 0.045)); l.append((float(np.prod(s + 0.03) * min(high, 0.3)), [round(float(q), 3) for q in (m[0], y, m[1], s[0] + 2 * edge, s[1] + 2 * edge, a, np.clip(0.30 + 0.9 * high, 0.35, 0.50))], name))
            l.sort(key=lambda q: -q[0]); out[lid] = [q[1] for q in l[:MOST]]; print(lid, len(l), "things,", len(out[lid]), "kept; smallest", out[lid][-1][3:5] if l else "", {q[2] for q in l[:MOST]})
    json.dump(out, open(dst, "w"), separators=(",", ":"))

run()
