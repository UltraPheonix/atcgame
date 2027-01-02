extends RefCounted
## The machine rooms with their models: is every switch and lamp there, can a person stand in front of it and see it, does it do what it says, and can every
## trouble be repaired with nothing but these switches, or worked round from the remote board? Also: carrying things, levels, a new shift.
var f := []
var s: TowerSystems
var w: TowerWorks
var m: MachineRooms
var tree: SceneTree
var real := false
var shell: Node = null
func ok(c: bool, t: String) -> void: if not c: f.append(t)

const TALL := 1.78
const WIDE := 0.30
const EYE := 1.68
## Walls of tools/make_floors.py: [size, middle]
const WALLS := [[Vector3(4.4, 3.0, 0.14), Vector3(-3.9, 42.7, 1.4)], [Vector3(6.8, 3.0, 0.14), Vector3(3.2, 42.7, 1.4)], [Vector3(0.14, 3.0, 0.7), Vector3(1.0, 42.7, 1.75)], [Vector3(0.14, 3.0, 3.9), Vector3(1.0, 42.7, 5.25)],
	[Vector3(1.2, 3.0, 0.14), Vector3(-1.75, 42.7, 4.05)], [Vector3(1.05, 3.0, 0.14), Vector3(0.5, 42.7, 4.05)], [Vector3(0.14, 3.0, 3.2), Vector3(-2.3, 42.7, 5.6)],
	[Vector3(0.12, 4.2, 0.95), Vector3(3.0, -33.9, 1.47)], [Vector3(0.12, 4.2, 4.0), Vector3(3.0, -33.9, 5.0)], [Vector3(6.0, 4.2, 0.12), Vector3(6.0, -33.9, 1.0)],
	[Vector3(0.36, 4.2, 0.36), Vector3(-5.2, -33.9, -2.85)], [Vector3(0.36, 4.2, 0.36), Vector3(0.95, -33.9, -2.85)], [Vector3(0.36, 4.2, 0.36), Vector3(5.0, -33.9, 0.3)]]

func fresh(cfg := {}) -> void:
	var c := {"seed": 3, "hour": 14.0, "events": false, "dynamic_weather": false, "empty": true}; c.merge(cfg, true)
	Game.start_shift(c); Sim.running = false; w = s.works; m._follow(); go(2.0)
