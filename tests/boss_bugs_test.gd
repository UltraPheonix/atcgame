extends RefCounted
## One short test for every bug that a review found in boss mode, so that none comes back. The names say what went wrong.
##   the first half works in the light rig (tests/boss_rig_test.gd), the second in the real game with the real desk and the real file:  --only=name  runs one of them
const Rig := preload("res://tests/boss_rig_test.gd")
const RIG := ["empty_chair", "missing_part", "tow_twice", "stopped_service", "key_and_check", "wrong_house", "helper_stays", "nobody_ill"]
const GAME := ["continue_everything", "continue_long_job", "continue_at_a_station", "continue_other_part", "continue_runway", "continue_debt", "continue_tow", "stands_next_day", "start_in_the_dark", "flat_tyre_drives", "real_button", "leave_it_broken"]
const TOW := "A plane is being towed here"
var fails := []; var now_ := ""; var tree: SceneTree; var main: Node3D
func ok(c: bool, t: String) -> void: if not c: fails.append("%s: %s" % [now_, t])
static func arg(n: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return ""

func run() -> Array:
	var only := arg("only"); tree = Engine.get_main_loop() as SceneTree; await tree.process_frame
	for t: String in RIG: if only == "" or only == t: now_ = t; await call(t); print("  ", t, ": looked at")
	if only == "" or GAME.has(only):
		RenderingServer.render_loop_enabled = false; var had: Dictionary = Settings.data.duplicate(true); Settings.set_v("boss/taught", true); _wipe()
		main = load("res://core/main.gd").new(); tree.root.add_child(main); for m in ["world", "airfield", "aircraft", "hud", "composer"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
		Game.world = null; await frames(6)
		for t: String in GAME: if only == "" or only == t: now_ = t; await call(t); Game.to_menu(); await frames(4); _wipe(); print("  ", t, ": looked at")
		Settings.set_v("boss/taught", had["boss/taught"]); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true
	return fails
func _wipe() -> void: Keep.erase(BossMode.PATH); Keep.erase(FreePlay.PATH)
func frames(n: int) -> void: for i in n: await tree.physics_frame
## Nothing new comes by itself: what is open is what the test has opened
func hush(b: BossBrain) -> void: b.director._next = 1e12; b.director._large = 1e12; b.director.left = 1e12; b.incidents._soon.clear(); b.phones.set("_next", 1e12)

# ================================================================== the light rig
func rig(over := {}) -> Array: var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "nothing"}.merged(over, true)); hush(b); return [r, b]

## Ingrid came back from her break and stood beside her empty chair for good
func empty_chair() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for id: String in ["elif", "jonas"]: b.staff.p[id].state = "away"
	ok(b.staff.rest("ingrid").get("sure", false), "nobody warns that Approach is empty then"); b.staff.rest("ingrid", 8.0, true); r.go(120.0); ok(b.staff.seat.APP == "", "her chair is not empty: %s" % b.staff.seat.APP)
	r.go(840.0); ok(b.staff.seat.APP == "ingrid", "Approach is '%s' a quarter of an hour later" % b.staff.seat.APP); ok(b.staff.p.ingrid.desk == "APP" and b.runways.possible() > 12, "possible %d an hour" % b.runways.possible())
	# and somebody who has sat down there while another was on his way gets up again
	b.staff.p.elif.state = "free"; b.staff.p.elif.place = "break"; b.staff.seat.APP = ""; b.staff.p.ingrid.desk = ""; b.staff.p.ingrid.state = "free"; b.staff.assign("elif", "APP", true); b.staff._sit("ingrid", "APP"); r.go(400.0)
	ok(b.staff.seat.APP == "elif" and b.staff.p.ingrid.desk == "" and b.staff.p.ingrid.state != "work", "two at one desk: %s, Ingrid %s" % [b.staff.seat.APP, b.staff.p.ingrid.state]); r.stop()

