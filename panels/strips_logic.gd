class_name StripLogic
extends RefCounted
## Which strip belongs in which bay, in what order, and what is written on it. No drawing: tests call this directly.

const P := Aircraft.Phase
const Flow := preload("res://tower/interior/flow.gd")
const REQ := {&"CLEARANCE": "Clearance", &"PUSH": "Pushback", &"TAXI": "Taxi", &"TAKEOFF": "Takeoff", &"CROSS": "Crossing", &"LANDING": "Landing", &"TAXI_IN": "Taxi in", &"CHECKIN": "An answer", &"HANDOFF": "The next desk", &"STUCK": "Help", &"VECTOR": "A heading"} ## "waits for ..."
const ASKS := {&"CLEARANCE": "Asks for its route", &"PUSH": "Asks to push back", &"TAXI": "Asks to taxi", &"TAXI_IN": "Asks to taxi", &"TAKEOFF": "Ready to go", &"CHECKIN": "Checking in", &"HANDOFF": "Asks for next desk", &"STUCK": "Cannot move", &"VECTOR": "Asks for heading"} ## on the strip, where REQ would sound odd
const EMERG := {"engine": "Engine failure", "medical": "Sick passenger", "fuel": "Low on fuel", "radio": "Radio is dead", "gear": "Wheels stuck", "bird": "Hit a bird", "hydraulic": "Brakes weak"}
const LEGEND := {
	&"DEL": ["Flight", "Stand", "Runway", "Departure", "Level", "Status"], &"GND": ["Flight", "Stand", "Runway", "Route", "Level", "Status"],
	&"TWR": ["Flight", "Stand", "Runway", "Route", "Level", "Status"], &"APP": ["Flight", "Squawk", "Runway", "Route", "Altitude", "Status"]}
const WAKE_HEAVY := 95.0         ## seconds after a heavy got airborne before the next one may roll, as the safety net counts it
const WAKE_LIGHT := 60.0         ## a light behind a medium

static var _holds := {}          ## aircraft id -> [where, holding point name], saves searching the taxiway graph again and again

## Bays of a position from top to bottom: {id, name, pair?, rwy?, sort}. The first one is there only while a plane on another desk is in trouble, the last
## one shows who comes to this desk next, as many as there is room for.
static func bays(pos: StringName) -> Array:
	return [{"id": "sos", "name": "Emergency on another desk"}] + _own_bays(pos) + [{"id": "soon", "name": "Coming to you"}, {"id": "rest", "name": "At the other desks"}]

static func _own_bays(pos: StringName) -> Array:
	match pos:
		&"DEL": return [{"id": "pending", "name": "Need their route"}, {"id": "cleared", "name": "Have their route"}, {"id": "ground", "name": "With Ground"}]
		&"GND": return [{"id": "push", "name": "At the gates"}, {"id": "out", "name": "To the runway"}, {"id": "in", "name": "To the gates"}]
		&"APP": return [{"id": "final", "name": "On final"}, {"id": "vector", "name": "You steer them"}, {"id": "inbound", "name": "Coming in"}, {"id": "dep", "name": "Flying away"}]
	# Tower: a group for each runway, landings first, then who crosses or leaves the runway, then who flies away
	var l := [_runway_bay("09L/27R"), _runway_bay("09R/27L")]
	if l[1].lands and not l[0].lands: l.reverse()
	return l + [{"id": "vac", "name": "Off the runway"}, {"id": "air", "name": "Leaving you"}]

static func _runway_bay(pair: String) -> Dictionary:
	var rwy := active_end(pair); var arr: bool = rwy in Sim.rwy_config.arr; var dep: bool = rwy in Sim.rwy_config.dep
	return {"id": "rwy:" + pair, "name": rwy + (" both ways" if arr and dep else " arrivals" if arr else " departures" if dep else ""), "pair": pair, "rwy": rwy, "lands": arr, "starts": dep}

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
		if ac.phase == P.CLIMB and ac.controller in [&"APP", &"CTR"] and Sim.time - float(ac.tags.get("airborne_time", -1e9)) < 150.0: return "air"      # just handed over
		return "rwy:" + _pair(landing_runway(ac)) if ac.phase == P.FINAL and ac.controller == &"APP" and ac.established and final_nm(ac) < 12.0 and _pair(landing_runway(ac)) != "" else ""
	if not ac.on_ground:
		if ac.phase in [P.CLIMB, P.GO_AROUND]: return "air"
		if ac.is_arrival and (ac.phase == P.FINAL or ac.approach_runway != ""): return "rwy:" + _pair(landing_runway(ac)) if _pair(landing_runway(ac)) != "" else "air"
		return "air"      # climbing out, going around, or turning back after a failure
	var on := Airport.pair_of(ac.pos, 14.0)
	if ac.phase in [P.LINED_UP, P.TAKEOFF_ROLL, P.LANDING_ROLL] or on != "": return "rwy:" + (on if on != "" else _pair(landing_runway(ac)))
	if ac.is_arrival: return "vac"
	return "rwy:" + (_pair(ac.assigned_runway) if _pair(ac.assigned_runway) != "" else "09R/27L")

