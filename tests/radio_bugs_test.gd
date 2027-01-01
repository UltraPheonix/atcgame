extends RefCounted
## What once went wrong with crews in trouble and with the radio, one short check for each. (Two of the list are elsewhere: the accident of the boss and the list of right answers are in hands_bugs_test.gd.)
## Without a picture, with the systems of the airport running. --part=wreck runs one of them alone.
const PARTS := ["wreck", "gone", "pan_pan", "guard", "people", "points", "tyre", "second"]
const P := Aircraft.Phase
class FakeMain extends Node3D:
	var mods := {}
	var args := {}
var f := []
var where := ""
var tree: SceneTree
var ap: AirportSystems
var said := []

func ok(yes: bool, what: String) -> void: if not yes: f.append("%s: %s" % [where, what])
func shift(his := [], more := {}) -> void:
	var d := {}; for p: StringName in Airport.POSITIONS: d[p] = "PLAYER" if p in his else "AI"
	Game.start_shift({"seed": 8, "hour": 10.0, "weather": "fair", "traffic": 0.35, "minutes": 240.0, "events": false, "dynamic_weather": false, "staffing": d}.merged(more, true))
func go(seconds: float) -> void:
	for i in int(seconds * 10.0):
		Sim.step(0.1); Radio._process(0.1)
		if i % 10 == 0: ap._sim_t = Sim.time; ap.advance(1.0)
func until(q: Callable, most: float) -> bool:
	for i in int(most):
		if q.call(): return true
		go(1.0)
	return false
func trouble(kind: String, data := {}) -> Aircraft:
	go(30.0); var hit := until(func() -> bool: return Sim.events.trigger(kind, data), 2400.0); ok(hit, "%s never begins" % kind); return Sim.events.current.ac if hit else null

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var only := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): only = a.trim_prefix("--part=")
	var was: Node = Game.main; var main := FakeMain.new(); tree.root.add_child(main); Game.main = main; ap = AirportSystems.new(); main.mods["field"] = ap; main.add_child(ap); await tree.process_frame
	for n: String in PARTS:
		if only != "" and n != only: continue
		where = n; var had := f.size(); var t0 := Time.get_ticks_msec(); await call("_" + n); print("  %-8s %s  %d s" % [n, "ok" if f.size() == had else "FAILED", (Time.get_ticks_msec() - t0) / 1000]); Game.to_menu()
	Game.main = was; main.queue_free(); await tree.process_frame; return f

## A burning plane stands on the runway and people are getting out. No colleague sends it on, the player cannot either, and it is still there when the tug comes.
func _wreck() -> void:
	shift(); var a := trouble("engine", {"fire": true, "back": true}); if a == null: return
	if not until(func() -> bool: return Sim.events.current.get("step", "") == "stands", 3000.0): ok(false, "it never stops on the runway: %s" % Sim.events.current.get("step", "over")); return
	var at := a.pos; go(120.0); ok(a.pos.distance_to(at) < 1.0, "the colleague at Tower sent it %.0f m further" % a.pos.distance_to(at))
	for t: String in ["CONTINUE_TAXI", "CONTACT", "CROSS"]: ok(not Sim.execute(a, {"t": t, "pos": &"GND", "runway": ""}).get("ok", false), "it obeys %s" % t)
	var can: Array = Sim.available_commands(a, a.controller).filter(func(d: Dictionary) -> bool: return d.enabled).map(func(d: Dictionary) -> String: return d.t); ok(not can.any(func(t: String) -> bool: return t in ["CONTINUE_TAXI", "CONTACT", "CROSS", "TAXI", "TAXI_GATE"]) and "ASK" in can, "the list of orders offers %s" % [can])
	ok(a.controller == &"TWR" and a.pos.distance_to(at) < 1.0, "it is with %s now" % a.controller)

