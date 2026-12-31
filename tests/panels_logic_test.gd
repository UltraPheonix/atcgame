extends RefCounted
## The console panels without a display: every panel loads, survives an empty board, mock traffic and a real shift, and its buttons do what they say.
var fails := []
var tree: SceneTree
const PH := Aircraft.Phase
const MINE := ["strips_del", "strips_gnd", "strips_twr", "strips_app", "delivery", "voice_del", "voice_twr", "atis", "lighting", "runway_config", "emergency", "staffing"]

func ok(c: bool, what: String) -> void:
	if not c: fails.append(what)

func run() -> Array:
	tree = Engine.get_main_loop(); await _wait(2)
	await _strips()
	await _delivery()
	await _every_state()
	await _controls()
	return fails

func _wait(n := 3) -> void:
	for i in n: await tree.process_frame

func _start(mock := true, cfg := {}) -> void:
	var c := {"seed": 7, "hour": 10.0, "weather": "fair", "traffic": 0.8, "minutes": 60.0, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "AI"}}
	c.merge(cfg, true); Game.start_shift(c)
	if mock: Sim.time = 900.0; load("res://core/mock_traffic.gd").populate()
	Sim.running = false

func _panel(id: String) -> Array:
	var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v)
	var c := PanelScreen.make_content(id); v.add_child(c); await _wait(4)
	return [c, v]

func _find(ph: int, own := &"") -> Aircraft:
	for a in Sim.aircraft:
		if a.phase == ph and (own == &"" or a.controller == own): return a
	return null

func _strips() -> void:
	_start()
	for id in ["strips_del", "strips_gnd", "strips_twr", "strips_app"]:
		var q := await _panel(id); var c = q[0]
		ok(c.strips.size() > 0, id + " shows no strips")
		var seen := {}
		for b in c.bays:
			for i in b.list: ok(not seen.has(i), id + ": strip in two bays"); seen[i] = true
		ok(seen.size() == c.strips.size(), id + ": strip without a bay")
		var last := -100.0 # nothing overlaps
		for b in c.bays:
			ok(b.y >= last, "%s: bay %s overlaps the one above" % [id, b.id]); last = b.y + b.h
			var y: float = b.sy
			for i in b.list: ok(c.strips[i].target.y >= y - 0.1, id + ": strips overlap"); y = c.strips[i].target.y + c.strips[i].size.y
			ok(y <= b.y + b.h + 0.1, id + ": strips stick out of bay " + b.id)
		q[1].queue_free()
	var q := await _panel("strips_twr"); var c = q[0]; var f := _find(PH.FINAL, &"TWR"); var pair: String = Airport.RWY[f.approach_runway].pair
	ok(c.strips[f.id].bay == "rwy:" + pair, "an arrival is not with its runway")
	f.cleared_land = true; c.tick(0.2); ok(c.strips[f.id].bay == "rwy:" + pair, "cleared to land moves the strip away from its runway")
	c._toggle_block(pair); c.tick(0.2); ok(c.conflict != "", "no warning for a landing clearance onto a blocked runway"); c._toggle_block(pair)
	f.cleared_land = false; f.phase = PH.LANDING_ROLL; f.on_ground = true; f.pos = Vector3(200, 0, Airport.PAIRS[pair].z); c.tick(0.2); ok(c.strips[f.id].bay == "rwy:" + pair, "landing roll is not in the runway bay")
	Sim.remove_aircraft(f); await _wait(); ok(not c.strips.has(f.id), "strip stays after the aircraft has gone")
	q[1].queue_free()

func _run_radio(sec: float, until := func(): return false) -> void:
	var t := 0.0
	while t < sec and not until.call(): Sim.step(0.1); Radio._process(0.1); t += 0.1

func _delivery() -> void:
	_start(false); _run_radio(200.0, func(): return Sim.aircraft.any(func(a): return a.request == &"CLEARANCE"))
	var q := await _panel("delivery"); var c = q[0]
	ok(c.ac != null, "delivery shows no flight although one is calling")
	if c.ac == null: return
	var a: Aircraft = c.ac; var plan: Dictionary = a.tags.get("plan", {})
	c._set_value("sid", plan.get("sid", a.sid)); c._set_value("cruise", plan.get("cruise", a.cruise_fl)); c._set_value("alt", 5000)
	if plan.get("squawk", a.squawk) != a.squawk: c._new_code()
	ok(c.missing().is_empty(), "draft is not complete: %s" % [c.missing()])
	ok(c.facts().slice(0, 3).all(func(f): return f.good), "a correct clearance still fails a check: %s" % [c.facts()])
	var issues := InstructionBook.check(c.command(), a, &"DEL"); ok(issues.is_empty(), "the instruction book finds faults: %s" % [issues])
	c.read(); ok(c.job().stage == "sent", "reading does not start")
	_run_radio(60.0, func(): return c.job().stage == "heard"); ok(c.job().stage == "heard", "no readback arrives, stage " + str(c.job().stage))
	_run_radio(12.0)
	if not c.wrong_keys(c.job()).is_empty(): # a wrong readback this time: catch it, the second one must be right
		c.correct(); ok(c.job().stage == "sent", "correcting does not start"); _run_radio(60.0, func(): return c.job().stage == "heard"); ok(c.wrong_keys(c.job()).is_empty(), "still wrong after the correction"); _run_radio(12.0)
	c.accept(); _run_radio(20.0, func(): return a.has_clearance); c.tick(0.1); ok(c.job().stage == "done" and a.has_clearance, "clearance not held after the readback, stage %s, held %s" % [c.job().stage, a.has_clearance])
	c.hand_over(); _run_radio(30.0, func(): return a.controller == &"GND"); ok(a.controller == &"GND", "hand to Ground does not hand over")
	q[1].queue_free(); await _wait()