## A part that has run out could not be ordered from the desk, and it blocked every repair behind it
func missing_part() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for p: String in b.upkeep.stock: b.upkeep.stock[p] = 2
	b.upkeep.stock.oil = 0; b.upkeep.coming.clear(); var a := b.upkeep.plan("gen1", b.time); ok(not a.ok and a.get("sure", false), "he is not asked: %s" % a.text); ok(b.upkeep.coming.is_empty(), "it is ordered before he has said yes")
	a = b.upkeep.plan("gen1", b.time, "", true); ok(a.ok and b.upkeep.coming.size() == 1 and b.upkeep.coming[0].part == "oil", "the second press orders nothing: %s" % a.text)
	r.go(2400.0); ok(b.upkeep.stock.oil == 1, "it never arrives"); a = b.upkeep.plan("gen1", b.time, "", true); ok(a.ok and b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == "gen1"), "with the part there it still cannot be planned: %s" % a.text)
	b.upkeep.slots.clear(); b.upkeep.stock.oil = 0; b.upkeep.coming.clear(); var i := {"kind": "gen_stops", "_k": BossKinds.K.gen_stops, "_x": {}, "ref": {"pair": "", "end": "", "stand": "", "desk": ""}, "system": "gen1"}; b.upkeep.owe("gen1", "gen_stops", "Patched", i); var i2 := i.duplicate(); i2.kind = "deer"; i2._k = BossKinds.K.deer; b.upkeep.owe("lifts", "deer", "Patched", i2)
	r.go(1500.0); ok(not b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == "lifts").is_empty(), "the repair without a part blocks the next one"); r.stop()

## The second tow replaced the first, and its stand stayed closed for ever
func tow_twice() -> void:
	var q := await rig({"traffic": 0.9}); var r = q[0]; var b: BossBrain = q[1]; var l: Array = b.w.parked(["gate"]); l.sort_custom(func(x: Aircraft, y: Aircraft) -> bool: return x.sched_time > y.sched_time); var got := []
	for a: Aircraft in l:
		var c := b.gates.best("ac%d" % a.id, 6).filter(func(x: Dictionary) -> bool: return not got.any(func(g: Array) -> bool: return g[1] == x.stand)); if not c.is_empty() and got.size() < 3: got.append([a, c[0].stand])
	ok(got.size() == 3, "there are not three planes to tow"); if got.size() < 3: r.stop(); return
	ok(b.gates.tow("ac%d" % got[0][0].id, got[0][1]).ok, "the first tow is refused"); r.go(3.0); var a := b.gates.tow("ac%d" % got[1][0].id, got[1][1]); ok(not a.ok and a.get("sure", false), "nobody says that they are on their way to another one: %s" % a.text)
	ok(b.gates.tow("ac%d" % got[1][0].id, got[1][1], true).ok, "the second tow is refused"); ok(b.w.f.stands[got[0][1]].closed == "", "the stand of the first one is closed for nobody"); ok(b.w.f.stands[got[1][1]].closed != "", "the stand of the second one is not kept free")
	got[1][0].sched_time = Sim.time + 9000.0; got[1][0].tags.left = 9000.0; r.go(900.0); ok(got[1][0].stand == got[1][1], "the second one was not towed: %s, not %s" % [got[1][0].stand, got[1][1]])
	b.gates.tow("ac%d" % got[2][0].id, got[2][1], true); r.go(3.0); b.staff.go("tug", "break", Callable(), "sent away"); r.go(10.0)          # an incident takes the team away
	ok(not b.w.f.stands.values().any(func(s: Dictionary) -> bool: return s.closed == TOW), "a stand waits for a plane that nobody brings"); r.stop()

## Whoever was sent on a break took his service with him: "working" for the rest of the evening
func stopped_service() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for p: String in b.upkeep.stock: b.upkeep.stock[p] = 3
	b.upkeep.plan("lines", b.time, "bea", true); var s: Dictionary = b.upkeep.slots[-1]; r.until(func() -> bool: return s.state == "working", 900.0); ok(s.state == "working", "the service does not begin: %s" % s.state)
	b.staff.rest("bea"); b.staff.rest("bea", 8.0, true); ok(s.state == "planned", "the bar stands on '%s' while she drinks coffee" % s.state); r.go(4200.0); ok(s.state == "done", "nobody has done it an hour later: %s" % s.state)
	# the other way: a job in an incident is given to somebody who is on a service
	for id: String in ["olav", "electric"]: b.staff.p[id].state = "away"
	b.upkeep.plan("chillers", b.time, "bea", true); var s2: Dictionary = b.upkeep.slots[-1]; r.until(func() -> bool: return s2.state == "working", 900.0); hush(b); var i := b.incidents.start("power_cut"); ok(not i.is_empty(), "no power cut"); if i.is_empty(): r.stop(); return
	var a := b.incidents.order(i.id, "send:gen", true); if not a.ok: a = b.incidents.order(i.id, "send:gen", true)
	ok(a.ok and b.staff.p.bea.task.get("way", "") == "send:gen", "she is not sent: %s" % a.text); ok(b.staff.p.bea.queue.any(func(t: Dictionary) -> bool: return t.has("slot") and t.slot == s2), "her service is forgotten"); r.go(3000.0); ok(s2.state == "done", "she does not go on with it: %s" % s2.state); r.stop()