func go(seconds: float, step := 0.5) -> void: for i in int(ceil(seconds / step)): Sim.time += step; s._sim_t = Sim.time; s.advance(step)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for k in ["hud", "composer", "menu", "world", "airfield", "aircraft", "floors"]: if main.mods.has(k): main.mods[k].queue_free(); main.mods.erase(k)
	Game.world = null; s = main.mods["systems"]
	for i in 4: await tree.process_frame
	real = OS.get_environment("REAL") != "" and ResourceLoader.exists("res://floors/floors.gd")          # REAL=1: inside the real rooms of floors/, with their walls and furniture
	if real:
		shell = load("res://floors/floors.gd").new(); main.add_child(shell)
		for i in 4: await tree.process_frame
		shell.set_process(false)          # else it follows the player, who waits high above the tower
	if real:
		m = MachineRooms.it; ok(m != null, "the floors did not build the machine rooms")
		if m == null: return f
	else:
		m = MachineRooms.new().setup(Game.building, Game.tower); (Game.tower if Game.tower != null else main).add_child(m); await tree.process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED; fresh()
	var only: PackedStringArray = OS.get_environment("ONLY").split(",", false)
	for part in ["complete", "words", "overlap", "clipped", "reach", "ways", "aim", "hands", "repairs", "remote", "carry", "levels", "looks"]:
		if not only.is_empty() and not part in only: continue
		var was := f.size(); await call("_" + part); print("  %-10s %s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was)])
	main.process_mode = Node.PROCESS_MODE_INHERIT; Game.to_menu(); await tree.process_frame; m.queue_free(); main.queue_free(); await tree.process_frame; ok(MachineRooms.it == null, "the rooms are still there after they have been freed")
	return f

func _complete() -> void:
	for id in MachinePlaces.PANELS: ok(m.panels.has(id) and m.panels[id].find_children("*", "MeshInstance3D", true, false).size() > 0, "nothing to see of " + id)
	for id in MachinePlaces.PARTS: ok(m.parts.has(id), "no moving piece " + id)
	for id in m.parts: ok(m.parts[id].node.get_child_count() > 0, "the moving piece %s is empty" % id)
	var all := ""
	for id in MachinePlaces.CONTROLS: all += "%s;%s\n" % [MachinePlaces.CONTROLS[id].set, MachinePlaces.CONTROLS[id].get("hold", "")]
	for id in ["flow", "display", "camera"]: ok(all.contains("b.set_server(\"%s\"" % id) and all.contains("b.restart_server(\"%s\")" % id), "no button for the computer " + id)
	for c in ["power.set_pick(", "power.reset_change(", "power.reset_fan(", "power.set_pump(", "power.set_valve(1", "power.set_valve(2", "power.reset_pump(1", "power.reset_pump(2", "power.weak_off(", "b.set_gen2_mode(", "b.reset_gen2(", "water.set_pick(\"pump\"", "water.set_pick(\"chiller\"", "water.set_branch(\"A\"", "water.set_branch(\"B\"",
		"water.set_filling(", "water.set_bleeding(", "water.set_bypass(", "water.clean_filter(", "water.set_fresh(", "fibre.set_backup(", "cards.ease_load(", "radio.stop_sending(", "radio.other_aerial(", "radio.blow(", "radar.set_heat(", "radar.set_refill(", "radar.pick(\"motor\"", "radar.pick(\"channel\"", "radar.pick(\"dryer\"",
		"fire.hold(", "fire.release(", "fire.silence(", "fire.reset()", "fire.set_dampers(", "fire.run_pump(", "fire.reset_pump(", "doors.call_guard(", "masts.set_estimate(", "masts.wash("]: ok(all.contains(c), "no switch for " + c)
	for d in DoorWatch.DOORS: ok(all.contains("doors.lock(\"%s\")" % d), "no button for the door " + d)
	for c in DoorWatch.CAMS: ok(all.contains("doors.wash(\"%s\")" % c), "no button for the camera " + c)
	for e in ["27R", "09L", "27L", "09R"]: ok(all.contains("masts.free_mast(\"%s\")" % e), "no button for the mast " + e)

func _words() -> void:
	for state in ["well", "ill"]:
		if state == "ill":
			for p in w.parts: if p != "house": for k in SystemTrouble.KINDS: if SystemTrouble.KINDS[k].get("part", "") == p and not w.active.has(k) and w.can(k, p): w.begin({"kind": k, "part": p, "opts": {}})
			go(4.0)
		for d in [MachinePlaces.CONTROLS, MachinePlaces.LAMPS]:
			for id in d:
				for k in ["get", "lit", "say", "tell"]:
					if str(d[id].get(k, "")) == "": continue
					var c := m.expression(d[id][k]); ok(c.is_valid(), "%s.%s does not parse" % [id, k]); if c.is_valid(): var r: Variant = c.call(null); ok(r != null and not (k == "tell" and str(r) == ""), "%s.%s gives nothing (%s): %s" % [id, k, state, d[id][k]])
		for id in m.controls: ok(m.controls[id].describe().length() > 6, "%s says nothing" % id); ok(m.controls[id].prompt.length() < 130, "%s talks too much: %s" % [id, m.controls[id].prompt])
		for l in ["10", "B"]:
			level_to(l); m.poll()
			for id in m.things: if MachinePlaces.PANELS[MachinePlaces.THINGS[id].panel].level == l: ok(m.things[id].prompt.length() in range(8, 130), "%s says \"%s\"" % [id, m.things[id].prompt])
	fresh()

# ------------------------------------------------------------------ geometry
static func _box(at: Transform3D, size: Vector3, mid := Vector3.ZERO) -> Array: return [at * mid, at.basis.orthonormalized(), size * 0.5]
static func _touch(a: Array, b: Array) -> bool:
	var d: Vector3 = b[0] - a[0]; var axes := []
	for i in 3: axes.append(a[1][i]); axes.append(b[1][i])
	for i in 3: for j in 3: var c: Vector3 = (a[1][i] as Vector3).cross(b[1][j]); if c.length() > 0.01: axes.append(c.normalized())
	for x: Vector3 in axes:
		var r := 0.0
		for i in 3: r += absf(x.dot(a[1][i])) * a[2][i] + absf(x.dot(b[1][i])) * b[2][i]
		if absf(x.dot(d)) >= r: return false
	return true

func _overlap() -> void:
	var boxes := {}
	for id in m.controls: var h: Hw = m.controls[id]; boxes[id] = [_box(m.xf(MachinePlaces.CONTROLS[id].at), Vector3(h.size.x, h.size.y, 0.03), Vector3(0, 0, 0.016)), MachinePlaces.CONTROLS[id].panel]
	for id in m.lamps: var l: HwLamp = m.lamps[id]; boxes[id + " (lamp)"] = [_box(m.xf(MachinePlaces.LAMPS[id].at), Vector3(l.size.x, l.size.y, 0.02), Vector3(0, 0, 0.011)), MachinePlaces.LAMPS[id].panel]
	for id in m.things: var z: Array = MachinePlaces.THINGS[id].size; boxes[id + " (touch)"] = [_box(m.xf(MachinePlaces.THINGS[id].at), Vector3(z[0], z[1], z[2])), MachinePlaces.THINGS[id].panel]
	var names := boxes.keys()
	for i in names.size(): for j in range(i + 1, names.size()):
		var a: Array = boxes[names[i]]; var c: Array = boxes[names[j]]
		if a[1] == c[1] and _touch(a[0], c[0]) and not ("(touch)" in names[i] + names[j] and "(lamp)" in names[i] + names[j]): f.append("%s: %s and %s overlap" % [a[1], names[i], names[j]])

func solids(l: String) -> Array:
	var o := []; var y: float = MachineRooms.LEVELS[l]
	for q in MachinePlaces.BOXES: if absf(q[1][1] - y) < 4.0 and not String(q[2]).begins_with("held_"): o.append([_box(m.xf(q[1]), Vector3(q[0][0], q[0][1], q[0][2])), q[2]])
	for q in WALLS: if q[1].y > y and q[1].y < y + 4.0: o.append([[q[1], Basis.IDENTITY, q[0] * 0.5], "wall"])
	return o
func inside(p: Vector3, l: String) -> bool:
	if l == "10": return maxf(maxf(absf(p.x), absf(p.z)), (absf(p.x) + absf(p.z)) * 0.7071) < 7.24 - WIDE
	return absf(p.x) < 9.0 - WIDE and absf(p.z) < 7.0 - WIDE
func roomy(p: Vector3, l: String, all: Array) -> bool:
	if not inside(p, l): return false
	var me := [p + Vector3(0, TALL * 0.5 + 0.12, 0), Basis.IDENTITY, Vector3(WIDE * 0.86, TALL * 0.5 - 0.12, WIDE * 0.86)]
	return not all.any(func(q: Array) -> bool: return _touch(me, q[0]))
static func _cuts(a: Vector3, b: Vector3, q: Array) -> bool:
	var o: Vector3 = q[1].transposed() * (a - q[0]); var d: Vector3 = q[1].transposed() * (b - a); return AABB(-q[2], q[2] * 2.0).intersects_segment(o, o + d) != null
func sees(eye: Vector3, at: Vector3, panel: String, all: Array) -> bool: return not all.any(func(q: Array) -> bool: return q[1] != panel and _cuts(eye, at, q[0]))

func _stand(id: String, d: Dictionary, all: Array, far: float) -> void:
	var l: String = MachinePlaces.PANELS[d.panel].level; if l == "11": return
	var t := m.xf(d.at); var y: float = t.origin.y - MachineRooms.LEVELS[l]; ok(y > 0.38 and y < 2.12, "%s is %.2f m above the floor" % [id, y])
	var n: Vector3 = (t.basis.z * Vector3(1, 0, 1)).normalized(); var side := Vector3(n.z, 0, -n.x); var why := "nowhere to stand"
	for k in [0.6, 0.5, 0.75, 0.9, 1.05, 1.2, 1.4, 1.6, far]: for x in [0.0, 0.15, -0.15, 0.3, -0.3, 0.5, -0.5, 0.7, -0.7]:
		if k > far: continue
		var p: Vector3 = Vector3(t.origin.x, MachineRooms.LEVELS[l], t.origin.z) + n * k + side * x
		if not roomy(p, l, all): continue
		why = "something is in the way"; var eye: Vector3 = p + Vector3(0, EYE, 0); var at: Vector3 = t.origin + t.basis.z * 0.03
		if eye.distance_to(at) < 2.3 and (eye - at).normalized().dot(t.basis.z.normalized()) > 0.34 and sees(eye, at, d.panel, all): return
	f.append("%s: %s" % [id, why])
func _reach() -> void:
	var all := {"10": solids("10"), "B": solids("B"), "11": []}
	for id in MachinePlaces.CONTROLS: var d: Dictionary = MachinePlaces.CONTROLS[id]; _stand(id, d, all[MachinePlaces.PANELS[d.panel].level], 1.6)
	for id in MachinePlaces.LAMPS: var d: Dictionary = MachinePlaces.LAMPS[id]; _stand(id, d, all[MachinePlaces.PANELS[d.panel].level], 2.0)
	for id in MachinePlaces.THINGS: var d: Dictionary = MachinePlaces.THINGS[id]; _stand(id, d, all[MachinePlaces.PANELS[d.panel].level], 1.6)

## From the doors to every machine without bumping into anything: a flood over the free floor.
func _ways() -> void:
	for l in ["10", "B"]:
		var all := solids(l); var y: float = MachineRooms.LEVELS[l]; var start := Vector2i(-5 * 5, int(2.7 * 5)) if l == "10" else Vector2i(-4 * 5, 3 * 5); var seen := {start: true}; var q := [start]
		while not q.is_empty():
			var c: Vector2i = q.pop_back()
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var e: Vector2i = c + d
				if not seen.has(e) and roomy(Vector3(e.x * 0.2, y, e.y * 0.2), l, all): seen[e] = true; q.append(e)
		for id in MachinePlaces.PANELS:
			if MachinePlaces.PANELS[id].level != l or id.begins_with("held") or id.begins_with("fill"): continue
			var t := m.xf(MachinePlaces.PANELS[id].at); var near := false
			for e in seen: var v := t.affine_inverse() * Vector3(e.x * 0.2, t.origin.y, e.y * 0.2); if v.z > 0.2 and v.z < 3.2 and absf(v.x) < 1.6: near = true; break
			ok(near, "level %s: one cannot walk to %s" % [l, id])
		ok(seen.size() > 300, "level %s: only %d squares of free floor" % [l, seen.size()])

## Does a cabinet, a frame or a pipe stick into a switch or a lamp? Every triangle of the panel against the space the switch needs.
func _clipped() -> void:
	for panel in MachinePlaces.PANELS:
		var mine := []
		for id in m.controls: if MachinePlaces.CONTROLS[id].panel == panel: mine.append([id, m.xf(MachinePlaces.CONTROLS[id].at), m.controls[id].size])
		for id in m.lamps: if MachinePlaces.LAMPS[id].panel == panel: mine.append([id, m.xf(MachinePlaces.LAMPS[id].at), m.lamps[id].size])
		if mine.is_empty(): continue
		var done := {}; var looked := 0
		for mi: MeshInstance3D in m.panels[panel].find_children("*", "MeshInstance3D", true, false):
			if not mi.has_meta("board"): continue
			var n: Node = mi; var t := Transform3D.IDENTITY; var own := false
			while n != null and not n in m.halls.values(): own = own or n is Hw or n is HwLamp; t = (n as Node3D).transform * t; n = n.get_parent()
			if own: continue
			looked += 1
			for q in mine:
				if done.has(q[0]): continue
				var to: Transform3D = (q[1] as Transform3D).affine_inverse() * t; var half := Vector3(maxf(q[2].x * 0.5 - 0.002, 0.002), maxf(q[2].y * 0.5 - 0.002, 0.002), 0.0); var room := AABB(Vector3(-half.x, -half.y, 0.005), Vector3(half.x * 2.0, half.y * 2.0, 0.022))
				if not (to * mi.get_aabb()).intersects(room): continue
				var planes: Array[Plane] = [Plane(Vector3.RIGHT, room.end.x), Plane(Vector3.LEFT, -room.position.x), Plane(Vector3.UP, room.end.y), Plane(Vector3.DOWN, -room.position.y), Plane(Vector3.BACK, room.end.z), Plane(Vector3.FORWARD, -room.position.z)]
				var v := mi.mesh.get_faces()
				for i in range(0, v.size(), 3):
					var a := to * v[i]; var b := to * v[i + 1]; var c := to * v[i + 2]
					if not AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.0001).intersects(room): continue
					var poly := PackedVector3Array([a, b, c])
					for pl in planes: poly = Geometry3D.clip_polygon(poly, pl); if poly.size() < 3: break
					if poly.size() >= 3: done[q[0]] = String(mi.name); break
		ok(looked > 0, "%s: no mesh to compare with" % panel)
		for id in done: f.append("%s: %s sticks into %s" % [panel, done[id], id])

