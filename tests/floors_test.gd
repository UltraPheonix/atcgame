extends RefCounted
## The lower floors: every room and door walked with real physics, the lift to every level and back, a power cut in the lift, doors that never shut on
## anybody, stairs, ladder, every chair and seat, every screen seen from its chair, nothing drawn on floors where nobody is, no hole anywhere.
var f := []
var p: Node
var t: Node3D
var fl: TowerFloors
var tree: SceneTree

func check(ok: bool, what: String) -> void: if not ok: f.append(what)
func frames(n: int) -> void: for i in n: await tree.physics_frame
func loc() -> Vector3: return t.to_local(p.global_position)
func part(n: String) -> void: print("-- %s  (%d wrong so far)" % [n, f.size()])

func walk(x: float, z: float, secs := 9.0, say := true) -> bool:
	var stuck := 0; var last := loc(); var n := 0
	while n < int(secs * 60):
		var l := loc(); var d := Vector2(x - l.x, z - l.z)
		if d.length() < 0.2: p.auto_move = Vector2.ZERO; return true
		p.yaw = atan2(-d.x, -d.y); p.auto_move = Vector2(0, 1); await tree.physics_frame; n += 1
		stuck = stuck + 1 if l.distance_to(last) < 0.004 else 0; last = l
		if stuck > 50: break
	p.auto_move = Vector2.ZERO; if say: f.append("%s: stuck at %s on the way to (%.1f, %.1f), against %s" % [fl.level, loc().snappedf(0.01), x, z, _against()])
	return false

func _against() -> String:
	var q := PhysicsShapeQueryParameters3D.new(); var c := CapsuleShape3D.new(); c.radius = 0.36; c.height = 1.5; q.shape = c; q.transform = Transform3D(Basis(), p.global_position + Vector3(0, 0.95, 0)); q.collision_mask = p.collision_mask; q.exclude = [p.get_rid()]; var o: PackedStringArray = []
	for h in t.get_world_3d().direct_space_state.intersect_shape(q, 6): o.append("%s/%s" % [h.collider.get_parent().name, h.collider.name])
	return ", ".join(o)

func until(q: Callable, secs: float) -> bool:
	for i in int(secs * 60):
		if q.call(): return true
		await tree.physics_frame
	return q.call()

