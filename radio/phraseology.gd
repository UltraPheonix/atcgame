class_name Phraseology
extends RefCounted
## Every word said on the radio. Pure functions, no state: the same inputs always give the same words.
##
## Lines are written once as templates with tokens, and rendered twice: `text` for the screen ("heading 260") and
## `spoken` for the voice ("heading two six zero"). Tokens: {alt:3000} {hdg:260} {spd:190} {rwy:27L} {twy:A1} {vias:K G A} {nm:5}
## {freq:118.300} {sqk:4521} {alset:2992} {wind} {altim} {fix:SALTY} {proc:SALTY2} {fl:350} {let:B} {n:12} {mins:45} {gate:14} {typ:B738}
## {cs} = callsign, {fac} = the controller being called ("Halden Tower").

const DIGITS := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner"]
const TEENS := ["ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
const TENS := ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
const LETTERS := {"A": "Alpha", "B": "Bravo", "C": "Charlie", "D": "Delta", "E": "Echo", "F": "Foxtrot", "G": "Golf", "H": "Hotel", "I": "India", "J": "Juliett", "K": "Kilo", "L": "Lima", "M": "Mike", "N": "November", "O": "Oscar", "P": "Papa", "Q": "Quebec", "R": "Romeo", "S": "Sierra", "T": "Tango", "U": "Uniform", "V": "Victor", "W": "Whiskey", "X": "X-ray", "Y": "Yankee", "Z": "Zulu"}
const FIX_SPOKEN := {"HARBR": "Harbor", "KELPP": "Kelp", "WINDR": "Winder", "MOSSI": "Mossy", "SALTY": "Salty", "EMBER": "Ember", "DUNES": "Dunes", "WESTN": "Western", "BRYNE": "Brine", "COVES": "Coves", "FJORD": "Fjord", "GULLY": "Gully"}
const COMPASS := ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]

## Order in which instructions are spoken and carried out within one transmission.
const ORDER := ["RADAR_CONTACT", "ROGER", "NEGATIVE", "SAY_AGAIN", "TELL_GEAR", "ASK", "STANDBY", "CANCEL_TAKEOFF", "GO_AROUND", "HOLD_POSITION", "CANCEL_APPROACH", "CLEARANCE", "PUSHBACK", "GIVE_WAY", "CROSS", "CONTINUE_TAXI", "TAXI", "TAXI_GATE", "DIRECT", "HEADING", "ALTITUDE", "SPEED", "APPROACH", "TRAFFIC", "CONTINUE", "LUAW", "WIND", "TAKEOFF", "LAND", "EXIT", "LIGHT", "CONTACT"]

## Speaking manner by voice slot: 0 US brisk, 1 US relaxed, 2 British/Irish, 3 Australian/South African, 4 Indian.
enum Style { BRISK, RELAXED, BRITISH, SOUTHERN, INDIAN }

static var _rx: RegEx
static var _rx_free: RegEx

# ------------------------------------------------------------------ numbers and names
## "2714" -> "two seven one four"
static func digits(s: Variant) -> String:
	var out: PackedStringArray = []
	for c in str(s):
		if c >= "0" and c <= "9": out.append(DIGITS[int(c)])
		elif c == ".": out.append("point")
		elif c == "-": out.append("minus")
		elif LETTERS.has(c.to_upper()): out.append(LETTERS[c.to_upper()].to_lower())
	return " ".join(out)

static func _two(n: int) -> String:
	if n < 10: return "zero " + DIGITS[n]
	if n < 20: return TEENS[n - 10]
	return TENS[n / 10] + ("" if n % 10 == 0 else " " + ("nine" if n % 10 == 9 else DIGITS[n % 10]))

## Flight numbers in group form: 214 -> "two fourteen", 1405 -> "fourteen zero five", 200 -> "two hundred".
static func group(s: String) -> String:
	var num := ""; var tail := ""
	for c in s:
		if c >= "0" and c <= "9" and tail == "": num += c
		else: tail += c
	var out := ""
	match num.length():
		0: out = ""
		1: out = DIGITS[int(num)]
		2: out = _two(int(num)) if num != "00" else "zero zero"
		3:
			var r := int(num.substr(1))
			out = DIGITS[int(num[0])] + " " + ("hundred" if r == 0 and num[0] != "0" else _two(r))
		4:
			var a := int(num.substr(0, 2)); var b := int(num.substr(2))
			if b == 0 and a % 10 == 0 and a > 0: out = DIGITS[a / 10] + " thousand"
			elif b == 0 and a >= 10: out = _two(a) + " hundred"
			else: out = _two(a) + " " + _two(b)
		_: out = digits(num)
	if tail != "": out += (" " if out != "" else "") + digits(tail)
	return out

static func altitude(ft: float) -> String:
	var a := int(round(ft / 100.0)) * 100
	if a >= 18000: return "flight level " + digits("%03d" % (a / 100))
	var th := a / 1000; var hu := (a % 1000) / 100
	var out := ""
	if th > 0: out = digits(th) + " thousand"
	if hu > 0: out += (" " if out != "" else "") + DIGITS[hu] + " hundred"
	return out if out != "" else "the surface"

static func altitude_text(ft: float) -> String:
	var a := int(round(ft / 100.0)) * 100
	if a >= 18000: return "flight level %03d" % (a / 100)
	return "%d,%03d" % [a / 1000, a % 1000] if a >= 1000 else str(a)

static func runway(id: String) -> String:
	if id.contains("/"): id = pair_runway(id)
	if Airport.RWY.has(id): return String(Airport.RWY[id].name).replace("nine", "niner")
	var out := digits(id.substr(0, 2))
	match id.substr(2):
		"L": out += " left"
		"R": out += " right"
		"C": out += " center"
	return out

## The end of a runway pair in use ("09R/27L" -> "27L" in west flow).
static func pair_runway(pair: String) -> String:
	var west: bool = Sim.rwy_config.get("flow", "WEST") != "EAST"
	for r in pair.split("/"):
		if r.begins_with("27") == west: return r
	return pair.split("/")[0]

## "A1" -> "Alpha one"
static func taxiway(n: String) -> String:
	if n == "": return ""
	var out: String = LETTERS.get(n[0].to_upper(), n[0])
	if n.length() > 1: out += " " + digits(n.substr(1))
	return out

static func frequency(f: String) -> String:
	var p := f.split(".")
	var dec := p[1].rstrip("0") if p.size() > 1 else ""
	return digits(p[0]) + " point " + digits(dec if dec != "" else "0")

static func frequency_text(f: String) -> String:
	var p := f.split(".")
	var dec := p[1].rstrip("0") if p.size() > 1 else ""
	return p[0] + "." + (dec if dec != "" else "0")

static func fix(f: String) -> String:
	return FIX_SPOKEN.get(f, f.capitalize())

## "SALTY2" -> "Salty Two"
static func procedure(p: String) -> String:
	var n := p.length()
	while n > 0 and p[n - 1] >= "0" and p[n - 1] <= "9": n -= 1
	return fix(p.substr(0, n)) + ((" " + digits(p.substr(n)).capitalize()) if n < p.length() else "")

static func wind(wx: WeatherState) -> String:
	if wx.wind_kt < 2.5: return "wind calm"
	var out := "wind %s at %s" % [digits(Units.hdg3(snappedf(wx.wind_dir, 10.0))), digits(roundi(wx.wind_kt))]
	if wx.gust_kt > wx.wind_kt + 5.0: out += " gusts " + digits(roundi(wx.gust_kt))
	return out

static func _is_number_word(w: String) -> bool:
	var l := w.to_lower()
	return DIGITS.has(l) or TEENS.has(l) or TENS.has(l) or l in ["nine", "hundred", "thousand", "heavy"] or (l != "" and l[0] >= "0" and l[0] <= "9")

## Telephony name without the number: "Meridian", "Skyhawk".
static func telephony(ac: Aircraft) -> String:
	var out: PackedStringArray = []
	for w in ac.spoken_callsign.split(" ", false):
		if _is_number_word(w): break
		out.append(w)
	if out.is_empty():
		return "" if ac.airline != "" else String(ac.perf().spoken).split(" ")[0]
	return " ".join(out)

## Callsign for the ear: "Meridian six eleven heavy", "Skyhawk seven two hotel bravo".
static func callsign(ac: Aircraft) -> String:
	var s := ac.spoken_callsign
	if s == "":
		if ac.airline != "": s = digits(ac.airline) + " " + group(ac.callsign.trim_prefix(ac.airline))
		else: s = telephony(ac) + " " + digits(ac.callsign.trim_prefix("N"))
	else:
		var out: PackedStringArray = []
		for w in s.split(" ", false):
			out.append(group(w) if w[0] >= "0" and w[0] <= "9" else w)
		s = " ".join(out)
	if ac.wake() == "H" and not s.to_lower().ends_with("heavy"): s += " heavy"
	return s