## The plane is gone and its story with it: the runway it stood on opens again.
func _gone() -> void:
	shift(); go(60.0); var a: Aircraft = Sim.aircraft[0]; var ev: Variant = Sim.events; ev.current = {"kind": "engine", "title": "x", "ac": a, "pair": "09L/27R", "t0": Sim.time, "stage": 0, "t": Sim.time, "text": "", "mine": false, "hurt": 0, "story": [], "data": {}, "step": "stands", "shut": Sim.time, "entry": {}}; ev.history.append(ev.current.entry)
	ev.stories._shut("09L/27R", "%s stands on it" % a.callsign); ok(Sim.closed_runways.has("09L/27R"), "not closed"); Sim.aircraft.erase(a); go(5.0); ok(ev.current.is_empty() and not Sim.closed_runways.has("09L/27R"), "the empty runway stays closed: %s" % Sim.closed_runways)

## The light of the nose gear stays dark: the call for help and the question about the wheels are heard at Tower, although the plane already flies on to Approach.
func _pan_pan() -> void:
	shift([&"TWR"], {"seed": 7}); var a := trouble("gear", {"real": true}); if a == null: return
	var words := []; var hear := func(m: Dictionary) -> void: if m.get("from") == "PILOT" and int(m.get("ac_id", -1)) == a.id: words.append([m.pos, str(m.text).to_lower()])
	Bus.radio_message.connect(hear); until(func() -> bool: return float(Sim.events.current.get("declared", -1.0)) >= 0.0, 900.0); go(60.0); Bus.radio_message.disconnect(hear)
	ok(words.any(func(w: Array) -> bool: return w[0] == &"TWR" and w[1].contains("pan-pan") and w[1].contains("wheels")), "nobody at Tower hears the call for help: %s" % [words])

## The emergency radio lets both calls for help through from a desk one does not listen to, and nothing else.
func _guard() -> void:
	shift([&"TWR"]); go(5.0); var v := SubViewport.new(); v.size = PanelRegistry.P.voice_twr.res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content("voice_twr"); v.add_child(c); await tree.process_frame; c.guard_on = true
	for q: Array in [["mayday, mayday, mayday, engine fire", true], ["Pan-pan, pan-pan, pan-pan, a passenger is unconscious", true], ["good morning, ten miles out", false]]:
		Radio.log.clear(); Radio.log.append({"time": Sim.time, "from": "PILOT", "pos": &"DEL" if not c.hears(&"DEL") else &"APP", "text": q[0], "callsign": "X", "ac_id": -1})
		ok(c.guard_call().is_empty() != q[1] and c.said(16).any(func(l: Dictionary) -> bool: return l.text == q[0]) == q[1], "'%s' is %s" % [q[0], "not on the emergency radio" if q[1] else "on the emergency radio"])
	Radio.log.clear(); v.queue_free()

## The number of people on the crash alarm screen is the one the crew says, and only after somebody has asked. The boss's planes have no story, there his Tower knows it.
func _people() -> void:
	shift([&"TWR"], {"traffic": 0.8}); go(400.0); var v := SubViewport.new(); v.size = PanelRegistry.P.emergency.res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content("emergency"); v.add_child(c)
	var a: Aircraft = Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.airline != "")[0]; a.pax = 0; a.fuel_min = 41.0; a.emergency = "engine"; Game.select(a); said = await _words(c); ok(said.any(func(s: String) -> bool: return s.contains("6 people")), "a cargo plane with a crew of six: %s" % [said])
	Sim.events.current = {"kind": "engine", "ac": a, "step": "flying", "declared": Sim.time, "text": "", "known": {}, "said": {}, "stage": 0}; said = await _words(c); ok(not said.any(func(s: String) -> bool: return s.contains("people") or s.contains("41")), "nobody has asked, and it knows: %s" % [said])
	Sim.events.current.said.souls = Sim.events.stories.answer(a, "souls"); said = await _words(c); ok(said.any(func(s: String) -> bool: return s.contains("6 people, 41 minutes")), "the crew has answered: %s" % [said]); Sim.events.current = {}; Game.select(null); v.queue_free()
