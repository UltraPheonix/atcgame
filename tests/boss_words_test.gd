extends "res://tests/boss_logic_test.gd"
## What is said, asked and written must be so: who has landed, who stands at the gate, how far it is, what Center agrees to and until when. Every part of it has been wrong once.
##   --words_only=fewer,engines
const WORDS := ["fewer", "warning", "engines", "landed", "gate", "leave", "walk", "calls", "own", "early", "one_name", "many", "longer", "nobody", "asks", "log", "place", "himself"]

func run() -> Array: return await play("words_only", WORDS)
func since(n: int) -> Array: return said.slice(n)
func by(n: int, who: String) -> Array: return since(n).filter(func(l: Array) -> bool: return l[0] == who).map(func(l: Array) -> String: return l[1])

# ------------------------------------------------------------------ Center on the telephone
func _fewer() -> void:
	await begin(); rig.go(60.0); b.runways.rate = 30; var n := said.size(); var r := b.phones.ring("center", "fewer"); rig.go(60.0)
	ok(r.ok and b.runways.rate == 20, "fewer: Center said yes, and it is %d an hour" % b.runways.rate); ok(by(n, "liaison").is_empty(), "fewer: he has Center on the line himself, and Grace asks them once more: %s" % [by(n, "liaison")]); ok(by(n, "center").size() == 1, "fewer: Center says %s" % [by(n, "center")])
	rig.go(700.0); ok(b.runways.rate == 20, "fewer: after 13 minutes it is %d again" % b.runways.rate); await again(); rig.go(240.0)
	ok(b.runways.rate == 30, "fewer: fifteen minutes were agreed, and after 17 it is still %d an hour" % b.runways.rate); ok(by(0, "center").size() == 1, "fewer: nobody says that the time is up: %s" % [by(0, "center")])
	# whatever he orders meanwhile stays
	b.phones.ring("center", "fewer"); rig.go(10.0); b.runways.set_rate(26); rig.go(1000.0); ok(b.runways.rate == 26, "fewer: he asked for 26 meanwhile, and got %d" % b.runways.rate)
	# more, with one runway: no, and once
	for shut: bool in [true, false]:
		await begin(); rig.go(60.0); b.runways.rate = 20; if shut: b.runways.close("09L/27R", 0, "", true)
		n = said.size(); r = b.phones.ring("center", "more"); rig.go(90.0); var l := by(n, "center") + by(n, "liaison"); ok(l.size() == 1, "fewer: more planes, and they answer %s" % [l]); ok((b.runways.rate == 20) == shut and r.ok == not shut, "fewer: %s, “%s”, and it is %d an hour" % ["one runway" if shut else "both runways", r.text, b.runways.rate])

## The weather office has put a warning out: Center sends fewer, and as many as before when it is over
func _warning() -> void:
	for how: String in ["yes", "quiet", "alone"]:
		await begin({"seed": 12, "weather": "fair"}); rig.go(60.0); b.runways.rate = 30; var k: BossRequestKind = q.kinds.hunch; var r := {}
		for n in 400:
			var f := k.find(); if not f.is_empty(): f.x.real = false; r = {"id": 99, "party": f.party, "ref": f.ref, "x": f.x, "terms": {}, "by": b.time + 1200.0, "but": "quiet" if how == "quiet" else "", "told": [], "asked": []}; break
		if r.is_empty(): ok(false, "warning: the weather office never calls"); return
		if how == "yes": k.on_yes(r)
		elif how == "alone": k.alone(r)
		else: r.terms = k.buts(r)[0].terms; k.act(r, "boss")
		rig.go(60.0); ok(b.runways.rate < 30, "warning, %s: Center sends %d an hour" % [how, b.runways.rate]); var n := said.size(); rig.go(300.0); if how == "yes": var t: float = r.by - b.time; await again({"weather": "fair"}); r.by = b.time + t; n = 0
		b.w.close_runway("09L/27R", "x", "Closed"); rig.go(r.by - b.time + 960.0); ok(b.runways.rate < 30, "warning, %s: one runway is closed, and Center sends %d an hour" % [how, b.runways.rate]); b.w.open_runway("09L/27R", "x"); rig.go(120.0)
		ok(b.runways.rate == 30, "warning, %s: it has never come, and half an hour later it is still %d an hour" % [how, b.runways.rate]); ok(by(n, "center").size() == 1, "warning, %s: Center says %s" % [how, by(n, "center")])

