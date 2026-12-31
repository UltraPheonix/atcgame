extends RefCounted
## What lies under the evening: three rows of dice, the doorman, answers that fit, and the machines with a hidden cause, without a spare and out for work.
##   --machines_only=dice,door,words,late,truths,spare,window,small,gone,already,played   --machines_sign=warm   --machines_min=60 --machines_seeds=3
## Without arguments it takes about a minute and a half: one evening, and a part of the causes and machines. All of them, five minutes: --machines_all=1
const Rig := preload("res://tests/boss_rig_test.gd")

var fails: Array = []
var rig: Rig
var b: BossBrain
var all := arg("machines_all") != ""
func ok(v: bool, t: String) -> void: if not v: fails.append(t)
static func arg(n: String, d := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return d
func begin(over := {}) -> void: rig = Rig.new(); b = await rig.start(over)
func end() -> void: rig.stop(); b = null

func run() -> Array:
	var only := arg("machines_only").split(",", false)
	for t: String in ["dice", "door", "words", "late", "truths", "spare", "window", "small", "gone", "already", "played"]:
		if not only.is_empty() and not t in only: continue
		var n := fails.size(); var t0 := Time.get_ticks_msec(); await call("_" + t); print("  %-7s %s, %.1f s" % [t, "ok" if fails.size() == n else "%d wrong" % (fails.size() - n), (Time.get_ticks_msec() - t0) / 1000.0])
	return fails

# ------------------------------------------------------------------ the dice
## A brain that has more to say: every sentence is longer, and it throws the dice for words more often
class Talker extends BossBrain:
	func say(who: String, text: String, how := "radio") -> String: rng_say.randi(); return super(who, text + " And you know what that means on an evening like this one, with everything that is going on out there.", how)
func evening(seed_: int, bot: String, level: String, minutes: float, talks: bool) -> Array:
	rig = Rig.new(); rig.made_of = Talker if talks else null; b = await rig.start({"seed": seed_, "boss_level": level, "boss_bot": bot, "weather": ["fair", "storm", "rain"][seed_ % 3]})
	var o := []; b.opened.connect(func(i: Dictionary) -> void: o.append("%s begins at %.1f, %s" % [i.kind, b.time, i.place])); b.closed.connect(func(i: Dictionary) -> void: o.append("%s ends at %.1f, stage %d, %s" % [i.kind, b.time, i._worst, i.ending]))
	rig.go(minutes * 60.0)
	o.append("score %.6f, landed %d, departed %d, spent %.3f" % [b.day.mean().total, Sim.landed, Sim.departed, b.upkeep.spent]); end(); return o
func _dice() -> void:
	for n in int(arg("machines_seeds", "2" if all else "1")):
		var bot: String = ["urgent", "nothing", "trust"][n % 3]; var level: String = ["normal", "hard", "easy"][n % 3]; var m := float(arg("machines_min", "40" if all else "15"))
		var one := await evening(300 + n, bot, level, m, false); var two := await evening(300 + n, bot, level, m, false); var three := await evening(300 + n, bot, level, m, true); var other := await evening(700 + n, bot, level, m, false)
		_same(one, two, "the same number gives another evening"); _same(one, three, "another sentence makes another evening"); ok(one != other, "every number gives the same evening")
		print("    number %d, %s, %s: %d things in the log, %s" % [300 + n, bot, level, one.size() - 1, one[-1]])
func _same(x: Array, y: Array, t: String) -> void:
	for k in maxi(x.size(), y.size()):
		var p: String = x[k] if k < x.size() else "nothing"; var q: String = y[k] if k < y.size() else "nothing"
		if p != q: fails.append("%s: number %d is \"%s\", then \"%s\"" % [t, k, p, q]); return

# ------------------------------------------------------------------ the doorman
func question(n: int, more := {}) -> Dictionary: return {"kind": "test", "team": "liaison", "who": "liaison", "via": "desk", "title": "Question %d" % n, "text": "Shall I?", "options": [{"id": "yes", "label": "Yes", "ok": true}, {"id": "no", "label": "No", "ok": true}], "effects": [["yes", "", "", "town:1"]], "waits": 1e6}.merged(more, true)
func quiet() -> void:                     ## nobody but the test asks anything
	b.incidents.list.clear(); b.incidents._soon.clear(); b.director._next = 1e6; b.director._large = 1e6; b.director._story = 1e6; b.director.phase = "build"; b.director.left = 1e6; b.phones._next = 1e6; b.talk._check = 1e6
	for id: String in b.staff.p: b.staff.p[id].tired = 5.0
	b.talk.waiting.clear(); b.decisions.clear(); b.door.line.clear(); b.door.last = -1e9
func titles(l: Array) -> Array: return l.map(func(d: Dictionary) -> String: return d.title)
func _door() -> void:
	for level: String in BossDoor.MOST:
		await begin({"boss_level": level}); rig.go(5.0); quiet(); var most: int = BossDoor.MOST[level]; var gap: float = BossDoor.GAP[level]; var came := []; b.asked.connect(func(d: Dictionary) -> void: came.append([d.title, b.time]))
		ok(b.may_ask(), "%s: nobody may ask although nothing is open" % level); for n in most + 2: b.ask(question(n))
		ok(b.decisions.size() == 1 and b.door.line.size() == most + 1, "%s: %d questions at once, %d wait" % [level, b.decisions.size(), b.door.line.size()])
		rig.go(gap * (most + 1)); ok(b.decisions.size() == most, "%s: %d open, it should be %d" % [level, b.decisions.size(), most]); ok(b.door.line.size() == 2, "%s: %d wait at the door" % [level, b.door.line.size()]); ok(not b.may_ask(), "%s: one more may ask" % level)
		for k in range(1, came.size()): ok(came[k][1] - came[k - 1][1] >= gap - 1.5, "%s: two unasked questions within %.0f s" % [level, came[k][1] - came[k - 1][1]])
		b.answer(b.decisions[-1].id, "yes"); rig.go(4.0); ok(b.decisions.size() == most and b.decisions[0].title == "Question %d" % most, "%s: the one that waited does not come when there is room: %s" % [level, titles(b.decisions)])
		b.decisions.clear(); b.door.line.clear(); b.door.last = -1e9
		# what cannot wait gets in, whatever is open; a caller he has picked up is never lost
		for n in most: b.ask(question(n)); b.door.last = -1e9; b.door.tick()
		ok(b.decisions.size() == most, "not %d questions" % most); b.phones._wait.clear(); var c: Dictionary = b.phones.call_in(0); b.phones.pick_up(c.id); ok(b.decisions.any(func(d: Dictionary) -> bool: return d.call == c.id), "%s: he picks up the phone and the caller is gone" % level)
		b.ask(question(9, {"urgent": true})); ok(titles(b.decisions).has("Question 9"), "an urgent one waits at the door")
		var who: String = b.staff.seat.TWR; b.talk.ask(who, "tired", "I'm tired.", [["ok", "Go", func() -> void: pass]]); ok(not b.talk.waiting.has(who), "%s: a controller asks although %d questions are open" % [level, b.door.open()])
		b.talk.ask(who, "object", "Are you sure?", [["ok", "Yes", func() -> void: pass]]); ok(b.talk.waiting.has(who), "an answer to an order of his waits at the door"); b.talk.waiting.clear()
		# small ones keep out of a breather and of a large emergency
		b.decisions.clear(); b.door.line.clear(); b.door.last = -1e9; b.director.phase = "breather"; ok(not b.may_ask(true) and b.may_ask(), "a small question in a breather"); b.ask(question(1, {"small": true})); rig.go(3.0); ok(b.decisions.is_empty(), "a small question comes in a breather")
		b.director.phase = "build"; b.incidents.list.append({"large": true, "asks": [], "level": "worse", "heat": 0.0}); ok(not b.may_ask(true), "a small question during a large emergency"); b.incidents.list.clear(); rig.go(3.0); ok(b.decisions.size() == 1, "%s: the small question never comes" % level)
		# too long at the door: they settle it, and it is in the log
		b.decisions.clear(); b.door.last = b.time + 1e6; b.ask(question(5)); rig.go(BossDoor.LONG + 5.0); ok(b.door.line.is_empty() and b.events.any(func(e: Dictionary) -> bool: return "Question 5" in e.text), "a question disappears without a word"); end()
	# on paper
	await begin(); rig.go(5.0); quiet(); for n in 5: b.ask(question(n))
	b.staff.p[b.staff.seat.APP].tired = 80.0; var tired_: Dictionary = b.door.tired(b.staff.seat.APP); ok(not tired_.is_empty(), "nobody asks for a break"); b.ask(tired_); var paper: Variant = str_to_var(var_to_str(BossMemory.of(b))); var open_ := titles(b.decisions); var line_ := titles(b.door.line); ok(line_.size() == 5, "%d wait" % line_.size()); end()
	await begin(); BossMemory.into(b, paper, 0.0); ok(titles(b.decisions) == open_ and titles(b.door.line) == line_, "saved: %s and %s, back: %s and %s" % [open_, line_, titles(b.decisions), titles(b.door.line)])
	quiet(); b.staff.p[b.staff.seat.APP].tired = 80.0; b.ask(b.door.tired(b.staff.seat.APP)); var app: String = b.staff.seat.APP; ok(b.decisions.size() == 1, "no question"); if b.decisions.size() == 1: b.answer(b.decisions[0].id, "yes"); rig.go(400.0); ok(b.staff.seat.APP != app, "the break does not happen"); end()
	await begin(); BossMemory.into(b, paper, 5.0); ok(b.decisions.is_empty() and b.door.line.is_empty(), "five hours later they still wait"); end()

# ------------------------------------------------------------------ one order, one answer
## Every order of every kind: the answer is a sentence about this order, one voice says one thing, and what has failed is not called done
func _words() -> void:
	var seen := {}
	for level: String in ["normal"]:
		for round_ in 2:
			for kind: String in BossKinds.K:
				if BossKinds.K[kind].has("op") or BossKinds.K[kind].ways.is_empty(): continue
				for w: Dictionary in BossKinds.K[kind].ways:
					if w.has("role") or w.has("need"): continue
					await begin({"seed": 20 + round_, "weather": "clear"}); rig.go(3.0); var ref := {"pair": "09L/27R", "end": "27R", "stand": "5", "desk": "TWR"}
					if kind == "gen_stops": b.w.bld.fail_mains(9000.0); rig.go(40.0)
					var i := b.incidents.start(kind, ref) if b.incidents.can(kind) else {}; if i.is_empty(): end(); continue
					b.time += 5.0; var said := []; b.line.connect(func(_who: String, text: String, _how: String) -> void: said.append(text)); if b.incidents.way_ok(i, w) != "": end(); continue
					var r := b.incidents.order(i.id, w.id, true); if r.get("sure", false): said.clear(); r = b.incidents.order(i.id, w.id, true)
					var k := "%s %s" % [kind, w.id]; ok(r.ok, "%s: %s" % [k, r.text]); var t: String = str(r.text); var him: bool = w.id in BossReal.HIMSELF; ok(said.size() == 1 or him and said.size() == 2 and t in said, "%s: %d voices at once: %s" % [k, said.size(), said])
					ok(not t in ["Done.", "That's done.", "All right, done.", ""] and t[-1] in ".?!" and not "%" in t and not "on its way" in t.to_lower() or "buses" in t, "%s answers \"%s\"" % [k, t])
					var bad: bool = i._used.get(w.id, "") == "failed"; ok(bad == (t == b.incidents.real.way_not(w)), "%s: it %s, and he says \"%s\"" % [k, "failed" if bad else "worked", t]); seen[k] = seen.get(k, "") + ("n" if bad else "y")
					if said.size() == 1: ok(said[0] == t, "%s: the glass says \"%s\", the voice \"%s\"" % [k, t, said[0]])
					var at: int = i.story.map(func(s: Dictionary) -> String: return s.who).find("boss"); ok(at >= 0 and (not bad or at < i.story.size() - 1), "%s: the log has the failure before the order: %s" % [k, i.story.map(func(s: Dictionary) -> String: return s.text)]); end()
	print("    %d orders of %d were given, %d of them failed at least once" % [seen.size(), BossKinds.K.values().reduce(func(n: int, k: Dictionary) -> int: return n + (0 if k.has("op") else k.ways.filter(func(w: Dictionary) -> bool: return not w.has("role") and not w.has("need")).size()), 0), seen.values().filter(func(s: String) -> bool: return "n" in s).size()])
	ok(seen.size() > 60, "only %d orders could be tried" % seen.size())
	# saving power saves power
	await begin({"weather": "clear"}); rig.go(3.0); var i := b.incidents.start("power_cut"); rig.go(40.0); var bl: Building = b.w.bld; ok(bl.on_gen, "the generator does not carry it"); var was: float = bl.load_kw.ESS; b.incidents.order(i.id, "switch:save", true); rig.go(3.0)
	ok(bl.load_kw.ESS < was - 5.0, "saving saves %.1f kW" % (was - bl.load_kw.ESS)); b.incidents._close(i, "test"); rig.go(3.0); ok(bl.breakers.lights_als == "on" and bl.breakers.lights_twy == "on", "the lights stay off afterwards"); end()
	# Port Alder: a no has a price
	var comes := 0
	for n in 8:
		await begin({"seed": 40 + n}); rig.go(3.0); var far: float = b.phones.trust.center; var next: float = b.director._next; var p := b.incidents.start("neighbour_closed"); b.time += 5.0; var r := b.incidents.order(p.id, "tell:none", true); ok(b.phones.trust.center < far - 5.0, "Center does not mind a no")
		var c: bool = b.incidents._soon.any(func(s: Dictionary) -> bool: return s.kind == "low_fuel"); comes += int(c); ok(c == ("fuel" in r.text), "he is not told what may come: %s" % r.text); ok(c == (b.director._next > next + 10.0), "it comes on top of everything else"); end()
	ok(comes > 0 and comes < 8, "in %d of 8 evenings one comes anyway" % comes)

# ------------------------------------------------------------------ late planes
func _late() -> void:
	await begin({"seed": 11}); rig.go(1500.0); var l: Array = Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == Aircraft.Phase.PARKED and not a.is_arrival).slice(0, 3); ok(l.size() == 3, "only %d planes stand at the gates" % l.size())
	for a: Aircraft in l: a.sched_time = Sim.time - 400.0; a.request = &""; b.gates.why.erase(a.id)
	b.gates.why[l[0].id] = "Pump stopped"; b.after.add({"id": 0}, "x", "", 9.0, [], {"why": "Pump stopped"}); b.after._reasons()
	for a: Aircraft in b.after.late(): ok(b.gates.why.get(a.id, "") != "", "%s is late and nobody says why" % a.callsign)
	ok(b.after.names("Pump stopped") == "%s leaves late because of it." % l[0].callsign, b.after.names("Pump stopped")); var n: int = b.after.late().size(); ok(n >= 3 and b.bar().late == n and b.day.report().late == n, "late planes: %d, on the bar %d, in the report %d" % [n, b.bar().late, b.day.report().late])
	var i := b.incidents.start("fuel_pump") if b.incidents.can("fuel_pump") else b.incidents.start("lift_stuck"); i._worst = 2; b.incidents._close(i, "test"); var e: Dictionary = b.after.list[-1]; ok(e.title == "Late planes: %s" % b.low(i.title), "what stays is called \"%s\"" % e.title)
	for k in 30: b.day.minute()
	ok(not b.gates.why.values().any(func(w: String) -> bool: return w.begins_with("Late planes")), "a plane is late because of \"late planes\""); ok(b.gates.why.values().has(i.title), "no plane is late because of %s" % i.title); end()
	# the same number of landings on every screen, also when they come in closer together
	await begin(); rig.go(20.0); b.talk._on("close"); rig.go(5.0); var real := int(round(b.runways.effective())); ok(real > b.runways.rate, "closer together does not bring more"); var had: BossBrain = BossMode.brain; BossMode.brain = b; var bar: Object = load("res://boss/panels/bar.gd").new(); var row: Array = bar._middle().filter(func(x: Array) -> bool: return x[0] == "Landings an hour"); ok(row.size() == 1 and row[0][1] == str(real), "the bar says %s, it is %d" % [row, real]); bar.free(); BossMode.brain = had; end()