## Planes that will come to this desk but are not there yet, for "All" and "Later". "" when this one will not.
static func coming(ac: Aircraft, pos: StringName) -> String:
	if ac.phase in [P.CRASHED, P.ARRIVED] or ac.controller == pos or bay_of(ac, pos) != "": return ""
	match pos:
		&"DEL": return ""                   # everybody at a stand is on the board already
		&"GND":
			if ac.controller in [&"DEL", &""] and ac.phase == P.PARKED and not ac.is_arrival and ac.has_clearance: return "push"
			if ac.is_arrival and ac.controller == &"TWR": return "in"
		&"TWR":
			if ac.controller == &"GND" and not ac.is_arrival and ac.phase in [P.PUSHBACK, P.TAXI_OUT, P.HOLD_SHORT]: return "rwy:" + _pair(ac.assigned_runway) if _pair(ac.assigned_runway) != "" else ""
			if ac.controller == &"APP" and ac.is_arrival and not ac.on_ground:
				var p := _pair(landing_runway(ac)); return "rwy:" + (p if p != "" else _pair(Startup.landing()))
		&"APP":
			if ac.controller in [&"CTR", &""] and ac.is_arrival and not ac.on_ground: return "inbound"
			if ac.controller == &"TWR" and not ac.is_arrival and ac.phase in [P.LINED_UP, P.TAKEOFF_ROLL]: return "dep"
	return ""

## Everybody who will talk to this desk some day soon, for the room below the own planes: further ahead than coming().
static func next_here(ac: Aircraft, pos: StringName) -> bool:
	if coming(ac, pos) != "": return true
	if ac.phase in [P.CRASHED, P.ARRIVED] or ac.controller == pos or bay_of(ac, pos) != "": return false
	match pos:
		&"GND": return ac.is_arrival and not ac.on_ground or not ac.is_arrival and ac.phase == P.PARKED and ac.controller in [&"DEL", &""]
		&"TWR": return ac.is_arrival and not ac.on_ground or not ac.is_arrival and ac.phase in [P.PARKED, P.PUSHBACK, P.TAXI_OUT, P.HOLD_SHORT]
		&"APP": return ac.is_arrival and not ac.on_ground and ac.controller != &"TWR" or not ac.is_arrival and ac.on_ground and ac.phase != P.PARKED
		&"DEL": return ac.is_arrival
	return false

## Seconds until a plane that is on its way to this desk will probably call here.
static func calls_in(ac: Aircraft, pos: StringName) -> float:
	if ac.is_arrival and not ac.on_ground: var t := Flow.landing_eta(ac); return t + 60.0 if pos == &"GND" else (maxf(t - 240.0, 0.0) if pos == &"TWR" else maxf(t - 900.0, 0.0))
	if ac.is_arrival: return 20.0
	if pos == &"DEL" and ac.is_arrival: return 1e4 + Flow.landing_eta(ac)
	var off := Flow.takeoff_eta(ac); return maxf(ac.sched_time - Sim.time, 0.0) if pos == &"GND" else maxf(off - 60.0, 0.0)

## Lower comes first.
static func sort_key(ac: Aircraft, bay: String, pos := &"") -> float:
	if bay == "soon": return calls_in(ac, pos)
	if bay == "rest": return Units.dist_nm(ac.pos, Vector3.ZERO)
	if bay == "final": return final_nm(ac)
	if bay.begins_with("rwy:"): # on the runway, on final, waiting before it, on the way to it
		if ac.on_ground and (ac.phase in [P.LINED_UP, P.TAKEOFF_ROLL, P.LANDING_ROLL] or ac.luaw or ac.cleared_takeoff or Airport.pair_of(ac.pos, 14.0) != ""): return -1.0 if ac.phase != P.LINED_UP else -0.5
		if ac.is_arrival: return minf(final_nm(ac), 900.0) if ac.controller == &"TWR" or ac.phase == P.FINAL else 900.0 + Units.dist_nm(ac.pos, Vector3.ZERO)
		return 1000.0 + (ac.request_time * 0.001 if ac.request == &"TAKEOFF" else 1000.0 + _to_go(ac) + (1e5 if ac.controller != &"TWR" else 0.0))
	match bay:
		"inbound", "vector": return Units.dist_nm(ac.pos, Vector3.ZERO)
		"dep", "air": return -float(ac.tags.get("airborne_time", 0.0))
		"pending", "push", "cleared", "ground": return ac.request_time - 100000.0 if ac.request != &"" else ac.sched_time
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
		"via": "", "via2": "", "lvl": "", "lvl2": "", "way": 0, "status": _status(ac), "sub": "", "req": "", "wait": 0.0, "emergency": PanelCommon.trouble(ac) if PanelCommon.sos(ac) else "", "marks": marks(ac), "preview": is_preview(ac, pos)}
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
	elif ac.phase in [P.PARKED, P.PUSHBACK] and ac.sched_time > 0.0: f.sub = ("Leaves at " if ac.sched_time > Sim.time else "Late since ") + PanelCommon.clock_at(ac.sched_time)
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

