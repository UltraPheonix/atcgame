extends RefCounted
## The search for the best setting (core/best.gd), the highest frame rate, and that the game never changes what the player chose.
const Best := preload("res://core/best.gd")
const HD := Vector2i(1920, 1080)
const RETINA := Vector2i(3024, 1964)
var bad := []
func ok(c: bool, w: String) -> void: if not c: bad.append(w)
## What the search ends with on a computer that needs that many ms for "high" at full size: [step, measurements]
func _play(l: Array, ms: float, from: int, cost := []) -> Array:
	var took := {}; var i := from
	while i >= 0 and took.size() < 9: ok(not took.has(i), "%.0f ms: tries step %d twice" % [ms, i]); took[i] = ms * (cost[i] if cost else l[i][2]); i = Best.next(l, took)
	return [maxi(Best.found(took), 0), took.size()]
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var N := Best.NORMAL; var top := N.size() - 1
	ok(_play(N, 8.0, top) == [top, 1], "a fast card: %s" % [_play(N, 8.0, top)]); ok(_play(N, 8.0, 1)[0] == top, "a fast card with a low guess: %s" % [_play(N, 8.0, 1)]); ok(_play(N, 500.0, top)[0] == 0, "a very slow card")
	for l: Array in [N, Best.DENSE]:
		for i in l.size(): ok(l[i][0] in Settings.CHOICES["gfx/preset"] and l[i][1] >= Settings.LIMITS["gfx/render_scale"][0] and (i == 0 or l[i][2] > l[i - 1][2]), "step %d" % i)
		for start in l.size(): for ms: float in [5.0, 13.9, 16.0, 22.0, 30.0, 45.0, 70.0, 200.0]:
			var r := _play(l, ms, start); ok(r[1] <= Best.TRIES, "%.0f ms from %d: %d tries" % [ms, start, r[1]]); ok(ms * l[r[0]][2] <= Best.MOST or r[0] == 0, "%.0f ms from %d ends too slow at %d" % [ms, start, r[0]])
			if r[0] < top: ok(ms * l[r[0] + 1][2] > Best.MOST, "%.0f ms from %d stays too low at %d" % [ms, start, r[0]])
		var other := [0.5, 0.55, 0.6, 0.7, 0.8, 0.9, 1.0]      # a card on which the levels hardly differ: the estimates are wrong, the end must still be fast enough
		for start in l.size(): var r := _play(l, 20.0, start, other); ok(20.0 * other[r[0]] <= Best.MOST or r[0] == 0, "wrong estimates from %d end at %d" % [start, r[0]])
	for c: Array in [["Apple M1", 1, HD, "medium", 1.0], ["Apple M1", 1, RETINA, "medium", 0.65], ["Apple M4 Max", 1, HD, "high", 1.0], ["Apple M4 Max", 1, RETINA, "high", 0.8], ["NVIDIA GeForce GTX 1660", 2, HD, "high", 1.0], ["NVIDIA GeForce RTX 2080", 2, Vector2i(2560, 1440), "high", 1.0], ["NVIDIA GeForce RTX 2080", 2, Vector2i(3440, 1440), "high", 1.0], ["NVIDIA GeForce RTX 2080", 2, Vector2i(3840, 2160), "high", 0.65], ["Intel(R) UHD Graphics 620", 1, HD, "low", 0.8], ["llvmpipe", 4, HD, "low", 0.6]]:
		var small: bool = "Apple" in c[0]; var s: Array = Best.ladder(c[2], small)[Best.guess(c[2], c[0], c[1], small)]; ok(s[0] == c[3] and s[1] == c[4], "first guess for %s at %s: %s" % [c[0], c[2], s])
	# the highest frame rate: V-sync, the screen, and what is left for a limit
	for c: Array in [["60", true, 60.0, 0], ["60", true, 120.0, 60], ["60", false, 60.0, 60], ["screen", true, 120.0, 0], ["screen", false, 144.0, 144], ["screen", false, -1.0, 60], ["none", false, 60.0, 0]]: ok(WorldGraphics.limit(c[0], c[1], c[2]) == c[3], "limit %s: %d" % [c, WorldGraphics.limit(c[0], c[1], c[2])])
	# the same V-sync set once more makes Windows build the chain of pictures to the screen again, and another sharpness of the textures for a moment makes a Mac throw all its 3D buffers away
	var g := FileAccess.get_file_as_string("res://world/graphics.gd"); ok(g.count("texture_mipmap_bias =") == 1, "graphics.gd sets the sharpness of the textures more than once"); ok(g.count("window_set_vsync_mode(") == 1 and g.contains("if DisplayServer.window_get_vsync_mode() != sync: DisplayServer.window_set_vsync_mode(sync)"), "graphics.gd sets V-sync without looking whether it is set already")
	# the player's own choice ends the picking
	var had := Settings.data.duplicate(true); Settings.data["gfx/auto"] = true; Settings.data["gfx/found"] = ""; ok(Best.needed(HD), "a new computer: the game does not look"); Settings.data["gfx/found"] = Best._here(HD); Settings.data["gfx/steps"] = 0; ok(Best.needed(HD), "what an older version had found is kept, and with it the blurred picture"); Settings.data["gfx/steps"] = Best.STEPS; ok(not Best.needed(HD) and not Best.needed(Vector2i(2000, 1100)), "looks again although nothing has changed"); ok(Best.needed(RETINA), "a much larger window: does not look again")
	Settings.data["gfx/preset"] = "medium"; Best.take(N[top]); ok(Settings.get_v("gfx/auto") == true and Settings.get_v("gfx/preset") == "high", "the search itself"); Settings.set_v("gfx/fov", 71.0, false); ok(Settings.get_v("gfx/auto") == true, "another setting is no choice of the level")
	Settings.set_v("gfx/preset", "high", false); ok(Settings.get_v("gfx/auto") == false, "the player pressed the level the game had picked: that is a choice too"); Settings.data["gfx/auto"] = true
	Settings.set_v("gfx/preset", "low", false); ok(Settings.get_v("gfx/auto") == false and not Best.needed(RETINA), "the player picked a level, the game still picks by itself"); Settings.data = had; Bus.settings_changed.emit()
	var f := "user://best_test.cfg"; var cf := ConfigFile.new(); cf.set_value("gfx", "preset", "high"); cf.save(f); var s: Node = load("res://core/settings.gd").new(); ok(s.read(f)["gfx/auto"] == false, "a file from an older version: its level stays"); cf.set_value("gfx", "auto", true); cf.save(f); ok(s.read(f)["gfx/auto"] == true and s.read("user://no_such.cfg")["gfx/auto"] == true, "a new computer picks by itself"); s.free(); DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	return bad
