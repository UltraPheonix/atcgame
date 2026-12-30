extends "res://tests/command_touch_test.gd"
## The brain behind the command screens on frozen traffic: order and conflicts of instructions, drafts, proposals from the scopes, keys,
## answers from the crews, desks worked by the computer, a screen that is switched on late, what a computer may know at each help level.

func run() -> Array:
	var was: String = Settings.data["game/help"]; Settings.data["game/help"] = "trainee"
	shift({"seed": 7, "hour": 10.0, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}})
	load("res://core/mock_traffic.gd").populate(); await open_desks([&"TWR", &"APP"]); brain.Fake.force = true
	var ended := false
	await _logic(); await _keys(); await _radar(); await _late(); _levels(); ended = true
	ok(ended, "stopped before the end"); brain.Fake.force = false; Settings.data["game/help"] = was
	await close_desks()
	return fails

func _find(ph: int, own := &"") -> Aircraft:
	for a in Sim.aircraft: if a.phase == ph and (own == &"" or a.controller == own): return a
	return null

func types() -> Array: return brain.stack.map(func(q): return q.t)

func _logic() -> void:
	var P := Aircraft.Phase; var arr := _find(P.ARRIVAL, &"APP"); var fin := _find(P.FINAL, &"TWR"); var c := brain
	for a: Aircraft in Sim.aircraft: # every instruction for every aircraft at every desk has words and blanks
		var own := a.controller
		for p in Airport.POSITIONS:
			a.controller = p; Game.select(null); Game.select(a); ok(c.is_open() and c.pos == p, "%s with %s: not open" % [a.callsign, p])
			for d in c.descs:
				if not d.enabled: continue
				c.stack = []; c.pick(d.t); ok(types() == [d.t], "%s: %s not added" % [a.callsign, d.t]); ok(c.preview().length() > 3, "%s: no words for %s" % [a.callsign, d.t])
				ok(not c.sentence().is_empty() and not c.sentence()[0].words.is_empty(), "%s: no sentence for %s" % [a.callsign, d.t]); c.close_editor(false)
			c.stack = []; c.changed()
		a.controller = own
	Game.select(arr); c.pick("APPROACH"); c.pick("HEADING"); c.pick("ALTITUDE"); ok(types() == ["HEADING", "ALTITUDE", "APPROACH"], "order spoken: %s" % [types()])
	c.pick("DIRECT"); ok(not types().has("HEADING") and c.stack.size() == 3, "direct replaces heading")
	Game.select(fin); ok(c.stack.is_empty(), "a new aircraft starts empty"); c.pick("LAND"); Game.select(arr); ok(c.stack.size() == 3, "draft kept"); Game.select(fin); ok(types() == ["LAND"], "second draft kept")
	c.pick("GO_AROUND"); ok(types() == ["GO_AROUND"], "go around replaces the landing clearance"); c.remove("GO_AROUND"); ok(c.stack.is_empty(), "removed")
	Game.select(arr); c.clear(); ok(c.propose({"t": "HEADING", "hdg": 240, "turn": ""}) and int(c.pending_cmd("HEADING").hdg) == 240 and c.editing == "HEADING", "propose heading")
	ok(c.propose({"t": "HEADING", "hdg": 95, "turn": "L"}) and c.stack.size() == 1 and int(c.pending_cmd("HEADING").hdg) == 95 and c.pending_cmd("HEADING").turn == "L", "propose again updates")
	ok(not c.propose({"t": "PUSHBACK", "face": "E"}), "propose something impossible"); c.clear()
	# the crew's answers
	c._replies[arr.id] = {"wait": true, "text": "", "atc": "x", "msg": {}, "can_correct": false}
	c._on_radio({"from": "PILOT", "ac_id": arr.id, "text": "Turning.", "kind": "READBACK"}); ok(c.can_correct(), "a readback can be challenged")
	c._replies[arr.id] = {"wait": true, "text": "", "atc": "x", "msg": {}, "can_correct": false}
	c._on_radio({"from": "PILOT", "ac_id": arr.id, "text": "Unable.", "kind": "UNABLE"}); ok(not c.can_correct(), "unable is not a readback")
	c._replies[arr.id].wait = true; c._on_radio({"from": "PILOT", "ac_id": arr.id, "text": "Checking in.", "kind": "CHECKIN"}); ok(c._replies[arr.id].wait, "its own call is not the answer")
	Game.staffing[&"APP"] = "AI"; Bus.staffing_changed.emit(); await wait(2); ok(c.pos == &"" and c.descs.is_empty() and c.stack.is_empty(), "the computer has it: nothing offered"); ok(not c.propose({"t": "HEADING", "hdg": 100}), "no proposal for the computer's plane")
	ok(area(&"APP", "work").page() == "other", "the screen does not say who has the aircraft"); look("other desk")
	Game.staffing[&"APP"] = "PLAYER"; Bus.staffing_changed.emit(); await wait(2); ok(c.pos == &"APP" and not c.descs.is_empty(), "taken over again"); c._replies.clear()

func _press(k: int) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = true; Input.parse_input_event(e); Input.flush_buffered_events()
	var u := e.duplicate(); u.pressed = false; Input.parse_input_event(u); Input.flush_buffered_events(); await wait(1)

