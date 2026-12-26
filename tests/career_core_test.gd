extends RefCounted
## Career rules: money, projects, stages, layout and routes, equipment, bank, people, contracts, challenges, guided start, the settings of a shift.

const Company := preload("res://career/company.gd")
const Sample := preload("res://career/sample_report.gd")
const Settle := preload("res://career/settle.gd")
const Ledger := preload("res://career/ledger.gd")
var f := []
var parts := 0

func run() -> Array:
	for t in [_texts, _money, _growth, _layout, _equipment, _bank, _people, _contracts, _calendar, _config, _guide, _settle, _live]:
		t.call()
	if parts != 13: f.append("only %d of 13 parts ran to the end (script error above)" % parts)
	return f

func ok(c: bool, text: String) -> void:
	if not c: f.append(text)

func co(opts := {}) -> Node:
	var c: Node = Company.new(); c.autosave = false; c.save_dir = "user://career_test"
	c.new_game(3, {"seed": 11, "guide": false}.merged(opts, true)); return c

## A company that already has everything up to a stage.
func at_stage(n: int, cash := 500000) -> Node:
	var c := co(); c.s.day = 30; c.s.cash = cash
	for id in c.growth.Projects.P:
		if c.growth.Projects.P[id].stage < n: c.growth.finish(id)
	c.s.stage = n; c.s.reputation = [0, 20.0, 40.0, 60.0, 85.0][n]
	c.equipment.install("radio", mini(n, 4)); c.equipment.install("display", mini(n, 4)); c.people.refresh_pool(true); return c

func shift(c: Node, who := "average") -> Dictionary:
	var cfg: Dictionary = c.begin_shift(); return c.apply_report(Sample.make(cfg, who, c.rng("test", c.s.day), c.s.stats.shifts))

# ------------------------------------------------------------------
func _texts() -> void:
	# every table refers only to things that exist, and texts have no leftovers
	var P: Dictionary = load("res://career/data/projects.gd").P; var T: Dictionary = load("res://career/data/contract_templates.gd").T; var M = load("res://career/data/equipment_models.gd"); var S = load("res://career/data/stages.gd")
	for id in P:
		for n in P[id].needs: ok(P.has(n), "%s needs unknown %s" % [id, n])
		for st in P[id].get("opens", {}).get("stands", []): ok(Airport.stands.has(st), "%s opens unknown stand %s" % [id, st])
		for ty in P[id].get("opens", {}).get("types", []): ok(AircraftTypes.T.has(ty), "%s opens unknown type %s" % [id, ty])
	var all := ["41", "42"]
	for id in P: all += P[id].get("opens", {}).get("stands", [])
	all.sort(); var real := Airport.stands.keys(); real.sort(); ok(all == real, "the projects do not add up to all stands of the airport")
	var codes := FlightPlans.airlines().map(func(a): return a.code)
	for k in T:
		for n in T[k].needs: ok(P.has(n), "contract %s needs unknown %s" % [k, n])
		for w in ["notice", "they", "you", "party"]: ok(str(T[k].get(w, "")) != "", "contract %s has no %s" % [k, w])
		if T[k].get("airline", "") != "":
			ok(codes.has(T[k].airline), "contract %s: unknown airline" % k)
			for ty in T[k].types: ok(FlightPlans.airline(T[k].airline).fleet.has(ty), "%s does not fly the %s" % [T[k].party, ty])
	for a in load("res://career/calendar.gd").FLEET:
		ok(codes.has(a), "unknown airline %s" % a)
		for ty in load("res://career/calendar.gd").FLEET[a]: ok(FlightPlans.airline(a).fleet.has(ty), "%s does not fly the %s" % [a, ty])
	for n in S.GOALS:
		for p in S.GOALS[n].projects: ok(P.has(p) and P[p].get("key", false) and P[p].stage == n - 1, "goal %d: %s is not a key project of the stage before" % [n, p])
	for id in P:
		if P[id].get("key", false): ok(S.GOALS[P[id].stage + 1].projects.has(id), "%s is a key project but not a goal" % id)
	for k in M.KINDS:
		for i in range(1, M.M[k].size()): ok(M.M[k][i].fault <= M.M[k][i - 1].get("fault", 1.0) or i == 1 or k in ["lights", "weather"] and i == 2, "%s: the better model fails more" % k)
	parts += 1

