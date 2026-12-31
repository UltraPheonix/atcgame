extends RefCounted
## The two glasses of a desk: the map (panels/work.gd) and the radio (panels/command.gd with talk_page.gd). One choice of plane for both; a plane that calls opens its answer; the card beside it has
## at most four keys and covers nobody; every order and every part of it is reached on the radio glass; nothing lies over anything else.
## --out=DIR [--shots=normal,talk,busy,trouble,nobody,orders,air,wind,other] [--glass=map,radio] pictures of both with real traffic (needs a display); --desk=GND for another desk
var tree: SceneTree; var f := []; var page: Control; var talk: Control; var view: SubViewport; var side: SubViewport; var brain: Node; var _field: AirportSystems; var desk := &"TWR"
func ok(c: bool, t: String) -> void: if not c: f.append(t)
func _run(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)
func _frames(n := 3) -> void: for i in n: await tree.process_frame

func _until(what: Callable, longest := 900.0) -> Aircraft:
	for i in int(longest / 2.0):
		for a: Aircraft in Sim.aircraft: if a.controller == desk and what.call(a): return a
		_run(2.0)
	return null

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	desk = StringName(a.get("desk", "TWR")); brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); Game.building = Building.new()
	if AirportSystems.it == null or not is_instance_valid(AirportSystems.it): _field = AirportSystems.new(); tree.root.add_child(_field)
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false
	_run(float(a.get("at", "1240"))); Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}; Game.staffing[desk] = "PLAYER"; Bus.staffing_changed.emit(); Game.set_active_position(desk); Game.select(null)
	var k := String(desk).to_lower(); view = _glass("work_" + k); page = view.get_child(0); side = _glass("talk_" + k); talk = side.get_child(0).page; await _frames(20)
	if a.has("out") and DisplayServer.get_name() != "headless": await _pictures(a)
	else: await _behaves()
	Game.select(null); view.queue_free(); side.queue_free(); brain.queue_free(); if _field: _field.queue_free()
	await _frames(2); return f

func _glass(id: String) -> SubViewport:
	var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; v.msaa_2d = Viewport.MSAA_4X; v.add_child(PanelScreen.make_content(id)); tree.root.add_child(v); return v

const Calls := {&"TWR": ["CROSS", "TAKEOFF", "LANDING"], &"GND": ["TAXI", "PUSH", "TAXI_IN"], &"APP": ["CHECKIN", "HANDOFF", "APPROACH", "VECTOR", "DESCENT", "CLIMB"], &"DEL": ["CLEARANCE"]}
func _calls(x: Aircraft) -> bool: return String(x.request) in Calls[desk] and not PanelCommon.sos(x)
func _until_open() -> Aircraft:
	for i in 60:
		var x := _until(_calls); if x == null: return null
		Game.select(x); await _frames(8)
		if not brain.stack.is_empty(): return x
		Game.select(null); _run(12.0)
	return null

func _touch(v: SubViewport, p: Vector2) -> void:
	var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; v.push_input(m); await _frames(1)
	for down in [true, false]: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = p; e.global_position = p; v.push_input(e); await _frames(1)
## The page shows what is true now.
func _now() -> void:
	var m: Control = page.the_map(); page.tick(0.6)
	if m.has_method("tick"): m.tick(1.0)
	else: m._t = 0.0; m._slow = 0.0; m._process(0.1)      # the radar has a clock of its own
	page.list.tick(0.0); page.answer.again(); talk.update(true); talk.queue_redraw(); await _frames(3)

## The name of a plane that rolls stands still long enough to be read, on whole pixels, and never on its plane.
func _names_rest() -> void:
	for v: float in [30.0, 4.0]:
		var l := KitLabels.new(); l.big = true; var was := Vector2.INF; var steps := 0; var far := 0.0; var on := false; var off := false
		for i in 100:
			var p := Vector2(1900.0 - i * v * 0.1, 440.0); l.begin(); l.add(1, p, "BLW619", "", "dep", {"far": true, "r": 20.0}); l.solve(Rect2(360, 0, 2000, 900), 0.1, [[Rect2(400, 420, 1500, 40), 60.0]]); var r: Rect2 = l.rects[1]
			if r.position != was and was != Vector2.INF: steps += 1
			was = r.position; on = on or r.has_point(p); off = off or r.position != r.position.round(); far = maxf(far, p.distance_to(p.clamp(r.position, r.end)))
		ok(steps <= 7 and steps >= 1, "at %d px/s the name moved %d times in 10 s" % [v, steps]); ok(not on and not off and far < 110.0, "at %d px/s the name was %d px from its plane, on it %s, between pixels %s" % [v, far, on, off])

