class_name Building
extends RefCounted
## The tower as a machine: electricity, computers, radios, cooling and airfield light circuits, and how each depends on the others.
## Pure simulation, no nodes: switches (systems/hardware) call the setters, tower/ and the screens read the state.
##
##   mains ─ main breaker ─┬─ MAIN board ── lights, sockets, heating, lifts
##                         └─ transfer switch ─ ESSENTIAL board ── airfield lights, radios, cooling, desk lamps
##   generator 1 ────┤                     └─ UPS (batteries) ─ CLEAN board ── computers, consoles, voice, alarms, and the standby
##                                                              radios while the essential board is dead
##   generator 2 ────┘  (only one source at a time; the small second one drops what it cannot carry)
##   what feeds, cools and connects all this (two town lines, chilled water, fibres, spare cards ...) lives in systems/machines/ and only
##   turns the few numbers under "what the machine rooms do to it"
##   solar roof ─ into whatever carries the essential board, or into the batteries when nothing does
##
## A screen works when its console has power AND its server runs AND a network path exists. Nothing here is scripted: pull a breaker
## and everything behind it stops, for the same reason it would in a real tower.

signal changed(what)                 ## "power" | "breaker" | "server" | "radio" | "plant" | "alarm"
signal sound(name, where)            ## for tower/: "breaker_trip", "relay", "gen_crank", "gen_run", "gen_stop", "ups_alarm", "fan_down", "fan_up"

enum Gen { OFF, CRANK, WARM, RUN, COOL, FAILED }
enum Srv { OFF, BOOT, RUN, FAULT, HOT, UPDATE }

## id: [label on the panel, board, kW, what it feeds]
const CIRCUITS := {
	"cab_lights": ["Cab lights", "MAIN", 1.2], "radar_lights": ["Radar room lights", "MAIN", 0.9], "sockets": ["Kitchen and sockets", "MAIN", 2.4], "hvac_cab": ["Cab air conditioning", "MAIN", 6.5],
	"glass_heat": ["Window heating", "MAIN", 5.0], "lift": ["Lift", "MAIN", 7.5], "outside": ["Outside lights", "MAIN", 0.8], "blinds": ["Sun shades", "MAIN", 0.3],
	"lights_n": ["Runway 09L/27R lights", "ESS", 14.0], "lights_s": ["Runway 09R/27L lights", "ESS", 14.0], "lights_twy": ["Taxiway lights", "ESS", 9.0], "lights_als": ["Approach lights", "ESS", 11.0],
	"big_screens": ["Table and wall screens", "MAIN", 2.6], "deck_lights": ["Deck and ring light", "MAIN", 0.4],
	"beacon": ["Beacon and obstruction", "ESS", 1.1], "radio_main": ["Main radios", "ESS", 2.2], "radio_stby": ["Standby radios", "ESS", 1.2], "cooling": ["Equipment cooling", "ESS", 4.8], "lamps": ["Desk lamps", "ESS", 0.3], "ups_in": ["Battery charger", "ESS", 6.0],
	"rack_a": ["Rack A", "UPS", 1.6], "rack_b": ["Rack B", "UPS", 1.6], "rack_c": ["Rack C", "UPS", 1.2], "desk_del": ["Delivery desk", "UPS", 0.5], "desk_gnd": ["Ground desk", "UPS", 0.6], "desk_twr": ["Tower desk", "UPS", 0.6], "desk_app": ["Approach desk", "UPS", 0.8],
	"desk_ramp": ["Ramp desk", "UPS", 0.5], "desk_ops": ["Flow and systems desks", "UPS", 0.8], "desk_boss": ["Boss desk", "UPS", 0.6], "shared": ["Weather and lighting desk", "UPS", 0.5], "alarms": ["Alarm panel", "UPS", 0.1], "sensors": ["Weather sensors", "UPS", 0.3],
}
## id: [name, rack circuit, boot s, heat kW]. A pair shares a job; "A" leads while it runs.
const SERVERS := {
	"net_a": ["Network A", "rack_a", 9.0, 0.10], "net_b": ["Network B", "rack_b", 9.0, 0.10], "radar_a": ["Radar tracking A", "rack_a", 24.0, 0.35], "radar_b": ["Radar tracking B", "rack_b", 24.0, 0.35],
	"surface": ["Ground radar", "rack_a", 20.0, 0.35], "flight_a": ["Flight data A", "rack_a", 18.0, 0.30], "flight_b": ["Flight data B", "rack_b", 18.0, 0.30],
	"voice_a": ["Voice switch A", "rack_a", 12.0, 0.15], "voice_b": ["Voice switch B", "rack_b", 12.0, 0.15], "wx": ["Weather server", "rack_b", 14.0, 0.15], "record": ["Recorder", "rack_b", 10.0, 0.15],
	"flow": ["Flow computer", "rack_c", 16.0, 0.12], "display": ["Display server", "rack_c", 12.0, 0.12], "camera": ["Camera recorder", "rack_c", 10.0, 0.12],
}
## panel id prefix: [jobs it needs]; the desk circuit follows from the position. A job runs on any server whose name starts with it.
const NEEDS := {"radar": ["radar"], "asde": ["surface"], "strips": ["flight"], "delivery": ["flight"], "gates": ["flight"], "departures": ["flight"], "order": ["radar"], "command": ["voice", "flight"], "work": ["flight"], "talk": ["voice", "flight"], "voice": ["voice"], "weather": ["wx"], "atis": ["wx", "voice"], "lighting": [], "runway_config": ["flight"], "emergency": [], "staffing": ["flight"], "console": [],
	"ramp_map": ["surface"], "ramp_list": ["flight"], "ramp_cctv": ["camera"], "flow": ["flow", "radar", "flight"], "flow_wx": ["wx"], "flow_field": ["display"], "sys_power": [], "sys_net": ["net"], "sys_log": [], "boss_camera": ["camera"], "boss_airport": ["surface"], "boss_sky": ["radar"],
	"table": ["display", "surface"], "big_air": ["display", "radar"], "wall_wind": ["display", "wx"], "wall_rwy": ["display", "surface"], "wall_arr": ["display", "flight"], "wall_dep": ["display", "flight"], "wall_field": ["display"], "wall_sys": ["display"], "wall_cctv": ["display", "camera"],
	"mon_net": ["net"], "mon_list": [], "mon_sys": [], "mon_power": [], "mon_log": [], "mon_load": [], "mon_cam": ["camera"], "mon_cam2": ["camera"], "mon_cam3": [], "mon_wx": ["wx"], "mon_airport": ["surface"], "mon_field": [], "arch_tape": ["record"],
	"vid_air": ["display", "radar"], "vid_status": ["display"], "vid_cctv": ["display", "camera"], "vid_rwy": ["display", "surface"], "vid_arr": ["display", "flight"], "vid_wind": ["display", "wx"], "brief_wall": ["display"]}
