extends RefCounted
## What an order leaves behind: a promise that is taken back in the middle, a service that is interrupted, an order that cannot work now, a call that is returned too late, an evening that is left and opened again.
## Every part of it has been wrong once, and nobody could undo it from the desk.
##   --logic_only=runway,line,service
const Rig := preload("res://tests/boss_rig_test.gd")
const P := Aircraft.Phase
const PARTS := ["runway", "line", "service", "crew", "feeder", "returned", "bars", "generator", "other_runway", "nothing", "patched", "going", "held", "free", "pavel", "pulled", "rate", "second", "late", "stuck", "sign"]

var fails: Array = []
var rig: Rig
var b: BossBrain
var q: BossRequests
var said: Array = []                     ## [who, text]
func ok(v: bool, t: String) -> void: if not v: fails.append(t)
static func arg(n: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return ""
func run() -> Array: return await play("logic_only", PARTS)
func play(only_: String, parts: Array) -> Array:
	var only := arg(only_).split(",", false)
	for t: String in parts:
		if not only.is_empty() and not t in only: continue
		var n := fails.size(); var t0 := Time.get_ticks_msec(); await call("_" + t); end(); print("  %-12s %s, %.1f s" % [t, "ok" if fails.size() == n else "%d wrong" % (fails.size() - n), (Time.get_ticks_msec() - t0) / 1000.0])
	return fails
func begin(over := {}) -> void:
	end(); rig = Rig.new(); b = await rig.start({"boss_bot": "nothing", "seed": 7, "weather": "clear"}.merged(over, true)); quiet(); said = []; b.line.connect(func(who: String, t: String, _h: String) -> void: said.append([who, t]))
## Nothing happens that the test has not made
func quiet() -> void:
	b.director._next = 1e12; b.director._large = 1e12; b.director.left = 1e12; b.director._story = 1e12; b.incidents._soon.clear(); b.phones._next = 1e12; q = b.phones.requests; q._next = 1e12
func end() -> void:
	if rig != null: rig.stop()
	rig = null; b = null; q = null; BossMode.brain = null
func until(c: Callable, s: float) -> bool: return rig.until(c, s) >= 0.0
## Somebody asks for this, about a real case, and gets this answer
func asked(kind: String, answer := "yes") -> Dictionary:
	var o := [{}]; until(func() -> bool: o[0] = q.call_in(kind); return not o[0].is_empty(), 2400.0); var r: Dictionary = o[0]; ok(not r.is_empty(), "%s: nobody asks for it" % kind)
	if not r.is_empty() and answer != "": q.pick_up(r.id); q.say(r.id, answer)
	return r
func heard(who: String) -> String: return " / ".join(PackedStringArray(said.filter(func(l: Array) -> bool: return l[0] == who).map(func(l: Array) -> String: return l[1])))
## Leaves the evening and goes on with it at once
func again(over := {}) -> void: var s: Dictionary = bytes_to_var(var_to_bytes(BossMemory.of(b))); await begin(over); BossMemory.into(b, s); b.incidents._soon = b.incidents._soon; said = []

# ------------------------------------------------------------------ a promise that is taken back in the middle
func _runway() -> void:
	await begin({"hour": 19.2, "seed": 11}); rig.go(240.0); b.upkeep.cond.runway_n = 50.0
	var r := asked("early"); if r.is_empty(): return
	var p: String = r.ref.pair; b.runways.close(p, 0, "", true); ok(until(func() -> bool: return r.x.get("start", 0.0) > 0.0, 300.0), "runway: the builders never drive on")
	rig.go(60.0); said = []; var a := q.back(r.id); ok(a.ok and q.over(r), "runway: it cannot be taken back"); ok(not ("another way" in a.text or "something else" in a.text or "Better now" in a.text), "runway: he stands on it and answers “%s”" % a.text)
	var o := b.runways.open(p, true); ok(not ("open again" in o.text and Sim.closed_runways.has(p)), "runway: “%s”, and it is still closed (%s)" % [o.text, Sim.closed_runways.get(p, "")])
	rig.go(240.0); if Sim.closed_runways.has(p): b.runways.open(p, true)
	ok(not Sim.closed_runways.has(p), "runway: four minutes after “It won't work out” it is still closed: %s" % Sim.closed_runways.get(p, ""))
func _line() -> void:
	await begin(); rig.go(120.0); var r := asked("line"); if r.is_empty(): return
	ok(q._kind(r).act(r, "liaison"), "line: nobody can go to the switch"); ok(until(func() -> bool: return r.x.get("off", 0.0) > 0.0, 3000.0), "line: he never switches it off")
	rig.go(30.0); var a := q.back(r.id); ok(a.ok and q.over(r), "line: it cannot be taken back"); rig.go(240.0); b.upkeep.slots.clear(); rig.go(5.0)
	ok(not b.w.f.faults.has("feed_" + r.ref.line), "line: the %s line stays dead after “It won't work out”" % r.ref.line)

# ------------------------------------------------------------------ somebody is called away from a service
func _service() -> void:
	for m: Array in [["gen1", "bea", func() -> String: return b.w.bld.gen_mode], ["transformer", "electric", func() -> String: return b.w.bld.transfer], ["radio_main", "bea", func() -> String: return str(b.w.bld.radio_sel)]]:
		await begin(); rig.go(30.0); var id: String = m[0]; var who: String = m[1]; var look: Callable = m[2]; var was: String = look.call(); for k: String in b.upkeep.stock: b.upkeep.stock[k] = 3
		var a := b.upkeep.plan(id, b.time, who, true); ok(a.ok, "service: %s cannot be planned: %s" % [id, a.text]); if not a.ok: continue
		ok(until(func() -> bool: return b.staff.p[who].task.get("state", "") == "working", 900.0), "service: nobody comes to %s" % id); rig.go(20.0); ok(look.call() != was, "service: %s runs on during its service" % id)
		var i := b.incidents.start("lights" if who == "electric" else "server_hang"); if i.is_empty(): ok(false, "service: no incident for %s" % who); continue
		b.incidents.order(i.id, "send:" + who, true); ok(b.staff.p[who].task.get("incident", 0) == i.id, "service: %s does not leave %s for it" % [who, id]); rig.go(40.0); ok(look.call() == was, "service: nobody is at %s, and it is out: %s" % [id, look.call()])
		until(func() -> bool: return b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == id and s.state == "done"), 5000.0); rig.go(5.0)
		ok(b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == id and s.state == "done"), "service: %s never goes on with %s" % [who, id]); ok(look.call() == was, "service: %s was %s before, and it is %s after a service with an interruption" % [id, was, look.call()])

