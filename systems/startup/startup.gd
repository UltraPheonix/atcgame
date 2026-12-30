class_name Startup
extends RefCounted
## Switching the tower on by hand: everything the station console and the isolator do. Lives in TowerSystems (sys.startup), one for every shift.
##
##   Game.start_shift({"cold_start": true, ...})   the tower is dark and no aircraft calls until the last switch, "Open the tower"
##   without that key                              everything runs already; the same switches still work and still matter
##   Startup.progress() -> {done, total, next}     next = {id, group, text, where}, {} when all is done
##   Startup.skip()                                does everything at once and opens the tower (for the menu)
##   Startup.it.opened                             signal: the tower is open, the first aircraft calls
##   Startup.it.hints                              the small "next step" line on or off
##
## Power, computers and breakers belong to Building, landing beams and lamps to AirportField. This keeps what nobody else knew: frequencies, the radar
## transmitter, light regulators, altimeters, the clock. All functions below may be called by the boards (systems/startup/places.gd).

signal opened
signal changed(what)                     ## "radio" | "radar" | "lights" | "weather" | "beams" | "checks" | "power" | "step"

const POS := ["DEL", "GND", "TWR", "APP"]
const SETS := {"DEL": "Delivery", "GND": "Ground", "TWR": "Tower", "APP": "Approach", "EMG": "Emergency"}
const EMERGENCY := "121.500"
const RADIO_WARM := 20.0                 ## s
const RADAR_WARM := 40.0
const RPM := 12.5
const KV := 24.5
const REGS := {"rwy_n": ["09L/27R"], "rwy_s": ["09R/27L"], "als_n": ["als_27R", "als_09L"], "als_s": ["als_27L", "als_09R"], "twy": ["taxi"], "stop": ["stopbars"]}
const REG_NAME := {"rwy_n": "Runway 09L/27R", "rwy_s": "Runway 09R/27L", "als_n": "Approach lights 09L/27R", "als_s": "Approach lights 09R/27L", "twy": "Taxiway lights", "stop": "Stop bars"}
const REG_BREAKER := {"rwy_n": "lights_n", "rwy_s": "lights_s", "als_n": "lights_als", "als_s": "lights_als", "twy": "lights_twy", "stop": "lights_twy"}
const AMPS := [0.0, 2.8, 3.4, 4.1, 5.2, 6.6]        ## what a real regulator sends at brightness 1 to 5
const TOWER := 6                         ## the regulator listens to the light desk
const GROUPS := ["power", "computers", "radios", "weather", "radar", "lights", "beams", "checks"]
const LEFT_OFF := ["rack_a", "rack_b", "radio_main", "cooling"]      ## breakers the evening crew pulls down
const BY_ITSELF := ["flow", "display", "camera"]     ## computers without a button of their own: they start as soon as they see the network
const DOWN := "equipment room"
const WALL := "station console, radar room"
const STEPS := [     ## id, group, what to do, where
	["isolator", "power", "Pull the isolator to On", DOWN], ["main", "power", "Close the main breaker", DOWN], ["ups", "power", "Switch the batteries on", DOWN], ["gen", "power", "Test the generator: key to Run, wait for the green lamp", DOWN], ["gen_auto", "power", "Turn the generator key to Auto", DOWN],
	["breakers", "computers", "Push up every breaker that is down", DOWN], ["cooling", "computers", "Switch the cooling on", DOWN], ["net", "computers", "Start Network A and B and wait for green", DOWN], ["servers", "computers", "Start all other computers", DOWN],
	["sets", "radios", "Switch on the five radios", WALL], ["freq", "radios", "Set each radio to the frequency on the card", WALL], ["squelch", "radios", "Turn the squelch up until the hissing stops, 3 to 6", WALL], ["tx", "radios", "Set the radio power to High", WALL], ["aerial", "radios", "Choose the aerial that sends less than 20 % back", WALL], ["check", "radios", "Press Test beside Tower and wait for an answer", WALL],
	["sensors", "weather", "Switch the weather sensors on", WALL], ["mast", "weather", "Choose the wind mast at the landing runway", WALL], ["alt", "weather", "Set both altimeters to the sensor", WALL], ["atis", "weather", "Record the ATIS, the weather message for pilots", WALL],
	["turn", "radar", "Let the radar aerial turn", WALL], ["warm", "radar", "Turn the radar transmitter to Warm and wait for green", WALL], ["air", "radar", "Turn the radar transmitter to On air", WALL], ["echo", "radar", "Turn gain and rain filter until the receiver needle is in the green", WALL],
	["regs", "lights", "Turn all six light regulators to Tower", WALL],
	["beam", "beams", "Switch on the landing beam of the landing runway", WALL], ["monitor", "beams", "Wait until the monitor is in the green. If it stays low, use the other transmitter", WALL], ["ident", "beams", "Press Listen: the beam says its name in Morse code", WALL],
	["clock", "checks", "Press Sync to set the clock", WALL], ["recorder", "checks", "Switch the voice recorder on", WALL], ["lamps", "checks", "Press Lamp test", WALL], ["red", "checks", "Switch the red warning lights on", WALL],
	["open", "open", "Lift the red cover and open the tower", WALL]]

static var it: Startup = null

