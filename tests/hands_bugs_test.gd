extends RefCounted
## Thirteen things that once went wrong under the player's hands, one short check for each, so that none of them comes back.
## Everything is loaded as in the game, only the world outside is missing. --part=lift runs one of them alone.
const MINE := "user://hands_bugs_airport.json"
const HIS := "user://hands_bugs_boss.json"
const STAFF := {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}
const DAY := {"day": 20728, "hour": 9.0, "weather": "fair", "traffic": 0.4, "events": false, "staffing": STAFF}
const PARTS := ["accident", "dark", "nowhere", "lift", "lesson", "digits", "crash_screen", "hints", "arrows", "first_shift", "look", "move", "speed"]
var f := []
var where := ""
var tree: SceneTree
var main: Node3D
var p: Node3D
var t: Node3D
var said := []          ## what a screen writes
var eye: Node           ## the screen we read, null = every one
var told := []          ## messages

func ok(yes: bool, what: String) -> void: if not yes: f.append("%s: %s" % [where, what])
func wait(n: int) -> void: for i in n: await tree.physics_frame
func until(q: Callable, secs: float) -> bool:
	for i in int(secs * 60.0):
		if q.call(): return true
		await tree.physics_frame
	return q.call()
func key(k: Key) -> void:
	for down in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; p._unhandled_input(e)
func again(n: Node) -> void:
	if n is CanvasItem: n.queue_redraw()
	for c in n.get_children(): again(c)
## Everything that is written on a screen now.
func words(n: Node) -> Array:
	said.clear(); again(n); eye = n
	for i in 3: await tree.process_frame
	eye = null; return said.duplicate()
func has(l: Array, w: String) -> bool: return l.any(func(s: String) -> bool: return s.contains(w))
func screen(id: String) -> Control:
	var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); return c
func shift(more := {}) -> void: Game.start_shift({"seed": 3, "events": false, "traffic": 0.5, "minutes": 60.0, "dynamic_weather": false, "staffing": STAFF}.merged(more, true)); await wait(4)
func sit(at: StringName) -> void: p.go_to_position(at); await until(func() -> bool: return not p._gliding, 4.0); p.sit(t.chairs[at]); await until(func() -> bool: return not p._gliding, 4.0); await wait(4)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var only := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): only = a.trim_prefix("--part=")
	main = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	if main.mods.has("inquiry"): main.mods.inquiry.enabled = false
	Game.world = null; for i in 6: await tree.process_frame
	p = Game.player; t = Game.tower; Game.free.path = MINE; for x: String in [MINE, HIS]: Keep.erase(x)
	var hear := func(s: String, _k: String) -> void: told.append(s)
	Bus.toast.connect(hear); UiKit.spy = func(ci: Variant, _at: Variant, _w: Variant, _fs: Variant, _s: Variant, full: Variant) -> void: if eye == null or ci == eye or eye.is_ancestor_of(ci): said.append(str(full))
	for n: String in PARTS:
		if only != "" and n != only: continue
		where = n; var was := f.size(); await call("_" + n); print("  %-13s %s" % [n, "ok" if f.size() == was else "FAILED"])
	UiKit.spy = Callable(); Bus.toast.disconnect(hear); Game.to_menu(); for x: String in [MINE, HIS]: Keep.erase(x)
	Game.free.path = FreePlay.PATH; Game.free.file = ""; main.queue_free(); await tree.process_frame; return f

