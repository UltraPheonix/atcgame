# Halden Tower

A 3D air traffic control game for Mac, made with [Godot 4.7](https://godotengine.org). You work in a control tower at a fictional airport, Halden Bay: look out of the windows, use the screens and switches around you, and guide planes by radio.

**Unfinished.** This is work in progress, not a beta. What is here today:

- the airport, land, weather, planes and control tower in 3D
- simulated traffic, radio calls, radar, flight strips and clearance delivery
- a working model of the tower's power, computers and radios (its physical switches are still being made)

Not joined up yet: the instruction screens on the desks, career mode, and three of the four towers.

## Run it
Open the folder in Godot 4.7.2 and press Play, or export with the "macOS" preset.

Natural voices are fetched once, about 340 MB, and are not in the repository:

    tools/get_voices.sh          # speech model and engine, checked against their checksums, into vendor/voices
    tools/build_voice_host.sh    # the small program that speaks; "try" says a sentence

After that the export puts them into the Mac app by itself. Without them the game uses the voices installed on the Mac.

## Where things are
`DESIGN.md` explains how it fits together. `BEAUTY.md`, `FUN.md`, `TOWERS.md`, `SYSTEMS.md` and `DETAIL.md` say what each part should become. Sources and licences are in `CREDITS.md`.