## Callsign for the eye: "Meridian 611 heavy", "Skyhawk 72HB".
static func callsign_text(ac: Aircraft) -> String:
	var s := ""
	if ac.airline != "":
		var num := ac.flight_no if ac.flight_no != "" else ac.callsign.trim_prefix(ac.airline)
		var nm := telephony(ac)
		s = (nm if nm != "" else ac.airline) + " " + num
	elif ac.callsign != "": s = telephony(ac) + " " + ac.callsign.trim_prefix("N")
	else: s = ac.spoken_callsign
	if ac.wake() == "H": s += " heavy"
	return s

static func style_of(ac: Aircraft) -> int:
	return RadioVoices.profile(ac.voice).style

# ------------------------------------------------------------------ rendering
static func render(tpl: String, ac: Aircraft = null, facility := "") -> Dictionary:
	var r := _raw(tpl, ac, facility)
	return {"text": _sentence(r[0]), "spoken": _sentence(r[1].replace("ILS", "I L S").replace("RNAV", "R nav").replace("IFR", "I F R").replace("VFR", "V F R"))}

## A piece of a sentence as it is written, spacing left alone (InstructionBook.tokens).
static func fill(tpl: String, ac: Aircraft) -> String: return _raw(tpl, ac, "")[0]

static func _raw(tpl: String, ac: Aircraft, facility: String) -> Array:
	if _rx == null: _rx = RegEx.create_from_string("\\{(\\w+)(?::([^}]*))?\\}")
	var t := ""; var s := ""; var at := 0
	for m in _rx.search_all(tpl):
		var lit := tpl.substr(at, m.get_start() - at); t += lit; s += lit; at = m.get_end()
		var r := _token(m.get_string(1), m.get_string(2), ac, facility)
		t += r[0]; s += r[1]
	return [t + tpl.substr(at), s + tpl.substr(at)]

static func _token(k: String, a: String, ac: Aircraft, facility: String) -> Array:
	match k:
		"cs": return [callsign_text(ac), callsign(ac)] if ac != null else ["", ""]
		"fac": return [facility, facility]
		"alt": return [altitude_text(float(a)), altitude(float(a))]
		"hdg": return [Units.hdg3(float(a)), digits(Units.hdg3(float(a)))]
		"spd": return [a, digits(roundi(float(a)))]
		"rwy": return [pair_runway(a) if a.contains("/") else a, runway(a)]
		"twy": return [a, taxiway(a)]
		"vias":
			var sp: PackedStringArray = []
			for v in a.split(" ", false): sp.append(taxiway(v))
			return [", ".join(a.split(" ", false)), ", ".join(sp)]
		"freq": return [frequency_text(a), frequency(a)]
		"short": return ["." + a, "point " + digits(a)]
		"sqk": return [a, digits(a)]
		"alset": return ["%.2f" % (int(a) / 100.0), digits(a)]      # an altimeter setting: written with its point, as on every screen, and spoken without
		"wind": return ["wind " + Sim.wx.wind_text(), wind(Sim.wx)]
		"altim": return ["%.2f" % Sim.wx.altimeter, digits("%04d" % roundi(Sim.wx.altimeter * 100.0))]
		"fix": return [a, fix(a)]
		"proc": return [a, procedure(a)]
		"fl": return ["flight level " + a, "flight level " + digits(a)]
		"let": return [LETTERS.get(a, a), LETTERS.get(a, a)]
		"n": return [a, digits(a)]
		"nm": return [a + (" mile" if a == "1" else " miles"), digits(a) + (" mile" if a == "1" else " miles")]
		"mins": return [a, _count(int(a)) if a.length() < 4 else digits(a)]
		"call":
			var o := find_aircraft(a)
			return [callsign_text(o), callsign(o)] if o != null else [a, digits(a)]
		"gate": return [a, _count(int(a)) if a.is_valid_int() else digits(a)]
		"typ": return [AircraftTypes.get_type(a).name, AircraftTypes.get_type(a).spoken]
	return ["", ""]

static func _count(n: int) -> String:
	if n < 10: return "nine" if n == 9 else DIGITS[maxi(n, 0)]
	if n < 100: return _two(n)
	var r := n % 100
	return DIGITS[clampi(n / 100, 0, 9)] + " hundred" + ("" if r == 0 else " " + (_two(r) if r >= 10 else _count(r)))

## Tidies spacing, capitalises sentences and closes with a full stop.
static func _sentence(s: String) -> String:
	s = s.strip_edges()
	while s.contains("  "): s = s.replace("  ", " ")
	s = s.replace(" ,", ",").replace(",,", ",")
	var out := ""; var up := true
	for i in s.length():
		var c := s[i]
		if up and c != " ": out += c.to_upper(); up = false
		else: out += c
		if (c == "." or c == "?" or c == "!") and i + 1 < s.length() and s[i + 1] == " ": up = true
	if out != "" and not out[-1] in [".", "?", "!"]: out += "."
	return out

## Makes free English text (reasons, ATIS lines) speakable: runways, taxiways, frequencies, altitudes, callsigns, fixes and loose
## numbers become words.
static func speak_free(s: String) -> String:
	return render(tokenize(s)).spoken.trim_suffix(".")

## Free text -> template, so that the same rules make both the written and the spoken version.
static func tokenize(s: String) -> String:
	if _rx_free == null: _rx_free = RegEx.create_from_string("\\b(\\d{2}[LRC](?:/\\d{2}[LRC])?)\\b|\\b([A-Z]\\d)\\b|\\b(\\d{3}\\.\\d{1,3})\\b|\\b(\\d{1,2},\\d{3}|[1-9]\\d?\\d00)\\b|\\bFL ?(\\d{2,3})\\b|\\b([A-Z]{3}\\d{1,4}[A-Z]?|N\\d{1,5}[A-Z]{0,2})\\b|\\b(" + "|".join(FIX_SPOKEN.keys()) + ")\\b|\\b(\\d+)\\b")
	var out := ""; var at := 0; const KEYS := ["", "rwy", "twy", "freq", "alt", "fl", "call", "fix", "mins"]
	for m in _rx_free.search_all(s):
		out += s.substr(at, m.get_start() - at); at = m.get_end()
		for i in range(1, KEYS.size()):
			if m.get_string(i) != "": out += "{%s:%s}" % [KEYS[i], m.get_string(i).replace(",", "")]; break
	return out + s.substr(at)

## Stable pseudo-random number for a key. (hash() of a string modulo a small number depends almost only on its last letters.)
static func roll(key: Variant, size: int) -> int:
	var h := hash(key)
	for i in 2: h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff
	return (h ^ (h >> 16)) % size

static func pick(options: Array, key: Variant) -> Variant:
	return options[roll(key, options.size())]

## Seconds needed to say it at about 165 words per minute, with key-up and breathing room.
static func duration(spoken: String) -> float:
	var pauses := spoken.count(".") - 1
	return 0.55 + spoken.split(" ", false).size() * 60.0 / 165.0 + maxi(pauses, 0) * 0.25

# ------------------------------------------------------------------ situational helpers
static func facility(pos: StringName, ac: Aircraft = null) -> String:
	if pos == &"APP" and ac != null and not ac.is_arrival: return Airport.SHORT + " Departure"
	return Airport.RADIO_NAMES.get(pos, String(pos))

static func _facility_short(pos: StringName, ac: Aircraft) -> String:
	if pos == &"CTR": return Airport.RADIO_NAMES[pos]
	return facility(pos, ac).get_slice(" ", 1)

static func order_of(t: String) -> int:
	var i := ORDER.find(t)
	return i if i >= 0 else ORDER.size()

static func sorted(cmds: Array) -> Array:
	var idx := range(cmds.size())
	idx.sort_custom(func(a, b):
		var oa := order_of(cmds[a].t); var ob := order_of(cmds[b].t)
		return oa < ob if oa != ob else a < b)
	return idx.map(func(i): return cmds[i])

static func has_cmd(cmds: Array, t: String) -> bool:
	return cmds.any(func(c): return c.t == t)

