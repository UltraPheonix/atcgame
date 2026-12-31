#!/bin/bash
# Gets the natural voices: two speech models (Phonon 31M, and Kokoro 1.0 for what that one does not say) and the engine that runs them (sherpa-onnx with
# ONNX Runtime), about 340 MB to download, once.
#   tools/get_voices.sh                 full model, engine for this computer
#   tools/get_voices.sh small           the small model: 211 MB less on disk, the same sound, about twice as slow
#   tools/get_voices.sh --for windows   engine for Windows (to build the Windows version on any computer); also mac, linux, both (Mac and Linux), all
#   tools/get_voices.sh check           are all files there and unchanged?
# Everything goes to vendor/voices, which is not in git (files over 100 MB cannot go to GitHub). Every download is checked against the
# sums below before anything in it is used. VOICES_CACHE=folder keeps the downloads there and uses them the next time.
# Phonon is not downloaded: its files are changed for us (tools/voice_host/phonon_convert.py and phonon_pack.py make them out of the originals) and lie on no
# server yet. PHONON=folder (with text.onnx, sound.onnx, tables.bin and LICENSE.txt) or PHONON=file.tar.gz (with a folder phonon) takes them from this computer;
# their sums are checked like all others. Without them everything works and Kokoro speaks for everybody.
# Afterwards: tools/build_voice_host.sh. Without these files the game speaks with the voices of the Mac, and on Windows not at all.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=vendor/voices
MODELS=https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models
PYPI=https://files.pythonhosted.org/packages
VERSION=2.0.4
RUNTIME=https://raw.githubusercontent.com/microsoft/onnxruntime/v1.28.2/include/onnxruntime/core/session      # the version that is inside sherpa-onnx 2.0.4

sum() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
good() { [ -f "$1" ] && [ "$(sum "$1")" = "$2" ]; }
die() { echo "get_voices: $*" >&2; exit 1; }

# file, its sum
FILES="model/voices.bin 1c5a5b983d3d50d8586d437a51f3faa2da7919ce76a013c081e65671a3447c29
model/tokens.txt 6ebb6bb288f20f3ae8d004d3c2ca27697da27c037d75e81a60e2a6a663f95425
model/lexicon-us-en.txt 7daaab53a181be9885b853a8582bf1838186317e5dadacbcef9c426d6fa0da14
model/lexicon-gb-en.txt c4cbb37316f62210dff52718a7afcaae24f50c032cc75ab47ae67b831d1049e7
model/LICENSE.txt cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"
FULL="model/model.onnx b40f62b166ac8164b0627ef48a0b358eda0985e272fb03ef5252e7206305da11"
SMALL="model/model.int8.onnx 6bd8278f9da7ef00b4efba1478b05a8d284187dc3de441685ffe23e96c13ec61"
MAC="mac/libonnxruntime.dylib b0613d0ae53199a83b05fa48e169211498e9d40d54beaa372068ebe5ec5b0929
mac/libsherpa-onnx-c-api.dylib 90cd8573438f4e84134d8930843e7fbb0c99ecd0395021cb4983f78c1a1c99a5"
LINUX="linux/libonnxruntime.so 4b3607aebd1784b26b6f9b20e4bd974c7ab8287043e4d095cb7d2cb40b5e566e
linux/libsherpa-onnx-c-api.so b39629eda4ebcac8d952a928a2ef36d0b23d519a1b31cbdba1f87776602bfba7"
WINDOWS="windows/onnxruntime.dll 7f66f939a881baf4f46a2216496798edf4a1429878b646d12674aa62f27d8a25
windows/sherpa-onnx-c-api.dll ed3560d8abd22766f97c873c00e51701fa92be2a2b9a20646e21a8cde681fb6a"
HEADER="include/sherpa-onnx/c-api/c-api.h 584fab7e0a2e5efc2655fcf181f5949bf2fb506fbec0994c042cdf57b3ed277b"
RHEADER="include/onnxruntime/onnxruntime_c_api.h b69a133143c0da61782b2b02cc8a620d21ac139231fd211719776d10385135c1
include/onnxruntime/onnxruntime_ep_c_api.h db86df0f846b8d3bdbf429a5c76c5805293196575ca3c475878612591cd18e51
include/onnxruntime/onnxruntime_error_code.h 5ce3b054e798eced8d14f5b86e98692fd33470463f96194ce0700a2d53dd8721"
NEWER="phonon/text.onnx 517d34a1463ee5dd0363a934aaade63eb12d72c640a5df57d83b47d8586f04a9
phonon/sound.onnx e868f098f899cbdafe8ee26f815b69181392c22926316b6dc6aa5a7a9efe72e7
phonon/tables.bin 94323fdb3fcbaefb70531870b3826fe235e076e41ae65eb6f12b26f1e35632ef
phonon/LICENSE.txt c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4"

