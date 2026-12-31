#!/bin/bash
# Builds the finished game and everything a release needs, into build/release, and checks it. The same script runs here, on the owner's Mac and on GitHub (.github/workflows/build.yml).
#   tools/release.sh mac        HaldenTower-X.Y.Z.zip          the app, for Apple chips
#                               HaldenTower-X.Y.Z.dmg          the same app as a disk image: open it, drag the app into Applications (only on a Mac, hdiutil makes it)
#   tools/release.sh windows    HaldenTower-X.Y.Z-Setup.exe    installs and updates the game on Windows 10 and 11 (on a Mac or Linux, needs makensis)
#                               HaldenTower-X.Y.Z-Windows.zip  the same game to unpack by hand
#   tools/release.sh all        both
#   tools/release.sh check      looks at what lies in build/release once more, and writes latest.txt when both halves are there and belong together
#   tools/release.sh try mac|windows    starts the finished game and waits for the start page (Windows on Linux: WINE=program that runs wine)
#   tools/release.sh publish    puts all files on GitHub as release vX.Y.Z, with the notes from installer/notes.md. It refuses when one of them is missing, damaged,
#                               or made from another commit than the one that is checked out and pushed. Nobody sees the release before every file is there.
# First, once: tools/get_tools.sh mac|windows (Godot and its templates, makensis), tools/get_voices.sh --for mac|windows, tools/build_voice_host.sh mac|windows
# (on a Mac for the Mac without a word behind it: then Apple's own compiler does it).
# The version stands in project.godot and in the Mac part of export_presets.cfg and has to be the same in both.
#   GODOT=program      another Godot 4.7.2 than the one in .tools or the one called "godot"
#   HEADLESS=1         no window: the graphics programs (shaders) are then not in the package, and the first start of the game is long. See export_it()
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=${GITHUB_REPOSITORY:-UltraPheonix/atcgame}
OUT=build/release
die() { echo "release: $*" >&2; exit 1; }
sum() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
size() { wc -c < "$1" | tr -d ' '; }
fact() { sed -n "s/^$2 //p" "$1" | head -n 1; }      # FILE KEY
commit() { local c; c=$(git rev-parse HEAD); [ -z "$(git status --porcelain --untracked-files=no)" ] || c="$c, and changes that are not committed"; echo "$c"; }
gone() { local f; for f; do rm -f "build/release/${f:?}"; done; }      # NAME...: files of an earlier build

V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot); W=$(sed -n 's/^application\/short_version="\(.*\)"/\1/p' export_presets.cfg)
[ -n "$V" ] && [ "$V" = "$W" ] || die "project.godot says '$V', export_presets.cfg says '$W'"
case "$V" in *[!0-9.]*|.*|*.|*..*) die "the version '$V' is not three numbers";; *.*.*) ;; *) die "the version '$V' is not three numbers";; esac
ZIP=HaldenTower-$V.zip; DMG=HaldenTower-$V.dmg; SETUP=HaldenTower-$V-Setup.exe; WZIP=HaldenTower-$V-Windows.zip
MACLIST=$OUT/mac.txt; WINLIST=$OUT/windows.txt      # what each half is made of: file, size, sum, commit; latest.txt comes out of the two

# Godot of the right version
godot() {
  if [ -z "${GODOT:-}" ]; then
    for GODOT in .tools/godot .tools/Godot.app/Contents/MacOS/Godot "$(type -P godot || true)"; do [ -n "$GODOT" ] && [ -x "$GODOT" ] && break; done
  fi
  [ -n "$GODOT" ] && command -v "$GODOT" >/dev/null || die "no Godot here: tools/get_tools.sh mac or windows"
  case "$("$GODOT" --version 2>/dev/null | tail -n 1)" in 4.7.2.stable.*) ;; *) die "$GODOT is not Godot 4.7.2";; esac
}
import_all() {      # on a fresh copy Godot has to look at every picture and model first; later this is quick
  echo "importing"; mkdir -p build; "$GODOT" --headless --path . --import > build/import.txt 2>&1 || die "the import failed, see build/import.txt"
  ! grep -E 'SCRIPT ERROR|Parse Error' build/import.txt || die "a script is broken, see build/import.txt"
}