# ------------------------------------------------------------------ what it does
func _behaves() -> void:
	if desk == &"TWR": _names_rest()
	Settings.set_v("game/help", "trainee", false)
	var g := PanelScreen.new().setup("work_" + String(desk).to_lower()); tree.root.add_child(g); await _frames(2); ok(g.strip != null and g.strip.items.has("labels") and g.strip.items.has("pick"), "a metal strip under the map glass")
	if g.strip != null: for id: String in g.strip.items: var h: Vector3 = g.strip.items[id].position; ok(absf(h.x) < g.strip.width * 0.5, "%s stands beside the strip" % id)
	g.free(); g = PanelScreen.new().setup("talk_" + String(desk).to_lower()); tree.root.add_child(g); await _frames(2); ok(g.strip != null and g.strip.items.has("transmit"), "a metal strip with Transmit under the radio glass"); g.free()
	var x := await _until_open(); ok(x != null, "no plane called whose answer can be given at once"); if x == null: return
	await _now(); var ways: Array = page.list.rows.filter(func(q): return q.card and q.ac == x); ok(not ways.is_empty(), "who calls stands under Waiting for you")
	ok(brain.stack.size() == 1 and brain.stack[0].t == page.Answers.usual(brain), "touching a plane that calls opens the usual answer: %s for %s" % [brain.stack, x.request]); ok(page.only_opened(), "it knows that nobody has touched this order"); ok(brain.open_count() == 0, "a trainee answers with one touch: everything is filled in, %s" % [brain.stack])
	# another plane: the untouched order is forgotten, a touched one is kept
	Game.select(null); ok(not brain._drafts.has(x.id), "an order nobody has touched is not kept"); Game.select(x); ok(brain.stack.size() == 1, "it opens again")
	var other: Array = brain.descs.filter(func(d): return d.enabled and d.t != brain.stack[0].t); ok(not other.is_empty(), "nothing else can be said to %s" % x.callsign)
	if not other.is_empty(): talk.say(other[0].t); ok(brain.stack.size() == 1 and brain.stack[0].t == other[0].t, "%s takes its place, %s" % [other[0].t, brain.stack])
	brain.clear()
	# one choice for both glasses: a name in the list, a plane on the map, a call in the conversation
	await _now(); if not ways.is_empty(): Game.select(null); await _now(); var q: Array = page.list.rows.filter(func(w): return w.ac == x); if not q.is_empty(): await _touch(view, page.list.position + q[0].r.get_center()); ok(Game.selected == x, "a touch on the name in the list chooses the plane")
	Game.select(null); await _now(); var sp: Vector2 = page.spot(x); ok(sp != Vector2.INF, "%s stands on the map" % x.callsign); if sp != Vector2.INF: await _touch(view, sp); ok(Game.selected == x, "a touch on the plane chooses it, not %s" % (Game.selected.callsign if Game.selected else "nobody"))
	Game.select(null); await _now(); var said: Array = talk.heard.filter(func(h): return h.who != null); if said.is_empty(): ok(false, "nothing in the conversation can be touched")
	else: var t: Dictionary = talk.find(said[-1].id); await _touch(side, t.r.get_center()); ok(Game.selected == said[-1].who, "a touch on a call chooses the plane it came from")
	# the map fills a blank it knows, and a finger beside it loses nothing
	Settings.set_v("game/help", "controller", false); Game.select(null); brain._drafts.clear(); var y: Aircraft = null if desk != &"TWR" else _until(func(q): return q.request == &"CROSS" and not PanelCommon.sos(q)); if y != null:
		Game.select(y); brain.clear(); brain.pick("CROSS"); if brain.cmd_of("CROSS").size() > 0:
			ok(str(brain.cmd_of("CROSS").get("runway", "")) == StripLogic.cross_runway(y), "the runway he has asked for stands in the answer: %s" % [brain.stack]); var pair: String = Airport.RWY[StripLogic.cross_runway(y)].pair
			for o in ["09L", "27R", "09R", "27L"]: if not o in pair.split("/"): brain.set_value("runway", o)
			ok(not str(brain.cmd_of("CROSS").get("runway", "")) in pair.split("/"), "another runway can be chosen"); brain.open_blank("CROSS", "runway"); await _now()
			var mid: Vector3 = (Airport.RWY[pair.get_slice("/", 0)].thr + Airport.RWY[pair.get_slice("/", 1)].thr) * 0.5; var pt := Vector2.INF
			for dx in range(-1100, 1101, 100): var c: Vector2 = page.field.f.m(mid + Vector3(dx, 0, 0)); if pt == Vector2.INF and page.field.pick_at(c) == null and not page.card_rect().has_point(c + page.field.position): pt = c
			page.field.click(pt); ok(str(brain.cmd_of("CROSS").get("runway", "")) in pair.split("/"), "a touch on the runway of the map fills the blank: %s" % [brain.stack])
			page.field.click(Vector2(1200, 880)); ok(Game.selected == y and not brain.stack.is_empty(), "a touch beside the runways loses nothing of a half filled order"); brain.clear()
	Settings.set_v("game/help", "trainee", false); Game.select(x); brain.clear()
	# Field | Air: only the one that is shown works
	if desk == &"TWR": page.set_mode("air"); await _frames(3); ok(page.air.is_visible_in_tree() and not page.field.is_visible_in_tree(), "Air shows the radar"); page.set_mode("field")
	if desk == &"TWR":
		Game.select(null); await _now(); var e: Dictionary = page.field._ends(); var k: String = e.keys()[0]; var at: Vector2 = page.field._end_rect(k, e[k]).get_center(); page.field.click(at); ok(PanelCommon.blocked.has(k), "a touch on the name of a runway writes no note")
		await _now(); page.field.click(page.field._end_rect(k, page.field._ends()[k]).get_center()); ok(not PanelCommon.blocked.has(k), "the note cannot be taken away"); Game.select(x)
	page.unfold(true); ok(page.status.visible, "the top line unfolds"); page.unfold(false)
	await _asked_for(); await _card_and_labels(); await _all_orders()
	await _blind()
	# say it, with the card and with the big key
	for way in ["card", "radio"]:
		Game.select(null); brain._drafts.clear(); brain.clear(); x = await _until_open(); ok(x != null, "nobody called afterwards"); if x == null: return
		await _now(); ok(brain.open_count() == 0, "all words are there: %s" % [brain.stack]); var k: Dictionary = page.answer.key("say_" + brain.stack[0].t) if way == "card" else talk.find("say_it")
		if k.is_empty() or not k.has("r"): ok(false, "the %s has no key for the answer: %s" % [way, page.answer.keys]); continue
		if way == "card": await _touch(view, page.answer.position + k.r.get_center())
		else: await _touch(side, k.r.get_center())
		ok(brain.stack.is_empty(), "a touch on the %s sends the order" % way)

