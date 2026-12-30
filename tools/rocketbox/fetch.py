#!/usr/bin/env python3
"""Copies chosen people out of a checkout of https://github.com/microsoft/Microsoft-Rocketbox (MIT licence).
   python3 -I fetch.py LIBRARY WORKDIR ASSETS id=Group/Name ...     WORKDIR gets what convert.gd needs, ASSETS the pictures the game uses."""
import glob, os, shutil, sys
from PIL import Image
lib, work, assets = sys.argv[1:4]
os.makedirs(assets, exist_ok=True)
for a in sys.argv[4:]:
    pid, name = a.split("="); base = os.path.basename(name); src = os.path.join(lib, "Assets/Avatars", name); o = os.path.join(work, "in", base); os.makedirs(o, exist_ok=True)
    shutil.copy(os.path.join(src, "Export", base + "_facial.fbx"), o)
    for f in glob.glob(src + "/Textures/*.tga"):
        kind = "_".join(os.path.basename(f)[:-4].split("_")[1:]); im = Image.open(f)
        if kind.endswith("specular"): im.convert("L").resize((512, 512), Image.LANCZOS).save(os.path.join(o, os.path.basename(f)[:-4] + ".png")); continue
        part, what = {"head_color": ("head", "a"), "body_color": ("body", "a"), "head_normal": ("head", "n"), "body_normal": ("body", "n"), "opacity_color": ("hair", "a"), "glasses_opacity_color": ("glasses", "a")}.get(kind, (None, None))
        if part is None: continue
        size = {"head_n": 1024, "body_n": 2048, "hair_a": 1024, "glasses_a": 256}.get(part + "_" + what, 2048)
        if max(im.size) > size: im = im.resize((size, max(1, size * im.size[1] // im.size[0])), Image.LANCZOS)
        im.convert("RGBA" if part in ("hair", "glasses") else "RGB").save(os.path.join(assets, f"{pid}_{part}_{what}.webp"), quality=94, method=5)
    print(pid, base, "ok")
