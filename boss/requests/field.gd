extends RefCounted
## Requests about what the airport stands on: the electricity company and its switch, the builder with his warm asphalt, and your own technician with a filter in her hand.

# ================================================================== the spare line, for ten minutes
class Line extends BossRequestKind:
	const SAID := 600.0
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); fig = "machines"; weight = 1.0
	func _spare() -> String: return "south" if b.w.f.grid == "north" else "north"
	## there: one of yours is at the switch already and has taken the spare line off for them
	func _calm(there := false) -> bool: return b.w.f != null and b.w.f.has_power() and not b.w.f.faults.has("feed_" + b.w.f.grid) and (there or not b.w.f.faults.has("feed_" + _spare())) and not b.w.wx().thunder and not b.incidents.list.any(func(i: Dictionary) -> bool: return i.kind in ["power_line", "line_fails", "power_cut", "transformer_hot"])
	func find() -> Dictionary:
		if not _calm(): return {}
		var t0 := b.time + b.rng.randf_range(1080.0, 1620.0); return {"party": "firm", "ref": {"machine": "grid", "person": "electric", "line": _spare()}, "by": t0, "x": {"said": SAID, "real": SAID * b.rng.randf_range(0.95, 1.6), "warm": b.rng.randf() < 0.7}}
	func about(r: Dictionary) -> String: return "wants to test your %s line" % r.ref.line
	func thing(r: Dictionary) -> String: return "the %s line" % r.ref.line
	func opening(r: Dictionary) -> Array: return ["We'd like to take your %s line off for ten minutes. Just a check. At %s would be good." % [r.ref.line, clock(r.by)], "Sven, Halden Power. Your %s line. I need it dead for ten minutes, around %s. One of yours has to stand at the switch." % [r.ref.line, clock(r.by)], "Quick one. Can we have the %s line at %s? Ten minutes. The other one carries you meanwhile." % [r.ref.line, clock(r.by)]]
	func asks(_r: Dictionary) -> Array: return [["why", "Why tonight?", true], ["no", "What if I say no?"], ["long", "Ten minutes, really?"]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"why": return "There's a value we don't like. The switch has been running warm for a few weeks." if r.x.warm else "I've got a man there tonight and none next week."
			"no": return "Then I'd hope for good weather."
		return "Ten. Unless the switch sticks. Then it's fifteen."
	func _terms(r: Dictionary, t0: float, hard: float) -> Dictionary: return {"what": "line", "spare": r.ref.line, "machine": "grid", "t0": t0, "hard": hard, "due": t0 + 240.0, "text": "%s at the switch at %s, %s line off%s" % [b.staff.p.electric.name.get_slice(" ", 0) if b.staff.p.has("electric") else "Somebody", clock(t0), r.ref.line, ", ten minutes" if hard > 0.0 else ""]}
	func yes(r: Dictionary) -> Dictionary: return {"note": "No spare line while it's off", "terms": _terms(r, r.by, 0.0), "say": "Good. %s. Send somebody to the switch, and my man starts." % clock(r.by)}
	func buts(r: Dictionary) -> Array:
		return [{"id": "ten", "label": "Yes, but after ten minutes it's back on.", "note": "Finished or not", "terms": _terms(r, r.by, SAID), "gain": 3.0, "say": "Then I'll see how far we get."},
			{"id": "late", "label": "Yes, but forty minutes later.", "note": "Until then nobody has looked at that switch", "need": 30.0, "refuse": "My man goes home then. It's %s or not at all." % clock(r.by), "terms": _terms(r, r.by + 2400.0, 0.0), "gain": 3.0, "say": "%s, then. I hope it lasts that long." % clock(r.by + 2400.0)}]
	func hands(_r: Dictionary) -> Array: return ["bea", "liaison"]
	func act(r: Dictionary, _who: String) -> bool: return b.upkeep.plan("grid", maxf(b.time + 20.0, r.terms.t0 - 120.0), "electric", true).ok
	func _off(r: Dictionary, s: float) -> void: b.w.f.break_part("feed_" + r.ref.line); r.x.off = b.time; r.x.till = b.time + s
	func _on(r: Dictionary) -> void: b.w.f.fix_part("feed_" + r.ref.line); r.x.back = b.time; r.x.took = b.time - r.x.off
	func step(r: Dictionary, _dt: float) -> void:
		if r.x.get("back", 0.0) > 0.0 or b.w.f == null: return
		if r.x.get("off", 0.0) > 0.0:
			if b.time < r.x.till: return
			_on(r); r.x.half = r.terms.hard > 0.0 and r.x.real > r.terms.hard; return
		if b.time < r.terms.t0 - 30.0 or not BossPromise.at_switch(b, r.terms) or not _calm(true): return
		_off(r, r.x.real if r.terms.hard <= 0.0 else minf(r.x.real, r.terms.hard)); q._tells(r, some(["The %s line's off now. The clock's running." % r.ref.line, "There goes the %s line. Your man's doing fine." % r.ref.line]))
	func again(r: Dictionary) -> void: if r.x.get("off", 0.0) > 0.0 and r.x.get("back", 0.0) <= 0.0 and b.w.f != null: b.w.f.break_part("feed_" + r.ref.line)
	func on_kept(r: Dictionary) -> void: b.upkeep.cond.grid = maxf(b.upkeep.cond.grid, 60.0 if r.x.get("half", false) else 88.0)
	func nudge(r: Dictionary) -> Array: return ["Sven again. Nobody's told me yet who comes to the switch for the %s line." % r.ref.line, "%s for the %s line, we said. My man's packing his tools. Is yours?" % [clock(r.terms.t0), r.ref.line]]
	func thanks(r: Dictionary) -> Array:
		if r.x.get("half", false): return ["Ten minutes on the %s line, as you said. I've seen half of it. That half was all right." % r.ref.line]
		var m := roundi(r.x.get("took", SAID) / 60.0); return ["You've got the %s line back. %d minutes. And I'm glad we looked, I can tell you that much." % [r.ref.line, m], "The %s line's on again. It took %d, sorry. That switch is a new one now." % [r.ref.line, m]]
	func _worry(r: Dictionary, share: float) -> void: if r.x.warm and b.rng.randf() < share: q.soon(r, b.rng.randf_range(1200.0, 6000.0), "fails")
	func on_no(r: Dictionary) -> void:
		if q.cold(r.party): q.soon(r, maxf(120.0, r.by - b.time), "anyway")
		else: _worry(r, 0.4)
	func alone(r: Dictionary) -> String:
		if q.trust(r.party) < 45.0 or b.rng.randf() < 0.3: q.soon(r, 120.0, "anyway"); return "I can't wait for you. We switch your %s line off in two minutes, with or without your man." % r.ref.line
		_worry(r, 0.6); return "Nobody came to the switch. My man's gone home. You keep the %s line as it is, then." % r.ref.line
	func happens(r: Dictionary, what: String) -> void:
		match what:
			"anyway": if _calm(): _off(r, 0.0); q._writes(r, "The %s line's off now. I told you we'd have to." % r.ref.line); q.soon(r, r.x.real * 1.4, "on")
			"on": if b.w.f != null and b.w.f.faults.has("feed_" + r.ref.line): _on(r); q._writes(r, "You're on two lines again."); b.upkeep.cond.grid = maxf(b.upkeep.cond.grid, 80.0)
			"back": if b.w.f != null and b.w.f.faults.has("feed_" + r.ref.line): _on(r); q._writes(r, "The %s line's on again. Nothing's been checked." % r.ref.line)
			"fails": if b.incidents.can("power_line") and b.upkeep.cond.grid < 85.0: b.incidents.start("power_line", {}, [], "The switch had been running warm")
	func called_off(r: Dictionary) -> String:
		if r.x.get("off", 0.0) <= 0.0 or r.x.get("back", 0.0) > 0.0: return ""
		q.soon(r, 60.0, "back"); return "Now? It's lying open in front of us! Give me a minute, and you've got your %s line back." % r.ref.line
	func after_no(r: Dictionary) -> Array: return ["Your airport. I've written down that I asked.", "All right. I'll put it on the list. It's a long list."] if not q.cold(r.party) else ["That wasn't really a question."]

# ================================================================== the builder is early
class Early extends BossRequestKind:
	const SAID := 1800.0
	const NAME := {"09L/27R": "north", "09R/27L": "south"}
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); fig = "machines"; weight = 0.9
	func _up(pair: String) -> String: return "runway_n" if pair == "09L/27R" else "runway_s"
	func find() -> Dictionary:
		if Sim.hour < 17.0 and Sim.hour > 5.0 or not Sim.closed_runways.is_empty() or b.w.wx().thunder or b.w.wx().precip_rate > 0.05 or b.w.wx().temp_c < 3.0 or b.runways.turning > 0.0: return {}
		var l: Array = NAME.keys().filter(func(p: String) -> bool: return not b.incidents.list.any(func(i: Dictionary) -> bool: return i._k.place == "runway" and i.ref.pair in [p, ""]))      # not where somebody of yours is at work
		if l.is_empty(): return {}
		l.sort_custom(func(p: String, o: String) -> bool: return b.upkeep.condition(_up(p)) < b.upkeep.condition(_up(o))); var pair: String = l[0]; var t: float = q.trust("builder")
		return {"party": "builder", "ref": {"pair": pair, "machine": _up(pair)}, "by": b.time + b.rng.randf_range(540.0, 840.0), "x": {"at": b.time + (ceilf(Sim.hour + 0.8) - Sim.hour) * 3600.0, "said": SAID, "real": SAID * b.rng.randf_range(1.4, 1.75) * (0.85 if t > 70.0 else (1.15 if t < 30.0 else 1.0))}}
	func about(r: Dictionary) -> String: return "wants the %s runway early" % NAME[r.ref.pair]
	func thing(r: Dictionary) -> String: return "the %s runway" % NAME[r.ref.pair]
	func opening(r: Dictionary) -> Array: var n: String = NAME[r.ref.pair]; return ["My asphalt's here an hour early and it's getting cold. Can I have the %s runway now instead of at %s? Half an hour, I swear." % [n, _at(r)], "Mick here. I'm at your fence with twenty tons of hot asphalt. Give me the %s runway by %s. Thirty minutes." % [n, clock(r.by)], "They've sent the truck too soon. The hole on the %s runway, can I do it now? Half an hour and I'm gone." % n]
	## The time they had given him: the next full hour that is far enough away
	func _at(r: Dictionary) -> String: return clock(float(r.x.get("at", r.by + 3600.0)))
	func asks(r: Dictionary) -> Array: return [["long", "Half an hour, with everything?", true], ["cold", "How long does the asphalt keep?"], ["no", "And if you wait until %s?" % _at(r)]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"long": return "The asphalt is half an hour. Rolling it, sweeping up, getting the lads off, that comes on top. A bit."
			"cold": return "Till %s it's asphalt. After that it's a very big stone." % clock(r.by + 300.0)
		return "Then I throw this lot away, and you get the bill."
	func _terms(r: Dictionary, due: float, hard: float, t: String) -> Dictionary: return {"what": "runway", "pair": r.ref.pair, "machine": r.ref.machine, "minutes": SAID / 60.0, "hard": hard, "due": due, "text": t}
	func yes(r: Dictionary) -> Dictionary: return {"note": "One runway for everybody meanwhile", "terms": _terms(r, r.by, 0.0, "runway %s closed by %s, half an hour" % [b.w.rw(r.ref.pair), clock(r.by)]), "say": "You're a gentleman. Close it, and we're on it. Engines are running."}
	func buts(r: Dictionary) -> Array:
		return [{"id": "fixed", "label": "Yes, but after thirty minutes you're off it.", "note": "Finished or not. A rough patch may stay", "terms": _terms(r, r.by, SAID, "runway %s closed by %s, thirty minutes and no more" % [b.w.rw(r.ref.pair), clock(r.by)]), "gain": 2.0, "say": "Finished or not? You're a hard one. All right."},
			{"id": "later", "label": "Yes, but in twenty-five minutes.", "note": "The asphalt is colder then, and he is slower", "need": 35.0, "refuse": "In twenty-five minutes it's a brick. Now, or not at all.", "terms": _terms(r, r.by + 1500.0, 0.0, "runway %s closed by %s, half an hour" % [b.w.rw(r.ref.pair), clock(r.by + 1500.0)]), "say": "I'll put a blanket on it. But not a minute later."}]
	func hands(_r: Dictionary) -> Array: return ["liaison"]
	func on_yes(r: Dictionary) -> void: if r.but == "later": r.x.real *= 1.12
	func act(r: Dictionary, _who: String) -> bool: return Sim.closed_runways.is_empty() and b.runways.close(r.ref.pair, 0, "Builders on it", true).ok
	func _hold(r: Dictionary) -> void: b.w.close_runway(r.ref.pair, "builder", "Builders on it")
	func step(r: Dictionary, _dt: float) -> void:
		var p: String = r.ref.pair; var x: Dictionary = r.x
		if x.get("start", 0.0) <= 0.0:
			if not Sim.closed_runways.has(p): x.in_t = 0.0; return
			if x.get("in_t", 0.0) <= 0.0: x.in_t = b.time
			if b.time - x.in_t > 75.0: x.start = b.time; _hold(r); q._tells(r, some(["We're on the %s runway. Tell your pilots we're the yellow ones." % NAME[p], "Right, the lads are out on the %s runway. Clock starts now." % NAME[p]]))
			return
		# he is on the runway: whoever opens it meanwhile has him still on it until he has driven off
		var mine: bool = b.runways.until.has(p) or Sim.closed_runways.get(p, "") != "Builders on it"; var s: float = b.time - x.start; var end: float = minf(x.real, r.terms.hard) if r.terms.hard > 0.0 else x.real
		if x.get("leave", 0.0) > 0.0:
			if b.time >= x.leave: _leave(r, true)
			return
		if s >= end: _leave(r, end < x.real); return
		if mine: return
		if s < SAID - 90.0: x.chased = true; q.soon(r, 120.0, "off"); return
		if not x.get("over", false): x.over = true; b.runways.close(p, 0, "Builders still on it", true); q._tells(r, some(["Ten more minutes on the %s runway. It's not the asphalt, it's the clearing up." % NAME[p], "Nearly. We're sweeping the %s runway. Don't open it yet, for heaven's sake!" % NAME[p]])); return
		x.leave = b.time + 90.0; q._tells(r, "Okay, okay, we're off your runway in a minute! But don't blame me for the bump.")
	func _leave(r: Dictionary, rough: bool) -> void:
		var p: String = r.ref.pair; r.x.out = b.time; r.x.took = b.time - r.x.start; r.x.rough = rough; b.w.open_runway(p, "builder"); if b.runways.until.has(p): b.runways.open(p, true)
		if rough: b.after.add({"place": "runway:" + p}, "A rough patch on runway %s" % b.w.rw(p), "Pilots land a little slower on it until Mick comes back.", 90.0, ["rate:28"], {"pair": p}); b.upkeep.wear(r.ref.machine, 4.0)
		else: b.upkeep.cond[r.ref.machine] = maxf(b.upkeep.cond[r.ref.machine], 88.0)
	func again(r: Dictionary) -> void: if r.x.get("start", 0.0) > 0.0 and r.x.get("out", 0.0) <= 0.0: _hold(r)
	func happens(r: Dictionary, what: String) -> void:
		match what:
			"off": b.w.open_runway(r.ref.pair, "builder")
			"leave": _leave(r, true); q._writes(r, "We're off the %s runway. Half of it's flat, the other half's a bump." % NAME[r.ref.pair])
	func called_off(r: Dictionary) -> String:
		if r.x.get("start", 0.0) <= 0.0 or r.x.get("out", 0.0) > 0.0 or r.x.get("chased", false): return ""
		q.soon(r, 75.0, "leave"); return "Now? My lads are standing in it! Keep that runway closed one more minute, I'm getting them off."
	func nudge(r: Dictionary) -> Array: return ["Mick again. I can still see planes landing on the %s runway." % NAME[r.ref.pair], "The %s runway's still open, and my asphalt's getting cold." % NAME[r.ref.pair]]
	func thanks(r: Dictionary) -> Array:
		if r.x.get("rough", false): return ["We're off the %s runway. It's got a bump in it. You wanted the clock, you got the clock." % NAME[r.ref.pair]]
		return ["The %s runway's done. Smooth as a table. %d minutes, I know, I know." % [NAME[r.ref.pair], roundi(r.x.get("took", 0.0) / 60.0)], "We're off the %s runway, and it's clean. Took a bit longer. It always does." % NAME[r.ref.pair]]
	func alone(r: Dictionary) -> String:
		if r.x.get("chased", false): b.upkeep.wear(r.ref.machine, 10.0); return "You've opened the runway on top of us! Two of my lads just ran for the grass!"
		_waste(r); return "That's it. The asphalt's gone hard. I'm driving home, and the bill's yours."
	func _waste(r: Dictionary) -> void: b.day.spend(5.0, "Asphalt for nothing"); b.upkeep.wear(r.ref.machine, 8.0)
	func on_no(r: Dictionary) -> void: _waste(r)
	func after_no(_r: Dictionary) -> Array: return ["Twenty tons, in the ditch. All right.", "Then I'll see you next week. And the hole will still be there."]

# ================================================================== twelve minutes without a spare
class Own extends BossRequestKind:
	const PART := {"filter": "filter", "seal": "new seal", "oil": "fresh oil", "card": "new card", "relay": "relay", "fan": "fan motor", "battery": "new cells"}
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); fig = "machines"; points = 0.3; desk = true; easy = true
	func find() -> Dictionary:
		if not b.staff.p.has("bea") or b.staff.busy("bea") or b.staff.p.bea.state in ["break", "away"]: return {}
		var o := []
		for m: String in BossUpkeep.M:
			var k: Array = BossUpkeep.M[m]; if k[2] != "tech" or not PART.has(k[3]) or b.upkeep.stock[k[3]] <= 0 or b.upkeep.condition(m) > 58.0 or b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == m and s.state in ["planned", "walking", "working"]) or b.incidents.list.any(func(i: Dictionary) -> bool: return i.system == m) or not b.upkeep.check(m, b.time + 300.0, "bea").ok: continue
			o.append([b.upkeep.condition(m), m])
		if o.is_empty(): return {}
		o.sort_custom(func(l: Array, r: Array) -> bool: return l[0] < r[0]); var id_: String = o[0][1]
		return {"party": "own:bea", "ref": {"machine": id_, "person": "bea"}, "by": b.time + 2100.0, "x": {"min": BossUpkeep.M[id_][1], "part": BossUpkeep.M[id_][3], "worn": o[0][0]}}
	func _m(r: Dictionary) -> String: return BossUpkeep.say(r.ref.machine)
	func _it(r: Dictionary, one: String, many: String) -> String: return many if BossUpkeep.many(r.ref.machine) else one
	func about(r: Dictionary) -> String: return "wants to work on %s" % _m(r)
	func thing(r: Dictionary) -> String: return _m(r)
	func opening(r: Dictionary) -> Array: var n: String = PART[r.x.part]; var m: String = min_(r.x.min * 60.0); return ["The %s for %s %s here. Give me %s tonight and %s run till spring. If we wait, I can't promise you anything." % [n, _m(r), "are" if r.x.part == "battery" else "is", m, _it(r, "it'll", "they'll")], "I've got the %s here. %s, that's all I need for %s. But there's no spare while I'm in there." % [n, BossBrain.up(m), _m(r)]]
	func asks(_r: Dictionary) -> Array: return [["wait", "What if we wait?"], ["olav", "What does Olav say?", true], ["tired", "When did you last sit down?"]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"wait": return "Then I'd sleep with my shoes on." if r.x.worn < 35.0 else "It could last a week. It could last till ten."
			"olav": return "Olav says it'll do another week. He says that about everything. He said it about his car."
		return "At noon. Why, do I look it?" if b.staff.p.bea.tired > 40.0 else "I'm fine. I had soup."
	func _terms(r: Dictionary, who: String, due: float) -> Dictionary: return {"what": "machine", "id": r.ref.machine, "machine": r.ref.machine, "who": who, "t": b.time, "due": due, "text": "%s at %s by %s" % ["Bea" if who == "bea" else b.staff.name_of(who), _m(r), clock(due)]}
	func yes(r: Dictionary) -> Dictionary: return {"note": BossUpkeep.M[r.ref.machine][4], "terms": _terms(r, "bea", r.by), "say": "Thank you. Just tell me when."}
	func buts(r: Dictionary) -> Array:
		var o := [{"id": "late", "label": "Yes, but later tonight.", "note": "Until then it runs as it is", "terms": _terms(r, "bea", r.by + 3600.0), "say": "Okay. Later. I'll put a bucket under it. That was a joke."}]
		if b.staff.p.has("olav"): o.append({"id": "olav", "label": "Yes, but let Olav do it.", "note": "Bea can sit down. It's her machine, though", "terms": _terms(r, "olav", r.by), "say": "Olav. Fine. Tell him not to use the big hammer."})
		return o
	func hands(_r: Dictionary) -> Array: return ["bea"]
	func on_yes(r: Dictionary) -> void: if r.but == "olav": var x: Dictionary = b.staff.p.bea; x.mood = maxf(0.0, x.mood - 5.0)
	func act(r: Dictionary, _who: String) -> bool:
		for m: float in [2.0, 8.0, 15.0, 22.0]: if b.time + m * 60.0 < r.terms.due and b.upkeep.check(r.ref.machine, b.time + m * 60.0, r.terms.who).ok: return b.upkeep.plan(r.ref.machine, b.time + m * 60.0, r.terms.who, true).ok
		return false
	func nudge(r: Dictionary) -> Array: return ["Is tonight still on? For %s, I mean." % _m(r), "I'm still carrying the %s for %s around." % [PART[r.x.part], _m(r)]]
	func thanks(r: Dictionary) -> Array: return ["I'm at %s. You won't hear from %s again this year." % [_m(r), _it(r, "it", "them")], "I've got %s open in front of me. Finally." % _m(r)]
	func alone(r: Dictionary) -> String: q._last.own = b.time + 7200.0; b.upkeep.wear(r.ref.machine, 5.0); return "I've put the %s for %s back on the shelf. You know where to find me." % [PART[r.x.part], _m(r)]
	func on_no(_r: Dictionary) -> void: q._last.own = b.time + 3600.0
	func after_no(_r: Dictionary) -> Array: return ["Okay. You're the boss. I've written it down.", "Fine. I'll keep the part warm."]