## An accident in the evening of the boss is written into his own file, with what he had open, and the player's own airport stays as it was.
func _accident() -> void:
	Game.free.open(DAY.merged({"day": 20700}, true)); await wait(4); ok(Game.free.save_now() == "", "the player's airport cannot be saved"); Game.to_menu()
	Game.free.open(DAY.merged({"day": 20900, "file": HIS, "boss": "normal"}, true)); await wait(4)
	if BossMode.brain == null: ok(false, "nobody is the boss"); return
	for i in 1200: Sim.step(0.1); BossMode.it.advance()
	var open: int = BossMemory.of(BossMode.brain).open.size(); ok(open > 0, "nothing happens to the boss in two minutes")
	var a: Aircraft = Sim.aircraft[0]; Bus.crash.emit(a, null, Vector3(0, 0, Airport.PAIRS["09R/27L"].z)); Sim.crashed = true; Game.end_shift()
	ok(Game.free.saved().get("day") == 20700 and not Game.free.saved().get("closed", true), "the accident of the boss lies over the player's own airport: %s" % Game.free.saved())
	ok(Game.free.saved(HIS).get("closed", false), "the boss's own file knows nothing of the accident: %s" % Game.free.saved(HIS)); Game.to_menu()
	var s: Dictionary = Keep.read(HIS).get("state", {}); ok(s.get("boss", {}).get("open", []).size() == open, "after the way to the menu %d of his %d open things are left" % [s.get("boss", {}).get("open", []).size(), open])

## After a start by hand the colleagues come to work, also at the second dark start.
func _dark() -> void:
	for i in 2:
		await shift({"cold_start": true, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}); ok(not People.it.open and People.at(&"GND") == null, "somebody works in the dark tower")
		Startup.skip(); ok(People.it.open, "start %d: the tower is open and nobody comes" % (i + 1))
	ok(await until(func() -> bool: return People.it.all.values().any(func(q: Coworker) -> bool: return q.state != Coworker.AWAY), 90.0), "nobody has come up after a minute and a half")

## Both runways closed for landing, then for everything: every screen, every colleague and the fire engines go on working. The runner counts script errors.
func _nowhere() -> void:
	await shift({"events": true, "traffic": 0.8, "living": true}); for i in 3000: Sim.step(0.1)
	var wx := screen("weather"); var runways := screen("runway_config"); var strips := screen("strips_twr"); var radar := screen("asde_gnd"); var order := screen("order_app"); var drawn := false; Sim.wx.rvr_ft = 1200.0; await sit(&"TWR")
	for q: Array in [["dep", "dep"], ["off", "off"], ["land", "off"]]:
		runways.flow = "WEST"; runways.use = {"09L/27R": q[0], "09R/27L": q[1]}; runways.advance(); runways.advance(); var none := not q.has("land")
		ok(Sim.rwy_config.arr.is_empty() == none and (Sim.rwy_config.dep.is_empty() or q[0] == "dep"), "the screen does not close %s: %s" % [q, Sim.rwy_config])
		var l := await words(wx); ok(has(l, "KHDB") and has(l, "Runway range"), "%s: the weather screen is not whole" % [q]); await words(strips); await words(radar); await words(order)
		ok(Sim.modules.vehicles.alert(null).contains("rolling"), "%s: the crash alarm sends nobody" % [q]); Sim.modules.vehicles.recall(); for v: Dictionary in Sim.modules.vehicles.list: if v.kind == "fire": v.state = "idle"
		for tr: Dictionary in Game.field.trucks: tr.state = "station"
		p._rest = 0.01; p._gaze(0.1); p._gaze(0.1)
		for a: Aircraft in Sim.aircraft:
			var rw := [a.assigned_runway, a.approach_runway]; a.assigned_runway = ""; a.approach_runway = ""
			for d: StringName in STAFF: StripLogic.coming(a, d)
			for o: String in ["TAXI", "LAND", "PUSHBACK"]: InstructionBook.truth({"t": o}, a, &"TWR")
			a.assigned_runway = rw[0]; a.approach_runway = rw[1]
		Life.it.calls._drill(&"GND"); Life.it.director._team(&"TWR"); AirportSystems.it.staff._winter()
		for a: Aircraft in Sim.aircraft: var rw := a.assigned_runway; a.assigned_runway = ""; Life.it.wishes._visual(a, Sim.state_of(a)); a.assigned_runway = rw
		if q[0] != "land": drawn = _way(radar) or drawn
		for i in 600: Sim.step(0.1)
	for c: Control in [wx, runways, strips, radar, order]: c.get_parent().queue_free()
	ok(drawn, "nobody at Ground to draw a way for"); Sim.set_runway_config(AIControllers.config_for("WEST"))

