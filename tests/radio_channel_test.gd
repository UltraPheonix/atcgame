extends RefCounted
## Radio behaviour with simulated time only: queueing, readbacks, refusals, wrong readbacks, impatient pilots, lost calls.
const Ph := preload("res://tests/radio_phraseology_test.gd")
var f := []
var done := []          ## [callsign, cmd] carried out
var refuse := {}        ## command type -> reason
var msgs := []
var t := 0.0

func ok(c: bool, what: String) -> void:
	if not c: f.append(what)

func run_for(s: float) -> void:
	var n := roundi(s / 0.1)
	for i in n: t += 0.1; Sim.time = t; Radio.step(0.1); _watch()

func _watch() -> void:
	for p in Radio.channels:
		var c = Radio.channels[p]
		if not c.cur.is_empty() and not c.reply.is_empty(): f.append("reply pending while someone speaks on " + p)

func until(cond: Callable, limit := 90.0) -> bool:
	var s := 0.0
	while s < limit:
		if cond.call(): return true
		run_for(0.1); s += 0.1
	return cond.call()

func exec(ac: Aircraft, cmd: Dictionary) -> Variant:
	if refuse.has(cmd.t): return {"ok": false, "reason": refuse[cmd.t]}
	done.append([ac.callsign, cmd])
	match String(cmd.t):
		"CONTACT": ac.controller = cmd.pos; ac.request = &""
		"PUSHBACK", "TAXI", "LAND": ac.request = &""
	return {"ok": true, "reason": ""}

func fresh(player := true, seed_ := 5) -> void:
	Game.config = {"seed": seed_, "tutorial": ""}; Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER" if player else "AI", &"APP": "PLAYER" if player else "AI"}
	Sim.aircraft.clear(); t = 0.0; Sim.time = 0.0; Radio.stop_all(); done.clear(); refuse.clear(); msgs.clear()
	Radio.error_rate = 0.0; Settings.data["game/readback_errors"] = false

func plane(id: int, num: String, ctl: StringName, o := {}) -> Aircraft:
	var a := Ph.craft({"id": id, "callsign": "MBA" + num, "flight_no": num, "spoken_callsign": "Meridian " + num, "controller": ctl, "voice": id})
	for k in o: a.set(k, o[k])
	Sim.aircraft.append(a)
	return a

func from_pilot() -> Array: return msgs.filter(func(m): return m.from == "PILOT")

