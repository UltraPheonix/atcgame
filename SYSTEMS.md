# The tower as a working machine

The owner: "I want buttons around the tower that actually do things ... electrical systems, computer systems, some manual buttons which do actual things ... I need the tower to be perfect."

**The rule:** nothing is a prop. If it looks like it can be pressed, turned, opened or flipped, it can, it moves, it sounds right, and something real changes. If it cannot do anything, it must not look like a control.

`systems/building.gd` (class `Building`, done, tested by `tests/building_test.gd`) simulates it all: mains, generator, batteries, 25 breakers, 11 servers, radios, cooling, window heating, alarms. It knows nothing about nodes. Read it first: its setters and questions are the whole interface.

## Who owns what
| Folder | Owner | Holds |
|---|---|---|
| `systems/building.gd` | lead | the simulation. Ask for changes in your report; add nothing silently |
| `systems/hardware/`, `assets/switchgear/`, `tools/make_switchgear.py` | hardware | reusable switches, buttons, dials, lamps |
| `systems/room/`, `assets/plant/`, `tools/make_plant.py` | plant | the equipment room and every panel, as separate scenes placed by one table |
| `systems/systems.gd`, `systems/effects/`, `tools/make_system_audio.py`, `assets/audio/sys_*` | wiring | connects Building to screens, lights, radio, airfield lights, sound, trouble and points |
| `tower/`, `tools/make_tower*.py` | another builder, still working | do NOT edit. List what you need changed there |

## Hardware interface (class `Hw`, `systems/hardware/hw.gd`, extends `Interactable`)
- `signal moved(value)`; `var value`; `set_value(v, animate := true)`; `bind(read: Callable, write: Callable)`: shows `read.call()` (polled 5 times a second, so a tripped breaker drops by itself) and calls `write.call(new_value)` when used.
- `label := ""` engraved or printed text beside it; `describe() -> String` gives the prompt from the present state in plain words: "Main breaker is ON. Switch it off". `prompt` must follow it.
- `static make(kind: String, opts := {}) -> Hw`. Kinds: `breaker` (three positions: on, off, tripped half way with an orange flag; must go off before it goes on again), `breaker_big` (large lever, two-stage throw), `toggle`, `toggle_guard` (red cover opens first, then the switch), `button` (lit cap, colour, momentary), `button_latch`, `mushroom` (red emergency stop: push to latch, twist to release), `rotary` (2 to 6 named positions, click by click; use = next, scroll = either way), `key` (key that turns), `knob` (continuous, scroll or drag), `rocker`, `call_point` (break glass), `lever`.
- Indicators: class `HwLamp.make(kind, opts)`: `led`, `pilot` (domed lamp), `tile` (annunciator window with two lines of text), `gauge` (needle with damping and a printed scale), `seven` (segment digits), `bar`; `set_value(v)`; lamps glow into the bloom but do not light the room unless told to.
- Materials: worn paint at the edges, brass screws, engraved plates in B612, cable glands, slightly different wear on each (seeded). Real sizes in metres. Everything readable from 1.2 m without leaning in.
- Every kind has its own sound pair and a movement that takes the right time (a breaker snaps in 40 ms, a big lever takes 350 ms with a heavy thunk).
- Moving parts cast shadows, use one material atlas, and cost at most 2 draw calls each at rest (MultiMesh or merged backplates).

