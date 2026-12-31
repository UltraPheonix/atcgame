# Voice 3: the newer voices (Phonon 31M), kept for 0.5.0

The owner heard three sets of recordings, chose the third, and then moved it to 0.5.0. Version 0.4.0 has everything around the voices (branch `voices-a`: clearer radio, quicker answers, one voice for each person, how they talk, fear), still spoken by Kokoro. This branch, `voices-3`, is `voices-a` merged with `next040`, and on top of it the newer voices. The files of the model are **not** in it and lie on no server; the next chapter makes them again. How it works inside: last chapter of `VOICES.md`.

## Make everything again from this branch alone
```
tools/get_voices.sh --for linux                          # or mac, windows, all: Kokoro, the engine, the headers of ONNX Runtime
tools/voice_host/phonon_make.sh /some/folder             # downloads the originals and makes the four files, 80 MB; checked: byte for byte the same every time
PHONON=/some/folder/phonon tools/get_voices.sh           # checks their sums and puts them into vendor/voices/phonon
tools/build_voice_host.sh                                # Linux or Mac: on that computer. "windows" and "mac" with zig (tools/get_tools.sh windows brings it)
godot --headless --path . --import
```
| file in vendor/voices/phonon | bytes | sha256 |
|---|---|---|
| text.onnx | 28,009,617 | 517d34a1463ee5dd0363a934aaade63eb12d72c640a5df57d83b47d8586f04a9 |
| sound.onnx | 41,235,554 | e868f098f899cbdafe8ee26f815b69181392c22926316b6dc6aa5a7a9efe72e7 |
| tables.bin (54 voices, word pieces) | 11,120,311 | 94323fdb3fcbaefb70531870b3826fe235e076e41ae65eb6f12b26f1e35632ef |
| LICENSE.txt (Apache 2.0) | 11,357 | c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4 |

What `phonon_make.sh` downloads (addresses with their revision, so that they stay the same):
- `https://github.com/gradium-ai/xn-ptts/releases/download/v0.10.2/phonon-31m-en-coreml.zip`, 95,743,095 bytes, sha256 4019f3cda8e9922872243e5fdbcf33b359ff47f09b66050d7715f993450a4d14: both networks for Core ML, the word pieces.
- `https://huggingface.co/gradium/phonon-31m-en/resolve/a924866d9e6e2ad91fc3c797d3ef28587f021026/model.safetensors`, only the bytes 41394092 to 41918379: the table that turns a voice into rows; and `LICENSE` from the same place.
- `https://huggingface.co/gradium/phonon-voices/resolve/6eb682034a8b7ddf8b0cc14664975b93f1bcb403/voices/ID.safetensors` for the 54 IDs in `tools/voice_host/phonon_voices.lst`. `voices.jsonl` beside them describes all 165.
- Python packages onnx 1.24.0, onnxruntime 1.32.0, coremltools 9.0, numpy 2.6.0.

## What it may be used for
Read on 31 December; the pages are kept in `tools/voice_host/phonon_licence`. The 31M English model and the voices are **Apache 2.0**. The other sizes (40M, all languages) are CC BY-NC and must never get into the game. Duties, all met on this branch: the text of the licence lies beside the files and goes into the app (`phonon/LICENSE.txt`), the maker is named and our changes are described (`CREDITS.md`, `NOTICES.txt`), and the settings page says that all voices are made by a computer. The maker asks not to imitate real people; we take none of the 12 invented characters either.

## What works
Measured on a busy Linux computer with 4 cores; the newer voices and Kokoro in turn, the same lines.

| | Kokoro | newer voices |
|---|---|---|
| from the order to the finished sound, in the middle (worst) | 4.80 s (9.16 s) | 1.65 s (3.14 s) |
| work for one second of speech | 1.43 s | 0.54 s |
| memory of the helper while speaking | 644 to 651 MB | 172 to 195 MB; with both loaded 797 MB at most |
| 239 to 260 lines of real shifts through a speech recogniser: words that count and were missed | 30 of 2105 (1.4 %), 21 lines | 9 of 2291 (0.4 %), 5 lines |
| 432 lines with every heading, altitude, runway, frequency, taxiway, gate, letter and airline | not measured | 9 of 4191 (0.2 %), 9 lines, one of them with a wrong figure |
| files | 366 MB | 80 MB more (72 MB packed) |