# ------------------------------------------------------------------ what is so already cannot be ordered
## Another incident, the Systems screen or the machine itself has done it: the order says why it makes no sense, and nobody who decides alone gives it
func _already() -> void:
	var l := [["hall_smoke", "switch:gas", func(_i: Dictionary) -> void: b.w.works.fire.gas = "empty"], ["hall_smoke", "switch:gas", func(_i: Dictionary) -> void: b.w.works.fire.gas = "out"], ["hall_smoke", "switch:quick", func(_i: Dictionary) -> void: b.w.bld.set_breaker("rack_c", false)],
		["water_leak", "switch:quick", func(_i: Dictionary) -> void: b.w.works.water.fresh = true], ["cooling_fails", "switch:fresh", func(_i: Dictionary) -> void: b.w.works.water.fresh = true], ["water_filter", "switch:bypass", func(_i: Dictionary) -> void: b.w.works.water.bypass = true],
		["gen_stops", "switch:gen2", func(_i: Dictionary) -> void: b.w.bld.gen2_mode = "RUN"], ["brownout", "switch:generator", func(_i: Dictionary) -> void: b.w.bld.transfer = "GEN"], ["fuel_spill", "switch:fuel_stop", func(_i: Dictionary) -> void: b.w.f.fuel_stop = true], ["low_fog", "switch:lowvis", func(_i: Dictionary) -> void: b.w.f.low_vis = true],
		["door_open", "switch:lock", func(i: Dictionary) -> void: b.w.works.doors.open.erase(i._x.get("door", ""))], ["radio_down", "switch:standby", func(_i: Dictionary) -> void: for p: StringName in b.w.bld.radio_sel: b.w.bld.radio_sel[p] = "STANDBY"]]
	var seen := 0
	for q: Array in l:
		await begin({"weather": "clear"}); rig.go(30.0); quiet(); var i := b.incidents.start(q[0]); if i.is_empty(): end(); continue
		var w: Array = i._ways.filter(func(x: Dictionary) -> bool: return x.id == q[1]); if w.is_empty(): fails.append("%s has no %s" % [q[0], q[1]]); end(); continue
		var before: String = b.incidents.way_ok(i, w[0]); (q[2] as Callable).call(i); var why: String = b.incidents.way_ok(i, w[0]); seen += int(before == "")
		ok(why != "", "%s: %s can still be ordered, although it is so already" % q.slice(0, 2)); ok(why.length() < 45 and why[0] == why[0].to_upper(), "%s: %s" % [q[0], why])
		for n in 30: if b.incidents.best_order(i, 0.5) == q[1]: fails.append("%s: he orders %s, and it is so already" % q.slice(0, 2)); break
		if not b.incidents.hidden(i): var o: Array = b.incidents.orders(i.id).filter(func(x: Dictionary) -> bool: return x.id == q[1]); ok(o.is_empty() or not o[0].ok and o[0].why == why, "%s: the button for %s does not say why" % q.slice(0, 2))
		end()
	ok(seen >= 9, "only %d orders could be looked at" % seen)
	# a runway that is closed is not closed once more
	await begin({"weather": "clear"}); rig.go(30.0); quiet(); var r := b.incidents.start("debris"); var c: Array = r.get("_ways", []).filter(func(x: Dictionary) -> bool: return x.id == "close:rwy")
	if c.is_empty(): fails.append("nobody can close a runway with something on it")
	else: var open: String = b.incidents.way_label(r, c[0]); Sim.closed_runways[r.ref.pair] = "Ops 1 is on it"; var shut: String = b.incidents.way_label(r, c[0]); ok(open.begins_with("Close ") and shut.begins_with("Keep ") and not "  " in shut, "the label for a runway that is closed: %s" % shut)
	end()