# ------------------------------------------------------------------ the plane has gone meanwhile
func _crew() -> void:
	await begin(); rig.go(240.0); var r := asked("hours", "no"); if r.is_empty(): return
	for n in 60: if b.incidents._soon.is_empty(): q._kind(r).on_no(r)      # four times out of ten somebody runs out of hours
	ok(not b.incidents._soon.is_empty(), "crew: a no has no consequence"); var a: Aircraft = Sim.find(r.ref.cs); rig._to(a, P.TAXI_OUT, 220.0); rig.go(r.by - b.time + 90.0)
	ok(not b.incidents.running("flight_crew"), "crew: %s has left, and its crew has worked too long at %s" % [r.ref.cs, r.ref.stand])
	# and while it stands there it does happen
	await begin(); rig.go(240.0); r = asked("hours", "no"); if r.is_empty(): return
	for n in 60: if b.incidents._soon.is_empty(): q._kind(r).on_no(r)
	a = Sim.find(r.ref.cs); a.sched_time += 9000.0; a.tags.call_at = a.sched_time; rig.go(r.by - b.time + 90.0); ok(b.incidents.by_id.values().any(func(i: Dictionary) -> bool: return i.kind == "flight_crew" and i.ref.callsign == r.ref.cs), "crew: a no about %s, which still stands there, has no consequence" % r.ref.cs)
func _feeder() -> void:
	await begin(); rig.go(120.0); var r := asked("connect"); if r.is_empty(): return
	ok(q._kind(r).act(r, "ramp"), "feeder: %s cannot wait" % r.ref.cs); var o: Aircraft = Sim.find(r.ref.cs2); o.tags.left += 2400.0; o.sched_time += 2400.0; o.tags.total = o.tags.left
	ok(until(func() -> bool: return q.over(r), 2400.0), "feeder: it never ends"); ok(o.phase in [P.ARRIVAL, P.FINAL, P.GO_AROUND], "feeder: %s is down already" % o.callsign)
	ok(not ["made it", "They're on", "the door of", "ran in socks"].any(func(t: String) -> bool: return t in r.text), "feeder: %s is still in the air, and they say “%s”" % [r.ref.cs2, r.text]); ok(r.state != "broken", "feeder: he waited as he had promised, and it is %s" % r.state)