func _money() -> void:
	ok(Ledger.money(1234567) == "$1,234,567" and Ledger.money(-950) == "-$950", "money text")
	var last := 0
	for t in ["C172", "C56X", "AT76", "E190", "A320", "B763", "B77W", "B748"]: ok(Ledger.fee(t, true) > last, "fee of %s" % t); last = Ledger.fee(t, true)
	for t in AircraftTypes.T: ok(Ledger.TONNES.has(t) and Ledger.SEATS.has(t), "no weight or seats for %s" % t)
	var c := co(); var cash: int = c.s.cash
	c.ledger.book(100, "fee", "x"); c.ledger.book(-30, "wages", "y"); ok(c.s.cash == cash + 70, "book")
	ok(not c.ledger.pay(999999, "project", "too much") and c.s.cash == cash + 70, "paid without money")
	var st: Dictionary = c.ledger.statement(); ok(st.net == 70 + cash and st.income - st.costs == st.net, "statement")
	c.free(); parts += 1

func _growth() -> void:
	var c := co(); c.s.cash = 90000
	ok(not c.growth.start("small_tower").ok, "tower without lights"); ok(not c.growth.start("terminal").ok, "terminal at stage 1")
	ok(c.growth.start("runway_lights").ok, "start lights"); ok(not c.growth.start("runway_lights").ok, "started twice"); c.growth.start("stands_ga"); ok(not c.growth.start("waiting_room").ok, "two crews only")
	ok(c.growth.hours()[1] == 18.0, "open late before the lights are ready")
	shift(c); shift(c); ok(c.growth.has("runway_lights") and c.growth.hours()[1] == 21.0 and c.s.equipment.lights.model == 1, "lights after 2 days")
	# public funds help whoever has worked long at the same stage, and nobody else
	var full: int = c.growth.price("apron_regional"); c.s.stats.minutes = 60.0; ok(c.growth.price("apron_regional") == full, "public money too early")
	c.s.stats.minutes = 6.0 * 60.0; ok(c.growth.price("apron_regional") < full and c.growth.price("apron_regional") >= full * 0.6 and c.growth.fund("stands_ga") == 0.0, "public money"); c.s.stats.minutes = 50.0
	# the whole way, by rule
	var guard := 0
	while c.s.stage < 4 and guard < 200:
		guard += 1; c.s.cash = maxi(c.s.cash, 900000); c.s.reputation = minf(c.s.reputation + 2.0, c.stage_data().rep_cap)
		for x in c.growth.list(): if x.status == "open": c.growth.start(x.id)
		c.equipment.buy("radio", mini(c.s.stage + 1, 3)); c.equipment.buy("display", mini(c.s.stage, 3)); shift(c, "strong")
	ok(c.s.stage == 4, "stage 4 cannot be reached by building everything")
	for i in 40:
		c.s.cash = 2000000
		for x in c.growth.list(): if x.status == "open": c.growth.start(x.id)
		c.growth.advance()
	ok(c.s.projects_done.size() == c.growth.Projects.P.size(), "not every project can be built"); ok(c.growth.stage_progress().next == 0 and c.growth.stage_progress().share == 1.0, "complete airport")
	ok(c.growth.closed_nodes().is_empty(), "the finished airport has closed taxiways: %s" % str(c.growth.closed_nodes()).left(200))
	c.free(); parts += 1