## Like a person: stand on a free spot, look at the thing with the real camera and see whether the game's own aiming finds it. Calling use_at() cannot
## notice a solid box in front of a switch, this can.
func level_to(l: String) -> void:
	if shell != null: shell._show(StringName(l))
	m.show_level(l)

func _aim() -> void:
	var p: Node3D = Game.player; var t: Node3D = Game.tower
	if p == null or t == null: f.append("no player or no tower to aim with"); return
	fresh(); Game.main.process_mode = Node.PROCESS_MODE_INHERIT; p.set_process(false); p.set_physics_process(false); p.global_position = t.to_global(Vector3(0, 300, 0)); m.set_process(false)
	var walls := StaticBody3D.new(); walls.name = "Walls"; walls.collision_layer = 1; m.add_child(walls)
	if not real: for q in WALLS: var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = q[0]; cs.shape = bx; cs.position = q[1]; walls.add_child(cs)
	var ids := {}
	for id in m.controls: ids[m.controls[id]] = [id, MachinePlaces.CONTROLS[id].panel]
	for id in m.things: ids[m.things[id]] = [id, MachinePlaces.THINGS[id].panel]
	for l in ["10", "B", "11"]:
		level_to(l); m.poll(); m.set_process(false)
		for i in 4: await tree.physics_frame
		for n in ids: if MachinePlaces.PANELS[ids[n][1]].level == l and n.enabled: var why := _use_by_eye(n, p, t, MachineRooms.LEVELS[l], l); if why != "": f.append("%s on %s: %s" % [ids[n][0], ids[n][1], why])
	walls.queue_free(); m.set_process(true); level_to("12"); Game.main.process_mode = Node.PROCESS_MODE_DISABLED; await tree.physics_frame

