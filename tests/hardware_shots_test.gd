extends RefCounted
## Pictures of a test board with one of every switch and lamp, in two states (needs a display, skipped when headless):
##   xvfb-run godot --rendering-method forward_plus --resolution 960x540 res://tests/runner.tscn -- --suite=hardware_shots --out=DIR --shots=board,lamps,breaker,...
## A shot is "board" (everything from 1.2 m), "lamps", "night" (room lights out), or the name of a kind: that kind close up. "kind@0.4" = from 0.4 m, "kind/30" = 30 degrees from the side.
const ROWS := [
	[["breaker", {"label": "Cab lights", "amps": 10}], ["breaker", {"label": "Runway 09L/27R lights", "poles": 3, "amps": 63}], ["breaker", {"label": "Kitchen and sockets", "poles": 2, "amps": 16, "color": "black"}], ["breaker_big", {"label": "Main breaker"}]],
	[["toggle", {"label": "Beacon"}], ["toggle", {"label": "Stop bars", "color": "red"}], ["toggle", {"label": "Emergency lights", "positions": ["Off", "Auto", "On"]}], ["toggle_guard", {"label": "Tower radio", "positions": ["Main", "Standby"]}], ["button", {"label": "Generator start"}], ["button", {"label": "Acknowledge", "shape": "square", "cap": "Silence|alarm", "color": "amber"}], ["button_latch", {"label": "Window heating", "color": "blue"}], ["rocker", {"label": "Fan"}], ["rocker", {"label": "Pump", "color": "green"}]],
	[["mushroom", {"label": "Generator stop"}], ["rotary", {"label": "Transfer switch", "positions": ["Auto", "Mains", "Generator"]}], ["rotary", {"label": "Runway edge lights", "positions": ["0", "1", "2", "3", "4", "5"]}], ["key", {"label": "Generator", "positions": ["Off", "Auto", "Run"]}], ["knob", {"label": "Cab temperature", "min": 16.0, "max": 28.0, "step": 0.5, "unit": " °C", "marks": 5}], ["call_point", {}], ["lever", {"label": "Louvres", "positions": ["Shut", "Half", "Open"]}]]]
