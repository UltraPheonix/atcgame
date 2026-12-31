class_name InstructionBook
extends RefCounted
## Every instruction as a sentence with blanks. The command screen shows the blanks, the player fills them in, this file knows
## what may go in each one, where in the tower to find it, whether it was right, and the exact words.
##
##   slots(cmd, ac, pos)       what still has to be decided for this instruction, in speaking order
##   truth(cmd, ac, pos)       the right values, worked out from the live situation; told = the height given in the same call, see told()
##   complete(cmd, ac, pos)    cmd with every blank filled correctly (AI controllers, trainee help)
##   check(cmd, ac, pos)       what is wrong, out of date or left out
##   phrase(cmd, ac, pos)      the words, as a Phraseology.render template. blanks = true keeps [[key]] where something is missing
##   question(issue)           what the pilot asks when something needed was left out
##   grade(cmds, ac, pos, s)   points for one transmission
##   known(cmd, ac, pos)       only what a computer in the tower could fill in by itself (help level "controller")
##   tokens(cmd, ac, pos)      the sentence cut into words, filled blanks and open blanks, for the command screen
##   why(cmd, key)             one line for a trainee: why the pilot needs this
##   ESSENTIAL                 without these the crew cannot do anything and asks first
##
## A slot never gives the answer away: whether it is shown depends only on what the player chose, never on the truth.

const HELP := ["trainee", "controller", "expert"]   ## Settings "game/help": filled in for you | you fill in every blank | no notes, more points
## Without these the crew cannot carry the instruction out: they ask, and do nothing until they know.
const ESSENTIAL := {"CLEARANCE": ["sid", "alt", "squawk"], "PUSHBACK": ["face"], "TAXI": ["runway", "entry", "route"], "TAXI_GATE": ["stand", "route"], "GIVE_WAY": ["to"], "CROSS": ["runway"], "LUAW": ["runway"],
	"TAKEOFF": ["runway"], "LAND": ["runway"], "EXIT": ["name"], "HEADING": ["hdg"], "ALTITUDE": ["ft"], "SPEED": ["kt"], "DIRECT": ["fix"], "APPROACH": ["kind", "runway"], "CONTACT": ["pos"], "TRAFFIC": ["id"], "LIGHT": ["signal"], "ASK": ["what"], "TELL_GEAR": ["gear"]}
const HELP_FACTOR := {"trainee": 1.0, "controller": 1.5, "expert": 2.0}
const APPROACH := {"ILS": "ILS", "RNAV": "RNAV", "VIS": "visual"}
const URGENT := ["GO_AROUND", "CANCEL_TAKEOFF", "HOLD_POSITION"]  ## one touch, always pre-filled: no form to fill in when seconds count
const P := Aircraft.Phase

const WHERE := {
	"strip": "Flight strip", "wind": "Wind display", "weather": "Weather screen", "atis": "ATIS panel", "radar": "Radar", "surface": "Surface radar",
	"window": "Out of the window", "runways": "Runway panel", "card": "Frequency card", "you": "Your decision",
}

# ------------------------------------------------------------------ the blanks
static func _s(key: String, label: String, kind: String, where: String, options := [], sticky := false, optional := false) -> Dictionary:
	return {"key": key, "label": label, "kind": kind, "where": WHERE[where], "options": options, "sticky": sticky, "optional": optional}

static func _o(value: Variant, label: String, note := "") -> Dictionary:
	return {"value": value, "label": label, "note": note}

static func _rwys(ac: Aircraft) -> Array:
	var use: Array = Sim.rwy_config.arr if ac.is_arrival else Sim.rwy_config.dep
	return Airport.RWY.keys().map(func(r): return _o(r, r, "In use" if r in use else ""))

static func _letters() -> Array:
	return range(26).map(func(i): return _o(String.chr(65 + i), String.chr(65 + i)))

static func _freqs() -> Array:
	return Airport.FREQ.keys().filter(func(p): return p != &"ATIS").map(func(p): return _o(Airport.FREQ[p], Airport.FREQ[p]))

static func _kinds() -> Array:
	return [_o("ILS", "ILS"), _o("RNAV", "RNAV"), _o("VIS", "Visual")]

static func _others(ac: Aircraft, f: Callable) -> Array:
	return Sim.aircraft.filter(func(o): return o != ac and f.call(o)).map(func(o): return _o(o.callsign, o.callsign, AircraftTypes.get_type(o.type).name))

static func _final_traffic() -> Array:
	return [_o(0, "None")] + range(1, 11).map(func(n): return _o(n, "%d mile final" % n))