func put(x: float, z: float) -> void: p._place(t.global_transform * Transform3D(Basis(), Vector3(x, TowerFloors.FLOOR[fl.level] + 1.68, z))); await frames(3)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	if Game.tower == null or Game.player == null: return ["tower or player did not load"]
	if not main.mods.has("floors"): return ["floors is not in MODULES of core/main.gd"]
	for m in ["hud", "composer", "world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].free(); main.mods.erase(m)
	Game.world = null; t = Game.tower; p = Game.player; fl = main.mods.floors
	Game.start_shift({"seed": 3, "events": false, "minutes": 0.0}); await frames(20)
	for id in PanelRegistry.standing(): check(t.panels.has(id), "panel missing: " + id)
	check(fl.level == &"12", "starts on level %s" % fl.level); Input.action_press("walk_fast")
	await _levels(); await _rooms(); await _doors(); await _lift(); await _cut(); await _stairs(); await _seats(); await _screens(); await _things()
	Input.action_release("walk_fast"); print("rides %d" % fl.lift.rides); Game.to_menu(); await frames(2); main.queue_free(); await frames(2); return f      # or the next suite finds two towers

func _levels() -> void:
	part("levels: only one is drawn")
	for l: StringName in [&"11", &"10", &"9", &"8", &"7", &"B", &"Roof", &"12"]:
		fl.go(l); await frames(6); check(fl.level == l, "asked for %s, is on %s" % [l, fl.level]); check(absf(loc().y - TowerFloors.FLOOR[l]) < 0.06, "level %s stands at %.2f" % [l, loc().y])
		for k in fl.roots: check(fl.roots[k].visible == (k == l or k == &"Roof" or (k == &"11" and l in [&"12", &"Roof"])), "on %s, floor %s is %s" % [l, k, "drawn" if fl.roots[k].visible else "hidden"])
		var up := l in [&"12", &"11", &"Roof"]; check(t._rooms_shown == up, "on %s the cab is %s" % [l, "drawn" if t._rooms_shown else "hidden"])
		var z: StringName = t.zone_of(p.camera.global_position); check(z == {&"11": &"radar", &"12": &"cab", &"Roof": &"roof", &"B": &"basement"}.get(l, &"level" + String(l)), "zone on %s is %s" % [l, z])

func _rooms() -> void:
	part("sealed: walls, floor and ceiling everywhere"); var space := t.get_world_3d().direct_space_state
	for l: StringName in [&"10", &"9", &"8", &"7", &"B"]:
		fl.go(l); await frames(4); var y: float = TowerFloors.FLOOR[l]; var holes := 0; var first := ""; var x := -9.0
		while x <= 9.0:
			var z := -7.0
			while z <= 7.2:
				var at := Vector3(x, y + 1.2, z); z += 0.6
				if not _in_room(l, at): continue
				for d: Vector3 in [Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3(1, 0, 1).normalized(), Vector3(-1, 0, 1).normalized(), Vector3(1, 0, -1).normalized(), Vector3(-1, 0, -1).normalized()]:
					var q := PhysicsRayQueryParameters3D.create(t.to_global(at), t.to_global(at + d * 21.0), 1 | 32); q.hit_from_inside = true
					if space.intersect_ray(q).is_empty(): holes += 1; if first == "": first = "%s towards %s" % [at.snappedf(0.1), d.snappedf(0.1)]
			x += 0.6
		check(holes == 0, "level %s: %d rays leave the building, first at %s" % [l, holes, first])

func _in_room(l: StringName, at: Vector3) -> bool:
	if l == &"B": return absf(at.x) < 8.7 and absf(at.z) < 6.7 and not (at.z > 4.0 and at.x < -2.2)
	if at.z > 3.95 and at.x < -2.4: return false
	return Vector2(at.x, at.z).length() < 6.7 and absf(at.x) + absf(at.z) < 9.6

func _doors() -> void:
	part("doors and rooms")
	for l: StringName in [&"10", &"9", &"8", &"7"]:
		fl.go(l); await frames(4); check(await walk(-3.2, 2.6), "lobby of %s" % l)
		for q in [["big", Vector2(-1.0, 2.3), Vector2(-1.0, 0.3)], ["se", Vector2(0.2, 2.7), Vector2(1.9, 2.7)], ["sw", Vector2(-0.6, 3.2), Vector2(-0.6, 4.9)]]:
			var key: String = "%s_%s" % [l, q[0]]; if not fl.things.doors.has(key): f.append("no door " + key); continue
			var d: Dictionary = fl.things.doors[key]; check(await walk(q[1].x, q[1].y), "to the door " + key)
			check(not await walk(q[2].x, q[2].y, 1.2, false), "%s: walked through the shut door" % key); await put(q[1].x, q[1].y)
			fl.things.push_door(key); check(await until(func() -> bool: return d.k >= 1.0, 2.0), key + " does not open")
			await walk(q[2].x, q[2].y); check(not d.open == false, key + " shut while somebody stands in it"); await walk(q[1].x, q[1].y); await put(-3.2, 2.6)
			check(await until(func() -> bool: return d.k <= 0.0, 10.0), key + " does not shut by itself")

func _ride(to: StringName) -> float:
	var n := 0; fl.lift.call_to(to)
	while (fl.level != to or fl.lift.state != "open") and n < 60 * 20: await tree.physics_frame; n += 1
	return n / 60.0

func _board() -> bool:
	fl.lift.call_to(fl.level); if not await until(func() -> bool: return fl.lift.at == fl.level and fl.lift.state == "open", 14.0): f.append("the lift does not come to %s (%s at %s)" % [fl.level, fl.lift.state, fl.lift.at]); return false
	return await walk(-5.15, 3.3) and await walk(-5.15, 4.95)

func _lift() -> void:
	part("the lift: every level and back"); fl.go(&"11"); await frames(4); await put(-5.15, 3.0)
	check(not await walk(-5.15, 4.9, 1.2, false), "walked through the shut lift doors"); await put(-5.15, 3.0)
	if not await _board(): return
	for l: StringName in [&"10", &"9", &"8", &"7", &"B", &"11", &"7", &"9", &"B", &"11"]:
		var s := await _ride(l); check(fl.level == l, "lift: asked for %s, is on %s" % [l, fl.level]); check(s > 5.0 and s < 15.0, "ride to %s takes %.1f s" % [l, s]); check(absf(loc().y - TowerFloors.FLOOR[l]) < 0.08, "after the ride to %s feet are at %.2f" % [l, loc().y])
		check(fl.lift.inside(), "fell out of the lift on %s: %s" % [l, loc()]); check(t.zone_of(p.camera.global_position) == &"lift", "zone in the lift: %s" % t.zone_of(p.camera.global_position))
		if l in [&"10", &"B"]: await walk(-5.15, 3.2); check(fl.level == l, "stepped out on %s, level %s" % [l, fl.level]); await walk(-5.15, 4.95)
	part("the doors wait for whoever stands in them"); await walk(-5.15, 4.05); fl.lift.queue.append(&"8"); await frames(60 * 5)
	check(fl.lift.doors > 0.9, "doors close on the player: %.2f" % fl.lift.doors); await walk(-5.15, 2.9); await until(func() -> bool: return fl.lift.at == &"8" and fl.lift.state == "open", 18.0); check(fl.lift.at == &"8" and fl.level == &"11", "the empty lift went to %s, player on %s" % [fl.lift.at, fl.level])

func _cut() -> void:
	part("electricity gone in the lift"); fl.go(&"9"); await frames(4); await put(-5.15, 3.0); if not await _board(): return
	var b: Building = Game.building; fl.lift.call_to(&"8"); await until(func() -> bool: return fl.lift.state == "moving", 8.0); await frames(60); var was: Variant = b.breakers.get("lift"); b.breakers["lift"] = "off"; await frames(20)
	if TowerLift.live(): b.set_breaker("lift", false) if b.has_method("set_breaker") else null; await frames(20)
	check(not TowerLift.live(), "could not take the electricity from the lift"); check(fl.lift.state == "stuck", "without electricity the lift is " + fl.lift.state)
	check(await until(func() -> bool: return fl.lift.state == "open", 12.0), "nobody gets out: " + fl.lift.state); check(fl.level in [&"9", &"8"], "rescued to %s" % fl.level); check(await walk(-5.15, 3.0), "cannot leave the dark lift")
	await frames(60 * 12); check(fl.lift.state == "open", "dark lift shuts its doors"); b.breakers["lift"] = was; await frames(30); check(TowerLift.live(), "electricity does not come back")

func _stairs() -> void:
	part("stairs and ladder")
	for q in [[&"11", &"10"], [&"10", &"9"], [&"9", &"8"], [&"8", &"7"], [&"7", &"B"], [&"B", &"7"], [&"7", &"8"], [&"8", &"9"], [&"9", &"10"], [&"10", &"11"]]:
		fl.go(q[0]); await frames(5); fl.walk(q[1]); check(await until(func() -> bool: return fl.level == q[1] and not p._gliding, 9.0), "stairs %s to %s" % q); await frames(20); check(absf(loc().y - TowerFloors.FLOOR[q[1]]) < 0.06, "stairs to %s end at %.2f" % [q[1], loc().y]); check(await walk(-3.2, 2.7), "blocked at the stairs of %s" % q[1])
	fl.climb(true); await until(func() -> bool: return fl.level == &"Roof" and not p._gliding, 6.0); await frames(20); check(absf(loc().y - 54.66) < 0.07, "roof at %.2f" % loc().y); check(t.zone_of(p.camera.global_position) == &"roof", "zone on the roof"); fl.climb(false); await until(func() -> bool: return fl.level == &"12" and not p._gliding, 6.0); await frames(20); check(absf(loc().y - 49.05) < 0.12, "walkway at %.2f" % loc().y)

func _seats() -> void:
	part("chairs and seats"); var n := 0; var rolls := 0
	for l: StringName in [&"9", &"8", &"7", &"B", &"Roof"]:
		fl.go(l); await frames(4); var d: Dictionary = FloorLayout.F[TowerFloors.FILES[l]]
		for id in d.CHAIRS.map(func(c: Array) -> String: return c[0]) + d.SITS.keys():
			var ch: Node = t.chairs.get(StringName(id)); if ch == null: ch = fl.roots[l].get_node_or_null("Seat_" + String(id))
			if ch == null: f.append("no seat " + id); continue
			p.sit(ch); await until(func() -> bool: return not p._gliding, 3.0); await frames(6); check(p.seat != null if "seat" in p else true, "cannot sit on " + id); check(fl.level == l, "%s: sitting changes the level to %s" % [id, fl.level]); p.stand_up(); await until(func() -> bool: return not p._gliding, 3.0); await frames(12); n += 1
			check(absf(loc().y - TowerFloors.FLOOR[l]) < 0.12, "%s: stands up at height %.2f" % [id, loc().y]); check(_free(), "%s: stands up inside something at %s" % [id, loc().snappedf(0.01)])
			if ch is FixedSeat: continue
			p.sit(ch); await until(func() -> bool: return not p._gliding, 3.0); await frames(50); var was: Vector3 = p.global_position; var far := 0.0; rolls += 1          # W A S D rolls it, whichever side is free
			for v: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]: p.auto_move = v; await frames(50); p.auto_move = Vector2.ZERO; await frames(30); far = maxf(far, was.distance_to(p.global_position))
			check(far > 0.25 and p.seated == ch, "%s: the chair rolls only %.2f m" % [id, far]); p.stand_up(); await until(func() -> bool: return not p._gliding, 3.0); await frames(6); check(_free() and absf(loc().y - TowerFloors.FLOOR[l]) < 0.12, "%s: after rolling, stands up at %s" % [id, loc().snappedf(0.01)])
	print("seats ", n, ", chairs rolled ", rolls)

