extends RefCounted
## Every control on the boss desk, worked by its own hardware with a running boss mode: it must do what is engraved on it, in the airport and not only on the desk, and its lamp must tell the
## truth before and after. A control without a check of its own fails the test, so nothing can be added to the desk that nobody has tried.
var fails := []; var tree: SceneTree; var d: BossDeskTop; var b: BossBrain; var h: BossHand; var seen := {}; var heard := []; var told := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
## The check of one control
func did(id: String, c: bool, t: String) -> void: seen[id] = true; ok(c, "%s: %s" % [id, t])
func lamp(c: Hw) -> String: return "" if not c.lamp.is_valid() else str({true: "on", false: ""}.get(c.lamp.call(), c.lamp.call()))
func lit(c: Hw) -> bool: return lamp(c) != ""
func con(g: String, id: String) -> Hw: var x := d.console.control(g, id); ok(x != null, "there is no %s/%s" % [g, id]); return x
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
	h = d.hand; b.lesson.skip()
	Bus.toast.connect(func(x: String, _k: String) -> void: told.append(x)); d.spoken.connect(func(w: String, x: String, _h: String) -> void: heard.append([w, x])); for i in 4: await tree.process_frame
	await _incidents(); await _people(); await _gates(); await _systems(); await _glass(); await _next(); await _mic(); await _big(); await _power(); await _take()
	var all := 0; for g: String in d.console.groups: for k: String in d.console.groups[g].items: if d.console.groups[g].items[k] is Hw: all += 1; ok(seen.has(g + "/" + k), "%s/%s has no check" % [g, k])
	for k: String in d.controls: if d.controls[k] is Hw or d.controls[k] is HwLamp: all += 1; ok(seen.has(k), "%s has no check" % k)
	print("  %d controls and lamps, %d checks" % [all, seen.size()]); BossMode.stop(); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return fails