static func slots(cmd: Dictionary, ac: Aircraft, pos: StringName) -> Array:
	var rw := str(cmd.get("runway", ""))
	match str(cmd.get("t", "")):
		"CLEARANCE":
			var dests := {}
			if ac.destination != "": dests[ac.destination] = ac.dest_name
			for o in Sim.aircraft:
				if not o.is_arrival and o.destination != "" and dests.size() < 6: dests[o.destination] = o.dest_name
			var fl := range(-4, 5).map(func(k): return ac.cruise_fl + k * 10).filter(func(v): return v >= 30 and v <= 430)
			return [_s("dest", "Cleared to", "choice", "strip", _sorted(dests.keys().map(func(k): return _o(k, k, dests[k])))),
				_s("sid", "Departure", "choice", "strip", Airport.DEP_FIXES.keys().map(func(k): return _o(Airport.DEP_FIXES[k].sid, Airport.DEP_FIXES[k].sid, k))),
				_s("alt", "Climb to", "altitude", "strip", [3000, 4000, 5000, 6000, 7000].map(func(a): return _o(a, "%d,000" % (a / 1000)))),
				_s("cruise", "Expect", "choice", "strip", fl.map(func(v): return _o(v, "FL%03d" % v if v >= 180 else "%d,000" % (v / 10)))),
				_s("after", "Minutes after departure", "choice", "strip", [5, 10, 15].map(func(m): return _o(m, "%d min" % m)), true),
				_s("freq", "Departure frequency", "choice", "card", _freqs(), true),
				_s("squawk", "Squawk", "code", "strip")]
		"PUSHBACK":
			if ac.phase != P.PARKED: return []   # a tug pulls a stuck aircraft back: nothing to fill in
			return [_s("face", "Nose will face", "choice", "surface", [_o("E", "East"), _o("W", "West")]),
				_s("expect", "Expect runway", "runway", "runways", _rwys(ac), true),
				_s("info", "ATIS information", "letter", "atis", _letters(), true)]
		"TAXI":
			var en: Array = Airport.entries(rw) if Airport.RWY.has(rw) else []
			return [_s("runway", "Runway", "runway", "runways", _rwys(ac), true),
				_s("entry", "Holding point", "choice", "surface", en.map(func(e): return _o(e.name, e.name, "%d m available" % roundi(e.remaining)))),
				_s("route", "Taxi via", "route", "surface"),
				_s("short", "Hold short of", "choice", "surface", _short_options(), false)]
		"TAXI_GATE":
			return [_s("stand", "Stand", "choice", "strip"), _s("route", "Taxi via", "route", "surface"), _s("short", "Hold short of", "choice", "surface", [_o("", "Nothing")] + _short_options())]
		"GIVE_WAY":
			return [_s("to", "Give way to", "traffic", "window", _others(ac, func(o): return o.on_ground and not o.phase in [P.PARKED, P.ARRIVED])),
				_s("side", "Coming from", "choice", "window", [_o("ahead", "Ahead"), _o("left", "Left"), _o("right", "Right")])]
		"CROSS":
			return [_s("runway", "Runway", "runway", "surface", _rwys(ac))] + _where_it_holds(ac, rw) + [
				_s("after", "Then", "choice", "you", [_o("", "Continue"), _o("short", "Hold short of the next runway"), _o("ground", "Contact Ground")])]
		"LUAW":
			return [_s("runway", "Runway", "runway", "surface", _rwys(ac))] + _where_it_holds(ac, rw) + [
				_s("final", "Traffic on final", "choice", "radar", _final_traffic())]
		"TAKEOFF":
			return [_s("wake", "Wake caution, behind", "traffic", "radar", [_o("", "None")] + _others(ac, func(o): return not o.is_arrival and not o.on_ground)),
				_s("final", "Traffic on final", "choice", "radar", _final_traffic()),
				_s("heading", "After takeoff", "heading", "strip", [_o(-1, "Fly the departure"), _o(-2, "Runway heading")]),
				_s("wind", "Wind", "wind", "wind", [], true),
				_s("runway", "Runway", "runway", "surface", _rwys(ac))] + _where_it_holds(ac, rw)
		"CONTINUE", "LAND":
			var out := [_s("sequence", "Number", "choice", "radar", range(1, 6).map(func(n): return _o(n, str(n))))]
			if int(cmd.get("sequence", 1)) > 1:
				out.append(_s("follow", "Follow", "traffic", "radar", _others(ac, func(o): return o.is_arrival and not o.on_ground)))
				out.append(_s("follow_nm", "Traffic's distance", "miles", "radar"))
			out.append(_s("approach", "Approach", "choice", "radar", _kinds()))
			out.append(_s("runway", "Runway", "runway", "radar", _rwys(ac)))
			if cmd.t == "LAND": out.append(_s("wind", "Wind", "wind", "wind", [], true))
			out.append(_s("traffic", "Traffic on the runway", "choice", "window", [_o("", "None"), _o("departing", "Departing"), _o("landing", "Rolling out"), _o("crossing", "Crossing")]))
			if cmd.t == "LAND": out.append(_s("exit", "Leave at", "choice", "you", Airport.exits(rw).map(func(e): return _o(e.name, e.name)) if Airport.RWY.has(rw) else [], false, true))
			return out
		"GO_AROUND":
			return [_s("alt", "Climb to", "altitude", "you", [2000, 3000, 4000].map(func(a): return _o(a, "%d,000" % (a / 1000)))),
				_s("reason", "Because", "choice", "you", [_o("runway", "Runway occupied"), _o("spacing", "Too close behind"), _o("unstable", "Not lined up"), _o("closed", "Runway closed")], false, true)]
		"EXIT":
			return [_s("side", "Turn", "choice", "surface", [_o("left", "Left"), _o("right", "Right")]), _s("name", "At", "choice", "surface", Airport.exits(ac.approach_runway).map(func(e): return _o(e.name, e.name)) if Airport.RWY.has(ac.approach_runway) else [])]
		"RADAR_CONTACT":
			return [_s("nm", "Miles from the airport", "miles", "radar"), _s("dir", "Direction", "choice", "radar", Array(Phraseology.COMPASS).map(func(d): return _o(d, String(d).capitalize()))),
				_s("info", "ATIS information", "letter", "atis", _letters(), true), _s("altimeter", "Altimeter", "altimeter", "weather", [], true)] \
				+ ([_s("approach", "Expect approach", "choice", "weather", _kinds(), true), _s("runway", "To runway", "runway", "runways", _rwys(ac), true)] if ac.is_arrival else [])
		"HEADING":
			return [_s("turn", "Turn", "choice", "radar", [_o("L", "Left"), _o("R", "Right"), _o("", "Fly heading")]), _s("hdg", "Heading", "heading", "you"),
				_s("reason", "For", "choice", "you", ([_o("final", "Vectors to final")] if ac.is_arrival else [_o("climb", "Climb")]) + [_o("spacing", "Spacing"), _o("traffic", "Traffic"), _o("weather", "Weather")])]
		"ALTITUDE":
			return [_s("way", "Go", "choice", "radar", [_o("climb", "Climb"), _o("descend", "Descend"), _o("stay", "Stay at")]), _s("ft", "Altitude", "altitude", "you"),
				_s("altimeter", "Altimeter", "altimeter", "weather", [], true)]
		"SPEED":
			if float(cmd.get("kt", 0.0)) < 0.0: return [_s("kt", "Speed", "speed", "you")]
			return [_s("way", "Go", "choice", "radar", [_o("reduce", "Reduce"), _o("increase", "Increase"), _o("stay", "Stay at")]), _s("kt", "Speed", "speed", "you"),
				_s("until", "Until", "choice", "you", [_o("advised", "Advised")] + ([_o("five", "Five mile final")] if ac.is_arrival else [_o("ten", "Leaving 10,000")]))]
		"DIRECT":
			return [_s("fix", "Direct", "choice", "radar", Airport.FIXES.keys().map(func(k): return _o(k, k))),
				_s("then", "Then", "choice", "strip", [_o("arrival", "Resume the arrival"), _o("vectors", "Expect vectors to final")] if ac.is_arrival else [_o("departure", "Resume the departure"), _o("filed", "As filed")])]
		"APPROACH":
			var out := [_s("nm", "Miles from the runway", "miles", "radar")]
			if str(cmd.get("kind", "")) != "VIS": out.append(_s("alt", "Maintain until established", "altitude", "radar"))
			else: out.append(_s("sight", "In sight", "choice", "window", [_o("field", "The airport"), _o("traffic", "Traffic ahead")]))
			return out + [_s("kind", "Approach", "choice", "weather", _kinds()), _s("runway", "Runway", "runway", "runways", _rwys(ac))]
		"CONTACT":
			return [_s("pos", "Contact", "choice", "you", Airport.FREQ.keys().filter(func(p): return p != &"ATIS" and p != pos).map(func(p): return _o(p, String(Airport.RADIO_NAMES[p]).get_slice(" ", 1)))),
				_s("freq", "Frequency", "choice", "card", _freqs())]
		"TRAFFIC":
			var about := Phraseology.find_aircraft(int(cmd.get("id", -1)))
			return [_s("id", "About", "traffic", "radar", _others(ac, func(o): return not o.on_ground or ac.on_ground or o.phase in [Aircraft.Phase.LINED_UP, Aircraft.Phase.TAKEOFF_ROLL, Aircraft.Phase.LANDING_ROLL]).map(func(o): return _o(Phraseology.find_aircraft(o.value).id, o.label, o.note))),
				_s("clock", "O'clock", "clock", "radar", range(1, 13).map(func(n): return _o(n, str(n)))), _s("nm", "Miles", "miles", "radar"),
				_s("dir", "Heading", "choice", "radar", Array(Phraseology.COMPASS).map(func(d): return _o(d, String(d).capitalize() + "bound")))] + ([] if about != null and about.on_ground else [_s("alt", "Altitude", "altitude", "radar")])
		"ASK": return [_s("what", "Question", "choice", "you", [_o("nature", "What is wrong?"), _o("souls", "How many people, how much fuel?"), _o("plan", "What do you want to do?"), _o("help", "What help do you need?")])]
		"TELL_GEAR": return [_s("gear", "Nose wheel", "choice", "window", [_o("down", "Looks down"), _o("up", "Not down"), _o("unseen", "I cannot see it")])]
		"LIGHT":
			var g := not ac.on_ground
			return [_s("signal", "Light signal", "choice", "you", [_o("steady_green", "Steady green", "Cleared to land" if g else "Cleared for takeoff"), _o("flashing_green", "Flashing green", "Return for landing" if g else "Cleared to taxi"),
				_o("steady_red", "Steady red", "Keep circling" if g else "Stop"), _o("flashing_red", "Flashing red", "Do not land" if g else "Clear the runway"), _o("flashing_white", "Flashing white", "No meaning in flight" if g else "Back to the stand")])]
	return []

