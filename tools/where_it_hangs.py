#!/usr/bin/env python3
"""Runs something of the game and, when it takes longer than it should, asks it where it is: every script function it is in, with the line.
   python3 tools/where_it_hangs.py GODOT SECONDS -- --headless --path . --fixed-fps 60 res://tests/runner.tscn -- --suite=NAME
It plays the editor's debugger: Godot reads messages from it even inside an endless loop. The output of the game is printed at the end (its last lines)."""
import socket, struct, subprocess, sys, tempfile, time

def pack(v):
    if isinstance(v, bool): return struct.pack('<II', 1, int(v))
    if isinstance(v, int): return struct.pack('<Iq', 2 | 1 << 16, v)
    if isinstance(v, str):
        b = v.encode(); return struct.pack('<II', 4, len(b)) + b + b'\0' * (-len(b) % 4)
    return struct.pack('<II', 28, len(v)) + b''.join(map(pack, v))

def unpack(b, o=0):
    t, = struct.unpack_from('<I', b, o); o += 4; k = t & 0xFFFF; wide = t >> 16 & 1
    if k == 0: return None, o
    if k == 1: return bool(struct.unpack_from('<I', b, o)[0]), o + 4
    if k == 2: return struct.unpack_from('<q' if wide else '<i', b, o)[0], o + (8 if wide else 4)
    if k == 3: return struct.unpack_from('<d' if wide else '<f', b, o)[0], o + (8 if wide else 4)
    if k in (4, 21):
        n, = struct.unpack_from('<I', b, o); o += 4; return b[o:o + n].decode('utf8', 'replace'), o + n + (-n % 4)
    if k == 28:
        n, = struct.unpack_from('<I', b, o); o += 4; l = []
        for _ in range(n & 0x7FFFFFFF): v, o = unpack(b, o); l.append(v)
        return l, o
    raise ValueError(k)

def main():
    i = sys.argv.index('--'); godot, limit, args = sys.argv[1], float(sys.argv[2]), sys.argv[i + 1:]
    srv = socket.socket(); srv.bind(('127.0.0.1', 0)); srv.listen(1); srv.settimeout(20)
    out = tempfile.TemporaryFile('w+'); p = subprocess.Popen([godot, '--remote-debug', 'tcp://127.0.0.1:%d' % srv.getsockname()[1]] + args, stdout=out, stderr=subprocess.STDOUT)
    c, _ = srv.accept(); c.settimeout(0.5); buf = b''; t0 = time.time(); asked = 0; found = False; step = True
    while p.poll() is None:
        try:
            d = c.recv(1 << 16)
            if not d: break
            buf += d
        except socket.timeout: pass
        while len(buf) >= 4 and len(buf) >= 4 + struct.unpack_from('<I', buf)[0]:
            n = struct.unpack_from('<I', buf)[0]; m = buf[4:4 + n]; buf = buf[4 + n:]
            try: v = unpack(m)[0]
            except Exception: continue
            if v and v[0] == 'debug_enter' and asked:
                q = pack(['step' if step else 'get_stack_dump', 1, []]); step = False; c.sendall(struct.pack('<I', len(q)) + q)      # the first stop is between two lines: one more step, then it knows where it is
            elif v and v[0] == 'stack_dump':
                l = v[-1]; print('IT IS HERE after %.0f s:' % (time.time() - t0), '' if len(l) > 3 else v); l = l[1:]
                for k in range(0, len(l) - 2, 3): print('   %s:%s  %s' % (l[k], l[k + 1], l[k + 2]))
                found = True; asked += 1
                if asked > 4: p.kill(); break
                q = pack(['continue', 1, []]); c.sendall(struct.pack('<I', len(q)) + q); time.sleep(0.7); step = True; q = pack(['core:break', 1, []]); c.sendall(struct.pack('<I', len(q)) + q)
        if not asked and time.time() - t0 > limit:
            asked = 1; q = pack(['core:break', 1, []]); c.sendall(struct.pack('<I', len(q)) + q)
        if time.time() - t0 > limit + 30: p.kill(); print('no answer'); break
    p.wait(); out.seek(0); l = out.read().splitlines(); print('exit %s after %.0f s' % (p.returncode, time.time() - t0)); print('\n'.join(l[-6:])); sys.exit(1 if found else 0)
main()
