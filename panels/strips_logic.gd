class_name StripLogic
extends RefCounted
## Which strip belongs in which bay, in what order, and what is written on it. No drawing: tests call this directly.

const P := Aircraft.Phase
const Flow := preload("res://tower/interior/flow.gd")
const REQ := {&"CLEARANCE": "Clearance", &"PUSH": "Pushback", &"TAXI": "Taxi", &"TAKEOFF": "Takeoff", &"CROSS": "Crossing", &"LANDING": "Landing", &"TAXI_IN": "Taxi in", &"CHECKIN": "An answer", &"HANDOFF": "The next desk", &"STUCK": "Help", &"VECTOR": "A heading"} ## "waits for ..."
const ASKS := {&"TAKEOFF": "Ready to go", &"CHECKIN": "Checking in", &"HANDOFF": "Next desk", &"STUCK": "Cannot move", &"VECTOR": "Heading"} ## on the strip, where REQ would sound odd
const EMERG := {"engine": "Engine out", "medical": "Medical", "fuel": "Low fuel", "radio": "No radio", "gear": "Gear", "bird": "Bird strike", "hydraulic": "Hydraulics"}
const LEGEND := {
	&"DEL": ["Flight", "Stand", "Runway", "Departure", "Level", "Status"], &"GND": ["Flight", "Stand", "Runway", "Route", "Level", "Status"],
	&"TWR": ["Flight", "Stand", "Runway", "Route", "Level", "Status"], &"APP": ["Flight", "Squawk", "Runway", "Route", "Altitude", "Status"]}
const WAKE_HEAVY := 95.0         ## seconds after a heavy got airborne before the next one may roll, as the safety net counts it
const WAKE_LIGHT := 60.0         ## a light behind a medium

static var _holds := {}          ## aircraft id -> [where, holding point name], saves searching the taxiway graph again and again

## Bays of a position from top to bottom: {id, name, pair?, rwy?, sort}
static func bays(pos: StringName) -> Array:
	match pos:
		&"DEL": return [{"id": "pending", "name": "Pending"}, {"id": "cleared", "name": "Cleared"}, {"id": "ground", "name": "With Ground"}]
		&"GND": return [{"id": "push", "name": "Push"}, {"id": "out", "name": "Taxi out"}, {"id": "in", "name": "Taxi in"}]
		&"APP": return [{"id": "inbound", "name": "Inbound"}, {"id": "vector", "name": "Vectoring"}, {"id": "final", "name": "Final"}, {"id": "dep", "name": "Departures"}]
	# Tower: laid out the way it looks from the window, far runway on top
	var out := [{"id": "final", "name": "Final"}]
	var n := _runway_bay("09L/27R"); var s := _runway_bay("09R/27L")
	return out + [n, {"id": "vac", "name": "Vacating"}, s, {"id": "hold", "name": "Holding"}, {"id": "air", "name": "Airborne"}]

static func _runway_bay(pair: String) -> Dictionary:
	var rwy := active_end(pair); var arr: bool = rwy in Sim.rwy_config.arr; var dep: bool = rwy in Sim.rwy_config.dep
	return {"id": "rwy:" + pair, "name": rwy, "pair": pair, "rwy": rwy, "use": "Landing and departing" if arr and dep else ("Landing" if arr else ("Departing" if dep else "Not in use"))}

## The end of a runway pair that the present flow uses.
static func active_end(pair: String) -> String:
	for r in pair.split("/"):
		if r in Sim.rwy_config.arr or r in Sim.rwy_config.dep: return r
	var want := "09" if str(Sim.rwy_config.get("flow", "WEST")) == "EAST" else "27"
	for r in pair.split("/"):
		if r.begins_with(want): return r
	return pair.split("/")[1]

static func _pair(rw: String) -> String:
	return Airport.RWY[rw].pair if Airport.RWY.has(rw) else ""

static func landing_runway(ac: Aircraft) -> String:
	return ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway

