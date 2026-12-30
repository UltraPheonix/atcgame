class_name FlightPlans
extends RefCounted
## Who flies where: airlines, airports, filed plans, squawks, spoken callsigns and the clearance Delivery should give.
## Strip data may contain a mistake: `ac.plan_errors` lists the wrong keys ("cruise" "sid" "squawk"); the right values
## are always available from correct(ac).

const FIX_SIDE := {"SALTY": 1, "DUNES": -1}      ## leaves to the north (1) or to the south (-1): which runway keeps the routes apart
const AIRLINES_PATH := "res://sim/data/airlines.json"
const AIRPORTS_PATH := "res://sim/data/airports.json"
const INITIAL_ALT := 5000
## Longest and shortest sector (nm) an airline would sensibly put a type on.
const RANGE := {"A320": [180, 2700], "A321": [250, 3500], "B738": [180, 2800], "E190": [120, 1700], "CRJ9": [100, 1250], "AT76": [80, 800], "A333": [1000, 5600], "B789": [1200, 7200], "B77W": [1500, 7300], "B748": [500, 6500], "B763": [350, 5600], "C56X": [100, 1500], "C172": [60, 420]}
const SEATS := {"A320": 168, "A321": 206, "B738": 174, "E190": 100, "CRJ9": 76, "AT76": 70, "A333": 292, "B789": 284, "B77W": 354, "B748": 0, "B763": 0, "C56X": 8, "C172": 3}
const EXIT_AIRWAYS := {
	"SALTY": [["J581", "PEPKI"], ["Q806", "TUDEP"], ["N312A", "LARNN"]], "EMBER": [["N286C", "DOVEY"], ["J62", "SLATN"], ["Q822", "BEXET"]],
	"DUNES": [["J174", "MARLO"], ["Q75", "GEDIC"], ["J79", "TARYN"]], "WESTN": [["J49", "PONCT"], ["Q818", "WOZEE"], ["J68", "HANKK"]],
}
const ENTRY_AIRWAYS := {
	"HARBR": [["N271B", "ALLEX"], ["J585", "TOPPS"]], "KELPP": [["Q79", "PORGY"], ["J121", "SARDI"]],
	"MOSSI": [["Q480", "ORRKK"], ["J75", "CUTTA"]], "WINDR": [["J547", "BRADD"], ["Q935", "EBONY"]],
}
const ONES := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
const TENS := ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
const PHONETIC := {"A": "alpha", "B": "bravo", "C": "charlie", "D": "delta", "E": "echo", "F": "foxtrot", "G": "golf", "H": "hotel", "I": "india", "J": "juliett", "K": "kilo", "L": "lima", "M": "mike", "N": "november", "O": "oscar", "P": "papa", "Q": "quebec", "R": "romeo", "S": "sierra", "T": "tango", "U": "uniform", "V": "victor", "W": "whiskey", "X": "x-ray", "Y": "yankee", "Z": "zulu"}

static var _airlines: Array = []
static var _airports := {}
static var _home := {}

var sim
var rng := RandomNumberGenerator.new()
var error_rate := 0.12       ## share of departures whose strip carries one mistake
var _next_id := 1
var _used_callsigns := {}
var _used_squawks := {}
var _voice := 0

func setup(s) -> void:
	sim = s
	rng.seed = hash("plans") + int(sim.cfg.get("seed", 1)) if "cfg" in sim else 1
	_next_id = 1; _used_callsigns.clear(); _used_squawks.clear()
	_voice = rng.randi() % 40
	load_data()

func step(_dt: float) -> void:
	pass

# ------------------------------------------------------------------ data
static func load_data() -> void:
	if not _airlines.is_empty(): return
	_airlines = _read(AIRLINES_PATH)
	var d: Dictionary = _read(AIRPORTS_PATH)
	_home = d.home; _airports = d.airports
	for k in _airports:
		var a: Dictionary = _airports[k]
		a.icao = k; a.dist = _dist_nm(_home, a); a.bearing = _bearing(_home, a)

static func _read(path: String) -> Variant:
	var j = load(path)          # goes through the resource loader so that it also works from an exported pack
	if j is JSON: return j.data
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func airlines() -> Array:
	load_data(); return _airlines

static func airports() -> Dictionary:
	load_data(); return _airports

static func airline(code: String) -> Dictionary:
	load_data()
	for a in _airlines:
		if a.code == code: return a
	return {}

