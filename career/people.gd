extends RefCounted
## Controllers the player employs: finding, paying, training and rostering them, and turning a person at a desk into numbers the AI can use.
## person: {id, name, traits [ids], level 0..3, skills {DEL GND TWR APP: 0..100}, ratings [desks], speed, accuracy, nerves, tired, morale (0..100), raise (wage factor),
##   shifts, hired_day, training {desk, days_left, days}, day_off, notice_day (0 = staying), wish {} (something they ask for)}

const N := preload("res://career/data/people_names.gd")
const Ledger := preload("res://career/ledger.gd")
const DESKS := ["DEL", "GND", "TWR", "APP"]
const POOL_DAYS := 4                    ## the job market changes this often
const REGION := {"id": 0, "name": "Bay Center", "delay_s": 2.0, "error_rate": 0.0, "capacity": 12, "emergency_delay_s": 3.0, "emergency_error": 0.02, "freezes": false}

var co

func setup(c) -> void:
	co = c

func find(id: int) -> Dictionary:
	for p in co.s.staff:
		if int(p.id) == id: return p
	return {}

func _no(t: String) -> Dictionary:
	return {"ok": false, "text": t}

# ------------------------------------------------------------------ the job market
func refresh_pool(force := false) -> void:
	if Places.here(co) == "bay": co.s.pool = FirmStaff.pool(co); co.touch("staff"); return      # at the big airport they are the people of its tower
	if co.stage_data().people == 0 and not co.growth.has("small_tower"): co.s.pool = []; return
	if not force and co.s.day - co.s.pool_day < POOL_DAYS and not co.s.pool.is_empty(): return
	co.s.pool_day = co.s.day
	var rng: RandomNumberGenerator = co.rng("pool", co.s.day)
	co.s.pool = []
	for i in 4: co.s.pool.append(make_person(rng))
	co.touch("staff")

func make_person(rng: RandomNumberGenerator) -> Dictionary:
	var used: Array = (co.s.staff + co.s.pool).map(func(p): return p.name)
	var nm := ""
	for i in 30:
		nm = "%s %s" % [N.FIRST[rng.randi() % N.FIRST.size()], N.LAST[rng.randi() % N.LAST.size()]]
		if not used.has(nm): break
	var stage: int = maxi(co.s.stage, 2)
	var mean: float = [0.0, 38.0, 42.0, 52.0, 61.0][stage] + co.s.reputation * 0.08
	var p := {"id": co.new_id(), "name": nm, "traits": [], "level": 0, "skills": {}, "ratings": [], "speed": clampf(rng.randfn(52.0, 14.0), 12.0, 96.0), "accuracy": clampf(rng.randfn(56.0, 13.0), 15.0, 97.0), "nerves": clampf(rng.randfn(52.0, 17.0), 5.0, 98.0),
		"tired": 0.0, "morale": rng.randf_range(62.0, 80.0), "raise": 1.0, "shifts": 0, "hired_day": 0, "training": {}, "day_off": false, "notice_day": 0, "wish": {}, "refused": 0, "unpaid": 0, "who": ""}
	var keys: Array = N.TRAITS.keys(); p.traits.append(keys[rng.randi() % keys.size()])
	if rng.randf() < 0.4:
		var t2: String = keys[rng.randi() % keys.size()]
		if not p.traits.has(t2) and not (t2 in ["calm", "nervous"] and p.traits.any(func(t): return t in ["calm", "nervous"])): p.traits.append(t2)
	var best: int = [0, 0, 1, 2, 3][stage]
	for i in 4: p.skills[DESKS[i]] = clampf(rng.randfn(mean - 9.0 * absf(i - rng.randi_range(0, best)) - (12.0 if i > best else 0.0), 8.0), 5.0, 92.0)
	for t in p.traits:
		var a: Dictionary = N.TRAITS[t].add
		for k in a:
			if k == "skill":
				for d in p.skills: p.skills[d] = minf(p.skills[d] + a.skill, 95.0)
			else: p[k] = clampf(p[k] + a[k], 3.0, 99.0)
	for d in DESKS:
		if p.skills[d] >= N.RATING_SKILL: p.ratings.append(d)
	if p.ratings.is_empty(): p.skills.DEL = maxf(p.skills.DEL, N.RATING_SKILL); p.ratings.append("DEL")
	if best_skill(p) >= 50.0 or p.traits.has("veteran"): p.level = 1       # nobody is a trainee after thirty years
	if best_skill(p) >= 74.0 and rng.randf() < 0.5: p.level = 2
	return p