func _use_by_eye(n: Node3D, p: Node3D, t: Node3D, floor_y: float, l: String) -> String:
	var at := n.global_position; var space := t.get_world_3d().direct_space_state; var cap := CapsuleShape3D.new(); cap.radius = 0.28; cap.height = 1.75; var spots := 0; var blame := {}
	for c in n.get_children(): if c is CollisionShape3D: at = c.global_position
	var o := t.to_local(at)
	for r in [0.6, 0.75, 0.9, 0.45, 1.05, 1.2, 1.5, 1.8, 2.1]: for k in 24:
		var s := Vector3(o.x + cos(TAU * k / 24.0) * r, floor_y, o.z + sin(TAU * k / 24.0) * r); var q := PhysicsShapeQueryParameters3D.new(); q.shape = cap; q.transform = Transform3D(Basis.IDENTITY, t.to_global(s + Vector3(0, 0.95, 0))); q.collision_mask = 1 | 32
		if (l != "11" and not inside(s, l)) or not space.intersect_shape(q, 1).is_empty(): continue
		spots += 1; var eye := t.to_global(s + Vector3(0, EYE, 0)); if eye.distance_to(at) > 2.4: continue
		p.camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP); p._thing = null; p._aim()
		if p._thing == n: return ""
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (at - eye) * 1.2, 1 | 4 | 8, [p.get_rid()]))
		if not hit.is_empty(): var w := "%s/%s" % [hit.collider.get_parent().name, hit.collider.name]; blame[w] = blame.get(w, 0) + 1
	if spots == 0: return "nowhere to stand"
	var names := blame.keys(); names.sort_custom(func(x, y): return blame[x] > blame[y]); return "behind " + ", ".join(names.slice(0, 3))