## "Runway 27L is open again", and it stayed closed; and a check that ended opened what an accident had closed
func key_and_check() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var pair := "09R/27L"; var i := b.incidents.start("debris", {"pair": pair}); ok(i.stage == 0 and b.incidents.order(i.id, "close:rwy", true).ok and Sim.closed_runways.has(pair), "it cannot be closed")
	var a := b.runways.open(pair); ok(not a.ok and a.get("sure", false), "the key says '%s'" % a.text); ok(Sim.closed_runways.has(pair), "it is open before he has said yes")
	b.runways.close(pair, 1, "a check", true); r.go(90.0); ok(i.state == "closed" or Sim.closed_runways.has(pair), "the check is over, and planes land on what lies there"); ok(not b.runways.until.has(pair), "the check never ends")
	if i.state != "closed": ok(b.runways.open(pair, true).ok and not Sim.closed_runways.has(pair), "he has said yes twice, and it is closed")
	r.stop()

## The ambulance drove to the pump, again and again, and the hurt people waited
func wrong_house() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var pump := b.incidents.start("pump_stops"); var hurt := b.incidents.start("stand_fire"); pump.heat = 0.9; b.incidents.list.erase(pump); b.incidents.list.push_front(pump); var m := b.upkeep.spent
	var a := b.incidents.call_to("ambulance"); ok(a.ok, "nobody comes: %s" % a.text); ok(pump.services.is_empty(), "it drives to the pump"); ok(hurt.services.any(func(s: Dictionary) -> bool: return s.id == "ambulance"), "it does not drive to the hurt people"); a = b.incidents.call_to("ambulance"); ok(not a.ok, "a second one comes for nobody"); m = b.upkeep.spent
	for k in 3: b.incidents.call_to("town_fire")
	ok(pump.services.is_empty() and hurt.services.filter(func(s: Dictionary) -> bool: return s.id == "town_fire").size() <= 1 and b.upkeep.spent - m < 8.0, "three fire engines of the town, %.0f thousand" % (b.upkeep.spent - m)); r.stop()

## She helped at an empty desk until she fell off the chair, and one person kept two desks for good
func helper_stays() -> void:
	var q := await rig({"traffic": 0.2}); var r = q[0]; var b: BossBrain = q[1]; b.staff.help("TWR", "elif", true); r.go(200.0); ok(b.staff.helper.TWR == "elif", "she does not come"); b.staff.rest("elif", 8.0, true); ok(b.staff.helper.TWR == "", "she helps from the break room")
	r.go(700.0); b.staff.help("TWR", "elif", true); r.go(150.0); ok(b.staff.helper.TWR == "elif", "she leaves at once"); b.staff._load.TWR = 0.1; r.go(1200.0); ok(b.staff.helper.TWR == "", "she still helps where nothing happens")
	b.staff.join("DEL", "GND"); var who: String = b.staff.seat.GND; ok(b.staff.seat.DEL == who, "he does not take both"); var other: String = b.staff.reserves("GND").filter(func(c: Dictionary) -> bool: return c.desk == "")[0].id
	b.staff.assign(other, "GND", true, true); r.go(400.0); ok(b.staff.seat.GND == other and b.staff.seat.DEL == other, "the relief gets one of the two desks: %s" % b.staff.seat); r.go(3000.0); ok(b.staff.joined.DEL == "" and b.staff.seat.DEL != b.staff.seat.GND and b.staff.seat.DEL != "" and b.staff.seat.GND != "", "an hour later: %s, shared %s" % [b.staff.seat, b.staff.joined]); r.stop()

