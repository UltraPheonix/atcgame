#!/bin/bash
# Halden Tower: installs the game on a Mac, and updates it.
#
# In the Terminal:
#   curl -fsSL https://raw.githubusercontent.com/UltraPheonix/atcgame/main/install.sh | bash
#
# The same line updates the game later. Saved games are not touched.
#
#   ... | bash -s -- --check       only says which version you have and which is the newest
#   ... | bash -s -- --again       installs the newest version once more, for example to repair it
#   ... | bash -s -- --no-open     does not start the game afterwards
#   ... | bash -s -- --app "PLACE/Halden Tower.app"     updates the copy in that place (the update button in the game does this)
#
# What it does: downloads the newest version from the releases of this project on GitHub, compares the file with its SHA-256 sum,
# unpacks it next to the old one, checks its seal, and only then swaps the two. If anything fails before that, the old version stays.
# It never asks for a password and never uses sudo. Written for the bash 3.2 that comes with macOS.

main() {
set -u
NAME="Halden Tower"
PAGE="${HALDEN_PAGE:-https://github.com/UltraPheonix/atcgame}"                            # other addresses only for tests
LIST="${HALDEN_LIST:-https://api.github.com/repos/UltraPheonix/atcgame/releases?per_page=10}"
FROM="${HALDEN_FROM:-$PAGE/releases/latest/download}"                                     # or a folder: file:///...
APPS="${HALDEN_APPS:-/Applications}"
CHECK=0; AGAIN=0; OPEN=1; WORK=""; OLD=""; APP=""; HERE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --check) CHECK=1 ;;
    --again) AGAIN=1 ;;
    --no-open) OPEN=0 ;;
    --app) shift; HERE="${1:-}" ;;
    *) stop "I don't know the option $1." ;;
  esac
  [ $# -gt 0 ] && shift
done

trap 'tidy' EXIT
trap 'echo; echo "Stopped."; exit 130' INT TERM HUP

# ---- does this Mac fit?
[ "$(uname -s)" = "Darwin" ] || stop "This installer is only for Macs."
[ "$(uname -m)" = "arm64" ] || [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = "1" ] || stop "The game needs a Mac with an Apple chip (M1 or newer). This Mac has an Intel chip."
MACOS="$(sw_vers -productVersion)"
[ "${MACOS%%.*}" -ge 12 ] 2>/dev/null || stop "The game needs macOS 12 or newer. This Mac has macOS $MACOS."

# ---- where is it, or where will it go?
case "$HERE" in /*"/$NAME.app") [ -f "$HERE/Contents/Info.plist" ] && [ -w "$HERE" ] && [ -w "$(dirname "$HERE")" ] && APP="$HERE" ;; esac
for d in "$APPS" "$HOME/Applications"; do      # a copy in a place that belongs to somebody else stays as it is
  if [ -z "$APP" ] && [ -d "$d/$NAME.app" ] && [ -w "$d" ] && [ -w "$d/$NAME.app" ]; then APP="$d/$NAME.app"; fi
done
if [ -z "$APP" ]; then
  if [ -w "$APPS" ] && [ ! -e "$APPS/$NAME.app" ]; then APP="$APPS/$NAME.app"; else APP="$HOME/Applications/$NAME.app"; fi
fi
DIR="$(dirname "$APP")"
HAVE=""
[ -f "$APP/Contents/Info.plist" ] && HAVE="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist" 2>/dev/null)"

# ---- which is the newest?  latest.txt: "version 0.2.0", "file ...zip", "size bytes", "sha256 ..."
if ! INFO="$(get "$FROM/latest.txt" 2>/dev/null)"; then
  case "$FROM" in file://*) stop "I can't read $FROM/latest.txt." ;; esac
  [ -z "${HALDEN_FROM:-}" ] || stop "I can't reach GitHub. Please check the internet connection and try again."
  # no finished release, or one without the game: is there a test release that has it?
  ALL="$(get "$LIST")" || stop "I can't reach GitHub. Please check the internet connection and try again."
  FROM="$(printf '%s\n' "$ALL" | tr ',' '\n' | sed -n "s|.*\"browser_download_url\": *\"\($PAGE/releases/download/[A-Za-z0-9._-]*\)/latest\.txt\".*|\1|p" | head -n 1)"
  [ -n "$FROM" ] || stop "There is no game to download on GitHub yet: the release there has no files in it."
  INFO="$(get "$FROM/latest.txt")" || stop "I can't reach GitHub. Please check the internet connection and try again."
fi
NEW="$(field version)"; FILE="$(field file)"; SIZE="$(field size)"; SUM="$(field sha256)"
case "$NEW" in ''|*[!0-9.]*) stop "GitHub sent something I can't read. Please try again in a few minutes." ;; esac
case "$FILE" in ''|*[!A-Za-z0-9._-]*) stop "GitHub sent something I can't read. Please try again in a few minutes." ;; esac
case "$SIZE" in ''|*[!0-9]*) stop "GitHub sent something I can't read. Please try again in a few minutes." ;; esac
case "$SUM" in *[!0-9a-f]*) SUM="" ;; esac
[ ${#SUM} -eq 64 ] || stop "GitHub sent something I can't read. Please try again in a few minutes."
MB=$(( (SIZE + 999999) / 1000000 ))

echo
echo "$NAME"
if [ -n "$HAVE" ]; then echo "  You have version $HAVE"; elif [ -d "$APP" ]; then echo "  You have a version I can't read"; else echo "  Not installed yet"; fi
echo "  The newest is version $NEW"
echo

if [ $CHECK -eq 1 ]; then exit 0; fi
if [ -n "$HAVE" ] && [ $AGAIN -eq 0 ] && ! older "$HAVE" "$NEW"; then
  echo "You already have the newest version."
  start; exit 0
fi

# ---- room and rights
mkdir -p "$DIR" 2>/dev/null
[ -w "$DIR" ] || stop "I may not write to $DIR. Please ask the person who looks after this Mac."
if [ -d "$APP" ] && [ ! -w "$APP" ]; then stop "I may not replace $APP. It belongs to another user of this Mac."; fi
FREE=$(( $(df -Pk "$DIR" | awk 'NR==2 {print $4}') / 1000 ))
NEED=$(( MB * 4 ))
[ "$FREE" -ge "$NEED" ] || stop "There is not enough free space: the update needs about $NEED MB for a moment, and $FREE MB are free."
WORK="$(mktemp -d "$DIR/.halden-tower.XXXXXX")" || stop "I can't create a folder in $DIR."

# ---- download
echo "Downloading version $NEW ($MB MB). Please leave this window open."
if [ -t 2 ]; then BAR="--progress-bar"; else BAR="-sS"; fi
TRY=1
until curl -fL $BAR --connect-timeout 20 --speed-limit 1000 --speed-time 60 -C - -o "$WORK/$FILE" "$FROM/$FILE"; do
  [ $TRY -ge 5 ] && stop "The download broke off. Nothing was changed. Please try again."
  echo "The connection was lost. I carry on where it stopped."
  TRY=$(( TRY + 1 )); sleep 3
done
echo "Checking the download"
GOT="$(shasum -a 256 "$WORK/$FILE" | awk '{print $1}')"
[ "$GOT" = "$SUM" ] || stop "The download is damaged. Nothing was changed. Please try again."

# ---- unpack and check, still beside the old version
echo "Unpacking"
mkdir "$WORK/new"
ditto -x -k "$WORK/$FILE" "$WORK/new" || stop "I couldn't unpack the download. Nothing was changed."
rm -f "$WORK/$FILE"
FRESH="$WORK/new/$NAME.app"
[ -f "$FRESH/Contents/Info.plist" ] || stop "The download doesn't hold the game. Nothing was changed."
if ! codesign --verify --deep "$FRESH" 2>/dev/null; then
  # The sum was right, so the files are the published ones. macOS only starts sealed programs, so the seal is made again on this Mac.
  codesign --force --deep --sign - "$FRESH" 2>/dev/null || stop "macOS doesn't accept the seal of this version. Nothing was changed."
fi

# ---- swap, but not while somebody plays
if playing; then
  echo "The game is open. Please quit it. I'll wait."
  N=0
  while playing; do
    N=$(( N + 1 )); [ $N -ge 900 ] && stop "The game is still open. Nothing was changed. Please quit it and try again."
    sleep 2
  done
fi
if [ -d "$APP" ]; then
  OLD="$WORK/old.app"      # first, so that tidy finds it even if somebody presses Ctrl-C between the two
  mv "$APP" "$OLD" || stop "I couldn't move the old version. Nothing was changed."
fi
mv "$FRESH" "$APP" || stop "I couldn't put the new version in place. The old one is back."
OLD=""

echo
if [ -n "$HAVE" ] && [ "$HAVE" != "$NEW" ]; then echo "Done. $NAME is updated from $HAVE to $NEW."; else echo "Done. $NAME $NEW is in $DIR."; fi
start
exit 0
}

# A small text from the internet. The curl of macOS 26 (8.14.1) says "all well" after --retry although nothing came, so an empty answer counts as none.
get() { local t; t="$(curl -fsSL --retry 3 --connect-timeout 20 "$1")" && [ -n "$t" ] && printf '%s\n' "$t"; }
field() { printf '%s\n' "$INFO" | tr -d '\r' | awk -v k="$1" '$1 == k {print $2; exit}'; }
playing() { pgrep -f "^$(printf '%s' "$APP/Contents/MacOS/" | sed 's/[][\.*^$+?(){}|]/\\&/g')" >/dev/null 2>&1; }      # pgrep reads a pattern: brackets in a folder name are escaped
start() { if [ $OPEN -eq 1 ]; then echo "Opening the game."; open "$APP"; fi; }
stop() { echo; echo "$1" >&2; exit 1; }
# older A B: is version A older than version B?  0.9.1 is older than 0.10
older() {
  local a="$1" b="$2" x y
  while [ -n "$a" ] || [ -n "$b" ]; do
    x="${a%%.*}"; y="${b%%.*}"
    case "$a" in *.*) a="${a#*.}" ;; *) a="" ;; esac
    case "$b" in *.*) b="${b#*.}" ;; *) b="" ;; esac
    case "$x" in ''|*[!0-9]*) x=0 ;; esac
    case "$y" in ''|*[!0-9]*) y=0 ;; esac
    [ "$((10#$x))" -lt "$((10#$y))" ] && return 0
    [ "$((10#$x))" -gt "$((10#$y))" ] && return 1
  done
  return 1
}
# puts the old version back if the swap was cut short, and removes the working folder
tidy() {
  if [ -n "$OLD" ] && [ -d "$OLD" ] && [ ! -d "$APP" ]; then mv "$OLD" "$APP"; fi
  case "$WORK" in */.halden-tower.??????) [ -d "$WORK" ] && rm -rf "$WORK" ;; esac
}

# The whole file is read before anything runs: a download of this script that breaks off does nothing.
main "$@"
