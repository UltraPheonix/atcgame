extends "res://tests/boss_requests_test.gd"
## Two people want the same person, and both say why (boss/claims.gd). The change-over at 18:00: the new ones know what they were told (boss/handover.gd). In the game the first comes to you only when one of the two is a word you have given (played). The change-over is not switched on: it has no place on any screen, and at 18:00 it would give five people another name and another face at once.
func run() -> Array: arguments(); await timed("claims", _claims); await timed("in the evening", _played); await timed("change-over", _change); return done()

# ------------------------------------------------------------------ two want the same person
func _claims() -> void:
	await _ground(["line"]); b.staff.p.bea.tired = 10.0; b.upkeep.slots.clear(); var r := _asked("line"); ok(not r.is_empty(), "nobody wants the electrician"); if r.is_empty(): return
	q.say(r.id, "yes"); var c := BossClaims.new(b, q); ok(c.find().filter(func(x: Dictionary) -> bool: return x.who == "electric" and x.sides.any(func(s: Dictionary) -> bool: return s.kind == "slot")).is_empty(), "a clash before there is one")
	b.staff.p.electric.task = {}; b.upkeep.stock.lamp = 3; ok(b.upkeep.plan("runway_lights", r.terms.t0 - 60.0, "electric", true).ok, "his other work cannot be planned"); var l := c.find().filter(func(x: Dictionary) -> bool: return x.who == "electric" and x.sides.any(func(s: Dictionary) -> bool: return s.kind == "slot") and x.sides.any(func(s: Dictionary) -> bool: return s.kind == "promise"))
	ok(l.size() == 1, "%d claims on the electrician" % l.size()); if l.is_empty(): return
	var k: Dictionary = l[0]; var one := c.hear(k.id, 0); var two := c.hear(k.id, 1); ok(one.ok and two.ok and one.text != two.text and one.who != two.who, "both must say why: %s / %s" % [one.text, two.text]); print("  claim: %s\n     %s: %s\n     %s: %s" % [c.opening(k), one.who, one.text, two.who, two.text])
	ok(c.hear(k.id, 0).text != one.text, "he only says the same again"); var card := c.card(k.id); ok(card.heard.size() == 2 and card.sides.all(func(s: Dictionary) -> bool: return s.why != ""), "the card does not know both"); ok(card.options.any(func(o: Dictionary) -> bool: return o.id == "home" or o.id == "other"), "no third way")
	for o: Dictionary in card.options: for w: String in JUDGE: ok(not (" " + (o.label + " " + o.note).to_lower() + " ").contains(" " + w + " "), "claim: “%s, %s” says what one should do" % [o.label, o.note])
	ok(c.find().is_empty() or not c.find().any(func(x: Dictionary) -> bool: return x.id == k.id), "the same clash twice"); var d: Dictionary = bytes_to_var(var_to_bytes(c.save())); var again := BossClaims.new(b, q); again.lay(d); ok(again.one(k.id).heard == [0, 1] and again.one(k.id).state == "open", "lost in the middle"); again.lay(d, 30.0); ok(again.open().is_empty(), "still open after a day"); again.lay(JSON.parse_string(JSON.stringify(c.save()))); ok(again.one(k.id).heard == [0, 1], "it does not fit on paper")
	var side := 0 if k.sides[0].kind == "promise" else 1; ok(c.decide(k.id, "first:%d" % side).ok and k.state == "settled", "one cannot decide"); var s2: Array = b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == "runway_lights" and s.state == "planned"); ok(s2.size() == 1 and s2[0].t0 > r.terms.t0 + 300.0, "the other one does not wait"); ok(BossPromise._slot(b, "grid", r.terms.t0 - 420.0, r.terms.t0 + 360.0).size() > 0, "nobody goes to the switch")
	# decided without asking the other side: it is remembered
	b.staff.p.guard.tired = 90.0; b.staff.p.guard.task = {}; b.staff.p.guard.state = "free"; b.upkeep.cond.fence = 30.0; b.upkeep.plan("fence", b.time + 120.0, "guard", true); l = c.find().filter(func(x: Dictionary) -> bool: return x.who == "guard"); ok(not l.is_empty(), "a tired man is nobody's business"); if l.is_empty(): return
	var bond: float = b.staff.p.guard.bond; var rest: int = 0 if l[0].sides[0].kind == "rest" else 1; c.decide(l[0].id, "first:%d" % (1 - rest)); ok(b.staff.p.guard.bond < bond - 2.0, "he does not mind that nobody asked"); for i in 3: c.tick(1.0)
	# somebody from home really takes it over, and not before he is here; and the tired one sits down
	var m: String = ["chillers", "pump1", "server", "gen1"].filter(func(n: String) -> bool: return BossUpkeep.M.has(n) and BossUpkeep.M[n][2] == "tech")[0]; b.staff.p.olav.merge({"tired": 90.0, "task": {}, "state": "free"}, true); b.upkeep.stock.filter = 3; b.upkeep.plan(m, b.time + 120.0, "olav", true)
	l = c.find().filter(func(x: Dictionary) -> bool: return x.who == "olav"); ok(not l.is_empty(), "nobody sees that he can't any more"); if l.is_empty(): return
	ok(c.card(l[0].id).options.any(func(o: Dictionary) -> bool: return o.id == "home"), "nobody can be called in"); ok(c.decide(l[0].id, "home").ok and b.staff.p.has("extra_technician"), "nobody drives in")
	var s3: Array = b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == m and s.state == "planned"); ok(s3.size() == 1 and s3[0].who == "extra_technician" and s3[0].t0 >= b.time + 1200.0, "he drives in for nothing: %s" % [s3]); ok(b.staff.p.olav.state in ["break", "way"], "the tired one goes on: %s" % b.staff.p.olav.state)

