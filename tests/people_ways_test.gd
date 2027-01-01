extends RefCounted
## The map people walk by: every desk, the coffee, the stairs and the way down to the radar room must be reachable.
func run() -> Array:
	var f := []; var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null
	for i in 6: await tree.physics_frame
	var t: Node3D = Game.tower; var w := People.it.ways; var t0 := Time.get_ticks_usec(); w.work(1e9)
	print("  feeling out: %.0f ms, %d places" % [(Time.get_ticks_usec() - t0) / 1000.0, w.star.get_point_count()])
	for n in ([0, 1, 2, 3] if "--map" in OS.get_cmdline_user_args() else []):
		print("  floor ", n)
		for j in range(-35, 36):
			var s := ""
			for i in range(-35, 36):
				var o: int = w.at.get(Vector3i(i, j, n), -1); var c := " "
				if o >= 0: c = "." if w.star.get_point_weight_scale(o) < 1.5 else ","
				for id in t.chairs: var q: Vector3 = t.to_local(t.chairs[id].global_position); if roundi(q.x / 0.2) == i and roundi(q.z / 0.2) == j and absf(q.y - [50.0, 47.0, 47.0, 45.5][n]) < 0.6: c = String(id)[0]
				if i == 0 and j == 0: c = "+"
				s += c
			if s.strip_edges() != "": print("  ", "%5.1f " % (j * 0.2), s)
	var a := Vector3(1.0, 50.0, -3.6)
	for q in [["coffee", Vector3(4.9, 50, 3.9)], ["ramp desk", Vector3(-4.7, 50, 0.0)], ["approach desk", Vector3(0.6, 45.5, -3.9)], ["lift", Vector3(-5.15, 45.5, 3.5)], ["power desk", Vector3(2.8, 45.5, -2.4)]]:
		t0 = Time.get_ticks_usec(); var p := w.way(a, q[1], w.chairs()); var l := 0.0
		for i in p.size() - 1: l += p[i].distance_to(p[i + 1])
		print("  to the %s: %d corners, %.1f m, %.1f ms %s" % [q[0], p.size(), l, (Time.get_ticks_usec() - t0) / 1000.0, p])
		if p.is_empty(): f.append("no way to the " + q[0])
	f.append_array(_same(w)); main.queue_free(); await tree.process_frame; return f
## What is kept about the chairs closes exactly the places a look at every one of them would, also after one has been moved, and all of it is open again afterwards
func _same(w: PeopleWays) -> Array:
	var f := []; var l := w.chairs(); var us := [[], []]
	for round_ in 3:
		if round_ == 2: l[0][0] += Vector3(0.31, 0.0, -0.17)                # somebody has pushed it
		for c: Array in l:
			var a := _look(w, c[0], c[1]); var b: Array = Array(w._block([c])); a.sort(); b.sort(); if a != b: f.append("the chair at %s closes %s and not %s" % [c[0], b, a])
			if not b.all(func(o: int) -> bool: return w.star.is_point_disabled(o)): f.append("the chair at %s closes nothing" % c[0])
			for o: int in b: w.star.set_point_disabled(o, false)
	for i in 15:
		var t := Time.get_ticks_usec(); for c: Array in l: _look(w, c[0], c[1])
		us[0].append(Time.get_ticks_usec() - t); t = Time.get_ticks_usec(); var off := w._block(l); us[1].append(Time.get_ticks_usec() - t); for o: int in off: w.star.set_point_disabled(o, false)
	for u: Array in us: u.sort()
	print("  %d chairs: every place looked at %.2f / %.2f ms, kept %.2f / %.2f ms (smallest / middle)" % [l.size(), us[0][0] / 1000.0, us[0][7] / 1000.0, us[1][0] / 1000.0, us[1][7] / 1000.0])
	for i in 500: w._block([[Vector3(i * 0.01, 50.0, 0.0), 0.5]]).map(func(o: int) -> void: w.star.set_point_disabled(o, false))
	if w._under.size() > 200: f.append("%d places are kept" % w._under.size())
	return f
func _look(w: PeopleWays, p: Vector3, r: float) -> Array:
	var l := []; var i := roundi(p.x / w.CELL); var j := roundi(p.z / w.CELL); var m := ceili(r / w.CELL)
	for n in 4:
		for x in range(-m, m + 1):
			for z in range(-m, m + 1):
				var o: int = w.at.get(Vector3i(i + x, j + z, n), -1)
				if o < 0 or w.star.is_point_disabled(o): continue
				var q := w.star.get_point_position(o)
				if absf(q.y - p.y) < 0.6 and Vector2(q.x - p.x, q.z - p.z).length() < r: l.append(o)
	return l