static func airport_name(icao: String) -> String:
	if icao == Airport.ICAO: return "Halden Bay"
	return airports().get(icao, {}).get("name", icao)

static func city(icao: String) -> String:
	if icao == Airport.ICAO: return "Halden Bay"
	return airports().get(icao, {}).get("city", icao)

static func _dist_nm(a: Dictionary, b: Dictionary) -> float:
	var f1 := deg_to_rad(a.lat); var f2 := deg_to_rad(b.lat); var dl := deg_to_rad(b.lon - a.lon)
	return acos(clampf(sin(f1) * sin(f2) + cos(f1) * cos(f2) * cos(dl), -1.0, 1.0)) * 3440.07

static func _bearing(a: Dictionary, b: Dictionary) -> float:
	var f1 := deg_to_rad(a.lat); var f2 := deg_to_rad(b.lat); var dl := deg_to_rad(b.lon - a.lon)
	return fposmod(rad_to_deg(atan2(sin(dl) * cos(f2), cos(f1) * sin(f2) - sin(f1) * cos(f2) * cos(dl))), 360.0)

# ------------------------------------------------------------------ rules
static func exit_fix(bearing: float) -> String:
	if bearing >= 318.0 or bearing < 42.0: return "SALTY"
	if bearing < 130.0: return "EMBER"
	if bearing < 236.0: return "DUNES"
	return "WESTN"

static func entry_fix(bearing: float) -> String:
	if bearing < 88.0: return "HARBR"
	if bearing < 222.0: return "KELPP"
	if bearing < 271.0: return "MOSSI"
	return "WINDR"

## Semicircular rule: courses 000-179 fly odd levels, 180-359 even ones.
static func level_ok(fl: int, course: float) -> bool:
	var odd := (fl / 10) % 2 == 1
	return odd == (fposmod(course, 360.0) < 180.0)

static func cruise_level(type: String, dist: float, course: float, r: float) -> int:
	var lo := 330; var hi := 390
	if type == "C172": lo = 60; hi = 90
	elif type == "AT76": lo = 180; hi = 240
	elif dist < 230.0: lo = 190; hi = 230
	elif dist < 380.0: lo = 240; hi = 290
	elif dist < 650.0: lo = 290; hi = 340
	elif type in ["B77W", "B748", "A333", "B763"]: lo = 300 if dist > 3500.0 else 320; hi = 360
	elif type == "C56X": lo = 360; hi = 410
	var fl := int(round(lerpf(lo, hi, r) / 10.0)) * 10
	if not level_ok(fl, course): fl += 10 if fl + 10 <= hi or fl - 10 < lo else -10
	return fl

## What Delivery should clear this departure for.
static func correct(ac: Aircraft) -> Dictionary:
	if ac.tags.has("plan"): return ac.tags.plan
	return {"sid": Airport.DEP_FIXES.get(ac.fix, {}).get("sid", ac.sid), "alt": INITIAL_ALT, "cruise": ac.cruise_fl, "squawk": ac.squawk}

## Which parts of a CLEARANCE command are wrong for this aircraft ("sid" "alt" "cruise" "squawk").
static func clearance_errors(ac: Aircraft, cmd: Dictionary) -> Array:
	var ok := correct(ac); var out := []
	if str(cmd.get("sid", ac.sid)) != str(ok.sid): out.append("sid")
	if int(cmd.get("alt", ac.initial_alt)) != int(ok.alt): out.append("alt")
	var course: float = ac.tags.get("course", 90.0 if (int(ok.cruise) / 10) % 2 == 1 else 270.0)
	var cr := int(cmd.get("cruise", ac.cruise_fl))
	if cr != int(ok.cruise) and (not level_ok(cr, course) or absi(cr - int(ok.cruise)) > 40): out.append("cruise")
	if str(cmd.get("squawk", ac.squawk)) != str(ok.squawk): out.append("squawk")
	return out

# ------------------------------------------------------------------ spoken forms
static func say_number(n: int) -> String:
	if n < 20: return ONES[n]
	if n < 100: return TENS[n / 10] + ("" if n % 10 == 0 else " " + ONES[n % 10])
	if n == 1000: return "one thousand"
	var hi := n / 100; var lo := n % 100
	if lo == 0: return say_number(hi) + " hundred"
	return say_number(hi) + (" oh " + ONES[lo] if lo < 10 else " " + say_number(lo))