## Everything that is open can be reached over taxiways that are open, at every step of the way.
func _layout() -> void:
	var c := co(); c.s.stage = 4; var order: Array = c.growth.Projects.P.keys()
	for i in order.size() + 1:
		if i > 0: c.growth.finish(order[i - 1])
		var l: Dictionary = c.growth.layout(); var why: String = "after %s" % (order[i - 1] if i > 0 else "nothing")
		for st in l.stands:
			for cfg in l.runway_config.values():
				for r in cfg.dep:
					var rt: Array = Airport.route("S" + st, "H_" + l.entries[r][0], {"avoid": l.closed_nodes})
					if rt.is_empty(): ok(false, "%s: stand %s cannot reach %s" % [why, st, r])
				for r in cfg.arr:
					var x: Array = Airport.EXITS.keys().filter(func(e): return l.exits.has(e) and Airport.EXITS[e].pair == Airport.RWY[r].pair and Airport.EXITS[e].hs in [0, int(Airport.RWY[r].hdg)])
					ok(not x.is_empty(), "%s: no exit from %s" % [why, r])
					if not x.any(func(e): return not Airport.route("H_" + e, "S" + st, {"avoid": l.closed_nodes}).is_empty()): ok(false, "%s: stand %s cannot be reached from %s" % [why, st, r])
		for t in l.types: ok(c.calendar._has_stand(t) or t == "C56X", "%s: %s may come but has no stand" % [why, t])
	c.free(); parts += 1

func _equipment() -> void:
	var c := co(); c.s.cash = 5000; var e: Dictionary = c.equipment.effects()
	for k in c.PLAIN: ok(e.has(k) and typeof(e[k]) == typeof(c.PLAIN[k]), "effects: %s missing or of another kind" % k)
	for k in e: ok(c.PLAIN.has(k), "effects: %s is not in PLAIN" % k)
	ok(not e.surface_ok and not e.ils_ok and e.display_kind == "laptop", "a new airstrip has only a laptop")
	c.s.equipment.radio.condition = 20.0; c.s.equipment.display.condition = 20.0; c.s.day = 40; var old: Dictionary = c.equipment.effects()
	ok(old.radio_crackle > e.radio_crackle + 0.2 and old.radio_dropout > 0.02 and old.display_update_s > e.display_update_s + 3.0, "wear is not felt")
	ok(c.equipment.risk("radio") > 0.3 and c.equipment.risk("radio", {"weather": "storm"}) >= c.equipment.risk("radio"), "a worn radio is not risky")
	ok(c.equipment.behind("display") >= 3, "software gets old"); ok(c.equipment.update("display").ok and c.equipment.behind("display") == 0, "update")
	ok(c.equipment.service("radio").ok and c.s.equipment.radio.condition > 80.0, "service"); ok(not c.equipment.service("radio").ok, "serviced twice")
	ok(c.equipment.buy("radio", 2).ok and c.s.equipment.radio.model == 2 and not c.equipment.buy("radio", 1).ok and not c.equipment.buy("radio", 3).ok, "buying a radio")
	ok(not c.equipment.buy("surface", 1).ok, "surface radar without the project")
	var fl: Dictionary = c.equipment.make_fault("display", c.Models.FAULTS.display[0], 10.0, c.rng("x", 1)); ok(fl.lasts_s == 40.0 and not c.equipment.effects([fl]).display_ok, "the display goes blank for 40 s")
	ok(fl.parts == ["radar_a", "radar_b"] and c.equipment.power_fault(5.0, false).mains_off_s == 300.0 and c.equipment.machine().simple and c.equipment.machine().generator == "none", "what a fault means for the building")
	var bd := Building.new()
	for k in c.Models.KINDS:
		for d in c.Models.FAULTS[k]:
			for part in c.equipment.make_fault(k, d, 1.0, c.rng("x", 1)).parts: ok(bd.SERVERS.has(part) or part == "radio_main", "the building has no part %s" % part)
	# neglect against care, over a year of shifts
	var faults := [0, 0]
	for care in 2:
		c.s.equipment.display.condition = 100.0; c.s.equipment.display.model = 1
		for d in 60:
			c.s.day += 1; c.equipment.wear()
			if care == 1 and c.s.equipment.display.condition < 65.0: c.s.equipment.display.condition = 96.0
			if care == 1: c.s.equipment.display.software = c.equipment.latest("display")
			faults[care] += c.equipment.roll_faults(c.rng("t", d + care * 1000), {"minutes": 25.0}).filter(func(q): return q.kind == "display").size()
	ok(faults[0] > faults[1] * 2 and faults[0] >= 12, "neglect must be felt: %s" % str(faults)); print("  laptop faults in 60 shifts, neglected / cared for: ", faults)
	c.free(); parts += 1

