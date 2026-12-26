extends RefCounted
func run() -> Array:
	var f := []
	var a = Airport
	print("nodes ", a.nodes.size(), " edges ", a.edges.size())
	for s in a.stands:
		for r in ["27L", "09R", "27R", "09L"]:
			for e in a.entries(r):
				if a.push_faces(s, e.node).is_empty(): f.append("no way out of stand %s to %s" % [s, e.name])
	for r in ["27L", "09R", "27R", "09L"]:
		for e in a.exits(r):
			for s in a.stands:
				var rt: Array = a.route(e.taxi_node, a.stands[s].node, {"heading": Units.bearing(a.nodes[e.hold_node].p, a.nodes[e.taxi_node].p)})
				if rt.is_empty(): f.append("no route exit %s -> stand %s" % [e.name, s])
	var t := Time.get_ticks_usec()
	var rt: Array = a.route("K_S5", "H_C1", {"heading": 90.0})
	print("route ", rt, " via ", a.route_names(rt), " crossings ", a.route_crossings(rt), " us ", Time.get_ticks_usec() - t)
	print(a.route_names(a.route("K_S5", "H_A1", {"heading": 90.0})), a.route_names(a.route("K_S5", "H_A1", {"heading": 270.0})), a.route_names(a.route("K_S5", "H_A1", {"heading": 90.0, "via": ["K", "G", "A"]})))
	print(a.route_names(a.route("C_C5", "S15", {"heading": 240.0})))
	var p: PackedVector3Array = a.smooth_path(a.node_points(rt))
	var mx := 0.0
	for i in range(1, p.size() - 1):
		mx = maxf(mx, absf(Units.turn(Units.bearing(p[i - 1], p[i]), Units.bearing(p[i], p[i + 1]))))
	print("path pts ", p.size(), " max kink deg ", mx)
	if mx > 14.0: f.append("path kink %.1f" % mx)
	return f