# ------------------------------------------------------------------ in the evening
## Only a clash with a word you have given comes to the desk: once, in one sentence that names both, and what you say is done
func _played() -> void:
	await _ground(["line"]); b.phones.requests = q; b.phones.claims = BossClaims.new(b, q); b.upkeep.slots.clear(); var r := _asked("line"); if r.is_empty(): return
	var step := func(f: Callable, most: float) -> bool:
		var t := b.time + most
		while b.time < t and not f.call(): rig.step()
		return f.call()
	q.say(r.id, "yes"); b.staff.p.electric.task = {}; b.staff.p.electric.state = "free"; b.upkeep.stock.lamp = 3; b.door.last = -1e9; b.decisions.clear(); ok(b.upkeep.plan("runway_lights", r.terms.t0 - 60.0, "electric", true).ok, "his other work cannot be planned")
	var heard := []; b.line.connect(func(who: String, t: String, _how: String) -> void: if who == "electric": heard.append(t))
	ok(step.call(func() -> bool: return b.talk.waiting.get("electric", {}).get("matter", "") == "claim", 1500.0), "wanted in two places, and he says nothing"); if not b.talk.waiting.has("electric"): return
	var w: Dictionary = b.talk.waiting.electric; print("  %s\n     %s" % [w.text, w.options.map(func(o: Dictionary) -> String: return o.label)]); ok(q._kind(r).thing(r) in w.text and "runway lights" in w.text, "he does not say between what: %s" % w.text); ok(w.options.size() in [2, 3], "%d answers" % w.options.size())
	b.talk.decide("electric", w.options[0].id); rig.go(4.0); var s: Array = b.upkeep.slots.filter(func(x: Dictionary) -> bool: return x.machine == "runway_lights" and x.state == "planned"); ok(s.size() == 1 and s[0].t0 > r.terms.t0 + 300.0, "the other one does not wait")
	step.call(func() -> bool: return b.talk.waiting.get("electric", {}).get("matter", "") == "claim", 200.0); ok(heard.filter(func(t: String) -> bool: return "two places" in t).size() == 1, "he asks again: %s" % [heard]); b.phones.requests = null; b.phones.claims = null