# ------------------------------------------------------------------ it lands
func _engines() -> void:
	for kind: String in ["low_fuel", "bird_strike"]: for there: bool in [true, false]:
		await begin(); rig.go(120.0); var got := [{}]; until(func() -> bool:
			if kind == "bird_strike": for a: Aircraft in Sim.aircraft: if a.phase == P.CLIMB: a.pos.y = 600.0      # the planes of this rig stay on the ground
			got[0] = b.incidents.start(kind); return not got[0].is_empty(), 2400.0); var i: Dictionary = got[0]; if i.is_empty(): ok(false, "engines: no %s" % kind); continue
		var need := -1; for k: int in i._needs.size(): if i._needs[k].role == "fire": need = k
		var a: Aircraft = Sim.by_id(i.ref.ac_id); a.tags.total = 9000.0; a.tags.left = 8000.0; a.tags.from = a.pos; a.fuel_min = 200.0; b.incidents.order(i.id, "send:chief", true) if there else b.incidents.order(i.id, "send:elif", true)
		if there: ok(until(func() -> bool: return i.tasks.any(func(t: Dictionary) -> bool: return t.need == need and t.state == "working") or i._needs[need].done, 900.0), "engines: they never get there")
		else: until(func() -> bool: return i._needs[0].done, 300.0) if need != 0 else null; for t: Dictionary in i.tasks: if t.need == need: b.incidents.drop_task(t)
		if not there: i._needs[need].done = false; i._handed = "x"; i._lit = 1e12; i._idle = -1e9
		var n := said.size(); a.on_ground = true; a.gs = 10.0; rig.step(); var t := " / ".join(PackedStringArray(since(n).map(func(l: Array) -> String: return l[1]))); var s: String = i.story.filter(func(e: Dictionary) -> bool: return a.callsign + " is down" in e.text)[-1].text
		ok(a.callsign in t, "engines: which one is down? “%s”" % t); ok(("ngines?" in t) != there, "engines: %s, they %s, and it is said “%s”" % [kind, "stand at the runway" if there else "were never sent", t]); ok(("nobody" in s.to_lower()) != there, "engines: %s, written “%s”" % [kind, s])

## It stands: nobody speaks as if it were still in the air, nobody clears the way for it any more, and it ends when the engines have been there
func _landed() -> void:
	for kind: String in ["low_fuel", "bird_strike"]: for sent: bool in [true, false]:
		await begin(); rig.go(120.0); var got := [{}]
		until(func() -> bool:
			if kind == "bird_strike": for a: Aircraft in Sim.aircraft: if a.phase == P.CLIMB: a.pos.y = 600.0
			got[0] = b.incidents.start(kind); return not got[0].is_empty(), 2400.0)
		var i: Dictionary = got[0]; if i.is_empty(): ok(false, "landed: no %s" % kind); continue
		i._handed = "x"; i._lit = 1e12; i._idle = -1e9; var a: Aircraft = Sim.by_id(i.ref.ac_id); a.tags.total = 9000.0; a.tags.left = 8000.0; a.tags.from = a.pos; a.fuel_min = 200.0; rig.go(20.0); a.on_ground = true; a.gs = 10.0; rig.step()
		var n := said.size(); var m: int = i.story.size(); if sent: b.incidents.order(i.id, "send:chief", true)
		until(func() -> bool: i._idle = -1e9; return i.state == "closed", 900.0); var l: Array = since(n).map(func(e: Array) -> String: return e[1]) + i.story.slice(m).map(func(e: Dictionary) -> String: return e.text)
		for t: String in l: ok(not t in i._k.say, "landed: %s is down, and somebody says “%s”" % [i.ref.callsign, t])
		if sent: ok(i.state == "closed", "landed: %s is down, the engines are there, and it is still open: %s" % [i.ref.callsign, i.tasks.map(func(q: Dictionary) -> String: return "%s %s %.0f" % [q.who, q.state, q.left]) + [i._needs, i.stage]])
		else: ok(i._worst > 0, "landed: it does not get worse (%d, %s)" % [i.stage, l])