static func _sorted(a: Array) -> Array:
	a.sort_custom(func(x, y): return str(x.label) < str(y.label))
	return a

static func _short_options() -> Array:
	return Airport.RWY.keys().map(func(r): return _o(r, r))

## The taxiway is only asked for while the plane stands at a line. One that is lined up already, or is still far away, has none to name.
static func _where_it_holds(ac: Aircraft, rw: String) -> Array:
	return [_s("at", "At taxiway", "choice", "surface", _hold_options(rw))] if ac.phase != P.LINED_UP and Phraseology.hold_point(ac) != "" else []
static func _hold_options(rw: String) -> Array:
	var pair: String = Airport.RWY[rw].pair if Airport.RWY.has(rw) else rw
	var seen := {}
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind == "hold" and (n.pair == pair or not Airport.PAIRS.has(pair)): seen[String(id).get_slice("_", 1)] = true
	var names := seen.keys(); names.sort()
	return names.map(func(k): return _o(k, k))

# ------------------------------------------------------------------ the right answers
## Only holds keys that have a right answer. A decision that is the player's to make (which heading, which exit) is not in here.
## The height that this call gives with ALTITUDE, 0 = none: "maintain until established" then means that one, and not the one from the call before.
static func told(cmds: Array) -> float:
	for c in cmds: if c.t == "ALTITUDE" and c.get("ft") != null: return float(c.ft)
	return 0.0

static func truth(cmd: Dictionary, ac: Aircraft, pos: StringName, told_ft := 0.0) -> Dictionary:
	var rw := str(cmd.get("runway", ""))
	var home := (ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway) if ac.is_arrival else ac.assigned_runway
	if home == "": home = Startup.landing() if ac.is_arrival else Startup.leaving()
	var kind := str(cmd.get("t", "")); var use: Array = Sim.rwy_config.arr if ac.is_arrival else Sim.rwy_config.dep
	if kind in (["APPROACH", "RADAR_CONTACT"] if ac.is_arrival else ["TAXI", "PUSHBACK"]) and not use.is_empty() and not home in use:
		# the airport was turned round after this flight got its runway: the one in use now is right for a new way or a new approach. Who stands at the old one, or flies towards it, may still use it
		if rw in use: home = rw
		elif ac.approach_runway == "" or not ac.is_arrival: home = str(use[0])
	match kind:
		"CLEARANCE":
			var plan: Dictionary = ac.tags.get("plan", {})
			return {"dest": ac.destination, "sid": plan.get("sid", Airport.DEP_FIXES.get(ac.fix, {}).get("sid", ac.sid)), "alt": int(plan.get("alt", ac.initial_alt)), "cruise": int(plan.get("cruise", ac.cruise_fl)),
				"after": 10, "freq": Airport.FREQ[&"APP"], "squawk": str(plan.get("squawk", ac.squawk))}
		"PUSHBACK":
			return {"expect": home, "info": str(Sim.atis.letter)}
		"TAXI":
			var x := Phraseology._first_crossing(cmd.get("route", []))
			return {"runway": home, "short": _near_side(x, ac) if x != "" else (rw if rw != "" else home)}
		"TAXI_GATE":
			var x := Phraseology._first_crossing(cmd.get("route", []))
			return {"short": _near_side(x, ac) if x != "" else ""}
		"GIVE_WAY":
			var o := Phraseology.find_aircraft(str(cmd.get("to", "")))
			if o == null: return {}
			var a := Units.turn(ac.heading, Units.bearing(ac.pos, o.pos))
			return {"side": "ahead" if absf(a) < 30.0 else ("right" if a > 0.0 else "left")}
		"CROSS":
			var pair := _crossing_ahead(ac)
			if pair == "": return {}
			var out := {"runway": _near_side(pair, ac)}
			var at := Phraseology.hold_point(ac, pair)
			if at != "": out["at"] = at
			return out
		"LUAW", "TAKEOFF":
			var out := {"runway": home}
			var pair: String = Airport.RWY[home].pair if Airport.RWY.has(home) else ""
			var at := Phraseology.hold_point(ac, pair)
			if at != "" and ac.phase != P.LINED_UP: out["at"] = at
			out["final"] = _nearest_on_final(home, ac)
			if cmd.t == "TAKEOFF": out["wind"] = wind_now(); out["wake"] = _wake_ahead(ac, home)
			return out
		"CONTINUE", "LAND":
			var ahead := Phraseology._ahead_on_final(ac, home)
			var out := {"sequence": ahead.size() + 1, "runway": home, "traffic": _on_runway(home, ac)}
			if ac.approach_kind != "": out["approach"] = ac.approach_kind
			if not ahead.is_empty(): out["follow"] = ahead[0].callsign; out["follow_nm"] = Phraseology.distance_out(ahead[0], home)
			if cmd.t == "LAND": out["wind"] = wind_now()
			return out
		"GO_AROUND": return {"alt": 3000}
		"EXIT":
			var side := Phraseology._exit_side(str(cmd.get("name", "")))
			return {"side": side} if side in ["left", "right"] else {}
		"RADAR_CONTACT":
			var out := {"nm": maxi(1, roundi(Units.dist_nm(ac.pos, Airport.TOWER_POS))), "dir": Phraseology.compass_word(Units.bearing(Airport.TOWER_POS, ac.pos)), "info": str(Sim.atis.letter), "altimeter": altimeter_now()}
			if ac.is_arrival: out["runway"] = home; out["approach"] = _approach_for(str(cmd.get("approach", "")), "VIS")
			return out
		"HEADING":
			var a := Units.turn(ac.heading, float(cmd.get("hdg", ac.heading)))
			return {"turn": "" if absf(a) < 3.0 else ("R" if a > 0.0 else "L")}
		"ALTITUDE":
			var d := float(cmd.get("ft", ac.alt())) - ac.alt()
			return {"way": "stay" if absf(d) < 200.0 else ("climb" if d > 0.0 else "descend"), "altimeter": altimeter_now()}
		"SPEED":
			var d := float(cmd.get("kt", ac.ias)) - ac.ias
			return {"way": "stay" if absf(d) < 6.0 else ("increase" if d > 0.0 else "reduce")} if float(cmd.get("kt", 0.0)) >= 0.0 else {}
		"DIRECT":
			if not ac.is_arrival: return {"then": "departure" if str(cmd.get("fix", "")) == ac.fix or ac.sid != "" else "filed"}
			return {"then": "arrival" if Airport.ARR_FIXES.has(str(cmd.get("fix", ""))) else "vectors"}
		"APPROACH":
			var out := {"nm": Phraseology.distance_out(ac, rw if Airport.RWY.has(rw) else home), "runway": home}
			if str(cmd.get("kind", "")) != "VIS": out["alt"] = int(told_ft if told_ft > 0.0 else ac.asg_alt if ac.asg_alt > 0.0 else snappedf(ac.alt(), 100.0))
			else: out["sight"] = "field"
			if not Sim.wx.is_vmc(): out["kind"] = _approach_for(str(cmd.get("kind", "")), "ILS")
			return out
		"CONTACT":
			var to := StringName(str(cmd.get("pos", "")))
			return {"freq": Airport.FREQ[to]} if Airport.FREQ.has(to) else {}
		"TRAFFIC":
			var o := Phraseology.find_aircraft(int(cmd.get("id", -1)))
			if o == null: return {}
			var c := int(round(fposmod(Units.turn(ac.track if ac.gs > 5.0 else ac.heading, Units.bearing(ac.pos, o.pos)), 360.0) / 30.0))
			var seen := {"clock": 12 if c % 12 == 0 else c, "nm": maxi(1, roundi(Units.dist_nm(ac.pos, o.pos))), "dir": Phraseology.compass_word(o.track)}
			if not o.on_ground: seen.alt = int(snappedf(o.alt(), 100.0))
			return seen
	return {}

