extends RefCounted
## The small airport as the player meets it: from the menu into the room, into the chair, to both computers, a word to a pilot, the switches, the pause, and back to the big tower.
var tree: SceneTree
var bad: Array[String] = []
func ok(c: bool, what: String) -> void: if not c: bad.append(what)
func _wait(s: float) -> void: for i in int(s * 60.0): await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world,tower,player,hud,menu"}; tree.root.add_child(main); await _wait(0.3)
	var big: Node3D = Game.tower; var p: Node = Game.player; ok(big != null, "the big tower stands")
	var m := SmallMode.open(3, 8.0); await _wait(0.3); var r := m.place.room; var f := m.station.field
	ok(Game.state == Game.State.SHIFT, "one is at work"); ok(Game.tower == r and p._tower == r, "the player stands in the small tower"); ok(not big.visible and not big.is_visible_in_tree(), "the big one is asleep"); ok(r.zone_of(p.camera.global_position) == &"cab", "the eyes are in the room"); ok(absf(Sim.hour - 8.0) < 0.1, "the sky has the hour of the small airport: %.2f" % Sim.hour)
	await _wait(0.5); ok(r.zone_of(p.global_position + Vector3.UP) == &"cab" and absf(r.to_local(p.global_position).y - Airport.CAB_FLOOR_Y) < 0.05, "he stands on the floor: %s" % r.to_local(p.global_position))
	p.sit(r.chair); await _wait(1.6); ok(p.seated == r.chair, "he sits"); var eye: Vector3 = r.to_local(p.camera.global_position); ok(eye.distance_to(SmallRoom.seat().origin) < 0.12, "at the desk: %s" % eye); ok(r.to_local(r.chair.global_position).distance_to(Vector3(-0.08, Airport.CAB_FLOOR_Y, -1.52)) < 0.1, "with the chair under him")
	# both screens can be leaned over, and are in front of him
	for id: String in ["small_tower", "small_laptop"]:
		p.focus_panel(id); await _wait(0.8); ok(p.focused_panel_id == id, "leans over " + id); p.unfocus(); await _wait(0.6)
	# a pilot is heard, and gets his answer by key from the desk
	var t := 0.0; while f.waiting().is_empty() and t < 400.0: f.step(0.1); t += 0.1
	var w := f.waiting(); ok(not w.is_empty(), "somebody calls within minutes")
	if not w.is_empty():
		var pc: TowerPc = r.panels["small_tower"].content; pc.choose(w[0].id); var n: int = f.log.size(); await _wait(0.1); var o: Array = f.orders(w[0].id); ok(not o.is_empty(), "there is something to say to him")
		if not o.is_empty(): f.give(w[0].id, o[0]); for i in 300: f.step(0.1)
		ok(f.log.slice(n).any(func(l: Dictionary) -> bool: return l.kind == "you"), "it is said on the frequency")
	# the switches and the things
	r.switch(0, true); ok(f.lamps and m.place._level[0] == 1.0, "the knob lights the runway"); r.switch(0, false); ok(not f.lamps, "and turns it off again")
	p.take_light_gun(); await _wait(0.8); ok(p.gun_on and r.light_gun.global_position.distance_to(p.camera.global_position) < 0.8, "the signal lamp is in the hand"); p.put_light_gun(); await _wait(0.9); ok(r.to_local(r.light_gun.global_position).distance_to(Vector3(-1.05, Airport.CAB_FLOOR_Y + 1.9, -2.35)) < 0.02, "and hangs on its hook again")
	p.drink_coffee(); await _wait(9.0); ok(r.node.mug.visible and r.to_local(r.node.mug.global_position).distance_to(SmallRoom.on_desk(-0.93, 2.42, 0.0, Vector3.ZERO)) < 0.06, "the mug is back on the desk: %s" % r.to_local(r.node.mug.global_position)); p.crash_phone(); await _wait(4.5); ok(r.node.handset.visible and r.to_local(r.node.handset.global_position).distance_to((r.node.handset.get_meta("home") as Transform3D).origin) < 0.02, "the receiver lies on the telephone again")
	p.stand_up(); await _wait(0.8); ok(p.seated == null, "he gets up")
	# he cannot fall out of the room, and can go round the gallery
	for way: Array in [[Vector2(0, 1), 3.0], [Vector2(1, 0), 4.0], [Vector2(0, -1), 5.0], [Vector2(-1, 0), 5.0]]: p.auto_move = way[0]; await _wait(way[1])
	p.auto_move = Vector2.ZERO; var l: Vector3 = r.to_local(p.global_position); ok(maxf(absf(l.x), absf(l.z)) < 4.4 and absf(l.y - Airport.CAB_FLOOR_Y) < 0.1, "he is still up there: %s" % l)
	Game.set_paused(true); var at := f.t; await _wait(0.5); ok(f.t == at and not Sim.running, "the pause holds the small airport"); Game.set_paused(false); await _wait(0.5); ok(f.t > at and not Sim.running, "and it goes on")
	Game.end_shift(); await _wait(0.5); ok(Game.state == Game.State.MENU and Game.small == null and Game.tower == big and big.visible and p._tower == big, "back in the menu with the big tower"); ok(SmallStation.it == null, "nothing is left of the small one")
	main.queue_free(); await _wait(0.1); return bad
