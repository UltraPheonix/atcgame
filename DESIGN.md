# Halden Tower: build contract

First-person air traffic control tower game for macOS (Apple Silicon first), Godot 4.7.2, GDScript, Forward+ renderer (Metal).
The player walks around a control tower at the fictional Halden Bay International (KHDB), sits at any of four positions
(Clearance Delivery, Ground, Tower, Approach) and runs traffic by clicking commands together. Positions nobody staffs are run by AI controllers
through exactly the same command and radio system. **Realistic, but a game**: real procedures, real phraseology, real separation, readable and fun.

Read before writing code: this file, `core/*.gd` (short, all of it), and the headers of modules you use.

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
| `ui/hud.gd` | CanvasLayer | crosshair, prompts, subtitles, toasts, tags, clock |
| `ui/composer.gd` | CanvasLayer | the click-to-build command window for `Game.selected` |
| `ui/main_menu.gd` | CanvasLayer | menu, shift setup, settings, pause, report, tutorial |

`PanelScreen` (core) hosts a Control from `PanelRegistry.P[id].script`. **Panel scripts** `extends Control`, implement `setup(ctx: Dictionary)`, draw at the registry's pixel size with no 3D, and read `Sim`, `Radio`, `Game` directly. They must handle mouse input only through normal Control input (hover, click, wheel, drag). Text minimum 20 px at registry resolution. Fonts in `assets/fonts` (B612 = cockpit/ATC display face, B612 Mono for data).
Panel palette: background #071018, raised #0f1c27, line #23394a, text #d7e4ea, dim #7f97a5, accent cyan #58c7e8, good #5fd38a, warn #f2b84b, alert #ff5d4d, departure blue #6fb3ff, arrival amber #ffcf70. Radar is dark with green/white targets as on real scopes.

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