const LAMPS := [
	[["led", {"label": "Power"}, "green"], ["led", {"label": "Starting"}, "amber"], ["led", {"label": "Fault"}, "red"], ["led", {"label": "Dark"}, "off"], ["pilot", {"label": "Mains", "color": "green"}, true], ["pilot", {"label": "Battery", "color": "amber"}, false], ["pilot", {"label": "Fault", "color": "red"}, true]],
	[["tile", {"lines": ["Mains", "lost"], "color": "red"}, true], ["tile", {"lines": ["Generator", "failed"]}, false], ["tile", {"lines": ["Computers", "on battery"]}, true], ["tile", {"lines": ["Network", "down"], "color": "white"}, true], ["seven", {"label": "Minutes left", "digits": 3}, 28.0], ["seven", {"digits": 4, "decimals": 1, "color": "green"}, 49.9], ["bar", {"label": "Battery charge"}, 0.72], ["bar", {"w": 0.02, "h": 0.09, "low": 0.3}, 0.2]],
	[["gauge", {"label": "Mains", "unit": "V", "max": 500.0, "zones": [[0, 360, "red"], [380, 420, "green"]]}, 398.0], ["gauge", {"label": "Generator speed", "unit": "Hz", "min": 45.0, "max": 55.0, "zones": [[49, 51, "green"]]}, 49.6], ["gauge", {"label": "Load", "unit": "A", "max": 200.0, "size": 0.120, "marks": 5}, 131.0], ["gauge", {"label": "Coolant", "unit": "°C", "max": 120.0, "marks": 7, "round": true, "zones": [[100, 120, "red"]]}, 78.0], ["gauge", {"label": "Fuel", "unit": "%", "max": 100.0, "size": 0.072, "zones": [[0, 20, "red"]]}, 64.0]]]

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	RenderingServer.render_loop_enabled = false                      # nothing is drawn until a picture is wanted
	var st := Node3D.new(); tree.root.add_child(st); var things := {}
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_SKY; var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(0.30, 0.33, 0.36); pm.sky_horizon_color = Color(0.62, 0.60, 0.56); pm.ground_bottom_color = Color(0.10, 0.09, 0.08); pm.ground_horizon_color = Color(0.30, 0.27, 0.24); pm.sun_angle_max = 0.0; sk.sky_material = pm; sk.radiance_size = Sky.RADIANCE_SIZE_64; e.sky = sk
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.glow_enabled = true; e.glow_intensity = 0.4; we.environment = e; st.add_child(we)
	tree.root.positional_shadow_atlas_size = 8192; tree.root.set_positional_shadow_atlas_quadrant_subdiv(0, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1); RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	var key := SpotLight3D.new(); key.position = Vector3(-0.9, 1.3, 1.5); key.spot_range = 6.0; key.spot_angle = 42.0; key.light_energy = 6.0; key.light_color = Color(1.0, 0.92, 0.80); key.shadow_enabled = true; key.shadow_bias = 0.01; key.shadow_normal_bias = 0.4; key.light_size = 0.03; st.add_child(key); key.look_at(Vector3.ZERO)
	HwKit.light(Vector3(0.30, 0.36, 0.42), Vector3(0.30, 0.26, 0.21))
	var wall := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(3.0, 2.0, 0.02); wall.mesh = bm; wall.position.z = -0.0101; var wm := StandardMaterial3D.new(); wm.albedo_color = Color(0.46, 0.49, 0.49); wm.roughness = 0.55; wm.normal_enabled = true; wm.normal_scale = 0.08; wm.normal_texture = load("res://assets/tower/coat_n.png"); wm.uv1_scale = Vector3(18, 12, 1); wall.material_override = wm; st.add_child(wall)
	for side in 2:
		var y := 0.24
		for row in ROWS:
			var x := -0.37; var tall := 0.0
			for q in row:
				var h := Hw.make(q[0], q[1]); var at := x - h.look.box.position.x if q[0] == "breaker" else x + h.size.x * 0.5
				h.position = Vector3(at, y, 1.0 if side == 1 else 0.0); st.add_child(h); x += h.size.x + 0.012; tall = maxf(tall, h.size.y); if not things.has(q[0]): things[q[0]] = []
				things[q[0]].append(h); h.position.z = 0.0
				if side == 1: h.position.y -= 1.0
			y -= 0.24 if row == ROWS[0] else 0.17
	for r in LAMPS.size():
		var x := -0.42
		for q in LAMPS[r]:
			var l := HwLamp.make(q[0], q[1]); l.position = Vector3(x + l.size.x * 0.5, 2.18 - r * 0.15, 0); st.add_child(l); l.set_value(q[2]); x += l.size.x + 0.016; if not things.has(q[0]): things[q[0]] = []
			things[q[0]].append(l)
	for at in [-1.0, 2.05]: var w2 := wall.duplicate(); w2.position.y = at; st.add_child(w2)
	# the lower board shows the other state of everything
	for k in things:
		if not Hw.KINDS.has(k): continue
		for i in things[k].size():
			var h: Hw = things[k][i]; var second: bool = h.position.y < -0.5
			if not second:
				if k == "knob": h.set_value(21.0, false)
			else:
				match k:
					"breaker": h.set_value(["tripped", "off", "tripped"][i % (things[k].size() / 2)], false)
					"breaker_big": h.set_value("tripped", false)
					"toggle_guard": h.cover_open = true; h.set_value("Standby", false); h._aim_parts(false)
					"button": h.pressed = true; h._aim_parts(false); h.set_lit(true)
					"knob": h.set_value(26.0, false)
					"toggle", "rotary", "key", "lever": h.set_value(h.values[-1], false)
					_: h.set_value(true, false)
	var cam := Camera3D.new(); cam.near = 0.01; cam.fov = 36.0; st.add_child(cam); cam.make_current()
	for n in a.get("shots", "board").split(","):
		var dist := 0.0; var yaw := 0.0; var pitch := 6.0; var name_: String = n
		if n.contains("/"): yaw = float(n.get_slice("/", 1)); n = n.get_slice("/", 0)
		if n.contains("@"): dist = float(n.get_slice("@", 1)); n = n.get_slice("@", 0)
		var to := Vector3(0, 0.03, 0); var d := 1.2; cam.fov = 36.0; HwKit.light(Vector3(0.30, 0.36, 0.42), Vector3(0.30, 0.26, 0.21)); key.light_energy = 6.0
		if n == "board2": to = Vector3(0, -0.97, 0); key.position.y = 0.3
		elif n == "lamps" or n == "night": to = Vector3(0.0, 2.04, 0); key.position.y = 3.2; cam.fov = 26.0
		elif n != "board":
			var two: Array = things[n]; var c: Hw = two[0] as Hw; var idx := 0
			if n.is_empty() or c == null: to = two[0].global_position; key.position.y = to.y + 1.2; d = 0.42
			else: to = two[idx].global_position + Vector3(0.0, 0.0, 0.0); d = 0.34; key.position.y = to.y + 1.2
		if n == "night": HwKit.light(Vector3(0.008, 0.010, 0.016), Vector3.ZERO); key.light_energy = 0.03
		if dist > 0.0: d = dist
		var shots := [to] if n in ["board", "board2", "lamps", "night"] else (things[n] as Array).map(func(t): return t.global_position)
		if n in Hw.KINDS and things[n].size() > 2: shots = [shots[0], shots[things[n].size() / 2 + (1 if n == "breaker" else 0)]]
		elif n not in Hw.KINDS and shots.size() > 1 and things.has(n): shots = [shots.reduce(func(p, q): return p + q) / shots.size()]
		for i in shots.size():
			to = shots[i]; key.position = Vector3(to.x - 0.9, to.y + 1.2, 1.5); key.look_at(to); var b := Basis.from_euler(Vector3(deg_to_rad(-pitch), deg_to_rad(yaw), 0)); cam.global_transform = Transform3D(b, to + b.z * d)
			for j in 3: await tree.process_frame
			RenderingServer.render_loop_enabled = true; await tree.process_frame
			await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/%s%s.png" % [a.get("out", "user://"), name_.replace("/", "_").replace("@", "_"), "" if shots.size() == 1 else "_%d" % i])
			print("SHOT ", name_, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true; st.queue_free(); return []
