extends "res://tests/career_core_test.gd"
## Career: what a clever, careless or unlucky owner could do to it, and files damaged anywhere inside. Every part stands for a mistake that was once in there.
## The last two parts are random but always the same: owners who press everything in any order, and one wrong value anywhere in a save file.

const Save := preload("res://career/save_file.gd")

func run() -> Array:
	var l := [_short_shift, _quiet_day, _crowded_plan, _floor, _suppliers, _wishes, _strike, _visitors, _special_days, _after_effects, _software, _choices, _words, _new_career, _files, _random_owner, _damaged_values]
	for t in l: t.call()
	if parts != l.size(): f.append("only %d of %d parts ran to the end (script error above)" % [parts, l.size()])
	return f

func sign_all(c: Node, flying_only := false) -> void:
	for k in c.contracts.T:
		var t: Dictionary = c.contracts.T[k]
		if t.kind == "supplier" or t.get("bank", false) or c.s.stage < t.stage or not c.growth.has_all(t.needs) or flying_only and not t.kind in ["airline", "cargo"]: continue
		c.contracts.answer(c.contracts.add_offer(k).id, "accept")

func report(c: Node, who: String, change := {}) -> Dictionary:
	var r := Sample.make(c.begin_shift(), who, c.rng("test", c.s.day), 30); r.merge(change, true); return c.apply_report(r)

func sum(r: Dictionary, kinds: Array) -> int:
	var t := 0
	for k in kinds: t += int(r.money.by_kind.get(k, 0))
	return t

# ------------------------------------------------------------------ exploits
## Sitting down for two minutes must not earn what a whole shift earns.
func _short_shift() -> void:
	for st in range(1, 5):
		var got := []
		for minutes in [2.0, 25.0]:
			var c := at_stage(st, 60000); sign_all(c); c.calendar.announce("vip", c.s.day)
			var ch := {"minutes": minutes}
			if minutes < 5.0: ch.movement_log = [Settle.movement("N1", "", "C172", true, 0.0, 0, 60.0, "")]; ch.handled = 1; ch.points = 10
			var before: int = c.s.stats.shifts; var r := report(c, "strong", ch); got.append([sum(r, ["contract", "rent", "fuel"]), c.s.reputation - r.rep_before, c.s.stats.shifts - before, r.challenge.good]); c.free()
		ok(got[0][0] <= got[1][0] * 0.3, "stage %d: two minutes earn $%d from contracts, a whole shift $%d" % [st, got[0][0], got[1][0]])
		ok(got[0][1] < got[1][1] * 0.35 and got[0][2] == 0 and got[1][2] == 1 and not got[0][3], "stage %d: two minutes count as a shift: %s" % [st, got])
	# the short days of the guided start are whole shifts
	var g := co({"guide": true}); report(g, "average", {"minutes": 15.0}); ok(g.s.stats.shifts == 1, "a guided day of 15 minutes does not count"); g.free(); parts += 1

## Not a single aircraft: nobody's fault. The region pays, contracts are not held against the player.
func _quiet_day() -> void:
	var c := at_stage(2, 3000); c.contracts.answer(c.contracts.add_offer("bellwether").id, "accept"); var rep: float = c.s.reputation
	var r := report(c, "strong", {"movement_log": [], "handled": 0, "counts": {}, "points": 0, "percent": 100.0, "staffed": {"TWR": 1500.0}})
	ok(sum(r, ["service"]) >= c.stage_data().service and c.s.reputation >= rep - 0.05, "a day without traffic: service %d, reputation %+.1f" % [sum(r, ["service"]), c.s.reputation - rep])
	ok(sum(r, ["penalty"]) == 0 and c.s.contracts[0].all == 0 and c.s.contracts[0].below == 0, "a contract is broken by flights that never came"); c.free(); parts += 1

## Contracts promise no more flights than a shift has room for, and every flight fits the airport.
func _crowded_plan() -> void:
	for st in [2, 3, 4]:
		var c := at_stage(st); sign_all(c, true)
		for slot in c.calendar.SLOTS:
			c.calendar.set_option("slot", slot.id); var cfg: Dictionary = c.shift_config()
			ok(cfg.contract_flights.size() <= cfg.expected, "stage %d, %s: %d promised flights, %d expected" % [st, slot.id, cfg.contract_flights.size(), cfg.expected])
			ok(cfg.contract_flights.all(func(x): return cfg.types.has(x.type) and x.at_s <= cfg.minutes * 60.0), "stage %d: a promised flight that cannot come" % st)
		c.free()
	var g := co({"guide": true}); g.s.day = 2; var k: Dictionary = g.shift_config(); ok(k.arrival_share == 1.0 and k.expected == g.growth.stands().size(), "landings only: %d expected for %d stands" % [k.expected, g.growth.stands().size()]); g.free()
	parts += 1

