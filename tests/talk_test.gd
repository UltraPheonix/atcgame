extends "res://tests/work_test.gd"
## The radio glass of a desk (panels/talk_page.gd): every order of the desk and every blank of it has a way to it, at all three levels of help; no word is cut or lies on another one, not in the
## longest sentence either; a value the game has filled in can be chosen again; and what is said goes out by the bar on the metal alone.
## --out=DIR [--shots=1,2,HEADING.hdg,...] pictures of the states of the drawings and of the choices for a word (needs a display), --desk=GND for another desk, --long pictures of the longest sentences

var words: Array = []                    ## what was written on the glass since it was last looked at
func _spy(ci: CanvasItem, p: Vector2, w: float, fs: int, t: String, full: String) -> void: if ci is Control and ci.get_parent() == talk: words.append({"of": ci, "r": Rect2(p.x, p.y - fs * 0.80, w, fs * 0.92), "t": t, "full": full, "fs": fs})

## The whole glass once more, and what is wrong with it.
func _fresh_page() -> void:
	for p in talk.parts: if not p.draw.is_connected(_again.bind(p)): p.draw.connect(_again.bind(p))
	words = []; talk._due = true; for p in talk.parts: p.sig = null
	talk.queue_redraw(); await _frames(2)
func _again(p: Control) -> void: words = words.filter(func(w): return w.of != p)      # a part that is drawn twice counts once
func _look_hard(where: String) -> void:
	await _fresh_page(); for t in talk.flaws(): _bad("%s: %s" % [where, t])
	for i in words.size():
		var a: Dictionary = words[i]; if a.t != a.full: _bad("%s: \u201c%s\u201d is cut to \u201c%s\u201d" % [where, a.full, a.t])
		if a.t.contains("\u2026"): _bad("%s: \u201c%s\u201d ends in dots" % [where, a.t])
		if a.fs < 19: _bad("%s: \u201c%s\u201d is only %d high" % [where, a.t, a.fs])
		if not Rect2(0, 0, 860, 1036).encloses(a.r): _bad("%s: \u201c%s\u201d sticks out" % [where, a.t])
		for k in i: if words[k].r.grow(-1).intersects(a.r.grow(-1)): _bad("%s: \u201c%s\u201d lies on \u201c%s\u201d" % [where, a.t, words[k].t])
	if talk.page() in ["orders", "pick", "ask"]: var q: Dictionary = talk.Sentence.lay(talk.Sentence.pieces(brain), talk.W, talk.low() - 10.0 - talk.SAY - 50.0) if not (brain.stack.is_empty() and brain.reply().get("wait", false)) else {}; if q.get("over", false): _bad("%s: the sentence is too long: %s" % [where, brain.preview()])
var _bads := {}
func _bad(t: String) -> void: var k := t.get_slice(":", 0) + t.get_slice(":", 1).left(24); if not _bads.has(k): _bads[k] = true; ok(false, t)

func _behaves() -> void:
	UiKit.spy = _spy
	var only := ""; for q in OS.get_cmdline_user_args(): if q.begins_with("--only="): only = q.get_slice("=", 1)
	for f: Array in [["orders", _every_order], ["filled", _filled_in], ["long", _long], ["states", _states]]: if only == "" or only == f[0]: var t0 := Time.get_ticks_msec(); await f[1].call(); print("  %s: %d s" % [f[0], (Time.get_ticks_msec() - t0) / 1000])
	UiKit.spy = Callable()

## Every order in every situation at every level, with every blank open.
func _every_order() -> void:
	var types := {}; var blanks := {}
	for lvl: String in InstructionBook.HELP:
		Settings.set_v("game/help", lvl, false); var seen := {}
		for turn in 6:
			for q: Aircraft in Sim.aircraft.duplicate():
				if q.controller != desk or seen.size() > 60: continue
				Game.select(q); if talk.panel.ac() == null or not talk.panel.mine(): continue
				brain.erase(); await _frames(1)
				for d: Dictionary in brain.descs.duplicate():
					var kind: String = d.t + str(q.phase); if not d.enabled or seen.has(kind): continue
					seen[kind] = true; types[d.t] = true; brain.erase(); talk._all = q.id; await _fresh_page()
					if d.t in talk.Words.METAL: ok(not talk.panel._cannot(d.t), "the key for %s is dead" % d.t); talk.say(d.t)
					else: var k: Dictionary = talk.find("say_" + d.t); if k.is_empty(): _bad("%s: no way to it for %s, %s" % [d.t, q.callsign, q.phase_name()]); continue
					else: k.do.call()
					var c: Dictionary = brain.cmd_of(d.t); if c.is_empty(): _bad("%s: a touch on it does nothing for %s" % [d.t, q.callsign]); continue
					await _parts(d.t, "%s %s" % [lvl, d.t], blanks)
			_run(25.0)
	brain.erase(); Settings.set_v("game/help", "trainee", false); print("  orders: %s" % ", ".join(types.keys())); print("  blanks: %s" % ", ".join(blanks.keys()))