const JOB_NAME := {"radar": "Radar tracking", "surface": "Ground radar", "flight": "Flight data", "voice": "Voice switch", "wx": "Weather server", "net": "Network", "record": "Recorder", "flow": "Flow computer", "display": "Display server", "camera": "Camera recorder"}
## What stops when a job stops, in words for people.
const JOB_LOSS := {"net": "every screen", "radar": "approach radar, flow desk, big picture", "surface": "ground radar, gate map, live table", "flight": "flight strips, orders, gate list", "voice": "main radios, orders, ATIS voice",
	"wx": "weather, wind and ATIS", "record": "the recording for investigations", "flow": "the flow desk", "display": "wall screens, live table, big picture", "camera": "all camera pictures"}

const MAINS_LIMIT := 102.0            ## kW
const GEN_LIMIT := 80.0
const GEN2_LIMIT := 60.0              ## the small one: not enough for everything on the essential board
const UPS_KWH := 3.2                  ## the first cabinet; together with the second about half an hour of computers
const UPS2_KWH := 1.3
const SOLAR_KW := 18.0
const SOLAR_TO_BATTERY := 2.5         ## all that the battery inverter can take from the roof
const GEN2_LPH := 18.0
const TANK2_L := 120.0
const GEN2_AFTER := 15.0              ## s without the first generator before the second one starts
## What generator 2 drops first when it cannot carry everything. Runway lights, radios and computers never.
const SHED := ["lights_twy", "lights_als", "lamps"]
const HISTORY_S := 5.0
const HISTORY_N := 120                ## 10 minutes
const FUEL_LPH := 24.0
const TANK_L := 180.0

# ---- switches a person can move
var main_breaker := true
var transfer := "AUTO"                ## AUTO | MAINS | GEN
var gen_mode := "AUTO"                ## OFF | AUTO | RUN
var ups_on := true
var breakers := {}                    ## id -> "on" | "off" | "tripped"
var server_switch := {}               ## id -> bool
var radio_sel := {&"DEL": "MAIN", &"GND": "MAIN", &"TWR": "MAIN", &"APP": "MAIN"}
var knobs := {"cab_temp": 21.0, "wipers": 0, "glass_heat": false, "emergency_lights": "AUTO"}
var silenced := false
var lamp_test := 0.0
# ---- the state of things
var mains := true
var mains_volts := 400.0
var gen: Gen = Gen.OFF
var gen_t := 0.0
var gen_volts := 0.0
var gen_hz := 0.0
var gen_temp := 18.0
var fuel := TANK_L
var gen2_mode := "OFF"                ## OFF | AUTO | RUN. The old set in the shed is started by hand, until somebody puts it on AUTO
var gen2: Gen = Gen.OFF
var gen2_t := 0.0
var gen2_volts := 0.0
var gen2_hz := 0.0
var gen2_temp := 18.0
var fuel2 := TANK2_L
var ups_kwh := UPS_KWH                ## the first cabinet. The second one hangs on the same rail, so both are always equally full
var ups2_on := true                   ## the second cabinet is connected
var ups2_charge := 1.0                ## 0..1; its own when disconnected
var on_gen := false                   ## which way the transfer switch lies now: true = a generator
var on_gen2 := false                  ## ... and that generator is the second one
var shed := {}                        ## circuit -> kW dropped by itself because generator 2 is too small
var solar_kw := 0.0
var history: Array = []               ## [{t, mains, gen, gen2, solar kW, battery 0..1}], one every HISTORY_S, the last 10 minutes
var board := {"MAIN": false, "ESS": false, "UPS": false}
var load_kw := {"MAIN": 0.0, "ESS": 0.0, "UPS": 0.0}
var servers := {}                     ## id -> {state, t}
var rack_temp := 21.0
var cab_temp := 21.0
var fog_glass := 0.0                  ## 0 clear .. 1 the windows are fogged: no heating on a cold wet night
var faults := {}                      ## "gen_start", "radio_main", "cooling", "<server>", ... -> true
var alarms := {}                      ## id -> {text, level, t, ack}
var outside_temp := 12.0
var damp := 0.4
var hour := 12.0                      ## set by systems.gd: time of day, cloud 0..1. They decide what the solar roof gives
var sunrise := 6.0; var sunset := 18.0; var sun_high := 1.0      ## in endless play they follow the date: long summer days, a low winter sun
var cover := 0.4
var wet := 0.0                        ## 0..1: water on the panels takes a little more
# ---- the computers in more detail (systems/console.gd shows it)
var lead := {}                         ## job -> server that does it by choice; empty = the first one that runs
var info := {}                         ## server -> {temp, load 0..1, up s, sync 0..1 (the standby has a full copy), release, newest}
var journal := []                      ## {t, text}: the last 120 things that happened to power and computers
# ---- what the machine rooms do to it (systems/machines/works.gd). Without them everything here stays as it is
var outages := {}                      ## who took the mains away: "town" (the whole town is dark), "line" (our own two lines, transformer), "airport" (its line is down), "isolator" -> true
var blip := false                      ## the change-over is moving: gone for a second, not worth an alarm
var ups_health := 1.0                  ## 0..1: how much of the first battery cabinet the strings in the battery room can still give
var chilled := 1.0                     ## 0..1: how well the chilled water from the plant hall reaches the cooling unit
var links := {"radar": true, "radio": true, "ils": true, "wx": true}       ## the fibres to the sites on the airport
var no_cards := {}                     ## job -> true: both of its cards in the server hall are broken, so nobody can do it
var strained := {}                     ## job -> 0..1: one card does the work of two
var blocked := {}                      ## position -> true: the main transmitter of this desk is stuck and blocks its own frequency
var cloud_meter := true                ## the cloud base meter gives a number the ATIS can use
var _time := 0.0
var _mains_off_t := 0.0
var _mains_back_t := 0.0
var _swap_t := 0.0
var _over := {}
var _shed_t := 0.0
var _hist_t := 0.0