## "I feel ill", said by nobody: the person was never ill, and the desk never worse
func nobody_ill() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var was := b.staff.error("TWR"); var i := b.incidents.start("desk_ill", {"desk": "TWR"}); var who: String = b.staff.seat.TWR
	ok(i.ref.person == who and b.staff.p[who].ill, "%s is not ill" % who); ok(b.staff.error("TWR") > was * 3.0, "he makes no more mistakes than before"); ok(b.incidents.start("desk_ill", {"desk": "TWR"}).is_empty(), "he falls ill twice"); b.staff.rest(who); r.go(5400.0); ok(not b.staff.p[who].ill, "he is never well again"); r.stop()

# ================================================================== the real game
func go(s: float) -> void:
	var sys: TowerSystems = main.mods.get("systems"); var air := AirportSystems.it; Sim.running = false
	for i in int(s * 10.0):
		Sim.step(0.1); if sys != null and i % 10 == 0: sys._sim_t = Sim.time; sys.advance(1.0)
		if air != null and i % 10 == 0: air._sim_t = Sim.time; air.advance(1.0)
		if BossMode.brain != null: BossMode.it.advance()
func desk(over := {}) -> BossBrain:
	_wipe(); BossMode.open({"day": Almanac.start_day("autumn"), "hour": 16.5, "weather": "fair", "traffic": 0.7, "day_speed": 1.0, "level": "normal", "first": false}.merged(over, true)); await frames(30); Sim.running = false; hush(BossMode.brain); go(4.0); return BossMode.brain
## Leave to the menu, and Continue
func again() -> BossBrain:
	ok(Game.free.save_now() == "", "it cannot be saved"); Game.to_menu(); await frames(4); ok(BossMode.resume() == "", "it cannot be continued"); await frames(30); Sim.running = false; hush(BossMode.brain); return BossMode.brain
func broken() -> Array: var l: Array = Game.building.faults.keys(); l.append_array(Game.field.faults.keys()); l.sort(); return l
func one(b: BossBrain, kind: String) -> Dictionary:
	for i: Dictionary in b.incidents.list: if i.kind == kind: return i
	return {}

## An incident that is not possible in a sound building was left out at Continue, without a word: the generator that has stopped, everything behind a power cut. And when somebody was ill, a second one fell ill.
## So every kind there is goes through the file once, six at a time. Planes are not kept; what was about a plane is settled
func continue_everything() -> void:
	var todo: Array = BossKinds.K.keys().filter(func(k: String) -> bool: return BossKinds.K[k].src != "plane" and k != "flat_tyre"); var all := todo.size(); var seen := 0; var weather := ["fair", "storm", "fog", "snow"]; var ill := func() -> Array: var l: Array = BossMode.brain.staff.p.keys().filter(func(id: String) -> bool: return BossMode.brain.staff.p[id].ill); l.sort(); return l
	todo.erase("power_cut"); todo.erase("gen_stops"); todo = ["power_cut", "gen_stops"] + todo
	for scene in 4:
		for part in 20:
			if todo.is_empty(): break
			var b: BossBrain = await desk({"weather": weather[scene]}.merged({"day": Almanac.start_day("winter")} if weather[scene] == "snow" else {})); var open := []
			for k: String in todo.duplicate():
				if open.size() >= 6: break
				if k == "gen_stops": go(60.0)                          # the generator has to run before it can stop
				if b.incidents.can(k) and not b.incidents.start(k).is_empty(): open.append(k); todo.erase(k)
			if open.is_empty(): break
			go(2.0); hush(b); var was := {}; for i: Dictionary in b.incidents.list: was[i.kind] = [i.stage, i.ref.stand, i.ref.desk, i.ref.machine]
			var sick: Array = ill.call(); b = await again(); var now := {}; for i: Dictionary in b.incidents.list: now[i.kind] = [i.stage, i.ref.stand, i.ref.desk, i.ref.machine]
			for k: String in was: seen += 1; ok(now.has(k), "%s is not open any more" % k); if now.has(k): ok(now[k] == was[k], "%s was %s and is %s" % [k, was[k], now[k]])
			ok(ill.call() == sick, "ill were %s and are %s" % [sick, ill.call()])
	print("  through the file: %d of %d kinds; never possible in the test: %s" % [seen, all, todo]); ok(seen >= all - 4, "only %d of %d kinds were tried" % [seen, all])