## No radar, no planes, and the map says why. Who waits still stands at the left edge.
func _blind() -> void:
	if desk == &"DEL": return
	Game.select(null); var b := Game.building; Game.building = Building.new(); for k in ["radar_a", "radar_b", "surface"]: Game.building.break_part(k)
	Game.building.step(0.1); _run(6.0); await _now(); var m: Control = page.the_map(); ok(m.blind(), "the map does not notice that its radar is gone")
	for a: Aircraft in Sim.aircraft: if m.spot(a) != Vector2.INF: ok(false, "%s is seen without a radar" % a.callsign); break
	ok(not page.list.rows.is_empty(), "the list is empty without a radar"); Game.building = b; _run(6.0); await _now(); ok(Sim.aircraft.any(func(a): return m.spot(a) != Vector2.INF), "nobody comes back with the radar")

## What a pilot has asked for by name is filled in, also for a controller who decides the rest alone.
func _asked_for() -> void:
	if desk != &"TWR": return
	Settings.set_v("game/help", "controller", false)
	for q in [[&"CROSS", "CROSS", func(a): return StripLogic.cross_runway(a)], [&"TAKEOFF", "TAKEOFF", func(a): return a.assigned_runway], [&"LANDING", "LAND", func(a): return a.approach_runway]]:
		Game.select(null); brain._drafts.clear(); var y: Aircraft = _until(func(a): return a.request == q[0] and not PanelCommon.sos(a)); if y == null: print("  nobody asked for ", q[0]); continue
		Game.select(y); brain.clear(); brain.pick(q[1]); var c: Dictionary = brain.cmd_of(q[1]); ok(str(c.get("runway", "")) == q[2].call(y), "%s asks for %s: %s" % [y.callsign, q[2].call(y), c]); if q[1] == "CROSS": ok(brain.open_count() == 0, "to let him cross is one touch: %s" % [brain.stack])
		brain.clear()
	Game.select(null); Settings.set_v("game/help", "trainee", false)

