class_name ShiftShape
extends RefCounted
## Every shift is a small story: settle in, build up, RUSH, surprise, breather, final push. This says how busy each moment should be
## and how much traffic that takes for the desks the player has. sim/traffic.gd schedules by it, fun/director.gd keeps the shift on it.

## [fraction of the shift, name shown to the player, how busy: 1 = the average of the shift]
const BEATS := [[0.0, "Settling in", 0.7], [0.16, "Building up", 0.95], [0.34, "Rush", 1.45], [0.58, "Surprise", 1.05], [0.70, "Breather", 0.6], [0.82, "Final push", 1.3], [0.96, "Handover", 0.8]]
## Calls a controller makes per movement (one landing or one departure), measured over whole AI shifts with tests/pacing_test.gd.
const CALLS := {&"DEL": 0.9, &"GND": 1.7, &"TWR": 2.4, &"APP": 3.4}
const CALLS_PER_MIN := {"trainee": 1.5, "controller": 2.3, "expert": 3.1}
const MOVEMENTS := [8.0, 72.0]    ## an hour: what a small strip needs to feel alive, and what two runways can take

static func intensity(f: float, beats := BEATS) -> float:
	f = clampf(f, 0.0, 1.0)
	for i in beats.size() - 1:
		var a: Array = beats[i]; var b: Array = beats[i + 1]
		if f <= b[0]: return lerpf(a[2], b[2], smoothstep(0.0, 1.0, (f - a[0]) / (b[0] - a[0])))
	return beats[-1][2]

static func beat(f: float, beats := BEATS) -> String:
	var out: String = beats[0][1]
	for b in beats:
		if f >= b[0] - 0.05: out = b[1]
	return out

## Movements an hour that keep someone working these desks busy at this level. More desks means fewer planes, not more stress.
static func movements(desks: Array, help := "controller", limit := 72.0) -> float:
	var per := 0.0
	for d in desks: per += CALLS.get(StringName(str(d)), 0.0)
	if per <= 0.0: return 30.0
	return clampf(CALLS_PER_MIN.get(help, 2.3) / per * 60.0, MOVEMENTS[0], minf(MOVEMENTS[1], limit))