func best_skill(p: Dictionary) -> float:
	return p.skills.values().max()

func hire_cost(p: Dictionary) -> int:
	return co.ledger.price(wage(p) * 1.5)

func hire(id: int) -> Dictionary:
	for p in co.s.pool:
		if int(p.id) != id: continue
		if co.s.staff.size() >= max_people(): return _no("There is room for %s at this stage." % ("no employees" if max_people() == 0 else Ledger.count(max_people(), "employee")))
		var c := hire_cost(p)
		# with empty desks the airport cannot earn its way out of trouble, so hiring may use the overdraft
		if not co.ledger.can_pay(c) and co.bank.can_cover() < c * 3: return _no(co.ledger.lack("Hiring costs", c))
		co.ledger.book(-c, "staff", "Hiring %s" % p.name)
		co.s.pool.erase(p); p.hired_day = co.s.day; co.s.staff.append(p)
		auto_roster(true); co.count("hire"); co.touch("staff")
		return {"ok": true, "text": "%s starts today for %s a day." % [p.name, Ledger.money(wage(p))]}
	return _no("This person has found another job.")

func max_people() -> int:
	return maxi(co.stage_data().people, 1 if co.growth.has("small_tower") else 0)

func dismiss(id: int) -> Dictionary:
	var p := find(id)
	if p.is_empty(): return _no("Nobody by that name works here.")
	var c := mini(wage(p) * 2, maxi(co.s.cash, 0))
	co.ledger.book(-c, "staff", "Last pay for %s" % p.name)
	_remove(p)
	for q in co.s.staff: q.morale = maxf(q.morale - 5.0, 0.0)
	co.touch("staff"); return {"ok": true, "text": "%s has left with %s." % [p.name, "two days' pay" if c == wage(p) * 2 else ("%s, all that was in the account" % Ledger.money(c) if c > 0 else "no last pay, because the account is empty")]}

func _remove(p: Dictionary) -> void:
	co.s.staff.erase(p); FirmStaff.gone(co, p)
	for d in co.s.roster:
		if int(co.s.roster[d]) == int(p.id): co.s.roster[d] = 0

# ------------------------------------------------------------------ pay, ratings, training, promotion
func top_desk(p: Dictionary) -> String:
	var b := "DEL"
	for d in p.ratings:
		if DESKS.find(d) > DESKS.find(b): b = d
	return b

func wage(p: Dictionary) -> int:
	var w: float = N.DESK_WAGE[top_desk(p)] * N.LEVELS[int(p.level)].wage * (0.8 + 0.4 * best_skill(p) / 100.0) * p.raise * [1.0, 0.8, 0.8, 1.15, 1.9][co.s.stage]
	for t in p.traits: w *= N.TRAITS.get(t, {}).get("wage", 1.0)
	return co.ledger.price(w)

func wages() -> int:
	var t := 0
	for p in co.s.staff: t += wage(p)
	return t

func train_options(p: Dictionary) -> Array:
	var out := []
	for d in co.growth.desks():
		var rated: bool = p.ratings.has(d); var days := maxi(1, ceili((2.0 if rated else 3.0) / _learns(p)))
		var c: int = co.ledger.price(N.DESK_WAGE[d] * days * 0.9 * [1.0, 1.0, 1.0, 1.4, 2.2][co.s.stage])
		out.append({"desk": d, "name": N.DESK_NAMES[d], "days": days, "price": c, "rated": rated, "skill": roundi(p.skills[d]), "text": "%s away. %s" % [Ledger.count(days, "day"), "Skill at this desk rises by about 9." if rated else "Skill rises by about 14. From %d they may work alone." % int(N.RATING_SKILL)]})
	return out

