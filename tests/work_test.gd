extends RefCounted
## The long glass of a desk (panels/work.gd): one choice of plane for list, map and Talk; a plane that calls opens its answer; what the page has opened by itself never gets in the way;
## what is said stands beside the plane; "Say it" sends.  the parts work wherever a layout puts them.
## --out=DIR [--shots=half,speak,nobody,orders,air,wind] [--layout=res://panels/work_layout_map.gd] pictures of it with real traffic (needs a display)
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
	await _show(a.get("layout", ""))
	if a.has("out") and DisplayServer.get_name() != "headless": await _pictures(a)
	else: await _behaves()
	Game.select(null); view.queue_free(); brain.queue_free(); if _field: _field.queue_free()
	await _frames(2); return f

## The page, in the usual arrangement or in another one
func _show(layout: Variant) -> void:
	if view != null: Game.select(null); view.queue_free(); await _frames(2)
	view = SubViewport.new(); view.size = PanelRegistry.P.work_twr.res; view.disable_3d = true; view.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(view)
	if layout is String and layout == "": page = PanelScreen.make_content("work_twr")
	else: page = WorkScreen.new(); page.setup({"position": &"TWR", "layout": layout})
	view.add_child(page); await _frames(20)

const Calls := ["CROSS", "TAKEOFF", "LANDING"]
func _calls(x: Aircraft) -> bool: return String(x.request) in Calls and not PanelCommon.sos(x)

