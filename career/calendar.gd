extends RefCounted
## Days, seasons, outlook, challenges, and the settings of the coming shift.
##
## shift_config() returns a Dictionary for Game.start_shift(). It uses the keys of Game.DEFAULT_CONFIG and adds these:
##   career true, day, stage
##   rate               movements per hour (replaces "traffic", which is still filled in as the nearest 0..1 value)
##   arrival_share      0..1, share of the movements that are arrivals (0.5 normally, 0 or 1 in the guided days)
##   mix                {ga: 0..1, cargo: 0..1}: chance that the next flight is general aviation / a freighter; the rest are airline flights
##   ga_types           {"C172": w, "C56X": w}
##   airlines           {code: weight} instead of `share` in airlines.json
##   types              [ids] aircraft types that may come at all
##   contract_flights   [{contract, party, airline ("" = general aviation), type, arrival bool, at_s}] flights that must be part of the schedule (they are included in `rate`, and never more than `expected`)
##   turnround          factor on the time an aircraft stays on its stand
##   runways            ["09R/27L", ..] open runway pairs; runway_span {pair: [x0, x1]} paved part; runway_config {"WEST": {flow, arr, dep}, "EAST": {..}}, without EAST while the runway can only be used to the west
##   entries            {"27L": ["A3"], ..} departure entries; exits [names]; stands [ids]; closed_nodes [ids] for Airport.route(.., {"avoid": ..}); ils [pairs]
##   desks              ["TWR", ..]; covers {"TWR": [positions this desk works]}
##   staffing           position -> "PLAYER" | "AI" | "NONE" (nobody there: calls go unanswered until the player sits down)
##   ai                 position -> parameters of people.ai_params(), {} when nobody is there. Also given for the player's own desk when somebody can take over from them.
##   equipment          equipment.effects() at the start of the shift; faults [{id, kind, at_s, lasts_s, title, text, fallback, effects, parts, mains_off_s}] (Company plays them and keeps Company.effects up to date)
##   machine            equipment.machine(): how to set up systems/building.gd for this airport
##   closures           [{pair, from_s, to_s, reason: "snow"}] times when a runway cannot be used
##   scheduled_events   [{kind, at_s}] for ShiftEvents.trigger(); Company calls it itself
##   event_gap          factor on the time between unplanned events (2 = half as many)
##   wind_shift_at_s    -1, or when the wind turns to the other end of the runway; wind_shift_warning_s before it the regional centre calls
##   wx                 {field of WeatherState: value} to set after the preset (temperature, snow)
##   trucks_ready       true when the fire engines stand by from the start
##   guide              {} or one entry of data/guide.gd with its day
##   briefing           [sentences] for the briefing page
##   expected           movements to expect in the shift; challenge "" or the id of data/challenges.gd

const C := preload("res://career/data/challenges.gd")
const Guide := preload("res://career/data/guide.gd")
const Ledger := preload("res://career/ledger.gd")
const Models := preload("res://career/data/equipment_models.gd")

const DAYS_APART := 5                   ## calendar days between two shifts the player works, so that a career sees all seasons
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const MONTH_LEN := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const WEEKDAYS := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const TEMP := [-4.0, -3.0, 1.0, 7.0, 12.0, 17.0, 20.0, 20.0, 16.0, 10.0, 5.0, -1.0]
const FIRST_DAY := 59                   ## 1 March
## Times of day the player can work. traffic: factor on the movements.
const SLOTS := [
	{"id": "dawn", "name": "Before dawn", "hour": 4.75, "traffic": 0.75}, {"id": "early", "name": "Early", "hour": 7.0, "traffic": 1.0}, {"id": "morning", "name": "Morning", "hour": 9.0, "traffic": 1.0}, {"id": "midday", "name": "Midday", "hour": 12.5, "traffic": 0.92},
	{"id": "afternoon", "name": "Afternoon", "hour": 15.5, "traffic": 1.0}, {"id": "evening", "name": "Evening", "hour": 18.5, "traffic": 1.05}, {"id": "night", "name": "Night", "hour": 21.0, "traffic": 0.75}]
