extends RefCounted
## The Gates screen and the airlines on the telephone (boss/panels/gates.gd, boss/airline_calls.gd): every call names a flight that is here or on its way and still has that trouble, a yes changes
## the airport, a promise stands in the book until it is kept or broken, the screen turns to the flight and comes back afterwards, no word is lost with none, one or three planes that wait for a place.
##   --talk   prints what is said     --only=calls,screen,waiting,promise,requests
const Rig := preload("res://tests/boss_rig_test.gd")
const P := Aircraft.Phase
var fails: Array = []; var tree: SceneTree; var rig: RefCounted; var b: BossBrain; var h: BossHand; var x: BossPanel; var talk := false; var said: Array = []
func ok(c: bool, t: String) -> void: if not c and not fails.has(t): fails.append(t)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var only := ""
	for s: String in OS.get_cmdline_user_args(): if s == "--talk": talk = true
	for s: String in OS.get_cmdline_user_args(): if s.begins_with("--only="): only = s.get_slice("=", 1)
	BossPanel.lost = func(_p: Control, full: String, left: String) -> void: ok(false, "loses words: “%s” is only “%s”" % [full, left])
	for t: Array in [["calls", _calls], ["screen", _screen], ["promise", _promise], ["waiting", _waiting], ["requests", _requests]]: if only == "" or t[0] in only.split(","): var t0 := Time.get_ticks_msec(); await t[1].call(); print("  (%d s) %s" % [(Time.get_ticks_msec() - t0) / 1000, t[0]])
	BossPanel.lost = Callable(); return fails
func begin(over := {}) -> void:
	rig = Rig.new(); b = await rig.start({"boss_bot": "nothing"}.merged(over, true)); b.director._next = 1e12; b.director._large = 1e12; b.director.left = 1e12; b.director._story = 1e12; b.incidents._soon.clear(); b.phones._next = 1e12; said.clear()
	b.line.connect(func(who: String, t: String, _how: String) -> void: said.append([who, t]); if talk: print("     %s %s: %s" % [b.clock(b.time), who, t]))
func end() -> void: BossMode.brain = null; if x != null: x.queue_free(); x = null
func stop() -> void: end(); rig.stop(); b = null
func glass() -> void:
	BossMode.brain = b; x = PanelScreen.make_content("boss_gates") as BossPanel; x.size = Vector2(PanelRegistry.P["boss_gates"].res); tree.root.add_child(x); h = x.hand; h.forget(); h.gates_page = "terminal"; await draw()
func draw() -> void: h._kept.clear(); x.tick(0.3); x.queue_redraw(); await tree.process_frame; await tree.process_frame
func find(t: String) -> Array:
	for q: Array in x.shown: if str(q[0]).begins_with(t): return q
	return []
func push(t: String) -> bool:
	await draw(); var q := find(t); if q.is_empty() or not q[2]: return false
	(q[1] as Callable).call(); await draw(); q = find("Yes, do it") if h._asks.key != "" else []; if not q.is_empty(): (q[1] as Callable).call(); await draw()
	return true
func texts() -> String: return " | ".join(x.shown.map(func(q: Array) -> String: return str(q[0]) + ("" if q[2] else " (not now)")))
## A case of this kind now, or a little later. The plane may ring only once, so every call is another flight
func call_(kind: String, most := 5400.0) -> Dictionary:
	var t := b.time + most
	while b.time < t:
		var c := b.phones.air.ring(kind); if not c.is_empty(): return c
		rig.go(30.0)
	return {}

