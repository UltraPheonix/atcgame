#!/usr/bin/env python3
"""Runs install.sh in a made-up Mac: stand-ins for the programs of macOS, a small web server that can lie, stall and break off.
Then tools/release.sh with made-up files and a made-up GitHub: does it refuse half releases? (The setup for Windows has a test of its own, test_windows_setup.py.)"""
import json, struct, http.server, threading, os, sys, subprocess, tempfile, shutil, hashlib, zipfile, time, signal, pathlib
HERE = pathlib.Path(__file__).resolve().parent
SCRIPT = sys.argv[1] if len(sys.argv) > 1 else str(HERE.parent / "install.sh")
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

WINDOWS = "windows_file HaldenTower-0.3.0-Setup.exe\nwindows_size 600000001\nwindows_sha256 " + "b" * 64 + "\n"
@t
def a_release_for_both_systems():
    w = Web(); w.text += WINDOWS; m = Mac(have="0.2.0"); m.run(w); ok(m.code == 0 and m.ver() == "0.3.0" and not any("Setup" in x for x in w.asked), "does not take the Mac app: %s" % w.asked, m)
    w = Web(); lines = w.text.split("\n"); w.text = lines[0] + "\n" + WINDOWS + "\n".join(lines[1:]); m = Mac(have="0.2.0"); m.run(w); ok(m.code == 0 and m.ver() == "0.3.0", "the lines for Windows first", m)

