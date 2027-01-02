extends RefCounted
## The frame around the game, the way a player goes through it: every page, every choice, three shifts in one run, the report and back.
const Goals := preload("res://inquiry/goals.gd")
const Debrief := preload("res://ui/debrief.gd")
var out := []
var tree: SceneTree
var main: Node3D
var menu
var inq
var heard: Array = []
var drawn := 0
var other := {}

func ok(b: bool, what: String) -> void:
	if not b: out.append(what)

## The file keeps fifteen digits of a number: 0.9500000000000001 comes back as 0.95.
func same(a: Variant, b: Variant) -> bool: return is_equal_approx(a, b) if a is float and b is float else a == b

func frames(n := 3) -> void:
	for i in n: await tree.process_frame

func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new(); e.keycode = code as Key; e.physical_keycode = code as Key; e.pressed = down; tree.root.push_input(e)

func all(cls: String) -> Array: return menu.page.find_children("*", cls, true, false).filter(func(c): return not c.is_queued_for_deletion())
func btn(text: String) -> BaseButton:
	for b in all("BaseButton"): if (b.get("text") if b.get("text") != null else b.get("title")) == text: return b
	return null
func press(text: String) -> void:
	var b := btn(text)
	if b == null: out.append("%s page: no button '%s'" % [menu._page_name, text])
	elif not b.disabled: b.pressed.emit()

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var had: Dictionary = Settings.data.duplicate(true); var file := FileAccess.get_file_as_bytes(Settings.PATH)
	settings_file()
	Settings.data = had.duplicate(true); Settings.data["game/best_scores"] = {}
	Game.free.path = "user://menus_test.json"; Keep.erase(Game.free.path)
	main = load("res://core/main.gd").new(); tree.root.add_child(main); await frames(6); menu = main.mods.menu; inq = menu.inquiry
	for f in [pages, desks, endless, words, waits, cold, shifts, short_stint, review]: await f.call()
	Game.to_menu(); await frames(3); main.queue_free(); await frames(3); Keep.erase(Game.free.path); Game.free.path = FreePlay.PATH
	Settings.data = had
	if file.is_empty(): DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	else: var w := FileAccess.open(Settings.PATH, FileAccess.WRITE); w.store_buffer(file); w.close()
	return out

# ------------------------------------------------------------------ the settings file
func load_with(text: String) -> Node:
	var w := FileAccess.open(Settings.PATH, FileAccess.WRITE); w.store_string(text); w.close()
	var s: Node = load("res://core/settings.gd").new(); s._ready(); return s

func settings_file() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	var s: Node = load("res://core/settings.gd").new(); s._ready(); ok(s.data == s.DEFAULTS, "no settings file: not the defaults"); s.free()
	for bad in ["", "%%% not a file", "[gfx]\npreset=\n", "[gfx\npreset=\"low\"", "[audio]\nmaster=0.5\n[gfx]\npreset=(((\n"]:
		s = load_with(bad); for k in s.DEFAULTS: ok(typeof(s.get_v(k)) == typeof(s.DEFAULTS[k]), "broken file '%s': %s is %s" % [bad.left(20), k, s.get_v(k)])
		s.free()
	s = load_with("[gfx]\npreset=\"extreme\"\nrender_scale=\"big\"\nfov=80\nvsync=\"yes\"\nshow_fps=1\n[audio]\nmaster=null\nradio=7\n[control]\nmouse_sens=-4.0\n[game]\nhelp=\"novice\"\nbest_scores=[1, 2]\nhints=false\n")
	ok(s.quality() >= 0, "an unknown picture quality in the file gives quality %d" % s.quality())
	for k in s.DEFAULTS: ok(typeof(s.get_v(k)) == typeof(s.DEFAULTS[k]), "wrong value in the file: %s is %s" % [k, s.get_v(k)])
	ok(s.get_v("gfx/fov") == 80.0, "a whole number for the field of view is lost: %s" % s.get_v("gfx/fov")); ok(s.get_v("game/hints") == false, "a good value next to bad ones is lost")
	ok(s.get_v("game/help") in ["trainee", "controller", "expert"], "help level '%s'" % s.get_v("game/help")); ok(s.get_v("control/mouse_sens") > 0.0, "the mouse is upside down or dead"); s.free()
	# what is set is there after a restart
	s = load("res://core/settings.gd").new(); s.data = s.DEFAULTS.duplicate(true)
	var other := {"gfx/preset": "low", "gfx/fov": 90.0, "game/help": "expert", "game/best_scores": {"Night freight": 420}}
	for k in s.DEFAULTS:
		if s.DEFAULTS[k] is bool: other[k] = not s.DEFAULTS[k]
		elif s.DEFAULTS[k] is float and not other.has(k): other[k] = 0.6
	for k in other: s.data[k] = other[k]
	s.save_file(); s.free(); s = load("res://core/settings.gd").new(); s._ready()
	for k in other: ok(s.get_v(k) == other[k], "%s is %s after a restart, not %s" % [k, s.get_v(k), other[k]])
	s.free()