# export_it PRESET TARGET
# ==== THE GRAPHICS PROGRAMS (shader baker) ====
# With shader_baker/enabled in the preset the editor puts ready graphics programs into the package, and the first start is much shorter. It can only do that when it runs with a window and
# a graphics driver: on a Mac with its own (Metal programs can only be made there; with Xcode they are finished ones), on Linux with a picture that nobody sees (xvfb-run) and Vulkan.
# For the Mac it is switched off in export_presets.cfg: Godot 4.7.2 writes the programs for the oldest Apple chip, which knows only 16 samplers in one program. Ours need more, they came out
# empty and the game stopped after 20 seconds (seen on an M4 Max, 31 December). The Mac makes them itself at its first start and keeps them.
# HEADLESS=1 switches that off. If the window does not come, the export is done once more without them, and says so: the game is the same, only its first start is long.
export_it() {
  local log="build/export-$1.txt" t=$2; log=$(echo "$log" | tr -d ' '); mkdir -p "$(dirname "$t")"; rm -f "${t:?}"
  # an editor with a window writes project.godot anew, in its own order and without what is the default anyway: afterwards the file is again the one from git
  cp project.godot build/project.godot.txt; back() { cmp -s build/project.godot.txt project.godot || cp build/project.godot.txt project.godot; }
  show() { grep -E 'SCRIPT ERROR|ERROR: |Natural voices|Graphics programs|Pictures packed' "$log" | sort | uniq -c | head -n 30 || true; }
  if [ -z "${HEADLESS:-}" ]; then
    # Godot remembers which files it has looked at for an earlier export and leaves them out the next time, and their graphics programs with them. So it has to forget that.
    echo "exporting $1, with a window"; rm -rf .godot/exported
    if [ "$(uname)" = Linux ]; then
      command -v xvfb-run >/dev/null || die "xvfb-run is missing (or say HEADLESS=1)"
      xvfb-run -a -s "-screen 0 640x360x24" "$GODOT" --path . --rendering-driver vulkan --audio-driver Dummy --export-release "$1" "$t" > "$log" 2>&1 || true
    else "$GODOT" --path . --export-release "$1" "$t" > "$log" 2>&1 || true; fi
    back; show; [ -s "$t" ] && return 0
    echo "WARNING: nothing came out (see $log). Once more without a window: the first start of this version will be long."; cp "$log" "$log.window"
  fi
  echo "exporting $1, without a window"; "$GODOT" --headless --path . --export-release "$1" "$t" > "$log" 2>&1 || true
  back; show; [ -s "$t" ] || die "nothing came out, see $log"
}
# Does everything in the package load? In an empty folder, with a home of its own
check_pack() {
  local g=$GODOT d p; case "$g" in */*) g="$(cd "$(dirname "$g")" && pwd)/$(basename "$g")";; esac; p="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
  d=$(mktemp -d "${TMPDIR:-/tmp}/halden-pack.XXXXXX"); cp tools/check_pack.gd "$d/"
  (cd "$d" && HOME="$d" XDG_DATA_HOME="$d" "$g" --headless --main-pack "$p" -s "$d/check_pack.gd") > build/pack.txt 2>&1 || { grep -E 'does not load|ERROR|Package:' build/pack.txt | head -n 20; rm -rf "${d:?}"; die "the package is not complete, see build/pack.txt"; }
  rm -rf "${d:?}"; grep '^Package:' build/pack.txt
  if grep -aq 'shader_cache/SceneForwardClusteredShaderRD' "$1"; then echo "Graphics programs: they are in the package"; else echo "No graphics programs in the package (meant so for the Mac): the first start makes them"; fi
}

# ---------------------------------------------------------------- Mac
build_mac() {
  tools/get_voices.sh check > build/voices.txt && [ -x vendor/voices/mac/voice_host.bin ] && ! grep -q '^not there  mac/' build/voices.txt || die "the natural voices are not complete: tools/get_voices.sh --for mac, tools/build_voice_host.sh mac"
  python3 -I tools/arm_template.py ${TEMPLATE:+"$TEMPLATE"} || die "the template"      # TEMPLATE=path of macos.zip when it lies somewhere else
  gone mac.txt latest.txt "$DMG"
  export_it macOS "$OUT/$ZIP"
  printf 'version %s\nfile %s\nsize %s\nsha256 %s\ncommit %s\n' "$V" "$ZIP" "$(size "$OUT/$ZIP")" "$(sum "$OUT/$ZIP")" "$(commit)" > "$MACLIST"
  check_mac
  T=$(mktemp -d "${TMPDIR:-/tmp}/halden-mac.XXXXXX"); trap 'rm -rf "${T:?}"' EXIT
  if command -v hdiutil >/dev/null; then
    ditto -x -k "$OUT/$ZIP" "$T"; codesign --verify --deep "$T/Halden Tower.app" || die "the signature of the app is broken"
    check_pack "$T/Halden Tower.app/Contents/Resources/Halden Tower.pck"
    ln -s /Applications "$T/Applications"
    hdiutil create -quiet -volname "Halden Tower" -srcfolder "$T" -fs HFS+ -format ULFO "$OUT/$DMG" && hdiutil verify -quiet "$OUT/$DMG" || die "the disk image is not good"
    printf 'image %s\nimage_size %s\nimage_sha256 %s\n' "$DMG" "$(size "$OUT/$DMG")" "$(sum "$OUT/$DMG")" >> "$MACLIST"; echo "good: $OUT/$DMG, $(($(size "$OUT/$DMG") / 1000000)) MB"
  else
    unzip -q "$OUT/$ZIP" "Halden Tower.app/Contents/Resources/Halden Tower.pck" -d "$T"; check_pack "$T/Halden Tower.app/Contents/Resources/Halden Tower.pck"; echo "no disk image: only a Mac can make one"
  fi
  rm -rf "${T:?}"; trap - EXIT
}
check_mac() {
  same "$MACLIST" file size sha256; [ -z "$(fact "$MACLIST" image)" ] || same "$MACLIST" image image_size image_sha256
  python3 -I - "$OUT/$ZIP" "$V" <<'P'
import sys, zipfile, plistlib, struct
z = zipfile.ZipFile(sys.argv[1]); n = {i.filename: i for i in z.infolist()}; A = "Halden Tower.app/Contents/"; bad = []
for f in ["Info.plist", "MacOS/Halden Tower", "_CodeSignature/CodeResources", "Resources/Halden Tower.pck", "Resources/CREDITS.md", "Resources/NOTICES.txt", "Resources/voices/voice_host.bin", "Resources/voices/voices.bin", "Resources/voices/LICENSE.txt", "Frameworks/libonnxruntime.dylib", "Frameworks/libsherpa-onnx-c-api.dylib"]:
    if A + f not in n: bad.append("missing: " + f)
newer = [f for f in ["text.onnx", "sound.onnx", "tables.bin", "LICENSE.txt"] if A + "Resources/voices/phonon/" + f in n]
if len(newer) not in (0, 4): bad.append("the newer voices are not complete: only " + ", ".join(newer))
if not newer: print("ATTENTION: this app has no newer voices (Phonon), Kokoro speaks for everybody")
for f in ["MacOS/Halden Tower", "Resources/voices/voice_host.bin"]:
    if A + f in n and not (n[A + f].external_attr >> 16) & 0o111: bad.append("cannot be started: " + f)
p = plistlib.loads(z.read(A + "Info.plist"))
if p.get("CFBundleShortVersionString") != sys.argv[2]: bad.append("the app says version %s" % p.get("CFBundleShortVersionString"))
h = z.open(A + "MacOS/Halden Tower").read(8)
if struct.unpack("<II", h) != (0xfeedfacf, 0x0100000c): bad.append("the program is not for Apple chips only: %s" % h.hex())
if any(not x.startswith("Halden Tower.app/") for x in n): bad.append("something lies beside the app")
print("Mac: %d files, %d MB packed, %d MB on the disk" % (len(n), sum(i.compress_size for i in n.values()) // 10**6, sum(i.file_size for i in n.values()) // 10**6))
if bad: print("\n".join(bad)); sys.exit(1)
P
  echo "good: $OUT/$ZIP"
}

# ---------------------------------------------------------------- Windows
build_windows() {
  local d=build/windows/game mb nsis=makensis
  tools/get_voices.sh check > build/voices.txt && [ -s vendor/voices/windows/voice_host.exe ] && ! grep -q '^not there  windows/' build/voices.txt || die "the natural voices are not complete: tools/get_voices.sh --for windows, tools/build_voice_host.sh windows"
  if [ -x .tools/nsis/usr/bin/makensis ]; then nsis=.tools/nsis/usr/bin/makensis; export NSISDIR="$PWD/.tools/nsis/usr/share/nsis"; else command -v makensis >/dev/null || die "makensis is missing: tools/get_tools.sh windows"; fi
  gone windows.txt latest.txt "$SETUP" "$WZIP"; rm -rf build/windows
  export_it "Windows Desktop" "$d/Halden Tower.exe"
  # the setup only knows these names, so nothing else may lie there
  [ "$(ls "$d" | LC_ALL=C sort | tr '\n' '|')" = "CREDITS.md|Halden Tower.exe|Halden Tower.pck|NOTICES.txt|voices|" ] || die "these files are not what installer/windows.nsi expects: $(ls "$d" | tr '\n' ' ')"
  check_pack "$d/Halden Tower.pck"
  mb=$(( $(du -sk "$d" | cut -f1) * 11 / 10000 ))
  echo "packing $mb MB"; "$nsis" -V2 -DVERSION="$V" -DFROM="$PWD/$d" -DMB="$mb" -DOUT="$PWD/$OUT/$SETUP" installer/windows.nsi || die "makensis"
  python3 -I - "$d" "$OUT/$WZIP" <<'P'
import os, sys, zipfile
with zipfile.ZipFile(sys.argv[2], "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for r, ds, fs in os.walk(sys.argv[1]):
        ds.sort()
        for f in sorted(fs): p = os.path.join(r, f); z.write(p, "Halden Tower/" + os.path.relpath(p, sys.argv[1]).replace(os.sep, "/"))
P
  printf 'version %s\nfile %s\nsize %s\nsha256 %s\ncommit %s\nzip %s\nzip_size %s\nzip_sha256 %s\n' "$V" "$SETUP" "$(size "$OUT/$SETUP")" "$(sum "$OUT/$SETUP")" "$(commit)" "$WZIP" "$(size "$OUT/$WZIP")" "$(sum "$OUT/$WZIP")" > "$WINLIST"
  check_windows; [ -n "${KEEP:-}" ] || rm -rf build/windows      # KEEP=1 leaves the unpacked game there
}
check_windows() {
  same "$WINLIST" file size sha256
  [ -s "$OUT/$WZIP" ] || { echo "good: $OUT/$SETUP (the game to unpack by hand is not here, only the setup)"; return 0; }      # built on another computer and only the setup brought over
  same "$WINLIST" zip zip_size zip_sha256
  python3 -I - "$OUT/$WZIP" "$OUT/$SETUP" "$V" <<'P'
import os, struct, sys, zipfile
z = zipfile.ZipFile(sys.argv[1]); n = {i.filename: i for i in z.infolist()}; A = "Halden Tower/"; bad = []; V = sys.argv[3]
for f in ["Halden Tower.exe", "Halden Tower.pck", "CREDITS.md", "NOTICES.txt", "voices/voice_host.exe", "voices/onnxruntime.dll", "voices/sherpa-onnx-c-api.dll", "voices/voices.bin", "voices/LICENSE.txt"]:
    if A + f not in n: bad.append("missing: " + f)
newer = [f for f in ["text.onnx", "sound.onnx", "tables.bin", "LICENSE.txt"] if A + "voices/phonon/" + f in n]
if len(newer) not in (0, 4): bad.append("the newer voices are not complete: only " + ", ".join(newer))
if not newer: print("ATTENTION: this game has no newer voices (Phonon), Kokoro speaks for everybody")
def pe(b):      # signature, machine, subsystem
    o = struct.unpack_from("<I", b, 60)[0]; return (b[o:o + 4], struct.unpack_from("<H", b, o + 4)[0], struct.unpack_from("<H", b, o + 24 + 68)[0])
def says(b, key):      # a line of the version resource
    k = (key + "\0").encode("utf-16-le"); i = b.find(k); return b[i + len(k):i + len(k) + 80].decode("utf-16-le", "replace").lstrip("\0").split("\0")[0] if i >= 0 else ""
b = z.read(A + "Halden Tower.exe")
if pe(b) != (b"PE\0\0", 0x8664, 2): bad.append("the game is not a program with a window for 64 bits")
if pe(z.read(A + "voices/voice_host.exe"))[:2] != (b"PE\0\0", 0x8664): bad.append("the voices are not a program for 64 bits")
if not says(b, "ProductVersion").startswith(V) or says(b, "ProductName") != "Halden Tower": bad.append("the program says it is %r %r" % (says(b, "ProductName"), says(b, "ProductVersion")))
s = os.path.getsize(sys.argv[2]); h = open(sys.argv[2], "rb").read(2 << 20)
if pe(h)[0] != b"PE\0\0" or not says(h, "ProductVersion").startswith(V): bad.append("the setup is not one for version " + V)
if s >= 2**31 - 2**20: bad.append("the setup is larger than 2 GB, which Windows does not start")
if any(not x.startswith(A) for x in n): bad.append("something lies beside the folder of the game")
print("Windows: %d files, %d MB on the disk, setup %d MB, zip %d MB" % (len(n), sum(i.file_size for i in n.values()) // 10**6, s // 10**6, os.path.getsize(sys.argv[1]) // 10**6))
if bad: print("\n".join(bad)); sys.exit(1)
P
  echo "good: $OUT/$SETUP, $OUT/$WZIP"
}

# ---------------------------------------------------------------- both
# same LIST KEY_OF_THE_NAME KEY_OF_THE_SIZE KEY_OF_THE_SUM: does the file belong to the list, and the list to this version?
same() {
  local f; [ -s "$1" ] || die "$1 is missing: build that half first"; [ "$(fact "$1" version)" = "$V" ] || die "$1 is for version $(fact "$1" version), this is $V: build again"
  f=$(fact "$1" "$2"); [ -n "$f" ] && [ -s "$OUT/$f" ] || die "${f:-a file} is missing"
  [ "$(size "$OUT/$f")" = "$(fact "$1" "$3")" ] && [ "$(sum "$OUT/$f")" = "$(fact "$1" "$4")" ] || die "$f is not the file that was built and checked"
}
# What install.sh and the update button read. The first lines are for the Mac and stay as they are: versions 0.2.0 and 0.2.1 read them.
latest() {
  [ -s "$MACLIST" ] && [ -s "$WINLIST" ] || { echo "only one half is there: no latest.txt yet"; return 0; }
  [ "$(fact "$MACLIST" commit)" = "$(fact "$WINLIST" commit)" ] || die "the two halves are made from different commits: $(fact "$MACLIST" commit) and $(fact "$WINLIST" commit)"
  { grep -E '^(version|file|size|sha256) ' "$MACLIST"; grep -E '^(file|size|sha256) ' "$WINLIST" | sed 's/^/windows_/'; } > "$OUT/latest.txt"
  [ "$(wc -l < "$OUT/latest.txt" | tr -d ' ')" = 7 ] || die "latest.txt has not seven lines"; cat "$OUT/latest.txt"
}
publish() {
  local c id f n want
  command -v gh >/dev/null || die "gh is missing"
  check_mac; check_windows; [ "$(fact "$MACLIST" image)" = "$DMG" ] || die "$DMG is missing: build on a Mac first"; latest; [ -s "$OUT/latest.txt" ] || die "latest.txt is missing"
  c=$(commit); [ "$(fact "$MACLIST" commit)" = "$c" ] || die "these files are made from $(fact "$MACLIST" commit), and here is $c"
  case "$c" in *,*) die "there are changes that are not committed";; esac
  [ "${GITHUB_REF_TYPE:-}" != tag ] || [ "${GITHUB_REF_NAME:-}" = "v$V" ] || die "the tag says ${GITHUB_REF_NAME:-}, the game says v$V"
  git ls-remote origin | grep "^$c" > /dev/null || die "push this commit first"
  grep -q "$V" installer/notes.md || die "installer/notes.md says nothing about version $V"
  # an earlier release with this number is in the way, finished or not
  n=$(gh api "repos/$REPO/releases?per_page=100" --jq ".[] | select(.tag_name == \"v$V\") | \"\(.id) \(.draft)\"") || die "GitHub does not answer"
  case "$n" in *false*) die "version $V is published already. Give the game a new number";; ?*) die "there is an unfinished release v$V from an earlier try. Delete it on GitHub first";; esac
  id=$(gh api "repos/$REPO/releases" -f tag_name="v$V" -f target_commitish="$c" -f name="Halden Tower $V" -F body=@installer/notes.md -F draft=true --jq .id)
  case "$id" in ''|*[!0-9]*) die "GitHub gave no number for the release";; esac
  want=""
  for f in "$ZIP" "$DMG" "$SETUP" "$WZIP" latest.txt; do
    [ "$f" != "$WZIP" ] || [ -s "$OUT/$f" ] || continue
    gh api --method POST -H 'Content-Type: application/octet-stream' "https://uploads.github.com/repos/$REPO/releases/$id/assets?name=$f" --input "$OUT/$f" --jq '"uploaded \(.name) \(.size)"' || hidden "$f could not be uploaded"
    want="$want$f $(size "$OUT/$f")
"
  done
  # GitHub has to have exactly these files in exactly these sizes before anybody sees them
  [ "$(gh api "repos/$REPO/releases/$id/assets?per_page=100" --jq '.[] | "\(.name) \(.size)"' | LC_ALL=C sort)" = "$(printf '%s' "$want" | LC_ALL=C sort)" ] || hidden "GitHub does not have the same files"
  gh api --method PATCH "repos/$REPO/releases/$id" -F draft=false -f make_latest=true --jq .html_url || hidden "GitHub did not open the release"
}
hidden() { die "$1. Nothing was published. A hidden release v$V is left on the page with the releases: delete it there, then try again"; }
try_it() {
  local d r=0; d=$(mktemp -d "${TMPDIR:-/tmp}/halden-try.XXXXXX")
  case "${1:-}" in
    mac) same "$MACLIST" file size sha256; ditto -x -k "$OUT/$ZIP" "$d"; python3 -I tools/try_game.py "$d/Halden Tower.app" ${TRY_ARGS:-} || r=1;;
    windows) same "$WINLIST" zip zip_size zip_sha256; python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$OUT/$WZIP" "$d"; python3 -I tools/try_game.py "$d/Halden Tower/Halden Tower.exe" ${WINE:+--wine "$WINE"} ${TRY_ARGS:-} || r=1;;
    *) die "try mac or try windows";;
  esac
  rm -rf "${d:?}"; return $r
}

mkdir -p "$OUT"
case "${1:-}" in
  mac) godot; import_all; build_mac; latest;;
  windows) godot; import_all; build_windows; latest;;
  all) godot; import_all; build_mac; build_windows; latest;;
  check) [ ! -s "$MACLIST" ] || check_mac; [ ! -s "$WINLIST" ] || check_windows; latest;;
  try) try_it "${2:-}";;
  publish) publish;;
  *) sed -n '2,17p' "$0"; exit 2;;
esac