func open(kind: String) -> Dictionary: var i: Dictionary = b.incidents.start(kind); ok(not i.is_empty(), "no incident " + kind); return i
func _incidents() -> void:
	var l := []; for k: String in ["breaker_trips", "bridge", "fence", "bags", "debris", "aerial_wet", "cooling"]: if BossKinds.K.has(k) and b.incidents.can(k): var i: Dictionary = b.incidents.start(k); if not i.is_empty(): l.append(i)
	ok(l.size() >= 5, "only %d incidents to try" % l.size()); await tree.process_frame; var pick := con("incidents", "pick"); var was: int = h.incident().id; step(pick); did("incidents/pick", h.incident().id != was, "picks no other incident"); step(pick, -1); ok(h.incident().id == was, "the big knob does not come back")
	# the six keys: each gives exactly the order that stands on its place of the glass
	var tried := {}
	for k: String in BossKinds.K: if b.incidents.list.size() < 14 and b.incidents.can(k): b.incidents.start(k)
	for i: Dictionary in b.incidents.open().duplicate():
		for n in [5, 4, 3, 2, 1, 0]:
			if tried.has(n) or i.state == "closed": continue
			h.take("incident", i.id); var o: Array = h.orders(); if n >= o.size() or not o[n].ok or o[n].id.begins_with("send:") and b.staff.busy(o[n].id.trim_prefix("send:")): continue
			var c := con("incidents", "order%d" % (n + 1)); var one: Dictionary = b.incidents.get_one(i.id); one.level = "worse"; one.waits = "you"; h._kept.clear(); var glow := lamp(c); var f := func() -> String: return var_to_str([one.state, one._orders, one._handed])
			var before: String = f.call(); if OS.get_cmdline_user_args().has("--debug"): print("KEY ", n, " ", o[n].id, " inc ", i.id, " ", before.replace("\n", " ").left(200))
			var worked := mean(c, func() -> bool: return f.call() != before); did("incidents/order%d" % (n + 1), worked, "%s changes nothing (%s)" % [o[n].label, h.said]); ok(glow in ["green", "amber"], "order%d: the lamp is dark while %s can be given" % [n + 1, o[n].label]); tried[n] = true
			if OS.get_cmdline_user_args().has("--debug"): print("   -> ", f.call().replace("\n", " ").left(200), " said ", h.said, " told ", told.slice(-2))
	for n in 6: ok(tried.has(n), "no order was ever on key %d" % (n + 1))
	# nothing on a key: the lamp is dark and it says so
	var keep: Array = b.incidents.list.duplicate(); b.incidents.list.clear(); h._kept.clear(); ok(lamp(con("incidents", "order1")) == "", "order1: lit without an incident"); told.clear(); tap(con("incidents", "order1")); ok(not told.is_empty(), "order1: silent without an incident"); b.incidents.list.append_array(keep)
	var i: Dictionary = open("drain") if b.incidents.can("drain") else b.incidents.open()[-1]; h.take("incident", i.id); i.owner = ""; i.level = "worse"; var send := con("incidents", "send"); ok(lit(send), "send: dark while nobody is on something that gets worse"); mean(send, func() -> bool: return i.owner != "" or not i.tasks.is_empty()); did("incidents/send", i.owner != "" or not i.tasks.is_empty(), "nobody goes: " + h.said); ok(lamp(send) == "", "send: lit while somebody is on it")
	heard.clear(); tap(con("incidents", "call")); did("incidents/call", not heard.is_empty(), "nobody answers")
	var w: Dictionary = b.incidents.open().filter(func(x: Dictionary) -> bool: return not x._left_alone)[0]; h.take("incident", w.id); tap(con("incidents", "wait")); did("incidents/wait", w._left_alone, "it does not wait")
	var all := con("incidents", "all"); tap(all); did("incidents/all", d.channel == "all" and lit(all), "the microphone is open to '%s', lamp '%s'" % [d.channel, lamp(all)]); tap(all); ok(d.channel == "" and lamp(all) == "", "all: stays open")
	# quiet and the lamp Somebody calls
	b.phones._wait.clear(); d._slow = 0.0; ok(d.controls.call_lamp._read.call() in ["off", "", false, null], "call_lamp: lit and nobody calls: %s" % d.controls.call_lamp._read.call()); var c: Dictionary = b.phones.call_in(0); await tree.process_frame; did("call_lamp", d.controls.call_lamp._read.call() not in ["off", "", false, null], "dark while the phone rings")
	var q: Hw = d.controls.quiet; tap(q); did("quiet", d.quiet and lamp(q) == "amber", "quiet %s, lamp '%s'" % [d.quiet, lamp(q)]); ok(b.phones.waiting().size() == 1, "quiet: it hangs up"); tap(q); ok(not d.quiet and lamp(q) == "", "quiet stays"); ok(c.patience >= 40.0, "a call dies after %.0f s" % c.patience); go(39.0); ok(not b.phones.waiting().is_empty(), "a call dies before 40 s"); b.phones._wait.clear()