func train(id: int, desk: String) -> Dictionary:
	var p := find(id)
	if p.is_empty(): return _no("Nobody by that name works here.")
	if not p.training.is_empty(): return _no("%s is already on a course." % p.name)
	var o: Array = train_options(p).filter(func(x): return x.desk == desk)
	if o.is_empty(): return _no("You do not have that desk yet.")
	if not co.ledger.pay(o[0].price, "staff", "Course for %s: %s" % [p.name, N.DESK_NAMES[desk]]): return _no(co.ledger.lack("The course costs", o[0].price))
	p.training = {"desk": desk, "days_left": o[0].days, "days": o[0].days}; p.morale = minf(p.morale + 4.0, 100.0)
	auto_roster(true); co.touch("staff")
	return {"ok": true, "text": "%s is away for %s." % [p.name, Ledger.count(o[0].days, "day")]}

func _learns(p: Dictionary) -> float:
	var f := 1.0
	for t in p.traits: f *= N.TRAITS.get(t, {}).get("learns", 1.0)
	return f

func _gain(p: Dictionary, desk: String, pts: float) -> bool: ## true when a new rating was earned
	p.skills[desk] = minf(p.skills[desk] + pts * _learns(p) * clampf((104.0 - p.skills[desk]) / 55.0, 0.1, 1.0), 98.0)
	if p.skills[desk] >= N.RATING_SKILL and not p.ratings.has(desk): p.ratings.append(desk); return true
	return false

func can_promote(p: Dictionary) -> String: ## "" = yes, otherwise the reason
	var l: int = int(p.level) + 1
	if l >= N.LEVELS.size(): return "%s already has the highest level." % p.name
	var n: Dictionary = N.LEVELS[l].needs
	if p.shifts < n.shifts: return "%s needs %d shifts here and has %d." % [N.LEVELS[l].name, n.shifts, p.shifts]
	if best_skill(p) < n.skill: return "%s needs a skill of %d and has %d." % [N.LEVELS[l].name, int(n.skill), roundi(best_skill(p))]
	return ""

func promote(id: int) -> Dictionary:
	var p := find(id)
	if p.is_empty(): return _no("Nobody by that name works here.")
	var why := can_promote(p)
	if why != "": return _no(why)
	p.level += 1; p.morale = minf(p.morale + 18.0, 100.0); p.wish = {}
	co.touch("staff"); return {"ok": true, "text": "%s is now a %s, for %s a day." % [p.name, Ledger.inside(N.LEVELS[p.level].name), Ledger.money(wage(p))]}

## Answers what somebody asked for (p.wish = {kind: "raise", percent} or {kind: "rest"}).
func answer_wish(id: int, yes: bool) -> Dictionary:
	var p := find(id)
	if p.is_empty() or p.wish.is_empty(): return _no("Nobody asked for anything.")
	var w: Dictionary = p.wish; p.wish = {}
	if yes and w.kind == "raise": p.raise *= 1.0 + w.percent / 100.0; p.refused = 0; p.morale = minf(p.morale + 16.0, 100.0)
	elif yes: p.day_off = true; p.morale = minf(p.morale + 8.0, 100.0); auto_roster(true)
	else: p.refused += int(w.kind == "raise"); p.morale = maxf(p.morale - (4.0 if p.traits.has("loyal") else 11.0), 0.0)
	co.touch("staff"); return {"ok": true, "text": ("%s is pleased." if yes else "%s is disappointed.") % p.name}

# ------------------------------------------------------------------ the roster
func available(p: Dictionary) -> bool:
	return p.training.is_empty() and not p.day_off

func rated(p: Dictionary, desk: String) -> bool:
	return (co.growth.covers().get(desk, [desk]) as Array).all(func(x): return p.ratings.has(x))

## How good somebody would be at a desk today, 0..100.
func strength(p: Dictionary, desk: String) -> float:
	var sk := 0.0; var c: Array = co.growth.covers().get(desk, [desk])
	for x in c: sk += p.skills[x] / c.size()
	return (sk * 0.5 + p.accuracy * 0.3 + p.speed * 0.2) * (1.0 - 0.45 * maxf(0.0, p.tired - 40.0) / 60.0)

