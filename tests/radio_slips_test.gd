extends "res://tests/talk_test.gd"
## Small things that went wrong at the radio glass and must not come back: what is taken back stays away, one call names one height, a height is typed digit by digit, a call that was begun does not go
## along to another desk, the light works with a dead radio, a correction gives back what it covered, and the words on the glass are true. --only=undo (or height, type, away, light, correct, five, point, guide)

func _behaves() -> void:
	UiKit.spy = _spy; Settings.set_v("game/help", "trainee", false)
	var only := ""; for q in OS.get_cmdline_user_args(): if q.begins_with("--only="): only = q.get_slice("=", 1)
	for g: Array in [[&"TWR", [["undo", _undo], ["light", _light], ["correct", _correct], ["guide", _guide]]], [&"APP", [["height", _height], ["type", _type], ["five", _five], ["miles", _miles], ["point", _point]]], [&"TWR", [["away", _away]]]]:
		var todo: Array = g[1].filter(func(q): return only == "" or only == q[0]); if todo.is_empty(): continue
		_sit(g[0]); await _frames(8); for q in todo: Game.select(null); brain._drafts.clear(); brain.left_empty = -1; await q[1].call()
	UiKit.spy = Callable()

## At another desk, the only one of the player: the others go on handing him planes.
func _sit(d: StringName) -> void:
	desk = d; for p in [&"TWR", &"APP"]: Game.staffing[p] = "PLAYER" if p == d else "AI"
	Bus.staffing_changed.emit(); Game.set_active_position(d); Game.select(null); view.free(); side.free()
	view = _glass("work_" + String(d).to_lower()); page = view.get_child(0); side = _glass("talk_" + String(d).to_lower()); talk = side.get_child(0).page
func _wait_a_bit() -> void: for i in 4: page.tick(0.6); brain._t = 0.0; brain._process(0.1); await _frames(1)
func _kinds() -> Array: return brain.stack.map(func(c): return c.t)
func _coming_in() -> Aircraft: return _until(func(q): return q.is_arrival and not q.on_ground and q.approach_runway == "" and q.alt() > 4000.0 and not PanelCommon.sos(q))

## 1. Backspace takes the order back, and the desk does not put it in again
func _undo() -> void:
	var x := await _until_open(); ok(x != null, "nobody calls"); if x == null: return
	for i in 6: if not brain.stack.is_empty(): brain.type_key(KEY_BACKSPACE)
	ok(brain.stack.is_empty(), "Backspace leaves %s" % [_kinds()]); await _wait_a_bit(); ok(brain.stack.is_empty(), "taken back with Backspace, and it stands there again: %s" % [_kinds()])
	brain.clear(); brain.left_empty = -1; talk.say("STANDBY"); if ok_(brain.stack.size() == 1, "Stand by does nothing"): talk.say("STANDBY"); await _wait_a_bit(); ok(brain.stack.is_empty(), "Stand by was taken back, and there stands %s" % [_kinds()])
	Game.select(null); Game.select(x); await _wait_a_bit(); ok(not brain.stack.is_empty(), "chosen anew, the plane gets no answer any more")
func ok_(c: bool, t: String) -> bool: ok(c, t); return c

## 2. One height in one call, and the right one is no mistake
func _height() -> void:
	var x := _coming_in(); ok(x != null, "nobody comes in"); if x == null: return
	var before: float = x.asg_alt if x.asg_alt > 0.0 else x.alt()
	for lvl: String in ["trainee", "controller"]:
		Settings.set_v("game/help", lvl, false); Game.select(null); brain._drafts.clear(); Game.select(x); brain.erase(); brain.pick("ALTITUDE"); brain.open_blank("ALTITUDE", "ft"); brain.set_value("ft", 2000); brain.pick("APPROACH"); if brain.cmd_of("APPROACH").get("kind", "") != "ILS": brain.open_blank("APPROACH", "kind"); brain.set_value("kind", "ILS")
		ok(int(brain.cmd_of("APPROACH").get("alt", 0)) == 2000, "%s: descend 2,000, and until established %s" % [lvl, brain.cmd_of("APPROACH").get("alt")])
		brain.open_blank("ALTITUDE", "ft"); brain.set_value("ft", 4000); ok(int(brain.cmd_of("APPROACH").get("alt", 0)) == 4000, "%s: the second height does not follow the first: %s" % [lvl, brain.cmd_of("APPROACH").get("alt")])
		var bad := func(ft: int) -> Array:
			var l: Array = brain._clean(brain.stack)
			for c in l: if c.t == "APPROACH": c.alt = ft
			return InstructionBook.grade(l, x, &"APP", 5.0, lvl).issues.filter(func(i): return i.key == "alt")
		ok(bad.call(4000).is_empty(), "%s: twice the same height counts as a mistake: %s" % [lvl, bad.call(4000)]); ok(bad.call(7000).size() == 1, "%s: two different heights in one call count as clean" % lvl)
		brain.remove("ALTITUDE"); ok(absf(float(brain.cmd_of("APPROACH").get("alt", 0)) - before) < 100.0, "%s: without the first height it is the one it was told before: %s, %d" % [lvl, brain.cmd_of("APPROACH").get("alt"), before])
	Settings.set_v("game/help", "trainee", false)