func _people() -> void:
	var pick := con("people", "pick"); h.card(); var was := h.person; step(pick); did("people/pick", h.person != was, "picks nobody else"); var pg := con("people", "page"); h.people_page = "now"; pg.poll(false); step(pg); did("people/page", h.people_page == "trust", "shows %s" % h.people_page); step(pg, -1)
	var free: Array = b.staff.p.keys().filter(func(x: String) -> bool: return not b.staff.busy(x) and b.staff.p[x].state == "free"); ok(free.size() > 1, "nobody is free"); if free.is_empty(): return
	h.take("person", free[0]); heard.clear(); tap(con("people", "call")); did("people/call", not heard.is_empty() and heard[0][0] == free[0], "%s does not answer" % free[0])
	# (the ones that are open already have used everybody up)
	for i: Dictionary in b.incidents.list.duplicate(): b.incidents.list.erase(i); b.incidents.by_id.erase(i.id)
	for x: String in b.staff.p: if b.staff.p[x].desk == "": b.staff.p[x].task = {}; b.staff.p[x].state = "free"; b.staff.p[x].then = Callable()
	# send: somebody who can, to something that gets worse with nobody on it
	var sent := false; var send := con("people", "send")
	for k: String in BossKinds.K.keys():
		if sent or not BossKinds.K.has(k) or not b.incidents.can(k): continue
		var i: Dictionary = b.incidents.start(k); if i.is_empty(): continue
		i.level = "worse"; var who: Array = b.staff.who_can(i.id).filter(func(x: Dictionary) -> bool: return not b.staff.busy(x.id)); if who.is_empty(): continue
		h.take("incident", i.id); h.take("person", who[0].id); if i.owner != "": continue
		ok(lit(send), "people/send: dark while %s could go" % who[0].id); mean(send, func() -> bool: return b.staff.busy(who[0].id)); did("people/send", b.staff.busy(who[0].id) and (i.owner == who[0].id or i.tasks.any(func(t: Dictionary) -> bool: return t.who == who[0].id)), "%s does not go to %s: %s" % [who[0].id, k, h.said]); ok(lamp(send) == "", "people/send: lit although somebody goes"); sent = true
	if not sent: did("people/send", false, "nothing to send anybody to")
	free = b.staff.p.keys().filter(func(x: String) -> bool: return not b.staff.busy(x) and b.staff.p[x].state == "free"); if free.is_empty(): fails.append("nobody left for a break"); return
	var id: String = free[-1]; h.take("person", id); var br := con("people", "break"); b.staff.p[id].tired = 20.0; h._kept.clear(); ok(lamp(br) == "", "break: lit for somebody who is fresh"); b.staff.p[id].tired = 85.0; h._kept.clear(); ok(lamp(br) == "amber", "break: dark for somebody who is worn out")
	mean(br, func() -> bool: return b.staff.p[id].state != "free"); go(200.0); did("people/break", b.staff.p[id].state == "break" or b.staff.p[id].tired < 80.0, "%s does not rest: %s, %s" % [id, b.staff.p[id].state, h.said]); if b.staff.p[id].state == "break": tap(br); go(1.0); ok(b.staff.p[id].state != "break", "break: it does not end")
	b.staff.p[id].mood = 40.0; b.staff.p[id].bond = 40.0; tap(con("people", "kind")); did("people/kind", b.staff.p[id].mood > 40.0 or b.staff.p[id].bond > 40.0, "a kind word changes nothing: " + h.said)
	var tr := con("people", "trust"); var r: Array = b.staff.p.keys().filter(func(x: String) -> bool: return not b.trust.rights(x).is_empty()); h.take("person", r[0]); b.trust.give_all(r[0], false); h._kept.clear(); ok(lamp(tr) == "", "trust: lit without rights"); tap(tr); did("people/trust", b.trust.rights(r[0]).all(func(x: Dictionary) -> bool: return x.on) and lamp(tr) == "green", "rights %s, lamp '%s'" % [b.trust.rights(r[0]).map(func(x: Dictionary) -> bool: return x.on), lamp(tr)]); tap(tr); ok(lamp(tr) == "", "trust: does not go back")

