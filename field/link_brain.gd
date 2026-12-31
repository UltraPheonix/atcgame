class_name LinkBrain
extends ApproachBrain
## The approach controller of sim/data/approach_brain.gd, who can also keep a window free of landings on one runway (a car needs it),
## and let an aircraft that cannot land yet go to the end of the line.

var window := {}                         ## {pair, t0, t1, first}: nobody lands on this pair between these times (simulated seconds), but for the ids in `first`, who were turning in already
var later := {}                          ## aircraft id -> not before this time

## Leaves a gap of `seconds` behind the last aircraft that is already turning in. Returns when it begins.
func open_window(pair: String, seconds: float) -> float:
	update(); var t0: float = sim.time + 5.0; var first := []
	for id in seq:
		if info.has(id) and _committed(info[id]) and AirportField.SIDE[info[id].rwy] == pair: first.append(id); t0 = maxf(t0, sim.time + info[id].t + 65.0)      # landed and off the runway
	window = {"pair": pair, "t0": t0, "t1": t0 + seconds, "first": first}; return t0

func _sequence() -> void:
	if not window.is_empty() and sim.time > window.t1: window = {}
	if not window.is_empty(): for a: Aircraft in _airborne: if a.phase == P.GO_AROUND: window.first.erase(a.id)      # it comes a second time, and then behind the gap
	super()
	for id in later.keys(): if not info.has(id) or sim.time > later[id]: later.erase(id)
	if later.is_empty(): return
	for id in later: if not _committed(info[id]): seq.erase(id); seq.append(id)
	_line()

## Its vectors are planned with this too (approach_brain.gd _line), so the gap is really there when the car needs it.
func _not_before(x: Dictionary, sta: float) -> float:
	if x.ac.approach_runway != "" or x.ac.established or urgent(x.ac): return -INF      # a base leg can still be broken off
	var t := maxf(sta, float(later.get(x.ac.id, -INF)) - sim.time)
	if not window.is_empty() and not x.ac.id in window.first and AirportField.SIDE[x.rwy] == window.pair and sim.time + t > window.t0 and sim.time + t < window.t1: t = window.t1 - sim.time
	return t if t > sta else -INF