## Every call names a flight that is here, and the reason is true
func _calls() -> void:
	var n := {"gate": 0, "wait": 0, "fuel": 0}; var whys := {}
	for sd: int in [7, 11]:
		await begin({"seed": sd}); rig.go(240.0)
		for k in 12:
			for kind: String in n:
				var had: bool = b.phones.air.has_case(kind); var c := b.phones.air.ring(kind); ok(had == not c.is_empty(), "%s: a case but no call, or the other way round" % kind); if c.is_empty(): continue
				n[kind] += 1; var r: Dictionary = c.ref; var v := b.phones.air.plane(r); var a := Sim.find(r.cs); ok(a != null and not v.is_empty(), "%s: %s is not here" % [kind, r.cs]); ok(r.cs in c.text and r.cs in c.about and BossAirlines.spot(r.stand) in c.text, "the call does not name %s and its gate: %s" % [r.cs, c.text]); ok(a.airline == r.code and c.name.begins_with(BossAirlines.brand(r.code)), "%s speaks for %s" % [c.name, r.cs]); ok(b.phones.air.still(r), "%s: over before it rings" % c.text)
				if talk: print("  %s  %s: %s   %s" % [b.clock(b.time), c.name, c.text, c.opts.map(func(o: Array) -> Array: return [o[1], o[2]])])
				var view := b.phones.air.view(b.phones.waiting()[-1]); ok(not view.is_empty() and r.cs in view.is, "the screens cannot show it: %s" % c.text); if talk: print("      %s %s" % [view.get("is", ""), view.get("want", "")])
				match kind:
					"gate": whys[r.why] = 1; ok(a.is_arrival and a.phase != P.ARRIVED, "%s is parked" % r.cs); ok(not b.phones.air.fits(r).is_empty(), "no gate for %s, and it asks" % r.cs)
					"wait": var i := Sim.find(r.cs2); ok(i != null and i.airline == a.airline and r.cs2 in c.text, "%s: nobody comes with %s" % [r.cs, r.cs2]); ok(str(r.n) in c.text and r.n < i.pax, "%d people of %d" % [r.n, i.pax]); ok(a.phase == P.PARKED, "%s cannot wait any more" % r.cs)
					"fuel": ok(b.ramp.turn_of(r.key).jobs.fuel.state == "waits", "%s has fuel" % r.cs)
				b.phones._wait.clear()
			rig.go(150.0)
		stop()
	print("  calls %s, gates because %s" % [n, whys.keys()]); for k: String in n: ok(n[k] > 0, "nobody ever rings for: " + k)
	# nothing is free: nobody asks for a gate. One rings, and its plane is parked meanwhile: the call goes away
	await begin(); rig.go(900.0); var shut: Array = Airport.stands.keys().filter(func(s: String) -> bool: return Airport.stands[s].kind == "gate"); for s: String in shut: b.w.close_stand(s, "Test")
	b.gates.refresh(); ok(b.phones.air.ring("gate").is_empty(), "a call for a gate, and all are closed"); for s: String in shut: b.w.close_stand(s, "")
	var c := call_("gate"); ok(not c.is_empty(), "nobody rings for a gate"); if not c.is_empty(): b.gates.move(c.ref.key, b.phones.air.fits(c.ref)[0], true); rig.go(3.0); ok(b.phones.waiting().is_empty(), "it still rings, and the plane has its gate")
	stop()

## The screen turns to the plane, the answers do what they say, and it goes back
func _screen() -> void:
	await begin(); rig.go(600.0); await glass(); h.gates_page = "cargo"; h.plane = ""; h.stand = ""; await draw(); var at := [h.gates_page, h.plane]
	# a gate for them
	var c := call_("gate"); if c.is_empty(): ok(false, "nobody rings for a gate"); stop(); return
	await draw(); ok(not find("Answer").is_empty(), "one cannot answer here: " + texts()); ok(h.gates_page == at[0], "it turns before he has answered"); b.phones.pick_up(c.id); at = [h.gates_page, h.plane]; await draw()
	ok(h.plane == c.ref.key and h.gates_page == "terminal", "the screen does not turn to %s: %s %s" % [c.ref.cs, h.gates_page, h.plane]); ok(h.stand == "", "a gate is chosen for him"); ok(not find("Give them a gate").is_empty() and not find("Give them a gate")[2], "gives a gate that nobody has chosen: " + texts()); ok(find("Yes").size() > 0 and find("No").size() > 0, "yes or no is missing: " + texts())
	var l := b.phones.air.fits(c.ref); var to: String = l[l.size() / 2]; h.take("stand", to); var trust: float = b.phones.trust.airlines; said.clear(); ok(await push("Give them gate " + to), "no button for gate %s: %s" % [to, texts()])
	ok(b.gates.visit(c.ref.key).stand == to, "%s is not at gate %s" % [c.ref.cs, to]); ok(b.decisions.is_empty(), "the call is still open"); ok(said.any(func(q: Array) -> bool: return q[0] == "airline" and c.ref.cs in q[1] and "Thank" in q[1]), "nobody says thank you for %s: %s" % [c.ref.cs, said]); ok(b.phones.trust.airlines > trust, "they think no better of him")
	ok([h.gates_page, h.plane] == at, "does not come back to %s: %s %s" % [at, h.gates_page, h.plane]); ok(x.urgent().text.begins_with(BossAirlines.brand(c.ref.code)), "their thanks are not on the screen: " + x.urgent().text); rig.go(20.0); ok(not x.urgent().text.begins_with(BossAirlines.brand(c.ref.code) + ", "), "their thanks stay for ever")
	# no
	c = call_("gate"); if not c.is_empty(): b.phones.pick_up(c.id); await draw(); var was: String = b.gates.visit(c.ref.key).stand; said.clear(); ok(await push("No, "), "no is no answer: " + texts()); ok(b.gates.visit(c.ref.key).stand == was and b.decisions.is_empty(), "a no moves the plane"); ok(said.any(func(q: Array) -> bool: return q[0] == "airline"), "nothing is said to a no")
	# wait
	c = call_("wait"); if not c.is_empty():
		b.phones.pick_up(c.id); await draw(); var a := Sim.find(c.ref.cs); var goes: float = a.sched_time; ok(h.plane == c.ref.key, "the screen does not turn to the plane that has to wait"); ok(await push("Yes, it waits"), "it cannot wait: " + texts()); ok(absf(a.sched_time - goes - c.ref.min * 60.0) < 40.0, "it waits %d s and not %d min" % [a.sched_time - goes, c.ref.min]); ok(not b.book.words("cs:" + c.ref.cs, "open").is_empty(), "the promise is not in the book")
		said.clear(); rig.go(c.ref.min * 60.0 + a.sched_time - Sim.time + 60.0); ok(b.phones.air.open.is_empty() and said.any(func(q: Array) -> bool: return q[0] == "airline" and c.ref.cs in q[1]), "nobody tells how it went with %s: %s" % [c.ref.cs, said])
	# fuel
	c = call_("fuel"); if not c.is_empty(): b.phones.pick_up(c.id); await draw(); ok(await push("Yes, the next truck"), "no fuel: " + texts()); ok(b.ramp.turn_of(c.ref.key).get("first", false), "%s is not served first" % c.ref.cs)
	stop()

