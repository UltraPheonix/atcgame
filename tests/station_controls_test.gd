extends RefCounted
## Every knob, key, switch and dial in the metal strips of the four stations, on the real screens with real traffic: it turns both ways (E and Q), the simulation or the
## screen really changes, and the glass shows it. A control without a check here is an error, so nobody can add a dead one.
##   --pos=twr (only this desk)
var tree: SceneTree; var fails := []; var said := []; var n_ok := 0; var _calls := 0
const IDS := {&"DEL": ["voice_del", "work_del", "talk_del"], &"GND": ["voice_gnd", "work_gnd", "talk_gnd"], &"TWR": ["voice_twr", "work_twr", "talk_twr"], &"APP": ["voice_app", "work_app", "talk_app"]}
const Turnaround := preload("res://tower/interior/ramp_list.gd")
const Ramp := preload("res://tower/interior/ramp_map.gd")

func ok(c: bool, t: String) -> void:
	if c: n_ok += 1
	else: fails.append(t)

## The words on the glass and where they stand.
func _glass(p: PanelScreen) -> int:
	for i in 10: await tree.process_frame      # the maps look at the world ten times a second
	said.clear(); _again(p.content)
	for i in 2: await tree.process_frame
	return hash([said, p.content.look() if p.content.has_method("look") else null])
func _again(n: Node) -> void:
	if n is CanvasItem: n.queue_redraw()
	for c in n.get_children(): _again(c)
