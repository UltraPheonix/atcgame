# Voices that sound like people

The owner: "Can you make the voices better as well?" Today the Mac's reading voice (`/usr/bin/say`) speaks every line. It sounds like a machine.

## What we have proved (30 December)
Kokoro 1.0 (Apache 2.0) with sherpa-onnx 2.0.4 (Apache 2.0) runs without internet as a separate program, 54 speakers, on Linux and on Apple chips. Folder `/tmp/atc-work/voice`: `say.sh SPEAKER LENGTH OUT TEXT`, `radio.py` (radio path), `rx/scene.wav` (a first scene).
Downloads: `https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2` (333 MB) or `kokoro-int8-multi-lang-v1_0.tar.bz2` (126 MB); programs from PyPI `sherpa-onnx-bin` and `sherpa-onnx-core` (wheel macosx_11_0_arm64).
English speakers 0 to 27 (American women 0-10, men 11-19, British women 20-23, men 24-27), and 28 and later (Spanish, French, Hindi, Italian, Japanese, Portuguese, Chinese) speak English with a real accent: good for foreign crews.

## What it must become
1. **Engine** in `radio/voices.gd` as a third kind beside `say` and `espeak`, first choice when its files are there, `say` as the fall-back. The model stays loaded in one long-running helper process (a small program that reads lines and writes clips), so that a line is ready in well under half a second on an M4; lines that can be foreseen are made ahead. Never a hitch in the picture, never a shell, no internet while playing.
2. **Getting the files:** `tools/get_voices.sh` downloads engine and model with checksums into `vendor/voices/` (not in git, files over 100 MB cannot go to GitHub); the build puts them inside the app (Contents/Resources), signed together with it. Licences in CREDITS.md, also espeak-ng (GPL 3) data that the engine uses for unknown words: named honestly, kept as a separate program.
3. **People, not a voice list.** Every pilot, controller, technician, fire chief, airline clerk has a speaker, an accent, a tempo, a manner and stays the same all day. No two people on one frequency sound alike. Co-workers in the room (people/) keep one voice each, on the radio, on the phone and beside you.
4. **They talk like people:** short breath before a long line, small pauses at commas, numbers in groups, "uh" when searching, quicker in the rush, slower and lower when tired, tense and short in an emergency, relieved after. Words that must be right: airline names, fixes, "niner", "Alfa", taxiway letters, "point". A list of pronunciations, checked by ear-like tests (transcribe the clip or compare lengths and phonemes).
5. **Every way sounds different:** aircraft radio (300 to 3000 Hz, compressor, cockpit of that type behind it, distance, squelch tail, weak and noisy far away, a squeal when two talk at once), vehicle radio with an engine behind, telephone, red line, loudspeaker in the hall, and a clean voice in the room that comes from where the person sits.
6. **Your own voice** in the headset: natural, a little sidetone, can be switched off.
7. **Measured:** time from order to sound, loudness even to 1.5 dB, no clipping, no cut-off ends, 40 minutes of dense traffic without a missing line, memory under 700 MB.

## How the radio sounds (audio/audio.gd, radio/speaker.gd, radio/cast.gd)
One voice has two buses: **WayN** is his microphone and transmitter (band, presence, automatic level, overdrive), **SetN** the receiver of this one voice in the tower. Hiss, clicks and crackle join on the Set; it evens out the level, and its volume is how loud the frequency is (`Audio.level_way`), behind the automatic level: 8 dB softer is 8 dB softer, words and noise alike. Then RadioRx, or the spare set, the loudspeaker or one side. Clips without a RadioSpeaker use the bus Ear.
Never squeeze harder than now: with 16 dB of make-up gain the cockpit came up in every pause and was as loud as the words. `tests/voices_air_test.gd` records every scene from the engine and measures it (in real time, without `--fixed-fps`):

| dB between the words and what is behind them, 0.35 to 1.85 s after the last word | before | now |
|---|---|---|
| jets (flying, climbing, on the ground, heavy, business) | -0.2 to 1.2 | 14 to 17 |
| helicopter | -0.1 | 9.0 |
| propeller, piston | 0.1, 1.7 | 14.9, 14.7 |
| fire truck, car | 0.9, 0.5 | 13.4, 15.2 |
| a frequency set 8 dB / 16 dB softer is softer by | 1.2 / 2.7 | 8.0 / 16.0 |

Every crew comes in a little softer or louder than the next (-5 to +2 dB, never below -3 in an emergency), the same all day.

