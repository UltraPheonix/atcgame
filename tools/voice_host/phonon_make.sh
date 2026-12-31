#!/bin/bash
# Makes the four files of the newer voices (Phonon 31M) again out of what Gradium has published, and compares them with the sums in tools/get_voices.sh.
#   tools/voice_host/phonon_make.sh FOLDER      FOLDER gets work/ (downloads, about 1 GB with the Python packages, can be deleted) and phonon/ (80 MB, the result)
# Then: PHONON=FOLDER/phonon tools/get_voices.sh, tools/build_voice_host.sh. Needs curl, unzip and Python 3 with venv. Only the 31M model is free for a game: the
# larger ones of the same maker are CC BY-NC. All of it is Apache 2.0, see VOICES_3.md.
set -euo pipefail
[ $# = 1 ] || { sed -n '2,6p' "$0"; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd); mkdir -p "$1"/work/voices "$1"/phonon; cd "$1"
BUNDLE=https://github.com/gradium-ai/xn-ptts/releases/download/v0.10.2/phonon-31m-en-coreml.zip                         # both networks, made for Core ML on a Mac, and the word pieces
BUNDLE_SUM=4019f3cda8e9922872243e5fdbcf33b359ff47f09b66050d7715f993450a4d14
MODEL=https://huggingface.co/gradium/phonon-31m-en/resolve/a924866d9e6e2ad91fc3c797d3ef28587f021026                       # one table of it and the licence
VOICES=https://huggingface.co/gradium/phonon-voices/resolve/6eb682034a8b7ddf8b0cc14664975b93f1bcb403                      # the voices, one file of 256 KB each
get() { [ -s "$2" ] || { curl -sS --fail --location --retry 3 -o "$2.part" "${@:3}" "$1" && mv "$2.part" "$2"; }; }
sum() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

get $BUNDLE work/bundle.zip; [ "$(sum work/bundle.zip)" = $BUNDLE_SUM ] || { echo "bundle.zip is another file than it was: $(sum work/bundle.zip)" >&2; exit 1; }
[ -d work/phonon-31m-en ] || unzip -q work/bundle.zip -d work
# flow_lm.condition_provider.conditioners.speaker_wavs.output_proj.weight (bfloat16, 512 x 512) out of model.safetensors: 8 + 21216 bytes of head, then at 41372868
get $MODEL/model.safetensors work/projection -r 41394092-41918379; [ "$(sum work/projection)" = 75806a39c3321def2af4bd711c8e8455a6987b47e54e77a351a394900b5fdff5 ] || { echo "the table of the model is not the one it was" >&2; exit 1; }
get $MODEL/LICENSE phonon/LICENSE.txt
grep -v '^#' "$HERE/phonon_voices.lst" | cut -f1 | while read -r id; do get "$VOICES/voices/$id.safetensors" "work/voices/$id.safetensors"; done
[ -x work/env/bin/python ] || { python3 -m venv work/env; work/env/bin/pip -q install onnx==1.24.0 onnxruntime==1.32.0 coremltools==9.0 numpy==2.6.0; }
work/env/bin/python -I "$HERE/phonon_convert.py" work/phonon-31m-en phonon
work/env/bin/python -I "$HERE/phonon_pack.py" work/phonon-31m-en work/voices work/projection "$HERE/phonon_voices.lst" phonon/tables.bin
bad=0; for f in text.onnx sound.onnx tables.bin LICENSE.txt; do s=$(sum phonon/$f); if grep -q "phonon/$f $s" "$HERE/../get_voices.sh"; then echo "the same as ever  $f  $s"; else echo "ANOTHER FILE      $f  $s"; bad=1; fi; done
[ $bad = 0 ] || echo "Another version of onnx or a changed list of voices does this. Listen and check (tools/voice_check), then put the new sums into tools/get_voices.sh."
