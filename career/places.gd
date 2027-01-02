class_name Places
extends RefCounted
## One company, two airports: the island ("small") and the big airport ("bay"). What belongs to a place lies in `co.s` while he is there and in `co.s.other` while he is not;
## cash, loans, name, people, calendar and books are the company's. COMPANY.md has the whole idea.
##   can_buy(co) buy(co)      the big tower
##   swap(co, to)             he goes over (the day has to be closed first)
##   other_day(co, out)       the evening of the place where he is not
##   rate(co) kind(co, ..)    how many planes an hour, and which (sim/traffic.gd asks through Firm)
##   worth(type, ..)          what one plane brings at the big airport
##   absent(co, from, to)     the hours of a day at the big airport nobody played
##   goal(co)                 what comes next, with what is there and what is missing

const Projects := preload("res://career/data/projects.gd")
const Ledger := preload("res://career/ledger.gd")
const Save := preload("res://career/save_file.gd")
const KEYS := ["stage", "projects_done", "projects_active", "equipment", "contracts", "offers", "cooldown", "roster", "player_desk", "challenges"]
const NAMES := {"small": "The island", "bay": "The big airport", "": "The airport"}
const OPENS := 6.0
const CLOSES := 22.0
const SPEED := 8.0                       ## the clock of the day runs this much faster than the planes
## What a plane brings at the big airport, besides its landing fee (career/ledger.gd)
const PAX := 6.0                         ## $ for every passenger, in and out
const QUICK := 0.4                      ## of the fee: in the air on time, or down on time
const LATE_S := 1500.0                   ## s behind the plan: the airline keeps a part of the fee back
const LATE := 0.25
const HELD_S := 420.0                    ## s with the engines running and not moving before the airline sends a bill
## Without him: others do the work and keep their share
const AWAY_PLANES := 0.55                ## of the planes come
const AWAY_SHARE := 0.35                 ## of the fee is his. Passengers, bonuses and shops only pay while somebody looks after them
const ISLE_SHARE := 0.5                  ## Vera's rate
const BONUS_PLANE := 4                   ## $ for every plane, to whoever sat at the desk
const REGION_PLANE := 11                 ## $ for every plane at a desk that Bay Center works from far away
const DESKS := ["DEL", "GND", "TWR", "APP"]

static func here(co) -> String: return co.s.get("place", "")
static func bought(co) -> bool: return int(co.s.get("bought", 0)) > 0

# ------------------------------------------------------------------ what comes next
static func goal(co) -> Dictionary:
	var bay := here(co) == "bay"; var n: Dictionary = Projects.NEXT_BAY if bay or bought(co) else Projects.NEXT; var planes: int = int(co.s.stats.get("bay_planes", 0)) if n == Projects.NEXT_BAY else int(co.s.stats.movements)
	var l := [{"id": "cash", "text": "Money", "now": maxi(int(co.s.cash), 0), "need": n.cash, "done": co.s.cash >= n.cash}, {"id": "reputation", "text": "Good name", "now": floori(co.s.reputation), "need": int(n.reputation), "done": co.s.reputation >= n.reputation},
		{"id": "planes", "text": "Planes you were there for" if n == Projects.NEXT_BAY else "Planes", "now": planes, "need": n.planes, "done": planes >= n.planes}]
	if n.has("built"): var b := built(co); l.append({"id": "built", "text": "Built on the island", "now": b, "need": n.built, "done": b >= n.built})
	var x := 0.0; for i: Dictionary in l: x += clampf(float(i.now) / float(i.need), 0.0, 1.0) / l.size()
	return {"name": n.name, "price": n.cash, "items": l, "done": l.all(func(i: Dictionary) -> bool: return i.done), "share": x, "later": n == Projects.NEXT_BAY}

## What he has built on the island himself: three things stood there on the first day
const ISLE_START := ["runway_lights", "apron_regional", "small_tower"]
static func built(co) -> int: return (co.s.projects_done if here(co) != "bay" else co.s.other.get("projects_done", [])).filter(func(p: Variant) -> bool: return not p in ISLE_START).size()

static func can_buy(co) -> Array:
	if bought(co): return ["It is yours already."]
	var o := []
	for i: Dictionary in goal(co).items:
		if i.done: continue
		o.append({"cash": "%s are still missing." % Ledger.money(i.need - i.now), "reputation": "The county wants a good name of %d. Yours is %d." % [i.need, i.now], "planes": "The county wants to have seen %d planes. It has seen %d." % [i.need, i.now], "built": "The county wants to see %d things built on the island. You have built %d." % [i.need, i.now]}[i.id])
	return o
