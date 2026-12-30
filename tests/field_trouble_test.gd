extends RefCounted
## Trouble at the airport as somebody at the desk meets it: every kind shows itself, can be ended with orders and answers alone, is paid when the
## player did it and not when others did, and no order hangs for ever. One part per bug that was found by playing.
const Kit := preload("res://tests/field_link_kit_test.gd")
const P := Aircraft.Phase
const N := "09L/27R"

var f := []
var k := Kit.new()
var s: AirportSystems
var toasts := []

func check(ok: bool, what: String) -> void: if not ok: f.append(what)
func fresh(cfg := {}, staff: Variant = "PLAYER") -> void:
	var c := {"seed": 5, "empty": true, "weather": "clear", "hour": 13.0, "dynamic_weather": false}; c.merge(cfg, true); s = await k.start(c, staff); toasts.clear(); k.go(3.0)
func paid(kind: String) -> int: return s.points.given.filter(func(g): return FieldTrouble.KINDS[kind].title in g.text and "dealt with" in g.text).reduce(func(a, g): return a + int(g.pts), 0)
func ended(kind: String) -> String: var l := s.trouble.history.filter(func(h): return h.kind == kind); return l[-1].how if not l.is_empty() else ""
func said(part: String) -> bool: return toasts.any(func(t): return part.to_lower() in t.to_lower())
## Whole seconds while nobody flies: enough for what no aircraft has a part in
func wait(seconds: float) -> void:
	for i in int(seconds):
		if Sim.aircraft.is_empty(): k.step(1.0)
		else: for j in 10: k.step(0.1)
## The player says yes to everybody who asks for a runway
func nod() -> void: for q in s.questions.duplicate(): if q.yes == "Let them on": s.answer(q.id, true)
func until(c: Callable, most := 900.0, yes := true) -> float:
	var t := 0.0
	while t < most and not c.call(): wait(1.0); t += 1.0; if yes: nod()
	return t if c.call() else -1.0