# ------------------------------------------------------------------ which plane, which gate
func _gate() -> void:
	await begin({"traffic": 1.0}); rig.go(120.0); var o: Aircraft = null; for a: Aircraft in b.w.parked(): if Airport.stands[a.stand].kind == "gate" and a.airline != "": o = a
	var x := [null]; until(func() -> bool: x[0] = Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.is_arrival and not a.on_ground and a.airline != "" and AircraftTypes.get_type(a.type).size <= Airport.stands[o.stand].size).front(); return x[0] != null, 1500.0); var a: Aircraft = x[0]; if a == null or o == null: ok(false, "gate: no planes"); return
	o.sched_time += 9000.0; o.tags.call_at = o.sched_time; a.stand = o.stand; rig._to(a, P.TAXI_IN, 200.0); a.on_ground = true; a.gs = 10.0; var n := said.size(); until(func() -> bool: return b.incidents.running("gate_blocked"), 30.0)
	var l := b.incidents.list.filter(func(i: Dictionary) -> bool: return i.kind == "gate_blocked"); if l.is_empty(): ok(false, "gate: two planes for %s, and nobody says so" % o.stand); return
	var t: String = l[0].title; ok(t.begins_with(o.callsign + " is still on") and t.contains(a.callsign), "gate: %s stands there, %s waits for it: “%s”" % [o.callsign, a.callsign, t])
	for e: Array in since(n): if " is down" in e[1]: ok(a.callsign + " is down" in e[1], "gate: %s has just landed, and it is said “%s”" % [a.callsign, e[1]])
	for k: Variant in BossPhrases.AGAIN.gate_blocked: for p: Variant in BossPhrases.AGAIN.gate_blocked[k]: ok(not "{Cs} is down" in str(p), "gate: the plane that stands there is said to be down: “%s”" % str(p))
	# by itself: if it names one that waits, that one is really meant for this gate
	for seed_: int in [3, 4, 5]:
		await begin({"seed": seed_, "traffic": 1.0}); rig.go(300.0); var i := b.incidents.start("gate_blocked"); if i.is_empty(): continue
		var w: Aircraft = Sim.by_id(int(i.ref.get("waiting", 0))); var h: Aircraft = Sim.by_id(int(i.ref.ac_id)); ok(h != null and h.phase == P.PARKED and i.title.begins_with(h.callsign), "gate: %s, and %s stands there" % [i.title, h.callsign if h != null else "nobody"]); ok(w == null or w.stand == h.stand and w.callsign in i.title, "gate: “%s”, and %s is meant for %s" % [i.title, w.callsign if w != null else "", w.stand if w != null else ""])
func _walk() -> void:
	await begin({"traffic": 1.0}); rig.go(120.0); var seen := {}
	for v: Dictionary in b.gates._visits.duplicate():
		if v.stand == "" or v.ac_id == 0 or v.state != "inbound" or seen.size() == 3: continue
		for s: String in Airport.stands:
			if Airport.stands[s].kind != "gate" or s == v.stand: continue
			var c := b.gates.can_use(v.key, s); var more := BossAirlines.walk(s) - BossAirlines.walk(b.gates.visit(v.key).stand); var k := "nearer" if more < 0 else ("farther" if more > 1 else "same"); if not c.ok or c.late_s > 0.0 or seen.has(k): continue
			var r := b.gates.move(v.key, s, true); seen[k] = r.text; if k == "farther": ok("%s minutes" % BossPanel.number(more) in r.text, "walk: it is %d minutes farther, and he says “%s”" % [more, r.text])
			else: ok(not "more to walk" in r.text, "walk: gate %s is %d minutes %s, and he says “%s”" % [s, absi(more), k, r.text])
			break
	ok(seen.has("nearer") and seen.has("farther"), "walk: only %s" % [seen.keys()])