static func buy(co) -> Dictionary:
	var no := can_buy(co); if not no.is_empty(): return {"ok": false, "text": no[0]}
	if not co.ledger.pay(Projects.NEXT.cash, "project", Projects.NEXT.name): return {"ok": false, "text": co.ledger.lack("It costs", Projects.NEXT.cash)}
	co.s.bought = co.s.day; co.s.other = bay_fresh(co); co.news("You have bought the big tower across the bay.", "stage"); co.touch("projects"); return {"ok": true, "text": "The big tower is yours. The boat goes over every evening."}

static func bay_fresh(co) -> Dictionary:
	var f: Dictionary = co.fresh(); var o := {}; for k: String in KEYS: o[k] = f[k]
	for k: String in o.equipment: o.equipment[k].model = 0; o.equipment[k].condition = 0.0      # the machines of the big tower are real ones: systems/ and boss/upkeep.gd look after them
	o.stage = 3; o.projects_done = Projects.BAY_START.duplicate(); o.player_desk = ""; return o

# ------------------------------------------------------------------ here and there
static func swap(co, to: String) -> void:
	if here(co) == to: return
	var gone := {}; for k: String in KEYS: gone[k] = co.s[k]
	var f: Dictionary = co.fresh(); var want := {}; for k: String in KEYS: want[k] = f[k]
	var back: Dictionary = Save.fit(want, co.s.other, co.ITEMS); for k: String in KEYS: co.s[k] = back[k]
	co.s.other = gone; co.s.place = to; co._repair(); co.growth._closed_key = 0
## Looks at the other place for a moment as if he were there
static func with_other(co, f: Callable) -> Variant:
	var was := here(co); swap(co, "small" if was == "bay" else "bay"); var r: Variant = f.call(); swap(co, was); return r

## The evening over there. Everything it earned and cost is one line in the book. Returns what the report says about it.
static func other_day(co, out: Dictionary) -> void:
	if not bought(co): return
	var lines: Array = co.s.today; co.s.today = []; var cash: int = co.s.cash; var bay := here(co) == "small"
	var r: Dictionary = with_other(co, func() -> Dictionary: return _bay_alone(co) if bay else _isle_alone(co))
	var net: int = co.s.cash - cash; co.s.today = lines; if net != 0: co.s.today.append({"t": "", "kind": "place", "text": r.text, "amount": net}); co.money_changed.emit(co.s.cash, net, r.text)
	out.other = {"place": "bay" if bay else "small", "net": net, "text": r.text, "planes": r.planes, "notes": r.notes, "done": r.done}
	for p: Dictionary in r.done: out.projects.append(p)

## Vera's day: most planes that want to come are served, and she keeps her part.
static func _isle_alone(co) -> Dictionary:
	var g = co.growth; var rng: RandomNumberGenerator = co.rng("isle", co.s.day); var moves := []; var n := 9 + 2 * int(g.has("stands_ga")) + int(g.has("isl_approach")) + 2 * int(g.has("isl_hangar")); var big := 2 if not co.contracts.active("harborlink").is_empty() else 0
	for i in roundi(n * 0.85) + big:
		var t := "AT76" if i < big else ("C56X" if rng.randf() < 0.18 else "C172"); var ok := rng.randf() < 0.86
		for landing in [true, false]: moves.append({"airline": "HBL" if i < big else "", "type": t, "landing": landing, "on_time": ok, "pax": int(Ledger.SEATS[t])})
	var fees := 0; var pax := 0; for m: Dictionary in moves: fees += Ledger.fee(m.type, m.landing) + (Ledger.parking_fee(m.type) if m.landing else 0); pax += m.pax
	co.ledger.book(roundi(fees * ISLE_SHARE), "fee", "Fees")
	if g.has("waiting_room"): co.ledger.book(roundi(18.0 + pax * 0.5), "rent", "The cafe")
	if g.has("isl_hangar"): co.ledger.book(75, "rent", "The flying club")
	if g.has("fuel_farm"): co.ledger.book(roundi(moves.size() * 11.0), "fuel", "Fuel")
	co.ledger.book(roundi(co.stage_data().service * 0.5), "service", "The county"); co.ledger.book(-95, "wages", "Vera")
	var e := _place_evening(co, {"worked": true, "counts": true, "from": 7.0, "to": 21.0, "moves": moves, "on_time": 0.86, "pax": pax, "departures": moves.size() / 2, "minutes": 0.0, "percent": 75.0, "own": ISLE_SHARE, "full": ISLE_SHARE, "quiet": false})
	return {"text": "The island, with Vera: %d planes" % (moves.size() / 2), "planes": moves.size() / 2, "notes": e.notes, "done": e.done}