## A repair that had begun more than ten minutes before was forgotten at Continue
func continue_long_job() -> void:
	var b: BossBrain = await desk(); for p: String in b.upkeep.stock: b.upkeep.stock[p] = 3
	b.upkeep.plan("lines", b.time, "bea", true); for k in 40: if b.upkeep.slots[-1].state != "working": go(20.0)
	ok(b.upkeep.slots[-1].state == "working", "it does not begin"); b.upkeep.slots[-1].t0 = b.time - 1500.0; b = await again(); var l := b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == "lines"); ok(l.size() == 1 and l[0].state in ["planned", "walking", "working"], "it is forgotten: %s" % [l]); if l.is_empty(): return
	for k in 90: if l[0].state != "done": go(60.0); hush(b)
	ok(l[0].state == "done", "nobody goes on with it: %s" % l[0].state)

## Saved while the boss himself worked at a station: somebody has to sit there after Continue, and nobody who is ill
func continue_at_a_station() -> void:
	var b: BossBrain = await desk(); b.staff.p.elif.ill = true; b.staff.p.elif.desk = ""; b.staff.seat.TWR = "boss"; b = await again(); var who: String = b.staff.seat.TWR; ok(b.staff.p.has(who) and not b.staff.p[who].ill, "at Tower sits '%s'" % who); ok(b.staff.seat.values().all(func(w: String) -> bool: return w != ""), "an empty desk: %s" % b.staff.seat)

## After Continue the incident was about another server than the one that hung, and that one stayed broken for ever
func continue_other_part() -> void:
	for kind: String in ["server_hang", "bags", "ils", "lights", "server_hang"]:
		var b: BossBrain = await desk(); var before := broken(); var i := b.incidents.start(kind); if i.is_empty(): ok(false, kind + " does not begin"); continue
		var part: String = i._x.get("id", i._x.get("fault", "")); var was := broken(); b = await again(); var j := one(b, kind); ok(not j.is_empty(), "%s is not open any more" % kind); if j.is_empty(): continue
		ok(str(j._x.get("id", j._x.get("fault", ""))) == part, "%s was about %s and is about %s" % [kind, part, j._x]); ok(broken() == was, "%s: broken was %s and is %s" % [kind, was, broken()]); if kind == "server_hang": ok(j.ref.machine == part, "it speaks of %s" % j.ref.machine)
		go(8.0); b.incidents.real.mend(j, 0); go(90.0); ok(j.state == "closed", "%s: repaired, and still open" % kind); ok(not broken().has(part) or before.has(part), "%s: closed, and %s is still broken" % [kind, part])

## The runway that an incident had closed was open after Continue, with the thing still on it
func continue_runway() -> void:
	var b: BossBrain = await desk(); var i := b.incidents.start("debris"); var pair: String = i.ref.pair; b.incidents.order(i.id, "close:rwy", true); ok(Sim.closed_runways.has(pair), "it is not closed"); b = await again(); var j := one(b, "debris"); ok(not j.is_empty() and Game.field.debris.has(pair), "nothing lies there any more"); ok(Sim.closed_runways.has(pair), "it is open, and something lies on it")
	b.incidents.real.mend(j, 0); go(20.0); ok(j.state == "closed" and not Sim.closed_runways.has(pair), "it is swept, and stays closed")
	b = await desk(); i = b.incidents.start("long_landing"); if i.is_empty(): ok(false, "nobody lands too long"); return
	pair = i.ref.pair; b.incidents._stage(i, 1); b.incidents._stage(i, 2); i.heat = 0.6; ok(Sim.closed_runways.has(pair), "a plane stands beyond its end and it is open"); b = await again(); ok(Sim.closed_runways.has(pair), "a plane stands beyond its end, and after Continue it is open")