var sys: Node                            ## TowerSystems, may be missing in tests
var b: Building
var cold := false                        ## this shift began in the dark
var is_open := true
var hints := true
var time := 0.0
var open_time := -1.0                    ## s it took
var skipped := false
# ---- power
var isolator := true
var gen_tested := true
# ---- radios
var radio_on := {}
var warm := {}                           ## set -> s until it is warm
var act := {}                            ## set -> frequency in use, "118.300"
var stb := {}                            ## set -> frequency that waits
var checked := {}                        ## set -> true: Ops 1 has answered
var squelch := 4.0
var tx_power := "HIGH"
var aerial := "ROOF"
var bad_aerial := ""                     ## this one has water in its plug
# ---- radar
var turning := true
var rpm := RPM
var radar_tx := "AIR"                    ## OFF | WARM | AIR
var radar_heat := 1.0                    ## 0 cold .. 1 warm
var radar_trip := ""
var kv := KV
var gain := 6.0
var rain_filter := 2.0
var drive := 1.0                         ## 0..1: how fast the motor on the mast can turn it (systems/machines/radar_site.gd)
var tube := 1.0                          ## 0..1: how strong the transmitter channel in use still is
# ---- lights
var regs := {}
var since := {}                          ## regulator -> s since it was last switched on
var fault_sel := 0
# ---- weather
var sensors := true
var alt := [29.92, 29.92]
var wind_sel := "27R"
var atis_done := true
var recording := 0.0
# ---- beams
var monitor := 96.0
var heard := {}
var weak_tx := {}                        ## runway end -> transmitter that does not reach full power this morning
var _morse := 0.0
var _last_beam := ""
# ---- checks
var clock_off := 0.0                     ## s the station clock is wrong
var synced := true
var recorder := true
var lamps_tested := true
var obstruction := true

var _field: AirportField
var _was := {}
var _check := {}                         ## {set, t} a radio check that waits for its answer
var _bounce := 0.0
var _told := {}
var _next_id := ""
var _keep := {}
var rng := RandomNumberGenerator.new()

func _init(building: Building, cfg := {}, systems: Node = null) -> void:
	b = building; sys = systems; it = self; cold = bool(cfg.get("cold_start", false)); is_open = not cold; hints = cold and bool(cfg.get("hints", true))
	rng.seed = hash("startup") + int(cfg.get("seed", 1))
	for s in SETS: radio_on[s] = true; warm[s] = 0.0; act[s] = right_freq(s); stb[s] = EMERGENCY if s != "EMG" else "118.000"
	for r in REGS: regs[r] = TOWER; since[r] = 999.0
	var q := qnh(); alt = [q, q]; wind_sel = landing()
	gain = 6.0; rain_filter = clampf(roundf(2.0 + rain() * 5.0), 0.0, 10.0)
	if cold: _go_dark(); _on_changed.call_deferred("step")
	_track()

func _on_changed(what: String) -> void: changed.emit(what)

## How the night crew leaves the building: supply off, everything on the console off, a few settings that are not right any more.
func _go_dark() -> void:
	isolator = false; gen_tested = false
	b.outages = {"isolator": true}; b.mains = false; b._mains_back_t = -1.0; b.mains_volts = 0.0; b.main_breaker = false; b.ups_on = false; b.ups_kwh = Building.UPS_KWH * 0.86; b.gen_mode = "OFF"
	for c in LEFT_OFF: b.breakers[c] = "off"
	for s in Building.SERVERS: b.server_switch[s] = false; b.servers[s] = {"state": Building.Srv.OFF, "t": 0.0}
	b.knobs["cooling_on"] = false; b.rack_temp = 17.0; b.cab_temp = 16.0; b.lead.clear()
	for s in SETS: radio_on[s] = false; warm[s] = RADIO_WARM
	act.TWR = "121.950"; stb.TWR = right_freq("TWR"); act.APP = "118.000"; stb.APP = _fmt(int(right_freq("APP").to_float()), 200)
	squelch = 0.0; tx_power = "LOW"; aerial = "ROOF"; bad_aerial = "ROOF" if rng.randf() < 0.7 else "MAST"
	turning = false; rpm = 0.0; radar_tx = "OFF"; radar_heat = 0.0; kv = 0.0; gain = [2.0, 9.0][rng.randi() % 2]; rain_filter = 0.0
	for r in REGS: regs[r] = 0
	monitor = 0.0; sensors = false; var q := qnh(); alt = [snappedf(q + rng.randf_range(0.06, 0.13), 0.01), snappedf(q - rng.randf_range(0.05, 0.12), 0.01)]; wind_sel = AirportField.OTHER[landing()]; atis_done = false
	clock_off = rng.randf_range(70.0, 400.0) * (1.0 if rng.randf() < 0.5 else -1.0); synced = false; recorder = false; lamps_tested = false; obstruction = false
	if rng.randf() < 0.6: weak_tx[landing()] = 1
	b._boards(); b.alarms.clear(); b.silenced = true

# ================================================================== questions from the rest of the game
## Still preparing: no alarms, no messages about lost power, no traffic.
func quiet() -> bool: return cold and not is_open
func lit() -> bool: return b.live("shared")                                   ## the console itself has electricity
static func right_freq(s: String) -> String: return EMERGENCY if s == "EMG" else str(Airport.FREQ[StringName(s)])
static func landing() -> String:
	var a: Array = Sim.rwy_config.get("arr", []); return str(a[0]) if not a.is_empty() else str(AIControllers.config_for(Sim.rwy_config.get("flow", "WEST")).arr[0])
## The same for takeoffs. Both name a runway also while every one is closed, so nobody has to ask first.
static func leaving() -> String:
	var a: Array = Sim.rwy_config.get("dep", []); return str(a[0]) if not a.is_empty() else str(AIControllers.config_for(Sim.rwy_config.get("flow", "WEST")).dep[0])
