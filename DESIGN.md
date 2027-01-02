# Halden Tower: build contract

First-person air traffic control tower game for macOS (Apple Silicon first), Godot 4.7.2, GDScript, Forward+ renderer (Metal).
The player walks around a control tower at the fictional Halden Bay International (KHDB), sits at any of four positions
(Clearance Delivery, Ground, Tower, Approach) and runs traffic by clicking commands together. Positions nobody staffs are run by AI controllers
through exactly the same command and radio system. **Realistic, but a game**: real procedures, real phraseology, real separation, readable and fun.

Read before writing code: this file, `core/*.gd` (short, all of it), and the headers of modules you use.

## What matters most
In the owner's words: "the thing I care about the most is a beautiful game". Then the busy rush, emergencies and growing the airport. When two things compete, this is the order:
1. **Beautiful.** Any moment, from any spot, in any weather, should be worth a screenshot. Light, colour and composition come before the number of objects. Nothing ships that looks unfinished: no bare grey surface, flat green field, black void, hard cut-off edge or placeholder.
2. **Fun**, the rush above all (FUN.md).
3. **True to life**, with detailed ATC as the main activity (instruction book).
4. **Smooth**: 60 frames a second on an Apple M4 Max at high settings. Beauty that stutters is not beautiful.

How beauty is judged: fixed viewpoints (listed in BEAUTY.md) are photographed in the running game at dawn, noon, golden hour, dusk, night, rain and fog after every visual change. Someone who did not build it compares them with photographs of real towers and airports and names the three weakest things in each picture. Those get fixed, and the round repeats until nothing weak is left.

**Read with this:** FUN.md (it is a game first), DETAIL.md (how detailed), TOWERS.md (the four workplaces).

## Ground rules
- **Own only your files.** Each builder owns the directories listed in its brief. Never edit `core/`, `project.godot`, `DESIGN.md` or another builder's files; if the contract blocks you, work around it and report it in your result.
- Build scenes in code (GDScript), no hand-made .tscn needed. Tabs for indentation. Typed where cheap. Comments only where the why is not obvious.
- `class_name` only for classes you own; prefix-free but specific. Autoloads: `Settings Bus Airport Audio Radio Sim Game`.
- Fictional airlines and airport only. Real aircraft types are fine. No downloaded art unless clearly CC0/OFL/MIT, and then list it in `CREDITS.md` (append only). Prefer procedural.
- Must work in an exported app: load only `res://` resources that get imported/exported; no editor-only APIs at runtime; no absolute paths.
- Target: 60 fps on an M4 Max at "high", 60 on an M1 at "medium". Use MultiMesh, visibility ranges, LODs, few lights with shadows. Respect `Settings.quality()` (0 low..3 ultra) and react to `Bus.settings_changed`.
- Test tool (private copy per agent, so parallel builders do not collide): `AGENT=<name> tools/gd.sh sync|test|shot|run|raw`. Read its header. Always finish with zero script errors from your files.
  Screenshots use a slow CPU renderer: use 1280x720 or smaller, `--mods=` to load only what you need, few frames, and LOOK at the images with the Read tool. Write them to your scratch dir, not the repo.
- Python 3.13 with numpy, scipy, PIL and Blender as a module (`import bpy`, 5.3) is available for offline asset generation. Generator scripts live in `tools/`, outputs in `assets/<yourdir>/`. Keep the whole repo's assets under ~150 MB. Keep textures <= 2048 unless it really matters.

## World
1 unit = 1 m, +X east, +Y up, **+Z south** (north is -Z). Headings are degrees true = magnetic, 0 north, 90 east; helpers in `Units`. Airport surface is the flat plane y = 0; sea level y = -6.1.
Two parallel runways (09L/27R north, mostly arrivals; 09R/27L south, mostly departures) with the terminal, aprons and the 50 m tower south of them. All geometry comes from `Airport` (runways, taxiway graph, stands, fixes, routing). The bay and sea lie north and east (shoreline roughly z = -1450 to the north, x = 2450 to the east), city to the south-east, hills beyond the bay to the north and mountains to the north-west, farmland and suburbs south and west.
The rectangle x -2350..2350, z -1300..650 is flat airport land. `world/` draws its grass (top at y = -0.06) and everything beyond; `airfield/` draws pavement, markings, buildings, signs and lights on top (pavement at y = 0).
Shader globals (project.godot), written by `world/` every frame: `g_night` 0 day..1 night, `g_wetness`, `g_wind` (m/s, x east, y = z south), `g_visibility_m`; `g_light_level` is airfield lighting brightness, written by `airfield/`.