static func say_chars(s: String) -> String:
	var out := PackedStringArray()
	for c in s.to_upper():
		if c >= "0" and c <= "9": out.append("niner" if c == "9" else ONES[int(c)])
		elif PHONETIC.has(c): out.append(PHONETIC[c])
	return " ".join(out)

# ------------------------------------------------------------------ making flights
func new_squawk() -> String:
	for i in 200:
		var c := "%d%d%d%d" % [rng.randi_range(1, 6), rng.randi_range(0, 7), rng.randi_range(0, 7), rng.randi_range(1, 7)]
		if not _used_squawks.has(c): _used_squawks[c] = true; return c
	return "4321"

func release(ac: Aircraft) -> void:
	_used_squawks.erase(ac.squawk); _used_callsigns.erase(ac.callsign)
	if ac.tags.has("plan"): _used_squawks.erase(ac.tags.plan.squawk)

func _weighted(d: Dictionary) -> Variant:
	var tot := 0.0
	for k in d: tot += d[k]
	var r := rng.randf() * tot
	for k in d:
		r -= d[k]
		if r <= 0.0: return k
	return d.keys()[-1]

func pick_airline(cargo := false, sizes := []) -> Dictionary:
	var w := {}
	for a in airlines():
		if a.cargo != cargo: continue
		if not sizes.is_empty() and not a.fleet.keys().any(func(t): return sizes.has(int(AircraftTypes.get_type(t).size))): continue
		w[a.code] = a.share
	return airline(_weighted(w)) if not w.is_empty() else airlines()[0]

func pick_type(al: Dictionary, sizes := []) -> String:
	var w := {}
	for t in al.fleet:
		if sizes.is_empty() or sizes.has(int(AircraftTypes.get_type(t).size)): w[t] = al.fleet[t]
	return _weighted(w) if not w.is_empty() else _weighted(al.fleet)

func pick_airport(al: Dictionary, type: String, want := Callable()) -> Dictionary:
	var pool := []
	var r: Array = RANGE.get(type, [0, 9999])
	for c in (al.cities if not al.is_empty() else airports().keys()):
		var a: Dictionary = airports()[c]
		if a.dist < r[0] or a.dist > r[1]: continue
		if al.is_empty() and not (c.begins_with("K") or c.begins_with("CY")): continue
		pool.append(a)
	if pool.is_empty():
		for c in airports():
			var a: Dictionary = airports()[c]
			if a.dist >= r[0] and a.dist <= r[1]: pool.append(a)
	if want.is_valid():
		var f := pool.filter(want)
		if not f.is_empty(): pool = f
	return pool[rng.randi() % pool.size()]

func _identity(ac: Aircraft, al: Dictionary) -> void:
	ac.id = _next_id; _next_id += 1
	ac.voice = _voice; _voice += 1
	if al.is_empty():
		for i in 50:
			var suffix := "ABCDEFGHJKLMNPQRSTUVWXYZ"
			ac.reg = "N%d%s%s" % [rng.randi_range(100, 989), suffix[rng.randi() % 24], suffix[rng.randi() % 24]]
			if not _used_callsigns.has(ac.reg): break
		ac.callsign = ac.reg; ac.flight_no = ""
		ac.spoken_callsign = AircraftTypes.get_type(ac.type).spoken + " " + say_chars(ac.reg.substr(1))
	else:
		var n := 0
		for i in 80:
			n = rng.randi_range(int(al.numbers[0]), int(al.numbers[1]))
			# avoid confusingly similar numbers on the same frequency
			var clash: bool = _used_callsigns.has(al.code + str(n))
			for c in _used_callsigns:
				if c.substr(3) == str(n): clash = true
			if not clash: break
		ac.airline = al.code; ac.flight_no = str(n); ac.callsign = al.code + str(n)
		ac.spoken_callsign = al.callsign + " " + say_number(n)
		if ac.reg == "": ac.reg = "N%d%s" % [rng.randi_range(200, 989), al.code.substr(0, 2)]
	_used_callsigns[ac.callsign] = true

func _load(ac: Aircraft) -> void:
	var seats: int = SEATS.get(ac.type, 0)
	if ac.type == "C56X": ac.pax = rng.randi_range(2, 7)
	elif ac.type == "C172": ac.pax = rng.randi_range(1, 3)
	elif seats == 0: ac.pax = 0
	else: ac.pax = int(seats * clampf(rng.randfn(0.84, 0.1), 0.45, 1.0))