## In cloud the ILS or the RNAV will do, in good weather any of them: what was said stands when it can be flown, else the usual one.
static func _approach_for(said: String, usual: String) -> String:
	if said in ["ILS", "RNAV"] or (said == "VIS" and Sim.wx.is_vmc()): return said
	return usual if Sim.wx.is_vmc() else "ILS"

## The wind as the top bar shows it (panels/status_bar.gd): the average, not this second.
static func wind_now() -> Dictionary:
	var w: Variant = Sim.get("weather")
	if not w is WeatherModel: return wind_live()
	if w.mean_kt < 2.5: return {"dir": 0, "kt": 0, "gust": 0}
	var d := int(snappedf(fposmod(w.mean_dir, 360.0), 10.0))
	return {"dir": 360 if d == 0 else d, "kt": roundi(w.mean_kt), "gust": roundi(w.mean_gust) if w.mean_gust > w.mean_kt + 4.0 else 0}

## The wind of this second: what the needles show and what a wind check says.
static func wind_live() -> Dictionary:
	var w := Sim.wx
	if w.wind_kt < 2.5: return {"dir": 0, "kt": 0, "gust": 0}
	var d := int(snappedf(fposmod(w.wind_dir, 360.0), 10.0))
	return {"dir": 360 if d == 0 else d, "kt": roundi(w.wind_kt), "gust": roundi(w.gust_kt) if w.gust_kt > w.wind_kt + 5.0 else 0}

static func altimeter_now() -> int:
	return roundi(Sim.wx.altimeter * 100.0)

## The name of a runway pair as painted on the side the aircraft comes from in the direction in use ("27L" for "09R/27L" on a west flow).
static func _near_side(pair: String, _ac: Aircraft = null) -> String:
	var both := Array(pair.split("/"))
	for r in both:
		if r in Sim.rwy_config.arr or r in Sim.rwy_config.dep: return r
	return Phraseology.pair_runway(pair)

## The runway pair this aircraft has to cross next: on its route, else the one it stands in front of, else the runway between it and the terminal.
static func _crossing_ahead(ac: Aircraft) -> String:
	var on := Airport.pair_of(ac.pos)
	for n in ac.taxi_nodes:
		var d: Dictionary = Airport.nodes.get(str(n), {})
		if d.get("kind", "") in ["hold", "runway"] and d.pair != on and not (ac.is_arrival and ac.approach_runway != "" and d.pair == Airport.RWY[ac.approach_runway].pair): return d.pair
	var near := _hold_pair(ac)
	var landed: String = Airport.RWY[ac.approach_runway].pair if ac.is_arrival and Airport.RWY.has(ac.approach_runway) else ""
	if near != "" and near != landed: return near
	if landed != "" and Airport.PAIRS[landed].z < -600.0 and ac.pos.z < -400.0: return "09R/27L"
	return ""

static func _hold_pair(ac: Aircraft) -> String:
	var best := ""; var bd := 150.0
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind == "hold" and Units.dist_h(n.p, ac.pos) < bd: bd = Units.dist_h(n.p, ac.pos); best = n.pair
	return best

static func _nearest_on_final(rw: String, me: Aircraft) -> int:
	if not Airport.RWY.has(rw): return 0
	var best := 99.0
	for o in Sim.aircraft:
		if o == me or o.phase != P.FINAL or (o.approach_runway if o.approach_runway != "" else o.assigned_runway) != rw: continue
		var d := -Airport.rwy_local(rw, o.pos).x / Units.M_PER_NM
		if d > 0.0: best = minf(best, d)
	return clampi(roundi(best), 1, 10) if best <= 10.0 else 0

static func _wake_ahead(ac: Aircraft, rw: String) -> String:
	if not Airport.RWY.has(rw) or ac.wake() == "H": return ""
	for o in Sim.aircraft:
		if o == ac or o.is_arrival or o.on_ground or not o.wake() in ["H", "J"] or o.assigned_runway != rw: continue
		if Units.dist_nm(o.pos, Airport.RWY[rw].end) < 6.0: return o.callsign
	return ""

static func _on_runway(rw: String, me: Aircraft) -> String:
	if not Airport.RWY.has(rw): return ""
	for o in Sim.aircraft:
		if o == me or not o.on_ground or Airport.pair_of(o.pos) != Airport.RWY[rw].pair: continue
		if o.phase in [P.LINED_UP, P.TAKEOFF_ROLL]: return "departing"
		return "landing" if o.phase in [P.LANDING_ROLL, P.VACATING] else "crossing"
	return ""