func _behaves() -> void:
	ok(page.controls().size() > 8, "the metal has the controls of all three parts")
	var g := PanelScreen.new().setup("work_twr"); tree.root.add_child(g); await _frames(2); ok(g.strip != null and g.strip.items.has("transmit") and g.strip.items.has("view") and g.strip.items.has("pick"), "one metal strip under the glass")
	if g.strip != null: for id: String in g.strip.items: var h: Vector3 = g.strip.items[id].position; ok(absf(h.x) < g.strip.width * 0.5, "%s stands beside the strip" % id)
	if g.strip != null: g.strip.control("view").use_at(Vector2.ZERO)
	g.free()
	var x := await _until_open(); ok(x != null, "no plane called whose answer can be given at once"); if x == null: return
	ok(page.planes.strips.has(x.id) and page.planes.strips[x.id].bay == "calls", "who calls stands on top of the list")
	ok(brain.stack.size() == 1 and brain.stack[0].t == page.ANSWER[String(x.request)], "touching a plane that calls opens the answer to what it asked: %s for %s" % [brain.stack, x.request])
	ok(page.only_opened(), "it knows that nobody has touched this order"); ok(brain.open_count() == 0, "a trainee answers with one touch: everything is filled in, %s" % [brain.stack])
	# another plane: the untouched order is forgotten, a touched one is kept
	Game.select(null); ok(not brain._drafts.has(x.id), "an order nobody has touched is not kept"); Game.select(x); ok(brain.stack.size() == 1, "it opens again")
	page.talk.page.say("HOLD_POSITION" if x.on_ground else "SPEED"); ok(brain.stack.size() <= 1, "another order takes its place"); brain.clear(); page.talk.page.say(page.ANSWER[String(x.request)])
	var s: Dictionary = brain.current_slot(); if not s.is_empty() and not s.options.is_empty(): brain.set_value(s.key, s.options[0].value); Game.select(null); Game.select(x); ok(not brain.stack.is_empty() and not page.only_opened(), "a touched order is kept as it was"); brain.clear()
	# words beside the plane
	Bus.transmission_started.emit({"pos": &"TWR", "from": "PILOT", "ac_id": x.id, "text": "Halden Tower, holding short of runway 27L, ready for departure.", "kind": "", "player": false, "time": Sim.time})
	await _frames(2); ok(not page.speech.lines.is_empty() and page.speech.box.has_area(), "what a pilot says stands on the map"); ok(Rect2(Vector2.ZERO, page.speech.size).encloses(page.speech.box), "and inside of it"); ok(page.speech.where(x).distance_to(page.speech.at) < 30.0, "beside his plane")
	# the map fills a blank it knows, and a finger beside it loses nothing
	Settings.set_v("game/help", "controller", false); Game.select(null); brain._drafts.clear(); var y: Aircraft = _until(func(q): return q.request == &"CROSS" and not PanelCommon.sos(q)); if y != null:
		Game.select(y); brain.clear(); brain.pick("CROSS"); if brain.cmd_of("CROSS").size() > 0:
			ok(str(brain.cmd_of("CROSS").get("runway", "")) == StripLogic.cross_runway(y), "the runway he has asked for stands in the answer: %s" % [brain.stack]); ok(page.only_opened() or brain.by(brain.cmd_of("CROSS"), "runway") == "game", "and it can still be changed")
			var pair: String = Airport.RWY[StripLogic.cross_runway(y)].pair; for o in ["09L", "27R", "09R", "27L"]: if not o in pair.split("/"): brain.set_value("runway", o)
			ok(not str(brain.cmd_of("CROSS").get("runway", "")) in pair.split("/"), "another runway can be chosen"); brain.open_blank("CROSS", "runway"); var mid: Vector3 = (Airport.RWY[pair.get_slice("/", 0)].thr + Airport.RWY[pair.get_slice("/", 1)].thr) * 0.5
			page.field.main_view._click(page.field.main_view.m(mid)); ok(str(brain.cmd_of("CROSS").get("runway", "")) in pair.split("/"), "a touch on the runway of the map fills the blank: %s" % [brain.stack])
			page.field.main_view._click(Vector2(700, 20)); ok(Game.selected == y and not brain.stack.is_empty(), "a touch beside the runways loses nothing of a half filled order"); brain.clear()
	Settings.set_v("game/help", "trainee", false); Game.select(x); brain.clear()
	# Field | Air: only the one that is shown works
	page.set_mode("air"); await _frames(3); ok(page.air.is_visible_in_tree() and not page.field.is_visible_in_tree(), "Air shows the radar"); page.set_mode("field")
	page.unfold(true); ok(page.status.visible, "the top line unfolds"); page.unfold(false)
	await _asked_for()
	await _all_orders()
	_next_ones()
	await _elsewhere(); x = await _until_open(); ok(x != null, "nobody called afterwards"); if x == null: return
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
	Settings.set_v("game/help", a.get("help_level", "controller"), false); RenderingServer.render_loop_enabled = false; view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for s: String in a.get("shots", "half,speak,nobody,orders,air,wind").split(","):
		Game.select(null); brain._drafts.clear(); page.set_mode("field"); page.unfold(false); page.speech._clear(); var x: Aircraft = null
		if s in ["half", "speak"]: # one is chosen and its order half filled in, another one calls
			for i in 1200: # both have waited a little, and a pilot is just speaking
				var l := Sim.aircraft.filter(func(q): return q.controller == &"TWR" and _calls(q)); l.sort_custom(func(p, q): return Calls.find(String(p.request)) < Calls.find(String(q.request)) if p.request != q.request else p.request_time < q.request_time); var m: Dictionary = brain.on_air(&"TWR")
				if l.size() >= 2 and Sim.time - l[0].request_time > 8.0 and (m.get("from", "") == "PILOT" and int(m.ac_id) != l[0].id and str(m.text).length() > 40 or i > 700 or s == "speak"):
					x = l[0]; Game.select(x); await _frames(2); if not brain.stack.is_empty() and (brain.open_count() > 0 or i > 700): break
					Game.select(null); x = null
				_run(0.3)
			if x == null: print("nobody found for ", s); continue
			if s == "speak": Bus.transmission_started.emit({"pos": &"TWR", "from": "PILOT", "ac_id": x.id, "text": "%s, short of %s at M, ready to cross, please." % [Phraseology.callsign_text(x), StripLogic.cross_runway(x)], "kind": "", "player": false, "time": Sim.time})
			else:
				var c: Dictionary = brain.current_slot(); print("half: ", x.callsign, " ", x.request, " ", brain.stack, " open ", c.get("key")); if not c.is_empty() and brain.open_count() > 1 and not c.options.is_empty(): brain.set_value(c.key, c.options[0].value)
		elif s == "orders": x = _until(func(q): return q.phase == Aircraft.Phase.LINED_UP or q.phase == Aircraft.Phase.FINAL); Game.select(x); await _frames(2); brain.clear()
		elif s == "air": page.set_mode("air"); Game.select(_until(func(q): return not q.on_ground))
		elif s == "wind": page.unfold(true)
		for i in 30: await tree.create_timer(0.03).timeout
		page.queue_redraw(); RenderingServer.render_loop_enabled = true; await _frames(3); await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png("%s/work_%s.png" % [a.out, s]); print("SHOT ", s); RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true; Settings.set_v("game/help", "trainee", false)

