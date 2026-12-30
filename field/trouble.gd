class_name FieldTrouble
extends RefCounted
## What goes wrong at the airport, and why. Everything has a cause that can be seen (rain on an old drain, frost, gulls at dawn, a storm over a
## power line, worn lamps) and a hint before it happens. A quiet start, one thing at a time in an easy shift, linked pairs in a busy one.
## Same idea and the same words as systems/effects/trouble.gd, which looks after the inside of the tower.
##
##   trigger(kind, opts)     starts one now. opts: {pair, end, stand, id}. False when it is unknown or already running
##   warn(kind, seconds)     starts with its hint, the way it happens by itself
##   running, history        [{kind, title, large, t, phase "warning" | "on", ...}], [{kind, t, how, seconds}]

signal started(kind)
signal solved(kind, seconds, points)
signal ended(kind, how)                  ## "solved" | "staff" | "passed"

## large, base rate per hour in a normal shift when the cause is there, points and s that count as quick, hint
const KINDS := {
	"drain": {"title": "Blocked drain", "large": false, "rate": 0.9, "points": 25, "par": 150.0, "warn": "Water is collecting beside runway %s. A drain may be blocked."},
	"frost": {"title": "Ice on the runway", "large": true, "rate": 1.0, "points": 40, "par": 420.0, "warn": "The ground has reached freezing point. Wet patches on runway %s may turn to ice."},
	"birds": {"title": "Birds at the runway", "large": false, "rate": 1.4, "points": 25, "par": 260.0, "warn": "Gulls are landing in the grass near runway %s."},
	"microburst": {"title": "Microburst", "large": true, "rate": 1.3, "points": 40, "par": 400.0, "warn": "A dark column of rain hangs near the final of runway %s. It can push aircraft down (microburst)."},
	"power_line": {"title": "Power line down", "large": true, "rate": 0.5, "points": 30, "par": 40.0, "warn": "Lightning is close to the %s power line. Be ready to switch to the other one."},
	"lights": {"title": "Lights half dark", "large": false, "rate": 0.4, "points": 20, "par": 90.0, "warn": "The approach lights of runway %s flicker."},
	"ils": {"title": "Landing beam lost", "large": true, "rate": 0.35, "points": 35, "par": 50.0, "warn": "The landing beam (ILS) of runway %s shows small errors. It has a second transmitter."},
	"debris": {"title": "Debris on the runway", "large": false, "rate": 0.5, "points": 30, "par": 300.0, "warn": ""},
	"fire_engine": {"title": "Fire engine out of service", "large": false, "rate": 0.25, "points": 0, "par": 0.0, "warn": "One of the fire engines does not start well this morning."},
	"fuel_pump": {"title": "Fuel pump stopped", "large": false, "rate": 0.3, "points": 15, "par": 120.0, "warn": "Fuel pump A runs hot."},
	"fuel_spill": {"title": "Fuel spill", "large": true, "rate": 0.25, "points": 35, "par": 30.0, "warn": ""},
	"bags": {"title": "Baggage belt jammed", "large": false, "rate": 0.3, "points": 15, "par": 120.0, "warn": "Baggage belt %s squeaks."},
	"bridge": {"title": "Jet bridge stuck", "large": false, "rate": 0.3, "points": 15, "par": 120.0, "warn": ""},
	"wind_sensor": {"title": "Wind sensor stuck", "large": false, "rate": 0.3, "points": 15, "par": 120.0, "warn": ""},
	"vis_sensor": {"title": "Visibility sensor dirty", "large": false, "rate": 0.4, "points": 15, "par": 120.0, "warn": ""},
	"radar_head": {"title": "Radar head stopped", "large": true, "rate": 0.12, "points": 20, "par": 120.0, "warn": "The big radar antenna turns unevenly."},
	"drone": {"title": "Drone near the airport", "large": true, "rate": 0.2, "points": 0, "par": 0.0, "warn": "A driver on the ring road has seen somebody with a remote control near runway %s."},
}
const HOW := {
	"microburst": "Microburst near runway %s: aircraft there can lose 30 knots. Stop takeoffs, or use the other runway.",
	"frost": "Runway %s is icy. Braking is poor until the snow team has treated it.",
	"fuel_spill": "Fuel is running out at stand %s. Press the fuel stop at the airfield desk.",
}
## in a busy shift the first often brings the second
const PAIR_OF := {"power_line": ["ils", "lights", "wind_sensor"], "microburst": ["debris", "power_line"], "drain": ["birds", "lights"], "frost": ["bridge", "fire_engine"], "fire_engine": ["fuel_spill"], "birds": ["debris"], "ils": ["vis_sensor"], "radar_head": ["wind_sensor"]}
const GRACE := 300.0                     ## a quiet start
const PAUSE_LARGE := 720.0
const PAUSE_SMALL := 330.0
const BUSY := 1.1                        ## difficulty from which two may touch each other