func _promise() -> void:
	await begin({"seed": 11}); rig.go(300.0); await glass()
	for keep: bool in [true, false]:
		var c := call_("gate"); if c.is_empty(): ok(false, "nobody rings for a gate"); break
		b.phones.pick_up(c.id); await draw(); said.clear(); ok(await push("Yes, by "), "no promise: " + texts()); ok(b.gates.visit(c.ref.key).stand == c.ref.stand, "a promise moves the plane"); var w: Array = b.book.words("cs:" + c.ref.cs, "open"); ok(w.size() == 1 and w[0].due > b.time, "the promise is not in the book: %s" % [w]); ok(b.phones.air.open.size() == 1, "nobody remembers the promise")
		var saved: Dictionary = b.phones.air.save(); b.phones.air.lay(JSON.parse_string(JSON.stringify(saved))); ok(b.phones.air.open.size() == 1 and not b.phones.air.plane(b.phones.air.open[0]).is_empty(), "the promise is lost when the evening is put away"); rig.go(20.0); await draw(); ok(c.ref.cs in str(x.urgent().text) or x.urgent().bad, "the screen forgets the promise: " + x.urgent().text)
		var trust: float = b.phones.trust.airlines; if keep: b.gates.move(c.ref.key, b.phones.air.fits(c.ref)[0], true); rig.go(3.0)
		else: rig.until(func() -> bool: return b.phones.air.open.is_empty(), 3600.0)
		ok(b.phones.air.open.is_empty() and b.book.one(w[0].id).state == ("kept" if keep else "broken"), "the promise is %s" % b.book.one(w[0].id).state); ok(b.phones.trust.airlines > trust if keep else b.phones.trust.airlines < trust, "they think the same of him as before")
	stop()