const TYPE := {"A321": "Airbus A321", "CRJ9": "CRJ-900", "A333": "Airbus A330", "B77W": "Boeing 777", "B763": "Boeing 767", "C56X": "Citation Excel", "C172": "Cessna 172"}
static func type_name(t: String) -> String: return TYPE.get(t, str(AircraftTypes.get_type(t).get("name", t)))

## The taxiway or stand it is on now, "" in the air.
static func where(ac: Aircraft) -> String:
	if not ac.on_ground: return ""
	if ac.phase in [P.PARKED, P.PUSHBACK]: return ac.stand
	var c: Array = _ways.get(ac.id, [])      # the whole network is searched for it: only again when the plane has rolled on
	if c.is_empty() or c[0].distance_squared_to(ac.pos) > 64.0:
		if _ways.size() > 60: _ways.clear()
		c = [ac.pos, str(SurfaceRoute.taxiway_at(ac.pos, 40.0).name)]; _ways[ac.id] = c
	return c[1]
static var _ways := {}     ## aircraft id -> [where it was, name of the taxiway there]

## The four cells of a row (UiKit.row): who, two facts for this desk, and what it does with the one number that matters now.
static func cells(ac: Aircraft, f: Dictionary, pos: StringName, wake := {}) -> Array:
	var out := [{"head": true, "w": 178, "val": f.call, "cap": type_name(ac.type)}]; var mid := []
	var wk := ["Size", UiKit.wake_name(ac.wake())]; var stand := ["Gate", ac.stand if ac.stand != "" else "none"]; var sq := ["Radar code", ac.squawk if ac.squawk != "" else "none"]; var route := ["Route", ac.sid if ac.sid != "" else (ac.fix if ac.fix != "" else "By eye")]
	match pos:
		&"DEL": mid = [stand, route]
		&"GND": mid = [["From gate", ac.stand if ac.stand != "" else "none"], (["Runway", ac.assigned_runway] if ac.assigned_runway != "" else route)] if not ac.is_arrival else [["To gate", ac.stand if ac.stand != "" else "none"], wk]
		&"APP": mid = [wk, ["Speed", "%d" % roundi(ac.ias)]] if not ac.on_ground else [wk, route]
		_: mid = ([stand, ["From", landing_runway(ac)]] if ac.phase == P.VACATING else [stand, wk]) if ac.is_arrival else [route, sq]
	var slot := TakeoffSlots.words(ac); if not slot.is_empty(): mid[0 if pos == &"GND" and ac.phase != P.PARKED else 1] = slot
	if f.preview: mid[1 if slot.is_empty() else 0] = ["With", PanelCommon.desk_name(ac.controller)]
	var told := PanelCommon.crew_facts(ac) if f.emergency != "" else []; if not told.is_empty(): mid = [["On board", told[0]], ["Fuel", told[1]]]      # what counts now
	out.append({"w": 116, "cap": mid[0][0], "val": mid[0][1], "wait": mid[0].size() > 2 and mid[0][2]}); out.append({"w": 118, "cap": mid[1][0], "val": mid[1][1], "wait": mid[1].size() > 2 and mid[1][2], "bad": mid[1][0] == "Runway" and PanelCommon.closed_reason(_pair(str(mid[1][1]))) != ""})      # sent to a runway that is closed: another one is needed
	var last := ahead(ac, f, pos) if f.preview and f.emergency == "" else doing(ac, f, pos); var c := {"cap": last[0], "val": last[1]}
	if f.req != "": c = {"cap": f.req if last[2] == "" else last[2], "val": UiKit.mmss(f.wait) if ac.request != &"LANDING" else last[1], "wait": true}
	elif not wake.is_empty(): c = {"cap": "Wake of " + str(wake.behind), "val": UiKit.mmss(wake.left)}
	if f.emergency != "": c = {"cap": f.emergency, "val": f.status if f.preview else (c.val if f.req == "" else UiKit.mmss(f.wait)), "bad": true}
	out.append(c); return out