## From the page with all orders to every blank of this order with touches only, and there one choice.
func _parts(t: String, where: String, blanks: Dictionary) -> void:
	brain.close_editor(); await _look_hard(where); var todo: Array = brain.slots(brain.cmd_of(t)).map(func(s): return s.key); var reached := {}
	for turn in 3:
		for k: String in todo:
			if reached.has(k) or brain.slot(brain.cmd_of(t), k).is_empty(): continue
			brain.close_editor(); talk._all = brain.ac.id; await _fresh_page(); var way: Dictionary = talk.find("word_%s_%s" % [t, k])
			if way.is_empty(): way = talk.find("say_%s/%s" % [t, k])
			if way.is_empty(): # by the choices of the order: it is on the same page, or stands under Also say
				talk._open_first(t); await _fresh_page(); way = talk.find("also_" + k); if way.is_empty() and k in talk.Pick.keys_of(t, brain.blank): reached[k] = true; blanks["%s/%s" % [t, k]] = true; continue
				if way.is_empty(): for w in talk.targets.filter(func(q): return q.id.begins_with("word_" + t)): if way.is_empty(): brain.close_editor(); w.do.call(); await _fresh_page(); way = talk.find("also_" + k); if way.is_empty() and k in talk.Pick.keys_of(t, brain.blank): way = {"do": func(): pass}
			if way.is_empty(): continue
			way.do.call(); reached[k] = true; blanks["%s/%s" % [t, k]] = true; await _look_hard("%s/%s" % [where, k])
			var s: Dictionary = brain.slot(brain.cmd_of(t), k); var l: Array = talk.targets.filter(func(q): return q.id.begins_with("opt_") or q.id.begins_with("way_") or q.id.begins_with("pad_"))
			if l.is_empty() and not s.is_empty() and not (s.kind == "traffic" and s.options.is_empty()) and k != "route" and not words.any(func(w): return w.t.begins_with("Choose the ")): _bad("%s/%s: nothing to choose" % [where, k])
	for k in todo: if not reached.has(k) and not brain.slot(brain.cmd_of(t), k).is_empty(): _bad("%s/%s: no way to this part" % [where, k])

## What stands in the sentence can be chosen again, also a value between the usual ones.
func _filled_in() -> void:
	Settings.set_v("game/help", "trainee", false)
	for q: Aircraft in Sim.aircraft.duplicate():
		if q.controller != desk: continue
		Game.select(q); if not talk.panel.mine(): continue
		for d: Dictionary in brain.descs.duplicate():
			if not d.enabled or d.t in talk.Words.METAL: continue
			brain.erase(); brain.pick(d.t); if brain.cmd_of(d.t).is_empty(): continue
			for x in [["HEADING", "hdg", 275], ["APPROACH", "alt", 2500], ["ALTITUDE", "ft", 4300], ["SPEED", "kt", 187], ["TAKEOFF", "heading", 283]]: if x[0] == d.t and brain.cmd_of(d.t).has(x[1]): brain.cmd_of(d.t)[x[1]] = x[2]; brain.cmd_of(d.t)._by[x[1]] = "you"; brain.changed()
			for s in brain.slots(brain.cmd_of(d.t)):
				var c: Dictionary = brain.cmd_of(d.t); if not c.has(s.key) or str(c[s.key]) == "" or s.kind in ["wind", "route"]: continue
				brain.open_blank(d.t, s.key); await _fresh_page(); var v: String = str(c[s.key]); var there: bool = talk.targets.any(func(t): return t.id == "opt_" + v or t.id == "opt_%s_%s_%s" % [d.t, s.key, v])
				if s.kind == "altitude" and s.options.is_empty(): there = not talk.find("opt_th_%d" % (int(v) / 1000)).is_empty()
				if not there: _bad("%s/%s: %s stands in the sentence and not among the choices" % [d.t, s.key, v])
	brain.erase()