static func qnh() -> float: return snappedf(Sim.wx.altimeter if Sim.wx != null else 29.92, 0.01)
static func rain() -> float: return Sim.wx.precip_rate if Sim.wx != null and Sim.wx.precip != "none" else 0.0

## Why nobody hears this desk, "" when the console is not the reason. Radio asks (radio/radio.gd, `console`).
func radio_fault(pos: StringName) -> String:
	var s := String(pos); var n: String = SETS.get(s, "")
	if n == "": return ""
	if not radio_on[s]: return "%s radio is switched off on the station console in the radar room" % n
	if warm[s] > 0.0: return "%s radio is still warming up" % n
	if act[s] != right_freq(s): return "%s radio is on %s, but pilots use %s" % [n, act[s], right_freq(s)]
	if returned() > 45.0: return "aerial sends the radio power back. Choose the other one on the station console"
	if squelch > 8.0: return "squelch is turned up so far that it shuts pilots out"
	return ""

## Does the radar send? Its scopes stay empty otherwise.
func radar_ok() -> bool: return radar_tx == "AIR" and radar_trip == "" and rpm > 8.0 and kv > 20.0
## 0..1 how much the picture suffers from a badly set receiver
func radar_noise() -> float:
	if not radar_ok(): return 0.0
	var e := echo(); return clampf(maxf(30.0 - e, e - 80.0) / 25.0, 0.0, 1.0) * 0.35
## What a screen shows, after the building has had its say: {state, feed}
func screen(id: String, s: Dictionary) -> Dictionary:
	if s.state != "ok": return s
	if not radar_ok() and "radar" in Building.needs(id): return {"state": "no_signal", "feed": "Radar transmitter"}
	if not sensors and (id.begins_with("weather") or id in ["flow_wx", "wall_wind"]): return {"state": "no_signal", "feed": "Weather sensors"}
	return s

## Lights: is this group fed, how long already, and which step does the board force (-1 = the light desk decides)?
func reg_on(r: String) -> bool: return int(regs[r]) > 0
func reg_step(r: String) -> int: return -1 if int(regs[r]) == TOWER else int(regs[r])

# ================================================================== the list
func done(id: String) -> bool:
	match id:
		"isolator": return isolator
		"main": return b.main_breaker and (b.board.MAIN or not quiet())
		"ups": return b.ups_on
		"gen": return gen_tested
		"gen_auto": return gen_tested and b.gen_mode == "AUTO"
		"breakers": return b.breakers.values().all(func(v): return v == "on")
		"cooling": return b.knobs.get("cooling_on", true) != false
		"net": return b.running("net_a") and b.running("net_b")
		"servers": return Building.SERVERS.keys().all(func(s): return s in BY_ITSELF or b.running(s))
		"sets": return SETS.keys().all(func(s): return radio_on[s])
		"freq": return SETS.keys().all(func(s): return act[s] == right_freq(s))
		"squelch": return squelch >= 3.0 and squelch <= 6.0
		"tx": return tx_power == "HIGH"
		"aerial": return returned() <= 20.0
		"check": return checked.has("TWR") or not cold
		"sensors": return sensors
		"mast": return wind_sel == landing()
		"alt": return alt_agree()
		"atis": return atis_done
		"turn": return turning
		"warm": return radar_heat >= 1.0
		"air": return radar_ok()
		"echo": return radar_ok() and echo() >= 40.0 and echo() <= 70.0
		"regs": return regs.values().all(func(v): return int(v) == TOWER)
		"beam": return beam(landing())
		"monitor": return beam(landing()) and monitor_goal(landing()) >= 90.0 and monitor >= 90.0
		"ident": return heard.has(landing()) or not cold
		"clock": return synced
		"recorder": return recorder and b.running("record")
		"lamps": return lamps_tested
		"red": return obstruction
		"open": return is_open
	return false

func group_steps(g: String) -> Array: return STEPS.filter(func(s): return s[1] == g)
func group_done(g: String) -> bool: return group_steps(g).all(func(s): return done(s[0]))
func missing() -> Array: return STEPS.filter(func(s): return s[0] != "open" and not done(s[0]))

func status() -> Dictionary:
	var n := 0; var nx := {}
	for s in STEPS:
		if done(s[0]): n += 1
		elif nx.is_empty(): nx = {"id": s[0], "group": s[1], "text": _words(s), "where": s[3]}
	return {"done": n, "total": STEPS.size(), "next": nx}

## The words of a step. Breakers and computers sit behind doors, and there are many of them, so say which ones.
func _words(s: Array) -> String:
	var room: Variant = sys.get("room") if sys != null else null
	var shut := func(door: String) -> bool: return room != null and room.parts.has(door) and not room.parts[door].opened
	match s[0]:
		"breakers":
			if shut.call("board_door"): return "Open the door of the grey breaker board"
			var down := []
			for k in b.breakers: if b.breakers[k] != "on": down.append(str(Building.CIRCUITS[k][0]) if Building.CIRCUITS.has(k) else str(k))
			return "Push up: %s" % ", ".join(down.slice(0, 5))
		"net", "servers":
			var hung := []
			for k in Building.SERVERS:
				if k in BY_ITSELF or k.begins_with("net") != (s[0] == "net") or b.running(k): continue
				if shut.call(Building.SERVERS[k][1] + "_door") and b.servers[k].state in [Building.Srv.OFF, Building.Srv.FAULT]: return "Open the door of rack %s" % ("A" if Building.SERVERS[k][1] == "rack_a" else "B")
				if b.servers[k].state == Building.Srv.FAULT: hung.append(Building.SERVERS[k][0])
			if not hung.is_empty(): return "Hold the button until it restarts: %s" % ", ".join(hung.slice(0, 5))
		"warm", "air", "echo": if radar_trip != "": return "Press the red Reset button of the radar"
		"beam":
			var o: String = AirportField.OTHER[landing()]
			if beam(o): return "Switch beam %s off, then switch on beam %s for the landing runway" % [o, landing()]
	return s[2]

