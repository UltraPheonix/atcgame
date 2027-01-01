#!/usr/bin/env python3
"""Writes core/start_files.gd: the pictures, models, sounds and maps the game loads while it starts, and the scripts it compiles, both in that order. core/ahead.gd does it in the background.
   tools/start_files.py [godot program]      starts the game once with a window, as a player does (on Linux without a screen: xvfb-run), and three times without a picture, and listens to what it loads
   tools/start_files.py --log=FILE ...       takes the output of earlier starts: COMMAND below. The one with a window first, its order is the one of the game
Without a window there are no sounds and no birds, so one start needs it. The airport behind the menu is another one each time: an aircraft or a truck that not even half of the starts have seen is left out,
or it would be loaded for nothing nearly always."""
import collections, os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIND = ('.glb', '.png', '.webp', '.jpg', '.exr', '.res', '.tres', '.scn', '.tscn', '.ogg', '.wav', '.ttf', '.otf')
# No .gdshader: core/shaders.tres brings all of them. Asked for by themselves as well, each one that includes another file makes whoever needs it in the background (core/shaders.tres, a script) wait for the main
# thread, one picture each. If the main thread waits for that one at the same moment, the game stands still for ever (tests/start_files_test.gd).
OTHERS = ('res://.godot', 'res://core/main.tscn', 'res://core/shaders.tres', 'res://assets/ui/loading', 'res://assets/people')      # what core/main.gd asks for by itself
TRAFFIC = ('res://assets/aircraft', 'res://assets/vehicles')
COMMAND = [['--resolution', '320x180', '--quit-after', '22', '--', '--no-ahead', '--no-voice'], ['--headless', '--quit-after', '8']]
def start(how):
    godot = next((a for a in sys.argv[1:] if not a.startswith('--')), 'godot'); window = '--headless' not in how
    screen = ['xvfb-run', '-a', '-s', '-screen 0 320x180x24'] if window and sys.platform == 'linux' and not os.environ.get('DISPLAY') else []
    return subprocess.run(screen + [godot, '--verbose', '--path', ROOT, '--audio-driver', 'Dummy'] + how, capture_output=True, text=True, errors='replace').stdout
texts = [open(a[6:], errors='replace').read() for a in sys.argv[1:] if a.startswith('--log=')] or [start(COMMAND[0])] + [start(COMMAND[1]) for _ in range(3)]
def loaded(text): return re.findall(r'Loading resource: (res://[^\s:]+)', text)
def often(lists):
    n = collections.Counter(p for l in lists for p in set(l))
    return [p for p in dict.fromkeys(p for l in lists for p in l) if (n[p] * 2 >= len(lists) or not p.startswith(TRAFFIC)) and os.path.exists(os.path.join(ROOT, p[6:]))]
out = often([[p for p in loaded(t) if p.endswith(KIND) and not p.startswith(OTHERS)] for t in texts])
if len(out) < 50: sys.exit('only %d files found: did the game start?\n%s' % (len(out), texts[-1][-2000:]))
# the scripts that the parts of the airport load by themselves: everything after the first scene. What comes before it belongs to the autoloads and is there already.
code = often([[p for p in loaded(t.partition('Loading resource: res://core/main.tscn')[2]) if p.endswith('.gd') and p != 'res://core/main.gd' and not p.startswith('res://tests')] for t in texts])
if len(code) < 20: sys.exit('only %d scripts found: did the game start?\n%s' % (len(code), texts[-1][-2000:]))
if not any(p.endswith('.ogg') for p in out): print('no sounds: none of these starts had a window')
def block(name, l): return 'const %s := [\n' % name + ''.join('\t"%s",\n' % p for p in l) + ']\n'
with open(os.path.join(ROOT, 'core/start_files.gd'), 'w') as f:
    f.write('extends RefCounted\n## Written by tools/start_files.py: what the game loads while it starts, in that order (see core/ahead.gd).\n' + block('FILES', out) + '## and the scripts that are compiled meanwhile. Those they need themselves come with them.\n' + block('SCRIPTS', code))
print(len(out), 'files,', len(code), 'scripts')
