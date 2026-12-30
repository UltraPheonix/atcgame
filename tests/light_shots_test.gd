extends RefCounted
## Pictures of the light, several hours in one run, with numbers read from them. Does nothing headless:
##   godot --rendering-method forward_plus --resolution 960x540 res://tests/runner.tscn -- --suite=light_shots --out=DIR --mods=world,tower,interior,boss --set="seat:TWR@17.3;room@12;card@12;x/y/z>x/y/z^50@22@rain"
## A shot is a name of tests/tower_shots_test.gd, "seat:ID", "sit:ID" (as the player sees it, with his lens), "out:x/y/z>x/y/z^fov" (from the foot of the tower), "x/y/z>x/y/z^fov" (in the tower) or "card"
## (a dark screen page with grey fields). For each: mean, share of black (every channel below 6), share of white.
var a := {}
var cam := Camera3D.new()
var card: MeshInstance3D

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("set") or not a.has("out"): return []
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var bad := []; var vp := tree.root.get_viewport(); Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false; RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,tower,interior,boss")}; tree.root.add_child(main); for i in 3: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": 12.0, "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.8})
	for i in int(a.get("warp", "0")) * 10: Sim.step(0.1)
	cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); card = _cards(); cam.add_child(card); card.position = Vector3(0, 0, -0.35); if a.has("lamps"): Game.tower.set_lamps(a.lamps)
	for i in 20: await tree.process_frame
	Sim.running = false; _memory("loaded")
	if a.has("lite"): await PictureLite.apply(tree, a.lite); _memory("lite")
	if a.has("probe"): await tree.create_timer(3.0).timeout; _memory("3 s later"); main.queue_free(); return bad
	if Game.player != null: Game.player.set_physics_process(false); Game.player.visible = a.has("hands")
	for it: String in a.set.split(";", false):
		var p := it.split("@"); Sim.hour = float(p[1]) if p.size() > 1 else 12.0; Sim.wx = WeatherState.from_preset(p[2] if p.size() > 2 else a.get("wx", "fair")); card.visible = p[0] == "card"
		if not _aim(p[0]): bad.append("no shot " + p[0]); continue
		if Game.world != null and "_snap" in Game.world: Game.world._snap = true
		if Game.player != null and not a.has("hands"): Game.player.global_position = cam.global_position - Vector3(0, 1.68, 0)
		for i in 25: cam.make_current(); await tree.process_frame
		if Game.tower != null: Game.tower._update_light(true); Game.tower.glow._slow = 0.0; Game.tower.glow._t = 0.0
		RenderingServer.render_loop_enabled = true; vp.scaling_3d_scale = 0.2
		for i in int(a.get("settle", "12")):
			cam.make_current(); await tree.process_frame
			if a.has("mem") and i < 3: _memory("frame %d" % i)
		vp.scaling_3d_scale = 1.0
		for i in 3: cam.make_current(); await tree.process_frame
		if a.has("mem"): _memory(it)
		await RenderingServer.frame_post_draw; var img := vp.get_texture().get_image(); RenderingServer.render_loop_enabled = false
		var f: String = "%s_%s%s" % [p[0].replace("/", "_").replace(":", "_").replace(">", "-"), p[1] if p.size() > 1 else "12", "_" + p[2] if p.size() > 2 else ""]; img.save_png("%s/%s.png" % [a.out, f])
		_note("SHOT %s  %s  at %d s" % [f, _numbers(img), Time.get_ticks_msec() / 1000])
	RenderingServer.render_loop_enabled = true; main.queue_free(); return bad

func _memory(when: String) -> void:
	var f := FileAccess.open("/proc/self/statm", FileAccess.READ); var rss := "resident %d MB" % (int(f.get_line().split(" ")[1]) / 256) if f != null else ""
	var n := []; for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]: n.append(RenderingServer.get_rendering_info(k))
	_note("MEM %s: textures %d MB, buffers %d MB, static %d MB, pipelines canvas/mesh/surface/draw/special %s, %s at %d s" % [when, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, OS.get_static_memory_usage() / 1048576, n, rss, Time.get_ticks_msec() / 1000])

## Straight into the file: what a stopped run has printed is lost otherwise.
func _note(s: String) -> void:
	print(s); var f := FileAccess.open(a.out + "/notes.txt", FileAccess.READ_WRITE if FileAccess.file_exists(a.out + "/notes.txt") else FileAccess.WRITE)
	if f != null: f.seek_end(); f.store_line(s); f.close()

func _aim(n: String) -> bool:
	var shots: Dictionary = load("res://tests/tower_shots_test.gd").SHOTS
	if n == "card": cam.fov = 60.0; cam.global_transform = Game.tower.seat_transform(&"TWR", true) if Game.tower != null else Transform3D(Basis(), Vector3(0, 80, 90))
	elif shots.has(n): var s: Array = shots[n]; cam.fov = s[2]; cam.global_position = s[0] + Airport.TOWER_POS; cam.look_at(s[1] + Airport.TOWER_POS)
	elif n.begins_with("seat:") or n.begins_with("sit:"):
		cam.global_transform = Game.tower.seat_transform(StringName(n.get_slice(":", 1)), n.begins_with("sit:")); cam.fov = 60.0 if cam.global_basis.z.y > 0.25 else 50.0 if n.begins_with("sit:") else 60.0
	elif n.contains(">"):
		var q := n.trim_prefix("out:").replace("^", ">").split(">"); var v := []; var base := Airport.TOWER_POS - Vector3(0, 30, 0) if n.begins_with("out:") else Airport.TOWER_POS
		for k in 2: var c := q[k].split_floats("/"); v.append(base + Vector3(c[0], c[1], c[2]))
		cam.fov = float(q[2]) if q.size() > 2 else 60.0; cam.global_position = v[0]; cam.look_at(v[1])
	else: return false
	return true

static func _numbers(img: Image) -> String:
	var s := img.duplicate() as Image; s.convert(Image.FORMAT_RGB8); s.resize(480, 270, Image.INTERPOLATE_NEAREST); var d := s.get_data(); var n := d.size() / 3; var sum := Vector3.ZERO; var black := 0; var white := 0
	for i in n:
		var r := d[i * 3]; var g := d[i * 3 + 1]; var b := d[i * 3 + 2]; sum += Vector3(r, g, b)
		if r < 6 and g < 6 and b < 6: black += 1
		elif r > 250 and g > 250 and b > 250: white += 1
	sum /= n; return "mean %d,%d,%d  black %.1f %%  white %.1f %%" % [sum.x, sum.y, sum.z, 100.0 * black / n, 100.0 * white / n]

## A dark page as the desks show it: background, two layers, middle grey, white, with the values the designers wrote down.
func _cards() -> MeshInstance3D:
	var img := Image.create(320, 180, false, Image.FORMAT_RGBA8); img.fill(Color8(6, 7, 8)); var c := [[16, 18, 20], [26, 29, 32], [60, 64, 70], [120, 120, 120], [200, 200, 200], [255, 255, 255], [255, 170, 30], [40, 200, 90], [230, 60, 40], [70, 150, 230]]
	for i in 10: img.fill_rect(Rect2i(8 + (i % 5) * 62, 14 + (i / 5) * 82, 56, 70), Color8(c[i][0], c[i][1], c[i][2]))
	img.generate_mipmaps(); var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.62, 0.35); m.mesh = q; var s := ShaderMaterial.new(); s.shader = load("res://core/screen.gdshader")
	s.set_shader_parameter("tex", ImageTexture.create_from_image(img)); s.set_shader_parameter("res", Vector2(320, 180)); m.material_override = s; return m
