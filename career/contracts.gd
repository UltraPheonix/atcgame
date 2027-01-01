extends RefCounted
## Contracts with airlines, tenants, fuel, cargo and suppliers: offers, one round of bargaining, promises, daily settlement, renewal.
## contract: {id, key, party, kind, day (signed), days, days_left, pay_day, pay_flight, on_time, penalty, recent [bool], ok, all, below, unserved, earned}
## offer: the same plus {expires (day), final (no more bargaining), renewal}

const T := preload("res://career/data/contract_templates.gd").T
const Ledger := preload("res://career/ledger.gd")
const AT_RISK := 4                ## days below the promise in a row before an airline cancels
const RECENT := 12                ## flights that count for the on-time share

var co

func setup(c) -> void:
	co = c

func template(key: String) -> Dictionary:
	return BANK_POST if key == "bank_post" else T.get(key, {})

## The bank's condition: flights that work off the debt.
const BANK_POST := {"kind": "airline", "party": "Bay Credit post flights", "airline": "", "types": {"C172": 1.0}, "stage": 1, "until": 4, "needs": [], "rep": 0, "days": 10, "pay_day": 0, "pay_flight": 0, "on_time": 0.0, "flights": 2, "hours": [], "rate": 2.0, "penalty": 0, "bank": true,
	"notice": "Two light post aircraft in every shift. For every day you work, half a payment is taken off your debt.", "they": "Half a payment off your debt for every day you work", "you": "2 flights in every shift"}

func active(key: String) -> Dictionary:
	for c in co.s.contracts:
		if c.key == key: return c
	return {}

func has_effect(e: String) -> bool:
	return co.s.contracts.any(func(c): return template(c.key).get("effect", "") == e)

func _find(list: Array, id: int) -> Dictionary:
	for x in list:
		if int(x.id) == id: return x
	return {}

func _no(t: String) -> Dictionary:
	return {"ok": false, "text": t}

# ------------------------------------------------------------------ offers
func make(key: String, better := 1.0) -> Dictionary:
	var t := template(key)
	var pay: float = t.get("pay_day", 0) * better
	return {"id": co.new_id(), "key": key, "party": t.party, "kind": t.kind, "day": co.s.day, "days": int(t.days), "days_left": int(t.days), "pay_day": roundi(pay), "pay_flight": roundi(t.get("pay_flight", 0) * better), "per_pax": t.get("per_pax", 0.0) * better, "per_dep": t.get("per_dep", 0.0) * better,
		"on_time": t.get("on_time", 0.0), "penalty": int(t.get("penalty", 0)), "cost_day": 0, "recent": [], "ok": 0, "all": 0, "below": 0, "unserved": 0, "earned": 0, "expires": co.s.day + 5, "final": false, "renewal": false}

## What does not go to the big airport, and whom the small one can take at all: nobody with jets.
const BAY_PAYS := 2.0                    ## an airline pays this much more at the big airport, where all its passengers change
const BAY_NOT := ["flying_club", "cafe", "survey", "shops", "car_hire", "fuel_supply", "maintenance", "software_care", "winter_service", "forecast"]      ## these are buildings there, or belong to the island
const ISLE := ["flying_club", "cafe", "harborlink", "fuel_supply"]
func eligible(key: String) -> bool:
	var t: Dictionary = T[key]; if co.s.get("place", "") == "small" and not key in ISLE or co.s.get("place", "") == "bay" and (key in BAY_NOT): return false
	var st: int = co.s.stage + int(co.s.get("place", "") == "bay" and co.growth.has("gates_wide")); return st >= t.stage and st <= t.until and co.s.reputation >= t.rep and co.growth.has_all(t.needs) and active(key).is_empty() and not co.s.offers.any(func(o): return o.key == key) and int(co.s.cooldown.get(key, 0)) <= co.s.day

## Each morning: old offers lapse, sometimes a new one comes in. Suppliers can be called at any time, see suppliers().
func morning() -> void:
	for o in co.s.offers.duplicate():
		if co.s.day > int(o.expires): co.s.offers.erase(o); co.s.cooldown[o.key] = co.s.day + 4
	if co.s.day < (4 if co.s.get("place", "") == "" else 2) or co.s.offers.size() >= 3: return
	var pool := T.keys().filter(func(k): return T[k].kind != "supplier" and eligible(k))
	if pool.is_empty(): return
	var rng: RandomNumberGenerator = co.rng("offers", co.s.day)
	if rng.randf() > (0.75 if co.s.offers.is_empty() else 0.35): return
	add_offer(pool[rng.randi() % pool.size()], BAY_PAYS if co.s.get("place", "") == "bay" else 1.0)