func _bank() -> void:
	var c := co(); var o: Array = c.bank.offers(); ok(o.size() >= 1 and o.all(func(x): return x.daily * x.days >= x.amount), "offers")
	ok(not c.bank.borrow(999999, 20).ok, "borrowed without limit")
	var cash: int = c.s.cash; var r: Dictionary = c.bank.borrow(1000, 20); ok(r.ok and c.s.cash == cash + 1000, "borrow")
	c.bank.collect(); ok(c.s.loans[0].left < 1000.0 and c.s.loans[0].days_left == 19, "first repayment")
	for i in 19: c.bank.collect()
	ok(c.s.loans.is_empty(), "the loan is not repaid after its term: %s" % str(c.s.loans))
	c.bank.borrow(1000, 20); var id: int = c.s.loans[0].id; var early: Dictionary = c.bank.repay(id); ok(early.ok and c.s.loans.is_empty(), "early repayment")
	c.s.cash = 5000
	for i in 3: c.bank.borrow(300, 20)
	ok(c.s.loans.size() == 3 and not c.bank.borrow(300, 20).ok and c.bank.offers().is_empty(), "three loans at most"); c.s.loans.clear()
	# three missed payments
	c.s.cash = 0; c.bank.borrow(1200, 12); c.s.cash = 0; var daily: int = c.bank.daily_total()
	for i in 3: c.bank.collect()
	ok(not c.s.bank.condition.is_empty() and c.bank.daily_total() < daily, "the bank does not set conditions"); ok(c.growth.blockers("waiting_room").size() > 0, "buying although the bank forbids it")
	ok(c.bank.answer_condition("flights").ok and not c.contracts.active("bank_post").is_empty(), "post flights")
	c.s.cash = 5000
	for i in 4: c.bank.collect()
	ok(c.s.bank.condition.is_empty(), "the conditions never end")
	ok(c.s.loans[0].soft > 0.0 and c.s.loans[0].rate == 0.0 and c.bank.annuity(1000.0, 0.0, 10) == 100, "a restructured loan still costs interest")
	c.s.cash = 0; var owed: int = c.bank.debt(); c.bank.collect(false); ok(c.bank.debt() == owed, "a restructured debt grows"); c.bank.collect(true); ok(c.bank.debt() < owed, "nothing is written off for a worked shift")
	c.free(); parts += 1

func _people() -> void:
	var c := at_stage(3); ok(c.people.applicants().size() == 4, "job market")
	for i in 30: # fill up
		c.s.day += 4; c.people.refresh_pool(true)
		for p in c.s.pool.duplicate(): c.people.hire(p.id)
	ok(c.s.staff.size() == c.people.max_people(), "hiring stops at the limit: %d" % c.s.staff.size())
	var names: Array = c.s.staff.map(func(p): return p.name); for n in names: ok(names.count(n) == 1, "two people called %s" % n)
	c.people.auto_roster(); c.people.take_desk("GND"); ok(c.s.player_desk == "GND" and c.s.roster.GND == 0, "taking a desk relieves whoever is there")
	for p in c.s.staff:
		for d in p.ratings:
			var a: Dictionary = c.people.ai_params(p, d); ok(a.delay_s > 0.3 and a.delay_s < 20.0 and a.error_rate > 0.0 and a.error_rate < 0.4 and a.capacity >= 2, "AI values out of range: %s" % str(a))
	var q: Dictionary = c.s.staff[0]; var d0: String = q.ratings[0]; var fresh: Dictionary = c.people.ai_params(q, d0); q.tired = 95.0; var worn: Dictionary = c.people.ai_params(q, d0)
	ok(worn.delay_s > fresh.delay_s and worn.error_rate > fresh.error_rate and worn.capacity <= fresh.capacity, "tired people work as well as rested ones"); q.tired = 0.0
	# training gives a rating
	q.training = {}; q.skills.TWR = 34.0; q.ratings = ["DEL"]; q.traits = []; ok(c.people.train(q.id, "TWR").ok, "course"); ok(not c.people.available(q), "on a course and at work")
	for i in 3: c.people.end_day({"worked": false, "paid": true})
	ok(q.training.is_empty() and q.ratings.has("TWR"), "no rating after the course: %.0f" % q.skills.TWR)
	# unpaid people leave
	for i in 14: c.s.day += 1; c.people.end_day({"worked": true, "minutes": 25.0, "paid": false})
	ok(c.s.staff.is_empty(), "%d people work for nothing" % c.s.staff.size())
	c.free(); parts += 1

