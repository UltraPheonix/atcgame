extends RefCounted
## What a plane wants and what one can answer it, in the few words of the map glass of a desk (panels/work_list.gd, work_card.gd). The orders themselves come from the shared brain
## (ui/composer.gd): `b`. What is chosen here stands on the radio glass too (panels/talk_page.gd), and the other way round.

const P := Aircraft.Phase
## The order that grants what a pilot has asked for
const ANSWER := {"CLEARANCE": "CLEARANCE", "PUSH": "PUSHBACK", "TAXI": "TAXI", "TAXI_IN": "TAXI_GATE", "TAKEOFF": "TAKEOFF", "CROSS": "CROSS", "LANDING": "LAND", "HANDOFF": "CONTACT"}
## The same wish granted in another way, when the tower sees that the first one does not go now
const INSTEAD := {"TAKEOFF": ["LUAW"], "LAND": ["CONTINUE"]}
## The other keys of the card, best first; only what is possible now stands there
const ALSO := {"CROSS": ["HOLD_POSITION", "CONTACT"], "TAKEOFF": ["LUAW", "HOLD_POSITION"], "LUAW": ["TAKEOFF", "HOLD_POSITION"], "LAND": ["CONTINUE", "GO_AROUND"], "CONTINUE": ["LAND", "GO_AROUND"], "EXIT": ["CONTACT"], "CONTACT": ["HOLD_POSITION", "CROSS"],
	"PUSHBACK": ["STANDBY", "CONTACT"], "TAXI": ["HOLD_POSITION", "GIVE_WAY"], "TAXI_GATE": ["HOLD_POSITION", "GIVE_WAY"], "CLEARANCE": ["STANDBY", "SAY_AGAIN"]}
const REST := ["CANCEL_TAKEOFF", "GO_AROUND", "CONTINUE_TAXI", "CROSS", "TAXI_GATE", "TAXI", "PUSHBACK", "HOLD_POSITION", "GIVE_WAY", "CONTACT", "EXIT", "TRAFFIC", "WIND"]
const Words := preload("res://panels/talk_words.gd")
const LEAD := Words.LEAD

# ------------------------------------------------------------------ what it wants
## The runway end one speaks of: "27L" and not "09R/27L"
static func one(rw: String) -> String: return StripLogic.active_end(rw) if Airport.PAIRS.has(rw) else rw

## In a few words, for the list: "Cross 27L". x comes from the brain's due()
static func wish(x: Dictionary) -> String:
	var a: Aircraft = x.ac; var t := str(x.text)
	if x.tone == "ask": t = t.trim_prefix("Asks: "); return t.left(1).to_upper() + t.substr(1)
	if a.request == &"" and " to " in t and "and to " in t: return "Send to " + t.get_slice("and to ", 1)
	match String(a.request):
		"CLEARANCE": return "Route to " + PanelCommon.city(a.destination, a.dest_name if a.dest_name != "" else a.destination)
		"PUSH": return "Push back"
		"TAXI": return "Taxi to " + a.assigned_runway if a.assigned_runway != "" else "Taxi out"
		"TAKEOFF": return "Take off on " + a.assigned_runway
		"CROSS": return "Cross " + StripLogic.cross_runway(a)
		"LANDING": return "Land on " + StripLogic.landing_runway(a)
		"TAXI_IN": return "Taxi to gate " + a.stand if a.stand != "" else "Taxi to a gate"
		"CHECKIN": return "Says hello"
		"HANDOFF": return "Send to " + t.get_slice("and to ", 1)
		"STUCK": return "Cannot move on"
		"VECTOR": return "Which way to fly?"
	return PanelCommon.trouble(a) if PanelCommon.sos(a) else "Land on " + StripLogic.landing_runway(a) if a.phase == P.FINAL else t

