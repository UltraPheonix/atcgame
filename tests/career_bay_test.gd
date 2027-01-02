extends RefCounted
## The company with two airports (career/places.gd, career/settle.gd big_day, COMPANY.md): buying the big tower, going over, hours without him, wages, and the way to the next goal.
##   --suite=career_bay            the rules
##   --suite=career_bay --way      plays the whole stage with numbers only and prints it, day by day (balance)
var bad: Array = []
func ok(c: bool, t: String) -> void: if not c: bad.append(t)
func make(seed_no := 7) -> Node:
	var co: Node = load("res://career/company.gd").new(); co.save_dir = "user://bay_test_"; co.autosave = false; co.set_process(false); Engine.get_main_loop().root.add_child(co); co.new_game(1, {"seed": seed_no, "guide": false})
	co.s.stage = 2; co.s.projects_done = ["runway_lights", "apron_regional", "small_tower"]; co.s.place = "small"; co.s.guide.on = false; co.s.today = []; return co
func rich(co: Node) -> void: co.s.cash = 14000; co.s.reputation = 48.0; co.s.stats.movements = 100; for id: String in ["stands_ga", "waiting_room", "fuel_farm", "isl_approach", "isl_radar"]: if not co.s.projects_done.has(id): co.s.projects_done.append(id)
func run() -> Array:
	if OS.get_cmdline_user_args().has("--way"): for q in 3: way(11 + q * 7)
	else: rules()
	return bad

func rules() -> void:
	var co := make(); ok(not Places.buy(co).ok, "nobody buys a tower without money"); rich(co); co.ledger.charge(0, "fine", ""); co.contracts.add_offer("harborlink"); co.contracts.answer(co.s.offers[0].id, "accept")
	ok(Places.goal(co).done and not Places.goal(co).later, "the goal is reached"); var r := Places.buy(co); ok(r.ok and co.s.cash == 2000, "the tower costs 12,000: %s" % r.text); ok(not Places.buy(co).ok, "once")
	var was: Array = co.s.projects_done.duplicate(); Places.swap(co, "bay"); ok(co.s.place == "bay" and co.s.stage == 3 and co.growth.has("main_tower") and not co.growth.has("waiting_room") and co.s.contracts.is_empty(), "over there are other buildings and contracts"); ok(co.s.cash == 2000, "one purse")
	ok(co.growth.list().size() == co.growth.Projects.BAY.size() and co.growth.list().filter(func(x: Dictionary) -> bool: return x.status == "open").size() == 7, "seven things can be built at once: %s" % [co.growth.list().map(func(x: Dictionary) -> String: return x.id + " " + x.status)]); ok(Places.shut(co).has("1") and Places.shut(co).has("34") and not Places.shut(co).has("14") and Places.shut_runways(co) == ["09L/27R"], "what is closed")
	ok(co.growth.blockers("second_runway").size() > 0, "first the west pier"); ok(Places.goal(co).later and Places.goal(co).price == 150000, "the next goal")
	# ---- saving and opening in both places
	co.save(); var c2: Node = load("res://career/company.gd").new(); c2.save_dir = co.save_dir; c2.autosave = false; c2.set_process(false); Engine.get_main_loop().root.add_child(c2); ok(c2.load_game(1).ok and c2.s.place == "bay" and c2.s.stage == 3, "it opens where he was"); Places.swap(c2, "small"); ok(c2.s.projects_done == was and c2.s.contracts.size() == 1 and c2.s.contracts[0].days is int, "and the island is as he left it"); c2.queue_free()
	# ---- a day with him
	co.s.today = []; var cash: int = co.s.cash; var d := {}; var lazy := Places.absent(co, d, 6.0, 22.0); ok(lazy.n > 8 and lazy.money > 0, "hours without him bring something: %s" % [lazy]); ok(d.region > lazy.n * 3, "four empty desks are Bay Center's"); var one := Places.worth(co, "A320", true, 0.0, 140); ok(one.total == 900 + 840 + 360, "a jet on time: %s" % [one]); ok(Places.worth(co, "A320", true, 2000.0, 140).total < one.total - 400, "a late one brings less"); ok(Places.worth(co, "A320", true, 2000.0, 140, 900.0).total < Places.worth(co, "A320", true, 2000.0, 140).total, "waiting in the air costs")
	var out: Dictionary = co.settle.big_day(d); ok(out.other.place == "small" and out.other.planes > 3 and out.other.net > 0, "Vera sends money: %s" % [out.other]); ok(co.s.place == "bay" and co.s.day == 2, "and he is still here"); ok(out.money.by_kind.has("region") and out.money.by_kind.region < 0, "Bay Center sends a bill"); ok(absf(co.s.cash - cash - out.money.net) < 1.0, "the book is right: %d %d" % [co.s.cash - cash, out.money.net])
	# ---- people
	co.people.refresh_pool(true); ok(co.s.pool.size() > 0, "somebody wants to work here"); co.s.cash = 9000; for p: Dictionary in co.s.pool.duplicate(): co.people.hire(p.id)
	ok(Places.seats(co).size() >= 2, "they sit down: %s" % [Places.seats(co)]); var q := Places.quality(co); ok(q > 0.5, "and it runs better with them: %.2f" % q); ok(Places.rate(co, Places.seats(co).size()) > Places.rate(co, 0) * 1.1, "and more planes come")
	ok(Manager.hire(co, "emil").ok and Places.manager(co) == "emil", "a manager"); ok(Places.quality(co) > q, "helps")
	# ---- and the other way round
	Places.swap(co, "small"); ok(co.s.contracts.size() == 1, "back on the island"); var e: Dictionary = co.settle.tower_day({"moves": [], "marks": {}, "news": [], "left": 3, "minutes": 5.0}); ok(e.other.place == "bay" and e.other.planes > 8, "the big airport goes on without him: %s" % [e.other])
	# ---- nobody pays
	Places.swap(co, "bay"); for i in 3: co.s.cash = -co.bank.overdraft_limit() - 3000; var z := {}; Places.absent(co, z, 6.0, 6.5); co.settle.big_day(z)
	ok(co.s.staff.any(func(p: Dictionary) -> bool: return p.unpaid > 1 or p.notice_day > 0) or co.s.staff.is_empty(), "who is not paid goes"); co.queue_free()

