#!/bin/bash
# Builds voice_host, the small program that speaks for the game (tools/voice_host/voice_host.c), into vendor/voices.
#   tools/build_voice_host.sh           for this computer: on a Mac with clang (xcode-select --install), on Linux with cc
#   tools/build_voice_host.sh mac       for Apple chips on any computer, with zig (from ZIG=path, or PyPI: ziglang 0.17.1, about 100 MB, thrown away afterwards)
#   tools/build_voice_host.sh windows   for Windows (x86_64) on any computer, with the same zig
#   tools/build_voice_host.sh try       lets the program for this computer speak one line and says how long it took
#   tools/build_voice_host.sh fresh mac  is the one that lies there (mac, windows, linux) made from the present source?
#   tools/build_voice_host.sh sounds "text"   shows how a text will be pronounced
# First: tools/get_voices.sh (for another system: tools/get_voices.sh --for windows).
set -euo pipefail
cd "$(dirname "$0")/.."
V=vendor/voices; SRC=tools/voice_host/voice_host.c
HOST=linux; [ "$(uname)" = Darwin ] && HOST=mac
# On the Mac it is called voice_host.bin: Godot signs everything without an ending again, with rules that would forbid it to load its libraries.
name() { case "$1" in mac) echo voice_host.bin;; windows) echo voice_host.exe;; *) echo voice_host;; esac; }
RUN="$V/$HOST/$(name $HOST)"
die() { echo "build_voice_host: $*" >&2; exit 1; }
WARN="-O2 -Wall -Wextra -std=gnu11"
# what the program is made from; it stands beside the finished one, so that a release does not take an old one (the game would refuse it and speak with the voice of the system)
stamp() { cat tools/voice_host/*.[ch] | (sha256sum 2>/dev/null || shasum -a 256) | cut -d' ' -f1; }

PYPI=https://files.pythonhosted.org/packages
# zig ARGUMENTS...: a C compiler that builds for every system. The package from PyPI is checked against its sum and thrown away afterwards.
zig() {
  local z=${ZIG:-} tmp="" file sum
  if [ -z "$z" ]; then
    case "$(uname -sm)" in
      "Linux x86_64") file=59/e3/2a34676370a11c36b7cd04ffb2439c1089c0530cf4b01408c77cf7f8d9c3/ziglang-0.17.1-py3-none-manylinux_2_12_x86_64.manylinux2010_x86_64.musllinux_1_1_x86_64.whl; sum=ea6cc5d87b033cf0aedfbc8f9549a908cae6c50ac31f1698188fa48a74524b54;;
      "Darwin arm64") file=ea/e1/4a9a97324fcf2d292c14a2e0121ea0df86c01d0c307ea24fa35aebaccd15/ziglang-0.17.1-py3-none-macosx_13_0_arm64.whl; sum=09953b6af7f64168b915180a42774f520f92d86ef6331b28e33915c7e1f0bb23;;
      *) die "set ZIG to a zig program (0.13 or later)";;
    esac
    tmp=$(mktemp -d); trap 'rm -rf "${tmp:-}"' RETURN
    curl --fail --location --proto '=https' --retry 3 --progress-bar -o "$tmp/zig.whl" "$PYPI/$file"
    [ "$( (sha256sum "$tmp/zig.whl" 2>/dev/null || shasum -a 256 "$tmp/zig.whl") | cut -d' ' -f1)" = "$sum" ] || die "zig is not the file it should be"
    mkdir "$tmp/z"; unzip -q "$tmp/zig.whl" -d "$tmp/z"; z="$tmp/z/ziglang/zig"; chmod +x "$z"
    export ZIG_GLOBAL_CACHE_DIR="$tmp/cache" ZIG_LOCAL_CACHE_DIR="$tmp/cache"
  fi
  "$z" "$@"
}

case "${1:-}" in
  fresh) [ "$(cat "$V/made_from_$2.txt" 2>/dev/null)" = "$(stamp)" ]; exit;;
  try)
    out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
    cat radio/sounds.txt radio/words.txt > "$out/words.lst" 2>/dev/null || true
    printf 'say\tone\t1\t16\t1.2\t1\t1\t0.03\t0.10:0.25\tMeridian two one four, Halden Tower, runway two seven left, cleared for takeoff.\nsay\ttwo\t1\t26\t1.2\t1\t1\t0.03\t0.10:0.25\tCleared for takeoff, runway two seven left, Meridian two one four.\n' \
      | "$RUN" --model "$V/model" --out "$out" --words "$out/words.lst" --threads "${THREADS:-4}" --finish
    [ -s "$out/one.wav" ] && [ -s "$out/two.wav" ] || die "nothing was spoken"
    echo "it speaks (done KEY SECONDS_OF_SPEECH MILLISECONDS_OF_WORK MILLISECONDS_WAITED)"; [ $HOST = mac ] && [ -t 1 ] && afplay "$out/one.wav" "$out/two.wav" || true
    exit 0;;
  sounds)
    w=$(mktemp); trap 'rm -f "$w"' EXIT; cat radio/sounds.txt radio/words.txt > "$w" 2>/dev/null || true
    printf '16 %s\n26 %s\n' "${2:-}" "${2:-}" | "$RUN" --model "$V/model" --phones --words "$w"; exit 0;;
  mac|windows) FOR=$1;;
  "") FOR=$HOST;;
  *) sed -n '2,10p' "$0"; exit 2;;
esac

[ -f "$V/include/sherpa-onnx/c-api/c-api.h" ] || die "run tools/get_voices.sh first"
OUT=$V/$FOR/$(name $FOR); NEWDIR=$(mktemp -d); NEW=$NEWDIR/$(name $FOR)
case $FOR in
linux)
  [ -f $V/linux/libsherpa-onnx-c-api.so ] || die "run tools/get_voices.sh --for linux first"
  ${CC:-cc} $WARN -s -I$V/include $SRC -o "$NEW" -L$V/linux -lsherpa-onnx-c-api -lonnxruntime -Wl,-rpath,'$ORIGIN' -lm -lpthread;;
windows)      # it loads the engine itself when it runs (tools/voice_host/win.h), so nothing of it is needed here
  zig cc -target x86_64-windows-gnu $WARN -s -I$V/include $SRC -o "$NEW" -lpthread -lshell32; mkdir -p $V/windows;;
mac)
  [ -f $V/mac/libsherpa-onnx-c-api.dylib ] || die "run tools/get_voices.sh --for mac first"
  if [ $HOST = mac ] && [ "${1:-}" != mac ]; then
    clang -arch arm64 -mmacosx-version-min=11.0 $WARN -I$V/include $SRC -o "$NEW" -L$V/mac -lsherpa-onnx-c-api -Wl,-rpath,@executable_path -Wl,-rpath,@executable_path/../../Frameworks
    codesign --force --identifier com.haldentower.voices --sign - "$NEW"
  else zig cc -target aarch64-macos.11.0 $WARN -s -I$V/include $SRC -o "$NEW" -L$V/mac -lsherpa-onnx-c-api -Wl,-rpath,@executable_path -Wl,-rpath,@executable_path/../../Frameworks; fi;;
esac
chmod 755 "$NEW"; mv -f "$NEW" "$OUT"; rm -rf "$NEWDIR"; stamp > "$V/made_from_$FOR.txt"
echo "built $OUT ($(wc -c < "$OUT" | tr -d ' ') bytes)"