const LENGTHS := [20, 25, 30]           ## minutes
const WORKLOAD := {"calm": {"name": "Calm", "rate": 0.8, "text": "A fifth fewer flights."}, "normal": {"name": "Normal", "rate": 1.0, "text": "As many flights as want to come."}, "busy": {"name": "Busy", "rate": 1.18, "text": "Every free minute is given to another flight."}}
const ATTENDED_CAP := [0.0, 18.0, 27.0, 38.0, 60.0]     ## movements per hour that this many staffed desks can handle
const ONE_RUNWAY := 28.0                ## movements per hour when arrivals and departures share a runway
const WEATHER := {"clear": [30, "Clear"], "fair": [38, "Fair"], "overcast": [20, "Overcast"], "rain": [12, "Rain"]}
const WEATHER_WORDS := {"clear": "Clear", "fair": "Fair, some cloud", "overcast": "Overcast, cloud at 3,200 ft", "rain": "Rain, visibility 3 miles", "fog": "Fog, visibility 1/2 mile", "storm": "Thunderstorms, gusts to 34 knots", "snow": "Snow, visibility 1 mile"}
const RADAR_AIRLINES := {"HBL": 30.0, "RDG": 38.0, "BLW": 48.0, "SKL": 52.0, "SNT": 52.0, "NTC": 56.0, "MBA": 64.0, "ALB": 70.0, "AUR": 74.0, "PCR": 80.0, "VTX": 62.0, "NVC": 58.0}   ## reputation at which an airline sends single flights without a contract
const FLEET := {"HBL": ["AT76"], "RDG": ["CRJ9", "E190", "AT76"], "BLW": ["E190", "A320"], "SKL": ["B738", "A320", "A321"], "SNT": ["A321", "B738"], "NTC": ["B738", "A320", "E190", "A333"], "MBA": ["A320", "A321", "B789", "B77W", "E190"], "ALB": ["A333", "B789", "A321"], "AUR": ["A333", "B789", "A321"], "PCR": ["B77W", "B789"], "VTX": ["B748", "B763"], "NVC": ["B763"]}
const SHARE := {"HBL": 6.0, "RDG": 12.0, "BLW": 7.0, "SKL": 15.0, "SNT": 5.0, "NTC": 17.0, "MBA": 20.0, "ALB": 8.0, "AUR": 3.0, "PCR": 4.0, "VTX": 4.0, "NVC": 3.0}
const GA_SHARE := [1.0, 1.0, 0.45, 0.13, 0.06]

var co

func setup(c) -> void:
	co = c

# ------------------------------------------------------------------ dates
## In the small tower one sleeps there and wakes up the next morning.
func apart() -> int: return 1 if co.s.get("place", "") == "small" else DAYS_APART
func _doy(day: int) -> int: return (FIRST_DAY + (day - 1) * apart()) % 365
func month(day := 0) -> int: ## 1..12
	var d := _doy(day if day > 0 else co.s.day)
	for i in 12:
		if d < MONTH_LEN[i]: return i + 1
		d -= MONTH_LEN[i]
	return 12
func date_text(day := 0) -> String:
	var n: int = day if day > 0 else co.s.day
	var d := _doy(n); var m := 0
	while d >= MONTH_LEN[m]: d -= MONTH_LEN[m]; m += 1
	return "%s %d %s" % [WEEKDAYS[((n - 1) * apart()) % 7], d + 1, MONTHS[m]]
static func clock(h: float) -> String:
	var m := roundi(fposmod(h, 24.0) * 60.0) % 1440
	return "24:00" if h == 24.0 else "%02d:%02d" % [m / 60, m % 60]

# ------------------------------------------------------------------ weather and outlook
func challenge(day := 0) -> Dictionary:
	var d: int = day if day > 0 else co.s.day
	for c in co.s.challenges:
		if int(c.day) == d and not c.done: return c
	return {}

