class_name SysAirfield
extends RefCounted
## Electricity for the runway, approach and taxiway lights. The brightness the controller has chosen stays where it is in Game.lighting;
## this only holds back the light itself, and lets it return in groups, warming up like real lamps on a regulator.
## Others can read Game.lighting.power: {circuit: 0..1 now}, circuits as in Building.airfield_light plus "apron".

const KEYS := ["09R/27L", "09L/27R", "als", "twy", "apron", "beacon"]
const WAIT := {"09R/27L": 0.0, "09L/27R": 0.9, "als": 1.9, "twy": 2.8, "apron": 3.6, "beacon": 0.4}     ## s after the power is back
const WARM := {"09R/27L": 1.6, "09L/27R": 1.6, "als": 1.8, "twy": 2.0, "apron": 14.0, "beacon": 0.8}     ## s to full brightness; floodlights take their time

var sys: TowerSystems
var k := {}                              ## circuit -> 0..1 now
var _wait := {}
var _live := {}
var _held := false
var _of := PackedInt32Array()            ## AfLights circuit -> index in KEYS, -1 = not ours
var _flood := -1.0
var row := PackedFloat32Array()          ## AfLights circuit -> 0..1: how far this row has come on since its regulator was switched on
var _spin := 1.0

const ROW_WAIT := {AfLights.TWY_CL: 1.6, AfLights.GUARD: 0.5}      ## s after its regulator; the others follow below

func _init(s: TowerSystems) -> void:
	sys = s; _of.resize(24); _of.fill(-1); row.resize(24); row.fill(1.0)
	_of[AfLights.RWY_S] = 0; _of[AfLights.RWY_N] = 1; _of[AfLights.APRON] = 4
	for c in [AfLights.TWY_EDGE, AfLights.TWY_CL, AfLights.STOPBAR, AfLights.GUARD]: _of[c] = 3
	for c in [AfLights.OBSTRUCTION, AfLights.BEACON]: _of[c] = 5
	for i in 4: _of[AfLights.ALS_27L + i] = 2; _of[AfLights.SEQ_27L + i] = 2; _of[AfLights.PAPI_27L + i] = 0 if AfLights.ENDS[i] in ["27L", "09R"] else 1

static func night() -> float:
	if Game.world != null and Game.world.get("night") != null: return Game.world.night
	return Almanac.dark(Sim.day_no, Sim.hour)

func _field() -> Node:
	var m: Variant = Game.main.get("mods") if Game.main != null else null
	var f: Variant = m.get("airfield") if m is Dictionary else null
	return f if is_instance_valid(f) and f.get("lights") != null else null

func reset() -> void:
	for c in KEYS: k[c] = 1.0; _wait[c] = 0.0; _live[c] = true
	row.fill(1.0)
	if sys.startup != null and sys.startup.quiet():        # a dark airport
		row.fill(0.0)
		for c in KEYS: k[c] = 0.0; _live[c] = false
		_push(); _dim(); return
	_push(); release()

func has_power(c: String) -> bool:
	if c == "apron": return sys.b.live("outside")
	return sys.b.airfield_light(c) and (c != "beacon" or sys.startup == null or sys.startup.obstruction)

## The regulator on the station console that feeds this row of lamps, "" = none
static var _regulators := PackedStringArray()
static func regulator(i: int) -> String:
	if _regulators.is_empty(): for k in 24: _regulators.append(_regulator(k))
	return _regulators[i]
static func _regulator(i: int) -> String:
	if i == AfLights.RWY_N or i == AfLights.RWY_S: return "rwy_n" if i == AfLights.RWY_N else "rwy_s"
	if i in [AfLights.TWY_EDGE, AfLights.TWY_CL]: return "twy"
	if i in [AfLights.STOPBAR, AfLights.GUARD]: return "stop"
	for g in [[AfLights.ALS_27L, "als_"], [AfLights.SEQ_27L, "als_"], [AfLights.PAPI_27L, "rwy_"]]:
		if i >= g[0] and i < g[0] + 4: return g[1] + ("s" if AfLights.ENDS[i - g[0]] in ["27L", "09R"] else "n")
	return ""