## What a plane does now, one or two words for the map and the list
static func doing(a: Aircraft) -> String:
	var at := StripLogic.entry_name(a) if a.on_ground and not a.is_arrival else ""
	match a.phase:
		P.PARKED: return "gate " + a.stand
		P.PUSHBACK: return "off its gate" if a.request == &"TAXI" else "pushes back"
		P.TAXI_OUT:
			if a.give_way_to != "": return "gives way"
			return "enters " + a.assigned_runway if a.luaw or a.cleared_takeoff else "holds" if a.holding or a.taxi_nodes.is_empty() else "to " + at if at != "" else "taxies"
		P.HOLD_SHORT: return "enters " + a.assigned_runway if a.luaw or a.cleared_takeoff else "at " + at if at != "" else "waits"
		P.LINED_UP: return "cleared to go" if a.cleared_takeoff else "lined up"
		P.TAKEOFF_ROLL: return "takes off"
		P.CLIMB: return "climbs"
		P.GO_AROUND: return "goes around"
		P.LANDING_ROLL: return "has landed"
		P.VACATING:
			var on := Airport.pair_of(a.pos, 8.0)
			if on != "" and not StripLogic.landing_runway(a) in on.split("/"): return "crosses " + one(on)
			if on != "": return "leaves " + one(on)
			var w := StripLogic.where(a); return "at " + w if a.holding and w != "" else "off the runway"
		P.TAXI_IN: return "gives way" if a.give_way_to != "" else "holds" if a.holding else "to gate " + a.stand if a.stand != "" else "taxies in"
		P.FINAL, P.ARRIVAL: return "cleared to land" if a.cleared_land else "comes in"
	return str(a.phase_name()).to_lower()

# ------------------------------------------------------------------ what one can answer
static func can(b: Node, t: String) -> bool: var d: Dictionary = b.desc(t); return not d.is_empty() and d.enabled

## The usual answer to what it asked, or the next thing it needs. "" when there is none.
static func usual(b: Node) -> String:
	var a: Aircraft = b.ac; if a == null or b.pos == &"": return ""
	if PanelCommon.sos(a) and a.emergency == "radio" and can(b, "LIGHT"): return "LIGHT"
	var best := ""; for t: String in LEAD: if best == "" and can(b, t) and b.desc(t).get("primary", false) and PanelCommon.guide(t) == 2: best = t
	var t: String = ANSWER.get(String(a.request), "LAND" if a.phase == P.FINAL and not a.cleared_land else "TAKEOFF" if a.phase == P.LINED_UP and not a.cleared_takeoff else "")
	if t != "" and can(b, t): return best if best in INSTEAD.get(t, []) else t
	return best

## The orders of the card, at most three: the one that is being filled in or the usual one, then others. The second value: is the first one more than one among others?
static func keys(b: Node) -> Array:
	var out := []; var first := main_of(b.stack); var led := true
	if first == "": first = usual(b)
	if first != "": out.append(first)
	else: led = false
	var a: Aircraft = b.ac; var l: Array = (["ASK"] if a != null and PanelCommon.sos(a) and a.emergency != "radio" else []) + ALSO.get(first, []) + REST
	for t: String in l: if out.size() < 3 and not t in out and can(b, t) and not (t == "GIVE_WAY" and a.phase == P.LINED_UP): out.append(t)
	return [out, led]

## The order a call is about: the others only go with it.
static func main_of(stack: Array) -> String:
	for t: String in LEAD: if not t in ["CONTACT", "EXIT"]: for c in stack: if c.t == t: return t
	return str(stack[0].t) if not stack.is_empty() else ""

## Words for a key, with what is filled in: "Cross 27L at M"
static func words(c: Dictionary, a: Aircraft) -> String:
	var rw := one(str(c.get("runway", "")))
	match str(c.t):
		"CROSS": return "Cross" + (" " + rw if rw != "" else "") + (" at " + str(c.at) if str(c.get("at", "")) != "" and rw != "" else "")
		"TAKEOFF": return "Cleared for take-off"
		"RADAR_CONTACT": return "Hello, we see you"
		"LUAW": return "Line up" + (" on " + rw if rw != "" else "")
		"LAND": return "Cleared to land" + (" " + rw if rw != "" else "")
		"CONTINUE": return "Keep coming"
		"GO_AROUND": return "Go around"
		"CANCEL_TAKEOFF": return "Stop, no take-off"
		"EXIT": return "Leave at " + str(c.name) if str(c.get("name", "")) != "" else "Where to leave"
		"CONTACT": return "Send to " + PanelCommon.desk_name(StringName(str(c.pos))) if str(c.get("pos", "")) != "" else "Send on"
		"HOLD_POSITION": return "Hold position"
		"CONTINUE_TAXI": return "Go on"
		"GIVE_WAY": var o := Phraseology.find_aircraft(str(c.get("to", ""))); return "Give way to " + o.callsign if o != null else "Give way"
		"PUSHBACK": return "Push back"
		"TAXI": return "Taxi" + (" to " + str(c.entry) if str(c.get("entry", "")) != "" else "") + _by(c)
		"TAXI_GATE": return "Taxi" + (" to gate " + str(c.stand) if str(c.get("stand", "")) != "" else " in") + _by(c)
		"CLEARANCE": return "Give the route" + (" by " + str(c.sid) if str(c.get("sid", "")) != "" else "")
		"LIGHT": return "Light: " + str(c.signal).replace("_", " ") if str(c.get("signal", "")) != "" else "Light signal"
		"ASK": return "Ask the crew"
		"STANDBY": return "Stand by"
		"SAY_AGAIN": return "Say again"
		"TRAFFIC": return "Traffic near it"
		"WIND": return "Tell the wind"
	return Words.NAMES.get(c.t, str(c.t).capitalize().to_lower().capitalize())