# ------------------------------------------------------------------ 18:00
func _change() -> void:
	await fresh({"hour": 17.65, "seed": 12}); go(60.0); var h := BossHandover.new(b, q); b.staff.p.ramp.tired = 80.0; b.staff.p.electric.tired = 80.0
	b.gates.close("33", 0, "Closed by the police"); b.gates.close("35", 0, "A hole in the ground"); b.upkeep.stock.lamp = 2; b.upkeep.plan("approach_lights", b.time + 3000.0, "electric", true)
	var step := func() -> void: rig.step(); q.tick(1.0); h.tick(1.0)
	var r := _asked("fuel"); if not r.is_empty(): q.say(r.id, "to:liaison")
	var most := 2000; while h.state == "" and most > 0: step.call(); most -= 1
	ok(h.state == "talk", "nobody writes anything down before 18:00"); ok(Sim.hour > 17.7 and Sim.hour < 18.0, "at %.2f" % Sim.hour); for t: Dictionary in h.list: if t.kind in ["stand", "slot"]: t.told = ""
	var keys: Array = h.list.map(func(t: Dictionary) -> String: return t.key); ok(keys.has("stand:33") and keys.has("stand:35") and keys.any(func(x: String) -> bool: return x.begins_with("slot:")), "not everything is on the list: %s" % [keys])
	ok(h.tell("stand:33").ok, "one cannot pass it on"); ok(h.left() < BossHandover.MINUTES, "talking takes no time"); var paper: Dictionary = bytes_to_var(var_to_bytes(h.save())); var x := BossHandover.new(b, q); x.lay(paper); ok(x.state == "talk" and x.one("stand:33").told == "boss", "lost in the middle")
	var name_: String = b.staff.p.ramp.short; most = 2000; while h.state != "done" and most > 0: step.call(); most -= 1
	print("  18:00: gone %s, still at it %s" % [h.gone, h.stay]); ok(h.gone.size() + h.stay.size() >= 4, "nobody goes home"); most = 1500; while h.stay.has("ramp") and most > 0: step.call(); most -= 1      # he finishes what he is at, and goes then
	ok(not h.stay.has("ramp"), "he never goes home")
	ok(h.state == "done" and b.staff.p.ramp.short != name_, "nobody has come: %s" % h.state); ok(b.staff.p.ramp.tired < 20.0, "the new one is tired already"); ok(h.knows("stand:33") and not h.knows("stand:35"), "they know %s, %s" % [h.knows("stand:33"), h.knows("stand:35")])
	print("  18:00: %d things, %d passed on, %d not: %s" % [h.list.size(), h.list.filter(func(t: Dictionary) -> bool: return t.told != "").size(), h.lost.size(), h.lost.map(func(t: Dictionary) -> String: return t.text)]); var heard := []; for g: Signal in [b.line, b.written]: g.connect(func(who: String, t: String, _how: String) -> void: heard.append(who + ": " + t))      # aloud or only written
	for i in 600: step.call()
	ok(heard.any(func(t: String) -> bool: return t.contains("stand 35")), "nobody wonders about stand 35"); ok(not heard.any(func(t: String) -> bool: return t.contains("stand 33") and t.contains("Nobody told me")), "he asks about what he was told"); ok(h.knows("stand:35"), "he never finds out"); paper = bytes_to_var(var_to_bytes(h.save())); x = BossHandover.new(b, q); x.lay(paper, 0.0); ok(x.state == "done" and b.staff.p.ramp.short == "Ivo", "the relief has gone again"); x.lay(paper, 40.0); ok(x.state == "", "the next evening begins with the old change-over"); x.lay({"list": [3, {}], "gone": ["nobody"], "lost": "x"}); x.tick(1.0)
	if not r.is_empty(): q.rows()