## Fines, penalties and accidents never push the account below what the bank covers.
func _floor() -> void:
	for st in range(1, 5):
		var c := at_stage(st, 0); sign_all(c); var floor_: int = -c.bank.overdraft_limit(); c.s.cash = floor_ + 50
		for i in 10:
			c.calendar.announce("inspection", c.s.day)
			if i % 2 == 0: c.pass_day()
			else: report(c, "idle", {"percent": 0.0, "counts": {"crashes": 1, "losses": 3, "incursions": 3, "unanswered": 30}})
			ok(c.s.cash >= floor_, "stage %d: the account is at $%d, the bank covers $%d" % [st, c.s.cash, -floor_])
		c.free()
	parts += 1

## A supplier for one cheap service and then goodbye costs more than the service without one.
func _suppliers() -> void:
	for st in [2, 3, 4]:
		var bill := []
		for trick in [false, true]:
			var c := at_stage(st); var cash: int = c.s.cash
			for k in c.equipment.owned(): c.s.equipment[k].condition = 50.0
			var ids := []
			if trick:
				for x in c.contracts.suppliers(): ok(c.contracts.sign_supplier(x.key).text.contains("today"), "a supplier works from today"); ids.append(c.s.contracts[-1].id)
			for k in c.equipment.owned(): c.equipment.service(k)
			for id in ids: ok(c.contracts.end(id).ok, "ending a supplier")
			for x in c.contracts.suppliers(): ok(not trick, "%s signs again on the same day" % x.party)
			bill.append(cash - c.s.cash); c.free()
		ok(bill[1] >= bill[0], "stage %d: servicing costs $%d, with suppliers for a minute $%d" % [st, bill[0], bill[1]])
	var c := at_stage(2, 5); var s: Array = c.contracts.suppliers(); ok(not s.is_empty() and not c.contracts.sign_supplier(s[0].key).ok, "a supplier works without money"); c.free(); parts += 1

# ------------------------------------------------------------------ people
func _wishes() -> void:
	var c := at_stage(3); c.people.hire(c.s.pool[0].id); var p: Dictionary = c.s.staff[0]; p.shifts = 14; p.morale = 60.0; p.training = {"desk": "TWR", "days_left": 40}; var wage: int = c.people.wage(p); var asked := 0
	for i in 12:
		c.pass_day()
		if not p.wish.is_empty(): asked += int(p.wish.kind == "raise"); c.people.answer_wish(p.id, true)
	ok(asked == 0 and c.people.wage(p) == wage, "%d raises for somebody who did not work, $%d -> $%d" % [asked, wage, c.people.wage(p)])
	p.training = {}; p.ratings = ["DEL", "GND", "TWR"]; p.shifts = 13; asked = 0
	for i in 3:
		p.tired = 0.0; c.people.auto_roster(); report(c, "average")
		if not p.wish.is_empty() and p.wish.kind == "raise": asked += 1; c.people.answer_wish(p.id, false)
	ok(asked == 1 and p.refused == 1, "after 14 shifts: asked %d times, %d refused" % [asked, p.refused])
	c.s.cash = 0; ok(not c.people.dismiss(p.id).text.contains("two days"), "two days' pay from an empty account"); c.free(); parts += 1