func assign(desk: String, id: int) -> Dictionary:
	if not co.growth.desks().has(desk): return _no("You do not have that desk yet.")
	if id == 0: co.s.roster[desk] = 0; co.touch("staff"); return {"ok": true, "text": "Nobody is at %s." % N.DESK_NAMES[desk]}
	var p := find(id)
	if p.is_empty(): return _no("Nobody by that name works here.")
	if not available(p): return _no("%s is %s today." % [p.name, "on a course" if not p.training.is_empty() else "off"])
	if not rated(p, desk): return _no("%s is not rated for %s yet." % [p.name, N.DESK_NAMES[desk]])
	for d in co.s.roster:
		if int(co.s.roster[d]) == id: co.s.roster[d] = 0
	co.s.roster[desk] = id; co.touch("staff")
	return {"ok": true, "text": "%s works at %s." % [p.name, N.DESK_NAMES[desk]]}

## The desk the player starts the next shift at.
func take_desk(desk: String) -> Dictionary:
	if not co.growth.desks().has(desk): return _no("You do not have that desk yet.")
	co.s.player_desk = desk; auto_roster(true); co.touch("staff")
	return {"ok": true, "text": "You start the shift at %s." % N.DESK_NAMES[desk]}

func set_day_off(id: int, off: bool) -> Dictionary:
	var p := find(id)
	if p.is_empty(): return _no("Nobody by that name works here.")
	p.day_off = off; auto_roster(true); co.touch("staff")
	return {"ok": true, "text": "%s %s." % [p.name, "has the day off" if off else "can work today"]}

## Fills the desks with the best rested people. keep: leave valid assignments as they are.
func auto_roster(keep := false) -> void:
	var desks: Array = co.growth.desks(); var used := {}
	if Places.here(co) == "bay": co.s.player_desk = ""          # there he sits down where he likes
	elif not desks.has(co.s.player_desk): co.s.player_desk = "TWR"
	for d in DESKS:
		var p := find(int(co.s.roster.get(d, 0)))
		if keep and desks.has(d) and d != co.s.player_desk and not p.is_empty() and available(p) and rated(p, d) and not used.has(int(p.id)): used[int(p.id)] = true
		else: co.s.roster[d] = 0
	if Places.here(co) == "bay": FirmStaff.fill(co, used); co.touch("staff"); return
	var order := desks.filter(func(d): return d != co.s.player_desk and int(co.s.roster[d]) == 0)
	order.reverse() # hardest desks first, but never take the only one who could do another
	for d in order:
		var best := {}; var bs := 0.0
		for p in co.s.staff:
			if used.has(int(p.id)) or not available(p) or not rated(p, d) or p.tired > 84.0: continue
			var sc := strength(p, d)
			for o in order: # specialists stay free for the desks only they can do
				if o != d and int(co.s.roster[o]) == 0 and rated(p, o) and co.s.staff.filter(func(q): return q != p and available(q) and not used.has(int(q.id)) and rated(q, o)).is_empty(): sc *= 0.7
			if sc > bs: bs = sc; best = p
		if not best.is_empty(): co.s.roster[d] = int(best.id); used[int(best.id)] = true
	co.touch("staff")

func on_shift() -> Array:
	var out := []
	for d in co.growth.desks():
		var p := find(int(co.s.roster.get(d, 0)))
		if not p.is_empty(): out.append(p)
	return out

## Is a rested, Tower-rated person free to look after flights outside the player's shift? off: the player stays away, so whoever is on the roster can do it too.
func spare_controller(off := false) -> Dictionary:
	if co.calendar.on_strike(): return AGENCY if co.calendar.temps() else {}
	var at := [] if off else on_shift()
	for p in co.s.staff:
		if available(p) and not at.has(p) and p.ratings.has("TWR") and p.tired < 70.0: return p
	return {}