## Modules created by core/main.gd (all optional, in this order; each is a script extending the given node)
| file | type | public interface |
|---|---|---|
| `world/world.gd` | Node3D | sky, sun, moon, stars, clouds, terrain, sea, city, weather effects. Reads `Sim.hour`, `Sim.wx`. `night: float`, `sun_dir: Vector3`, `env: Environment`. Works before a shift starts (menu backdrop). |
| `airfield/airfield.gd` | Node3D | pavement, markings, signs, lights (from `Game.lighting`), PAPI, approach lights, terminal, hangars, vehicles parked, jet bridges |
| `aircraft/aircraft_layer.gd` | Node3D | one visual per `Sim.aircraft`; `visual_of(ac) -> Node3D`; ground vehicles from `Sim.vehicles`; pickable bodies on physics layer 5 with meta "aircraft" |
| `tower/tower.gd` | Node3D | building shell, cab and radar room interiors, all `PanelScreen`s. `panels: Dictionary` id -> PanelScreen; `seat_transform(pos: StringName) -> Transform3D` (standing eye point, looking the working way); `spawn_transform()` |
| `tower/player.gd` | CharacterBody3D | walking, looking, panel focus, binoculars, picking aircraft. `camera: Camera3D`, `focus_panel(id)`, `unfocus()`, `go_to_position(pos)`, `aim_aircraft: Aircraft` |
| `ui/hud.gd` | CanvasLayer | crosshair, prompts, subtitles; optional helpers |
| `ui/composer.gd` | CanvasLayer | shared logic for the command screens for `Game.selected`; no visuals over the view |
| `ui/main_menu.gd` | CanvasLayer | menu, shift setup, settings, pause, report, tutorial |

`PanelScreen` (core) hosts a Control from `PanelRegistry.P[id].script`. **Panel scripts** `extends Control`, implement `setup(ctx: Dictionary)`, draw at the registry's pixel size with no 3D, and read `Sim`, `Radio`, `Game` directly. They must handle mouse input only through normal Control input (hover, click, wheel, drag). Text minimum 20 px at registry resolution. Fonts in `assets/fonts` (B612 = cockpit/ATC display face, B612 Mono for data).
Panel palette: background #071018, raised #0f1c27, line #23394a, text #d7e4ea, dim #7f97a5, accent cyan #58c7e8, good #5fd38a, warn #f2b84b, alert #ff5d4d, departure blue #6fb3ff, arrival amber #ffcf70. Radar is dark with green/white targets as on real scopes.

**Everything is worked on in-game screens.** The owner wants the player to work at the real screens in the tower, never on a flat window laid over the view.
- Each desk has a radio touchscreen (`talk_del|gnd|twr|app`, `panels/command.gd`): the click-to-build sentence lives there, next to the map, within the same glance (ONE_SCREEN.md).
- There is no handheld device. If a pilot calls while the player is out on the walkway, they hear it on the cab speaker and have to run back to the desk. Pilots call again, then get impatient, so distance matters.
- `ui/composer.gd` stays as the one shared brain (draft, `propose()`, `transmit()`, shortcuts, `draft_changed`) and draws nothing itself; every command screen is a view of that brain, so they always agree.
- Over the view there is only a small crosshair, a use prompt, radio subtitles and the tutorial card, plus a tag on the aircraft being aimed at. Other floating helpers are off by default (`game/helpers`, `game/tags`).
- Callers waiting and alerts must therefore be visible on the desk screens themselves.

## Instructions in full detail
The owner wants every part of an instruction to be the player's decision: runway, approach, wind, sequence, traffic, everything. `core/instruction_book.gd` defines each instruction as a sentence with blanks, and is the single source for what may go in a blank, where in the tower to find it, the right answer, the exact words and the points.
- The command screen shows the sentence with its blanks; touching a blank opens its picker (choice, runway, route, heading, altitude, speed, wind, miles, altimeter, letter, clock, traffic, code). Wind, altimeter and ATIS letter stay as last entered, so they go out of date if the player stops checking.
- Something needed is missing: the pilot asks for it. Something is wrong: the pilot reads it back and acts on it, unless they can tell it is wrong.
- Urgent calls (`URGENT`) are one touch and pre-filled.
- Help levels (`game/help`): trainee (filled in, you check it), controller (you fill in every blank), expert (no notes, double points).
- `sim/commands.gd`, `radio/phraseology.gd`, the AI and the scoring all go through the book (AI uses `complete()`).