# ------------------------------------------------------------------ a window for work
## What must be gone while they work, measured on the machine itself: 1 = as always
func here(m: String) -> float:
	var d: Building = b.w.bld; var f: AirportField = b.w.f; var k: TowerWorks = b.w.works
	match m:
		"gen1": return float(d.gen_mode == "AUTO")
		"transformer": return float(not d.on_gen)
		"batteries": return float(k.power.strings.all(func(s: Dictionary) -> bool: return s.on))
		"chillers": return float(k.water.chillers.spare())
		"water": return float(k.water.pumps.spare())
		"cooling_unit": return float(d.live("cooling"))
		"radar_computers": return float(d.servers.radar_b.state == Building.Srv.RUN)
		"radio_main": return float(d.live("radio_main") and d.radio_sel.values().any(func(v: String) -> bool: return v == "MAIN"))
		"lifts": return float(d.live("lift"))
		"grid": return float(not f.faults.has("feed_north") and not f.faults.has("feed_south"))
		"ils_27R": return float(f.ils_ok("27R"))
		"ils_09L": return float(not f.faults.has("loc_09L_1") or not f.faults.has("loc_09L_2"))      # it only sends when they land that way
		"radar_head": return float(not f.faults.has("radar"))
		"fuel_farm": return float(not f.faults.has("pump_A") and not f.faults.has("pump_B"))
		"bridges": return float(f.stands.values().all(func(s: Dictionary) -> bool: return s.closed == ""))
		"baggage": return f.bags_flow()
		"fire_station": return f.trucks_ready() / 3.0
		"runway_lights", "runway_n", "runway_s": return float(Sim.closed_runways.is_empty())
	return 1.0
