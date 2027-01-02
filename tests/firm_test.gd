extends RefCounted
## The big airport as his company (career/firm.gd): he comes over from the island, what is not built is closed, planes bring money, people of his sit at the desks and Bay Center works the others,
## he takes a desk himself, somebody rings him there, a manager takes the table, he builds something, sleeps, and goes back. Everything through the real parts, without pictures.
##   --suite=firm            one day in short
##   --suite=firm --a (--b, --c)   a third of it
##   --suite=firm --day      a whole day of play at the boss table with a manager who does everything, and what it costs (balance)
const DIR := "user://firm_test_"
const BAY := "user://firm_test_bay.json"
var fails := []; var tree: SceneTree; var main: Node3D
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func frames(n: int) -> void: for i in n: await tree.physics_frame
## simulated time without pictures: the traffic, the machines, the boss and the company
func go(s: float, each := Callable()) -> void:
	var sys: TowerSystems = main.mods.get("systems"); var air := AirportSystems.it
	for i in int(s * 10.0):
		Sim.step(0.1)
		if i % 10 == 0:
			if sys != null: sys._sim_t = Sim.time; sys.advance(1.0)
			if air != null: air._sim_t = Sim.time; air.advance(1.0)
			if Firm.live(): Firm.it._second(1.0); Firm.it.chief.tick(1.0); Firm.it._chair(1.0)
			if each.is_valid(): each.call()
		if BossMode.brain != null: BossMode.it.advance()

static func company(cash := 9000) -> Node:
	var co: Node = load("res://career/company.gd").new(); co.save_dir = DIR; co.autosave = false; co.set_process(false); co.new_game(1, {"seed": 7, "guide": false})
	co.s.stage = 2; co.s.projects_done = ["runway_lights", "apron_regional", "small_tower", "stands_ga", "waiting_room", "fuel_farm", "isl_approach", "isl_radar"]; co.s.place = "small"; co.s.guide.on = false; co.s.today = []; co.s.cash = 12000 + cash; co.s.reputation = 48.0; co.s.stats.movements = 100; Places.buy(co); Places.swap(co, "bay"); co.save(); return co