static func progress() -> Dictionary: return it.status() if it != null else {"done": STEPS.size(), "total": STEPS.size(), "next": {}}

static func skip() -> void:
	if it != null and it.quiet(): it.skipped = true; it._all_on(); it._open()

func _all_on() -> void:
	isolator = true; gen_tested = true; b.outages.erase("isolator"); b.mains = b.outages.is_empty(); b.mains_volts = 400.0; b.main_breaker = true; b.ups_on = true; b.gen_mode = "AUTO"; b.knobs["cooling_on"] = true
	for c in b.breakers: b.breakers[c] = "on"
	for s in Building.SERVERS: b.server_switch[s] = true; b.faults.erase(s); b.servers[s] = {"state": Building.Srv.RUN, "t": 0.0}
	for s in SETS: radio_on[s] = true; warm[s] = 0.0; act[s] = right_freq(s); checked[s] = true
	for r in REGS: set_reg(r, TOWER)
	squelch = 4.0; tx_power = "HIGH"; aerial = "MAST" if bad_aerial == "ROOF" else "ROOF"; turning = true; rpm = RPM; radar_tx = "AIR"; radar_heat = 1.0; radar_trip = ""; kv = KV; gain = 6.0; rain_filter = clampf(roundf(2.0 + rain() * 5.0), 0.0, 10.0)
	sensors = true; alt = [qnh(), qnh()]; wind_sel = landing(); Sim.publish_atis(); atis_done = true; weak_tx.clear(); heard[landing()] = true
	clock_off = 0.0; synced = true; recorder = true; lamps_tested = true; obstruction = true
	if _field != null: _field._ils(landing(), true); _field.ils[landing()].check = 0.0; monitor = 96.0
	b._boards(); b.changed.emit("power"); b.changed.emit("server"); changed.emit("power")
	if sys != null and sys.get("screens") != null: sys.screens.reset(); sys.lights.reset(); sys.field.reset(); sys.refresh()

# ================================================================== opening the doors for the sky
func open_tower(v: bool) -> void:
	if not v:
		if is_open: say("Aircraft are on their way. The tower closes when your shift is over.", "warn")
		return
	if is_open: return
	var m := missing()
	if not m.is_empty(): _no("Not yet. %s (%s)." % [_words(m[0]), m[0][3]]); return
	_open()

func _open() -> void:
	if is_open: return
	is_open = true; open_time = time; b.alarms.clear(); b.silenced = false
	if _field != null: _field.ils_auto = true
	var o := _breakers_of_things()
	for k in _keep: if o[k][0] != null: o[k][0].set(o[k][1], true)
	_keep.clear()
	var late := Sim.time / 60.0
	for c in [Sim.cfg, Game.config]: if c is Dictionary and float(c.get("minutes", 0.0)) > 0.0: c.minutes = float(c.minutes) + late
	var tr: Variant = Sim.modules.get("traffic")
	if tr != null and tr.has_method("open_airport"): tr.open_airport()
	sound("open"); say("The tower is open. Listen: the first aircraft is about to call.", "good"); changed.emit("step"); opened.emit()

# ================================================================== time
func step(dt: float) -> void:
	time += dt; _track(); _power(dt); _radios(dt); _radar(dt); _beams(dt)
	for r in since: since[r] += dt
	if recording > 0.0:
		recording -= dt
		if recording <= 0.0: atis_done = true; Sim.publish_atis(); say("ATIS information %s is on %s. Pilots can hear it." % [Sim.atis.letter, Airport.FREQ[&"ATIS"]], "good"); changed.emit("weather")
	if quiet():
		b.silenced = true; var id := str(status().next.get("id", ""))
		if id != _next_id: _next_id = id; changed.emit("step")

## The airport of the shift may be made after us: switch its beams and lamps off as soon as it is there, and let nothing break before opening.
func _track() -> void:
	if Game.field != _field:
		_field = Game.field
		if _field != null and quiet():
			_field.ils_auto = false
			for e in AirportField.ENDS: _field.ils[e].on = false; _field.ils[e].check = 0.0
			for r in REGS: _feed_reg(r)
	if quiet():
		var o := _breakers_of_things()
		for k in o: if o[k][0] != null and o[k][0].get(o[k][1]) == true: o[k][0].set(o[k][1], false); _keep[k] = true

## Whoever makes things go wrong: silent until the tower is open.
func _breakers_of_things() -> Dictionary:
	return {"field": [AirportSystems.it, "hazards"], "events": [Sim.modules.get("events"), "enabled"], "trouble": [sys.get("trouble") if sys != null else null, "enabled"]}

func say(text: String, kind := "info") -> void:
	if sys != null and sys.has_method("say"): sys.say(text, kind)
	elif Game.state == Game.State.SHIFT: Bus.toast.emit(text, kind)
func sound(n: String) -> void: changed.emit("sound:" + n)
## It will not do that: a buzzer and a plain reason.
func _no(why: String) -> void: sound("buzzer"); say(why, "warn")