func add_offer(key: String, better := 1.0, renewal := false) -> Dictionary:
	var o := make(key, better); o.renewal = renewal
	co.s.offers.append(o); co.offer_added.emit(o)
	co.news("%s offers %s." % [o.party, "to renew the contract" if renewal else "a contract"], "contract"); co.touch("contracts")
	return o

func suppliers() -> Array:
	var out := []; var month: int = co.calendar.month()
	for k in T:
		var t: Dictionary = T[k]
		if t.kind != "supplier" or co.s.stage < t.stage or not co.growth.has_all(t.needs) or not active(k).is_empty() or int(co.s.cooldown.get(k, 0)) > co.s.day: continue
		if t.has("months") and not t.months.has(month): continue
		out.append({"key": k, "party": t.party, "days": t.days, "cost_day": co.ledger.price(t.cost_day[co.s.stage]), "text": t.notice, "they": t.they})
	return out

func sign_supplier(key: String) -> Dictionary:
	if not suppliers().any(func(x): return x.key == key): return _no("This is not on offer at the moment.")
	var c := make(key); c.cost_day = co.ledger.price(template(key).cost_day[co.s.stage])
	if not co.ledger.can_pay(c.cost_day): return _no(co.ledger.lack("The first day costs", c.cost_day))
	co.s.contracts.append(c)
	co.count("contract"); co.touch("contracts")
	return {"ok": true, "text": "%s starts today: %s a day for %d days." % [c.party, Ledger.money(c.cost_day), c.days]}

## The answers the player can give to an offer.
func choices(id: int) -> Array:
	var o := _find(co.s.offers, id)
	if o.is_empty(): return []
	var out := [{"id": "accept", "name": "Sign", "text": "For %d working days." % o.days}]
	if not o.final:
		out.append({"id": "ask_more", "name": "Ask for 15% more", "text": "They agree in %d of 10 cases. If not, they may walk away." % roundi(_agree_chance(o) * 10.0)})
		if o.on_time > 0.0: out.append({"id": "promise_more", "name": "Promise %d%% on time for 12%% more" % roundi(minf(o.on_time + 0.07, 0.95) * 100.0), "text": "They always agree. Missing the promise costs %s a day." % Ledger.money(o.penalty * 1.25)})
	out.append({"id": "decline", "name": "Decline", "text": "They may ask again later."})
	return out

func _agree_chance(o: Dictionary) -> float:
	return clampf(0.3 + 0.35 * co.s.reputation / co.stage_data().rep_cap + (0.15 if o.renewal else 0.0), 0.2, 0.85)

func answer(id: int, choice: String) -> Dictionary:
	var o := _find(co.s.offers, id)
	if o.is_empty(): return _no("This offer is no longer open.")
	match choice:
		"accept":
			co.s.offers.erase(o); o.day = co.s.day; o.days_left = o.days; co.s.contracts.append(o)
			co.count("contract"); co.touch("contracts")
			return {"ok": true, "text": "Signed. %s" % template(o.key).notice}
		"ask_more":
			if o.final: return _no("This is their last word.")
			var r: float = co.rng("ask%d" % int(o.id), o.day).randf(); var p := _agree_chance(o); o.final = true; co.touch("contracts")
			if r < p: _scale(o, 1.15); return {"ok": true, "text": "%s agrees to 15%% more." % o.party}
			if r > p + (1.0 - p) * 0.6: co.s.offers.erase(o); co.s.cooldown[o.key] = co.s.day + 6; return {"ok": true, "text": "%s has withdrawn the offer." % o.party, "gone": true}
			return {"ok": true, "text": "%s does not move. The first offer still stands." % o.party}
		"promise_more":
			if o.final or o.on_time <= 0.0: return _no("This is their last word.")
			o.on_time = minf(o.on_time + 0.07, 0.95); o.penalty = roundi(o.penalty * 1.25); o.final = true; _scale(o, 1.12); co.touch("contracts")
			return {"ok": true, "text": "%s pays 12%% more for %d%% on time." % [o.party, roundi(o.on_time * 100.0)]}
		"decline":
			co.s.offers.erase(o); co.s.cooldown[o.key] = co.s.day + 7; co.touch("contracts")
			return {"ok": true, "text": "Declined."}
	return _no("That is not one of the answers.")

func _scale(o: Dictionary, f: float) -> void:
	o.pay_day = roundi(o.pay_day * f); o.pay_flight = roundi(o.pay_flight * f); o.per_pax *= f; o.per_dep *= f

## Ending a contract early costs three days' pay and some trust. A supplier wants half of the days that are left, so that nobody signs
## for one cheap service and leaves again.
func end_cost(c: Dictionary) -> int:
	return maxi(int(c.cost_day), roundi(c.cost_day * c.days_left * 0.5)) if c.kind == "supplier" else int(c.pay_day) * 3

