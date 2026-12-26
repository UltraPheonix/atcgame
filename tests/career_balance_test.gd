extends RefCounted
## Plays whole careers without flying them: a manager who makes ordinary decisions, and controllers of different skill (career/sample_report.gd).
## Prints days and hours per stage, money and loans, and checks that controlling well is what makes the airport grow, and that nobody gets stuck.
## godot .. --suite=career_balance    environment CAREER_SEEDS=5 for a quick look

const Company := preload("res://career/company.gd")
const Sample := preload("res://career/sample_report.gd")
const Goals := preload("res://career/data/stages.gd")
var f := []

func run() -> Array:
	var seeds := int(OS.get_environment("CAREER_SEEDS")) if OS.has_environment("CAREER_SEEDS") else 20
	var res := {}
	for who in ["strong", "average", "weak"]:
		var l := []
		for sd in seeds: l.append(career(who, sd + 1, {"days": 130 if who != "weak" else 190}))
		res[who] = l; _print(who, l)
	var h2 := func(w): return _mid(res[w], "h2")
	var h4 := func(w): return _mid(res[w], "h4")
	ok(h2.call("strong") >= 1.9 and h2.call("strong") <= 3.1, "strong player reaches stage 2 after %.1f h, wanted 2 to 3" % h2.call("strong"))
	ok(h2.call("average") >= 3.1 and h2.call("average") <= 4.8, "average player reaches stage 2 after %.1f h, wanted about 4" % h2.call("average"))
	ok(h4.call("strong") >= 14.0 and h4.call("average") <= 32.0, "stage 4 after %.1f to %.1f h, wanted 20 to 30" % [h4.call("strong"), h4.call("average")])
	ok(h2.call("weak") <= 8.0, "a weak player needs %.1f h for stage 2" % h2.call("weak"))
	for who in res:
		for c in res[who]: ok(c.h3 > 0.0, "%s, seed %d is stuck in stage %d after %.0f h with $%d" % [who, c.seed, c.stage, c.hours, c.cash])
		ok(res[who].filter(func(c): return c.h4 > 0.0).size() >= res[who].size() * (1.0 if who != "weak" else 0.8), "%s: only %d of %d reach stage 4" % [who, res[who].filter(func(c): return c.h4 > 0.0).size(), res[who].size()])
	_strategies(mini(seeds, 8)); _rescue(mini(seeds, 20))
	return f

func ok(c: bool, text: String) -> void:
	if not c: f.append(text)

func _mid(l: Array, k: String) -> float:
	var v := l.map(func(c): return c[k] if c[k] > 0.0 else 999.0); v.sort(); return v[v.size() / 2]

func _range(l: Array, k: String) -> String:
	var v := l.map(func(c): return c[k]).filter(func(x): return x > 0.0); v.sort()
	return "-" if v.is_empty() else "%.1f (%.1f..%.1f)" % [v[v.size() / 2], v[0], v[-1]]

func _print(who: String, l: Array) -> void:
	print("  %-8s hours to stage 2: %s, 3: %s, 4: %s, everything built: %s" % [who, _range(l, "h2"), _range(l, "h3"), _range(l, "h4"), _range(l, "hall")])
	print("           days  to stage 2: %s, 3: %s, 4: %s | careers with a loan %d of %d, loans each %.1f, conditions %d, overdrawn days %.1f, accidents %.1f" % [_range(l, "d2"), _range(l, "d3"), _range(l, "d4"), l.filter(func(c): return c.loans > 0).size(), l.size(), _avg(l, "loans"), l.filter(func(c): return c.conditions > 0).size(), _avg(l, "red"), _avg(l, "accidents")])
	var line := "           result of a day by stage:"
	for st in range(1, 5): line += "  %d: $%d" % [st, roundi(_avg(l, "earn%d" % st))]
	print(line, " | mean quality %.0f%%" % _avg(l, "quality"))
	var m := "           cash after shift"
	for d in [5, 10, 20, 30, 45, 60, 80]: m += "  %d: $%d" % [d, roundi(_avg(l, "c%d" % d))]
	print(m)

func _avg(l: Array, k: String) -> float:
	var t := 0.0; var n := 0
	for c in l:
		if c.has(k): t += c[k]; n += 1
	return t / maxi(n, 1)

