extends RefCounted
## The rescue helicopter, the coastguard, the student and the beam checker, each through a whole visit; and every kind of phone call with yes and with no.
## --only=heli,student,checker,calls
const P := Aircraft.Phase
var fails: Array = []
var s: AirportSystems
var say_yes := true
var watch := false

static func arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.get_slice("=", 1)
	return d
func ok(c: bool, text: String) -> void: if not c: fails.append(text)
func shift(desks: Array, more := {}) -> Life:
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "PLAYER" if String(p) in desks else "AI"
	var c := {"seed": 11, "hour": 9.0, "weather": "fair", "traffic": 0.4, "minutes": 90.0, "flow": "WEST", "events": false, "dynamic_weather": false, "staffing": staff, "living": true, "title": "Test"}; c.merge(more, true)
	Game.start_shift(c); Sim.set_process(false); var l := Life.it; l.director.close(); l.parts.erase(l.director); return l

## Lets the shift run with a colleague at the player's desk.
func go(seconds: float, until := Callable()) -> bool:
	var end: float = Sim.time + seconds; var next := Sim.time
	while Sim.time < end and not Sim.crashed:
		Sim.step(0.1); s.advance(0.1)
		if until.is_valid() and until.call(): return true
		if Sim.time < next: continue
		next = Sim.time + 1.0
		for p in Airport.POSITIONS:
			if not Game.is_player(p) or Radio.busy(p) or Radio.queue_len(p) > 0: continue
			var act: Dictionary = Sim.ai.think(p); if not act.is_empty(): Sim.ai._send(p, act)
		for q in s.questions.duplicate(): if Sim.time - q.t > 6.0 and say_yes: s.answer(q.id, true)
	return false

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var only := arg("only", "heli,student,checker,calls").split(",")
	s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false)
	var heard := func(m: Dictionary): if watch and (m.get("callsign", "") in ["Rescue 2", "Coastguard 7", "CHECK1"] or Life.it != null and Life.it.others.student != null and m.get("callsign", "") == Life.it.others.student.callsign): print("   %5d %-6s %s" % [Sim.time, m.from, m.text])
	Bus.radio_message.connect(heard); watch = arg("watch", "1") == "1"
	if "heli" in only: helis()
	if "student" in only: student()
	if "checker" in only: checker()
	if "calls" in only: calls()
	Bus.radio_message.disconnect(heard); Game.state = Game.State.MENU; Sim.running = false; s.free(); Radio.stop_all(); return fails

func helis() -> void:
	var life := shift(["TWR"]); say_yes = true; go(60.0); var o := life.others
	ok(o.start_heli("rescue"), "the rescue helicopter does not come"); ok(not o.start_heli("coast"), "two helicopters at once"); ok(not s.questions.is_empty(), "nobody asks"); print("  ", s.questions[-1].text, " / ", s.questions[-1].note)
	ok(go(1500.0, func(): return not o.heli.is_empty() and o.heli.leg == 1 and o.heli.state == "done"), "it does not come home: %s" % [o.heli]); if not o.heli.is_empty(): ok(o.heli.pos.distance_to(HeliView.PAD) < 2.0, "it lands beside the pad: %s" % o.heli.pos)
	go(120.0); ok(o.heli.is_empty(), "it stays for ever")
	say_yes = false; ok(o.start_heli("coast"), "the coastguard does not come"); var cost := [0]; var on_score := func(e: Dictionary): if "no answer" in e.text: cost[0] = e.points
	Bus.score_event.connect(on_score); go(600.0); Bus.score_event.disconnect(on_score); ok(o.heli.is_empty(), "it waits for ever when nobody answers"); ok(cost[0] < 0, "ignoring it costs nothing"); say_yes = true
	ok(o.start_heli("coast") and go(400.0, func(): return o.heli.is_empty()), "the coastguard never gets across")
	# let through at the wrong moment
	o.start_heli("coast"); var a := Aircraft.new(); a.callsign = "TST1"; a.id = 4000; a.type = "A320"; a.gs = 140.0; a.phase = P.CLIMB; a.pos = o.heli.pos + Vector3(300, 40, 0); Sim.aircraft.append(a); var before := o.close_calls; o._near(); Sim.aircraft.erase(a); ok(o.close_calls == before + 1, "nobody notices how close that was")
	print("  helicopters: ", o.report())

