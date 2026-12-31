extends "res://tests/hands_test.gd"
## Chairs that are pushed and people who get up from them, with real physics: nobody gets stuck, nothing hovers or sinks. Doors and things in the hand: hands_carry.
var parts := ["bumped", "get_up"]

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	main = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Bus.toast.connect(func(x, _k): toasts.append(x))
	await frames(6); p = Game.player; t = Game.tower; s = main.mods.systems; room = s.room
	for part in parts:
		var was := f.size(); await call("_" + part); print("  %-12s %s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was)])
	Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame
	return f

func floor_under(at: Vector3, skip: Array) -> float:
	var hit := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.4, 0), at - Vector3(0, 3.0, 0), 1, skip)); return -99.0 if hit.is_empty() else t.to_local(hit.position).y

## Chairs that are pushed: they roll on the floor that is there.
func _bumped() -> void:
	await fresh(); p._place(Transform3D(Basis.IDENTITY, t.to_global(Vector3(3.72, 51.68, 2.38)))); var worst := 0.0; var who := ""; var sat := 0
	for id in t.chairs:
		if t.chairs[id].occupied: sat += 1; continue      # a co-worker sits in it: that one stays where it is
		var c: TowerChair = t.chairs[id]; var home := c.transform; var skip := []; for o in t.chairs.values(): skip.append(o.get_rid())
		skip.append(p.get_rid()); var y0 := c.position.y
		var gap0 := y0 - floor_under(c.global_position, skip); check(absf(gap0) < 0.03, "chair %s stands %.0f cm %s the floor before anybody has touched it" % [id, absf(gap0) * 100.0, "above" if gap0 > 0.0 else "in"])
		var far := 0.0
		for k in 4:
			c.transform = home; await ticks(1)
			for i in 2: c.push(Vector3(sin(k * TAU / 4.0), 0, cos(k * TAU / 4.0)) * 1.6); await ticks(20)
			await ticks(12); var fl := floor_under(c.global_position, skip); var gap := c.position.y - fl
			far = maxf(far, c.position.distance_to(home.origin))
			if absf(gap) > absf(worst): worst = gap; who = "%s pushed %d deg, from %.2f to %s" % [id, k * 90, y0, c.position.snappedf(0.01)]
			check(absf(gap) < 0.06, "chair %s pushed towards %d deg %s the floor by %.0f cm at %s" % [id, k * 90, "hovers over" if gap > 0.0 else "sinks into", absf(gap) * 100.0, c.position.snappedf(0.01)])
		check(far > 0.3, "chair %s does not roll when somebody walks into it (%.2f m)" % [id, far])
		c.transform = home; c.velocity = Vector3.ZERO; c.set_physics_process(false); await ticks(1)
	check(t.chairs.size() - sat >= 6, "only %d of %d chairs are free to be pushed" % [t.chairs.size() - sat, t.chairs.size()])
	print("    %d chairs pushed, %d with somebody in them, worst: %.0f cm, %s" % [t.chairs.size() - sat, sat, worst * 100.0, who])

## Somebody rolls about at random and gets up anywhere: then there must be a way to walk.
func _get_up() -> void:
	await fresh(); var r := RandomNumberGenerator.new(); r.seed = 5; var ids: Array = t.chairs.keys(); var bad := 0
	for n in 8:
		var c: TowerChair = t.chairs[ids[n % ids.size()]]; p.go_to_position(&"APP" if c.position.y < 49.0 else &"TWR"); await ticks(70); p.sit(c); await ticks(60)
		if p.seated != c: check(false, "%s: not sitting" % c.name); continue
		for k in 2: p.yaw = r.randf_range(-PI, PI); p.auto_move = Vector2(0, 1); await ticks(45)
		p.auto_move = Vector2.ZERO; await ticks(12); var where: Vector3 = p.global_position; key(KEY_E, true); key(KEY_E, false); await ticks(70); check(p.seated == null, "%s: E does not get up" % c.name)
		var from: Vector3 = p.global_position; var best := 0.0
		for k in 4: p.yaw = k * TAU / 4.0; p.auto_move = Vector2(0, 1); await ticks(16); p.auto_move = Vector2.ZERO; await ticks(3); best = maxf(best, from.distance_to(p.global_position)); p.global_position = from; p.velocity = Vector3.ZERO; await ticks(1)
		if best < 0.3: bad += 1; check(false, "got up from %s at %s and cannot walk away (%.2f m)" % [c.name, t.to_local(where).snappedf(0.01), best])
		var inside: Vector3 = t.to_local(p.global_position); check(inside.y > 45.3 and inside.y < 51.0 and Vector2(inside.x, inside.z).length() < 8.0, "outside the room after getting up: %s" % inside)
	print("    8 times up, stuck %d times" % bad)