## Strikes happen when raises are refused, not to an owner who says yes. Nobody works, nobody is paid, and both answers help.
func _strike() -> void:
	var c := at_stage(3)
	while c.s.staff.size() < 4: c.people.hire(c.s.pool[0].id)
	for p in c.s.staff: p.ratings = ["DEL", "GND", "TWR"]; p.skills = {"DEL": 80.0, "GND": 80.0, "TWR": 80.0, "APP": 0.0}; p.morale = 85.0
	ok(not c.calendar.can_happen("strike", c.s.day + 2), "content staff strike"); c.s.staff[0].refused = 1; c.s.staff[1].refused = 1; ok(c.calendar.can_happen("strike", c.s.day + 2), "two raises refused and nobody minds")
	c.contracts.answer(c.contracts.add_offer("bellwether").id, "accept"); c.calendar.announce("strike", c.s.day); c.people.auto_roster(); var tired: float = c.s.staff[0].tired
	var r: Dictionary = c.pass_day(); ok(r.movements == 0 and r.summary.contains("strike") and sum(r, ["wages"]) == 0, "strike: %s, wages %d" % [r.summary, sum(r, ["wages"])]); ok(c.s.staff[0].tired <= tired and c.s.staff.all(func(p): return p.refused == 0), "after the strike")
	c.calendar.announce("strike", c.s.day); ok(c.calendar.prepare(c.s.day, "temps").ok, "agency"); r = c.pass_day(); ok(r.movements > 0, "the agency was paid and the airfield stayed closed")
	c.calendar.announce("strike", c.s.day); ok(c.calendar.prepare(c.s.day, "raise").ok and not c.calendar.on_strike(), "a raise ends it"); c.people.auto_roster(); r = report(c, "average"); ok(r.has("challenge") and sum(r, ["wages"]) < 0, "a day after an agreement"); c.free(); parts += 1

# ------------------------------------------------------------------ challenges
## Visitors come whether the player is there or not, and yesterday cannot be prepared for.
func _visitors() -> void:
	for id in ["inspection", "vip"]:
		var c := at_stage(2, 9000); c.calendar.announce(id, c.s.day); var day: int = c.s.day; var r: Dictionary = c.pass_day()
		ok(r.has("challenge") and not r.challenge.good and r.rep_after < r.rep_before - 1.0, "%s avoided by staying away" % id)
		var cash: int = c.s.cash; ok(not c.calendar.prepare(day, c.calendar.C.C[id].prepare[0].id).ok and c.s.cash == cash, "%s: paid for a day that is over" % id)
		c.calendar.announce(id, c.s.day); c.begin_shift(); ok(not c.calendar.prepare(c.s.day, c.calendar.C.C[id].prepare[0].id).ok, "%s: prepared during the shift" % id); c.free()
	parts += 1

## Planned events can happen with the aircraft that come, and a warning is heard after the start.
func _special_days() -> void:
	for sd in 25:
		var c := co({"seed": sd}); c.s.day = 40; c.calendar.announce("drill", 40)
		for e in c.shift_config().scheduled_events: ok(e.kind in ["medical", "fuel", "radio"], "seed %d: '%s' needs an airliner, and none comes here" % [sd, e.kind])
		c.free(); c = at_stage(3); c.s.seed = sd; c.calendar.set_option("minutes", 20); c.calendar.announce("wind_shift", c.s.day); c.calendar.prepare(c.s.day, "wind_brief"); var k: Dictionary = c.shift_config()
		ok(k.wind_shift_at_s - k.wind_shift_warning_s >= 0.0 and k.wind_shift_at_s < k.minutes * 60.0, "seed %d: warning %d s before a change at %d s" % [sd, int(k.wind_shift_warning_s), int(k.wind_shift_at_s)]); c.free()
	var h := at_stage(2); h.calendar.announce("bulletin", h.s.day); ok(not report(h, "strong").challenge.good, "the known fault was not repaired and the report says it was"); h.free()
	var w := co()
	for d in range(4, 400):
		w.s.day = d
		if w.calendar.weather() in ["rain", "storm"]: ok(w.calendar.temperature() >= 1.0, "day %d: rain at %d C" % [d, int(w.calendar.temperature())])
	w.free(); parts += 1

## Heat, storms and rushes are felt in the evening as well, and cleaned lamps stay clean when something else breaks.
func _after_effects() -> void:
	var worn := {}; var tired := {}
	for id in ["", "heat", "rush"]:
		var c := at_stage(3); var p: Dictionary = c.s.pool[0]; c.people.hire(p.id); p.traits = []; p.ratings = ["DEL", "GND"]; p.tired = 0.0; c.people.auto_roster()
		c.s.stats.shifts = 9; if id != "": c.calendar.announce(id, c.s.day)
		var cond: float = c.s.equipment.display.condition; report(c, "average"); worn[id] = cond - c.s.equipment.display.condition; tired[id] = p.tired; c.free()
	ok(worn.heat > worn[""] * 1.1, "36 C wear the display by %.2f, an ordinary day %.2f" % [worn.heat, worn[""]]); ok(tired.rush > tired[""] + 3.0, "a rush tires staff by %.0f, an ordinary day %.0f" % [tired.rush, tired[""]])
	var c := at_stage(2); c.s.equipment.lights.condition = 30.0; c.calendar.announce("fog", c.s.day); c.calendar.prepare(c.s.day, "lamps"); c.begin_shift(); ok(c.effects.lights_out == 0.0, "lamps cleaned")
	c._faults = [{"f": c.equipment.make_fault("phones", c.Models.FAULTS.phones[0], 1.0, c.rng("x", 1)), "state": 0}]; c.update_shift(2.0); ok(c.effects.lights_out == 0.0 and not c.effects.faults.is_empty(), "the lamps are dirty again because the telephone broke"); c.free(); parts += 1