## Every order of planes in every situation, with every blank open: nothing lies over anything else.
func _all_orders() -> void:
	const Area := preload("res://panels/command_area.gd"); var t: Control = page.talk.page; var seen := {}; Area.audit = []; Area.auditing = true; Settings.set_v("game/help", "controller", false)
	for turn in 8:
		for q: Aircraft in Sim.aircraft.duplicate():
			if q.controller != &"TWR" or seen.size() > 90: continue
			Game.select(q); t.queue_redraw(); await _frames(1)
			for d: Dictionary in brain.descs.duplicate():
				if not d.enabled or d.t in ["GO_AROUND", "CANCEL_TAKEOFF"] or seen.has(d.t + str(q.phase)): continue
				seen[d.t + str(q.phase)] = true; brain.clear(); brain.pick(d.t)
				for s in brain.slots(brain.cmd_of(d.t)): brain.open_blank(d.t, s.key); t.queue_redraw(); await _frames(1); ok(t.used[0] <= t.used[1] + 3.0, "%s, blank %s: the form reaches %d pixels into the sentence" % [d.t, s.key, t.used[0] - t.used[1]])
			brain.clear()
		_run(25.0)
	Area.auditing = false; var once := {}; for w in Area.audit: once[w] = true
	for w in once.keys().slice(0, 8): ok(false, w)
	print("  %d orders looked at" % seen.size()); Settings.set_v("game/help", "trainee", false)

## Of the planes that only come later there are four, the others behind a line.
func _next_ones() -> void:
	var p: Control = page.planes; Game.select(null); for i in 40: # until enough are on their way
		p.tick(0.1); if int(p.bay("soon").get("all", 0)) > 5: break
		_run(20.0)
	var n := int(p.bay("soon").get("all", 0)); if n <= 5: print("  never more than five come later"); return
	ok(p.bay("soon").list.size() <= 4 and p.later.visible and p.later.words() == "%d more" % (n - p.bay("soon").list.size()), "%d of %d come later, the line says %s" % [p.bay("soon").list.size(), n, p.later.words()])
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = true; p.later._gui_input(e); ok(p.bay("soon").list.size() == n and p.later.words() == "Show fewer", "a touch shows all %d: %d" % [n, p.bay("soon").list.size()])
	var last: int = p.bay("soon").list[-1]; p.later._gui_input(e); ok(p.bay("soon").list.size() <= 4 and not last in p.bay("soon").list, "another touch only the first")
	Game.select(p.strips[last].ac if p.strips.has(last) else Sim.aircraft.filter(func(a): return a.id == last)[0]); p.tick(0.1); ok(last in p.bay("soon").list, "the chosen plane is always shown")
	p.set_show("all"); ok(not p.later.visible, "with everybody shown there is no such line"); p.set_show("mine"); Game.select(null); p.tick(0.1)

## What a pilot has asked for by name is filled in, also for a controller who decides the rest alone.
func _asked_for() -> void:
	Settings.set_v("game/help", "controller", false)
	for q in [[&"CROSS", "CROSS", func(a): return StripLogic.cross_runway(a)], [&"TAKEOFF", "TAKEOFF", func(a): return a.assigned_runway], [&"LANDING", "LAND", func(a): return a.approach_runway]]:
		Game.select(null); brain._drafts.clear(); var y: Aircraft = _until(func(a): return a.request == q[0] and not PanelCommon.sos(a)); if y == null: print("  nobody asked for ", q[0]); continue
		Game.select(y); brain.clear(); brain.pick(q[1]); var c: Dictionary = brain.cmd_of(q[1]); ok(str(c.get("runway", "")) == q[2].call(y), "%s asks for %s: %s" % [y.callsign, q[2].call(y), c]); if q[1] == "CROSS": ok(brain.open_count() == 0, "to let him cross is one touch: %s" % [c])
		brain.clear()
	Game.select(null); Settings.set_v("game/help", "trainee", false)

