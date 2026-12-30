extends RefCounted
## A picture of every ready part of ui/kit.gd, ui/kit_field.gd and ui/kit_labels.gd (docs/screens/KIT.md). --out=dir; without a picture card it only checks that nothing breaks.

class Sheet extends Control:
	var field := KitField.new(); var near := KitField.new(); var labels := KitLabels.new(); var side := KitLabels.new(); var air := KitLabels.new(); var win := KitLabels.new()
	func _ready() -> void:
		var w := Control.new(); w.clip_contents = true; w.position = Vector2(620, 742); w.size = Vector2(470, 240); add_child(w)
		w.draw.connect(func():
			near.look(Rect2(Vector2.ZERO, w.size), Vector2(1550, -350), 600.0); near.draw(w, {"use": ["27L"]}); UiKit.plane(w, near.at(1660, -300), 0.0, UiKit.DEP, near.len_px("E190"), "E190")
			win.begin(); win.add(1, near.at(1660, -300), "BLW769", "holding short", "dep", {"on": true, "col2": UiKit.WAIT, "r": 18.0, "pref": 2}); win.solve(Rect2(4, 34, 462, 202), 1.0, near.solid()); win.draw(w); UiKit.inset(w, Rect2(Vector2.ZERO, w.size), "27L, east end"))
	func _draw() -> void:
		UiKit.glass(self, size); draw_set_transform(Vector2.ZERO)
		# rows
		UiKit.top(self, 600, "Tower", "3 on your frequency")
		UiKit.headline(self, 50, 600, "27R arrivals", "next in 2:46", "spacing 4.1 miles")
		var y := 86.0
		for q in [["arr", "VTX616", "Boeing 747-8", "Stand", "52", "Wake", "Heavy", "Rolling out", "74 kt", ""], ["dep", "BLW769", "Embraer 190", "Route", "W2", "Squawk", "4271", "Ready at A1", "1:19", "wait"], ["dep", "ALB87", "Boeing 787-9", "Route", "N1", "Squawk", "4305", "Taxiing to A1", "A", ""]]:
			UiKit.row(self, Rect2(0, y, 600, UiKit.STRIP_H), [{"head": true, "w": 186, "val": q[1], "cap": q[2]}, {"w": 92, "cap": q[3], "val": q[4]}, {"w": 104, "cap": q[5], "val": q[6]}, {"cap": q[7], "val": q[8], "wait": q[9] == "wait"}], {"side": q[0], "on": q[9] == "wait"}); y += UiKit.STRIP_H
		UiKit.strip(self, Rect2(0, y, 600, UiKit.STRIP_H), {"call": "MBA385", "side": "arr", "a": "Airbus A320", "b": "Holding at M", "pill": "0:53"}); y += UiKit.STRIP_H + 20
		# a form
		y = 440.0; UiKit.headline(self, y, 600, "BLW769", "Bellwether 769", "ready 1:19"); y += 36.0
		for f in [["Order", "Cleared for take-off", {}], ["Runway", "27L", {}], ["Heading", "choose", {"wait": true, "choices": ["runway", "250", "290"], "hot": 1}]]: UiKit.field(self, y, 600, f[0], f[1], f[2]); y += UiKit.FIELD_H
		UiKit.text(self, Vector2(18, y + 38), "Fly", UiKit.S_SAY, UiKit.DIM); var b := UiKit.blank(self, Vector2(62, y + 38), "heading ___", UiKit.KEY_WAIT); UiKit.blank(self, Vector2(b.end.x + 14, y + 38), "runway 27L")
		var x := 18.0; y += 66.0
		for i in 7: UiKit.key(self, Rect2(x, y, 76, 46), ["Off", "On", "Dead", "Wait", "Bad", "Hot", "Down"][i], i); x += 82
		UiKit.bar(self, Rect2(18, y + 62, 270, 10), 0.62, UiKit.ARR); UiKit.bar(self, Rect2(306, y + 62, 270, 10), 0.2, UiKit.BAD)
		var lv := PackedFloat32Array(); for i in 80: lv.append(absf(sin(i * 0.7) * sin(i * 0.13)))
		UiKit.wave(self, Rect2(18, y + 84, 564, 32), lv, 0.7)
		var q := 0.0; for t in AircraftTypes.T: UiKit.plane(self, Vector2(50 + fmod(q, 7.0) * 82.0, 860 + floorf(q / 7.0) * 74.0), 0.0, UiKit.DEP if int(q) % 2 else UiKit.ARR, UiKit.plane_px(t, 56.0), t); q += 1.0
		# the field
		draw_rect(Rect2(608, 0, 2, 1000), UiKit.LINE); draw_set_transform(Vector2(620, 0)); var free := UiKit.top(self, 1180, "Ground radar", "Whole field, 6 moving"); UiKit.lights(self, free[1], 25, [["Primary", UiKit.GO], ["Transponder", UiKit.GO]]); draw_set_transform(Vector2.ZERO)
		field.fit(Rect2(620, 50, 1180, 690)); field.draw(self, {"busy": {"09L/27R": true}, "use": ["27R", "27L"]}); field.ahead(self, "09L/27R", 260.0, false, UiKit.ARR); field.way(self, [Vector3(-1120, 0, -500), Vector3(-1120, 0, -220), Vector3(-700, 0, -220), Vector3(-700, 0, -70)], UiKit.ARR)
		labels.begin()
		for p in [["VTX616", "B748 74 kt", "B748", Vector3(300, 0, -800), 270.0, "arr"], ["MBA385", "A320 cross 27L?", "A320", Vector3(-1120, 0, -520), 180.0, "arr"], ["SNT703", "A321 17 kt", "A321", Vector3(-250, 0, -220), 90.0, "dep"], ["ALB87", "B789 14 kt", "B789", Vector3(850, 0, -220), 90.0, "dep"], ["ALB91", "B789 12 kt", "B789", Vector3(650, 0, -220), 90.0, "dep"], ["BLW769", "E190 ready 1:19", "E190", Vector3(1660, 0, -300), 0.0, "dep"]]:
			var at := field.m(p[3]); UiKit.plane(self, at, field.turn(p[4]), UiKit.side_col(p[5]), field.len_px(p[2]), p[2]); labels.add(p[0], at, p[0], p[1], p[5], {"r": 16.0, "on": p[0] == "BLW769"})
		field.car(self, Vector3(1250, 0, -500)); labels.add("OPS 1", field.at(1250, -500), "OPS 1", "inspecting", "car", {"r": 9.0})
		labels.solve(field.rect.grow(-6), 1.0, field.solid()); labels.draw(self); UiKit.scale_bar(self, Vector2(644, 716), field.s)
		# final from the side
		var r := Rect2(1096, 742, 704, 240); UiKit.final_view(self, r, "Final 27R, miles"); side.begin()
		for p in [["BLW755", 6.1, 2000.0, "142 kt"], ["HBL4046", 9.7, 3000.0, "170 kt"]]: var at := UiKit.final_at(r, p[1], p[2]); UiKit.plane(self, at, -90.0, UiKit.ARR, 28.0); side.add(p[0], at, p[0], p[3], "arr", {"r": 14.0, "pref": 2})
		side.solve(r.grow(-6)); side.draw(self); draw_rect(r, UiKit.LINE, false, 2.0)
		# the air
		var c := Vector2(2190, 440); var box := Rect2(1812, 50, 760, 860); draw_set_transform(Vector2(1812, 0)); UiKit.top(self, 760, "Air radar", "10 miles"); draw_set_transform(Vector2.ZERO)
		UiKit.rings(self, c, 36.0, [2, 4, 6, 8, 10], box); UiKit.compass(self, c, 360.0, box); air.begin()
		for p in [["BLW755", "2,000 142\nE190", Vector2(220, 0), "arr", Vector2(-34, 0)], ["ALB10", "4,100 210\nA359", Vector2(-130, -80), "dep", Vector2(-34, -22)]]:
			var at: Vector2 = c + p[2]; UiKit.trail(self, range(1, 5).map(func(i): return at - p[4] * 0.36 * i), UiKit.side_col(p[3])); draw_line(at, at + p[4], UiKit.side_col(p[3]), 1.6, true); UiKit.target(self, at, UiKit.side_col(p[3])); air.add(p[0], at, p[0], p[1], p[3], {"to": at + p[4], "r": 9.0})
		air.solve(box.grow(-6)); air.draw(self); UiKit.wind(self, Vector2(1880, 930), 46, 270, 9)
		var sx := 1960.0
		for s in [["Wind", "270°", UiKit.ON, "9 kt"], ["Runway 27R", "Occupied", UiKit.ARR, "VTX616"]]: sx += UiKit.status(self, Vector2(sx, 880), s[0], s[1], s[2], 1.0, true, s[3]) + 52.0

func run() -> Array:
	var out := ""; for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var vp := SubViewport.new(); vp.size = Vector2i(2590, 1000); vp.disable_3d = true; vp.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(vp)
	var s := Sheet.new(); s.size = Vector2(2590, 1000); s.theme = UiKit.theme(); vp.add_child(s); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4: await tree.process_frame
	if out != "" and DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png(out + "/kit.png")
	var bad := []
	for t in AircraftTypes.T:
		if Geometry2D.triangulate_polygon(UiKit.shape(t)).is_empty(): bad.append("the outline of %s crosses itself" % t)
	if s.field.back(s.field.m(Vector3(700, 0, -145))).distance_to(Vector3(700, 0, -145)) > 0.1: bad.append("the map does not find its way back")
	for l in [s.labels, s.side, s.air]:
		var q: Array = l.rects.values()
		for i in q.size():
			for j in i: if (q[i] as Rect2).grow(-2.0).intersects(q[j]): bad.append("two labels lie on each other")
	vp.queue_free(); return bad