## The company (career mode)
**ATC is always the main game.** Every hour of play is mostly spent controlling aircraft; the business exists to give that work a purpose and to make it harder and richer. No office task may take long, interrupt a shift by force, or earn more than controlling well. When in doubt, put the detail into ATC.
The player owns the airport and runs it from the controller's chair. One airport that grows; Halden Bay as built is the finished version. Money comes from planes handled, so good controlling is the business.
1. **Airstrip**: a small hut by the runway, one runway, light aircraft. A basic laptop and a handheld radio. The player does every job alone, by looking out of the window.
2. **Local airport**: a small tower, a real desk, runway lights, first scheduled turboprops, the first employee.
3. **Regional airport**: the terminal and first gates, surface radar, ILS, jets, separate Ground and Tower desks.
4. **International airport**: the full Halden Bay: second runway, cargo, heavy jets, the radar room, all four desks staffed.
- **Income**: a fee per landing and departure by aircraft size, parking, and airline contracts. Bonuses for on-time, clean and safe work; delays, go-arounds and incidents cost money and reputation. Reputation decides which airlines come.
- **Contracts** arrive as the airport gets better: airlines (daily flights, times, aircraft types, minimum on-time rate), terminal and gates (shops, lounges, handling companies, fuel, cargo), and suppliers (maintenance, weather data). Each has a term, a price, promises on both sides and penalties. Every one changes the traffic the player then has to control: a dawn cargo contract means heavies before sunrise.
- **Bank**: running out of money is not the end. The bank offers a loan with an amount, interest and repayments; missed repayments cost reputation, then the bank sets conditions (sell equipment, take on certain flights). The airport can always be saved by controlling well.
- **Walking**: the player can walk through the whole ATC building at every stage and work any station by hand: all desks, radar room, equipment room, lighting, weather, runway panel and the walkway. Taking a desk relieves whoever is there; leaving it hands back to them, or leaves it unattended if nobody is on shift.
- **Systems** (radio, display, radar, lights, ILS, weather, generator) have a model, condition and software version. Neglected ones get slower and fail at bad moments, so the player falls back on older methods. Upgrades are visible objects in the tower.
- **People**: hire, train, roster and promote controllers. Skill, speed, nerves and tiredness change how the AI works a desk (`Game.staffing`). The player can take any desk back at any time.
- **Challenges**: storms, fog, snow, wind shifts, equipment failures, emergencies, inspections, VIP flights, strikes, holiday rushes. Each has something the player could have prepared.
- The office part (buying, hiring, contracts) is done on the in-game laptop between and during shifts, not in a floating menu.

## Simulation (`sim/`, autoload `Sim`)
Fields: `running, time` (s since shift start), `time_scale` (1, 2, 4), `hour` (0..24 clock), `aircraft: Array[Aircraft]`, `wx: WeatherState`, `atis {letter, text, spoken, stale: bool}`, `rwy_config {flow: "WEST"|"EAST", arr: [ids], dep: [ids]}`, `vehicles: Array` of `{id, kind: tug|fuel|baggage|bus|fire|ops|follow, pos, heading, speed, ac_id, lights}`, `alerts: Dictionary` id -> alert, `score: Dictionary`, `departed`, `landed`, `cfg`.
`_process` calls `step(dt)` in slices of at most 0.1 s while `running`; `step` must be callable directly for headless fast-forward (no dependence on real time, on rendering, or on Radio audio).
Functions: `reset(cfg)` (cfg = `Game.config`), `step(dt)`, `add_aircraft(ac)`, `remove_aircraft(ac)`, `find(callsign)`, `available_commands(ac, pos) -> Array[descriptor]`, `execute(ac, cmd) -> {ok, reason}`, `set_runway_config(cfg)`, `publish_atis(letter?)`, `raise_alert(...)`, `report() -> Dictionary`.

