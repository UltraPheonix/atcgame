extends RefCounted
## Turns a finished shift into money, reputation and consequences, and closes the working day.

const Ledger := preload("res://career/ledger.gd")
const C := preload("res://career/data/challenges.gd").C
const Projects := preload("res://career/data/projects.gd")

const ON_TIME_LANDING := 240.0          ## s after the planned landing that still count as on time
const ON_TIME_TAKEOFF := 840.0          ## s between the planned pushback and being airborne
const ON_TIME_BONUS := 0.15             ## of the fee
const FULL_SHIFT := 20.0                ## minutes for the whole service payment; less is paid in proportion
const COUNTS_FROM := 0.5                ## a shift broken off before this share of it does not count as worked: no challenge passed, no step towards the next stage
## Deductions in $ at stage 1, multiplied by the stage's scale. text: %d = how often.
const FINES := {
	"incursion": [150, "Runway not kept clear"], "separation": [90, "Aircraft too close"], "wake": [40, "Too close behind a heavy aircraft"], "altitude": [28, "Aircraft too low"], "go_around": [30, "Landing broken off"],
	"readback": [10, "Wrong read-back not noticed"], "clearance": [12, "Wrong clearance"], "event": [55, "Emergency or closure handled too slowly"], "delay": [4, "Aircraft kept waiting"], "unanswered": [3, "Pilot had to call again"]}
const SERIOUS := ["incursion", "separation", "wake", "crash", "event", "altitude"]
const COUNTS := {"incursions": "incursion", "losses": "separation", "wake": "wake", "low_altitude": "altitude", "go_arounds": "go_around", "readbacks_missed": "readback", "wrong_clearances": "clearance", "unanswered": "unanswered"}
const FINE_LIMIT := 0.3                 ## of what the shift earned; the insurance pays the rest
const CRASH := 700                      ## own share after an accident, times scale
const EMERGENCY_REWARD := 110
## How much of the quality bonus each desk is worth, added up when the player works several, at most DESK_MOST.
const DESK_SHARE := {"DEL": 0.45, "GND": 0.75, "TWR": 1.0, "APP": 1.0}
const DESK_MOST := 1.2
const HARDSHIP := 0.02                  ## of the overdraft limit, paid by the region with a second service payment while the account is overdrawn: at most about 50 shifts of trouble
const STAFF_RATE := 0.35                ## of the fees is paid for flights the player had no part in

var co

func setup(c) -> void:
	co = c

## Share of the fees and the service payment added for good work: nothing below 58%, a fifth at 75%, two thirds at 85%, 160% at 96%.
static func quality_bonus(percent: float) -> float:
	return 1.6 * pow(clampf((percent - 58.0) / 38.0, 0.0, 1.05), 2.6)

static func on_time(landing: bool, late_s: float) -> bool:
	return late_s <= (ON_TIME_LANDING if landing else ON_TIME_TAKEOFF)

## A movement as company.gd records it. The money it is worth is shown live.
static func movement(callsign: String, airline: String, type: String, landing: bool, late_s: float, pax: int, t: float, clock: String) -> Dictionary:
	return {"callsign": callsign, "airline": airline, "type": type, "landing": landing, "late_s": late_s, "on_time": on_time(landing, late_s), "pax": pax, "t": t, "clock": clock, "fee": Ledger.fee(type, landing)}

## Money lost or won by one Bus.score_event, for the live counter: {amount, kind, text} or {}.
func value_of(ev: Dictionary) -> Dictionary:
	var k: String = ev.get("kind", ""); var sc: float = co.stage_data().scale; var pts: int = ev.get("points", 0)
	if k == "crash" and pts < 0: return {"kind": "crash", "amount": -roundi(CRASH * sc), "text": ev.get("text", "")}
	if k == "event" and pts >= 75: return {"kind": "reward", "amount": roundi(EMERGENCY_REWARD * sc * pts / 130.0), "text": ev.get("text", "")}
	if pts >= 0 or not FINES.has(k): return {}
	if k == "go_around" and pts > -20: return {}        # sent around on purpose to keep it safe
	return {"kind": k, "amount": -roundi(FINES[k][0] * sc * (0.75 if co.equipment.model("phones").get("recorder", false) else 1.0)), "text": ev.get("text", "")}