## Plays it with numbers: 24 minutes of every two hours... real time is planes: one hour of play = rate() planes, two hours of play = one day
func way(seed_no: int) -> void:
	var co := make(seed_no); rich(co); Places.buy(co); Places.swap(co, "bay"); var hours := 0.0; var rng: RandomNumberGenerator = co.rng("way", 1); var want := ["shops_hall", "stands_remote", "gates_west", "fuel_farm", "second_runway", "crew_rooms", "cargo_apron", "car_park", "gates_wide", "workshop", "tower_systems", "lounge"]; print("---- seed %d" % seed_no)
	for day in 40:
		for o: Dictionary in co.s.offers.duplicate(): co.contracts.answer(o.id, "accept")
		co.people.refresh_pool(); for p: Dictionary in co.s.pool.duplicate(): if co.s.cash > 6000 and co.s.staff.size() < 5: co.people.hire(p.id)
		if co.s.cash > 25000 and Places.manager(co) == "": Manager.hire(co, "grace")
		var built := []; for id: String in want: if co.growth.blockers(id).is_empty() and not co.growth.has(id) and co.growth.active(id).is_empty() and co.s.cash > co.growth.price(id) + 3000 and (co.growth.price(id) < 30000 or Places.goal(co).share < 0.9): co.growth.start(id); built.append(id)
		var d := {}; var upto := 16.0 if day % 2 == 0 else 13.0; Places.absent(co, d, 0.0, 6.0); var h := 6.0; var left := 0.0; var live := 0
		while h < upto:
			left += Places.rate(co, 4 if co.s.staff.size() > 2 else 1 + co.s.staff.size()) * DayCurve.busy(h + 0.5) / 8.0; h += 1.0; hours += 1.0 / 8.0
			while left >= 1.0:
				left -= 1.0; live += 1; var o := Places.kind(co, rng, h); var t := Places.type_of(o, rng); var late := rng.randf_range(0.0, 300.0) if rng.randf() < 0.78 else 1700.0; var m: Dictionary = co.Settle.movement("X", o.get("airline", ""), t, live % 2 == 1, late, int(co.Ledger.SEATS.get(t, 0) * 0.82), 0.0, ""); var w := Places.worth(co, t, m.landing, late, m.pax); co.ledger.book(w.total, "fee", "X"); d.moves.append(m)
		Places.staff_planes(co, d, live); co.ledger.charge(roundi(live * rng.randf_range(60.0, 190.0)), "trouble", "Trouble"); d.minutes = (upto - 6.0) * 7.5; d.news = [{"text": "x", "good": true, "rep": 0.4}]; Places.absent(co, d, upto, 24.0); var was: int = co.s.cash; var out: Dictionary = co.settle.big_day(d); var g := Places.goal(co)
		print("day %2d  %4.1f h  cash %7d  name %4.1f  live %3d away %3d  rate %4.1f  isle %5d  wages %5d upkeep %6d contracts %6d  %s %s" % [out.day, hours, co.s.cash, co.s.reputation, live, d.away.n, Places.rate(co), out.other.net, out.money.by_kind.get("wages", 0), out.money.by_kind.get("upkeep", 0), out.money.by_kind.get("contract", 0), " ".join(built), "GOAL" if g.done else ""])
		if g.done: break
	# and only sleeping
	var sl := make(seed_no); rich(sl); Places.buy(sl); Places.swap(sl, "bay"); for i in 30: var d := {}; Places.absent(sl, d, 0.0, 24.0); sl.settle.big_day(d)
	print("30 days in bed: cash %d, name %.1f" % [sl.s.cash, sl.s.reputation]); sl.queue_free(); co.queue_free()
