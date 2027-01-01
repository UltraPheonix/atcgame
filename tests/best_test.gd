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
	windows(); await watching(tree); await measuring(tree)
	return bad

# ------------------------------------------------------------------ every size of the window has its own level
const START := Vector2i(1600, 900)
const LARGE := Vector2i(2560, 1369)
const WHOLE := Vector2i(3840, 2089)
## As the search leaves it: this level, found for this window
func _found(px: Vector2i, step: Array) -> void: Best.take(step); Best.keep(px)
func _now(l: String, r: float) -> bool: return Settings.get_v("gfx/preset") == l and is_equal_approx(Settings.get_v("gfx/render_scale"), r)
func windows() -> void:
	var had := Settings.data.duplicate(true); var N := Best.NORMAL
	# the file of an older version: it knows only the last window
	Settings.data["gfx/auto"] = true; Settings.data["gfx/steps"] = Best.STEPS; Settings.data["gfx/known"] = {}; Settings.data["gfx/found"] = Best._here(START); Settings.data["gfx/preset"] = "high"; Settings.data["gfx/render_scale"] = 1.0
	ok(Best.settle(START) and _now("high", 1.0), "the file of an older version: looks again at the same size")
	for px: Vector2i in [LARGE, WHOLE, Vector2i(3440, 1369), Vector2i(1920, 1009), Vector2i(1024, 576)]: ok(Best.needed(px), "%s after %s: does not look again" % [px, START]); ok(not Best.settle(px) and _now("high", 1.0), "%s: takes a level nobody has measured" % px)
	_found(LARGE, N[4]); _found(WHOLE, Best.ladder(WHOLE)[2])
	# the next days: 1600 x 900 at the start, then large, and nothing is looked for
	for day in 3:
		for c: Array in [[START, N[6]], [LARGE, N[4]], [WHOLE, Best.ladder(WHOLE)[2]], [Vector2i(1700, 950), N[6]]]: ok(Best.settle(c[0]) and not Best.needed(c[0]) and _now(c[1][0], c[1][1]), "day %d, %s: %s at %s instead of %s" % [day + 1, c[0], Settings.get_v("gfx/preset"), Settings.get_v("gfx/render_scale"), c[1]])
	# small steps do not add up: what was found at 1600 x 900 is not good for a window half as large again
	for w: int in [1700, 1780, 1900, 2000]: Best.settle(Vector2i(w, 900))
	Settings.data["gfx/known"].erase(Best._here(LARGE)); ok(Best.needed(Vector2i(2100, 900)), "the window grows a little at a time and the game never looks")
	# from the file it comes back as it was
	var f := "user://best_test.cfg"; var cf := ConfigFile.new(); cf.set_value("gfx", "known", Settings.data["gfx/known"]); cf.set_value("gfx", "auto", true); cf.set_value("gfx", "steps", Best.STEPS); cf.save(f); var s: Node = load("res://core/settings.gd").new(); var back: Dictionary = s.read(f)["gfx/known"]; s.free(); DirAccess.remove_absolute(ProjectSettings.globalize_path(f)); ok(back == Settings.data["gfx/known"] and back.size() >= 2, "the file loses what was found: %s" % back)
	# not for ever more, the newest stay
	for i in 20: _found(Vector2i(1000 + 400 * i, 900), N[3])
	ok(Settings.data["gfx/known"].size() <= Best.KEPT, "%d windows are remembered" % Settings.data["gfx/known"].size()); ok(Settings.data["gfx/known"].has(Best._here(Vector2i(8600, 900))), "the newest window is forgotten")
	# another card, a blurred step for a screen with small points, and a damaged file are no answer
	var name := RenderingServer.get_video_adapter_name()
	for k: Dictionary in [{"another card, 2560 x 1369": ["high", 1.0]}, {"%s, 2560 x 1369" % name: ["high", 0.65]}, {"%s, 2560 x 1369" % name: 7, 5: [], "x": {}, "%s, a x b" % name: ["high", 1.0]}, {"%s, 2560 x 1369" % name: ["extreme", 1.0]}]: Settings.data["gfx/known"] = k; Settings.data["gfx/found"] = ""; ok(Best.needed(LARGE), "takes this for an answer: %s" % k)
	# what an older version of the search has found is looked for again, and nothing of it stays
	Settings.data["gfx/known"] = {Best._here(LARGE): ["low", 1.0]}; Settings.data["gfx/steps"] = Best.STEPS - 1; ok(not Best.settle(LARGE), "keeps what an older search has found"); _found(START, N[6]); ok(Settings.data["gfx/known"].size() == 1, "what an older search has found stays: %s" % Settings.data["gfx/known"])
	# the player picks: no size of the window changes that
	_found(LARGE, N[4]); Settings.set_v("gfx/preset", "ultra", false); for px: Vector2i in [START, LARGE, WHOLE]: ok(Best.settle(px) and not Best.needed(px) and _now("ultra", 1.0), "the player chose ultra, and %s makes it %s" % [px, Settings.get_v("gfx/preset")])
	# and the start asks for it in the same way, before anything is built for another level
	ok(FileAccess.get_file_as_string("res://core/main.gd").contains('var search: bool = not args.has("bench") and not Best.settle(); if search: Best.take('), "core/main.gd does not take at the start what was found for this window")
	Settings.data = had; Bus.settings_changed.emit()