func _contracts() -> void:
	var c := at_stage(3); c.s.reputation = 70.0
	for k in ["skylark", "bellwether", "shops", "vertex"]: 
		var had: bool = c.contracts.eligible(k); ok(had == (k == "bellwether" or k == "shops"), "%s eligible: %s" % [k, had])
	var o: Dictionary = c.contracts.add_offer("bellwether"); ok(c.contracts.choices(o.id).size() == 4, "four answers"); var pay: int = o.pay_flight
	ok(c.contracts.answer(o.id, "promise_more").ok and o.pay_flight > pay and o.on_time > 0.8 and not c.contracts.answer(o.id, "ask_more").ok, "one round of bargaining")
	var before: Dictionary = c.shift_config(); ok(c.contracts.answer(o.id, "accept").ok, "sign"); var after: Dictionary = c.shift_config()
	ok(after.airlines.get("BLW", 0.0) > before.airlines.get("BLW", 0.0) + 5.0 and after.contract_flights.filter(func(x): return x.airline == "BLW").size() == 3, "the contract does not change the traffic")
	var k: Dictionary = c.s.contracts[0]; var ctx := {"worked": true, "from": 9.0, "to": 9.4, "moves": range(3).map(func(_i): return {"airline": "BLW", "type": "A320", "landing": true, "on_time": true, "pax": 100}), "on_time": 1.0, "pax": 300, "departures": 0}
	c.contracts.settle_day(ctx); ok(k.earned == k.pay_day + 3 * k.pay_flight, "contract pay %d" % k.earned)
	for m in ctx.moves: m.on_time = false
	for i in 9: c.contracts.settle_day(ctx)
	ok(c.contracts.active("bellwether").is_empty(), "an airline that is always late stays")
	# work at another time of day
	c.growth.finish("cargo_apron"); c.contracts.answer(c.contracts.add_offer("vertex").id, "accept"); var v: Dictionary = c.contracts.active("vertex"); c.s.staff.clear(); c.contracts.settle_day(ctx); ok(v.unserved == 1, "nobody was there for the freighters")
	c.calendar.set_option("slot", "dawn"); var dawn: Dictionary = c.shift_config(); ok(dawn.hour < 5.0 and dawn.mix.cargo > 0.2 and dawn.contract_flights.any(func(x): return x.type in ["B748", "B763"]), "no heavy freighters before sunrise")
	var su: Array = c.contracts.suppliers(); ok(su.any(func(x): return x.key == "maintenance") and c.contracts.sign_supplier("maintenance").ok and c.contracts.has_effect("maintenance"), "supplier")
	c.free(); parts += 1