func _free() -> bool:
	var q := PhysicsShapeQueryParameters3D.new(); var c := CapsuleShape3D.new(); c.radius = 0.24; c.height = 1.6; q.shape = c; q.transform = Transform3D(Basis(), p.global_position + Vector3(0, 0.95, 0)); q.collision_mask = 1; q.exclude = [p.get_rid()]; return t.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _screens() -> void:
	part("screens from their chairs"); var space := t.get_world_3d().direct_space_state
	for l: StringName in [&"9", &"8", &"7"]:
		fl.go(l); await frames(4); var d: Dictionary = FloorLayout.F[TowerFloors.FILES[l]]
		for id in d.PANELS:
			var pan: Node3D = t.panels[id]; var near: String = t.panel_seat.get(id, ""); check(near != "", "no place to look at " + id); p._place(t.seat_transform(near, not near.begins_with("VIEW_"))); await frames(2)
			p.focus_panel(id); await until(func() -> bool: return not p._gliding, 3.0); await frames(45); check(fl.level == l, "%s: looking at it changes the level to %s" % [id, fl.level])
			var eye: Vector3 = p.camera.global_position; var q := PhysicsRayQueryParameters3D.create(eye, pan.global_position + pan.global_basis.z * 0.03, 1); q.exclude = [p.get_rid()]; var h := space.intersect_ray(q); check(h.is_empty(), "%s is blocked by %s (seat %s)" % [id, h.collider.get_parent().name + "/" + h.collider.name if h else "", near])
			var facing := (eye - pan.global_position).normalized().dot(pan.global_basis.z.normalized()); check(facing > 0.45, "%s is seen from the side: %.2f" % [id, facing]); check(p.camera.is_position_in_frustum(pan.global_position), "%s is not in the picture" % id)
			p.unfocus(); await until(func() -> bool: return not p._gliding, 3.0); await frames(4)

