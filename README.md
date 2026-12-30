# Halden Tower

A 3D air traffic control game for Mac, made with [Godot 4.7](https://godotengine.org). You work in a control tower at a fictional airport, Halden Bay: look out of the windows, use the screens and switches around you, and guide planes by radio.

**Not finished yet, but you can play it.**

## Install and update
You need a Mac with an Apple chip (M1 or newer) and macOS 12 or newer.

**The easy way:** open the [newest release](https://github.com/UltraPheonix/atcgame/releases), download the `.dmg` file, open it and drag Halden Tower onto the Applications folder. Your Mac blocks the game the first time, because it isn't registered with Apple. Open **System Settings**, **Privacy & Security**, scroll down and press **Open Anyway**. You only do this once.

**The other way** doesn't need that step, and it also updates the game:

1. Open the **Terminal**: press Command and Space, type `Terminal`, press Return.
2. Paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/UltraPheonix/atcgame/main/install.sh | bash
```

A newer macOS may warn you the first time ("Possible malware, Paste blocked"), because the line comes from a web page. That is good to know in general: only paste lines from pages you trust. If you copied it from here, press "Paste Anyway".

It downloads the newest version, checks the file, puts the game into your Applications folder and opens it. **The same line updates the game later.** The start page of the game also shows a button when there is a new version. Your saved airport stays as it is.

At every start the game asks GitHub once whether there is a newer version. It sends nothing about you. You can switch that off in the settings.

To remove the game, put "Halden Tower" from the Applications folder into the Trash.

## What is in it
- **Four desks** in the top room of a tower, Delivery, Ground, Tower and Approach, each with five screens and real dials
- **Boss mode:** you run the whole airport from one curved desk: people, gates, repairs, runways and emergencies
- **Free play** that never ends: the clock, the date and the weather move on, and the airport is saved
- A tower with six floors to walk through, with power, computers, radios and machines that really work and fail
- Different days, eight kinds of emergencies, and natural voices that work without the internet

Still to come: career mode and three smaller towers.

## Build it yourself
Open the folder in Godot 4.7.2 and press Play, or export with the "macOS" preset. `tools/release.sh` builds and checks everything that belongs to a release.

Natural voices are fetched once, about 340 MB, and are not in the repository:

    tools/get_voices.sh          # speech model and engine, checked against their checksums, into vendor/voices
    tools/build_voice_host.sh    # the small program that speaks; "try" says a sentence

After that the export puts them into the Mac app by itself. Without them the game uses the voices installed on the Mac.

## Where things are
`DESIGN.md` explains how it fits together. `BEAUTY.md`, `FUN.md`, `TOWERS.md`, `SYSTEMS.md` and `DETAIL.md` say what each part should become. Sources and licences are in `CREDITS.md`.