# ------------------------------------------------------------------ hands
func hw(id: String) -> Hw: return m.controls[id]
func to(id: String, v: Variant) -> void:
	var h := hw(id); h._grace = 0.0; h.poll(false)
	for i in 8:
		if Hw.same(h.value, h._norm(v)): return
		if h.kind == "toggle_guard" and not h.cover_open: h.use_at()
		h.scroll(h.index_of(h._norm(v)) > h.index()) if h.kind in Hw.STEPPED and h.kind != "toggle_guard" else h.use_at()
		h.release(); h._grace = 0.0
	ok(Hw.same(h.value, h._norm(v)), "%s does not go to %s" % [id, v])
func tap(id: String) -> void: var h := hw(id); h.use_at(); h.release(); h._auto = 0.0; h._grace = 0.0
func hold(id: String) -> void: ok(hw(id).opts.get("hold", 0.0) > 0.0, id + " cannot be held"); hw(id).long_press.emit()

func _hands() -> void:
	fresh()
	for id in m.controls:
		var h: Hw = m.controls[id]; var d: Dictionary = MachinePlaces.CONTROLS[id]
		if h.kind in ["button", "mushroom"]: if id != "gas_release": tap(id); if d.has("hold"): hold(id); continue
		if h.kind in ["button", "mushroom"] or d.get == "": continue
		var read := m.expression(d.get); var was: Variant = read.call(null); var vals: Array = h.values if h.kind in Hw.STEPPED else ["off", "on"]
		for v in vals:
			h._grace = 0.0; h.poll(false); to(id, v)
			var now: Variant = read.call(null); ok(Hw.same(h._norm(now), h._norm(v)) or id in ["air_bottle", "fill_valve"], "%s was put to %s, the machine says %s" % [id, v, now])
		to(id, was)
	fresh()