## Every panel must live through: nothing at all, mock traffic, a real shift, a restart while it is open.
func _every_state() -> void:
	_start(false)
	var open := []
	for id in MINE: var q := await _panel(id); open.append(q); ok(q[0].get_script() != null and q[0] is PanelCommon, id + " did not load")
	_start(true); await _wait(6)
	Sim.raise_alert("alert", "conflict", "Conflict test", [Sim.aircraft[0], Sim.aircraft[1]], "t1"); await _wait(6); Sim.clear_alert("t1")
	_start(false); _run_radio(120.0); await _wait(6)
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	await _wait(6)
	for q in open:
		for b in q[0].find_children("*", "Control", true, false): # nothing sticks out of its screen
			if b.is_visible_in_tree() and b is BaseButton and not _in_scroller(b):
				var r: Rect2 = b.get_global_rect(); ok(Rect2(Vector2.ZERO, q[0].size).grow(1.0).encloses(r), "%s: button '%s' at %s leaves the screen" % [q[0].get_script().resource_path, b.get("text"), r])
		var l: Array = q[0].find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not _in_scroller(b))
		for i in l.size():
			for j in range(i + 1, l.size()): ok(not l[i].get_global_rect().grow(-1.0).intersects(l[j].get_global_rect().grow(-1.0)), "%s: '%s' covers '%s'" % [q[0].get_script().resource_path, l[i].get("text"), l[j].get("text")])
		q[1].queue_free()
	await _wait()

func _in_scroller(n: Node) -> bool:
	while n != null:
		if n is PanelCommon.Scroller: return true
		n = n.get_parent()
	return false

func _click(v: SubViewport, p: Vector2) -> void:
	for k in 3:
		if k == 0: var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; v.push_input(m, true); continue
		var b := InputEventMouseButton.new(); b.position = p; b.global_position = p; b.button_index = MOUSE_BUTTON_LEFT; b.pressed = k == 1; v.push_input(b, true)
	await _wait()

func _button(c: Node, words: String) -> Control:
	for b in c.find_children("*", "BaseButton", true, false): if str(b.get("text")).begins_with(words) and b.is_visible_in_tree(): return b
	return null

## A real mouse click in the middle of the named button.
func _hit(q: Array, words: String) -> void:
	var b := _button(q[0], words); ok(b != null and not b.disabled, "no usable button '%s'" % words)
	if b != null: await _click(q[1], b.get_global_rect().get_center())