have() { local f s; while read -r f s; do good "$DEST/$f" "$s" || return 1; done <<< "$1"; }

SIZE=full; FOR=linux; [ "$(uname)" = Darwin ] && FOR=mac
while [ $# -gt 0 ]; do case "$1" in
  full|small) SIZE=$1;;
  check) bad=0; for g in "$FILES" "$NEWER" "$MAC" "$LINUX" "$WINDOWS"; do while read -r f s; do
      if [ ! -f "$DEST/$f" ]; then echo "not there  $f"; case "$f" in model/*) bad=1;; esac; elif good "$DEST/$f" "$s"; then echo "good       $f"; else echo "CHANGED    $f"; bad=1; fi; done <<< "$g"; done
    if have "$FULL"; then echo "good       full model"; elif have "$SMALL"; then echo "good       small model"; else echo "no model"; bad=1; fi; exit $bad;;
  --for) shift; FOR=${1:-}; case "$FOR" in mac|linux|windows|both|all) ;; *) die "--for mac, linux, windows, both (Mac and Linux) or all";; esac;;
  *) sed -n '2,10p' "$0"; exit 2;; esac; shift; done

mkdir -p "$DEST"; : > vendor/.gdignore          # Godot leaves this folder alone
WORK=$(mktemp -d "$DEST/.get.XXXXXX"); trap 'rm -rf "$WORK"' EXIT

# fetch URL SUM -> path of the checked file in $GOT
fetch() {
  local name=${1##*/} dir
  if [ -n "${VOICES_CACHE:-}" ] && good "$VOICES_CACHE/$name" "$2"; then GOT="$VOICES_CACHE/$name"; echo "from the cache: $name"; return; fi
  dir=$(mktemp -d "$WORK/dl.XXXXXX"); GOT="$dir/$name"; echo "downloading $name"
  curl --fail --location --proto '=https' --proto-redir '=https' --retry 3 --progress-bar -o "$GOT" "$1" || die "download failed: $1"
  good "$GOT" "$2" || die "$name is not the file it should be (sum $(sum "$GOT")). Nothing was installed."
  if [ -n "${VOICES_CACHE:-}" ]; then mkdir -p "$VOICES_CACHE"; mv "$GOT" "$VOICES_CACHE/$name"; GOT="$VOICES_CACHE/$name"; fi
}
# put FOLDER "file sum ..."  moves unpacked files to their place after checking each of them
put() { local f s; while read -r f s; do good "$1/${f##*/}" "$s" || die "$f is damaged"; mkdir -p "$DEST/$(dirname "$f")"; mv -f "$1/${f##*/}" "$DEST/$f"; done <<< "$2"; }