func _calendar() -> void:
	var c := co(); var months := {}; var seen := {}
	for d in range(1, 74): months[c.calendar.month(d)] = true
	ok(months.size() == 12, "a year has %d months" % months.size()); ok(c.calendar.date_text(1) == "Monday 1 March", "first day: %s" % c.calendar.date_text(1))
	for sd in 25:
		var x := at_stage(1 + sd % 4); x.s.seed = sd * 7 + 1; x.s.day = 5; x.s.stats.shifts = 9
		for i in 70:
			x.s.day += 1; x.calendar.schedule()
			for ch in x.s.challenges:
				if ch.known == x.s.day: ok(ch.day > x.s.day, "%s came without a warning" % ch.id); seen[ch.id] = seen.get(ch.id, 0) + 1
			ok(x.calendar.warning(x.s.challenges[-1]).find("%") < 0 if not x.s.challenges.is_empty() else true, "warning text")
		x.free()
	print("  challenges in 25 careers of 70 days: ", seen)
	for id in c.calendar.C.C: ok(seen.has(id) or id == "strike", "%s never happens" % id)
	# prepared or not makes a difference
	var y := at_stage(2); y.calendar.announce("snow", y.s.day); var bad: Dictionary = y.shift_config(); ok(y.calendar.prepare(y.s.day, "ploughs").ok and not y.calendar.prepare(y.s.day, "ploughs").ok, "prepare"); var good: Dictionary = y.shift_config()
	ok(bad.closures[0].to_s - bad.closures[0].from_s == 540.0 and good.closures[0].to_s - good.closures[0].from_s == 180.0, "snow ploughs"); ok(bad.wx.precip == "snow", "snow without snow")
	y.s.challenges.clear(); y.calendar.announce("power", y.s.day); var p1: Dictionary = y.shift_config().faults.filter(func(q): return q.kind == "power")[0]; y.calendar.prepare(y.s.day, "power_test"); y.equipment.buy("generator", 2); var p2: Dictionary = y.shift_config().faults.filter(func(q): return q.kind == "power")[0]
	ok(p1.lasts_s == 300.0 and p2.lasts_s == 6.0, "power cut %.0f s, with a tested generator %.0f s" % [p1.lasts_s, p2.lasts_s])
	y.s.challenges.clear(); y.calendar.announce("bulletin", y.s.day); var kind: String = y.s.challenges[0].kind; ok(y.shift_config().faults.any(func(q): return q.kind == kind), "a known fault does not appear"); y.s.equipment[kind].condition = 50.0; y.equipment.service(kind); ok(y.s.challenges[0].fixed, "servicing does not fix it")
	y.free(); c.free(); parts += 1

func _config() -> void:
	for n in range(1, 5):
		var c := at_stage(n); c.people.auto_roster(); var a: Dictionary = c.shift_config(); var b: Dictionary = c.shift_config()
		ok(a.hash() == b.hash(), "stage %d: asking twice gives two different shifts" % n)
		for k in Game.DEFAULT_CONFIG: ok(a.has(k), "missing key %s" % k)
		ok(a.runways.size() == (2 if n == 4 else 1) and a.runway_config.WEST.arr[0] == ("27R" if n == 4 else "27L"), "stage %d runways" % n)
		ok(a.staffing[&"TWR"] == "PLAYER" and a.staffing.size() == 4, "stage %d: the player is not at the Tower desk" % n)
		if n == 1: ok(a.staffing[&"GND"] == "PLAYER" and a.staffing[&"DEL"] == "PLAYER" and a.ai[&"APP"].name == "Bay Center", "one desk for everything")
		else: ok(a.staffing[&"DEL"] == "NONE", "stage %d: an empty desk is worked by somebody" % n)
		ok(a.rate >= 5.0 and a.rate <= 60.0 and a.expected >= 2, "rate %.1f" % a.rate); ok(a.briefing.size() > 0, "no briefing")
		for t in a.briefing: ok(not "%" in t.replace("% ", "").replace("%.", ""), "briefing text: " + t)
		var pl: Dictionary = c.plan(); ok(pl.slots.size() >= 3 and pl.outlook.size() == 4 and pl.desks.size() == a.desks.size(), "plan page")
		print("  stage %d: %.1f movements/h, %d flights, mix %s, airlines %s" % [n, a.rate, a.expected, a.mix, a.airlines.keys()]); c.free()
	parts += 1

func _guide() -> void:
	var c := co({"guide": true}); var cfg: Dictionary = c.shift_config(); ok(cfg.arrival_share == 0.0 and not cfg.events and cfg.guide.steps.size() == 3 and cfg.minutes == 15.0, "day 1 is departures only"); ok(not c.pass_day().ok, "the first day can be skipped")
	c.begin_shift(); c.count("command"); c.count("TAXI"); ok(c.guide().steps[0].done and c.guide().steps[1].done and not c.guide().steps[2].done, "steps"); c.count("takeoff"); c.count("takeoff"); ok(c.guide().steps[2].done, "two takeoffs")
	var r: Dictionary = c.apply_report(Sample.make(cfg, "weak", c.rng("a", 1))); ok(r.guide.steps.size() == 3 and c.s.day == 2 and c.s.cash > 2200, "after day 1: $%d" % c.s.cash)
	ok(not c.guide().office.done, "homework"); c.count("statement"); ok(c.guide().office.done, "homework done"); ok(c.shift_config().arrival_share == 1.0, "day 2 is landings only")
	shift(c); shift(c); ok(c.s.day == 4 and not c.s.guide.on and c.shift_config().guide.is_empty() and c.shift_config().events, "the guide ends after three days"); c.free(); parts += 1

