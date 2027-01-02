# New floors, more subsystems

The owner: "make subsystems more complex, add many rooms, and many features", "electronics feel complex but somewhat manageable",
"multiple stations and multiple monitoring stations". Order: this belongs to the main tower and comes before career mode.

## Levels (heights in tower coordinates, floor surface)
| Level | y | Rooms |
|---|---|---|
| Roof | 54.6 | open deck: aerials, wind mast, radar drive, beacon, lightning rods |
| 12 | 50.0 | cab (exists) |
| 11 | 45.5 | radar room, equipment room (exist) |
| 10 | 41.2 | **server hall**, **telecom room**, **battery room** |
| 9 | 36.9 | **monitoring centre** (4 stations and a video wall), **briefing room**, **recording archive** |
| 8 | 32.6 | **break room** with windows, **training room**, **lockers** |
| 7 | 28.3 | **office** of the company with windows, **bedroom**, **bathroom** |
| B | -36.0 | **plant hall** (transformer, generator 2, fuel, chillers, fire pump), **workshop** with spare parts |

Clear height 3.0 on 7 to 10, 4.2 in the plant hall.

## One plan for levels 7, 8, 9 and 10 (x east, z south; octagon with inner apothem 7.24, like the radar room)
- Lift doors: middle x -5.15, wall z 4.05, facing north (same spot as in the radar room). Stairs door: middle x -3.2, wall z 4.05, facing north.
- Lobby: x -7.2..1.0, z 1.4..4.05.
- Big room: everything north of z 1.4. Door from the lobby: middle x -1.0 in the wall z 1.4, 1.2 wide.
- South-east room: x 1.0..7.2, z 1.4..7.2. Door from the lobby: middle z 2.7 in the wall x 1.0.
- South-west small room: x -2.3..1.0, z 4.05..7.2. Door from the lobby: middle x -0.6 in the wall z 4.05.
- Which is which: 10 = server hall / telecom / battery. 9 = monitoring / briefing / archive. 8 = break room / training / lockers. 7 = office / bedroom / bathroom.

## Plant hall (basement, rectangle x -9..9, z -7..7, no windows)
Lift doors x -5.15, z 4.05 facing north, as everywhere; lift lobby x -7.2..-2.3, z 2.2..4.05. Workshop: x 3.0..9, z 1.0..7, door in the wall x 3.0 at z 2.5.
Rest is the hall. Transformer x -8.5..-6, z -6.5..-4. Generator 2 x -4.5..0.5, z -6..-3.5. Fuel tank and pumps x 1.5..4.5, z -6.5..-4. Chillers and pumps x 5.5..8.5, z -6.5..-1. Fire pump x -8.5..-6, z -2..0.

## Rules
- Moving: the lift is a real cabin with doors, buttons and a floor display; it needs its breaker. Without power: the stairs, slower. One can never be trapped.
- A level is only visible and only calculates its looks while the player is on it. 60 frames a second or more.
- Everything works by itself while it is healthy. One thing at a time goes wrong. Every trouble shows in the monitoring centre with: what, what it costs, which level and room, what to do. A quick way round from a desk, a proper repair in the room.
- What can be touched does something. What does nothing must not look as if it did.
- Names of rooms and switches are the ones above; short, plain English.

## Who builds what
- **Floors helper:** lift, stairs, shells, doors, lamps, furniture, monitoring centre, briefing, archive, break room, training room, lockers, roof, the outside of the tower. Owns `floors/**`, `assets/floors/**`, `tools/make_floors.py`, `tests/floors*_test.gd`, `exterior()` in `tools/make_tower.py`, `tower/tower.gd`, `tower/player.gd`.
- **Machines helper:** server hall, telecom room, battery room, plant hall and workshop equipment, and the simulation behind it. Owns `systems/**`, `assets/plant/**`, `assets/machines/**`, `tools/make_machines.py`, `tools/make_plant_room.py`, `tests/machines*_test.gd`, `tests/places_test.gd`, `tests/building_test.gd`.
- **Lead:** everything else, boss mode in `boss/`, the desk screens in `panels/` and `core/`.
- Meeting point: `floors/floors.gd` calls `load("res://systems/machines/machines.gd").new().setup(building, tower)` when that file exists, adds it once and calls `show_level(id: StringName)` (&"10", &"9", &"B" ...) whenever the player changes level. `machines.gd` offers `status() -> Array` of {id, name, level, room, state "ok"|"warn"|"fault"|"off", text, cost, todo} for the monitoring centre, the boss and the guidebook.