## The card has at most four keys, lies inside the map, not on its plane and not on the list; no label lies on another one, on a plane or under the card.
func _card_and_labels() -> void:
	var over := 0; var seen := 0; var hid := 0
	for turn in 14:
		for x: Aircraft in Sim.aircraft.filter(func(q): return q.controller == desk).slice(0, 6):
			Game.select(x); await _now(); var c: Rect2 = page.card_rect(); if page.chosen() == null: continue
			ok(page.answer.keys.size() in range(1, 5), "%d keys on the card of %s" % [page.answer.keys.size(), x.callsign]); ok(page.answer.visible and Rect2(page.LIST, page.TOP, 2400 - page.LIST, 1040 - page.TOP - page.FOOT).grow(1.0).encloses(c), "the card of %s lies outside: %s" % [x.callsign, c])
			var p: Vector2 = page.spot(x); ok(p == Vector2.INF or not c.has_point(p), "the card lies on its own plane %s" % x.callsign); for k: Dictionary in page.answer.keys: ok(not k.has("r") or Rect2(Vector2.ZERO, c.size).encloses(k.r), "the key %s sticks out of the card" % k.text)
			seen += 1; for b: Aircraft in Sim.aircraft: if b != x and page.spot(b) != Vector2.INF and c.has_point(page.spot(b)) and not (b.phase == Aircraft.Phase.PARKED and b.request == &""): over += 1
		Game.select(null); await _now(); var l: Dictionary = page.the_map().labels.rects; var ids := l.keys()
		for i in ids.size():
			for j in range(i + 1, ids.size()): if l[ids[i]].grow(-2.0).intersects(l[ids[j]].grow(-2.0)): hid += 1
			for b: Aircraft in Sim.aircraft: if page.the_map().spot(b) != Vector2.INF and l[ids[i]].grow(-4.0).has_point(page.the_map().spot(b)): hid += 1
		_run(20.0)
	ok(over <= seen / 12, "%d of %d cards lie on another plane" % [over, seen]); ok(hid == 0, "%d labels lie on another one or on a plane" % hid); print("  %d cards looked at, %d over a plane" % [seen, over])

## Every order in every situation, with every blank open: it is reached on the radio glass, every part of it too, and nothing lies over anything else.
func _all_orders() -> void:
	const Area := preload("res://panels/command_area.gd"); var seen := {}; var types := {}; Area.audit = []; Area.auditing = true; Settings.set_v("game/help", "controller", false)
	for turn in 8:
		for q: Aircraft in Sim.aircraft.duplicate():
			if q.controller != desk or seen.size() > 90: continue
			Game.select(q); brain.clear(); brain.close_editor(); talk.queue_redraw(); await _frames(1)
			for d: Dictionary in brain.descs.duplicate():
				if not d.enabled or seen.has(d.t + str(q.phase)): continue
				seen[d.t + str(q.phase)] = true; types[d.t] = true; brain.clear(); brain.close_editor(); talk.queue_redraw(); await _frames(1); ok(not talk.find("say_" + d.t).is_empty(), "%s cannot be reached for %s, %s" % [d.t, q.callsign, q.phase]); brain.pick(d.t)
				talk.queue_redraw(); await _frames(1); var c: Dictionary = brain.cmd_of(d.t); if c.is_empty(): continue
				for s in brain.slots(c):
					brain.editing = d.t; brain.blank = ""; talk.queue_redraw(); await _frames(1)
					ok(talk.targets.any(func(t): return t.id.begins_with("opt_%s_%s_" % [d.t, s.key]) or t.id in ["row_%s_%s" % [d.t, s.key], "word_%s_%s" % [d.t, s.key], "free_%s_%s" % [d.t, s.key]] or t.id.begins_with("opt_") and talk._big(brain.current_slot()) or talk._big(brain.current_slot()) and brain.current_slot().key != s.key), "%s: the part %s cannot be touched" % [d.t, s.key])
					brain.open_blank(d.t, s.key); talk.queue_redraw(); await _frames(1); talk._wide = "%s/%s" % [d.t, s.key]; talk.queue_redraw(); await _frames(1); talk._wide = ""
			brain.clear()
		_run(25.0)
	Area.auditing = false; var once := {}; for w in Area.audit: once[w] = true
	for w in once.keys().slice(0, 12): ok(false, w)
	print("  %d orders looked at: %s" % [seen.size(), ", ".join(types.keys())]); Settings.set_v("game/help", "trainee", false)