func run() -> Array:
	Bus.toast.connect(_toast)
	var only: PackedStringArray = OS.get_environment("ONLY").split(",", false)
	for part in ["each", "microburst", "debris", "hint", "help", "beam", "hold", "fog", "fluid", "lamps", "engine", "treated", "feed", "asks", "flow", "orders", "next_shift"]:
		if not only.is_empty() and not part in only: continue
		var was := f.size(); var t0 := Time.get_ticks_msec(); await call("_" + part); print("  %-12s %s  %.1f s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was), (Time.get_ticks_msec() - t0) / 1000.0])
	Bus.toast.disconnect(_toast); k.stop(); return f
func _toast(x: String, _k) -> void: toasts.append(x)

## Every kind from start to end with what the desk offers: the order that belongs to its alarm, and yes to the team
func _each() -> void:
	for kind in FieldTrouble.KINDS:
		if kind in ["microburst", "drone"]: continue                         # nobody can end these two
		await fresh({"temp_c": -2.0, "weather": "clear"} if kind == "frost" else {}); s.trouble.trigger(kind); var x: Dictionary = s.trouble.get_running(kind); var seen := until(func(): return not s.f.alarms.is_empty() or not toasts.is_empty() or s.trouble.get_running(kind).is_empty(), 60.0)
		check(seen >= 0.0, "%s: a minute later there is neither a message nor an alarm: %s %s" % [kind, toasts, s.f.alarms.keys()]); if seen < 0.0: continue
		wait(3.0)                                                             # some speak up at once, their alarm lights up a second later
		match kind:
			"power_line": s.f.set_grid("south" if s.f.grid == "north" else "north"); wait(2.0); s.f.order_job("repair", "", x.id)
			"ils": s.f.swap_transmitter(x.end); wait(2.0); s.f.order_job("repair", "", x.id)
			"fuel_spill": s.f.set_fuel_stop(true)
			_: for id in s.f.alarms.keys(): var d: Dictionary = s.f.alarms[id]["do"]; if d.has("job"): s.f.order_job(d.job, d.get("pair", ""), d.get("target", ""))
		var t := until(func(): return s.trouble.get_running(kind).is_empty(), 1500.0); check(t >= 0.0, "%s does not end: %s, alarms %s, jobs %s" % [kind, x, s.f.alarms.keys(), s.f.jobs]); wait(30.0)
		for id in s.f.alarms.keys(): if id.begins_with("old_"): s.f.order_job("inspect", N); until(func(): return s.f.jobs.is_empty(), 900.0); wait(5.0)      # a treated runway wants a new report
		check(ended(kind) == "solved", "%s ended as \"%s\"" % [kind, ended(kind)]); check(paid(kind) > 0 or FieldTrouble.KINDS[kind].points == 0, "%s: solved by the player and not paid" % kind); check(s.f.alarms.is_empty(), "%s leaves alarms: %s" % [kind, s.f.alarms.keys()])
		# nobody cares
		await fresh({"temp_c": -2.0} if kind == "frost" else {}); s.trouble.trigger(kind); t = until(func(): return s.trouble.get_running(kind).is_empty(), 2400.0, false); check(t >= 0.0, "%s never ends by itself: alarms %s, jobs %s" % [kind, s.f.alarms.keys(), s.f.jobs]); check(paid(kind) == 0, "%s: paid for doing nothing" % kind)

## Stopping the traffic is all one can do, and it is the right answer
func _microburst() -> void:
	await fresh(); s.trouble.trigger("microburst", {"end": "27R"}); wait(430.0); check(ended("microburst") != "", "a microburst never ends"); check(paid("microburst") == 0, "paid although nobody wanted to use the runway")
	await fresh(); s.trouble.trigger("microburst", {"end": "27R"}); wait(30.0); var a := k.on_final("NCT312", "A320", "27R", 7.0, false); until(func(): return a.phase != P.FINAL or s.final_nm(a) < 3.5, 200.0); Sim.execute(a, {"t": "GO_AROUND"}); wait(10.0); check(a.phase == P.GO_AROUND, "no go-around"); wait(400.0); check(paid("microburst") > 0, "microburst: everybody kept away from the runway, and it is not paid"); check(ended("microburst") == "solved", "microburst ended as " + ended("microburst"))
	await fresh(); s.trouble.trigger("microburst", {"end": "27R"}); wait(20.0); var c: Dictionary = Sim.rwy_config.duplicate(true); c.arr = ["27L"]; Sim.set_runway_config(c); wait(420.0); check(paid("microburst") > 0, "microburst: landings moved to the other runway, and it is not paid")
	await fresh(); s.trouble.trigger("microburst", {"end": "27R"}); wait(80.0); s.points.last_use[N] = Sim.time; wait(360.0); check(paid("microburst") == 0, "paid although an aircraft was let through")
	await fresh({}, "AI"); s.trouble.trigger("microburst", {"end": "27R"}); k.on_final("NCT312", "A320", "27R", 9.0, false); wait(430.0); check(paid("microburst") == 0, "paid for the work of a colleague")

## Something lies on the runway: somebody must say so before anybody can order the pick-up
func _debris() -> void:
	await fresh(); s.trouble.trigger("debris", {"pair": N}); wait(60.0); check(s.f.alarms.has("debris_" + N), "debris: no alarm after a minute"); check(said("debris"), "debris: nobody tells the player: %s" % [toasts])
	check(s.f.order_job("debris", N).ok, "nobody can be sent"); check(until(func(): return s.trouble.get_running("debris").is_empty(), 500.0) >= 0.0, "debris: it is still there"); check(paid("debris") > 0, "debris: not paid"); wait(30.0); check(not s.f.alarms.has("debris_" + N), "the alarm stays")

## A hint says "be ready". Whoever acts at once has dealt with it
func _hint() -> void:
	await fresh(); s.trouble.warn("power_line", 30.0); check(said("power line"), "no hint"); wait(10.0); s.f.set_grid("south" if s.f.grid == "north" else "north"); wait(40.0); check(s.f.has_power(), "the airport is dark although the player had switched in time"); check(paid("power_line") > 0, "switched to the other line at the hint: not paid")
	await fresh(); s.trouble.warn("ils", 30.0, {"end": "27R"}); wait(10.0); s.f.swap_transmitter("27R"); wait(60.0); check(s.f.ils_ok("27R"), "the beam is gone although the player had switched in time"); check(paid("ils") > 0, "second transmitter at the hint: not paid")

## What to do about a fault, after it was done: not the same thing again, that would make it dark
func _help() -> void:
	await fresh(); var was: String = s.f.grid; s.f.break_part("feed_" + was); check("other line" in s.f.fault_help("feed_" + was), "no advice for a dead line"); s.f.set_grid("south" if was == "north" else "north"); check(not "Switch the airport" in s.f.fault_help("feed_" + was), "the airport runs on the other line, and the advice is: " + s.f.fault_help("feed_" + was))
	s.f.break_part("loc_27R_1"); if s.f.ils["27R"].tx != 1: s.f.swap_transmitter("27R")
	check("second" in s.f.fault_help("loc_27R_1"), "no advice for a dead beam"); s.f.swap_transmitter("27R"); check(not "Switch 27R" in s.f.fault_help("loc_27R_1"), "the second transmitter works, and the advice is: " + s.f.fault_help("loc_27R_1"))

func _beam() -> void:
	await fresh(); s.trouble.trigger("ils", {"end": "27R"}); wait(5.0); var c: Dictionary = Sim.rwy_config.duplicate(true); c.arr = ["27L"]; Sim.set_runway_config(c); wait(10.0); check(paid("ils") > 0, "beam lost: landings moved to the other runway, and it is not paid")

## "Let them on", then a second thought: "Hold short". The team must ask again
func _hold() -> void:
	await fresh(); var id: int = s.f.order_job("inspect", N).id; check(until(func(): return not s.questions.is_empty(), 120.0, false) >= 0.0, "Ops 1 does not ask"); if s.questions.is_empty(): return
	s.answer(s.questions[0].id, true); s.teams.hold(id); wait(80.0); check(s.f.job(id).state == "asks", "they drive on although they were told to hold"); check(not s.questions.is_empty() or s.teams.permit(id), "yes, then hold: Ops 1 never asks again and cannot be let on")
	check(until(func(): return s.f.job(id).is_empty(), 700.0) >= 0.0, "the inspection never happens: %s" % s.f.job(id)); check(s.f.order_job("birds", N).ok, "Ops 1 is lost for the shift")

## The weather office talks about fog and the player gets ready before it comes: nobody undoes that
func _fog() -> void:
	await fresh(); check(not s.f.low_vis, "a clear day with fog rules"); s.f.set_low_vis(true); wait(900.0); check(s.f.low_vis, "low visibility rules, switched on early by the player, are cancelled by the staff")
	Sim.wx.rvr_ft = 900.0; Sim.wx.vis_sm = 0.2; wait(120.0); var there: bool = s.f.rvr_ft < 2000.0; Sim.wx.rvr_ft = 6000.0; Sim.wx.vis_sm = 10.0; wait(900.0); check(not there or not s.f.low_vis, "the fog has gone, the rules stay for ever")

## A long day of snow empties the tank with de-icing fluid
func _fluid() -> void:
	await fresh({}); s.f.deicing.fluid_l = 900.0; var done := 0
	for i in 12:
		s.f.deice(5000 + i)
	for i in 2400: s.f._ramp(1.0); s.f.time += 1.0
	done = s.f.treated.size(); check(done == 12, "the fluid is empty: %d of 12 aircraft were treated in forty minutes, the others wait for ever" % done)

func _lamps() -> void:
	await fresh(); for c in s.f.lamps: s.f.lamps[c] = 0.8
	for p in AirportField.PAIRS: s.f.order_job("lamps", p); until(func(): return s.f.jobs.is_empty(), 900.0)
	for c in s.f.lamps: check(s.f.lamps[c] > 0.95, "lamps changed on both runways, but %s still has %d of 100" % [AirportField.light_name(c), roundi(s.f.lamps[c] * 100.0)])

## An engine that breaks down while its tank is being filled comes back full
func _engine() -> void:
	await fresh(); s.f.call_fire(2); wait(5.0); s.f.fire_return(6000.0); wait(10.0); s.f.break_part("truck_1"); wait(5.0); s.f.order_job("repair", "", "truck_1"); until(func(): return s.f.jobs.is_empty(), 1200.0); wait(400.0); check(s.f.trucks_ready() == 3, "engine 1 is repaired, %d of 3 are ready: %s" % [s.f.trucks_ready(), s.f.trucks])
	await fresh(); s.f.call_fire(3); wait(5.0); check(s.f.call_fire(2) == 0, "engines that are out leave a second time"); s.f.fire_return(0.0); wait(120.0); check(s.f.trucks_ready() == 3, "engines sent home are not ready")

## De-iced an hour ago: wet patches do not freeze there
func _treated() -> void:
	await fresh({"temp_c": -2.0}); for x in s.f.surface[N]: x.chem = 0.9
	s.trouble.trigger("frost", {"pair": N}); wait(3.0); check(s.f.worst(N) > 1, "the runway was treated and turns to ice at once"); check(not said("is icy") or s.f.worst(N) <= 1, "\"the runway is icy\", but it is not")

## The tower hangs on the line of the airport, and the town can fail as well: each of them only gives back what it took
func _feed() -> void:
	await fresh(); var b := Building.new(); Game.building = b; s.f.break_part("feed_" + s.f.grid); wait(3.0); check(not b.mains, "the tower keeps its mains when the airport has none"); check(not b.outages.has("town"), "the airport line is down, and the tower is told that the whole town is dark")
	b.fail_mains(200.0); s.f.set_grid("south" if s.f.grid == "north" else "north"); wait(3.0); check(not b.mains, "switching the airport line ended a power cut of the whole town"); b.restore_mains(); wait(1.0); check(b.mains, "no mains although town and airport line are alive"); Game.building = null

## The team stands at the line: the player's Tower is asked at once, not when the supervisor has already decided
func _asks() -> void:
	await fresh(); var id: int = s.f.order_job("inspect", N).id; until(func(): return s.f.job(id).state == "asks", 120.0, false); wait(3.0); check(s.questions.size() == 1, "Ops 1 waits at the line, and the player sees %d questions" % s.questions.size()); nod(); check(until(func(): return s.f.job(id).state == "working", 60.0, false) >= 0.0, "let on, but a minute later they are still at the line")
	# an aircraft stands on the runway: they look first and wait, and do not ask again in the same second
	await fresh(); id = s.f.order_job("inspect", N).id; var a: Aircraft = preload("res://tests/flight_kit_test.gd").departure("NCT100", "A320", "", "SALTY", {"phase": P.TAXI_OUT, "pos": Airport.RWY["27R"].thr, "on_ground": true, "luaw": true, "assigned_runway": "27R", "controller": &"TWR"})
	until(func(): return s.f.job(id).state == "asks", 120.0, false); var n := [0]; var c := func(_q): n[0] += 1
	s.asked.connect(c); until(func(): return s.f.job(id).state != "asks", 90.0); s.asked.disconnect(c); check(s.f.job(id).state == "asks", "they drive on although an aircraft stands there"); check(n[0] >= 1 and n[0] <= 4, "an aircraft stands on the runway: the same question came %d times in 90 s" % n[0])
	Sim.remove_aircraft(a); check(until(func(): return s.f.job(id).state == "working", 120.0) >= 0.0, "the aircraft has gone, and they still wait")

## No landings for a while: new arrivals wait outside, and come again when it is over
func _flow() -> void:
	await fresh({"modules": true}); var tr: Variant = Sim.modules.get("traffic"); check(tr != null, "no traffic to test with"); if tr == null: return
	for p in AirportField.PAIRS: s.close_runway(p, "test", "a test")
	wait(80.0); check(tr.flow_stop, "nobody can land, and arrivals keep coming"); check(said("Nobody can land"), "nobody tells the player")
	for p in AirportField.PAIRS: s.open_runway(p, "test")
	wait(20.0); check(not tr.flow_stop, "both runways are open again, and no new arrival comes for the rest of the shift")

## Orders twice, orders for a busy team, orders taken back
func _orders() -> void:
	await fresh(); var a: Dictionary = s.f.order_job("birds", N); check(a.ok and not s.f.order_job("birds", N).ok, "the same order twice"); var b: Dictionary = s.f.order_job("inspect", N); check(b.ok and s.f.job(b.id).state == "queued", "a second job for the same team is not kept"); check(until(func(): return s.f.jobs.is_empty(), 1500.0) >= 0.0, "two orders in a row do not finish: %s" % [s.f.jobs])
	a = s.f.order_job("birds", N); b = s.f.order_job("inspect", N); wait(5.0); s.f.recall(a.id); wait(3.0); check(s.f.job(b.id).state == "driving", "the first order was taken back, the second waits for ever: %s" % s.f.job(b.id)); s.f.recall(b.id); wait(2.0); check(s.f.jobs.is_empty() and s.questions.is_empty(), "taken back, but something is left")
	# taken back while they are on the runway, and one while they ask
	a = s.f.order_job("inspect", N); until(func(): return s.f.job(a.id).get("state", "") == "working", 300.0); check(s.closed_by(N, "team%d" % a.id), "a car on the runway and it is not closed"); s.teams.call_off(a.id); check(until(func(): return s.f.jobs.is_empty(), 120.0) >= 0.0, "called off, they stay"); wait(2.0); check(not Sim.closed_runways.has(N), "they have left, the runway stays closed")
	a = s.f.order_job("inspect", N); until(func(): return s.f.job(a.id).get("state", "") == "asks", 300.0, false); s.f.recall(a.id); wait(2.0); check(s.questions.is_empty(), "nobody waits any more, the question stays")
	# a runway that somebody else has closed can still be worked on
	Sim.closed_runways[N] = "accident"; a = s.f.order_job("debris", N); check(until(func(): return s.f.jobs.is_empty(), 900.0) >= 0.0, "a closed runway cannot be cleaned"); Sim.closed_runways.erase(N)
	# nobody answers
	a = s.f.order_job("inspect", N); check(until(func(): return s.f.jobs.is_empty(), 1200.0, false) >= 0.0, "nobody answers, and the team waits for ever")

## The shift ends in the middle of everything
func _next_shift() -> void:
	await fresh(); for kind in ["power_line", "fuel_spill", "debris", "fire_engine"]: s.trouble.trigger(kind)
	s.f.set_low_vis(true); s.f.order_job("inspect", N); until(func(): return s.f.on_runway(N).size() > 0, 300.0); check(not Sim.closed_runways.is_empty(), "nobody is on the runway"); await fresh({"seed": 6})
	check(s.trouble.running.is_empty() and s.f.jobs.is_empty() and s.f.alarms.is_empty() and s.questions.is_empty() and Sim.closed_runways.is_empty() and s.f.has_power() and s.f.trucks_ready() == 3 and not s.f.fuel_stop, "the next shift begins with the troubles of the last one: %s %s %s %s" % [s.trouble.running, s.f.jobs, s.f.alarms.keys(), Sim.closed_runways])
	check(toasts.is_empty(), "messages from the last shift: %s" % [toasts])