## The repair that was owed was only a sentence after Continue: "in good order again", and still broken
func continue_debt() -> void:
	var b: BossBrain = await desk(); var i := b.incidents.start("ils"); var part: String = i._x.fault; for k in 2: if i.state != "closed": b.incidents.order(i.id, "switch:tx", true)
	go(30.0); ok(b.upkeep.debts.size() == 1, "nothing is owed"); b = await again(); ok(b.upkeep.debts.size() == 1, "%d repairs are owed after Continue" % b.upkeep.debts.size()); ok(Game.field.faults.has(part), "%s is whole by itself" % part); if b.upkeep.debts.is_empty(): return
	for p: String in b.upkeep.stock: b.upkeep.stock[p] = 3
	var id: String = b.upkeep.debts[0].sys; b.upkeep.plan(id, b.time, "", true)
	for k in 60: if not b.upkeep.debts.is_empty(): go(60.0)
	ok(b.upkeep.debts.is_empty() and not Game.field.faults.has(part), "%s is serviced, and %s is still broken" % [id, part])

## The tow was not saved, its closed stand was
func continue_tow() -> void:
	var b: BossBrain = await desk({"traffic": 0.9}); var done := false
	for a: Aircraft in b.w.parked(["gate"]):
		var c := b.gates.best("ac%d" % a.id, 1); if not c.is_empty() and b.gates.tow("ac%d" % a.id, c[0].stand, true).ok: done = true; break
	ok(done, "nothing to tow"); go(2.0); var shut := func() -> Array: return Game.field.stands.keys().filter(func(s: String) -> bool: return Game.field.stands[s].closed == TOW)
	ok(shut.call().size() == 1, "its stand is not kept free"); b = await again(); ok(shut.call().is_empty(), "stand %s waits for a plane that nobody tows" % [shut.call()])

## Every evening that ended with fuel on the apron cost the airport a stand for ever
func stands_next_day() -> void:
	var b: BossBrain = await desk(); var i := b.incidents.start("fuel_spill"); b.incidents._stage(i, 1); b.incidents._stage(i, 2); b.incidents.order(i.id, "switch:fuel_stop", true); ok(Game.field.fuel_stop and Game.field.stands[i.ref.stand].closed != "", "it is not closed at all"); Game.free.come_back(22.0); await frames(30); Sim.running = false; hush(BossMode.brain); go(60.0)
	var l: Array = Game.field.stands.keys().filter(func(s: String) -> bool: return Game.field.stands[s].closed != "" and not BossMode.brain.gates.closed_until.has(s) and not BossMode.brain.incidents.list.any(func(x: Dictionary) -> bool: return x.ref.stand == s)); ok(l.is_empty(), "still closed the next time: %s" % [l]); ok(not Game.field.fuel_stop, "nobody gets fuel the next time")

## In a power cut the green key Start put the tower onto the dead line
func start_in_the_dark() -> void:
	var b: BossBrain = await desk(); b.incidents.start("power_cut"); go(60.0); var h := BossDeskTop.it.hand; var u: Building = Game.building; ok(not u.mains and Building.turning(u.gen), "the generator does not run"); var row := ""
	for r: Dictionary in b.systems.list(): if b.systems.controls(r.id).any(func(c: Dictionary) -> bool: return c.id == "transfer"): row = r.id
	ok(row != "", "no machine has the change-over"); h.system = row; h._switch("start"); go(10.0); ok(str(u.transfer) != "MAINS", "Start puts it onto the dead line"); ok(Building.turning(u.gen), "the generator is off")
	u.set_transfer("MAINS"); h._switch("start"); ok(str(u.transfer) == "GEN", "it stands on the dead line, and Start leaves it there: %s" % u.transfer)

## "A plane stands on the taxiway": no plane had a name, and none stood
func flat_tyre_drives() -> void:
	var b: BossBrain = await desk({"traffic": 0.9}); var i := {}
	for k in 60:
		if Sim.aircraft.any(func(a: Aircraft) -> bool: return a.phase in [Aircraft.Phase.TAXI_IN, Aircraft.Phase.TAXI_OUT] and a.gs > 6.0): i = b.incidents.start("flat_tyre"); if not i.is_empty(): break
		go(20.0); hush(b)
	ok(not i.is_empty(), "nobody taxies for twenty minutes"); if i.is_empty(): return
	var a: Aircraft = Sim.by_id(i.ref.ac_id); ok(a != null and i.ref.callsign == a.callsign, "it is about nobody: %s" % i.ref); if a == null: return
	var said := []; var ear := func(m: Dictionary) -> void: if m.get("callsign") == a.callsign: said.append(m.text)
	Bus.radio_message.connect(ear); go(25.0); var at := a.pos; go(60.0); Bus.radio_message.disconnect(ear); ok(not said.any(func(x: String) -> bool: return "continue taxi" in x.to_lower()), "with a flat tyre it is told to go on: %s" % [said])
	ok(a.pos.distance_to(at) < 1.0, "it rolls on, %.0f metres in a minute" % a.pos.distance_to(at)); var st: Variant = Sim.state_of(a); b.incidents._close(i, "Done"); ok(st != null and not st.hold_cmd, "the wheel is changed, and it may not go"); go(240.0); ok(Sim.by_id(a.id) == null or a.pos.distance_to(at) > 5.0 or a.phase != Aircraft.Phase.TAXI_OUT and a.phase != Aircraft.Phase.TAXI_IN, "it never moves again")