## A band of the planes that wait on top, the list at the right, the answer in the middle of the map: only to see that nothing depends on a place.
class Band extends "res://panels/work_layout.gd":
	func parts() -> Dictionary: return {"waiting": {}, "top": {}, "planes": {}, "order": {"shows": ["who", "said", "answer", "say"]}, "radio": {}, "modes": {}}
	func map() -> Rect2: return Rect2(0, 176, w.size.x - 440.0, w.size.y - 176.0)
	func over() -> Array: return ["order"]
	func lines() -> Array: return []
	func place() -> Dictionary:
		var m := map(); var out := {"waiting": Rect2(0, 0, w.size.x, 120), "top": Rect2(0, 120, w.size.x, TOP), "planes": Rect2(m.end.x, 176, 440, 600), "radio": Rect2(m.end.x, 776, 440, w.size.y - 776.0), "modes": Rect2(m.position + Vector2(10, 10), Vector2(190, 46)), "status": Rect2(m.position, Vector2(m.size.x, STATUS_H))}
		if w.chosen() != null: out.order = Rect2(700, 300, 620, minf(w.need("order"), m.size.y - 130.0))
		return out

func _touch(p: Vector2) -> void:
	var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; view.push_input(m); await _frames(1)
	for down in [true, false]: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = p; e.global_position = p; view.push_input(e); await _frames(1)

## The same parts in two other arrangements: nothing lies over anything it should not, and a touch does what it says.
func _elsewhere() -> void:
	for l: Variant in ["res://panels/work_layout_map.gd", Band.new()]:
		await _show(l); var name_ := "map" if l is String else "band"; var x := await _until_open(); if x == null: ok(false, "nobody called for the layout " + name_); continue
		page.arrange(); await _frames(4); var glass := Rect2(Vector2.ZERO, page.size); var over: Array = page.layout.over()
		for n: String in page.parts:
			var c: Control = page.parts[n]; if not c.visible: continue
			var r := Rect2(c.position, c.size); ok(glass.encloses(r), "%s: %s lies outside the glass, %s" % [name_, n, r])
			for o: String in page.parts: if o > n and page.parts[o].visible and not (n in ["modes"] or o in ["modes"]): ok(not r.grow(-1.0).intersects(Rect2(page.parts[o].position, page.parts[o].size).grow(-1.0)), "%s: %s lies over %s" % [name_, n, o])
			if n in ["order", "say"]: ok(c.targets.size() > 0, "%s: nothing to touch on %s" % [name_, n])
		if page.layout.tied() != "": # beside the plane, not on him
			var p: Vector2 = page.spot(x) + page.map_rect().position; var r := Rect2(page.parts.order.position, page.parts.order.size); ok(not r.has_point(p) and p.distance_to(p.clamp(r.position, r.end)) < 270.0, "%s: the answer stands beside the plane, %s and %s" % [name_, r, p])
			ok(page.keep.any(func(k): return k.encloses(Rect2(r.position - page.map_rect().position, r.size))), "%s: no labels under the answer" % name_)
		if page.parts.has("waiting"): var w: Dictionary = page.parts.waiting.bay("calls"); ok(x.id in w.list and page.planes.bay("calls").is_empty(), "%s: who waits stands apart from the others" % name_); if w.list.size() > 1: ok(page.parts.waiting.strips[w.list[1]].target.x > 400.0, "%s: beside each other on a wide part" % name_)
		var key: Control = page.parts.say if page.parts.has("say") else page.parts.order; var k: Dictionary = key.find("say_it"); ok(not k.is_empty() and brain.open_count() == 0, "%s: the answer can be said at once" % name_); if k.is_empty(): continue
		await _touch(key.position + k.r.get_center()); ok(brain.stack.is_empty(), "%s: a touch on Say it sends it" % name_)
		ok(page.part_at(page.map_rect().get_center()) != "", "%s: the pointer knows where it is" % name_)
	await _show("")