## Every control, where it is and what it does
**Equipment room** (radar level, behind the partition: local x -6.2..6.2, z 4.2..6.9, floor y 45.5, ceiling 48.6; door in the partition wall at z 4.1)
1. **Main switchboard:** big main breaker, transfer switch AUTO / MAINS / GENERATOR, volt, amp and hertz needles, a painted mimic diagram whose lines light up where power flows.
2. **Distribution board:** a steel door that opens on all 25 breakers, grouped MAIN / ESSENTIAL / CLEAN, each with its printed name, a hand-written note here and there.
3. **Battery cabinet:** on/off, charge bar, minutes left in digits, a hum, and a guarded red "Battery off" switch.
4. **Generator controls:** key switch OFF / AUTO / RUN, Reset, needles for speed, volts, temperature and fuel, running lamp, a window with the generator itself behind it (exhaust, vibration, noise).
5. **Racks A and B:** glass doors that open; each server has a power button (press: on/off; hold: restart), status LED (green, amber blinking while it starts, red fault), flickering network lights, fans, neat patch cables, a pull-out console showing server state.
6. **Cooling unit:** switch, temperature dial, filter lamp, reset, moving ribbons in the airflow.
7. **Radio rack:** main and standby transmitters with needles that swing when somebody talks, and lamps for each desk.
8. **Workbench:** torch on a hook (take it: it is how you find your way in a blackout), spare server modules (carry one to the rack to replace a dead one), tools, fuses, logbook.
**Cab**
9. **Alarm panel:** 12 annunciator windows (mains, generator, battery, fuel, heat, breaker, server, radio, runway lights, network, fire, door) that blink until **Acknowledge** is pressed, plus **Lamp test**.
10. **Generator start** (guarded) and **Emergency lights** OFF / AUTO / ON.
11. **Window panel:** wipers OFF / SLOW / FAST with real wiper arms, washer button, window heating (lit button, clears the fog on the glass), all shades UP / STOP / DOWN.
12. **Climate:** cab temperature knob beside a real thermometer.
13. **At each desk:** radio MAIN / STANDBY (guarded, with a green lamp), speaker volume knob, headset / speaker toggle, a lamp that lights while you transmit.
14. **Lighting desk, by hand:** a rotary 0 to 5 for each runway's edge lights and approach lights, stop bars toggle, beacon toggle, and a guarded **ALL LIGHTS FULL** for a pilot in trouble. These move together with the lighting touchscreen.
15. **Crash alarm:** a large red button under a cover beside the crash phone: siren, doors, fire engines.
16. **Fire:** call points, smoke detectors, an extinguisher, alarm bells.
17. **Everyday things:** kettle, tap, fridge door with its light, microwave, wall radio, door release, lift call button with a floor display. They need power too: no sockets, no kettle.

## What must be true
- Mains fails: a thump, rooms go dark, fans spin down, emergency lights come on along the stairs, screens stay alive on battery, runway lights go out for about ten seconds, the generator can be heard starting, lights return in groups.
- Generator refuses: 25 minutes of battery. Go down, reset, start by hand, or switch rack B off to stretch it.
- A pulled breaker kills exactly what its label says, and its return makes that equipment start up the slow, real way.
- A pilot in the middle of an approach does not wait while you fix this. That is the game.
- Trouble comes from causes the player can see or prevent (storm, heat, age, overload), never at random without a hint, and never two big ones together before the third stage of the career.
- Ordinary players must never get stuck: every alarm window can be aimed at, and tells in one sentence what is wrong and where to go.

## Computers in depth (lead, done)
- `Building.info[server]`: temperature, load, running since, `sync` (the standby must finish copying, 40 s, before it can take over without a gap), `release` / `newest` software. `hang_risk()`, `switch_lead(job)`, `update_server(id)`, `network_ms()`, `recording()`, `journal`. New server state `Srv.UPDATE` (LED: slow blue pulse).
- **Service console:** `systems/console.gd` (class TowerConsole, a command line with help, completion and suggestions) and panel `console` in the registry (`systems/console_screen.gd`, 0.42 x 0.29 m, keyboard and touch). The rack's pull-out console must be this screen: `PanelScreen.new().setup("console")`.
- `trouble` should prefer computers with a high `hang_risk`, so that updating and restarting in quiet moments really prevents trouble. Career sets `info[...].newest` from the age of the equipment.
- A crash without `recording()` leaves the investigation with fewer facts.
- `tests/runner.gd` now fails a suite when any script error happens while it runs.