# ------------------------------------------------------------------ reading the report
func _moves(report: Dictionary, rec: Dictionary, cfg: Dictionary) -> Array:
	if report.get("movement_log") is Array: return report.movement_log
	if not rec.moves.is_empty(): return rec.moves
	# only totals are known: assume the mix that was planned
	var out := []; var rng: RandomNumberGenerator = co.rng("moves", co.s.day); var n := int(report.get("landed", 0)); var pct: float = report.get("percent", 75.0)
	for i in n + int(report.get("departed", 0)):
		var f := pick_flight(cfg, rng); var land := i < n
		out.append(movement("", f.airline, f.type, land, 0.0 if rng.randf() < lerpf(0.4, 0.98, pct / 100.0) else 2000.0, Ledger.SEATS.get(f.type, 0), 0.0, ""))
	return out

## A plausible flight for a shift: {airline, type}. Also used by sample_report.gd.
static func pick_flight(cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var r := rng.randf(); var m: Dictionary = cfg.get("mix", {"ga": 1.0, "cargo": 0.0}); var al: Dictionary = cfg.get("airlines", {})
	var cargo := al.keys().filter(func(k): return k in ["VTX", "NVC"]); var pax := al.keys().filter(func(k): return not k in ["VTX", "NVC"])
	var pool: Array = cargo if r < m.cargo and not cargo.is_empty() else pax
	if pool.is_empty() or r > 1.0 - m.ga: return {"airline": "", "type": _weighted(cfg.get("ga_types", {"C172": 1.0}), rng)}
	var w := {}
	for k in pool: w[k] = al[k]
	var code: String = _weighted(w, rng); var ts: Array = preload("res://career/calendar.gd").FLEET[code].filter(func(t): return cfg.types.has(t))
	return {"airline": code, "type": ts[rng.randi() % ts.size()]} if not ts.is_empty() else {"airline": "", "type": "C172"}

static func _weighted(d: Dictionary, rng: RandomNumberGenerator) -> String:
	var t := 0.0
	for k in d: t += d[k]
	var r := rng.randf() * t
	for k in d:
		r -= d[k]
		if r <= 0.0: return k
	return d.keys()[-1]

func _events(report: Dictionary, rec: Dictionary) -> Array:
	if rec.scores.size() > 0: return rec.scores
	var out := []; var n: Dictionary = report.get("counts", {})
	for k in COUNTS:
		for i in int(n.get(k, 0)): out.append({"kind": COUNTS[k], "points": -40, "text": FINES[COUNTS[k]][1]})
	var ok := int(n.get("emergencies_ok", 0))
	for i in int(n.get("emergencies", 0)): out.append({"kind": "event", "points": 130 if i < ok else -40, "text": "Emergency handled well" if i < ok else "Emergency handled too slowly"})
	if int(n.get("crashes", 0)) > 0: out.append({"kind": "crash", "points": -1000, "text": "Accident"})
	return out

# ------------------------------------------------------------------ after the shift
## report: Sim.report(). rec: {moves, scores} recorded by company.gd. Returns the page for the report screen, see company.gd.
func shift(report: Dictionary, rec: Dictionary) -> Dictionary:
	var s: Dictionary = co.s; var cfg: Dictionary = co.shift; var st: Dictionary = co.stage_data(); var sc: float = st.scale; var led = co.ledger
	var out := _page(); var minutes := maxf(report.get("minutes", cfg.minutes), 0.0); var work: int = report.get("handled", 99)
	var pct := clampf(report.get("percent", 75.0), 0.0, 100.0); var moves := _moves(report, rec, cfg); var evs := _events(report, rec)
	var full := clampf(minutes / minf(cfg.minutes, FULL_SHIFT), 0.0, 1.0); var counts := full >= COUNTS_FROM; var quiet := moves.is_empty() and work == 0 and evs.is_empty()
	out.merge({"grade": report.get("grade", ""), "percent": pct, "summary": report.get("summary", ""), "minutes": minutes, "movements": moves.size(), "points": report.get("points", 0)}, true)
	# ---- how much of it was the player's own work. Watching the staff earns little: controlling is what pays.
	var own := 1.0 if quiet else clampf(work / maxf(0.8 * moves.size(), 1.0), 0.0, 1.0); var desk := 1.0        # on a day without a single aircraft being there is enough
	if report.get("staffed") is Dictionary and not report.staffed.is_empty():
		desk = 0.0
		for pos in report.staffed: desk += DESK_SHARE.get(String(pos), 0.0) * report.staffed[pos] / maxf(minutes * 60.0, 1.0)
		desk = clampf(desk, 0.0, DESK_MOST)
	# ---- what the flights pay
	var fees := 0; var parking := 0; var good := 0; var good_fees := 0; var pax := 0; var deps := 0
	for m in moves:
		var f: int = m.get("fee", Ledger.fee(m.type, m.landing)); fees += f; pax += int(m.pax); deps += int(not m.landing)
		led.book(f, "fee", "%s %s, %s" % [m.callsign if m.callsign != "" else ("Light aircraft" if m.airline == "" else m.airline), "landed" if m.landing else "took off", AircraftTypes.get_type(m.type).name], m.get("clock", ""))
		if m.on_time: good += 1; good_fees += f
		if m.landing: parking += Ledger.parking_fee(m.type)
	led.book(parking, "parking", "Parking for %d aircraft" % (moves.size() - deps))
	if co.growth.has("fuel_farm"): led.book(roundi(deps * 13.0 * sc * own), "fuel", "Fuel for %s" % Ledger.count(deps, "departure"))
	if own < 0.95: led.book(-roundi((fees + parking) * (1.0 - STAFF_RATE) * (1.0 - own)), "fee", "Lower rate for flights you did not control yourself")
	fees = roundi(fees * lerpf(STAFF_RATE, 1.0, own)); parking = roundi(parking * lerpf(STAFF_RATE, 1.0, own))
	var service := roundi(st.service * clampf(minutes / FULL_SHIFT, 0.0, 1.0) * own * (1.0 if pct >= 50.0 else 0.6))
	if co.s.cash < 0 and own > 0.7: # the region helps an airport in trouble, but only while somebody controls it
		led.book(roundi(service + co.bank.overdraft_limit() * HARDSHIP * full), "service", "Region's help while the account is overdrawn")
	led.book(service, "service", "Region's payment for a controlled airfield")
	var base := fees + parking + service; var share := float(good) / maxi(moves.size(), 1)
	led.book(roundi(good_fees * ON_TIME_BONUS * own), "bonus", "On time: %d of %s" % [good, Ledger.count(moves.size(), "flight")])
	if work >= 3: led.book(roundi((fees + service) * quality_bonus(pct) * desk), "bonus", "Quality of control: %d%%%s" % [roundi(pct), "" if desk > 0.95 else ", %d%% for the desk you worked" % roundi(desk * 100.0)])
	led.book(mini(roundi(maxf(report.get("points", 0), 0.0) * 0.3 * sc), roundi((fees + service) * 0.12)), "bonus", "Skill: %s" % Ledger.count(int(report.get("points", 0)), "point"))
	out.on_time = {"ok": good, "all": moves.size(), "share": share}
	# ---- mistakes and good deeds
	var tally := {}; var fines := 0; var crash := false; var n := {}
	for e in evs:
		var v := value_of(e)
		if v.is_empty(): continue
		n[v.kind] = n.get(v.kind, 0) + 1
		if v.kind == "crash": crash = true
		elif v.kind == "reward": led.book(v.amount, "bonus", v.text); out.highlights.append({"text": v.text, "good": true})
		else:
			var t: Array = tally.get_or_add(v.kind, [0, 0]); t[0] += 1; t[1] -= v.amount; fines -= v.amount
			if v.kind in SERIOUS: out.highlights.append({"text": v.text, "good": false})
	var limit := base * FINE_LIMIT; var f_cut := minf(1.0, limit / maxf(fines, 1.0))
	for k in tally: led.charge(roundi(tally[k][1] * f_cut), "fine", "%s%s" % [FINES[k][1], "" if tally[k][0] == 1 else ", %d times" % tally[k][0]])
	if f_cut < 1.0: out.highlights.append({"text": "The insurance paid %s of the deductions." % Ledger.money(fines * (1.0 - f_cut)), "good": true})
	if crash:
		led.charge(roundi(CRASH * sc), "fine", "Own share of the accident costs"); s.trust_days = 4
		out.highlights.append({"text": "There was an accident. Some airlines stay away for 3 days.", "good": false}); s.stats.accidents += 1
	# ---- reputation
	if crash: _rep(out, -7.0, "Accident")
	elif work >= 3 or moves.size() >= 3:
		_rep(out, clampf((pct - 45.0) / 14.0, 0.6, 3.7) * minf(own, maxf(desk, 0.6)) * full, "Quality of control: %d%%" % roundi(pct))
		if n.get("incursion", 0) > 0: _rep(out, -1.0 * mini(n.incursion, 2), "A runway was not kept clear")
		if n.get("separation", 0) > 0: _rep(out, -0.4 * mini(n.separation, 3), "Aircraft came too close")
		if n.get("reward", 0) > 0: _rep(out, 0.8 * mini(n.reward, 2), "An emergency was handled well")
		if share >= 0.9 and moves.size() >= 5: _rep(out, 0.4, "Nearly everyone was on time")
		elif share < 0.5 and not moves.is_empty(): _rep(out, -0.5, "Most flights were late")
		var low: float = out.rep_before - 0.6        # a bad shift costs a little, never weeks of work; only an accident does
		if s.reputation < low: out.reputation.append({"text": "Everybody got home safely", "points": snappedf(low - s.reputation, 0.1)}); s.reputation = low
	var staff_bad: int = maxi(0, int(report.get("traffic", {}).get("losses", 0)) - int(report.get("counts", {}).get("losses", 0))) + maxi(0, int(report.get("traffic", {}).get("incursions", 0)) - int(report.get("counts", {}).get("incursions", 0)))
	if staff_bad > 0 and not crash: _rep(out, -0.4 * mini(staff_bad, 3), "Mistakes by your staff"); out.highlights.append({"text": "Your staff made %s." % Ledger.count(staff_bad, "serious mistake"), "good": false})
	_challenge(out, pct, share, crash, n, counts)
	if not counts and not crash: out.highlights.append({"text": "The shift ended early, so it does not count as worked. Contracts and the region pay only for the time you were there.", "good": false})
	# ---- counters
	s.stats.shifts += int(counts); s.stats.minutes += minutes; s.stats.movements += moves.size(); s.stats.landings += moves.size() - deps; s.stats.passengers += pax; s.stats.points += int(report.get("points", 0)); s.stats.emergencies += int(n.get("reward", 0))
	if pct > s.stats.best_percent and work >= 3: s.stats.best_percent = pct; s.stats.best_day = s.day
	s.stats.safe_run = 0 if crash or n.get("incursion", 0) + n.get("separation", 0) > 0 else s.stats.safe_run + int(counts)
	if counts and s.stats.safe_run > 0 and s.stats.safe_run % 5 == 0: _rep(out, 0.6, "%d shifts in a row without an incident" % s.stats.safe_run)
	var from: float = cfg.hour; var ctx := {"worked": true, "from": from, "to": from + maxf(minutes, 1.0) / 60.0, "moves": moves, "on_time": share, "pax": pax, "departures": deps, "minutes": minutes, "percent": pct, "own": own, "full": full, "counts": counts, "quiet": quiet}
	return _evening(out, ctx, cfg)

## A day without a shift of your own: your staff keep part of the traffic going, for the plain fees only.
func away() -> Dictionary:
	var s: Dictionary = co.s; var cfg: Dictionary = co.shift; var out := _page(); var n := 0; var fees := 0
	var able: bool = not co.people.spare_controller(true).is_empty(); var id: String = co.calendar.challenge().get("id", "")
	if able:
		var rng: RandomNumberGenerator = co.rng("away", s.day); n = roundi(cfg.expected * 0.4)
		for i in n: fees += Ledger.fee(pick_flight(cfg, rng).type, i % 2 == 0)
		co.ledger.book(roundi(fees * 0.6), "fee", "%s handled by your staff" % Ledger.count(n, "flight"))
	out.summary = "Your staff kept the airport open." if able else ("Your controllers were on strike, and the airfield stayed closed." if co.calendar.on_strike() else "The airfield stayed closed today.")
	out.movements = n; out.minutes = 0.0
	if s.reputation > 15.0: _rep(out, -0.5, "You were not at the tower")
	if id in ["inspection", "vip"]: _challenge(out, 0.0, 0.0, false, {}, false)       # visitors who come all the same
	return _evening(out, {"worked": false, "counts": false, "from": 0.0, "to": 0.0, "moves": [], "on_time": 0.0, "pax": 0, "departures": 0, "minutes": 0.0, "percent": 0.0, "own": 0.0}, cfg)

## The evening of the small tower. The fees were booked when somebody landed or left; here comes everything else.
## d: {moves, marks, news: [{text, good, rep}], left: how many planes had to go elsewhere, minutes}
func tower_day(d: Dictionary) -> Dictionary:
	var s: Dictionary = co.s; var led = co.ledger; var sc: float = co.stage_data().scale; var out := _page(); var moves: Array = d.moves; var k: Dictionary = d.marks; var n := moves.size(); var all: int = n + int(d.left); var share := 1.0 if all == 0 else float(n) / all
	var ok := 0; var good_fees := 0; var parking := 0; var pax := 0; var deps := 0; var small := 0; var large := 0
	for m in moves:
		pax += int(m.pax); small += int(m.type == "C172"); large += int(m.type != "C172")
		if m.on_time: ok += 1; good_fees += Ledger.fee(m.type, m.landing)
		if m.landing: parking += Ledger.parking_fee(m.type)
		else: deps += 1; if co.growth.has("fuel_farm"): out["fuel"] = int(out.get("fuel", 0)) + (14 if m.type == "C172" else 78)
	var on := 1.0 if n == 0 else float(ok) / n; out.movements = n; out.minutes = float(d.minutes); out.on_time = {"ok": ok, "all": n, "share": on}
	led.book(parking, "parking", "Parking for %d plane%s" % [n - deps, "" if n - deps == 1 else "s"]); led.book(roundi(co.stage_data().service * 0.5 * share), "service", "The county, for a manned tower"); led.book(roundi(good_fees * ON_TIME_BONUS), "bonus", "%d of %d on time" % [ok, n])
	if out.get("fuel", 0) > 0: led.book(out.fuel, "fuel", "Fuel sold")
	if co.growth.has("waiting_room"): led.book(roundi(18.0 + pax * 0.55 + small * 3.0), "rent", "The cafe")
	if co.growth.has("isl_hangar"): led.book(75, "rent", "Rent from the flying club")
	out.percent = clampf(58.0 + 34.0 * on - 9.0 * int(k.get("close", 0)) - 14.0 * int(k.get("bad", 0)) - 2.0 * maxi(int(k.get("around", 0)) - 1, 0), 0.0, 100.0)
	if n >= 3: _rep(out, clampf((out.percent - 55.0) / 15.0, 0.3, 2.4) * share, "%d of %d on time" % [ok, n])
	if int(k.get("close", 0)) > 0: _rep(out, -0.9 * mini(k.close, 3), "Planes came too close on your runway")
	if int(d.left) > 0: _rep(out, -0.35 * mini(d.left, 8), "%d plane%s had to land somewhere else" % [d.left, "" if int(d.left) == 1 else "s"])
	for x in d.news:
		out.highlights.append({"text": x.text, "good": x.good}); if x.rep != 0.0: _rep(out, x.rep, x.text)
		if x.good and x.rep > 0.9: led.book(roundi(95.0 * x.rep), "bonus", "The county thanks you"); s.stats.emergencies += 1
	s.stats.shifts += 1; s.stats.minutes += out.minutes; s.stats.movements += n; s.stats.landings += n - deps; s.stats.passengers += pax
	s.stats.safe_run = 0 if int(k.get("close", 0)) + int(k.get("bad", 0)) > 0 else s.stats.safe_run + 1
	return _evening(out, {"worked": true, "from": 7.0, "to": 21.0, "moves": moves, "on_time": on, "pax": pax, "departures": deps, "minutes": out.minutes, "percent": out.percent, "own": 1.0, "full": share, "counts": true, "quiet": n == 0}, {"hour": 7.0, "faults": []})

## The evening of the big airport. Landings, passengers and bonuses were booked plane by plane (career/firm.gd), hours without him by Places.absent(); here comes everything else.
## d: {moves [settle.movement], away {n, ok, money}, missed [moves of contract flights without him], marks {close, bad, around}, news [{text, good, rep}], by {person id: planes}, region: planes, minutes}
func big_day(d: Dictionary) -> Dictionary:
	var s: Dictionary = co.s; var led = co.ledger; var out := _page(); var moves: Array = d.get("moves", []); var k: Dictionary = d.get("marks", {}); var away: Dictionary = d.get("away", {"n": 0, "ok": 0, "money": 0}); var n := moves.size(); var all: int = n + int(away.n); var ok := 0; var pax := 0; var deps := 0; var parking := 0; var tonnes := 0.0
	for m: Dictionary in moves:
		pax += int(m.pax); ok += int(m.on_time)
		if m.landing: parking += Ledger.parking_fee(m.type)
		else: deps += 1; tonnes += float(Ledger.TONNES.get(m.type, 50.0))
	var on := 1.0 if n == 0 else float(ok) / n; out.movements = all; out.minutes = float(d.get("minutes", 0.0)); out.on_time = {"ok": ok, "all": n, "share": on}; out.away = away
	led.book(parking, "parking", "Parking for %d planes" % (n - deps)); led.book(co.stage_data().service, "service", "The region, for a manned tower")
	for id: String in Projects.BAY:
		if not co.growth.has(id): continue
		var p: Dictionary = Projects.BAY[id]; if p.has("pax"): led.book(roundi(pax * p.pax), "rent", p.name)
		if p.has("tonne"): led.book(roundi(tonnes * p.tonne), "fuel", "Fuel for %d departures" % deps)
	out.percent = clampf(56.0 + 38.0 * on - 9.0 * int(k.get("close", 0)) - 14.0 * int(k.get("bad", 0)) - 2.0 * maxi(int(k.get("around", 0)) - 2, 0), 0.0, 100.0) if n > 0 else 0.0
	if n > 0: _rep(out, clampf(0.3 * ok - 0.35 * (n - ok), -3.0, 9.0), "%d of %d on time" % [ok, n])
	if int(k.get("close", 0)) > 0: _rep(out, -0.9 * mini(k.close, 4), "Planes came too close to each other")
	if n < 6: _rep(out, -0.6, "You were hardly at the tower")
	for x: Dictionary in d.get("news", []):
		out.highlights.append({"text": x.text, "good": x.good}); if x.rep != 0.0: _rep(out, x.rep, x.text)
	s.stats.shifts += 1; s.stats.minutes += out.minutes; s.stats.movements += all; s.stats.landings += n - deps; s.stats.passengers += pax; s.stats.bay_planes = int(s.stats.get("bay_planes", 0)) + n; s.stats.turned = int(s.stats.get("turned", 0)) + deps
	s.stats.safe_run = 0 if int(k.get("close", 0)) + int(k.get("bad", 0)) > 0 else s.stats.safe_run + 1
	var own := 1.0 if all == 0 else float(n) / all
	return _evening(out, {"worked": true, "from": 0.0, "to": 24.0, "moves": moves + d.get("missed", []), "on_time": on, "pax": pax, "departures": deps, "minutes": clampf(out.minutes * 0.4, 4.0, 40.0), "percent": out.percent, "own": own, "full": 1.0, "counts": true, "quiet": all == 0, "bay": d}, {"hour": 9.0, "faults": []})

## What a day at the big airport costs besides wages and upkeep: the bonus for every plane, Bay Center for empty desks, and the manager. Also for a day he spends on the island, then with everything (Places.other_day).
func big_extras(d: Dictionary) -> void:
	var led = co.ledger; var t := 0.0; for id: String in d.get("by", {}): t += float(d.by[id])
	if t > 0.0: led.book(-mini(roundi(t * Places.BONUS_PLANE), co.bank.can_cover()), "wages", "%s for every plane, for your people" % Ledger.money(Places.BONUS_PLANE))
	if float(d.get("region", 0.0)) > 0.5: led.book(-mini(roundi(float(d.region) * Places.REGION_PLANE), co.bank.can_cover()), "region", "Bay Center worked %d planes at empty desks" % roundi(d.region))
	var m: Dictionary = Manager.of(co); if not m.is_empty(): led.book(-mini(Manager.wage(co), co.bank.can_cover()), "wages", "%s, your manager" % m.name)
func big_costs(d: Dictionary) -> Dictionary:
	big_extras(d); var moves: Array = d.get("missed", []); var n: int = d.away.n
	# trouble that nobody of his decided about costs more than trouble with a good manager
	var bad: float = (260.0 + 11.0 * n) * (1.0 - 0.75 * Manager.skill(co)) * (0.67 if co.growth.has("workshop") else 1.0); co.ledger.charge(roundi(bad), "trouble", "Trouble, settled without you"); co.ledger.book(roundi(co.stage_data().service * 0.5), "service", "The region")
	var e := Places._place_evening(co, {"worked": true, "counts": true, "from": 0.0, "to": 24.0, "moves": moves, "on_time": Places.quality(co), "pax": 0, "departures": 0, "minutes": 0.0, "percent": 70.0, "own": 0.0, "full": 0.5, "quiet": n == 0})
	return {"notes": e.notes, "done": e.done, "boss": str(Manager.of(co).get("short", ""))}

func _page() -> Dictionary:
	return {"ok": true, "day": co.s.day, "date": co.calendar.date_text(), "title": co.shift.get("title", ""), "grade": "", "percent": 0.0, "summary": "", "minutes": 0.0, "movements": 0, "points": 0, "on_time": {"ok": 0, "all": 0, "share": 0.0}, "cash_before": co.s.cash, "rep_before": co.s.reputation,
		"reputation": [], "highlights": [], "contracts": [], "staff": [], "equipment": [], "projects": [], "bank": [], "stage_reached": 0}

func _rep(out: Dictionary, x: float, text: String) -> void:
	var was: float = co.s.reputation; co.add_reputation(x)
	if absf(co.s.reputation - was) >= 0.05: out.reputation.append({"text": text, "points": snappedf(co.s.reputation - was, 0.1)})

func _challenge(out: Dictionary, pct: float, share: float, crash: bool, n: Dictionary, stayed: bool) -> void:
	var c: Dictionary = co.calendar.challenge()
	if c.is_empty(): return
	var t: Dictionary = C[c.id]; var ok := pct >= 72.0 and not crash and stayed; var sc: float = co.stage_data().scale; var why := []
	match c.id:
		"inspection":
			for k in co.equipment.owned():
				if co.equipment.st(k).condition < 55.0: why.append("%s in poor condition" % co.equipment.model(k).name)
				if co.equipment.behind(k) >= 2: why.append("%s: old software" % co.equipment.D.NAMES[k])
			for p in co.people.on_shift():
				if p.tired > 75.0: why.append("%s was exhausted" % p.name)
			if c.prepared.has("records") and not why.is_empty(): why.pop_back()
			if n.get("incursion", 0) + n.get("separation", 0) > 0: why.append("a safety incident during the visit")
			if not stayed: why.append("you were not at the tower for the whole visit")
			ok = why.is_empty() and not crash
		"vip": ok = not crash and stayed and (n.get("reward", 0) > 0 or c.prepared.has("stand") and pct >= 65.0 or pct >= 85.0)
		"drill": ok = not crash and stayed and n.get("event", 0) == 0
		"heat": ok = stayed and (c.prepared.has("cooling") or co.shift.get("faults", []).is_empty())      # both are about the equipment, not about the control
		"bulletin": ok = c.fixed
		"rush", "wind_shift", "snow", "fog": ok = pct >= 68.0 and share >= 0.55 and not crash and stayed
	out.challenge = {"id": c.id, "name": t.name, "good": ok, "text": t.good if ok else t.bad, "reasons": why}
	if ok: co.ledger.book(roundi(70.0 * sc), "bonus", "%s: well handled" % t.name); _rep(out, 1.6 if c.id in ["inspection", "vip"] else 1.0, t.name)
	else:
		if c.id == "inspection": co.ledger.charge(roundi(45.0 * sc * mini(why.size(), 3)), "fine", "Shortcomings found by the inspector")
		_rep(out, -1.4 if c.id in ["inspection", "vip"] else -0.7, t.name)

# ------------------------------------------------------------------ the evening: contracts, costs, wear, building, people
func _evening(out: Dictionary, ctx: Dictionary, cfg: Dictionary) -> Dictionary:
	var s: Dictionary = co.s; var led = co.ledger
	out.contracts = co.contracts.settle_day(ctx)
	# ---- costs. What the account and the overdraft cannot cover stays unpaid, and is felt.
	var up: int = led.price(co.growth.upkeep() + co.equipment.upkeep())
	if s.cash < 0: up = roundi(up * 0.4)                       # only what safety needs
	var neglect: bool = up > co.bank.can_cover(); led.book(-mini(up, co.bank.can_cover()), "upkeep", "Upkeep of the airfield and its equipment")
	if ctx.has("bay"): big_extras(ctx.bay)
	Places.other_day(co, out)
	var w: int = 0 if co.calendar.on_strike() else co.people.wages(); var paid: bool = w <= co.bank.can_cover()
	if paid: led.book(-w, "wages", "Wages for %s" % Ledger.count(s.staff.size(), "employee"))
	else: out.bank.append("The wages could not be paid. Your staff will not accept that for long.")
	if neglect: out.bank.append("Part of the upkeep could not be paid. The equipment wears faster.")
	var b: Dictionary = co.bank.collect(ctx.counts); out.bank += b.notes
	if b.missed > 0 and b.forgiven == 0: _rep(out, -1.0, "A loan repayment was missed")
	if s.cash < 0: out.bank.append("The account is %s overdrawn. The bank covers up to %s." % [Ledger.money(-s.cash), Ledger.money(co.bank.overdraft_limit())])
	# ---- equipment
	var before := {}
	for k in co.equipment.owned(): before[k] = co.equipment.word(k)
	for f in cfg.get("faults", []):
		if ctx.worked: out.equipment.append({"text": "%s during the shift" % f.title, "good": false}); s.stats.faults += 1
	co.equipment.wear({"weather": co.calendar.weather(), "temp_c": co.calendar.temperature(), "cooled": co.calendar.prepared("cooling"), "neglect": neglect})
	for k in before:
		if co.equipment.word(k) != before[k] and before[k] != "failing": out.equipment.append({"text": "%s: now in %s condition" % [co.equipment.model(k).name, co.equipment.word(k)] if co.equipment.word(k) != "worn" else "%s: worn, a service would help" % co.equipment.model(k).name, "good": false})
	# ---- people, building work
	out.staff = co.people.end_day({"worked": ctx.worked, "counts": ctx.counts, "minutes": ctx.minutes, "hour": cfg.get("hour", 10.0), "percent": ctx.percent, "paid": paid, "rush": co.calendar.challenge().get("id", "") == "rush", "overtime": co.calendar.prepared("overtime")})
	for id in co.growth.advance(): out.projects.append({"id": id, "name": co.growth.of(id).name, "text": co.growth.of(id).visible})
	out.stage_reached = co.growth.check_stage()
	if s.trust_days > 0: s.trust_days -= 1
	# ---- close the books. Only now is the challenge over: wear, tiredness and temperature above still belong to it.
	for c in s.challenges:
		if int(c.day) > int(s.day) or c.done: continue
		c.done = true
		if c.id == "strike":
			for p in s.staff: p.refused = 0            # they have said what they wanted to say
	var sum: Dictionary = led.statement(); out.money = sum; out.cash_after = s.cash; out.rep_after = s.reputation
	var earned := 0
	for k in sum.by_kind:
		if not k in ["project", "equipment", "staff", "prepare", "loan", "sale", "repayment", "start"]: earned += sum.by_kind[k]
	s.history.append({"day": s.day, "worked": ctx.worked, "minutes": ctx.minutes, "grade": out.grade, "percent": out.percent, "movements": out.movements, "income": sum.income, "costs": sum.costs, "earned": earned, "cash": s.cash, "debt": co.bank.debt(), "reputation": s.reputation, "stage": s.stage})
	out.earned = earned; s.last_page = _short(out); led.close_day(); co.next_day()
	out.progress = co.growth.stage_progress(); out.next = {"day": s.day, "date": co.calendar.date_text(), "challenges": co.calendar.challenges(), "offers": co.contracts.open_offers(), "advice": co.advice()}
	return out

## The page of a day in a few numbers, kept in the file: the office and the laptop show it the next morning
static func _short(o: Dictionary) -> Dictionary:
	return {"date": o.date, "movements": o.movements, "ok": int(o.on_time.ok), "all": int(o.on_time.all), "income": int(o.money.income), "costs": int(o.money.costs), "net": int(o.money.net), "cash": int(o.cash_after), "away": o.get("away", {}), "rep": [o.rep_before, o.rep_after], "groups": o.money.groups.map(func(g: Dictionary) -> Dictionary: return {"name": g.name, "total": g.total, "kind": g.kind}), "other": o.get("other", {})}