**Commands** are Dictionaries `{"t": <type>, ...params}`:
| pos | t | params | meaning |
|---|---|---|---|
| DEL | `CLEARANCE` | sid, alt, cruise, squawk | IFR clearance. Correct values make a clean strip; wrong ones cost points and cause trouble later |
| GND | `PUSHBACK` | face "E"/"W" | push onto taxilane K |
| GND | `TAXI` | runway, entry ("A1"), route [node ids], via [names] | taxi to the holding position of that entry; holds short of every runway on the way |
| GND | `TAXI_GATE` | stand, route, via | arrival to stand |
| GND | `GIVE_WAY` | to (callsign) | |
| GND/TWR | `HOLD_POSITION`, `CONTINUE_TAXI` | | |
| TWR | `CROSS` | runway (pair) | cross and continue the route; hold short of the next runway |
| TWR | `LUAW` | runway | line up and wait |
| TWR | `TAKEOFF` | runway, heading (-1 = SID) | |
| TWR | `CANCEL_TAKEOFF` | | |
| TWR | `CONTINUE` | | continue approach, number N / traffic on the runway |
| TWR | `LAND` | runway | cleared to land |
| TWR | `GO_AROUND` | | climbs runway heading to 3000, then back to Approach |
| TWR | `EXIT` | name ("C5") | preferred runway exit |
| APP | `HEADING` | hdg, turn "L"/"R"/"" | |
| APP | `ALTITUDE` | ft | |
| APP | `SPEED` | kt (-1 = normal speed) | |
| APP | `DIRECT` | fix | |
| APP | `APPROACH` | runway, kind "ILS"/"VIS" | intercepts only if geometry allows (<= 35 deg intercept, below the glideslope) |
| APP | `CANCEL_APPROACH` | | |
| any | `CONTACT` | pos | handoff to the next frequency (DEL→GND→TWR→APP→CTR, APP→TWR→GND) |
| any | `RADAR_CONTACT`, `ROGER`, `SAY_AGAIN`, `STANDBY`, `WIND`, `TRAFFIC` {id} | | |
| TWR | `LIGHT` | signal "steady_green"... | light gun, for aircraft with a failed radio |

**Descriptor** returned by `available_commands`: `{t, label, group, enabled, reason, primary: bool (the sensible next step), cmd: {prefilled command}, params: [{key, label, kind: "choice"|"heading"|"altitude"|"speed"|"route"|"runway", options: [{value, label, note}], value}]}`. Only list what a controller at that position could sensibly say; disabled entries carry a short plain reason ("Runway occupied"). Unsafe-but-possible commands stay enabled: mistakes are the player's to make.

**Life of a departure**: PARKED (DEL, request CLEARANCE) → clearance, readback → CONTACT GND → request PUSH → PUSHBACK → request TAXI → TAXI_OUT → near the runway CONTACT TWR → HOLD_SHORT request TAKEOFF → LUAW/TAKEOFF → LINED_UP → TAKEOFF_ROLL → CLIMB → CONTACT APP → headings/climb → CONTACT CTR → leaves.
**Life of an arrival**: appears at an entry fix with APP (request CHECKIN), on its STAR → vectors, descent, speeds → APPROACH → FINAL established → CONTACT TWR (request LANDING) → LAND → LANDING_ROLL → VACATING, holds short of 27L/09R → CROSS → CONTACT GND (request TAXI_IN) → TAXI_IN → ARRIVED, unloads, may turn round as a departure, leaves the list.
No landing clearance by about half a mile, or an occupied runway: the pilot goes around on their own.
**Separation enforced**: radar 3 nm or 1000 ft (2.5 nm on final), wake on final behind a Heavy (H-H 4, H-M 5, H-L 6, M-L 4 nm), departure wake intervals (120 s behind Heavy), runway occupancy (one at a time; second departure may roll once the first is airborne and 6000 ft ahead; no landing over someone on the runway). Losses raise alerts and cost points; a collision ends the shift.

## Radio (`radio/`, autoload `Radio`)
`transmit(pos, ac, cmds: Array)`: a controller transmission (player or AI). Radio builds phraseology, occupies that position's channel for the speaking time, then the pilot's delay, then calls `Sim.execute` for each command and gives the readback (or an "unable"/"say again"). `pilot_call(ac, kind, data := {})`: a pilot-initiated call (kinds = requests above plus GOING_AROUND, MAYDAY, POSITION, CLEAR_OF_RUNWAY...). `busy(pos)`, `queue_len(pos)`, `log` (Array of messages, newest last), `preview(pos, ac, cmds) -> String` (exact words shown in the composer), `stop_all()`, `step(dt)` (called by Sim.step so it follows simulated time and works headless).
**Message**: `{time, pos, freq, from: "ATC"|"PILOT", callsign, ac_id, text, spoken, dur, kind, player: bool, error: bool (a wrong readback the player should catch)}`. Signals on `Bus`: `radio_message`, `transmission_started/ended`.
Channels hold one speaker at a time; calls queue. If the player ignores a pilot, they call again after a while.
Voices: on macOS run `/usr/bin/say -v <voice> -o <tmp.wav> --data-format=LEI16@22050 -- <text>` asynchronously (OS.create_process), load the WAV at runtime and play it through a band-passed, slightly distorted "Radio" bus with squelch clicks and noise; fall back to text and a radio blip when unavailable. Only positions the player staffs (or monitors) are heard.

