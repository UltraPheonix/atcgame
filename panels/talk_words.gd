extends RefCounted
## The words of the radio glass of a desk (panels/talk_page.gd): which orders a desk has and where each one stands, what an order and every part of it is called, and why one is not possible now.
## An order is named by its type ("TAKEOFF"), a part of it by type and key ("TAKEOFF/heading"). What can be ordered comes from sim/commands.gd, what belongs into it from core/instruction_book.gd.

const P := Aircraft.Phase
## Which order comes first when a call has several: the one it is about
const LEAD := ["RADAR_CONTACT", "CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "HEADING", "ALTITUDE", "SPEED", "LUAW", "CONTINUE", "DIRECT", "APPROACH", "EXIT", "CONTACT", "GO_AROUND", "CANCEL_TAKEOFF", "CANCEL_APPROACH", "HOLD_POSITION", "CONTINUE_TAXI", "GIVE_WAY"]
## Every order of a desk, always in the same place: first what takes the place of the order chosen, then what goes with it.
const PLACES := {
	&"TWR": [["TAKEOFF", "LUAW", "CANCEL_TAKEOFF", "LAND", "CONTINUE", "GO_AROUND", "CROSS", "HOLD_POSITION", "CONTINUE_TAXI"], ["TAKEOFF/heading", "TAKEOFF/wake", "EXIT", "TRAFFIC", "WIND", "GIVE_WAY", "CONTACT", "ASK", "TELL_GEAR"]],
	&"GND": [["TAXI", "TAXI_GATE", "PUSHBACK", "HOLD_POSITION", "CONTINUE_TAXI"], ["GIVE_WAY", "CONTACT", "ASK"]],
	&"APP": [["DIRECT", "CANCEL_APPROACH"], ["RADAR_CONTACT", "HEADING", "ALTITUDE", "SPEED", "APPROACH", "TRAFFIC", "CONTACT", "ASK", "TELL_GEAR"]],
	&"DEL": [["CLEARANCE"], ["CONTACT"]]}
const METAL := ["ROGER", "STANDBY", "SAY_AGAIN", "LIGHT"]      ## these have a metal key under the glass
const ALONE := ["STANDBY", "SAY_AGAIN", "LIGHT"]               ## and these are said by themselves

const NAMES := {"TAKEOFF": "Cleared for take-off", "LUAW": "Line up and wait", "CANCEL_TAKEOFF": "Cancel take-off", "LAND": "Cleared to land", "CONTINUE": "Continue approach", "GO_AROUND": "Go around", "CROSS": "Cross runway", "HOLD_POSITION": "Hold position", "CONTINUE_TAXI": "Continue taxi",
	"TAKEOFF/heading": "Turn after take-off", "TAKEOFF/wake": "Wake turbulence", "EXIT": "Plan runway exit", "TRAFFIC": "Traffic information", "WIND": "Wind check", "GIVE_WAY": "Give way", "CONTACT": "Contact", "ASK": "Ask the crew", "TELL_GEAR": "Wheel check", "TAXI": "Taxi", "TAXI_GATE": "Taxi to stand", "PUSHBACK": "Push back",
	"DIRECT": "Direct to a fix", "CANCEL_APPROACH": "Cancel approach", "RADAR_CONTACT": "Radar contact", "HEADING": "Heading", "ALTITUDE": "Altitude", "SPEED": "Speed", "APPROACH": "Cleared approach", "CLEARANCE": "IFR clearance", "ROGER": "Roger", "STANDBY": "Stand by", "SAY_AGAIN": "Say again", "LIGHT": "Light signal"}
## "Take out the turn"
const OUT := {"RADAR_CONTACT": "the radar contact", "CANCEL_TAKEOFF": "the stop", "CANCEL_APPROACH": "the order", "GIVE_WAY": "the giving way", "STANDBY": "these words", "SAY_AGAIN": "these words", "TAKEOFF": "the take-off", "LUAW": "the line-up", "LAND": "the landing", "CONTINUE": "the approach", "GO_AROUND": "the go-around", "CROSS": "the crossing", "HOLD_POSITION": "the stop", "CONTINUE_TAXI": "the taxi order", "EXIT": "the exit", "TRAFFIC": "the traffic", "WIND": "the wind", "CONTACT": "the contact",
	"ASK": "the question", "TELL_GEAR": "the wheels", "TAXI": "the taxi order", "TAXI_GATE": "the taxi order", "PUSHBACK": "the push back", "DIRECT": "the fix", "HEADING": "the turn", "ALTITUDE": "the altitude", "SPEED": "the speed", "APPROACH": "the approach", "CLEARANCE": "the clearance", "ROGER": "the roger", "LIGHT": "the signal",
	"TAKEOFF/heading": "the turn", "TAKEOFF/wake": "the wake", "LAND/exit": "the exit", "GO_AROUND/reason": "the reason"}
## A part that need not be said: what it is then
const NOTHING := {"TAKEOFF/heading": -1, "TAKEOFF/wake": ""}

## Headline above the choices for one part
const TITLES := {"runway": "Runway", "at": "At which taxiway", "CROSS/after": "After the crossing", "final": "Who is on final", "TAKEOFF/wake": "Wake turbulence of", "TAKEOFF/heading": "Heading after take-off", "wind": "Wind", "sequence": "Number in line", "follow": "Follow which plane", "follow_nm": "How far out is it",
	"approach": "Kind of approach", "traffic": "Who is on the runway", "exit": "Leave at which exit", "GO_AROUND/alt": "Climb to", "GO_AROUND/reason": "Say why", "CLEARANCE/alt": "First altitude", "APPROACH/alt": "Altitude until then", "TRAFFIC/alt": "How high is it", "HEADING/reason": "Vectors for what", "GIVE_WAY/side": "It comes from", "EXIT/side": "Turn to which side",
	"name": "Runway exit", "RADAR_CONTACT/nm": "Miles from the airport", "APPROACH/nm": "Miles from the runway", "TRAFFIC/nm": "Miles away", "RADAR_CONTACT/dir": "Where you see it", "TRAFFIC/dir": "Where it flies to", "info": "Information letter", "altimeter": "Altimeter", "turn": "Which way round", "ALTITUDE/way": "Climb or descend", "SPEED/way": "Faster or slower",
	"hdg": "Heading", "ft": "Altitude", "kt": "Speed", "until": "Until when", "fix": "Direct to which fix", "then": "What to do then", "sight": "What it can see", "kind": "Kind of approach", "pos": "Contact whom", "CONTACT/freq": "Frequency", "CLEARANCE/freq": "Departure frequency", "id": "Which plane", "clock": "Where it is", "to": "Give way to whom", "what": "Which question",
	"gear": "How the wheels look", "signal": "Light signal", "dest": "Destination", "sid": "Departure route", "cruise": "Later altitude", "CLEARANCE/after": "Minutes after departure", "squawk": "Radar code", "face": "Nose to which side", "expect": "Runway to expect", "entry": "Holding point", "route": "Taxi route", "short": "Hold short of", "stand": "Stand"}
## The same as a question, while it is missing: "Still missing: vectors for what?"
const MISSING := {"runway": "which runway?", "at": "at which taxiway?", "CROSS/after": "and then?", "final": "who is on final?", "TAKEOFF/wake": "wake of whom?", "TAKEOFF/heading": "which heading?", "wind": "the wind", "sequence": "number in line?", "follow": "follow whom?", "follow_nm": "how far out?", "approach": "which approach?", "traffic": "runway free?",
	"alt": "which altitude?", "HEADING/reason": "vectors for what?", "GIVE_WAY/side": "from which side?", "EXIT/side": "left or right?", "name": "which exit?", "nm": "how many miles?", "RADAR_CONTACT/dir": "where?", "TRAFFIC/dir": "where is it?", "info": "which letter?", "altimeter": "the altimeter", "turn": "left or right?", "ALTITUDE/way": "up or down?", "SPEED/way": "faster or slower?",
	"hdg": "which heading?", "ft": "which altitude?", "kt": "which speed?", "until": "until when?", "fix": "direct to where?", "then": "and then?", "sight": "what does it see?", "kind": "which approach?", "pos": "contact whom?", "freq": "which frequency?", "id": "which plane?", "clock": "where is it?", "TRAFFIC/nm": "where is it?", "to": "give way to whom?", "what": "which question?",
	"gear": "how do they look?", "signal": "which light?", "dest": "which airport?", "sid": "which departure?", "cruise": "which altitude later?", "CLEARANCE/after": "how many minutes?", "squawk": "the radar code", "face": "east or west?", "expect": "which runway?", "entry": "which holding point?", "route": "which way?", "short": "hold short of what?", "stand": "which stand?"}
## What can still be said with the order, on a key of its own
const ALSO := {"at": "Its taxiway", "entry": "Holding point", "CROSS/after": "After the crossing", "final": "Traffic on final", "TAKEOFF/wake": "Wake turbulence", "TAKEOFF/heading": "Turn after take-off", "wind": "Wind", "sequence": "Number in line", "follow": "Follow a plane", "follow_nm": "How far out it is", "approach": "Kind of approach", "traffic": "Traffic on runway",
	"exit": "Leave at an exit", "reason": "Say why", "short": "Hold short of", "side": "From which side", "alt": "Altitude", "freq": "Frequency", "turn": "Which way round", "altimeter": "Altimeter", "info": "Information letter"}

static func of(d: Dictionary, t: String, k: String, other := "") -> String: return str(d.get("%s/%s" % [t, k], d.get(k, other)))
static func title(t: String, k: String) -> String: return of(TITLES, t, k, k.capitalize())
static func missing(t: String, k: String) -> String: return of(MISSING, t, k, title(t, k).to_lower())
static func also(t: String, k: String) -> String: return of(ALSO, t, k, title(t, k))

## The name on the key of an order. d: what sim/commands.gd says about it, {} when it does not offer it now
static func name_of(d: Dictionary, id := "", next := "") -> String:
	var t: String = id if id != "" else str(d.t); if str(d.get("label", "")) in ["Correct the clearance", "Pull back with a tug"]: return str(d.label)
	if t == "CONTACT": var to := next if next != "" else str(d.get("cmd", {}).get("pos", "")); return "Contact " + PanelCommon.desk_name(StringName(to)) if to != "" else "Contact"
	return NAMES.get(t, t.capitalize())

## Why this plane cannot be told this now, when the simulation does not even offer it. It goes on after the name of the order: "Hold position: it is in the air"
static func why_not(t: String, a: Aircraft) -> String:
	var up := not a.on_ground; var still := a.phase in [P.PARKED, P.ARRIVED]
	match t.get_slice("/", 0):
		"TAKEOFF", "LUAW": return "it came to land" if a.is_arrival else "it is in the air already" if up else "it is not at the runway yet"
		"CANCEL_TAKEOFF": return "it is in the air already" if up and not a.is_arrival else "it is not taking off"
		"LAND", "CONTINUE", "GO_AROUND", "EXIT": return "it is leaving" if not a.is_arrival else "it is on the ground" if not up else "it does not come in to land yet"
		"CROSS": return "it is in the air" if up else "no runway lies in its way"
		"HOLD_POSITION", "CONTINUE_TAXI", "GIVE_WAY": return "it is in the air" if up else "it stands at its gate" if still else "it is rolling on the runway"
		"TAXI": return "it goes to its stand" if a.is_arrival else "it must be pushed back first"
		"TAXI_GATE": return "it is on its way out" if not a.is_arrival else "it is there already"
		"PUSHBACK": return "it has just come in" if a.is_arrival else "it is off its gate already"
		"TRAFFIC": return "nobody is near"
		"ASK": return "it stands at its gate" if still else "nobody hears you"
		"TELL_GEAR": return "its wheels are fine"
		"RADAR_CONTACT": return "you have said it already"
		"APPROACH", "CANCEL_APPROACH": return "it is leaving" if not a.is_arrival else "not yet"
		"LIGHT": return "it hears you on the radio" if a.controller == &"TWR" else "the lamp is at Tower"
		"CLEARANCE": return "it needs none now"
	return "not possible for it now"

# ------------------------------------------------------------------ whom, and what was said
const SHORT_POS := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Center"}
static func many(n: int, one: String) -> String: return "%d %s%s" % [n, one, "" if n == 1 else "s"]

## "Airbus A330, at A1"
static func kind_of(a: Aircraft) -> String:
	var t := StripLogic.type_name(a.type); var w: String = load("res://panels/work_answers.gd").doing(a)
	match a.phase:
		P.PARKED: w = "at gate " + a.stand
		P.LINED_UP: w = "on runway " + a.assigned_runway
		P.TAKEOFF_ROLL: w = "rolling on " + a.assigned_runway
		P.FINAL: w = many(maxi(roundi(PanelCommon.final_nm(a)), 0), "mile") + " out"
		P.VACATING, P.HOLD_SHORT, P.TAXI_OUT: if a.request == &"CROSS" and Phraseology.hold_point(a) != "": w = "short of %s at %s" % [StripLogic.cross_runway(a), Phraseology.hold_point(a)]
		P.CLIMB, P.ARRIVAL, P.GO_AROUND: w += ", " + StripLogic.feet(snappedf(a.alt(), 100.0))
	return t + ", " + w

## The last thing a plane said on this frequency, {} = nothing
static func last_of(a: Aircraft, pos: StringName) -> Dictionary:
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1): var m: Dictionary = Radio.log[i]; if int(m.get("ac_id", -1)) == a.id and m.get("from", "") == "PILOT" and m.pos == pos: return m
	return {}
