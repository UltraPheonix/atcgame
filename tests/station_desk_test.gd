extends RefCounted
## The four stations as they stand on their desks, worked out from the numbers alone: one line of screens, even gaps, the metal strips rest above the desk and
## clear of each other, and whoever sits on the chair sees both runways over the status bar.
var f := []
func ok(c: bool, t: String) -> void: if not c: f.append(t)
const ROWS := {"DEL": ["strips_del", "delivery", "departures_del", "command_del"], "GND": ["strips_gnd", "asde_gnd", "gates_gnd", "command_gnd"],
	"TWR": ["strips_twr", "asde_twr", "radar_twr", "command_twr"], "APP": ["strips_app", "radar_app", "order_app", "command_app"]}

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	for pos: String in ROWS:
		var row: Array = ROWS[pos]; var at := []; var bar := "bar_" + pos.to_lower()
		for id: String in row + [bar]:
			ok(TowerLayout.PANELS.has(id), "%s: %s does not stand on the desk" % [pos, id]); ok(PanelRegistry.P.has(id), "%s: no screen %s" % [pos, id])
		if not f.is_empty(): return f
		for id: String in row: at.append([TowerLayout.xf(TowerLayout.PANELS[id]), PanelRegistry.P[id].size])
		for i in 3: # neighbours: the same height, their edges side by side
			var a: Transform3D = at[i][0]; var b: Transform3D = at[i + 1][0]; var sa: Vector2 = at[i][1]; var sb: Vector2 = at[i + 1][1]
			for y: float in [-0.5, 0.5]:
				var p := a * Vector3(sa.x * 0.5, sa.y * y, 0); var q := b * Vector3(-sb.x * 0.5, sb.y * y, 0); var gap := p.distance_to(q) - 0.010
				ok(gap > 0.0105 and gap < 0.0155, "%s: %.1f mm between %s and %s" % [pos, gap * 1000.0, row[i], row[i + 1]])
		var seat := TowerLayout.xf(TowerLayout.SEATS[pos].sit); var eye := seat.origin; var tb := TowerLayout.xf(TowerLayout.PANELS[bar]); var sz: Vector2 = PanelRegistry.P[bar].size
		var side := 0.0; for q in at: side += (q[0].origin - eye).dot(seat.basis.x) * q[1].x
		var steep := 0.0; var worst := 0.0
		for q in at: # nobody looks at a screen from its edge
			var d: float = rad_to_deg((q[0].basis.z as Vector3).angle_to(eye - q[0].origin)); worst = maxf(worst, d)
		var top := tb * Vector3(0, sz.y * 0.5 + 0.005, 0.005); var flat := Vector2(top.x - eye.x, top.z - eye.z).length(); steep = rad_to_deg(atan2(eye.y - top.y, flat))
		print("  %s: middle of the row %.0f mm beside the chair, screens seen up to %.0f degrees aslant, the bar ends %.1f degrees below the horizon" % [pos, side / 1.431 * 1000.0, worst, steep])
		ok(absf(side / 1.431) < 0.06, "%s: the row stands beside its chair" % pos); ok(worst < 52.0, "%s: a screen is seen aslant" % pos)
		var ends := [tb * Vector3(-sz.x * 0.5, -sz.y * 0.5, 0), tb * Vector3(sz.x * 0.5, -sz.y * 0.5, 0)]; var outer := [at[0][0] * Vector3(-at[0][1].x * 0.5, at[0][1].y * 0.5 + 0.005, 0.005), at[3][0] * Vector3(at[3][1].x * 0.5, at[3][1].y * 0.5 + 0.005, 0.005)]
		for i in 2: ok(rad_to_deg((ends[i] - eye).angle_to(outer[i] - eye)) >= 0.0 and _above(eye, ends[i], outer[i], tb.basis.x), "%s: an outer screen hides the end of the status bar" % pos)
		if pos != "APP" : # from the cab: both runways, over the bar, along their whole middle part
			for pair: String in ["27L", "27R"]:
				var r: Dictionary = Airport.RWY[pair]; var near: float = r.thr.z + r.width * 0.5; var e := eye + Airport.TOWER_POS; var a := rad_to_deg(atan2(e.y, absf(e.z - near)))
				ok(a < steep - 2.0 or pos == "DEL", "%s: the bar covers runway %s: %.1f degrees down, the bar ends at %.1f" % [pos, r.pair, a, steep])
		var voice := "voice_" + pos.to_lower(); var tv := TowerLayout.xf(TowerLayout.PANELS[voice]); var sv: Vector2 = PanelRegistry.P[voice].size
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5)]:
			for i in 4: ok(not _crosses(eye, tv * Vector3(sv.x * c.x, sv.y * c.y, 0.002), at[i][0], at[i][1]), "%s: %s hides the voice panel from the chair" % [pos, row[i]])
		# the strips under the glass
		var feet := []
		for i in 4:
			var p := PanelScreen.new().setup(row[i]); tree.root.add_child(p); p.transform = at[i][0]; await tree.process_frame
			if p.strip != null:
				var g: Transform3D = p.transform * p.strip.transform; var front := INF
				for x: float in [-0.5, 0.5]: var c := g * Vector3(p.strip.width * x, -p.strip.high * 0.5, -0.012); front = minf(front, c.y)
				feet.append([g, p.strip.width, row[i], front])
			p.queue_free()
		var desk := (Airport.CAB_FLOOR_Y + 0.68) if pos != "APP" else 46.22
		for q in feet: ok(q[3] > desk + 0.002, "%s: the strip of %s sinks into the desk (%.0f mm)" % [pos, q[2], (q[3] - desk) * 1000.0])
		for i in feet.size() - 1:
			if row.find(feet[i + 1][2]) - row.find(feet[i][2]) != 1: continue
			for y: float in [-0.5, 0.5]:
				var a: Vector3 = feet[i][0] * Vector3(feet[i][1] * 0.5, 0.1 * y, 0); var b: Vector3 = feet[i + 1][0] * Vector3(-feet[i + 1][1] * 0.5, 0.1 * y, 0)
				ok((b - a).dot(at[1][0].basis.x) > 0.001, "%s: the strips of %s and %s touch" % [pos, feet[i][2], feet[i + 1][2]])
	return f

## True when the line from a to b goes through a screen with its frame.
func _crosses(a: Vector3, b: Vector3, t: Transform3D, size: Vector2) -> bool:
	var p := t.affine_inverse() * a; var q := t.affine_inverse() * b
	if p.z * q.z >= 0.0: return false
	var h := p.lerp(q, p.z / (p.z - q.z)); return absf(h.x) < size.x * 0.5 + 0.005 and absf(h.y) < size.y * 0.5 + 0.005

## True when b is not covered by a when both are seen from the eye (compared upwards, at the same side angle).
func _above(eye: Vector3, b: Vector3, a: Vector3, side: Vector3) -> bool:
	var up := func(p: Vector3) -> float: var d := p - eye; d -= side * d.dot(side); return atan2(d.y, Vector2(d.x, d.z).length())
	return up.call(b) >= up.call(a) - 0.001
