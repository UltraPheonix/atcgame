extends RefCounted
## Rolling a chair the way a player does it: real keys, everything loaded, at every desk; then E to get up. Also Q and E on a dial and the trackpad.
var f := []
var tree: SceneTree
var p: Node3D
var t: Node3D

func check(ok: bool, what: String) -> void: if not ok: f.append(what)

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e); Input.flush_buffered_events()

func wait(n: int) -> void: for i in n: await tree.physics_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null
	for i in 6: await tree.process_frame
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.3})
	p = Game.player; t = Game.tower; await wait(10)
	for id in t.chairs:
		var c: TowerChair = t.chairs[id]; var low: bool = t.to_local(c.global_position).y < 49.0
		p.go_to_position(&"APP" if low else &"TWR"); await wait(100)
		p.sit(c); await wait(100); var a: Vector3 = p.global_position; var floor_y: float = Airport.TOWER_POS.y + (c.floor_y if c is FloorChair else 45.5 if low else (50.54 if id == &"BOSS" else 50.0))
		check(p.seated == c, "%s: not sitting" % id); check(absf(a.y - floor_y) < 0.03, "%s: the feet are %.0f cm %s the floor" % [id, absf(a.y - floor_y) * 100.0, "below" if a.y < floor_y else "above"])
		var best := 0.0
		for k in [KEY_S, KEY_A, KEY_D, KEY_W]:
			var from: Vector3 = p.global_position; key(k, true); await wait(45); key(k, false); await wait(30); best = maxf(best, from.distance_to(p.global_position))
		check(best > (0.25 if id == &"BOSS" else 0.5), "%s: the chair rolls only %.2f m" % [id, best]); check(p.seated == c, "%s: rolling made the player get up" % id)
		check(absf(p.global_position.y - floor_y) < 0.03, "%s: rolled off the floor" % id); check(Vector2(c.global_position.x - p.global_position.x, c.global_position.z - p.global_position.z).length() < 0.12, "%s: the chair stays behind" % id)
		print("  %-6s rolls %.2f m, feet %+.0f mm" % [id, best, (a.y - floor_y) * 1000.0])
		key(KEY_E, true); key(KEY_E, false); await wait(80); check(p.seated == null, "%s: E does not get up" % id)
	await _bumps(); await _dials()
	main.queue_free(); await tree.process_frame
	return f

## Somebody bumps into a chair: it rolls, and stays on the floor it stands on (the owner's desk is on a platform).
func _bumps() -> void:
	p.set_physics_process(false); p.global_position = t.to_global(Vector3(0, 300, 0)); await wait(3)
	for id in t.chairs:
		var c: TowerChair = t.chairs[id]
		if not c.is_visible_in_tree() or c is FloorChair: continue
		var home := c.position; var far := 0.0
		for k in 8:
			c.position = home; c.push(Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * 1.6); await wait(70); c.set_physics_process(false)
			far = maxf(far, home.distance_to(c.position)); check(absf(c._ground() - c.position.y) < 0.02 and absf(c.position.y - home.y) < 0.02, "%s: bumped towards %d it stands %.0f cm off its floor" % [id, k * 45, (c.position.y - c._ground()) * 100.0])
		check(far > 0.15, "%s: a bump does not move it" % id); c.position = home

func _dials() -> void:
	var s := Game.main.mods.systems as Node; var bo: Node = s.boards; var n := 0
	for h in s.room.controls.values() + bo.controls.values():
		if not (h is Hw) or not h.dial() or h.blocked != "": continue
		n += 1; var names := "%s (%s)" % [h.noun(), h.kind]
		# middle of the travel, one step each way, by key and by a click on either side
		h.set_value(h.values[1] if h.kind != "knob" else h._snap((h._lo + h._hi) * 0.5), false); var mid: Variant = h.value; h._write = Callable(); h._read = Callable()
		p._thing = h; p._turn(-1); var left: Variant = h.value; check(not Hw.same(left, mid), names + ": Q does not turn it left"); p._turn(1); check(Hw.same(h.value, mid), names + ": E does not turn it back"); p._turn(1); check(not Hw.same(h.value, mid) and not Hw.same(h.value, left), names + ": E does not turn it right"); p._turn_way = 0
		h.set_value(mid, false); h.use_at(Vector2(-0.01, 0)); check(Hw.same(h.value, left), names + ": a click on the left side does not turn it left"); h.use_at(Vector2(0.01, 0)); check(Hw.same(h.value, mid), names + ": a click on the right side does not turn it right")
		for i in 60: h.turn(-1)
		if h.kind != "knob": check(Hw.same(h.value, h.values[0]), names + ": does not stop at the left end"); check(h.sides()[0] == "", names + ": the hint shows something beyond the end")
	p._thing = null; print("  %d dials" % n); check(n > 20, "only %d dials" % n)