# ------------------------------------------------------------------ power
func line_volts() -> float: return 0.0 if sys != null and sys.get("trouble") != null and isolator and not b.mains or b.outages.has("town") or b.outages.has("line") else 400.0 + 1.5 * sin(time * 0.7)
func line_hz() -> float: return 50.0 + 0.04 * sin(time * 1.3) if line_volts() > 100.0 else 45.0
func set_isolator(on: bool) -> void:
	if on == isolator: return
	if b.main_breaker: _no("The isolator is locked while the main breaker is closed. Open the main breaker first."); return
	isolator = on; sound("isolator")
	if on: b.restore_mains("isolator")
	else: b.fail_mains(-1.0, "isolator")
	changed.emit("power")

func _power(dt: float) -> void:
	if not isolator and b.mains: b.fail_mains(-1.0, "isolator")
	# the main breaker holds itself closed with the voltage of the supply: without one it falls out again
	if not isolator and b.main_breaker and b.mains_volts < 100.0:
		_bounce += dt
		if _bounce > 0.7: _bounce = 0.0; b.set_main_breaker(false); sound("trip"); say("The main breaker will not hold: no electricity arrives. Pull the isolator to On first, it is on the left.", "warn")
	else: _bounce = 0.0
	if b.gen_mode == "RUN" and b.gen == Building.Gen.RUN and not gen_tested: gen_tested = true; say("The generator runs at %d volts. Turn its key to Auto, then it starts by itself when the mains fails." % int(b.gen_volts), "good")
	if not quiet(): return
	var net := b.server_for("net") != ""
	for s in Building.SERVERS:
		var st: int = b.servers[s].state
		if st == Building.Srv.BOOT and b.faults.has(s): b.faults.erase(s)
		if s in BY_ITSELF:
			if net and not b.server_switch[s] and b.live(Building.SERVERS[s][1]): b.set_server(s, true)
		elif not s.begins_with("net") and not net and st == Building.Srv.RUN and _was.get(s, -1) == Building.Srv.BOOT:
			b.break_part(s); st = Building.Srv.FAULT; say("%s found no network and stopped. Start Network A and B first, then hold its button to restart it." % Building.SERVERS[s][0], "warn")
		_was[s] = st
	if b.on_battery() and not _told.has("battery") and time > 4.0: _told.battery = true; say("The computers are living on the batteries. Bring in the mains before they are empty.", "warn")
	if b.rack_temp > 29.0 and not _told.has("hot"): _told.hot = true; say("It is getting hot in the racks. Switch the cooling on.", "warn")

func cooling() -> bool: return b.knobs.get("cooling_on", true) != false
func set_cooling(on: bool) -> void: b.set_knob("cooling_on", on)

# ------------------------------------------------------------------ radios
static func _fmt(mhz: int, khz: int) -> String: return "%d.%03d" % [mhz, khz]
func rack_live() -> bool: return b.live("radio_stby" if radio_set() == "STANDBY" else "radio_main")
func radio_set() -> String: return b.radio_sel[&"TWR"]
func set_radio_set(v: String) -> void:
	for p in POS: b.set_radio(StringName(p), v)
	for s in SETS: if quiet() and radio_on[s]: warm[s] = RADIO_WARM       # the other set is cold too
	changed.emit("radio")
func radio_power(s: String, on: bool) -> void: radio_on[s] = on; warm[s] = RADIO_WARM if on else 0.0; checked.erase(s); changed.emit("radio")
func radio_mhz(s: String) -> int: return int(str(stb[s]).get_slice(".", 0))
func radio_khz(s: String) -> int: return int(str(stb[s]).get_slice(".", 1))
func radio_tune(s: String, mhz: float, khz: float) -> void: stb[s] = _fmt(roundi(mhz) if mhz >= 0.0 else radio_mhz(s), roundi(khz) if khz >= 0.0 else radio_khz(s)); changed.emit("radio")
func radio_swap(s: String) -> void:
	if not radio_on[s] or not rack_live(): _no("The %s radio has no power." % SETS[s].to_lower()); return
	var t: String = act[s]; act[s] = stb[s]; stb[s] = t; checked.erase(s); sound("relay"); changed.emit("radio")
func radio_digits(s: String, in_use: bool) -> String: return _wide(act[s] if in_use else stb[s]) if radio_on[s] and rack_live() else ""
## The point gets a place of its own, otherwise nobody sees it between two digits.
static func _wide(t: String) -> String: return t.replace(".", " .")
func radio_lamp(s: String) -> String:
	if not radio_on[s] or not rack_live(): return "off"
	if warm[s] > 0.0: return "amber blink"
	return "green" if act[s] == right_freq(s) else "amber"
func radio_words(s: String) -> String:
	if not radio_on[s]: return "%s radio: switched off" % SETS[s]
	if not rack_live(): return "%s radio: no electricity. Its breaker is in the equipment room" % SETS[s]
	if warm[s] > 0.0: return "%s radio: warming up, %s" % [SETS[s], HwKit.many(ceili(warm[s]), "second")]
	return "%s radio: ready on %s" % [SETS[s], act[s]] if act[s] == right_freq(s) else "%s radio: on %s. The card says %s" % [SETS[s], act[s], right_freq(s)]
