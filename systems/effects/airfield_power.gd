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

func _init(s: TowerSystems) -> void:
	sys = s; _of.resize(24); _of.fill(-1)
	_of[AfLights.RWY_S] = 0; _of[AfLights.RWY_N] = 1; _of[AfLights.APRON] = 4
	for c in [AfLights.TWY_EDGE, AfLights.TWY_CL, AfLights.STOPBAR, AfLights.GUARD]: _of[c] = 3
	for c in [AfLights.OBSTRUCTION, AfLights.BEACON]: _of[c] = 5
	for i in 4: _of[AfLights.ALS_27L + i] = 2; _of[AfLights.SEQ_27L + i] = 2; _of[AfLights.PAPI_27L + i] = 0 if AfLights.ENDS[i] in ["27L", "09R"] else 1

static func night() -> float:
	if Game.world != null and Game.world.get("night") != null: return Game.world.night
	return clampf((absf(Sim.hour - 13.0) - 6.0) / 1.0, 0.0, 1.0)

func _field() -> Node:
	var m: Variant = Game.main.get("mods") if Game.main != null else null
	var f: Variant = m.get("airfield") if m is Dictionary else null
	return f if is_instance_valid(f) and f.get("lights") != null else null

func reset() -> void:
	for c in KEYS: k[c] = 1.0; _wait[c] = 0.0; _live[c] = true
	_push(); release()

func has_power(c: String) -> bool: return sys.b.live("outside") if c == "apron" else sys.b.airfield_light(c)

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
	if moved: _push()
	if not all: _dim()
	elif _held: release()

## The controller's panel and anybody else can see how much of the chosen brightness arrives.
func _push() -> void: Game.lighting["power"] = k.duplicate()

func seen(c: String) -> float: return k[c] * k[c] * (3.0 - 2.0 * k[c])          # a filament glows late and then quickly

func _dim() -> void:
	var f := _field(); if f == null: return
	var out: PackedFloat32Array = f.lights.level.duplicate()
	for i in 24:
		if _of[i] >= 0: out[i] *= seen(KEYS[_of[i]])
	f.lights.mat.set_shader_parameter("level", out); _held = true
	var fl: float = out[AfLights.APRON]
	if absf(fl - _flood) > 0.01: _flood = fl; f.buildings.set_floods(fl, Settings.quality())

func release() -> void:
	if not _held: return
	_held = false; _flood = -1.0; var f := _field()
	if f != null: f.lights.mat.set_shader_parameter("level", f.lights.level); f.buildings.set_floods(f.lights.level[AfLights.APRON], Settings.quality())