## The longest calls that can be put together at this desk: five orders, all that belongs to them.
const LONG := {&"TWR": [["LAND", "EXIT", "TRAFFIC", "WIND", "CONTACT"], ["TAKEOFF", "TRAFFIC", "WIND", "CONTACT", "ASK"], ["CROSS", "GIVE_WAY", "TRAFFIC", "CONTACT", "ROGER"], ["CONTINUE", "TRAFFIC", "EXIT", "TELL_GEAR", "ASK"]],
	&"GND": [["TAXI", "GIVE_WAY", "CONTACT", "ASK", "ROGER"], ["PUSHBACK", "ROGER", "CONTACT", "ASK"], ["TAXI_GATE", "GIVE_WAY", "ASK", "ROGER", "CONTACT"]],
	&"APP": [["RADAR_CONTACT", "HEADING", "ALTITUDE", "SPEED", "APPROACH"], ["HEADING", "ALTITUDE", "SPEED", "APPROACH", "CONTACT"], ["TRAFFIC", "DIRECT", "ALTITUDE", "SPEED", "CONTACT"], ["RADAR_CONTACT", "TRAFFIC", "HEADING", "ALTITUDE", "SPEED"]], &"DEL": [["CLEARANCE", "ROGER", "ASK"]]}
var shot := Callable()                   ## for the pictures
func _say_all(l: Array) -> void:
	brain.erase()
	for t: String in l:
		var d: Dictionary = brain.desc(t); if d.is_empty() or not d.enabled or not brain.cmd_of(t).is_empty(): continue
		brain._add(d); var c: Dictionary = brain.cmd_of(t)
		for s in brain.slots(c): if s.optional and not c.has(s.key) and not s.options.is_empty(): c[s.key] = s.options[-1].value; c._by[s.key] = "you"; brain._slot_cache.clear()
	brain.close_editor(); brain.changed()
func _long() -> void:
	Settings.set_v("game/help", "trainee", false); var most := {}
	for turn in 10:
		for q: Aircraft in Sim.aircraft.duplicate():
			if q.controller != desk: continue
			Game.select(q); if not talk.panel.mine(): continue
			for i in LONG[desk].size():
				talk._all = q.id; _say_all(LONG[desk][i]); if brain.stack.is_empty(): continue
				var n: int = brain.preview().length(); if n <= most.get(i, [0])[0]: continue
				await _look_hard("the long call %d" % i); most[i] = [n, brain.preview()]; if shot.is_valid(): await shot.call("long_%d" % i)
		_run(30.0)
	for i in most: print("  the longest call: ", most[i][1])
	brain.erase()

## The other things the page can say.
func _states() -> void:
	Settings.set_v("game/help", "trainee", false); Game.select(null); await _look_hard("nobody chosen"); ok(talk.page() == "" and not talk.panel.ready_to_say(), "nobody chosen, and the bar is lit")
	var far: Array = Sim.aircraft.filter(func(q): return q.controller != desk and q.controller != &""); if not far.is_empty(): Game.select(far[0]); await _look_hard("a plane of another desk"); ok(talk.page() == "other", "a plane of another desk gives the page %s" % talk.page())
	Game.select(null); brain._drafts.clear(); var x := await _until_open(); if x == null: return
	# erased means erased
	ok(talk.panel.ready_to_say(), "the usual answer is there, and the bar is dark: %s" % [brain.stack]); talk.panel.erase(); page.tick(1.0); ok(brain.stack.is_empty(), "what was erased comes back by itself"); await _look_hard("nothing chosen"); ok(talk.said.contains("what?"), "an empty sentence says: " + talk.said)
	# an order that is begun and that the plane can no longer be given: nothing on offer belongs to it any more
	for t: String in ["APPROACH", "TAKEOFF", "LAND", "CROSS", "CLEARANCE", "PUSHBACK"]:
		if not brain.desc(t).is_empty(): continue
		brain.stack = [{"t": t, "_by": {}}]; brain._slot_cache.clear(); ok(brain.advice() == "" and brain.warning(brain.desc(t)) == "", "%s is not on offer any more, and there is a warning about it" % t); await _look_hard("%s, not on offer any more" % t)
	ok(brain._add({}).is_empty(), "an order that is not on offer was added"); brain.erase()
	# a faint order says why
	var dim: Array = talk.orders_of()[0].filter(func(id): return talk.state_of(id) == "no"); if not dim.is_empty(): talk.find("say_" + dim[0]).do.call(); await _look_hard("a faint order"); ok(brain.stack.is_empty() and talk._why[0].length() > talk._name(dim[0]).length() + 6, "a faint order gives no reason: " + talk._why[0])
	# the metal words
	for t: String in talk.Words.METAL:
		if talk.panel._cannot(t): continue
		talk.say(t); await _look_hard("the word " + t); ok(not brain.cmd_of(t).is_empty(), "the key %s does nothing" % t); if t != "LIGHT": ok(talk.panel.ready_to_say(), "%s is not ready to be said" % t)
		if t in talk.Words.ALONE: ok(brain.stack.size() == 1, "%s is said together with something else: %s" % [t, brain.stack])
		talk.panel.erase()
	# a call that is begun stays with its plane, and stands at the top
	var o: Array = Sim.aircraft.filter(func(q): return q != x and q.controller == desk and q.phase != Aircraft.Phase.CRASHED); Game.select(x); if brain.stack.is_empty(): brain.pick(page.Answers.usual(brain) if page.Answers.usual(brain) != "" else "ROGER")
	for c in brain.stack: for k in c._by.keys(): c._by[k] = "you"
	if brain.stack.any(func(c): return not c._by.is_empty()) and not o.is_empty(): Game.select(o[0]); await _look_hard("a call put aside"); ok(talk.band.any(func(q): return q.st == "kept" and q.ac == x), "the call that was begun is nowhere: %s, %s, %s" % [x.callsign, brain._drafts.get(x.id), talk.band])
	# a wrong readback: the right words stand there first, and go out with the bar
	Game.select(x); brain._drafts.clear(); brain.erase(); await _readback(x)
	Game.select(null); brain._drafts.clear()