func _returned() -> void:
	for how: String in ["callback", "rings", "open"]:
		await begin(); rig.go(120.0); var r := asked("connect", "later" if how == "callback" else ""); if r.is_empty(): continue
		if how == "open": q.pick_up(r.id)
		var a: Aircraft = Sim.find(r.ref.cs); rig._to(a, P.PUSHBACK, 110.0); var t0 := q.trust(r.party); var money: String = str(b.day.money)
		if how == "callback": q.ring(r.id)
		rig.go(3.0); if r.state == "open": q.say(r.id, "yes"); rig.go(3.0)
		ok(q.over(r) and r.state != "broken", "returned: %s has left while it was “%s”, and the call is %s" % [r.ref.cs, how, r.state]); ok(q.trust(r.party) > t0 - 5.0 and str(b.day.money) == money, "returned: a yes that could not be kept any more cost %.1f of their trust" % (t0 - q.trust(r.party)))
		if how != "rings": ok(r.ref.cs in r.text, "returned: nobody says that %s has gone: “%s”" % [r.ref.cs, r.text])

# ------------------------------------------------------------------ what one has promised can be done
func _bars() -> void:
	await begin(); BossMode.brain = b; rig.go(30.0); for m: String in b.upkeep.cond: b.upkeep.cond[m] = 90.0
	b.upkeep.cond.chillers = 50.0; b.upkeep.stock.filter = 2; var r := asked("own"); if r.is_empty(): return
	var h := BossHand.new(null); var m: String = r.ref.machine; ok(h.bars().any(func(x: Dictionary) -> bool: return x.get("machine", "") == m), "bars: Bea was promised a time for %s, and What comes has no line for it: %s" % [m, h.bars()])
	b.upkeep.plan(m, b.time + 600.0, "bea", true); ok(h.bars().size() == 1 and h.bars()[0].has("slot"), "bars: planned, and it is there as %s" % [h.bars()])

# ------------------------------------------------------------------ orders that cannot work
func _generator() -> void:
	for kind: String in ["brownout", "transformer_hot"]:
		await begin(); rig.go(20.0); var i := b.incidents.start(kind); ok(not i.is_empty(), "generator: no %s" % kind); if i.is_empty(): continue
		var w := {}; for x: Dictionary in i._ways: if x.id in ["switch:generator", "switch:quick"]: w = x
		ok(b.incidents.way_ok(i, w) == "", "generator: %s, everything is well, and it is not offered: %s" % [kind, b.incidents.way_ok(i, w)]); b.w.bld.set_gen_mode("OFF")
		ok(b.incidents.way_ok(i, w) != "", "generator: %s, its key is on Off, and “%s” is offered" % [kind, w.label]); b.w.bld.set_gen_mode("AUTO"); var had: float = b.w.bld.fuel; b.w.bld.fuel = 0.0
		ok(b.incidents.way_ok(i, w) != "", "generator: %s, its tank is empty, and “%s” is offered" % [kind, w.label]); b.w.bld.fuel = had
		b.incidents.order(i.id, w.id, true); rig.go(60.0); ok(b.w.bld.gen == Building.Gen.RUN, "generator: %s, the order was given, and a minute later it stands still" % kind)
func _other_runway() -> void:
	for kind: String in ["tyre_burst", "long_landing"]:
		await begin(); rig.go(60.0); var l: String = b.w.pair_of(b.w.landing()); var o := "09L/27R" if l != "09L/27R" else "09R/27L"; var i := b.incidents.start(kind, {"pair": l}); if i.is_empty(): ok(false, "other_runway: no %s" % kind); continue
		var w := {}; for x: Dictionary in i._ways: if x.id == "tell:one_runway": w = x
		ok(b.incidents.way_ok(i, w) == "", "other_runway: the other one is open, and it is not offered: %s" % b.incidents.way_ok(i, w)); b.w.close_runway(o, "builder", "Builders on it")
		ok(b.incidents.way_ok(i, w) != "", "other_runway: both are closed, and “%s” is offered" % w.label)