static func _via(cmd: Dictionary) -> String:
	var v: Array = cmd.get("via", [])
	if v.is_empty(): v = _names(cmd.get("route", []))
	v = v.duplicate()
	if not v.is_empty() and str(v[-1]) == str(cmd.get("entry", "-")): v.pop_back()
	return " ".join(v.map(func(x): return str(x)))

static func _names(route: Array) -> Array:
	for i in route.size() - 1:
		if not Airport.edges.has(str(route[i]) + ">" + str(route[i + 1])): return []
	return Airport.route_names(route)

## -1 = the departure as published; the book's -2 is the runway heading.
static func _departure_heading(c: Dictionary, rw: String) -> float:
	var h := float(c.get("heading", -1.0))
	return float(Airport.RWY[rw].hdg) if h == -2.0 and Airport.RWY.has(rw) else h

static func _first_crossing(route: Array) -> String:
	for i in route.size() - 1:
		var e: Dictionary = Airport.edges.get(str(route[i]) + ">" + str(route[i + 1]), {})
		if e.get("kind", "") == "cross": return e.pair
	return ""

static func _full_length(rwy: String, entry: String) -> bool:
	if entry == "" or not Airport.RWY.has(rwy): return true
	var e: Array = Airport.entries(rwy)
	return e.is_empty() or e[0].name == entry

## Taxiway name of the holding position the aircraft is standing at, "" if it is not at one.
static func hold_point(ac: Aircraft, pair := "") -> String:
	if not ac.on_ground or (pair != "" and Airport.pair_of(ac.pos) == pair): return ""      # already on that runway
	var best := ""; var bd := 150.0
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]
		if n.kind != "hold" or (pair != "" and n.pair != pair): continue
		var d := Units.dist_h(n.p, ac.pos)
		if d < bd: bd = d; best = id
	return best.get_slice("_", 1) if best != "" else ""

static func distance_out(ac: Aircraft, rwy: String) -> int:
	if not Airport.RWY.has(rwy): return maxi(1, roundi(Units.dist_nm(ac.pos, Airport.TOWER_POS)))
	var l := Airport.rwy_local(rwy, ac.pos)      # along the final; from beside or behind the runway straight across
	return maxi(1, roundi((-l.x if -l.x > absf(l.y) else l.length()) / Units.M_PER_NM))

static func compass_word(deg: float) -> String:
	return COMPASS[int(round(fposmod(deg, 360.0) / 45.0)) % 8]

static func find_aircraft(who: Variant) -> Aircraft:
	for a in Sim.aircraft:
		if (who is String or who is StringName) and a.callsign == str(who): return a
		if (who is int or who is float) and a.id == int(who): return a
	return null

static func greeting(style: int) -> String:
	var part := "morning" if Sim.hour >= 4.0 and Sim.hour < 12.0 else ("afternoon" if Sim.hour >= 12.0 and Sim.hour < 17.5 else "evening")
	match style:
		Style.BRISK: return part
		Style.SOUTHERN: return "g'day" if part != "evening" else "good evening"
	return "good " + part

static func farewell(style: int, key: Variant) -> String:
	match style:
		Style.BRISK: return pick(["", "", "good day", "see ya"], key)
		Style.RELAXED: return pick(["have a good one", "thanks for the help", "", "so long"], key)
		Style.BRITISH: return pick(["cheers", "bye bye", "thank you, good day", ""], key)
		Style.SOUTHERN: return pick(["cheers", "catch you later", "", "good day"], key)
	return pick(["thank you, good day", "thank you", ""], key)

# ------------------------------------------------------------------ controller
## One natural transmission from any mix of commands. opts: first (use the facility name, first reply to this aircraft),
## book (the full sentence as the player built it, blank by blank, from the instruction book; otherwise short standard wording).
## Returns {text, spoken, kind, cmds (in the order they are carried out)}.
static func controller(pos: StringName, ac: Aircraft, cmds: Array, opts := {}) -> Dictionary:
	var list := sorted(cmds)
	var parts: PackedStringArray = []
	for c in list:
		var p := InstructionBook.phrase(c, ac, pos) if opts.get("book", false) else ""
		if p == "": p = _atc_part(c, pos, ac, list)
		if p != "": parts.append(p)
	var urgent := has_cmd(list, "GO_AROUND") or has_cmd(list, "CANCEL_TAKEOFF")
	var head := "{cs}, " + (("tower supervisor, " if opts.get("boss", false) else "{fac}, ") if opts.get("first", false) and not urgent else "")
	var r := render(head + ", ".join(parts), ac, facility(pos, ac))
	r.kind = primary_kind(list); r.cmds = list
	return r