func _init() -> void:
	for c in CIRCUITS: breakers[c] = "on"
	for s in SERVERS: server_switch[s] = true; servers[s] = {"state": Srv.RUN, "t": 0.0}; info[s] = {"temp": 38.0, "load": 0.4, "up": 86400.0 * (3 + SERVERS.keys().find(s) * 5 % 23), "sync": 1.0, "release": 12, "newest": 12}
	solar_kw = sun_kw(); _boards()

# ================================================================== questions the rest of the game asks
func live(circuit: String) -> bool:
	return breakers.get(circuit, "off") == "on" and not shed.has(circuit) and (board.get(CIRCUITS[circuit][1], false) or circuit == "radio_stby" and board.UPS)      # its set has a second feed from the batteries

func running(server: String) -> bool:
	return servers[server].state == Srv.RUN

## Which server does this job now ("" when none can): A leads, B takes over.
func server_for(job: String) -> String:
	if no_cards.has(job): return ""
	if lead.has(job) and running(lead[job]) and not (job != "net" and server_for("net") == ""): return lead[job]
	for s in SERVERS:
		if s.begins_with(job) and running(s) and not (job != "net" and server_for("net") == ""): return s
	return ""

static func desk_circuit(panel_id: String) -> String:
	for p in ["del", "gnd", "twr", "app"]:
		if panel_id.trim_suffix("_l").trim_suffix("_r").ends_with("_" + p): return "desk_" + p      # also the three parts of the status bar
	if panel_id == "console": return "rack_a"
	if panel_id == "table" or panel_id == "big_air" or panel_id.begins_with("wall_"): return "big_screens"
	if panel_id.begins_with("vid_") or panel_id == "brief_wall": return "big_screens"
	if panel_id.begins_with("mon_"): return "desk_ops"
	if panel_id.begins_with("ramp_"): return "desk_ramp"
	if panel_id == "flow" or panel_id.begins_with("flow_") or panel_id.begins_with("sys_"): return "desk_ops"
	if panel_id.begins_with("boss_"): return "desk_boss"
	return "desk_del" if panel_id == "delivery" else ("alarms" if panel_id == "emergency" else "shared")

## The jobs behind a screen: its own line in NEEDS, else the one of its family ("radar_twr" -> "radar")
static func needs(panel_id: String) -> Array: return NEEDS.get(panel_id, NEEDS.get(panel_id.get_slice("_", 0), []))

## {"state": "ok" | "dark" | "no_signal", "feed": what is missing}
func screen(panel_id: String) -> Dictionary:
	if not live(desk_circuit(panel_id)): return {"state": "dark", "feed": ""}
	for job in needs(panel_id):
		if server_for(job) == "": return {"state": "no_signal", "feed": JOB_NAME["net" if server_for("net") == "" else job]}
	if (panel_id.begins_with("weather") or panel_id in ["flow_wx", "wall_wind"]) and not live("sensors"): return {"state": "no_signal", "feed": "Weather sensors"}
	if not links.radar and "radar" in needs(panel_id): return {"state": "no_signal", "feed": "Line to the radar"}
	if not links.wx and (panel_id.begins_with("weather") or panel_id in ["flow_wx", "wall_wind"]): return {"state": "no_signal", "feed": "Line to the weather masts"}
	if not cloud_meter and panel_id == "atis": return {"state": "no_signal", "feed": "Cloud meter"}
	return {"state": "ok", "feed": ""}

