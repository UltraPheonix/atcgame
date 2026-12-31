extends RefCounted
## The metal strips under the screens (core/control_strip.gd) on a flat grey desk: do they fit, do they turn, does the screen hear it. With a display also a picture:
##   xvfb-run -a godot --path . --rendering-method forward_plus --resolution 1600x900 res://tests/runner.tscn -- --suite=strip_look --out=DIR [--ids=strips_twr,asde_twr] [--night]
class Demo extends Control:
	var log_ := []; var v := {"show": "mine", "view": "field", "zoom": 0.4, "labels": true, "routes": true, "range": 10, "rain": false, "vol": 0.6, "head": 270.0}
	func say(what: String, x: Variant = null) -> void: log_.append([what, x])
	func got(k: String) -> Callable: return func() -> Variant: return v[k]
	func put(k: String) -> Callable: return func(x: Variant) -> void: v[k] = x; say(k, x)
	func controls() -> Array:
		match str(get_meta("which")):
			"0": return [{"kind": "list", "id": "pick", "text": "Turn: next plane", "write": func(by: int) -> void: say("pick", by), "press": func() -> void: say("press")}, {"kind": "turn", "id": "show", "text": "Show", "names": ["Mine", "All", "Later"], "values": ["mine", "all", "later"], "read": got("show"), "write": put("show")}, {"kind": "key", "id": "sort", "text": "Sort", "press": func() -> void: say("sort")}, {"kind": "bright"}]
			"1": return [{"kind": "turn", "id": "view", "text": "View", "names": ["27R", "Field", "27L", "Gates", "Follow"], "values": ["27R", "field", "27L", "gates", "follow"], "read": got("view"), "write": put("view")}, {"kind": "knob", "id": "zoom", "text": "Zoom", "read": got("zoom"), "write": put("zoom")}, {"kind": "list", "id": "move", "size": "m", "text": "Move", "write": func(by: int) -> void: say("move", by)}, {"kind": "switch", "id": "labels", "text": "Labels", "read": got("labels"), "write": put("labels")}, {"kind": "switch", "id": "routes", "text": "Routes", "read": got("routes"), "write": put("routes")}, {"kind": "bright"}]
			"2": return [{"kind": "turn", "id": "range", "text": "Range, miles", "values": [5, 10, 20, 40], "read": got("range"), "write": put("range")}, {"kind": "switch", "id": "rain", "text": "Rain", "read": got("rain"), "write": put("rain")}, {"kind": "switch", "id": "labels", "text": "Labels", "read": got("labels"), "write": put("labels")}, {"kind": "bright"}]
		var k := []; for t in ["Roger", "Stand by", "Say again", "Light signal", "Erase all"]: k.append({"id": t.to_lower(), "text": t, "press": say.bind(t), "dim": func() -> bool: return t == "Light signal"})
		return [{"kind": "keys", "id": "words", "keys": k}, {"kind": "bar", "id": "say_it", "text": func() -> String: return "Say it", "note": "Space key", "ready": got("rain"), "press": say.bind("sent")}, {"kind": "knob", "id": "vol", "text": "Volume", "read": got("vol"), "write": put("vol")}]