static func complete(cmd: Dictionary, ac: Aircraft, pos: StringName, told_ft := 0.0) -> Dictionary:
	var out := cmd.duplicate(true)
	for i in 3: # later blanks can depend on earlier ones
		var t := truth(out, ac, pos, told_ft)
		for s in slots(out, ac, pos):
			if not out.has(s.key) and t.has(s.key): out[s.key] = t[s.key]
	for s in slots(out, ac, pos): # decisions nobody made yet: the first sensible choice
		if out.has(s.key) or s.optional: continue
		match s.key:
			"reason": out.reason = "final" if ac.is_arrival else "climb"
			"until": out.until = "advised"
			"heading": out.heading = -1
			"after": out.after = ""
			"kind": out.kind = "VIS" if Sim.wx.is_vmc() else "ILS"
			"approach": out.approach = "ILS"
			"sequence": out.sequence = 1
	return out

## What a computer in the tower could fill in: the flight plan as printed on the strip (mistakes included), the runway the flight was given,
## where the radar sees it, and whatever follows from a choice already made. Never a judgement, a look out of the window or a decision.
static func known(cmd: Dictionary, ac: Aircraft, pos: StringName, told_ft := 0.0) -> Dictionary:
	var t := truth(cmd, ac, pos, told_ft); var out := {}
	var take := func(keys: Array) -> void:
		for k in keys: if t.has(k): out[k] = t[k]
	match str(cmd.get("t", "")):
		"CLEARANCE": out = {"dest": ac.destination, "sid": ac.sid if ac.sid != "" else t.sid, "cruise": ac.cruise_fl, "squawk": ac.squawk}
		"PUSHBACK": take.call(["expect"])
		"TAXI": take.call(["runway"])
		"TAXI_GATE": if ac.stand != "": out.stand = ac.stand
		"GIVE_WAY": take.call(["side"])
		"CROSS": take.call(["at"])
		"LUAW": take.call(["runway", "at"])
		"TAKEOFF": take.call(["runway", "at"]); out.heading = -1
		"CONTINUE", "LAND":
			take.call(["runway", "approach"])
			var o := Phraseology.find_aircraft(str(cmd.get("follow", "")))
			if o != null: out.follow_nm = Phraseology.distance_out(o, str(t.runway))
		"EXIT": take.call(["side"])
		"RADAR_CONTACT": take.call(["nm", "dir"])
		"HEADING": if cmd.has("hdg"): take.call(["turn"])
		"ALTITUDE": if cmd.has("ft"): take.call(["way"])
		"SPEED": if cmd.has("kt"): take.call(["way"])
		"APPROACH": take.call(["nm", "alt", "runway"])
		"CONTACT": take.call(["freq"])
		"TRAFFIC": take.call(["clock", "nm", "dir", "alt"])
	return out

const WHY := {
	"dest": "Both of you check it is the same flight plan.", "sid": "The departure route keeps climbing traffic apart.", "alt": "The first level that is free for them.", "cruise": "What to plan for if the radio fails.",
	"after": "When to climb by themselves if the radio fails.", "freq": "The next frequency, read from the card.", "squawk": "Radar finds the flight by this code.",
	"face": "The way the nose points decides which way it can taxi.", "expect": "The crew sets up the aircraft for this runway.", "info": "Shows they heard the latest weather.",
	"runway": "The one thing everybody must agree on.", "entry": "Closer entries leave less runway for takeoff.", "route": "Every taxiway in order, so nobody meets nose to nose.", "short": "They may not pass this line without you.",
	"stand": "Where the ground crew is waiting.", "to": "Name one aircraft, so there is no doubt who goes first.", "side": "Tells them where to look.", "at": "Proves that you know where they are.",
	"after_cross": "What happens on the other side.", "final": "Warns them that somebody is coming.", "wake": "Air behind a heavy aircraft can roll a smaller one over.", "heading": "Straight out unless you need them apart.",
	"wind": "The crew needs it to keep straight on the runway.", "sequence": "How many land before them, plus one.", "follow": "They keep their own distance if they know whom to follow.", "follow_nm": "Helps them find it out of the window.",
	"approach": "Must match what Approach cleared them for.", "traffic": "Tells them what they will see on the runway.", "exit": "Saves time if they know where to turn off.", "reason": "They fly better when they know why.",
	"name": "The next taxiway they can still make.", "nm": "Lets them check that you mean them.", "dir": "Lets them check that you mean them.", "altimeter": "Sets their altitude scale. Wrong means flying too low.",
	"turn": "The short way round, unless there is traffic.", "hdg": "The direction to fly from now on.", "way": "Climb or descend: said first so it is never mixed up.", "ft": "Keep 1,000 feet between two aircraft.",
	"kt": "Slower at the back opens a gap.", "until": "When they may choose their own speed again.", "fix": "A point on the map to fly to.", "then": "What to do after that point.",
	"sight": "A visual approach needs something to look at.", "kind": "In cloud only the ILS or RNAV will do.", "pos": "Whoever works the next part of the flight.", "id": "The one they could see or worry about.",
	"clock": "Twelve is straight ahead, three is to the right.", "signal": "For a crew that cannot hear you.",
}
static func why(cmd: Dictionary, key: String) -> String:
	return WHY.get("after_cross" if key == "after" and cmd.get("t") == "CROSS" else key, "")

## The command as Sim.execute wants it: the player names a runway from the side they see ("27L"), the simulation crosses the whole strip of tarmac.
static func to_sim(cmd: Dictionary) -> Dictionary:
	var out := cmd.duplicate(true)
	if out.get("t") == "CROSS" and Airport.RWY.has(out.get("runway", "")): out.runway = Airport.RWY[out.runway].pair
	if out.get("t") == "TAKEOFF" and float(out.get("heading", -1)) == -2.0 and Airport.RWY.has(out.get("runway", "")): out.heading = Airport.RWY[out.runway].hdg
	return out

# ------------------------------------------------------------------ was it right?
const RUNWAY_KEYS := ["runway", "short"]
const CLOSE := {"nm": 1.0, "follow_nm": 1.0, "alt": 200.0, "clock": 1.0, "final": 1.0}   ## how far off still counts as right

static func matches(key: String, given: Variant, right: Variant) -> bool:
	match key:
		"turn": if str(given) == "": return true # "fly heading 250" is always correct; the pilot takes the short way
		"runway": if str(given).contains("/"): return str(right) in str(given).split("/")
		"wind":
			var a: Dictionary = given; var b: Dictionary = right
			if absi(int(a.kt) - int(b.kt)) > 4: return false
			if int(b.kt) >= 5 and absf(Units.turn(a.dir, b.dir)) > 20.0: return false
			return (int(a.gust) > 0) == (int(b.gust) > 0) and absi(int(a.gust) - int(b.gust)) <= 6
		"altimeter": return absi(int(given) - int(right)) <= 1
		"clock": return absi(int(given) - int(right)) in [0, 1, 11]
	if CLOSE.has(key) and (given is int or given is float) and (right is int or right is float):
		if key == "final" and (int(given) == 0) != (int(right) == 0): return false
		return absf(float(given) - float(right)) <= maxf(CLOSE[key], float(right) * 0.1 if key in ["nm", "follow_nm"] else 0.0)
	return str(given) == str(right)

