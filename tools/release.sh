#!/bin/bash
# Builds the Mac app and everything a release needs, into build/release:
#   HaldenTower-X.Y.Z.zip   the app, for Apple chips
#   HaldenTower-X.Y.Z.dmg   the same app as a disk image: open it, drag the app into Applications (only on a Mac, hdiutil makes it)
#   latest.txt              what install.sh and the update button read
# and checks both. The version stands in project.godot and export_presets.cfg and has to be the same in both.
#   tools/release.sh              build and check
#   tools/release.sh publish      also puts the files on GitHub as release vX.Y.Z (needs a push of that commit first); notes from installer/notes.md
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=UltraPheonix/atcgame
GODOT=${GODOT:-godot}
die() { echo "release: $*" >&2; exit 1; }
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot); W=$(sed -n 's/^application\/short_version="\(.*\)"/\1/p' export_presets.cfg)
[ -n "$V" ] && [ "$V" = "$W" ] || die "project.godot says '$V', export_presets.cfg says '$W'"
OUT=build/release; ZIP=HaldenTower-$V.zip; DMG=HaldenTower-$V.dmg; mkdir -p "$OUT"

if [ "${1:-}" != publish ]; then
  tools/get_voices.sh check >/dev/null || die "the natural voices are not complete: tools/get_voices.sh --for both, tools/build_voice_host.sh mac"
  python3 -I tools/arm_template.py ${TEMPLATE:+"$TEMPLATE"} || die "the template"      # TEMPLATE=path of macos.zip when it lies somewhere else
  rm -f "$OUT/$ZIP" "$OUT/latest.txt"
  # with its window the editor also makes the graphics programs, and the first start on every Mac is shorter; HEADLESS=1, or a computer where the window does not come: the same app without them
  if [ -z "${HEADLESS:-}" ]; then "$GODOT" --path . --export-release macOS "$OUT/$ZIP" 2>&1 | tee build/export.txt | grep -E 'SCRIPT ERROR|ERROR: |Natural voices|Graphics programs|Pictures packed' || true; fi
  [ -s "$OUT/$ZIP" ] || "$GODOT" --headless --path . --export-release macOS "$OUT/$ZIP" 2>&1 | tee build/export.txt | grep -E 'SCRIPT ERROR|ERROR: |Natural voices|Graphics programs|Pictures packed' || true
  [ -s "$OUT/$ZIP" ] || die "no app came out, see build/export.txt"
  printf 'version %s\nfile %s\nsize %s\nsha256 %s\n' "$V" "$ZIP" "$(wc -c < "$OUT/$ZIP" | tr -d ' ')" "$(shasum -a 256 "$OUT/$ZIP" | cut -d' ' -f1)" > "$OUT/latest.txt"
fi

[ "$(sed -n 's/^version //p' "$OUT/latest.txt")" = "$V" ] || die "latest.txt is for another version: build first"
[ "$(sed -n 's/^sha256 //p' "$OUT/latest.txt")" = "$(shasum -a 256 "$OUT/$ZIP" | cut -d' ' -f1)" ] || die "latest.txt does not belong to $ZIP"
python3 -I - "$OUT/$ZIP" "$V" <<'P'
import sys, zipfile, plistlib, struct
z = zipfile.ZipFile(sys.argv[1]); n = {i.filename: i for i in z.infolist()}; A = "Halden Tower.app/Contents/"; bad = []
for f in ["Info.plist", "MacOS/Halden Tower", "_CodeSignature/CodeResources", "Resources/Halden Tower.pck", "Resources/CREDITS.md", "Resources/NOTICES.txt", "Resources/voices/voice_host.bin", "Resources/voices/voices.bin", "Resources/voices/LICENSE.txt", "Frameworks/libonnxruntime.dylib", "Frameworks/libsherpa-onnx-c-api.dylib"]:
    if A + f not in n: bad.append("missing: " + f)
for f in ["MacOS/Halden Tower", "Resources/voices/voice_host.bin"]:
    if A + f in n and not (n[A + f].external_attr >> 16) & 0o111: bad.append("cannot be started: " + f)
p = plistlib.loads(z.read(A + "Info.plist"))
if p.get("CFBundleShortVersionString") != sys.argv[2]: bad.append("the app says version %s" % p.get("CFBundleShortVersionString"))
h = z.open(A + "MacOS/Halden Tower").read(8)
if struct.unpack("<II", h) != (0xfeedfacf, 0x0100000c): bad.append("the program is not for Apple chips only: %s" % h.hex())
if any(not x.startswith("Halden Tower.app/") for x in n): bad.append("something lies beside the app")
print("%d files, %d MB packed, %d MB on the disk" % (len(n), sum(i.compress_size for i in n.values()) // 10**6, sum(i.file_size for i in n.values()) // 10**6))
if bad: print("\n".join(bad)); sys.exit(1)
P
python3 -I tools/pack_list.py "$OUT/$ZIP" | grep -E 'files,|twice|WARNING|graphics programs'; echo "good: $OUT/$ZIP"; cat "$OUT/latest.txt"

# the disk image, from the checked zip
if [ "${1:-}" != publish ] && command -v hdiutil >/dev/null; then
  T=$(mktemp -d "${TMPDIR:-/tmp}/halden-dmg.XXXXXX"); [ -n "$T" ] && [ -d "$T" ] || die "no room for the disk image"
  trap 'rm -rf "${T:?}"' EXIT
  ditto -x -k "$OUT/$ZIP" "$T"; codesign --verify --deep "$T/Halden Tower.app" || die "the signature of the app is broken"
  ln -s /Applications "$T/Applications"; rm -f "$OUT/$DMG"
  hdiutil create -quiet -volname "Halden Tower" -srcfolder "$T" -fs HFS+ -format ULFO "$OUT/$DMG" && hdiutil verify -quiet "$OUT/$DMG" || die "the disk image is not good"
  echo "good: $OUT/$DMG, $(($(wc -c < "$OUT/$DMG") / 1000000)) MB"
fi

if [ "${1:-}" = publish ]; then
  [ -z "$(git status --porcelain --untracked-files=no)" ] || die "there are changes that are not committed"
  C=$(git rev-parse HEAD); [ -n "$(git ls-remote origin | grep "^$C" || true)" ] || die "push this commit first"
  ID=$(gh api "repos/$REPO/releases" -f tag_name="v$V" -f target_commitish="$C" -f name="Halden Tower $V" -F body=@installer/notes.md -F draft=true --jq .id)
  TOKEN_HOST=https://uploads.github.com
  for f in "$ZIP" "$DMG" latest.txt; do
    [ -s "$OUT/$f" ] || die "$f is missing: build on a Mac first"
    gh api --method POST -H 'Content-Type: application/octet-stream' "$TOKEN_HOST/repos/$REPO/releases/$ID/assets?name=$f" --input "$OUT/$f" --jq '"uploaded \(.name) \(.size)"'
  done
  gh api --method PATCH "repos/$REPO/releases/$ID" -F draft=false -f make_latest=true --jq .html_url      # only now, when all files are there, everybody sees it
fi