func _gates() -> void:
	h.planes(); h.visit(); var was := h.plane; ok(h.planes().size() > 1, "%d planes at the gates" % h.planes().size()); step(con("gates", "plane")); did("gates/plane", h.plane != was, "picks no other plane"); var s := h.stand; step(con("gates", "stand")); did("gates/stand", h.stand != s or h.stands().size() == 1, "picks no other stand")
	b.staff.p.tug.task = {}; b.staff.p.tug.state = "free"; b.staff.p.tug.then = Callable()
	h.gates_page = "terminal"; var pg := con("gates", "page"); pg.poll(false); step(pg); did("gates/page", h.gates_page == "cargo", "shows " + h.gates_page); h.gates_page = "terminal"
	# a plane that is still coming gets another stand; one that stands there is towed
	var con_ := con("gates", "confirm"); var made := false; var tow := con("gates", "tow"); var towed := false
	for k: String in h.planes():
		var v: Dictionary = b.gates.visit(k); if v.is_empty(): continue
		h.take("plane", k); h.stand = h._next_of(h.stands(), "", 1); if h.stand == "" or h.stand == v.stand: continue
		var to := h.stand; var from: String = v.stand
		if not made and b.gates.can_use(k, to).get("ok", true) and v.state not in ["here", "ready"]:
			v = b.gates.visit(k); var clash: String = v.clash; ok(lit(con_) == (clash != ""), "confirm: lamp '%s' with clash '%s'" % [lamp(con_), clash]); made = mean(con_, func() -> bool: return b.gates.visit(k).get("stand", from) == to); did("gates/confirm", made, "%s stays at %s: %s" % [k, from, h.said])
		elif not towed and v.state in ["here", "ready"]:
			var n := b.staff.busy("tug"); towed = mean(tow, func() -> bool: return b.staff.busy("tug") and not n or b.gates.visit(k).get("stand", from) == to); if towed: did("gates/tow", true, "")
	if not made: did("gates/confirm", false, "no plane got another stand: " + h.said)
	if not towed: did("gates/tow", false, "no plane was towed: " + h.said)

func _systems() -> void:
	h.system = ""; h.row(); var was := h.system; step(con("systems", "pick")); did("systems/pick", h.system != was, "picks no other"); h.systems_page = "all"; var pg := con("systems", "page"); pg.poll(false); step(pg); did("systems/page", h.systems_page == "power", "shows " + h.systems_page); h.systems_page = "all"
	for k: String in ["start", "stop", "reset", "auto"]:
		var c := con("systems", k); var worked := false; var last := ""
		for id: String in h.systems():
			h.take("system", id); var w: Array = h._way(k); if w.is_empty() or not w[0].ok or b.systems.remote_block(id) != "" or k == "auto" and str(w[0].value) == "AUTO": continue
			var state := func() -> String: var r: Dictionary = b.systems.one(id); return var_to_str([r.state, r.text, r.controls.map(func(x: Dictionary) -> Array: return [x.id, x.value, x.ok]), b.day.entries.size(), b.events.size(), h.camera])
			var before: String = state.call(); worked = mean(c, func() -> bool: return state.call() != before); last = "%s: %s" % [id, h.said]; if worked: if k == "auto": ok(lamp(c) == "green", "auto: %s is on auto and the lamp is '%s'" % [id, lamp(c)])
			if worked: break
		did("systems/" + k, worked, "changes no system (%s)" % last)
	# nothing to do: dark, and it says why
	for id: String in h.systems(): h.take("system", id); if h.way_words("stop") == "": ok(lamp(con("systems", "stop")) == "", "stop: lit for " + id); told.clear(); tap(con("systems", "stop")); ok(not told.is_empty(), "stop: silent for " + id); break