## Who answers when (radio/radio.gd, radio/speaker.gd)
On a busy frequency people wait for each other for a third of a second, not for one or two. An answer comes after a time that is mostly short and sometimes long: log-normal, in the middle 0.35 s on Tower and 0.52 s on Approach. The button is pressed a moment before the first word and let go a moment after the last (`BUTTON`), and the frequency belongs to a line as long as its sound really lasts (`air_time()`), not as long as the text was estimated: a quick voice frees it earlier, a slow one is never cut off. `tests/voices_turns_test.gd` holds that: 4.10 s of words take the frequency for 4.40 s, and 8.70 s of words in a slot of 7.10 s are heard to the end.

## One voice for each person (radio/cast.gd)
Whoever speaks beside you, on the telephone, on the red line and on the radio takes his voice from `RadioCast.PEOPLE` and nowhere else; `people/`, `boss/`, `field/desk/` and `core/freeplay.gd` only ask for it. In the room he talks slower than on the radio (`RadioTalker.PACE`), and the room answers a little (bus Room, a short reverb). A crew has the same voice on every frequency and all day.

## How they talk (radio/spoken.gd, radio/talker.gd, tools/voice_host/shape.h)
Pauses are what makes a voice sound read. The helper finds the pauses inside a finished line and brings each between two limits that fit the mood (`RadioSpoken.REST`: calm 0.10 to 0.25 s, in a rush 0.05 to 0.12, in an emergency 0.20 to 0.42). Nobody breathes loudly on a radio: a breath is 0.03 of the voice, 0.08 in an emergency, and there is none in a rush. "Uh" only where somebody looks something up. Figures that belong together stay together, a squawk is never interrupted by a breath, and a comma before a callsign stays. The subtitle is the text before any of this, so it has the same words as the voice.
An order to the helper is one line with ten fields (`tools/voice_host/voice_host.c`, protocol 2): pitch, melody, breath and the two limits of the pauses go with every line.

## Fear is higher (radio/spoken.gd FEAR, tools/voice_host/bend.h)
Somebody with a dead engine speaks about a quarter higher and with more melody, not only faster. The helper bends the finished line (PSOLA: whole periods of the voice are moved, words and formants stay), at most 1.25 times up. Tense crews get 1.10. It costs 50 to 80 ms a line, once, in the helper.

## Two sets of voices (radio/voices.gd FRESH, tools/voice_host/phonon.h)
The owner heard both and chose the newer ones: **Phonon 31M** by Gradium (Apache 2.0; only this size may be passed on with a game). It speaks for everybody. **Kokoro** stays behind it. A person is still a number of `RadioVoices.SPEAKERS`, so casting, saved games and tests do not depend on which files are there; `FRESH` says which newer voice, which seed and how much melody belongs to the number, and the numbers from 54 on (French, German, Dutch, Polish, Scandinavian, Spanish crews) name the Kokoro voice that stands in.
- **When Kokoro speaks instead:** the folder `phonon` is missing; the player has switched "Newer voices" off (setting `audio/new_voices`, seen only when the files are there); the networks do not start on this computer; the helper has ended twice or never got ready (`RadioVoices._host_gone`); or one line fails: the helper compares its length with the number of syllables, tries three more seeds when words must be missing or said twice, and then gives the whole line to Kokoro. A slow computer is no reason: Kokoro needs almost three times as long for the same line. It is loaded only when it is needed and leaves the memory five minutes later.
- The files: `PHONON=folder tools/get_voices.sh` puts them in from this computer (they lie on no server yet), `tools/voice_host/phonon_convert.py` and `phonon_pack.py` make them, byte for byte the same, out of the originals. `phonon_voices.lst` is the list of voices (a new voice: a line there, pack again, a number in `SPEAKERS`, `ABOUT` and `FRESH`; `tests/voices_fresh_test.gd` compares the lists). Never one of the twelve invented characters, never a voice that is meant to be a real person.
- The order to the helper carries both: speaker `13/12/1` = Kokoro 13, Phonon voice 12, seed 1. The same seed gives the same clip for ever.
- Pace, pauses, pitch and melody are set afterwards (`shape.h`, `bend.h`). These voices read as lively as an advertisement, so their melody is made narrower (`RadioSpoken.MELODY`), and the own callsign at the end of an answer goes 10 % faster and 1.5 dB softer (`{own}`).
- They read ordinary writing. What they say wrong gets another spelling in `radio/spelling.txt` ("al timiter"), and equal figures in a row need a comma or one gets lost: `RadioSpoken.group_figures` writes "one three three point three, three five".