## None, one and three planes that wait for a place, a closed gate, lightning: every page is drawn whole, the sentence is about the first of them, and there are never more than three things to do
func _waiting() -> void:
	await begin(); rig.go(300.0); await glass(); var wide := false
	for n: int in [0, 1, 3, 1]:
		x.size = Vector2(PanelRegistry.P["boss_gates"].res) * Vector2(1.0 if not wide else 1.15, 1.0); wide = n == 3      # the last time on a wider glass
		var on: Array = b.gates._visits.filter(func(v: Dictionary) -> bool: return v.kind == "departure" and v.state == "here" and Airport.stands[v.stand].kind == "gate"); var l: Array = Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.is_arrival and a.phase != P.ARRIVED and a.stand != "" and a.airline != "")
		for a: Aircraft in l: a.on_ground = false; a.phase = P.ARRIVAL; if a.stand in on.map(func(v: Dictionary) -> String: return v.stand): a.stand = "20"
		if l.size() < n or on.size() < n: ok(false, "only %d planes come, %d stand" % [l.size(), on.size()]); break
		for k in n: l[k].on_ground = true; l[k].phase = P.TAXI_IN; l[k].stand = on[k].stand
		b.gates.refresh(); b.phones.air.last = {}; ok(b.clerk.gate_queue().size() == n, "%d wait and not %d" % [b.clerk.gate_queue().size(), n])
		for page: String in ["terminal", "cargo", "remote"]:
			h.gates_page = page; h.plane = ""; h.stand = ""; await draw(); var u: Dictionary = x.urgent(); ok(n == 0 or u.bad and l.slice(0, n).any(func(a: Aircraft) -> bool: return u.text.begins_with(a.callsign)), "%d wait, and it says: %s" % [n, u.text]); ok(x._all.at.is_empty() or absf(x._all.at.values()[0].size.x - x.size.x) < 1.0, "the table does not use the width of the glass"); if talk and page == "terminal": print("  %d wait: %s" % [n, u.text])
			for key: String in h.planes():
				h.take("plane", key); await draw(); var o: Array = x._orders(h.visit()); ok(o.size() <= 3, "%d things to do with %s" % [o.size(), key])
				if h.plane != key: continue
				x._find = key; await draw(); ok(not find("Leave it at").is_empty() or h.visit().is_empty(), "no list of places for %s: %s" % [key, texts()]); x._find = ""
		if n == 1: var c := b.phones.air.ring("gate"); ok(not c.is_empty(), "a plane waits outside its gate, and nobody rings")
		if n == 1: b.phones._wait.clear()
	b.w.close_stand("9", "Fire under a wing"); Sim.wx.thunder = true; b.ramp._stopped = true; b.gates.refresh(); h.gates_page = "terminal"; await draw(); stop()

## The requests of boss/requests.gd that are about a plane: the screen shows them in the same way, turns to the plane and comes back, and a place that is given is an answer
func _requests() -> void:
	await begin({"seed": 7, "hour": 16.5}); rig.go(240.0); var q := BossRequests.new(b); b.phones.requests = q; b.w.tr.invite({"type": "B763", "airline": "VTX", "cargo": true}, 60.0); await glass(); var seen := []; var given := []; var t := b.time + 1500.0
	while b.time < t and seen.size() < 5:
		rig.go(20.0)
		for k: String in ["connect", "hours", "fuel", "horses", "outside"]:
			if k in seen: continue
			var r := q.call_in(k); if r.is_empty(): continue
			seen.append(k); h.gates_page = "terminal"; h.plane = ""; h.stand = ""; await draw(); var at := h.gates_page; var ring := b.phones.air.ringing(); ok(not ring.is_empty() and ring.ref.cs == r.ref.cs, "%s rings, and the screen does not show it" % k)
			ok(b.phones.pick_up(r.id).ok, "%s cannot be answered" % k); await draw(); var on := b.phones.air.on_line(); ok(not on.is_empty() and h.plane == on.plane.key and str(r.ref.cs) in on.is, "%s: the screen does not turn to %s" % [k, r.ref.cs]); if on.is_empty(): continue
			if talk: print("  %s, %s: %s %s   %s" % [k, on.name, on.is, on.want, texts()])
			var l := b.phones.air.fits(on.ref) if on.ref.want == "gate" else []
			if not l.is_empty(): h.take("stand", l[0]); await draw(); ok(await push("Give them " + BossAirlines.spot(l[0])), "%s: cannot be given %s: %s" % [k, l[0], texts()]); ok(b.gates.visit(on.plane.key).stand == l[0], "%s is not at %s" % [r.ref.cs, l[0]]); given.append(k)
			else: ok(await push(str(b.decisions[-1].options.filter(func(o: Dictionary) -> bool: return o.id == "no")[0].label).trim_suffix(".")), "%s: one cannot say no: %s" % [k, texts()])
			ok(not b.decisions.any(func(d: Dictionary) -> bool: return int(d.call) == int(r.id)), "%s: the question stays" % k); await draw(); ok(h.gates_page == at, "%s: the screen does not come back" % k); b.decisions.clear()
	print("  requests on the screen: %s, a place given: %s" % [seen, given]); ok(seen.size() >= 3, "only these rang: %s" % [seen]); b.phones.requests = null; q.release(); stop()
