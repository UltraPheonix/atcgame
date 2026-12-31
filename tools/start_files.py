#!/usr/bin/env python3
"""Writes core/start_files.gd: the pictures, models, sounds and maps the game loads while it starts, in that order. core/ahead.gd loads them in the background.
   tools/start_files.py [godot program]      starts the game without a picture and listens to what it loads (about half a minute)
   tools/start_files.py --log=FILE           takes the output of an earlier "godot --headless --verbose --path . --quit-after 8" """
import os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIND = ('.glb', '.png', '.webp', '.jpg', '.exr', '.res', '.tres', '.scn', '.tscn', '.ogg', '.wav', '.gdshader', '.ttf', '.otf')
log = next((a[6:] for a in sys.argv[1:] if a.startswith('--log=')), '')
if log: text = open(log, errors='replace').read()
else:
    godot = next((a for a in sys.argv[1:] if not a.startswith('--')), 'godot')
    text = subprocess.run([godot, '--headless', '--verbose', '--path', ROOT, '--audio-driver', 'Dummy', '--quit-after', '8'], capture_output=True, text=True, errors='replace').stdout
seen, out = set(), []
for p in re.findall(r'Loading resource: (res://[^\s:]+)', text):
    if p in seen or not p.endswith(KIND) or p.startswith(('res://.godot', 'res://core/main.tscn', 'res://core/shaders.tres', 'res://assets/ui/loading')): continue
    seen.add(p)
    if os.path.exists(os.path.join(ROOT, p[6:])): out.append(p)
if len(out) < 50: sys.exit('only %d files found: did the game start?\n%s' % (len(out), text[-2000:]))
with open(os.path.join(ROOT, 'core/start_files.gd'), 'w') as f:
    f.write('extends RefCounted\n## Written by tools/start_files.py: what the game loads while it starts, in that order (see core/ahead.gd).\nconst FILES := [\n' + ''.join('\t"%s",\n' % p for p in out) + ']\n')
print(len(out), 'files')
