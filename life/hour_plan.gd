class_name HourPlan
extends RefCounted
## The one plan of the next hour: who wants to land and to leave, and what the runways can take. Every screen that speaks of it asks here.

const Flow := preload("res://tower/interior/flow.gd")
const PAIRS := ["09L/27R", "09R/27L"]

## Seconds from now of every landing that is on its way or planned, soonest first.
static func landings(ahead := 3600.0) -> Array:
	var out := []
	for a: Aircraft in Sim.aircraft: if a.is_arrival and not a.on_ground: var t := Flow.landing_eta(a); if t >= 0.0: out.append(t)
	var tr: Variant = Sim.modules.get("traffic"); if tr is TrafficManager: for p: Dictionary in tr.pending: out.append(maxf(float(p.slot) - Sim.time, 0.0))
	out = out.filter(func(t: float) -> bool: return t <= ahead); out.sort(); return out

## Seconds from now of every takeoff that is planned.
static func takeoffs(ahead := 3600.0) -> Array:
	var out := []
	for a: Aircraft in Sim.aircraft: if not a.is_arrival and a.on_ground: var t := Flow.takeoff_eta(a); if t >= 0.0: out.append(t)
	out = out.filter(func(t: float) -> bool: return t <= ahead); out.sort(); return out

## Landings and takeoffs an hour that the runways can take. use: pair -> "land", "dep", "both", "off"; {} = as they are used now. fog: with the fog rules in force.
static func room(use := {}, fog := FogSteps.in_force()) -> Vector2:
	var out := Vector2.ZERO; var land := roundf(3600.0 / _apart(fog)); var dep := 34.0 if not fog else 26.0
	for p: String in PAIRS:
		var how: String = use.get(p, _use(p)); if Sim.closed_runways.has(p): continue
		match how:
			"land": out.x += land
			"dep": out.y += dep
			"both": out += Vector2(roundf(land * 0.6), roundf(dep * 0.5))
	return out

## Seconds between two landings on one runway, as Approach can really do it (measured with tests/landing_gaps_test.gd).
static func _apart(fog: bool) -> float:
	return 130.0 * (FogSteps.FEWER if fog else 1.17 if Sim.wx.vis_sm < 2.0 or Sim.wx.ceiling_ft < 600.0 else 1.0)

static func _use(p: String) -> String:
	var a: bool = Array(p.split("/")).any(func(r: String) -> bool: return r in Sim.rwy_config.arr); var d: bool = Array(p.split("/")).any(func(r: String) -> bool: return r in Sim.rwy_config.dep)
	return "both" if a and d else "land" if a else "dep" if d else "off"

## The next hour in four quarters: [{from, land, leave, room_land, room_leave}], from in seconds from now.
static func quarters() -> Array:
	var l := landings(); var d := takeoffs(); var r := room() / 4.0; var out := []
	for i in 4:
		var a := i * 900.0; var inside := func(t: float) -> bool: return t >= a and t < a + 900.0
		out.append({"from": a, "land": l.filter(inside).size(), "leave": d.filter(inside).size(), "room_land": r.x, "room_leave": r.y})
	return out

## One line for the screen Runways in use: the next hour, and the quarter of it in which more want to come than the runways take. "" without a plan.
static func words() -> String:
	var q := quarters(); var land := 0; var leave := 0; var full := ""
	for x: Dictionary in q:
		land += x.land; leave += x.leave
		if full == "" and x.land > ceili(x.room_land) + 1: full = " Most landings from %s on." % PanelCommon.clock_at(Sim.time + x.from) if x.from > 0.0 else " Most landings are now."
	return "" if land + leave == 0 else "Next hour: %d to land, %d to depart.%s" % [land, leave, full]