func weather(day := 0) -> String:
	var d: int = day if day > 0 else co.s.day
	if Guide.DAYS.has(d) and co.s.guide.on: return Guide.DAYS[d].cfg.weather
	var c := challenge(d)
	if not c.is_empty() and C.C[c.id].weather != "": return C.C[c.id].weather
	return _ordinary(d)

func _ordinary(d: int) -> String:
	var r: RandomNumberGenerator = co.rng("weather", d); var x := r.randf() * 100.0
	for k in WEATHER:
		x -= WEATHER[k][0]
		if x < 0.0: return k
	return "fair"

func temperature(day := 0) -> float:
	var d: int = day if day > 0 else co.s.day; var c := challenge(d)
	if not c.is_empty() and c.id == "heat": return 36.0
	var t := roundf(TEMP[month(d) - 1] + co.rng("temp", d).randf_range(-4.0, 4.0))
	match weather(d):
		"snow": return minf(t, -1.0)
		"rain", "storm": return maxf(t, 2.0)            # colder than that it would be snow
	return t

## The outlook the player reads: right 75 times in 100 (95 with a forecast contract), always right for today and for announced weather.
func outlook(days := 3) -> Array:
	var sure := 95 if co.contracts.has_effect("forecast") else 75
	var out := []
	for i in days + 1:
		var d: int = co.s.day + i; var w := weather(d); var c := challenge(d); var known: bool = i == 0 or not c.is_empty() and C.C[c.id].weather != ""
		if not known and co.rng("outlook%d" % co.s.day, d).randf() * 100.0 > sure:
			var o := WEATHER.keys().filter(func(k): return k != w); w = o[co.rng("wrong%d" % co.s.day, d).randi() % o.size()]
		out.append({"day": d, "date": date_text(d), "weather": w, "text": WEATHER_WORDS.get(w, w), "temp_c": temperature(d), "sure": 100 if known else sure, "challenge": c.get("id", "")})
	return out

# ------------------------------------------------------------------ challenges
func scale() -> float: return C.COST_SCALE[co.s.stage]

func can_happen(id: String, day: int) -> bool:
	var t: Dictionary = C.C[id]
	if co.s.stage < t.stage or not t.months.is_empty() and not t.months.has(month(day)): return false
	if day - int(co.s.last_seen.get(id, -99)) < (14 if id in ["rush", "strike", "inspection"] else 7): return false
	match id:
		"strike": # only when the staff have a reason: low spirits, or two raises refused
			var mood := 0.0; var refused := 0; var n: int = co.s.staff.size()
			for p in co.s.staff: mood += p.morale; refused += p.refused
			return n >= 3 and (mood / n < 62.0 or refused >= 2)
		"wind_shift": return co.growth.has("runway_long")       # until then there is only one direction
		"rush": return co.s.stats.shifts >= 5
	return true

## Each morning: perhaps something new is announced for a day that is still free.
func schedule() -> void:
	co.s.challenges = co.s.challenges.filter(func(c): return int(c.day) >= co.s.day - 1)
	if co.s.day < 4 or co.s.get("place", "") != "": return        # the small tower has its own surprises (small/days.gd)
	var rng: RandomNumberGenerator = co.rng("challenge", co.s.day)
	if rng.randf() > 0.42: return
	var pool := {}; var tot := 0.0
	for id in C.C:
		var d: int = co.s.day + C.C[id].lead
		if not can_happen(id, d) or range(d - 1, d + 2).any(func(x): return not challenge(x).is_empty()): continue
		pool[id] = C.C[id].weight; tot += C.C[id].weight
	var r := rng.randf() * tot
	for id in pool:
		r -= pool[id]
		if r <= 0.0: announce(id, co.s.day + C.C[id].lead, rng); return