static func primary_kind(list: Array) -> String:
	for t in ["GO_AROUND", "CANCEL_TAKEOFF", "TAKEOFF", "LAND", "LUAW", "APPROACH", "CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "HOLD_POSITION", "CONTACT"]:
		if has_cmd(list, t): return t
	return list[0].t if not list.is_empty() else ""

static func _atc_part(c: Dictionary, pos: StringName, ac: Aircraft, all: Array) -> String:
	match String(c.t):
		"CLEARANCE":
			var dest := _destination(ac, true)
			var cr := _cruise_fl(c.get("cruise", ac.cruise_fl))
			var sid := str(c.get("sid", ac.sid))
			var out := "cleared to %s" % dest
			out += (" via the {proc:%s} departure, then as filed" % sid) if sid != "" else " as filed"
			out += ". Maintain {alt:%d}, expect {%s} one zero minutes after departure" % [int(c.get("alt", ac.initial_alt)), ("fl:%03d" % cr) if cr >= 180 else ("alt:%d" % (cr * 100))]
			return out + ". Departure frequency {freq:%s}, squawk {sqk:%s}" % [Airport.FREQ[&"APP"], str(c.get("squawk", ac.squawk))]
		"PUSHBACK":
			if ac.phase != Aircraft.Phase.PARKED: return "stay where you are, the tug will pull you back"
			var f := str(c.get("face", ""))
			return "pushback approved" + ("" if f == "" else ", face " + ("east" if f == "E" else "west")) + ", advise ready to taxi"
		"TAXI":
			var rw := str(c.get("runway", ac.assigned_runway)); var en := str(c.get("entry", ""))
			var via := _via(c); var x := _first_crossing(c.get("route", []))
			var out := "runway {rwy:%s}" % rw
			if not _full_length(rw, en): out += " at {twy:%s}" % en
			out += ", taxi" + (" via {vias:%s}" % via if via != "" else "")
			return out + ", hold short runway {rwy:%s}" % (pair_runway(x) if x != "" else rw)
		"TAXI_GATE":
			var via := _via(c); var x := _first_crossing(c.get("route", []))
			return "taxi to %s" % _stand(str(c.get("stand", ac.stand))) + (" via {vias:%s}" % via if via != "" else "") + (", hold short runway {rwy:%s}" % x if x != "" else "")
		"GIVE_WAY":
			var o := find_aircraft(c.get("to", ""))
			if o == null: return "give way to %s" % str(c.get("to", "the other traffic"))
			var a := Units.turn(ac.heading, Units.bearing(ac.pos, o.pos))
			return "give way to the %s %s" % [_describe(o), "ahead" if absf(a) < 30.0 else ("from your right" if a > 0.0 else "from your left")]
		"HOLD_POSITION": return "hold position"
		"CONTINUE_TAXI": return "continue taxi"
		"CROSS":
			var pr := str(c.get("runway", "")); var at := hold_point(ac, pr if pr.contains("/") else "")
			return "cross runway {rwy:%s}" % pr + (" at {twy:%s}" % at if at != "" else "")
		"LUAW":
			var rw := str(c.get("runway", ac.assigned_runway)); var at := hold_point(ac, Airport.RWY[rw].pair if Airport.RWY.has(rw) else "")
			return "runway {rwy:%s}" % rw + ("" if at == "" or _full_length(rw, at) else " at {twy:%s}" % at) + ", line up and wait"
		"TAKEOFF":
			var rw := str(c.get("runway", ac.assigned_runway)); var h := _departure_heading(c, rw)
			var at := hold_point(ac, Airport.RWY[rw].pair if Airport.RWY.has(rw) else "") if ac.phase == Aircraft.Phase.HOLD_SHORT else ""
			return ("" if h < 0.0 else ("fly runway heading, " if Airport.RWY.has(rw) and absf(Units.turn(h, Airport.RWY[rw].hdg)) < 1.0 else "fly heading {hdg:%f}, " % h)) + "{wind}, runway {rwy:%s}" % rw + ("" if at == "" or _full_length(rw, at) else " at {twy:%s}" % at) + ", cleared for takeoff"
		"CANCEL_TAKEOFF":
			return "abort takeoff, {cs}, abort takeoff" if ac.phase == Aircraft.Phase.TAKEOFF_ROLL else "cancel takeoff clearance"
		"CONTINUE":
			var rw := ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway
			var ahead := _ahead_on_final(ac, rw)
			if ahead.size() > 0:
				return "number {n:%d}, follow the %s on a {n:%d} mile final, continue runway {rwy:%s}" % [ahead.size() + 1, _describe(ahead[0]), distance_out(ahead[0], rw), rw]
			return "continue runway {rwy:%s}" % rw + (", traffic on the runway" if _runway_occupied(rw, ac) else "")
		"LAND":
			var rw := str(c.get("runway", ac.approach_runway))
			var ahead := _ahead_on_final(ac, rw)
			return ("number {n:%d}, " % (ahead.size() + 1) if ahead.size() > 0 else "") + "{wind}, runway {rwy:%s}, cleared to land" % rw
		"GO_AROUND": return "go around, fly runway heading, climb and maintain {alt:3000}"
		"EXIT":
			var side := _exit_side(str(c.get("name", "")))
			return ("plan" if has_cmd(all, "LAND") or not ac.on_ground else "turn") + " %s at {twy:%s}%s" % [side, str(c.get("name", "")), "" if ac.on_ground else " if able"]
		"HEADING":
			var tn := str(c.get("turn", ""))
			var h := "{hdg:%f}" % float(c.get("hdg", 0.0))
			if c.get("orbit", false): return "hold over your present position, left turns"
			var lead := ""
			if has_cmd(all, "APPROACH"):
				var ap := _approach_runway(all, ac); lead = "{nm:%d} from the runway, " % distance_out(ac, ap)
			return lead + ("turn left heading " if tn == "L" else ("turn right heading " if tn == "R" else "fly heading ")) + h
		"ALTITUDE":
			var ft := float(c.get("ft", 0.0))
			var d := ft - ac.alt()
			var out := ("maintain" if absf(d) < 200.0 else ("climb and maintain" if d > 0.0 else "descend and maintain")) + " {alt:%d}" % int(ft)
			return out + (" until established on the localizer" if _is_ils(all) else "")
		"SPEED":
			var kt := float(c.get("kt", -1.0))
			if kt < 0.0: return "resume normal speed"
			return ("maintain" if absf(kt - ac.ias) < 6.0 else ("increase speed to" if kt > ac.ias else "reduce speed to")) + " {spd:%d} knots" % int(kt)
		"DIRECT": return "proceed direct {fix:%s}" % str(c.get("fix", ""))
		"APPROACH":
			var rw := str(c.get("runway", ""))
			return "cleared visual approach runway {rwy:%s}" % rw if str(c.get("kind", "ILS")) == "VIS" else "cleared %s runway {rwy:%s} approach" % [_beam(c.get("kind", "ILS")), rw]
		"CANCEL_APPROACH": return "cancel approach clearance" + ("" if has_cmd(all, "HEADING") or has_cmd(all, "ALTITUDE") else ", maintain present heading and altitude")
		"CONTACT":
			var to := StringName(str(c.get("pos", "")))
			if to == &"GND" and pos == &"TWR": return "contact Ground {short:7}"
			var fq: String = Airport.FREQ.get(to, "")
			return "contact %s {freq:%s}" % [_facility_short(to, ac), fq] + (", good day" if to == &"CTR" else "")
		"RADAR_CONTACT": return "radar contact"
		"ROGER": return str(c.get("say", "roger"))      # "say": a few friendly words instead (boss/on_air.gd)
		"SAY_AGAIN": return "say again"
		"ASK": return {"souls": "say people on board and fuel remaining", "plan": "say your intentions", "help": "what assistance do you need on the ground?"}.get(str(c.get("what", "")), "what is the nature of your problem?")
		"TELL_GEAR": return {"down": "from the tower your nose gear looks down", "up": "from the tower your nose gear does not look down"}.get(str(c.get("gear", "")), "we cannot see your nose gear from the tower")
		"STANDBY": return "stand by"
		"NEGATIVE": return "negative"
		"WIND": return "" if has_cmd(all, "LAND") or has_cmd(all, "TAKEOFF") else "{wind}"
		"TRAFFIC":
			var o := find_aircraft(c.get("id", -1))
			if o == null: return "traffic in your area, altitude unknown"
			var rel := Units.turn(ac.track if ac.gs > 5.0 else ac.heading, Units.bearing(ac.pos, o.pos))
			var clock := int(round(fposmod(rel, 360.0) / 30.0)); if clock == 0: clock = 12
			return "traffic, %s o'clock, %s, %sbound, {typ:%s}, %s" % [_clock(clock), _miles(Units.dist_nm(ac.pos, o.pos)), compass_word(o.track), o.type, "on the ground" if o.on_ground else "{alt:%d}" % int(o.alt())]
		"LIGHT": return ""
	return String(c.t).to_lower().replace("_", " ")

static func _clock(n: int) -> String:
	return ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"][clampi(n - 1, 0, 11)]

static func _miles(nm: float) -> String:
	return "{nm:%d}" % maxi(1, roundi(nm))

static func _cruise_fl(v: Variant) -> int:
	var f := int(v)
	return f if f < 1000 else f / 100

static func _destination(ac: Aircraft, with_airport := false) -> String:
	if ac.dest_name != "": return ac.dest_name + (" airport" if with_airport and not ac.dest_name.to_lower().contains("airport") else "")
	return ac.destination if ac.destination != "" else "destination"

static func _stand(id: String) -> String:
	if id == "": return "the ramp"
	var kind: String = Airport.stands[id].kind if Airport.stands.has(id) else "gate"
	return {"gate": "gate {gate:%s}", "remote": "stand {gate:%s}", "cargo": "cargo stand {gate:%s}", "ga": "the east ramp, spot {gate:%s}"}.get(kind, "gate {gate:%s}") % id

static func _describe(o: Aircraft) -> String:
	var nm := telephony(o)
	return (nm + " " if o.airline != "" else "") + "{typ:%s}" % o.type

static func _beam(kind: Variant) -> String: return "RNAV" if str(kind) == "RNAV" else "ILS"

static func _is_ils(all: Array) -> bool:
	for c in all:
		if c.t == "APPROACH": return str(c.get("kind", "ILS")) != "VIS"
	return false

static func _approach_runway(all: Array, ac: Aircraft) -> String:
	for c in all:
		if c.t == "APPROACH": return str(c.get("runway", ac.approach_runway))
	return ac.approach_runway

static func _ahead_on_final(ac: Aircraft, rw: String) -> Array:
	if not Airport.RWY.has(rw): return []
	var me: float = -Airport.rwy_local(rw, ac.pos).x
	var out := []
	for o in Sim.aircraft:
		if o == ac or o.phase != Aircraft.Phase.FINAL: continue
		if (o.approach_runway if o.approach_runway != "" else o.assigned_runway) != rw: continue
		var d: float = -Airport.rwy_local(rw, o.pos).x
		if d > 0.0 and d < me: out.append(o)
	out.sort_custom(func(a, b): return Airport.rwy_local(rw, a.pos).x < Airport.rwy_local(rw, b.pos).x)
	return out

static func _runway_occupied(rw: String, me: Aircraft) -> bool:
	if not Airport.RWY.has(rw): return false
	for o in Sim.aircraft:
		if o != me and o.on_ground and Airport.pair_of(o.pos) == Airport.RWY[rw].pair: return true
	return false

static func _exit_side(name: String) -> String:
	if not Airport.EXITS.has(name): return "off"
	var d: Dictionary = Airport.EXITS[name]
	var south: bool = Airport.PARALLELS[d.par][0] > Airport.PAIRS[d.pair].z
	var west: bool = pair_runway(d.pair).begins_with("27")
	return "left" if south == west else "right"

# ------------------------------------------------------------------ pilot readbacks
## Reads back what the pilot heard. opts: seed (varies the wording), refused: Array of {cmd, reason} the pilot cannot do,
## ask: a question to end with ("say the wind for {cs}?") because something was left out.
static func readback(ac: Aircraft, cmds: Array, opts := {}) -> Dictionary:
	var st := style_of(ac); var key := "%s|%s" % [ac.callsign, str(opts.get("seed", 0))]
	var refused: Array = opts.get("refused", [])
	var parts: PackedStringArray = []
	var list := sorted(cmds)
	for c in list:
		var p := _readback_part(c, ac, list, st, key)
		if p != "": parts.append(p)
	for r in refused: parts.append(_unable(r.cmd, str(r.get("reason", "")), key))
	if str(opts.get("ask", "")) != "":
		var q := render((", ".join(parts) + ", and " if not parts.is_empty() else "") + str(opts.ask), ac); q.kind = "QUESTION"
		return q
	if parts.is_empty(): parts.append(pick(["roger", "roger", "copy"] if st <= Style.RELAXED else ["roger", "wilco"], key))
	var bye := ""
	if has_cmd(list, "CONTACT"): bye = farewell(st, key + "bye")
	var asks := parts[-1].ends_with("?")          # "unable, which runway?": the question goes last, and nothing after it
	for i in parts.size() - 1: parts[i] = parts[i].trim_suffix("?")
	if asks: bye = ""
	var body := ", ".join(parts)
	var tpl := ""
	if asks or roll(key + "cs", 100) < 16 and not has_cmd(list, "CLEARANCE"): tpl = "{cs}, " + body
	else: tpl = body + ", {cs}"
	if bye != "": tpl += ", " + bye
	var out := render(tpl, ac)
	out.kind = "UNABLE" if not refused.is_empty() else "READBACK"
	return out

static func _readback_part(c: Dictionary, ac: Aircraft, all: Array, st: int, key: String) -> String:
	var k := key + str(c.t)
	var brit := st == Style.BRITISH or st == Style.SOUTHERN or st == Style.INDIAN
	match String(c.t):
		"CLEARANCE":
			var cr := _cruise_fl(c.get("cruise", ac.cruise_fl)); var lvl := ("fl:%03d" % cr) if cr >= 180 else ("alt:%d" % (cr * 100))
			var d := {"d": _destination(ac), "s": str(c.get("sid", ac.sid)), "a": int(c.get("alt", ac.initial_alt)), "l": lvl, "q": str(c.get("squawk", ac.squawk)), "f": str(c.get("freq", Airport.FREQ[&"APP"])), "m": str(int(c.get("after", 10)))}
			if str(c.get("dest", ac.destination)) != ac.destination: d.d = str(c.dest)
			return String(pick([
				"cleared to <d>, {proc:<s>} departure, as filed. {alt:<a>}, expect {<l>} in {mins:<m>}. {freq:<f>}, squawk {sqk:<q>}",
				"okay, <d> via the {proc:<s>}, then as filed. Maintain {alt:<a>}, {<l>} {mins:<m>} minutes after. Departure {freq:<f>}, and {sqk:<q>} on the squawk",
				"cleared <d>, {proc:<s>}, as filed. Up to {alt:<a>}, expecting {<l>}. {freq:<f>} for departure, squawk {sqk:<q>}",
			] if not brit else [
				"cleared to <d>, {proc:<s>} departure, then as filed. Maintain {alt:<a>}, expect {<l>} after {mins:<m>} minutes. Departure {freq:<f>}, squawk {sqk:<q>}",
				"cleared <d> via the {proc:<s>} departure. Initial climb {alt:<a>}, {<l>} in {mins:<m>}. {freq:<f>}, squawk {sqk:<q>}",
			], k)).replace("<d>", d.d).replace("<s>", d.s).replace("<a>", str(d.a)).replace("<l>", d.l).replace("<q>", d.q).replace("<f>", d.f).replace("<m>", d.m)
		"PUSHBACK":
			if ac.phase != Aircraft.Phase.PARKED: return pick(["staying here, waiting for the tug", "brakes set, ready for the tug", "we'll wait for the tug"], k)
			if str(c.get("face", "")) == "": return pick(["push approved, call you for taxi", "pushback approved, wilco", "pushing back now"], k)
			var f := "east" if str(c.face) == "E" else "west"
			return pick(["push approved, facing %s", "cleared to push, nose %s", "pushback approved, face %s, call you for taxi"] if not brit else ["pushback approved, facing %s, call for taxi", "push approved, face %s, wilco", "pushing back now, facing %s"], k) % f
		"TAXI":
			var rw := str(c.get("runway", ac.assigned_runway)); var en := str(c.get("entry", "")); var via := _via(c)
			var x := _first_crossing(c.get("route", [])); var hs := str(c.short) if str(c.get("short", "")) != "" else (pair_runway(x) if x != "" else rw)
			var at := "" if _full_length(rw, en) else " at {twy:%s}" % en
			var v := "" if via == "" else " via {vias:%s}" % via
			return pick(["runway {rwy:%s}%s%s, hold short {rwy:%s}", "taxi {rwy:%s}%s%s, and we'll hold short of {rwy:%s}", "{rwy:%s}%s%s, holding short {rwy:%s}"] if not brit else ["taxi holding point runway {rwy:%s}%s%s, hold short runway {rwy:%s}", "runway {rwy:%s}%s%s, will hold short of runway {rwy:%s}"], k) % [rw, at, v, hs]
		"TAXI_GATE":
			var via := _via(c); var v := "" if via == "" else " via {vias:%s}" % via; var x := str(c.short) if str(c.get("short", "")) != "" else _first_crossing(c.get("route", []))
			return pick(["%s%s", "over to %s%s", "taxi %s%s"], k) % [_stand(str(c.get("stand", ac.stand))), v] + (", hold short {rwy:%s}" % x if x != "" else "")
		"GIVE_WAY":
			var o := find_aircraft(c.get("to", ""))
			return pick(["give way to the %s", "we'll follow the %s", "traffic in sight, giving way to the %s"], k) % ("{typ:%s}" % o.type if o != null else str(c.get("to", "traffic")))
		"HOLD_POSITION": return pick(["holding position", "hold position, stopping", "holding"], k)
		"CONTINUE_TAXI": return pick(["continue taxi", "continuing", "rolling again"], k)
		"CROSS":
			return pick(["cross {rwy:%s}", "crossing {rwy:%s}", "cleared to cross {rwy:%s}"] if not brit else ["cross runway {rwy:%s}", "crossing runway {rwy:%s}", "cleared across runway {rwy:%s}"], k) % str(c.get("runway", ""))
		"LUAW":
			return pick(["line up and wait {rwy:%s}", "{rwy:%s}, line up and wait", "lining up and waiting, {rwy:%s}"], k) % str(c.get("runway", ac.assigned_runway))
		"TAKEOFF":
			var rw := str(c.get("runway", ac.assigned_runway)); var h := _departure_heading(c, rw)
			var hd := "" if h < 0.0 else ("runway heading, " if Airport.RWY.has(rw) and absf(Units.turn(h, Airport.RWY[rw].hdg)) < 1.0 else "heading {hdg:%f}, " % h)
			return hd + String(pick(["cleared for takeoff {rwy:%s}", "{rwy:%s}, cleared for takeoff", "cleared to go, {rwy:%s}"] if not brit else ["cleared for takeoff runway {rwy:%s}", "runway {rwy:%s}, cleared for takeoff"], k)) % rw
		"CANCEL_TAKEOFF": return pick(["aborting", "stopping, stopping", "rejecting"], k) if ac.phase == Aircraft.Phase.TAKEOFF_ROLL else pick(["takeoff clearance cancelled, holding", "holding position, takeoff cancelled", "okay, cancel takeoff, we're holding"], k)
		"CONTINUE":
			var rw := ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway
			var named: bool = c.get("sequence") != null and int(c.sequence) > 1 or str(c.get("follow", "")) != "" or str(c.get("traffic", "")) != "" or has_cmd(all, "TRAFFIC") or not Game.is_player(ac.controller) and not _ahead_on_final(ac, rw).is_empty()      # a colleague names the plane ahead by himself (_atc_part)
			return pick(["continue, {rwy:%s}", "continuing, looking for the traffic, {rwy:%s}" if named else "continuing, {rwy:%s}", "continue for {rwy:%s}"], k) % rw
		"LAND":
			return pick(["cleared to land {rwy:%s}", "{rwy:%s}, cleared to land", "cleared to land, {rwy:%s}"] if not brit else ["cleared to land runway {rwy:%s}", "runway {rwy:%s}, cleared to land"], k) % str(c.get("runway", ac.approach_runway))
		"GO_AROUND": return String(pick(["going around, runway heading, {alt:%d}", "going around, up to {alt:%d}", "on the go, runway heading, {alt:%d}"], k)) % int(c.get("alt", 3000))
		"EXIT":
			var t := "{twy:%s}" % str(c.get("name", ""))
			return pick(["we'll plan %s", "%s if we can make it", "%s, wilco"] if not ac.on_ground else ["off at %s", "%s", "next at %s"], k) % t
		"HEADING":
			var h := "{hdg:%f}" % float(c.get("hdg", 0.0)); var tn := str(c.get("turn", ""))
			var side := "left" if tn == "L" else ("right" if tn == "R" else "")
			if c.get("orbit", false): return pick(["holding here, left turns", "left turns over present position", "we'll hold right here, turning left"], k)
			if side == "": return pick(["heading %s", "fly heading %s", "%s on the heading"], k) % h
			return side + String(pick([" heading %s", " to %s", " turn %s"] if not brit else [" heading %s", " turn heading %s"], k)) % h
		"ALTITUDE":
			var ft := int(c.get("ft", 0)); var a := "{alt:%d}" % ft; var d := ft - ac.alt()
			var tail := pick([" until established", " till established"], k) as String if _is_ils(all) else ""
			if absf(d) < 200.0: return "maintain " + a + tail
			var ups := ["up to %s", "climb and maintain %s", "climbing %s"]; var dns := ["down to %s", "descend and maintain %s", "descending %s"]
			if not _is_ils(all) and absf(d) > 1500.0:
				var lv := "leaving {alt:%d} for %%s" % int(ac.alt()); ups.append(lv); dns.append(lv)
			if brit: ups = ["climb %s", "climbing to %s", "climb and maintain %s"]; dns = ["descend %s", "descending to %s", "descend and maintain %s"]
			return String(pick(ups if d > 0 else dns, k)) % a + tail
		"SPEED":
			var kt := float(c.get("kt", -1.0))
			if kt < 0.0: return pick(["normal speed", "resume normal speed", "speed our discretion"], k)
			return pick(["speed {spd:%d}", "{spd:%d} knots", ("maintaining {spd:%d}" if absf(kt - ac.ias) < 6.0 else ("slowing to {spd:%d}" if kt < ac.ias else "speeding up to {spd:%d}"))], k) % int(kt)
		"DIRECT": return pick(["direct {fix:%s}", "going direct {fix:%s}", "straight to {fix:%s}"] if not brit else ["direct {fix:%s}", "routing direct {fix:%s}"], k) % str(c.get("fix", ""))
		"APPROACH":
			var rw := str(c.get("runway", "")); var vis := str(c.get("kind", "ILS")) == "VIS"
			if vis: return pick(["cleared visual {rwy:%s}", "cleared for the visual, {rwy:%s}", "cleared visual approach runway {rwy:%s}"], k) % rw
			return pick(["cleared %s {rwy:%s}", "cleared %s runway {rwy:%s} approach", "cleared the %s, {rwy:%s}"], k) % [_beam(c.get("kind", "ILS")), rw]
		"CANCEL_APPROACH": return pick(["approach clearance cancelled", "cancel approach, breaking off", "breaking off the approach"], k)
		"CONTACT":
			var to := StringName(str(c.get("pos", ""))); var nm := _facility_short(to, ac); var fq := str(c.get("freq", Airport.FREQ.get(to, "")))
			var f := "{short:7}" if to == &"GND" and ac.controller == &"TWR" and fq == Airport.FREQ[to] else "{freq:%s}" % fq
			return pick(["%s on %s", "over to %s, %s", "%s, %s"] if not brit else ["contact %s %s", "%s on %s", "to %s, %s"], k) % [nm, f]
		"RADAR_CONTACT": return "" if all.size() > 1 else pick(["roger", "thank you", "copy"], k)
		"ROGER", "WIND", "NEGATIVE": return "" if all.size() > 1 else pick(["roger", "copy, thanks", "thank you"], k)
		"STANDBY": return pick(["standing by", "standby", "roger, standing by"], k)
		"SAY_AGAIN", "LIGHT": return ""
		"ASK": return tokenize(Sim.events.stories.answer(ac, str(c.get("what", "nature")))) if Sim.events != null else "everything is normal here"
		"TELL_GEAR": return pick(["roger, thank you for looking", "copied, thanks for the look"], k)
		"TRAFFIC":
			var o := find_aircraft(c.get("id", -1))
			var seen: bool = o != null and Units.dist_nm(ac.pos, o.pos) < minf(Sim.wx.vis_sm * 0.8, 6.0) and absf(o.alt() - Sim.wx.ceiling_ft) > 300.0 and (o.alt() < Sim.wx.ceiling_ft) == (ac.alt() < Sim.wx.ceiling_ft)
			return pick(["traffic in sight", "we have the traffic", "traffic in sight, thanks"] if seen else ["looking for traffic", "looking", "negative contact, looking"], k)
	return "roger"

const _SHORT_CMD := {"HEADING": "the turn", "ALTITUDE": "that altitude", "SPEED": "that speed", "DIRECT": "direct", "APPROACH": "the approach", "TAKEOFF": "takeoff", "LUAW": "line up", "LAND": "the landing", "CROSS": "to cross", "TAXI": "taxi", "TAXI_GATE": "taxi", "PUSHBACK": "push", "EXIT": "that exit", "GO_AROUND": "go-around", "CLEARANCE": "that clearance", "CONTACT": "the frequency change", "GIVE_WAY": "to give way"}

static func _unable(cmd: Dictionary, reason: String, key: String) -> String:
	var r := reason.strip_edges().trim_suffix(".")
	if r != "" and r.length() > 1 and r[1] == r[1].to_lower() and r[1] != r[1].to_upper(): r = r[0].to_lower() + r.substr(1)
	var what: String = _SHORT_CMD.get(String(cmd.t), "")
	var lead: String = "unable" + ((" " + what) if what != "" and roll(key, 2) == 0 else "")
	return lead + ("" if r == "" else ", " + tokenize(r))

static func say_again(ac: Aircraft, key: Variant, long := false) -> Dictionary:
	var r := render(pick(["say again for {cs}", "{fac}, {cs}, say again please", "sorry, that was broken, say again for {cs}"] if not long else ["say again all after the first part for {cs}, that was a lot", "{cs}, sorry, one more time a bit slower please", "{fac}, {cs}, we missed most of that, say again"], key), ac, facility(ac.controller, ac))
	r.kind = "SAY_AGAIN"
	return r

## The controller catching a wrong readback: "Meridian 214, negative, turn left heading 260."
static func correction(pos: StringName, ac: Aircraft, cmd: Dictionary) -> Dictionary:
	var r := render("{cs}, negative, " + _atc_part(cmd, pos, ac, [cmd]).replace("{wind}, ", ""), ac, facility(pos, ac))
	r.kind = "NEGATIVE"; r.cmds = [cmd]
	return r

static func corrected_readback(ac: Aircraft, cmd: Dictionary, key: Variant) -> Dictionary:
	var body := _readback_part(cmd, ac, [cmd], style_of(ac), str(key))
	var r := render(String(pick(["correction, %s, {cs}", "sorry about that, %s, {cs}", "my mistake, %s, {cs}"], key)) % body, ac)
	r.kind = "READBACK"
	return r

# ------------------------------------------------------------------ pilot calls
## A call the pilot starts. opts: seed, repeat (0 = first time, then increasingly pointed), first (first call on this frequency),
## declared (this aircraft has already declared its emergency), waited (seconds since the request). data: free extras from sim: reason, text, souls, runway, fix, intentions.
static func pilot(ac: Aircraft, kind: StringName, pos: StringName, data := {}, opts := {}) -> Dictionary:
	var st := style_of(ac); var key := "%s|%s|%s" % [ac.callsign, kind, str(opts.get("seed", 0))]
	var rep := int(opts.get("repeat", 0))
	var tpl := _repeat_call(ac, kind, rep, float(opts.get("waited", 0.0)), key, data, opts.get("alive", false)) if rep > 0 else ""
	if tpl == "": tpl = _call(ac, kind, st, key, data, bool(opts.get("first", true)), bool(opts.get("declared", false)))
	var r := render(tpl, ac, facility(pos, ac))
	r.kind = String(kind)
	return r

static func _runway_for(ac: Aircraft, data: Dictionary) -> String:
	if data.has("runway"): return str(data.runway)
	if ac.approach_runway != "": return ac.approach_runway
	if ac.assigned_runway != "": return ac.assigned_runway
	var l: Array = Sim.rwy_config.get("arr" if ac.is_arrival else "dep", [])
	return str(l[0]) if not l.is_empty() else "27L"

## The runway somebody wants to cross, both ends: "09R/27L"
static func _over(ac: Aircraft, data: Dictionary) -> String:
	var pr := str(data.get("runway", ac.hold_short[0] if not ac.hold_short.is_empty() else "09R/27L"))
	if not pr.contains("/") and Airport.RWY.has(pr): pr = Airport.RWY[pr].pair
	return pr if Airport.PAIRS.has(pr) else "09R/27L"

static func _where(ac: Aircraft) -> String:
	return _stand(ac.stand) if ac.stand != "" else "the ramp"

static func _atis() -> String:
	return "{let:%s}" % str(Sim.atis.get("letter", "A"))

static func _call(ac: Aircraft, kind: StringName, st: int, key: String, data: Dictionary, first: bool, declared := false) -> String:
	var brit := st >= Style.BRITISH
	var hi := ", " + greeting(st) if roll(key + "hi", 100) < (30 if st == Style.BRISK else 60) and first else ""
	var open := "{fac}%s, {cs}" % hi if first else "{cs}"
	var rw := _runway_for(ac, data); var info := "information " + _atis()
	var body: Variant = ""
	if data.has("text") and not kind in [&"MAYDAY", &"PAN"]: return open + ", " + tokenize(str(data.text))
	match kind:
		&"CLEARANCE":
			var d := _destination(ac)
			if ac.vfr: body = [", at %s, VFR to the %s, with %s, request clearance", " at %s, looking for a VFR departure to the %s, we have %s"].map(func(x): return x % [_where(ac), compass_word(Units.hdg_of(Airport.fix_pos(ac.fix))) if Airport.FIXES.has(ac.fix) else "north", info])
			elif brit: body = [", {typ:%s} at %s, with %s, request clearance to %s" % [ac.type, _where(ac), info, d], ", %s, %s, requesting IFR clearance to %s" % [_where(ac), info, d], ", %s with %s, clearance to %s please" % [_where(ac), info, d]]
			else: body = [", %s, IFR to %s, %s, ready to copy" % [_where(ac), d, info], " at %s, clearance to %s with %s" % [_where(ac), d, info], ", looking for our clearance to %s, we're at %s with %s" % [d, _where(ac), info]]
		&"PUSH":
			body = [", %s, ready to push" % _where(ac), ", %s, request push" % _where(ac), " at %s, buttoned up and ready for the push" % _where(ac)] if not brit else [", %s, request pushback" % _where(ac), ", %s, fully ready, request push and start" % _where(ac), " on %s, ready for pushback please" % _where(ac)]
		&"TAXI":
			var push: bool = ac.phase == Aircraft.Phase.PUSHBACK or ac.phase == Aircraft.Phase.PARKED
			body = [", push complete, ready to taxi", ", ready to taxi with " + _atis(), ", off %s, ready to taxi" % _where(ac)] if push else [", ready to taxi", ", request taxi", ", we're ready to go"]
			if brit: body = [", request taxi", ", push complete, tug's away, request taxi" if push else ", requesting taxi instructions", ", ready for taxi with " + info]
		&"TAKEOFF", &"READY":
			var at := hold_point(ac, Airport.RWY[rw].pair if Airport.RWY.has(rw) else ""); var a := " at {twy:%s}" % at if at != "" else ""
			body = [", holding short runway {rwy:%s}%s, ready", ", short of {rwy:%s}%s, ready to go", ", number one for {rwy:%s}%s, ready for departure"] if not brit else [", holding point runway {rwy:%s}%s, ready for departure", ", short of runway {rwy:%s}%s, fully ready"]
			if not data.get("first", true): body = [", in the line for {rwy:%s}%s, ready in sequence", ", behind the one at the line for {rwy:%s}%s, ready when it's our turn"]
			body = body.map(func(x): return x % [rw, a])
		&"CROSS":
			var pr := _over(ac, data)
			var at := hold_point(ac, pr); var a := " at {twy:%s}" % at if at != "" else ""
			body = [", holding short {rwy:%s}%s, request crossing", ", short of {rwy:%s}%s, ready to cross", ", holding short of runway {rwy:%s}%s"].map(func(x): return x % [pr, a])
		&"LANDING":
			var nm := distance_out(ac, rw); var k := "visual" if ac.approach_kind == "VIS" else _beam(ac.approach_kind)
			body = [", {n:%d} mile final, runway {rwy:%s}" % [nm, rw], ", %s runway {rwy:%s}, {nm:%d} out" % [k, rw, nm], ", with you on the %s, {rwy:%s}, {n:%d} mile final" % [k, rw, nm]] if not brit else [", established %s runway {rwy:%s}, {nm:%d}" % [k, rw, nm], ", on the %s for runway {rwy:%s}, {n:%d} mile final" % [k, rw, nm]]
		&"TAXI_IN":
			var at := hold_point(ac); var a := " at {twy:%s}" % at if at != "" else ""
			body = [", clear of {rwy:%s}%s, going to %s", ", off {rwy:%s}%s for %s", ", runway {rwy:%s} vacated%s, request taxi to %s"].map(func(x): return x % [rw, a, _where(ac)])
		&"CLEAR_OF_RUNWAY":
			var at := hold_point(ac); var a := " at {twy:%s}" % at if at != "" else ""
			body = [", clear of {rwy:%s}%s", ", clear of the runway{x}%s", ", runway {rwy:%s} vacated%s"].map(func(x: String): return x.replace("{x}", "") % ([rw, a] if x.contains("{rwy") else [a]))
		&"CHECKIN": body = _checkin(ac, st, info)
		&"HANDOFF":
			var nx: StringName = data.get("pos", {&"DEL": &"GND", &"GND": &"TWR", &"TWR": &"GND" if ac.on_ground and ac.is_arrival else &"APP", &"APP": &"TWR" if ac.is_arrival else &"CTR"}.get(ac.controller, &"CTR"))
			body = [", should we go to %s?", ", would you like us with %s?", ", ready for %s when you are"].map(func(x): return x % _facility_short(nx, ac))
		&"GOING_AROUND":
			var why := str(data.get("reason", "")); var w := ", " + tokenize(why[0].to_lower() + why.substr(1)) if why != "" else ""
			return pick(["{cs}, going around", "{cs} is going around", "{fac}, {cs}, on the go"], key) + w
		&"MAYDAY", &"PAN": return _emergency(ac, kind, key, data, declared)
		&"POSITION":
			var d := maxi(1, roundi(Units.dist_nm(ac.pos, Airport.TOWER_POS))); var dir := compass_word(Units.bearing(Airport.TOWER_POS, ac.pos))
			body = [", {nm:%d} %s of the field, {alt:%d}", ", {nm:%d} to the %s at {alt:%d}", ", we're {nm:%d} %s, {alt:%d}"].map(func(x): return x % [d, dir, int(ac.alt())])
		&"REJECTED_TAKEOFF", &"ABORT": 
			var why := str(data.get("reason", "")); return pick(["{cs}, aborting takeoff", "{cs}, rejecting, we're stopping on the runway", "{fac}, {cs}, stopping on the runway"], key) + (", " + tokenize(why[0].to_lower() + why.substr(1)) if why != "" else "")
		&"MIN_FUEL", &"LOW_FUEL": return pick(["{fac}, {cs}, minimum fuel", "{cs}, just to advise, we're minimum fuel", "{cs}, declaring minimum fuel, %s left" % _minutes(ac.fuel_min)], key)
		&"FIELD_IN_SIGHT": body = [", field in sight", ", we have the airport in sight", ", runway {rwy:%s} in sight" % rw]
		&"TRAFFIC_IN_SIGHT": body = [", traffic in sight", ", we have the traffic", ", got the traffic now"]
		&"BIRD_STRIKE": body = [", we just took a bird strike", ", for your information, bird strike on the departure end", ", birds on the runway, we hit a couple"]
		&"WINDSHEAR": body = [", wind shear on final, plus and minus one five knots", ", caution, wind shear at five hundred feet"]
		&"RADIO_CHECK": body = [", radio check", ", how do you read?", ", are you there?"]
		&"VECTORS": body = [", request vectors", ", looking for vectors to the final", ", we need a heading"]
		&"STUCK": body = [", we cannot move, request a tug", ", we're nose to nose with traffic here"]
		_: body = [", request", ", standing by for instructions"]
	var out: String = open + (str(pick(body, key)) if body is Array else str(body))
	if st == Style.RELAXED and roll(key + "pls", 100) < 20 and not out.contains("?") and kind in [&"PUSH", &"TAXI", &"CLEARANCE", &"TAXI_IN"]: out += ", whenever you're ready"
	elif brit and roll(key + "pls", 100) < 25 and not out.contains("please") and kind in [&"PUSH", &"TAXI", &"CROSS", &"TAXI_IN"]: out += ", please"
	return out

static func _checkin(ac: Aircraft, st: int, info: String) -> Array:
	var now := int(round(ac.alt() / 100.0)) * 100; var to := int(ac.asg_alt) if ac.asg_alt > 0.0 else 0
	var mv := "level {alt:%d}" % now
	if to > 0 and to - now > 250: mv = pick(["passing {alt:%d}, climbing {alt:%d}", "leaving {alt:%d} for {alt:%d}", "through {alt:%d}, climbing {alt:%d}"], ac.callsign) % [now, to]
	elif to > 0 and now - to > 250: mv = pick(["descending through {alt:%d} for {alt:%d}", "leaving {alt:%d} for {alt:%d}", "out of {alt:%d}, down to {alt:%d}"], ac.callsign) % [now, to]
	elif to > 0: mv = ("maintaining" if st >= Style.BRITISH else "level") + " {alt:%d}" % to
	if ac.controller == &"TWR": return [", " + mv, ", with you, " + mv]
	if not ac.is_arrival:
		var sid := ", {proc:%s} departure" % ac.sid if ac.sid != "" else ""
		return [", " + mv, ", " + mv + sid, ", with you, " + mv]
	var star := ", {proc:%s} arrival" % ac.star if ac.star != "" else ""
	return [", %s%s, %s" % [mv, star, info], ", with you, %s, %s" % [mv, info], ", checking in, %s, we have %s" % [mv, _atis()]]

static func _minutes(n: float) -> String: return "{mins:%d} minute%s" % [maxi(1, int(n)), "" if n < 2.0 else "s"]

static func _emergency(ac: Aircraft, kind: StringName, key: String, data: Dictionary, declared: bool) -> String:
	var what: Array = {
		"engine": ["we've lost an engine", "engine failure", "we have an engine out"], "medical": ["we have a passenger with chest pains", "medical emergency, one passenger unconscious", "we have a medical emergency in the cabin"],
		"fuel": ["we are low on fuel", "fuel emergency"], "gear": ["we have an unsafe gear indication", "the nose gear is not showing down"], "bird": ["multiple bird strike, engine vibration", "bird strike, we're losing thrust on one engine"],
		"hydraulic": ["we've lost a hydraulic system", "hydraulic failure, limited flight controls"], "radio": ["we have radio trouble"],
	}.get(ac.emergency, ["declaring an emergency"])
	if ac.on_fire: what = ["engine fire", "we have a fire indication on an engine"]
	var said := tokenize(str(data.text)) if data.has("text") else str(pick(what, key))
	var want := tokenize(str(data.get("intentions", "")))
	if want == "":
		if ac.on_ground: want = "we need the fire trucks" if ac.on_fire or ac.emergency == "engine" else "request assistance"
		else: want = pick(["request immediate return", "we need to come straight back"], key) if not ac.is_arrival else pick(["request priority landing", "we need to land as soon as possible"], key)
	if declared: return "{fac}, {cs}, %s, %s" % [said, want] # everybody knows by now
	var souls := int(data.get("souls", ac.pax + (6 if ac.airline != "" else (1 if ac.type == "C172" else 2)))) # one pilot in the small one: it has four seats
	var urgent := kind == &"MAYDAY"
	var head := "mayday, mayday, mayday, {fac}, {cs}" if urgent else "pan-pan, pan-pan, pan-pan, {fac}, {cs}"
	if not data.get("all", false) and Sim.events != null and Sim.events.current.get("ac") == ac: return head + ", %s, %s" % [said, want]      # who and how many comes when somebody asks
	return head + ", %s, %s. {mins:%d} souls on board, %s of fuel" % [said, want, souls, _minutes(ac.fuel_min)]

static func _repeat_call(ac: Aircraft, kind: StringName, rep: int, waited: float, key: String, data: Dictionary, alive := false) -> String:
	var rw := _runway_for(ac, data)
	var want: String = {&"CLEARANCE": "our clearance", &"PUSH": "pushback at " + _where(ac), &"TAXI": "taxi", &"TAKEOFF": "departure, runway {rwy:%s}" % rw, &"LANDING": "landing clearance", &"TAXI_IN": "taxi to " + _where(ac), &"CHECKIN": "further instructions", &"HANDOFF": "a frequency change"}.get(kind, "")
	if want == "": return ""
	if kind == &"LANDING":
		var nm := distance_out(ac, rw); var fin := "short final" if nm <= 1 else "{n:%d} mile final" % nm
		if rep == 1: return pick(["{fac}, {cs}, %s, runway {rwy:%s}, are we cleared to land?", "{cs}, %s for {rwy:%s}, looking for landing clearance", "{fac}, {cs} is on a %s, {rwy:%s}, landing clearance?"], key) % [fin, rw]
		return pick(["{fac}, {cs}, %s, we need a landing clearance or we're going around", "{fac}, {cs}, %s, confirm cleared to land?"], key) % fin
	var mins := maxi(1, int(round(waited / 60.0)))
	if kind == &"CROSS": # who stands at a line names the runway
		var over := _over(ac, data)
		if rep >= 3 and (not alive or waited >= 240.0): return pick(["{fac}, {cs}, it's been {mins:%d} minutes now, can we cross {rwy:%s}?", "{fac}, {cs}, {mins:%d} minutes waiting to cross {rwy:%s}, what's the delay?"], key) % [maxi(2, mins), over]
		return pick(["{fac}, {cs}, still waiting to cross {rwy:%s}", "{fac}, {cs}, still holding short of {rwy:%s}, ready to cross", "{fac}, {cs}, can we cross {rwy:%s} now?"], key) % over
	if alive and rep > 1: # they hear him talk to others
		if waited < 240.0: return pick(["{fac}, {cs}, still waiting on %s", "{fac}, {cs}, we're ready any time for %s"], key) % want
		return pick(["{fac}, {cs}, it's been {mins:%d} minutes now, any word on %s?", "{fac}, {cs}, {mins:%d} minutes waiting for %s, what's the delay?"], key) % [mins, want]
	match rep:
		1: return pick(["{fac}, {cs}, just checking on %s", "{fac}, {cs}, did you copy our request for %s?", "{fac}, {cs}, still waiting for %s"], key) % want
		2: return pick(["{fac}, {cs}, still waiting on %s", "{fac}, {cs}, we're ready any time for %s", "{fac}, how do you read {cs}? Standing by for %s"], key) % want
	return pick(["{fac}, {cs}, it's been {mins:%d} minutes now, any word on %s?", "{fac}, {cs}, {mins:%d} minutes waiting for %s, what's the delay?", "{fac}, {cs}, is anybody there? {mins:%d} minutes waiting for %s"], key) % [maxi(2, mins), want]

# ------------------------------------------------------------------ ATIS
## Recorded airport information built from the current weather and runway use. Returns {text, spoken}.
static func atis(letter: String, wx: WeatherState = Sim.wx, cfg: Dictionary = Sim.rwy_config, hour: float = Sim.hour) -> Dictionary:
	var hhmm := "%02d%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]
	var t := "%s information {let:%s}, time {n:%s}. {wind}. " % [Airport.NAME, letter, hhmm]
	t += "Visibility %s. " % ("{n:10}" if wx.vis_sm >= 9.5 else ("one half" if wx.vis_sm < 0.75 else "{n:%d}" % roundi(wx.vis_sm)))
	if wx.precip != "none": t += ("Heavy " if wx.precip_rate > 0.75 else ("Light " if wx.precip_rate < 0.35 else "")) + wx.precip + (", thunderstorms in the vicinity" if wx.thunder else "") + ". "
	elif wx.vis_sm < 1.0: t += "Fog. "
	if wx.ceiling_ft > 50000.0 or wx.cover < 0.12: t += "Sky clear. "
	else: t += "%s {alt:%d}. " % ["Overcast" if wx.cover > 0.85 else ("Ceiling broken" if wx.cover > 0.55 else "Scattered clouds"), int(maxf(100.0, wx.ceiling_ft))]
	t += "Temperature {n:%d}, dew point {n:%d}. Altimeter {altim}. " % [roundi(wx.temp_c), roundi(wx.dew_c)]
	var arr := " and ".join(cfg.get("arr", []).map(func(r): return "{rwy:%s}" % r)); var dep := " and ".join(cfg.get("dep", []).map(func(r): return "{rwy:%s}" % r))
	t += "%s approach in use, landing runway %s, departing runway %s. " % ["ILS" if not wx.is_vmc() or wx.vis_sm < 5.0 else "ILS and visual", arr, dep]
	return render(t + "Advise on initial contact you have information {let:%s}" % letter)