func _things() -> void:
	part("things to touch"); var th := fl.things; fl.go(&"8"); await frames(4)
	for i in 4: th._throw(); await frames(30)
	check(th.darts.size() == 0, "the fourth throw takes the darts out"); th._kick(); await frames(60 * 4); check(th.goals[0] + th.goals[1] == 1, "table football: %s" % [th.goals]); th._lock(); await frames(60); check(th.locker_open, "locker")
	for q in [[Vector2(0, 0), 50], [Vector2(0, 0.20), 0], [Vector2(0, 0.177), 40], [Vector2(0, 0.108), 60], [Vector2(0.14, 0), 6], [Vector2(0, -0.14), 3]]: check(TowerThingsPoints(q[0]) == q[1], "darts: %s gives %d instead of %d" % [q[0], TowerThingsPoints(q[0]), q[1]])
	for w in ["phone_MON_NET", "phone_MON_POWER", "phone_MON_CAM", "phone_MON_FIELD", "phone_TRAIN", "phone_OFFICE"]: th._phone(p, w)
	var n := 0; for l in fl.roots: n += fl.roots[l].find_children("*", "Interactable", true, false).size()
	print("things to touch: ", n)

func TowerThingsPoints(v: Vector2) -> int: return FloorThings.dart_points(v)