func begin(k: String) -> Dictionary: fresh({"trouble": 0.0}); ok(s.trouble.trigger(k), "cannot start " + k); go(3.0); m.poll(); return w.active.get(k, {})
func ended(k: String, x: Dictionary, most := 90.0) -> void:
	var t := 0.0
	while t < most and not w.over(x): go(1.0); t += 1.0
	ok(w.over(x), "%s is not repaired" % k); go(20.0); ok(not s.trouble.running.any(func(r): return r.kind == k), "%s does not end" % k)

## Every repair with the switches of the room only.
func _repairs() -> void:
	for k in SystemTrouble.KINDS:
		if not SystemTrouble.KINDS[k].has("part"): continue
		var x := begin(k); if x.is_empty(): continue
		match k:
			"line_fails": hold("line_free"); to("line_pick", "B" if x.line == "A" else "A")
			"transformer_hot": tap("fan_reset")
			"fuel_pump": to("fuel_valve1", false); go(1.0); to("fuel_valve1", true); tap("fpump_reset%d" % x.pump)
			"battery_string": m.touch("spare_battery"); to("string_s%d" % x.n, false); m.touch("cells_%d" % x.n); to("string_s%d" % x.n, true)
			"pump_stops": tap("wpump_reset%d" % x.n)
			"chiller_trips": tap("chiller_reset%d" % x.n)
			"water_leak": to("branch_" + x.branch, false); to("fill_valve", true)
			"water_air": to("air_valve", true)
			"water_filter": to("water_bypass", true); tap("filter_wash"); to("water_bypass", false)
			"fibre_cut": for p in x.sites: m.touch("plug_" + p)
			"card_fails": m.touch("spare_card"); m.touch("slot_" + x.card)
			"tx_stuck": hold("tx_key_" + x.pos)
			"aerial_wet": tap("dry_plug")
			"radar_motor": tap("motor_reset%d" % x.n)
			"radar_channel": tap("channel_reset%d" % x.n)
			"radar_air": to("air_bottle", true); tap("dryer_reset%d" % x.n)
			"radar_ice": to("cab_heat", "ON")
			"hall_smoke": to("rack_c_breaker", "off"); tap("fire_silence"); go(70.0); tap("fire_reset"); to("rack_c_breaker", "on")
			"hose_pressure": tap("small_reset"); tap("fire_run_btn")
			"door_open": tap("lock_" + x.door)
			"camera_dirty": tap("wash_" + x.cam)
			"mast_stuck": hold("free_" + x.end)
			"cloud_dirty": tap("cloud_wash")
			_: f.append("nobody repairs " + k)
		ended(k, x)

## And the way round from upstairs.
func _remote() -> void:
	var other := {1: "2", 2: "1"}; var hows := {"line_fails": func(x): to("r_line", "B" if x.line == "A" else "A"), "fuel_pump": func(x): to("r_fuel", other[x.pump]), "battery_string": func(_x): tap("r_weak"), "pump_stops": func(x): to("r_wpump", other[x.n]), "chiller_trips": func(x): to("r_chiller", other[x.n]),
		"water_leak": func(_x): to("r_fresh", true), "water_air": func(_x): to("r_fresh", true), "water_filter": func(_x): to("r_fresh", true), "fibre_cut": func(x): to("r_link", "radar" if "radar" in x.sites else x.sites[0]), "card_fails": func(_x): tap("r_ease"), "radar_motor": func(x): to("r_motor", other[x.n]), "radar_channel": func(x): to("r_channel", other[x.n]),
		"radar_air": func(x): to("r_dryer", other[x.n]), "radar_ice": func(_x): to("r_heat", "ON"), "hose_pressure": func(_x): tap("r_firepump"), "door_open": func(_x): tap("r_guard"), "cloud_dirty": func(_x): to("r_clouds", true)}
	for k in hows:
		var x := begin(k); if x.is_empty(): continue
		hows[k].call(x); var t := 0.0
		while t < 60.0 and not w.ok(x): go(1.0); t += 1.0
		ok(w.ok(x), "%s: the remote board does not help" % k)
	var h := begin("hall_smoke"); if not h.is_empty(): var a: int = w.fire.seconds(); tap("r_hold"); go(5.0); ok(w.fire.gas == "count" and w.fire.held > 0.0 and a > 0, "the gas is not held")

