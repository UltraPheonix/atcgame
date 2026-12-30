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
	main.queue_free(); await tree.process_frame; return f
