extends RefCounted
## Requests about planes at their gates: a tight connection, a captain's last hour, who is first at the fuel truck, eleven horses. All of them are about flights that stand or come here now.

const P := Aircraft.Phase

# ================================================================== somebody has to change planes
class Connect extends BossRequestKind:
	const WALK := 480.0                      ## s from one door to the other, with bags and children
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); plane = true; easy = true; weight = 1.2; points = 0.2      # the plane that waits has earned the rest already (BossGates.hold)
	func find() -> Dictionary:
		var o := []
		for i: Dictionary in b.gates._visits:
			if i.kind != "arrival" or i.ac_id == 0 or i.people <= 30 or i.airline == "" or not i.state in ["inbound", "landed"]: continue
			for d: Dictionary in b.gates._visits:
				if d.airline != i.airline or d.people <= 0 or can_wait(d) == null: continue
				var a: Aircraft = Sim.by_id(d.ac_id); var late: float = i.t0 + WALK - a.sched_time; if a.sched_time < Sim.time + 200.0 or late < 150.0 or late > 840.0: continue
				o.append([i, d, late])
		var c: Variant = some(o); if c == null: return {}
		var n: int = b.rng.randi_range(9, 38); return {"party": "airline:" + c[0].airline, "ref": {"cs": c[1].callsign, "cs2": c[0].callsign, "stand": c[1].stand}, "by": bt(c[0].t0 + WALK), "x": {"n": n, "guess": maxi(5, roundi(n * b.rng.randf_range(0.7, 1.3) / 5.0) * 5), "late": c[2], "goes": bt(c[0].t0 + WALK - c[2])}}
	func about(r: Dictionary) -> String: return "%s has a tight connection" % r.ref.cs2
	func _wait(r: Dictionary) -> float: return maxf(2.0, ceilf(r.x.late / 60.0))
	func opening(r: Dictionary) -> Array:
		var n: String = people(r.x.guess); var m: int = int(_wait(r))
		var g := at(r.ref.cs, r.ref.stand); return ["I've got %s on %s running for %s at %s. Can it wait? %d minutes, please. It's the last one tonight." % [n, r.ref.cs2, r.ref.cs, g, m], "%s is late, and %s on it have to change to %s at %s. Give me %d minutes on that one." % [r.ref.cs2, n, r.ref.cs, g, m], "Can you keep %s at %s for me? %d minutes. %s are changing from %s, and they'd never make it." % [r.ref.cs, g, m, BossBrain.up(n), r.ref.cs2]]
	func asks(_r: Dictionary) -> Array: return [["sure", "Where are they now?", true], ["many", "How many is it really?"], ["no", "And if it leaves on time?"]]
	func reply(r: Dictionary, a: String) -> String:
		var v := BossPromise.visit(b, {"cs": r.ref.cs2})
		match a:
			"sure": return "They're not down yet. At the gate at %s, if nothing happens." % b.clock(bt(v.t0)) if not v.is_empty() and v.state == "inbound" else "They've landed. They're rolling to %s." % (BossPromise.spot(v.stand) if not v.is_empty() else "the gate")
			"many": return "I said %d. The list says %d. Some of them may be asleep." % [r.x.guess, r.x.n] if r.x.guess != r.x.n else "%d. I've counted them twice." % r.x.n
		return "Then I need %d beds, and nobody in this town has %d beds." % [r.x.n, r.x.n]
	func yes(r: Dictionary) -> Dictionary: return {"note": "%s leaves %d min later" % [r.ref.cs, int(_wait(r))], "terms": {"what": "wait", "cs": r.ref.cs, "until": r.by, "due": r.by, "n": 0, "text": "%s waits until %s" % [r.ref.cs, clock(r.by)]}, "say": _some_yes(r)}
	func _some_yes(r: Dictionary) -> String: return "You're wonderful. You hold %s, and I tell them to run." % r.ref.cs if q.trust(r.party) > 60.0 else "Okay. You hold %s until %s, and I tell the passengers." % [r.ref.cs, clock(r.by)]
	func buts(r: Dictionary) -> Array:
		var o := []; var half := int(_wait(r) * 0.6); var t: float = r.by - r.x.late + half * 60.0
		if half >= 2: o.append({"id": "less", "label": "Yes, but %d minutes, no more." % half, "note": "The slow ones stay here", "terms": {"what": "wait", "cs": r.ref.cs, "until": t, "due": t, "n": int(r.x.n * 0.45), "text": "%s waits until %s" % [r.ref.cs, clock(t)]}, "gain": 3.0, "say": "Then the slow ones miss it. Better than all of them."})
		var g := _near(r); if g != "": o.append({"id": "near", "label": "I'll bring them next door, to gate %s." % g, "note": "Then %s must not leave early" % r.ref.cs, "need": 25.0, "terms": {"what": "stand", "cs": r.ref.cs2, "kinds": ["gate"], "list": _close(r), "due": r.by - WALK + 60.0, "text": "%s comes to a gate beside %s" % [r.ref.cs2, r.ref.cs]}, "say": "Next door? That could just work. They'll have to run anyway."})
		return o
	func _close(r: Dictionary) -> Array: var v := BossPromise.visit(b, {"cs": r.ref.cs}); return [] if v.is_empty() else BossPromise.near(v.stand, 130.0)
	func _near(r: Dictionary) -> String:
		if r.x.late > 540.0: return ""                     # the shorter way does not save that much
		var v := BossPromise.visit(b, {"cs": r.ref.cs2}); if v.is_empty() or v.state != "inbound": return ""
		var l := _close(r); if l.has(v.stand): return ""
		for s: String in l: var c: Dictionary = b.gates.can_use(v.key, s); if c.ok and c.late_s <= 0.0 and b.w.at_stand(s) == null: return s
		return ""
	func hands(_r: Dictionary) -> Array: return ["ramp", "liaison"]
	func act(r: Dictionary, _who: String) -> bool:
		var a: Aircraft = Sim.find(r.ref.cs); if a == null or a.phase != P.PARKED: return false
		var s: float = r.terms.until - bt(a.sched_time); return s <= 0.0 or b.gates.hold("ac%d" % a.id, ceili(s / 60.0), true).ok
	func too_late(r: Dictionary) -> String: return "Too late. %s has just closed its doors and gone. I'll look for beds." % r.ref.cs if rolls(r) else ""
	func nudge(r: Dictionary) -> Array: return ["My board still says %s leaves on time. You said it waits." % r.ref.cs, "%s is closing its doors, they say. You promised me." % r.ref.cs]
	func thanks(r: Dictionary) -> Array:
		# he has waited as long as he had promised, and the other plane has still not come
		var o: Aircraft = Sim.find(r.ref.cs2); if o != null and not o.on_ground: return ["You held %s, and %s still isn't down. They've missed it. That's not on you." % [r.ref.cs, r.ref.cs2], "%s had to go. %s is still in the air. You waited, and I won't forget it." % [r.ref.cs, r.ref.cs2]]
		if o != null and o.is_arrival and o.phase != P.ARRIVED and o.phase != P.PARKED: return ["%s has only just landed. Nobody runs that fast. But you did hold %s." % [r.ref.cs2, r.ref.cs]]
		var left: int = r.terms.get("n", 0); if left > 0: return ["%d made it onto %s, %d didn't. They'll live." % [r.x.n - left, r.ref.cs, left]]
		return ["They're on %s. All of them%s. Thank you." % [r.ref.cs, ", %d in the end" % r.x.n if r.x.guess != r.x.n else ""], "The last one's through the door of %s. I owe you one." % r.ref.cs, "They made it onto %s. One of them ran in socks." % r.ref.cs]
	func alone(r: Dictionary) -> String:
		b.day.spend(3.0, "Hotel rooms for %s" % r.ref.cs2)
		if b.rng.randf() < (0.3 if q.trust(r.party) > 40.0 else 0.6) and b.incidents.can("crowd"): b.incidents.later("crowd", b.rng.randf_range(120.0, 420.0))
		return "%s is gone. I've got %d people at the gate looking at an empty window." % [r.ref.cs, r.x.n]
	func after_no(_r: Dictionary) -> Array: return ["Okay. Then I'll look for beds.", "I had to ask. I'll tell them before they start running.", "Fine. I'll tell them there's no hurry now."]
	func on_no(r: Dictionary) -> void: if r.state != "let_go" and b.rng.randf() < 0.15 and b.incidents.can("crowd"): b.incidents.later("crowd", b.rng.randf_range(500.0, 900.0))

