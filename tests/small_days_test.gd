extends RefCounted
## The company as the player meets it: new from the start page, Vera on the phone, the first landing, the evening, the bed, the diary, the next morning, home, and on again from the file.
var tree: SceneTree
var bad: Array[String] = []
const DIR := "user://test_days_"
func ok(c: bool, what: String) -> void: if not c: bad.append(what)
func _wait(s: float) -> void: for i in int(s * 60.0): await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world,tower,player,hud,menu"}; tree.root.add_child(main); await _wait(0.3); var menu: Node = Game.main.mods.menu
	for q: String in ["title", "firm"]: menu.show_page(q); await _wait(0.3); ok(menu.page.find_children("*", "", true, false).size() > 3, "the start page has a page: " + q)
	var m := SmallMode.company(true, 3, DIR); await _wait(0.3); var st := m.station; var f := st.field; var r := m.place.room; var p: Node = Game.player
	ok(st.days and f.t < 6.95 * 3600.0 and m.guide != null, "the first day begins in the morning, with Vera"); ok(r.parts.bed.get_class() == "Area3D" or r.parts.bed is CollisionObject3D, "the bed can be used")
	m.lie_down(); ok(m.night == null, "he does not fall asleep at once in the morning")
	p.sit(r.chair); await _wait(1.6); var me := SmallPlayer.new(f); var g := m.guide; var said: Array = g.said; var n := 0; var lamp := false
	while not f.over() and n < 60 * 220:                        # his work, in quick steps, with real pictures in between
		n += 1
		if st.can_wait() and me.wait <= 0.0 and said.size() >= 3: st.wait(); st._pass(0.1); me.wait = 0.0
		else:
			st.passing = false; for i in 3: me.step(0.1)
		if f.dark() and not f.lamps: r.switch(0, true); lamp = true
		await tree.process_frame
		if n % 1200 == 600 and p.seated != null: p.stand_up()
		elif n % 1200 == 1: p.sit(r.chair)
	ok(f.over(), "the day is over: %s" % SmallField.clock(f.t)); st.passing = false; await _wait(8.0); print("Vera: ", said.size(), " of 12, ", SmallField.clock(f.t)); for q: String in said: print("  ", q)
	ok(said.size() >= 9 and str(said[-1]).begins_with("That was the last"), "Vera has said what was needed, the good night last"); ok(said.size() == 12 or lamp, "the lamps were lit"); ok(f.log.filter(func(l: Dictionary) -> bool: return l.who == SmallField.CENTER and str(l.text).contains("ood night")).size() <= 1, "nobody says good night twice")
	var bank: int = st.co.s.cash; p.stand_up(); await _wait(0.8); m.lie_down(); ok(m.night != null, "he lies down: '%s' %d" % [st.why_awake() + str([f.planes.map(func(a: SmallPlane) -> String: return a.cs + String(a.phase)), f.rescue, f.truck, f.engine, f.birds, f._offered.size(), f.holder]), st.still_to_come()]); if m.night == null: return bad
	await _wait(4.5); ok(m.night.open and st.co.s.day == 2, "the diary is open, and it is the second day"); ok(st.co.s.cash != bank, "the day is settled"); var e := InputEventKey.new(); e.keycode = KEY_SPACE; e.pressed = true; m.night._input(e); await _wait(2.5)
	ok(m.night == null or not is_instance_valid(m.night), "he is up again"); ok(m.guide == null and Game.state == Game.State.SHIFT, "Vera is gone"); ok(f.t < 7.0 * 3600.0 + 60.0 and absf(Sim.hour - f.t / 3600.0) < 0.05 and not f.lamps, "it is morning in the world too: %.2f" % Sim.hour)
	# building: what is ready stands there
	for id: String in ["waiting_room", "isl_radar", "isl_approach"]: f.built.append(id)
	m.place.grown(); await _wait(0.2); var seen := m.place._extra.find_children("*", "MeshInstance3D", true, false).filter(func(q: Node3D) -> bool: return q.visible).map(func(q: Node) -> String: return q.name); seen.sort(); ok(seen == ["isl_approach", "isl_radar", "radar_head", "waiting_room"], "the new buildings stand there: %s" % [seen]); ok(m.place._far_lamps != null, "the approach lamps are there")
	# trouble in the world: truck, fire engine, birds
	f.birds = {"x": 200.0, "from": f.t, "until": f.t + 400.0, "seen": false}; await _wait(0.3); ok(m.place._flock.visible, "the gulls can be seen"); f.birds.until = f.t; await _wait(1.0); ok(m.place._flock.visible and m.place._up > 0.0, "and they fly away"); var at: Vector3 = m.place._engine.position; p.crash_phone(); f.engine.way = [[Vector2(0, 0), ""]]; await _wait(3.0); ok(m.place._engine.position.distance_to(at) > 3.0, "the fire engine drives: %s" % m.place._engine.position)
	Game.end_shift(); await _wait(0.5); ok(Game.state == Game.State.MENU and SmallStation.saved(DIR).day == 2, "home, and the file says the second day"); var s2 := SmallMode.company(false, 0, DIR); await _wait(0.5); ok(s2 != null and s2.station.co.s.day == 2 and s2.guide == null, "and on again"); Game.end_shift(); await _wait(0.3)
	preload("res://career/save_file.gd").erase(DIR, 1); ok(SmallStation.saved(DIR).is_empty(), "the test leaves nothing"); main.queue_free(); await _wait(0.1); return bad