# ------------------------------------------------------------------ left, and opened again
func _nothing() -> void:
	await begin(); rig.go(20.0); var was := {}; var n := 0
	for k: String in BossIncidents.MAYBE:
		var i := b.incidents.start(k, {"stand": Airport.stands.keys()[4 + n], "pair": "09L/27R"}); if i.is_empty(): continue
		i.bogus = n % 2 == 1; was[k] = i.bogus; n += 1
	ok(was.size() >= 4, "nothing: only %d kinds of false alarm" % was.size())
	for seed_: int in [21, 22, 23]:
		await again({"seed": seed_})
		for k: String in was:
			var l := b.incidents.list.filter(func(i: Dictionary) -> bool: return i.kind == k); if l.is_empty(): ok(false, "nothing: %s is gone after continuing" % k); continue
			ok(l[0].bogus == was[k], "nothing: %s was %s, and after continuing it is %s" % [k, "nothing" if was[k] else "real", "nothing" if l[0].bogus else "real"])
func _patched() -> void:
	await begin(); rig.go(20.0); b.incidents._soon.append({"t": b.time + 60.0, "kind": "lift_stuck", "from": [], "ref": {}, "owed": "lifts"}); ok(b.upkeep.debt("lifts").is_empty(), "patched: somebody still owes it")
	b.incidents.second = BossSpare.PLAYED.water_pump; var i := b.incidents.start("pump_stops"); b.incidents.second = []; ok(i.title == BossSpare.PLAYED.water_pump[0], "patched: %s" % i.title); await again(); rig.go(120.0)
	ok(not b.incidents.running("lift_stuck"), "patched: the elevator was mended properly, and after continuing the same fault is back")
	var l := b.incidents.by_id.values().filter(func(x: Dictionary) -> bool: return x.kind == "pump_stops"); ok(not l.is_empty() and l[0].title == BossSpare.PLAYED.water_pump[0], "patched: both pumps are broken, and after continuing it is called %s" % [l[0].title if not l.is_empty() else "nothing at all"])
func _going() -> void:
	await begin(); rig.go(20.0); var i := b.incidents.start("fire_engine"); ok(not i.is_empty(), "going: no incident"); if i.is_empty(): return
	var r := b.incidents.order(i.id, "call:town_fire", true); ok(r.ok and i._used.get("call:town_fire") == "going", "going: the town sends nobody: %s" % r.text); rig.go(60.0); var left: float = i._wait[0].t - b.time; await again()
	i = b.incidents.list[0]; var w := {}; for x: Dictionary in i._ways: if x.id == "call:town_fire": w = x
	ok(b.incidents.way_ok(i, w) != "", "going: the engine from the town is on its way and paid for, and after continuing it is offered again"); rig.go(left + 10.0); ok(i.state == "closed" or i._used.get("call:town_fire", "") == "yes", "going: after continuing the engine from the town never comes")
func _held() -> void:
	await begin(); rig.go(20.0); b.talk.speak(b.staff.seat.TWR, "no_takeoff"); b.phones.stop(15.0, true); rig.go(5.0); ok(b.talk.force.has("no_takeoff") and b.w.stop_until > Sim.time + 800.0, "held: the orders do nothing"); rig.go(30.0); await again()
	ok(b.talk.force.has("no_takeoff") and Sim.ai.asked.get("no_takeoff", false), "held: all departures were held, and after continuing they go"); ok(b.w.stop_until > Sim.time + 700.0, "held: nobody was to land for 15 minutes, and after continuing they land")

# ------------------------------------------------------------------ who is free, and who is there already
func _free() -> void:
	await begin(); rig.go(20.0); for k: String in b.upkeep.stock: b.upkeep.stock[k] = 3
	b.staff.p.olav.tired = 60.0; b.staff.p.bea.tired = 5.0; var a := b.upkeep.plan("gen1", b.time, "bea", true); ok(a.ok, "free: %s" % a.text); until(func() -> bool: return b.staff.p.bea.task.get("state", "") == "working", 900.0)
	b.upkeep.plan("batteries", b.time, "", true); rig.go(30.0); var s: Dictionary = b.upkeep.slots.filter(func(x: Dictionary) -> bool: return x.machine == "batteries")[-1]
	ok(s.state != "planned" and s.who == "olav", "free: Olav has nothing to do, and the batteries wait for %s: %s%s" % ["Bea" if s.who == "" else s.who, s.state, ", nobody is free" if s.late else ""])