func end(id: int) -> Dictionary:
	var c := _find(co.s.contracts, id)
	if c.is_empty(): return _no("This contract has already ended.")
	if template(c.key).get("bank", false): return _no("This is a condition of the bank.")
	var fee := end_cost(c)
	if not co.ledger.pay(fee, "penalty", "Ending the contract with %s" % c.party): return _no(co.ledger.lack("Ending it costs", fee))
	co.s.contracts.erase(c); co.s.cooldown[c.key] = co.s.day + (3 if c.kind == "supplier" else 12)
	if c.kind != "supplier": co.add_reputation(-1.0)
	co.touch("contracts"); return {"ok": true, "text": "The contract with %s has ended." % c.party}

func add_bank_flights() -> void:
	if active("bank_post").is_empty(): co.s.contracts.append(make("bank_post"))
	co.touch("contracts")

# ------------------------------------------------------------------ effect on the traffic
static func overlaps(hours: Array, from: float, to: float) -> bool:
	return hours.is_empty() or (from < hours[1] and to > hours[0])

## Airline and cargo contracts whose flights fall into a shift.
func flying(from: float, to: float) -> Array:
	return co.s.contracts.filter(func(c): return c.kind in ["airline", "cargo"] and overlaps(template(c.key).hours, from, to))

func rate(from: float, to: float) -> float:
	var t := 0.0
	for c in flying(from, to): t += template(c.key).rate
	return t

# ------------------------------------------------------------------ the evening
## ctx: {worked, own (0..1, share of the traffic the player worked), full (0..1, how much of the shift was worked), quiet (no aircraft came at all), from, to (hours),
##   moves [{airline, type, landing, on_time, pax}], on_time (overall share), pax, departures}
## Books pay and penalties. Returns [{party, text, good}] for the report.
func settle_day(ctx: Dictionary) -> Array:
	var notes := []; var spare: Dictionary = co.people.spare_controller(not ctx.worked)
	for c in co.s.contracts.duplicate():
		var t := template(c.key); c.days_left = int(c.days_left) - 1
		match c.kind:
			"supplier":
				if co.s.cash >= c.cost_day: co.ledger.book(-int(c.cost_day), "supplies", c.party)
				else: co.s.contracts.erase(c); co.s.cooldown[c.key] = co.s.day + 3; notes.append({"party": c.party, "text": "has stopped working for you: the fee was not paid", "good": false}); continue
			"tenant", "fuel":
				var a: float = c.pay_day * (lerpf(0.5, 1.0, ctx.get("full", 1.0)) if ctx.worked else 0.5) + (c.per_pax * ctx.pax + c.per_dep * ctx.departures) * ctx.get("own", 1.0)
				_earn(c, roundi(a), "fuel" if c.kind == "fuel" else "rent", c.party)
			_: _flights(c, t, ctx, spare, notes)
		if not co.s.contracts.has(c): continue
		if c.days_left <= 0: _expire(c, t, notes)
	return notes

func _earn(c: Dictionary, a: int, kind: String, text: String) -> void:
	c.earned += a; co.ledger.book(a, kind, text)

func _flights(c: Dictionary, t: Dictionary, ctx: Dictionary, spare: Dictionary, notes: Array) -> void:
	var full: float = ctx.get("full", 1.0); var here: bool = ctx.worked and overlaps(t.hours, ctx.from, ctx.to)
	if t.get("bank", false):
		if here and not co.s.loans.is_empty():
			var l: Dictionary = co.s.loans[0]; var cut: float = minf(l.left, l.daily * 0.5 * full); l.left -= cut
			if l.left < 1.0: co.s.loans.erase(l)
			notes.append({"party": c.party, "text": "took %s off your debt" % Ledger.money(cut), "good": true})
		return
	var ok := 0; var n := 0; var left := false; var plan := _planned(c.key)
	if here:
		for m in ctx.moves:
			if n >= int(t.flights) + 1: break
			if m.airline == t.airline and t.types.has(m.type): n += 1; ok += int(m.on_time)
		if n == 0 and (plan == 0 or ctx.get("quiet", false)): # there was no room for its flights, or nobody flew: no flights, no blame
			_earn(c, roundi(c.pay_day * 0.4 * full), "contract", "%s: none of its flights came today" % c.party); return
		if n == 0 and ctx.get("counts", true): n = plan if plan > 0 else maxi(1, int(t.flights) - 1); ok = roundi(n * ctx.on_time)     # none finished within the shift: they fared like everybody else
		elif n == 0: here = false; left = true       # the player left before they came
	if n == 0 and not here and not spare.is_empty(): # your staff look after them outside your shift, for less
		n = int(t.flights); var r: RandomNumberGenerator = co.rng("cover%d" % int(c.id), co.s.day)
		for i in n: ok += int(r.randf() < lerpf(0.6, 0.93, co.people.strength(spare, "TWR") / 100.0))
	if n == 0:
		c.unserved += 1; c.below += 1; co.ledger.charge(int(c.penalty / 2), "penalty", "%s: nobody was there for its flights" % c.party)
		if left: notes.append({"party": c.party, "text": "had nobody at the tower, because the shift ended early", "good": false})
		else: notes.append({"party": c.party, "text": "had nobody at the tower%s" % ("" if t.hours.is_empty() else " between %s and %s" % [co.calendar.clock(t.hours[0]), co.calendar.clock(t.hours[1])]), "good": false})
	else:
		for i in n: c.recent.append(i < ok)
		while c.recent.size() > RECENT: c.recent.pop_front()
		c.ok += ok; c.all += n
		_earn(c, roundi((c.pay_day * (full if here else 1.0) + c.pay_flight * ok) * (lerpf(0.4, 1.0, ctx.get("own", 1.0)) if here else 0.4)), "contract", "%s: %d of %s on time%s" % [c.party, ok, Ledger.count(n, "flight"), "" if here else ", handled by your staff"])
		if c.recent.size() >= 6 and share(c) < c.on_time - 0.001:
			c.below += 1; co.ledger.charge(int(c.penalty), "penalty", "%s: %d%% on time, promised %d%%" % [c.party, roundi(share(c) * 100.0), roundi(c.on_time * 100.0)])
			notes.append({"party": c.party, "text": "is unhappy: %d%% on time instead of %d%%" % [roundi(share(c) * 100.0), roundi(c.on_time * 100.0)], "good": false})
		else: c.below = 0
	if c.below >= AT_RISK:
		co.s.contracts.erase(c); co.s.cooldown[c.key] = co.s.day + 9; co.add_reputation(-1.5)
		notes.append({"party": c.party, "text": "has cancelled the contract", "good": false}); co.news("%s has cancelled its contract." % c.party, "contract")