## Bay id for an aircraft on a position's board, "" when it does not belong there.
static func bay_of(ac: Aircraft, pos: StringName) -> String:
	if ac.phase in [P.CRASHED, P.ARRIVED]: return ""
	match pos:
		&"DEL":
			if ac.is_arrival or not ac.phase in [P.PARKED, P.PUSHBACK]: return ""
			if ac.phase == P.PUSHBACK or ac.controller != &"DEL" and ac.has_clearance: return "ground"
			return "cleared" if ac.has_clearance else ("pending" if ac.controller in [&"DEL", &""] else "")
		&"GND":
			if ac.controller == &"TWR" and ac.is_arrival and ac.phase == P.VACATING and Airport.pair_of(ac.pos, 40.0) == "" and ac.pos.z > -400.0: return "in" # about to call
			if ac.controller != &"GND": return ""
			if ac.is_arrival: return "in" if ac.on_ground else ""
			return "push" if ac.phase in [P.PARKED, P.PUSHBACK] else ("out" if ac.on_ground else "")
		&"TWR": return _tower_bay(ac)
		&"APP":
			if ac.is_arrival or ac.phase == P.GO_AROUND:
				if ac.controller != &"APP": return ""
				if ac.phase == P.FINAL or ac.established: return "final"
				return "vector" if ac.phase == P.GO_AROUND or ac.asg_heading >= 0.0 or ac.approach_runway != "" or (ac.direct_fix != "" and not Airport.ARR_FIXES.has(ac.direct_fix)) else "inbound"
			if ac.phase == P.CLIMB and ac.controller in [&"APP", &"TWR"]: return "dep"
	return ""

static func _tower_bay(ac: Aircraft) -> String:
	if ac.controller != &"TWR":
		return "final" if ac.phase == P.FINAL and ac.controller == &"APP" and ac.established and final_nm(ac) < 12.0 else ""
	if not ac.on_ground:
		if ac.phase in [P.CLIMB, P.GO_AROUND]: return "air"
		if ac.is_arrival and (ac.phase == P.FINAL or ac.approach_runway != ""): return "rwy:" + _pair(landing_runway(ac)) if ac.cleared_land and _pair(landing_runway(ac)) != "" else "final"
		return "air"      # climbing out, going around, or turning back after a failure
	var on := Airport.pair_of(ac.pos, 14.0)
	if ac.phase in [P.LINED_UP, P.TAKEOFF_ROLL, P.LANDING_ROLL] or on != "": return "rwy:" + (on if on != "" else _pair(landing_runway(ac)))
	if ac.is_arrival: return "vac"
	if ac.luaw or ac.cleared_takeoff: return "rwy:" + _pair(ac.assigned_runway)
	return "hold"

## Lower comes first.
static func sort_key(ac: Aircraft, bay: String) -> float:
	if bay in ["final"] or bay.begins_with("rwy:"): return final_nm(ac) if ac.is_arrival else -1.0
	match bay:
		"inbound", "vector": return Units.dist_nm(ac.pos, Vector3.ZERO)
		"dep", "air": return -float(ac.tags.get("airborne_time", 0.0))
		"pending", "push", "cleared", "ground": return ac.request_time - 100000.0 if ac.request != &"" else ac.sched_time
		"hold": return ac.request_time if ac.request == &"TAKEOFF" else 1e6 + _to_go(ac)
	return ac.request_time if ac.request != &"" else 1e6

static func _to_go(ac: Aircraft) -> float:
	return Units.dist_h(ac.pos, Airport.RWY[ac.assigned_runway].thr) if Airport.RWY.has(ac.assigned_runway) else 0.0

static func final_nm(ac: Aircraft) -> float:
	return PanelCommon.final_nm(ac)

## Handled by somebody else at the moment: shown greyed as a preview.
static func is_preview(ac: Aircraft, pos: StringName) -> bool:
	return ac.controller != pos and not (pos == &"DEL" and ac.controller == &"")

# ------------------------------------------------------------------ what is written on it
static func entry_name(ac: Aircraft) -> String:
	for i in range(ac.taxi_nodes.size() - 1, -1, -1):
		var n := str(ac.taxi_nodes[i])
		if n.begins_with("H_"): return n.substr(2)
	if ac.phase in [P.HOLD_SHORT, P.LINED_UP]:
		var c: Array = _holds.get(ac.id, [])
		if c.size() == 2 and c[0].distance_to(ac.pos) < 20.0: return c[1]
		if _holds.size() > 60: _holds.clear()
		var name := Airport.nearest_node(ac.pos, ["hold"]).get_slice("_", 1)
		_holds[ac.id] = [ac.pos, name]
		return name
	return ""