func _window() -> void:
	var machines: Array = BossUpkeep.M.keys().filter(func(m: String) -> bool: return BossUpkeep.M[m][4] != "")
	for m: String in machines:
		if not all and machines.find(m) % 3 != 0: continue
		await begin({"boss_causes": false}); rig.go(60.0); quiet(); var w := BossWindow.new(b); ok(here(m) == 1.0, "%s: not there before the work" % m); b.upkeep.cond[m] = 30.0; ok(w.blocked(m) == "", "%s: %s" % [m, w.blocked(m)])
		var j := w.plan(m, b.time + 60.0, 3.0, "olav"); ok(not j.is_empty() and w.plan(m, b.time, 5.0).is_empty(), "%s: planned twice" % m); w.tick(1.0); ok(j.state == "planned" and here(m) == 1.0, "%s: they begin too early" % m)
		rig.go(61.0); var o := w.tick(1.0); ok(o.size() == 1 and o[0].what == "opened" and j.price in o[0].text, "%s: %s" % [m, o]); rig.go(30.0); ok(here(m) < 1.0, "%s: they work on it, and nothing is missing" % m); ok(w.out(m), "%s is not listed" % m)
		# on paper, and back into an evening where everything is whole
		if machines.find(m) % 2 == 0:
			var paper: Variant = str_to_var(var_to_str(w.save())); var at := b.time; end(); await begin(); rig.go(at); quiet(); b.upkeep.cond[m] = 30.0; w = BossWindow.new(b); w.lay(paper); w.tick(1.0); rig.go(30.0); ok(here(m) < 1.0, "%s: after loading it is there again" % m); ok(w.jobs.size() == 1, "%s: the job is lost" % m); j = w.jobs[0]
		var t := 0.0; while j.state == "open" and t < 700.0: rig.go(5.0); t += 5.0; w.tick(5.0)
		rig.go(60.0); ok(j.state == "done" and here(m) == 1.0, "%s: after %.0f s it is %s, and not back" % [m, t, j.state]); ok(b.upkeep.condition(m) > 80.0, "%s: the work has brought nothing" % m); end()
	# one in four takes longer, and says so before the promised time is over
	await begin(); rig.go(20.0); quiet(); var w := BossWindow.new(b); var late := 0
	for n in 400:
		var j := w.plan("drains", b.time, 10.0); w._open(j); if j.tell < 0.0: ok(j.ends == j.t1, "longer, and nobody says so"); j.state = "done"; continue
		late += 1; ok(j.ends > j.t1 + j.len * 0.29 and j.ends < j.t1 + j.len * 0.71 and j.tell < j.t1, "%.0f s instead of %.0f" % [j.ends - j.t0, j.len]); j.state = "done"
	ok(late > 70 and late < 130, "%d of 400 take longer" % late)
	# called back: soon there again, and as worn as before
	w.jobs.clear(); b.upkeep.cond.water = 30.0; var j := w.plan("water", b.time, 20.0); w.tick(1.0); ok(j.state == "open" and here("water") < 1.0, "they do not begin"); var s := w.call_back(j.id); ok(s >= 100.0 and s <= 240.0, "back in %.0f s" % s); rig.go(s - 5.0); w.tick(1.0); ok(here("water") < 1.0, "it is back at once"); rig.go(8.0); var o := w.tick(1.0); ok(here("water") == 1.0 and b.upkeep.condition("water") < 40.0 and o.size() == 1 and "as it was" in o[0].text, "called back: %s" % [o])
	# the last one of two is never taken away, and what is broken already is the one they work on
	b.w.works.water.pumps.well[1] = false; j = w.plan("water", b.time, 5.0); w.tick(1.0); ok(j.state == "open" and b.w.works.water.pumps.well[2] and j.taken.is_empty(), "they take the last pump"); w.call_back(j.id); rig.go(260.0); w.tick(1.0); ok(not b.w.works.water.pumps.well[1], "called back, and the broken one runs")
	Sim.closed_runways.clear(); b.w.close_runway("09L/27R", "x", "ice"); ok(w.blocked("runway_s") != "", "they close the last runway"); j = w.plan("runway_s", b.time, 5.0); o = w.tick(1.0); ok(j.state == "planned" and o.size() == 1 and o[0].what == "waits", "%s" % [o]); ok(w.tick(1.0).is_empty(), "he says it every second"); b.w.open_runway("09L/27R", "x"); w.tick(1.0); ok(j.state == "open", "they never begin")
	w.lay({"jobs": [3, {"machine": "nothing"}, {"machine": "water", "state": "open", "taken": [["pair", "x", 9], ["fault"], 5]}], "id": "x"}); w.tick(1.0); ok(w.jobs.size() == 1, "a broken file: %d jobs" % w.jobs.size()); end()

# ------------------------------------------------------------------ running without a spare
func _spare() -> void:
	for level: String in ["easy", "normal", "hard"]:
		await begin({"boss_level": level, "boss_causes": false}); rig.go(20.0); quiet(); var s := BossSpare.new(b); ok(s.list().is_empty(), "%s: %s has no spare at the start" % [level, s.list()])
		for id: String in BossSpare.PAIR:
			if level != "normal": continue
			var n := s.now(id); ok(s.state(id) == "spare" and s.button(id).ok, "%s: %s" % [id, s.state(id)]); s.fail(id); b.w.bld.step(0.1); var st := s.state(id); ok(st in ["waiting", "alone"], "%s: broken, and it says %s" % [id, st])
			if st == "waiting": ok(s.button(id).ok, "%s: no button" % id); ok(s.change(id), "%s cannot be changed" % id); rig.go(6.0)
			ok(s.state(id) == "alone" and (s.now(id) != n or id == "fuel_farm"), "%s: changed over, and it says %s" % [id, s.state(id)]); ok(not s.button(id).ok and not s.change(id) and s.button(id).why != "", "%s: one can change to the broken one" % id); ok(s.list().any(func(x: Dictionary) -> bool: return x.id == id and x.state == "alone"), "%s is not on the list" % id)
			s.fail(id); ok(s.state(id) == "down", "%s: both are broken, and it says %s" % [id, s.state(id)]); s.mend(id, n); rig.go(6.0); ok(s.state(id) == "alone", "%s cannot be saved: %s" % [id, s.state(id)]); s.mend(id, 3 - n); ok(s.state(id) == "spare", "%s is not whole again: %s" % [id, s.state(id)])
		# over many tries: the second one goes sometimes, says so before, never too often and never in a breather
		var gone: Array = []; var warned := {}; var t0 := b.time; b.director.phase = "build"
		for k in 3 * 360:
			b.time += 10.0; b.director.phase = "breather" if k % 40 > 34 else "peak"
			for id: String in BossSpare.PAIR: if s.state(id) == "spare" and k % 60 == 0: s.fail(id); if s.state(id) == "waiting": s.change(id)
			for e: Dictionary in s.tick(10.0):
				if e.what == "warn": warned[e.id] = b.time
				if e.what != "gone": continue
				gone.append(b.time); ok(b.director.phase != "breather", "%s: the second one fails in a breather" % level); ok(warned.has(e.id) and b.time - warned[e.id] >= 40.0, "%s: %s goes without a sign" % [level, e.id]); warned.erase(e.id); ok(s.state(e.id) == "down", "%s is said to be gone and runs" % e.id); s.mend(e.id, 1); s.mend(e.id, 2)
		for t: float in gone: ok(gone.filter(func(u: float) -> bool: return u <= t and u > t - 3600.0).size() <= BossSpare.LIMIT[level], "%s: more than %d second failures in an hour" % [level, BossSpare.LIMIT[level]]); ok(level != "easy" or t >= 1800.0, "easy: one already after %.0f s" % t)
		ok(gone.size() >= 2, "%s: the second one never fails (%d in three hours)" % [level, gone.size()]); print("    %s: %d second failures in %.0f hours" % [level, gone.size(), (b.time - t0) / 3600.0])
		# on paper
		s.fail("water_pump") if s.state("water_pump") == "spare" else null; if s.state("water_pump") == "waiting": s.change("water_pump")
		s.tick(1.0); var paper: Variant = str_to_var(var_to_str(s.save())); var z := BossSpare.new(b); z.lay(paper); ok(z.due == s.due and z.fails == s.fails, "%s: back from paper it is another one: %s, %s" % [level, z.due, s.due]); z.lay({"due": {"x": 3, "water_pump": {"at": "soon"}}, "fails": "many"}); ok(z.due.size() <= 1 and z.fails.is_empty(), "a broken file"); end()