## Somebody is close on that side, at about the same height: then the long way round is a good reason and no mistake.
static func _traffic_beside(ac: Aircraft, side: String) -> bool:
	return Sim.aircraft.any(func(o): return o != ac and not o.on_ground and Units.dist_nm(o.pos, ac.pos) < 8.0 and absf(o.alt() - ac.alt()) < 2000.0 and (Units.turn(ac.heading, Units.bearing(ac.pos, o.pos)) > 0.0) == (side == "R"))

## [{key, level, label, given, right}], worst first. level: danger (could put two aircraft in one place) | wrong | missing
static func check(cmd: Dictionary, ac: Aircraft, pos: StringName, told_ft := 0.0) -> Array:
	var out := []
	var t := truth(cmd, ac, pos, told_ft)
	for s in slots(cmd, ac, pos):
		var k: String = s.key
		if not cmd.has(k) or cmd[k] == null or (cmd[k] is Array and cmd[k].is_empty()):
			var nothing: bool = t.has(k) and (str(t[k]) == "" or (k == "final" and int(t[k]) == 0) or (k == "sequence" and int(t[k]) == 1)) or (k == "at" and not t.has(k)) # nowhere near a holding point: nothing to name
			if not s.optional and not nothing: out.append({"key": k, "level": "missing", "label": s.label, "given": null, "right": t.get(k), "t": cmd.t})
		elif k in ["entry", "at"] and not s.options.is_empty() and not s.options.any(func(o): return str(o.value) == str(cmd[k])):
			out.append({"key": k, "level": "wrong", "label": s.label, "given": cmd[k], "right": t.get(k, s.options[0].value), "t": cmd.t}) # that taxiway is not on this runway
		elif t.has(k) and not matches(k, cmd[k], t[k]) and not (k == "wind" and matches(k, cmd[k], wind_live())) and not (k == "turn" and str(t[k]) != "" and _traffic_beside(ac, str(t[k]))):
			var bad: bool = k in RUNWAY_KEYS and not (cmd.t in ["PUSHBACK", "RADAR_CONTACT"])
			bad = bad or (cmd.t in ["LAND", "TAKEOFF", "LUAW"] and k in ["traffic", "final", "sequence"] and str(cmd[k]) in ["", "0", "1"])
			out.append({"key": k, "level": "danger" if bad else "wrong", "label": s.label, "given": cmd[k], "right": t[k], "t": cmd.t})
	var rank := {"danger": 0, "wrong": 1, "missing": 2}
	out.sort_custom(func(a, b): return rank[a.level] < rank[b.level])
	return out

## What the pilot asks when something they need was left out. "" = they would not ask.
static func question(issue: Dictionary) -> String:
	if issue.key == "freq" and issue.t == "CONTACT": return "confirm the frequency for {cs}?"   # left out, or not the one on their chart
	if issue.level != "missing": return ""
	return {
		"runway": "say the runway for {cs}?", "expect": "which runway should we expect, {cs}?", "wind": "say the wind for {cs}?", "approach": "confirm which approach for {cs}?", "kind": "which approach are we cleared for, {cs}?",
		"route": "say the taxi route for {cs}?", "entry": "which holding point for {cs}?", "short": "where do you want {cs} to hold short?", "at": "confirm the taxiway for {cs}?", "face": "which way should {cs} face?",
		"squawk": "say the squawk for {cs}?", "freq": "say the frequency for {cs}?", "sid": "which departure for {cs}?", "alt": "say the altitude for {cs}?", "ft": "say the altitude for {cs}?", "dest": "confirm our destination, {cs}?",
		"follow": "who are we following, {cs}?", "stand": "which stand for {cs}?", "hdg": "say the heading for {cs}?", "kt": "say the speed for {cs}?", "fix": "direct to where, {cs}?", "altimeter": "say the altimeter for {cs}?",
		"until": "how long do you need that speed, {cs}?", "to": "give way to which one, {cs}?", "name": "which exit for {cs}?", "heading": "heading after departure for {cs}?", "traffic": "is the runway clear for {cs}?",
		"what": "say again your question for {cs}?", "gear": "how does our nose gear look, {cs}?", "id": "which traffic for {cs}?", "pos": "who do you want {cs} to contact?",
	}.get(issue.key, "")

## Points for one transmission. seconds = time from first touch to Transmit.
static func grade(cmds: Array, ac: Aircraft, pos: StringName, seconds := 0.0, help := "controller") -> Dictionary:
	var issues := []; var right := 0; var total := 0; var ft := told(cmds)
	for c in cmds:
		var bad := check(c, ac, pos, ft); issues.append_array(bad)
		var l := slots(c, ac, pos).filter(func(s): return not s.optional or c.has(s.key))
		var skipped := l.filter(func(s): return not c.has(s.key) and not bad.any(func(b): return b.key == s.key)).size() # left out with nothing to say: no harm, no points
		total += l.size(); right += l.size() - bad.size() - skipped
	var pts := right * 4.0
	for i in issues: pts -= {"danger": 60.0, "wrong": 12.0, "missing": 6.0}[i.level]
	var clean := issues.is_empty() and total > 0
	var quick: bool = clean and help != "trainee" and seconds > 0.0 and seconds <= 6.0 + total * 2.5
	if clean: pts += 6.0
	if quick: pts += 8.0
	return {"points": roundi(pts * HELP_FACTOR.get(help, 1.0) if pts > 0.0 else pts), "right": right, "total": total, "clean": clean, "quick": quick, "issues": issues}

# ------------------------------------------------------------------ the words
const A := "\uE001"
const B := "\uE002"
const C := "\uE003"
class Words:
	var c: Dictionary
	var blanks: bool
	var marks: bool                       ## wraps every value as A key B text C, for tokens()
	var none := []                        ## keys that are not asked for now, so they leave no blank either
	var out: PackedStringArray = []
	func _init(cmd: Dictionary, b: bool, m := false) -> void: c = cmd; blanks = b; marks = m
	func has(k: String) -> bool: return c.has(k) and c[k] != null and not (c[k] is Array and c[k].is_empty())
	## The value put through f, or the blank, or "" when it was left out.
	func v(k: String, f := Callable()) -> String:
		if has(k): return mark(k, str(f.call(c[k])) if f.is_valid() else str(c[k]))
		if k in none: return ""
		return mark(k, "", true) if blanks and marks else ("[[%s]]" % k if blanks else "")
	func mark(k: String, s: String, open := false) -> String:
		return A + k + B + s + C if marks and (open or s != "") else s
	## Adds "before VALUE after" as one clause, nothing at all if the value was left out or says nothing.
	func add(before: String, k: String, f := Callable(), after := "") -> void:
		var x := v(k, f)
		if x != "": out.append(before + x + after)
	func lit(s: String) -> void: out.append(s)