# ------------------------------------------------------------------ the answers he gives
func _leave() -> void:
	await begin(); rig.go(30.0); var i := b.incidents.start("server_hang"); i._handed = "x"; i._lit = 1e12; for n in 2: if b.staff.p.olav.task.is_empty(): b.incidents.order(i.id, "send:olav", true)
	until(func() -> bool: return b.staff.p.olav.task.get("state", "") == "working", 600.0)
	b.talk.speak("olav", "drop"); rig.go(8.0); var w: Dictionary = b.talk.waiting.get("olav", {}); ok(not w.is_empty(), "leave: he does not ask"); if w.is_empty(): return
	var go := ""; for o: Dictionary in w.options: ok(not "leave it" in o.label.to_lower(), "leave: “Leave it and come back” was the order, and “%s” means that he goes on" % o.label); if "come back" in o.label.to_lower(): go = o.id
	ok(go != "", "leave: %s" % [w.options.map(func(o: Dictionary) -> String: return o.label)]); if go != "": b.talk.decide("olav", go); rig.go(5.0); ok(b.staff.p.olav.task.is_empty(), "leave: “come back”, and he goes on")
func _calls() -> void:
	await begin(); rig.go(30.0); b.incidents.start("drone"); BossMode.brain = b
	for p: Dictionary in b.phones.book(): ok(not RegEx.create_from_string("more (airfield|ramp|security|controller) from").search(p.name), "calls: “%s”" % p.name)
	b.phones.ring("extra_airfield", "come"); b.phones.ring("extra_ramp", "come"); b.phones.ring("center", "fewer"); b.phones.ring("airline", "news"); b.phones.ring("police", "come"); var r := asked("connect", "later"); if not r.is_empty(): b.phones.call_back(r.id); b.phones.hang_up(r.id)
	rig.go(3.0); var made: Array = b.phones.log.filter(func(e: Dictionary) -> bool: return e.how == "made"); ok(made.size() >= 6, "calls: %d calls" % made.size())
	for e: Dictionary in made: ok(e.get("line", "") != "" and not RegEx.create_from_string("[Ee]xtra |: come|: fewer|: news|: $").search(e.get("line", "")), "calls: on the telephone “%s %s” (%s)" % [e.name, e.text, e.get("line", "")])
	for e: Dictionary in b.clerk.log.filter(func(q: Dictionary) -> bool: return q.cat == "calls" and q.who == "boss"): ok(not RegEx.create_from_string("[Ee]xtra |: come|: fewer|: news|: $").search(e.text), "calls: in the log “%s”" % e.text)

# ------------------------------------------------------------------ what she has in her hand
func _own() -> void:
	await begin(); var k: BossRequestKind = q.kinds.own
	for m: String in BossUpkeep.M:
		var u: Array = BossUpkeep.M[m]; if u[2] != "tech" or not k.PART.has(u[3]): continue
		var r := {"party": "own:bea", "ref": {"machine": m, "person": "bea"}, "x": {"min": u[1], "part": u[3], "worn": 30.0}, "terms": {}, "by": b.time + 900.0, "but": "", "told": [], "asked": []}; var l: Array = k.opening(r) + k.nudge(r) + k.thanks(r) + [k.alone(r), k.about(r), k.yes(r).terms.text]
		for t: String in l:
			ok(not "the generator 1" in t and not "the generator 2" in t and not "batteries for the batteries" in t, "own: “%s”" % t)
			ok(not "cells is" in t and not "batteries is" in t, "own: “%s”" % t); if ["pumps", "batteries", "chillers", "computers", "radios", "hoses"].any(func(w: String) -> bool: return w in t): ok(not "it'll" in t and not "from it" in t and not "where it is" in t, "own: “%s”" % t)
			ok(t[0] == t[0].to_upper() or t == k.about(r) or t == k.yes(r).terms.text, "own: “%s”" % t)