## The letters of a way, without the holding point it ends at: that one is the goal.
static func way(c: Dictionary) -> Array:
	var l: Array = c.get("via", []).duplicate(); if not l.is_empty() and str(l[-1]) == str(c.get("entry", "")): l.pop_back()
	return l
static func _by(c: Dictionary) -> String:
	var l := way(c); return " by " + ", ".join(l.map(func(n): return str(n))) if not l.is_empty() and l.size() < 6 else ""

## How long somebody waits, "" in the first seconds: nobody waits yet who has only just called.
const SOON := 10.0
static func waited(since: float) -> String: return UiKit.mmss(Sim.time - since) if since >= 0.0 and Sim.time - since >= SOON else ""

## What is on the runway the order is about, or comes to it soon: a fact and nothing else. "" = nobody.
static func fact(b: Node) -> String:
	for c: Dictionary in b.stack:
		if not c.t in ["CROSS", "TAKEOFF", "LUAW", "LAND"] or not Airport.RWY.has(str(c.get("runway", ""))): continue
		var pair: String = Airport.RWY[c.runway].pair; var rw := one(c.runway)
		for a: Aircraft in Sim.aircraft: if a != b.ac and a.on_ground and not a.phase in [P.PARKED, P.ARRIVED] and Airport.pair_of(a.pos, 6.0) == pair: return a.callsign + {P.LINED_UP: " is lined up on ", P.TAKEOFF_ROLL: " takes off on ", P.LANDING_ROLL: " still rolls on "}.get(a.phase, " is on ") + rw
		for v: Dictionary in Sim.vehicles: if Airport.pair_of(v.get("pos", Vector3(0, 0, 9e5)), 4.0) == pair: return "A vehicle is on " + rw
		if c.t != "LAND": for a: Aircraft in Sim.aircraft: if a != b.ac and a.is_arrival and not a.on_ground and a.phase == P.FINAL and Airport.RWY.has(a.approach_runway) and Airport.RWY[a.approach_runway].pair == pair: var t := StripLogic.Flow.landing_eta(a); if t >= 0.0 and t < 90.0: return "%s lands on %s in %s" % [a.callsign, rw, UiKit.mmss(t)]
	return ""

## What this order would be if it were said now, all by itself: {c, open: how many blanks are missing, text: the whole sentence or ""}. Nothing of what is being filled in is touched.
static func trial(b: Node, t: String) -> Dictionary:
	var d: Dictionary = b.desc(t); if d.is_empty(): return {}
	var keep := [b.stack, b._t0]; b.stack = []; b._slot_cache.clear(); var c: Dictionary = b._add(d); if c.is_empty(): b.stack = keep[0]; b._t0 = keep[1]; return {}
	b._slot_cache.clear(); var n: int = b.open_blanks(c).size(); b.stack = keep[0]; b._t0 = keep[1]; b._slot_cache.clear()
	return {"c": c, "open": n, "text": "" if n > 0 or t == "LIGHT" else str(Phraseology.controller(b.pos, b.ac, [b._public(c)], {"book": true}).text)}

## Says this order at once when nothing is missing in it; else it opens, and the radio glass shows what is missing.
static func say(b: Node, t: String) -> void:
	b.touches += 1; if b.stack.size() != 1 or b.stack[0].t != t: b.clear(); b.pick(t)
	if b.stack.is_empty(): return
	if b.open_count() == 0: b.transmit()
