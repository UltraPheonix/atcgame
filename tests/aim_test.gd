extends RefCounted
## Every switch, door and thing in the tower, tried the way a person does it: stand on a free spot, look at it, and see whether the game's own aiming finds it.
## Tests that call use() directly cannot notice a solid box, a frame or a neighbour in front of a switch. This one does.
var f := []
var p: Node
var t: Node3D
var tree: SceneTree
var cap := CapsuleShape3D.new()

func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = cap; q.transform = Transform3D(Basis.IDENTITY, t.to_global(at + Vector3(0, 0.95, 0))); q.collision_mask = 1 | 32
	return t.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _looks_at(eye: Vector3, at: Vector3) -> Object:
	p.camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP if absf((at - eye).normalized().y) < 0.98 else Vector3.RIGHT); p._thing = null; p._aim(); return p._thing

## Middle of a thing's own collision box.
func _middle(n: Node3D) -> Vector3:
	for c in n.get_children(): if c is CollisionShape3D: return c.global_position
	return n.global_position

func _floor(y: float) -> float: return 45.5 if y < 49.3 else 50.0

## "" when somebody can use it, else what is in the way.
func _try(n: Node3D) -> String:
	var at := _middle(n); var l := t.to_local(at); var spots := 0; var blame := {}
	for r in [0.55, 0.7, 0.85, 0.45, 1.0, 1.2, 1.5, 1.8, 2.1]:
		for k in 48:
			var a := TAU * k / 24.0; var s := Vector3(l.x + cos(a) * r, _floor(l.y) if k < 24 else 50.54, l.z + sin(a) * r)          # on the floor, or on the platform of the boss
			if k >= 24 and l.y < 50.54: break
			if not _free(s): continue
			spots += 1; var eye := t.to_global(s + Vector3(0, 1.68, 0))
			if eye.distance_to(at) > 2.5: continue
			if _looks_at(eye, at) == n: return ""
			var hit := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (at - eye) * 1.2, 1 | 4 | 8, [p.get_rid()]))
			if not hit.is_empty(): var w := "%s/%s" % [hit.collider.get_parent().name, hit.collider.name]; blame[w] = blame.get(w, 0) + 1
	for k in TowerLayout.SEATS:            # or from the chair of a desk
		var e: Vector3 = t.seat_transform(StringName(k), true).origin
		if e.distance_to(at) < 2.4:
			var c: Node = t.chairs.get(StringName(k)); var s: Node = c.get_node("Sit") if c else null; var was: int = s.collision_layer if s else 0
			if c: c.collision_layer = 0; s.collision_layer = 0
			await tree.physics_frame; var ok := _looks_at(e, at) == n
			if c: c.collision_layer = 1; s.collision_layer = was
			if ok: return ""
	if spots == 0: return "nowhere to stand"
	var names := blame.keys(); names.sort_custom(func(x, y): return blame[x] > blame[y]); return "behind " + ", ".join(names.slice(0, 3))

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; cap.radius = 0.28; cap.height = 1.75
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	if Game.tower == null or Game.player == null: return ["tower or player did not load"]
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft"]:
		if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; t = Game.tower; p = Game.player; Game.start_shift({"seed": 3, "cold_start": true, "events": false}); Sim.running = false
	for i in 12: await tree.physics_frame
	p.set_process(false); p.set_physics_process(false); p.global_position = t.to_global(Vector3(0, 300, 0))
	var sys: Node = main.mods.get("systems"); var room: Node = sys.room
	var things := {}
	for n in main.find_children("*", "StaticBody3D", true, false) + t.find_children("*", "StaticBody3D", true, false): if n.has_meta("interactable") and n.get_meta("interactable") == n and n.enabled and t.to_local(n.global_position).y > 45.3 and t.to_local(n.global_position).y < 54.4: things[n] = true      # the other floors: floors_aim_test.gd
	# first with everything shut: whatever is not behind a door must be usable at once
	var shut := {}
	for n in things: if n.is_visible_in_tree(): var why: String = await _try(n); if why != "": shut[n] = why
	# then with every door, drawer and cover open
	for q in room.parts.values(): if q is RoomPart and q.enabled and q.kind in ["door", "drawer", "cover"]: q.open(true); q._back = 1e9; q.pose(1.0)
	for i in 6: await tree.physics_frame
	var n_ok := 0; var bad := {}
	for n in things:
		if not is_instance_valid(n): continue
		var why: String = await _try(n) if shut.has(n) or not n.is_visible_in_tree() else ""
		if why == "": n_ok += 1
		else: bad[n] = why
	var by_id := {}
	for id in room.controls: by_id[room.controls[id]] = id
	if sys.get("startup") != null and sys.startup.get("board") != null: for id in sys.startup.board.controls: by_id[sys.startup.board.controls[id]] = id
	print("aim: %d things, %d can be used, %d cannot" % [things.size(), n_ok, bad.size()])
	for n in bad: if not (n is RoomPart and n.kind == "spare" and "spare" in bad[n]): f.append("%s (%s, parent %s) at %s: %s" % [by_id.get(n, n.name), n.prompt if "prompt" in n else "", n.get_parent().name, t.to_local(n.global_position).snappedf(0.01), bad[n]])
	await _screens()
	return f