# ------------------------------------------------------------------ odd values
func _software() -> void:
	for d in [2, 30, 90]:
		var c := at_stage(4); c.s.day = d
		for k in c.equipment.owned():
			for i in 4:
				if not c.equipment.sell(k).ok: break
				ok(c.s.equipment[k].software >= 0 and not c.equipment.version_text(k).contains("-"), "day %d: %s sold, software %s" % [d, k, c.equipment.version_text(k)])
		c.free()
	parts += 1

func _choices() -> void:
	var c := at_stage(2)
	for x in [["minutes", 1], ["minutes", 100000], ["minutes", "x"], ["minutes", {}], ["slot", "teatime"], ["slot", 3], ["slot", "night"], ["workload", "none"], ["workload", null], ["colour", 1]]:
		ok(not c.calendar.set_option(x[0], x[1]).ok, "accepted: %s" % [x])
	ok(c.calendar.set_option("minutes", 30).ok and c.calendar.set_option("workload", "busy").ok and c.calendar.set_option("slot", "midday").ok and c.shift_config().minutes == 30.0 and c.plan().slots.any(func(q): return q.chosen and q.id == "midday"), "proper choices"); c.free(); parts += 1

func _words() -> void:
	ok(Ledger.count(1, "flight") == "1 flight" and Ledger.count(0, "flight") == "0 flights" and Ledger.inside("LED lights") == "LED lights" and Ledger.inside("Desk radio") == "desk radio", "word helpers")
	var c := at_stage(2, 100000); c.s.bank.condition = {"since": 1, "left": 1, "chosen": "flights", "options": [{"id": "flights", "name": "x", "text": "y"}], "letter": "z"}
	ok(c.bank.borrow(1000, 10).text.contains("one more payment has") and c.bank.blocks_buying().contains("one more payment has"), "one payment: %s" % c.bank.blocks_buying()); c.s.bank.condition = {}
	c.growth.finish("fuel_farm"); var r := report(c, "strong", {"movement_log": [Settle.movement("N1", "", "C172", false, 0.0, 0, 9.0, "")], "handled": 1}); ok(r.money.lines.any(func(x): return x.text == "Fuel for 1 departure"), "one departure")
	c.s.trust_days = 1; ok(str(c.shift_config().briefing).contains("one more day."), "one more day"); c.s.trust_days = 0
	for m in range(1, 4): c.s.equipment.generator.model = m; c.s.equipment.generator.condition = 100.0; var t: String = c.equipment.power_fault(60.0, true).text; ok(not t.contains(" 0 ") and not t.contains(" 1 seconds"), t)
	c.s.cash = -300; ok(not c.growth.start("ground_desk").text.contains("-$") and not c.equipment.buy("radio", 3).text.contains("-$"), "you have -$300"); c.free()
	# a contract that this airport has outgrown ends without a promise to go on
	c = at_stage(3); for k in c.contracts.T:
		var q: Dictionary = c.contracts.T[k]
		if q.until >= 3 or q.stage > 3 or q.kind == "supplier" or q.get("bank", false): continue
		var o: Dictionary = c.contracts.add_offer(k); c.contracts.answer(o.id, "accept"); o.days_left = 1; o.on_time = 0.0
		for n in report(c, "strong").contracts:
			if n.party == q.party: ok(not n.text.contains("go on") or c.s.offers.any(func(x): return x.key == k), "%s wants to go on and offers nothing" % n.party)
	c.free(); parts += 1