func _wrong(x: Aircraft) -> bool:
	for t: String in ["LAND", "TAKEOFF", "TAXI", "ALTITUDE", "HEADING", "CONTACT", "CLEARANCE", "TAXI_GATE", "PUSHBACK", "CROSS"]:
		var d: Dictionary = brain.desc(t); if d.is_empty() or not d.enabled: continue
		brain.erase(); brain.pick(t); if brain.open_count() > 0: continue
		var cmd: Dictionary = brain._public(brain.cmd_of(t)); brain.erase()
		var e := {"cmd": cmd, "wrong_cmd": cmd, "pos": desk, "left": 30.0}; var key: String = {"LAND": "runway", "TAKEOFF": "runway", "TAXI": "runway", "ALTITUDE": "ft", "HEADING": "hdg", "CONTACT": "freq", "CLEARANCE": "squawk", "TAXI_GATE": "stand", "CROSS": "runway"}.get(t, "")
		if key == "" or not cmd.has(key): continue
		e.merge({"key": key, "right": cmd[key], "wrong": {"runway": "09R", "ft": 9000, "hdg": 120, "freq": "121.9", "squawk": "4127", "stand": "12"}[key]}); Radio._errors[x.id] = e; brain._replies[x.id] = {"text": "x", "atc": "", "wait": false, "can_correct": true, "real": Time.get_ticks_msec(), "time": Sim.time}; return true
	return false
func _readback(x: Aircraft) -> void:
	if not _wrong(x): print("  no order to read back wrongly"); return
	await _look_hard("a wrong readback"); var k: Dictionary = talk.find("fix"); ok(not k.is_empty(), "no key to correct the readback"); if k.is_empty(): return
	k.do.call(); await _look_hard("the correction"); ok(brain.is_fix() and talk.panel.ready_to_say() and "negative" in talk.said, "the correction stands there as: " + talk.said); var words_: String = brain.preview(); talk.panel.transmit(); ok(brain.stack.is_empty(), "the correction does not go out")
	ok(str(brain.reply().get("atc", "")) == words_, "and it says something else: %s, %s" % [words_, brain.reply().get("atc", "")]); Radio._errors.erase(x.id)

# ------------------------------------------------------------------ pictures
func _pictures(a: Dictionary) -> void:
	Settings.set_v("game/help", a.get("help_level", "trainee"), false); RenderingServer.render_loop_enabled = false; side.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	shot = func(n: String) -> void:
		await _fresh_page(); RenderingServer.render_loop_enabled = true; await _frames(3); await RenderingServer.frame_post_draw
		side.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, String(desk).to_lower(), n]); print("SHOT ", n, " ", Game.selected.callsign if Game.selected else "-", " ", talk.said); RenderingServer.render_loop_enabled = false
	for s: String in a.get("shots", "1,2,5,6,10,12").split(","):
		if s == "long": await _long(); continue
		var x := await _stage(s, a); if x == null and s != "0": print("nobody found for ", s); continue
		await shot.call(s); Settings.set_v("game/help", a.get("help_level", "trainee"), false)
	RenderingServer.render_loop_enabled = true; Settings.set_v("game/help", "trainee", false)