## Ground draws the way of a plane that has no runway yet.
func _way(radar: Control) -> bool:
	for a: Aircraft in Sim.aircraft:
		if radar._taxi_desc(a).get("t", "") != "TAXI": continue
		var rw := a.assigned_runway; a.assigned_runway = ""; Game.select(a); radar.plan = {}; var hit: bool = radar.plan_click(Airport.nodes["H_" + Airport.EXITS.keys()[0]].p, 1.0); radar.plan = {}; a.assigned_runway = rw; Game.select(null); return hit
	return false

## Whoever leaves the moving lift with a key is out of it: he sees the room he is in, and the lift moves him no more.
func _lift() -> void:
	await shift(); var fl: TowerFloors = main.mods.floors; var lift := fl.lift; Game.building.breakers["lift"] = "on"
	p._place(fl.global_transform * Transform3D(Basis(), Vector3(-5.15, TowerFloors.FLOOR[&"11"] + 1.68, 4.95))); p._cam_t = 1.0; await wait(20); ok(lift.inside(), "not in the cabin: %s" % t.to_local(p.global_position))
	lift.call_to(&"8"); if not await until(func() -> bool: return lift.state == "moving", 20.0): ok(false, "the lift does not leave"); return
	ok(lift.carries() and fl.level == &"8", "the passenger is not aboard"); key(KEY_3); await until(func() -> bool: return not p._gliding, 3.0); await wait(6)
	ok(lift.state == "moving", "the ride was over too soon for this check"); ok(not lift.carries() and p.shake == 0.0, "the lift still believes that he is aboard"); ok(fl.level == &"12", "at the Tower desk he sees level %s" % fl.level)
	var at: Vector3 = p.global_position; lift.k = 0.2; Game.building.breakers["lift"] = "off"; ok(await until(func() -> bool: return lift.state in ["opening", "open"], 14.0), "no rescue"); ok(at.distance_to(p.global_position) < 0.5, "the rescue of the empty lift moves him %.1f m" % at.distance_to(p.global_position)); Game.building.breakers["lift"] = "on"

## A lesson at the training desk: the airport of the player is saved before it, and is there afterwards.
func _lesson() -> void:
	Keep.erase(MINE); Game.free.open(DAY.merged({"day": 20750}, true)); await wait(4); for i in 250: Sim.step(0.1)
	var desk := screen("train_desk"); desk.picked = 1; desk.start(); desk.start(); await wait(6); ok(Sim.cfg.get("title", "") == "Landings, one after another", "the lesson does not start"); Game.to_menu(); desk.get_parent().queue_free()
	ok(Game.free.saved().get("day") == 20750, "the airport is gone after a lesson: %s" % Game.free.saved())

## Leaning in to a screen with a metal strip the numbers press its keys, and nothing else: nobody is lifted out of the chair.
func _digits() -> void:
	await shift(); await sit(&"DEL"); var n := 0
	for id: String in ["command_del", "strips_del", "asde_twr", "asde_gnd", "voice_twr"]:
		var s: ControlStrip = t.panels[id].strip; if s == null: ok(false, id + " has no strip"); continue
		if not p.seated: await sit(&"DEL")
		for k: int in range(s.keys.size() + 1, 7): n += 1; p.focus_panel(id); key(KEY_0 + k as Key); ok(p.focused_panel_id == id and p.seated != null, "%s: number %d, for which it has no key, lifts the player out of the chair" % [id, k])
	ok(n > 5, "only %d numbers without a key" % n); var plain := ""
	for id: String in t.panels: if t.panels[id].strip == null and PanelRegistry.P[id].ctx.get("position", &"") == &"" and absf(t.panels[id].global_position.y - p.global_position.y) < 2.0: plain = id
	if plain != "": p.focus_panel(plain); key(KEY_2); await until(func() -> bool: return not p._gliding, 4.0); ok(p.focused_panel_id == "" and p.seated == null, "%s: a screen without a strip keeps the way to the desks" % plain)
	p.unfocus()

