# The airport as a working machine

The owner: "Work on the systems of the tower and of the airport, make them so much better." Earlier: "The main part of the game should always be ATC", "as realistic as possible but still a game", "the thing I care about the most is a beautiful game".

**The idea:** the runway in front of you is a real place that gets wet, icy, dirty and old, served by people and machines that ask you for permission. Every system must end in a decision at a controller's desk. If a system never changes what the player says on the radio, it does not belong in the game.

**The rule for every fault:** a fast way round it that the player can choose in the tower, and a slow, real repair by a team. Seen first (out of the window, on a screen, in a pilot's voice), then named, then solved.

`field/field.gd` (class `AirportField`, done, tested by `tests/field_test.gd`) simulates it all without nodes. Read it first: its questions, orders and signals are the whole interface. `systems/building.gd` is its twin for the inside of the tower.

## The systems and what they mean to a controller
| System | What happens | What the player decides | What goes wrong otherwise |
|---|---|---|---|
| **Runway surface** (thirds; water, snow, slush, ice, rubber; condition codes 6 to 0) | rain, drains, sun and wind, wheels, treatment | read out the codes; inspect; sweep, plough, de-ice; when to close and for how long | longer landing rolls, missed exits, go-arounds, crosswind refusals, a slide off the end |
| **Reports grow old** | crews hear the last report, not the truth | ask a pilot how the braking was, send the car | a crew told "good" finds "poor" |
| **Airfield teams** (Ops 1, Snow team, Electrician) | drive to the holding point and ask | let them on between two landings, call them off in time | runway occupied with an aircraft on short final |
| **Landing aids** (localizer, glide path, two transmitters each, one end at a time, sensitive area) | faults, changeover 8 s, monitor check 20 s | switch transmitter, choose the approach type, keep vehicles and tails out of the beam | visual or localizer approaches only; an unsteady beam and a go-around |
| **Fog operations** | CAT I / CAT III depends on low visibility procedures, standby transmitter, sensors, stop bars, lamps | get every item green before the fog arrives; wider spacing | aircraft must hold or divert |
| **Instruments** (4 wind sensors, 6 visibility sensors, radar heads) | stick, get dirty, disagree | read out the right one | wrong wind given to a crew |
| **Wind shear and microbursts** | an outflow drifts across the field in storms | warn, stop departures, offer the other runway | a landing aircraft loses 30 knots |
| **Fire cover** (3 engines, water and foam, category 5 to 9) | engines go out and must refill | which aircraft may land while cover is low; when to call engines out as a precaution | heavies may not use the airport |
| **Fuel** (2 pumps, tanks, emergency stop) | pumps fail, spills | press the stop, accept delays | late departures, fire |
| **Stands** (jet bridges, baggage belts, de-icing trucks, holdover time) | jams, queues, protection runs out in falling snow | another stand; departure order so that nobody's protection runs out | back to the pad, missed slots |
| **Wildlife and drones** | gulls and geese at dawn, dusk and after rain | bird patrol, warn crews, wait | bird strike |
| **Electricity** (north and south line) | a line fails | change over; the tower's own generator is in `systems/` | lights, landing aids and pumps are dead |

## Who owns what (nobody edits another part's files)
| Folder | Part | Holds |
|---|---|---|
| `field/field.gd` | lead | the simulation. Ask for changes in your report |
| `field/airport_systems.gd`, `field/link_*.gd`, `field/trouble.gd`, `field/patches/` | link | main.gd module "field": makes one AirportField each shift as `Game.field`, feeds it weather and traffic, turns its state into effects on aircraft, radio, points, alerts, career |
| `field/desk/`, `panels/airport_*.gd`, `assets/field_desk/` | desk | the airfield desk in the cab: touchscreen, hotline telephone, real switches and lamps |
| `field/world/`, `tools/make_field*.py`, `assets/field/` | world | what can be seen from the window: wet, snowy, icy and cleared runway, teams at work, birds, instruments, fire engines refilling |
| `field/sound/`, `tools/make_field_audio.py`, `assets/audio/field_*` | world | what can be heard |
`sim/`, `airfield/`, `world/`, `aircraft/`, `tower/`, `systems/`, `panels/` (other files), `radio/`, `career/`, `ui/` belong to builders who are still at work. If you need a change there, put a unified diff in `field/patches/<name>.patch` that applies to today's file, test it in your private copy, and describe it. Every feature must also work, in a simpler way, without the patch.

## Interface between the parts
- `Game.field: AirportField` (null outside a shift or without the module: always check).
- `Game.main.mods["field"]` is the `AirportSystems` node: `signal rebuilt(field)`, `trouble.trigger(kind)`, `say_to_player(text, kind)`.
- The desk only calls orders on `Game.field` and listens to `changed` and `line`. The world only reads. The link is the only one that touches aircraft.
- `Game.field.line(who, text, urgent)` is a voice on the hotline: the desk shows it and rings, the sound part speaks or plays it, and the link logs it for the investigation.

## Fun
- One thing at a time in a quiet shift, two that touch each other in a busy one. Example: rain fills the blocked drain, the braking report turns to "medium to poor", the snow team is not needed but the electrician is, and there are four arrivals in the next ten minutes: where is the gap?
- Doing it well feels clever: a car let on right behind a landing and off again before the next one is a "tight gap" bonus.
- Nothing nags. Each alarm is one sentence, says what to do, and is quiet once acknowledged.
- Normal players are never stuck: if nobody at the airfield desk reacts, the staff do the safe, slow thing by themselves.
