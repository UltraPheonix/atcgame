# Halden Tower

A 3D air traffic control game for Mac and Windows, made with [Godot 4.7](https://godotengine.org). You work in a control tower at a fictional airport, Halden Bay: look out of the windows, use the screens and switches around you, and guide planes by radio.

**Not finished yet, but you can play it.**

## Install and update on a Mac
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

## Install and update on Windows
You need Windows 10 or 11 (64 bits, not a PC with an ARM chip), about 3 GB of free space and a graphics card that knows Vulkan or Direct3D 12, with a driver from the last few years. Our estimate for a smooth picture is 8 GB of memory, better 16, and a graphics card with 4 GB of its own. A laptop without one may start the game, but it will be slow.

The Windows version is new. It is tested with a stand-in for Windows and has run on one real PC so far, so please say so if something doesn't work.

The quick way: open PowerShell from the Start menu and paste this line. It loads the newest setup, checks it and installs it. The same line later brings the game up to date.

```powershell
irm https://raw.githubusercontent.com/UltraPheonix/atcgame/main/install.ps1 | iex
```

Or by hand:

1. Open the [newest release](https://github.com/UltraPheonix/atcgame/releases) and download the file that ends in `-Setup.exe`.
2. Open it. Windows shows a blue window: **"Windows protected your PC"**. It does that with every program that isn't signed with a paid certificate, and this game isn't. Press **More info**, then **Run anyway**. Do that only if you downloaded the file from this page.
3. Follow the setup. It needs no administrator. The game is in the Start menu afterwards.

**Updating:** press the button on the start page of the game when there is a new version, or run the newer setup. Your saved airport stays as it is.

If the picture is wrong or stays black, update the driver of your graphics card, or start "Halden Tower (if the picture is wrong)" from the Start menu: it draws with Direct3D 12 instead of Vulkan.

To remove the game, open **Settings**, **Apps**, **Installed apps**. It asks whether your saved airport should go, too. If you don't want the setup, the file that ends in `-Windows.zip` holds the same game: unpack it and open `Halden Tower.exe`.

## What is in it
- **Your company:** you begin on an island with a tiny airport and do everything yourself from one desk. You earn money, build, repair and sleep. Then you buy the big tower across the bay, hire people, pay wages, open more runways and gates, and run it all from an office with a bedroom
- **Four desks** in the top room of a tower, Delivery, Ground, Tower and Approach, each with five screens and real dials
- **The boss table:** you run the whole airport from one curved desk: people, gates, repairs, runways and emergencies
- **Free play** that never ends: the clock, the date and the weather move on, and the airport is saved. Also on the small island, where you do everything yourself
- A tower with seven floors to walk through, with power, computers, radios and machines that really work and fail
- Different days, eight kinds of emergencies, and natural voices that work without the internet

Still to come: the massive tower with four runways.

## Build it yourself
Open the folder in Godot 4.7.2 and press Play. `tools/release.sh mac` and `tools/release.sh windows` build and check everything that belongs to a release; the Windows version can be built on a Mac or on Linux, too. `tools/get_tools.sh` fetches Godot, its templates and the program that makes the setup. GitHub does the same by itself (`.github/workflows/build.yml`) when a tag like `v0.3.0` is pushed.

Natural voices are fetched once, about 340 MB, and are not in the repository:

    tools/get_voices.sh          # speech model and engine, checked against their checksums, into vendor/voices
    tools/build_voice_host.sh    # the small program that speaks; "try" says a sentence

For Windows: `tools/get_voices.sh --for windows` and `tools/build_voice_host.sh windows`. After that the export puts them into the game by itself. Without them the game uses the voices installed on the Mac, and on Windows the radio is text only.

## Where things are
`DESIGN.md` explains how it fits together. `BEAUTY.md`, `FUN.md`, `TOWERS.md`, `SYSTEMS.md` and `DETAIL.md` say what each part should become. Sources and licences are in `CREDITS.md`.
