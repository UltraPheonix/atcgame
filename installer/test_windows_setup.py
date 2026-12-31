#!/usr/bin/env python3
"""Tries the setup for Windows (installer/windows.nsi) with two small stand-ins for the game, versions 1.0.0 and 1.1.0: install, update, a game that is open, a swap that was cut off, remove.
   python3 -I installer/test_windows_setup.py make FOLDER                 builds the stand-ins and their setups (needs makensis, any system)
   python3 -I installer/test_windows_setup.py run FOLDER [--wine PROGRAM]  runs them: on Windows, or on Linux with wine and a display (xvfb)
   python3 -I installer/test_windows_setup.py real SETUP.exe [--wine PROGRAM]  installs the real game, starts it (tools/try_game.py), and removes it
On Windows it installs into the real folders of this user and removes everything again, so there it only runs on a build machine (CI=true)."""
import glob, os, shutil, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); NAME = "Halden Tower"; KEY = r"Software\Microsoft\Windows\CurrentVersion\Uninstall\HaldenTower"
THINGS = [NAME + ".exe", NAME + ".pck", "voices", "CREDITS.md", "NOTICES.txt"]
STAND_IN = r'''Unicode true
Name "stand-in"
OutFile "%s"
SilentInstall silent
RequestExecutionLevel user
!include FileFunc.nsh
Section
  ${GetParameters} $1
  FileOpen $0 "$APPDATA\halden-started.txt" a
  FileSeek $0 0 END
  FileWrite $0 "%s $1$\r$\n"
  FileClose $0
  IntOp $1 $1 * 1000
  Sleep $1
SectionEnd
'''

def make(folder):
    os.makedirs(folder, exist_ok=True)
    for v, mb in [("1.0.0", 10), ("1.1.0", 10), ("1.2.0", 900000000)]:
        d = os.path.join(folder, "from-" + v); os.makedirs(d + "/voices", exist_ok=True); nsi = os.path.join(folder, "standin.nsi")
        for exe in [NAME + ".exe", "voices/voice_host.exe"]:
            open(nsi, "w").write(STAND_IN % (os.path.join(d, exe), v)); subprocess.run(["makensis", "-V1", nsi], check=True)
        open(d + "/" + NAME + ".pck", "w").write("package " + v); open(d + "/voices/model.onnx", "wb").write(os.urandom(2_000_000)); open(d + "/CREDITS.md", "w").write("c"); open(d + "/NOTICES.txt", "w").write("n")
        subprocess.run(["makensis", "-V2", "-DVERSION=" + v, "-DFROM=" + os.path.abspath(d), "-DMB=%d" % mb, "-DOUT=" + os.path.abspath(folder) + "/setup-%s.exe" % v, HERE + "/windows.nsi"], check=True)
        shutil.rmtree(d); os.remove(nsi)