if [ $SIZE = full ]; then WANT=$FULL; ARCHIVE=kokoro-multi-lang-v1_0; ASUM=554078e536e7f426be00f3bda601307dbc26b3baa3607af962abe61fe167c25c
else WANT=$SMALL; ARCHIVE=kokoro-int8-multi-lang-v1_0; ASUM=986f8279096a8feeba7debbb229c9d878cb52caed46ad53279b2a0557bf121d7; fi
if have "$FILES" && have "$WANT"; then echo "the $SIZE model is already there"
else
  fetch "$MODELS/$ARCHIVE.tar.bz2" $ASUM; mkdir "$WORK/m"; names=()
  while read -r f s; do f=${f##*/}; names+=("$ARCHIVE/${f/LICENSE.txt/LICENSE}"); done <<< "$FILES
$WANT"
  echo "unpacking the model"; tar -xjf "$GOT" -C "$WORK/m" "${names[@]}"      # only the files we name, nothing else in the archive
  mv "$WORK/m/$ARCHIVE/LICENSE" "$WORK/m/$ARCHIVE/LICENSE.txt"
  put "$WORK/m/$ARCHIVE" "$FILES"; put "$WORK/m/$ARCHIVE" "$WANT"
fi
[ $SIZE = full ] && rm -f "$DEST/model/model.int8.onnx" || rm -f "$DEST/model/model.onnx"

wheel() {      # URL SUM "files"
  if have "$3" && have "$HEADER"; then echo "the engine is already there: ${3%%/*}"; return; fi
  fetch "$1" "$2"; local d f s; d=$(mktemp -d "$WORK/w.XXXXXX")
  while read -r f s; do unzip -q -j "$GOT" "sherpa_onnx/lib/${f##*/}" -d "$d"; done <<< "$3"
  unzip -q -j "$GOT" "sherpa_onnx/include/sherpa-onnx/c-api/c-api.h" -d "$d"
  tr -d '\r' < "$d/c-api.h" > "$d/h"; mv -f "$d/h" "$d/c-api.h"      # the package for Windows has the same file with other line ends
  put "$d" "$3"; put "$d" "$HEADER"
}
want() { local x; [ $FOR = all ] && return 0; for x; do [ "$FOR" = "$x" ] && return 0; done; return 1; }
if want mac both; then wheel "$PYPI/23/9b/28d6b76762ced68a3f90328b14117edece2e833f276526b4ef24a1d1197e/sherpa_onnx_core-$VERSION-py3-none-macosx_11_0_arm64.whl" e5ee190b0ec1ffb00b8bacb1b4b3aed1ad6ae4d4d16b9a4f245244cfe9c18e4a "$MAC"; fi
if want linux both; then wheel "$PYPI/eb/49/72fc824414b42d3f0729f9b6ed7f43c1c506b085b0f927f6217ebcbe6c02/sherpa_onnx_core-$VERSION-py3-none-manylinux2014_x86_64.whl" 085a997fd0d12f1b0dcc98c72dfeed8127be31d88399fb28122c524cb4585698 "$LINUX"; fi
if want windows; then wheel "$PYPI/17/1c/c257f40d17c228c627961f7d65fbb2aa4397c7393cb6779b99eeb32f9947/sherpa_onnx_core-$VERSION-py3-none-win_amd64.whl" c4ae7a06bedc35b52f1278c2dbddd5d33758ae0573a11357bcf87577c8502574 "$WINDOWS"; fi
if have "$RHEADER"; then echo "the headers of ONNX Runtime are already there"
else mkdir "$WORK/h"; while read -r f s; do fetch "$RUNTIME/${f##*/}" "$s"; cp "$GOT" "$WORK/h/"; done <<< "$RHEADER"; put "$WORK/h" "$RHEADER"; fi
if have "$NEWER"; then echo "Phonon is already there"
elif [ -z "${PHONON:-}" ]; then echo "Phonon is not there: Kokoro speaks for everybody. PHONON=folder or file.tar.gz puts it in."
else
  mkdir "$WORK/p"
  if [ -d "$PHONON" ]; then while read -r f s; do cp "$PHONON/${f##*/}" "$WORK/p/" || die "$PHONON has no ${f##*/}"; done <<< "$NEWER"
  else tar -xzf "$PHONON" -C "$WORK/p" --strip-components=1 phonon/text.onnx phonon/sound.onnx phonon/tables.bin phonon/LICENSE.txt || die "$PHONON is not a package with the four files of Phonon"; fi
  put "$WORK/p" "$NEWER"
fi
echo "in $DEST:"; du -sh "$DEST"/* | sed 's/^/  /'
echo "next: tools/build_voice_host.sh"