## Can this desk talk to pilots, and if not, why
func radio(pos: StringName) -> Dictionary:
	var set_name: String = radio_sel.get(pos, "MAIN"); var c := "radio_main" if set_name == "MAIN" else "radio_stby"
	if not live(c): return {"ok": false, "why": "%s radio has no power" % set_name.capitalize()}
	if faults.has(c): return {"ok": false, "why": "%s transmitter failed" % set_name.capitalize()}
	if set_name == "MAIN" and not links.radio: return {"ok": false, "why": "The line to the radio site is cut: use the standby radio"}
	if set_name == "MAIN" and blocked.has(pos): return {"ok": false, "why": "Its own transmitter is stuck and blocks the frequency: use the standby radio"}
	if set_name == "MAIN" and server_for("voice") == "": return {"ok": false, "why": "Voice switch is down: use the standby radio"}
	return {"ok": true, "why": ""}

## 1 = full brightness; the runway lights die with their circuit. key: "09L/27R" | "09R/27L" | "twy" | "als" | "beacon"
func airfield_light(key: String) -> bool:
	return live({"09L/27R": "lights_n", "09R/27L": "lights_s", "twy": "lights_twy", "als": "lights_als", "beacon": "beacon"}[key])

## Battery lights along the stairs and exits
func emergency_lights() -> bool:
	return knobs.emergency_lights == "ON" or (knobs.emergency_lights == "AUTO" and not board.MAIN)

## Both cabinets, at the load of this moment. While they are in use the roof helps.
func ups_minutes() -> float:
	return ups_left_kwh() / maxf(load_kw.UPS - (solar_to_battery() if on_battery() else 0.0), 0.2) * 60.0
func ups_left_kwh() -> float: return ups_kwh * (ups_health + (UPS2_KWH / UPS_KWH if ups2_on else 0.0))
func ups_share() -> float: return ups_kwh / UPS_KWH

## What the roof could give now: height of the sun, cloud, rain on the glass.
func sun_kw() -> float:
	var sun := maxf(0.0, sin((hour - sunrise) / (sunset - sunrise) * PI)) * sun_high if hour > sunrise and hour < sunset else 0.0
	return SOLAR_KW * pow(sun, 1.15) * (1.0 - 0.78 * clampf(cover, 0.0, 1.0)) * (1.0 - 0.15 * clampf(wet, 0.0, 1.0))
func solar_to_battery() -> float: return minf(solar_kw, SOLAR_TO_BATTERY)

static func turning(g: Gen) -> bool: return g == Gen.RUN or g == Gen.COOL
## Which source carries the essential board now: "mains" | "gen" | "gen2" | "" (nothing: the computers live on the batteries)
func source() -> String:
	if not board.ESS: return ""
	return ("gen2" if on_gen2 else "gen") if on_gen else "mains"
func supply_volts() -> float: return (gen2_volts if on_gen2 else gen_volts) if on_gen else mains_volts
## What each source delivers now. The roof takes its share first.
func mains_kw() -> float: return maxf(0.0, load_kw.MAIN - (0.0 if on_gen else solar_kw)) if board.MAIN or source() == "mains" else 0.0
func gen_kw() -> float: return maxf(0.0, load_kw.ESS - solar_kw) if source() == "gen" else 0.0
func gen2_kw() -> float: return maxf(0.0, load_kw.ESS - solar_kw) if source() == "gen2" else 0.0
## How much of the roof is used at all
func solar_used() -> float:
	if source() == "" and not board.MAIN: return minf(solar_to_battery(), load_kw.UPS) if on_battery() else 0.0
	return minf(solar_kw, load_kw.ESS if on_gen else load_kw.MAIN)
## The panels that lose their picture when this job stops, in words
static func loss_of(server: String) -> String: return JOB_LOSS.get(job_of(server), "")

func on_battery() -> bool:
	return board.UPS and not live("ups_in")

static func job_of(server: String) -> String: return server.get_slice("_", 0)
## The other computer of the pair, "" for those that stand alone.
static func partner(server: String) -> String:
	var o := server.left(-1) + ("b" if server.ends_with("_a") else "a"); return o if SERVERS.has(o) and o != server else ""
## 0..1 how likely this computer is to hang soon: old software, heat, a very long time without a restart.
func hang_risk(server: String) -> float:
	var i: Dictionary = info[server]
	return clampf((i.newest - i.release) * 0.12 + maxf(0.0, i.temp - 62.0) * 0.03 + maxf(0.0, i.up / 86400.0 - 60.0) * 0.004, 0.0, 1.0)
func recording() -> bool: return running("record") and server_for("net") != ""
## Milliseconds a radar picture needs from the aerial to the screen.
func network_ms() -> float:
	if server_for("net") == "": return INF
	return 14.0 + 9.0 * strained.size() + 22.0 * float(not (running("net_a") and running("net_b"))) + maxf(0.0, rack_temp - 30.0) * 3.0

# ================================================================== switches
func set_breaker(id: String, on: bool) -> void:
	breakers[id] = "on" if on else "off"; note("Breaker %s: %s" % ["on" if on else "off", CIRCUITS[id][0]]); _over.erase(id); sound.emit("breaker", id); _boards(); changed.emit("breaker")

func set_main_breaker(on: bool) -> void:
	main_breaker = on; sound.emit("breaker_big", "main"); _boards(); changed.emit("power")

func set_transfer(m: String) -> void:
	transfer = m; sound.emit("relay", "transfer"); changed.emit("power")

func set_gen_mode(m: String) -> void:
	gen_mode = m
	if m == "OFF" and gen != Gen.OFF: _gen_stop()
	elif m == "RUN" and gen in [Gen.OFF, Gen.FAILED, Gen.COOL]: _gen_start()
	changed.emit("plant")