## He pressed the real button, and the incident asked him to press the button
func real_button() -> void:
	var b: BossBrain = await desk(); var d := BossDeskTop.it; var l := [b.incidents.start("fuel_spill"), b.incidents.start("stand_fire"), b.incidents.start("truck_crash")].filter(func(i: Dictionary) -> bool: return not i.is_empty()); ok(l.size() > 0, "nothing burns"); var was := l.map(func(i: Dictionary) -> float: return i._hold)
	d.lift_lid("fuel_stop", true); var c: Hw = d.controls.fuel_stop
	for k in 2:
		if Game.field.fuel_stop: break
		d.hand._kept.clear(); c._grace = 0.0; c.poll(false); c.use_at(); if c.pressed: c.release()
	ok(Game.field.fuel_stop, "the button does nothing"); go(3.0)
	for k in l.size(): if l[k]._ways.any(func(w: Dictionary) -> bool: return w.id == "switch:fuel_stop"): ok(l[k]._used.get("switch:fuel_stop", "") == "yes" and l[k]._hold < was[k], "%s does not notice it: %s, %.2f" % [l[k].kind, l[k]._used, l[k]._hold])
	var i := b.incidents.start("gen_stops"); if i.is_empty(): return
	Game.building.set_gen2_mode("RUN"); go(40.0); ok(i.state == "closed" or i._used.get("switch:gen2", "") == "yes", "the second generator runs, and it asks for the second generator")

## "Give the desk to Grace": the town stayed dark, the runway closed, and nothing ever happened again
func leave_it_broken() -> void:
	Game.free.open({"day": Almanac.start_day("autumn"), "hour": 9.0, "weather": "fair", "traffic": 0.5, "events": true, "day_speed": 1.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); await frames(20); Sim.running = false; var sys: TowerSystems = main.mods.get("systems"); var air := AirportSystems.it
	var state := func() -> Array: return [sys.trouble.enabled, air.trouble.enabled, air.hazards, Sim.events.enabled, bool(Sim.cfg.events)]
	var was: Array = state.call(); ok(was == [true, true, true, true, true], "before: %s" % [was]); BossMode.it.begin_here(); ok(BossMode.brain != null, "he is not the boss"); if BossMode.brain == null: return
	var b := BossMode.brain; hush(b); go(5.0); ok(state.call() != was, "his desk does not take over"); b.incidents.start("power_cut"); var i := b.incidents.start("debris"); b.incidents.order(i.id, "close:rwy", true); b.runways.close(Airport.PAIRS.keys().filter(func(p: String) -> bool: return p != i.ref.pair)[0], 0, "Closed by the boss", true); b.gates.close(Airport.stands.keys()[3], 30, "Out of use"); go(20.0); ok(not Game.building.mains and Sim.closed_runways.size() == 2, "nothing is broken to begin with")
	BossMode.it.leave(); await frames(3); ok(BossMode.brain == null, "he is still the boss"); ok(state.call() == was, "tower, airport, hazards, events, plan: %s" % [state.call()]); go(600.0); ok(Game.building.mains, "the town is dark"); ok(Sim.closed_runways.is_empty() or str(Sim.events.current.get("kind", "")) == "debris" and Sim.closed_runways.values() == ["debris"], "closed for ever: %s, %s" % [Sim.closed_runways, Sim.events.current])      # something new may have fallen on a runway in those ten minutes; ok(Game.field.stands[Airport.stands.keys()[3]].closed == "", "the stand stays closed")