# ------------------------------------------------------------------ every page fits
func _heard(ci: CanvasItem, _p: Vector2, _w: float, _s: int, s: String, full: String) -> void:
	if not main.mods.menu.is_ancestor_of(ci): # the screens in the tower behind the menu
		if s != full and not other.has(full): other[full] = true; print("  not the menu: '%s' is cut to '%s' in %s" % [full, s, ci.get_script().resource_path if ci.get_script() != null else ci.get_path()])
		return
	drawn += 1
	if s != full: heard.append("%s page: '%s' is cut to '%s'" % [menu._page_name, full, s])

func fits() -> void:
	var view := Rect2(Vector2.ZERO, menu.root.size); var back := btn("Back"); var name_: String = menu._page_name
	for c in menu.page.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c is Container or c.get_script() == null and not c is Label or c.size.x >= view.size.x - 1.0: continue
		var r: Rect2 = c.get_global_rect(); var what := str(c.get("text") if c.get("text") != null else c.get("title") if c.get("title") != null else c.get("caption"))
		if what in ["", "<null>"]: continue
		ok(view.grow(1.0).encloses(r), "%s page: '%s' is outside the window (%s of %s)" % [name_, what.left(30), r, view.size])
		if back != null and c != back: ok(not back.get_global_rect().grow(2.0).intersects(r), "%s page: '%s' lies on the Back button" % [name_, what.left(30)])

func pages() -> void:
	UiKit.spy = _heard; var was := tree.root.size
	for s in [Vector2i(1600, 900), Vector2i(800, 600), Vector2i(3456, 2234), Vector2i(3440, 1080), Vector2i(640, 360)]:
		tree.root.size = s; await frames(2); print("  window ", tree.root.size, " canvas ", menu.root.size)
		for p in ["title", "shifts", "setup", "island", "help", "settings"]: menu.show_page(p); await frames(4); fits()
		Updates.newest = {"version": "10.20.30", "mb": 1234}; menu.show_page("title"); await frames(4); fits(); ok(btn("Update to version 10.20.30") != null, "no update button on the start page")
		for w in ["Downloading, 1234 of 1234 MB", "The game can't write to its folder. Click to try again", "Downloaded. The game closes and opens again by itself", "The setup can't start. Click for the download page", "About 3702 MB of free space are needed for a moment"]: Updates.words = w; menu.show_page("title"); await frames(2); fits()      # Windows
		Updates.words = ""; Updates.newest = {}
	tree.root.size = Vector2i(1600, 900); await switches()
	Game.start_shift({"seed": 3, "minutes": 30.0}); await frames(2); key(KEY_ESCAPE); await frames(2); ok(Game.state == Game.State.PAUSED and menu._page_name == "pause", "Esc does not pause")
	for p in ["pause", "help", "settings", "guide"]:
		menu.show_page(p); await frames(4)
		if p != "guide": fits()
	UiKit.spy = Callable(); tree.root.size = was
	var book: Control = menu.page.get_child(0); book.open("now"); await frames(1); ok(not book._now_blocks().any(func(b): return "No shift is running" in str(b.get("t", ""))), "the guidebook in the pause menu says that no shift is running")
	key(KEY_ESCAPE); await frames(2); ok(menu._page_name == "pause", "Esc in the guidebook leads to '%s'" % menu._page_name)
	press("Settings"); await frames(2); press("Back"); await frames(2); ok(menu._page_name == "pause", "Back from the settings leads to '%s'" % menu._page_name)
	key(KEY_ESCAPE); await frames(2); ok(Game.state == Game.State.SHIFT and Sim.running, "Esc does not go back to work")
	ok(drawn > 100, "no text was looked at"); var once := {}; for h in heard: if not once.has(h): once[h] = true; out.append(h)
	Game.to_menu(); await frames(2)