## A key has to come up again before it can be pressed again.
func _rest() -> void: await _wait(30)
func _wait(n: int) -> void: for i in n: await tree.process_frame
func _step(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var only := ""
	for s in OS.get_cmdline_user_args(): if s.begins_with("--pos="): only = s.trim_prefix("--pos=").to_upper()
	Controls.install()      # the two keys of the hand
	Bus.radio_message.connect(func(_m: Variant) -> void: _calls += 1)
	for k in [["use", KEY_E], ["turn_left", KEY_Q]]: ok(InputMap.has_action(k[0]) and InputMap.action_get_events(k[0]).any(func(e): return e is InputEventKey and k[1] in [e.keycode, e.physical_keycode]), "%s is not on its key" % k[0])
	var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); UiKit.spy = _spy; var field := AirportSystems.new(); tree.root.add_child(field)
	for pos: StringName in IDS:
		if only != "" and String(pos) != only: continue
		Game.building = Building.new(); Settings.set_v("game/help", "trainee", false)
		Game.start_shift({"seed": 21, "hour": 17.0, "weather": "rain", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
		_step(1300.0 if pos == &"DEL" else 1700.0); Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit(); Game.set_active_position(pos); _step(550.0 if pos == &"DEL" else 150.0)
		for id: String in IDS[pos]:
			var p := PanelScreen.new().setup(id); tree.root.add_child(p)
			for i in (130 if id == "work_app" else 4): await tree.process_frame      # a radar needs a turn of its beam to find the planes
			ok(p.strip != null, id + " has no strip")
			if p.strip != null: for c: String in p.strip.items: await _try(pos, id, p, c)
			p.queue_free(); await tree.process_frame
		Game.select(null)
	UiKit.spy = Callable(); brain.queue_free(); field.queue_free(); await tree.process_frame; print("controls checked: ", n_ok); return fails
func _spy(_ci: Variant, at: Variant, w: Variant, _fs: Variant, s: Variant, _full: Variant) -> void: said.append(str([at, w, s]))

# ------------------------------------------------------------------ one control
func _try(pos: StringName, id: String, p: PanelScreen, k: String) -> void:
	var h := p.strip.control(k); var d: Dictionary = p.strip.info[k]; var what := "%s, %s" % [id, k]; var c: Control = p.content; h.poll(false)
	match str(d.kind):
		"knob", "turn", "switch", "bright":
			if id == "delivery": await _flight(c)
			if id == "asde_gnd" and k == "move" or id == "asde_twr" and k == "move": p.strip.control("zoom").turn(1); p.strip.control("zoom").turn(1)
			if k in ["labels", "ahead", "routes"]: Game.select(null)
			if k == "listen": c.picked = &"GUARD"
			if k == "labels" and id == "work_app": c.air._set_view(Vector2.ZERO, 40.0)
			var get := func() -> Variant: return p.strip.bright if d.kind == "bright" else d.read.call()
			h.poll(false); var v0: Variant = get.call(); var g0: int = await _glass(p); var way := 1
			if not h.turn(1) or get.call() == v0: way = -1; h.turn(-1)
			var v1: Variant = get.call(); ok(str(v1) != str(v0), "%s: turning it changes nothing (%s)" % [what, v0])
			if id.begins_with("work_"): await _wait(110)      # off screen it only looks every second and a half
			var g1: int = await _glass(p)
			if not d.kind == "bright" and not k in ["rain", "routes", "mva", "ahead"] and not (k == "volume" and id.begins_with("talk")): ok(g0 != g1, "%s: the glass looks the same after %s became %s (%d words%s)" % [what, v0, v1, said.size(), ", %d planes seen, range %s, %d names" % [c.tracks.size(), c.map.range_nm, c.blocks.size()] if "tracks" in c else ""]) # those draw no words: a picture is compared in station_look --turn
			h.turn(-way); h.poll(false); ok(str(get.call()) == str(v0) or v0 == null, "%s: turned back it is %s and not %s" % [what, get.call(), v0])
		"list": await _list(id, p, k, h)
		_: await _press(pos, id, p, k, h)

func _list(id: String, p: PanelScreen, k: String, h: Hw) -> void:
	var c: Control = p.content; var what := "%s, %s" % [id, k]
	if k == "value": # the knob that fills in the sentence
		var a := _callable(p); if a == null: fails.append(what + ": nobody to talk to"); return
		Game.select(a); await tree.process_frame; var l: Array = c.brain.descs.filter(func(q): return q.enabled and q.t in ["ALTITUDE", "HEADING", "SPEED", "TAXI", "TAXI_GATE", "CLEARANCE", "PUSHBACK", "LAND", "TAKEOFF", "LINEUP"])
		var t: String = l[0].t if not l.is_empty() else _first(c.brain); c.page.say(t); await tree.process_frame
		var hit := false
		for i in 8:
			var s0 := str(c.brain.stack); h.turn(1); var s1 := str(c.brain.stack); h.turn(-1); h.turn(-1); var s2 := str(c.brain.stack); h.turn(1)
			if s0 != s1 or s1 != s2: hit = true; break
			h.push(); await tree.process_frame
		ok(hit, "%s: no word of %s changes" % [what, t]); c.brain.stack = []; Game.select(null); return
	var own := "picked" in c      # the knob walks through gates or desks, not through planes
	var where := func() -> Variant: return c.picked if own else Game.selected
	Game.select(null); await tree.process_frame; h.turn(1); await tree.process_frame; var a0: Variant = where.call(); var g0: int = await _glass(p)
	h.turn(1); await tree.process_frame; var a1: Variant = where.call(); var g1: int = await _glass(p)
	ok(a0 != null and a1 != null and a0 != a1, "%s: turning right does not go on (%s, %s)" % [what, a0, a1]); ok(g0 != g1 or "strips" in c and c.strips.values().any(func(q): return q.selected and q.ac == a1), what + ": the glass does not show the next one")
	h.turn(-1); await tree.process_frame; ok(where.call() == a0, what + ": turning left does not go back")
	if id == "gates_gnd":
		for i in 40:
			h.push(); await tree.process_frame
			if Game.selected != null: break
			h.turn(1)
		ok(Game.selected != null and Game.selected.stand == c.picked, what + ": pushed, it does not choose the plane at the gate")
	elif own: var n: int = c._notes.size(); c.picked = &"GND"; h.push(); ok(c._notes.size() == n + 1 or c.says == "That is your own desk", what + ": pushed, nobody answers"); c._notes.clear()
	else:
		Game.select(null); var wait: Array = Sim.aircraft.filter(func(a): return a.controller == c.position_id and a.request != &"" and StripLogic.bay_of(a, c.position_id) != ""); var note := [""]; var hear := func(t: Variant, _k: Variant) -> void: note[0] = str(t)
		Bus.toast.connect(hear); h.push(); await tree.process_frame; Bus.toast.disconnect(hear)
		if wait.is_empty(): ok(Game.selected != null or "Nobody waits" in note[0], what + ": pushed, nobody waits, and no word about it")
		else: ok(Game.selected != null, "%s: pushed, it chooses nobody, but %s waits" % [what, wait[0].callsign])

func _first(brain: Node) -> String:
	for q in brain.descs: if q.enabled and q.get("primary", false): return q.t
	for q in brain.descs: if q.enabled: return q.t
	return "STANDBY"

## The controller's words to this flight are on the air within half a minute: first whoever talks now has to finish.
func _hears(cs: String, part: String) -> bool:
	var n := Radio.log.size()
	for i in 30:
		_step(1.0); await tree.process_frame
		for m: Dictionary in Radio.log.slice(n): if m.get("callsign", "") == cs and m.get("from", "") == "ATC" and part in str(m.get("text", "")).to_lower(): return true
	return false

func _callable(p: PanelScreen) -> Aircraft:
	for a in Sim.aircraft: if a.controller == p.content.position_id and a.request != &"": return a
	for a in Sim.aircraft: if a.controller == p.content.position_id and a.phase != Aircraft.Phase.PARKED: return a
	return null

# ------------------------------------------------------------------ the keys, each with what it is for
func _press(pos: StringName, id: String, p: PanelScreen, k: String, h: Hw) -> void:
	var c: Control = p.content; var what := "%s, %s" % [id, k]; var g0 := 0
	match k:
		"call": g0 = await _glass(p); c.picked = &"APP" if pos != &"APP" else &"TWR"; h.push(); ok((c._notes.size() == 1 or c.says == "That is your own desk") and await _glass(p) != g0, what + ": nobody answers")
		"again": c.position_id = pos; _step(5.0); var m: Dictionary = c.last_message(); h.push(); ok(m.is_empty() or not c._repeat.is_empty(), what + ": nothing is said again"); ok(m.is_empty() or p.strip._lamp(p.strip.info[k]) == "green", what + ": its lamp stays dark")
		"sort":
			var b: Dictionary = {}; for q in c.bays: if b.is_empty() or q.list.size() > b.list.size(): b = q
			b.manual = true; ok(p.strip._lamp(p.strip.info[k]) == "amber", what + ": its lamp does not say that the list was moved by hand"); h.push(); await tree.process_frame
			ok(not c.bays.any(func(q): return q.manual), what + ": the list stays as it was")
		"use", "undo", "clear":
			var a: Aircraft = null
			for i in 40:
				for q in Sim.aircraft: if a == null and not c._taxi_desc(q).is_empty(): a = q
				if a != null: break
				_step(10.0)
			if a == null: fails.append(what + ": nobody wants to taxi"); return
			Game.select(a); await tree.process_frame; var put := func() -> void: c.plan = {}; for w in ["A", "B"]: c.plan_click(_on(w), 0.5)
			put.call(); await tree.process_frame; ok(not c.plan.is_empty() and c.plan.via.size() == 2, what + ": two touches on taxiways make no way (%s)" % [c.plan.get("via")])
			if c.plan.is_empty(): return
			match k:
				"undo": h.push(); ok(c.plan.via.size() == 1, what + ": the last taxiway stays")
				"clear": h.push(); ok(c.plan.is_empty(), what + ": the way stays")
				"use": ok(p.strip._lamp(p.strip.info[k]) == "amber", what + ": no lamp while a way is drawn"); var t: String = c.plan.cmd.t; h.push(); ok(c.plan.is_empty() and not UiKit.composer().pending_cmd(t).is_empty(), what + ": the way does not go to the radio")
			UiKit.composer().stack = []; c.clear_route(); Game.select(null)
		"hold":
			var a: Aircraft = null
			if id == "gates_gnd":
				for i in 20: if a == null: _step(30.0 if i > 0 else 0.0); for g in c.order: if a == null: c.picked = g; c._hand = true; c.tick(0.0); var x: Aircraft = c._here(); if x != null and not x.is_arrival and x.phase == Aircraft.Phase.PARKED and x.request != &"PUSH": a = x
			else:
				for x in Sim.aircraft: if a == null and not x.is_arrival and x.phase == Aircraft.Phase.PARKED and x.request != &"PUSH": a = x
				Game.select(a); await tree.process_frame
			if a == null: fails.append(what + ": no plane at a gate"); return
			g0 = await _glass(p); h.push(); ok(Turnaround.holds.has(a.id), what + ": it is not held"); ok(p.strip._lamp(p.strip.info[k]) == "amber", what + ": its lamp stays dark"); ok(await _glass(p) != g0, what + ": the glass does not say so")
			await _rest(); h.push(); ok(not Turnaround.holds.has(a.id), what + ": it is not let go again"); Game.select(null)
		"other":
			var tried := 0; var moved := false
			for i in 30:
				for g in c.order:
					c.picked = g; c._hand = true; c.tick(0.0); var a: Aircraft = c._coming()
					if a == null or a.phase == Aircraft.Phase.TAXI_IN or moved: continue
					var was := a.stand; tried += 1; await _rest(); h.push(); moved = a.stand != was
					if not moved: ok("No other gate" in c.says, "%s: %s still goes to %s, and nobody says why (%s)" % [what, a.callsign, was, c.says])
				if moved: break
				if i == 8: # a full airport: three planes leave, so that there is another gate
					for x: Aircraft in Sim.aircraft.filter(func(y): return y.phase == Aircraft.Phase.PARKED and not y.is_arrival and y.request == &"" and y.stand != "").slice(0, 3): Sim.remove_aircraft(x)
				_step(20.0)
			ok(moved, "%s: no arrival gets another gate, %d tried" % [what, tried])
		"close":
			for g in c.order: c.picked = g; c._hand = true; c.tick(0.0); if c._here() == null and c._coming() == null: break
			g0 = await _glass(p); h.push(); ok(Ramp.closed(c.picked) != "", what + ": the gate stays open"); ok(p.strip._lamp(p.strip.info[k]) == "red", what + ": no red lamp"); ok(await _glass(p) != g0, what + ": the glass does not show the closed gate"); await _rest(); h.push(); ok(Ramp.closed(c.picked) == "", what + ": the gate does not open again")
		"ice":
			var f: AirportField = Game.field; var a: Aircraft = null; var t0: float = Sim.wx.temp_c; Sim.wx.temp_c = -4.0
			for g in c.order: if a == null: c.picked = g; c._hand = true; c.tick(0.0); if c._icy(c._here()): a = c._here()
			if a == null: # no ice today: the key must say so
				h.push(); ok(c.says != "", what + ": says nothing when there is no ice"); print("ice: no plane needs it, the key says: ", c.says)
			else: h.push(); ok(f.deicing.busy.has(a.id) or f.treated.has(a.id) or not c._icy(a), what + ": no ice truck comes")
			Sim.wx.temp_c = t0
		"faster", "slower":
			var a: Aircraft = null; for x in Sim.aircraft: if a == null and x.controller == &"APP" and x.is_arrival and not x.on_ground: a = x
			if a == null: fails.append(what + ": nobody in the air"); return
			var now: float = a.asg_speed if a.asg_speed > 0.0 else a.ias; Game.select(a); await tree.process_frame; h.push(); await tree.process_frame; var q: Dictionary = UiKit.composer().pending_cmd("SPEED")
			ok(not q.is_empty() or c.says != "", what + ": no speed on the radio screen and no word why"); if not q.is_empty(): ok(float(q.kt) != now and (float(q.kt) > now) == (k == "faster"), "%s: %s kt for a plane at %d" % [what, q.kt, now])
			UiKit.composer().stack = []; Game.select(null)
		"code":
			await _flight(c); var o: Aircraft = Sim.aircraft.filter(func(x): return x != c.ac)[0]; o.squawk = c.ac.squawk; c.job().draft.squawk = c.ac.squawk; var s0 := str(c.job().draft.get("squawk")); h.push(); ok(str(c.job().draft.squawk) != s0, what + ": the same code again")
		"go":
			await _flight(c); var a: Aircraft = c.ac; for q in ["sid", "alt", "squawk", "cruise"]: c.job().draft[q] = c.filed(a).get(q, c.job().draft.get(q))
			if c.missing().size() > 0: c.job().draft = c.command().duplicate()
			var n := _calls; h.push(); _step(12.0); ok(c.job().stage != "draft" and _calls > n, "%s: nothing is read to the pilot (%s, %s)" % [what, c.job().stage, c.says if "says" in c else ""])
		"standby":
			await _flight(c); var cs: String = c.ac.callsign; h.push(); ok(await _hears(cs, "stand by"), what + ": the pilot hears nothing (%s)" % c.job().get("note", ""))
		"correct":
			await _flight(c); var w: Dictionary = c.job(); w.cmd = c.command() if c.missing().is_empty() else w.draft.duplicate(); w.stage = "heard"; w.heard = w.cmd.duplicate(); w.heard.squawk = "7777"; var n := _calls; ok(p.strip._lamp(p.strip.info[k]) == "amber", what + ": no lamp for a wrong readback"); h.push(); for i in 6: if _calls == n: _step(6.0)
			ok(_calls > n, what + ": nothing is said")
		"transmit":
			var a := _callable(p); if a == null: fails.append(what + ": nobody to talk to"); return
			Game.select(a); await tree.process_frame; var t: String = _first(c.brain); c.page.say(t); await tree.process_frame; var n := _calls; c.brain.hint = ""; h.push(); for j in 25: if _calls == n: _step(1.0)      # somebody else may be speaking
			ok(_calls > n, "%s: %s to %s is not said, %s, %s" % [what, t, a.callsign, c.brain.hint, c.brain.stack]); Game.select(null)
		_:
			if k.begins_with("say_"):
				var kinds: Array = []; for q in c.KEYS[pos]: if "say_" + str(q[0]).to_lower().replace(" ", "_").replace("-", "_") == k: kinds = q[1]
				var done := false; var why := ""
				for a in Sim.aircraft: # somebody for whom it is possible
					if done or a.controller != pos or a.phase == Aircraft.Phase.PARKED and a.request == &"": continue
					Game.select(a); await tree.process_frame; var q: Dictionary = c._possible(kinds)
					if q.is_empty() or not q.enabled: why = str(q.get("why", q)); continue
					c.brain.stack = []; h.push(); await tree.process_frame; done = c.brain.stack.any(func(x): return x.t in kinds) or q.t in ["GO_AROUND", "CANCEL_TAKEOFF"] and await _hears(a.callsign, "go around" if q.t == "GO_AROUND" else "takeoff")      # those two go out at once
					ok(done, "%s: pressed for %s, no order in the sentence" % [what, a.callsign]); if done and not c.brain.stack.is_empty(): ok(p.strip._lamp(p.strip.info[k]) == "white", what + ": its lamp does not show that it is in the sentence")
					done = true
				if not done:
					var a := _callable(p); Game.select(a); await tree.process_frame; c.brain.hint = ""; h.push(); await tree.process_frame; ok(c.brain.hint != "", what + ": pressed in vain, and no word why"); print("%s: possible for nobody right now (%s), the screen says so" % [what, why])
				c.brain.stack = []; Game.select(null)
			else: fails.append(what + ": no check for this key")

func _flight(c: Control) -> void:
	for i in 40:
		if not c.waiting().is_empty(): break
		_step(15.0)
	for a in c.waiting(): Game.select(a); await tree.process_frame; c.work.erase(a.id); c.job(); if not c.missing().has("height"): break
	if c.waiting().is_empty(): fails.append("no flight wants its route"); return
	Game.select(c.waiting()[0]); await tree.process_frame; c.work.erase(c.ac.id); c.job()

## A point in the middle of a taxiway.
func _on(w: String) -> Vector3:
	for e in Airport.edges.values(): if str(e.get("name", "")) == w and e.kind != "runway": return (Airport.nodes[e.a].p + Airport.nodes[e.b].p) * 0.5
	return Vector3.ZERO