## A whole day at the big airport that he spent on the island
static func _bay_alone(co) -> Dictionary:
	var d := {}; absent(co, d, 0.0, 24.0); var r: Dictionary = co.settle.big_costs(d); var t: String = "The big airport, %s: %d planes" % ["with %s" % r.boss if r.boss != "" else "without you", d.away.n]
	return {"text": t, "planes": d.away.n, "notes": r.notes, "done": r.done}

## Contracts, upkeep, wear and builders of one place. Wages, bank and books belong to the company (career/settle.gd).
static func _place_evening(co, ctx: Dictionary) -> Dictionary:
	var notes: Array = co.contracts.settle_day(ctx); var up: int = mini(co.ledger.price(co.growth.upkeep() + co.equipment.upkeep()), maxi(co.bank.can_cover(), 0)); co.ledger.book(-up, "upkeep", "Upkeep")
	co.equipment.wear({"weather": co.calendar.weather(), "temp_c": co.calendar.temperature()}); var done := []
	for id: String in co.growth.advance(): done.append({"id": id, "name": co.growth.of(id).name, "text": co.growth.of(id).visible})
	return {"notes": notes, "done": done}

# ------------------------------------------------------------------ the traffic of the big airport
## Stands that are still closed there
static func shut(co) -> Array:
	var o := []; for id: String in Projects.BAY: if not co.growth.has(id): o.append_array(Projects.BAY[id].get("closed", []))
	return o
static func shut_runways(co) -> Array:
	var o := []; for id: String in Projects.BAY: if not co.growth.has(id) and Projects.BAY[id].has("runway"): o.append(Projects.BAY[id].runway)
	return o
static func open_at_night(co) -> bool: return co.growth.has("cargo_apron")
## Landings and take-offs an hour. hands: which desks have somebody of his own (or himself): Bay Center takes fewer planes.
static func rate(co, hands := 4) -> float:
	var r: float = co.growth.rate() * lerpf(0.84, 1.14, co.s.reputation / 92.0); for c: Dictionary in co.s.contracts: r += float(co.contracts.template(c.key).get("rate", 0.0)) * 0.6
	r += isle_link(co); return clampf(r * (1.0 - 0.09 * (4 - hands)), 8.0, 58.0)
## What was built on the island brings guests over the bay: small planes that change into large ones
static func isle_link(co) -> float:
	var l: Array = co.s.other.get("projects_done", []) if here(co) == "bay" else co.s.projects_done; return 0.8 * l.filter(func(x: Variant) -> bool: return Projects.ISLE.has(x)).size()

## The next flight: options for sim/flight_plans.gd. {} never comes back: what has no stand of its own does not fly here.
static func kind(co, rng: RandomNumberGenerator, h: float) -> Dictionary:
	var g = co.growth; var night := h >= 22.5 or h < 5.0; var cargo: bool = g.has("cargo_apron")
	if night: return {"cargo": true, "sizes": [4]} if rng.randf() < 0.7 else {"cargo": true}
	var l: Array = co.contracts.flying(h, h + 0.5).filter(func(c: Dictionary) -> bool: return co.contracts.template(c.key).airline != ""); var w := 0.0; for c: Dictionary in l: w += float(co.contracts.template(c.key).flights)
	if rng.randf() < w / (w + 16.0):
		var r := rng.randf() * w
		for c: Dictionary in l:
			var t: Dictionary = co.contracts.template(c.key); r -= float(t.flights); if r > 0.0: continue
			return {"airline": t.airline, "type": _one(t.types, rng), "cargo": c.kind == "cargo"}
	var x := rng.randf(); if x < 0.07 and h > 8.0 and h < 19.0: return {"ga": true, "light": 0.5}
	if cargo and x < (0.45 if h < 7.0 or h > 20.5 else 0.14): return {"cargo": true}
	return {"sizes": [int(_one({2: (8 if g.has("stands_remote") else 3) * 1.1, 3: 14.0 if g.has("gates_west") else 8.0, 4: 5.5 if g.has("gates_wide") else 0.0}, rng))]}
static func _one(d: Dictionary, rng: RandomNumberGenerator) -> Variant:
	var t := 0.0; for k: Variant in d: t += float(d[k])
	var r := rng.randf() * t; for k: Variant in d: r -= float(d[k]); if r <= 0.0: return k
	return d.keys()[-1]