## Clears a failed start so that it may try again.
func reset_gen() -> void:
	if gen == Gen.FAILED: gen = Gen.OFF; gen_t = 0.0; changed.emit("plant")

func set_gen2_mode(m: String) -> void:
	gen2_mode = m
	if m == "OFF" and gen2 != Gen.OFF: _gen2_to(Gen.OFF, "gen_stop")
	elif m == "RUN" and gen2 in [Gen.OFF, Gen.FAILED, Gen.COOL]: _gen2_to(Gen.CRANK, "gen_crank")
	changed.emit("plant")

func reset_gen2() -> void:
	if gen2 == Gen.FAILED: gen2 = Gen.OFF; gen2_t = 0.0; changed.emit("plant")

func set_ups(on: bool) -> void:
	ups_on = on; sound.emit("relay", "ups"); _boards(); changed.emit("power")

## The second battery cabinet. Connecting it again evens out the charge of the two.
func set_ups2(on: bool) -> void:
	if on == ups2_on: return
	ups2_on = on
	if on: ups_kwh = UPS_KWH * (ups_kwh + ups2_charge * UPS2_KWH) / (UPS_KWH + UPS2_KWH); ups2_charge = ups_share()
	note("Battery 2 %s" % ("connected" if on else "disconnected")); sound.emit("relay", "ups"); _boards(); changed.emit("power")

func set_server(id: String, on: bool) -> void:
	server_switch[id] = on; servers[id] = {"state": Srv.BOOT if on and live(SERVERS[id][1]) else Srv.OFF, "t": 0.0}
	sound.emit("fan_up" if on else "fan_down", id); changed.emit("server")

## Hold the power button: off and on again. Clears a hung server.
func restart_server(id: String) -> void:
	if not faults.has(id + "_dead"): faults.erase(id)
	set_server(id, true)

## Lets the other computer of a pair take over. The standby must have a full copy first, or the picture is lost for a moment.
func switch_lead(job: String) -> String:
	var now := server_for(job); var o := partner(now) if now != "" else ""
	if o == "" or not running(o): return ""
	if info[o].sync < 0.99: return ""
	lead[job] = o; note("%s now runs on %s" % [JOB_NAME.get(job, job), SERVERS[o][0]]); sound.emit("relay", o); changed.emit("server"); return o

## Installs the newest software. The computer is away for a while, so its partner should be running.
func update_server(id: String) -> bool:
	if not running(id) or info[id].release >= info[id].newest: return false
	servers[id] = {"state": Srv.UPDATE, "t": 0.0}; note("Update of %s started" % SERVERS[id][0]); changed.emit("server"); return true

func note(text: String) -> void:
	if not journal.is_empty() and journal[-1].text == text and _time - journal[-1].t < 2.0: return
	journal.append({"t": _time, "text": text})
	if journal.size() > 120: journal.pop_front()

func set_radio(pos: StringName, which: String) -> void:
	radio_sel[pos] = which; sound.emit("relay", "radio"); changed.emit("radio")

func set_knob(k: String, v: Variant) -> void:
	knobs[k] = v; changed.emit("plant")

func press_lamp_test() -> void: lamp_test = 3.0; changed.emit("alarm")

func acknowledge() -> void:
	silenced = true
	for a in alarms: alarms[a].ack = true
	changed.emit("alarm")

# ================================================================== trouble (events, career ageing and storms call these)
func fail_mains(seconds := -1.0, by := "town") -> void:
	outages[by] = true; if by == "town": _mains_back_t = seconds
	if not mains and outages.size() > 1: return
	mains = false; _mains_off_t = 0.0; note("Electricity from outside is gone"); sound.emit("power_down", "building"); _boards(); changed.emit("power")

func restore_mains(by := "town") -> void:
	outages.erase(by); if by == "town": _mains_back_t = -1.0
	if not outages.is_empty(): return
	mains = true; note("Electricity from outside is back"); _boards(); changed.emit("power")

func trip(id: String) -> void:
	if breakers[id] != "on": return
	breakers[id] = "tripped"; note("Breaker tripped: %s" % CIRCUITS[id][0]); sound.emit("breaker_trip", id); _boards(); changed.emit("breaker")

func break_part(id: String) -> void:
	faults[id] = true
	if SERVERS.has(id): servers[id] = {"state": Srv.FAULT, "t": 0.0}
	changed.emit("server" if SERVERS.has(id) else "plant")

func fix_part(id: String) -> void:
	faults.erase(id)
	if SERVERS.has(id) and server_switch[id]: servers[id] = {"state": Srv.BOOT, "t": 0.0}
	changed.emit("server" if SERVERS.has(id) else "plant")