func _words(c: Control) -> Array:
	await tree.process_frame            # a page puts together what it shows once in a picture (panels/panel_common.gd found): what has been changed in this one it shows in the next
	var l := []; UiKit.spy = func(ci: Variant, _at: Variant, _w: Variant, _fs: Variant, _s: Variant, full: Variant) -> void: if ci == c: l.append(str(full))
	c.queue_redraw()
	for i in 3: await tree.process_frame
	UiKit.spy = Callable(); return l

## No points pop up while people are in danger. They still count.
func _points() -> void:
	shift([&"TWR"]); go(5.0); var hud: Node = load("res://ui/hud.gd").new(); tree.root.add_child(hud); var a: Aircraft = Sim.aircraft[0]
	for kind: String in ["medical", ""]: a.emergency = kind; hud.pops.clear(); Bus.score_event.emit({"points": 5, "text": "Clean call"}); ok(hud.pops.is_empty() == (kind != ""), "%s: %d points pop up" % ["a sick passenger" if kind != "" else "nobody in danger", hud.pops.size()])
	hud.queue_free()

## Parts on the runway while something else is going on: they are not forgotten, the next plane can still burst a tyre on them.
func _tyre() -> void:
	shift([&"TWR"], {"living": true, "events": true}); go(5.0); var c: Variant = Life.it.chains; var a: Aircraft = Sim.aircraft[0]; Game.field.drop_debris("09L/27R", -1.0, c.PARTS.keys().map(func(k: String) -> String: return c.PARTS[k])[0]); c.parts = {"pair": "09L/27R", "t": Sim.time, "kind": c.PARTS.keys()[0], "send": INF}; c.steps = [c.PARTS.keys()[0], "parts"]
	Sim.events.current = {"kind": "vip", "ac": a, "stage": 0}; c._burst(a, "09L/27R"); ok(not c.parts.is_empty() and Game.field.debris.has("09L/27R"), "the parts are forgotten: %s, on the runway: %s" % [c.parts, Game.field.debris.keys()])
	Sim.events.current = {}; c._burst(a, "09L/27R"); ok(c.parts.is_empty() and "tyre" in c.steps and Sim.events.current.get("kind", "") == "debris", "the next one does not burst a tyre: %s" % [c.steps])

## The second shift of a session has a clock and desks of its own. The clock of the radio ran on from shift to shift, and a desk that had spoken at the end of the last one counted as busy in the next, so
## its crews were patient with somebody who had not said a word yet (radio/radio.gd _patient), and how the long sum was rounded could decide who calls again and when.
func _second() -> void:
	var told := []; var hear := func(m: Dictionary) -> void: told[-1].append("%.1f %s %s: %s" % [Sim.time, m.get("from", ""), m.get("callsign", ""), m.get("text", "")])
	Bus.radio_message.connect(hear)
	for before: float in [0.0, 97.3]:
		if before > 0.0: told.append([]); shift([], {"traffic": 0.9, "seed": 5}); until(func() -> bool: return Radio.now >= before and Radio.channels[&"GND"].worked > Radio.now - 1.0, 900.0); ok(Radio.channels[&"GND"].worked > Radio.now - 1.0, "nobody speaks at Ground"); Game.to_menu(); told.pop_back()
		told.append([]); shift([], {"traffic": 0.9, "seed": 21}); ok(Radio.now < 0.2, "the clock of the radio begins with %.1f s" % Radio.now)
		for p: StringName in Radio.channels: ok(Radio.now - Radio.channels[p].worked > 900.0, "%s has said something %.0f s ago, before the shift began" % [p, Radio.now - Radio.channels[p].worked])
		seed(21); go(600.0); Game.to_menu()
	Bus.radio_message.disconnect(hear); ok(told[0].size() > 20, "nothing was said"); var n := 0
	while n < mini(told[0].size(), told[1].size()) and told[0][n] == told[1][n]: n += 1
	ok(told[0] == told[1], "the same shift is not the same after another one, from call %d of %d: \"%s\" and \"%s\"" % [n, told[0].size(), told[0][n] if n < told[0].size() else "", told[1][n] if n < told[1].size() else ""])
