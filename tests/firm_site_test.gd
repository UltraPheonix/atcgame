extends RefCounted
## What the company has closed can be seen outside, and what it has built, too (field/world/field_site.gd).
var bad: Array[String] = []
func ok(c: bool, what: String) -> void: if not c: bad.append(what)
func run() -> Array:
	var T = load("res://tests/firm_test.gd"); var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var had: Dictionary = Settings.data.duplicate(true); Settings.set_v("boss/taught", true); T.wipe()
	var co: Node = T.company(90000); tree.root.add_child(co); co.save(); co.queue_free(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); for i in 20: await tree.process_frame
	Firm.go_on(T.DIR, T.BAY); var g := 0
	while not Firm.live() and g < 900: await tree.process_frame; g += 1
	if not Firm.live(): return ["the company did not begin"]
	for i in 60: await tree.process_frame
	var f := Firm.it; var w := FieldWorld.new(); main.add_child(w); for i in 20: await tree.process_frame      # the game leaves it out without a screen
	var s := w.site; var af: Node = main.mods.airfield
	var count := func() -> int: return s.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D and not n.is_queued_for_deletion()).reduce(func(a: int, n: MultiMeshInstance3D) -> int: return a + n.multimesh.instance_count, 0)
	var cross := func() -> bool: return s.get_children().any(func(n: Node) -> bool: return n.name.begins_with("Crosses") and not n.is_queued_for_deletion())
	var all: int = count.call(); ok(all > 250, "%d barriers" % all); ok(cross.call(), "no crosses on the closed runway"); ok(s.signs.size() == 2, "the lit crosses"); ok(s.spots.is_empty(), "builders without work")
	Sim.hour = 23.0; af._update_lighting(); ok(af.lights.target[AfLights.RWY_N] == 0.0, "lamps on a runway that is not open"); var cars: int = af.landside.cars[0].multimesh.visible_instance_count
	# nothing stands where planes roll, and no barrier inside an open stand
	for n in s.get_children():
		if not n is MultiMeshInstance3D: continue
		for i in n.multimesh.instance_count:
			var p: Vector3 = n.multimesh.get_instance_transform(i).origin
			for id: String in Airport.stands:
				var q: Dictionary = Airport.stands[id]; if not id in Firm.shut_stands() and absf(p.x - q.x) < 14.0 and absf(p.z - q.z) < 30.0: ok(false, "a barrier stands on the open stand %s: %s" % [id, p])
	# he builds: a digger works there until it is done
	for id: String in ["gates_west", "stands_remote"]: ok(f.co.growth.start(id).get("ok", false), "cannot build " + id)
	for i in 30: await tree.process_frame
	ok(s.spots.size() == 2, "%d building sites" % s.spots.size()); if s.spots.is_empty(): return await _end(main, had, T)
	var r: FieldVehicle = s.spots[0].roller; var x := r.pos; for i in 120: s.advance(0.05, null, w.lights, w.sky)
	ok(r.pos.distance_to(x) > 3.0, "the roller does not roll"); s._arm(s.spots[0].digger, 0.3)
	for id: String in ["gates_west", "stands_remote", "second_runway", "cargo_apron", "gates_wide", "car_park", "workshop"]: f.co.s.projects_done.append(id)
	f.co.s.projects_active.clear(); f._company("projects"); for i in 30: await tree.process_frame
	ok(count.call() == 0 and not cross.call() and s.spots.is_empty() and s.signs.is_empty(), "something is left: %d barriers, %d sites" % [count.call(), s.spots.size()]); ok(s.extra.size() == 3, "no vans before the workshop")
	af._update_lighting(); ok(af.lights.target[AfLights.RWY_N] > 0.0, "the new runway stays dark"); ok(af.landside.cars[0].multimesh.visible_instance_count > cars, "the car park is as empty as before")
	return await _end(main, had, T)
func _end(main: Node, had: Dictionary, T: Variant) -> Array: Game.to_menu(); await (Engine.get_main_loop() as SceneTree).process_frame; main.queue_free(); Settings.data = had; T.wipe(); return bad
