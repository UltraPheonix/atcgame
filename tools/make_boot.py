#!/usr/bin/env python3
"""Writes assets/ui/boot.png: what the window shows while the engine reads the scripts, before anything of the game runs (project.godot, boot_splash).
It is the loading picture (assets/ui/loading.jpg) with the shade that core/loading.gd lays over it, without the writing, so that the writing simply appears on it. The engine reads only PNG there.
Run it again after a new loading picture: python3 tools/make_boot.py        (tests/start_picture_test.gd compares the two)"""
import os
import numpy as np
from PIL import Image
UI = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'ui')
a = np.asarray(Image.open(os.path.join(UI, 'loading.jpg')).convert('RGB')).astype(np.float64); h = a.shape[0]
n = 10; top = 0.52                                       # as in core/loading.gd: ten strips, each from the strength of a smooth step to that of the next
at = np.clip(((np.arange(h) + 0.5) / h - top) / (1.0 - top), 0.0, 1.0) * n; i = np.minimum(np.floor(at), n - 1); s = lambda x: x * x * (3.0 - 2.0 * x)
k = 0.94 * (s(i / n) + (s((i + 1) / n) - s(i / n)) * (at - i)); dark = np.array([0.02, 0.025, 0.03]) * 255.0
out = a * (1.0 - k[:, None, None]) + dark * k[:, None, None]
Image.fromarray(np.round(out).astype(np.uint8)).save(os.path.join(UI, 'boot.png'), optimize=True); print(os.path.getsize(os.path.join(UI, 'boot.png')) // 1000, 'kB')
