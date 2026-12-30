#!/usr/bin/env python3
"""Runs install.sh in a made-up Mac: stand-ins for the programs of macOS, a small web server that can lie, stall and break off."""
import json, http.server, threading, os, sys, subprocess, tempfile, shutil, hashlib, zipfile, time, signal, pathlib
HERE = pathlib.Path(__file__).resolve().parent
SCRIPT = sys.argv[1] if len(sys.argv) > 1 else str(HERE / "install.sh")
BASH = os.environ.get("TEST_BASH", "/bin/bash"); BENV = {k: v for k, v in os.environ.items() if k == "LD_LIBRARY_PATH"}
NAME = "Halden Tower"; fails = []; names = []

def app_zip(version, size=300_000, name=NAME, plist=True):
    p = tempfile.mktemp(suffix=".zip")
    with zipfile.ZipFile(p, "w") as z:
        if plist: z.writestr(f"{name}.app/Contents/Info.plist", f"version={version}\n")
        z.writestr(f"{name}.app/Contents/MacOS/{name}", os.urandom(size)); z.writestr(f"{name}.app/Contents/Resources/v", version)
    b = open(p, "rb").read(); os.unlink(p); return b

class Web:
    """files: name -> bytes. cut: break off the first N answers for the zip after some bytes."""
    def __init__(self, version="0.3.0", cut=0, blob=None, text=None, gone=False):
        self.blob = blob if blob is not None else app_zip(version); self.cut = cut; self.asked = []; self.ranges = 0
        self.text = text if text is not None else f"version {version}\nfile HaldenTower-{version}.zip\nsize {len(self.blob)}\nsha256 {hashlib.sha256(self.blob).hexdigest()}\n"
        web = self
        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def do_GET(self):
                web.asked.append(self.path)
                if gone: self.send_error(404); return
                if self.path.endswith("latest.txt"): b = web.text.encode(); self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b); return
                b = web.blob; at = 0; r = self.headers.get("Range")
                if r: at = int(r.split("=")[1].split("-")[0]); web.ranges += 1; self.send_response(206); self.send_header("Content-Range", f"bytes {at}-{len(b)-1}/{len(b)}")
                else: self.send_response(200)
                b = b[at:]; self.send_header("Content-Length", str(len(b))); self.end_headers()
                if web.cut > 0: web.cut -= 1; self.wfile.write(b[:len(b) // 3]); self.wfile.flush(); self.connection.close(); return
                self.wfile.write(b)
        self.s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=self.s.serve_forever, daemon=True).start(); self.url = f"http://127.0.0.1:{self.s.server_port}"

class Mac:
    def __init__(self, arch="arm64", macos="26.1", system="Darwin", seal="good", free=None, have=None, ditto="ok", mv_fail="", writable=True):
        self.d = pathlib.Path(tempfile.mkdtemp(prefix="mac")); self.apps = self.d / "Appli cations"; self.apps.mkdir(); self.home = self.d / "home"; self.home.mkdir(); b = self.d / "bin"; b.mkdir(); self.log = self.d / "log"
        def tool(n, body): p = b / n; p.write_text("#!/bin/sh\n" + body); p.chmod(0o755)
        tool("uname", f'[ "$1" = -s ] && echo {system} || echo {arch}\n'); tool("sysctl", "exit 1\n"); tool("sw_vers", f"echo {macos}\n")
        tool("plutil", 'sed -n "s/^version=//p" "$4" 2>/dev/null; [ -s "$4" ]\n')
        tool("ditto", "exit 1\n" if ditto == "bad" else 'python3 -I -m zipfile -e "$3" "$4"\n')
        tool("codesign", f'echo "codesign $*" >> "{self.log}"\n' + {"good": "exit 0\n", "again": 'case "$1" in --verify) exit 1;; esac\nexit 0\n', "never": "exit 1\n"}[seal])
        tool("open", f'echo "open $*" >> "{self.log}"\n')
        tool("pgrep", f'[ -e "{self.d}/open" ] || exit 1\ncat "{self.d}/open" | grep -E "$2" >/dev/null\n')      # like the real one: the pattern against the command line
        if shutil.which("shasum") is None: tool("shasum", 'sha256sum "$3"\n')
        tool("sleep", 'exec /bin/sleep 0.05\n')
        if free is not None: tool("df", f'echo "Filesystem 1024-blocks Used Available Capacity Mounted"; echo "/dev/x 1 1 {free} 1% /"\n')
        if mv_fail: tool("mv", f'case "$2" in *"{mv_fail}"*) if [ ! -e "{self.d}/mvonce" ]; then touch "{self.d}/mvonce"; exit 1; fi;; esac\nexec /bin/mv "$@"\n')
        if have: self.put(self.apps, have)
    def put(self, where, v): a = where / f"{NAME}.app" / "Contents"; a.mkdir(parents=True); (a / "Info.plist").write_text(f"version={v}\n"); (a / "marker").write_text("old")
    def run(self, web, *args, wait=True):
        e = {"PATH": f"{self.d}/bin:/usr/bin:/bin", "HOME": str(self.home), "HALDEN_FROM": web.url if web else "http://127.0.0.1:9", "HALDEN_APPS": str(self.apps), "no_proxy": "*", **BENV}
        p = subprocess.Popen([BASH, "-s", "--", *args], stdin=open(SCRIPT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=e, text=True, start_new_session=True)
        if not wait: return p
        self.out = p.communicate(timeout=60)[0]; self.code = p.returncode; return self
    def ver(self, where=None):
        p = (where or self.apps) / f"{NAME}.app" / "Contents/Info.plist"; return p.read_text().strip().split("=")[1] if p.exists() else None
    def play(self, where=None): (self.d / "open").write_text(f"{where or self.apps}/{NAME}.app/Contents/MacOS/{NAME} --x\n")
    def left(self): return [x.name for w in (self.apps, self.home / "Applications") if w.exists() for x in w.iterdir() if x.name != f"{NAME}.app"]
    def did(self): return self.log.read_text() if self.log.exists() else ""

def t(f): names.append(f); return f
def ok(c, what, m=None):
    if not c: fails.append(f"{cur}: {what}" + (f"\n      {m.out.strip()!r} code {m.code}" if m is not None and hasattr(m, 'out') else ""))

@t
def first_time():
    m = Mac(); w = Web(); m.run(w); ok(m.code == 0, "code", m); ok(m.ver() == "0.3.0", "installed", m); ok(m.left() == [], f"left behind {m.left()}"); ok("open " in m.did(), "opened"); ok("Not installed yet" in m.out and "Done." in m.out, "words", m)
@t
def update():
    m = Mac(have="0.2.9"); w = Web(); m.run(w); ok(m.ver() == "0.3.0", "updated", m); ok(not (m.apps / f"{NAME}.app/Contents/marker").exists(), "old files mixed in"); ok(m.left() == [], f"left {m.left()}"); ok("from 0.2.9 to 0.3.0" in m.out, "words", m)
@t
def from_the_downloads_folder():
    m = Mac(have="0.2.9"); w = Web(); f = m.home / "Downloads"; f.mkdir(); (f / "latest.txt").write_text(w.text); (f / "HaldenTower-0.3.0.zip").write_bytes(w.blob); w.url = f"file://{f}"; m.run(w); ok(m.code == 0 and m.ver() == "0.3.0" and m.left() == [], "from a folder", m)
class Page:
    """GitHub itself. files: does the release have the game in it? early: only a test release"""
    def __init__(self, files=True, early=True, flat=False):
        blob = app_zip("0.3.0"); text = f"version 0.3.0\nfile HaldenTower-0.3.0.zip\nsize {len(blob)}\nsha256 {hashlib.sha256(blob).hexdigest()}\n"; page = self
        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def do_GET(self):
                at = "/releases/download/Alpha/"; has = {at + "latest.txt": text.encode(), at + "HaldenTower-0.3.0.zip": blob} if files else {}
                if not early and files: has["/releases/latest/download/latest.txt"] = text.encode(); has["/releases/latest/download/HaldenTower-0.3.0.zip"] = blob
                urls = [{"name": k.split("/")[-1], "browser_download_url": page.url + k} for k in has if k.startswith(at)]
                has["/list"] = json.dumps([{"tag_name": "Empty", "assets": []}, {"tag_name": "Alpha", "assets": urls[::-1]}], indent=None if flat else 2).encode()
                b = has.get(self.path); self.send_response(200 if b is not None else 404); self.send_header("Content-Length", str(len(b or b""))); self.end_headers(); self.wfile.write(b or b"")
        self.s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=self.s.serve_forever, daemon=True).start(); self.url = f"http://127.0.0.1:{self.s.server_port}"
    def run(self, m):
        e = {"PATH": f"{m.d}/bin:/usr/bin:/bin", "HOME": str(m.home), "HALDEN_PAGE": self.url, "HALDEN_LIST": self.url + "/list", "HALDEN_APPS": str(m.apps), "no_proxy": "*", **BENV}
        p = subprocess.run([BASH], stdin=open(SCRIPT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=e, text=True, timeout=60); m.out = p.stdout; m.code = p.returncode; return m
@t
def only_a_test_release():
    for flat in (False, True): m = Page(flat=flat).run(Mac(have="0.2.0")); ok(m.code == 0 and m.ver() == "0.3.0" and m.left() == [], "a test release is not found", m)
@t
def finished_release():
    m = Page(early=False).run(Mac()); ok(m.code == 0 and m.ver() == "0.3.0", "the finished release", m)
@t
def release_without_files():
    m = Page(files=False).run(Mac(have="0.2.0")); ok(m.code != 0 and m.ver() == "0.2.0" and "no files in it" in m.out and m.left() == [], "says what is wrong", m)
@t
def nothing_to_do():
    m = Mac(have="0.3.0"); w = Web(); m.run(w); ok(m.code == 0 and "already have the newest" in m.out, "says so", m); ok(not any("zip" in a for a in w.asked), "downloaded for nothing"); ok((m.apps / f"{NAME}.app/Contents/marker").exists(), "touched it")
@t
def newer_than_published():
    m = Mac(have="0.10.0"); w = Web(version="0.9.1"); m.run(w); ok(m.ver() == "0.10.0", "went back to an older version", m)
@t
def ten_is_more_than_nine():
    m = Mac(have="0.9.1"); w = Web(version="0.10.0"); m.run(w); ok(m.ver() == "0.10.0", "0.10.0 not seen as newer", m)
@t
def again():
    m = Mac(have="0.3.0"); w = Web(); m.run(w, "--again"); ok(m.ver() == "0.3.0" and not (m.apps / f"{NAME}.app/Contents/marker").exists(), "not repaired", m)
@t
def check_only():
    m = Mac(have="0.2.0"); w = Web(); m.run(w, "--check"); ok(m.code == 0 and "0.2.0" in m.out and "0.3.0" in m.out, "words", m); ok(m.ver() == "0.2.0" and "open" not in m.did(), "did something")
@t
def no_open():
    m = Mac(); w = Web(); m.run(w, "--no-open"); ok("open " not in m.did(), "opened anyway")
@t
def broken_off_and_resumed():
    m = Mac(have="0.2.0"); w = Web(cut=2); m.run(w); ok(m.ver() == "0.3.0", "not finished", m); ok(w.ranges >= 2, f"started over ({w.ranges})")
@t
def breaks_off_for_ever():
    m = Mac(have="0.2.0"); w = Web(cut=99); m.run(w); ok(m.code != 0 and m.ver() == "0.2.0", "old version", m); ok(m.left() == [], f"left {m.left()}"); ok("Nothing was changed" in m.out, "words", m)
@t
def damaged():
    w = Web(); w.blob = w.blob[:-1] + b"x"; m = Mac(have="0.2.0"); m.run(w); ok(m.code != 0 and m.ver() == "0.2.0" and "damaged" in m.out, "accepted", m); ok(m.left() == [], f"left {m.left()}")
@t
def offline():
    m = Mac(have="0.2.0"); m.run(None); ok(m.code != 0 and m.ver() == "0.2.0" and "can't reach" in m.out, "words", m)
@t
def no_release_yet():
    m = Mac(); m.run(Web(gone=True)); ok(m.code != 0 and m.left() == [] and m.ver() is None, "did something", m)
@t
def nonsense_from_the_web():
    for x in ("<html>hello</html>", "", "version 0.3.0\nfile ../../x\nsize 5\nsha256 " + "a" * 64, "version 0.3.0\nfile a.zip\nsize 5\nsha256 zz", "version $(touch /tmp/pwn)\nfile a.zip\nsize 5\nsha256 " + "a" * 64, "version 0.3.0\nfile -rf\nsize 5\nsha256 " + "a" * 64):
        m = Mac(have="0.2.0"); m.run(Web(text=x)); ok(m.code != 0 and m.ver() == "0.2.0" and m.left() == [], f"took {x[:40]!r}", m)
@t
def windows_line_ends():
    w = Web(); w.text = w.text.replace("\n", "\r\n"); m = Mac(); m.run(w); ok(m.ver() == "0.3.0", "failed", m)
@t
def no_space():
    m = Mac(have="0.2.0", free=100); m.run(Web()); ok(m.code != 0 and m.ver() == "0.2.0" and "free space" in m.out, "went on", m); ok(m.left() == [], f"left {m.left()}")
@t
def not_a_mac_intel_old():
    for kw, word in (({"system": "Linux"}, "only for Macs"), ({"arch": "x86_64"}, "Apple chip"), ({"macos": "11.7.1"}, "macOS 12")):
        m = Mac(**kw); m.run(Web()); ok(m.code != 0 and word in m.out and m.ver() is None, word, m)
@t
def seal_made_again():
    m = Mac(have="0.2.0", seal="again"); m.run(Web()); ok(m.ver() == "0.3.0" and "--force" in m.did(), "not sealed again", m)
@t
def seal_impossible():
    m = Mac(have="0.2.0", seal="never"); m.run(Web()); ok(m.code != 0 and m.ver() == "0.2.0" and m.left() == [], "changed", m)
@t
def cannot_unpack():
    m = Mac(have="0.2.0", ditto="bad"); m.run(Web()); ok(m.code != 0 and m.ver() == "0.2.0" and m.left() == [], "changed", m)
@t
def not_the_game():
    b = app_zip("0.3.0", name="Other"); w = Web(blob=b); m = Mac(have="0.2.0"); m.run(w); ok(m.code != 0 and m.ver() == "0.2.0" and m.left() == [], "changed", m)
@t
def swap_fails_half_way():
    m = Mac(have="0.2.0", mv_fail="Appli cations/Halden Tower.app"); m.run(Web()); ok(m.code != 0 and m.ver() == "0.2.0", "the old version is gone", m); ok(m.left() == [], f"left {m.left()}")
@t
def interrupted_in_the_swap():
    m = Mac(have="0.2.0"); b = m.d / "bin/mv"; b.write_text(f'#!/bin/sh\n/bin/mv "$@"\ncase "$2" in *old.app) kill -INT $PPID; /bin/sleep 0.3;; esac\n'); b.chmod(0o755); m.run(Web()); ok(m.code != 0 and m.ver() == "0.2.0" and m.left() == [], f"the game is gone, left {m.left()}", m)
@t
def old_cannot_be_moved():
    m = Mac(have="0.2.0", mv_fail="old.app"); m.run(Web()); ok(m.code != 0 and m.ver() == "0.2.0" and m.left() == [], "changed", m)
@t
def waits_while_you_play():
    m = Mac(have="0.2.0"); m.play(); p = m.run(Web(), wait=False); time.sleep(2.0); ok(p.poll() is None and m.ver() == "0.2.0", "did not wait"); (m.d / "open").unlink(); out = p.communicate(timeout=30)[0]; ok(m.ver() == "0.3.0" and "quit it" in out, f"did not go on {out!r}")
@t
def waits_in_a_folder_with_odd_signs():
    m = Mac(have="0.2.0"); o = m.d / "Games (new) [1]+$x.y"; o.mkdir(); m.put(o, "0.2.0"); m.play(o); p = m.run(Web(), "--app", str(o / f"{NAME}.app"), wait=False); time.sleep(1.5); ok(p.poll() is None and m.ver(o) == "0.2.0", "swapped it while somebody plays"); (m.d / "open").unlink(); p.communicate(timeout=30); ok(m.ver(o) == "0.3.0", "did not go on")
@t
def stopped_by_the_player():
    m = Mac(have="0.2.0"); m.play(); p = m.run(Web(), wait=False); time.sleep(1.5); os.killpg(p.pid, signal.SIGINT); out = p.communicate(timeout=30)[0]; ok(p.returncode != 0 and m.ver() == "0.2.0" and m.left() == [], f"left {m.left()} {out!r}")
@t
def lives_in_the_home_folder():
    m = Mac(); m.put(m.home / "Applications", "0.2.0"); m.run(Web()); ok(m.ver(m.home / "Applications") == "0.3.0" and m.ver() is None, "wrong place", m); ok(m.left() == [], f"left {m.left()}")
@t
def script_breaks_off():
    s = open(SCRIPT).read()
    for part in (0.3, 0.6, 0.9, 0.99):
        m = Mac(have="0.2.0"); e = {"PATH": f"{m.d}/bin:/usr/bin:/bin", "HOME": str(m.home), "HALDEN_FROM": Web().url, "HALDEN_APPS": str(m.apps), **BENV}
        subprocess.run([BASH], input=s[:int(len(s) * part)], text=True, env=e, capture_output=True); ok(m.ver() == "0.2.0" and m.left() == [] and m.did() == "", f"half a script did something ({part})")
@t
def the_copy_that_asked():
    m = Mac(have="0.1.0"); o = m.d / "some where"; o.mkdir(); m.put(o, "0.2.0"); m.run(Web(), "--app", str(o / f"{NAME}.app")); ok(m.ver(o) == "0.3.0" and m.ver() == "0.1.0", "wrong copy", m); ok([x.name for x in o.iterdir()] == [f"{NAME}.app"], "left something")
@t
def a_copy_that_is_not_there():
    for x in ("/", "", str(pathlib.Path("/nowhere") / f"{NAME}.app"), "relative/Halden Tower.app", "/etc"):
        m = Mac(have="0.2.0"); m.run(Web(), "--app", x); ok(m.ver() == "0.3.0" and m.left() == [], f"--app {x!r}", m)
@t
def unknown_option():
    m = Mac(have="0.2.0"); m.run(Web(), "--what"); ok(m.code != 0 and m.ver() == "0.2.0", "went on", m)

for f in names: cur = f.__name__; 
for f in names:
    cur = f.__name__
    try: f()
    except Exception as x: fails.append(f"{cur}: {type(x).__name__} {x}")
print(f"{len(names)} tests, {len(fails)} failures, {subprocess.run([BASH, '--version'], env=BENV, capture_output=True, text=True).stdout.splitlines()[0]}")
for x in fails: print("  FAIL", x)
for d in pathlib.Path(tempfile.gettempdir()).glob("mac????????"): shutil.rmtree(d, ignore_errors=True)
sys.exit(1 if fails else 0)
