extends RefCounted
## The start as the player gets it, with its picture (core/main.gd _start). The other suites build the airport in one piece and never come this way.
##   - Whoever closes the window while the scripts are compiled is heard, and the game ends after that and not in the middle of it (that was memory damage).
##   - Every surface of the game is still held when the menu stands: a shader that nobody holds is thrown away with its graphics programs, and they are made again in the middle of play.
##   - What the first shift and the boss bring into the picture has been shown once behind the loading picture, and nothing of that is left over.
##   - The people of the first shift are loaded while the player looks at the menu.
##   - The menu stands with the level that belongs to the window as it is then, not as it was when the game began to load.
##   - The window shows the picture from the first moment (project.godot, boot_splash), and it is the same one.
const Time_ := preload("res://tests/start_time_test.gd")
const Ahead := preload("res://core/ahead.gd")
var tree: SceneTree
var bad := []
func ok(c: bool, t: String) -> void: if not c: bad.append(t)
func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	_boot(); await _closed(); await _whole(); await _large(); RenderingServer.render_loop_enabled = true; return bad

func _start() -> Time_.Start: var m := Time_.Start.new(); m.args = {"bench": "1"}; tree.root.add_child(m); return m

func _closed() -> void:
	var m := _start(); var over := [false]; var go := func() -> void: await m._start(); over[0] = true
	go.call(); var t := Time.get_ticks_msec(); while tree.auto_accept_quit and Time.get_ticks_msec() - t < 5000 and m.mods.is_empty(): await tree.process_frame
	if tree.auto_accept_quit: bad.append("closing the window while the scripts are compiled ends the game at once"); m.queue_free(); await tree.process_frame; return
	var a: RefCounted = m._ahead; tree.root.close_requested.emit(); ok(m.left == 0, "the game ends while the scripts are compiled")
	while not over[0] and Time.get_ticks_msec() - t < 60000: await tree.process_frame
	ok(over[0] and m.left == 1, "the window was closed while the scripts were compiled, and the game goes on"); ok(m.mods.is_empty(), "the window was closed and the airport is built all the same"); ok(tree.auto_accept_quit, "the window cannot be closed any more"); ok(a._thread == null and a.compiled < Ahead.SCRIPTS.size(), "the window was closed and %d of %d scripts are compiled all the same" % [a.compiled, Ahead.SCRIPTS.size()])
	m.queue_free(); await tree.process_frame; _queue(a)
	m = _start(); m._start(); t = Time.get_ticks_msec(); while (m._ahead == null or m._ahead._thread == null) and Time.get_ticks_msec() - t < 5000 and m.mods.is_empty(): await tree.process_frame      # and every other way out: the tree is taken down
	a = m._ahead; ok(a != null and a._thread != null and a._thread.is_alive(), "the scripts are not compiled in the background"); if a == null: return
	m.queue_free(); await tree.process_frame; await tree.process_frame; ok(a._thread == null, "the program ends while the scripts are compiled"); ok(tree.auto_accept_quit, "the window cannot be closed after that"); _queue(a)

## The game may end now. If files still waited in the queue of the engine, it could stand still for ever instead, and if one still loaded, it could crash (core/ahead.gd, _feed and halt). Who stands at the end of
## the queue finds out. And what was asked for and never fetched is held by the engine: then _whole could not see that the game itself holds nothing.
func _queue(a: RefCounted) -> void:
	var t := Time.get_ticks_msec(); var id := WorkerThreadPool.add_task(func() -> void: pass, false); while not WorkerThreadPool.is_task_completed(id) and Time.get_ticks_msec() - t < 30000: OS.delay_msec(1)
	t = Time.get_ticks_msec() - t; WorkerThreadPool.wait_for_task_completion(id); ok(t < 400, "the program ends while files wait in the queue of the engine: %d ms until it is empty" % t)
	ok(a._asked.is_empty(), "the program ends while files still load, such as %s" % [Array(a._asked).slice(0, 3)]); a.end()