static func _rwy(r: Variant) -> String: return "{rwy:%s}" % r
static func _twy(n: Variant) -> String: return "{twy:%s}" % n
static func _alt(ft: Variant) -> String: return "{alt:%d}" % int(ft)
static func _nm(n: Variant) -> String: return "{nm:%d}" % int(n)
static func _altimeter(a: Variant) -> String: return "{alset:%04d}" % int(a)
static func _app(k: Variant) -> String: return APPROACH.get(str(k), str(k))
static func _who(cs: Variant) -> String:
	var o := Phraseology.find_aircraft(cs)
	return Phraseology._describe(o) if o != null else str(cs)

static func _wind(w: Variant) -> String:
	if int(w.kt) < 3: return "calm"
	return "{hdg:%d} at {n:%d}" % [int(w.dir), int(w.kt)] + (" gusts {n:%d}" % int(w.gust) if int(w.gust) > 0 else "")

static func phrase(cmd: Dictionary, ac: Aircraft, _pos: StringName, blanks := false, marks := false) -> String:
	var w := Words.new(cmd, blanks, marks); if _where_it_holds(ac, str(cmd.get("runway", ""))).is_empty(): w.none = ["at"]
	var via := Phraseology._via(cmd)
	if via != "": via = w.mark("route", "{vias:%s}" % via)
	match str(cmd.get("t", "")):
		"CLEARANCE":
			w.add("cleared to ", "dest", func(d): return (ac.dest_name if ac.dest_name != "" else str(d)) if str(d) == ac.destination else str(d), " airport")
			w.add("", "sid", func(s): return "{proc:%s}" % s, " departure, then as filed")
			w.add("climb and maintain ", "alt", _alt)
			var lvl := w.v("cruise", func(f): return ("{fl:%03d}" % int(f)) if int(f) >= 180 else "{alt:%d}" % (int(f) * 100))
			if lvl != "": w.lit("expect " + lvl + (", " + w.v("after", func(m): return "{mins:%d}" % int(m)) + " minutes after departure" if w.v("after") != "" else ""))
			w.add("departure frequency ", "freq", func(f): return "{freq:%s}" % f)
			w.add("squawk ", "squawk", func(q): return "{sqk:%s}" % q)
		"PUSHBACK":
			if ac.phase != P.PARKED: return "stay where you are, the tug will pull you back"
			w.lit("pushback approved")
			w.add("face ", "face", func(f): return "east" if f == "E" else "west")
			w.add("expect runway ", "expect", _rwy); w.add("information ", "info", func(l): return "{let:%s}" % l, " is current")
			w.lit("advise ready to taxi")
		"TAXI":
			var full: bool = w.has("entry") and Phraseology._full_length(str(cmd.get("runway", "")), str(cmd.entry))
			var r := w.v("runway", _rwy)
			if r != "": w.lit("runway " + r + ("" if full or w.v("entry") == "" else " at " + w.v("entry", _twy)))
			if via != "": w.lit("taxi via " + via)
			else: w.add("taxi via ", "route", func(_r): return "the direct route")
			w.add("hold short of runway ", "short", _rwy)
		"TAXI_GATE":
			w.add("taxi to ", "stand", func(s): return Phraseology._stand(str(s)))
			if via != "": w.lit("via " + via)
			elif blanks and not w.has("route"): w.lit("via " + w.v("route"))
			w.add("", "short", func(r): return "" if str(r) == "" else "hold short of runway " + _rwy(r))
		"GIVE_WAY":
			var s := w.v("side", func(x): return {"ahead": "ahead", "left": "from your left", "right": "from your right"}.get(x, ""))
			w.add("give way to the ", "to", _who, " " + s if s != "" else "")
		"CROSS":
			w.add("cross runway ", "runway", _rwy, " at " + w.v("at", _twy) if w.v("at") != "" else "")
			w.add("", "after", func(a): return {"short": "hold short of the next runway", "ground": "contact Ground {short:7} on the other side"}.get(a, ""))
		"LUAW", "TAKEOFF":
			var r := w.v("runway", _rwy); var full := Phraseology._full_length(str(cmd.get("runway", "")), str(cmd.get("at", "")))
			var at := "" if w.v("at") == "" or (w.has("at") and full) else " at " + w.v("at", _twy)
			var fin := func(n): return "" if int(n) == 0 else "traffic on a {n:%d} mile final" % int(n)
			if cmd.t == "LUAW":
				if r != "": w.lit("runway " + r + at)
				w.lit("line up and wait"); w.add("", "final", fin)
			else:
				w.add("", "wake", func(x): return "" if str(x) == "" else "caution wake turbulence, departing heavy " + _who(x))
				w.add("", "final", fin)
				w.add("", "heading", func(h): return "" if float(h) == -1.0 else ("fly runway heading" if float(h) == -2.0 or (Airport.RWY.has(cmd.get("runway")) and absf(Units.turn(float(h), Airport.RWY[cmd.runway].hdg)) < 1.0) else "fly heading {hdg:%f}" % float(h)))
				w.add("wind ", "wind", _wind)
				if r != "": w.lit("runway " + r + at)
				w.lit("cleared for takeoff")
		"CONTINUE", "LAND":
			w.add("", "sequence", func(n): return "" if int(n) <= 1 else "number {n:%d}" % int(n))
			if int(cmd.get("sequence", 1)) > 1:
				var d := w.v("follow_nm", func(n): return "{n:%d}" % int(n))
				w.add("follow the ", "follow", _who, " on a " + d + " mile final" if d != "" else "")
			var a := w.v("approach", _app); var r := w.v("runway", _rwy)
			var where := (a + " " if a != "" else "") + ("runway " + r if r != "" else ("approach" if a != "" else ""))
			if cmd.t == "CONTINUE": w.lit("continue" + (" " + where if where != "" else ""))
			else:
				if where != "": w.lit(where)
				w.add("wind ", "wind", _wind); w.lit("cleared to land")
			w.add("", "traffic", func(x): return {"departing": "traffic departing ahead of you", "landing": "traffic rolling out ahead of you", "crossing": "traffic crossing the runway"}.get(x, ""))
			if w.has("exit"): w.lit("plan %s at %s if able" % [Phraseology._exit_side(str(cmd.exit)), w.v("exit", _twy)])
		"GO_AROUND":
			w.lit("go around, fly runway heading"); w.add("climb and maintain ", "alt", _alt)
			if w.has("reason"): w.lit(w.mark("reason", {"runway": "traffic on the runway", "spacing": "too close to the traffic ahead", "unstable": "you are not lined up with the runway", "closed": "the runway is closed"}.get(cmd.reason, "")))
		"EXIT":
			var s := w.v("side")
			w.add("turn " + (s + " " if s != "" else "") + "at ", "name", _twy)
		"RADAR_CONTACT":
			var n := w.v("nm", _nm); var d := w.v("dir")
			w.lit("radar contact" + (", " + n if n != "" else "") + ((" " if n != "" else ", ") + d + " of the airport" if d != "" else ""))
			w.add("information ", "info", func(l): return "{let:%s}" % l, " is current"); w.add("altimeter ", "altimeter", _altimeter)
			if ac.is_arrival:
				var a := w.v("approach", _app); var r := w.v("runway", _rwy)
				if a != "" or r != "": w.lit("expect " + (a + " approach" if a != "" else "") + ((" " if a != "" else "") + "runway " + r if r != "" else ""))
		"HEADING":
			var tn := w.v("turn", func(x): return {"L": "turn left", "R": "turn right"}.get(x, "fly"))
			var h := w.v("hdg", func(x): return "{hdg:%f}" % float(x))
			if h != "" or tn != "": w.lit(tn + (" " if tn != "" and h != "" else "") + ("heading " + h if h != "" else ""))
			w.add("", "reason", func(x): return {"final": "vectors to final", "climb": "for your climb", "spacing": "for spacing", "traffic": "for traffic", "weather": "around weather"}.get(x, ""))
		"ALTITUDE":
			var a := w.v("ft", _alt)
			if a != "": w.lit((w.v("way", func(x): return {"climb": "climb and maintain", "descend": "descend and maintain"}.get(x, "maintain")) + " " + a).strip_edges())
			w.add("altimeter ", "altimeter", _altimeter)
		"SPEED":
			if w.has("kt") and float(cmd.kt) < 0.0: return "resume " + w.mark("kt", "normal speed")
			var k := w.v("kt", func(x): return "{spd:%d} knots" % int(x))
			if k != "": w.lit((w.v("way", func(x): return {"reduce": "reduce speed to", "increase": "increase speed to"}.get(x, "maintain")) + " " + k).strip_edges() + (" until " + w.v("until", func(x): return {"advised": "advised", "five": "five mile final", "ten": "leaving {alt:10000}"}.get(x, "")) if w.v("until") != "" else ""))
		"DIRECT":
			w.add("proceed direct ", "fix", func(f): return "{fix:%s}" % f)
			w.add("", "then", func(x): return {"arrival": "then resume the arrival", "vectors": "expect vectors to final", "departure": "then resume the departure", "filed": "then as filed"}.get(x, ""))
		"APPROACH":
			w.add("", "nm", _nm, " from the runway")
			if str(cmd.get("kind", "")) != "VIS": w.add("maintain ", "alt", _alt, " until established")
			else: w.add("", "sight", func(x): return "you have the airport in sight" if x == "field" else "follow the traffic ahead")
			var k := w.v("kind", _app); var r := w.v("runway", _rwy)
			if str(cmd.get("kind", "")) == "VIS": w.lit("cleared visual approach" + (" runway " + r if r != "" else "")) # the visual is worded differently
			else: w.lit("cleared " + (k + " " if k != "" else "") + ("runway " + r + " " if r != "" else "") + "approach")
		"CONTACT":
			w.add("contact ", "pos", func(p): return Airport.RADIO_NAMES[&"CTR"] if StringName(str(p)) == &"CTR" else Phraseology._facility_short(StringName(str(p)), ac), " " + w.v("freq", func(f): return "{freq:%s}" % f) if w.v("freq") != "" else "")
		"TRAFFIC":
			var o := Phraseology.find_aircraft(int(cmd.get("id", -1)))
			w.lit("traffic")
			w.add("", "clock", func(n): return Phraseology._clock(int(n)), " o'clock"); w.add("", "nm", _nm); w.add("", "dir", Callable(), "bound")
			w.add("", "id", func(_i): return "{typ:%s}" % o.type if o != null else "type unknown")
			if o != null and o.on_ground: w.lit("on the ground")
			else: w.add("", "alt", _alt)
		"ASK", "TELL_GEAR": w.add("", "what" if cmd.t == "ASK" else "gear", func(_x): return Phraseology._atc_part(cmd, _pos, ac, [cmd]))
		"LIGHT": w.add("signal lamp: ", "signal", func(x): return str(x).replace("_", " "))
	return ", ".join(w.out)