# ------------------------------------------------------------------ one career
## opts: days, loans (true), plan "steady" | "away" (hardly ever at the tower) | "office" (contracts and rent first, plays like the given player only every fourth day), never_learns
func career(who: String, sd: int, opts := {}) -> Dictionary:
	var c: Node = Company.new(); c.autosave = false; c.new_game(3, {"seed": sd * 31, "guide": opts.get("guide", true)})
	if opts.has("setup"): opts.setup.call(c)
	var out := {"seed": sd, "h2": 0.0, "h3": 0.0, "h4": 0.0, "hall": 0.0, "d2": 0.0, "d3": 0.0, "d4": 0.0, "conditions": 0, "red": 0}
	var earn := {1: [], 2: [], 3: [], 4: []}; var q := []
	for i in opts.get("days", 130):
		_manage(c, opts)
		var stage: int = c.s.stage; var plan: String = opts.get("plan", "steady"); var r: Dictionary
		if (plan == "away" or plan == "office" and i % 4 != 0) and not c.s.guide.on: r = c.pass_day()
		else:
			var cfg: Dictionary = c.begin_shift()
			r = c.apply_report(Sample.make(cfg, who, c.rng("player", c.s.day), -1 if opts.get("never_learns", false) else c.s.stats.shifts)); q.append(r.percent)
		earn[stage].append(r.earned); out.red += int(c.s.cash < 0); out["c%d" % (i + 1)] = c.s.cash
		if r.stage_reached > 0: out["h%d" % r.stage_reached] = c.s.stats.minutes / 60.0; out["d%d" % r.stage_reached] = float(i + 1)
		if out.hall == 0.0 and c.s.projects_done.size() == c.growth.Projects.P.size(): out.hall = c.s.stats.minutes / 60.0
		if not c.s.bank.condition.is_empty() and int(c.s.bank.condition.since) == c.s.day - 1: out.conditions += 1
		if opts.has("stop") and opts.stop.call(c): out.stopped = i + 1; break
		if out.hall > 0.0: break
	for st in earn:
		if not earn[st].is_empty(): out["earn%d" % st] = earn[st].reduce(func(a, b): return a + b, 0) / float(earn[st].size())
	out.merge({"stage": c.s.stage, "cash": c.s.cash, "loans": c.s.stats.loans, "hours": c.s.stats.minutes / 60.0, "accidents": c.s.stats.accidents, "quality": q.reduce(func(a, b): return a + b, 0.0) / maxf(q.size(), 1.0), "reputation": c.s.reputation, "projects": c.s.projects_done.size()})
	c.free(); return out

## The decisions of an ordinary owner, about a minute of clicking a day.
func _manage(c: Node, opts: Dictionary) -> void:
	var s: Dictionary = c.s
	if not s.bank.condition.is_empty() and s.bank.condition.chosen == "": c.bank.answer_condition("flights")
	for p in s.staff.duplicate():
		if not p.wish.is_empty(): c.people.answer_wish(p.id, true)
		if c.people.can_promote(p) == "": c.people.promote(p.id)
	if s.guide.on: return
	for k in c.equipment.owned():
		if s.equipment[k].condition < 58.0 and s.cash > c.equipment.service_price(k) * 1.5: c.equipment.service(k)
		if c.equipment.behind(k) >= 2 and s.cash > c.equipment.update_price(k) * 3: c.equipment.update(k)
	for o in s.offers.duplicate(): c.contracts.answer(o.id, "accept")
	# ---- one person for each desk that is not the owner's, and one or two to take turns
	var desks: Array = c.growth.desks(); var want: int = mini([0, 0, 1, 3, 5][desks.size()], c.people.max_people())
	for d in desks:
		if d == s.player_desk or s.staff.any(func(p): return p.ratings.has(d)): continue
		var fit: Array = s.pool.filter(func(p): return p.ratings.has(d)); fit.sort_custom(func(a, b): return a.skills[d] > b.skills[d])
		if s.staff.size() < want and not fit.is_empty() and (s.cash > c.people.hire_cost(fit[0]) * 3 or s.cash < 0): c.people.hire(fit[0].id)
		elif not s.staff.is_empty() and not s.staff.any(func(p): return not p.training.is_empty()):
			var best: Array = s.staff.duplicate(); best.sort_custom(func(a, b): return a.skills[d] > b.skills[d]); c.people.train(best[0].id, d)
	if s.staff.size() < want and not s.pool.is_empty():
		var all: Array = s.pool.duplicate(); all.sort_custom(func(a, b): return a.ratings.size() > b.ratings.size())
		if s.cash > c.people.hire_cost(all[0]) * 4: c.people.hire(all[0].id)
	c.people.auto_roster()
	for ch in c.calendar.challenges():
		for p in ch.prepare:
			if not p.done and p.price < s.cash * 0.12 and p.id != "space": c.calendar.prepare(ch.day, p.id)
	# ---- what to build: the next step towards the goal, small useful things when they are cheap
	var reserve: float = (c.growth.upkeep() + c.equipment.upkeep() + c.people.wages() + c.bank.daily_total()) * 1.5
	var list := []; var goal: Dictionary = Goals.GOALS.get(s.stage + 1, {})
	for k in goal.get("equipment", {}):
		if s.equipment[k].model < goal.equipment[k]: list.append(["e", k, s.equipment[k].model + 1])
	for p in goal.get("projects", []): list.append(["p", p])
	for p in c.growth.Projects.P:
		if c.growth.Projects.P[p].stage <= s.stage and not goal.get("projects", []).has(p): list.append(["p", p])
	var todo := []
	for x in list:
		if x[0] == "p" and not c.growth.has(x[1]) and c.growth.active(x[1]).is_empty() and c.growth.blockers(x[1]).is_empty(): todo.append([c.growth.price(x[1]), x])
		elif x[0] == "e" and c.equipment.blockers(x[1], x[2]).is_empty(): todo.append([c.equipment.price(x[1], x[2]), x])
	todo.sort_custom(func(a, b): return a[0] < b[0])
	for t in todo:
		var x: Array = t[1]
		if opts.get("loans", true) and s.cash - t[0] < reserve and s.loans.is_empty() and s.stats.shifts >= 4 and t[0] > s.cash * 0.8:
			var of: Array = c.bank.offers(roundi(t[0] + reserve)).filter(func(o): return o.affordable and o.amount >= t[0] + reserve - s.cash)
			if not of.is_empty(): c.bank.borrow(of[-1].amount, of[-1].days)
		if s.cash - t[0] < reserve: break
		if x[0] == "p": c.growth.start(x[1])
		else: c.equipment.buy(x[1], x[2])
	# ---- the shift with the most promised flights
	var bs := -1.0; var pick := "morning"
	for sl in c.calendar.slots():
		var v: float = sl.contracts.size() * 4.0 + sl.rate * 0.2
		if v > bs: bs = v; pick = sl.id
	c.calendar.set_option("slot", pick)
	var last: Array = s.history.filter(func(h): return h.worked).slice(-3)
	c.calendar.set_option("workload", "calm" if last.size() >= 2 and last.reduce(func(a, h): return a + h.percent, 0.0) < 66.0 * last.size() else "normal")