func _whole() -> void:
	var m := _start(); var shown := {}; var later := [null]; m.later = func(n: Node3D) -> void:
		later[0] = weakref(n); _pairs(n, shown)
		for f: String in [AircraftVisual.DISC.resource_path, "res://aircraft/contrail.gdshader"]: ok(shown.keys().any(func(k: String) -> bool: return k.begins_with(f)), "%s is not among what is shown once. The airport behind the menu has it only on some days" % f)
	var seen := [0, 0]; var look := func() -> void:       # the samples stand in front of the camera that draws, as long as they can be seen
		var n: Node3D = later[0].get_ref() if later[0] != null else null; var c := tree.root.get_camera_3d(); if n == null or not n.visible or tree.root.disable_3d or c == null: return
		seen[0] += 1; for x: Node3D in n.get_children(): if x.global_position.distance_to(c.global_position) > 8.0 or not c.is_position_in_frustum(x.global_position): seen[1] += 1
	tree.process_frame.connect(look); await m._start(); tree.process_frame.disconnect(look); ok(seen[0] > 0 and seen[1] == 0, "what is shown behind the picture is not in front of the camera (%d pictures, %d things beside it)" % seen); ok(m.left == 0 and tree.auto_accept_quit, "the start does not come to its end"); ok(not tree.root.close_requested.is_connected(m._on_close), "the start still listens to the window")
	for i in 3: await tree.process_frame
	ok(later[0] != null and later[0].get_ref() == null, "what was shown behind the picture is still there")
	_held(); _pairs(m, shown); var n := shown.size()
	# the people: nothing of them is asked for while the airport is built, all of it soon afterwards
	var l := Ahead.people(People.ROLES.keys()); ok(l.size() > 30, "only %d files of the people" % l.size()); var t := Time.get_ticks_msec(); var there := 0
	while there < l.size() and Time.get_ticks_msec() - t < 30000: await tree.process_frame; there = Array(l).filter(func(f: String) -> bool: return ResourceLoader.load_threaded_get_status(f) == ResourceLoader.THREAD_LOAD_LOADED).size()
	ok(there == l.size(), "%d of %d files of the people are there while the menu stands" % [there, l.size()]); t = Time.get_ticks_msec()
	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "fair", "dynamic_weather": false, "events": false, "traffic": 0.8, "minutes": 600.0}); t = Time.get_ticks_msec() - t; for i in 30: await tree.process_frame
	ok(ResourceLoader.load_threaded_get_status(Ahead.PEOPLE + "olav.scn") == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "the files of the people are never let go")
	_new(m, shown, "the first shift"); Game.to_menu(); await tree.process_frame
	BossMode.open({"level": "hard", "day": 20000, "hour": 16.5, "weather": "fair", "traffic": 0.9}); for i in 60: await tree.process_frame
	_new(m, shown, "the boss"); print("  %d pairs of surface and form of mesh at the menu, the press for the first shift takes %d ms" % [n, t]); Game.to_menu(); await tree.process_frame; m.queue_free(); await tree.process_frame; Game.player = null

## The window shows its picture from the first moment, so the player makes it large from the first moment, long before there is a menu that watches it. The level that was found for the large one is taken all the
## same, and behind the picture. Nothing is looked for again that is known: who does this every day would wait for it every day. And it is the window that counts, also when the settings say full screen and he has left that.
## Last, and with --no-ahead: the scripts are there already, so files would load while the airport is built, and the renderer of a run without a window does not bear meshes from two threads at the same time.
func _large() -> void:
	var Best := preload("res://core/best.gd"); var small := Vector2i(1600, 900); var large := Vector2i(2560, 1369); var s: String = Best._here(small); var l: String = Best._here(large)
	await _other(small, large, false, {s: ["high", 1.0], l: ["medium", 1.0]}, ["medium", 1.0], "the window is made large while the game loads")
	await _other(small, large, false, {l: ["medium", 1.0]}, ["medium", 1.0], "the window is made large while the game loads, and the small one was never looked for")
	await _other(large, small, true, {Best._here(DisplayServer.screen_get_size()): ["medium", 1.0], s: ["high", 1.0]}, ["high", 1.0], "full screen is left while the game loads")
func _other(from: Vector2i, to: Vector2i, full: bool, known: Dictionary, want: Array, what: String) -> void:
	var Best := preload("res://core/best.gd"); var had := Settings.data.duplicate(true); var was := tree.root.size; var m := Time_.Start.new(); m.args = {"no-ahead": "1"}; var k: String = known.keys()[0]
	Settings.data.merge({"gfx/auto": true, "gfx/fullscreen": full, "gfx/steps": Best.STEPS, "gfx/found": k, "gfx/known": known, "gfx/preset": known[k][0], "gfx/render_scale": known[k][1], "game/prepared": m._this_build()}, true)
	tree.root.size = from; var first: String = Best.like(Best.size()); tree.root.add_child(m); var over := [false]; var go := func() -> void: await m._start(); over[0] = true
	go.call(); while not over[0] and m._ahead == null: await tree.process_frame
	ok(not over[0] and not m.mods.has("menu"), "the window changes too late for this test"); ok(first == "" or Best.now() == known[first], "the start does not take what was found for the window: %s" % [Best.now()]); tree.root.size = to
	while not over[0]: await tree.process_frame
	ok(Best.now() == want, "%s, and the menu stands with %s instead of %s" % [what, Best.now(), want]); ok(Settings.get_v("gfx/known") == known, "%s, and the game looks for it again: %s" % [what, Settings.get_v("gfx/known")])
	m.queue_free(); await tree.process_frame; Game.player = null; tree.root.size = was; Settings.data = had; Bus.settings_changed.emit(); await tree.process_frame