- 54 voices, one for each speaker of the game, chosen by listening tests of a recogniser and by their description; foreign crews are people from there who speak English (France, Germany, Netherlands, Poland, Sweden, Norway, Spain, Italy, India, Japan, Korea).
- Kokoro speaks instead: without the files; when the player switches "Newer voices" off (`audio/new_voices`, on the settings page); when the networks do not start; when the helper ends twice; and for one line whose length cannot be right after four tries. It is loaded only then.
- Suites that passed on this branch: voices_fresh, voices_text, voices_spoken, voices_words, voices_cast, voices_lines, voices_ahead, voices_speed, voices_samples, radio_audio, radio_voices, radio_phraseology.

## What does not work yet
1. **"Hotel, Kilo" becomes "Hotelo".** A comma makes the pause, and these two letters run into one. It is this pair and not chance: five seeds out of five. "Hotel Kilo" without a comma and "Hotel; Kilo" were right in one try each. Nobody has tried all pairs of taxiway letters; that is the first thing to do. The length of a line does not show such a loss (it varies by 8 %).
2. Priya (speaker 31) swallows "cleared" at a quick pace, in 2 of her 8 lines of the long list. Another seed or another voice. `tools/voice_check/seedjob.py` makes the test.
3. In one line of 432 "one zero zero" came out as "one, something, zero" (voice Hugh, speaker 27).
4. Nothing has been tried on a Mac or on Windows, neither the helper nor the time. Both programs were compiled here with zig. `win.h` loads our own `onnxruntime.dll` by its full path, because Windows has an older one of the same name.
5. No person has judged the 54 voices one by one. The accents come from a description and from a classifier that is unsure with made-up voices. There is no Chinese voice: Koreans speak for those crews.
6. `tests/voices_natural_test.gd` (the helper dies three times: newer voices, Kokoro, system voice), the traffic suites, boss, people and menu suites have not been run with the newer voices, and nobody has looked at the settings page with its third button.
7. `installer/test_install.py` fails in `release_half` with and without this branch.

## Next steps, in this order
1. Merge the newest version into this branch. `voices-a` got three more commits after this branch began (c7c2f1d, ee5d16c, f628df7), and `next040` went on, too. ee5d16c limits the tempo to 1.33 (`RadioSpoken.QUICKEST`) because Kokoro drops short sounds above 4/3; whether the newer voices need that limit has not been tested. The last time `radio/cast.gd` was in conflict (people with the speakers 55, 58, 59, 60 have a Kokoro stand-in on the other side).
2. All pairs of taxiway letters and exits, by the ground controller (speaker 14) and three crews; then change the comma in `RadioSpoken` for these voices, where `group_figures` already does it for equal figures.
3. `godot --headless --path . --audio-driver Dummy --fixed-fps 60 res://tests/runner.tscn -- --suite=voices_lines --all --round=1` with `HALDEN_LINES=folder`, then `tools/voice_check/speak.sh folder` and `python3 tools/voice_check/earlines.py folder` (what these need stands at the top of `ear.py`). Only round 0 has been heard. Repeat until no figure is lost; a person whose voice cannot do it goes out of `FRESH`, then Kokoro speaks for him.
4. On a Mac and on Windows: `godot --headless --path . res://tests/runner.tscn -- --suite=voices_speed`. It prints the time from the order to the sound for both kinds and the memory over 40 lines.
5. The suites under "does not work yet", 6. Then a recording for the owner: `HALDEN_SAMPLES=folder godot --headless --path . --audio-driver Dummy res://tests/runner.tscn -- --suite=voices_samples --voice --only=9_everybody`.
6. Ask the owner whether the four files may lie on a public server (a release of this project). Only then a download in `tools/get_voices.sh`; until then they come from a folder. `tools/release.sh` builds with and without them and says so.
7. Worth a thought: with these voices in front, Kokoro could come in its small form (`tools/get_voices.sh small`), 211 MB less on the disk.