static func level(ac: Aircraft) -> String:
	return "FL%03d" % ac.cruise_fl if ac.cruise_fl >= 180 else PanelCommon.thousands(ac.cruise_fl * 100)

static func _status(ac: Aircraft) -> String:
	match ac.phase:
		P.PARKED: return "Cleared" if ac.has_clearance else "At stand"
		P.PUSHBACK: return "Pushing"
		P.TAXI_OUT:
			if ac.give_way_to != "": return "Gives way"
			if ac.luaw or ac.cleared_takeoff: return "Entering"
			return "Holding" if ac.holding or ac.taxi_nodes.is_empty() else "Taxiing"
		P.HOLD_SHORT: return "Cleared takeoff" if ac.cleared_takeoff else ("Entering" if ac.luaw else "Holding short")
		P.LINED_UP: return "Cleared takeoff" if ac.cleared_takeoff else "Lined up"
		P.TAKEOFF_ROLL: return "Rolling"
		P.CLIMB: return "Climbing"
		P.ARRIVAL: return ("Cleared visual" if ac.approach_kind == "VIS" else "Cleared approach") if ac.approach_runway != "" else ("Vectors" if ac.asg_heading >= 0.0 else "On arrival")
		P.FINAL: return "Cleared to land" if ac.cleared_land else "On final"
		P.LANDING_ROLL: return "Landing"
		P.VACATING: return "Crossing" if ac.tags.get("cross_ok", false) or Airport.pair_of(ac.pos, 8.0) != "" and Airport.pair_of(ac.pos, 8.0) != _pair(landing_runway(ac)) else ("Holding short" if ac.holding else "Vacating")
		P.TAXI_IN: return "Gives way" if ac.give_way_to != "" else ("Holding" if ac.holding or ac.taxi_nodes.is_empty() else "Taxiing")
		P.GO_AROUND: return "Go-around"
	return ac.phase_name()

## Steps already done, as the boxes ticked on a paper strip.
static func marks(ac: Aircraft) -> Array:
	if ac.is_arrival: return [["A", ac.approach_runway != ""], ["L", ac.cleared_land or ac.phase in [P.LANDING_ROLL, P.VACATING, P.TAXI_IN]]]
	return [["C", ac.has_clearance], ["P", ac.phase != P.PARKED], ["T", not ac.phase in [P.PARKED, P.PUSHBACK] and (ac.phase != P.TAXI_OUT or not ac.taxi_nodes.is_empty())]]

