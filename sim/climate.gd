class_name Climate
extends RefCounted
## Weather with causes: an endless chain of systems that cross the bay one after another, planned about 60 clock hours ahead from a seed.
##   high (clear, fog at dawn, fair clouds, sea breeze) -> approach (high cloud, halo, falling pressure) -> warm_rain -> warm_sector (mild, damp) -> cold_front -> showers -> high ...
##   and now and then: grey (a lazy day), coastal (a low out at sea: easterly gale with rain or snow), sea_fog (spring, summer), heat (summer, thunder in the afternoon)
## at(h) says everything about the weather at one moment and is a pure function of the plan: sun, wind, moisture and rain are worked out together, so they cannot contradict each other.
## Time is in clock hours since 1970 ("abs hour": day * 24 + hour, see sim/almanac.gd). Nothing here knows the game: sim/weather.gd carries it into Sim.wx.
## Two changes of the runway direction are never closer than MIN_TURN clock hours: 27 real minutes when the clock runs 8 times as fast.

const AHEAD := 60.0
const KEEP := 30.0
const MIN_TURN := 3.6
const FIELDS := ["p", "dir", "kt", "g", "t", "dd", "low", "cu", "hi", "base", "r", "fog", "haze"]
## p pressure inHg, dir / kt wind of the system, g gustiness 0..1, t warmer (+) or colder than the season, dd how dry the air is (degrees between its mean temperature and its dew point),
## low closed cloud 0..1 with its base in ft, cu heaped cloud by day 0..1, hi high thin cloud 0..1, r steady rain 0..1, fog fog from the sea 0..1, haze 0..1
const BREEZE_FROM := 66.0                ## the bay lies north and east
const LAND_FROM := 238.0
const NAMES := {"high": "High pressure", "approach": "A warm front is coming", "warm_rain": "Rain of the warm front", "warm_sector": "Mild, damp air", "cold_front": "Cold front", "showers": "Showers in clean air", "grey": "A grey, quiet day", "coastal": "A low out at sea", "sea_fog": "Fog from the sea", "heat": "Hot summer air"}

var seed_ := 1
var systems: Array = []                  ## [{i, kind, t0, t1, keys: [{h, <FIELDS>}], cells: [[h, off nm, radius nm, strength, thunder 0/1, kt, from, kind]], eps, holds, mark}]
var _mark := {}                          ## what the next system is made from: {i, kind, h, key, flow, flip, hold, snow, force}
var _days := {}
var _busy := false

# ================================================================== beginning, saving
## begin: "" or "auto" (as it comes), clear, fair, overcast, rain, fog, storm, snow, or the name of a system.
func start(new_seed: int, now: float, begin := "") -> void:
	seed_ = new_seed; systems = []; _days = {}
	var rng := _rng(-1); var kind := begin; var into := 0.0; var force := {}; var hour := fposmod(now, 24.0); var rise := Almanac.sunrise(floorf(now / 24.0))
	match begin:
		"", "auto": kind = ["high", "approach", "warm_sector", "showers", "grey", "high"][rng.randi() % 6]; into = rng.randf_range(1.0, 6.0)
		"clear": kind = "high"; into = rng.randf_range(3.0, 8.0); force = {"cu": 0.12, "hi": 0.05, "dry": true}
		"fair": kind = "high"; into = rng.randf_range(3.0, 8.0); force = {"cu": 0.5, "dry": true}
		"overcast": kind = "grey"; into = rng.randf_range(2.0, 6.0)
		"rain": kind = "warm_rain"; into = 2.6
		"storm": kind = "cold_front"; into = 1.15; force = {"thunder": true}
		"snow": kind = "coastal"; into = 6.8; force = {"cold": true}
		"fog":
			if hour > rise - 6.0 and hour < rise + 1.5: kind = "high"; into = hour - rise + 16.0; force = {"dawn_fog": true}
			else: kind = "sea_fog"; into = 4.0
	if not NAMES.has(kind): kind = "high"
	var before: String = {"high": "showers", "approach": "high", "warm_rain": "approach", "warm_sector": "warm_rain", "cold_front": "warm_sector", "showers": "cold_front"}.get(kind, "high")
	_mark = {"i": 0, "kind": before, "h": snappedf(now - into, 0.001), "key": _typical(before, now), "flow": "", "flip": -1e9, "hold": [], "snow": 0.0, "force": force.merged({"kind": kind}, true)}
	if force.get("cold", false): _mark.snow = 35.0
	# something must have been there before: the pressure of three hours ago, the rain that made the runway wet
	var k: Dictionary = _mark.key.duplicate(); k.h = _mark.h - 40.0; var k2: Dictionary = _mark.key.duplicate(); k2.h = _mark.h
	systems = [{"i": -1, "kind": before, "t0": k.h, "t1": k2.h, "keys": [k, k2], "cells": [], "eps": 0.0, "holds": [], "mark": _mark.duplicate(true)}]
	ensure(now)

## Plans far enough ahead and forgets what is long over.
func ensure(now: float) -> void:
	plan_to(now + AHEAD)
	while systems.size() > 3 and systems[1].t1 < now - KEEP: systems.pop_front()
	for d in _days.keys(): if d < floorf(now / 24.0) - 3.0: _days.erase(d)

func plan_to(h: float) -> void:
	while _mark.h < h: _next()

## A small dictionary of plain numbers and words (safe as JSON): everything else grows out of it again.
func save() -> Dictionary:
	var s: Dictionary = systems[0] if systems[0].i >= 0 else systems[1]
	return {"v": 1, "seed": seed_, "mark": s.mark.duplicate(true)}

## Is this a plan that can go on at `now`? Files can be damaged or come from somebody else.
static func sound(d: Dictionary, now: float) -> bool:
	if not (d.get("mark") is Dictionary and (d.get("seed") is float or d.get("seed") is int)): return false
	var m: Dictionary = d.mark; var ok: bool = NAMES.has(str(m.get("kind"))) and m.get("key") is Dictionary and m.get("hold") is Array and m.hold.size() in [0, 3] and str(m.get("flow")) in ["", "EAST", "WEST"]
	for k in ["i", "h", "flip", "snow"]: ok = ok and (m.get(k) is float or m.get(k) is int) and is_finite(m[k])
	if ok: for k in FIELDS: ok = ok and (m.key.get(k) is float or m.key.get(k) is int) and is_finite(m.key[k])
	if ok and m.hold.size() == 3: ok = (m.hold[0] is float or m.hold[0] is int) and (m.hold[1] is float or m.hold[1] is int)
	return ok and m.h <= now and m.h > now - 24.0 * 40.0