# ------------------------------------------------------------------ what hides behind a sign
## Breaks the real machine, the way the incident does it
func make(cause: String, e: String) -> Dictionary:
	var pair := b.w.pair_of(e); var i := {}
	if BossTruths.MORE.has(cause): BossTruths.begin_more(b, cause, {"end": e, "pair": pair})
	elif cause == "wind_turned": pass
	else: i = b.incidents.start(cause, {"pair": pair, "end": e, "stand": "5", "desk": "TWR"}); ok(not i.is_empty(), "%s cannot begin" % cause)
	match cause:
		"power_line": b.w.bld.fail_mains(-1.0, "airport")         # with the whole airport boss/world.gd does it
		"transformer_hot": b.w.works.power.oil = 104.8
		"drain": for q: Dictionary in b.w.f.surface[pair]: if q.drain < 0.5: q.water = 6.0
		"frost": for q: Dictionary in b.w.f.surface[pair]: q.temp = -2.5; q.ice = 0.5; q.water = 0.0
	return i
var case: BossFound
func with(cause: String, sign_: String) -> Dictionary:
	await begin({"seed": 31, "weather": "clear", "boss_causes": false, "wx": {"temp_c": -4.0}} if cause == "frost" else {"seed": 31, "weather": "clear", "boss_causes": false})      # by itself: what the evening makes of it is _played
	b.w.bld.set_gen_mode("AUTO"); if cause == "fibre_cut": b.w.works.fibre.port = {"radar": 1 if sign_ == "radar" else 2, "radio": 1 if sign_ == "mute" else 2, "ils": 1, "wx": 1}
	rig.go(30.0); quiet(); var e := b.w.landing(); var i := make(cause, e)
	if cause == "fibre_cut": b.w.works.fibre.good = {1: false, 2: true}; b.w.works.fibre._mend = {1: 1e9, 2: 0.0}; i._x.way = 1; i._x.sites = ["radar" if sign_ == "radar" else "radio", "ils", "wx"]
	var ref := {"end": e, "pair": b.w.pair_of(e)}; case = BossFound.new(b); case.begin(1, cause, ref); rig.step(); return {"e": e, "ref": ref}
func hold_it(cause: String) -> void:      ## what the weather and the town keep doing while the test waits
	b.incidents._soon.clear(); if cause == "power_line" and b.w.f.has_power() and not b.w.bld.mains: b.w.bld.restore_mains("airport")
	if cause == "drain": for q: Dictionary in b.w.f.surface[b.w.pair_of(b.w.landing())]: if q.drain < 0.5: q.water = maxf(q.water, 5.0)
	if cause == "rubber_wet": for q: Dictionary in b.w.f.surface[b.w.pair_of(b.w.landing())]: q.water = clampf(q.water, 0.8, 1.6)
func wait(cause: String, s: float, sign_ := "", ref := {}, course := []) -> void:
	for k in int(s / 5.0):
		hold_it(cause); rig.go(5.0); case.tick(5.0); if sign_ != "": course.append(bad(sign_, ref))
	hold_it(cause)
## How bad it is, measured on the machines and not on what anybody says. 0 = all is well
func bad(sign_: String, ref: Dictionary) -> float:
	var d: Building = b.w.bld; var k: TowerWorks = b.w.works; var f: AirportField = b.w.f
	match sign_:
		"radar": return clampf(1.0 - k.st.rpm / Startup.RPM, 0.0, 1.0) + float(f.faults.has("radar")) + float(d.server_for("radar") == "") + float(not d.links.radar)
		"generator": return float(d.on_gen)
		"mute":
			var main: bool = d.radio_sel[&"TWR"] == "MAIN"; return float(k.st.returned() > 45.0) + float(main and (k.radio.stuck.values().any(func(v: bool) -> bool: return v) or not d.live("radio_main") or d.faults.has("radio_main") or not d.links.radio)) + float(not main and (not d.live("radio_stby") or d.faults.has("radio_stby")))
		"winds": return float(f.faults.has("wind_" + ref.end)) + float(not f.burst.is_empty()) + float(b.runways.tail(ref.end) > 5.0)
		"brakes": return 6.0 - [0, 1, 2].map(func(n: int) -> int: return f.code(ref.pair, n)).min()
	# the hall: where its temperature is going to
	var heat := 0.0; for q: String in Building.SERVERS: heat += float(d.servers[q].state in [Building.Srv.RUN, Building.Srv.BOOT, Building.Srv.FAULT]) * float(Building.SERVERS[q][3])
	return lerpf(d.outside_temp * 0.3 + 16.0 + heat * 12.65, 21.0, d.chilled if d.live("cooling") and not d.faults.has("cooling") else 0.0) - 21.0