func _carry() -> void:
	fresh(); level_to("10"); var r: SystemRoom = s.room; m.touch("spare_card"); ok(w.hand == "card", "no card in the hand"); m._carried(0.1)
	ok(r == null or r.state.carry == "works", "the equipment room does not know that the hands are full"); m.touch("spare_battery"); ok(w.hand == "card", "two things at once")
	if r != null: r.things.values(); r.parts.spare1.use(null); ok(not r.parts.spare1.taken, "a server module in the same hand"); ok(not r.swap_module("radar_b"), "a card goes into a server")
	m.touch("spare_card"); m._carried(0.1); ok(w.hand == "" and (r == null or r.state.carry == ""), "the card does not go back")
	if r != null: r.parts.spare1.use(null); ok(r.parts.spare1.taken, "cannot take the module"); m.touch("spare_card"); ok(w.hand == "", "a card and a module at once"); r.parts.spare1.use(null)
	level_to("B"); m.touch("spare_battery_b"); ok(w.hand == "battery", "no battery from the workshop"); level_to("10"); m.touch("cells_1"); ok(w.hand == "battery", "a healthy string takes a new battery"); m.touch("spare_battery"); ok(w.hand == "", "cannot put it back on the other shelf")

func _levels() -> void:
	for l in ["12", "11", "10", "9", "8", "7", "B", "Roof"]:
		level_to(l); await tree.process_frame
		ok((m.halls["10"].get_parent() != null) == (l == "10") and (m.halls["B"].get_parent() != null) == (l == "B"), "wrong rooms on level " + l); ok((m.halls["11"].get_parent() != null) == (l in ["11", "12"]), "the remote board on level " + l)
	level_to("10"); var old := w; fresh(); ok(m.works != old and m.works == s.works, "the rooms still look at the old shift"); w.power.set_pick("B"); level_to("B"); hw("line_pick")._grace = 0.0; hw("line_pick").poll(false); ok(hw("line_pick").value == "B", "a switch does not follow the machine")
	# the knobs throw shadows while a battery light burns (HwKit.near_lamp), also those of a room that was out of the world when it went on or off
	var before := HwKit._near
	for on in [false, true, false]:
		level_to("12"); HwKit.near_lamp(tree, on)
		for l in ["10", "B"]:
			level_to(l); var low: Array = m.halls[l].find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.is_in_group("low_switch")); var n := low.filter(func(mi: MeshInstance3D) -> bool: return mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON).size()
			ok(low.size() > 5 and n == (low.size() if on else 0), "level %s, battery light %s: %d of %d knobs throw a shadow" % [l, on, n, low.size()])
	HwKit.near_lamp(tree, before)

## What one sees: fans, cables, puddle, smoke
func _looks() -> void:
	fresh(); level_to("10"); m.poll(); var p: int = w.fibre.port.radar; ok(m.parts["cable_radar_%d" % p].node.visible and not m.parts["cable_radar_%d" % (3 - p)].node.visible, "the cable hangs in the wrong socket")
	m.touch("plug_radar"); ok(m.parts["cable_radar_%d" % (3 - p)].node.visible, "the cable did not move"); w.fire.smoke.hall = 0.6; m.poll(); ok(m.fx._smoke.emitting, "no smoke to see")
	level_to("B"); w.water.puddle = 0.4; m.poll(); ok(m.fx._puddle.visible, "no puddle"); var fan: Node3D = m.parts.t_fan.node; var was := fan.transform; m.set_process(true)
	for i in 5: m._process(0.1)
	ok(not fan.transform.is_equal_approx(was), "the fan of the transformer does not turn"); fresh()