## A type for a flight nobody sees
static func type_of(o: Dictionary, rng: RandomNumberGenerator) -> String:
	if o.has("type"): return o.type
	if o.get("ga", false): return "C172" if rng.randf() < 0.5 else "C56X"
	if o.get("cargo", false): return "B748" if rng.randf() < 0.4 else "B763"
	return _one({2: {"AT76": 5.0, "CRJ9": 4.0}, 3: {"A320": 4.0, "B738": 4.0, "E190": 2.0, "A321": 2.0}, 4: {"A333": 3.0, "B789": 3.0, "B77W": 2.0}}[int(o.sizes[0])], rng)

# ------------------------------------------------------------------ money for one plane
## late_s: behind the plan. held_s: stood on a taxiway with the engines running. Returns {fee, pax, bonus, cut, total, on_time, text}
static func worth(co, type: String, landing: bool, late_s: float, pax: int, held_s := 0.0) -> Dictionary:
	var fee: int = Ledger.fee(type, landing); var p := roundi(pax * PAX); var ok: bool = co.Settle.on_time(landing, late_s); var b := roundi(fee * QUICK) if ok else 0; var cut := roundi(fee * LATE) if late_s > LATE_S else 0
	if held_s > HELD_S: cut += roundi(fee * 0.04 * minf((held_s - HELD_S) / 60.0, 10.0))
	return {"fee": fee, "pax": p, "bonus": b, "cut": cut, "total": fee + p + b - cut, "on_time": ok}

## Hours of today that nobody played, from and to on the clock. Adds to d: what came, what it brought, who sat there. Books one line.
static func absent(co, d: Dictionary, from: float, to: float) -> Dictionary:
	d.merge({"moves": [], "marks": {}, "news": [], "by": {}, "region": 0, "minutes": 0.0, "away": {"n": 0, "ok": 0, "money": 0}, "missed": []}); var rng: RandomNumberGenerator = co.rng("away%d" % roundi(from * 10.0), co.s.day); var at := seats(co); var hands := at.size(); var q := quality(co)
	var n := 0; var ok := 0; var sum := 0; var h := from; var left := 0.0
	while h < to - 0.01:
		var step := minf(1.0, to - h); var open := h >= OPENS - 0.01 and h < CLOSES or open_at_night(co); var busy := DayCurve.busy(h + 0.5) if h >= OPENS and h < CLOSES else 0.35
		if open: left += rate(co, hands) * busy * step / SPEED * AWAY_PLANES * (1.2 if manager(co) != "" else 1.0)
		while left >= 1.0:
			left -= 1.0; n += 1; var o := kind(co, rng, h); var t := type_of(o, rng); var fine := rng.randf() < q; ok += int(fine); var landing := n % 2 == 1; sum += roundi(Ledger.fee(t, landing) * (AWAY_SHARE + (0.06 if manager(co) != "" else 0.0)) * (1.0 if fine else 0.75))
			if o.has("airline"): d.missed.append({"airline": o.airline, "type": t, "landing": landing, "on_time": fine, "pax": int(Ledger.SEATS.get(t, 0))})
		h += step
	d.away.n += n; d.away.ok += ok; d.away.money += sum; staff_planes(co, d, n)
	if sum > 0: co.ledger.book(sum, "fee", "%d planes without you" % n, co.calendar.clock(to))
	return {"n": n, "ok": ok, "money": sum}
## Every plane is worked by everybody who sits at a desk, Delivery only by half of them
static func staff_planes(co, d: Dictionary, n: float, mine := []) -> void:
	var at := seats(co)
	for k: String in DESKS:
		var x := n * (0.5 if k == "DEL" else 1.0)
		if k in mine: continue
		if at.has(k): d.by[str(at[k])] = float(d.by.get(str(at[k]), 0.0)) + x
		else: d.region = float(d.region) + x
## desk -> id of the person of his who works it today
static func seats(co) -> Dictionary:
	var o := {}; for k: String in DESKS: var id := int(co.s.roster.get(k, 0)); if id > 0 and not co.people.find(id).is_empty(): o[k] = id
	return o
## How many of 100 flights are on time without him
static func quality(co) -> float:
	var at := seats(co); var q := 0.0
	for k: String in DESKS: q += (co.people.strength(co.people.find(at[k]), k) / 100.0 if at.has(k) else 0.42) / 4.0
	return clampf(0.36 + 0.5 * q + (0.10 * Manager.skill(co) if manager(co) != "" else 0.0), 0.3, 0.95)
static func manager(co) -> String: return str(co.s.manager.get("who", ""))
