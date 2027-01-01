extends RefCounted
## The boss desk with a running boss mode: every button on every screen is pressed, those that matter must change something in the airport, and every real switch on the metal must do what is
## engraved on it while its lamp tells the truth. A switch without a check of its own fails the test, so nothing can be added to the desk that nobody has tried.
var fails := []; var tree: SceneTree; var d: BossDeskTop; var b: BossBrain; var h: BossHand; var seen := {}; var heard := []; var told := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
## The check of one control
func did(id: String, c: bool, t: String) -> void: seen[id] = true; ok(c, "%s: %s" % [id, t])
func lamp(c: Hw) -> String: return "" if not c.lamp.is_valid() else str({true: "on", false: ""}.get(c.lamp.call(), c.lamp.call()))
func lit(c: Hw) -> bool: return lamp(c) != ""
func tap(c: Hw) -> void:
	h._kept.clear(); c._grace = 0.0; c.poll(false); c.use_at(); if c.pressed: c.release()
	h._kept.clear()
func step(c: Hw, way := 1) -> bool: h._kept.clear(); c._grace = 0.0; c.poll(false); var r := c.turn(way); h._kept.clear(); return r
## Presses until it is meant: some orders ask first
func mean(c: Hw, done: Callable) -> bool:
	tap(c); if done.call(): return true
	tap(c); return done.call()