## The crash alarm screen shows what is known about the plane, and never a list of what to do.
func _crash_screen() -> void:
	await shift({"traffic": 1.0}); for i in 6000: Sim.step(0.1)
	var c := screen("emergency"); Game.select(null); var quiet := await words(c)
	ok(not "KIND" in c and not "ticks" in c, "the list of steps is still there")
	for w: String in ["Runway kept free", "Fire service called", "People and fuel asked", "Next to land"]: ok(not has(quiet, w), "nothing is wrong, and it says '%s'" % w)
	var a: Aircraft = null; for x: Aircraft in Sim.aircraft: if x.is_arrival and not x.on_ground: a = x
	for kind: String in ["engine", "hydraulic", "radio", "fuel"]:
		a.emergency = kind; a.squawk = "7600" if kind == "radio" else "2222"; Bus.emergency_started.emit(a, kind); Game.select(a); var l := await words(c)
		ok(has(l, a.callsign) and has(l, str(AircraftTypes.get_type(a.type).name)), "%s: the facts about %s are missing: %s" % [kind, a.callsign, l])
		for w: String in ["Runway kept free", "Fire service called", "People and fuel asked", "Next to land", "Steady green light", "Show a light"]: ok(not has(l, w), "%s: it tells the player what to do: '%s'" % [kind, w])
	a.emergency = ""; Game.select(null)
	# a real crew: what it has not said yet nobody knows; what it has said stands there
	var got := false
	for i in 3000:
		got = ["engine", "medical", "gear"].any(func(k: String) -> bool: return Sim.events.trigger(k, {"fire": false}))
		if got: break
		Sim.step(0.1)
	if got:
		a = Sim.events.current.ac; for i in 1200: if float(Sim.events.current.get("declared", -1.0)) < 0.0: Sim.step(0.1)
		Game.select(a); var l := await words(c); ok(has(l, "Not known yet") and not has(l, " people") and not has(l, " fuel"), "people and fuel are known before anybody asked: %s" % [l])
		Sim.events.stories.asked(a, "souls"); l = await words(c); ok(has(l, " people, "), "the crew has said how many they are, the screen does not know: %s" % [l])
	else: ok(false, "no plane for a real emergency")
	Game.select(null); c.get_parent().queue_free()

## What the hands can do is written where one looks: under the dot, above the pointer, or at the foot of the picture.
func _hints() -> void:
	await shift(); var v: Control = main.mods.hud.view; main.mods.hud.visible = true; await sit(&"DEL"); p.focus_panel("asde_gnd"); await wait(60)
	var strip: ControlStrip = t.panels["asde_gnd"].strip; var h := strip.control("zoom"); p.set_physics_process(false); p.set_process(false); p._thing = h; p.prompt_text = p._prompt(); ok(p.prompt_text != "", "no words for the knob")
	said.clear(); v.queue_redraw(); await tree.process_frame; await tree.process_frame; ok(has(said, p.prompt_text), "leaning in, the pointer on a knob: nothing says that Q and E turn it")
	p.unfocus(); p.set_cursor_mode(true); p._thing = h; p.prompt_text = "Click   Test lamp"; said.clear(); v.queue_redraw(); await tree.process_frame; await tree.process_frame; ok(has(said, "Test lamp"), "with the free pointer on a switch no words appear")
	p._thing = null; p.prompt_text = "Q  Incidents  E"; said.clear(); v.queue_redraw(); await tree.process_frame; await tree.process_frame; ok(has(said, "Incidents"), "words for the hands at the desk of the boss do not appear")
	p.set_cursor_mode(false); p.prompt_text = ""; p.set_physics_process(true); p.set_process(true)

## UiKit.tri takes degrees. Nobody hands it radians.
func _arrows() -> void:
	var n := 0
	for path: String in _scripts("res://"):
		var s := FileAccess.get_file_as_string(path); var i := s.find("UiKit.tri(")
		while i >= 0:
			var args: Array[String] = [""]; var deep := 0
			for k in range(i + 10, s.length()):
				var c := s[k]
				if c == ")" and deep == 0: break
				deep += int(c in "([{") - int(c in ")]}")
				if c == "," and deep == 0: args.append("")
				else: args[-1] += c
			n += 1; var a := args[3] if args.size() > 4 else "?"; var line := s.count("\n", 0, i) + 1
			ok(a != "?" and (a.contains("rad_to_deg(") or not (a.contains("deg_to_rad") or a.contains("PI") or a.contains("TAU") or a.contains("angle()"))), "%s:%d gives a triangle radians: %s" % [path, line, a.strip_edges()]); i = s.find("UiKit.tri(", i + 10)
	ok(n > 20, "only %d triangles found" % n)