func _pavel() -> void:
	await begin(); rig.go(120.0); var r := asked("line"); if r.is_empty(): return
	b.upkeep.plan("grid", b.time + 1.0, "electric", true); var s: Dictionary = b.upkeep.slots[-1]; ok(s.machine == "grid", "pavel: nothing is planned"); ok(until(func() -> bool: return b.staff.p.electric.task.get("state", "") == "working", 1500.0), "pavel: he never gets there"); r.terms.t0 = b.time + 120.0; r.terms.due = r.terms.t0 + 60.0; r.due = r.terms.due
	until(func() -> bool: return q.over(r), 3000.0); ok(r.state in ["kept", "late"], "pavel: he stood at the switch before the time, and the word is %s, “%s”" % [r.state, r.end]); rig.go(900.0); ok(not b.w.f.faults.has("feed_" + r.ref.line), "pavel: the line stays off")
# ------------------------------------------------------------------ called away from the large emergency: he is free then, and not busy with nothing for the rest of the evening
func _pulled() -> void:
	await begin(); rig.go(60.0); var i := b.incidents.start("lone_bag"); if i.is_empty(): i = b.incidents.start("tower_fire")
	var o: Variant = b.ops.of(i); if o == null: ok(false, "pulled: no large emergency"); return
	for id: String in ["olav", "guard"]:
		if b.staff.p[id].desk != "" or b.staff.p[id].state == "away": continue
		o.go(id, "level:B", "looks at it", "", 400.0); if not until(func() -> bool: return o.here(id), 900.0): ok(false, "pulled: %s never gets there" % id); continue
		rig.go(5.0); b.staff.call_off(id, true); for k in 40: rig.step(); var t: Dictionary = b.staff.p[id].task; ok(t.is_empty() or t.has("incident"), "pulled: %s is busy with %s" % [id, t])
# ------------------------------------------------------------------ a large story sends fewer planes, and is over at a moment when Center does not want to send more yet
func _rate() -> void:
	for m: Array in [["lone_bag", "slow", 16], ["big_storm", "slow", 12], ["tower_fire", "spare_on", 12]]:
		await begin(); rig.go(60.0); var i := b.incidents.start(m[0]); var o: Variant = b.ops.of(i); if o == null: ok(false, "rate: no %s" % m[0]); continue
		var was: int = b.runways.rate; o.done(m[1], "ramp"); rig.go(60.0); ok(b.runways.rate == m[2], "rate: %s asks for %d an hour, and it is %d" % [m[0], m[2], b.runways.rate])
		var p: String = b.w.pair_of(b.w.landing()); b.w.close_runway(p, "test", "Something else"); b.incidents._close(i, "It is over."); quiet(); rig.go(120.0); b.w.open_runway(p, "test"); rig.go(200.0)
		ok(b.runways.rate == was, "rate: %s is over, everything is open, and Center goes on with %d an hour instead of %d" % [m[0], b.runways.rate, was])
# ------------------------------------------------------------------ he changed to the other pump, and somebody is mending the first one: the other one holds until he is through
func _second() -> void:
	for way: String in ["working", "ordered", "nobody"]:
		await begin(); rig.go(60.0); var sp: BossSpare = b.incidents.spare; var id := "water_pump"; var i := b.incidents.start("pump_stops"); if i.is_empty(): ok(false, "second: no pump stops"); return
		b.incidents.order(i.id, "switch:quick", true); rig.go(5.0); ok(sp.state(id) == "alone", "second: after the change it is %s" % sp.state(id)); rig.go(2.0); sp.fails.clear()
		if way == "working": b.upkeep.plan("water", b.time, "olav", true); ok(until(func() -> bool: return b.staff.p.olav.task.get("state", "") == "working", 900.0), "second: nobody comes to the pump"); b.staff.p.olav.task.left = 400.0
		elif way == "ordered": b.upkeep.stock[BossUpkeep.M.water[3]] = 0; b.upkeep.order_part(BossUpkeep.M.water[3], true)
		sp.due[id] = {"t": b.time, "at": b.time + 20.0, "warned": true, "end": ""}; rig.go(200.0)
		if way == "nobody": ok(sp.state(id) == "down", "second: nobody does anything about it, and the other one holds")
		else: ok(sp.state(id) != "down", "second: the first one is %s, and the other one gives up all the same" % way)