static func wipe() -> void:
	Keep.erase(BAY); for n: String in ["career.json", "career.json.bak"]: if FileAccess.file_exists(DIR.path_join(n)): DirAccess.remove_absolute(DIR.path_join(n))

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var had: Dictionary = Settings.data.duplicate(true); Settings.set_v("boss/taught", true); wipe()
	main = load("res://core/main.gd").new(); tree.root.add_child(main); for m in ["world", "airfield", "aircraft", "composer"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; for i in 6: await tree.process_frame
	var c := company(); c.free(); ok(Firm.saved(DIR, BAY).get("place", "") == "bay", "the start page does not know where the company is: %s" % [Firm.saved(DIR, BAY)])
	var r := Firm.go_on(DIR, BAY); ok(r == "", "it does not open: " + r); await frames(20)
	if Firm.live() and BossMode.brain != null:
		if OS.get_cmdline_user_args().has("--day"): await _day()
		else:
			var a := OS.get_cmdline_user_args(); var all := not (a.has("--a") or a.has("--b") or a.has("--c"))
			if all or a.has("--a"): await _arrive(); await _planes()
			await _people()
			if all or a.has("--b"): await _desk(); await _table()
			if all or a.has("--c"): await _build(); await _night(); await _over()
	else: ok(false, "no company, or no boss table")
	Game.to_menu(); await tree.process_frame; Settings.data = had; wipe(); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return fails

func _arrive() -> void:
	var f := Firm.it; ok(Game.state == Game.State.SHIFT and Game.free.active(), "no open airport"); ok(absf(Sim.hour - 6.0) < 0.2, "it is %.1f" % Sim.hour); ok(BossMode.brain.level == "company", "level " + BossMode.brain.level)
	ok(Game.free.day() == Firm.date_no(f.co), "the date"); ok(Sim.rwy_config.arr == Sim.rwy_config.dep and Sim.rwy_config.arr.size() == 1, "one runway for everything: %s" % [Sim.rwy_config]); ok(AirportSystems.it.closed_by(Firm.shut_pairs()[0], "company"), "the other runway is open")
	for s: String in Firm.shut_stands(): ok(AirportSystems.it.f.stands[s].closed != "", "gate %s is open" % s)
	for a: Aircraft in Sim.aircraft: ok(not a.stand in Firm.shut_stands(), "%s stands at closed %s" % [a.callsign, a.stand])
	for d: String in Places.DESKS: ok(f.crew.who(d) == "center", "%s is worked by %s" % [d, f.crew.who(d)])
	ok(Sim.ai.late.get(&"TWR", 0.0) > 5.0 and not Sim.ai.holds.get(&"TWR", false), "Bay Center does not work the Tower desk"); ok(Game.player.seated != null and Game.player.seated.pos_id == &"BOSS", "he does not sit at the boss table")
	print("  open: %s, %s, rate %.1f, %d planes, closed gates %d" % [UiKit.clock(Sim.hour), Sim.rwy_config, Sim.traffic.rate, Sim.aircraft.size(), Firm.shut_stands().size()])

func _planes() -> void:
	var f := Firm.it; var cash: int = f.co.s.cash; go(1300.0); var d: Dictionary = f.co.s.bay
	ok(d.moves.size() >= 2, "only %d planes in 25 minutes" % d.moves.size()); ok(f.co.ledger.sum_up(f.co.s.today).by_kind.get("fee", 0) > 300, "no money: %s" % [f.co.ledger.sum_up(f.co.s.today).by_kind]); ok(d.region > 2, "Bay Center works for nothing")
	for a: Aircraft in Sim.aircraft: ok(a.stand == "" or not a.stand in Firm.shut_stands(), "%s goes to closed %s" % [a.callsign, a.stand])
	print("  25 min: %d planes, cash %d -> %d, %s, region %.0f, %s" % [d.moves.size(), cash, f.co.s.cash, f.co.ledger.sum_up(f.co.s.today).by_kind, d.region, UiKit.clock(Sim.hour)])

func _people() -> void:
	var f := Firm.it; var b := BossMode.brain; f.co.s.cash = maxi(f.co.s.cash, 8000); ok(f.co.s.pool.size() == 6, "%d people look for work" % f.co.s.pool.size()); for p: Dictionary in f.co.s.pool.duplicate(): if p.who in ["walter", "samuel"]: ok(f.co.people.hire(p.id).ok, "cannot hire " + p.name)
	ok(f.co.s.pool.size() == 4, "the two still look for work"); var w := f.crew.person("walter"); var s := f.crew.person("samuel"); print("  roster ", f.co.s.roster, " wages ", f.co.people.wage(w), " ", f.co.people.wage(s))
	go(330.0); ok(f.crew.who("TWR") == "walter", "the Tower desk has %s" % f.crew.who("TWR")); ok(f.crew.who("GND") == "samuel", "Ground has %s" % f.crew.who("GND")); ok(f.crew.who("APP") == "center", "Approach has %s" % f.crew.who("APP")); ok(Sim.ai.late[&"TWR"] < 4.0, "Walter is as slow as Bay Center")
	var was: float = f.co.s.bay.by.get(str(w.id), 0.0); for i in 5: if f.co.s.bay.by.get(str(w.id), 0.0) <= was: go(420.0)      # a quiet quarter of an hour happens
	ok(f.co.s.bay.by.get(str(w.id), 0.0) > was, "Walter gets nothing for his planes"); print("  hired: ", b.staff.seat, " ", f.co.s.bay.by, " rate %.1f of %s" % [Sim.traffic.rate, range(5).map(func(n: int) -> float: return snappedf(Places.rate(f.co, n), 0.1))])

func _desk() -> void:
	var f := Firm.it; var b := BossMode.brain; Game.player.stand_up() if Game.player.has_method("stand_up") else Game.player.stand(); await frames(40); var ch: TowerChair = Game.tower.chairs[&"TWR"]; Game.player.sit(ch); await frames(60); go(3.0); await frames(5)
	ok(f.desk == "TWR" and "TWR" in b.holding and Game.is_player(&"TWR"), "he sits at Tower and has it not: %s %s" % [f.desk, b.holding]); ok(f.crew.who("TWR") == "boss", "the seat"); ok(not Firm.at_table(), "he is not at the table")
	var t := 0; while f.chief.matter().is_empty() and t < 80: go(20.0); t += 1
	var m := f.chief.matter(); ok(not m.is_empty(), "nobody calls him in %d minutes" % (t / 3)); ok(f.chief.place() != Vector3.INF, "no telephone at the desk")
	if not m.is_empty():
		BossAround.it.phone(f.chief.place()); await frames(3); print("  the telephone: %s: %s  %s" % [m.name, m.get("text", "a call"), BossAround.it.phone_q.get("options", []).map(func(o: Dictionary) -> String: return o.label)]); ok(not BossAround.it.phone_q.is_empty(), "nothing to answer")
		if not BossAround.it.phone_q.is_empty(): var q: Dictionary = BossAround.it.phone_q; BossAround.it.phone_q = {}; q.do.call(q.options[0].id)
		BossAround.it.hang_up()
	Game.player.stand_up() if Game.player.has_method("stand_up") else Game.player.stand(); await frames(40); Game.player.global_position = Game.tower.to_global(Vector3(3.2, 50.6, 2.2)); go(6.0); ok(f.desk == "" and not "TWR" in b.holding, "the desk is still his"); go(90.0); ok(f.crew.who("TWR") == "walter", "Walter does not sit down again: %s" % f.crew.who("TWR"))

func _table() -> void:
	var f := Firm.it; var b := BossMode.brain; f.co.s.cash = maxi(f.co.s.cash, 9000); ok(Manager.hire(f.co, "helena").ok, "no manager"); go(4.0); ok(f.chief.on, "nobody has the table"); ok(b.staff.p.has("helena") and b.staff.p.helena.role == "manager", "she is not there")
	var n0: int = f.chief.hands.orders; go(700.0); ok(f.chief.hands != null and f.chief.hands.orders > n0, "she does nothing"); print("  Helena: %d orders, %d open, spent today %d, asked %s" % [f.chief.hands.orders, b.incidents.for_boss().size(), f.co.s.bay.trouble, f.chief._said])
	Manager.limit(f.co, 0); var t := 0      # what cannot be solved for nothing, so that it does not hang on a quiet hour
	while f.chief.ask.is_empty() and t < 120:
		if t % 12 == 0: b.incidents.start(["lift_stuck", "crowd", "fence_hole", "deice_short"][(t / 12) % 4])
		go(20.0); t += 1
	ok(not f.chief.ask.is_empty(), "with no limit she never asks (40 min)"); if f.chief.ask.is_empty(): pass
	else: print("  she asks: ", f.chief.ask.text, "  ", f.chief.matter().options.map(func(o: Dictionary) -> String: return o.label)); f.chief.matter().do.call("yes"); ok(f.chief.ask.is_empty(), "the question stays")
	Manager.limit(f.co, 2000)

func _build() -> void:
	var f := Firm.it; f.co.s.cash = 90000; var closed := Firm.shut_stands().size(); for id: String in ["gates_west", "shops_hall"]: ok(f.co.growth.start(id).ok, "cannot build " + id)
	ok(f.co.growth.has("gates_west") == false, "built at once"); print("  builds: ", f.co.s.projects_active); _closed = closed
var _closed := 0

func _night() -> void:
	var f := Firm.it; var day: int = f.co.s.day; var b := BossMode.brain; for i: Dictionary in b.incidents.list: i.large = false
	var out := f.close_day(); await frames(4); ok(f.co.s.day == day + 1, "day %d after the night" % f.co.s.day); ok(absf(Sim.hour - 6.0) < 0.1, "he wakes at %.2f" % Sim.hour); ok(Game.free.day() == Firm.date_no(f.co), "calendar and airport have different dates: %d %d" % [Game.free.day(), Firm.date_no(f.co)])
	ok(out.other.place == "small", "nothing from the island"); ok(out.money.by_kind.has("wages"), "no wages: %s" % out.money.by_kind); print("  the night: ", out.money.by_kind, " away ", out.away, " island ", out.other.net); for l: Array in _page(out): print("    ", l[0])
	ok(f.crew.who("TWR") == "walter", "in the morning Tower has %s" % f.crew.who("TWR")); ok(BossMode.brain != null and BossMode.brain.level == "company", "no boss table in the morning")
	out = f.close_day(); await frames(4); ok(f.co.growth.has("gates_west") and f.co.growth.has("shops_hall"), "the builders are not done: %s" % [f.co.s.projects_active]); ok(Firm.shut_stands().size() < _closed, "the new gates stay closed"); ok(AirportSystems.it.f.stands.values().filter(func(s: Dictionary) -> bool: return s.closed == Firm.WHY).size() == Firm.shut_stands().size(), "fences and plan differ")
	ok(Sim.traffic.rate > 18.0, "no more planes with the new gates: %.1f" % Sim.traffic.rate); go(900.0)
func _page(out: Dictionary) -> Array: var n := FirmNight.new(); n.out = out; var l := n.words(); n.free(); return l

func _over() -> void:
	var f := Firm.it; var cash: int = f.co.s.cash; var day: int = f.co.s.day; Game.to_menu(); await frames(4); ok(not Firm.live(), "the company stays in the menu"); var s := Firm.saved(DIR, BAY); ok(s.place == "bay" and s.day == day, "saved: %s" % [s])
	var r := Firm.go_on(DIR, BAY); await frames(10); ok(r == "" and Firm.live() and absi(Firm.it.co.s.cash - cash) < 3, "it does not go on where it was: %s %s" % [r, s]); if not Firm.live(): return
	f = Firm.it; ok(f.crew.who("TWR") == "walter", "Walter is gone: %s" % f.crew.who("TWR")); ok(Sim.hour > 6.0 and Sim.hour < 9.0, "hour %.1f" % Sim.hour); go(60.0)
	f.co.s["tomorrow"] = "small"; f.close_day(); await frames(3); f.sail(); await frames(20); ok(Game.small != null, "no island"); ok(not Firm.live(), "both at once"); ok(Firm.saved(DIR, BAY).get("place", "") == "small", "the file says he is still over there")

## A whole day for the balance: how much trouble costs, what comes in
func _day() -> void:
	var f := Firm.it; f.co.s.cash = 30000; for p: Dictionary in f.co.s.pool.duplicate(): if p.who in ["walter", "samuel", "noor", "ingrid"]: f.co.people.hire(p.id)
	Manager.hire(f.co, "grace"); Manager.limit(f.co, 10000); Game.player.stand_up() if Game.player.has_method("stand_up") else Game.player.stand(); await frames(30); Game.player.global_position = Game.tower.to_global(Vector3(0.0, 50.6, 1.0)); var t0 := Time.get_ticks_msec()
	go(200.0); print("  seats ", BossMode.brain.staff.seat, " roster ", f.co.s.roster, " rate ", range(5).map(func(n: int) -> float: return snappedf(Places.rate(f.co, n), 0.1)))
	for h in 16: go(450.0); var d: Dictionary = f.co.s.bay; print("  %s  planes %3d  cash %6d  fees %6d  trouble %6d  fines %5d  marks %s  open %d  rate %.1f  %.0f s" % [UiKit.clock(Sim.hour), d.moves.size(), f.co.s.cash, f.co.ledger.sum_up(f.co.s.today).by_kind.get("fee", 0), d.trouble, f.co.ledger.sum_up(f.co.s.today).by_kind.get("fine", 0), d.marks, BossMode.brain.incidents.list.size(), Sim.traffic.rate, (Time.get_ticks_msec() - t0) / 1000.0])
	var out := f.close_day(); print("  ", out.money.by_kind, " ", out.earned, " ", out.rep_before, " -> ", out.rep_after); for l: Array in _page(out): print("    ", l[0])