func _scripts(dir: String) -> Array:
	var out := []
	for x in DirAccess.get_files_at(dir): if x.ends_with(".gd"): out.append(dir.path_join(x))
	for x in DirAccess.get_directories_at(dir): if not x.begins_with(".") and not x in ["tests", "tools", "docs", "assets"]: out.append_array(_scripts(dir.path_join(x)))
	return out

## The first lesson uses the names that stand on the screens, and says how to lean in from the chair.
func _first_shift() -> void:
	var s := FileAccess.get_file_as_string("res://ui/tutorial.gd").to_lower()
	for w: String in ["surface radar", "command screen", "press correct"]: ok(not s.contains(w), "it speaks of the '%s', which nobody finds" % w)
	var keys := FileAccess.get_file_as_string("res://panels/command_page.gd"); ok(s.contains("no, correct it") == keys.contains("\"No, correct it\""), "the key for a wrong readback has another name on the screen")
	var tut: Variant = load("res://ui/tutorial.gd").new(); tut._landed = Aircraft.new(); tut.learnt = {"look": 1}; tut._task = {}
	var c: Dictionary = tut._think(); ok(c.get("kind") == "lean" and c.key == "Double-click" and c.body.contains("ground radar"), "leaning in from the chair: %s" % c); tut.free()
	var c2 := screen("asde_twr"); ok(has(await words(c2), "Ground radar"), "the large screen is not called Ground radar"); c2.get_parent().queue_free(); ok(PanelRegistry.P.command_twr.title == "Talk", "the screen for orders is called %s" % PanelRegistry.P.command_twr.title)

## The hint of the first sit names the key that always works, and only where there is a window.
func _look() -> void:
	var was: Variant = Settings.get_v("game/hints"); Settings.set_v("game/hints", true, false); Settings.set_v("game/learnt", {}, false); await shift(); p._told = false; told.clear()
	await sit(&"APP"); ok(not has(told, "to look at the plane"), "a hint about looking out in a room without windows"); ok(not p._told, "the hint is used up in the radar room")
	await sit(&"GND"); var l := told.filter(func(s: String) -> bool: return s.contains("to look at the plane")); ok(l.size() == 1 and l[0].contains("Option"), "at Ground, where V means Give way, it says %s" % [l]); Settings.set_v("game/hints", was, false)

## The knob Move moves the picture at once, whatever the view was.
func _move() -> void:
	await shift(); var c := screen("asde_gnd"); await wait(4); var knob: Dictionary = c.controls().filter(func(d: Dictionary) -> bool: return d.get("id") == "move")[0]
	for view: String in ["field", "follow", "gates"]:
		Game.select(Sim.aircraft[0]); c.set_view(view); await wait(4); knob.write.call(600.0); await wait(30); ok(absf(float(knob.read.call()) - 600.0) < 1.0, "in the view '%s' Move goes back to %.0f" % [view, knob.read.call()])
	Game.select(null); c.get_parent().queue_free()

## [ and ] change the speed of an ordinary shift, and never of the endless airport.
func _speed() -> void:
	var hud: Node = main.mods.hud; await shift(); hud.set_speed(2.0); ok(Sim.time_scale == 2.0, "an ordinary shift does not run faster"); hud.set_speed(1.0)
	Game.free.open(DAY); await wait(2); told.clear(); hud.toasts.clear(); hud.set_speed(2.0); ok(Sim.time_scale == 1.0, "free play runs at %.0f times" % Sim.time_scale); ok(hud.toasts.any(func(x: Dictionary) -> bool: return x.text.contains("real life")), "nothing says why"); Game.to_menu()