# ================================================================== time
func step(dt: float) -> void:
	_time += dt; lamp_test = maxf(0.0, lamp_test - dt)
	# ---- mains
	if not mains:
		_mains_off_t += dt
		if _mains_back_t > 0.0:
			_mains_back_t -= dt
			if _mains_back_t <= 0.0: restore_mains()
	mains_volts = move_toward(mains_volts, 400.0 - mains_kw() * 0.12 + 1.5 * sin(_time * 0.7) if mains else 0.0, dt * (900.0 if not mains else 1600.0))
	# ---- generator
	if gen_mode == "AUTO":
		var by_hand := transfer == "GEN"                         # the transfer switch asks for it although the town is there
		if gen == Gen.OFF and (by_hand or not mains and _mains_off_t > 2.0): _gen_start()
		if gen == Gen.COOL and (by_hand or not mains): gen = Gen.RUN; gen_t = 0.0; changed.emit("plant")      # gone again before it had cooled down
		if mains and gen == Gen.RUN and not on_gen and not by_hand: _gen_cool()
	elif gen_mode == "RUN" and gen == Gen.OFF and fuel > 0.0: _gen_start()      # after Reset, or when there is fuel again
	gen_t += dt
	match gen:
		Gen.CRANK:
			gen_hz = 9.0 + 2.0 * sin(gen_t * 9.0); gen_volts = 0.0
			if gen_t > 3.0:
				if faults.has("gen_start") or fuel <= 0.0: gen = Gen.FAILED; gen_t = 0.0; gen_hz = 0.0; sound.emit("gen_stop", "gen"); changed.emit("plant")
				else: gen = Gen.WARM; gen_t = 0.0; sound.emit("gen_run", "gen"); changed.emit("plant")
		Gen.WARM:
			gen_hz = move_toward(gen_hz, 50.0, dt * 14.0); gen_volts = gen_hz * 8.0
			if gen_t > 5.0: gen = Gen.RUN; gen_t = 0.0; changed.emit("plant")
		Gen.RUN:
			var pull: float = gen_kw() / GEN_LIMIT
			gen_hz = 50.0 - pull * 0.8 + 0.08 * sin(_time * 3.0); gen_volts = 400.0 - pull * 6.0
			fuel = maxf(0.0, fuel - dt * FUEL_LPH * (0.3 + 0.7 * pull) / 3600.0); gen_temp = move_toward(gen_temp, 78.0 + pull * 14.0, dt * 0.5)
			if fuel <= 0.0: _gen_stop()
		Gen.COOL:
			if gen_t > 60.0: _gen_stop()
		_: gen_hz = move_toward(gen_hz, 0.0, dt * 25.0); gen_volts = gen_hz * 8.0; gen_temp = move_toward(gen_temp, outside_temp, dt * 0.05)
	_second_generator(dt)
	# ---- transfer switch: a mechanical contactor, so there is always a short gap that the batteries cover
	var want := on_gen
	match transfer:
		"MAINS": want = false
		"GEN": want = turning(gen) or turning(gen2)             # never away from the town before something turns
		_: want = gen == Gen.RUN or gen2 == Gen.RUN if not mains else (on_gen and _mains_off_t > 0.0 and mains_volts < 380.0)
	var second := want and not turning(gen) and turning(gen2)      # the big one goes first; never both at once
	if want != on_gen or want and second != on_gen2:
		_swap_t += dt
		if _swap_t > 0.6:
			on_gen = want; on_gen2 = second; _swap_t = 0.0; sound.emit("relay_big", "transfer")
			note("Generator 2 carries the essential board" if second else "Generator 1 carries the essential board" if want else "Back on the outside line" if mains else "No source for the essential board"); changed.emit("power")
	else: _swap_t = 0.0
	solar_kw = move_toward(solar_kw, sun_kw(), dt * 1.5)
	# ---- batteries
	var both := maxf(0.05, ups_health) + (UPS2_KWH / UPS_KWH if ups2_on else 0.0)      # the rail shares charge and load between the cabinets
	if live("ups_in"): ups_kwh = minf(UPS_KWH, ups_kwh + dt * (1.0 if on_gen2 else 2.5) / 3600.0 / both)
	elif board.UPS: ups_kwh = maxf(0.0, ups_kwh - dt * maxf(0.0, load_kw.UPS - solar_to_battery()) / 3600.0 / both)
	if ups2_on: ups2_charge = ups_share()
	_shedding(dt)
	_boards()
	_computers(dt)
	_climate(dt)
	_alarms()
	_hist_t -= dt
	if _hist_t <= 0.0:
		_hist_t += HISTORY_S; history.append({"t": _time, "mains": mains_kw(), "gen": gen_kw(), "gen2": gen2_kw(), "solar": solar_used(), "battery": ups_share()})
		if history.size() > HISTORY_N: history.pop_front()

## The small generator in the shed: starts when the first one lets the tower down.
func _second_generator(dt: float) -> void:
	if gen2_mode == "AUTO":
		if not mains and gen2 == Gen.OFF and _mains_off_t > 2.0 and gen != Gen.RUN and (gen == Gen.FAILED or _mains_off_t > GEN2_AFTER): _gen2_to(Gen.CRANK, "gen_crank")
		if not mains and gen2 == Gen.COOL and gen != Gen.RUN: _gen2_to(Gen.RUN, "")
		if gen2 == Gen.RUN and not on_gen2 and (mains or gen == Gen.RUN): _gen2_to(Gen.COOL, "")
	elif gen2_mode == "RUN" and gen2 == Gen.OFF and fuel2 > 0.0: _gen2_to(Gen.CRANK, "gen_crank")
	gen2_t += dt
	match gen2:
		Gen.CRANK:
			gen2_hz = 9.0 + 2.0 * sin(gen2_t * 9.0); gen2_volts = 0.0
			if gen2_t > 3.0: _gen2_to(Gen.FAILED if faults.has("gen2_start") or fuel2 <= 0.0 else Gen.WARM, "gen_stop" if faults.has("gen2_start") or fuel2 <= 0.0 else "gen_run")
		Gen.WARM:
			gen2_hz = move_toward(gen2_hz, 50.0, dt * 14.0); gen2_volts = gen2_hz * 8.0
			if gen2_t > 5.0: _gen2_to(Gen.RUN, "")
		Gen.RUN:
			var pull := gen2_kw() / GEN2_LIMIT
			gen2_hz = 50.0 - pull * 0.9 + 0.1 * sin(_time * 3.4); gen2_volts = 400.0 - pull * 7.0
			fuel2 = maxf(0.0, fuel2 - dt * GEN2_LPH * (0.3 + 0.7 * pull) / 3600.0); gen2_temp = move_toward(gen2_temp, 80.0 + pull * 14.0, dt * 0.5)
			if fuel2 <= 0.0: _gen2_to(Gen.OFF, "gen_stop")
		Gen.COOL:
			if gen2_t > 60.0: _gen2_to(Gen.OFF, "gen_stop")
		_: gen2_hz = move_toward(gen2_hz, 0.0, dt * 25.0); gen2_volts = gen2_hz * 8.0; gen2_temp = move_toward(gen2_temp, outside_temp, dt * 0.05)