# ------------------------------------------------------------------ other ways to play
func _strategies(seeds: int) -> void:
	var rows := {"average": {}, "stays away": {"plan": "away"}, "office first": {"plan": "office"}, "watches the staff": {"who": "watcher"}, "does nothing": {"who": "idle"}, "no loans": {"loans": false}}
	var v := {}
	for k in rows:
		var l := []
		for sd in seeds: l.append(career(rows[k].get("who", "average"), sd + 100, rows[k].merged({"days": 60})))
		v[k] = l; print("  60 days, %-18s stage %.1f, buildings %.1f, cash $%d, reputation %.0f, %.0f h played" % [k, _avg(l, "stage"), _avg(l, "projects"), roundi(_avg(l, "cash")), _avg(l, "reputation"), _avg(l, "hours")])
	for k in ["stays away", "office first", "watches the staff", "does nothing"]:
		ok(_avg(v[k], "projects") < _avg(v.average, "projects") * 0.75, "'%s' builds nearly as much as controlling every day" % k)
	ok(_avg(v["stays away"], "stage") < 1.6 and _avg(v["does nothing"], "stage") < 1.6, "the airport grows without a controller")

## The worst that can happen at every stage: overdraft used up, the bank unpaid, nobody left, everything worn out. Then an average player works.
func _rescue(seeds: int) -> void:
	for st in range(1, 5):
		for who in ["average", "weak"]:
			var need := []; var stuck := 0
			for sd in seeds:
				var r := career(who, sd + 200, {"guide": false, "days": 90, "loans": false, "never_learns": true, "setup": _ruin.bind(st), "stop": func(c): return c.s.cash > 0 and c.s.loans.is_empty() or c.s.cash > c.bank.debt() + c.bank.overdraft_limit() * 0.2})
				if r.has("stopped"): need.append(r.stopped)
				else: stuck += 1
			need.sort(); print("  ruined at stage %d, %-7s player: out of debt after %s shifts (worst %s), never: %d of %d" % [st, who, str(need[need.size() / 2]) if not need.is_empty() else "-", str(need[-1]) if not need.is_empty() else "-", stuck, seeds])
			ok(stuck == 0, "stage %d: %d of %d ruined airports are not saved by a %s player" % [st, stuck, seeds, who])

func _ruin(c: Node, st: int) -> void:
	c.s.day = 30; c.s.stats.shifts = 30
	for id in c.growth.Projects.P:
		if c.growth.Projects.P[id].stage < st: c.growth.finish(id)
	c.s.stage = st; c.s.reputation = 12.0; c.s.cash = 0; c.s.bank.missed_ever = 5
	for k in c.equipment.owned(): c.s.equipment[k].condition = 6.0
	c.s.loans.append({"id": c.new_id(), "amount": c.stage_data().max_debt, "left": float(c.stage_data().max_debt), "rate": 0.009, "daily": c.bank.annuity(c.stage_data().max_debt, 0.009, 20), "days": 20, "days_left": 20, "purpose": "", "missed": 2, "start_day": 10, "soft": 0.0}); c.s.bank.missed = 2
	c.s.cash = -c.bank.overdraft_limit()
