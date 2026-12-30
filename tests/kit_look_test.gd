extends RefCounted
## A picture of every ready part of ui/kit.gd and ui/kit_field.gd (docs/screens/KIT.md). --out=dir; without a picture card it only checks that nothing breaks.

class Sheet extends Control:
	var field := KitField.new(); var near := KitField.new(); var keys: UiKit.Keys
	func _ready() -> void:
		keys = UiKit.Keys.new([{"id": "a", "text": "Whole field"}, {"id": "b", "text": "27L end"}, {"id": "c", "text": "27R end"}, {"id": "d", "text": "Rain", "radio": false}], "a"); keys.place(self); keys.offset_right = -1300; keys.light("d", true); keys.offset_right = -1230
		var win := Control.new(); win.clip_contents = true; win.position = Vector2(640, 712); win.size = Vector2(1180, 250); add_child(win)
		win.draw.connect(func(): near.look(Rect2(Vector2.ZERO, win.size), Vector2(1350, -330), 900.0); near.draw(win, {"use": ["27L"]}); UiKit.plane(win, near.at(1500, -260), 0.0, UiKit.DEP, near.len_px("B748"), "B748"))
	func _draw() -> void:
		UiKit.glass(self, size); draw_set_transform(Vector2.ZERO)
		UiKit.top(self, 600, "Planes", "3 with you")
		UiKit.headline(self, 84, 600, "27R", "landing", "VTX616 on it", UiKit.ARR)
		UiKit.strip(self, Rect2(16, 130, 568, 96), {"call": "VTX616", "side": "arr", "a": "Boeing 747-8", "b": "heavy, to stand 52", "value": "74 kt"})
		UiKit.headline(self, 240, 600, "27L", "take-off", "Free", UiKit.GO)
		UiKit.strip(self, Rect2(16, 286, 568, 96), {"call": "BLW769", "side": "dep", "a": "E190", "b": "at A1", "pill": "Ready 1:19", "on": true})
		UiKit.strip(self, Rect2(16, 386, 568, 96), {"call": "ALB87", "side": "dep", "a": "Boeing 787-9", "b": "taxiing to A1", "quiet": "next", "hot": true})
		var x := 20.0
		for i in 7: UiKit.key(self, Rect2(x, 500, 76, 60), ["Off", "On", "Dead", "Wait", "Bad", "Hot", "Down"][i], i, 1.0, 22); x += 82
		UiKit.text(self, Vector2(28, 630), "runway", UiKit.S_SAY); var b := UiKit.blank(self, Vector2(160, 630), "27L"); UiKit.blank(self, Vector2(b.end.x + 14, 630), "heading ?", UiKit.KEY_WAIT)
		UiKit.bar(self, Rect2(28, 670, 540, 12), 0.62, UiKit.ARR); UiKit.bar(self, Rect2(28, 694, 540, 12), 0.2, UiKit.BAD)
		var lv := PackedFloat32Array(); for i in 80: lv.append(absf(sin(i * 0.7) * sin(i * 0.13)))
		UiKit.wave(self, Rect2(28, 720, 544, 50), lv, 0.7)
		var q := 0.0; for t in AircraftTypes.T: UiKit.plane(self, Vector2(50 + fmod(q, 7.0) * 82.0, 830 + floorf(q / 7.0) * 90.0), 0.0, UiKit.DEP if int(q) % 2 else UiKit.ARR, UiKit.plane_px(t, 62.0), t); q += 1.0
		# maps
		field.fit(Rect2(640, 78, 1180, 620)); field.draw(self, {"busy": {"09L/27R": true}, "use": ["27R", "27L"]}); field.ahead(self, "09L/27R", 100.0, true, UiKit.ARR); field.way(self, [Vector3(-1120, 0, -500), Vector3(-1120, 0, -220), Vector3(-700, 0, -220), Vector3(-700, 0, -70)], UiKit.ARR, 3.0)
		for p in [["A320", Vector3(-400, 0, -220), 90.0, UiKit.DEP], ["B748", Vector3(100, 0, -800), 270.0, UiKit.ARR], ["C172", Vector3(600, 0, -145), 90.0, UiKit.DEP], ["B789", Vector3(1590, 0, -330), 0.0, UiKit.DEP]]: UiKit.plane(self, field.m(p[1]), field.turn(p[2]), p[3], field.len_px(p[0]), p[0])
		UiKit.tag(self, Rect2(Vector2(1350, 560), UiKit.tag_size("BLW769", "ready")), "BLW769", "ready", "dep", true); UiKit.tag(self, Rect2(Vector2(1050, 560), UiKit.tag_size("SNT703", "to A1")), "SNT703", "to A1", "dep")
		UiKit.wind(self, Vector2(700, 1030), 40, 270, 9); var sx := 780.0
		for c in [["Wind", "270 at 9", UiKit.TEXT], ["27R", "Landing, in use", UiKit.ARR], ["27L", "Take-off, free", UiKit.GO]]: sx += UiKit.status(self, Vector2(sx, 980), c[0], c[1], c[2]) + 56.0

func run() -> Array:
	var out := ""; for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var vp := SubViewport.new(); vp.size = Vector2i(1840, 1090); vp.disable_3d = true; vp.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(vp)
	var s := Sheet.new(); s.size = Vector2(1840, 1090); s.theme = UiKit.theme(); vp.add_child(s); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4: await tree.process_frame
	if out != "" and DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png(out + "/kit.png")
	var bad := []
	for t in AircraftTypes.T:
		if Geometry2D.triangulate_polygon(UiKit.shape(t)).is_empty(): bad.append("the outline of %s crosses itself" % t)
	if s.field.back(s.field.m(Vector3(700, 0, -145))).distance_to(Vector3(700, 0, -145)) > 0.1: bad.append("the map does not find its way back")
	vp.queue_free(); return bad