## Every screen can be touched, at its middle and near its four corners: from a chair or from a free spot on the floor.
func _screens() -> void:
	var n := 0
	for id in t.panels:
		var pn: PanelScreen = t.panels[id]
		if not pn.is_visible_in_tree() or t.to_local(pn.global_position).y < 45.3: continue
		n += 1; var miss := []
		for q in [Vector2(0.5, 0.5), Vector2(0.08, 0.08), Vector2(0.92, 0.08), Vector2(0.08, 0.92), Vector2(0.92, 0.92)]:
			var at: Vector3 = pn.global_transform * Vector3((q.x - 0.5) * pn.size_m.x, (0.5 - q.y) * pn.size_m.y, 0.0); var seen := false; var who := {}
			for k in TowerLayout.SEATS:
				var e: Vector3 = t.seat_transform(StringName(k), true).origin
				if e.distance_to(at) > 4.0 or (e - at).dot(pn.global_basis.z) < 0.0: continue
				var c: Node = t.chairs.get(StringName(k)); var s: Node = c.get_node("Sit") if c else null; var was: int = s.collision_layer if s else 0
				if c: c.collision_layer = 0; s.collision_layer = 0; await tree.physics_frame
				_looks_at(e, at); seen = p._panel == pn; if not seen: who[_first(e, at)] = true
				if c: c.collision_layer = 1; s.collision_layer = was
				if seen: break
			if not seen:
				var l: Vector3 = t.to_local(at); var fl := _floor(l.y)
				for r in [0.8, 1.2, 1.7, 2.4, 3.2]:
					for k in 24:
						if seen: break
						var s2 := Vector3(l.x + cos(TAU * k / 24.0) * r, fl, l.z + sin(TAU * k / 24.0) * r)
						if not _free(s2): continue
						var e: Vector3 = t.to_global(s2 + Vector3(0, 1.68, 0)); if (e - at).dot(pn.global_basis.z) < 0.0: continue
						_looks_at(e, at); seen = p._panel == pn; if not seen: who[_first(e, at)] = true
			if not seen: miss.append("%s behind %s" % [q, who.keys().slice(0, 3)])
		if not miss.is_empty(): f.append("screen %s: %s" % [id, ", ".join(miss)])
	print("aim: %d screens" % n)

func _first(e: Vector3, at: Vector3) -> String:
	var h := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(e, e + (at - e) * 1.1, 1 | 4 | 8, [p.get_rid()]))
	return "nothing" if h.is_empty() else "%s/%s" % [h.collider.get_parent().name, h.collider.name]