func run() -> Array:
	Sim.running = false; Game.state = Game.State.SHIFT
	var keep_exec: Callable = Radio.execute; Radio.execute = exec
	var on_msg := func(m): msgs.append(m)
	Bus.radio_message.connect(on_msg)
	var open := {}; var overlap := [0]
	var st := func(m): open[m.pos] = open.get(m.pos, 0) + 1; if open[m.pos] > 1: overlap[0] += 1
	var en := func(m): open[m.pos] -= 1
	Bus.transmission_started.connect(st); Bus.transmission_ended.connect(en)
	var had_errors: bool = Settings.get_v("game/readback_errors")

	# --- instruction, execution after the pilot has heard it, readback
	fresh()
	var a := plane(1, "214", &"TWR")
	var words := Radio.preview(&"TWR", a, [{"t": "LAND", "runway": "27R"}])
	Radio.transmit(&"TWR", a, [{"t": "LAND", "runway": "27R"}])
	run_for(0.2); ok(Radio.busy(&"TWR"), "busy while speaking"); ok(done.is_empty(), "executed before it was said")
	ok(msgs.size() == 1 and msgs[0].text == words and msgs[0].player and msgs[0].from == "ATC", "transmission differs from preview: %s / %s" % [words, msgs])
	ok(until(func(): return done.size() == 1), "never executed"); ok(t > Radio.air_time(msgs[0].spoken) + 0.15, "pilot reacted instantly (%.1f s)" % t)
	ok(msgs.size() == 2 and msgs[1].kind == "READBACK" and msgs[1].from == "PILOT" and not msgs[1].player and msgs[1].text.contains("27R"), "readback: %s" % [msgs.map(func(m): return m.text)])
	until(func(): return not Radio.busy(&"TWR")); ok(not Radio.busy(&"TWR") and Radio.log.size() == 2, "channel did not clear")
	for k in ["time", "pos", "freq", "from", "callsign", "ac_id", "text", "spoken", "dur", "kind", "player", "error"]: ok(msgs[0].has(k), "message lacks " + k)
	ok(Radio.preview(&"TWR", a, [{"t": "WIND"}]).begins_with("Meridian 214, wind"), "facility name repeated on the second call: " + Radio.preview(&"TWR", a, [{"t": "WIND"}]))

	# --- several commands: carried out in order; refused ones come back as "unable"
	fresh(); a = plane(1, "214", &"APP", {"is_arrival": true, "on_ground": false, "pos": Vector3(20000, 2000, 0)})
	refuse = {"APPROACH": "Too high for the glideslope"}
	Radio.transmit(&"APP", a, [{"t": "APPROACH", "runway": "27R", "kind": "ILS"}, {"t": "HEADING", "hdg": 240, "turn": "L"}, {"t": "ALTITUDE", "ft": 3000}])
	until(func(): return msgs.size() == 2)
	ok(done.map(func(d): return d[1].t) == ["HEADING", "ALTITUDE"], "order %s" % [done]); ok(msgs.size() == 2 and msgs[1].kind == "UNABLE" and msgs[1].text.contains("unable") and msgs[1].text.contains("too high"), "unable: %s" % [msgs[-1].text])

	# --- queue: one speaker at a time, urgent calls first, no duplicates
	fresh(); var l := []
	for i in 6: l.append(plane(10 + i, str(301 + i), &"TWR", {"request": &"TAKEOFF", "phase": Aircraft.Phase.HOLD_SHORT}))
	for x in l: Radio.pilot_call(x, &"TAKEOFF"); Radio.pilot_call(x, &"TAKEOFF")
	ok(Radio.queue_len(&"TWR") == 6, "duplicate calls queued: %d" % Radio.queue_len(&"TWR"))
	run_for(3.0); Radio.pilot_call(l[5], &"GOING_AROUND")
	run_for(60.0); var p := from_pilot(); ok(p.size() >= 6 and p[1].kind == "GOING_AROUND", "urgent call did not jump the queue: %s" % [p.map(func(m): return m.kind)])

	# --- a request that was dealt with is not called in; ignored pilots call again, more pointedly
	fresh(); a = plane(1, "214", &"GND", {"request": &"PUSH"}); Radio.pilot_call(a, &"PUSH"); a.request = &""
	run_for(10.0); ok(msgs.is_empty(), "stale call went out")
	fresh(); a = plane(1, "214", &"GND"); a.request = &"PUSH"; Radio.pilot_call(a, &"PUSH"); run_for(230.0)
	p = from_pilot(); ok(p.size() >= 4 and p.size() <= 7, "repeats in 230 s: %d" % p.size())
	for i in range(1, p.size()):
		var gap: float = p[i].time - p[i - 1].time - p[i - 1].dur
		if i <= 4 and (gap < 29.0 or gap > 50.0): f.append("repeat after %.0f s" % gap)
	if p.size() >= 4: print("  ", p.map(func(m): return "%d: %s" % [m.time, m.text])); ok(p[3].text.contains("minutes"), "third reminder is not pointed: " + p[3].text)
	var n := p.size(); Radio.transmit(&"GND", a, [{"t": "STANDBY"}]); run_for(90.0); ok(from_pilot().size() == n + 1, "stand by did not buy time (%d)" % (from_pilot().size() - n))
	Radio.transmit(&"GND", a, [{"t": "PUSHBACK", "face": "E"}]); run_for(200.0); ok(from_pilot().size() == n + 2, "still nagging after push approval")

	# --- wrong frequency, dead radio, light gun, removed aircraft
	fresh(); a = plane(1, "214", &"GND"); var none := [0]
	var na := func(_a, _p): none[0] += 1
	Radio.no_answer.connect(na); Radio.transmit(&"TWR", a, [{"t": "LUAW", "runway": "27L"}]); run_for(15.0); ok(none[0] == 1 and done.is_empty() and msgs.size() == 1, "answered on the wrong frequency")
	a.controller = &"TWR"; a.emergency = "radio"; Radio.transmit(&"TWR", a, [{"t": "LAND", "runway": "27R"}]); Radio.pilot_call(a, &"LANDING"); run_for(15.0); ok(none[0] == 2 and done.is_empty() and from_pilot().is_empty(), "dead radio answered")
	Radio.transmit(&"TWR", a, [{"t": "LIGHT", "signal": "steady_green"}]); ok(done.size() == 1 and msgs[-1].kind == "LIGHT", "light gun"); Radio.no_answer.disconnect(na)
	Radio.transmit(&"TWR", a, [{"t": "WIND"}]); Radio.pilot_call(plane(2, "77", &"TWR"), &"TAKEOFF"); Bus.aircraft_removed.emit(a); Bus.aircraft_removed.emit(Sim.aircraft[-1]); ok(Radio.queue_len(&"TWR") == 0, "queue keeps removed aircraft")

	# --- wrong readbacks
	Settings.data["game/readback_errors"] = true
	for c in [{"t": "HEADING", "hdg": 260, "turn": "L"}, {"t": "ALTITUDE", "ft": 3000}, {"t": "SPEED", "kt": 190}, {"t": "LAND", "runway": "27R"}, {"t": "APPROACH", "runway": "27R", "kind": "ILS"}, {"t": "CLEARANCE", "sid": "SALTY2", "alt": 5000, "cruise": 350, "squawk": "4521"}, {"t": "TAKEOFF", "runway": "27L", "heading": 270}]:
		for r in 40:
			var w: Dictionary = Radio._wrong(c, r * 7919 + 13)
			if w.is_empty() or w.right == w.wrong or w.wrong_cmd == c or w.wrong_cmd[w.key] != w.wrong: f.append("bad mistake %s" % [w]); break
			if c.t == "CLEARANCE" and (str(w.wrong).length() != 4 or not str(w.wrong).is_valid_int()): f.append("squawk %s" % w.wrong)
	for c in [{"t": "TAXI", "runway": "27L", "via": ["A"]}, {"t": "TAKEOFF", "runway": "27L", "heading": -1}, {"t": "SPEED", "kt": -1}, {"t": "GO_AROUND"}]: ok(Radio._wrong(c, 3).is_empty(), "no mistake possible in " + c.t)
	var ev := []
	var e1 := func(_a, i): ev.append(["error", i])
	var e2 := func(_a, i): ev.append(["fixed", i])
	var e3 := func(_a, i): ev.append(["missed", i])
	Radio.readback_error.connect(e1); Radio.readback_corrected.connect(e2); Radio.readback_missed.connect(e3)
	var right := {"t": "HEADING", "hdg": 260, "turn": "L"}
	var wrong_one := func() -> Aircraft: # sends `right` until a readback comes back wrong
		for s in 30:
			fresh(true, 100 + s); Settings.data["game/readback_errors"] = true; Radio.error_rate = 1.0; ev.clear()
			var x := plane(1, "214", &"APP", {"on_ground": false, "is_arrival": true, "pos": Vector3(20000, 1500, 0)})
			Radio.transmit(&"APP", x, [{"t": "ALTITUDE", "ft": 4000}, right]); until(func(): return msgs.size() == 2)
			if not Radio.pending_error(x).is_empty() and Radio.pending_error(x).key == "hdg": return x
		return null
	a = wrong_one.call()
	if a == null: f.append("no wrong readback produced"); return f
	var e := Radio.pending_error(a); print("  ", msgs[0].text, " -> ", msgs[1].text, "  ", e)
	ok(msgs[1].error and msgs[1].text.contains(Units.hdg3(e.wrong)) and not msgs[1].text.contains("260"), "the wrong value is not in the readback"); ok(done.size() == 1 and done[0][1].t == "ALTITUDE", "the wrong heading was flown at once: %s" % [done])
	until(func(): return not Radio.busy(&"APP")); run_for(7.0); ok(not Radio.pending_error(a).is_empty(), "correction window too short"); run_for(2.0)
	ok(Radio.pending_error(a).is_empty() and done[-1][1].hdg == e.wrong and ev[-1][0] == "missed", "missed error was not flown: %s %s" % [done, ev])
	a = wrong_one.call(); until(func(): return not Radio.busy(&"APP")); run_for(2.0); ok(Radio.correct(a), "correct() refused"); until(func(): return msgs.size() == 4); run_for(12.0)
	print("  ", msgs[2].text, " -> ", msgs[3].text); ok(msgs[2].text.contains("negative") and msgs[2].player and not msgs[3].error and done[-1][1] == right and done.size() == 2 and ev[-1][0] == "fixed", "NEGATIVE: %s %s" % [done, ev])
	a = wrong_one.call(); run_for(3.0); Radio.transmit(&"APP", a, [right]); until(func(): return done.size() == 2); run_for(12.0); ok(done.size() == 2 and done[-1][1] == right and ev[-1][0] == "fixed", "re-sending the heading: %s" % [done])
	a = wrong_one.call(); Radio.transmit(&"APP", a, [{"t": "NEGATIVE"}]); run_for(25.0); ok(done[-1][1] == right and done.size() == 2, "NEGATIVE as a command: %s" % [done])
	fresh(true, 9); Settings.data["game/readback_errors"] = true; Radio.error_rate = 1.0; a = plane(1, "214", &"TWR", {"on_ground": false, "approach_runway": "27R"})
	Radio.execute = func(ac, cmd): return {"ok": false, "reason": "Not lined up with 27L"} if cmd.get("runway", "") == "27L" else exec(ac, cmd)
	Radio.transmit(&"TWR", a, [{"t": "LAND", "runway": "27R"}]); run_for(30.0); print("  ", msgs.map(func(m): return m.text)); ok(done.size() == 1 and done[0][1].runway == "27R", "impossible mistake should resolve itself: %s" % [done]); Radio.execute = exec
	fresh(false); Settings.data["game/readback_errors"] = true; Radio.error_rate = 1.0; a = plane(1, "214", &"APP", {"on_ground": false}); Radio.transmit(&"APP", a, [right]); run_for(15.0); ok(not msgs[-1].error and done.size() == 1, "AI controllers must not get wrong readbacks")
	# natural rate, and "say again" always resolves for AI controllers
	fresh(true, 77); Settings.data["game/readback_errors"] = true; Radio.error_rate = 0.04; var errs := 0; var again := 0; a = plane(1, "214", &"APP", {"on_ground": false})
	for i in 500:
		Radio.transmit(&"APP", a, [right]); until(func(): return not Radio.busy(&"APP") and Radio.queue_len(&"APP") == 0); if msgs[-1].error: errs += 1
		if Radio.needs_repeat(a): again += 1; ok(Radio.repeat_last(a), "repeat_last")
		Radio._errors.clear()
	print("  wrong readbacks %d / 500, say again %d" % [errs, again]); ok(errs >= 9 and errs <= 35, "error rate"); ok(again >= 1 and again < 16, "say-again rate %d" % again)
	fresh(false, 3); a = plane(1, "214", &"APP", {"on_ground": false})
	for i in 400: Radio.transmit(&"APP", a, [{"t": "HEADING", "hdg": i % 360, "turn": ""}])
	run_for(400 * 14.0); ok(done.size() == 400, "AI instructions lost: %d of 400" % done.size())
	# after a "say again" that the player ignores, the pilot asks for it again
	Radio.readback_error.disconnect(e1); Radio.readback_corrected.disconnect(e2); Radio.readback_missed.disconnect(e3)

	# --- two at once
	var hit := false
	for s in 40:
		fresh(true, 300 + s); Settings.data["game/readback_errors"] = true
		for i in 5: Radio.pilot_call(plane(20 + i, str(401 + i), &"TWR", {"request": &"TAKEOFF"}), &"TAKEOFF")
		run_for(50.0)
		if msgs.any(func(m): return m.kind == "BLOCKED"):
			hit = true; var who := {}
			for m in from_pilot(): who[m.callsign] = true
			ok(who.size() == 6, "a blocked caller was lost: %s" % [who.keys()]); break
	ok(hit, "calls never collide")

	# --- the same seed gives the same shift; a new shift starts clean
	var logs := []
	for k in 2:
		fresh(true, 42)
		for i in 4: Radio.pilot_call(plane(30 + i, str(501 + i), &"TWR", {"request": &"TAKEOFF"}), &"TAKEOFF")
		run_for(20.0); Radio.transmit(&"TWR", Sim.aircraft[0], [{"t": "LUAW", "runway": "27L"}]); run_for(80.0); logs.append(msgs.map(func(m): return "%.1f %s" % [m.time, m.text]))
	ok(logs[0] == logs[1], "not reproducible")
	Radio.transmit(&"TWR", Sim.aircraft[0], [{"t": "WIND"}]); Sim.time = 0.0; Radio.step(0.1); ok(not Radio.busy(&"TWR") and Radio.log.is_empty(), "old transmissions leak into a new shift")
	# --- speed
	fresh(); for i in 40: Radio.pilot_call(plane(600 + i, str(600 + i), Airport.POSITIONS[i % 4]), &"POSITION")
	var us := Time.get_ticks_usec(); for i in 3000: t += 0.1; Sim.time = t; Radio.step(0.1)
	print("  step: %.0f us average" % ((Time.get_ticks_usec() - us) / 3000.0))
	ok(overlap[0] == 0, "%d overlapping transmissions" % overlap[0])
	fresh(); Bus.radio_message.disconnect(on_msg); Bus.transmission_started.disconnect(st); Bus.transmission_ended.disconnect(en); Radio.execute = keep_exec; Settings.data["game/readback_errors"] = had_errors; Game.state = Game.State.MENU
	return f