## 3. A height is typed digit by digit. While a word is open no digit reaches the metal keys, and it never chooses something from a list without a number on it.
func _type() -> void:
	var x := _coming_in(); if x == null: ok(false, "nobody comes in"); return
	for q: Array in [["2500", 2500], ["3500", 3500], ["2", 2000], ["11000", 11000], ["4000", 4000], ["10000", 10000], ["25", 2500], ["1500", 1500]]:
		for t: Array in [["ALTITUDE", "ft"], ["APPROACH", "alt"]]:
			Game.select(x); brain.erase(); _forget(); brain.pick(t[0]); if t[0] == "APPROACH" and brain.cmd_of(t[0]).get("kind", "") != "ILS": brain.open_blank(t[0], "kind"); brain.set_value("kind", "ILS")
			brain.open_blank(t[0], t[1]); var past := ""; for ch: String in q[0]: if not brain.type_key(KEY_0 + int(ch)): past += ch
			ok(past == "", "%s typed for %s: %s goes to the metal keys" % [q[0], t[0], past]); ok(int(brain.cmd_of(t[0]).get(t[1], 0)) == q[1], "%s typed for %s gives %s" % [q[0], t[0], brain.cmd_of(t[0]).get(t[1])])
	# at the last level the next word is open at once: its digits are its own
	Settings.set_v("game/help", "expert", false); brain.erase(); brain._memory.clear(); brain.pick("ALTITUDE"); brain.open_blank("ALTITUDE", "ft"); brain.type_key(KEY_4); brain.open_blank("ALTITUDE", "altimeter"); for ch in "3001": brain.type_key(KEY_0 + int(ch))
	ok(int(brain.cmd_of("ALTITUDE").get("ft", 0)) == 4000 and int(brain.cmd_of("ALTITUDE").get("altimeter", 0)) == 3001, "4, then 3001: %s" % [brain.stack]); Settings.set_v("game/help", "trainee", false)
	# a list: the numbers stand on no word, so they do nothing
	for t: Array in [["APPROACH", "runway"], ["APPROACH", "kind"], ["HEADING", "turn"]]:
		brain.erase(); brain.pick(t[0]); brain.open_blank(t[0], t[1]); if brain.current_slot().is_empty(): continue
		_forget()
		for n in range(1, 6): var was := str(brain._clean(brain.stack)); ok(brain.type_key(KEY_0 + n), "%s/%s is open, and %d goes to the metal keys" % [t[0], t[1], n]); ok(str(brain._clean(brain.stack)) == was, "%s/%s is open, and %d changes it unseen: %s" % [t[0], t[1], n, brain.stack]); brain.open_blank(t[0], t[1])
	brain.erase(); _forget()
	brain.pick("ALTITUDE"); brain.close_editor(); ok(not brain.type_key(KEY_1), "no word is open, and 1 does not reach the metal key Roger"); brain.erase()

func _forget() -> void: if "_typed" in brain: brain._typed = {}      # as if a while had passed