func _early() -> void:
	for h: float in [17.4, 19.2, 23.6, 2.0]:
		await begin({"hour": h, "seed": 11}); rig.go(60.0); var k: BossRequestKind = q.kinds.early; var f := k.find(); if f.is_empty(): continue
		var r := {"party": f.party, "ref": f.ref, "x": f.x, "terms": {}, "by": f.by, "but": "", "told": [], "asked": []}
		for t: String in k.opening(r) + k.asks(r).map(func(a: Array) -> String: return a[1]):
			ok(not "eleven" in t, "early: it is %s, and he says “%s”" % [b.clock(b.time), t]); if "instead of" in t or "wait until" in t: ok(r.x.has("at") and k.clock(r.x.at) in t and r.x.at > b.time + 2700.0 and r.x.at < b.time + 7000.0, "early: it is %s, and he says “%s”" % [b.clock(b.time), t])

# ------------------------------------------------------------------ one runway, one name
func _one_name() -> void:
	await begin(); rig.go(30.0); var l := []; var p := "09L/27R"
	l.append(b.runways.inspect(p, true).text); l.append(b.runways.close(p, 0, "", true).text); for n in 8: l.append(b.runways.shut_words(p)); l.append(b.runways.open(p, true).text); l.append(b.runways.one_runway(p).text); b.w.close_runway(p, "builder", "Builders on it"); l.append(b.runways.open(p, true).text); b.w.open_runway(p, "builder"); b.w.close_runway(p, "work_x", "Closed for a service"); l.append(b.runways.open(p, true).text)
	for t: String in l: ok(not p in t, "one_name: the screen says %s, and he says “%s”" % [BossWorld.rw(p), t])

# ------------------------------------------------------------------ the small ones
func _many() -> void:
	for what: String in ["police", "ambulance"]:
		await begin(); rig.go(30.0); var i := b.incidents.start("stranger" if what == "police" else "ill_person"); b.incidents.order(i.id, "call:" + what, true); if i.services.is_empty(): ok(false, "many: no %s" % what); continue
		var l := []; until(func() -> bool: 
				b.incidents._refresh(i); if not str(i.status) in l: l.append(str(i.status))
				return i.state == "closed" or i.services.is_empty() or i.services[0].state in ["working", "gone"], 900.0); l.append_array(i.story.map(func(e: Dictionary) -> String: return str(e.text)))
		for t: String in l:
			if "olice" in t: ok(not RegEx.create_from_string("[Pp]olice (is|comes|has)\\b").search(t), "many: “%s”" % t)
			elif "mbulance" in t: ok(not RegEx.create_from_string("mbulance (are|come|have)\\b").search(t), "many: “%s”" % t)
		ok(l.any(func(t: String) -> bool: return " here" in t), "many: %s" % [l])
	ok(BossIncidents.SERVICE.buses[0] == "The buses" and BossUpkeep.PART.fan[0] == "Fan motors", "many: “%s is on the way”, “%s have arrived”" % [BossIncidents.SERVICE.buses[0], BossUpkeep.PART.fan[0]])
func _longer() -> void:
	const GOES := {"file": ["motor"], "bolt": ["seal", "filter", "motor"], "crack": ["runway"], "bulb": ["lamp"]}
	await begin(); rig.go(30.0); b.written.connect(func(who: String, t: String, _h: String) -> void: said.append([who, t]))
	for m: String in ["radar_computers", "radio_main", "runway_n", "water", "lifts", "cooling_unit"]:
		b.upkeep.window.jobs.clear(); for k: Dictionary in b.upkeep.slots: k.state = "done"
		var part: String = "runway" if m == "runway_n" else str(BossUpkeep.M[m][3])
		for round_ in 4:
			var n := said.size(); b.upkeep.window._id = round_ + 1; var s := {"id": 900 + round_, "machine": m, "name": BossSystems.S[m][0], "who": "bea", "state": "working", "now": false, "t0": b.time, "t1": b.time + 300.0}; b.upkeep.window.take_for(m, s.id, "bea", 300.0); for j: Dictionary in b.upkeep.window.jobs: j.tell = 200.0
			b.staff.p.bea.task = {"id": 1, "slot": s, "state": "working", "left": 150.0, "work": 300.0, "slow": 1.0, "who": "bea", "need": -1, "job": 0}; b.upkeep.work(1.0); b.staff.p.bea.task = {}; b.upkeep.window.jobs.clear()
			for t: String in by(n, "bea"):
				ok(not ". " in t.left(t.find("longer")) and "longer" in t, "longer: “%s”" % t); for w: String in GOES: if w in t: ok(part in GOES[w], "longer: “%s”" % t)
			ok(by(n, "bea").size() == 1, "longer: %s, and she says %s" % [m, by(n, "bea")])