## Audio (`audio/`, autoload `Audio`)
Buses: Master > Radio, Ambience, Effects, UI. `play_ui(name)`, `play_at(name, pos3d, vol_db)`, `loop_at(name, node3d) -> AudioStreamPlayer3D`, `set_inside(muffled 0..1)`. All sounds generated offline by `tools/make_audio.py` into `assets/audio/*.wav|ogg`.

## Presentation
Look: a believable late-2020s regional-hub airport in warm coastal light, seen from a quiet, dim, well-used tower cab. Restraint over spectacle: true scale, correct markings, soft haze, wet reflections, lived-in details. No neon, no sci-fi, no lens-flare soup.

## Decisions by the owner
- **0.5.0 is the complete base game** (2 January): "Let's to a 0.5.0.md file with these goals, it should be a complete base game that's pretty good with everything you said, including the central controller for the whole airspace." So the massive tower, the central controller and the new voices come out together in one version. The goals, the order of work and the checks are in `0.5.0.md`; where older plans differ, that file counts.
  - His answers to eight questions: at the central table **both ways of control** (his people talk, or he takes over a single plane himself); **one seat for airspace and boss work**; **busy waves with breaks**; **no ending**; the massive airport stands on **new land in the bay**, opens with **two runways and half of the gates**, is called **Osprey Sound International**, and is **open in free play from the start**.
- **0.4.9 came out on 1 January 2027 as a beta** for Mac and Windows: the way from the island to the big tower, complete.
- **0.4.9: the first stage of progression, complete** (1 January, evening): "How about you make a 0.4.9 release, adding the manager and office and perfecting progression from the small tower to the tower we have now, and also add money and stuff to the tower we have now, perfect this first stage of progression and make it complete." And: "It's that you're running an ATC company. You start in the small one, and then eventually you buy the bigger tower, and it costs some amount of money, like $12,000. So, and make it so that like the more you build, the more money you make in the smaller one, and then make the building feature in the medium one too, so that eventually you can move to the bigger one. [...] It makes it so that players actually have to do things, and that it matters how many planes you're landing and how many planes you're turning around, while keeping the simulation accurate for all the towers."
  - The big tower is **bought** for $12,000. Afterwards **he can go back and forth**: work in either tower on any day, the other one earns less while he is away.
  - The big airport is **partly closed** on the day he buys it: one runway, the eastern gates, few planes. He opens the rest by building (second runway, western gates, cargo, night flights), and each brings planes and money that he can see.
  - Pay per plane: **landing by size, leaving, and extra for a quick turnaround on time** (example: $95 landing, $60 leaving, $40 on time). Delays and holding cost.
  - The massive tower: **the price and the way to it are always shown** (example $150,000); when it is reached there is a letter, and the money waits for the version that has the tower.
- **0.4.8 came out on 1 January 2027:** the small tower as a playable company, with the speed update that was planned as 0.4.5. Reaching the goal there ends with a letter; the move to the big tower itself comes with 0.5.0.
- **Money in 0.5.0** (1 January): "Version 0.5.0 should implement the money business in all of the towers. So you have to pay your employees based on how many planes you land and stuff. So each tower should have a financial office where you can go, and then a room where you can like sleep and stuff to skip the day." His answers:
  - Pay: a day wage **plus** a bonus for every plane a person handles (example he chose: $130 a day plus $4 a plane).
  - Sleeping: the staff work on; you wake up to a report (planes, money, what went wrong). Without staff the field is closed.
  - **One company that grows**: small, then medium, then large; money, loans and the best people come along. Free play and boss mode keep having no money worries.
  - Wages that cannot be paid: moods fall, more mistakes, after a few unpaid days people quit. A loan or a good day saves you.
  - **One coherent game** (said a few minutes later): "The small tower you do everything yourself, find a way to integrate boss mode in the middle towers and the currently not even started massive tower, which will both have the boss table. [...] all the boss mode stuff should be your responsibility, or you could hire a manager for that, and you could jump into any station anytime. You should be able to work wherever you want, whenever you want, or hire employees to do it and manage it all from an office room somewhere else."
  - Answers to eight questions about it:
    - **Massive tower** (his own words): "The large tower should have two desks per station as well as a central station, it should have 4 runways, also the central table can send planes away in the massive tower." So: 8 desks, the central boss table, 4 runways, and the right to refuse or divert planes sits at that table. (This replaces "two runways, 8 curved desks" in PROGRESSION.md.)
    - Empty desk in the medium tower: not answered; taken as recommended until he says otherwise: the region covers it slowly, for few planes an hour, and for more money than an employee.
    - A boss problem while you control planes: the phone rings at the desk where you sit. Quick answer, or "wait"; ignored problems grow.
    - A hired manager decides alone up to a limit you set (example: $500) and phones you for bigger things. A better manager chooses better and costs more.
    - Boss table stays in the top room. The office downstairs: money, hiring, wages, contracts, a wall screen with the whole airport, a phone to everybody.
    - Start page: "Your company" first, free play stays without money and has the boss table too, the separate Boss mode entry goes.
    - Taking over a desk: the employee says in one or two sentences what is going on, gets up and stands by; sits down again when you leave.
    - 4 to 6 hours to the next tower for a good player.
    - Order of work: the two model rooms, then money in the small tower complete (wages, bed, saving, account book), then the medium tower with the boss table, then the massive one.
  - Small tower: "it should all be one room like we have now": the bed and the office corner stand in the same room. Medium tower: an office and a bedroom of their own.