func _controls() -> void:
	_start(true)
	# lighting: turning a knob takes over from automatic, presets and automatic work
	var q := await _panel("lighting"); var c = q[0]; var k: Control = c._knobs["rwy:09R/27L"]
	ok(Game.lighting.auto, "lighting does not start automatic"); await _click(q[1], k.get_global_rect().get_center() + Vector2(24, 12)); ok(not Game.lighting.auto and Game.lighting.rwy["09R/27L"] == 1, "knob: auto %s, edge %s" % [Game.lighting.auto, Game.lighting.rwy["09R/27L"]])
	await _hit(q, "Low vis"); ok(Game.lighting.rwy["09L/27R"] == 5 and Game.lighting.twy == 4, "low visibility preset"); await _hit(q, "Beacon"); ok(not Game.lighting.beacon, "beacon switch"); await _hit(q, "Manual"); ok(Game.lighting.auto, "back to automatic"); q[1].queue_free()
	# atis
	q = await _panel("atis"); var l: String = Sim.atis.letter; await _hit(q, "Birds"); ok(Sim.atis_mod.notices.size() == 1, "remark not added"); await _hit(q, "Publish"); ok(Sim.atis.letter != l and str(Sim.atis.text).to_upper().contains("BIRDS"), "publish: letter %s, %s" % [Sim.atis.letter, Sim.atis.text]); q[1].queue_free()
	# runways: review, then confirm; too much tailwind is refused
	q = await _panel("runway_config"); Sim.weather.mean_dir = 80.0; Sim.weather.mean_kt = 8.0; Sim.weather.mean_gust = 0.0; await _hit(q, "East"); await _hit(q, "Review"); ok(Sim.rwy_config.flow == "WEST", "changed before the confirmation"); await _hit(q, "Confirm"); ok(Sim.rwy_config.flow == "EAST" and Sim.rwy_config.arr == ["09L"], "runways are %s" % [Sim.rwy_config])
	Sim.weather.mean_kt = 20.0; await _hit(q, "West"); ok(q[0].problem() != "" and _button(q[0], "Review").disabled, "20 knots of tailwind are accepted"); await _hit(q, "Undo"); q[1].queue_free()
	# emergency: the button does nothing under its cover
	q = await _panel("emergency"); c = q[0]; var a := _find(PH.FINAL); a.emergency = "engine"; Game.select(a); await _click(q[1], c._centre()); ok(c._called < 0.0 and c._open, "first click must only lift the cover"); await _wait(20); await _click(q[1], c._centre()); ok(c._called >= 0.0, "alarm not given"); ok(c.trucks() == "Fire trucks rolling", "trucks: " + c.trucks())
	await _hit(q, "09L"); ok(PanelCommon.closed_reason("09L/27R") != "", "runway not closed"); await _hit(q, "09L"); ok(PanelCommon.closed_reason("09L/27R") == "", "runway not opened"); q[1].queue_free()
	# staffing
	q = await _panel("staffing"); q[0].ask(&"APP"); await _wait(); await _hit(q, "I have it"); ok(Game.is_player(&"APP"), "taking a position over"); q[0].ask(&"APP"); await _wait(); await _hit(q, "Hand it over"); ok(not Game.is_player(&"APP"), "handing back"); q[1].queue_free()
	# radio
	q = await _panel("voice_twr"); await _wait(); var at := func(p: StringName, x: float) -> Vector2: return q[0].get_global_transform() * Vector2(x, (q[0]._rows.filter(func(r): return r[1] == p)[0][0] as Rect2).get_center().y)
	var was: bool = Radio.monitored(&"APP"); await _click(q[1], at.call(&"APP", 300.0)); ok(q[0].picked == &"APP" and Radio.monitored(&"APP") == was, "touching a desk chooses it"); await _click(q[1], at.call(&"APP", 740.0)); ok(Radio.monitored(&"APP") != was, "listen switch"); q[0].hotline(&"APP"); ok(q[0]._notes.size() == 1, "hotline")
	await _click(q[1], at.call(&"GND", 300.0)); ok(Game.active_position == &"GND", "transmit on Ground"); await _click(q[1], at.call(&"TWR", 300.0)); ok(Game.active_position == &"TWR", "transmit on Tower"); q[1].queue_free()
	# strips: click selects, dragging down reorders, dragging sideways cocks, block button
	q = await _panel("strips_twr"); c = q[0]; await _wait(30); a = _find(PH.HOLD_SHORT); var s: Control = c.strips[a.id]; Game.select(null); await _click(q[1], s.get_global_rect().position + Vector2(260, 20)); ok(Game.selected == a, "click on a strip does not select")
	var hold: Dictionary = c.bay(s.bay)
	if hold.list.size() > 1:
		var top: Control = c.strips[hold.list[0]]; var first: int = hold.list[0]; await _drag(q[1], top.get_global_rect().position + Vector2(260, 20), Vector2(4, 90)); ok(c.bay(s.bay).list[0] != first, "dragging does not reorder"); c.sort(); ok(c.bay(s.bay).list[0] == first, "Sort does not put them back in order")
	await _wait(40); await _drag(q[1], s.get_global_rect().position + Vector2(260, 20), Vector2(60, 2)); ok(s.cocked, "sideways drag does not cock")
	var hd: Control = c._heads.values()[0]; await _click(q[1], hd.get_global_rect().position + Vector2(200, 18)); ok(PanelCommon.blocked.size() == 1, "touching the headline of a runway does not mark it as blocked"); PanelCommon.blocked.clear()
	var was_sel := Game.selected; c.step(1); ok(Game.selected != was_sel and Game.selected != null, "the knob does not go to the next plane"); var few: int = c.strips.size(); c.set_show("all"); ok(c.strips.size() >= few, "All shows fewer planes than Mine"); c.set_show("later"); ok(c.strips.values().all(func(x): return x.leaving or x.ac.controller != &"TWR"), "Later shows planes that are here"); q[1].queue_free()

func _drag(v: SubViewport, p: Vector2, by: Vector2) -> void:
	var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; v.push_input(m, true)
	var b := InputEventMouseButton.new(); b.position = p; b.global_position = p; b.button_index = MOUSE_BUTTON_LEFT; b.pressed = true; v.push_input(b, true)
	for i in 6:
		m = InputEventMouseMotion.new(); m.position = p + by * (i + 1) / 6.0; m.global_position = m.position; m.relative = by / 6.0; m.button_mask = MOUSE_BUTTON_MASK_LEFT; v.push_input(m, true); await _wait(1)
	b = InputEventMouseButton.new(); b.position = p + by; b.global_position = p + by; b.button_index = MOUSE_BUTTON_LEFT; b.pressed = false; v.push_input(b, true); await _wait()
