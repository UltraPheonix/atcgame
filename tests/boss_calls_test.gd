extends "res://tests/boss_requests_test.gd"
## Few calls, and every one of them matters (boss/phones.gd). For the nine calls of today and for the requests that will take their place: one caller at a time, a minute and a half of quiet
## between two, nobody in the first minute after something large, and what is over is gone from the telephone, the Talk screen and the questions.
##   --minutes=60 --seed=101 --level=normal   the evening      --rings=1   prints every call
func run() -> Array:
	arguments(); if args.has("seed"): for bot: String in ["nothing", "trust"]: await _hour(bot, false)
	if args.has("seed"): await _hour("trust", true); return done()
	await timed("one call from the first ring to the last word", _ends); await timed("something large", _large)
	for bot: String in ["nothing", "trust"]: await timed("an hour, " + bot, _hour.bind(bot, false))
	await timed("an hour with the requests", _hour.bind("trust", true)); return done()
func _rings() -> int: return b.phones.waiting().size()
func _asks() -> int: return b.decisions.filter(func(d: Dictionary) -> bool: return int(d.call) != 0).size()
func _ends() -> void:
	await fresh({"hour": 16.5, "seed": 4}); var how := []; b.hung_up.connect(func(id: int, h: String) -> void: how.append([id, h])); var p := b.phones; go(20.0)
	# answered: the receiver goes down by itself
	var c := p.call_in(0); ok(_rings() == 1 and p.busy() and not p.may_ring() and p.may_ring(true), "who may ring now?"); p.pick_up(c.id); ok(_rings() == 0 and _asks() == 1, "no question"); b.answer(b.decisions[0].id, "same"); go(2.0); ok(_asks() == 0 and [c.id, "done"] in how, "the receiver stays up: %s" % [how])
	ok(not p.may_ring(), "the next one rings at once"); go(BossPhones.APART + 2.0); ok(p.may_ring(), "it never gets quiet")
	# put down without a word
	c = p.call_in(3); p.pick_up(c.id); p.hang_up(c.id); ok(_asks() == 1, "answered on the screen, and he is gone before one has read a word"); go(4.0); p.hang_up(c.id); go(1.0); ok(_asks() == 0 and _rings() == 0, "he has hung up, and the question still stands there")
	# an airline names the flight and its gate, and whoever calls says it once
	var said := []; b.line.connect(func(_w: String, t: String, _h: String) -> void: said.append(t)); var until_: float = b.time + 3000.0; c = p.call_in(1); while c.is_empty() and b.time < until_: go(30.0); c = p.call_in(1)
	ok(not c.is_empty(), "no airline ever asks a plane to wait"); if c.is_empty(): return
	var a := Sim.find(c.ref.cs); ok(a != null and c.text.contains(a.callsign) and c.text.contains(BossAirlines.spot(a.stand)), "which flight, which gate? " + c.text); var was: float = a.sched_time
	p.pick_up(c.id); b.answer(b.decisions[0].id, "yes"); go(3.0); ok(said.count(c.text) == 1, "he says it %d times" % said.count(c.text)); ok(a.sched_time > was + c.ref.min * 60.0 - 40.0, "another plane waits, not %s" % a.callsign); print("  “%s”" % c.text)
	# nobody answers the question, nobody goes to the telephone
	c = p.call_in(3); p.pick_up(c.id); go(140.0); ok(_asks() == 0, "the question never goes away"); c = p.call_in(7); go(95.0); ok(_rings() == 0 and [c.id, "gave up"] in how, "it rings for ever")
	# three questions already: he can take the call all the same
	for i in 3: b.ask({"kind": "test", "title": "x", "text": "x", "options": [{"id": "a", "label": "A", "note": "", "ok": true}]})
	c = p.call_in(0); ok(p.pick_up(c.id).ok and _rings() == 0 and _asks() == 1, "with three questions open one cannot take a call"); b.decisions.clear(); p._wait.clear()
	# the same with the requests: put down, run out, and one of your own who stands at the desk
	p.requests = q; b.upkeep.cond.chillers = 34.0; b.upkeep.stock.filter = 2; b.staff.p.bea.state = "free"; var step := func(s: float) -> void: var t := b.time + s; while b.time < t: rig.step()
	var r := _call("line"); ok(not r.is_empty(), "nobody wants the line"); p.pick_up(r.id); ok(_asks() == 1, "no question from Sven"); step.call(4.0); p.hang_up(r.id); ok(q.over(r) and _asks() == 0, "put down, and still there: %s" % r.state)
	q._last.clear(); r = _call("line"); p.pick_up(r.id); step.call(BossRequests.LISTENS + 5.0); ok(q.over(r) and _asks() == 0, "run out, and still there: %s" % r.state)
	r = _call("own"); ok(not r.is_empty(), "Bea wants nothing"); step.call(2.0); ok(b.talk.waiting.has("bea") and b.talk.waiting.bea.matter == "request", "Bea does not stand there"); step.call(BossRequests.LISTENS + 5.0); ok(q.over(r) and not (b.talk.waiting.has("bea") and b.talk.waiting.bea.matter == "request"), "Bea stands there for ever"); p.requests = null