class World:
    def __init__(self, folder, wine):
        self.wine = [wine] if wine else []; self.folder = os.path.abspath(folder); self.fails = 0; self.n = 0
        if wine:
            out = subprocess.run([wine, "cmd", "/c", "echo %LOCALAPPDATA%&echo %APPDATA%&echo %USERPROFILE%"], stdout=subprocess.PIPE, text=True).stdout.split("\n"); self.disk = os.environ["WINE_DISK"]
            local, roam, home = [self.disk + x.strip()[2:].replace("\\", "/") for x in out[:3]]
        else: local, roam, home = os.environ["LOCALAPPDATA"], os.environ["APPDATA"], os.environ["USERPROFILE"]
        self.local, self.roam = local, roam; self.dir = os.path.join(local, "Programs", NAME); self.menu = os.path.join(roam, "Microsoft", "Windows", "Start Menu", "Programs"); self.started = os.path.join(roam, "halden-started.txt")
        self.saves = os.path.join(roam, "Godot", "app_userdata", NAME); self.desk = os.path.join(home, "Desktop", NAME + ".lnk")
    def win(self, p): return "C:" + p[len(self.disk):].replace("/", "\\") if self.wine and p.startswith(self.disk) else p
    def start(self, exe, *a): return subprocess.Popen(self.wine + [exe if exe.startswith(self.folder) else self.win(exe), *a], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    def setup(self, v, *a, wait=120): return self.start(os.path.join(self.folder, "setup-%s.exe" % v), *a).wait(wait)
    def reg(self, name):
        r = subprocess.run(self.wine + ["reg", "query", "HKCU\\" + KEY, "/v", name], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, errors="replace").stdout
        return next((l.split("REG_", 1)[1].split(None, 1)[1].strip() for l in r.splitlines() if name in l and "REG_" in l), "")
    def version(self, d=None):
        try: return open(os.path.join(d or self.dir, NAME + ".pck")).read().replace("package ", "")
        except FileNotFoundError: return ""
    def runs(self): return open(self.started).read().split("\n")[:-1] if os.path.exists(self.started) else []
    def ok(self, good, what): self.n += 1; self.fails += not good; print("%s  %s" % ("good" if good else "BAD ", what), flush=True)
    def until(self, f, s=40):
        t = time.time()
        while time.time() - t < s:
            if f(): return True
            time.sleep(0.3)
        return False
    def remove(self, *a, d=None):
        d = d or self.dir; p = self.start(os.path.join(d, "Uninstall.exe"), "/S", *a); c = p.wait(60)
        return c

def run(folder, wine):
    w = World(folder, wine); ok = w.ok; tmp = lambda: glob.glob(os.path.join(w.dir, "*.tmp"))
    if os.path.exists(w.dir) or os.path.exists(w.saves): sys.exit("there is a game or a saved airport on this computer: not here")
    try:
        ok(w.setup("1.2.0", "/S") == 2 and not w.version(), "not enough room on the disk: says so, installs nothing")
        ok(w.setup("1.0.0", "/S") == 0 and all(os.path.exists(os.path.join(w.dir, x)) for x in THINGS + ["Uninstall.exe"]), "first time, without a word"); ok(not tmp() and not w.runs(), "nothing left over, the game is not opened")
        ok(w.reg("DisplayVersion") == "1.0.0" and "Uninstall.exe" in w.reg("UninstallString") and w.reg("EstimatedSize").startswith("0x"), "Windows knows it: %s, %s" % (w.reg("DisplayVersion"), w.reg("EstimatedSize")))
        links = sorted(os.path.basename(x) for x in glob.glob(os.path.join(w.menu, NAME + "*.lnk"))); ok(len(links) == 2 and not os.path.exists(w.desk), "Start menu: %s; no icon on the desktop unasked" % links)
        open(os.path.join(w.dir, "mine.txt"), "w").write("mine"); os.makedirs(os.path.join(w.saves, "voice")); open(os.path.join(w.saves, "airport.save"), "w").write("s"); open(os.path.join(w.saves, "voice", "a.wav"), "w").write("s")

        game = w.start(os.path.join(w.dir, NAME + ".exe"), "20"); w.until(lambda: len(w.runs()) == 1); t = time.time()
        ok(w.setup("1.1.0", "/S") == 5 and w.version() == "1.0.0" and not tmp(), "the game is open: gives up with code 5 after %.0f s, changes nothing" % (time.time() - t)); ok(w.remove() == 5 or w.version() == "1.0.0", "does not remove an open game either")
        game.kill() if not wine else game.wait(60)
        helper = w.start(os.path.join(w.dir, "voices", "voice_host.exe"), "12"); w.until(lambda: len(w.runs()) == 2); ok(w.setup("1.1.0", "/S") == 5 and w.version() == "1.0.0", "the voices are still there: the same"); helper.kill() if not wine else helper.wait(60); time.sleep(1)

        game = w.start(os.path.join(w.dir, NAME + ".exe"), "9"); w.until(lambda: len(w.runs()) == 3); t = time.time(); up = w.start(os.path.join(w.folder, "setup-1.1.0.exe"), "/UPDATE"); game.wait(60); closed = time.time(); code = up.wait(120)
        ok(code == 0 and w.version() == "1.1.0" and time.time() >= closed, "the button in the game: waits until it has closed, then swaps"); ok(w.until(lambda: len(w.runs()) == 4) and w.runs()[-1].startswith("1.1.0"), "and opens the new version: %s" % w.runs()[-1:])
        ok(w.reg("DisplayVersion") == "1.1.0" and not tmp() and os.path.exists(os.path.join(w.dir, "mine.txt")) and os.path.exists(os.path.join(w.saves, "airport.save")), "the new number, nothing left over, other files and the saved airport stay"); time.sleep(1.5)

        old = os.path.join(w.dir, "old.tmp"); os.makedirs(old)
        for x in THINGS[:3]: shutil.move(os.path.join(w.dir, x), os.path.join(old, x))
        ok(w.setup("1.0.0", "/S") == 0 and w.version() == "1.0.0" and not tmp() and all(os.path.exists(os.path.join(w.dir, x)) for x in THINGS), "a swap that was cut off in the middle is put right by the next setup; an older version goes in, too")

        ok(w.remove() == 0 and w.until(lambda: not os.path.exists(os.path.join(w.dir, "Uninstall.exe"))) and os.listdir(w.dir) == ["mine.txt"], "remove: all of the game is gone, a file that is not ours stays")
        ok(w.until(lambda: not glob.glob(os.path.join(w.menu, NAME + "*.lnk"))) and w.reg("DisplayVersion") == "", "also from the Start menu and the list of Windows"); ok(os.path.exists(os.path.join(w.saves, "airport.save")) and not os.path.exists(os.path.join(w.saves, "voice")), "the saved airport stays, the spoken lines do not")
        os.remove(os.path.join(w.dir, "mine.txt")); os.rmdir(w.dir)

        d = os.path.join(w.local, "Zoë-测试"); ok(w.setup("1.0.0", "/S", "/D=" + w.win(d)) == 0 and w.version(d) == "1.0.0" and not os.path.exists(w.dir), "another folder with foreign letters (a space cannot be tried this way: it would be put into quotes, which /D= does not know)"); ok(w.setup("1.1.0", "/S") == 0 and w.version(d) == "1.1.0" and not os.path.exists(w.dir), "the update finds it there")
        w.remove(d=d); ok(w.until(lambda: not os.path.exists(d)), "and nothing stays")
    finally:
        shutil.rmtree(w.saves, ignore_errors=True)
        if os.path.exists(w.started): os.remove(w.started)
    print("%d of %d good" % (w.n - w.fails, w.n)); return w.fails

def real(setup, wine):
    w = World(os.path.dirname(os.path.abspath(setup)), wine); ok = w.ok; exe = os.path.join(w.dir, NAME + ".exe")
    if os.path.exists(w.dir): sys.exit("the game is on this computer: not here")
    t = time.time(); ok(w.start(os.path.abspath(setup), "/S").wait(1200) == 0 and all(os.path.exists(os.path.join(w.dir, x)) for x in THINGS), "installed in %.0f s" % (time.time() - t))
    ok(not glob.glob(os.path.join(w.dir, "*.tmp")), "nothing left over")
    ok(subprocess.run([sys.executable, "-X", "utf8", "-I", os.path.join(os.path.dirname(HERE), "tools", "try_game.py"), exe, *(["--wine", wine] if wine else [])]).returncode == 0, "the installed game starts and speaks"); time.sleep(3)
    ok(w.remove() == 0 and w.until(lambda: not os.path.exists(w.dir), 60), "removed, nothing stays"); print("%d of %d good" % (w.n - w.fails, w.n)); return w.fails

if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[1] not in ("make", "run", "real"): sys.exit(__doc__)
    if sys.argv[1] == "make": make(sys.argv[2])
    else:
        wine = sys.argv[4] if sys.argv[3:4] == ["--wine"] else ""
        if not wine and os.name != "nt": sys.exit("this needs Windows, or wine")
        if not wine and os.environ.get("CI") != "true": sys.exit("only on a build machine: it would use the folders of this user")
        sys.exit(1 if (real if sys.argv[1] == "real" else run)(sys.argv[2], wine) else 0)