# ------------------------------------------------------------------ what the AI needs
## {id, name, delay_s (extra seconds before every instruction), error_rate (share of instructions with a mistake), capacity (aircraft handled without falling behind;
## every aircraft more adds half of delay_s again), emergency_delay_s, emergency_error, freezes (does nothing for the first 20 s of an emergency)}
func ai_params(p: Dictionary, desk: String, helped := false) -> Dictionary:
	var c: Array = co.growth.covers().get(desk, [desk]); var sk := 0.0
	for x in c: sk += p.skills[x] / c.size()
	var tired := clampf((p.tired - 35.0) / 65.0, 0.0, 1.0)
	var calm := clampf(p.nerves / 100.0 * (1.0 - 0.35 * tired), 0.0, 1.0)
	var err: float = lerpf(0.13, 0.008, clampf((p.accuracy * 0.55 + sk * 0.45) / 100.0, 0.0, 1.0)) * (1.0 + 1.3 * tired) * N.LEVELS[int(p.level)].error
	if p.morale < 40.0: err *= 1.2
	if helped: err *= 0.82
	if co.growth.has("tower_systems"): err *= 0.85
	return {"id": int(p.id), "name": p.name, "level": N.LEVELS[int(p.level)].name, "delay_s": snappedf(lerpf(7.5, 1.0, p.speed / 100.0) * (1.3 - 0.4 * sk / 100.0) * (1.0 + 0.8 * tired), 0.1), "error_rate": snappedf(err, 0.001),
		"capacity": maxi(2, roundi(lerpf(3.0, 13.0, (sk * 0.65 + p.speed * 0.35) / 100.0) * (1.0 - 0.3 * tired))), "emergency_delay_s": snappedf(lerpf(14.0, 1.0, calm), 0.1), "emergency_error": snappedf(lerpf(0.3, 0.02, calm), 0.001), "freezes": calm < 0.25}

const AGENCY := {"id": -1, "name": "Agency controller", "skills": {"DEL": 50.0, "GND": 50.0, "TWR": 50.0, "APP": 50.0}, "speed": 50.0, "accuracy": 50.0, "nerves": 50.0, "tired": 0.0, "traits": [], "level": 1}
func temp_params() -> Dictionary: ## a controller from the agency, who does not know the airfield
	return {"id": 0, "name": "Agency controller", "level": "Controller", "delay_s": 5.5, "error_rate": 0.07, "capacity": 6, "emergency_delay_s": 7.0, "emergency_error": 0.14, "freezes": false}

# ------------------------------------------------------------------ the end of the day
## ctx: {worked, minutes, hour, percent, incidents, paid (wages were paid), overtime, rush}. Returns [{id, name, text}] for the report.
func end_day(ctx: Dictionary) -> Array:
	var notes := []; var at := on_shift() if ctx.worked and not co.calendar.on_strike() else []
	var friendly := 0.0
	for p in at:
		for t in p.traits: friendly += N.TRAITS.get(t, {}).get("team_morale", 0.0)
	for p in co.s.staff.duplicate():
		var dm := 0.0
		if at.has(p):
			var f: float = 26.0 * ctx.get("minutes", 25.0) / 25.0
			for t in p.traits:
				var x: Dictionary = N.TRAITS.get(t, {}); f *= x.get("tired", 1.0)
				if ctx.get("hour", 10.0) < 8.0: f *= x.get("tired_early", 1.0)
				if ctx.get("hour", 10.0) >= 20.0: f *= x.get("tired_late", 1.0)
			if (ctx.get("hour", 10.0) < 6.0 or ctx.get("hour", 10.0) >= 21.0): f *= 1.25
			if ctx.get("rush", false) and not ctx.get("overtime", false): f *= 1.4
			if co.growth.has("tower_systems"): f *= 0.75
			p.tired = clampf(p.tired + f - 9.0, 0.0, 100.0); p.shifts += int(ctx.get("counts", true))
			for d in co.s.roster:
				if int(co.s.roster[d]) != int(p.id): continue
				for x in co.growth.covers().get(d, [d]):
					if _gain(p, x, 0.9 * clampf(ctx.get("minutes", 25.0) / 15.0, 0.0, 1.0)): notes.append({"id": p.id, "name": p.name, "text": "is now rated for %s" % N.DESK_NAMES[x]})
			p.accuracy = minf(p.accuracy + 0.12, 97.0); p.speed = minf(p.speed + 0.12, 96.0); p.nerves = minf(p.nerves + 0.15, 98.0)
			dm += friendly - (6.0 if p.tired > 75.0 else (2.0 if p.tired > 58.0 else 0.0)) + (1.0 if ctx.get("percent", 75.0) >= 85.0 else 0.0)
		else: p.tired = maxf(p.tired - 44.0, 0.0); dm += 2.0
		if not p.training.is_empty():
			p.training.days_left -= 1
			if p.training.days_left <= 0:
				var d: String = p.training.desk; var was: bool = p.ratings.has(d); var got := _gain(p, d, 9.0 if was else 14.0)
				p.training = {}; notes.append({"id": p.id, "name": p.name, "text": "is back from the course%s" % (" and now rated for %s" % N.DESK_NAMES[d] if got else ": %s skill %d" % [N.DESK_NAMES[d], roundi(p.skills[d])])})
		if p.day_off: p.day_off = false; dm += 3.0
		if not ctx.get("paid", true): p.unpaid += 1; dm -= 13.0
		else: p.unpaid = 0
		dm += (66.0 - p.morale) * 0.05
		if p.traits.has("ambitious") and p.level < 3 and can_promote(p) == "": dm -= 1.5
		p.morale = clampf(p.morale + dm, 0.0, 100.0)
		_moods(p, notes, at.has(p) and ctx.get("counts", true))
	return notes