func _keys() -> void:
	var arr := _find(Aircraft.Phase.ARRIVAL, &"APP"); var c := brain
	Game.select(null); Game.select(arr); c.clear(); await _press(KEY_V); ok(types() == ["HEADING"], "V does not start a heading: %s" % [types()])
	if c.blank != "hdg": c.open_blank("HEADING", "hdg")
	for k in [KEY_2, KEY_4, KEY_0]: await _press(k)
	ok(int(c.cmd_of("HEADING").get("hdg", 0)) == 240, "typed 240, got %s" % [c.cmd_of("HEADING").get("hdg")]); await _press(KEY_ESCAPE); ok(c.editing == "" and Game.selected == arr, "Escape goes back to the list")
	await _press(KEY_SPACE); ok(c.stack.is_empty(), "Space transmits"); ok(c._replies.has(arr.id) and c._replies[arr.id].atc != "", "words remembered"); c._replies.clear()
	Game.select(null); await _press(KEY_F); ok(Game.selected != null, "F finds nobody"); var one := Game.selected; await _press(KEY_F); ok(Game.selected != one or c.due(&"TWR").size() + c.due(&"APP").size() + c.due(&"GND").size() + c.due(&"DEL").size() < 2, "F stays on the same caller")

## A heading pulled out of a target on the radar lands in the sentence.
func _radar() -> void:
	var s := PanelScreen.new().setup("radar_app"); tree.root.add_child(s); await wait(6); var r: Control = s.content; var a := _find(Aircraft.Phase.ARRIVAL, &"APP"); r._screen = null      # it rests while nobody looks at it
	Game.select(null); brain.clear(); await tree.create_timer(0.3).timeout
	if not ok(r.tracks.has(a.id), "no track for the arrival"): s.queue_free(); return
	var p: Vector2 = r.tl.position + r._px(a.pos); s.pointer_button(p, MOUSE_BUTTON_LEFT, true); s.pointer_button(p, MOUSE_BUTTON_LEFT, false); await wait(2)
	ok(Game.selected == a and brain.ac == a, "touching the target on the radar does not open it"); var to := p + Vector2(0, -260).rotated(deg_to_rad(240.0))
	s.pointer_button(p, MOUSE_BUTTON_LEFT, true)
	for i in 6: s.pointer_move(p.lerp(to, (i + 1) / 6.0), 1)
	s.pointer_button(to, MOUSE_BUTTON_LEFT, false); await wait(3); var h: Dictionary = brain.pending_cmd("HEADING")
	ok(not h.is_empty() and absf(Units.turn(float(h.get("hdg", 0)), 240.0)) < 6.0, "a heading drawn on the radar does not reach the command screen: %s" % [h])
	ok(area(&"APP", "work").page() in ["pick", "form"], "the command screen does not open the heading"); s.queue_free(); brain.clear(); await wait(2)

func _late() -> void:
	var fin := _find(Aircraft.Phase.FINAL, &"TWR"); Game.select(fin); brain.clear(); await wait(2); await tap(&"TWR", "work", "say_LAND")
	var s := PanelScreen.new().setup("command_gnd"); tree.root.add_child(s); screens[&"GND"] = s; await wait(4)
	s.content._screen = null; ok(area(&"GND", "work").visible and area(&"GND", "work").page() == "other" and not area(&"GND", "talk").visible and area(&"TWR", "work").page() in ["form", "pick"], "a screen switched on late does not know about the call")
	# a desk only talks to the planes on its own frequency
	ok(area(&"GND", "head").guide()[1] == "%s is on Tower, 118.300" % fin.callsign, "Ground says: %s" % area(&"GND", "head").guide()[1]); ok(area(&"GND", "work").targets.all(func(t): return t.id == "back"), "Ground offers orders for a plane of the Tower"); look("another desk's plane")
	ok(await tap(&"GND", "work", "back") and Game.selected == null, "no way back to the own planes"); Game.select(fin); await wait(1); ok(types() == ["LAND"], "the unsent call of the Tower was lost at another desk")
	brain.clear(); await wait(1)

## Trainee: everything filled in. Controller: nothing that takes a look out of the window. Expert: nothing at all.
func _levels() -> void:
	var fin := _find(Aircraft.Phase.FINAL, &"TWR")
	for h in ["trainee", "controller", "expert"]:
		Settings.data["game/help"] = h; Bus.settings_changed.emit(); Game.select(null); brain._memory.clear(); brain._drafts.clear(); Game.select(fin); brain.clear(); brain.pick("LAND")
		var c: Dictionary = brain.cmd_of("LAND"); var l: Array = brain.slots(c); var full := l.filter(func(q): return c.has(q.key)).size(); var needed := l.filter(func(q): return not q.optional).size()
		print("  %s: %d of %d blanks filled in, %d open" % [h, full, l.size(), brain.open_count()])
		match h:
			"trainee": ok(brain.open_count() == 0, "trainee has open blanks")
			"controller": ok(brain.open_count() > 0 and brain.open_count() < needed, "controller: %d of %d open" % [brain.open_count(), needed]); ok(not c.has("traffic"), "the computer looked out of the window")
			"expert": ok(brain.open_count() == needed and full == 0, "expert has blanks filled in")
	brain.clear()