## s between the switch and this row: the runway itself, then the approach, the running flashes, the glide angle lights
static func row_wait(i: int) -> float:
	if ROW_WAIT.has(i): return ROW_WAIT[i]
	return 1.2 if i >= AfLights.SEQ_27L and i < AfLights.SEQ_27L + 4 else 0.9 if i >= AfLights.PAPI_27L and i < AfLights.PAPI_27L + 4 else 0.0

func _rows(delta: float) -> bool:
	if row.count(1.0) == 24 and not _by_hand(): return false           # every group has been on for long
	var moved := false
	for i in 24:
		var r := regulator(i)
		if r == "": row[i] = 1.0; continue
		var goal := 1.0 if sys.startup.reg_on(r) and sys.startup.since[r] >= row_wait(i) else 0.0
		if row[i] != goal: row[i] = move_toward(row[i], goal, delta / (1.5 if goal > row[i] else 0.25)); moved = true
	return moved

func _by_hand() -> bool: return sys.startup.regs.values().any(func(v): return int(v) != Startup.TOWER)

func refresh() -> void:
	for c in KEYS:
		var on := has_power(c)
		if on and not _live[c]: _wait[c] = WAIT[c]
		_live[c] = on

func tick(delta: float) -> void:
	var moved := false; var all := true; var dim := 0.35 + 0.65 * sys.volts
	for c in KEYS:
		var goal := 0.0
		if _live[c]:
			if _wait[c] > 0.0: _wait[c] -= delta
			else: goal = dim
		var was: float = k[c]
		if absf(was - goal) > 0.0005: k[c] = move_toward(was, goal, delta / (WARM[c] if goal > was else 0.22)); moved = true
		if k[c] < 0.9995: all = false
	if sys.startup != null:
		if _rows(delta): moved = true
		if _by_hand() or row.count(1.0) < 24: all = false
		var f := _field(); _spin = clampf(sys.startup.rpm / Startup.RPM, 0.0, 1.0)
		if f != null and _spin < 0.999: f.buildings.dish.rotate_y(delta * TAU / 4.8 * (1.0 - _spin))      # airfield.gd turns it at full speed
	if moved: _push()
	if not all: _dim()
	elif _held: release()

## The controller's panel and anybody else can see how much of the chosen brightness arrives.
func _push() -> void:
	var p := k.duplicate()
	if sys.startup != null:
		p["09R/27L"] *= row[AfLights.RWY_S]; p["09L/27R"] *= row[AfLights.RWY_N]; p["twy"] *= row[AfLights.TWY_EDGE]
		p["als"] *= 0.5 * (row[AfLights.ALS_27L] + row[AfLights.ALS_27L + 2])
	Game.lighting["power"] = p

func seen(c: String) -> float: return k[c] * k[c] * (3.0 - 2.0 * k[c])          # a filament glows late and then quickly

func _dim() -> void:
	var f := _field(); if f == null: return
	var out: PackedFloat32Array = f.lights.level.duplicate()
	for i in 24:
		if _of[i] < 0: continue
		var r := regulator(i) if sys.startup != null else ""
		if r != "":
			var by_hand: int = sys.startup.reg_step(r)      # LOCAL: this board decides, not the light desk
			if by_hand > 0 and (out[i] > 0.0 or not (i >= AfLights.ALS_27L and i < AfLights.SEQ_27L + 4) or _active(i)): out[i] = AfLights.STEP[by_hand]
			out[i] *= row[i] * row[i] * (3.0 - 2.0 * row[i])
		out[i] *= seen(KEYS[_of[i]])
	f.lights.mat.set_shader_parameter("level", out); _held = true
	var fl: float = out[AfLights.APRON]
	if absf(fl - _flood) > 0.01: _flood = fl; f.buildings.set_floods(fl, Settings.quality())

static func _active(i: int) -> bool:
	for g in [AfLights.ALS_27L, AfLights.SEQ_27L, AfLights.PAPI_27L]:
		if i >= g and i < g + 4: return AfLights.ENDS[i - g].begins_with("27") == (Sim.rwy_config.get("flow", "WEST") == "WEST")
	return true

func release() -> void:
	if not _held: return
	_held = false; _flood = -1.0; var f := _field()
	if f != null: f.lights.mat.set_shader_parameter("level", f.lights.level); f.buildings.set_floods(f.lights.level[AfLights.APRON], Settings.quality())