func run() -> Array:
	var bad := []; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	var st := Node3D.new(); tree.root.add_child(st); var x := -0.78; var strips := []; var demos := []
	for i in 4:
		var sz: Vector2 = [Vector2(0.27, 0.42), Vector2(0.531, 0.42), Vector2(0.342, 0.42), Vector2(0.387, 0.42)][i]
		var d := Demo.new(); d.set_meta("which", str(i)); demos.append(d)
		var p := PanelScreen.new(); p.id = "demo%d" % i; p.size_m = sz; p.content = d; p.machine = Machine.new().setup("demo", {}, Vector2(100, 100)); p.on_screen = VisibleOnScreenNotifier3D.new(); p.add_child(p.on_screen); p.add_child(p.machine); p.add_child(d); d.visible = false
		st.add_child(p); p.set_process(false); p.position = Vector3(x + sz.x * 0.5, 0.36, 0); x += sz.x + 0.043; var s := ControlStrip.for_panel(p, {"tilt": 0.0}); p.strip = s; p.add_child(s); strips.append(s)
	for i in 3: await tree.process_frame
	# nothing may touch its neighbour or leave the plate
	for s: ControlStrip in strips:
		var l := s.items.keys()
		for i in l.size():
			var h: Hw = s.items[l[i]]; var r: Rect2 = h.look.get_meta("rect"); r.position += Vector2(h.position.x, h.position.y)
			if not Rect2(-s.width * 0.5 + 0.003, -s.high * 0.5 + 0.003, s.width - 0.006, s.high - 0.006).encloses(r): bad.append("%s %s leaves the plate: %s" % [s.panel.id, l[i], r])
			for j in i:
				var g: Hw = s.items[l[j]]; var q: Rect2 = g.look.get_meta("rect"); q.position += Vector2(g.position.x, g.position.y)
				if q.grow(-0.0002).intersects(r.grow(-0.0002)): bad.append("%s: %s touches %s" % [s.panel.id, l[i], l[j]])
	# both ways
	var s0: ControlStrip = strips[0]; s0.control("pick").turn(1); s0.control("pick").turn(1); s0.control("pick").turn(-1); s0.control("pick").push(); s0.control("show").turn(1); s0.press_key(1); s0.control("sort").release()
	if demos[0].log_ != [["pick", 1], ["pick", 1], ["pick", -1], ["press", null], ["show", "all"], ["sort", null]]: bad.append("strip 0 said %s" % [demos[0].log_])
	demos[0].v.show = "later"; s0.control("show")._grace = 0.0; s0.control("show").poll(); if s0.control("show").value != "later": bad.append("the switch does not follow the screen")
	var s3: ControlStrip = strips[3]; if s3.keys.size() != 5 or not s3.press_key(3) or demos[3].log_ != [["Say again", null]]: bad.append("number key 3 said %s" % [demos[3].log_])
	if s3.main_id != "say_it": bad.append("Space should press the bar, not " + s3.main_id)
	var dark: Array = s3._said.say_it.duplicate(); demos[3].v.rain = true; s3._say_states(); if dark != [false, "Say it"] or s3._said.say_it != [true, "Say it"]: bad.append("the bar does not light when something can be said: %s" % [s3._said])
	var h3 := s0.control("show"); h3.use_at(Vector2((h3.look.names[0][0] as Rect2).get_center())); if demos[0].v.show != "mine": bad.append("a click on the name of a position does not go there")
	if DisplayServer.get_name() != "headless" and a.has("out"):
		var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_SKY; var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(0.45, 0.50, 0.55); pm.sky_horizon_color = Color(0.8, 0.82, 0.84); pm.ground_bottom_color = Color(0.10, 0.09, 0.08); sk.sky_material = pm; e.sky = sk
		e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.glow_enabled = true; e.glow_intensity = 0.3; we.environment = e; st.add_child(we)
		var night := a.has("night"); var key := SpotLight3D.new(); key.position = Vector3(-0.6, 1.5, 1.3); key.spot_range = 6.0; key.spot_angle = 45.0; key.light_energy = 0.5 if night else 5.0; key.light_color = Color(1.0, 0.95, 0.88); key.shadow_enabled = true; key.shadow_bias = 0.01; st.add_child(key); key.look_at(Vector3(0, 0.05, 0))
		HwKit.light(Vector3(0.30, 0.36, 0.42) * (0.03 if night else 1.0), Vector3(0.30, 0.26, 0.21) * (0.1 if night else 1.0))
		var wall := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(3.0, 2.0, 0.02); wall.mesh = bm; wall.position.z = -0.026; var wm := StandardMaterial3D.new(); wm.albedo_color = Color(0.13, 0.12, 0.11); wm.roughness = 0.6; wall.material_override = wm; st.add_child(wall)
		for s: ControlStrip in strips: if night: for m in s._letters: m.set_instance_shader_parameter("back", Vector4(1, 0.88, 0.7, 0.65))
		for s: ControlStrip in strips: for id in s.items: s.items[id].poll(false)
		var cam := Camera3D.new(); cam.near = 0.01; cam.fov = 30.0; st.add_child(cam); cam.make_current()
		for shot in [["all", Vector3(0, 0.10, 2.0), Vector3(0, 0.10, 0), 42.0], ["talk", Vector3(0.67, -0.1, 0.62), Vector3(0.67, 0.095, 0), 40.0], ["planes", Vector3(-0.64, -0.1, 0.55), Vector3(-0.64, 0.095, 0), 34.0]]:
			cam.fov = shot[3]; cam.position = shot[1]; cam.look_at(shot[2]); RenderingServer.render_loop_enabled = true
			for i in 4: await tree.process_frame
			await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/strip_%s.png" % [a.out, shot[0]]); RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true; st.queue_free(); await tree.process_frame; return bad
