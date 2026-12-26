# Halden Tower

A first-person air traffic control tower game for Mac, made with [Godot 4.7](https://godotengine.org).

You walk around a control tower at Halden Bay International, a fictional airport, and work real positions: Clearance Delivery, Ground, Tower and Approach. You build instructions by clicking them together, pilots read them back, and AI controllers cover the desks you are not sitting at.

**Status:** in development. The airport layout, menus and on-screen display are here. The simulation, 3D world and control panels are being added.

## Running it

1. Install Godot 4.7.2.
2. Open `project.godot` in Godot.
3. Press the play button.

## Where things are

| Folder | What is in it |
|---|---|
| `core/` | Airport map, shared data and the code that starts the game |
| `ui/` | Menus, on-screen display and the guided first shift |
| `tests/` | Automatic checks, run with `tools/gd.sh test all` |
| `tools/` | Scripts that test the game and generate its art |
| `DESIGN.md` | The rules every part of the game follows |

Fonts: B612 by Airbus, under the SIL Open Font License (`assets/fonts/B612-OFL.txt`).