func announce(id: String, day: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null: rng = co.rng("announce", day)
	var c := {"id": id, "day": day, "known": co.s.day, "prepared": [], "kind": "", "fixed": false, "done": false}
	if id == "bulletin":
		var o: Array = co.equipment.owned().filter(func(k): return k in ["radio", "display", "surface", "lights", "ils"])
		c.kind = o[rng.randi() % o.size()]
	co.s.challenges.append(c); co.s.last_seen[id] = day
	co.news(warning(c), "challenge"); co.challenge_announced.emit(c); co.touch("challenges")
	return c

func warning(c: Dictionary) -> String:
	return C.C[c.id].warning % ([Ledger.inside(Models.NAMES[c.kind]), date_text(c.day)] if c.id == "bulletin" else [date_text(c.day)])

## Cards for what is coming: {id, day, date, in_days, name, warning, expect, prepare: [{id, name, text, price, done}]}
func challenges() -> Array:
	var out := []
	for c in co.s.challenges:
		if c.done or int(c.day) < co.s.day: continue
		var t: Dictionary = C.C[c.id]
		out.append({"id": c.id, "day": c.day, "date": date_text(c.day), "in_days": int(c.day) - co.s.day, "name": t.name, "warning": warning(c), "expect": t.expect, "fixed": c.fixed,
			"prepare": t.prepare.map(func(p): return {"id": p.id, "name": p.name, "text": p.text, "price": _prep_price(p), "done": c.prepared.has(p.id) or (c.id == "bulletin" and c.fixed)})})
	out.sort_custom(func(a, b): return a.day < b.day)
	return out

func _prep_price(p: Dictionary) -> int: return co.ledger.price(p.cost * scale())

func prepare(day: int, option: String) -> Dictionary:
	var c := challenge(day)
	if day == co.s.day and co.s.phase == "shift": return {"ok": false, "text": "It is too late for that: the shift has begun."}
	if c.is_empty() or day < co.s.day: return {"ok": false, "text": "There is nothing to prepare for on that day."}
	var o: Array = C.C[c.id].prepare.filter(func(p): return p.id == option)
	if o.is_empty(): return {"ok": false, "text": "That does not help here."}
	if c.prepared.has(option) or option == "patch" and c.fixed: return {"ok": false, "text": "This is already arranged."}
	var price := _prep_price(o[0])
	if not co.ledger.pay(price, "prepare", o[0].name): return {"ok": false, "text": co.ledger.lack("This costs", price)}
	c.prepared.append(option)
	if option == "patch": c.fixed = true
	if option == "raise":
		for p in co.s.staff: p.raise *= 1.05; p.refused = 0; p.morale = minf(p.morale + 14.0, 100.0)
	co.count("prepare"); co.touch("challenges")
	return {"ok": true, "text": "Arranged. %s" % o[0].text}

func prepared(option: String) -> bool:
	return challenge().get("prepared", []).has(option)

# ------------------------------------------------------------------ choosing the shift
func set_option(key: String, value: Variant) -> Dictionary:
	var o: Dictionary = co.s.options; var ok := false
	match key:
		"slot":
			for x in SLOTS:
				if x.id != str(value): continue
				if not _open_at(x, o.minutes): return {"ok": false, "text": "The airfield is closed at %s." % clock(x.hour)}
				o.slot = x.id; ok = true
		"minutes": ok = (value is int or value is float) and LENGTHS.has(int(value)); if ok: o.minutes = float(value)
		"workload": ok = WORKLOAD.has(str(value)); if ok: o.workload = str(value)
	if not ok: return {"ok": false, "text": "That is not one of the choices."}
	co.touch("plan"); return {"ok": true, "text": ""}

## Choices from a damaged or older file, brought back to something that exists.
func repair_options() -> void:
	var o: Dictionary = co.s.options
	if not LENGTHS.has(int(clampf(o.minutes, 0.0, 999.0))): o.minutes = 25.0
	if not WORKLOAD.has(o.workload): o.workload = "normal"
	if not SLOTS.any(func(x): return x.id == o.slot): o.slot = "morning"

func _open_at(x: Dictionary, minutes: float) -> bool:
	var h: Array = co.growth.hours()
	return x.hour >= h[0] - 0.01 and x.hour + minutes / 60.0 <= h[1] + 0.01

## The shifts that can be worked today: {id, name, hour, from, to, rate, flights, contracts: [names], chosen}
func slots() -> Array:
	var out := []; var len_h: float = co.s.options.minutes / 60.0
	for x in SLOTS:
		if not _open_at(x, co.s.options.minutes): continue
		var r := rate(x)
		out.append(x.merged({"from": clock(x.hour), "to": clock(x.hour + len_h), "rate": r, "flights": roundi(r * len_h), "contracts": co.contracts.flying(x.hour, x.hour + len_h).filter(func(c): return not co.contracts.template(c.key).hours.is_empty()).map(func(c): return c.party), "chosen": x.id == slot().id}))
	return out

func slot() -> Dictionary:
	var best: Dictionary = SLOTS[2]
	for x in SLOTS:
		if x.id == co.s.options.slot and _open_at(x, co.s.options.minutes): best = x
	return best

func desks_attended() -> int:
	var n := 0
	for d in co.growth.desks(): n += int(d == co.s.player_desk or int(co.s.roster.get(d, 0)) > 0 or temps())
	return n

func temps() -> bool: return prepared("temps")
func on_strike() -> bool: return challenge().get("id", "") == "strike" and not prepared("raise")

## Movements per hour in a shift, with everything that raises or lowers it. notes: receives sentences that explain it.
func rate(x: Dictionary, notes := []) -> float:
	var to: float = x.hour + co.s.options.minutes / 60.0
	var r: float = (co.growth.rate() * lerpf(0.86, 1.14, co.s.reputation / co.stage_data().rep_cap) + co.contracts.rate(x.hour, to)) * x.traffic * WORKLOAD[co.s.options.workload].rate
	var c := challenge()
	match c.get("id", ""):
		"rush": r *= 1.33; notes.append("Holiday rush: a third more flights.")
		"storm": if prepared("space"): r *= 0.75; notes.append("Airlines leave more time between flights because of the storm.")
		"drill": r *= 1.15
	var w := weather()
	if w == "fog":
		if co.s.equipment.ils.model == 0: r *= 0.55 if prepared("fog_plan") else 0.42; notes.append("Fog and no instrument landing system: many flights stay away.")
		elif not prepared("fog_plan"): r *= 0.8; notes.append("Fog: wider spacing, fewer flights.")
	elif w in ["storm", "snow"]: r *= 0.9
	if co.s.trust_days > 0: r *= 0.75; notes.append("Some airlines stay away after the accident, for %s." % ("one more day" if co.s.trust_days == 1 else "%d more days" % co.s.trust_days))
	var cap: float = ATTENDED_CAP[clampi(_attended_today(), 1, 4)] * minf(WORKLOAD[co.s.options.workload].rate, 1.0); var all: int = co.growth.desks().size()
	if _attended_today() < all and r > cap: r = cap; notes.append("Only %d of %d desks are staffed, so fewer flights can be accepted." % [_attended_today(), all])
	if not co.growth.has("second_runway") and r > ONE_RUNWAY: r = ONE_RUNWAY; notes.append("One runway takes no more than %d movements an hour." % int(ONE_RUNWAY))
	return snappedf(clampf(r, 5.0, 60.0), 0.1)

func _attended_today() -> int:
	return desks_attended() if not on_strike() or temps() else 1

## Which flights come: mix, airline weights, allowed types.
func mix(x: Dictionary) -> Dictionary:
	var types: Array = co.growth.types(); var to: float = x.hour + co.s.options.minutes / 60.0
	var al := {}; var cargo := 0.0
	for code in FLEET:
		if not FLEET[code].any(func(t): return types.has(t)) or co.s.reputation < RADAR_AIRLINES[code]: continue
		if not FLEET[code].any(func(t): return types.has(t) and _has_stand(t)): continue
		al[code] = SHARE[code] * 0.35
	for c in co.contracts.flying(x.hour, to):
		var t: Dictionary = co.contracts.template(c.key)
		if t.airline != "": al[t.airline] = al.get(t.airline, 0.0) + SHARE[t.airline] + 6.0 * t.flights
		if c.kind == "cargo": cargo += 0.12
	if al.has("VTX") or al.has("NVC"): cargo += 0.12 if x.hour < 6.0 or x.hour >= 20.0 else 0.04
	var ga: float = GA_SHARE[co.s.stage]
	if not al.keys().any(func(k): return not k in ["VTX", "NVC"]): ga = 1.0
	elif co.s.stage == 1: ga = 0.6
	elif co.contracts.active("air_taxi"): ga += 0.06
	var light := 0.8 if co.s.stage <= 1 else (0.6 if co.s.stage == 2 else 0.35)
	return {"mix": {"ga": ga, "cargo": minf(cargo, 0.4)}, "airlines": al, "types": types, "ga_types": {"C172": light, "C56X": 1.0 - light} if types.has("C56X") else {"C172": 1.0}}

func _has_stand(type: String) -> bool:
	var t := AircraftTypes.get_type(type); var cargo := type in ["B748", "B763"]
	return co.growth.stands().any(func(i): var q: Dictionary = Airport.stands[i]; return q.size >= t.size and (q.kind == "cargo") == cargo and (q.kind == "ga") == (int(t.size) == 1))

## Flights the contracts promise. When there are more than the shift can take, the airline with the most flights gives one up, again and again.
func _contract_flights(x: Dictionary, minutes: float, rng: RandomNumberGenerator, room: int) -> Array:
	var out := []
	for c in co.contracts.flying(x.hour, x.hour + minutes / 60.0):
		var t: Dictionary = co.contracts.template(c.key); var arr := rng.randf() < 0.5; var types: Array = co.growth.types()
		var ok: Array = t.types.keys().filter(func(k): return types.has(k))
		if ok.is_empty(): continue
		var start := rng.randf_range(0.08, 0.3) if c.key == "northcoast" else 0.0
		for i in t.flights:
			var f: float = start + 0.11 * i if c.key == "northcoast" else (i + rng.randf_range(0.15, 0.7)) / t.flights
			var pick := rng.randf(); var ty: String = ok[0]
			for k in ok:
				pick -= t.types[k]
				if pick <= 0.0: ty = k; break
			out.append({"contract": c.key, "party": c.party, "airline": t.airline, "type": ty, "arrival": arr if c.key != "northcoast" else true, "at_s": roundf(clampf(f, 0.03, 0.85) * minutes * 60.0)}); arr = not arr
	while out.size() > room:
		var n := {}; var most := ""
		for f in out: n[f.contract] = n.get(f.contract, 0) + 1
		var keys := n.keys(); var from := rng.randi() % keys.size()       # start somewhere else every day, so that it is not always the same one
		for i in keys.size():
			var k: String = keys[(from + i) % keys.size()]
			if most == "" or n[k] > n[most]: most = k
		for i in range(out.size() - 1, -1, -1):
			if out[i].contract == most: out.remove_at(i); break
	out.sort_custom(func(a, b): return a.at_s < b.at_s)
	return out

# ------------------------------------------------------------------ the shift
func shift_config() -> Dictionary:
	var g: Dictionary = Guide.DAYS.get(co.s.day, {}) if co.s.guide.on else {}
	var x := slot(); var minutes: float = co.s.options.minutes; var notes := []
	if not g.is_empty(): minutes = g.minutes; x = SLOTS[2].merged({"hour": g.cfg.hour}, true)
	var c := challenge(); var id: String = c.get("id", ""); var w := weather(); var rng: RandomNumberGenerator = co.rng("shift", co.s.day)
	var r: float = rate(x, notes) if g.is_empty() else g.cfg.rate
	var lay: Dictionary = co.growth.layout(); var temp := temperature()
	var cfg: Dictionary = Game.DEFAULT_CONFIG.duplicate(true)
	cfg.merge({"career": true, "day": co.s.day, "stage": co.s.stage, "seed": 1 + (hash([co.s.seed, co.s.day]) & 0x7ffffff) % 999983, "hour": x.hour, "weather": w, "traffic": clampf((r - 12.0) / 48.0, 0.0, 1.0), "rate": r, "minutes": minutes, "flow": "WEST" if id == "wind_shift" or not co.growth.has("runway_long") or rng.randf() < 0.72 else "EAST",
		"title": "%s, %s" % [co.stage_data().title, date_text()], "events": g.is_empty(), "dynamic_weather": g.is_empty(), "arrival_share": 0.5, "turnround": 0.8 if co.contracts.has_effect("fast_turnround") else 1.0, "event_gap": [1.0, 2.4, 1.6, 1.1, 0.9][co.s.stage],
		"closures": [], "scheduled_events": [], "wind_shift_at_s": -1.0, "wind_shift_warning_s": 0.0, "wx": {"temp_c": temp, "dew_c": temp - (0.0 if w == "fog" else 6.0)}, "trucks_ready": false, "guide": {}, "challenge": id, "briefing": []}, true)
	cfg.merge(mix(x), true); cfg.expected = maxi(2, roundi(r * minutes / 60.0)); cfg.contract_flights = _contract_flights(x, minutes, rng, cfg.expected) if g.is_empty() else []
	for k in ["runways", "runway_span", "runway_config", "entries", "exits", "stands", "closed_nodes", "ils", "desks", "covers"]: cfg[k] = lay[k]
	_staff(cfg, id)
	# ---- weather this version of the simulation may not have a preset for
	if w == "snow":
		cfg.wx.merge({"precip": "snow", "precip_rate": 0.6, "vis_sm": 1.0, "ceiling_ft": 1400.0, "wetness": 1.0}, true)
		if not WeatherState.PRESETS.has("snow"): cfg.weather = "overcast"
		cfg.vis_sm = cfg.wx.vis_sm; cfg.ceiling_ft = cfg.wx.ceiling_ft          # Sim.reset reads these two directly
	# ---- equipment
	var ctx := {"weather": w, "temp_c": temp, "cooled": prepared("cooling"), "minutes": minutes}
	var forced := [c.kind] if id == "bulletin" and not c.fixed else []
	cfg.faults = co.equipment.roll_faults(co.rng("faults", co.s.day), ctx, forced) if g.is_empty() else []
	if id == "power" or id == "storm" and rng.randf() < 0.55: cfg.faults.append(co.equipment.power_fault(roundf(rng.randf_range(0.3, 0.65) * minutes * 60.0), prepared("power_test")))
	cfg.faults.sort_custom(func(a, b): return a.at_s < b.at_s)
	cfg.equipment = co.equipment.effects(); cfg.machine = co.equipment.machine()
	# ---- what makes this day different
	match id:
		"snow":
			var from := roundf(rng.randf_range(0.3, 0.55) * minutes * 60.0); var long: float = 180.0 if prepared("ploughs") or co.contracts.has_effect("snow") else 540.0
			cfg.closures.append({"pair": lay.runways[0], "from_s": from, "to_s": from + long, "reason": "snow"}); cfg.turnround *= 1.0 if prepared("deicing") else 1.3
			notes.append("Runway %s closes for about %d minutes to be cleared." % [lay.runways[0], roundi(long / 60.0)])
		"wind_shift":
			cfg.wind_shift_at_s = roundf(maxf(rng.randf_range(0.35, 0.6) * minutes * 60.0, 660.0)); cfg.wind_shift_warning_s = 600.0 if prepared("wind_brief") else 0.0; cfg.weather = "fair"
			notes.append("The wind will turn to the east. Change the runway direction when it does.")
		"vip": cfg.scheduled_events.append({"kind": "vip", "at_s": roundf(rng.randf_range(0.2, 0.4) * minutes * 60.0)}); notes.append("A government aircraft is expected. Do not let it wait.")
		"drill": # engine and landing gear trouble only happens to airliners in sim/events.gd
			var kinds := ["medical", "fuel", "radio"] if cfg.airlines.is_empty() else ["engine", "gear", "medical"]
			cfg.scheduled_events.append({"kind": kinds[rng.randi() % 3], "at_s": roundf(rng.randf_range(0.25, 0.5) * minutes * 60.0)}); cfg.trucks_ready = prepared("drill")
		"rush": cfg.turnround *= 0.9 if prepared("stewards") else 1.15
	if prepared("overtime"):
		for p in cfg.ai:
			if not cfg.ai[p].is_empty(): cfg.ai[p].delay_s = snappedf(cfg.ai[p].delay_s * 0.75, 0.1)
	if not g.is_empty():
		cfg.merge(g.cfg, true); cfg.guide = {"day": co.s.day, "title": g.title, "goal": g.goal, "intro": g.intro, "steps": g.steps}
		cfg.title = g.title; notes = g.intro.duplicate()
	if cfg.arrival_share == 1.0: cfg.expected = clampi(cfg.stands.filter(func(q): return Airport.stands[q].kind == "ga").size(), 2, cfg.expected)      # nobody leaves today, so only as many can come as there are stands
	cfg.briefing = _briefing(cfg, notes, w)
	return cfg

func _staff(cfg: Dictionary, id: String) -> void:
	var st := {}; var ai := {}; var helper := ""; var strike := on_strike()
	for p in co.people.on_shift():
		if int(p.level) == 3 and helper == "": helper = str(p.id)
	for pos in Airport.POSITIONS: st[pos] = "AI"; ai[pos] = co.people.REGION.duplicate()       # Approach: the regional centre
	for d in cfg.desks:
		var p: Dictionary = co.people.find(int(co.s.roster.get(d, 0))); var par := {}
		if strike: par = co.people.temp_params() if temps() else {}
		elif not p.is_empty(): par = co.people.ai_params(p, d, helper != "" and helper != str(p.id))
		for pos in cfg.covers[d]:
			st[StringName(pos)] = "PLAYER" if d == co.s.player_desk else ("AI" if not par.is_empty() else "NONE")
			ai[StringName(pos)] = par.duplicate()
	cfg.staffing = st; cfg.ai = ai

func _briefing(cfg: Dictionary, notes: Array, w: String) -> Array:
	var out := ["%s, %d C. %s." % [WEATHER_WORDS.get(w, w), roundi(temperature()), "About %d movements in %d minutes" % [cfg.expected, roundi(cfg.minutes)]]]
	out += notes
	var parties := {}
	for f in cfg.contract_flights: parties[f.party] = parties.get(f.party, 0) + 1
	for p in parties: out.append("%s: %s." % [p, Ledger.count(parties[p], "flight")])
	for d in cfg.desks:
		var pos: StringName = cfg.covers[d][0]
		if cfg.staffing[pos] == "NONE": out.append("Nobody is at the %s desk. Aircraft wait there until you sit down." % co.people.N.DESK_NAMES[d])
	for k in co.equipment.owned():
		if co.equipment.risk(k) >= 0.12: out.append("%s: in poor condition. It may fail during the shift." % co.equipment.model(k).name)
	for p in co.s.projects_active: out.append("%s: %s to go." % [co.growth.of(p.id).name, Ledger.count(p.days_left, "working day")])
	return out

## The page the player sees before a shift.
func plan() -> Dictionary:
	var cfg := shift_config()
	return {"day": co.s.day, "date": date_text(), "title": cfg.title, "from": clock(cfg.hour), "to": clock(cfg.hour + cfg.minutes / 60.0), "minutes": cfg.minutes, "weather": weather(), "weather_text": WEATHER_WORDS.get(weather(), ""), "temp_c": temperature(), "rate": cfg.rate, "flights": cfg.expected, "slots": slots() if cfg.guide.is_empty() else [], "lengths": LENGTHS, "workload": WORKLOAD, "options": co.s.options.duplicate(),
		"desks": cfg.desks.map(func(d): return {"desk": d, "name": co.people.N.DESK_NAMES[d], "who": "You" if d == co.s.player_desk else cfg.ai[StringName(cfg.covers[d][0])].get("name", ""), "relief": cfg.ai[StringName(cfg.covers[d][0])].get("name", "") if d == co.s.player_desk else ""}), "outlook": outlook(), "challenges": challenges(), "briefing": cfg.briefing, "guide": cfg.guide, "works": co.growth.layout().building_now}