# ------------------------------------------------------------------ careers and files
func _new_career() -> void:
	var c := at_stage(2); ok(not c.new_game(7).ok and not c.new_game(0).ok and c.s.stage == 2, "a career outside the three slots")
	c.begin_shift(); c.rec.moves.append({"x": 1}); c.new_game(3, {"seed": 4, "guide": false, "name": "  "}); ok(not c.rec.on and c.rec.moves.is_empty() and c._events.is_empty() and c.s.name != "" and c.s.name != "  ", "the shift of the old career goes on in the new one")
	var other: Dictionary = c.s.duplicate(true); c.begin_shift(); c.use_state(other); ok(not c.rec.on and c._faults.is_empty(), "opening a file during a shift"); c.free(); parts += 1

func _files() -> void:
	var dir := "user://career_attack"; DirAccess.make_dir_recursive_absolute(dir)
	for x in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir + "/" + x)
	var c := at_stage(2, 30000); c.save_dir = dir; c.slot = 1; var p := Save.path(dir, 1)
	c.growth.start("waiting_room"); c.growth.start("runway_long"); c.pass_day(); ok(c.save().ok and c.save().ok, "two saves in a row"); var b := co(); b.save_dir = dir; ok(b.load_game(1).ok and str(b.s.projects_active) == str(c.s.projects_active) and b.s.projects_active.size() > 0, "a building site after loading"); var left: int = b.s.projects_active[0].days_left
	for i in left: b.pass_day()
	ok(b.s.projects_active.all(func(x): return x.days_left > 0) and b.s.projects_done.size() > c.s.projects_done.size(), "the building is finished after loading")
	# the file is damaged, then saved over: the good copy from before has to survive that
	var h := FileAccess.open(p, FileAccess.WRITE); h.store_string("{\"ver"); h.close(); c.s.cash = 777; ok(c.save().ok and Save._parse(p + ".bak").get("state", {}).get("cash", 0) != 0 and Save._parse(p).state.cash == 777, "the good copy was replaced by a damaged one")
	# a value that cannot be written as JSON: refused, and the last save stays
	c.s.reputation = NAN; var bad: Dictionary = c.save(); c.s.reputation = 40.0; var again := co(); again.save_dir = dir; ok(again.load_game(1).ok and (not bad.ok or again.s.reputation >= 0.0), "a file that cannot be opened again was accepted")
	h = FileAccess.open(p, FileAccess.WRITE); h.store_string(JSON.stringify({"version": "two", "state": {"stats": [], "day": {}, "cash": "x"}})); h.close(); ok(again.slots().size() == 3 and again.load_game(1).ok and not again.plan().is_empty(), "wrong kinds of values on the load screen")
	for x in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir + "/" + x)
	DirAccess.remove_absolute(dir); b.free(); c.free(); again.free(); parts += 1

# ------------------------------------------------------------------ at random
func _pick(a: Array, r: RandomNumberGenerator) -> Variant:
	return a[r.randi() % a.size()] if not a.is_empty() else null

func _sound(c: Node, what: String) -> void:
	var s: Dictionary = c.s; var used := []
	ok(s.cash >= -c.bank.overdraft_limit(), "%s: account $%d" % [what, s.cash]); ok(s.reputation >= 0.0 and s.reputation <= 100.0, "%s: reputation %s" % [what, s.reputation]); ok(s.staff.size() <= c.people.max_people(), "%s: %d employees" % [what, s.staff.size()])
	for k in s.equipment: ok(s.equipment[k].condition >= 0.0 and s.equipment[k].condition <= 100.0 and s.equipment[k].software >= 0, "%s: %s %s" % [what, k, s.equipment[k]])
	for l in s.loans: ok(l.left >= 0.0 and l.left < 2e6 and l.daily >= 1, "%s: loan %s" % [what, l])
	for d in s.roster:
		if int(s.roster[d]) == 0: continue
		ok(not used.has(int(s.roster[d])) and not c.people.find(int(s.roster[d])).is_empty(), "%s: the roster %s" % [what, s.roster]); used.append(int(s.roster[d]))