var sys: AirportSystems
var rng := RandomNumberGenerator.new()
var enabled := false
var difficulty := 1.0                    ## 0 never, 1 normal, 2 a bad day. config.airfield_trouble overrules
var worn := {}                           ## career: kind -> 0..1, how neglected the equipment is
var running: Array = []
var history: Array = []
var _calm := 0.0
var _calm_large := 0.0
var _linked := {}                        ## {kind, t}
var _debris_t := -999.0

func _init(s: AirportSystems) -> void: sys = s

func reset(c := {}) -> void:
	running.clear(); history.clear(); _linked = {}; _calm = GRACE; _calm_large = GRACE + 120.0; worn = {}
	rng.seed = hash("airfield trouble") + int(c.get("seed", 1)); difficulty = float(c.get("airfield_trouble", 0.5 + 0.9 * float(c.get("traffic", 0.5))))
	enabled = sys.hazards and not c.get("empty", false) and difficulty > 0.0
	_career()

## Equipment the owner has neglected fails more often, and starts the shift worse. Company is an autoload that may not exist.
func _career() -> void:
	var co: Node = sys.get_node_or_null("/root/Company") if sys.is_inside_tree() else null
	if co == null or not co.get("active"): return
	var e: Dictionary = co.effects; var f := sys.f
	worn = {"ils": clampf(float(e.get("ils_wobble", 0.0)) * 1.5, 0.0, 1.0), "lights": clampf(float(e.get("lights_out", 0.0)) * 2.5, 0.0, 1.0), "wind_sensor": clampf(float(e.get("wind_error_deg", 0.0)) / 30.0, 0.0, 1.0)}
	for c in f.lamps: f.lamps[c] = minf(f.lamps[c], 1.0 - float(e.get("lights_out", 0.0)))
	if e.get("wind_frozen", false): f.break_part("wind_" + str(Sim.rwy_config.arr[0]))

# ------------------------------------------------------------------ starting
func large_running() -> bool: return running.any(func(x): return x.large)
func get_running(kind: String) -> Dictionary:
	for x in running: if x.kind == kind: return x
	return {}

func trigger(kind: String, opts := {}) -> bool:
	if not KINDS.has(kind): return false
	var x := get_running(kind)
	if not x.is_empty():
		if x.phase != "warning": return false
		_begin(x); return true
	x = _new(kind, opts); running.append(x); _begin(x); return true

func warn(kind: String, seconds := 60.0, opts := {}) -> bool:
	if not KINDS.has(kind) or not get_running(kind).is_empty(): return false
	var x := _new(kind, opts); x.phase = "warning"; x.left = seconds; running.append(x)
	var w: String = KINDS[kind].warn
	if w == "": x.left = 1.0
	else: sys.say_to_player(w % x.at if "%s" in w else w, "info"); sys.note("met" if kind in ["frost", "microburst"] else "ops", w % x.at if "%s" in w else w)
	return true