## Asked without loading the list itself, which would bring all of them back
func _held() -> void:
	var r := RegEx.create_from_string("type=\"Shader\" path=\"([^\"]+)\""); var l := r.search_all(FileAccess.get_file_as_string("res://core/shaders.tres")).map(func(x: RegExMatch) -> String: return x.get_string(1))
	var gone := l.filter(func(f: String) -> bool: return not ResourceLoader.has_cached(f)); ok(l.size() > 80, "only %d shaders in core/shaders.tres" % l.size()); ok(gone.is_empty(), "%d of %d shaders are held by nobody when the menu stands: %s" % [gone.size(), l.size(), ", ".join(PackedStringArray(gone.slice(0, 4)))])

func _new(m: Node, shown: Dictionary, what: String) -> void:
	var now := {}; _pairs(m, now); var l := now.keys().filter(func(k: String) -> bool: return not shown.has(k)); ok(l.is_empty(), "%s brings %d pairs of surface and form of mesh that the start has not shown: %s" % [what, l.size(), "  |  ".join(PackedStringArray(l.slice(0, 6).map(func(k: String) -> String: return "%s (%s)" % [k.left(300), now[k]])))]); shown.merge(now)

## Each graphics program belongs to one of these: a surface, and what the points of the mesh are made of
const Kinds := preload("res://tests/shader_list_test.gd")
func _pairs(top: Node, o: Dictionary) -> void:
	var k := Kinds.new()
	for g: GeometryInstance3D in top.find_children("*", "GeometryInstance3D", true, false) + ([top] if top is GeometryInstance3D else []):
		var many := g is MultiMeshInstance3D; var ms: Array = [g.mesh] if g is MeshInstance3D or g is CPUParticles3D else [g.multimesh.mesh] if many and g.multimesh != null else [g.draw_pass_1] if g is GPUParticles3D else []
		for mesh: Mesh in ms: if mesh != null: for i in mesh.get_surface_count():
			var mat: Material = g.material_override; if mat == null and g is MeshInstance3D: mat = g.get_surface_override_material(i)
			if mat == null: mat = mesh.surface_get_material(i)
			var d := RenderingServer.mesh_get_surface(mesh.get_rid(), i); var form := "%x/%s%s" % [int(d.get("format", 0)) & 0x1fff, d.get("primitive", "?"), " many" if many or g is GPUParticles3D or g is CPUParticles3D else ""]
			while mat != null: o["%s on %s" % [k._key(mat), form]] = str(g.get_path()).right(60); mat = mat.next_pass
			if g.material_overlay != null: o["%s on %s" % [k._key(g.material_overlay), form]] = str(g.get_path()).right(60)

func _boot() -> void:
	var p := str(ProjectSettings.get_setting("application/boot_splash/image")); ok(p.ends_with(".png") and FileAccess.file_exists(p), "the window is dark until the game runs: no picture %s" % p); if not FileAccess.file_exists(p): return
	ok(ProjectSettings.get_setting("application/boot_splash/show_image", true) and int(ProjectSettings.get_setting("application/boot_splash/stretch_mode")) == RenderingServer.SPLASH_STRETCH_MODE_COVER, "the first picture does not fill the window")
	var a := Image.load_from_file(p); var b := (load("res://assets/ui/loading.jpg") as Texture2D).get_image(); a.convert(Image.FORMAT_RGB8); b.convert(Image.FORMAT_RGB8); if a.get_size() != b.get_size(): bad.append("the first picture is not the one of core/loading.gd: run tools/make_boot.py"); return
	var w := a.get_width(); var most := 0.0                # above the shade of the loading picture both are the same
	for y in range(0, int(a.get_height() * 0.5), 9): for x in range(0, w, 9): var c := a.get_pixel(x, y); var d := b.get_pixel(x, y); most = maxf(most, absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b))
	ok(most < 0.05, "the first picture is not the one of core/loading.gd (%.2f): run tools/make_boot.py" % most)