## Values that are true but not worth words on the air, so the player still sees what was chosen.
const QUIET := {"sequence": "first in line", "traffic": "runway clear", "final": "nobody on final", "wake": "no wake warning", "heading": "fly the departure", "short": "no runway to cross", "at": "full length", "entry": "full length", "after": "then continue"}

## The sentence for the command screen: [{text, key, state}], state: "" plain words | "set" a filled blank | "open" an empty one | "quiet" a value that is not spoken.
static func tokens(cmd: Dictionary, ac: Aircraft, pos: StringName) -> Array:
	var out := []; var seen := {}; var tpl := phrase(cmd, ac, pos, true, true)
	if tpl == "": tpl = Phraseology._atc_part(cmd, pos, ac, [cmd])
	while tpl != "":
		var i := tpl.find(A)
		if i != 0: out.append({"text": Phraseology.fill(tpl if i < 0 else tpl.substr(0, i), ac), "key": "", "state": ""})
		if i < 0: break
		var j := tpl.find(B, i); var k := tpl.find(C, j); var key := tpl.substr(i + 1, j - i - 1); var body := tpl.substr(j + 1, k - j - 1); seen[key] = true
		out.append({"text": Phraseology.fill(body, ac), "key": key, "state": "open" if body == "" else "set"}); tpl = tpl.substr(k + 1)
	for s in slots(cmd, ac, pos):
		if seen.has(s.key): continue
		if not cmd.has(s.key) or cmd[s.key] == null: out.append({"text": "", "key": s.key, "state": "extra" if s.optional else "open"})
		else: out.append({"text": quiet_text(cmd, s), "key": s.key, "state": "quiet"})
	return out

static func quiet_text(cmd: Dictionary, s: Dictionary) -> String:
	if s.key in ["at", "entry"]: return "%s, full length" % cmd[s.key]
	return QUIET.get(s.key, "%s: %s" % [s.label, value_text(s, cmd.get(s.key))])

## One value in plain words, for lists and buttons.
static func value_text(s: Dictionary, v: Variant) -> String:
	if v == null: return ""
	for o in s.options: if typeof(o.value) == typeof(v) and o.value == v or str(o.value) == str(v): return str(o.label)
	match str(s.kind):
		"wind": return "calm" if int(v.kt) < 3 else "%03d at %d" % [int(v.dir), int(v.kt)] + (" gusts %d" % int(v.gust) if int(v.gust) > 0 else "")
		"altimeter": return "%.2f" % (int(v) / 100.0)
		"heading": return Units.hdg3(float(v))
		"altitude": return Phraseology.altitude_text(float(v))
		"speed": return "Normal speed" if float(v) < 0.0 else "%d kt" % int(v)
		"miles": return "%d nm" % int(v)
		"route": return ", ".join(Phraseology._names(v)) if v is Array else str(v)
	return str(v)