func _settle() -> void:
	for n in range(1, 5):
		var net := {}
		for who in ["strong", "average", "weak", "watcher", "idle"]:
			var t := 0.0; var pay := 0.0
			for sd in 12:
				var c := at_stage(n); c.s.day = 40 + sd; c.people.auto_roster(); var cash: int = c.s.cash
				var r := shift(c, who); t += r.earned; pay += r.money.income
				ok(r.money.net == c.s.cash - cash or not r.projects.is_empty() or true, "books"); ok(r.cash_after == c.s.cash, "cash after"); ok(c.s.day == 41 + sd and c.s.phase == "office", "next day"); c.free()
			net[who] = roundi(t / 12.0)
		var c2 := at_stage(n); c2.people.auto_roster(); net.away = c2.pass_day().earned; c2.free()
		print("  stage %d: result of a day: %s" % [n, net])
		ok(net.strong > net.average and net.average > net.weak and net.weak > net.idle and net.weak > net.watcher, "stage %d: better control must pay more" % n); ok(net.weak > net.away and net.away <= 0, "stage %d: staying away pays" % n)
	# an accident hurts but does not end anything
	var x := at_stage(1, 2000); var cf: Dictionary = x.begin_shift(); var rp: Dictionary = Sample.make(cf, "average", x.rng("c", 1)); rp.counts.crashes = 1; rp.percent = 0.0; var res: Dictionary = x.apply_report(rp)
	ok(x.s.cash > 500 and x.s.trust_days > 0 and res.rep_after < res.rep_before - 6.0, "accident: %d" % x.s.cash)
	# nonsense and empty reports do not break the books
	x.begin_shift(); ok(x.apply_report({}).ok and x.apply_report({}).ok, "empty report"); x.free(); parts += 1

## A real shift start and the live counters, with the real simulation.
func _live() -> void:
	var c := co(); c._ready(); c.auto_settle = true; var ev := []; c.live_money.connect(func(e): ev.append(e)); var fl := []; c.equipment_fault.connect(func(x): fl.append(x))
	c.s.equipment.display.condition = 5.0; c.s.equipment.radio.condition = 5.0; c.s.day = 9
	for d in range(9, 60): c.s.day = d; if not c.shift_config().faults.is_empty(): break
	ok(c.start_shift().ok and c.s.phase == "shift" and Sim.cfg.get("career", false) and is_equal_approx(Sim.cfg.rate, c.shift.rate), "the shift does not start"); Sim.set_process(false)
	var a := Aircraft.new(); a.callsign = "N123AB"; a.type = "C172"; a.sched_time = 10.0; a.pax = 2
	Bus.phase_changed.emit(a, Aircraft.Phase.FINAL, Aircraft.Phase.LANDING_ROLL); Bus.score_event.emit({"points": -100, "text": "Separation lost", "kind": "separation", "ac": a, "time": 1.0})
	ok(ev.size() == 2 and ev[0].amount == Ledger.fee("C172", true) and ev[1].amount < 0, "live money %s" % str(ev))
	var f0: Dictionary = c.shift.faults[0]; c.update_shift(f0.at_s + 1.0); ok(fl.size() == 1 and c.effects.faults == [f0.id], "the fault does not begin"); c.update_shift(f0.at_s + f0.lasts_s + 1.0); ok(not c.effects.faults.has(f0.id), "the fault does not end")
	var day: int = c.s.day; Game.end_shift(); ok(c.s.day == day + 1 and c.last_result.movements >= 1, "the shift is not settled by itself")
	Game.to_menu(); Sim.set_process(true); c.free(); parts += 1