func set_squelch(v: float) -> void: squelch = v; changed.emit("radio")
func set_tx_power(v: String) -> void: tx_power = v; checked.clear(); changed.emit("radio")
func set_aerial(v: String) -> void: aerial = v; checked.clear(); sound("relay"); changed.emit("radio")
## Share of the transmitter's power that comes back because the aerial is not well.
func returned() -> float: return 62.0 if aerial == bad_aerial else 8.0
func hissing() -> bool: return squelch < 3.0 and rack_live() and SETS.keys().any(func(s): return radio_on[s] and warm[s] <= 0.0)

func radio_check(s: String) -> void:
	if not _check.is_empty(): return
	if not radio_on[s] or not rack_live(): _no("The %s radio has no power." % SETS[s].to_lower()); return
	if warm[s] > 0.0: _no("The %s radio is still warming up, %s." % [SETS[s].to_lower(), HwKit.many(ceili(warm[s]), "second")]); return
	_check = {"set": s, "t": 2.2}; sound("tone"); say("You, on %s: Ops 1, Halden %s, radio check." % [act[s], SETS[s]], "info")

func _radios(dt: float) -> void:
	for s in SETS:
		if radio_on[s] and warm[s] > 0.0 and rack_live():
			warm[s] = maxf(0.0, warm[s] - dt)
			if warm[s] == 0.0: sound("relay"); changed.emit("radio")
		elif radio_on[s] and quiet() and not rack_live(): warm[s] = RADIO_WARM
	if _check.is_empty(): return
	if not radio_on[_check.set] or not rack_live(): _check = {}; return          # switched off before the answer came
	_check.t -= dt
	if _check.t > 0.0: return
	var s: String = _check.set; _check = {}
	if act[s] != right_freq(s): sound("static"); say("Only static. Is %s right? The card beside the console says %s." % [act[s], right_freq(s)], "warn")
	elif returned() > 45.0: sound("static"); say("Ops 1, in pieces: \"...den Tow... broken...\" %d %% of the power comes back. Try the other aerial." % int(returned()), "warn")
	elif squelch > 7.0: say("The lamp says that somebody answers, but the squelch shuts it out. Turn it down to 3 to 6.", "warn")
	elif tx_power == "LOW": sound("static"); say("Ops 1: \"Halden %s, Ops 1, you are weak, reading you two.\" Turn the power to High." % SETS[s], "warn")
	else: checked[s] = true; sound("answer"); say("Ops 1: \"Halden %s, Ops 1, reading you five by five. Good morning.\"" % SETS[s], "good"); changed.emit("radio")

# ------------------------------------------------------------------ radar
func set_turning(on: bool) -> void:
	turning = on; sound("relay"); changed.emit("radar")
	if not on and radar_tx == "AIR": _trip("The aerial stopped while the radar was sending. The safety switch cut the high voltage.")
func set_radar_tx(v: String) -> void:
	if radar_trip != "": radar_tx = "OFF"; _no("The radar has tripped. Press its red Reset button first."); return
	if v != "OFF" and not b.board.UPS: _no("The radar has no electricity yet."); return
	radar_tx = v; sound("relay")
	if v == "AIR":
		if radar_heat < 1.0: radar_heat *= 0.5; _trip("The transmitter was too cold and drew too much current. Turn it to Warm and wait for the green lamp.")
		elif rpm < 10.0: _trip("The aerial stands still. The beam would burn into one spot, so the safety switch cut it off. Let it turn first.")
		else: sound("contactor"); say("The radar is on the air. Its scopes fill with the next turns of the aerial.", "good")
	changed.emit("radar")
func _trip(why: String) -> void: radar_trip = why; radar_tx = "OFF"; sound("trip"); say(why + " Press Reset.", "warn"); changed.emit("radar")
func reset_radar() -> void: radar_trip = ""; sound("relay"); changed.emit("radar")
func set_gain(v: float) -> void: gain = v; changed.emit("radar")
func set_rain_filter(v: float) -> void: rain_filter = v; changed.emit("radar")
## How strongly the receiver shows what comes back: planes, and rain unless the filter takes it out.
func echo() -> float:
	if not radar_ok(): return 0.0
	return clampf(gain * 10.0 + rain() * 40.0 * (1.0 - rain_filter / 10.0) - rain_filter * 1.5, 0.0, 100.0)
func echo_words() -> String:
	if not radar_ok(): return "Receiver: nothing comes back while the radar does not send"
	var e := echo(); var w := "good" if e >= 40.0 and e <= 70.0 else ("too weak: small planes are missing. Turn the gain up, or the rain filter down" if e < 40.0 else ("too strong: rain covers the planes. Turn the rain filter up, or the gain down" if rain() > 0.2 and rain_filter < 6.0 else "too strong: the scope fills with specks. Turn the gain down"))
	return "Receiver %d %%, %s" % [int(e), w]
func warm_left() -> String: return "" if not lit() or radar_tx == "OFF" or radar_heat >= 1.0 else str(ceili((1.0 - radar_heat) * RADAR_WARM))
func radar_lamp(which: String) -> String:
	if not b.board.UPS: return "off"
	match which:
		"warm": return "amber blink" if radar_tx == "WARM" and radar_heat < 1.0 else "off"
		"ready": return "green" if radar_heat >= 1.0 and radar_trip == "" and radar_tx != "OFF" else "off"
		"air": return "blue" if radar_ok() else "off"
	return "red blink" if radar_trip != "" else "off"