## Without the names both begin with: "Ready to cross, please."
static func short(t: String, a: Aircraft) -> String:
	var said := Phraseology.callsign_text(a)
	for i in 2: for n: String in ["Halden Tower", "Halden Ground", "Halden Approach", "Halden Departure", "Halden Delivery", "Tower", "Ground", "Approach", "Delivery", said, a.callsign, "hello", "good evening", "good morning", "good afternoon"]:
		if t.to_lower().begins_with(n.to_lower() + ","): t = t.substr(n.length() + 1).strip_edges()
	t = tidy(t.trim_suffix(", " + said + ".").trim_suffix(", " + said)); return t.left(1).to_upper() + t.substr(1)
## Spelled as everywhere on the glass
static func tidy(t: String) -> String: return t.replace("takeoff", "take-off").replace("Takeoff", "Take-off")
## "Has to be pushed back first" in the middle of a line. Names keep their large letters.
static func lower(t: String) -> String: return t if t.length() > 1 and t[1] == t[1].to_upper() and t[1] != " " and t[1] != "'" else t.left(1).to_lower() + t.substr(1)
## A text in at most n lines, never cut in the middle of a thought: where it does not fit whole, what was said last is left out. [] = not even the first part fits
static func whole(t: String, w: float, fs: int, n: int, quote := false) -> Array:
	var parts := Array(t.split(", "))
	while not parts.is_empty():
		var s: String = ", ".join(parts); if parts.size() > 1 or t.ends_with("."): s = s.trim_suffix(".") + ("." if t.ends_with(".") else "")
		var l := Array(UiKit.wrap("\u201c%s\u201d" % s if quote else s, w, fs)); if l.size() <= n and l.all(func(q): return UiKit.width(q, fs) <= w): return l
		parts.pop_back()
	return []
## What a plane has said: whole, else without the names it begins with, else a little smaller. [lines, size of the letters]
static func quote(t: String, a: Aircraft, w: float, n: int) -> Array:
	for q: Array in [[tidy(t), 26], [short(t, a), 26], [short(t, a), 23]]: var l := Array(UiKit.wrap("\u201c%s\u201d" % q[0], w, q[1])); if l.size() <= n: return [l, q[1]]
	return [whole(short(t, a), w, 23, n, true), 23]
static func first(t: String) -> String: return t.left(1).to_upper() + t.substr(1)
## The radio of this desk is dead: does the other one still work?
static func way_out(pos: StringName) -> String:
	var b: Building = Game.building; var main: bool = str(b.radio_sel.get(pos, "MAIN")) == "MAIN"; var c := "radio_stby" if main else "radio_main"
	if not b.live(c) or b.faults.has(c) or not main and b.server_for("voice") == "": return "Both radios are dead"
	return "Change to the %s radio" % ("standby" if main else "main")