# ---------------------------------------------------------------- tools/release.sh
GH = r'''#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]; D = os.environ["GH_STATE"]; S = json.load(open(D)); url = next(x for x in a[1:] if "repos/" in x); f = dict(x.split("=", 1) for i, x in enumerate(a) if i and a[i - 1] in ("-f", "-F")); method = a[a.index("--method") + 1] if "--method" in a else "POST" if f else "GET"
S["log"].append(method + " " + url + " " + json.dumps(f)); out = ""; code = 0
if url.endswith("releases?per_page=100"): out = S.get("there", "")
elif method == "POST" and url.endswith("/releases"): S["draft"] = f["draft"]; S["tag"] = f["tag_name"]; out = "77"
elif "/assets?name=" in url:
    n = url.split("name=")[1]; z = os.path.getsize(a[a.index("--input") + 1])
    if n == S.get("fails"): code = 1
    else: S["files"][n] = z - (n == S.get("short")); out = "uploaded %s %d" % (n, z)
elif url.endswith("/assets?per_page=100"): out = "\n".join("%s %d" % x for x in S["files"].items())
elif method == "PATCH": S["draft"] = f["draft"]; out = "https://example.org/release"
else: code = 9
json.dump(S, open(D, "w")); print(out); sys.exit(code)
'''
class Works:
    """A small project with both halves of version 0.3.0 in build/release"""
    def __init__(self):
        self.d = pathlib.Path(tempfile.mkdtemp(prefix="mac")); r = self.r = self.d / "work"; (r / "tools").mkdir(parents=True); (r / "installer").mkdir(); (r / "bin").mkdir(); self.o = r / "build/release"; self.o.mkdir(parents=True)
        shutil.copy(HERE.parent / "tools/release.sh", r / "tools/release.sh"); (r / "project.godot").write_text('config/version="0.3.0"\n'); (r / "export_presets.cfg").write_text('application/short_version="0.3.0"\n'); (r / "installer/notes.md").write_text("New in 0.3.0\n"); (r / ".gitignore").write_text("build/\nbin/\nstate\n")
        (r / "bin/gh").write_text(GH); (r / "bin/gh").chmod(0o755); self.state = r / "state"; self.set()
        for c in [["init", "-q", "-b", "main"], ["add", "-A"], ["-c", "user.name=x", "-c", "user.email=x@example.org", "commit", "-q", "-m", "x"], ["init", "-q", "--bare", str(self.d / "hub")], ["remote", "add", "origin", str(self.d / "hub")], ["push", "-q", "origin", "main"]]: self.git(*c)
        self.commit = self.git("rev-parse", "HEAD"); self.mac(); self.windows()
    def git(self, *a): return subprocess.run(["git", *a], cwd=self.r, check=True, stdout=subprocess.PIPE, text=True, env={"PATH": "/usr/bin:/bin", "HOME": str(self.d), "GIT_CONFIG_NOSYSTEM": "1"}).stdout.strip()
    def set(self, **k): self.state.write_text(json.dumps({"log": [], "files": {}, **k}))
    def got(self): return json.loads(self.state.read_text())
    def facts(self, name, *keys, **more):
        lines = [f"version {more.get('version', '0.3.0')}"]
        for k, f in keys: b = (self.o / f).read_bytes(); q = "" if k == "file" else k + "_"; lines += [f"{k} {f}", f"{q}size {len(b)}", f"{q}sha256 {hashlib.sha256(b).hexdigest()}"]
        (self.o / name).write_text("\n".join(lines + [f"commit {more.get('commit', self.commit)}"]) + "\n")
    def mac(self, dmg=True, **more):
        import plistlib
        A = "Halden Tower.app/Contents/"
        with zipfile.ZipFile(self.o / "HaldenTower-0.3.0.zip", "w") as z:
            for f in ["MacOS/Halden Tower", "_CodeSignature/CodeResources", "Resources/Halden Tower.pck", "Resources/CREDITS.md", "Resources/NOTICES.txt", "Resources/voices/voice_host.bin", "Resources/voices/voices.bin", "Resources/voices/LICENSE.txt", "Frameworks/libonnxruntime.dylib", "Frameworks/libsherpa-onnx-c-api.dylib"]:
                i = zipfile.ZipInfo(A + f); i.create_system = 3; i.external_attr = 0o100755 << 16; z.writestr(i, struct.pack("<II", 0xfeedfacf, 0x0100000c) + b"x" * 90)
            z.writestr(A + "Info.plist", plistlib.dumps({"CFBundleShortVersionString": "0.3.0"}))
        (self.o / "HaldenTower-0.3.0.dmg").write_bytes(b"image" * 9); self.facts("mac.txt", ("file", "HaldenTower-0.3.0.zip"), *([("image", "HaldenTower-0.3.0.dmg")] if dmg else []), **more)
    def windows(self, **more):
        def pe(sub): b = bytearray(400); b[:2] = b"MZ"; struct.pack_into("<I", b, 60, 128); b[128:132] = b"PE\0\0"; struct.pack_into("<H", b, 132, 0x8664); struct.pack_into("<H", b, 128 + 24 + 68, sub); return bytes(b) + b"".join((k + "\0" + v + "\0").encode("utf-16-le") for k, v in [("ProductName", "Halden Tower"), ("ProductVersion", "0.3.0.0")]) + b"\0" * 90
        with zipfile.ZipFile(self.o / "HaldenTower-0.3.0-Windows.zip", "w") as z:
            for f in ["Halden Tower.exe", "Halden Tower.pck", "CREDITS.md", "NOTICES.txt", "voices/voice_host.exe", "voices/onnxruntime.dll", "voices/sherpa-onnx-c-api.dll", "voices/voices.bin", "voices/LICENSE.txt"]: z.writestr("Halden Tower/" + f, pe(2 if "Halden Tower.exe" in f else 3))
        (self.o / "HaldenTower-0.3.0-Setup.exe").write_bytes(pe(2)); self.facts("windows.txt", ("file", "HaldenTower-0.3.0-Setup.exe"), ("zip", "HaldenTower-0.3.0-Windows.zip"), **more)
    def run(self, *a):
        p = subprocess.run([BASH, str(self.r / "tools/release.sh"), *a], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env={"PATH": f"{self.r}/bin:/usr/bin:/bin", "HOME": str(self.d), "GH_STATE": str(self.state), **BENV}); self.out = p.stdout; self.code = p.returncode; return self
    def refused(self, why): self.run("publish"); g = self.got(); return self.code != 0 and why in self.out and g.get("draft", "true") == "true" and not any(x.startswith("PATCH") for x in g["log"])

