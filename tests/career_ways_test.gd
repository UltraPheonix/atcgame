extends RefCounted
## Career: other ways to play than controlling every day must not win, and a ruined airport can always be saved by working.
## Uses the careers of career_balance_test.gd.    environment CAREER_SEEDS=4 for a quick look

const Balance := preload("res://tests/career_balance_test.gd")
var b := Balance.new()
var f := []

func run() -> Array:
	var seeds := int(OS.get_environment("CAREER_SEEDS")) if OS.has_environment("CAREER_SEEDS") else 20
	_strategies(mini(seeds, 8)); _rescue(seeds)
	return f

func ok(c: bool, text: String) -> void:
	if not c: f.append(text)

# ------------------------------------------------------------------ other ways to play
func _strategies(seeds: int) -> void:
	var rows := {"average": {}, "stays away": {"plan": "away"}, "office first": {"plan": "office"}, "watches the staff": {"who": "watcher"}, "does nothing": {"who": "idle"}, "no loans": {"loans": false}, "largest loans": {"loans": "max"}, "every contract": {"hoard": true}, "loans, stays away": {"plan": "away", "loans": "max", "hoard": true}}
	var v := {}
	for k in rows:
		var l := []
		for sd in seeds: l.append(b.career(rows[k].get("who", "average"), sd + 100, rows[k].merged({"days": 60})))
		v[k] = l; print("  60 days, %-18s stage %.1f, buildings %.1f, cash $%d, reputation %.0f, %.0f h played" % [k, b._avg(l, "stage"), b._avg(l, "projects"), roundi(b._avg(l, "cash")), b._avg(l, "reputation"), b._avg(l, "hours")])
	for k in ["stays away", "office first", "watches the staff", "does nothing", "loans, stays away"]:
		ok(b._avg(v[k], "projects") < b._avg(v.average, "projects") * 0.75, "'%s' builds nearly as much as controlling every day" % k)
	for k in ["largest loans", "every contract"]: ok(b._avg(v[k], "projects") < b._avg(v.average, "projects") * 1.25, "'%s' beats good control" % k)
	ok(b._avg(v["stays away"], "stage") < 1.6 and b._avg(v["does nothing"], "stage") < 1.6 and b._avg(v["loans, stays away"], "stage") < 1.6, "the airport grows without a controller")

## Out of trouble: no debt left and at most a fifth of the overdraft in use, or more cash than debt.
## The worst that can happen at every stage: overdraft used up, the bank unpaid, nobody left, everything worn out. Then an average player works.
func _rescue(seeds: int) -> void:
	for st in range(1, 5):
		for who in ["average", "weak"]:
			var need := []; var stuck := 0
			for sd in seeds:
				var r := b.career(who, sd + 200, {"guide": false, "days": 90, "loans": false, "never_learns": true, "setup": _ruin.bind(st), "stop": func(c): return c.s.loans.is_empty() and c.s.cash > -0.2 * c.bank.overdraft_limit() or c.s.cash > c.bank.debt()})
				if r.has("stopped"): need.append(r.stopped)
				else: stuck += 1
			need.sort(); print("  ruined at stage %d, %-7s player: out of trouble after %s shifts (worst %s), never: %d of %d" % [st, who, str(need[need.size() / 2]) if not need.is_empty() else "-", str(need[-1]) if not need.is_empty() else "-", stuck, seeds])
			ok(stuck == 0, "stage %d: %d of %d ruined airports are not saved by a %s player" % [st, stuck, seeds, who])

func _ruin(c: Node, st: int) -> void:
	c.s.day = 30; c.s.stats.shifts = 30
	for id in c.growth.Projects.P:
		if c.growth.Projects.P[id].stage < st: c.growth.finish(id)
	c.s.stage = st; c.s.reputation = 12.0; c.s.cash = 0; c.s.bank.missed_ever = 5
	for k in c.equipment.owned(): c.s.equipment[k].condition = 6.0
	c.s.loans.append({"id": c.new_id(), "amount": c.stage_data().max_debt, "left": float(c.stage_data().max_debt), "rate": 0.009, "daily": c.bank.annuity(c.stage_data().max_debt, 0.009, 20), "days": 20, "days_left": 20, "purpose": "", "missed": 2, "start_day": 10, "soft": 0.0}); c.s.bank.missed = 2
	c.s.cash = -c.bank.overdraft_limit()