func _truths() -> void:
	var only := arg("machines_sign")
	for sign_: String in BossTruths.SIGN:
		if only != "" and only != sign_: continue
		var g: Dictionary = BossTruths.SIGN[sign_]; var face := []; var table := []
		for cause: String in g.causes:
			if not all and only == "" and g.causes.find(cause) % 2 != g.causes.size() % 2: continue
			ok(not BossTruths.kind(cause).is_empty(), "%s: nobody knows what %s is" % [sign_, cause]); var q: Dictionary = await with(cause, sign_); var c := case; var t0: float = c.cases[1].t0; ok(c.cases[1].sign == sign_, "%s shows the sign %s, not %s" % [cause, c.cases[1].sign, sign_])
			ok(cause == "fibre_cut" or BossTruths.sign_of(cause) == sign_, "%s shows another sign" % cause)
			# before anybody has found it, every screen says the same whatever it is
			var now := [c.title(1), c.says(1, 0), c.says(1, 3), c.gauges(1), c.buttons(1), c.question(1), c.clues(1)]; if face.is_empty(): face = now
			ok(now == face, "%s: one can see at once that it is %s" % [sign_, cause]); ok(c.title(1) == g.t and not c.title(1) == str(BossTruths.kind(cause).t), "%s is named at once" % cause)
			# the needles: early, later and late
			var course := [0.0]; wait(cause, BossTruths.SETTLE + 5.0, sign_, q.ref, course)
			for t in 3:
				for n: String in g.gauges:
					var r := BossTruths.read(b, n, q.ref); ok(BossTruths.fits(sign_, cause, n, r.band, b.time - c.cases[1].t0), "%s, %s: %s says \"%s\" (%s) after %d s" % [sign_, cause, n, r.text, r.band, int(b.time - c.cases[1].t0)]); ok(not "%" in r.text.replace(" %", "") and r.text[-1] == ".", "%s: \"%s\"" % [n, r.text])
				wait(cause, 60.0, sign_, q.ref, course)
			var worse := bad(sign_, q.ref); if cause != "wind_turned": ok(worse > 0.0, "%s, %s: nothing is wrong" % [sign_, cause])
			# the ways to find out, each of them alone
			var ways := []; c.begin(1, cause, q.ref).t0 = t0; for n: String in g.gauges: c.read(1, n)
			if not c.open(1): ways.append("needles")
			ok(c.cases[1].left.has(cause), "%s: the needles rule out the truth" % cause)
			c.begin(1, cause, q.ref).t0 = t0; c.ask(1, "olav"); if not c.open(1): ways.append("asking")
			ok(c.cases[1].left.has(cause) and c.cases[1].left.size() < g.causes.size(), "%s: the answer says nothing" % cause); var asked: int = c.cases[1].left.size()
			c.begin(1, cause, q.ref).t0 = t0; ok(not c.looked(1, "olav").is_empty() and not c.open(1) and c.title(1) != g.t, "%s: whoever looks does not find it" % cause)
			var tells := BossFound.new(b); tells.begin(2, cause, q.ref).t0 = t0; tells.ask(2, "olav"); for n: String in g.gauges: if tells.open(2): tells.read(2, n)
			ok(not tells.open(2), "%s, %s: asked and all needles read, and still nobody knows: %s" % [sign_, cause, tells.cases[2].left]); var back := BossFound.new(b); back.lay(str_to_var(var_to_str(tells.save()))); ok(back.cases == tells.cases and back.title(2) == tells.title(2), "%s: back from paper it is another case" % cause)
			# the one order that always helps
			var kw: float = b.w.bld.load_kw.ESS; c.begin(1, cause, q.ref); c.attempt(1, g.helps.id); wait(cause, 15.0); var after := bad(sign_, q.ref)
			match sign_:
				"warm": ok(after < worse - 1.0, "%s: %s helps nothing (%.1f, then %.1f)" % [cause, g.helps.label, worse, after])
				"generator": ok(b.w.bld.load_kw.ESS < kw - 5.0, "%s: saves %.1f kW" % [cause, kw - b.w.bld.load_kw.ESS])
				"mute": ok(after == 0.0, "%s: on the spare radios, and still nobody answers" % cause)
				"brakes": ok(range(3).all(func(n: int) -> bool: return b.w.f.reported[q.ref.pair].codes[n] <= b.w.f.code(q.ref.pair, n)), "%s: the crews are told it is better than it is" % cause)
				_: ok(g.helps.has("fx") and str(g.helps.fx).begins_with("rate:"), "%s: words, and nothing follows" % cause)
			ok(c.open(1), "%s: the order that always helps gives it away" % cause); end()
			# what one can try: it does something exactly with the causes it says
			for t: String in g.tries:
				var good: bool = cause in BossTruths.TRY[t].good; if not good and not all and (g.causes.find(cause) + g.tries.find(t)) % 3 != 0: continue
				var v: Dictionary = await with(cause, sign_); c = case; wait(cause, 130.0 if sign_ == "warm" else 60.0); var was := bad(sign_, v.ref); var r := c.attempt(1, t); ok(r.works == good and r.text == BossTruths.TRY[t]["yes" if good else "no"], "%s with %s" % [t, cause]); if not c.open(1): ways.append(t)
				for n in int(r.s / 5.0) + 1: rig.go(5.0); case.tick(5.0); if t != "sweep": hold_it(cause)       # nobody pours more water on it while they sweep
				var is_ := bad(sign_, v.ref); var ctrl: float = course[mini(course.size() - 1, int((130.0 + r.s) / 5.0) + 1)] if sign_ == "warm" else was
				ok((is_ < ctrl - (1.5 if sign_ == "warm" else 0.08)) == good, "%s with %s: before %.2f, then %.2f, and he says \"%s\"" % [t, cause, ctrl, is_, r.text]); end()
			table.append("%s: %s, asking leaves %d" % [cause, ", ".join(PackedStringArray(ways)), asked]); ok(ways.size() >= 1, "%s, %s: only somebody who goes there can find it" % [sign_, cause])
		print("    %s | %s" % [sign_, " | ".join(PackedStringArray(table))])
	# a word that names something nobody has found: no title of a cause in what is said before
	for sign_: String in BossTruths.SIGN: for t: String in BossTruths.SIGN[sign_].say + [BossTruths.SIGN[sign_].t]: for cause: String in BossTruths.SIGN[sign_].causes: ok(not str(BossTruths.kind(cause).t).to_lower() in t.to_lower(), "%s: \"%s\" names %s" % [sign_, t, cause])
	# one story at a time, and never two cases with the same sign
	await begin(); rig.go(5.0); quiet(); var c := BossFound.new(b); ok(c.may("pump_stops") and not c.may("press"), "may() is wrong"); c.begin(1, "pump_stops"); ok(not c.may("water_leak"), "two cases with one sign"); c.looked(1, "olav"); ok(c.may("water_leak"), "the first is settled, the second may not begin")
	b.incidents.list.append({"kind": "blackout", "large": true, "asks": [], "level": "worse", "heat": 0.0}); ok(not c.may("power_cut"), "the dark evening and its own sign at once"); b.incidents.list.clear()
	c.lay({"cases": [1, {"sign": "x"}, {"sign": "warm", "cause": "frost"}]}); ok(c.cases.is_empty(), "a broken file"); end()

# ------------------------------------------------------------------ small things without the boss
var _heard: Array = []
func _small() -> void:
	for k: String in BossKinds.SMALL:
		var d: Dictionary = BossKinds.K[k]; ok(d.needs.size() == 1 and BossStaff.CAN.has(d.needs[0][0]), "%s needs more than one person" % k); ok(not d.get("large", false) and not d.get("danger", false) and not d.has("danger_at") and not d.get("fx", {}).has(0), "%s is not small" % k); ok(not d.ways.any(func(w: Dictionary) -> bool: return str(w.id).begins_with("close:")), "%s closes something" % k)
	var done := 0; var up := 0
	for k: String in BossKinds.SMALL:
		if not all and BossKinds.SMALL.find(k) % 3 != 0: continue
		await begin({"weather": "snow" if k == "radar_ice" else "clear"}); rig.go(20.0); quiet(); for id: String in b.staff.p: b.staff.p[id].tired = 15.0
		if not b.incidents.can(k): end(); continue
		_heard = []; b.line.connect(func(who: String, text: String, _how: String) -> void: _heard.append([who, text])); var n0 := b.incidents.for_boss().size()
		var i := b.incidents.start(k, {}, [], "", {}, true); ok(i.quiet and i.owner != "" and i.waits != "you", "%s waits for the boss: %s" % [k, i.status]); ok(b.incidents.open().has(i) and b.incidents.for_boss().size() == n0, "%s: not in the list, or counted as his" % k); i.stage = 0
		var t := 0.0; while i.state != "closed" and i.quiet and t < 1500.0: rig.go(5.0); t += 5.0; ok(i.asks.is_empty() and not b.decisions.any(func(q: Dictionary) -> bool: return q.get("ref", {}).get("incident", 0) == i.id), "%s asks the boss" % k)
		if i.quiet: ok(i.state == "closed", "%s: not done after %.0f s" % [k, t]); ok(not _heard.any(func(h: Array) -> bool: return h[1] in i._k.say or h[0] == i.owner), "%s is heard: %s" % [k, _heard]); done += 1
		else: up += 1; ok(i.stage >= 2 and _heard.any(func(h: Array) -> bool: return h[1] == i.told.text), "%s has come to the boss without a word" % k)
		end()
	print("    %d done without the boss, %d have got worse and come to him" % [done, up])
	# what does reach him: started by hand, caused by something, somebody tired, somebody busy, and the lesson
	await begin(); rig.go(20.0); quiet(); var s := b.incidents; ok(not s.start("camera_dirty").quiet, "started by hand, and nobody hears of it"); s.list.clear(); ok(not s.start("camera_dirty", {}, [1], "", {}, true).quiet, "it comes from something else, and nobody says so"); s.list.clear()
	for id: String in b.staff.p: b.staff.p[id].tired = 80.0
	ok(not s.start("camera_dirty", {}, [], "", {}, true).quiet, "too tired, and does it alone"); s.list.clear(); for id: String in b.staff.p: b.staff.p[id].tired = 10.0
	b.lesson.on = true; ok(s.by_one({"kind": "camera_dirty", "large": false, "from": []}) == "", "the lesson has nothing to show"); b.lesson.on = false
	var one := s.start("battery_string", {}, [], "", {}, true); var two := s.start("server_hang", {}, [], "", {}, true); var three := s.start("card_fails", {}, [], "", {}, true); ok(one.quiet and two.quiet and one.owner != two.owner and not three.quiet and three.waits == "you", "three for two technicians: %s, %s, %s" % [one.owner, two.owner, three.status])
	# he takes the man away: after a moment it is his
	_heard = []; b.line.connect(func(who: String, text: String, _how: String) -> void: _heard.append([who, text])); s.order(three.id, "send:" + one.owner, true); rig.go(30.0); ok(not one.quiet and _heard.any(func(h: Array) -> bool: return h[1] == one.told.text), "nobody is on it, and nobody says so"); ok(s.for_boss().has(one), "and it does not count")
	# saved in the middle
	var paper: Variant = str_to_var(var_to_str(BossMemory.of(b))); end(); await begin(); BossMemory.into(b, paper); ok(b.incidents.list.any(func(i: Dictionary) -> bool: return i.kind == "server_hang" and i.quiet) and b.incidents.list.any(func(i: Dictionary) -> bool: return i.kind == "card_fails" and not i.quiet), "after loading: %s" % [b.incidents.list.map(func(i: Dictionary) -> Array: return [i.kind, i.quiet])]); end()