func _new(kind: String, o: Dictionary) -> Dictionary:
	var arr: String = Sim.rwy_config.arr[0] if not Sim.rwy_config.arr.is_empty() else "27R"; var dep: String = Sim.rwy_config.dep[0] if not Sim.rwy_config.dep.is_empty() else "27L"
	var rw: String = o.get("end", arr if rng.randf() < 0.6 else dep); if kind in ["ils", "microburst", "vis_sensor", "drone"]: rw = o.get("end", arr)
	var pair: String = o.get("pair", AirportField.SIDE[rw]); var x := {"kind": kind, "title": KINDS[kind].title, "large": KINDS[kind].large, "t": 0.0, "t0": Sim.time, "phase": "on", "left": 0.0, "pair": pair, "end": rw, "at": rw, "id": "", "third": rng.randi() % 3, "seen": false}
	match kind:
		"drain": x.id = "drain_%s_%d" % [pair, x.third]
		"power_line": x.id = "feed_" + sys.f.grid; x.at = sys.f.grid
		"lights": x.id = "reg_als_%s/%s" % [arr if o.is_empty() else rw, "A" if rng.randf() < 0.5 else "B"]; x.at = arr if o.is_empty() else rw
		"ils": x.id = "%s_%s_%d" % ["loc" if rng.randf() < 0.6 else "gp", rw, sys.f.ils[rw].tx]
		"fire_engine": x.id = "truck_%d" % (1 + rng.randi() % 3)
		"fuel_pump": x.id = "pump_A"
		"bags": x.at = str(1 + rng.randi() % 3); x.id = "belt_" + x.at
		"bridge", "fuel_spill": x.at = o.get("stand", _stand(kind == "fuel_spill")); x.id = "bridge_" + x.at if kind == "bridge" else ""
		"wind_sensor": x.id = "wind_" + rw
		"vis_sensor": x.id = "rvr_%s_%d" % [pair, AirportField.order(rw)[0]]
		"radar_head": x.id = "radar"
	if o.has("id"): x.id = o.id
	return x

func _stand(fuelling: bool) -> String:
	if fuelling: for v in Sim.vehicles: if v is Dictionary and v.kind == "fuel" and v.state == "service": var a: Aircraft = Sim.by_id(v.ac_id); if a != null and a.stand != "": return a.stand
	var l: Array = Airport.stands.keys().filter(func(id): return Airport.stands[id].kind != "ga" and Airport.stands[id].kind != "remote"); return str(l[rng.randi() % l.size()]) if not l.is_empty() else "12"

func _begin(x: Dictionary) -> void:
	var f := sys.f; x.phase = "on"; x.t = 0.0; var z: float = Airport.PAIRS[x.pair].z
	if x.large: _calm_large = PAUSE_LARGE / maxf(difficulty, 0.4)
	_calm = PAUSE_SMALL / maxf(difficulty, 0.4)
	match x.kind:
		"frost": for s in f.surface[x.pair]: if s.chem < 0.25: s.ice = maxf(s.ice, rng.randf_range(0.25, 0.6)); s.temp = minf(s.temp, -1.0)      # what is treated does not freeze
		"birds": f.flocks.append({"id": f._next, "pos": Vector2(rng.randf_range(-900.0, 1100.0), z + rng.randf_range(-70.0, 70.0)), "n": rng.randi_range(35, 60), "kind": "gulls", "away": false, "t": 0.0}); f._next += 1; f.changed.emit("birds")
		"microburst": var e := AirportField.end_pos(x.end); f.start_burst(e + Vector2(signf(e.x) * rng.randf_range(200.0, 900.0), rng.randf_range(-200.0, 200.0)), rng.randf_range(26.0, 34.0))
		"debris": f.drop_debris(x.pair, -1.0, ["a piece of tire", "a metal strip", "a wheel cover"][rng.randi() % 3])
		"fuel_spill": f._note("fuel", "Fuel spill at stand %s" % x.at); f.line.emit("fuel", "Fuel is running out at stand %s! Press the fuel stop." % x.at, true)
		"drone": var e2 := AirportField.end_pos(x.end); f.start_drone(e2 + Vector2(signf(e2.x) * rng.randf_range(500.0, 2200.0), -300.0 if x.pair == AirportField.PAIRS[0] else 260.0))
		_: f.break_part(x.id)
	if HOW.has(x.kind) and (x.kind != "frost" or f.worst(x.pair) <= 2): sys.say_to_player(HOW[x.kind] % x.at, "warn")
	started.emit(x.kind)
	if difficulty >= BUSY and _linked.is_empty() and PAIR_OF.has(x.kind) and rng.randf() < 0.55 * minf(difficulty, 1.6):
		var l: Array = PAIR_OF[x.kind].filter(func(k): return get_running(k).is_empty()); if not l.is_empty(): _linked = {"kind": l[rng.randi() % l.size()], "t": rng.randf_range(60.0, 150.0), "pair": x.pair}

