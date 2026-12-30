class_name FirstShift
extends RefCounted
## The traffic of the guided first shift (ui/tutorial.gd): the first plane calls within seconds, a departure already waits at the runway, and for eight minutes the
## next thing to do is never far away, but nothing comes in a crowd. After that the ordinary schedule of a quiet morning takes over.

const LANDS := [102.0, 236.0, 330.0, 440.0, 548.0]      ## s after the start
const CALLS := 7.0                               ## the first pilot speaks
const GOING := [["SKL", "B738"], ["BLW", "E190"], ["NTC", "B738"], ["MBA", "A321"]]      ## departures that are already on their way to the runway
const LATER := 700.0

## Puts everything on an empty field. t: the traffic manager of a shift with cfg.tutorial.
static func stage(t: TrafficManager) -> void:
	var sim: Object = t.sim; t.paused = false; t._t0 = sim.time; t._fleet(); var i := 0
	for a: Aircraft in sim.aircraft:      # the parked ones leave later, one after the other: their colleagues at the other desks need them ready
		if a.phase != Aircraft.Phase.PARKED or a.is_arrival: continue
		a.sched_time = t._t0 + 30.0 + i * 105.0; a.tags.call_at = maxf(t._t0 + 5.0 + i * 24.0, a.sched_time - 330.0)
		if i < 2: t._stage_push(a, 5.0 + i * 100.0)
		i += 1
	for k in LANDS.size():
		var had: Array = sim.aircraft.duplicate(); var fix: String = ["MOSSI", "KELPP", "HARBR", "WINDR", "MOSSI"][k]
		t._place_inbound({"slot": t._t0 + LANDS[k], "fix": fix, "opts": {"fix": fix, "sizes": [3]}}, LANDS[k])
		for a: Aircraft in sim.aircraft: if not had.has(a) and a.controller == &"TWR": a.tags.call_at = t._t0 + CALLS
	for k in GOING.size(): t._stage_taxi(k, {"airline": GOING[k][0], "type": GOING[k][1]})      # no big jets yet: behind them everybody would have to wait
	t._arrivals(LATER)