func restore(d: Dictionary, now: float) -> void:
	seed_ = int(d.seed); systems = []; _days = {}; _mark = d.mark.duplicate(true); _mark.i = int(_mark.i)
	var k: Dictionary = _mark.key.duplicate(); k.h = _mark.h - 40.0; var k2: Dictionary = _mark.key.duplicate(); k2.h = _mark.h
	systems = [{"i": -1, "kind": _mark.kind, "t0": k.h, "t1": k2.h, "keys": [k, k2], "cells": [], "eps": 0.0, "holds": [], "mark": _mark.duplicate(true)}]
	ensure(now)

func _rng(i: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = hash("climate %d / %d" % [seed_, i]); return r

## The same number for the same question, -1..1, without a memory.
func _dice(what: String, n: int) -> float: return float(hash("%s %d %d" % [what, seed_, n]) % 20001) / 10000.0 - 1.0
## Slow, smooth noise, -1..1
func _wave(what: String, x: float) -> float:
	var i := floori(x); return lerpf(_dice(what, i), _dice(what, i + 1), smoothstep(0.0, 1.0, x - i))

# ================================================================== the plan
static func mean_temp(day: float) -> float: return 9.5 - 8.5 * cos((fposmod(day, 365.2422) - 25.0) / 365.2422 * TAU)
static func warm(day: float) -> float: return clampf((mean_temp(day) - 1.0) / 17.0, 0.0, 1.0)

func _typical(kind: String, h: float) -> Dictionary:
	var k := {"h": h, "p": 30.05, "dir": 300.0, "kt": 7.0, "g": 0.1, "t": -1.0, "dd": 5.0, "low": 0.1, "cu": 0.35, "hi": 0.2, "base": 4500.0, "r": 0.0, "fog": 0.0, "haze": 0.0}
	match kind:
		"approach": k.merge({"p": 29.92, "dir": 145.0, "kt": 12.0, "t": 0.5, "dd": 2.6, "low": 0.95, "cu": 0.0, "hi": 1.0, "base": 4000.0}, true)
		"warm_rain": k.merge({"p": 29.68, "dir": 200.0, "kt": 13.0, "t": 2.5, "dd": 1.0, "low": 1.0, "cu": 0.0, "base": 1100.0, "r": 0.1}, true)
		"warm_sector": k.merge({"p": 29.6, "dir": 228.0, "kt": 13.0, "t": 3.0, "dd": 1.2, "low": 0.92, "cu": 0.0, "base": 1400.0}, true)
		"cold_front", "showers": k.merge({"p": 29.85, "dir": 312.0, "kt": 13.0, "g": 0.4, "t": -2.5, "dd": 5.5, "low": 0.25, "cu": 0.6}, true)
	return k

func _choose(kind: String, h: float, rng: RandomNumberGenerator) -> String:
	var w := warm(h / 24.0); var month: int = Almanac.date(floori(h / 24.0)).month; var o := {}
	match kind:
		"approach": return "warm_rain"
		"warm_rain": return "warm_sector"
		"warm_sector": return "cold_front"
		"cold_front": return "showers"
		"showers": o = {"high": 1.0, "approach": 0.32}
		"grey", "sea_fog": o = {"high": 0.5, "approach": 0.5}
		"coastal": o = {"showers": 0.6, "high": 0.4}
		"heat": o = {"cold_front": 0.75, "high": 0.25}
		_: o = {"approach": 0.95, "grey": 0.22, "coastal": 0.10 + 0.32 * (1.0 - w), "heat": 0.75 * smoothstep(0.72, 0.95, w), "sea_fog": 0.28 if month in [4, 5, 6, 7] else 0.03}
	var sum := 0.0; for k in o: sum += o[k]
	var r := rng.randf() * sum
	for k in o:
		r -= o[k]
		if r <= 0.0: return k
	return o.keys()[0]

func _next() -> void:
	var m := _mark.duplicate(true); var rng := _rng(m.i); var h0: float = m.h; var force: Dictionary = m.get("force", {}); var w := warm(h0 / 24.0)
	var kind: String = force.get("kind", ""); if kind == "": kind = _choose(m.kind, h0, rng)
	var first: Dictionary = m.key.duplicate(); first.h = h0; var keys := [first]; var cells := []
	var add := func(dt: float, over: Dictionary) -> void:
		var k: Dictionary = keys[-1].duplicate(); k.merge(over, true); k.h = keys[-1].h + maxf(dt, 0.1); keys.append(k)
	var ang := func(goal: float, way := 0.0) -> float:            # the direction written so that the wind turns the short way, or the way that is asked for
		var from: float = keys[-1].dir; var turn := Units.turn(from, goal)
		if way > 0.0 and turn < 0.0: turn += 360.0
		if way < 0.0 and turn > 0.0: turn -= 360.0
		return from + turn
	var rr := func(a: float, b: float) -> float: return snappedf(rng.randf_range(a, b), 0.001)
	match kind:
		"high":
			var long: float = rr.call(15.0, 40.0); var top: float = rr.call(30.22, 30.46); var wet: float = rr.call(2.6, 6.2); var cu: float = force.get("cu", rr.call(0.2, 0.55)); var hi: float = force.get("hi", rr.call(0.05, 0.3))
			if force.has("dawn_fog"): wet = 2.6
			if force.has("dry"): wet = maxf(wet, 6.4)
			add.call(minf(6.0, long * 0.25), {"p": top - 0.12, "dir": ang.call(rr.call(318.0, 345.0)), "kt": rr.call(5.0, 8.0), "g": 0.1, "t": rr.call(-2.2, -0.5), "dd": wet + rr.call(0.6, 1.8), "low": rr.call(0.02, 0.08), "cu": cu, "hi": hi, "base": 4500.0, "r": 0.0, "fog": 0.0, "haze": 0.0})
			add.call(long * 0.3, {"p": top, "dir": ang.call(rr.call(345.0, 380.0)), "kt": rr.call(2.5, 3.8), "t": rr.call(-0.8, 0.8), "dd": wet, "g": 0.0})
			add.call(long * 0.25, {"p": top - 0.03, "dir": ang.call(rr.call(30.0, 75.0), 1.0), "kt": rr.call(2.4, 3.6), "t": rr.call(0.0, 1.5), "dd": wet - 0.3})
			add.call(maxf(3.0, h0 + long - keys[-1].h), {"p": top - 0.10, "dir": ang.call(rr.call(130.0, 160.0), 1.0), "kt": rr.call(4.0, 6.0), "dd": wet, "hi": minf(1.0, hi + 0.2)})
			if force.has("dawn_fog"): for k in keys: k.dd = 2.4; k.kt = minf(k.kt, 3.5); k.t = 0.0; k.low = minf(k.low, 0.06); k.r = 0.0
		"approach":
			var long: float = rr.call(7.5, 11.5); var fall: float = rr.call(0.24, 0.42); var p: float = keys[-1].p; var d: float = rr.call(128.0, 152.0); var top: float = rr.call(10.0, 15.0)
			add.call(long * 0.35, {"p": p - fall * 0.25, "dir": ang.call(d), "kt": lerpf(5.0, top, 0.45), "g": 0.1, "dd": 4.2, "low": 0.06, "cu": 0.12, "hi": 1.0, "fog": 0.0, "haze": 0.1})
			add.call(long * 0.25, {"p": p - fall * 0.55, "kt": lerpf(5.0, top, 0.75), "dd": 3.4, "low": 0.5, "cu": 0.0, "base": 11000.0})
			add.call(long * 0.25, {"p": p - fall * 0.82, "kt": top, "dd": 2.6, "low": 0.95, "base": 7000.0, "t": rr.call(-0.5, 0.8)})
			add.call(long * 0.15, {"p": p - fall, "low": 1.0, "base": 4200.0, "dd": 1.8, "r": 0.1, "g": 0.25})
		"warm_rain":
			var long: float = rr.call(5.0, 9.5); var p: float = keys[-1].p; var much: float = rr.call(0.32, 0.62); var kt: float = rr.call(12.0, 17.0)
			add.call(long * 0.2, {"p": p - 0.06, "r": much * 0.8, "base": 2200.0, "dd": 1.2, "kt": kt, "g": 0.35, "low": 1.0, "hi": 0.6, "cu": 0.0})
			add.call(long * 0.4, {"p": p - 0.17, "r": much, "base": rr.call(900.0, 1500.0), "dd": 0.9, "dir": ang.call(rr.call(150.0, 172.0)), "t": rr.call(0.6, 1.6)})
			add.call(long * 0.25, {"p": p - 0.23, "r": much * 0.7, "dir": ang.call(188.0, 1.0), "kt": kt - 3.0, "base": rr.call(700.0, 1100.0), "t": rr.call(1.6, 2.6)})
			add.call(long * 0.15, {"p": p - 0.24, "r": 0.06, "dir": ang.call(212.0, 1.0), "kt": kt - 4.0, "g": 0.1, "t": rr.call(2.4, 3.6)})
			for i in range(-2, 3): cells.append([h0 + long * 0.35, i * 17.0, 13.0, 0.42 + 0.35 * much, 0, 11.0, 235.0, "wide"])
			for i in range(-2, 3): cells.append([h0 + long * 0.75, i * 17.0 + 8.0, 12.0, 0.4 + 0.3 * much, 0, 11.0, 235.0, "wide"])
		"warm_sector":
			var long: float = rr.call(5.0, 13.0); var p: float = keys[-1].p; var t: float = rr.call(2.4, 4.4); var d: float = rr.call(218.0, 242.0); var open: float = rr.call(0.78, 0.98)
			add.call(minf(2.5, long * 0.3), {"p": p - 0.01, "dir": ang.call(d), "kt": rr.call(9.0, 13.0), "g": 0.15, "t": t, "dd": rr.call(0.9, 1.6), "low": 0.96, "cu": 0.0, "hi": 0.35, "base": rr.call(900.0, 1500.0), "r": 0.03, "haze": 0.2})
			add.call(long * 0.35, {"low": open, "base": rr.call(1300.0, 2200.0), "r": rr.call(0.0, 0.10), "cu": 0.2})
			add.call(maxf(1.0, h0 + long - keys[-1].h), {"p": p - 0.09, "dir": ang.call(d - 4.0), "kt": rr.call(12.0, 16.0), "g": 0.35, "low": 0.95, "base": 2400.0, "r": 0.0, "cu": 0.25})
		"cold_front":
			var pass_: float = h0 + rr.call(1.3, 1.7); var p: float = keys[-1].p; var t: float = keys[-1].t; var kt: float = rr.call(16.0, 22.0); var thunder: bool = rng.randf() < lerpf(0.12, 0.92, w) or force.has("thunder"); var d: float = rr.call(298.0, 322.0); var hot: bool = m.kind == "heat"
			add.call(pass_ - 0.55 - h0, {"p": p - 0.05, "kt": kt * 0.72, "g": 0.4, "low": 1.0, "base": 2600.0, "dd": 1.8 if not hot else 5.0, "r": 0.0, "cu": 0.0, "haze": 0.1, "hi": 0.5, "dir": ang.call(222.0)})
			add.call(0.55, {"p": p - 0.05, "kt": kt, "g": 0.85, "base": 1700.0, "dir": ang.call(238.0, 1.0)})
			add.call(0.45, {"p": p + 0.05, "dir": ang.call(d, 1.0), "g": 0.8, "t": lerpf(t, -2.0, 0.6), "dd": 2.2 if not hot else 5.0, "base": 2000.0})
			add.call(1.3, {"p": p + 0.15, "kt": kt * 0.82, "g": 0.5, "t": rr.call(-3.2, -1.6), "dd": 4.6, "low": 0.45, "cu": 0.4, "hi": 0.15, "base": 3600.0, "haze": 0.0})
			for i in range(-4, 5): cells.append([snappedf(pass_ + 0.12 + rr.call(-0.12, 0.12) * minf(1.0, absf(i)), 0.001), i * 8.0 + rr.call(-1.5, 1.5) * signf(i), rr.call(5.6, 7.4), rr.call(0.72, 1.0), int(thunder and (i == 0 or rng.randf() < 0.6)), 12.0, 286.0, "front"])
		"showers":
			var long: float = rr.call(8.0, 16.0); var p: float = keys[-1].p; var d: float = rr.call(296.0, 324.0); var goal := maxf(p + 0.2, 30.02)
			add.call(long * 0.3, {"p": lerpf(p, goal, 0.4), "dir": ang.call(d), "kt": rr.call(12.0, 16.0), "g": 0.5, "t": rr.call(-3.6, -1.8), "dd": rr.call(5.0, 6.8), "low": 0.24, "cu": 0.62, "hi": 0.12, "base": 3800.0, "r": 0.0, "haze": 0.0})
			add.call(long * 0.4, {"p": lerpf(p, goal, 0.8), "kt": rr.call(9.0, 13.0), "g": 0.35, "low": 0.16})
			add.call(long * 0.3, {"p": goal, "kt": rr.call(6.0, 9.0), "g": 0.15, "low": 0.08, "cu": 0.45, "dir": ang.call(d + 8.0)})
			var h: float = h0 + rr.call(0.8, 1.8); while h < h0 + long * 0.85: cells.append([snappedf(h, 0.001), rr.call(-9.0, 9.0) if rng.randf() < 0.5 else rr.call(-2.0, 2.0), rr.call(3.0, 5.0), rr.call(0.4, 0.85), 0, 10.0, 300.0, "shower"]); h += rr.call(1.2, 2.8)
		"grey":
			var long: float = rr.call(10.0, 22.0); var d: float = rr.call(238.0, 305.0); var b: float = rr.call(2600.0, 3900.0)
			add.call(3.0, {"p": rr.call(29.98, 30.16), "dir": ang.call(d), "kt": rr.call(4.0, 7.0), "g": 0.0, "t": rr.call(-1.2, 0.8), "dd": rr.call(2.6, 3.8), "low": rr.call(0.88, 0.98), "cu": 0.0, "hi": 0.2, "base": b, "r": 0.0, "fog": 0.0, "haze": rr.call(0.1, 0.4)})
			add.call(long * 0.4, {"kt": rr.call(3.5, 6.5), "base": b * rr.call(0.8, 1.1), "r": 0.07 if rng.randf() < 0.35 else 0.0})
			add.call(maxf(2.0, h0 + long - keys[-1].h), {"low": 0.55, "r": 0.0, "haze": 0.1})
		"coastal":
			var long: float = rr.call(11.0, 18.0); var p: float = keys[-1].p; var cold: float = lerpf(-4.2, -1.0, smoothstep(0.0, 0.55, w)); var much: float = rr.call(0.35, 0.8); var kt: float = rr.call(15.0, 21.0)
			if force.has("cold"): cold = -1.5 - mean_temp(h0 / 24.0) - 1.5
			add.call(long * 0.22, {"p": p - 0.12, "dir": ang.call(rr.call(72.0, 95.0)), "kt": kt * 0.65, "g": 0.25, "t": cold * 0.7, "dd": 2.4, "low": 0.95, "cu": 0.0, "hi": 0.6, "base": 3500.0, "haze": 0.1, "fog": 0.0})
			add.call(long * 0.18, {"p": p - 0.26, "kt": kt, "g": 0.5, "t": cold, "dd": 1.1, "low": 1.0, "base": 1500.0, "r": much * 0.7})
			add.call(long * 0.25, {"p": p - 0.38, "dir": ang.call(rr.call(48.0, 66.0), -1.0), "base": rr.call(800.0, 1300.0), "r": much})
			add.call(long * 0.20, {"p": p - 0.33, "dir": ang.call(rr.call(14.0, 32.0), -1.0), "kt": kt * 0.85, "r": much * 0.5, "base": 1800.0})
			add.call(long * 0.15, {"p": p - 0.2, "dir": ang.call(rr.call(325.0, 345.0), -1.0), "kt": kt * 0.65, "g": 0.4, "r": 0.0, "low": 0.5, "cu": 0.3, "base": 3200.0, "dd": 3.6, "t": cold, "hi": 0.2})
			for j in [0.42, 0.62]: for i in range(-2, 3): cells.append([h0 + long * j, i * 17.0, 13.0, 0.4 + 0.35 * much, 0, 8.0, 150.0, "wide"])
		"sea_fog":
			var long: float = rr.call(11.0, 22.0); var d: float = rr.call(52.0, 92.0)
			add.call(3.0, {"p": rr.call(30.1, 30.3), "dir": ang.call(d), "kt": 3.8, "g": 0.0, "t": rr.call(-1.5, 0.0), "dd": -0.2, "low": 0.9, "cu": 0.0, "hi": 0.1, "base": 350.0, "r": 0.0, "fog": 1.0, "haze": 0.0})
			add.call(long * 0.6, {"kt": 3.4})
			add.call(maxf(3.0, h0 + long - keys[-1].h), {"kt": 5.5, "fog": 0.0, "dd": 3.2, "low": 0.25, "cu": 0.3, "base": 2200.0})
		"heat":
			var long: float = rr.call(26.0, 46.0); var p: float = rr.call(29.92, 30.08); var t: float = rr.call(4.2, 6.8)
			add.call(6.0, {"p": p, "dir": ang.call(rr.call(195.0, 240.0)), "kt": rr.call(3.5, 6.0), "g": 0.1, "t": t * 0.7, "dd": 7.6, "low": 0.05, "cu": 0.4, "hi": 0.2, "base": 4500.0, "r": 0.0, "fog": 0.0, "haze": 0.5})
			add.call(long * 0.5, {"t": t, "dd": 6.6, "cu": 0.6, "haze": 0.8, "p": p - 0.05})
			add.call(maxf(3.0, h0 + long - keys[-1].h), {"p": p - 0.18, "kt": rr.call(6.0, 9.0), "hi": 0.6, "haze": 0.6})
			for d in range(floori(h0 / 24.0), floori((h0 + long) / 24.0) + 1):
				var h: float = d * 24.0 + rr.call(14.0, 17.0)
				for q in 1 + rng.randi() % 3:
					if h > h0 + 7.0 and h < h0 + long - 1.0: cells.append([snappedf(h, 0.001), rr.call(-11.0, 11.0) if q != 0 else rr.call(-3.0, 3.0), rr.call(3.8, 5.6), rr.call(0.75, 1.0), 1, 9.0, 225.0, "shower"])
					h += rr.call(1.4, 2.4)
	for k in keys: for f in FIELDS: k[f] = snappedf(k[f], 0.001)
	for k in keys: k.h = snappedf(k.h, 0.001)
	# a direction over 360 is only a way to turn: the next system starts again between 0 and 360
	var sys := {"i": m.i, "kind": kind, "t0": h0, "t1": keys[-1].h, "keys": keys, "cells": cells, "eps": snappedf(clampf(0.5 * float(m.get("eps", 0.0)) + rng.randfn(0.0, 0.75), -1.5, 1.5), 0.001), "holds": [m.hold] if not m.hold.is_empty() else [], "mark": m}
	systems.append(sys)
	var end: Dictionary = keys[-1].duplicate(); end.dir = fposmod(end.dir, 360.0)
	_mark = {"i": m.i + 1, "kind": kind, "h": keys[-1].h, "key": end, "flow": m.flow, "flip": m.flip, "hold": [], "snow": 0.0, "eps": sys.eps}
	_runways(sys); _mark.snow = snappedf(_snow_to(sys, sys.t1), 0.001)

## Walks through a new system with the runway direction in mind: a wind that would turn the runways again too soon stays too weak for it until enough time has passed.
func _runways(sys: Dictionary) -> void:
	var flow: String = _mark.flow; var flip: float = _mark.flip; var h: float = sys.t0
	while h < sys.t1:
		var x := _wind(h, _fields(h, sys)).x        # + from the east
		if flow == "": flow = "EAST" if x > 1.0 else "WEST"; flip = h - 24.0
		var bad := x > 4.6 if flow == "WEST" else x < -4.6
		if bad:
			if h - flip < MIN_TURN: var hold := [flip, snappedf(flip + MIN_TURN, 0.001), flow]; sys.holds.append(hold); h = hold[1]; continue
			flow = "EAST" if flow == "WEST" else "WEST"; flip = snappedf(h, 0.001)
		h += 0.05
	_mark.flow = flow; _mark.flip = flip
	if not sys.holds.is_empty() and sys.holds[-1][1] > sys.t1: _mark.hold = sys.holds[-1]

# ================================================================== the weather of one moment
func system_at(h: float) -> Dictionary:
	for i in range(systems.size() - 1, -1, -1): if h >= systems[i].t0: return systems[i]
	return systems[0]

func _fields(h: float, sys := {}) -> Dictionary:
	if sys.is_empty(): sys = system_at(h)
	var ks: Array = sys.keys; var i := 1
	while i < ks.size() - 1 and h >= ks[i].h: i += 1
	var a: Dictionary = ks[i - 1]; var b: Dictionary = ks[i]; var k := smoothstep(0.0, 1.0, clampf((h - a.h) / (b.h - a.h), 0.0, 1.0)); var o := {}
	for f in FIELDS: o[f] = lerpf(a[f], b[f], k)
	o.base = exp(lerpf(log(a.base), log(b.base), k)); return o

static func _bump(x: float, a: float, top: float, b: float) -> float: return smoothstep(a, top, x) * (1.0 - smoothstep(top, b, x))

## The wind as a vector that points to where it comes from: x east, y north, knots.
func _wind(h: float, f: Dictionary) -> Vector2:
	var day := floori(h / 24.0); var hour := h - day * 24.0; var rise := Almanac.sunrise(day); var set_ := Almanac.sunset(day)
	var dark := 1.0 - smoothstep(rise - 0.5, rise + 2.5, hour) * (1.0 - smoothstep(set_ - 1.5, set_ + 1.5, hour)); var clear: float = (1.0 - f.low) * (1.0 - f.r)
	var kt: float = f.kt * (1.0 + 0.12 * _wave("speed", h / 1.7)) * (1.0 - 0.42 * dark * (1.0 - smoothstep(9.0, 20.0, f.kt)))
	var a := deg_to_rad(f.dir + 11.0 * _wave("turn", h / 2.3)); var v := Vector2(sin(a), cos(a)) * kt
	var land: float = smoothstep(5.0, 13.0, mean_temp(day) + f.t) * clear * (1.0 - 0.4 * f.hi) * (1.0 - smoothstep(6.0, 11.0, f.kt))
	if land > 0.0:
		var b := deg_to_rad(BREEZE_FROM + 12.0 * _dice("breeze from", day)); v += Vector2(sin(b), cos(b)) * land * (9.5 + 3.0 * _dice("breeze", day)) * _bump(hour, 10.2, 15.2, 20.4)
	var l := deg_to_rad(LAND_FROM); var late := _bump(hour if hour > 12.0 else hour + 24.0, set_ + 0.8, 23.4, 28.0)      # in a clear evening the cool air runs down to the sea and dies before dawn
	v += Vector2(sin(l), cos(l)) * (9.0 * late + 1.2 * dark) * clear * (1.0 - smoothstep(4.5, 9.0, f.kt))
	for s in systems:
		if s.t1 < h - 6.0 or s.t0 > h: continue
		for q in s.holds:
			if h < q[0] or h > q[1] + 0.5: continue
			var most := 4.2 + maxf(0.0, h - q[1]) * 30.0
			v.x = minf(v.x, most) if q[2] == "WEST" else maxf(v.x, -most)
	return v

## -1 at the coldest moment (sunrise), +1 in the early afternoon. After a foggy dawn the day warms up late.
func _course(h: float, soaked: float) -> float:
	var day := floori(h / 24.0); var hour := h - day * 24.0; var rise := Almanac.sunrise(day) + 0.4; const TOP := 14.9
	if hour >= rise and hour < TOP: return -cos(PI * pow((hour - rise) / (TOP - rise), 1.0 + 0.42 * clampf(soaked, 0.0, 3.5)))
	var from := TOP if hour >= TOP else TOP - 24.0; var to := (Almanac.sunrise(day + 1) + 24.4) if hour >= TOP else rise
	return cos(PI * pow((hour - from) / (to - from), 0.8))

func _swing(h: float, f: Dictionary) -> float:
	return (1.5 + 5.2 * (1.0 - f.low) * (1.0 - 0.3 * f.hi)) * (1.0 - 0.4 * clampf(f.kt / 20.0, 0.0, 1.0)) * lerpf(0.75, 1.1, warm(h / 24.0)) * (1.0 - 0.85 * f.fog)

## How many degrees the coldest moment of the morning lies below the dew point: over 0 there is dew, over about 1 fog.
func _soaked(day: int) -> float:
	if _days.has(day): return _days[day]
	var h := day * 24.0 + Almanac.sunrise(day) + 0.4; var f := _fields(h); var s: float = _swing(h, f) - f.dd
	if h < systems[-1].t1: _days[day] = s
	return s

## Everything at once. Without `small` the little showers are left out, as a forecast has to.
## {p, dir, kt, gust, temp, dew, cover, ceil, high, rate, precip, vis, thunder, fog, front (h until the line of a cold front arrives, INF = none in 12 h)}
func at(h: float, small := true) -> Dictionary:
	var f := _fields(h); var day := floori(h / 24.0); var hour := h - day * 24.0; var v := _wind(h, f); var kt := v.length(); var rise := Almanac.sunrise(day); var set_ := Almanac.sunset(day)
	var soaked := _soaked(day); var mean: float = mean_temp(h / 24.0) + f.t; var dry: float = mean + _swing(h, f) * _course(h, soaked if hour > 3.0 else 0.0); var dew: float = mean - f.dd; var sat := dew - dry
	# cells of rain on their way across the bay
	var near := 0.0; var wet := 0.0; var bang := 0.0; var line := INF; var thunder := false
	for e in echoes(h, small):
		if e.kind == "wide": continue
		var d: float = e.pos.length() / e.r; var n := smoothstep(2.3, 0.5, d); near = maxf(near, n); wet = maxf(wet, e.s * smoothstep(1.35, 0.3, d))
		if e.thunder: bang = maxf(bang, n); thunder = thunder or e.pos.length() < e.r + 4.0
		if e.kind == "front" and e.off < 6.0 and e["in"] > 0.0: line = minf(line, e["in"])
	var rate: float = f.r * clampf(0.82 + 0.38 * _wave("bands", h / 0.8), 0.45, 1.15) if f.r > 0.0 else 0.0; rate = clampf(maxf(rate, wet), 0.0, 1.0); if rate < 0.04: rate = 0.0
	# temperature and moisture meet
	var t := dry if sat <= 0.0 else dew - 0.35 * sat
	var chill := 2.0 * near + 2.2 * bang; t -= chill * (1.0 - smoothstep(0.0, 6.0, -sat) * 0.3); var td := minf(dew, t) if chill < 0.05 else minf(dew + 0.3 * wet, t)
	var gap := t - td; var calm := 1.0 - smoothstep(4.0, 6.8, kt); var still := 1.0 - smoothstep(0.0, 0.08, rate)
	var fog: float = maxf(smoothstep(0.25, 1.5, sat) * (1.0 - smoothstep(0.3, 0.7, f.low)), f.fog * smoothstep(0.9, 0.2, gap)) * calm * still
	# the fog of the night lifts to a low cloud that breaks up
	var lifted: float = smoothstep(0.4, 1.5, soaked) * smoothstep(2.6, 0.5, gap) * _bump(hour, rise, rise + 2.0, rise + 7.0) * (1.0 - fog) * (1.0 - f.low) * calm
	var sunny := _bump(hour, rise + 2.0, 14.2, set_ + 0.8); var heaps: float = f.cu * (0.18 + 0.82 * sunny) if f.cu > 0.0 else 0.0
	var cover: float = 1.0 - (1.0 - f.low) * (1.0 - heaps * (1.0 - fog)); cover = lerpf(cover, 1.0, maxf(smoothstep(0.0, 0.62, near), fog)); cover = maxf(cover, 0.88 * lifted)
	var heap_base := clampf(400.0 * maxf(dry - dew, 0.0) + 700.0, 1500.0, 7500.0); var closed := clampf(f.low / maxf(f.low + heaps, 0.01), 0.0, 1.0)
	var lb := lerpf(log(heap_base), log(f.base), smoothstep(0.25, 0.8, closed)); lb = lerpf(lb, log(lerpf(2600.0, 1500.0, bang)), smoothstep(0.1, 0.8, near)); lb = lerpf(lb, log(260.0 + 380.0 * maxf(gap, 0.0)), lifted); lb = lerpf(lb, log(160.0), smoothstep(0.1, 0.8, fog))
	cover = maxf(cover, 0.93 * smoothstep(0.02, 0.12, rate)); var snow := t < 0.5 and rate > 0.0; var white := smoothstep(1.3, -0.3, t)      # wet flakes hide more than drops
	var murk: float = 3.55 * fog + 1.5 * lifted + 0.65 * f.haze + lerpf(1.9, 2.75, white) * pow(rate, 0.85) + 0.85 * smoothstep(2.4, 0.8, gap) * f.low * (1.0 - fog)
	var top: float = kt * (1.0 + 0.62 * f.g + 0.22 * sunny * (1.0 - f.low)) + 9.0 * near * maxf(wet, 0.3) + 8.0 * bang
	return {"p": f.p + 0.004 * sin((hour - 4.0) / 12.0 * TAU), "dir": fposmod(rad_to_deg(atan2(v.x, v.y)), 360.0), "kt": kt, "gust": top if kt > 7.0 and top > kt + 6.0 else (top if near > 0.2 and top > kt + 8.0 else 0.0), "temp": t, "dew": minf(td, t), "cover": clampf(cover, 0.0, 1.0),
		"ceil": exp(lb), "high": clampf(f.hi, 0.0, 1.0), "rate": rate, "precip": "none" if rate <= 0.0 else ("snow" if snow else "rain"), "vis": clampf(10.0 * exp(-maxf(0.0, murk)), 0.22, 10.0), "thunder": thunder, "fog": fog, "front": line}

## The areas of rain within reach of the radar: [{pos (nm east, north), r nm, s 0..1, thunder, kind "front" | "shower" | "wide", in (h until it is overhead, < 0 = gone), off (nm it passes by), kt, from}]
func echoes(h: float, small := true, reach := 62.0) -> Array:
	var out := []
	for s in systems:
		if s.t1 < h - 8.0 or s.t0 > h + 8.0: continue
		for c in s.cells:
			if c[7] == "shower" and not small: continue
			var d: float = (c[0] - h) * c[5]; if absf(d) > reach + c[2]: continue
			var a := deg_to_rad(c[6]); var from := Vector2(sin(a), cos(a)); var life := 1.0 if c[7] != "shower" else smoothstep(34.0, 12.0, absf(d))      # a shower grows on its way and fades again
			if life > 0.02: out.append({"pos": from * d + Vector2(from.y, -from.x) * c[1], "r": c[2], "s": c[3] * life, "thunder": c[4] == 1, "kind": c[7], "in": c[0] - h, "off": absf(c[1]), "kt": c[5], "from": c[6]})
	return out

# ------------------------------------------------------------------ what is left on the ground
## mm of snow on the grass at the end of h, from the start of its system.
func _snow_to(sys: Dictionary, h: float) -> float:
	var mm: float = sys.mark.snow; var x: float = sys.t0; var any := mm > 0.0
	if not any: # nothing can lie before it has snowed
		if mean_temp(x / 24.0) > 9.0: return 0.0
	while x < h:
		var f := _fields(x, sys); var mean: float = mean_temp(x / 24.0) + f.t; var t: float = maxf(mean + _swing(x, f) * _course(x, 0.0), mean - f.dd)
		var r: float = f.r; for c in sys.cells: if c[7] != "wide" and absf(c[1]) < c[2] and absf(x - c[0]) * c[5] < c[2] * 0.8: r = maxf(r, c[3])
		if r > 0.04 and t < 0.5: mm += r * 8.0 * 0.25
		else: mm -= (maxf(t, 0.0) * 1.4 + r * maxf(t, 0.0) * 1.8 + 0.1) * 0.25
		mm = clampf(mm, 0.0, 60.0); x += 0.25
	return mm

func snow_mm(h: float) -> float: return _snow_to(system_at(h), h)

## 0..1 how wet the pavement is, worked out from the last hours: for a clock that has just jumped.
func wetness(h: float) -> float:
	var w := 0.0; var x := h - 4.0
	while x < h: var q := at(x); w = clampf(w + (q.rate * 3.0 if q.rate > 0.0 else -(0.35 + q.kt * 0.03 + maxf(q.temp, 0.0) * 0.015)) * 0.2, 0.5 if q.fog > 0.5 else 0.0, 1.0); x += 0.2
	return w

# ================================================================== signs and forecast
## Change of the pressure in the last three hours, inHg. Under -0.05 it falls: something is coming. Under -0.1 it falls fast.
func tendency(h: float) -> float: return _fields(h).p - _fields(h - 3.0).p

static func tendency_words(d: float) -> String:
	return "falling fast" if d < -0.10 else ("falling" if d < -0.035 else ("rising fast" if d > 0.10 else ("rising" if d > 0.035 else "steady")))

## Hours the weather office is wrong about when: never about what. Nothing about this minute, up to an hour and a half about tomorrow.
func _error(now: float, h: float) -> float:
	var i := 0; while i < systems.size() - 2 and h >= (systems[i + 1].t0 + systems[i + 1].t1) * 0.5: i += 1
	var a: Dictionary = systems[i]; var b: Dictionary = systems[i + 1]; var ma: float = (a.t0 + a.t1) * 0.5; var mb: float = (b.t0 + b.t1) * 0.5
	return lerpf(a.eps, b.eps, clampf((h - ma) / maxf(mb - ma, 0.1), 0.0, 1.0)) * clampf((h - now - 0.5) / 9.0, 0.0, 1.0)

## What the weather office says at `now` about the moment h: at() with honest mistakes, plus `showers` 0..1 (how likely one of them hits the field).
func forecast(now: float, h: float) -> Dictionary:
	var lead := clampf((h - now) / 12.0, 0.0, 1.6); var q := at(maxf(now, h - _error(now, h)), lead < 0.06)
	q.temp += 1.1 * lead * _dice("ft", floori(h / 6.0)); q.dew = minf(q.dew, q.temp); q.kt *= 1.0 + 0.12 * lead * _dice("fw", floori(h / 5.0)); if q.gust > 0.0: q.gust = maxf(q.gust, q.kt + 5.0)
	var hit := 0.0
	for s in systems: for c in s.cells: if c[7] == "shower" and absf(c[0] - h) < 1.6: hit = maxf(hit, smoothstep(12.0, 0.0, absf(c[1])))
	q.showers = hit * 0.9; return q

const WORDS := {"fog": "fog, less than a mile of visibility", "fog_ends": "the fog lifts", "rain": "rain", "heavy": "heavy rain", "rain_ends": "the rain stops", "snow": "snow", "snow_ends": "the snow stops", "showers": "showers", "showers_end": "no more showers",
	"thunder": "thunderstorms with strong gusts", "front": "a cold front with a line of heavy rain", "east": "the wind turns to the east: runways 09", "west": "the wind turns to the west: runways 27", "low": "low cloud, under 1,000 feet", "clears": "the sky clears", "cloud": "cloud closes the sky", "frost": "frost"}

## The next changes worth a sentence, in the order they are expected: [{h, kind, words}]. `flow` is the runway direction in use.
func outlook(now: float, hours := 24.0, flow := "") -> Array:
	var out := []; var q := forecast(now, now + 0.05); var x := now + 0.25; var st := _state(q, {}); var seen := {}
	if flow == "": flow = "EAST" if sin(deg_to_rad(q.dir)) * q.kt > 5.0 else "WEST"
	var say := func(h: float, kind: String, extra := "") -> void:
		if h - float(seen.get(kind, -99.0)) < 2.5: return
		seen[kind] = h; out.append({"h": h, "kind": kind, "words": WORDS[kind] + extra})
	while x <= now + hours:
		q = forecast(now, x); var s := _state(q, st); var e: float = sin(deg_to_rad(q.dir)) * q.kt
		if s.front and not st.front: say.call(x, "front", " and thunder" if s.thunder or at(x + 0.4, false).thunder else "")
		elif s.thunder and not st.thunder: say.call(x, "thunder")
		if s.fog != st.fog: say.call(x, "fog" if s.fog else "fog_ends")
		if s.wet != st.wet and not s.front and not st.front:
			if s.wet != "": say.call(x, "snow" if s.wet == "snow" else ("heavy" if q.rate > 0.7 else "rain"))
			elif st.wet != "": say.call(x, st.wet + "_ends")
		if s.showers != st.showers and s.wet == "" and not s.front: say.call(x, "showers" if s.showers else "showers_end")
		if e > 5.0 and flow == "WEST": flow = "EAST"; say.call(x, "east", " likely")
		elif e < -5.0 and flow == "EAST": flow = "WEST"; say.call(x, "west", " likely")
		if s.low and not st.low and not s.fog: say.call(x, "low")
		if s.sky != st.sky and s.wet == "" and not s.fog and not st.fog: say.call(x, "cloud" if s.sky else "clears")
		if s.frost and not st.frost: say.call(x, "frost")
		st = s; x += 0.25
	return out

static func _state(q: Dictionary, was: Dictionary) -> Dictionary:
	var stay := func(key: String, now: float, on: float, off: float) -> bool: return now > (off if was.get(key, false) else on)
	return {"fog": stay.call("fog", -q.vis if q.fog > 0.3 else -10.0, -1.0, -1.6), "wet": q.precip if q.rate > (0.05 if was.get("wet", "") != "" else 0.12) else "", "thunder": q.thunder, "front": q.front < 0.35, "showers": stay.call("showers", q.get("showers", 0.0), 0.45, 0.2),
		"low": stay.call("low", -q.ceil if q.cover > 0.6 else -9000.0, -1000.0, -1500.0), "sky": stay.call("sky", q.cover, 0.8, 0.45), "frost": stay.call("frost", -q.temp, 0.0, -2.0)}

# ================================================================== kinds of day
## The cause of a clock day as life/days.gd names it: "fog", "front", "snow", "storms", or "" when the weather leaves the day to other causes.
func day_kind(day: int) -> String: return day_facts(day).kind

## {kind, at: abs hour of the main thing (fog lifts, front passes, first snow, first thunderstorm), from, to: what the day begins and ends with (names of systems), sentence}
func day_facts(day: int) -> Dictionary:
	var h0 := day * 24.0; plan_to(h0 + 30.0)
	var fog := 0.0; var lift := 0.0; var snow := 0.0; var first_snow := 0.0; var front := 0.0; var storms := []
	for i in 96:
		var h := h0 + i * 0.25; var q := at(h, false)
		if q.vis < 1.0 and q.fog > 0.3 and i > 12: fog += 0.25; lift = h
		if q.precip == "snow": snow += q.rate * 0.25; if first_snow == 0.0: first_snow = h
	for s in systems:
		for c in s.cells:
			if c[0] < h0 + 5.0 or c[0] >= h0 + 23.0: continue
			if c[7] == "front" and absf(c[1]) < 4.0: front = c[0]
			elif c[4] == 1 and absf(c[1]) < 12.0 and c[7] == "shower": storms.append(c[0])
	var o := {"kind": "", "at": 0.0, "from": system_at(h0 + 6.0).kind, "to": system_at(h0 + 22.0).kind}
	if snow > 0.7: o.kind = "snow"; o.at = first_snow
	elif front > 0.0: o.kind = "front"; o.at = front
	elif not storms.is_empty(): o.kind = "storms"; o.at = storms.min()
	elif fog >= 1.0: o.kind = "fog"; o.at = lift + 0.25
	o.sentence = NAMES[o.from] + ("." if o.from == o.to else ", then %s." % String(NAMES[o.to]).to_lower()); return o

const CAUSES := {      ## name, what happens (%s = clock time), what to do about it: the weather days of life/days.gd, told for a plan that is real
	"fog": ["Morning fog", "Fog this morning. The sun lifts it at about %s.", "Leave bigger gaps while you cannot see the runway. Everybody who waited comes at once when the fog goes."],
	"front": ["Cold front", "A cold front crosses the airport at about %s, with a line of heavy rain and strong gusts.", "Expect go-arounds while it passes. Watch the wind, and turn the runways round before crews refuse to land."],
	"snow": ["Snow", "Snow is on its way. It starts at about %s.", "The snow team clears a runway between landings. Give it gaps early: a white runway is a slippery one."],
	"storms": ["Summer storms", "Hot, heavy air. Thunderstorms are likely from about %s on.", "Nobody loads or fuels while lightning is close, so stands stay full. Get aircraft away before the storm."]}

## The cause of a clock day when it is the weather, as the weather office tells it at `now`: {id, name, brief, plan, from, to (abs hours), mult}, else {}.
func day_cause(day: int, now: float) -> Dictionary:
	var f := day_facts(day); if f.kind == "": return {}
	var said: float = roundf((f.at + _error(now, f.at)) * 6.0) / 6.0; var c: Array = CAUSES[f.kind]; var long: float = {"fog": 1.0, "front": 1.5, "snow": 5.0, "storms": 4.0}[f.kind]
	return {"id": f.kind, "name": c[0], "brief": c[1] % ("%02d:%02d" % [int(fposmod(said + 0.001, 24.0)), int(fposmod(said + 0.001, 1.0) * 60.0)]), "plan": c[2], "from": f.at - (3.0 if f.kind == "fog" else 0.5), "to": f.at + long, "mult": 1.0}