# ------------------------------------------------------------------ when it is over, nothing of it is left
func _gone() -> void:
	var kinds: Array = BossKinds.K.keys().filter(func(k: String) -> bool: return not BossKinds.K[k].has("op") and BossKinds.K[k].src != "plane")
	for k: String in kinds:
		if not all and kinds.find(k) % 9 != 0: continue
		for how in ["going", "working"]:
			await begin({"weather": "clear"}); rig.go(40.0); quiet(); var shut := Sim.closed_runways.duplicate(); var i := b.incidents.start(k); if i.is_empty(): end(); continue
			for o: Dictionary in b.incidents.orders(i.id): if (o.group == "send" or o.group == "call") and o.ok and i.state != "closed": b.incidents.order(i.id, o.id, true)
			rig.go(12.0 if how == "going" else 240.0); if i.state == "closed": pass
			else: for w: Dictionary in i._ways: if str(w.id).begins_with("close:") and i.state != "closed": b.incidents.order(i.id, w.id, true)
			var on_way: Array = b.staff.p.keys().filter(func(id: String) -> bool: return b.staff.p[id].state == "way" and b.staff.p[id].task.get("incident", 0) == i.id and b.staff.p[id].queue.is_empty()); var was := {}; for id: String in on_way: was[id] = b.staff.pos_of(id)
			if i.state != "closed": for n in i._needs.size(): b.incidents.real.mend(i, n)
			if i.state != "closed": b.incidents._close(i, "")
			for id: String in on_way: var x: Dictionary = b.staff.p[id]; ok(b.staff.pos_of(id).distance_to(was[id]) < 60.0 or not b.staff.pos_of(id).is_finite(), "%s: %s jumps %.0f m when it is over" % [k, id, b.staff.pos_of(id).distance_to(was[id])]); ok(x.place != i.place or x.from == x.place or x.home == i.place, "%s: %s still walks to it" % [k, id])
			ok(not b.incidents.list.has(i) and not b.incidents.open().has(i), "%s: still a row" % k); ok(b.incidents.at(i.place).filter(func(o: Dictionary) -> bool: return o.id == i.id).is_empty(), "%s: still a mark" % k)
			for id: String in b.staff.p: var x: Dictionary = b.staff.p[id]; ok(x.task.get("incident", 0) != i.id and not x.queue.any(func(t: Dictionary) -> bool: return t.get("incident", 0) == i.id), "%s: %s still has it (%s)" % [k, id, how])
			ok(not i.tasks.any(func(t: Dictionary) -> bool: return t.state in ["waits", "going", "working"]), "%s: a task goes on" % k); ok(Sim.closed_runways.keys().all(func(p: String) -> bool: return shut.has(p)), "%s: a runway stays closed: %s" % [k, Sim.closed_runways]); ok(b.fx_of(i).is_empty() or not b.incidents.list.has(i), "%s: still slows something down" % k)
			ok(not b.decisions.any(func(q: Dictionary) -> bool: return q.get("ref", {}).get("incident", 0) == i.id), "%s: a question about it is left" % k); ok(b.incidents.get_one(i.id).state == "closed", "%s is not in the day's list" % k)
			rig.go(2.0); ok(i.system == "" or int(b.systems.one(i.system).get("incident", 0)) != i.id, "%s: the system still points to it" % k)
			rig.go(240.0); for id: String in on_way: var x: Dictionary = b.staff.p[id]; ok(x.place != i.place or x.home == i.place or x.task.has("incident"), "%s: %s stands there minutes later" % [k, id])
			end()
	# the large ones with a story of their own
	var n := 0
	for k: String in BossKinds.STORY:
		if not all and BossKinds.STORY.find(k) % 4 != 0: continue
		await begin(); rig.go(400.0); quiet(); var i := b.incidents.start(k); if i.is_empty(): end(); continue
		for t in 8: rig.go(20.0); for o: Dictionary in b.incidents.orders(i.id).slice(0, 2): if o.ok and i.state != "closed": b.incidents.order(i.id, o.id, true)
		if i.state != "closed": b.incidents._close(i, "")
		n += 1; ok(not b.incidents.list.has(i) and b.ops.of(i) == null, "%s: still a row" % k); rig.go(5.0)
		for id: String in b.staff.p: ok(b.staff.p[id].task.get("incident", 0) != i.id, "%s: %s still has it" % [k, id])
		ok(not b.decisions.any(func(q: Dictionary) -> bool: return q.get("ref", {}).get("incident", 0) == i.id) and i.asks.is_empty(), "%s: a question about it is left" % k); ok(not Sim.closed_runways.values().has(i.title), "%s: a runway stays closed for it: %s" % [k, Sim.closed_runways]); end()
	print("    %d large ones looked at" % n)

# ------------------------------------------------------------------ and all of it in the evening itself: this part notices when somebody cuts a wire
var said: Array = []
func evening_of(over := {}) -> void: await begin({"seed": 41, "weather": "clear"}.merged(over, true)); rig.go(20.0); quiet(); said = []; b.line.connect(func(who: String, text: String, _how: String) -> void: said.append([who, text]))
func busy() -> void: for w: String in ["bea", "olav", "electric"]: b.staff.p[w].tired = 58.0      # nobody sees to a small thing alone
func ids(i: Dictionary) -> Array: return b.incidents.orders(i.id).map(func(o: Dictionary) -> String: return o.id)
func until(c: Callable, s: float) -> bool:
	for n in int(s / 2.0):
		if c.call(): return true
		rig.go(2.0)
	return c.call()