## opts: type, airline (code), ga: bool, cargo: bool, sizes: Array, reg, dest (icao), clean: bool (no strip errors)
func make_departure(opts := {}) -> Aircraft:
	var ac := Aircraft.new()
	var al := _setup_operator(ac, opts)
	var ap: Dictionary = airports().get(opts.get("dest", ""), {})
	if ap.is_empty(): ap = pick_airport(al, ac.type)
	ac.origin = Airport.ICAO; ac.origin_name = "Halden Bay"
	ac.destination = ap.icao; ac.dest_name = ap.name
	ac.fix = exit_fix(ap.bearing); ac.sid = Airport.DEP_FIXES[ac.fix].sid
	ac.cruise_fl = cruise_level(ac.type, ap.dist, ap.bearing, rng.randf())
	ac.initial_alt = INITIAL_ALT
	var aw: Array = EXIT_AIRWAYS[ac.fix][rng.randi() % 3]
	ac.route = "%s %s %s %s" % [ac.fix, aw[0], aw[1], "DCT" if ap.dist < 700.0 else ("NATV" if ap.bearing < 100.0 and ap.dist > 2000.0 else "J%d" % rng.randi_range(20, 190))]
	ac.squawk = new_squawk()
	ac.fuel_min = clampf(ap.dist / 7.2 + 55.0, 90.0, 900.0)
	ac.tags.course = ap.bearing; ac.tags.dist = ap.dist
	ac.tags.plan = {"sid": ac.sid, "alt": INITIAL_ALT, "cruise": ac.cruise_fl, "squawk": ac.squawk}
	if not opts.get("clean", false) and rng.randf() < error_rate: _spoil(ac)
	return ac

func make_arrival(opts := {}) -> Aircraft:
	var ac := Aircraft.new()
	var al := _setup_operator(ac, opts)
	ac.is_arrival = true
	var want: String = opts.get("fix", "")
	var ap := pick_airport(al, ac.type, func(a): return want == "" or entry_fix(a.bearing) == want)
	ac.origin = ap.icao; ac.origin_name = ap.name
	ac.destination = Airport.ICAO; ac.dest_name = "Halden Bay"
	ac.fix = want if want != "" else entry_fix(ap.bearing)
	ac.star = Airport.ARR_FIXES[ac.fix].star
	ac.cruise_fl = cruise_level(ac.type, ap.dist, ap.bearing + 180.0, rng.randf())
	var aw: Array = ENTRY_AIRWAYS[ac.fix][rng.randi() % 2]
	ac.route = "%s %s %s" % [aw[1], aw[0], ac.star]
	ac.squawk = new_squawk()
	ac.fuel_min = rng.randf_range(48.0, 95.0)
	ac.tags.course = fposmod(ap.bearing + 180.0, 360.0); ac.tags.dist = ap.dist
	return ac

func _setup_operator(ac: Aircraft, opts: Dictionary) -> Dictionary:
	var al := {}
	if opts.has("airline") and opts.airline != "": al = airline(opts.airline)
	elif not opts.get("ga", false) and not (opts.has("airline") and opts.airline == ""): al = pick_airline(opts.get("cargo", false), opts.get("sizes", []))
	if opts.has("type"): ac.type = opts.type
	elif al.is_empty(): ac.type = "C172" if rng.randf() < opts.get("light", 0.25) else "C56X"
	else: ac.type = pick_type(al, opts.get("sizes", []))
	ac.reg = opts.get("reg", "")
	_identity(ac, al); _load(ac)
	return al

func _spoil(ac: Aircraft) -> void:
	var kind := rng.randi() % 3
	match kind:
		0:
			ac.cruise_fl += -10 if rng.randf() < 0.5 else 10
			ac.plan_errors = ["cruise"]
		1:
			var o := Airport.DEP_FIXES.keys().filter(func(f): return f != ac.fix)
			ac.sid = Airport.DEP_FIXES[o[rng.randi() % o.size()]].sid
			ac.plan_errors = ["sid"]
		2:
			var others: Array = sim.aircraft.filter(func(o): return o != ac and o.squawk != "" and o.phase != Aircraft.Phase.ARRIVED) if sim else []
			if others.is_empty(): return
			_used_squawks.erase(ac.squawk)
			ac.tags.plan.squawk = ac.squawk; _used_squawks[ac.squawk] = true
			ac.squawk = others[rng.randi() % others.size()].squawk
			ac.plan_errors = ["squawk"]
	ac.tags.strip_error = ac.plan_errors[0]   # stays after the clearance, for the score

func report() -> Dictionary:
	return {}