## The picture of the whole game for the menu: it only counts how often it is asked to look
class Stand extends Node3D:
	var mods := {}; var args := {}; var asked := 0
	func find_best() -> Dictionary:
		asked += 1; var l := LoadingScreen.new(); add_child(l); var px := get_window().size; for i in 30: await get_tree().process_frame
		Best.take(Best.ladder(px)[4]); Best.keep(px); l.share = 1.0; l.queue_free(); return {"level": "medium", "scale": 1.0, "ms": 10.0}
func watching(tree: SceneTree) -> void:
	var had := Settings.data.duplicate(true); var was := tree.root.size; var main0 := Game.main; var stand := Stand.new(); Game.main = stand; tree.root.add_child(stand)
	Settings.data["gfx/auto"] = true; Settings.data["gfx/steps"] = Best.STEPS; Settings.data["gfx/known"] = {}; Settings.data["gfx/found"] = Best._here(START); Settings.data["gfx/preset"] = "high"; Settings.data["gfx/render_scale"] = 1.0; tree.root.size = START
	var menu: Node = load("res://ui/main_menu.gd").new(); tree.root.add_child(menu); menu._watch_window(); var wait := func(n: int) -> void: for i in n: await tree.process_frame
	# it is dragged for a while: nothing happens until it rests
	for i in 40: tree.root.size = START + Vector2i(i * 24, i * 12); await wait.call(3)
	ok(stand.asked == 0, "looks while the window is being dragged"); tree.root.size = LARGE; await wait.call(50); ok(stand.asked == 0, "looks before the window has rested"); await wait.call(20); ok(stand.asked == 1, "the window is large, the start page stands, and the game looks %d times" % stand.asked)
	var esc := InputEventKey.new(); esc.physical_keycode = KEY_ESCAPE; esc.pressed = true; menu._page_name = "help"; menu._unhandled_input(esc); ok(menu._page_name == "help", "Esc goes through the picture of the tower"); menu._page_name = "title"
	await wait.call(120); ok(stand.asked == 1 and _now("medium", 1.0), "after that it is done: %d times, %s" % [stand.asked, Settings.get_v("gfx/preset")]); menu.show_page("title"); await wait.call(3); ok(stand.asked == 1, "looks again with every page")
	# at work nothing covers the airport: the next pause looks. And what is known is simply taken
	Game.state = Game.State.SHIFT; menu.hide_all(); tree.root.size = START; await wait.call(70); ok(stand.asked == 1 and _now("high", 1.0), "back at 1600 x 900: %d times, %s" % [stand.asked, Settings.get_v("gfx/preset")])
	tree.root.size = WHOLE; await wait.call(70); ok(stand.asked == 1 and _now("high", 1.0), "looks in the middle of a shift"); Game.state = Game.State.PAUSED; menu.show_page("pause"); await wait.call(40); ok(stand.asked == 2, "the next pause does not look: %d" % stand.asked)
	tree.root.size = LARGE; await wait.call(70); tree.root.size = START; await wait.call(70); tree.root.size = WHOLE; await wait.call(70); menu.show_page("pause"); await wait.call(3); ok(stand.asked == 2, "looks again for sizes it knows: %d" % stand.asked)
	# made large and small again before a pause: nothing to look for
	Game.state = Game.State.SHIFT; menu.hide_all(); tree.root.size = Vector2i(1000, 500); await wait.call(70); tree.root.size = START; await wait.call(70); Game.state = Game.State.PAUSED; menu.show_page("pause"); await wait.call(3); ok(stand.asked == 2, "looks for a size the window no longer has")
	Game.state = Game.State.SHIFT; menu.hide_all(); tree.root.size = Vector2i(1000, 500); await wait.call(70); tree.root.size = START; await wait.call(1); Game.state = Game.State.PAUSED; menu.show_page("pause"); await wait.call(3); ok(stand.asked == 2, "looks for a size the window had a moment ago"); await wait.call(70)
	# on a lower floor the top room is not drawn: what is measured there is no measure. It waits for a page after he has come up again
	var tower0 := Game.tower; var it0 := TowerFloors.it; Game.tower = Node3D.new(); TowerFloors.it = TowerFloors.new(); TowerFloors.it.level = &"9"; Game.state = Game.State.SHIFT; menu.hide_all(); tree.root.size = Vector2i(1000, 500); await wait.call(70); Game.state = Game.State.PAUSED; menu.show_page("pause"); await wait.call(3); ok(stand.asked == 2, "looks from the server hall")
	TowerFloors.it.level = &"12"; menu.show_page("pause"); await wait.call(70); ok(stand.asked == 3, "he is up again and the pause does not look: %d" % stand.asked); Game.tower.free(); TowerFloors.it.free(); Game.tower = tower0; TowerFloors.it = it0
	# moved to another screen: how often that one shows a picture is asked for
	menu._rest.stop(); menu.notification(Node.NOTIFICATION_WM_POSITION_CHANGED); ok(not menu._rest.is_stopped(), "the window is moved to another screen and nobody asks how often that one shows a picture")
	# the player's own choice
	Settings.data["gfx/known"] = {}; Settings.data["gfx/found"] = ""; Settings.set_v("gfx/preset", "ultra", false); tree.root.size = Vector2i(1000, 500); await wait.call(70); ok(stand.asked == 3 and Settings.get_v("gfx/preset") == "ultra", "the player chose ultra and the game looks by itself")
	Game.state = Game.State.MENU; menu.queue_free(); stand.queue_free(); Game.main = main0; tree.root.size = was; Settings.data = had; Bus.settings_changed.emit(); await wait.call(2)