func _radar(dt: float) -> void:
	var power: bool = b.board.UPS
	rpm = move_toward(rpm, RPM * drive if turning and power else 0.0, dt * (1.4 if turning and power else 0.9))
	if not power and quiet(): radar_tx = "OFF"            # once the tower is open the set starts again by itself after a power cut
	var was := radar_heat; radar_heat = clampf(radar_heat + (dt / RADAR_WARM if radar_tx != "OFF" else -dt / 240.0), 0.0, 1.0)
	if was < 1.0 and radar_heat >= 1.0: sound("ready"); say("The radar transmitter is warm. Turn it to On air.", "good"); changed.emit("radar")
	kv = move_toward(kv, 0.0 if radar_tx == "OFF" or not power else KV * tube * (1.0 if radar_tx == "AIR" else clampf(radar_heat * 1.2 - 0.2, 0.0, 1.0)), dt * 14.0)

# ------------------------------------------------------------------ lights
func set_reg(r: String, v: int) -> void:
	if int(regs[r]) == 0 and v > 0: since[r] = 0.0; sound("contactor")
	regs[r] = v; _feed_reg(r); changed.emit("lights")
	if sys != null and sys.get("field") != null: sys.field.refresh()
func _feed_reg(r: String) -> void:
	if _field != null: for c in REGS[r]: for h in ["/A", "/B"]: _field.set_regulator(c + h, int(regs[r]) > 0)
## The brightness 0..5 that the regulator sends now.
func step_now(r: String) -> int:
	if int(regs[r]) != TOWER: return int(regs[r])
	var l: Dictionary = Game.lighting; var pair: String = "09L/27R" if r.ends_with("_n") else "09R/27L"
	if l.get("auto", true): var a := auto_step(); return a if r != "twy" else (0 if a == 0 else clampi(a - 1, 2, 4)) if r != "stop" else maxi(3, a)
	return int(l.rwy[pair] if r.begins_with("rwy") else l.als[pair] if r.begins_with("als") else l.twy if r == "twy" else 3)
static func auto_step() -> int:
	var n := SysAirfield.night(); var w: WeatherState = Sim.wx
	if w == null: return 0
	return 5 if w.vis_sm < 1.0 else 4 if w.vis_sm < 3.0 or w.ceiling_ft < 1000.0 else 3 if n > 0.12 or w.vis_sm < 5.0 else 0
func amps(r: String) -> float: return AMPS[clampi(step_now(r), 0, 5)] if b.live(REG_BREAKER[r]) and reg_on(r) else 0.0
func amps_words(r: String) -> String:
	if not b.live(REG_BREAKER[r]): return "%s: no electricity" % REG_NAME[r]
	if not reg_on(r): return "%s: off" % REG_NAME[r]
	return "%s: step %d, %s" % [REG_NAME[r], step_now(r), "set on this board" if int(regs[r]) != TOWER else ("chosen by the light desk" if step_now(r) > 0 else "the light desk needs no light now")]
func set_fault_sel(v: int) -> void: fault_sel = v; changed.emit("lights")
func dark_lamps() -> float:
	if _field == null: return 0.0
	var r: String = REGS.keys()[fault_sel]
	if not b.live(REG_BREAKER[r]) or not reg_on(r): return 0.0
	var k := 0.0
	for c in REGS[r]: k += _field.lamps[c] / REGS[r].size()
	return (1.0 - k) * 100.0
func dark_words() -> String: var r: String = REGS.keys()[fault_sel]; return "%s: %.1f %% of the lamps are dark. Up to 5 is allowed" % [REG_NAME[r], dark_lamps()] if reg_on(r) else "%s: switched off, nothing to measure" % REG_NAME[r]

# ------------------------------------------------------------------ weather
func sensing() -> bool: return sensors and b.live("sensors")
func set_sensors(on: bool) -> void: sensors = on; sound("relay"); changed.emit("weather")
func baro_digits() -> String: return _wide("%.2f" % qnh()) if sensing() and lit() else ""
func baro_words() -> String: return "The sensor on the roof measures %.2f inches" % qnh() if sensing() else "The weather sensors are off"
func alt_digits(i: int) -> String: return _wide("%.2f" % alt[i]) if lit() else ""
func set_alt(i: int, v: float) -> void: alt[i] = snappedf(v, 0.01); changed.emit("weather")
func alt_agree() -> bool: return absf(alt[0] - qnh()) < 0.015 and absf(alt[1] - qnh()) < 0.015
func alt_lamp() -> String: return "off" if not lit() or not sensing() else ("green" if alt_agree() else "amber blink")
func alt_words() -> String: return "Both altimeters agree with the sensor" if alt_agree() else "The altimeters and the sensor differ. A pilot with the wrong number flies at the wrong height"
func set_wind_sel(e: String) -> void: wind_sel = e; changed.emit("weather")
func _wind() -> Dictionary: return _field.wind[wind_sel] if _field != null else {"dir": Sim.wx.wind_dir, "kt": Sim.wx.wind_kt}
func wind_digits() -> String: var w := _wind(); return "%03d %02d" % [int(round(w.dir / 10.0)) * 10 % 360 if int(round(w.dir / 10.0)) % 36 != 0 else 360, int(round(w.kt))] if sensing() and lit() else ""
func wind_words() -> String: return "Wind at the mast of runway %s" % wind_sel if sensing() else "The weather sensors are off"
func voice_ok() -> bool: return b.server_for("voice") != ""
func record_atis() -> void:
	if recording > 0.0: return
	if not sensing(): _no("There is nothing to record: the weather sensors are off."); return
	if not voice_ok(): _no("The voice computer is not running, so nothing can be recorded."); return
	if not alt_agree(): _no("The altimeters do not agree with the sensor. Pilots would get the wrong pressure."); return
	if wind_sel != landing(): _no("That wind comes from the mast at %s, but planes land on %s." % [wind_sel, landing()]); return
	recording = 4.0; sound("tone"); changed.emit("weather")