func _random_owner() -> void:
	var desks := ["DEL", "GND", "TWR", "APP"]
	for sd in 16:
		var r := RandomNumberGenerator.new(); r.seed = sd; var c := at_stage(1 + sd % 4, r.randi_range(-1000, 90000)); c.s.seed = sd
		for day in 12:
			var what := "owner %d, day %d" % [sd, c.s.day]
			for i in r.randi_range(0, 14):
				var who: int = _pick(c.s.staff, r).id if not c.s.staff.is_empty() else 0; var kind: String = _pick(c.Models.KINDS, r); var id: int = _pick(c.s.contracts, r).id if not c.s.contracts.is_empty() else 0
				match r.randi() % 18:
					0: c.growth.start(_pick(c.growth.Projects.P.keys(), r))
					1: c.equipment.buy(kind, r.randi_range(0, 5))
					2: c.equipment.sell(kind)
					3: c.equipment.service(kind)
					4: c.equipment.update(kind)
					5: c.bank.borrow(r.randi_range(-100, 60000), r.randi_range(-3, 50))
					6: c.bank.repay(_pick(c.s.loans, r).id if not c.s.loans.is_empty() else 5, r.randi_range(0, 3000))
					7, 8: c.people.hire(_pick(c.s.pool, r).id if not c.s.pool.is_empty() else 0)
					9: c.people.dismiss(who)
					10: c.people.train(who, _pick(desks, r))
					11: c.people.promote(who); c.people.answer_wish(who, r.randf() < 0.5)
					12: c.people.assign(_pick(desks, r), who); c.people.set_day_off(who, r.randf() < 0.4)
					13: c.people.take_desk(_pick(desks, r))
					14: c.contracts.answer(_pick(c.s.offers, r).id if not c.s.offers.is_empty() else 0, _pick(["accept", "ask_more", "promise_more", "decline", "?"], r))
					15: c.contracts.sign_supplier(_pick(c.contracts.T.keys(), r)); c.contracts.end(id)
					16: var ch: Array = c.calendar.challenges(); if not ch.is_empty(): c.calendar.prepare(ch[0].day, _pick(ch[0].prepare, r).id)
					17: c.calendar.set_option(_pick(["slot", "minutes", "workload"], r), _pick(["dawn", "night", 20, 30, "busy", 7, "x"], r))
				_sound(c, what)
			if not c.s.bank.condition.is_empty(): c.bank.answer_condition(_pick(["flights", "sell", "x"], r))
			c.advice(); c.plan()
			if r.randf() < 0.25: ok(c.pass_day().ok, what)
			else: ok(report(c, _pick(["weak", "average", "strong", "idle", "watcher"], r), {"minutes": r.randf_range(0.0, 25.0)} if r.randf() < 0.2 else {}).ok, what)
			_sound(c, what + ", evening")
		c.free()
	parts += 1

## One value somewhere inside replaced, taken away or made absurd: the career opens and can be played.
func _damaged_values() -> void:
	var a := at_stage(3, 90000)
	for i in 3: a.people.hire(a.s.pool[0].id)
	a.bank.borrow(20000, 20); a.contracts.answer(a.contracts.add_offer("bellwether").id, "accept"); a.contracts.add_offer("shops"); a.growth.start("gates_east"); a.calendar.announce("bulletin", a.s.day + 1); report(a, "average"); a.people.train(a.s.staff[0].id, "GND"); a.s.staff[1].wish = {"kind": "raise", "percent": 8}
	a.s.bank.condition = {"since": a.s.day, "left": 3, "chosen": "", "options": [{"id": "flights", "name": "x", "text": "y"}], "letter": "z"}
	var whole: Dictionary = JSON.parse_string(JSON.stringify(a.s)); a.free()
	for sd in 260:
		var r := RandomNumberGenerator.new(); r.seed = sd; var d := whole.duplicate(true); var at: Variant = d; var path := ""
		while true:
			var keys: Array = at.keys() if at is Dictionary else range(at.size())
			if keys.is_empty(): break
			var k = _pick(keys, r); path += "/%s" % str(k)
			if (at[k] is Dictionary or at[k] is Array) and r.randf() < 0.85: at = at[k]; continue
			var v = _pick([null, 0, -7, 1e18, "x", "", [], {}, true, [null], {"x": 1}, 3.7], r); path += " = %s" % str(v)
			if v == null and at is Dictionary: at.erase(k)
			else: at[k] = v
			break
		Save.summary_of(d); var c := co(); c.use_state(d); c.s.phase = "office"; c.advice(); c.plan(); c.growth.list(); c.equipment.list(); c.people.list(); c.people.applicants(); c.contracts.list(); c.contracts.open_offers()
		if not c.s.bank.condition.is_empty(): c.bank.answer_condition("flights")
		var q := report(c, "weak"); ok(q.get("ok", false) and q.has("next"), "%s: cannot be played" % path); c.free()
	parts += 1
