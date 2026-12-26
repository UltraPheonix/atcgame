"""Distance from the nearest pavement for the grass shader: assets/airfield/edges.png (L8, sqrt(m / 40)). Input: tests/pavement_dump_test.gd --out=FILE"""
import sys, os, numpy as np
from PIL import Image, ImageDraw
import scipy.ndimage as ndi
X0, Z0, W, H = -2350.0, -1280.0, 4700.0, 1960.0; NX, NY = 4096, 1708; S = 2
t = np.fromfile(sys.argv[1], np.float32).reshape(-1, 3, 2); im = Image.new("L", (NX * S, NY * S)); d = ImageDraw.Draw(im)
for q in t: d.polygon([((x - X0) / W * NX * S, (z - Z0) / H * NY * S) for x, z in q], fill=255, outline=255)
m = np.asarray(im) > 127; dist = ndi.distance_transform_edt(~m, sampling=(H / (NY * S), W / (NX * S)))
dist = dist.reshape(NY, S, NX, S).mean((1, 3)); out = os.path.join(os.path.dirname(__file__), "../assets/airfield/edges.png")
Image.fromarray((np.sqrt(np.clip(dist / 40, 0, 1)) * 255 + .5).astype(np.uint8), "L").save(out); print("edges", dist.max(), m.mean())