## Every word on the strip: {call, type, wake, a, b, rwy, rwy2, via, via2, lvl, lvl2, way (-1 0 1), status, sub, req, wait, emergency, marks, preview}
static func fields(ac: Aircraft, pos: StringName) -> Dictionary:
	var app := pos == &"APP"
	var f := {"call": ac.callsign, "type": ac.type, "wake": ac.wake(), "a": ac.stand if ac.stand != "" else "-", "b": ac.squawk if ac.squawk != "" else "VFR", "rwy": landing_runway(ac) if ac.is_arrival else ac.assigned_runway, "rwy2": "",
		"via": "", "via2": "", "lvl": "", "lvl2": "", "way": 0, "status": _status(ac), "sub": "", "req": "", "wait": 0.0, "emergency": str(EMERG.get(ac.emergency, ac.emergency.capitalize())), "marks": marks(ac), "preview": is_preview(ac, pos)}
	if f.rwy == "": f.rwy = "-"
	var air := not ac.on_ground
	if ac.is_arrival:
		f.via = ac.star if ac.star != "" else ("Return" if ac.tags.get("returning", false) else ac.fix)
		f.via2 = "from " + ac.origin.trim_prefix("K") if pos != &"APP" else ""
		f.rwy2 = ac.approach_kind if ac.approach_kind != "VIS" else "Visual"
	else:
		f.via = ac.sid if ac.sid != "" else ac.fix; f.via2 = "to " + ac.destination; f.rwy2 = entry_name(ac) if pos != &"DEL" else ""
	if air:
		var a := ac.alt(); f.lvl2 = PanelCommon.alt_text(a)
		f.lvl = PanelCommon.alt_text(ac.asg_alt) if ac.asg_alt > 0.0 else f.lvl2
		f.way = 0 if f.lvl == f.lvl2 else (1 if ac.vs > 250.0 else (-1 if ac.vs < -250.0 else 0))
		if gliding(ac): f.lvl = f.lvl2; f.lvl2 = ""      # the beam leads it down now, not the height it was given before
	elif not ac.is_arrival: f.lvl = level(ac); f.lvl2 = PanelCommon.thousands(ac.initial_alt)
	if app:
		f.a = ac.squawk if ac.squawk != "" else "VFR"; f.b = "" if ac.asg_speed < 0.0 else "%d kt" % int(ac.asg_speed)
		f.via2 = "H%s" % Units.hdg3(ac.asg_heading) if ac.asg_heading >= 0.0 else ("> " + ac.direct_fix if ac.direct_fix != "" else ("own nav" if ac.is_arrival else "to " + ac.fix))
	# the last line on the right: distance, speed or the clock, whatever matters now
	if ac.is_arrival and air: f.sub = ("%.1f nm" % final_nm(ac) if final_nm(ac) > 0.05 else "") if ac.phase == P.FINAL else "%d nm" % roundi(Units.dist_nm(ac.pos, Vector3.ZERO))
	elif ac.phase in [P.LANDING_ROLL, P.TAKEOFF_ROLL]: f.sub = "%d kt" % int(ac.gs)
	elif air: f.sub = ("%.1f nm" if Units.dist_nm(ac.pos, Vector3.ZERO) < 1.0 else "%.0f nm") % Units.dist_nm(ac.pos, Vector3.ZERO)
	elif ac.phase in [P.PARKED, P.PUSHBACK] and ac.sched_time > 0.0: f.sub = ("Leaves at " if ac.sched_time > Sim.time else "Was due at ") + PanelCommon.clock_at(ac.sched_time)
	if f.preview: f.status = {&"APP": "With Approach", &"TWR": "With Tower", &"GND": "With Ground", &"DEL": "With Delivery"}.get(ac.controller, f.status)
	if ac.request != &"" and ac.controller == pos:
		f.req = ASKS.get(ac.request, REQ.get(ac.request, String(ac.request).capitalize())); f.wait = PanelCommon.waited(ac)
		if ac.request == &"CROSS": f.req = "Cross " + cross_runway(ac)
	return f

## "2,200 ft", but "FL240"
static func feet(ft: float) -> String:
	var s := PanelCommon.alt_text(maxf(ft, 0.0)); return s if s.begins_with("FL") else s + " ft"

## It follows the approach down to the runway: the height it was given before means nothing any more.
static func gliding(ac: Aircraft) -> bool:
	return ac.is_arrival and not ac.on_ground and (ac.phase == P.FINAL or ac.phase == P.ARRIVAL and ac.established)

## The two middle lines of the easy strip, in plain words: [where to or from, the number that matters at this desk]
static func plain(ac: Aircraft, f: Dictionary, pos: StringName) -> Array:
	var port := PanelCommon.city(ac.origin, ac.origin_name) if ac.is_arrival else PanelCommon.city(ac.destination, ac.dest_name)
	var a: String = "Coming back" if ac.is_arrival and ac.tags.get("returning", false) else (("From " if ac.is_arrival else "To ") + port if port != "" else "Local flight")
	if ac.on_ground:
		if ac.is_arrival: return [a, "Park at " + ac.stand if ac.stand != "" else "No stand yet"]
		if pos == &"DEL": return [a, "Stand %s, code %s" % [ac.stand, ac.squawk] if ac.squawk != "" else "Stand " + ac.stand]
		if ac.phase in [P.PARKED, P.PUSHBACK]: return [a, ("Stand " if ac.phase == P.PARKED else "Off stand ") + ac.stand]
		if ac.phase in [P.LINED_UP, P.TAKEOFF_ROLL]: return [a, "On the runway"]
		return [a, ("At " if ac.phase == P.HOLD_SHORT else "Taxi to ") + str(f.rwy2) if str(f.rwy2) != "" else ""]
	var high := feet(ac.alt())
	if gliding(ac): return [a, "Over the runway" if ac.alt() < 50.0 else "%s, %s" % [high, {"ILS": "on the ILS", "VIS": "visual approach", "RNAV": "RNAV approach"}.get(ac.approach_kind, "on final")]]
	var goal := feet(ac.asg_alt)
	if ac.asg_alt > 0.0 and goal != high and int(f.way) == (1 if ac.asg_alt > ac.alt() else -1): high += (", up to " if int(f.way) > 0 else ", down to ") + str(f.lvl)
	if pos != &"APP": return [a, high]
	return ["Heading " + Units.hdg3(ac.asg_heading) if ac.asg_heading >= 0.0 else ("To " + ac.direct_fix if ac.direct_fix != "" else a), high]

