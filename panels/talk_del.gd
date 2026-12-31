extends "res://panels/talk_gnd.gd"
## The radio glass of Delivery: one row for each part of the route, and beside it the fact to compare it with, from the flight plan and from the other flights. A plan can carry mistakes: the
## fact stands there, to see them is up to the player. A plane at its gate has the row Gate as at Ground.

const CAPS := {"dest": "Flies to", "sid": "Way out", "alt": "First height", "cruise": "Later height", "after": "After", "freq": "Radio then", "squawk": "Radar code"}

func _slot_rows(c: Dictionary) -> Array:
	if c.t != "CLEARANCE": return super._slot_rows(c)
	var out := []; var a: Aircraft = panel.ac()
	for s: Dictionary in brain.slots(c):
		var r := _slot_row(c, [s.key]); if s.key == "dest" and c.has("dest"): r.items[0].t = PanelCommon.city(str(c.dest), str(c.dest))
		r.cap = CAPS.get(s.key, r.cap); if s.key == "after" and c.has("after"): continue
		var n := _fact_of(a, str(s.key), c); r.note = n[0]; r.note_col = UiKit.ARR if n[1] else UiKit.DIM
		if s.key == "squawk": r.items.append(it("new_code", "new code", _new_code.bind(a)))
		out.append(r)
	return out

## [what is true about this part, does it speak against what stands there?]. The colour only helps as long as the game helps.
func _fact_of(a: Aircraft, k: String, c: Dictionary) -> Array:
	var v: Variant = c.get(k); var help: bool = brain.help() != "expert"
	match k:
		"dest": return ["the plan: " + PanelCommon.city(a.destination, a.dest_name if a.dest_name != "" else a.destination), help and v != null and str(v) != a.destination]
		"sid": return ["plan: " + a.fix if a.fix != "" else "", help and v != null and Airport.DEP_FIXES.has(a.fix) and str(v) != Airport.DEP_FIXES[a.fix].sid]
		"alt": return ["you decide", false]
		"cruise": var east := fposmod(_course(a), 360.0) < 180.0; return ["flies %s: %s" % ["east" if east else "west", "odd" if east else "even"], help and v != null and ((int(v) / 10) % 2 == 1) != east]
		"freq": return ["always the same", false]
		"squawk": var l := same(a, str(v if v != null else a.squawk)); return ["nobody else has it" if l.is_empty() else l[0].callsign + " has it too", help and not l.is_empty()]
	return ["", false]
static func _course(a: Aircraft) -> float:
	if a.tags.has("course"): return float(a.tags.course)
	var q: Dictionary = load("res://sim/flight_plans.gd").airports().get(a.destination, {}); return float(q.bearing) if q.has("bearing") else Units.bearing(Vector3.ZERO, Airport.fix_pos(a.fix)) if Airport.FIXES.has(a.fix) else 90.0
static func same(a: Aircraft, code: String) -> Array: return Sim.aircraft.filter(func(o): return o != a and o.squawk == code and code != "" and o.phase != P.ARRIVED)

## A code nobody else has. One that is free stays: the computer never swaps it without a reason.
func _new_code(a: Aircraft) -> void:
	var plan := str(a.tags.get("plan", {}).get("squawk", "")); var code := ""; brain.editing = "CLEARANCE"
	if same(a, a.squawk).is_empty() and (plan == "" or plan == a.squawk): code = a.squawk; brain.flash("%s is free: the computer keeps it" % code)
	elif plan != "" and plan != a.squawk: code = plan
	else: for i in 200: if code == "" or not Sim.aircraft.all(func(o): return o.squawk != code): code = "%d%d%d%d" % [randi_range(1, 6), randi_range(0, 7), randi_range(0, 7), randi_range(1, 7)]
	brain.set_value("squawk", code)