## The search itself. What it finds stays for good, so nothing may count that this window has not shown: here the player makes it large during the first measurement, and looks at something else during the next
func measuring(tree: SceneTree) -> void:
	var file := FileAccess.get_file_as_bytes(Settings.PATH) if FileAccess.file_exists(Settings.PATH) else PackedByteArray()      # the search writes it
	var had := Settings.data.duplicate(true); var was := tree.root.size; var away := Best.away; var stand := Stand.new(); tree.root.add_child(stand); tree.root.size = START; Settings.data["gfx/known"] = {}; Settings.data["gfx/found"] = ""; Settings.data["gfx/steps"] = 0
	var at := []; var gone := [0]; Best.away = func() -> bool: gone[0] += 1; return gone[0] == 1
	await Best.search(stand, func(_share: float, _what: String) -> void: at.append(Best.now()); if at.size() == 1: tree.create_timer(0.05).timeout.connect(func() -> void: tree.root.size = WHOLE))
	ok(Settings.data["gfx/known"].keys() == [Best._here(WHOLE)], "the window is made large during the search, and what it finds is kept for %s" % [Settings.data["gfx/known"].keys()])
	ok(gone[0] == at.size() - 1 and at.size() >= 3, "a step counts although nothing could be drawn: %d steps, asked %d times" % [at.size(), gone[0]])
	Best.away = away; stand.queue_free(); tree.root.size = was; Settings.data = had; Bus.settings_changed.emit(); await tree.process_frame
	if file.is_empty(): DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	else: var f := FileAccess.open(Settings.PATH, FileAccess.WRITE); f.store_buffer(file); f.close()