# ------------------------------------------------------------------ once a simulated second
func second() -> void:
	_calm = maxf(0.0, _calm - 1.0); _calm_large = maxf(0.0, _calm_large - 1.0)
	for x in running.duplicate():
		x.t += 1.0
		if x.phase == "warning":
			x.left -= 1.0
			if x.left <= 0.0: _begin(x)
		else: _run(x)
	if not enabled: return
	if not _linked.is_empty():
		_linked.t -= 1.0
		if _linked.t <= 0.0: var k: String = _linked.kind; _linked = {}; if _cause(k) > 0.0 or k in ["ils", "lights", "wind_sensor", "vis_sensor", "bridge", "fire_engine", "debris"]: warn(k, rng.randf_range(35.0, 60.0))
	if _calm > 0.0 or not _free(): return
	for k in KINDS:
		if KINDS[k].large and (_calm_large > 0.0 or large_running()) or not get_running(k).is_empty() or history.any(func(h): return h.kind == k and Sim.time - h.t < 1800.0): continue
		var c := _cause(k) * float(KINDS[k].rate) * difficulty * (1.0 + 3.0 * float(worn.get(k, 0.0)))
		if c > 0.0 and rng.randf() < c / 3600.0: warn(k, rng.randf_range(45.0, 90.0)); _calm = 60.0; return

## Room for another one? In an easy shift nothing starts while something else is going on, inside the tower or in the air.
func _free() -> bool:
	var most := 1 if difficulty < BUSY else 2
	if running.size() >= most: return false
	var sy: Variant = Game.main.mods.get("systems") if Game.main != null and is_instance_valid(Game.main) and "mods" in Game.main else null
	var other: int = int(sy != null and sy.get("trouble") != null and sy.trouble.large_running()) + int(Sim.events != null and not Sim.events.current.is_empty())
	return other + running.size() < most

## 0 = there is no reason for it now, 1 = a normal reason, more = a strong one.
func _cause(k: String) -> float:
	var f := sys.f; var cold := f.temp_c <= 1.0; var gale := f.wind_kt > 20.0; var dawn := minf(absf(f.hour - Almanac.sunrise(Sim.day_no)), absf(f.hour - Almanac.sunset(Sim.day_no))) < 1.6; var night := f.hour > 21.0 or f.hour < 6.0
	match k:
		"drain": return 2.0 if f.rain > 0.6 else (1.0 if f.rain > 0.3 else 0.0)
		"frost": return (1.6 if night or f.hour < 8.0 else 0.6) if f.temp_c <= 0.0 and (f.temp_c - f.dew_c < 2.5 or f.surface[AirportField.PAIRS[0]][1].water > 0.05) and f.snow < 0.5 else 0.0
		"birds": return 1.6 if dawn and not f.thunder else (0.5 if f.rain > 0.0 and f.rain < 0.3 else 0.0)
		"microburst": return 1.5 if f.thunder else 0.0
		"power_line": return 0.0                                             # only lightning does that, see on_thunder()
		"lights": return 0.6 + 1.0 * float(f.rain > 0.4) + 0.8 * float(cold)
		"ils": return 0.5 + 0.8 * float(f.thunder)
		"debris": return 0.0 if Sim.aircraft.filter(func(a): return a.phase == Aircraft.Phase.TAKEOFF_ROLL).is_empty() else 6.0
		"fire_engine": return 1.4 if cold else 0.5
		"fuel_pump": return 1.0 if f.fuelling > 2 else 0.3
		"fuel_spill": return 1.0 if f.fuelling > 0 else 0.0
		"bags", "bridge": return 1.3 if cold else 0.7
		"wind_sensor": return 1.8 if cold or gale else 0.3
		"vis_sensor": return 1.6 if f.rvr_ft < 6000.0 or f.rain > 0.3 or f.snow > 0.0 else 0.0
		"radar_head": return 1.5 if gale or f.thunder else 0.5
		"drone": return 1.0 if not night and f.rain <= 0.0 and f.snow <= 0.0 and f.vis_sm > 5.0 and f.wind_kt < 18.0 else 0.0
	return 0.0

## Lightning. One that strikes near the airport may take the line that feeds it.
func on_thunder(at: Vector3) -> void:
	if not enabled or _calm_large > 0.0 or large_running() or not _free() or Vector2(at.x, at.z).length() > 9000.0 or not get_running("power_line").is_empty(): return
	if rng.randf() < 0.10 * difficulty: warn("power_line", rng.randf_range(30.0, 60.0))