func _watch_student(top: Array, a: Aircraft, o: Others) -> bool:
	if Sim.crashed and top[2] == 0.0:
		top[2] = 1.0; print("    CRASH at %d, student at %s %s: " % [Sim.time, a.pos, P.keys()[a.phase]], Sim.alerts.values().map(func(x): return x.get("text", "")))
		for b in Sim.aircraft:
			if Units.dist_h(a.pos, b.pos) < 4000.0 or b.phase == P.CRASHED: print("       %s %s at %s, %d kt, with %s" % [b.callsign, P.keys()[b.phase], b.pos, b.gs, b.controller])
	if not a.on_ground: top[0] = maxf(top[0], a.alt())
	if watch and Sim.time > top[1]: top[1] = Sim.time + 30.0; var l := Airport.rwy_local(a.assigned_runway, a.pos); print("      %5d %-9s along %5.1f side %5.1f nm, %4d ft %3d kt heading %3d, %s" % [Sim.time, o._circ.leg, l.x / Units.M_PER_NM, l.y / Units.M_PER_NM, a.alt(), a.gs, a.heading, P.keys()[a.phase]])
	return o.student == null
func student() -> void:
	for flow in ["WEST", "EAST"]:
		var life := shift(["TWR"], {"flow": flow}); go(60.0); var o := life.others; ok(o.start_student(), "no student"); var a := o.student; var top := [0.0, 0.0, 0.0]; var t0: float = Sim.time; if a == null: continue
		var done := go(3600.0, _watch_student.bind(top, a, o))
		print("  student %s: %d laps in %.0f minutes, highest %d ft, %s at %s" % [flow, o.flown.laps, (Sim.time - t0) / 60.0, top[0], P.keys()[a.phase], a.controller])
		ok(done, "%s: the student is never finished: %s %s" % [flow, o._circ, a.phase]); ok(o.flown.laps >= 3, "%s: only %d circuits" % [flow, o.flown.laps]); ok(a.on_ground and a.phase != P.CRASHED, "%s: not on the ground" % flow); ok(not Sim.crashed, "%s: a crash" % flow)
		ok(go(1200.0, func(): return a.phase == P.ARRIVED), "%s: the student does not find the way to the stand (%s, %s at %s, %s)" % [flow, P.keys()[a.phase], a.request, a.controller, a.taxi_nodes]); print("    losses ", Sim.separation.losses.map(func(l): return l.text))

func checker() -> void:
	var life := shift(["TWR"]); var o := life.others; ok(o.start_checker(), "no checker"); var here := go(300.0, func(): return o.checker != null); ok(here, "it never appears"); var a := o.checker; if a == null: return
	var t0: float = Sim.time; var done := go(4200.0, func(): return o.checker == null); ok(done and a.on_ground, "it does not land"); ok(o.flown.passes == 2, "%d low passes instead of 2" % o.flown.passes); print("  checker: %d passes in %.0f minutes" % [o.flown.passes, (Sim.time - t0) / 60.0])

func calls() -> void:
	var seen := {}; watch = false; say_yes = false
	for desk in Calls.KINDS:
		for round in 2:
			var life := shift([String(desk)], {"seed": 30 + round, "traffic": 0.7}); var end: float = 1500.0
			while Sim.time < end:
				go(10.0)
				for k in Calls.KINDS[desk]:
					var key := "%s %s" % [k, "yes" if round == 0 else "no"]; if seen.has(key) or not life.calls.open.is_empty(): continue
					var c: Dictionary = life.calls.call("_" + k, desk); if c.is_empty(): continue
					var id := life.calls.ring(k, c); ok(life.calls.open.has(id) and not s.questions.is_empty(), "%s: no card" % key); var q: Dictionary = s.questions[-1]; seen[key] = true
					if round == 0: print("  %s: %s / %s / + %s / - %s" % [k, q.text, q.note, q.yes, q.no]); ok(q.text.length() < 110 and q.note.length() < 120, "%s: long text" % k)
					var h := Hotline.main(); ok(h != null and h.anybody_rings(), "%s: the phone does not ring" % k)
					if h != null and round == 0: h.lift(); ok(h.answers.size() == 2, "%s: %d answers on the phone" % [k, h.answers.size()]); h.answer(0); ok(h.said != "", "%s: no reply" % k); h.hang_up()
					else: s.answer(q.id, false)
					ok(life.calls.open.is_empty() and s.questions.filter(func(x): return x.id == q.id).is_empty(), "%s: still open" % key); if h != null: ok(not h.anybody_rings(), "%s: still ringing" % key)
	for desk in Calls.KINDS: for k in Calls.KINDS[desk]: for w in ["yes", "no"]: ok(seen.has("%s %s" % [k, w]), "never: %s %s" % [k, w])
	var l := shift(["GND"]); go(5.0); l.calls._promise("PUSHBACK", 60.0, "kept", "broken"); var p: int = Sim.scoring.points; go(62.0); l.calls.second(); ok(l.calls.promises.is_empty(), "a promise never ends")
	l.calls.ring("x", {"who": "Center", "line": "center", "say": "a", "ask": "b", "note": "", "yes_text": "y", "no_text": "n", "yes": Callable()}); go(90.0); ok(l.calls.open.is_empty() and l.calls.missed == 1, "an unanswered call stays")