- **0.4.0 came out on 1 January 2027,** on the owner's order, before the speed update. 0.4.5 is an update to it.
- **The small tower is old (1 January 2027).** In the owner's words: "it should be worse and more simple kinda, older in a sense". An old laptop that runs one program at a time and an old Tower computer without radar: planes stand where the pilots last said they were.
- **What the next versions are (1 January 2027).** 0.4.5 is a speed update for Mac and Windows: faster in any way possible, and no function gets lost. 0.5.0, in the owner's words: "0.5.0 should have the smaller tower to start and the basics of career mode". So 0.5.0 opens with the small tower on its own small airport, with simple systems that fit its level, and the basics of career mode: start at a small desk, earn money from the planes that land, grow. Voice 3 belongs to 0.5.0, too. The medium airport of today stays as it is; the large one comes later.
- **First playable version: one full shift in the big tower**, with working buttons and desk screens. Career from the hut comes after it.
- **A crash ends the shift with an investigation:** a replay shows what went wrong and which instruction led to it, the airport pays heavily in money and reputation, then the career goes on. Never "game over", never a silent rewind.
- **Co-workers are people you can see:** 3D controllers at the other desks who turn their heads, speak on the radio and drink coffee. They step aside when the player takes their desk.
- **The game opens on a golden sunset** over the gates.
- Away from the desk there is no handheld command device: run back.
- **The start-up of the dark tower stays as it is** (asked "is the startup process realistic"; offered a shorter morning opening beside it: "Keep it as it is"). Do not
  shorten, reorder or replace it.
- **After a week of play:** "it's really fun, it just gets boring quickly". Asked for depth without gimmicks (`LIVING.md`), boss mode (`BOSS.md`), better textures, more realism, a new layout of the
  screens ("it's confusing and I don't like it it looks sloppy") and bug fixes. Order: "make the main tower as good as possible before adding the other features".
- **Free play is continuous** ("not 30 min shifts"; "time should move, weather should change, and stuff"): see `FREEPLAY.md`. Boss mode runs on the same endless clock.
- **Every desk is one big map with the orders beside the clicked plane, and the full radio screen next to it** (concept C: "Look amazing, implement into the game please"). The radio screen
  is being redesigned ("really confusing"); the owner picks from drawings.
- **Voices:** the clearer radio, quicker answers and one voice per person come with version 0.4.0. The new voices (recording 3) wait for 0.5.0 ("Voice 3 can hold off untill 0.5.0"): branch
  `voices-3`.
- **Every tower gets its own airport** ("the small tower should have a small airport to go along with it, redesign the entire airpot for each of the towers"): not today's airport with parts taken
  away or added. Today's airport stays the medium one.
- **Systems grow with the level** ("each tower should have more or less advanced systems based on the level"): small simple gear worked by hand and eye (wind dial, light gun, paper strips, one
  generator started by hand, no ground radar), medium today's systems, large the most advanced (written clearances, red runway lights that switch themselves and can fail). A thing a tower does not have is
  absent, not broken. More advanced never means more clicks.
- **The small tower starts right after version 0.4.0** (asked whether now or after: "After 0.4.0"). It uses the same desks and the same radio screen. See `PROGRESSION.md`.
