#!/bin/bash
# speak.sh FOLDER [kokoro]   makes FOLDER/wav/KEY.wav of every order in FOLDER/job.txt with the helper of this copy of the game (Linux), 250 at a time because it keeps 256.
#                            kokoro = without the newer voices
set -euo pipefail
G=$(cd "$(dirname "$0")/../.." && pwd); V=$G/vendor/voices; D=$(cd "$1" && pwd); mkdir -p "$D/wav"; cd "$D"; more=(); [ "${2:-}" = kokoro ] || more=(--phonon "$V/phonon" --spelling "$G/radio/spelling.txt")
cat "$G/radio/sounds.txt" <(echo) "$G/radio/words.txt" <(echo) > words.lst; : > done.txt; rm -f part_*; split -l 250 job.txt part_
for p in part_*; do LD_LIBRARY_PATH=$V/linux nice -n 10 "$V/linux/voice_host" --model "$V/model" --out wav --words words.lst ${more[@]+"${more[@]}"} --threads 2 --finish --log host.log < "$p" >> done.txt 2>&1; done; rm -f part_*
awk -F'\t' '$1=="done"{s+=$3;w+=$4;n++} $1=="fail"{f++} END{printf "%d clips, %d failed, %.2f s of work for one second of speech\n",n,f,w/s/1000}' done.txt
