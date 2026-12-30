#!/bin/bash
# Builds voice_host, the small program that speaks for the game (tools/voice_host/voice_host.c), into vendor/voices.
#   tools/build_voice_host.sh           for this computer: on a Mac with clang (xcode-select --install), on Linux with cc
#   tools/build_voice_host.sh mac       for Apple chips on any computer, with zig (from ZIG=path, or PyPI: ziglang 0.17.1, 101 MB, thrown away afterwards)
#   tools/build_voice_host.sh try       lets the program for this computer speak one line and says how long it took
#   tools/build_voice_host.sh sounds "text"   shows how a text will be pronounced
# First: tools/get_voices.sh (on Linux for a Mac app: tools/get_voices.sh --for both).
set -euo pipefail
cd "$(dirname "$0")/.."
V=vendor/voices; SRC=tools/voice_host/voice_host.c
HOST=linux; [ "$(uname)" = Darwin ] && HOST=mac
# On the Mac it is called voice_host.bin: Godot signs everything without an ending again, with rules that would forbid it to load its libraries.
name() { [ "$1" = mac ] && echo voice_host.bin || echo voice_host; }
RUN="$V/$HOST/$(name $HOST)"
die() { echo "build_voice_host: $*" >&2; exit 1; }
WARN="-O2 -Wall -Wextra -std=gnu11"

zig_for_mac() {
  local zig=${ZIG:-} tmp=""
  if [ -z "$zig" ]; then
    [ "$(uname -sm)" = "Linux x86_64" ] || die "set ZIG to a zig program (0.13 or later), or build on the Mac without the word mac"
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
    curl --fail --location --proto '=https' --progress-bar -o "$tmp/zig.whl" https://files.pythonhosted.org/packages/59/e3/2a34676370a11c36b7cd04ffb2439c1089c0530cf4b01408c77cf7f8d9c3/ziglang-0.17.1-py3-none-manylinux_2_12_x86_64.manylinux2010_x86_64.musllinux_1_1_x86_64.whl
    echo "ea6cc5d87b033cf0aedfbc8f9549a908cae6c50ac31f1698188fa48a74524b54  $tmp/zig.whl" | sha256sum -c --quiet - || die "zig is not the file it should be"
    mkdir "$tmp/z"; unzip -q "$tmp/zig.whl" -d "$tmp/z"; zig="$tmp/z/ziglang/zig"; chmod +x "$zig"
  fi
  "$zig" cc -target aarch64-macos.11.0 $WARN -s -I"$V/include" "$SRC" -o "$NEW" -L"$V/mac" -lsherpa-onnx-c-api -Wl,-rpath,@executable_path -Wl,-rpath,@executable_path/../../Frameworks
}

case "${1:-}" in
  try)
    out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
    cat radio/sounds.txt radio/words.txt > "$out/words.lst" 2>/dev/null || true
    printf 'say\tone\t1\t16\t1.2\tMeridian two one four, Halden Tower, runway two seven left, cleared for takeoff.\nsay\ttwo\t1\t26\t1.2\tCleared for takeoff, runway two seven left, Meridian two one four.\n' \
      | "$RUN" --model "$V/model" --out "$out" --words "$out/words.lst" --threads "${THREADS:-4}" --finish
    [ -s "$out/one.wav" ] && [ -s "$out/two.wav" ] || die "nothing was spoken"
    echo "it speaks (done KEY SECONDS_OF_SPEECH MILLISECONDS_OF_WORK MILLISECONDS_WAITED)"; [ $HOST = mac ] && [ -t 1 ] && afplay "$out/one.wav" "$out/two.wav" || true
    exit 0;;
  sounds)
    w=$(mktemp); trap 'rm -f "$w"' EXIT; cat radio/sounds.txt radio/words.txt > "$w" 2>/dev/null || true
    printf '16 %s\n26 %s\n' "${2:-}" "${2:-}" | "$RUN" --model "$V/model" --phones --words "$w"; exit 0;;
  mac) FOR=mac;;
  "") FOR=$HOST;;
  *) sed -n '2,8p' "$0"; exit 2;;
esac

[ -f "$V/include/sherpa-onnx/c-api/c-api.h" ] || die "run tools/get_voices.sh first"
OUT=$V/$FOR/$(name $FOR); NEWDIR=$(mktemp -d); NEW=$NEWDIR/$(name $FOR)
if [ $FOR = linux ]; then
  [ -f $V/linux/libsherpa-onnx-c-api.so ] || die "run tools/get_voices.sh --for linux first"
  ${CC:-cc} $WARN -s -I$V/include $SRC -o "$NEW" -L$V/linux -lsherpa-onnx-c-api -lonnxruntime -Wl,-rpath,'$ORIGIN' -lm -lpthread
else
  [ -f $V/mac/libsherpa-onnx-c-api.dylib ] || die "run tools/get_voices.sh --for mac first"
  if [ $HOST = mac ] && [ "${1:-}" != mac ]; then
    clang -arch arm64 -mmacosx-version-min=11.0 $WARN -I$V/include $SRC -o "$NEW" -L$V/mac -lsherpa-onnx-c-api -Wl,-rpath,@executable_path -Wl,-rpath,@executable_path/../../Frameworks
    codesign --force --identifier com.haldentower.voices --sign - "$NEW"
  else zig_for_mac; fi
fi
chmod 755 "$NEW"; mv -f "$NEW" "$OUT"; rm -rf "$NEWDIR"
echo "built $OUT ($(wc -c < "$OUT" | tr -d ' ') bytes)"