## Every button and slider of the settings page changes what it says, at once and in the file.
func switches() -> void:
	var file := func() -> Dictionary:
		var s: Node = load("res://core/settings.gd").new(); s._ready(); var d: Dictionary = s.data; s.free(); return d
	menu.show_page("settings"); await frames(2); var touched := {}
	for b in all("BaseButton"):
		if b.text == "Back" or b.text.begins_with("Find the best"): continue
		var before: Dictionary = Settings.data.duplicate(true); b.pressed.emit(); await frames(1)
		for k in Settings.data: if Settings.data[k] != before[k]: touched[k] = true; ok(same(file.call()[k], Settings.data[k]), "%s is not saved" % k)
		if Settings.data == before and not b.on: out.append("settings: '%s' does nothing" % b.text)
	for s in menu.page.find_children("*", "Control", true, false):
		if s.get("caption") == null: continue
		var before: Dictionary = Settings.data.duplicate(true)
		for i in [4, 5]: # one step down, one up, with the wheel
			var e := InputEventMouseButton.new(); e.button_index = (MOUSE_BUTTON_WHEEL_DOWN if i == 4 else MOUSE_BUTTON_WHEEL_UP); e.pressed = true; s._gui_input(e)
			for k in Settings.data: if Settings.data[k] != before[k]: touched[k] = true; ok(same(file.call()[k], Settings.data[k]), "%s is not saved" % k)
	Settings.data["gfx/found"] = ""; press("Find the best setting for this computer"); var t0 := Time.get_ticks_msec(); while Settings.get_v("gfx/found") == "" and Time.get_ticks_msec() - t0 < 40000: await frames(1)      # also when this computer has found something before
	await frames(6); ok(Settings.get_v("gfx/found") != "" and Settings.get_v("gfx/auto") and menu._page_name == "settings", "the search for the best setting does not come to an end"); ok(same(file.call()["gfx/found"], Settings.get_v("gfx/found")), "what it finds is not saved")
	for k in Settings.DEFAULTS: if not k in ["game/help", "game/tutorial_done", "game/best_scores", "game/clean_calls", "game/prepared", "gfx/found", "gfx/known", "gfx/steps", "game/learnt", "boss/taught", "boss/level"]: ok(touched.has(k), "%s cannot be changed on the settings page" % k)
	# how much happens at once is chosen on the page of boss mode, and it stays chosen
	menu.show_page("boss"); await frames(2)
	for k: String in ["hard", "easy", "normal"]:
		press(BossMode.LEVELS[k][0]); await frames(1); ok(Settings.get_v("boss/level") == k and file.call()["boss/level"] == k, "boss page: the level %s is not kept" % k)
	menu.show_page("settings"); await frames(2)
	Settings.set_v("gfx/fov", 90.0); await frames(40); var fov: float = Game.player._fov if "_fov" in Game.player else Game.player.camera.fov; ok(fov > 80.0, "the field of view stays at %.0f" % fov)
	Settings.set_v("audio/master", 0.0); await frames(2); ok(AudioServer.get_bus_volume_db(0) < -50.0 or AudioServer.is_bus_mute(0), "master at 0 leaves %.0f dB" % AudioServer.get_bus_volume_db(0))
	for k in Settings.DEFAULTS: if not k in ["game/tutorial_done", "game/best_scores"]: Settings.set_v(k, Settings.DEFAULTS[k])