func frames(n: int) -> void: for i in n: await tree.physics_frame
func go(s: float) -> void: for i in int(s * 4.0): b.tick(0.25)

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); for m in ["world", "airfield", "aircraft", "hud", "composer", "menu"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; for i in 6: await tree.process_frame
	Game.start_shift(BossMode.config({"seed": 5, "hour": 18.0})); await frames(8); Sim.running = false; d = BossDeskTop.it; b = BossMode.brain
	if d == null or b == null: fails.append("no desk or no brain"); main.queue_free(); return fails
	h = d.hand; b.lesson.skip(); b.director._next = 1e12; b.director._large = 1e12; b.director._story = 1e12; b.incidents._soon.clear(); b.lv = b.lv.duplicate(); b.lv.chain = 0.0      # only what the test starts itself: a plane that slides into the grass shuts a runway for a good reason
	Bus.toast.connect(func(x: String, _k: String) -> void: told.append(x)); d.spoken.connect(func(w: String, x: String, _h: String) -> void: heard.append([w, x])); for i in 4: await tree.process_frame
	await _incidents(); await _people(); await _talk(); await _gates(); await _airport(); await _systems(); await _glass(); await _next(); await _big(); await _power(); await _all(); await _take()
	var all := 0
	for k: String in d.controls: if d.controls[k] is Hw or d.controls[k] is HwLamp: all += 1; ok(seen.has(k), "%s has no check" % k)
	print("  %d controls and lamps, %d checks" % [all, seen.size()]); BossMode.stop(); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return fails


# ================================================================== the screens
## A screen of its own with the hand of this desk, drawn once
func glass(id: String) -> BossPanel:
	var x: Control = PanelScreen.make_content("boss_" + id); x.size = Vector2(PanelRegistry.P["boss_" + id].res); tree.root.add_child(x); await draw(x); return x as BossPanel
func draw(x: Control) -> void: h._kept.clear(); x.queue_redraw(); await tree.process_frame; await tree.process_frame
func find(x: BossPanel, t: String) -> Array:
	for q: Array in x.shown: if str(q[0]).begins_with(t): return q
	return []
## Presses the button with these words, and once more when somebody asks back. true = it was there and could be pressed
func push(x: BossPanel, t: String, done := Callable()) -> bool:
	await draw(x); var q := find(x, t); if q.is_empty() or not q[2]: return false
	(q[1] as Callable).call(); if done.is_valid() and not done.call(): await draw(x); q = find(x, t); if not q.is_empty() and q[2]: (q[1] as Callable).call()
	await draw(x); return true

func open(kind: String) -> Dictionary: var i: Dictionary = b.incidents.start(kind); ok(not i.is_empty(), "no incident " + kind); return i
func clear_all() -> void:
	for i: Dictionary in b.incidents.list.duplicate(): b.incidents.list.erase(i); b.incidents.by_id.erase(i.id)
	for x: String in b.staff.p: if b.staff.p[x].desk == "": b.staff.p[x].task = {}; b.staff.p[x].queue.clear(); b.staff.p[x].state = "free"; b.staff.p[x].then = Callable()
func _incidents() -> void:
	for k: String in ["breaker_trips", "bridge", "bags", "fence", "aerial_wet", "drain", "pump_stops"]: if b.incidents.can(k): b.incidents.start(k)
	var x := await glass("incidents"); var was: int = h.incident().id; ok(x.turn(1) and h.incident().id != was, "E picks no other incident"); x.turn(-1); ok(h.incident().id == was, "Q does not come back")
	# every kind of order that is offered does something, and stays where it is
	var tried := {}
	for i: Dictionary in b.incidents.open().duplicate():
		if i.state == "closed": continue
		h.take("question", 0); h.take("incident", i.id); await draw(x); var ids := h.orders().map(func(o: Dictionary) -> String: return o.id)
		for o: Dictionary in h.orders().duplicate():
			if b.incidents.get_one(i.id).get("state", "closed") == "closed": break      # the order before has ended it: its page is gone, and the screen shows the next one
			var g: String = o.group; h._kept.clear(); if tried.has(g) or not o.ok or g == "send" and (not b.staff.p.has(o.who) or b.staff.busy(o.who)) or not h.orders().any(func(q: Dictionary) -> bool: return q.id == o.id): continue
			var one: Dictionary = b.incidents.get_one(i.id); var f := func() -> String: return var_to_str([one.state, one._orders, one._handed, one.tasks.size()])
			var before: String = f.call(); var words: String = b.staff.The(o.who) if g == "send" else ("%s, see this" % b.staff.name_of(o.who) if g == "hand" else str(o.label)); var there := await push(x, words, func() -> bool: return f.call() != before); ok(there, "no button “%s”" % words); ok(f.call() != before, "“%s” changes nothing (%s)" % [words, h.said]); tried[g] = true
			if one.state != "closed" and h.incident().get("id", 0) == i.id: h._kept.clear(); var now := h.orders().map(func(q: Dictionary) -> String: return q.id); ok(ids.filter(func(q: String) -> bool: return now.has(q)) == now.filter(func(q: String) -> bool: return ids.has(q)), "the orders change places: %s, %s" % [ids, now])
	ok(tried.has("send") and tried.size() >= 2, "only these orders were tried: %s" % [tried.keys()])
	# asking the one who is there
	for i: Dictionary in b.incidents.open():
		for o: Dictionary in b.incidents.orders(i.id): if o.group == "send" and o.ok and b.staff.p.has(o.who) and not b.staff.busy(o.who) and i.tasks.is_empty(): b.incidents.order(i.id, o.id, true); break
	go(3.0)
	var at: Array = b.incidents.open().filter(func(i: Dictionary) -> bool: return i.tasks.any(func(t: Dictionary) -> bool: return t.state in ["going", "working"] and b.staff.p.has(t.who)))
	if at.is_empty(): ok(false, "nobody is on the way to anything: %s" % [b.incidents.open().map(func(i: Dictionary) -> Array: return [i.kind, i.state, i.tasks.map(func(t: Dictionary) -> Array: return [t.who, t.state])])])
	else:
		var i: Dictionary = at[0]; h.take("incident", i.id); await draw(x); var who: String = x._there(i); var n: int = b.talk.lines(who).size(); ok(await push(x, "What do you see?"), "one cannot ask him"); go(6.0); ok(b.talk.lines(who).size() > n + 1, "%s says nothing" % who)
	# a question: its answers have numbers
	b.decisions.clear(); b.ask({"kind": "test", "team": "liaison", "who": "liaison", "via": "desk", "title": "Shall I?", "text": "Shall I?", "options": [{"id": "yes", "label": "Yes", "ok": true}, {"id": "no", "label": "No", "ok": true}], "by_itself": ""}); var q: Dictionary = b.decisions[-1]; h.take("question", q.id); await draw(x)
	ok(x.key(2), "key 2 is no answer"); ok(not b.decisions.has(q), "the question stays open"); ok(not x.key(9), "key 9 does something")
	# put aside until a time: it does not ask any more, comes back by itself, and he can take it up again before
	clear_all(); b.decisions.clear(); var k_ := ""; for k: String in ["breaker_trips", "drain", "bags", "bridge"]: if k_ == "" and b.incidents.can(k): k_ = k
	var id: int = open(k_).id; h.take("incident", id); await draw(x); var clock := func() -> Array: return x.shown.filter(func(z: Array) -> bool: return str(z[0]).length() == 5 and str(z[0])[2] == ":")
	ok(clock.call().size() == 3, "no three times to put it aside: %s" % [clock.call()])
	(clock.call()[0][1] as Callable).call(); ok(b.clerk.aside.has(id) and b.clerk.lists().mine.is_empty(), "it is not put aside"); ok(await push(x, "Put aside 1") and h.incidents().size() == 1, "the filter does not show it"); ok(await push(x, "Take it up again"), "one cannot take it up again"); ok(not b.clerk.aside.has(id) and b.clerk.lists().mine.size() == 1, "it does not come back"); await push(x, "All")
	h.take("incident", id); await draw(x); (clock.call()[0][1] as Callable).call(); go(1000.0); ok(not b.clerk.aside.has(id), "it does not come back by itself")
	for z: Array in [["Over today", "over"], ["Log", "log"], ["Open", "open"]]: ok(await push(x, z[0]) and h.incidents_page == z[1], "the page %s shows %s" % [z[0], h.incidents_page])
	while b.clerk.log.size() < 40: b.clerk.log.append(b.clerk.log[-1].duplicate())
	h.incidents_page = "log"; await draw(x); ok(x.wheel(Vector2(400, 400), -1), "the wheel does nothing in the log"); await draw(x); ok(x._log.from > 0, "the log does not move"); x.wheel(Vector2(400, 400), 1); await draw(x); ok(x._log.from == 0, "the log does not come back"); h.incidents_page = "open"; await draw(x)
	var plain: Array = b.incidents.open().filter(func(i: Dictionary) -> bool: return b.ops.of(i) == null)      # a large one takes the room of the filters
	if plain.is_empty(): for k: String in ["bags", "drain", "bridge", "breaker_trips"]: if plain.is_empty() and b.incidents.can(k) and b.ops.of(open(k)) == null: plain.append(b.incidents.open()[-1])
	ok(not plain.is_empty(), "no small incident to try the filters with"); if not plain.is_empty(): h.take("incident", plain[0].id); await draw(x)
	for z: Array in [["Mine", "mine"], ["No news", "quiet"], ["All", "all"]]: ok(await push(x, z[0]) and h.incidents_show == z[1], "the filter %s shows %s" % [z[0], h.incidents_show])
	x.queue_free()

func _people() -> void:
	clear_all(); var x := await glass("people"); var was := h.person; x.turn(1); ok(h.person != was, "E picks nobody else"); ok(await push(x, "The desks"), "no page for the desks"); ok(h.people_page == "shifts", "shows " + h.people_page); ok(await push(x, "Everybody"), "no way back")
	var sent := false
	for k: String in BossKinds.K:
		if sent or not b.incidents.can(k): continue
		var i: Dictionary = b.incidents.start(k); if i.is_empty(): continue
		var who: Array = b.staff.who_can(i.id).filter(func(c: Dictionary) -> bool: return not b.staff.busy(c.id)); if who.is_empty(): continue
		h.take("incident", i.id); h.take("person", who[0].id); ok(await push(x, "Send there", func() -> bool: return b.staff.busy(who[0].id)), "%s cannot be sent" % who[0].id); sent = b.staff.busy(who[0].id); ok(sent, "%s does not go to %s: %s" % [who[0].id, k, h.said])
	ok(sent, "nobody was sent"); var free: Array = b.staff.p.keys().filter(func(id: String) -> bool: return not b.staff.busy(id) and b.staff.p[id].state == "free"); if free.is_empty(): ok(false, "nobody is left for a break"); return
	h.take("person", free[-1]); await push(x, "Break", func() -> bool: return b.staff.p[free[-1]].state == "break"); ok(b.staff.p[free[-1]].state == "break" or h.said != "", "Break does nothing and says nothing"); ok(await push(x, "Talk"), "no Talk"); ok(h.talk_page == "talk" and h.person == free[-1], "Talk opens %s with %s" % [h.talk_page, h.person]); x.queue_free()

## Whatever one can say, somebody answers; whoever wants something waits for an answer and gets it
func _talk() -> void:
	clear_all(); var x := await glass("phone"); h.talk_page = "talk"; var said := 0
	for id: String in [b.staff.seat.TWR, b.staff.seat.GND, b.staff.seat.APP, b.staff.seat.DEL, "bea", "ramp", "chief"]:
		h.take("person", id)
		for o: Dictionary in b.talk.can(id).duplicate():
			b.talk.waiting.erase(id); if not b.talk.can(id).any(func(c: Dictionary) -> bool: return c.id == o.id): continue
			h.take("person", id); await draw(x); var n: int = b.talk.lines(id).size(); ok(await push(x, o.label), "%s: no button “%s”" % [id, o.label]); go(5.0); ok(b.talk.lines(id).size() >= n + 2, "%s: “%s” gets no answer" % [id, o.label]); said += 1
			if b.talk.waiting.has(id): await draw(x); ok(x.key(1), "%s: his question has no key 1" % id); ok(not b.talk.waiting.has(id), "%s: still waits for an answer" % id)
	print("  %d things said, all answered" % said); ok(said >= 26, "only %d things to say" % said); b.talk.force.clear() if b.talk.force is Dictionary else null
	# the telephones
	b.phones._wait.clear(); b.decisions.clear(); var c: Dictionary = b.phones.call_in(0); ok(not c.is_empty(), "nobody calls"); ok(await push(x, "Calls"), "no page for the calls"); ok(await push(x, "Answer"), "one cannot answer"); await draw(x); ok(not x._line().is_empty(), "nobody is on the line"); ok(x.key(1), "no first answer"); ok(x._line().is_empty(), "he is still on the line")
	await draw(x); var nums: Array = x.shown.filter(func(q: Array) -> bool: return b.phones.book().any(func(p: Dictionary) -> bool: return p.name == q[0])); ok(not nums.is_empty(), "no number to call")
	ok(await push(x, "A whole team"), "no page for the teams"); ok(await push(x, "Fire and rescue"), "no fire team"); ok(h.channel == "fire", "speaks to " + h.channel); var says: Array = b.desk.channels().filter(func(q: Dictionary) -> bool: return q.id == "fire")[0].says; told.clear(); ok(await push(x, says[0].label), "nothing to say to them"); ok(not told.is_empty(), "the fire team does not answer"); h.talk_page = "talk"; x.queue_free()

func _gates() -> void:
	clear_all(); var x := await glass("gates"); var r: BossRamp = b.ramp; go(20.0)
	for k: String in BossRamp.KINDS:
		var was: int = r.crew_state(k).coming; var o: Array = x.shown.filter(func(q: Array) -> bool: return q[0] == "One more"); ok(o.size() + BossRamp.KINDS.keys().filter(func(z: String) -> bool: return r.crew_state(z).coming > 0).size() == BossRamp.KINDS.size(), "no One more for " + k); ok(was == 0, k + " is coming already"); (o[0][1] as Callable).call(); if r.crew_state(k).coming == 0: (o[0][1] as Callable).call()
		ok(r.crew_state(k).coming == 1, "no more %s: %s" % [k, h.said]); await draw(x)
	var moved := false; var served := false
	for page: String in ["terminal", "cargo", "remote"]:
		h.gates_page = page; h.plane = ""; await draw(x)
		for key: String in h.planes():
			h.take("plane", key); await draw(x); var v := h.visit(); if v.is_empty(): continue
			ok(h.stand == "", "a gate is chosen for him: " + h.stand); var l: Array = h.stands(); if not l.is_empty(): h.take("stand", l[mini(1, l.size() - 1)]); await draw(x)
			if not moved and h.stand != "": var to := h.stand; var from: String = v.stand; await push(x, "Tow it to" if v.state in ["here", "leaving"] else "Send it to", func() -> bool: return b.gates.visit(key).get("stand", from) == to or b.staff.busy("tug")); moved = b.gates.visit(key).get("stand", from) == to or b.staff.busy("tug") or b.staff.p.tug.doing != ""
			h.stand = ""; x._find = ""; h.take("plane", key); await draw(x)
			if not served and not find(x, "Serve it first").is_empty() and find(x, "Serve it first")[2]: await push(x, "Serve it first"); served = r.turn_of(key).first; ok(served, "%s is not served first: %s" % [key, h.said]); ok(await push(x, "Leave without the late bags"), "it cannot leave without the late bags"); go(2.0); ok(r.turn_of(key).is_empty() or r.info(key).filter(func(q: Array) -> bool: return q[0] != "Fuel").all(func(q: Array) -> bool: return q[4] == "done") or r.ready_in(r.turn_of(key)) < 300.0, "%s goes on loading" % key)
	ok(moved, "no plane got another place: " + h.said); ok(served, "no plane is being served"); x.queue_free()

func _airport() -> void:
	clear_all(); var x := await glass("airport"); var p: String = Airport.PAIRS.keys()[0]; for q: String in Sim.closed_runways.keys(): b.runways.open(q, true)
	for q: Array in [["Everybody", "all"], ["Lights", "lights"], ["Surface", "surface"], ["Teams", "teams"]]: ok(await push(x, q[0]) and h.airport.show == q[1], "the page %s shows %s" % [q[0], h.airport.show])
	ok(x.wheel(Vector2(300, 200), 1) and h.airport.zoom > 1.0, "the wheel does not zoom"); h.airport.zoom = 1.0; ok(not x.wheel(Vector2(x.size.x - 50, 200), 1), "the wheel zooms beside the map")
	b.runways.wish = 0; b.talk.force.clear(); var w: int = b.runways.rate; ok(await push(x, "–"), "no less"); ok(b.runways.wish == w - 2, "asks for %d and not %d" % [b.runways.wish, w - 2]); await push(x, "+"); ok(b.runways.wish == w, "asks for %d and not %d" % [b.runways.wish, w])
	var shut := func() -> bool: return Sim.closed_runways.has(p)
	await push(x, "Close 10 min", shut); ok(shut.call() and b.runways.until[p] > b.time, "not closed for ten minutes: " + h.said); await push(x, "Open it now", func() -> bool: return not shut.call()); ok(not shut.call(), "it does not open: " + h.said)
	await push(x, "Close it", shut); ok(shut.call() and b.runways.until[p] == 0.0, "not closed: " + h.said); await push(x, "Quick look, then open"); go(200.0); ok(not shut.call(), "still closed after the quick look: %s" % [Sim.closed_runways])
	var f: String = Sim.rwy_config.flow; await push(x, "Land the other way", func() -> bool: return Sim.rwy_config.flow != f); ok(Sim.rwy_config.flow != f, "they land as before: " + h.said); Sim.set_runway_config(AIControllers.config_for(f)); b.runways.turning = 0.0
	b.staff.p.ops1.task = {}; b.staff.p.snow.task = {}; ok(await push(x, "Inspect it", func() -> bool: return not Game.field.jobs.is_empty()), "no inspection"); ok(not Game.field.jobs.is_empty(), "no car drives out: " + h.said); x.queue_free()

func _systems() -> void:
	var x := await glass("systems"); for q: Array in [["Power", "power"], ["Building", "building"], ["Runways", "runways"], ["Ramp", "ramp"], ["Now", "all"]]: ok(await push(x, q[0]) and h.systems_page == q[1], "the page %s shows %s" % [q[0], h.systems_page])
	for k: String in ["start", "stop", "reset", "auto"]:
		var worked := false; var last := ""
		for id: String in h.systems():
			h.take("system", id); var w: Array = h._way(k); if worked or w.is_empty() or not w[0].ok or b.systems.remote_block(id) != "" or k == "auto" and str(w[0].value) == "AUTO": continue
			var state := func() -> String: var r: Dictionary = b.systems.one(id); return var_to_str([r.state, r.text, r.controls.map(func(c: Dictionary) -> Array: return [c.id, c.value, c.ok]), b.day.entries.size(), b.events.size(), h.camera])
			var before: String = state.call(); await push(x, {"start": "Start", "stop": "Stop", "reset": "Reset", "auto": "Automatic"}[k], func() -> bool: return state.call() != before); worked = state.call() != before; last = "%s: %s" % [id, h.said]
		ok(worked, "%s changes no system (%s)" % [k, last])
	x.queue_free()

func _glass() -> void:
	var x := await glass("sky"); ok(await push(x, "60 mi") and h.sky.range == 60, "the range stays"); await push(x, "30 mi"); for q: Array in [["Rain", "rain"], ["Waiting", "holding"], ["Fuel", "fuel"]]: var on: bool = h.sky[q[1]]; await push(x, q[0]); ok(h.sky[q[1]] != on, "%s stays" % q[0]); await push(x, q[0])
	x.queue_free(); x = await glass("camera"); for n in range(1, 7): ok(x.key(n) and h.camera.picture == n, "key %d shows picture %d" % [n, h.camera.picture])
	ok(await push(x, "Stay where") and not h.camera.follow, "the cameras still follow"); ok(await push(x, "Follow") and h.camera.follow, "the cameras do not follow"); var z: float = h.camera.zoom; x.wheel(Vector2(200, 200), 1); ok(h.camera.zoom != z, "the wheel does not zoom"); h.camera.zoom = 2.0; x.queue_free()
	var st: DeskStick = d.controls.stick; var pan: float = h.camera.pan; st.lean(Vector2(1, 0.5)); for i in 12: st._process(0.05)
	did("stick", absf(h.camera.pan - pan) > 0.5, "the camera does not turn"); var c: Hw = d.controls.zoom; var zo: float = h.camera.zoom; step(c) or step(c, -1); did("zoom", h.camera.zoom != zo, "no zoom")
	var v: float = d.volume; step(d.controls.volume) or step(d.controls.volume, -1); did("volume", d.volume != v, "the volume stays")

func _next() -> void:
	var x := await glass("next"); ok(await push(x, "6 hours") and h.hours == 6, "%d hours" % h.hours); await push(x, "3 hours")
	for m: String in ["chillers", "lifts", "gen1"]: b.upkeep.cond[m] = 9.0
	for p: String in b.upkeep.stock: b.upkeep.stock[p] = 2      # without the part the first press orders it instead
	h.bar_now(); var was := h.bar.duplicate(); x.turn(1); ok(h.bar != was, "E picks no other job"); var t0: float = h.bar_now().t0; ok(await push(x, "Later") and await push(x, "Later"), "no Later"); ok(absf(h.bar_now().t0 - t0 - 1200.0) < 5.0, "moves by %.0f s" % (h.bar_now().t0 - t0)); await push(x, "Earlier"); ok(absf(h.bar_now().t0 - t0 - 600.0) < 5.0, "moves to %.0f s" % (h.bar_now().t0 - t0))
	var n := b.upkeep.slots.size(); await push(x, "Plan it" if h.bar_now().new else "Confirm", func() -> bool: return b.upkeep.slots.size() > n); ok(b.upkeep.slots.size() == n + 1 and absf(b.upkeep.slots[-1].t0 - t0 - 600.0) < 40.0, "%d jobs instead of %d: %s" % [b.upkeep.slots.size(), n + 1, h.said]); x.queue_free()

## Every button of every screen once: none may be silent, break a script or leave the screen empty
func _all() -> void:
	var n := 0; clear_all()
	for k: String in ["breaker_trips", "bridge", "bags", "drain"]: if b.incidents.can(k): b.incidents.start(k)
	for id: String in ["incidents", "people", "gates", "phone", "systems", "airport", "next", "sky", "camera"]:
		var x := await glass(id); var done := {}
		for turn in 60:
			await draw(x); var q: Array = x.shown.filter(func(z: Array) -> bool: return z[2] and not done.has(z[0]) and not str(z[0]).begins_with("Take over") and not str(z[0]).begins_with("Give back")); if q.is_empty(): break
			done[q[0][0]] = true; n += 1; (q[0][1] as Callable).call()
		ok(done.size() >= 2, "%s has only %d buttons" % [id, done.size()]); x.queue_free()
	print("  %d buttons pressed" % n); ok(n > 70, "only %d buttons" % n); for q: String in Sim.closed_runways.keys(): b.runways.open(q, true)

# ================================================================== the metal
func _big() -> void:
	for p: String in Sim.closed_runways.keys(): b.runways.open(p, true)
	for q: Array in [["close_n", "lamp_n", "09L/27R"], ["close_s", "lamp_s", "09R/27L"]]:
		var c: Hw = d.controls[q[0]]; var l: HwLamp = d.controls[q[1]]; ok(l._read.call() == false and not c.value, "%s: starts closed: %s" % [q[0], b.w._why.get(q[2], {}) if "_why" in b.w else Sim.closed_runways]); mean(c, func() -> bool: return Sim.closed_runways.has(q[2])); did(q[0], Sim.closed_runways.has(q[2]), "the runway stays open: " + h.said); did(q[1], l._read.call() == true, "dark while it is closed"); c.poll(false); mean(c, func() -> bool: return not Sim.closed_runways.has(q[2])); ok(not Sim.closed_runways.has(q[2]) and l._read.call() == false, "%s: does not open again" % q[0])
	for k: String in ["evacuate", "crash_alarm", "fuel_stop"]: ok(not d.controls[k].enabled, k + " works under its cover"); d.lift_lid(k, true)
	mean(d.controls.evacuate, func() -> bool: return b.desk.evacuated); did("evacuate", b.desk.evacuated and b.w.desk_queue("TWR") != null, "nobody leaves"); d.controls.evacuate._grace = 0.0; tap(d.controls.evacuate); ok(not b.desk.evacuated, "evacuate: they do not come back")
	tap(d.controls.crash_alarm); did("crash_alarm", b.desk.alarm_level == 2, "no engine rolls"); tap(d.controls.crash_alarm); ok(b.desk.alarm_level == 0, "crash_alarm: they do not stand down"); tap(d.controls.fuel_stop); did("fuel_stop", Game.field.fuel_stop, "the pumps run on"); tap(d.controls.fuel_stop); ok(not Game.field.fuel_stop, "fuel_stop: the pumps stay off"); for k: String in d.lids: d.lift_lid(k, false)


func _power() -> void:
	var li: Hw = d.controls.lights; li._change(2); did("lights", int(Game.lighting.rwy["09L/27R"]) == 2 and int(Game.lighting.rwy["09R/27L"]) == 2, "steps %s" % Game.lighting.rwy); li._change(5); var u: Building = Game.building
	for q: Array in [["gen1", "gen_mode", "gen"], ["gen2", "gen2_mode", "gen2"]]:
		var c: Hw = d.controls[q[0]]; d.gens_to_auto(); u.step(1.0); var off := lamp(c); tap(c); did(q[0], u.get(q[1]) == "RUN" and u.get(q[2]) != Building.Gen.OFF, "it is %s" % u.get(q[1])); for i in 40: u.step(1.0)
		ok(lamp(c) != off and lamp(c) != "", "%s: runs, and the lamp is '%s' as before" % [q[0], lamp(c)])
	var a: Hw = d.controls.gen_auto; ok(lamp(a) == "", "gen_auto: lit although they were started by hand"); tap(a); did("gen_auto", u.gen_mode == "AUTO" and u.gen2_mode == "AUTO" and lamp(a) == "green", "%s %s '%s'" % [u.gen_mode, u.gen2_mode, lamp(a)])
	var sc: Hw = d.controls.scene; sc._change(3); await tree.process_frame; did("scene", Game.tower.lamp_mode == "red", "the light is " + str(Game.tower.lamp_mode)); sc._change(0); await tree.process_frame; d.controls.dim._change(0.3); did("dim", absf(d.screens.boss_sky.bright - 0.3) < 0.01, "the screens stay at %.2f" % d.screens.boss_sky.bright); d.controls.dim._change(0.7)


## Take over: there with one button, back by standing up
func _take() -> void:
	var p := Game.player; var t := Game.tower; p.go_to_position(&"BOSS"); await frames(110); p.sit(t.chairs[&"BOSS"]); await frames(60); ok(p.seated == t.chairs[&"BOSS"], "he does not sit at the desk")
	var x := await glass("people"); var who: String = b.staff.seat.get("TWR", ""); h.take("person", who); var case_: int = h.incident().get("id", 0); h.take("incident", case_); p.yaw = 0.3; p.pitch = -0.2; await push(x, "Take over"); await frames(200)
	ok("TWR" in b.holding and p.seated == t.chairs[&"TWR"] and Game.is_player(&"TWR"), "holding %s, sits at %s" % [b.holding, p.seated.name if p.seated != null else "nothing"])
	for i in 12: BossTakeover.tick(0.3)
	p.stand_up(); await frames(4); if OS.get_cmdline_user_args().has("--debug"): print("up ", p.seated, " ", BossTakeover.place, " ", BossMode.brain.holding)
	BossTakeover.tick(0.3); if OS.get_cmdline_user_args().has("--debug"): print("tick ", p.seated, " ", BossTakeover.place, " ", BossMode.brain.holding)
	await frames(200); if OS.get_cmdline_user_args().has("--debug"): print("later ", p.seated, " ", BossTakeover.place, " ", BossMode.brain.holding, " ", p.global_position, " ", p._gliding)
	ok(p.seated == t.chairs[&"BOSS"], "take: standing up does not bring him back, he sits at %s" % (p.seated.name if p.seated != null else "nothing")); ok(not "TWR" in b.holding and not Game.is_player(&"TWR"), "take: the desk was not given back: %s" % [b.holding]); ok(absf(p.yaw - 0.3) < 0.02 and h.incident().get("id", 0) == case_, "take: he lost his place: %.2f, incident %s" % [p.yaw, h.incident().get("id", 0)])
	x.queue_free()

