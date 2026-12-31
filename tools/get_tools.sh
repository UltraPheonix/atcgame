#!/bin/bash
# Fetches what a computer needs to build the game and does not have yet. Every download is compared with the sums in this file (Godot: its own SHA512-SUMS.txt of 4.7.2) before it is used.
#   tools/get_tools.sh mac        Godot 4.7.2 and its template for the Mac
#   tools/get_tools.sh windows    Godot 4.7.2, its template for Windows, and makensis, which makes the setup
#   tools/get_tools.sh check      only says what is there
# Godot goes to .tools (not in git), the templates go where Godot looks for them. The templates come in one file of 1.3 GB, which is thrown away again.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=4.7.2
BASE=https://github.com/godotengine/godot/releases/download/$VERSION-stable
TEMPLATES=Godot_v$VERSION-stable_export_templates.tpz
TEMPLATES_SUM=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
LINUX=Godot_v$VERSION-stable_linux.x86_64.zip
LINUX_SUM=9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65
MAC=Godot_v$VERSION-stable_macos.universal.zip
MAC_SUM=38aa16e5bba2083941fc5b3e54be0089bd4cc35e32415f5b9fd9a8a6a7b9818255d44532ea8ef94b5aef56c4b407c2d634fa4f657e4ebe681ebbf59b7bac69ca
WINDOWS_EXE_SUM=d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562      # SHA-256 of windows_release_x86_64.exe in that file
# NSIS 3.09 as Ubuntu 24.04 packs it; the packages are only unpacked, not installed
UBUNTU=http://archive.ubuntu.com/ubuntu/pool/universe/n/nsis
NSIS="nsis_3.09-4ubuntu1_amd64.deb 9e061bef1a8b611aeb2ea76d9a3bd7722b960ca1a9dff8e38d2ab51e5a8f5e5b
nsis-common_3.09-4ubuntu1_all.deb 49471b9debdee4751ebb4caf6b705cc4c678eebfaecefbe56362258893f85859"

die() { echo "get_tools: $*" >&2; exit 1; }
sum() { if command -v "sha$1sum" >/dev/null; then "sha$1sum" "$2" | cut -d' ' -f1; else shasum -a "$1" "$2" | cut -d' ' -f1; fi; }      # sum 256|512 FILE
fetch() {      # URL BITS SUM FILE
  echo "downloading ${1##*/}"; curl --fail --location --retry 3 --connect-timeout 30 -sS -o "$4" "$1" || die "download failed: $1"
  [ "$(sum "$2" "$4")" = "$3" ] || { rm -f "$4"; die "${1##*/} is not the file it should be"; }
}

T=.tools; OS=$(uname -s)
case "$OS" in
  Darwin) GODOT=$T/Godot.app/Contents/MacOS/Godot; PLACE="$HOME/Library/Application Support/Godot/export_templates/$VERSION.stable";;
  Linux) GODOT=$T/godot; PLACE="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$VERSION.stable"; [ "$(uname -m)" = x86_64 ] || die "on Linux only for x86_64";;
  *) die "for a Mac or Linux";;
esac
template() { [ "$1" = mac ] && [ -s "$PLACE/macos.zip" ] || [ "$1" = windows ] && [ -f "$PLACE/windows_release_x86_64.exe" ] && [ "$(sum 256 "$PLACE/windows_release_x86_64.exe")" = $WINDOWS_EXE_SUM ]; }
nsis() { command -v makensis >/dev/null || [ -x $T/nsis/usr/bin/makensis ]; }

case "${1:-}" in
  check)
    [ -x "$GODOT" ] && echo "Godot       $GODOT" || echo "Godot       not in .tools"
    for x in mac windows; do template $x && echo "template    for $x" || echo "template    for $x is not there"; done
    nsis && echo "makensis    is there" || echo "makensis    is not there"; exit 0;;
  mac|windows) FOR=$1;;
  *) sed -n '2,7p' "$0"; exit 2;;
esac

mkdir -p "$T"; W=$(mktemp -d "$T/get.XXXXXX"); trap 'rm -rf "${W:?}"' EXIT
if [ ! -x "$GODOT" ]; then
  if [ "$OS" = Darwin ]; then fetch "$BASE/$MAC" 512 $MAC_SUM "$W/g.zip"; ditto -x -k "$W/g.zip" "$W/g"; mv "$W/g/Godot.app" "$T/Godot.app"
  else fetch "$BASE/$LINUX" 512 $LINUX_SUM "$W/g.zip"; unzip -q "$W/g.zip" -d "$W/g"; mv "$W/g/Godot_v$VERSION-stable_linux.x86_64" "$GODOT"; chmod 755 "$GODOT"; fi
  rm -rf "$W/g" "$W/g.zip"
fi
if ! template $FOR; then
  fetch "$BASE/$TEMPLATES" 512 $TEMPLATES_SUM "$W/t.tpz"; mkdir -p "$PLACE"
  if [ $FOR = mac ]; then f=macos.zip; else f=windows_release_x86_64.exe; fi
  unzip -q -j "$W/t.tpz" "templates/$f" templates/version.txt -d "$W/t"; [ "$(cat "$W/t/version.txt")" = "$VERSION.stable" ] || die "these templates are for $(cat "$W/t/version.txt")"
  mv -f "$W/t/$f" "$W/t/version.txt" "$PLACE/"; rm -f "$W/t.tpz"
fi
if [ $FOR = windows ] && ! nsis; then
  [ "$OS" = Linux ] || die "makensis is missing. Install it with: brew install makensis"
  mkdir "$W/n"; while read -r f s; do fetch "$UBUNTU/$f" 256 "$s" "$W/$f"; dpkg-deb -x "$W/$f" "$W/n"; done <<< "$NSIS"; mv "$W/n" "$T/nsis"
fi
echo "ready to build for $FOR"