func _glass() -> void:
	var r := con("sky", "range"); var v: int = h.sky.range; step(r) or step(r, -1); did("sky/range", h.sky.range != v, "the range stays")
	for k: String in ["rain", "holding", "fuel"]: var c := con("sky", k); var on: bool = h.sky[k]; tap(c); did("sky/" + k, h.sky[k] != on and c.value == h.sky[k], "stays %s, the switch says %s" % [on, c.value]); tap(c)
	for n in range(1, 7): var c := con("cameras", "picture%d" % n); if h.camera.picture == n: h.camera.picture = n % 6 + 1
	for n in range(1, 7):
		tap(con("cameras", "picture%d" % n)); var shine := range(1, 7).filter(func(x: int) -> bool: return lamp(con("cameras", "picture%d" % x)) != ""); did("cameras/picture%d" % n, h.camera.picture == n and shine == [n], "picture %d, lamps %s" % [h.camera.picture, shine])
	var st: DeskStick = con("cameras", "stick"); var pan: float = h.camera.pan; st.lean(Vector2(1, 0.5)); for i in 12: st._process(0.05)
	did("cameras/stick", absf(h.camera.pan - pan) > 0.5, "the camera does not turn"); var z := con("cameras", "zoom"); var zo: float = h.camera.zoom; step(z) or step(z, -1); did("cameras/zoom", h.camera.zoom != zo, "no zoom"); var fo := con("cameras", "follow"); var f: bool = h.camera.follow; tap(fo); did("cameras/follow", h.camera.follow != f and fo.value == h.camera.follow, "follow stays"); tap(fo)
	var sh := con("airport", "show"); h.airport.show = "teams"; sh.poll(false); step(sh); did("airport/show", h.airport.show == "all", "shows " + str(h.airport.show)); h.airport.show = "teams"; z = con("airport", "zoom"); zo = h.airport.zoom; step(z) or step(z, -1); did("airport/zoom", h.airport.zoom != zo, "no zoom"); h.airport.zoom = 1.0
	var nx := con("airport", "next"); var open_: Array = b.incidents.open().duplicate(); if open_.size() < 2: did("airport/next", false, "nothing open"); return
	for i: Dictionary in open_: i.level = "held"; i.waits = ""
	var a: Dictionary = open_[-1]; a.level = "danger"; a.waits = "you"; h.take("incident", open_[0].id if open_[0].id != a.id else open_[1].id); var glow := lamp(nx); tap(nx); did("airport/next", glow == "amber" and h.incident().id == a.id, "lamp '%s', goes to %s and not to %s" % [glow, h.incident().id, a.id]); ok(lamp(nx) == "", "next: still lit while he looks at it")

func _next() -> void:
	var c := con("next", "hours"); h.hours = 3; c.poll(false); step(c); did("next/hours", h.hours == 6, "%d hours" % h.hours); h.hours = 3
	for m: String in ["chillers", "lifts", "gen1"]: b.upkeep.cond[m] = 9.0
	var was := h.bar.duplicate(); h.bar_now(); was = h.bar.duplicate(); step(con("next", "pick")); did("next/pick", h.bar != was, "picks no other bar"); var t0: float = h.bar_now().t0; var conf := con("next", "confirm"); ok(lamp(conf) == "", "next/confirm: lit before anything was pushed")
	tap(con("next", "later")); tap(con("next", "later")); did("next/later", absf(h.bar_now().t0 - t0 - 1200.0) < 5.0, "moves by %.0f s" % (h.bar_now().t0 - t0)); ok(lit(conf), "next/confirm: dark while a bar waits to be confirmed"); tap(con("next", "earlier")); did("next/earlier", absf(h.bar_now().t0 - t0 - 600.0) < 5.0, "moves to %.0f s" % (h.bar_now().t0 - t0))
	var n := b.upkeep.slots.size(); mean(conf, func() -> bool: return b.upkeep.slots.size() > n); did("next/confirm", b.upkeep.slots.size() == n + 1 and absf(b.upkeep.slots[-1].t0 - t0 - 600.0) < 40.0, "%d jobs instead of %d: %s" % [b.upkeep.slots.size(), n + 1, h.said]); ok(lamp(conf) == "", "next/confirm: lit when all is confirmed")

