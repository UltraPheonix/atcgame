#!/usr/bin/env python3
"""What is in a finished game: sizes by kind, the largest files, files that are in it twice, and whether the graphics programs are in it.
   tools/pack_list.py FILE.pck | "Halden Tower.app" | HaldenTower.zip [how many of the largest]"""
import collections, io, os, re, struct, sys, zipfile
def pack(path):
    if os.path.isdir(path): return open(os.path.join(path, 'Contents/Resources/Halden Tower.pck'), 'rb')
    if path.endswith('.zip'): z = zipfile.ZipFile(path); return io.BytesIO(z.read(next(n for n in z.namelist() if n.endswith('.pck'))))
    return open(path, 'rb')
def files(f):
    magic, ver, _, _, _ = struct.unpack('<4sIIII', f.read(20))
    if magic != b'GDPC': sys.exit('this is not a Godot package')
    f.read(12)
    if ver >= 3: f.seek(struct.unpack('<Q', f.read(8))[0])
    else: f.read(64)
    out = []
    for _ in range(struct.unpack('<I', f.read(4))[0]):
        name = f.read(struct.unpack('<I', f.read(4))[0]).rstrip(b'\0').decode(); _, size = struct.unpack('<QQ', f.read(16)); out.append((name, size, f.read(16))); f.read(4)
    return out
if __name__ == '__main__':
    if len(sys.argv) < 2: sys.exit(__doc__)
    L = files(pack(sys.argv[1])); size, many, twice = collections.Counter(), collections.Counter(), collections.defaultdict(list)
    for name, n, md5 in L:
        k = re.sub(r'^.*-[0-9a-f]{32}', '', name) if '.godot/imported/' in name else '.' + name.split('/')[-1].split('.', 1)[-1]
        size[k] += n; many[k] += 1
        if n > 20000: twice[md5, n].append(name)
    print('%d files, %.0f MB' % (len(L), sum(size.values()) / 1e6))
    for k, v in size.most_common(14): print('  %-24s %5d %8.1f MB' % (k, many[k], v / 1e6))
    for name, n, _ in sorted(L, key=lambda x: -x[1])[:int(sys.argv[2]) if len(sys.argv) > 2 else 0]: print('  %8.2f MB  %s' % (n / 1e6, name))
    print('twice in it: %.1f MB' % (sum(n * (len(v) - 1) for (_, n), v in twice.items()) / 1e6))
    both = {n.rsplit('.', 2)[0] for n, _, _ in L if n.endswith(('.s3tc.ctex', '.bptc.ctex'))} & {n.rsplit('.', 2)[0] for n, _, _ in L if n.endswith(('.etc2.ctex', '.astc.ctex'))}
    if both: print('WARNING: %d pictures are in it in two forms' % len(both))
    p = collections.Counter(); s = 0
    for name, n, _ in L:
        if '.godot/shader_cache/' in name: p[name.split('.')[-2]] += 1; s += n
    print('graphics programs: ' + (', '.join('%d for %s' % (v, k) for k, v in p.items()) + ', %.0f MB' % (s / 1e6) if p else 'NONE, the first start on every computer will be long'))
