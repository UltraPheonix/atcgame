extends RefCounted
## Everything one can touch on the lower floors, in the lift and on the roof, tried the way a person does it: stand on a free spot (or sit in the chair),
## look at it, and see whether the game's own aiming finds it. Then: no control inside a solid box, and no two controls inside each other.
var f := []
var p: Node
var t: Node3D
var fl: TowerFloors
var tree: SceneTree
var cap := CapsuleShape3D.new()

func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = cap; q.transform = Transform3D(Basis.IDENTITY, t.to_global(at + Vector3(0, 0.95, 0))); q.collision_mask = 1 | 32; q.exclude = [p.get_rid()]
	return t.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _floor_under(at: Vector3) -> bool:
	return not t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(t.to_global(at + Vector3(0, 0.5, 0)), t.to_global(at + Vector3(0, -0.15, 0)), 1, [p.get_rid()])).is_empty()

func _look(eye: Vector3, at: Vector3) -> void:
	p.camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP if absf((at - eye).normalized().y) < 0.98 else Vector3.RIGHT); p._thing = null; p._panel = null; p._aim()

func _middle(n: Node3D) -> Vector3:
	if n is PanelScreen: return n.global_position
	for c in n.get_children(): if c is CollisionShape3D: return c.global_position
	return n.global_position

func _found(n: Node3D) -> bool: return (p._panel == n and not p._panel_far) if n is PanelScreen else p._thing == n

## "" when somebody can use it, else what is in the way.
func _try(n: Node3D, y: float) -> String:
	var at := _middle(n); var l := t.to_local(at); var spots := 0; var blame := {}
	for r: float in [0.55, 0.7, 0.85, 0.45, 1.0, 1.2, 1.5, 1.8, 2.1]:
		for k in 24:
			var a := TAU * k / 24.0; var s := Vector3(l.x + cos(a) * r, y, l.z + sin(a) * r)
			if not _free(s) or not _floor_under(s): continue
			spots += 1; var eye := t.to_global(s + Vector3(0, 1.68, 0))
			if eye.distance_to(at) > 2.55: continue
			_look(eye, at)
			if _found(n): return ""
			var hit := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (at - eye) * 1.2, 1 | 4 | 8, [p.get_rid()]))
			if not hit.is_empty(): var w := "%s/%s" % [hit.collider.get_parent().name, hit.collider.name]; blame[w] = blame.get(w, 0) + 1
	if spots == 0: return "nowhere to stand"
	var names := blame.keys(); names.sort_custom(func(x: String, z: String) -> bool: return blame[x] > blame[z]); return "behind " + ", ".join(names.slice(0, 3))

func _name(n: Node3D) -> String: return "%s '%s' in %s at %s" % [n.name, n.prompt if "prompt" in n else (n.id if n is PanelScreen else ""), n.get_parent().name, t.to_local(_middle(n)).snappedf(0.01)]

func _touchables(root: Node) -> Array:
	var o := []
	for n in root.find_children("*", "StaticBody3D", true, false): if n.has_meta("interactable") and n.get_meta("interactable") == n and n.enabled and n.is_visible_in_tree(): o.append(n)
	return o

func _shapes(n: Node) -> Array: return n.get_children().filter(func(c: Node) -> bool: return c is CollisionShape3D)

