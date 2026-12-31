extends "res://tests/command_touch_test.gd"
## The routine of a practised player on the radio glass of the Tower: how many touches and keys a landing clearance takes at every help level, a
## wrong readback corrected with two touches, a missing blank asked for and answered, switching between aircraft without losing words.

func run() -> Array:
	var was: String = Settings.data["game/help"]; var errs: bool = Settings.data["game/readback_errors"]; var rate: float = Radio.error_rate
	Settings.data["game/readback_errors"] = false;
	shift({"staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}); await open_desks([&"TWR"])
	var ended := false
	var a := await _final(9.0)
	if ok(a != null, "nobody came to land"):
		for h in ["trainee", "controller", "expert"]:
			Settings.data["game/help"] = h; Bus.settings_changed.emit()
			await _landing(a, h, false); await _landing(a, h, true)
		await _drafts(a); await _question(a); await _correction(a); ended = true
	ok(ended, "stopped before the end")
	Settings.data["game/help"] = was; Settings.data["game/readback_errors"] = errs; Radio.error_rate = rate
	await close_desks()
	return fails

func _final(nm: float) -> Aircraft:
	for i in 9000:
		Sim.step(0.1)
		for q: Aircraft in Sim.aircraft:
			if q.phase == Aircraft.Phase.FINAL and q.controller == &"TWR" and q.request == &"LANDING" and PanelCommon.final_nm(q) < nm and PanelCommon.final_nm(q) > 6.0 and q.emergency == "": return q
	return null

## Builds the clearance but does not send it: the same aircraft serves every level. Prints what a routine clearance costs.
func _landing(a: Aircraft, h: String, by_key: bool) -> void:
	brain.clear(); brain._memory.clear(); Game.select(null); await wait(2)
	var n := [0]
	for round_ in 2: # the second call of a shift is the routine one: wind and altimeter are remembered
		brain.clear(); brain._drafts.clear(); Game.select(null); glass(&"TWR").update(true); await wait(2)
		var t0 := taps; var k0 := 0
		if by_key:
			brain.select_next(); if brain.ac != a: Game.select(a)
			k0 += 1; await wait(1); brain.type_key(KEY_L); k0 += 1
			var want := plan(brain.desc("LAND"), a, &"TWR"); var guard := 0
			while brain.blank != "" and guard < 16:
				guard += 1; k0 += _keys_for(brain.current_slot(), want.get(brain.blank)); await wait(1)
			k0 += 1; n.append(k0)
		else:
			await _call(a)
			await build(&"TWR", brain.desc("LAND"), a); n.append(taps - t0 + 1)
		ok(brain.ready_to_send(), "%s: landing clearance is not complete%s" % [h, " by keyboard" if by_key else ""])
		if round_ == 0: print("  %s: \"%s\"" % [h, brain.preview()])
	# a practised hand: 0.45 s to look and aim, 0.25 s to touch; a key 0.3 s
	print("  landing clearance, %s, %s: first %d, then %d (about %.1f s)" % [h, "keys" if by_key else "touches", n[1], n[2], n[2] * (0.3 if by_key else 0.7) + (0.8 if by_key else 0.0)])
	if h != "expert": ok(n[2] <= (6 if not by_key else 7), "%s: %d %s for a routine landing clearance" % [h, n[2], "keys and touches" if by_key else "touches"])

## Who waits stands on top: the place at the top is touched. With more callers than places it is chosen on the map.
func _call(a: Aircraft) -> void:
	ok(brain.due(&"TWR").any(func(x): return x.ac == a), "%s is not among the callers" % a.callsign); var g := glass(&"TWR")
	for i in g.band.size(): if g.band[i].ac == a: ok(await tap(&"TWR", "band_%d" % i) and Game.selected == a, "a touch on a caller does not choose it"); return
	Game.select(a); taps += 1; await wait(2)

func _keys_for(s: Dictionary, v: Variant) -> int:
	match str(s.kind):
		"wind":
			var t := "%03d%02d" % [int(v.dir), int(v.kt)] + ("%02d" % int(v.gust) if int(v.gust) > 0 else "")
			for ch in t: brain.type_char(ch)
			brain.type_key(KEY_ENTER); return t.length() + 1
		"altimeter":
			for ch in str(int(v)): brain.type_char(ch)
			return 4
		"miles":
			for ch in str(int(v)): brain.type_char(ch)
			if brain.entry != "": brain.type_key(KEY_ENTER)
			return str(int(v)).length()
	var o: Array = s.options
	if s.kind == "choice" and v is int and o.all(func(x): return x.value is int) and brain.type_char(str(v)): return 1
	brain.set_value(s.key, v); return 1      # words from a list are touched on the glass: no number stands on them

func _drafts(a: Aircraft) -> void:
	Settings.data["game/help"] = "controller"; Bus.settings_changed.emit()
	brain.clear(); Game.select(a); await wait(2); await say(&"TWR", "LAND"); var had := str(brain.stack)
	var other: Aircraft = null
	for q: Aircraft in Sim.aircraft: if q != a and q.controller == &"TWR": other = q
	if other != null:
		Game.select(other); await wait(2); ok(brain.stack.is_empty(), "words for %s show up for %s" % [a.callsign, other.callsign]); Game.select(a); await wait(2)
		ok(not brain.cmd_of("LAND").is_empty() and str(brain.stack) == had, "the unsent call was lost when another aircraft was looked at")
	brain.close_editor(); await wait(2); look("overview")
	ok(await tap(&"TWR", "word_LAND_runway"), "the runway in the sentence cannot be touched"); ok(brain.blank == "runway", "touching the runway did not open it")
	ok(await tap(&"TWR", "all_orders"), "no way back to the orders"); ok(glass(&"TWR").page() == "orders", "the orders do not come back")
	ok(await say(&"TWR", "WIND"), "a second instruction cannot be added"); ok(brain.stack.size() == 2, "only %d instructions in the call" % brain.stack.size()); look("two instructions")
	await press(&"TWR", "erase"); ok(brain.stack.is_empty(), "Erase all does not erase")

## The essential blank is left open: the crew asks, the answer is one blank, and only then the instruction counts.
func _question(a: Aircraft) -> void:
	Settings.data["game/help"] = "expert"; Bus.settings_changed.emit(); done_cmds.clear()
	Game.select(null); Game.select(a); await wait(2); await say(&"TWR", "LAND"); ok(not await press(&"TWR", "say_it"), "the bar is lit while words are missing"); screens[&"TWR"].content.transmit(); ok(not brain.stack.is_empty() and brain.blank != "", "Space does not open the missing word"); brain.transmit()
	for i in 400: Sim.step(0.1); if not Radio.pending_question(a).is_empty() and not Radio.in_conversation(a): break
	var q: Dictionary = Radio.pending_question(a)
	if not ok(not q.is_empty(), "a landing clearance without a runway is not questioned"): return
	ok(not a.cleared_land, "cleared to land without a runway"); brain._process(1.0); glass(&"TWR").update(true); await wait(2); look("question")
	ok(brain.due(&"TWR").any(func(x): return x.ac == a and x.tone == "ask"), "the question does not show in the list of callers")
	ok(brain.cmd_of("LAND").has("_ask"), "the answer is not prepared"); var guard := 0
	while not brain.current_slot().is_empty() and guard < 12:
		guard += 1; var w := plan(brain.desc("LAND"), a, &"TWR"); var key: String = brain.blank
		ok(await enter(&"TWR", "LAND", key, w.get(key, "")), "cannot answer the question about %s" % key)
	print("  asked: \"%s\"  answered: \"%s\"" % [q.text, brain.preview()])
	await press(&"TWR", "say_it")
	for i in 400: Sim.step(0.1); if a.cleared_land: break
	ok(a.cleared_land, "the answer to the question did not count"); ok(Radio.pending_question(a).is_empty(), "the question stays open after the answer")

func _correction(a: Aircraft) -> void:
	Settings.data["game/help"] = "controller"; Settings.data["game/readback_errors"] = true; Radio.error_rate = 1.0; Bus.settings_changed.emit()
	var other: Aircraft = null
	for i in 6000:
		Sim.step(0.1)
		for q: Aircraft in Sim.aircraft: if q.phase == Aircraft.Phase.CLIMB and q.controller == &"TWR" and q.alt() > 900.0 and not Radio.in_conversation(q): other = q
		if other != null: break
		if i % 40 == 0: await _autopilot()
	if not ok(other != null, "nobody departed to test a wrong readback"): return
	Game.select(null); Game.select(other); await wait(2)
	await build(&"TWR", brain.desc("CONTACT"), other); await press(&"TWR", "say_it")
	for i in 400: Sim.step(0.1); if not Radio.pending_error(other).is_empty() and brain.can_correct(): break
	if not ok(brain.can_correct(), "a readback that can be corrected shows no key: %s, last %s, error %s" % [brain.reply(), done_cmds.slice(-2).map(func(q): return q[1]), Radio.pending_error(other)]): return
	glass(&"TWR").update(true); await wait(2); look("correct"); var e: Dictionary = Radio.pending_error(other)
	ok(not e.is_empty(), "the wrong readback was not made"); ok(await tap(&"TWR", "fix") and brain.is_fix(), "no key to correct the readback"); ok(await press(&"TWR", "say_it") and Radio.pending_error(other).is_empty(), "the correction did not go out")
	for i in 300: Sim.step(0.1); if other.controller != &"TWR": break
	print("  wrong readback: %s for %s, corrected with two touches" % [e.get("wrong"), e.get("right")]); ok(other.controller != &"TWR", "after the correction the hand-off does not happen")
	Radio.error_rate = 0.0; Settings.data["game/readback_errors"] = false

## Keeps the rest of the traffic moving so that somebody departs.
func _autopilot() -> void:
	for q: Aircraft in Sim.aircraft.duplicate():
		if q.controller != &"TWR" or Radio.in_conversation(q) or Radio.queue_len(&"TWR") > 0: continue
		for d in Sim.available_commands(q, &"TWR"):
			if d.enabled and d.primary and d.t != "CONTACT" or d.enabled and d.primary and q.is_arrival: Radio.transmit(&"TWR", q, [d.cmd]); return