func _gen2_to(state: Gen, noise: String) -> void:
	gen2 = state; gen2_t = 0.0
	if state == Gen.FAILED: gen2_hz = 0.0
	if state in [Gen.CRANK, Gen.FAILED, Gen.OFF]: note("Generator 2 %s" % {Gen.CRANK: "starts", Gen.FAILED: "did not start", Gen.OFF: "stopped"}[state])
	if noise != "": sound.emit(noise, "gen2")
	changed.emit("plant")

## Generator 2 cannot carry the whole essential board: it drops lights nobody on final needs, and takes them back when there is room.
func _shedding(dt: float) -> void:
	for c in shed.keys(): if breakers[c] != "on": shed.erase(c)
	if not (on_gen and on_gen2):
		if not shed.is_empty(): shed.clear(); note("All circuits are back"); changed.emit("breaker")
		return
	var room := GEN2_LIMIT + solar_kw; var wish: float = load_kw.UPS * 1.08
	for c in CIRCUITS: if CIRCUITS[c][1] == "ESS" and breakers[c] == "on" and not shed.has(c): wish += _draw(c)
	var before := shed.size()
	for c in SHED:
		if wish > room and breakers[c] == "on" and not shed.has(c): shed[c] = _draw(c); wish -= shed[c]; note("Dropped to spare generator 2: %s" % CIRCUITS[c][0])
	if shed.size() != before: _shed_t = 0.0; sound.emit("relay", "board"); changed.emit("breaker"); return
	_shed_t += dt
	if _shed_t < 12.0: return
	for c in shed.keys():
		if wish + shed[c] < room - 1.5:
			shed.erase(c); _shed_t = 0.0; note("Back on generator 2: %s" % CIRCUITS[c][0]); sound.emit("relay", "board"); changed.emit("breaker"); return

func _gen_start() -> void:
	gen = Gen.CRANK; gen_t = 0.0; sound.emit("gen_crank", "gen"); changed.emit("plant")
func _gen_cool() -> void:
	gen = Gen.COOL; gen_t = 0.0; changed.emit("plant")
func _gen_stop() -> void:
	gen = Gen.OFF; gen_t = 0.0; sound.emit("gen_stop", "gen"); changed.emit("plant")

func _boards() -> void:
	var was := board.duplicate()
	board.MAIN = mains and main_breaker
	board.ESS = turning(gen2 if on_gen2 else gen) if on_gen else (mains and main_breaker)
	board.UPS = ups_on and (live("ups_in") or ups_kwh > 0.0)
	for b in load_kw: load_kw[b] = 0.0
	for c in CIRCUITS:
		if live(c): load_kw["UPS" if c == "radio_stby" and not board.ESS else CIRCUITS[c][1]] += _draw(c)
	if load_kw.UPS > 0.0 and live("ups_in"): load_kw.ESS += load_kw.UPS * 1.08
	if not on_gen: load_kw.MAIN += load_kw.ESS
	if was != board: changed.emit("power")

func _draw(c: String) -> float:
	var kw: float = CIRCUITS[c][2]
	match c:
		"glass_heat": return kw if knobs.glass_heat else 0.0
		"ups_in": return 0.2 if ups_kwh >= UPS_KWH - 0.01 else 1.0 if on_gen2 else 2.5      # charges slowly on the small generator
		"hvac_cab": return kw * clampf(absf(knobs.cab_temp - outside_temp) / 14.0, 0.15, 1.0)
	return kw

func _computers(dt: float) -> void:
	for id in SERVERS:
		var s: Dictionary = servers[id]; var was: int = s.state
		if not server_switch[id] or not live(SERVERS[id][1]): s.state = Srv.OFF
		elif s.state == Srv.OFF: s.state = Srv.BOOT; s.t = 0.0
		elif s.state == Srv.BOOT:
			s.t += dt
			if s.t > SERVERS[id][2]: s.state = Srv.FAULT if faults.has(id) else Srv.RUN
		elif s.state == Srv.RUN:
			if faults.has(id): s.state = Srv.FAULT
			elif rack_temp > 46.0: s.state = Srv.HOT        # protects itself
		elif s.state == Srv.HOT and rack_temp < 34.0: s.state = Srv.BOOT; s.t = 0.0
		elif s.state == Srv.UPDATE:
			s.t += dt
			if s.t > SERVERS[id][2] * 2.5: info[id].release = info[id].newest; s.state = Srv.BOOT; s.t = 0.0
		_health(id, s, dt)
		if s.state != was:
			sound.emit("fan_down" if s.state in [Srv.OFF, Srv.HOT] else "server_beep", id); changed.emit("server")