# ------------------------------------------------------------------ who was to do the service is held up somewhere else, and his colleague stands about
func _late() -> void:
	await begin(); rig.go(60.0); var i := b.incidents.start("server_hang"); if i.is_empty(): ok(false, "late: no incident"); return
	b.incidents.order(i.id, "send:bea", true); rig.go(5.0); for t: Dictionary in i.tasks: t.left = 4000.0; t.work = 4000.0
	b.upkeep.slots.append({"id": 77, "machine": "water", "name": "Water pumps", "who": "bea", "t0": b.time, "t1": b.time + 300.0, "state": "planned", "closes": "", "cost": 0.0, "late": false, "now": false}); for k: String in b.upkeep.stock: b.upkeep.stock[k] = 3
	b.staff.p.olav.state = "free"; ok(until(func() -> bool: return b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.id == 77 and s.state != "planned"), 400.0), "late: bea is busy, olav is free, and nobody does the service")
# ------------------------------------------------------------------ nothing goes on in a large story any more
func _stuck() -> void:
	await begin(); rig.go(30.0); var i := b.incidents.start("lone_bag"); var o: Variant = b.ops.of(i); if o == null: ok(false, "stuck: no bag"); return
	if not o.on("bag"): o._seen()
	for f: String in ["seen_who", "told_truth", "traced", "gate", "warm", "slowed", "led"]: o.put(f)
	o.put("truth", "gift"); o.put("call", false); o.put("empty", 2); o.phase("scene"); o.d.due.clear(); i.asks.clear(); for x: String in o.said: if not x in ["xray", "let_in", "search", "check_all", "open_it", "lost_desk", "squad"]: o.d.used[x] = b.time
	ok(until(func() -> bool: return o.i.is_empty() or o.on("safe") or o.d.phase != "scene", 1000.0), "stuck: the hall is empty, everything is looked up, and a quarter of an hour later still nobody has looked into the bag"); var w: Array = o.wise() if not o.i.is_empty() else ["xray"]; ok("xray" in w, "stuck: nobody would think of the x-ray machine")
	await begin(); rig.go(30.0); i = b.incidents.start("big_spill"); o = b.ops.of(i); if o == null: ok(false, "stuck: no spill"); return
	o.phase("clear"); for f: String in ["clean", "measured"]: o.put(f)
	o.d.people.snow = {"place": "level:B", "what": "stands there", "then": "", "left": 0.0, "work": 0.0, "state": "working"}; ok(o.look("open") == "", "stuck: the stand is clean, the big machine still stands there, and the stand cannot be opened")
# ------------------------------------------------------------------ only a sign: it grows as fast as a trouble that says its name, and more slowly for a while once somebody has looked for the cause
func _sign() -> void:
	var r := {}
	for way: String in ["named", "sign", "looked"]:
		await begin(); rig.go(60.0); b.incidents.found.last.clear(); var i := b.incidents.start("tx_stuck", {}, [], "", {}, false); if i.is_empty(): ok(false, "sign: nothing begins"); return
		if way != "named": b.incidents.found.begin(i.id, i.kind, i.ref); b.incidents.found.veil(i); ok(b.incidents.hidden(i), "sign: everybody knows what it is")
		if way == "looked": b.incidents.found.cases[i.id].clues.append({"t": b.time, "how": "gauge", "key": "x", "text": "", "who": "", "out": ["aerial_wet"], "band": "", "sure": true})
		i.tasks.clear(); rig.go(2.0); r[way] = float(i._rate) / float(i._pace) / float(i._hold)
	ok(absf(r.sign / r.named - 1.0) < 0.02 and r.looked < r.sign * 0.6 and r.looked > 0.0, "sign: how fast it gets worse: %s" % r)
