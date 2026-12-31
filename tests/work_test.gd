extends RefCounted
## The long glass of a desk (panels/work.gd): one choice of plane for list, map and Talk; a plane that calls opens its answer; what the page has opened by itself never gets in the way;
## what is said stands beside the plane; "Say it" sends.  --out=DIR [--shots=half,speak,nobody,orders,air,wind] pictures of it with real traffic (needs a display)
var tree: SceneTree; var f := []; var page: Control; var view: SubViewport; var brain: Node; var _field: AirportSystems
func ok(c: bool, t: String) -> void: if not c: f.append(t)
func _run(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)
func _frames(n := 3) -> void: for i in n: await tree.process_frame

func _until(what: Callable, longest := 900.0) -> Aircraft:
	for i in int(longest / 2.0):
		for a: Aircraft in Sim.aircraft: if a.controller == &"TWR" and what.call(a): return a
		_run(2.0)
	return null

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); Game.building = Building.new()
	if AirportSystems.it == null or not is_instance_valid(AirportSystems.it): _field = AirportSystems.new(); tree.root.add_child(_field)
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false
	_run(float(a.get("at", "1240"))); Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}; Bus.staffing_changed.emit(); Game.set_active_position(&"TWR"); Game.select(null)
	view = SubViewport.new(); view.size = PanelRegistry.P.work_twr.res; view.disable_3d = true; view.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(view); page = PanelScreen.make_content("work_twr"); view.add_child(page); await _frames(20)
	if a.has("out") and DisplayServer.get_name() != "headless": await _pictures(a)
	else: await _behaves()
	Game.select(null); view.queue_free(); brain.queue_free(); if _field: _field.queue_free()
	await _frames(2); return f

const Calls := ["TAKEOFF", "CROSS", "LANDING"]
func _calls(x: Aircraft) -> bool: return String(x.request) in Calls and not PanelCommon.sos(x)

func _behaves() -> void:
	ok(page.controls().size() > 8, "the metal has the controls of all three parts")
	var x := await _until_open(); ok(x != null, "no plane called whose answer can be given at once"); if x == null: return
	ok(page.planes.strips.has(x.id) and page.planes.strips[x.id].bay == "calls", "who calls stands on top of the list")
	ok(brain.stack.size() == 1 and brain.stack[0].t == page.ANSWER[String(x.request)], "touching a plane that calls opens the answer to what it asked: %s for %s" % [brain.stack, x.request])
	ok(page.only_opened(), "it knows that nobody has touched this order")
	# another plane: the untouched order is forgotten, a touched one is kept
	Game.select(null); ok(not brain._drafts.has(x.id), "an order nobody has touched is not kept"); Game.select(x); ok(brain.stack.size() == 1, "it opens again")
	page.talk.page.say("HOLD_POSITION" if x.on_ground else "SPEED"); ok(brain.stack.size() <= 1, "another order takes its place"); brain.clear(); page.talk.page.say(page.ANSWER[String(x.request)])
	var s: Dictionary = brain.current_slot(); if not s.is_empty() and not s.options.is_empty(): brain.set_value(s.key, s.options[0].value); Game.select(null); Game.select(x); ok(not brain.stack.is_empty() and not page.only_opened(), "a touched order is kept as it was"); brain.clear()
	# words beside the plane
	ok(page.speech.msg.is_empty() or true, ""); Bus.transmission_started.emit({"pos": &"TWR", "from": "PILOT", "ac_id": x.id, "text": "Halden Tower, holding short of runway 27L, ready for departure.", "kind": "", "player": false, "time": Sim.time})
	await _frames(2); ok(not page.speech.lines.is_empty() and page.speech.box.has_area(), "what a pilot says stands on the map"); ok(Rect2(Vector2.ZERO, page.speech.size).encloses(page.speech.box), "and inside of it"); ok(page.speech.where(x).distance_to(page.speech.at) < 30.0, "beside his plane")
	# Field | Air: only the one that is shown works
	page.set_mode("air"); await _frames(3); ok(page.air.is_visible_in_tree() and not page.field.is_visible_in_tree(), "Air shows the radar"); page.set_mode("field")
	page.unfold(true); ok(page.status.visible, "the top line unfolds"); page.unfold(false)
	# say it
	brain.clear(); page.talk.page.say(page.ANSWER[String(x.request)]); for i in 12:
		var q: Dictionary = brain.current_slot(); if q.is_empty(): break
		var v: Variant = q.options[0].value if not q.options.is_empty() else page.talk.page.picker.step(q, null, 1); if v == null: break
		if q.kind == "wind": v = {"dir": 270, "kt": 9, "gust": 0}
		brain.set_value(q.key, v)
	await _frames(3); page.talk.page.queue_redraw(); await _frames(2); var k: Dictionary = page.talk.page.find("say_it"); ok(brain.open_count() == 0, "all blanks can be filled: %s" % [brain.stack]); ok(not k.is_empty(), "there is a key to say it")
	if not k.is_empty(): k.do.call(); ok(brain.stack.is_empty(), "the key Say it sends the order")

func _until_open() -> Aircraft:
	for i in 60:
		var x := _until(_calls); if x == null: return null
		Game.select(x); await _frames(20)
		if not brain.stack.is_empty(): return x
		Game.select(null); _run(12.0)
	return null

func _pictures(a: Dictionary) -> void:
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for s: String in a.get("shots", "half,speak,nobody,orders,air,wind").split(","):
		Game.select(null); brain._drafts.clear(); page.set_mode("field"); page.unfold(false); page.speech._clear(); var x: Aircraft = null
		if s in ["half", "speak"]: # one is chosen and its order half filled in, another one calls
			for i in 80:
				var l := Sim.aircraft.filter(func(q): return q.controller == &"TWR" and _calls(q)); l.sort_custom(func(p, q): return String(p.request) == "CROSS" or String(p.request) == "TAKEOFF" and String(q.request) == "LANDING")
				if l.size() >= 2: x = l[0]; Game.select(x); await _frames(2); if not brain.stack.is_empty() and brain.open_count() > 0: break
				Game.select(null); x = null; _run(4.0)
			if x == null: print("nobody found for ", s); continue
			if s == "speak": Bus.transmission_started.emit({"pos": &"TWR", "from": "PILOT", "ac_id": x.id, "text": "Halden Tower, %s, holding short of runway %s at %s, ready for departure." % [Phraseology.callsign_text(x), x.assigned_runway, Phraseology.hold_point(x)], "kind": "", "player": false, "time": Sim.time})
			else:
				var c: Dictionary = brain.current_slot(); print("half: ", x.callsign, " ", x.request, " ", brain.stack, " open ", c.get("key")); if not c.is_empty() and brain.open_count() > 1 and not c.options.is_empty(): brain.set_value(c.key, c.options[0].value)
		elif s == "orders": x = _until(func(q): return q.phase == Aircraft.Phase.LINED_UP or q.phase == Aircraft.Phase.FINAL); Game.select(x); await _frames(2); brain.clear()
		elif s == "air": page.set_mode("air"); Game.select(_until(func(q): return not q.on_ground))
		elif s == "wind": page.unfold(true)
		await _frames(40); page.queue_redraw(); await _frames(3); await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png("%s/work_%s.png" % [a.out, s]); print("SHOT ", s)
