extends "res://tests/startup_test.gd"
## The cold start the way a person plays it: walk to a free spot, look at the switch, and press E or Q (or click). Nothing is moved directly.
## Whatever a solid box, a shut door or a wrong key makes impossible fails here, with the name of the thing in the way.
var p: Node
var cap := CapsuleShape3D.new()
var presses := 0
var steps := 0
var doors := {}                          ## door -> how often it had to be opened first
var stuck := {}
var click := false                       ## true: with the mouse instead of the keys

func _event(action: String, down: bool) -> InputEventKey:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey: var k: InputEventKey = e.duplicate(); k.pressed = down; return k
	return null
func _tap(action: String) -> void: presses += 1; p._unhandled_input(_event(action, true)); p._unhandled_input(_event(action, false))

func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = cap; q.transform = Transform3D(Basis.IDENTITY, Game.tower.to_global(at + Vector3(0, 0.95, 0))); q.collision_mask = 1 | 32
	return Game.tower.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

## Stands somewhere sensible and looks at the thing. False if no spot works.
func _face(n: Node3D) -> bool:
	var at := n.global_position
	for c in n.get_children(): if c is CollisionShape3D: at = c.global_position
	var l: Vector3 = Game.tower.to_local(at); var fl := 45.5 if l.y < 49.3 else 50.0
	for r in [0.7, 0.55, 0.85, 1.0, 1.2, 1.5]:
		for k in 24:
			var a := TAU * k / 24.0; var s_ := Vector3(l.x + cos(a) * r, fl, l.z + sin(a) * r)
			if not _free(s_): continue
			var eye: Vector3 = Game.tower.to_global(s_ + Vector3(0, 1.68, 0)); p.global_position = Game.tower.to_global(s_)
			p.camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP); p._thing = null; p._panel = null; p._aim()
			if p._thing == n: return true
	return false

func _reach(id: String) -> bool:
	var h := hw(id)
	if _face(h): return true
	for q in s.room.parts:                 # behind a door? A person opens it first
		var d: Variant = s.room.parts[q]
		if d is RoomPart and d.kind in ["door", "cover"] and d.enabled and not d.opened and d.global_position.distance_to(h.global_position) < 2.6:
			if not _face(d): continue
			_tap("use"); if not d.opened: continue
			d.pose(1.0); d.force_update_transform()
			if _face(h): doors[q] = int(doors.get(q, 0)) + 1; return true
			_face(d); d.open(false); d.pose(0.0); d.force_update_transform()
	return false

func put(id: String, v: Variant = true) -> bool:
	var h := hw(id); toasts.clear(); steps += 1
	if h.kind != "button": h._grace = 0.0; h.poll(false)
	if h.kind == "button" and h._read.is_valid() and h._read.call() == v: return true
	if not _reach(id):
		if not stuck.has(id): stuck[id] = true; var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p.camera.global_position, h.global_position, 1 | 4 | 8, [p.get_rid()])); check(false, "%s cannot be reached, in the way: %s" % [id, hit.collider.name if not hit.is_empty() else "nothing"])
		return false
	if h.kind == "button":
		_tap("use"); h.release(); return true
	for i in 1000 if h.kind == "knob" else 30:
		if h.kind == "knob" and absf(float(h.value) - float(v)) < h._step * 0.5: return true
		if h.kind != "knob" and Hw.same(h.value, h._norm(v)): return Hw.same(h._read.call(), h._out()) if h._read.is_valid() else true
		if p._thing != h: p._aim()
		if h.dial():
			var way := 1 if h.kind == "knob" and float(v) > float(h.value) or h.kind != "knob" and h.values.find(h._norm(v)) > h.values.find(h.value) else -1
			_tap("use" if way > 0 else "turn_left")
		else: _tap("use")
	check(false, "%s does not get to %s with E and Q, it stays at %s" % [id, v, h.value]); return false

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; cap.radius = 0.28; cap.height = 1.75
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; p = Game.player; s = main.mods.systems; fi = main.mods.field; Bus.toast.connect(func(x, _k): toasts.append(x))
	for i in 5: await tree.process_frame
	bo = s.boards; s.set_process(false); fi.set_process(false); Game.tower.set_process(false); p.set_process(false); p.set_physics_process(false)
	fresh(); for i in 4: await tree.physics_frame
	check(u.quiet(), "it does not begin in the dark"); check(Game.state == Game.State.SHIFT, "no shift")
	var hint := func() -> String: var n: Dictionary = u.status().next; return str(n.get("text", ""))
	power(); check(u.group_done("power"), "power is not complete: %s" % [u.missing().slice(0, 2)]); check("door" in hint.call(), "the hint does not mention the door: " + hint.call())
	computers(); check(u.group_done("computers"), "computers: %s" % [u.missing().slice(0, 2)])
	for part in [radios, weather, radar, lights, beams, checks]: part.call()
	check(u.missing().is_empty(), "still missing: %s" % [u.missing()]); put("open"); check(u.is_open, "the tower does not open: %s" % [toasts])
	print("  %d switches, %d presses, doors opened first: %s, open: %s" % [steps, presses, doors, u.is_open])
	Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame
	return f
