#!/bin/bash
# Runs Godot on a private copy of the project so parallel builders never corrupt each other's import cache.
#   AGENT=<your-name> tools/gd.sh sync                         copy sources + import assets, print script errors
#   AGENT=<your-name> tools/gd.sh test <suite|all> [args]      headless tests/<suite>_test.gd
#   AGENT=<your-name> tools/gd.sh shot out.png WxH [--args]    screenshot of core/main.tscn (software renderer, slow: seconds per frame)
#   AGENT=<your-name> tools/gd.sh run [--args]                 headless run of the game with user args (add --quit-after style flags yourself)
#   AGENT=<your-name> tools/gd.sh raw <godot args...>          anything else
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd); A=${AGENT:-main}; W=${WORK_ROOT:-/tmp/atc-work}/$A; mkdir -p "$W"
sync_() {
  rsync -a --delete --filter='protect *.import' --filter='protect *.uid' --filter='protect /.godot' --exclude=/.git --exclude=/build --exclude=/.godot --exclude=/tools/cache "$SRC/" "$W/"
  if [ ! -d "$W/.godot" ] && [ -d "${WORK_ROOT:-/tmp/atc-work}/_seed/.godot" ]; then cp -r "${WORK_ROOT:-/tmp/atc-work}/_seed/.godot" "$W/.godot"; fi
  (cd "$W" && timeout 900 godot --headless --import 2>&1 | grep -vE '^\s*$|\[ *[0-9]+% \]|\[ DONE \]|^Godot Engine|tts_linux|synth|libspeechd|TextServer' | grep -E 'ERROR|SCRIPT|Parse|at:|WARNING' | head -${ERRLINES:-40})
  rsync -a --ignore-existing --include='*/' --include='*.import' --include='*.uid' --exclude='*' --exclude=/.godot "$W/" "$SRC/" 2>/dev/null
}
FILT='tts_linux|"synth" is null|libspeechd|^Godot Engine|^OpenGL|^Vulkan|^\s*$'
CMD=${1:-sync}; shift || true
case $CMD in
  sync) sync_;;
  test) sync_; S=$1; shift; cd "$W" && timeout ${T:-900} godot --headless --audio-driver Dummy res://tests/runner.tscn -- --suite=$S "$@" 2>&1 | grep -vE "$FILT";;
  run) sync_; cd "$W" && timeout ${T:-600} godot --headless --audio-driver Dummy res://core/main.tscn -- "$@" 2>&1 | grep -vE "$FILT";;
  shot) sync_; OUT=$(realpath -m "$1"); SIZE=$2; shift 2; cd "$W"
    for i in $(seq 600); do for s in 1 2; do exec 9>/tmp/atc-render-$s.lock; if flock -n 9; then
      timeout ${T:-900} xvfb-run -a -s "-screen 0 ${SIZE}x24" godot --audio-driver Dummy --rendering-method forward_plus --resolution $SIZE res://core/main.tscn -- --shot="$OUT" "$@" 2>&1 | grep -vE "$FILT" | head -${ERRLINES:-60}; exit; fi; done; sleep 2; done;;
  raw) sync_; cd "$W" && timeout ${T:-900} godot "$@" 2>&1 | grep -vE "$FILT";;
esac