# ------------------------------------------------------------------ the free shift page
## The desks that are lit on the page
func on() -> Array: return ["Delivery", "Ground", "Tower", "Approach"].filter(func(x): return btn(x) != null and btn(x).on)
func desks() -> void:
	# the page of boss mode has its own choices and no desks: who looked in there first could not choose a job any more (the owner found it)
	menu._free = {}; menu.show_page("boss"); await frames(2); press("Fog"); press("Back"); await frames(2)
	ok(on() == ["Tower"] and menu._setup.weather == "fair", "free play after a look at boss mode: %s, %s" % [on(), menu._setup.get("weather")])
	for x in ["Delivery", "Ground", "Approach", "Tower", "Tower"]: press(x); await frames(1); ok(on() == [x], "%s touched, chosen: %s" % [x, on()]); ok(not btn("Open the tower").disabled, "a desk is chosen and the tower cannot be opened")
	press("More than one desk"); press("Ground"); await frames(1); ok(on() == ["Ground", "Tower"], "two desks: %s" % [on()]); press("Tower"); press("Ground"); await frames(1); ok(on() == ["Ground"], "the last desk can be given away: %s" % [on()])
	press("Back"); await frames(2); press("Free play"); await frames(2); ok(on() == ["Ground"], "Back and in again: %s" % [on()]); fits()
	for x in ["Fog", "Winter", "Dark tower, I start it", "Emergencies", "Expert", "A day in 3 hours"]: press(x)
	press("Open the tower"); await frames(3)
	ok(Game.state == Game.State.SHIFT and Game.is_player(&"GND") and not Game.is_player(&"TWR") and Game.active_position == &"GND", "the chosen desk is not the one at work")
	ok(Sim.wx.vis_sm < 3.0, "no fog"); ok(DayCurve.speed(Sim) == 8.0 and Almanac.season(Game.free.day()) == "winter", "time speed %.0f, season %s" % [DayCurve.speed(Sim), Almanac.season(Game.free.day())]); ok(Startup.it != null and Startup.it.quiet(), "the tower is not dark"); ok(not Sim.events.enabled, "emergencies although switched off"); ok(Settings.get_v("game/help") == "expert", "help level")
	Settings.set_v("game/help", "trainee"); Game.to_menu(); await frames(2); menu._free = {}

# ------------------------------------------------------------------ the airport that never closes: leave, continue, go home, come back, an accident
func endless() -> void:
	menu.show_page("setup"); await frames(2); press("Open the tower"); await frames(3); Sim.running = false; ok(Sim.cfg.minutes == 0.0 and Game.free.active(), "free play has a length")
	for i in 600: Sim.step(0.1)
	key(KEY_ESCAPE); await frames(3); ok(menu._page_name == "pause" and btn("End shift") == null, "the pause page of free play"); fits(); press("A day in 3 hours"); ok(DayCurve.speed(Sim) == 8.0, "the day does not pass faster")
	press("The airport so far"); await frames(3); fits(); press("Back"); await frames(2); press("Go home"); await frames(3); ok(menu._page_name == "home" and Game.state == Game.State.PAUSED and btn("Carry on") != null and btn("Work it again") == null, "no page to go home")
	press("Carry on"); await frames(3); ok(Game.state == Game.State.SHIFT, "carry on does not carry on"); Game.end_shift(); await frames(3); ok(menu._page_name == "home", "End shift on the board does not lead home")
	var h: float = Sim.hour; var d: int = Game.free.day(); var to: UiKit.Btn = all("BaseButton").filter(func(b): return "Come back" in str(b.get("text")))[0]; to.pressed.emit(); await frames(4)
	ok(Game.state == Game.State.SHIFT and FreePlay.abs_hour(Game.free.day(), Sim.hour) > FreePlay.abs_hour(d, h) + 1.4, "nothing has moved on"); Sim.running = false; press_esc_and_leave(); await frames(4)
	ok(menu._page_name == "title" and btn("Continue free play") != null, "no Continue on the title"); ok(btn("Boss mode") == null and btn("Your company") != null, "the strips of the title"); fits(); menu.show_page("setup"); await frames(3); fits(); ok(on() == ["Ground"], "the page does not know where he worked: %s" % [on()]); press("Approach"); press("Continue"); await frames(3); ok(Game.state == Game.State.SHIFT and Game.is_player(&"APP") and not Game.is_player(&"TWR") and Game.active_position == &"APP", "Continue with another job: he is still at the old desk")
	Sim.running = false; press_esc_and_leave(); await frames(4); press("Continue free play"); await frames(3); ok(Game.is_player(&"APP") and not Game.is_player(&"TWR"), "the new job is forgotten"); Sim.running = false
	for i in 300: Sim.step(0.1)
	var p := Sim.aircraft.filter(func(a): return a.is_airborne()); inq.enabled = false; Sim.crash(p[0], Sim.aircraft.filter(func(a): return a.on_ground)[0]); Game.end_shift(); await frames(3); inq.enabled = true
	ok(menu._page_name == "report" and btn("Open the airport again") != null, "no way to open again after an accident"); press("Open the airport again"); await frames(3); ok(Game.state == Game.State.SHIFT and not Sim.crashed, "the airport stays closed")
	Game.to_menu(); await frames(2); Keep.erase(Game.free.path)