# ================================================================== the captain may not fly any longer
class Hours extends BossRequestKind:
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); plane = true; fig = "on_time"; weight = 1.1
	func find() -> Dictionary:
		var o := []
		for v: Dictionary in b.gates._visits:
			var a := can_wait(v); if a == null or v.people <= 0 or v.airline == "" or v.late_s < 420.0 and a.sched_time - Sim.time > 900.0: continue
			var u: Dictionary = b.ramp.turn_of(v.key); if u.is_empty() or b.ramp.missing(u) == "": continue
			var s: float = maxf(b.ramp.ready_in(u), a.sched_time - Sim.time); if s > 1300.0: continue
			o.append([v, s])
		var c: Variant = some(o); if c == null: return {}
		return {"party": "airline:" + c[0].airline, "ref": {"cs": c[0].callsign, "stand": c[0].stand}, "by": b.time + clampf(c[1] * b.rng.randf_range(1.05, 1.35) + 240.0, 660.0, 1560.0), "x": {"late": c[0].late_s, "extend": b.rng.randf() < 0.35}}
	func about(r: Dictionary) -> String: return "the crew of %s runs out of hours" % r.ref.cs
	func opening(r: Dictionary) -> Array: var g := at(r.ref.cs, r.ref.stand); return ["The crew on %s at %s runs out at %s. If she isn't rolling by then, that plane sleeps on your gate." % [r.ref.cs, g, clock(r.by)], "%s, %s. My captain's been up since four. After %s she isn't allowed to fly any more." % [r.ref.cs, g, clock(r.by)], "I need %s off %s by %s. Not for me, for the crew. That's when their hours end." % [r.ref.cs, g, clock(r.by)]]
	func asks(_r: Dictionary) -> Array: return [["extend", "Can't the captain stay longer?", true], ["sure", "How sure is that time?"], ["else", "Is there another crew?"]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"extend": return "The captain could stay longer. She's already told me no once tonight." if not r.x.extend else "The captain might give us ten minutes more. Ask her nicely, not me."
			"sure": return "It's a law, not a feeling. %s, wheels rolling." % clock(r.by)
		return "At home, in bed. Fifty minutes, if they pick up."
	func yes(r: Dictionary) -> Dictionary: return {"note": "Others may wait for their fuel", "terms": {"what": "leave", "cs": r.ref.cs, "due": r.by, "text": "%s rolls by %s" % [r.ref.cs, clock(r.by)]}, "say": "Thank you. I'll tell the captain to stay in her seat, and you get %s rolling." % r.ref.cs}
	func buts(r: Dictionary) -> Array: return [{"id": "crew", "label": "Yes, but wake the other crew too.", "note": "They pay for two crews. And she won't stay a minute longer then", "need": 25.0, "refuse": "Two crews for one plane? They'd have my head.", "terms": {"what": "leave", "cs": r.ref.cs, "due": r.by, "spare": r.by + 2400.0, "text": "%s rolls by %s" % [r.ref.cs, clock(r.by)]}, "gain": 3.0, "say": "Two crews for one plane. All right, I'll wake them. But then she goes home on the minute."}]
	func on_yes(r: Dictionary) -> void: if r.but == "crew": r.x.extend = false
	func hands(_r: Dictionary) -> Array: return ["ramp", "liaison"]
	func act(r: Dictionary, who: String) -> bool:
		var k := key_of(r.ref.cs); if k == "": return false
		var u: Dictionary = b.ramp.turn_of(k); var ok: bool = b.ramp.first(k).ok or not u.is_empty() and b.ramp.missing(u) == ""; var a: Aircraft = Sim.find(r.ref.cs)
		if ok and who == "ramp" and not u.is_empty() and maxf(b.ramp.ready_in(u), a.sched_time - Sim.time) > r.due - b.time - 60.0: b.gates.hurry(k, true)      # he sees it will be tight: the last bags stay
		if ok and a.sched_time - Sim.time > r.due - b.time - 120.0: a.sched_time = Sim.time + maxf(60.0, r.due - b.time - 150.0); a.tags.call_at = minf(a.tags.get("call_at", INF), a.sched_time)
		return ok
	## The captain may stretch it once, when she sees that it is nearly done. Nobody else can
	func step(r: Dictionary, _dt: float) -> void:
		if not r.x.extend or r.x.has("used") or b.time < r.due - 5.0: return
		var a: Aircraft = Sim.find(r.ref.cs); if a == null or a.phase != P.PARKED: return
		var u: Dictionary = b.ramp.turn_of("ac%d" % a.id); r.x.used = true; if u.is_empty() or b.ramp.ready_in(u) < 480.0: r.due += 600.0; q._tells(r, "The captain of %s gives you ten more minutes. Because it's you. Not eleven." % r.ref.cs)
	func too_late(r: Dictionary) -> String: return "%s is rolling already. The captain made it by herself." % r.ref.cs if rolls(r) else ""
	func nudge(r: Dictionary) -> Array: return ["The captain of %s has taken her shoes off already. That's a bad sign." % r.ref.cs, "%s is still on the gate. The clock's running, you know." % r.ref.cs]
	func thanks(r: Dictionary) -> Array: return ["%s is rolling, with time left. Thank you." % r.ref.cs, "%s is on its way. The captain says hello." % r.ref.cs]
	func late(r: Dictionary) -> Array: return ["The captain of %s stretched it for you. Don't ask her twice." % r.ref.cs]
	func alone(r: Dictionary) -> String:
		var a: Aircraft = Sim.find(r.ref.cs); if a == null: return ""
		if r.terms.has("spare"): a.sched_time = maxf(a.sched_time, Sim.time + maxf(300.0, r.terms.spare - b.time)); a.tags.call_at = a.sched_time - 60.0; b.gates.why[a.id] = "Waits for a new crew"; return "The crew of %s is out of hours. The other one's on the road, %s or so." % [r.ref.cs, clock(r.terms.spare)]
		if b.incidents.can("flight_crew"): b.incidents.start("flight_crew", {"stand": a.stand, "callsign": a.callsign, "ac_id": a.id})
		else: b.w.delay(a, 2700.0); b.gates.why[a.id] = "Its crew has gone home"
		return "That's it for %s. The captain's packed her bag, and the plane's all yours now." % r.ref.cs
	func after_no(r: Dictionary) -> Array: return ["Then get used to that plane. It'll be there in the morning.", "Okay. I'll ring the hotel. For all of them."]
	func on_no(r: Dictionary) -> void:
		var a: Aircraft = Sim.find(r.ref.cs); if a != null and a.phase == P.PARKED: b.incidents.later("flight_crew", maxf(60.0, r.by - b.time), [], {"stand": a.stand, "callsign": a.callsign, "ac_id": a.id}) if b.rng.randf() < 0.4 else null

# ================================================================== everybody wants the fuel truck
class Fuel extends BossRequestKind:
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); plane = true; easy = true; fig = "on_time"; points = 0.3
	func _line() -> Array: return b.ramp._queue("fuel").filter(func(u: Dictionary) -> bool: return Sim.by_id(u.id) != null)
	func find() -> Dictionary:
		var l := _line(); if l.size() < 2: return {}      # somebody else is first in the queue, that is enough to ask
		var o := l.slice(1).filter(func(u: Dictionary) -> bool: var a: Aircraft = Sim.by_id(u.id); return a.airline != "" and a.pax > 0 and not u.first)
		var u: Variant = some(o); if u == null: return {}
		var a: Aircraft = Sim.by_id(u.id); var f: Aircraft = Sim.by_id(l[0].id); return {"party": "airline:" + a.airline, "ref": {"cs": a.callsign, "cs2": f.callsign, "stand": a.stand}, "by": b.time + 540.0, "x": {"n": a.pax, "late": maxf(0.0, Sim.time - a.sched_time), "before": l.find(u)}}
	func about(r: Dictionary) -> String: return "%s waits for fuel" % r.ref.cs
	func opening(r: Dictionary) -> Array:
		var w: String = "%s late already" % min_(r.x.late) if r.x.late > 240.0 else "and the kids are getting loud"
		var g := at(r.ref.cs, r.ref.stand); return ["%d people on %s at %s, %s. Could the fuel truck come to us first? Just this once." % [r.x.n, r.ref.cs, g, w], "We're on %s at %s and there's no truck in sight. Can you put us in front? Just today." % [r.ref.cs, g], "%s at %s needs fuel and nothing else. If the truck came now, we'd be out of your way." % [r.ref.cs, g]]
	func asks(_r: Dictionary) -> Array: return [["tomas", "Did you ask Tomas?", true], ["who", "Who has to wait then?"], ["why", "Why are you late?"]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"tomas": return "Tomas says everybody gets fuel in the order they leave. So I'm asking you."
			"who": return "I think %s is next. I don't know them. I'm sure they're nice." % r.ref.cs2
		return "It came in late. Then the cleaners were late. Then it was us." if r.x.late > 60.0 else "We're not. Not yet. That's why I'm calling now."
	func yes(r: Dictionary) -> Dictionary: return {"note": "%s waits longer, and Tomas has said no already" % r.ref.cs2 if "tomas" in r.told else "%s waits longer" % r.ref.cs2, "terms": {"what": "first", "cs": r.ref.cs, "job": "fuel", "due": r.by, "text": "%s gets fuel before the others" % r.ref.cs}, "say": "Great. Then tell your people, please: %s first." % r.ref.cs}
	func buts(r: Dictionary) -> Array:
		if r.x.before < 2: return []
		return [{"id": "second", "label": "Yes, but after %s." % r.ref.cs2, "note": "Later, and nobody has to give up his truck", "need": 20.0, "on_yes": false, "terms": {"what": "first", "cs": r.ref.cs, "job": "fuel", "due": r.by + 420.0, "text": "%s gets fuel after %s" % [r.ref.cs, r.ref.cs2]}, "gain": 3.0, "say": "Second is better than fifth. All right."}]
	func hands(_r: Dictionary) -> Array: return ["ramp", "liaison"]
	func on_yes(r: Dictionary) -> void: b.say("ramp", q._form("jealous", ["%s? So I'm the one who says no, and you're the one who says yes. Great.", "%s asked me ten minutes ago, and I said no. Now I look like a fool.", "%s first? I had an order out here. Now we've got yours."]) % r.ref.cs, "radio"); var x: Dictionary = b.staff.p.ramp; x.bond = maxf(0.0, x.bond - 3.0); x.mood = maxf(0.0, x.mood - 4.0)
	func act(r: Dictionary, who: String) -> bool:
		if who == "ramp" and b.staff.p.ramp.bond < 75.0: var x: Dictionary = b.staff.p.ramp; x.bond = minf(100.0, x.bond + 1.0); return false      # it was his no, and it stays his no
		var k := key_of(r.ref.cs); if k == "": return false
		if who == "liaison": on_yes(r)
		return b.ramp.first(k).ok
	func too_late(r: Dictionary) -> String:
		if rolls(r): return "%s is rolling. It got its fuel without us two." % r.ref.cs
		return "There's the truck for %s. Never mind." % r.ref.cs if BossPromise.look(b, yes(r).terms, r.x).state == "done" else ""
	func nudge(r: Dictionary) -> Array: return ["The truck just drove past %s. Waved, even." % r.ref.cs, "Still no fuel on %s. You did say first." % r.ref.cs]
	func thanks(r: Dictionary) -> Array: return ["There's the truck for %s. Thank you. I won't make a habit of it." % r.ref.cs, "The hose is on at %s. You're a star." % r.ref.cs]
	func alone(r: Dictionary) -> String: return "Forget the fuel for %s. We'll wait like everybody else. I'll remember it, though." % r.ref.cs
	func after_no(_r: Dictionary) -> Array: return ["That's what the other one said too.", "Worth a try. Okay."]

# ================================================================== eleven horses
class Horses extends BossRequestKind:
	const N := 11
	const NERVES := 1500.0                   ## s behind closed doors until somebody gets kicked
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); small = true; weight = 0.9
	func _cargo(kinds := ["cargo"], v := {}) -> Array: return Airport.stands.keys().filter(func(s: String) -> bool: return Airport.stands[s].kind in kinds and int(Airport.stands[s].size) >= int(v.get("size", 4)))
	func find() -> Dictionary:
		if b.w.tr == null or b.incidents.running("ill_person"): return {}
		for v: Dictionary in b.gates._visits:
			if v.kind != "arrival" or not v.airline in ["VTX", "NVC"] or v.ac_id == 0 or v.stand == "" or v.state != "inbound" or v.t0 < Sim.time + 480.0 or v.t0 > Sim.time + 2520.0: continue      # only a flight that has its number
			return {"party": "airline:" + v.airline, "ref": {"cs": v.callsign, "stand": v.stand, "key": v.key, "type": v.type, "from": v.callsign.trim_prefix("Flight from ")}, "by": bt(v.t0) + 420.0}
		return {}
	func _visit(r: Dictionary) -> Dictionary: return BossPromise.visit(b, r.ref)
	func _name(r: Dictionary) -> String: return r.ref.cs if r.ref.cs != "" else "the %s from the %s" % ["767" if r.ref.type == "B763" else r.ref.type, str(r.ref.from).trim_prefix("the ")]
	func about(r: Dictionary) -> String: return "animals on %s" % _name(r)
	func _in(r: Dictionary) -> String: var v := _visit(r); return min_(maxf(60.0, v.t0 - Sim.time)) if not v.is_empty() else "half an hour"
	func opening(r: Dictionary) -> Array: var g := at(r.ref.cs, r.ref.stand); return ["I've got eleven horses on %s. We're down for %s, in %s, and they have to be off that plane fast. Can you keep us a cargo stand?" % [r.ref.cs, g, _in(r)], "Listen, %s has horses in it. Eleven. You've put us on %s, in %s. I need one where a truck can get next to it." % [r.ref.cs, g, _in(r)]]
	func asks(_r: Dictionary) -> Array: return [["long", "How long can they stand it?"], ["truck", "Who fetches them?", true], ["vet", "Is there a vet?"]]
	func reply(_r: Dictionary, a: String) -> String:
		match a:
			"long": return "Twenty-five minutes with the doors shut. Then somebody gets kicked."
			"truck": return "My own truck fetches them. It comes to your west gate, and somebody has to let it in and lead it."
		return "He's on his way. He says. He says that every time."
	func _terms(r: Dictionary, kinds: Array, text: String) -> Dictionary: return {"what": "stand", "cs": r.ref.cs, "key": r.ref.key, "kinds": kinds, "list": [], "apart": 0.0, "truck": true, "due": r.by, "text": text}
	func yes(r: Dictionary) -> Dictionary:
		var full: int = _cargo().filter(func(s: String) -> bool: return b.w.at_stand(s) != null).size(); return {"label": "Yes, on a cargo stand.", "note": "%d of %d are taken now" % [full, _cargo().size()] if full > 0 else "", "terms": _terms(r, ["cargo"], "a free cargo stand for %s" % ("the horses" if r.ref.cs == "" else r.ref.cs)), "say": "Good. Tell me which stand as soon as you know."}
	func buts(r: Dictionary) -> Array: return [{"id": "gate", "label": "Yes, but at a big gate, not on cargo.", "note": "A gate less until they are gone", "terms": _terms(r, ["gate"], "a big gate for the horses"), "say": "Between the holiday planes? The horses won't mind. The holiday people will take pictures."}]
	func hands(_r: Dictionary) -> Array: return ["ramp", "liaison"]
	func act(r: Dictionary, _who: String) -> bool:
		var v := _visit(r); if v.is_empty(): return false
		if BossPromise.good_stand(b, r.terms, v.stand) and v.clash == "" and (b.w.at_stand(v.stand) == null or v.t0 > Sim.time + 1200.0): return true
		for s: String in _cargo(r.terms.kinds, v): if s != v.stand and b.w.at_stand(s) == null: var c: Dictionary = b.gates.can_use(v.key, s); if c.ok and c.late_s <= 0.0: return b.gates.move(v.key, s, true).ok
		for s: String in _cargo(r.terms.kinds, v):          # none is free: something has to be towed away
			var o: Aircraft = b.w.at_stand(s); if o == null or o.phase != P.PARKED or o.sched_time < Sim.time + 600.0: continue
			for t: Dictionary in b.gates.best("ac%d" % o.id, 3): if b.w.at_stand(t.stand) == null: b.gates.tow("ac%d" % o.id, t.stand, true); return true
		return BossPromise.good_stand(b, r.terms, v.stand)
	## The truck stands at the west gate a little before the plane, and Karim lets it in when he has a hand free
	func step(r: Dictionary, _dt: float) -> void:
		var v := _visit(r); if v.is_empty(): return
		if v.ac_id != 0 and r.ref.cs == "": r.ref.cs = v.callsign; r.terms.cs = v.callsign
		if v.state == "here" and not r.x.has("doors"): r.x.doors = b.time + NERVES
		if r.x.get("truck_in", false) or v.state != "here" and v.t0 > Sim.time + 420.0: return
		if not r.x.has("truck_t"): r.x.truck_t = b.time
		if not b.staff.busy("guard") and b.time - r.x.truck_t > 45.0: r.x.truck_in = true; b.say("guard", "The horse truck's in. I'm driving ahead of it.", "radio")
		elif not r.x.has("truck_said") and b.time - r.x.truck_t > 100.0: r.x.truck_said = true; q._tells(r, "My truck's at your west gate and nobody lets it in!")
	func too_late(r: Dictionary) -> String: return "It's at %s, and the horses are coming off already. We'll manage." % stands(r) if stands(r) != "" else ""
	func nudge(r: Dictionary) -> Array: return ["Lou again. %s still has no stand I can get a horse out on. The pilot's asking." % _name(r), "I still don't have a stand for %s. Horses can't read a clock, you know." % _name(r)]
	func thanks(_r: Dictionary) -> Array: return ["All eleven horses are on the truck. One of them ate the driver's hat.", "The horses are off, and nobody got kicked. Thank you."]
	func alone(r: Dictionary) -> String:
		if b.incidents.can("ill_person"): b.incidents.later("ill_person", b.rng.randf_range(20.0, 90.0))
		var v := _visit(r); if q.trust(r.party) < 40.0 and b.incidents.can("press"): b.incidents.later("press", 600.0)
		return "It's too long! They're kicking the walls in there, and a groom's hurt. I asked you for one stand." if not v.is_empty() and v.state == "here" else "I'm sending the horses to Port Alder. Four hours on the road, all eleven."
	func after_no(_r: Dictionary) -> Array: return ["You're saying no to eleven horses. All right. They'll go wherever you put us, then.", "Then it's whatever stand we get. Pray for the groom."]
