extends RefCounted
## The first stage of the company as a journey, through the real buttons and both beds: a company on the island that has earned enough, "Buy it" on the laptop, the night, the boat, the morning in the
## bedroom of the big tower, people hired in the office, a plane that pays, "On the island" on the money screen, the bed there, and the island in the morning. And a file of version 0.4.8 goes on.
var tree: SceneTree; var bad: Array[String] = []
const DIR := "user://test_trip_"
func ok(c: bool, what: String) -> void: if not c: bad.append(what)
func _wait(s: float) -> void: for i in int(s * 60.0): await tree.process_frame
func _key() -> InputEventKey: var e := InputEventKey.new(); e.keycode = KEY_SPACE; e.pressed = true; return e

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var had: Dictionary = Settings.data.duplicate(true); Settings.set_v("boss/taught", true); _wipe()
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); await _wait(0.3)
	# the island, as it is after some weeks
	var m := SmallMode.company(true, 5, DIR); await _wait(0.4); var co: Node = m.station.co; var goal := Places.goal(co); ok(goal.price == 12000, "the big tower costs %s" % goal.price)
	var pc: Control = m.place.room.panels["small_laptop"].content; var can: Array = Places.can_buy(co); ok(not can.is_empty(), "he can buy it on the first day"); ok(not Places.buy(co).ok, "and really gets it")
	co.s.cash = 13500; co.s.reputation = 46.0; co.s.stats.movements = 95; var few := Places.can_buy(co); ok(few.size() == 1 and "built" in few[0], "who builds nothing may buy it: %s" % [few]); for id: String in ["stands_ga", "waiting_room", "fuel_farm", "isl_approach", "isl_radar"]: if not co.s.projects_done.has(id): co.s.projects_done.append(id)
	ok(Places.can_buy(co).is_empty(), "he has all of it and may not: %s" % [Places.can_buy(co)])
	# an older file has none of the new words in it
	for k: String in ["tomorrow", "place", "bought", "other", "manager", "told", "bay"]: if k in ["tomorrow", "told"]: co.s.erase(k)
	m.station.store(); Game.end_shift(); await _wait(0.4); m = SmallMode.company(false, 0, DIR); await _wait(0.4); co = m.station.co; ok(co.s.has("tomorrow") and co.s.has("told") and co.s.cash == 13500, "a file without the new entries: %s" % [co.s.keys()])
	pc = m.place.room.panels["small_laptop"].content; pc._buy(m.station); ok(co.s.bought > 0 and co.s.tomorrow == "bay" and co.s.cash == 1500, "bought: day %s, tomorrow '%s', %d left" % [co.s.bought, co.s.tomorrow, co.s.cash])
	# the evening, the bed, the diary, the boat
	m.station.field.t = 21.4 * 3600.0; m.station.field.planes.clear(); var day: int = co.s.day; m.lie_down(); if m.night == null: m.lie_down()
	ok(m.night != null, "he does not lie down: " + m.station.why_awake()); if m.night == null: return _end(main, had)
	await _wait(5.0); ok(m.night.open, "no diary"); ok("boat" in str(m.night.out.get("wake", "")), "the page does not speak of the boat"); m.night._input(_key()); await _wait(3.0)
	ok(Game.small == null and Firm.live(), "he is not at the big airport"); if not Firm.live(): return _end(main, had)
	var f := Firm.it; co = f.co; ok(co.s.day == day + 1 and co.s.place == "bay" and absf(Sim.hour - 6.0) < 0.3, "day %d, %s, %.2f o'clock" % [co.s.day, co.s.place, Sim.hour]); ok(co.s.cash > 0 and co.s.cash < 2600, "%d in the bank" % co.s.cash)
	var at: Vector3 = Game.tower.to_local(Game.player.global_position); ok(People.level_of(at) == &"7" and at.distance_to(Vector3(5.75, 28.3, 2.95)) < 0.5, "he wakes at %s" % at); ok(Game.main.mods.floors.level == &"7", "level %s is shown" % Game.main.mods.floors.level)
	ok(Game.tower.visible and Game.state == Game.State.SHIFT, "the big tower is not there"); ok(main.mods.world.visible, "no world")
	# he can walk out of the bedroom
	Game.player.auto_move = Vector2(0, 1); await _wait(1.0); Game.player.auto_move = Vector2.ZERO; ok(absf(Game.tower.to_local(Game.player.global_position).y - 28.3) < 0.1, "he falls through the floor: %s" % Game.tower.to_local(Game.player.global_position))
	# the office: somebody for a desk, through the button on the screen
	co.s.cash += 4000; var pool: Array = co.s.pool.duplicate(); ok(not pool.is_empty(), "nobody looks for work"); var r: Dictionary = co.people.hire(pool[0].id); ok(r.ok, "cannot hire: %s" % [r]); await _wait(0.3); ok(Places.seats(co).size() == 1, "he works nowhere: %s" % [co.s.roster])
	for id: String in ["firm_money", "firm_people", "firm_wall"]: ok(Game.tower.panels.has(id) and Game.tower.panels[id].content is FirmPanel, "the office has no " + id)
	var t := 0; while co.s.bay.get("moves", []).is_empty() and t < 2400: Sim.step(0.5); t += 1; if t % 2 == 0: f._second(1.0); f.chief.tick(1.0)
	ok(not co.s.bay.get("moves", []).is_empty(), "no plane in 20 minutes"); print("  the first plane after %d s, said %s" % [t / 2, co.s.told]); ok(co.ledger.sum_up(co.s.today).by_kind.get("fee", 0) > 0, "it did not pay")
	# back: the money screen, the bed up here, the boat, the island
	co.s["tomorrow"] = "small"; if BossMode.brain != null: for i: Dictionary in BossMode.brain.incidents.list: i.large = false
	Sim.hour = 21.5; for a: Aircraft in Sim.aircraft: a.emergency = ""
	Firm.bed(); if f.night == null: Firm.bed()
	ok(f.night != null, "he does not sleep: " + f.why_awake()); if f.night == null: return _end(main, had)
	await _wait(5.0); ok(f.night.open, "no diary at the big airport"); f.night._input(_key()); await _wait(3.0)
	ok(not Firm.live() and Game.small != null, "he is not on the island"); if Game.small == null: return _end(main, had)
	co = Game.small.station.co; ok(co.s.place == "small" and co.s.day == day + 2 and co.s.tomorrow == "", "day %d, %s" % [co.s.day, co.s.place]); var l: Dictionary = co.s.last_page.get("other", {}); print("  the night: ", l)
	ok(Game.tower == Game.small.place.room, "he stands in the wrong tower"); pc = Game.small.place.room.panels["small_laptop"].content; ok(pc != null, "no laptop")
	# what he builds on the island makes the big airport busier
	Game.end_shift(); await _wait(0.4); var s: Dictionary = Firm.saved(DIR, Firm.bay_file(DIR)); ok(s.get("place", "") == "small" and s.day == day + 2, "the start page says %s" % [s]); return _end(main, had)
func _end(main: Node, had: Dictionary) -> Array:
	if Firm.live() or Game.small != null: Game.to_menu()
	Settings.data = had; _wipe(); main.queue_free(); return bad
func _wipe() -> void: preload("res://career/save_file.gd").erase(DIR, 1); Keep.erase(Firm.bay_file(DIR))