## Controls that sit in something solid or in each other.
func _overlaps(l: StringName, list: Array) -> void:
	var space := t.get_world_3d().direct_space_state
	for n in list:
		if n is TowerChair or n is FixedSeat: continue
		for c: CollisionShape3D in _shapes(n):
			if not c.shape is BoxShape3D: continue
			var buried := 0; var who := ""            # hidden in something solid from front to back
			for e: float in [-0.5, 0.0, 0.5]:
				var q := PhysicsPointQueryParameters3D.new(); q.collision_mask = 1; q.position = c.global_transform * Vector3(0, 0, c.shape.size.z * e); var in_it := false
				for h in space.intersect_point(q, 4): if h.collider != n and n.get_parent() != h.collider: in_it = true; who = "%s/%s" % [h.collider.get_parent().name, h.collider.name]
				buried += int(in_it)
			if buried == 3: f.append("%s: %s lies inside the solid %s" % [l, _name(n), who])
			var s := BoxShape3D.new(); s.size = c.shape.size * 0.92; var w := PhysicsShapeQueryParameters3D.new(); w.shape = s; w.transform = c.global_transform; w.collision_mask = 8; w.exclude = [n.get_rid()]
			for h in space.intersect_shape(w, 8): if h.collider in list and h.collider.get_instance_id() > n.get_instance_id() and not (h.collider is TowerChair) and not (h.collider is FixedSeat): f.append("%s: %s and %s overlap" % [l, _name(n), _name(h.collider)])

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; cap.radius = 0.28; cap.height = 1.75
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	if Game.tower == null or Game.player == null or not main.mods.has("floors"): return ["tower, player or floors did not load"]
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].free(); main.mods.erase(m)
	Game.world = null; t = Game.tower; p = Game.player; fl = main.mods.floors; Game.start_shift({"seed": 3, "events": false, "minutes": 0.0}); Sim.running = false
	for i in 12: await tree.physics_frame
	p.set_process(false); p.set_physics_process(false); var all := 0; var good := 0
	for l: StringName in [&"11", &"10", &"9", &"8", &"7", &"B", &"Roof"]:
		fl.go(l); p.camera.global_position = p.global_position + Vector3(0, 1.68, 0); await tree.process_frame; await tree.process_frame; fl.lift.reset()
		if l != &"Roof": fl.lift.call_to(l); for i in 60 * 14: await tree.physics_frame; if fl.lift.at == l and fl.lift.state == "open": break
		p.global_position = t.to_global(Vector3(0, 300, 0)); fl.set_process(false); var y: float = TowerFloors.FLOOR[l]
		if l != &"Roof" and (fl.lift.at != l or fl.lift.state != "open"): f.append("%s: the lift did not come (%s, %s)" % [l, fl.lift.at, fl.lift.state])
		if fl.level != l: f.append("%s: level %s is shown" % [l, fl.level])
		var list := _touchables(fl)
		for id in FloorLayout.F[TowerFloors.FILES[l]].PANELS: if t.panels.has(id): list.append(t.panels[id])
		if fl.machines != null: list = list.filter(func(n: Node) -> bool: return not fl.machines.is_ancestor_of(n))
		for n: Node3D in list:
			if absf(t.to_local(_middle(n)).y - y - 1.5) > 2.2: continue
			all += 1; fl.lift._wait = 1e9
			var why := _try(n, y)
			if why != "" and n is PanelScreen and t.panel_seat.has(n.id):        # a screen on a desk is used from its chair
				var eye: Transform3D = t.seat_transform(t.panel_seat[n.id], true); _look(eye.origin, _middle(n)); if p._panel == n: why = ""
			if why == "" and n is PanelScreen and t.panel_seat.has(n.id):            # and not only its middle: the whole picture must be free
				var eye: Vector3 = t.seat_transform(t.panel_seat[n.id], true).origin; var free := 0
				for u: float in [-0.45, -0.2, 0.0, 0.2, 0.45]: for v: float in [-0.45, -0.2, 0.0, 0.2, 0.45]: _look(eye, n.global_transform * Vector3(u * n.size_m.x, v * n.size_m.y, 0.0)); free += int(p._panel == n)
				if free < 23: why = "only %d of 25 points of the picture are free" % free
			if why == "": good += 1
			else: f.append("%s: %s: %s" % [l, _name(n), why])
		_overlaps(l, list.filter(func(n: Node) -> bool: return not n is PanelScreen)); fl.set_process(true)
	print("things %d, usable %d" % [all, good]); return f