func _nobody() -> void:
	for kind: String in ["close_call", "low_fog", "holding", "pump_stops"]:
		await begin(); rig.go(60.0); var i := b.incidents.start(kind); if i.is_empty(): ok(false, "nobody: no %s" % kind); continue
		var n: int = b.day.money.size(); b.incidents._others(i); var t: String = " / ".join(PackedStringArray(i.story.map(func(e: Dictionary) -> String: return e.text)) + PackedStringArray(b.day.money.slice(n).map(func(e: Dictionary) -> String: return e.text)))
		ok((" firm" in t) == (kind == "pump_stops"), "nobody: “%s” is over, and it is written: %s" % [i.title, t])
func _asks() -> void:
	for kind: String in ["deer", "server_hang", "cooling_fails", "card_fails"]:
		var seen := {}
		for seed_ in 6:
			await begin({"seed": seed_ + 1}); rig.go(30.0); var i := b.incidents.start(kind); if i.is_empty(): continue
			for k in 40:
				i.erase("asked"); var t := {"need": 0, "left": 200.0, "work": 220.0, "who": "ops1"}; BossOpSmall.maybe(b, i, t); if i.has("asked"): seen[i.asked[0]] = true
			break
		ok(not seen.is_empty(), "asks: nobody ever asks at %s" % kind)
		for t: String in seen: ok(not "nearly done" in t, "asks: 200 s of work are left, and he says “%s”" % t); ok(not "next to it" in t or kind == "card_fails", "asks: “%s” is the work, and he says “%s”" % [BossKinds.K[kind].needs[0][2], t])
func _log() -> void:
	await begin(); rig.go(30.0)
	for o: Array in [["a", "Yes, but in twenty-five minutes."], ["b", "Who are you?"], ["c", "Now!"]]: b.settled.emit({"title": "Mick", "who": "", "options": [{"id": o[0], "label": o[1]}]}, o[0], "boss")
	for e: Dictionary in b.clerk.log: ok(not RegEx.create_from_string("[.?!]\\.$").search(e.text), "log: “%s”" % e.text)
	ok(b.clerk.log.any(func(e: Dictionary) -> bool: return e.text == "Mick: yes, but in twenty-five minutes."), "log: his answer is not there")
func _place() -> void:
	await begin(); rig.go(30.0)
	for s: String in Airport.stands:
		var g: bool = Airport.stands[s].kind == "gate"; for t: String in [b.gates.close(s, 5, "x").text, b.gates.open(s).text]: ok(t.begins_with(("Gate " if g else "Stand ") + s), "place: it is a %s, and she says “%s”" % [Airport.stands[s].kind, t])
func _himself() -> void:
	await begin(); rig.go(30.0); b.phones.ring("extra_controller", "come"); until(func() -> bool: return b.staff.p.has("extra_controller"), 2400.0); if not b.staff.p.has("extra_controller"): ok(false, "himself: Emil never comes"); return
	var l := []; b.event.connect(func(e: Dictionary) -> void: if "corrected" in str(e): l.append(str(e.get("text", e)))); b.staff.seat.TWR = "extra_controller"; b.staff.p.extra_controller.tired = 100.0; b.staff.p.extra_controller.skills.TWR = 0.0
	for k in 4000: if l.is_empty(): b.staff.minute()
	ok(not l.is_empty(), "himself: Emil makes no mistakes"); for t: String in l: if "Emil" in t: ok("himself" in t, "himself: “%s”" % t)