func press_esc_and_leave() -> void: Game.set_paused(true); menu.show_page("pause"); press("Leave")

# ------------------------------------------------------------------ what the pages say
func words() -> void:
	menu.show_page("help"); await frames(1); var said := " | ".join(all("Label").map(func(l): return l.text))
	ok("Free the mouse while you are at a screen" not in said, "help: Tab is for standing and sitting, at a screen the mouse is free anyway")
	ok("waited longest" not in said, "help: F takes the most urgent caller, not the one who has waited longest")
	ok("Zooms the binoculars" not in said, "help: + and - do not zoom the binoculars, a pinch and the wheel do")
	for l in ["Trainee", "Controller"]: for p in ["order", "points", "first"]: for b in preload("res://guide/book.gd").page(p).blocks: for k in ["a", "b", "t"]: ok("*%s*" % l not in str(b.get(k, "")), "guide page %s calls a help level %s" % [p, l])

# ------------------------------------------------------------------ pilots who never get an answer
func waits() -> void:
	Game.start_shift({"seed": 5, "minutes": 30.0, "traffic": 0.6, "events": false}); await frames(1); Sim.running = false
	inq.goals.goals = [{"id": "wait", "want": 60, "text": "Nobody waits longer than a minute"}]
	var x := 0.0
	for i in 6000:
		Sim.step(0.1); x = 0.0
		for a in Sim.aircraft: if a.request != &"" and Game.is_player(a.controller): x = maxf(x, Sim.time - a.request_time)
		if x > 100.0 and Sim.scoring.waits.values().all(func(w): return w[2] < 60.0): break
	ok(x > 100.0, "nobody waits (%.0f s)" % x)
	var g: Dictionary = inq.goals.list()[0]; ok(not g.done and int(g.now) >= x - 3.0, "somebody waits %d s and the goal 'nobody waits longer than a minute' says %s, reached: %s" % [x, g.now, g.done])
	for i in 1800: Sim.step(0.1)
	var r: Dictionary = Sim.report(); var open := 0.0
	for a in Sim.aircraft: if a.request != &"" and Game.is_player(a.controller): open = maxf(open, Sim.time - a.request_time)
	var longest := 0.0; for k in r.delays: longest = maxf(longest, r.delays[k].longest)
	ok(longest >= open - 3.0, "a pilot still waits after %d s, the report knows of %d s at most" % [open, longest])
	Game.to_menu(); await frames(2)

# ------------------------------------------------------------------ dark tower twice
func cold() -> void:
	Game.start_shift({"cold_start": true, "minutes": 10.0, "seed": 5}); await frames(2); Sim.running = false
	for i in 6300: Sim.step(0.1)
	await frames(2); ok(Game.state == Game.State.SHIFT, "a short shift is over before the tower is open")
	if Game.state == Game.State.SHIFT:
		Startup.skip(); await frames(1); for i in 5900: Sim.step(0.1)
		await frames(2); ok(Game.state == Game.State.SHIFT, "the shift is cut short after a start by hand"); for i in 200: Sim.step(0.1)
		await frames(2); ok(Game.state == Game.State.REPORT, "ten minutes after opening the shift goes on")
	Game.to_menu(); await frames(2); Game.start_shift({"cold_start": true, "minutes": 30.0, "seed": 5}); await frames(2); Sim.running = false
	for i in 3000: Sim.step(0.1)
	Startup.skip(); await frames(2); ok(Sim.cfg.minutes > 34.0, "the time of the start-up is not given back"); Game.end_shift(); await frames(3)
	ok(menu._page_name == "report", "no report"); press("Work it again"); await frames(3)
	ok(is_equal_approx(Game.config.minutes, 30.0), "the same shift again lasts %.0f minutes instead of 30" % Game.config.minutes); Startup.skip(); await frames(1); ok(Sim.cfg.minutes > 29.9 and Sim.cfg.minutes < 30.5, "the same shift again: %.1f minutes on the clock" % Sim.cfg.minutes)
	Game.to_menu(); await frames(2)