## 4. A call that was begun at one desk does not go with the plane to the next one
func _away() -> void:
	var x := _until(func(q): return q.phase == Aircraft.Phase.FINAL and PanelCommon.final_nm(q) > 2.0 and not PanelCommon.sos(q) and Sim.available_commands(q, &"TWR").any(func(d): return d.t == "LAND" and d.enabled)); ok(x != null, "nobody on final"); if x == null: return
	Game.staffing[&"APP"] = "PLAYER"; Bus.staffing_changed.emit(); Game.select(x); brain.erase(); brain.pick("LAND"); brain.open_blank("LAND", "runway"); brain.set_value("runway", x.approach_runway); ok(not brain.cmd_of("LAND").is_empty(), "no landing clearance to begin"); Game.select(null); ok(brain._drafts.has(x.id), "a call that was begun is not kept")
	Sim.execute(x, {"t": "GO_AROUND"}); for i in 60: if x.controller == &"TWR": _run(1.0)
	if x.controller == &"TWR": Sim.set_controller(x, &"APP") if Sim.has_method("set_controller") else Sim.execute(x, {"t": "CONTACT", "pos": &"APP"})
	ok(x.controller == &"APP", "it is still with %s" % x.controller); ok(not brain._drafts.has(x.id), "the call begun at Tower is still kept"); Game.set_active_position(&"APP"); Game.select(x); ok(not "LAND" in _kinds(), "cleared to land stands on the glass of Approach: %s" % [_kinds()])
	Game.select(null); brain._drafts[x.id] = [{"t": "LAND", "runway": "27R", "_by": {"runway": "you"}}]; Game.select(x); ok(not "LAND" in _kinds(), "an order that this desk does not have stands there: %s" % [_kinds()])

## 5. and 8. With a dead radio the light signal is what is left, and nobody claims that something was said
func _light() -> void:
	var x := _until(func(q): return q.phase == Aircraft.Phase.FINAL and q.checked_in and not PanelCommon.sos(q) and PanelCommon.final_nm(q) > 3.0); ok(x != null, "nobody on final"); if x == null: return
	Game.select(x); brain.erase(); ok(talk.no("LIGHT") != "", "the light is offered to a plane that hears you"); var was: Callable = Radio.console; Radio.console = func(p): return "The radio is dead" if p == &"TWR" else ""
	brain.refresh(); ok(talk.no("LIGHT") == "", "the radio is dead, and the light says: " + talk.no("LIGHT")); ok(Radio.console.is_valid() and Radio.out_of_order(&"TWR") != "", "the radio works still")
	brain.erase(); talk.say("LIGHT"); if ok_(brain.stack.size() == 1 and talk.panel.ready_to_say(), "the light cannot be shown: %s" % [_kinds()]):
		talk.panel.transmit(); ok(brain.stack.is_empty(), "the light was shown and stands there still"); await _look_hard("after the light"); var l := " ".join(words.map(func(w): return w.t)); ok("You showed with the signal lamp" in l and not "You said" in l, "after a light signal the glass says: " + l); ok(not "ight gun" in l, "it is called the signal lamp: " + l)
	Radio.console = was; ok(not "ight gun" in str(Radio.log.slice(-3)), "the light gun is back in the log"); brain._replies.clear()

## 6. The correction covers the call that was begun, and gives it back
func _correct() -> void:
	var x := _until(func(q): return q.phase == Aircraft.Phase.FINAL and PanelCommon.final_nm(q) > 3.0 and not q.cleared_land and not PanelCommon.sos(q)); if not ok_(x != null, "nobody on final"): return
	for how: String in ["again", "sent", "another", "out"]:
		Game.select(null); brain._drafts.clear(); Game.select(x); if not ok_(_wrong(x), "no order to read back wrongly"): return
		brain.pick("WIND"); if brain.cmd_of("WIND").is_empty(): brain.pick("GO_AROUND")
		var had := _kinds(); ok(had.size() == 1, "nothing was begun"); brain.fix(); ok(brain.is_fix(), "no correction")
		match how:
			"again": brain.fix()
			"sent": talk.panel.transmit()
			"another": Game.select(null); Game.select(x); ok(brain.is_fix(), "the correction is gone with another plane chosen"); brain.fix()
			"out": talk.take_out()
		ok(not brain.is_fix() and _kinds() == had, "%s: %s was begun, after the correction there stands %s" % [how, had, _kinds()]); Radio._errors.erase(x.id); brain._replies.erase(x.id)
	brain.erase()