## The last cell of a plane that is still with somebody else: when it will be here, or what it does now.
static func ahead(ac: Aircraft, f: Dictionary, pos: StringName) -> Array:
	if ac.is_arrival and not ac.on_ground and ac.phase != P.GO_AROUND: var t := Flow.landing_eta(ac); return ["Lands in", UiKit.mmss(t) if t >= 5.0 else "now"] if t < 3600.0 else ["Coming in", "%d mi" % roundi(Units.dist_nm(ac.pos, Vector3.ZERO))]
	if ac.phase == P.VACATING and ac.holding: return ["Waits to cross", cross_runway(ac)]
	return doing(ac, f, pos)

## [caption, value, caption while it asks for something] of the last cell.
static func doing(ac: Aircraft, f: Dictionary, pos: StringName) -> Array:
	var entry := entry_name(ac); var high := feet(ac.alt())
	match ac.phase:
		P.PARKED:
			if ac.sched_time <= 0.0 and not ac.has_clearance: return ["Has not called", "At gate", ""]
			return ["Leaves at" if ac.sched_time > Sim.time else "Late since", PanelCommon.clock_at(ac.sched_time) if ac.sched_time > 0.0 else "any time", ""]
		P.PUSHBACK: return ["Now", "Pushing back", ""]
		P.TAXI_OUT:
			if ac.give_way_to != "": return ["Gives way to", ac.give_way_to, ""]
			if ac.luaw or ac.cleared_takeoff: return ["Entering", landing_runway(ac), ""]
			var on := where(ac); return ["Holding" if ac.holding or ac.taxi_nodes.is_empty() else ("Taxiing to " + entry if entry != "" else "Taxiing"), "on " + on if on != "" else "%d kt" % roundi(ac.gs), ""]
		P.HOLD_SHORT: return ["Cleared to go" if ac.cleared_takeoff else ("Entering" if ac.luaw else "Holding at"), landing_runway(ac) if ac.luaw or ac.cleared_takeoff else entry, "Ready at " + entry if ac.request == &"TAKEOFF" and entry != "" else ""]
		P.LINED_UP: return ["Cleared to go" if ac.cleared_takeoff else "Lined up", landing_runway(ac), ""]
		P.TAKEOFF_ROLL: return ["Taking off", "%d kt" % roundi(ac.gs), ""]
		P.CLIMB: return [{&"APP": "With Departure", &"CTR": "With Center"}.get(ac.controller, "Climbing") if ac.controller != pos else "Climbing", high, ""]
		P.ARRIVAL:
			var w: String = "To " + ac.direct_fix if ac.direct_fix != "" and ac.asg_heading < 0.0 else ("Heading " + Units.hdg3(ac.asg_heading) if ac.asg_heading >= 0.0 else ("On approach" if ac.approach_runway != "" else "Coming in"))
			return [w, high if pos == &"APP" else "%d mi" % roundi(final_nm(ac) if ac.established else Units.dist_nm(ac.pos, Vector3.ZERO)), ""]
		P.FINAL: return [("With Approach" if ac.controller == &"APP" and pos != &"APP" else ("Cleared to land" if ac.cleared_land else ("To fly" if pos == &"APP" else "Not cleared yet"))), "%.1f mi" % maxf(final_nm(ac), 0.0), "Not cleared yet"]
		P.LANDING_ROLL: return ["Slowing down", "%d kt" % roundi(ac.gs), ""]
		P.VACATING:
			var over := Airport.pair_of(ac.pos, 8.0); var at := where(ac)
			if ac.holding: return ["Holding at", at if at != "" else "the line", "Cross %s, at %s" % [cross_runway(ac), at] if ac.request == &"CROSS" and at != "" else ""]
			return ["Crossing" if over != "" and over != _pair(landing_runway(ac)) or ac.tags.get("cross_ok", false) else "Off the runway", "%d kt" % roundi(ac.gs), ""]
		P.TAXI_IN:
			if ac.give_way_to != "": return ["Gives way to", ac.give_way_to, ""]
			var on := where(ac); return ["Holding" if ac.holding or ac.taxi_nodes.is_empty() else "Taxiing", "on " + on if on != "" else "%d kt" % roundi(ac.gs), ""]
		P.GO_AROUND: return ["Going around", high, ""]
	return [str(f.status), str(f.sub), ""]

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
	var q: Dictionary = Airport.PAIRS[pair]; var z: float = q.z      # who stands far north or south of it is not asked further
	for ac: Aircraft in Sim.aircraft:
		if ac.on_ground and absf(ac.pos.z - z) < 40.0 and Airport.pair_of(ac.pos, 10.0) == pair and not ac.phase in [P.PARKED, P.ARRIVED]: return {"text": "Occupied by " + ac.callsign, "col": UiKit.WARN, "level": 2}
	for v: Dictionary in Sim.vehicles:
		var at: Vector3 = v.get("pos", Vector3(0, 0, 9e5)); if absf(at.z - z) < 40.0 and Airport.pair_of(at, 4.0) == pair: return {"text": "Vehicle on the runway", "col": UiKit.WARN, "level": 2}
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