## One moment of the drawings: the plane it is about, null when there is none.
func _stage(s: String, a: Dictionary) -> Aircraft:
	Game.select(null); brain._drafts.clear(); brain.left_empty = -1; var x: Aircraft = null
	match s:
		"1": x = await _until_open()                                                   # the usual answer
		"6": x = await _until_open(); brain.erase()                                    # nothing chosen
		"0": pass                                                                      # nobody chosen
		"2": x = _until(func(q): return q.phase == Aircraft.Phase.LINED_UP); Game.select(x); if x != null: for t in ["TAKEOFF", "TRAFFIC", "CONTACT"]: if brain.cmd_of(t).is_empty(): brain.pick(t)
		"3": x = _until(func(q): return q.request == &"TAXI"); Game.select(x); if x != null: brain.pick("GIVE_WAY"); brain.open_blank("TAXI", "route")
		"4": # everything is said but why
			Settings.set_v("game/help", "controller", false); x = _until(func(q): return q.is_arrival and not q.on_ground and q.approach_runway == "" and q.alt() > 5000.0 and Units.dist_nm(q.pos, Vector3.ZERO) < 25.0); Game.select(x); if x == null: return null
			brain.erase(); for t in ["HEADING", "ALTITUDE", "SPEED", "APPROACH"]: brain.pick(t)
			for n in 16:
				var l := []; for c in brain.stack: for q in brain.open_blanks(c): if q.key != "reason": l.append([c.t, q])
				if l.is_empty(): break
				var c_: Dictionary = brain.cmd_of(l[0][0]); var q: Dictionary = l[0][1]; brain.open_blank(l[0][0], q.key); brain.set_value(q.key, {"hdg": 300, "ft": 3000, "kt": 180, "alt": 3000, "altimeter": roundi(Sim.wx.altimeter * 100.0), "way": "descend" if c_.t == "ALTITUDE" else "reduce", "turn": "R" if Units.turn(x.heading, 300.0) > 0.0 else "L"}.get(q.key, q.options[0].value if not q.options.is_empty() else 1))
			brain.open_blank("HEADING", "reason")
		"5", "9": # an emergency and a wrong readback; 5 = the right words stand there already
			x = _until(func(q): return q.phase == Aircraft.Phase.FINAL and PanelCommon.final_nm(q) > 8.0 or desk != &"TWR" and q.is_arrival and not q.on_ground); Game.select(x); if x == null: return null
			Sim.events.current = {}; Sim.events.trigger(a.get("kind", "gear" if desk == &"TWR" else "medical"), {"ac": x})
			for i in 40: if not PanelCommon.sos(x) and not x.on_ground: _run(5.0)
			_wrong(x); if brain._replies.has(x.id): brain._replies[x.id].real = Time.get_ticks_msec()
			if s == "5": brain.fix()
		"longest": x = _until(func(q): return q.phase == Aircraft.Phase.FINAL and PanelCommon.final_nm(q) > 5.0 if desk == &"TWR" else q.request in [&"CLEARANCE", &"TAXI"] or desk == &"APP" and q.is_arrival); Game.select(x); if x != null: _say_all(LONG[desk][0])
		"7": x = _until(func(q): return q.request == &"CLEARANCE"); Game.select(x); if x != null: brain.open_blank("CLEARANCE", a.get("blank", "freq"))
		"10": x = _until(func(q): return q.phase == Aircraft.Phase.TAKEOFF_ROLL); Game.select(x); brain.erase(); await _fresh_page(); talk.say("HOLD_POSITION")
		"11": Settings.set_v("game/help", "expert", false); x = _until(func(q): return not q.on_ground); Game.select(x); brain.clear(); brain.pick("TRAFFIC")
		"13": x = await _until_open(); talk._open_first(brain.stack[0].t)
		"15": x = await _until_open(); talk.say("LIGHT")
		"far": var l := Sim.aircraft.filter(func(q): return q.controller != desk and q.controller != &""); x = l[0]; Game.select(x)
		_ when "." in s: # --shots=HEADING.hdg: the choices for one word
			x = _until(func(q): return Sim.available_commands(q, desk).any(func(d): return d.t == s.get_slice(".", 0) and d.enabled)); Game.select(x); if x != null: brain.erase(); brain.pick(s.get_slice(".", 0)); brain.open_blank(s.get_slice(".", 0), s.get_slice(".", 1))
	return x