## How many of its flights the plan of today's shift had room for; -1 when there is no plan.
func _planned(key: String) -> int:
	if not co.shift.has("contract_flights") or int(co.shift.get("day", 0)) != co.s.day: return -1
	return co.shift.contract_flights.filter(func(x): return x.contract == key).size()

func share(c: Dictionary) -> float: ## on time, of the last flights
	return 1.0 if c.recent.is_empty() else float(c.recent.count(true)) / c.recent.size()

func _expire(c: Dictionary, t: Dictionary, notes: Array) -> void:
	co.s.contracts.erase(c)
	if t.get("bank", false): notes.append({"party": c.party, "text": "are finished", "good": true}); return
	if c.kind == "supplier": co.s.cooldown[c.key] = co.s.day; notes.append({"party": c.party, "text": "contract has ended. You can sign again", "good": true}); return
	var kept: bool = c.on_time <= 0.0 or c.all == 0 or float(c.ok) / c.all >= c.on_time - 0.02
	co.s.cooldown[c.key] = co.s.day + 10
	var again: bool = kept and co.s.stage <= t.until
	if kept:
		co.add_reputation(1.5)
		if again: var o := add_offer(c.key, 1.0, true); _scale(o, minf(float(maxi(c.pay_day, 1)) / maxf(t.pay_day, 1.0) * 1.06, 1.5)); o.on_time = c.on_time; o.penalty = c.penalty
	notes.append({"party": c.party, "text": "contract has ended. %s" % ("They want to go on" if again else ("They move to a smaller airfield, on good terms" if kept else "They do not renew it")), "good": kept})

# ------------------------------------------------------------------ for the contract page
func card(c: Dictionary) -> Dictionary:
	var t := template(c.key); var gives := []
	if c.kind == "supplier": gives.append("%s a day" % Ledger.money(-c.cost_day))
	else:
		if c.pay_day > 0: gives.append("%s a day" % Ledger.money(c.pay_day))
		if c.pay_flight > 0: gives.append("%s for each flight on time" % Ledger.money(c.pay_flight))
		if c.per_pax > 0.0: gives.append("$%.2f for each passenger" % c.per_pax)
		if c.per_dep > 0.0: gives.append("%s for each departure" % Ledger.money(c.per_dep))
	return {"id": c.id, "key": c.key, "party": c.party, "kind": c.kind, "days": c.days, "days_left": c.days_left, "money": gives, "they": t.they, "you": "%d%% on time" % roundi(c.on_time * 100.0) if c.on_time > 0.0 else t.you, "you_text": t.you, "notice": t.notice, "hours": t.get("hours", []), "flights": t.get("flights", 0), "airline": t.get("airline", ""),
		"penalty": c.penalty, "end_cost": end_cost(c), "share": share(c), "handled": c.all, "below": c.below, "risk_days": AT_RISK, "earned": c.earned, "expires": c.expires, "final": c.final, "renewal": c.renewal}

func list() -> Array: return co.s.contracts.map(card)
func open_offers() -> Array: return co.s.offers.map(card)