func _moods(p: Dictionary, notes: Array, worked: bool) -> void:
	var loyal: bool = p.traits.has("loyal")
	if p.notice_day > 0:
		if p.morale > 45.0: p.notice_day = 0; notes.append({"id": p.id, "name": p.name, "text": "has decided to stay"})
		elif co.s.day >= p.notice_day: _remove(p); notes.append({"id": p.id, "name": p.name, "text": "has left the company", "left": true}); co.news("%s has left." % p.name, "staff")
		return
	if p.morale < (13.0 if loyal else 24.0): p.notice_day = co.s.day + 2; notes.append({"id": p.id, "name": p.name, "text": "wants to leave in 2 days: %s" % ("the wages were not paid" if p.unpaid > 0 else "too much work, too little rest")}); return
	if not p.wish.is_empty(): return
	if p.tired > 78.0: p.wish = {"kind": "rest"}; notes.append({"id": p.id, "name": p.name, "text": "asks for a day off"})
	elif worked and p.shifts > 0 and p.shifts % 14 == 0 and p.raise < minf(1.0 + 0.08 * floorf(p.shifts / 14.0), 1.6):       # once after every 14 shifts, for the experience gained; not again on each day off that follows
		p.wish = {"kind": "raise", "percent": 8}; notes.append({"id": p.id, "name": p.name, "text": "asks for 8% more pay"})

## For the staff page: every employee (or applicant) with words instead of bare numbers.
func card(p: Dictionary) -> Dictionary:
	var t := "rested" if p.tired < 35.0 else ("a little tired" if p.tired < 58.0 else ("tired" if p.tired < 78.0 else "exhausted"))
	var m := "happy" if p.morale >= 68.0 else ("content" if p.morale >= 48.0 else ("unhappy" if p.morale >= 28.0 else "about to leave"))
	var desk := ""
	for d in co.s.roster:
		if int(co.s.roster[d]) == int(p.id): desk = d
	return {"id": p.id, "name": p.name, "level": N.LEVELS[int(p.level)].name, "wage": wage(p), "hire_cost": hire_cost(p), "skills": p.skills.duplicate(), "ratings": p.ratings.duplicate(), "speed": roundi(p.speed), "accuracy": roundi(p.accuracy), "nerves": roundi(p.nerves), "tired": roundi(p.tired), "tired_word": t,
		"morale": roundi(p.morale), "morale_word": m, "traits": p.traits.map(func(x): return {"id": x, "name": N.TRAITS[x].name, "text": N.TRAITS[x].text}), "desk": desk, "training": p.training.duplicate(), "wish": p.wish.duplicate(), "leaving_day": p.notice_day, "promote": can_promote(p), "shifts": p.shifts}

func list() -> Array: return co.s.staff.map(card)
func applicants() -> Array: return co.s.pool.map(card)