func _health(id: String, s: Dictionary, dt: float) -> void:
	var i: Dictionary = info[id]; var was: int = i.get("last", Srv.RUN); i.last = s.state      # switches and faults change the state between two steps
	var on: bool = s.state in [Srv.RUN, Srv.BOOT, Srv.UPDATE]
	if s.state != was:
		note("%s: %s" % [SERVERS[id][0], ["switched off", "starting", "running", "stopped answering", "shut down by itself, too hot", "installing software"][s.state]])
		if s.state != Srv.RUN: i.up = 0.0; i.sync = 0.0
	if s.state == Srv.RUN: i.up += dt
	var o := partner(id); var leads := server_for(job_of(id)) == id
	i.sync = 1.0 if leads or o == "" else move_toward(i.sync, 1.0 if running(o) and s.state == Srv.RUN else i.sync, dt / 40.0)
	var goal := 0.0
	if s.state == Srv.RUN: goal = 0.3 * float(strained.get(job_of(id), 0.0)) + (0.42 if leads else 0.14) + (0.25 if o != "" and not running(o) else 0.0) + 0.05 * sin(_time * 0.3 + id.hash() % 7)
	elif on: goal = 0.9
	i.load = move_toward(i.load, clampf(goal, 0.0, 1.0), dt * 0.2)
	i.temp += ((rack_temp + 6.0 + i.load * 26.0 if on or s.state == Srv.FAULT else rack_temp) - i.temp) * minf(1.0, dt / 50.0)

func _climate(dt: float) -> void:
	var heat := 0.0
	for id in SERVERS:
		if servers[id].state in [Srv.RUN, Srv.BOOT, Srv.FAULT]: heat += SERVERS[id][3]
	var cool: bool = live("cooling") and not faults.has("cooling")
	var hot := outside_temp * 0.3 + 16.0 + heat * 12.65     # about six minutes from failure to shutdown
	var c := chilled if cool else 0.0                       # the unit blows, but without cold water it only stirs warm air
	rack_temp += (lerpf(hot, 21.0, c) - rack_temp) * minf(1.0, dt / lerpf(260.0, 45.0, c))
	var cab_goal: float = knobs.cab_temp if live("hvac_cab") else lerpf(outside_temp, 24.0, 0.45)
	cab_temp += (cab_goal - cab_temp) * minf(1.0, dt / 420.0)
	var mist := clampf((damp - 0.72) * 3.2 + (12.0 - outside_temp) * 0.02, 0.0, 1.0)
	if live("glass_heat") and knobs.glass_heat: mist = 0.0
	fog_glass = move_toward(fog_glass, mist, dt / (70.0 if mist > fog_glass else 35.0))

func _alarm(id: String, on: bool, text: String, level := "caution") -> void:
	if on == alarms.has(id): return
	if on: alarms[id] = {"text": text, "level": level, "t": _time, "ack": false}; silenced = false; sound.emit("alarm", id)
	else: alarms.erase(id)
	changed.emit("alarm")

func _alarms() -> void:
	_alarm("mains", not mains and not blip, "Mains power lost", "warning")
	_alarm("gen_fail", gen == Gen.FAILED, "Generator did not start", "warning")
	_alarm("gen2_fail", gen2 == Gen.FAILED, "Generator 2 did not start", "warning")
	_alarm("gen_on", on_gen and not on_gen2 and board.ESS, "Running on generator", "info")
	_alarm("gen2_on", on_gen and on_gen2 and board.ESS, "Running on generator 2", "info")
	_alarm("shed", not shed.is_empty(), "Some lights are off to spare generator 2")
	_alarm("battery", on_battery(), "Computers on battery")
	_alarm("battery_low", on_battery() and ups_minutes() < 6.0, "Battery almost empty", "warning")
	_alarm("fuel", fuel < TANK_L * 0.2, "Generator fuel low")
	_alarm("fuel2", fuel2 < TANK2_L * 0.2, "Generator 2 fuel low")
	_alarm("rack_hot", rack_temp > 36.0, "Equipment room too hot", "warning")
	_alarm("breaker", breakers.values().has("tripped"), "Breaker tripped")
	_alarm("server", servers.values().any(func(s): return s.state in [Srv.FAULT, Srv.HOT]), "Server fault")
	_alarm("radio", faults.has("radio_main") or not live("radio_main"), "Main radio failed", "warning")
	_alarm("runway_lights", not (live("lights_n") and live("lights_s")), "Runway lights off", "warning")
	_alarm("network", server_for("net") == "", "Network down", "warning")
	_alarm("recorder", not recording() and board.UPS and server_for("net") != "", "Nothing is being recorded", "info")
	_alarm("cameras", server_for("camera") == "" and board.UPS and server_for("net") != "", "Cameras are not recorded", "info")
	_alarm("display", server_for("display") == "" and board.UPS and server_for("net") != "", "Wall screens have no picture", "info")

# ================================================================== the endless airport remembers (core/freeplay.gd)
const FORGET := ["hour", "cover", "wet", "damp", "outside_temp", "sunrise", "sunset", "sun_high", "solar_kw", "history", "alarms", "lamp_test", "silenced", "blip", "shed", "load_kw"]
func save() -> Dictionary: return Keep.of(self, FORGET)
func load(d: Dictionary) -> void:
	Keep.into(self, d, FORGET); Keep.only(breakers, CIRCUITS.keys()); for x in [servers, server_switch, info]: Keep.only(x, SERVERS.keys())
	changed.emit("power"); changed.emit("server")