## 7. As many as are said
func _five() -> void:
	var x := _coming_in(); if x == null: ok(false, "nobody comes in"); return
	Game.select(x); brain.erase(); for t in ["HEADING", "ALTITUDE", "SPEED", "APPROACH", "TRAFFIC", "WIND", "ROGER", "ASK"]: if brain.stack.size() < 5 and brain.cmd_of(t).is_empty() and not brain.desc(t).is_empty() and brain.desc(t).enabled: brain._add(brain.desc(t))
	for c in brain.stack: for s in brain.open_blanks(c): if not s.options.is_empty(): c[s.key] = s.options[0].value; c._by[s.key] = "you"; brain._slot_cache.clear()
	brain.changed(); ok(brain.stack.size() == 5, "only %s" % [_kinds()]); await _now(); var k: Array = page.answer.keys.filter(func(q): return str(q.text).begins_with("Say")); ok(not k.is_empty() and k[0].text == "Say all five", "five orders, and the key says: %s" % [page.answer.keys.map(func(q): return q.text)]); brain.erase()

## A distance between the usual ones is one key more: the choices still fit under the longest hello
func _miles() -> void:
	var x := _until(func(q): return Sim.available_commands(q, &"APP").any(func(d): return d.t == "RADAR_CONTACT" and d.enabled) and q.is_arrival); if not ok_(x != null, "nobody says hello"): return
	for lvl: String in ["controller", "trainee"]:
		Settings.set_v("game/help", lvl, false); Game.select(x); brain.erase(); brain.pick("RADAR_CONTACT"); var c: Dictionary = brain.cmd_of("RADAR_CONTACT")
		for s in brain.slots(c): if not c.has(s.key) and not s.options.is_empty(): c[s.key] = s.options[-1].value; c._by[s.key] = "you"
		c.nm = 23; c._by.nm = "you"; brain.changed(); for k in ["nm", "dir"]: brain.open_blank("RADAR_CONTACT", k); await _look_hard("%s, 23 miles, %s" % [lvl, k]); ok(not talk.find("opt_23").is_empty() or not talk.find("opt_RADAR_CONTACT_nm_23").is_empty(), "23 is no choice")
	Settings.set_v("game/help", "trainee", false); brain.erase()

## 9. The altimeter has its point, as everywhere else in the tower; it is spoken digit by digit
func _point() -> void:
	var x := _coming_in(); if x == null: ok(false, "nobody comes in"); return
	var v := roundi(Sim.wx.altimeter * 100.0); var t := "%.2f" % (v / 100.0); Game.select(x); brain.erase(); brain.pick("ALTITUDE"); brain.open_blank("ALTITUDE", "altimeter"); await _look_hard("the altimeter")
	ok(("altimeter " + t) in brain.preview(), "the call says: " + brain.preview()); ok(t in talk.said, "the glass says: " + talk.said); var k: Dictionary = talk.find("opt_%d" % v); ok(not k.is_empty(), "%s is no choice" % t); ok(words.any(func(w): return w.t == t and w.r.position.y > talk.low()), "the choices have no point: %s" % [words.filter(func(w): return w.t.length() == 4 and w.t.is_valid_int()).map(func(w): return w.t)])
	var s := Phraseology.controller(&"APP", x, brain._clean(brain.stack), {"book": true}); ok("altimeter " + Phraseology.digits(str(v)) in str(s.get("spoken", "")), "spoken: %s" % [s.get("spoken")]); brain.erase()

## 10. What the guide says about the strip of metal is true for the radio screen
func _guide() -> void:
	var t := FileAccess.get_file_as_string("res://guide/pages/start.txt"); var part := t.get_slice("## The metal strip", 1).get_slice("\n->", 0); var bar: Array = side.get_child(0).controls().map(func(c): return str(c.get("text", c.id)) if not c.get("text") is Callable else "Say it"); ok("Volume" in bar, "the strip of the radio has %s" % [bar])
	ok("faint" in part and "*Radio*" in part, "nobody explains the faint letters of the radio's keys"); ok(not "*Bright*" in part or "map" in part.get_slice("*Bright*", 0).split("\n")[-1].to_lower() or "map" in part.get_slice("*Bright*", 1).get_slice("\n", 0).to_lower(), "Bright is promised for every screen")
	for p in ["radio", "trouble"]: ok(not "light gun" in FileAccess.get_file_as_string("res://guide/pages/%s.txt" % p), "%s.txt speaks of a light gun" % p)
