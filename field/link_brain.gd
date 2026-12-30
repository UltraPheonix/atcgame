class_name LinkBrain
extends ApproachBrain
## The approach controller of sim/data/approach_brain.gd, who can also keep a window free of landings on one runway (a car needs it),
## and let an aircraft that cannot land yet go to the end of the line.

var window := {}                         ## {pair, t0, t1}: nobody lands on this pair between these times (simulated seconds)
var later := {}                          ## aircraft id -> not before this time

## Leaves a gap of `seconds` behind the last aircraft that is already turning in. Returns when it begins.
func open_window(pair: String, seconds: float) -> float:
	update(); var t0: float = sim.time + 5.0
	for id in seq:
		if info.has(id) and _committed(info[id]) and AirportField.SIDE[info[id].rwy] == pair: t0 = maxf(t0, sim.time + info[id].t + 65.0)      # landed and off the runway
	window = {"pair": pair, "t0": t0, "t1": t0 + seconds}; return t0

func _sequence() -> void:
	super()
	if not window.is_empty() and sim.time > window.t1: window = {}
	for id in later.keys(): if not info.has(id) or sim.time > later[id]: later.erase(id)
	if window.is_empty() and later.is_empty(): return
	for id in later: if not _committed(info[id]): seq.erase(id); seq.append(id)
	var prev := {}
	for id in seq:
		var x: Dictionary = info[id]; x.sta = x.t; x.erase("lead")
		if not prev.is_empty(): x.sta = maxf(x.t, prev.sta + gap_s(prev.ac, x.ac, x.rwy)); x.lead = prev.ac
		if not _committed(x) and not urgent(x.ac):
			if later.has(id): x.sta = maxf(x.sta, later[id] - sim.time)
			if not window.is_empty() and AirportField.SIDE[x.rwy] == window.pair and sim.time + x.sta > window.t0 and sim.time + x.sta < window.t1: x.sta = window.t1 - sim.time
		x.delay = x.sta - x.t; prev = x