# ------------------------------------------------------------------ one shift after the other
func links() -> Dictionary:
	var d := {}
	for o in [Bus, Radio, Settings, Sim, Game, Audio, Airport]:
		for s in o.get_signal_list():
			var n: int = o.get_signal_connection_list(s.name).size()
			if n > 0: d["%s.%s" % [o.name, s.name]] = n
	return d

func shifts() -> void:
	var first := {}; var nodes := 0
	for n in 3:
		Game.start_shift({"seed": 21 + n, "minutes": 30.0, "traffic": 0.6, "title": "Round %d" % n}); await frames(3); Sim.running = false
		var tag := "shift %d: " % (n + 1)
		ok(Game.selected == null and Game.hovered == null, tag + "a plane is still selected"); ok(Sim.time_scale == 1.0, tag + "time runs at %.0f" % Sim.time_scale); ok(Sim.scoring.points == 0 and int(Sim.score.get("streak", 0)) == 0, tag + "score left over")
		ok(Sim.alerts.is_empty(), tag + "alarms left over"); ok(inq.goals._best_streak == 0 and inq.goals._best_run == 0 and inq.goals._alarms == 0, tag + "goals are not at zero"); ok(Game.lighting.auto and Game.lighting.twy == 2, tag + "lamps left over: %s" % Game.lighting)
		ok(Game.player.seated == null and Game.player.focused_panel_id == "" and not Game.player.binoculars_on and not Game.player.cursor_mode, tag + "still leaning in"); ok(main.mods.hud.toasts.size() <= 3, tag + "messages left over")
		var brain = UiKit.composer(); ok(brain.stack.is_empty() and brain.streak == 0 and brain.best_streak == 0, tag + "a half-built call is left over")
		var now := links()
		if n == 0: first = now
		for k in now: ok(now[k] <= first.get(k, 0), tag + "%s has %d listeners, %d in the first shift" % [k, now[k], first.get(k, 0)])
		if n == 0: nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		else: ok(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) < nodes + 150, tag + "%d nodes, %d in the first shift" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), nodes])
		# leave a mess, then end it in the middle
		for i in 900: Sim.step(0.1)
		var mine := Sim.aircraft.filter(func(a): return Game.is_player(a.controller)); if not mine.is_empty(): Game.select(mine[0])
		Game.hovered = Sim.aircraft[0]; Sim.time_scale = 4.0; Game.set_lighting("auto", false); Game.set_lighting("twy", 5); Game.set_lighting("beacon", false)
		var ids: Array = Game.tower.panels.keys(); Game.player.focus_panel("talk_twr" if "talk_twr" in ids else ids[0]); Game.player.set_cursor_mode(true)
		if n == 1: Game.player.unfocus(); Game.player.go_to_position(&"GND"); await frames(3)
		if not mine.is_empty(): var s: Dictionary = Sim.ai.suggest(&"TWR"); if not s.is_empty(): Radio.transmit(&"TWR", s.ac, s.cmds)
		Sim.step(0.1)
		await frames(2)
		match n:
			0: Game.end_shift()
			1: Game.set_paused(true); await frames(1); press("End shift")
			2: Game.set_paused(true); await frames(1); press("Leave without a report")
		await frames(4)
		if n < 2: ok(menu._page_name == "report", tag + "no report"); press("Main menu"); await frames(3)
		ok(Game.state == Game.State.MENU and menu._page_name == "title", tag + "not back on the title"); ok(Game.lighting.auto and Game.lighting.beacon, tag + "the title shows the lamps of the last shift")
		ok(Game.hovered == null or Sim.aircraft.has(Game.hovered), tag + "the pointer still holds a plane that is gone")