@t
def release_complete():
    w = Works(); w.run("check"); lines = (w.o / "latest.txt").read_text().split("\n") if (w.o / "latest.txt").exists() else []
    ok(w.code == 0 and [x.split(" ")[0] for x in lines] == ["version", "file", "size", "sha256", "windows_file", "windows_size", "windows_sha256", ""] and lines[1] == "file HaldenTower-0.3.0.zip" and lines[4] == "windows_file HaldenTower-0.3.0-Setup.exe", "latest.txt %s" % lines, w)
    w.run("publish"); g = w.got(); want = {f: (w.o / f).stat().st_size for f in ["HaldenTower-0.3.0.zip", "HaldenTower-0.3.0.dmg", "HaldenTower-0.3.0-Setup.exe", "HaldenTower-0.3.0-Windows.zip", "latest.txt"]}
    ok(w.code == 0 and g["files"] == want and g["draft"] == "false" and g["tag"] == "v0.3.0" and g["log"][-1].startswith("PATCH"), "published %s" % g, w)
@t
def release_half():
    w = Works(); (w.o / "windows.txt").unlink(); ok(w.refused("windows.txt is missing") and not w.got()["log"], "only the Mac", w)
    w = Works(); (w.o / "mac.txt").unlink(); ok(w.refused("mac.txt is missing") and not w.got()["log"], "only Windows", w)
    w = Works(); w.mac(dmg=False); ok(w.refused("dmg is missing") and not w.got()["log"], "no disk image", w)
    w = Works(); (w.o / "HaldenTower-0.3.0-Windows.zip").unlink(); w.run("publish"); g = w.got(); ok(w.code == 0 and g["draft"] == "false" and "HaldenTower-0.3.0-Setup.exe" in g["files"] and "HaldenTower-0.3.0-Windows.zip" not in g["files"], "the zip for Windows may be left out, the setup not", w)
    w = Works(); (w.o / "HaldenTower-0.3.0-Setup.exe").unlink(); ok(w.refused("is missing"), "no setup for Windows", w)
@t
def release_mixed():
    w = Works(); w.windows(commit="0" * 40); ok(w.refused("different commits"), "halves of different commits", w)
    w = Works(); w.mac(commit="0" * 40); w.windows(commit="0" * 40); ok(w.refused("made from"), "files of an older commit", w)
    w = Works(); w.windows(version="0.2.9"); ok(w.refused("build again"), "another version", w)
    w = Works(); f = w.o / "HaldenTower-0.3.0-Setup.exe"; b = bytearray(f.read_bytes()); b[-1] ^= 1; f.write_bytes(b); ok(w.refused("is not the file"), "a damaged setup", w)
@t
def release_not_from_the_page():
    w = Works(); (w.r / "project.godot").write_text('config/version="0.3.0"\n\n'); ok(w.refused("made from"), "changes that are not committed", w)
    w = Works(); w.git("-c", "user.name=x", "-c", "user.email=x@example.org", "commit", "-q", "--allow-empty", "-m", "y"); w.commit = w.git("rev-parse", "HEAD"); w.mac(); w.windows(); ok(w.refused("push this commit"), "a commit that is not pushed", w)
    w = Works(); (w.r / "export_presets.cfg").write_text('application/short_version="0.2.9"\n'); ok(w.refused("export_presets.cfg says"), "two versions", w)
@t
def release_github_says_no():
    w = Works(); w.set(there="5 false"); ok(w.refused("published already"), "the number is taken", w)
    w = Works(); w.set(there="5 true"); ok(w.refused("unfinished release"), "an unfinished one is there", w)
    w = Works(); w.set(fails="HaldenTower-0.3.0-Setup.exe"); ok(w.refused("could not be uploaded"), "an upload breaks off", w)
    w = Works(); w.set(short="HaldenTower-0.3.0.dmg"); ok(w.refused("does not have the same files"), "a file arrives too short", w)

for f in names:
    cur = f.__name__
    try: f()
    except Exception as x: fails.append(f"{cur}: {type(x).__name__} {x}")
print(f"{len(names)} tests, {len(fails)} failures, {subprocess.run([BASH, '--version'], env=BENV, capture_output=True, text=True).stdout.splitlines()[0]}")
for x in fails: print("  FAIL", x)
for d in pathlib.Path(tempfile.gettempdir()).glob("mac????????"): shutil.rmtree(d, ignore_errors=True)
sys.exit(1 if fails else 0)