# ------------------------------------------------------------------ how it goes on
func _run(x: Dictionary) -> void:
	var f := sys.f; var ok := false; var over := false
	match x.kind:
		"power_line": ok = f.has_power(); over = not f.faults.has(x.id)
		"ils": ok = f.ils_ok(x.end) or not Sim.rwy_config.arr.has(x.end); over = not f.faults.has(x.id)
		"microburst":
			if not Sim.rwy_config.arr.has(x.end) or Sim.aircraft.any(func(a): return a.phase == Aircraft.Phase.FINAL and AirportField.SIDE.get(a.approach_runway, "") == x.pair or a.phase == Aircraft.Phase.HOLD_SHORT and AirportField.SIDE.get(a.assigned_runway, "") == x.pair): x.wanted = true
			over = f.burst.is_empty(); ok = over and x.has("wanted") and sys.points.last_use.get(x.pair, -999.0) < Sim.time - x.t + 45.0      # waiting is all one can do: somebody wanted that runway and nobody used it
		"drone": over = f.drone.is_empty()
		"frost": ok = f.surface[x.pair].all(func(s): return s.ice <= 0.15); over = ok
		"birds": ok = f.strike_risk(x.pair) < 0.06; over = ok
		"debris":
			ok = not f.debris.has(x.pair); over = ok
			if not ok and x.t > 25.0 and not f.debris[x.pair].known: f.debris[x.pair].known = true; f.line.emit("ops", "A crew has seen %s on runway %s." % [f.debris[x.pair].text, x.pair], true)
		"fuel_spill":
			if not x.has("shut") and (f.fuel_stop or x.t > 45.0):
				x.shut = x.t
				if not f.fuel_stop: sys.staff._do(f.set_fuel_stop.bind(true)); f.call_fire(2); x.big = true; f.line.emit("fire", "The spill at stand %s was large. Two engines are washing it away, fire cover is lower." % x.at, true)
			if x.has("shut") and x.t - x.shut > (240.0 if x.has("big") else 100.0):
				if x.has("big"): f.fire_return(6000.0)
				if f.fuel_stop: sys.staff._do(f.set_fuel_stop.bind(false))
				f.line.emit("fuel", "The spill at stand %s is clean." % x.at, false); over = true
			if x.has("shut") and not x.has("big"): ok = true
		_: ok = not f.faults.has(x.id); over = ok
	if ok and not x.seen:
		x.seen = true; x.solved_t = x.t; var pts := _pay(x); solved.emit(x.kind, x.t, pts)
	if over: running.erase(x); var how := ("solved" if x.get("mine", false) else "staff") if x.seen else "passed"; history.append({"kind": x.kind, "t": Sim.time, "how": how, "seconds": x.t}); ended.emit(x.kind, how)

## Points only when the player did it: an order at the airfield desk, or a team let on in time by the player's Tower.
func _pay(x: Dictionary) -> int:
	var k: Dictionary = KINDS[x.kind]; var st := sys.staff; var since: float = x.t0; var did := false
	match x.kind:
		"power_line": did = st.by_player("grid", since)
		"ils": did = st.by_player("tx", since) or sys.tower_is_player() and not Sim.rwy_config.arr.has(x.end)
		"microburst": did = sys.tower_is_player()
		"fuel_spill": did = st.by_player("fuel_stop", since)
		"frost": did = st.by_player("deice", since) or st.by_player("plough", since)
		"birds": did = st.by_player("birds", since)
		"debris": did = st.by_player("debris", since) or st.by_player("inspect", since)
		_: did = st.by_player("repair", since, x.id) or st.by_player("drain", since, x.id)
	x.mine = did
	if not did or k.points <= 0: return 0
	var slow: float = k.par + (AirportField.FAULTS[x.id.get_slice("_", 0)][2] if x.id != "" and not x.kind in ["power_line", "ils"] else 0.0)
	var pts := maxi(5, roundi(k.points * clampf(1.0 - (x.t - slow) / (slow * 3.0), 0.0, 1.0) / 5.0) * 5); sys.points.add(pts, "%s dealt with" % x.title, null, x.large); return pts