func _large() -> void:
	await fresh({"hour": 16.5, "seed": 4}); var p := b.phones; go(20.0); var c := p.call_in(0); var was: float = p.trust.center; p.requests = q; var r := q.call_in("line"); ok(_rings() == 2, "nobody rings")
	var i := b.incidents.start("stand_fire")
	ok(not i.is_empty() and i.large, "nothing large has happened"); var t := b.time; while b.time < t + 3.0: rig.step()
	ok(_rings() == 0, "they ring while %s" % i.get("kind", "?")); ok(p.trust.center == was, "they mind that nobody had time"); ok(not c.is_empty(), "nobody rang")
	var back := 0.0; while b.time < t + 400.0 and back == 0.0: rig.step(); back = b.time - t if not r.is_empty() and _rings() > 0 else 0.0
	print("  %s: quiet, then the electricity company again after %d s" % [i.get("kind", "?"), back]); ok(back >= BossPhones.SHOCK and back < 400.0, "he rings again after %d s" % back); p.requests = null
## An hour as it is played. Every second: is it one at a time, is it quiet in between, is it quiet when something large happens?
func _hour(bot: String, new_ones: bool) -> void:
	if rig != null: rig.stop()
	rig = Rig.new(); b = await rig.start({"hour": 16.5, "seed": int(args.get("seed", "101")), "boss_level": args.get("level", "normal"), "boss_bot": bot}); q = BossRequests.new(b); if new_ones: b.phones.requests = q; q.on = true
	var minutes := float(args.get("minutes", "60")); var rings := []; var notes := [0]; var bad := {}; var ended := -1e9
	b.rang.connect(func(c: Dictionary) -> void: rings.append([b.time, c.name, c.about])); b.book.written.connect(func(e: Dictionary) -> void: if str(e.key).begins_with("caller:") and e.who == "liaison": notes[0] += 1)
	var urgent := func(c: Dictionary) -> bool: return new_ones and int(c.id) >= BossRequests.FIRST and q._kind(q.one(c.id)).urgent
	var seen := 0; var t := b.time + minutes * 60.0
	while b.time < t:
		rig.step(); var w: Array = b.phones.waiting()
		if new_ones: for c: Dictionary in w: if c.rings_s > 6.0: b.phones.pick_up(c.id)
		if new_ones: for d: Dictionary in b.decisions.duplicate(): if int(d.call) >= BossRequests.FIRST and b.time - d.t > 8.0: b.answer(d.id, d.options[b.rng.randi() % d.options.size()].id)
		var calm: Array = w.filter(func(c: Dictionary) -> bool: return not urgent.call(c)); if calm.size() > 1: bad["%d callers at once" % calm.size()] = b.clock(b.time)
		if rings.size() > seen: seen = rings.size(); if not w.is_empty() and not urgent.call(w[-1]) and b.time - ended < BossPhones.APART - 2.0: bad["only %d s between two calls" % (b.time - ended)] = b.clock(b.time)
		if b.phones.busy(): ended = b.time
		if not w.is_empty() and b.incidents.list.any(func(i: Dictionary) -> bool: return i.large and b.time - float(i.t0) > 2.0 and b.time - float(i.t0) < BossPhones.SHOCK - 1.0): bad["somebody rings in the first minute of something large"] = b.clock(b.time)
		for d: Dictionary in b.decisions: if int(d.call) != 0 and b.time - d.t > 200.0: bad["a call stands there for %d s" % (b.time - d.t)] = d.title
	var h := minutes / 60.0; print("  CALLS %s, %s: %.1f an hour ring, Grace settles %.1f" % [bot, "requests" if new_ones else "today's calls", rings.size() / h, notes[0] / h])
	if args.has("rings"): for x: Array in rings: print("     %s %s %s" % [b.clock(x[0]), x[1], x[2]])
	ok(bad.is_empty(), "%s: %s" % [bot, bad]); ok(rings.size() / h <= 8.0, "%s: %.1f calls an hour" % [bot, rings.size() / h]); ok(rings.size() >= 1, "%s: nobody ever rings" % bot); if new_ones: b.phones.requests = null