func _mic() -> void:
	for id: String in ["all", "technicians", "airfield", "fire", "ramp", "snow", "tower"]:
		var c: Hw = d.controls["mic_" + id]; tap(c); var says: Array = h.other().get("list", []); did("mic_" + id, d.channel == id and lamp(c) == "green" and says.size() > 0, "channel '%s', lamp '%s', %d things to say" % [d.channel, lamp(c), says.size()]); heard.clear(); if not says.is_empty(): tap(con("incidents", "order1")); ok(not heard.is_empty() or not told.is_empty(), "mic_%s: nobody answers" % id)
		tap(c); ok(d.channel == "" and lamp(c) == "", "mic_%s: stays open" % id)
	heard.clear(); told.clear(); tap(d.controls.report); did("report", not heard.is_empty(), "nobody reports")
	var v: float = d.volume; step(d.controls.volume) or step(d.controls.volume, -1); did("volume", d.volume != v, "the volume stays")

func _big() -> void:
	for p: String in Sim.closed_runways.keys(): b.runways.open(p, true)
	for q: Array in [["close_n", "lamp_n", "09L/27R"], ["close_s", "lamp_s", "09R/27L"]]:
		var c: Hw = d.controls[q[0]]; var l: HwLamp = d.controls[q[1]]; ok(l._read.call() == false and not c.value, "%s: starts closed" % q[0]); mean(c, func() -> bool: return Sim.closed_runways.has(q[2])); did(q[0], Sim.closed_runways.has(q[2]), "the runway stays open: " + h.said); did(q[1], l._read.call() == true, "dark while it is closed"); c.poll(false); mean(c, func() -> bool: return not Sim.closed_runways.has(q[2])); ok(not Sim.closed_runways.has(q[2]) and l._read.call() == false, "%s: does not open again" % q[0])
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

## Take over: there with one key, back by standing up or with the same key; held down he stays at the desk
func _take() -> void:
	var p := Game.player; var t := Game.tower; p.go_to_position(&"BOSS"); await frames(110); p.sit(t.chairs[&"BOSS"]); await frames(60); ok(p.seated == t.chairs[&"BOSS"], "he does not sit at the desk")
	var c := con("people", "take"); var who: String = b.staff.seat.get("TWR", ""); h.take("person", who); var case_: int = h.incident().get("id", 0); h.take("incident", case_); ok(lamp(c) == "", "take: lit before"); p.yaw = 0.3; p.pitch = -0.2; tap(c); await frames(200)
	did("people/take", "TWR" in b.holding and p.seated == t.chairs[&"TWR"] and Game.is_player(&"TWR") and lamp(c) == "white", "holding %s, sits at %s, lamp '%s'" % [b.holding, p.seated.name if p.seated != null else "nothing", lamp(c)])
	for i in 12: BossTakeover.tick(0.3)
	p.stand_up(); await frames(4); if OS.get_cmdline_user_args().has("--debug"): print("up ", p.seated, " ", BossTakeover.place, " ", BossMode.brain.holding)
	BossTakeover.tick(0.3); if OS.get_cmdline_user_args().has("--debug"): print("tick ", p.seated, " ", BossTakeover.place, " ", BossMode.brain.holding)
	await frames(200); if OS.get_cmdline_user_args().has("--debug"): print("later ", p.seated, " ", BossTakeover.place, " ", BossMode.brain.holding, " ", p.global_position, " ", p._gliding)
	ok(p.seated == t.chairs[&"BOSS"], "take: standing up does not bring him back, he sits at %s" % (p.seated.name if p.seated != null else "nothing")); ok(not "TWR" in b.holding and not Game.is_player(&"TWR"), "take: the desk was not given back: %s" % [b.holding]); ok(absf(p.yaw - 0.3) < 0.02 and h.incident().get("id", 0) == case_, "take: he lost his place: %.2f, incident %s" % [p.yaw, h.incident().get("id", 0)])
	h.take("person", b.staff.seat.get("APP", "")); c.long_press.emit(); await frames(60); ok("APP" in b.holding and p.seated == t.chairs[&"BOSS"], "take held down: %s, sits at %s" % [b.holding, p.seated.name if p.seated != null else "nothing"]); tap(c); await frames(30); ok(not "APP" in b.holding, "take: APP is not given back")
