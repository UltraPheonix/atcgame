#!/usr/bin/env python3
"""Puts everything Phonon needs besides its two networks into one file, tables.bin, for tools/voice_host/phonon.h.
  phonon_pack.py BUNDLE VOICES PROJECTION LIST OUT
BUNDLE      folder of the official Core ML package phonon-31m-en (tokenizer.json, host.safetensors)
VOICES      folder with the files voices/ID.safetensors of gradium/phonon-voices
PROJECTION  flow_lm.condition_provider.conditioners.speaker_wavs.output_proj.weight of model.safetensors, as it stands there (bfloat16, 512 x 512)
LIST        the voices to take, one a line: ID <tab> name
Changed by us: the voices are multiplied with PROJECTION beforehand and kept in half precision, the table of word pieces is stored as bfloat16 (what it was made from)."""
import json, struct, sys
import numpy as np

def tensors(path):
    d = open(path, "rb").read(); n = struct.unpack("<Q", d[:8])[0]; j = json.loads(d[8:8 + n])
    return {k: np.frombuffer(d[8 + n + v["data_offsets"][0]:8 + n + v["data_offsets"][1]], "<f4").reshape(v["shape"]) for k, v in j.items() if k != "__metadata__"}

bundle, voices, projection, names, out = sys.argv[1:]
vocab = json.load(open(bundle + "/tokenizer.json"))["model"]["vocab"]; host = tensors(bundle + "/host.safetensors")
P = (np.frombuffer(open(projection, "rb").read(), "<u2").astype("<u4") << 16).view("<f4").reshape(512, 512)
who = [l.rstrip("\n").split("\t")[:2] for l in open(names, encoding="utf8") if l.strip() and l[0] != "#"]
pieces = b"".join(p.replace("\0", "\1").encode() + b"\0" for p, _ in vocab); embed = host["flow_lm.conditioner.embed.weight"].astype("<f4")[:len(vocab)]; assert embed.shape == (len(vocab), 512)      # the last row is for a piece it does not know
bf = (embed.view("<u4") >> 16).astype("<u2"); assert ((bf.astype("<u4") << 16).view("<f4") == embed).all(), "the table is not bfloat16"
rows = b"".join((tensors(f"{voices}/{i}.safetensors")["speaker_wavs"][0].T @ P.T).astype("<f2").tobytes() for i, _ in who)
with open(out, "wb") as f:
    f.write(b"HTVOICE1" + struct.pack("<4I", len(vocab), len(who), len(pieces), 0))
    f.write(host["flow_lm.bos_emb"].astype("<f4").tobytes() + host["flow_lm.conditions"].astype("<f4").tobytes() + host["flow_lm.input_linear.weight"].astype("<f4").tobytes())
    f.write(np.array([s for _, s in vocab], "<f4").tobytes() + bf.tobytes() + b"".join(n.encode()[:23].ljust(24, b"\0") for _, n in who) + rows + pieces)
print(len(who), "voices,", len(vocab), "word pieces")