static func cross_runway(ac: Aircraft) -> String:
	for h in ac.hold_short:
		if Airport.PAIRS.has(str(h)): return active_end(str(h))
	return active_end("09R/27L") if ac.pos.z < -400.0 or _pair(landing_runway(ac)) == "09L/27R" else active_end("09L/27R")

# ------------------------------------------------------------------ runways
## Seconds a departure still has to wait for the wake of the last one off its runway: {left, total, behind} or {}.
static func wake_wait(ac: Aircraft) -> Dictionary:
	if ac.is_arrival or not Airport.RWY.has(ac.assigned_runway): return {}
	return wake_behind(Airport.RWY[ac.assigned_runway].pair, ac.wake())

static func wake_behind(pair: String, wake: String) -> Dictionary:
	var sep = Sim.get("separation")
	if sep == null or not "dep_log" in sep: return {}
	var d: Dictionary = sep.dep_log.get(pair, {})
	if d.is_empty(): return {}
	var need := WAKE_HEAVY if d.get("wake", "") in ["H", "J"] else (WAKE_LIGHT if d.get("wake", "") == "M" and wake == "L" else 0.0)
	var left: float = need - (Sim.time - float(d.time))
	return {"left": left, "total": need, "behind": str(d.get("callsign", ""))} if left > 0.0 else {}

## {text, col, level: 0 free, 1 soon, 2 busy, 3 blocked or closed}
static func runway_state(pair: String) -> Dictionary:
	var why := PanelCommon.closed_reason(pair)
	if why != "": return {"text": "Closed: " + why, "col": UiKit.ALERT, "level": 3}
	for ac in Sim.aircraft:
		if ac.on_ground and Airport.pair_of(ac.pos, 10.0) == pair and not ac.phase in [P.PARKED, P.ARRIVED]: return {"text": "Occupied by " + ac.callsign, "col": UiKit.WARN, "level": 2}
	for v in Sim.vehicles:
		if Airport.pair_of(v.get("pos", Vector3(0, 0, 9e5)), 4.0) == pair: return {"text": "Vehicle on the runway", "col": UiKit.WARN, "level": 2}
	var best: Aircraft = null; var eta := 1e9          # the same time as on the ground radar and the wall
	for ac in Sim.aircraft:
		if not ac.is_arrival or ac.on_ground or _pair(landing_runway(ac)) != pair or not ac.phase in [P.FINAL, P.ARRIVAL] or ac.approach_runway == "": continue
		var d := final_nm(ac)
		if d > -0.3 and d < 10.0 and Flow.landing_eta(ac) < eta: eta = Flow.landing_eta(ac); best = ac
	if best != null:
		return {"text": "%s lands in %s" % [best.callsign, UiKit.mmss(eta)] if eta >= 5.0 else best.callsign + " is landing", "col": UiKit.WARN if eta < 70.0 else UiKit.TEXT, "level": 1}
	return {"text": "Free", "col": UiKit.GOOD, "level": 0}

## A clearance that uses a closed runway, or one carrying the player's "blocked" marker, or "".
static func blocked_conflict(pair: String) -> String:
	if not PanelCommon.blocked.has(pair) and PanelCommon.closed_reason(pair) == "": return ""
	for ac in Sim.aircraft:
		if (ac.cleared_land and ac.is_arrival and ac.phase == P.FINAL or ac.cleared_takeoff and not ac.is_arrival and ac.on_ground) and _pair(landing_runway(ac) if ac.is_arrival else ac.assigned_runway) == pair: return ac.callsign
	return ""
