extends "res://tests/command_touch_test.gd"
## A shift at the Tower desk played only by touching the command screen: every caller and every plane that needs something is handled in
## the order the screen shows them, a touch takes 0.7 s, reading a new aircraft 1.5 s. Nobody may be sent around by the player's fault.
## --minutes=15 --level=trainee|controller|expert --shift_seed=11
const TOUCH_S := 0.7
var around := {}                         ## callsign -> why
var sent := {}
var waits: Array = []
var _spent := 0.0

func _sec(t: float) -> void:
	_spent += t
	while _spent >= 0.1: Sim.step(0.1); _spent -= 0.1; _watch()

func _watch() -> void:
	for a: Aircraft in Sim.aircraft:
		if a.phase == Aircraft.Phase.GO_AROUND and not around.has(a.callsign): around[a.callsign] = "%s at %s (cleared %s)" % [Sim.nav.st(a).ga_reason if Sim.get("nav") and Sim.nav.has_method("st") else "?", UiKit.mmss(Sim.time), a.cleared_land]

func tap(p: StringName, n: String, id: String, at := Vector2(0.5, 0.5)) -> bool:
	var hit: bool = await super(p, n, id, at)
	if hit: _sec(TOUCH_S)
	return hit

func run() -> Array:
	var was: String = Settings.data["game/help"]; var errs: bool = Settings.data["game/readback_errors"]
	Settings.data["game/help"] = arg("level", "controller"); Settings.data["game/readback_errors"] = false
	shift({"seed": int(arg("shift_seed", "11")), "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}); await open_desks([&"TWR"])
	var mins := float(arg("minutes", "15")); var t0 := Time.get_ticks_msec(); var next := {}; var limit := int(arg("seconds", "420")) * 1000
	while Sim.time < mins * 60.0 and Time.get_ticks_msec() - t0 < limit:
		if Radio.queue_len(&"TWR") > 1: _sec(0.5); continue
		var x := _next_job(next)
		if x.is_empty():
			_sec(0.5)
			if int(Sim.time * 2) % 4 == 0: await wait(1)
		else: await _handle(x.ac, next)
	var n := 0; for k in sent: n += sent[k]
	var g: Array = brain.stats.filter(func(q): return q.total > 0); var clean := g.filter(func(q): return q.issues.is_empty()).size(); var secs := 0.0; var tt := 0
	for q in g: secs += q.seconds; tt += q.touches
	print("  %.0f min at %s: %d calls %s, landed %d, departed %d, sent around %s" % [Sim.time / 60.0, brain.help(), n, sent, Sim.landed, Sim.departed, around])
	print("  clean calls %d of %d, best row %d, %.1f touches and %.1f s per call, longest wait %s, points %d" % [clean, g.size(), brain.best_streak, tt / maxf(g.size(), 1), secs / maxf(g.size(), 1), UiKit.mmss(waits.max() if not waits.is_empty() else 0.0), Sim.score.get("points", 0)])
	print("  refused: ", refused.map(func(q): return "%s %s: %s" % [q[0].callsign, q[1].t, q[2]])); print("  issues: ", g.filter(func(q): return not q.issues.is_empty()).map(func(q): return "%s %s" % [q.types, q.issues.map(func(i): return "%s %s" % [i.level, i.key])]))
	ok(Sim.time >= mins * 60.0 - 1.0, "only %.1f minutes were played" % (Sim.time / 60.0)); ok(Sim.landed >= 3 and Sim.departed >= 3, "landed %d, departed %d" % [Sim.landed, Sim.departed])
	for k in around: ok(not str(around[k]).contains("no landing clearance") and not str(around[k]).contains("traffic on the runway"), "avoidable go-around: %s, %s" % [k, around[k]])
	ok(waits.is_empty() or waits.max() < 240.0, "somebody waited %s" % UiKit.mmss(waits.max() if not waits.is_empty() else 0.0)); ok(int(Sim.score.get("losses", 0)) == 0, "lost separation")
	ok(g.size() == 0 or clean > g.size() * 0.9, "only %d of %d calls were clean" % [clean, g.size()])
	Settings.data["game/help"] = was; Settings.data["game/readback_errors"] = errs; await close_desks()
	return fails

## The first card on the screen that something can be done about.
func _next_job(next: Dictionary) -> Dictionary:
	var rail := area(&"TWR", "rail"); rail.hot = ""; rail.update()
	for x in rail.list:
		if Sim.time < next.get(x.ac.id, 0.0) or Radio.in_conversation(x.ac): continue
		if _job(x.ac).is_empty(): next[x.ac.id] = Sim.time + 3.0; continue
		return x
	return {}

func _job(a: Aircraft) -> Dictionary:
	var best := {}
	for d in Sim.available_commands(a, &"TWR"):
		if d.enabled and d.primary and brain.warning(d) == "" and (best.is_empty() or d.t in ["LAND", "TAKEOFF"]): best = d
	if a.phase == Aircraft.Phase.FINAL and a.cleared_land and best.get("t", "") == "LAND": return {}
	return best

func _handle(a: Aircraft, next: Dictionary) -> void:
	_sec(1.5); await wait(1); area(&"TWR", "rail").update(true); await wait(2)
	if a.controller != &"TWR": return
	if not await tap(&"TWR", "rail", "call_%d" % a.id): Game.select(a); taps += 1; _sec(TOUCH_S); await wait(2)       # its row on the Planes screen, one touch as well
	var d := _job(a)
	if d.is_empty(): next[a.id] = Sim.time + 3.0; Game.select(null); return
	if a.request != &"": waits.append(Sim.time - a.request_time)
	var before: int = fails.size()
	if brain.cmd_of(d.t).is_empty(): await build(&"TWR", d, a)
	else: while not brain.current_slot().is_empty(): var w := plan(d, a, &"TWR"); if not await enter(&"TWR", w.get(brain.blank, "")): break
	next[a.id] = Sim.time + 6.0
	if a.controller != &"TWR" or brain.stack.is_empty(): return
	if not brain.ready_to_send(): fails.resize(before); fails.append("%s: blanks stay open: %s" % [d.t, brain.open_blanks(brain.cmd_of(d.t)).map(func(s): return s.key)])
	await tap(&"TWR", "foot", "transmit"); sent[d.t] = sent.get(d.t, 0) + 1; brain.clear()
	await wait(1)