# ------------------------------------------------------------------ pictures
func _pictures(a: Dictionary) -> void:
	Settings.set_v("game/help", a.get("help_level", "trainee"), false); RenderingServer.render_loop_enabled = false; view.render_target_update_mode = SubViewport.UPDATE_ALWAYS; side.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for s: String in a.get("shots", "normal,talk,nobody,orders,air,wind").split(","):
		Game.select(null); brain._drafts.clear(); page.set_mode(page.MAPS[desk][0]); page.unfold(false); var x: Aircraft = null
		match s:
			"normal": # two wait, the first is chosen
				for i in 1200:
					var l := Sim.aircraft.filter(func(q): return q.controller == desk and q.request != &"" and not PanelCommon.sos(q)); l.sort_custom(func(p, q): return p.request_time < q.request_time)
					if l.size() >= 2 and Sim.time - l[0].request_time > 8.0: Game.select(l[0]); await _frames(2); if not brain.stack.is_empty(): x = l[0]; break
					_run(1.0)
			"talk": Settings.set_v("game/help", "controller", false); x = _until(func(q): return q.phase == Aircraft.Phase.LINED_UP or q.request in [&"TAKEOFF", &"PUSH", &"APPROACH"]); Game.select(x); await _frames(2)
			"busy": # as many as possible wait
				for i in 300:
					if Sim.aircraft.filter(func(q): return q.controller == desk and q.request != &"").size() >= 4: break
					_run(4.0)
				x = _until(func(q): return q.request != &""); Game.select(x)
			"trouble": x = _until(func(q): return q.is_arrival and not q.on_ground and q.phase == Aircraft.Phase.FINAL and PanelCommon.final_nm(q) < 8.0); if x != null: print("trouble: ", Sim.events.trigger("engine", {"ac": x, "fire": true})); _run(45.0); var l := Sim.aircraft.filter(func(q): return PanelCommon.sos(q)); x = l[0] if not l.is_empty() else x; Game.select(x)
			"orders": x = _until(func(q): return q.phase == Aircraft.Phase.LINED_UP or q.phase == Aircraft.Phase.FINAL); Game.select(x); await _frames(2); brain.clear(); brain.close_editor()
			"air": page.set_mode("air" if desk == &"TWR" else page.mode); Game.select(_until(func(q): return not q.on_ground))
			"wind": page.unfold(true)
			"other": # somebody whom another desk talks to is chosen: a ring, no card
				var l := Sim.aircraft.filter(func(q): return q.controller != desk and q.controller != &"" and (not q.on_ground if desk == &"APP" else q.on_ground and q.phase != Aircraft.Phase.PARKED)); if not l.is_empty(): Game.select(l[0])
		if s != "nobody" and Game.selected == null and s != "wind": print("nobody found for ", s)
		for i in 30: await tree.create_timer(0.03).timeout
		page.queue_redraw(); talk.queue_redraw(); RenderingServer.render_loop_enabled = true; await _frames(3); await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png("%s/%s_%s_map.png" % [a.out, String(desk).to_lower(), s]); side.get_texture().get_image().save_png("%s/%s_%s_radio.png" % [a.out, String(desk).to_lower(), s]); print("SHOT ", s, " ", Game.selected.callsign if Game.selected else "-", " ", brain.stack); RenderingServer.render_loop_enabled = false
		Settings.set_v("game/help", a.get("help_level", "trainee"), false)
	RenderingServer.render_loop_enabled = true; Settings.set_v("game/help", "trainee", false)