# ------------------------------------------------------------------ the report adds up
func short_stint() -> void:
	Game.start_shift({"seed": 9, "minutes": 30.0, "traffic": 0.3, "events": false}); await frames(2); Sim.running = false
	for i in 30: Sim.step(0.1)
	Game.end_shift(); await frames(3); var r: Dictionary = menu._report
	print("  short stint: %s %s of 100, safety %d service %d accuracy %d | %s | %s" % [r.grade, r.percent, r.safety, r.service, r.accuracy, Debrief.tip(r), Debrief.almost(r)])
	if r.safety == 100.0 and r.service == 100.0 and r.accuracy == 100.0 and r.percent < 100.0:
		ok("point" not in Debrief.almost(r), "nothing was handled, and it says: " + Debrief.almost(r)); ok("three" in Debrief.tip(r), "all three at 100, the grade at %d, and nobody says why: %s" % [r.percent, Debrief.tip(r)])
	Game.to_menu(); await frames(2)

# ------------------------------------------------------------------ the investigation once more
func review() -> void:
	Game.start_shift({"seed": 12, "minutes": 30.0, "traffic": 0.8, "events": false, "title": "Crash"}); await frames(2); Sim.running = false
	for i in 1500: Sim.step(0.1); inq.recorder.tick()
	var g := Sim.aircraft.filter(func(a): return a.on_ground and a.phase != Aircraft.Phase.PARKED); var p := Sim.aircraft.filter(func(a): return a.is_airborne()); if g.is_empty(): g = Sim.aircraft
	Sim.crash(p[0], g[0])
	for i in 100:
		inq._process(0.1)
		if i % 10 == 0: await tree.process_frame
	ok(inq.page != null, "no investigation after a crash"); if inq.page == null: return
	inq.recorder.clips = []; var tape = inq.finding.record; var far := 0
	for id in tape.tracks: # three moments of three aircraft
		if tape.tracks[id].buf.is_empty() or far >= 3: continue
		inq.recorder.clips.append({"id": 90 + far, "kind": "best", "title": "Moment %d" % far, "text": "A plane.", "good": true, "score": 50.0 - far, "t": tape.to - 8.0, "t0": tape.to - 12.0, "t1": tape.to - 4.0, "ids": [id], "focus": id, "rec": tape, "hour": 9.0}); far += 1
	inq.page.leave.emit(); for i in 12: inq._process(0.1)
	await frames(3); ok(menu._page_name == "report", "no report after the investigation"); var d = menu.page.get_child(0)
	var many: int = d.clips.size(); print("  clips after the crash: ", many)
	for i in 14: d._process(0.1)
	press_in(d, "See the investigation again"); await frames(2); ok(inq.page != null, "the investigation does not open again")
	ok(not d.is_visible_in_tree(), "the report shines through the investigation")
	for i in 40: d._process(0.1)
	await frames(1)
	ok(d.clips.size() == many, "%d of %d clips are gone after looking at the investigation again" % [many - d.clips.size(), many])
	inq.page.leave.emit(); for i in 12: inq._process(0.1)
	await frames(3); ok(menu._page_name == "report" and menu.page.get_child(0).is_visible_in_tree() and Game.state == Game.State.REPORT, "no way back to the report")
	d = menu.page.get_child(0); for i in 14: d._process(0.1)
	# a clip that cannot be shown must not mix up the others
	ok(d.clips.size() == 3, "%d clips to choose from" % d.clips.size())
	if d.clips.size() >= 2:
		var keep: Dictionary = d.clips[1]; d.clips[0] = d.clips[0].duplicate(); d.clips[0].rec = null; d._shown = -1; d._next = 0; for i in 14: d._process(0.1)
		await frames(2); d._chips.get_child(0).pressed.emit(); for i in 14: d._process(0.1)
		ok(d._shown >= 0 and d.clips[d._shown] == keep, "the button of one clip shows another")
	press_in(d, "Main menu"); await frames(3); ok(Game.state == Game.State.MENU and not inq.stage.is_open and inq.page == null and not inq.busy(), "back in the menu with the replay still open")

func press_in(d: Node, text: String) -> void:
	for b in d.find_children("*", "BaseButton", true, false): if b.get("text") == text: b.pressed.emit(); return
	out.append("the report has no button '%s'" % text)