func _played() -> void:
	var I := func() -> Dictionary: return b.incidents.list[0] if not b.incidents.list.is_empty() else {}
	# ---- a pump stops: nobody says a word before the hall is warm, and then nobody says "pump"
	await evening_of(); busy(); b.incidents.start("pump_stops", {}, [], "", {}, true); ok(b.incidents.list.is_empty() and not b.w.works.water.pumps.works(), "the pump is broken, and somebody knows it at once"); ok(until(func() -> bool: return not I.call().is_empty(), 230.0), "the hall gets warm, and nobody says so")
	var i: Dictionary = I.call(); if i.is_empty(): end(); return
	var warm: Dictionary = BossTruths.SIGN.warm; ok(b.incidents.hidden(i) and i.title == warm.t and b.w.bld.rack_temp > 24.0, "it begins as \"%s\" at %.0f degrees" % [i.title, b.w.bld.rack_temp]); var l := ids(i)
	ok(l.has("ask:it") and l.has("try:pump") and l.has("help:spares") and not l.has("switch:quick"), "what one can do gives it away: %s" % [l]); for t: String in [i.told.text, i.where, i.status, i.cause] + b.incidents.orders(i.id).map(func(o: Dictionary) -> String: return o.label + o.note) + b.book.facts(BossClerk.key(i)).map(func(f: Dictionary) -> String: return f.text): ok(not "pump has" in t.to_lower() and not "plant hall" in t.to_lower(), "before anybody knows: \"%s\"" % t)
	ok(b.systems.one("water").text == "Not as it should be" and b.systems.one("water").needles == "", "the list of systems says \"%s\"" % b.systems.one("water").text)
	var r := b.incidents.order(i.id, "ask:it", true); ok(r.ok and r.text == warm.ask.a.pump_stops and b.incidents.hidden(i) and not ids(i).has("ask:it"), "asked: %s" % r); ok(b.book.facts(BossClerk.key(i)).any(func(f: Dictionary) -> bool: return f.text == r.text), "the answer does not stand in what we know")
	said.clear(); b.incidents.order(i.id, "try:chiller", true); rig.go(BossTruths.TRY.chiller.s + 3.0); ok(said.any(func(q: Array) -> bool: return q[1] == BossTruths.TRY.chiller.no) and b.incidents.hidden(i), "the wrong switch: %s" % [said])
	said.clear(); b.incidents.order(i.id, "try:pump", true); rig.go(BossTruths.TRY.pump.s + 3.0); ok(i.state == "closed" and i.title == BossKinds.K.pump_stops.t and b.w.works.water.pumps.works() and not b.upkeep.debt("water").is_empty(), "the right switch: %s, \"%s\", debts %s" % [i.state, i.title, b.upkeep.debts.size()]); ok(said.size() == 2 and said[0][1] == BossTruths.TRY.pump.go and said[1][1] == BossTruths.TRY.pump.yes, "one word when he switches and one when the needle moves: %s" % [said])
	# ---- and now the last one of two goes: said before, one incident with its own name, nothing to change to, and the next problem waits
	var sp := b.incidents.spare; b.upkeep.debts.clear(); rig.go(3.0); ok(sp.state("water_pump") == "alone" and sp.due.has("water_pump"), "nobody counts the spare: %s" % sp.state("water_pump")); said.clear(); b.director.phase = "build"; b.director.left = 1e6; sp.due.water_pump.at = b.time + 80.0; var next: float = b.director._next
	ok(until(func() -> bool: return b.incidents.running("pump_stops"), 160.0), "the last pump never goes"); i = I.call(); ok(i.get("title", "") == BossSpare.PLAYED.water_pump[0] and not b.incidents.hidden(i), "the second one is called %s" % i.get("title", "")); ok(said.size() == 2 and said[0][1] == BossSpare.PAIR.water_pump.warn and said[1][1].ends_with(BossSpare.PLAYED.water_pump[1]), "said about it: %s" % [said])
	ok(b.incidents.orders(i.id).any(func(o: Dictionary) -> bool: return o.id == "switch:quick" and not o.ok), "one can change to a pump that is broken"); ok(b.director._next > next - 160.0 + 5.0, "it comes on top of the next problem"); end()
	# ---- somebody goes and looks: he finds it, says it once, and mends it without another order
	await evening_of(); busy(); i = b.incidents.start("mast_stuck", {}, [], "", {}, true); ok(b.incidents.hidden(i) and i.title == BossTruths.SIGN.winds.t, "the mast: \"%s\"" % i.title); said.clear(); b.incidents.order(i.id, "send:electric", true); ok(until(func() -> bool: return not b.incidents.hidden(i), 500.0), "he is there and finds nothing")
	ok(i.title == BossKinds.K.mast_stuck.t and i.tasks.any(func(t: Dictionary) -> bool: return t.who == "electric" and t.state == "working"), "he has found it and does not mend it: %s" % [i.tasks.map(func(t: Dictionary) -> String: return t.who + " " + t.state)]); ok(said.filter(func(q: Array) -> bool: return q[1] == BossFound.IT.mast_stuck[1]).size() == 1, "what he found: %s" % [said]); ok(until(func() -> bool: return i.state == "closed", 400.0), "it never ends"); end()
	# ---- the needles on the Systems screen, read by opening them. Paper in between: still nobody knows, and the lines on the screen are the same
	await evening_of(); i = b.incidents.start("line_fails", {}, [], "", {}, true); ok(b.incidents.hidden(i), "the line: \"%s\"" % i.title); b.incidents.order(i.id, "ask:it", true); var paper: Dictionary = str_to_var(var_to_str(BossMemory.of(b))); var was := [i.title, i.where, ids(i)]; var it_id: int = i.id; end()
	await evening_of(); BossMemory.into(b, paper); i = b.incidents.get_one(it_id); ok(not i.is_empty() and b.incidents.hidden(i) and [i.title, i.where, ids(i)] == was, "from paper it is %s, before %s" % [[i.get("title", ""), i.get("where", "")], was])
	if not i.is_empty(): b.incidents.found.glance("lines"); ok(not b.incidents.hidden(i) and i.title == BossKinds.K.line_fails.t and ids(i).has("switch:quick"), "the needle says one line is dead, and it is still \"%s\"" % i.title)
	end()
	# ---- a service takes the machine away, and gives it back whoever stops it
	await evening_of(); for n in 2:
		b.upkeep.stock.oil = 2; b.upkeep.cond.gen1 = 30.0; b.upkeep.now("gen1", "bea", true); ok(until(func() -> bool: return b.w.bld.gen_mode == "OFF", 200.0), "they work on a generator that is on"); ok(b.upkeep.window.out("gen1"), "nobody knows that it is out")
		if n == 0: b.staff.call_off("bea"); rig.go(2.0); b.upkeep.slots.clear(); ok(b.upkeep.cond.gen1 < 40.0, "called back, and it is as good as new")
		else: ok(until(func() -> bool: return b.upkeep.cond.gen1 > 80.0, 900.0), "the service never ends")
		ok(b.w.bld.gen_mode == "AUTO" and not b.upkeep.window.out("gen1"), "the work is over, and the generator stays off")
	b.w.bld.fail_mains(-1.0, "town"); said.clear(); b.upkeep.now("gen1", "bea", true); rig.go(150.0); ok(b.w.bld.gen_mode != "OFF" and said.any(func(q: Array) -> bool: return "carrying the tower" in q[1]), "they take the only generator away: %s" % [said]); end()
	# ---- how many of an evening, and the switch for an evening without
	await evening_of({"boss_causes": false}); busy(); i = b.incidents.start("mast_stuck", {}, [], "", {}, true); ok(i.title == BossKinds.K.mast_stuck.t and b.incidents.spare == null and b.upkeep.window == null, "without the hidden causes it is \"%s\"" % i.title); end()