func atis_words() -> String: return "Information %s plays on %s" % [Sim.atis.get("letter", "A"), Airport.FREQ[&"ATIS"]] if atis_done else "No weather message has been recorded yet"

# ------------------------------------------------------------------ landing beams
func beam(e: String) -> bool: return _field != null and _field.ils[e].on
func beam_tx(e: String) -> int: return _field.ils[e].tx if _field != null else 1
func set_beam(e: String, on: bool) -> void:
	if _field == null: return
	var o: String = AirportField.OTHER[e]
	if on and _field.ils[o].on: _no("Locked: beam %s is on the air. Two beams along one runway would mislead pilots. Switch %s off first." % [o, o]); return
	_field.set_ils(e, on); _last_beam = e; monitor = 0.0; heard.erase(e); sound("contactor" if on else "relay"); changed.emit("beams")
func set_beam_tx(e: String, tx: int) -> void:
	if _field == null or _field.ils[e].tx == tx: return
	_field.swap_transmitter(e); _last_beam = e; monitor = 0.0; heard.erase(e); sound("relay"); changed.emit("beams")
func shown_beam() -> String: return _last_beam if _last_beam != "" and beam(_last_beam) else landing()
func monitor_goal(e: String) -> float:
	if not beam(e): return 0.0
	if weak_tx.get(e, 0) == beam_tx(e): return 58.0
	var s: Dictionary = _field.ils[e]
	return clampf(96.0 - s.check * 4.6, 5.0, 96.0) if s.check > 0.0 else (96.0 if _field.ils_ok(e) else 31.0)
func beam_lamp(e: String) -> String:
	if not lit() or not beam(e): return "off"
	return "green" if monitor_goal(e) >= 90.0 else "amber blink"
func beam_words(e: String) -> String:
	if not beam(e): return "Beam %s is silent" % e
	return "Beam %s guides planes down to the runway" % e if monitor_goal(e) >= 90.0 else ("Beam %s is too weak on transmitter %d. Use the other one" % [e, beam_tx(e)] if weak_tx.get(e, 0) == beam_tx(e) else "Beam %s is starting. Its monitor watches it" % e)
func monitor_words() -> String: var e := shown_beam(); return "Beam %s: %d %%. Pilots may use it from 90" % [e, int(monitor)] if beam(e) else "No beam to watch"
func morse_on() -> bool: return _morse > 0.0
static func ident(e: String) -> String: return {"27R": "IHR", "09L": "IHL", "27L": "IHS", "09R": "IHN"}[e]
func listen() -> void:
	var e := shown_beam()
	if quiet() and beam(landing()) and not heard.has(landing()): e = landing()      # the one that has to be heard, whatever was touched last
	if not beam(e): _no("Silence. No beam is on the air."); return
	if _morse > 0.0: return
	_morse = 4.0; sound("morse_" + ident(e)); heard[e] = true; say("Morse code, %s: that is beam %s." % [", ".join(ident(e).split("")), e], "good"); changed.emit("beams")
func _beams(dt: float) -> void: _morse = maxf(0.0, _morse - dt); monitor = move_toward(monitor, monitor_goal(shown_beam()) + 0.8 * sin(time * 2.1), dt * 24.0)

# ------------------------------------------------------------------ checks
func clock_digits() -> String:
	if not lit(): return ""
	var s := int(fposmod(Sim.hour * 3600.0 + clock_off, 86400.0)); return "%02d-%02d-%02d" % [s / 3600, s / 60 % 60, s % 60]
func clock_words() -> String: return "The clock follows the time signal" if synced else "The clock is wrong. Press Sync"
func sync_clock() -> void:
	if b.server_for("net") == "": _no("The time signal comes over the network, and the network is not running."); return
	if synced: return
	say("The clock was %s and %s %s." % [HwKit.many(int(absf(clock_off)) / 60, "minute"), HwKit.many(int(absf(clock_off)) % 60, "second"), "fast" if clock_off > 0.0 else "slow"], "good"); clock_off = 0.0; synced = true; sound("ready"); changed.emit("checks")
func set_recorder(on: bool) -> void:
	recorder = on; sound("relay"); changed.emit("checks")
	if on and not b.running("record"): say("The switch is on, but the recorder in rack B is not running.", "warn")
func rec_lamp() -> String: return "off" if not lit() or not recorder else ("red" if b.running("record") else "red blink")
func rec_words() -> String: return "Every word on the radio is being recorded" if recorder and b.running("record") else "Nothing is being recorded"
func test_lamps() -> void:
	if not lit(): _no("No electricity on this board yet."); return
	b.press_lamp_test(); lamps_tested = true; changed.emit("checks")
func set_obstruction(on: bool) -> void: obstruction = on; sound("relay"); changed.emit("lights"); if sys != null and sys.get("field") != null: sys.field.refresh()
func group_lamp(g: String) -> String:
	if not lit(): return "off"
	return "green" if group_done(g) else ("off" if quiet() and not group_steps(g).any(func(s): return done(s[0])) else "amber")
func group_words(g: String) -> String:
	for s in group_steps(g): if not done(s[0]): return "%s: %s" % [g.capitalize(), s[2]]
	return "%s: ready" % g.capitalize()
func open_lamp() -> String: return "off" if not lit() else ("green" if is_open else ("green blink" if missing().is_empty() else "off"))
