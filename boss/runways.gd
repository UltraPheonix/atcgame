class_name BossRunways
extends RefCounted
## Which way they land, how many an hour Center may send, and what happens on the two runways.

var b: BossBrain
var rate := 30                           ## landings an hour we have agreed with Center
var wish := 0
var back := {}                           ## fewer planes for a while: {was, set, t}. At t, and when we can take them again, Center goes back to the old number, unless somebody has changed it meanwhile
var turning := 0.0                       ## s until the turn is through
var until := {}                          ## pair -> t: closed by the boss until then, 0 = until opened
var seen := {}                           ## pair -> t of the last inspection
var _ask_t := 0.0
var _rate_eff := 30.0
var _opening := {}

func _init(brain: BossBrain) -> void: b = brain; rate = int(b.cfg.get("rate", 30)); for p in Airport.PAIRS: seen[p] = -b.rng.randf_range(600.0, 5000.0)
func tail(rw: String) -> float: var x := b.w.wx(); return -x.wind_kt * cos(deg_to_rad(x.wind_dir - float(Airport.RWY[rw].hdg)))
func wind_turning() -> bool: return turn_time() > 0.0 and turn_time() < b.time + 1800.0
func turn_time() -> float:
	if Sim.weather == null or Sim.weather.frames.is_empty(): return -1.0
	for m in range(5, 95, 5):
		var s := b.w.forecast(Sim.time + m * 60.0); if -float(s.wind_kt) * cos(deg_to_rad(float(s.dir) - float(Airport.RWY[b.w.landing()].hdg))) > 5.0: return b.time + m * 60.0
	return -1.0
func possible() -> int:
	var x := b.w.wx(); var r := 36.0; if x.vis_sm < 0.5: r = 16.0
	elif x.vis_sm < 2.0 or x.ceiling_ft < 500.0: r = 24.0
	elif x.vis_sm < 4.0: r = 30.0
	if b.w.f != null and not b.w.f.ils_ok(b.w.landing()) and x.vis_sm < 4.0: r = minf(r, 8.0)
	if Sim.closed_runways.size() == 1: r = minf(r, 20.0)
	elif Sim.closed_runways.size() > 1: r = 0.0
	if b.staff.seat.get("APP", "") == "" or b.staff.seat.get("TWR", "") == "": r = minf(r, 10.0)
	return int(r)
func effective() -> float: return _rate_eff
func why_not() -> Array:
	var o := []; var x := b.w.wx(); if x.vis_sm < 4.0: o.append("They see %.1f miles" % x.vis_sm)
	if Sim.closed_runways.size() > 0: o.append("Only one runway")
	if b.w.f != null and not b.w.f.ils_ok(b.w.landing()): o.append("No landing beam")
	for i in b.incidents.list: for v in b.fx_of(i): if v.begins_with("rate:"): o.append(i.title); break
	return o
## How each of them is
func lanes() -> Dictionary:
	var a := b.w.f; var rs := {}
	for p in Airport.PAIRS:
		var e: String = p.split("/")[1] if Sim.rwy_config.flow == "WEST" else p.split("/")[0]; var busy: Array = a.jobs.filter(func(j): return j.pair == p and j.state in ["working", "leaving"]) if a != null else []; var shut: bool = Sim.closed_runways.has(p); var age := int((b.time - seen[p]) / 60.0); var r := -1.0; if a != null: r = float(a.surface[p][AirportField.order(e)[0]].rubber)
		rs[p] = {"pair": p, "name": "Runway " + BossWorld.rw(p), "state": "works" if not busy.is_empty() else ("closed" if shut else "open"), "why": Sim.closed_runways.get(p, ""), "until_t": until.get(p, 0.0), "surface": a.surface_text(p, 1).capitalize() if a != null else "Dry", "braking": AirportField.BRAKING[a.worst(p)] if a != null else "good", "codes": a.codes(e) if a != null else [6, 6, 6], "inspected_min": age, "due": age > 120, "beam": {"CAT III": "Ready for fog", "CAT I": "Works", "LOC": "Only half of it", "VISUAL": "None"}.get(a.approach(e).kind, "Works") if a != null else "Works", "lights": a.light(p) if a != null else 1.0, "tail_kt": tail(e), "rubber": maxf(r, 0.0), "busy_with": busy[0].name if not busy.is_empty() else ""}
	return rs
func state() -> Dictionary:
	var a := b.w.f; var x := b.w.wx(); var rs := lanes(); var dem := []
	for k in 9: dem.append({"t": b.time + k * 600.0, "n": b.w.tr.pending.filter(func(p): return p.slot >= Sim.time + k * 600.0 and p.slot < Sim.time + (k + 1) * 600.0).size() if b.w.tr != null else 0})
	return {"flow": Sim.rwy_config.flow, "landing": Sim.rwy_config.arr, "departing": Sim.rwy_config.dep, "turning": turning > 0.0, "rate": rate, "wish": wish, "possible": possible(), "why_not": why_not(), "demand": dem, "waiting_out": b.w.held, "runways": rs, "low_vis": a.low_vis if a != null else false, "wind": {"dir": x.wind_dir, "kt": x.wind_kt, "gust": x.gust_kt}, "turn_t": turn_time(), "snow_mm": a.surface["09L/27R"][1].snow if a != null else 0.0}

# ------------------------------------------------------------------ orders
func turn(flow: String, sure := false) -> Dictionary:
	if flow == Sim.rwy_config.flow: return b.no("That's how we're doing it already.", b.tower())
	var c := AIControllers.config_for(flow); var t := tail(c.arr[0]); if t > 10.0 and not sure: return b.ask_sure("Then they'd land with %d knots from behind. Are you sure?" % int(t), b.tower())
	turning = 240.0; Sim.set_runway_config(c); for i in b.incidents.list: if i.kind == "wind_turned" and not i._needs[0].done: b.incidents._need_done(i, 0); break
	b.touch("runways"); return b.yes("Turning it round. Four minutes with few landings.", b.tower())
func set_rate(n: int, _sure := false) -> Dictionary:
	wish = clampi(n, 10, 36); _ask_t = b.time + 40.0; return b.yes("I'll ask Center. Give me a minute.", "liaison")
## He has Center on the line himself: they answer at once, and Grace has nothing to do with it
func fewer(n: int, s: float) -> Dictionary:
	wish = 0; if not back.is_empty() and rate == back.set: back.t = b.time + s; return b.yes("Another %s, then. Not one more than %d." % [b.span(s), rate], "center")
	if rate <= n: return b.no("You're down to %d an hour already." % rate, "center")
	lower(n, b.time + s); return b.yes("Bay Center. %s an hour, for %s." % [BossBrain.up(_many(n)), BossBrain.low(b.span(s))], "center")
## Not more than n an hour until t: Center does it by itself, whoever has asked for it
func lower(n: int, t: float) -> void:
	wish = 0; if rate <= n: return
	back = {"was": back.was if not back.is_empty() and rate == back.set else rate, "set": n, "t": t}; rate = n; b.touch("runways")
## A large story lets only n an hour come until again() is called, however it ends
func hold(n: int) -> void: lower(n, 9e9)
func again() -> void: if not back.is_empty(): back.t = minf(back.t, b.time)
func more(n: int) -> Dictionary:
	wish = 0; if Sim.time < b.w.stop_until: b.w.stop_until = 0.0; b.touch("runways"); return b.yes("Good to hear. The first ones turn in now.", "center")
	if not back.is_empty() and rate == back.set: n = back.was
	if rate >= n: return b.no("You're getting %d an hour. That's everything we have." % rate, "center")
	if not _agrees(n): return b.no("No. Not %s, not the way it looks at your end." % _many(n), "center")
	back = {}; rate = n; b.touch("runways"); return b.yes("Good to hear. %s an hour, then." % BossBrain.up(_many(n)), "center")
static func _many(n: int) -> String: return {20: "twenty", 24: "twenty-four", 26: "twenty-six", 28: "twenty-eight", 30: "thirty", 32: "thirty-two", 34: "thirty-four", 36: "thirty-six"}.get(n, str(n))
## Whether Center believes that we can take so many
func _agrees(n: int) -> bool: return n <= rate or n <= possible() + 2 and b.phones.trust.center > 25.0
func inspect(p: String, _sure := false) -> Dictionary: return _team("inspect", p, "ops1")
func birds(p: String, _sure := false) -> Dictionary: return _team("birds", p, "ops1")
func clean(p: String, how := "sweep", _sure := false) -> Dictionary: return _team(how, p, "snow")
func _team(kind: String, p: String, who: String) -> Dictionary:
	if b.w.f == null: return b.no("Nobody is there.")
	for i in b.incidents.list: if i.ref.pair == p and i._needs.any(func(n): return n.job == kind and not n.done and n.task == 0): return b.incidents.order(i.id, "send:" + who)
	var x: Dictionary = b.staff.p[who]; if not x.task.is_empty(): return b.no("We're busy with something else right now.", who)
	var r := b.w.f.order_job(kind, p); if not r.ok: return b.no(r.text, who)
	seen[p] = b.time if kind == "inspect" else seen[p]; x.state = "work"; x.doing = AirportField.JOBS[kind][0].to_lower(); x.place = "runway:" + p; b.later_do(AirportField.JOBS[kind][2] + 90.0, func(): if x.task.is_empty(): x.state = "free"; x.since = b.time); return b.yes("On our way to runway %s." % b.w.rw(p), who)
func close(p: String, minutes := 0, reason := "", sure := false) -> Dictionary:
	if not Airport.PAIRS.has(p): return b.no("Which one?")
	if Sim.closed_runways.size() >= 1 and not Sim.closed_runways.has(p) and not sure: return b.ask_sure("Then nobody can land at all. Are you sure?", b.tower())
	b.w.close_runway(p, "boss", reason if reason != "" else "Closed by the boss"); until[p] = b.time + minutes * 60.0 if minutes > 0 else 0.0
	for i in b.incidents.list: if i.ref.pair == p and i._ways.any(func(w): return w.id == "close:rwy") and not i._used.has("close:rwy"): i._used["close:rwy"] = "yes"; i._hold = minf(i._hold, 0.12); b.incidents._refresh(i)
	b.touch("runways"); return b.yes(shut_words(p), b.tower())
func shut_words(p: String) -> String: p = b.w.rw(p); return b.lines.pick(["Runway %s is closed." % p, "%s is shut. Nobody lands there now." % p, "Closed. I'm sending them all away from %s." % p, "%s is closed, and the lamps are off." % p])
func open(p: String, sure := false) -> Dictionary:
	if not Sim.closed_runways.has(p): return b.no("It is open.", b.tower())
	for i in b.incidents.list: if i.ref.pair == p and not sure and (i.stage >= 1 and i._k.place == "runway" or b.incidents.real._cut.has(i.id)): return b.ask_sure("%s. Open it anyway?" % i.title, b.tower())
	var x := b.after.check_of(p); if not x.is_empty() and not sure: return b.ask_sure("The check isn't finished. It'll take until %s. Open it anyway?" % b.clock(x.until), "ops1")
	if not x.is_empty(): b.after.skipped(x)
	b.w.open_runway(p, "boss"); until.erase(p); for i in b.incidents.list: if i.ref.pair == p and sure: b.w.open_runway(p, "boss%d" % i.id)
	b.touch("runways"); if Sim.closed_runways.has(p): return b.no(_held_words(p), b.tower())
	return b.yes("Runway %s is open again." % b.w.rw(p), b.tower())
## His own closure is gone, and somebody else still has it closed
func _held_words(p: String) -> String:
	var why := str(Sim.closed_runways[p]); p = b.w.rw(p); if why.begins_with("Builders"): return "The builders are still on %s. I can't open it under their feet." % p
	return "They're still at work on %s." % p if why.begins_with("Closed for a service") else "%s stays closed: %s." % [p, BossBrain.low(why)]
func reopen(p: String, how := "quick look", sure := false) -> Dictionary:
	if how == "at once": return open(p, true) if sure else b.ask_sure("Nobody's looked at it yet. Are you sure?", b.tower())
	_opening[p] = b.time + (150.0 if how == "quick look" else 420.0); return b.yes("The airfield car looks at it %s, then it is open." % ("once" if how == "quick look" else "from end to end"), "ops1")
func one_runway(p: String, on := true, _sure := false) -> Dictionary:
	if b.w.air != null: if on: b.w.air.avoid_runway(b.w.air.other_pair(p), "boss_one")
	if b.w.air != null and not on: b.w.air.free_runway(b.w.air.other_pair(p), "boss_one")
	return b.yes("Everybody uses %s." % b.w.rw(p) if on else "Both runways again.", b.tower())
func low_vis(on: bool, _sure := false) -> Dictionary:
	if b.w.f == null: return b.no("No field.")
	b.w.f.set_low_vis(on); return b.yes("Fog rules are in force." if on else "Normal rules again.", "ops1")

func tick(dt: float) -> void:
	turning = maxf(0.0, turning - dt); var r := minf(minf(rate + b.talk.rate_more(), possible() + b.talk.rate_more()), b.talk.rate_cap()); if turning > 0.0: r = minf(r, 12.0)
	_rate_eff = maxf(0.0, minf(r, b.fx_rate()))
	if wish > 0 and b.time > _ask_t:
		if _agrees(wish): rate = wish; back = {}; b.say("liaison", "Center agrees: %d an hour." % rate, "phone")
		else: b.say("liaison", "Center says no. They don't believe we can take %d." % wish, "phone")
		wish = 0; b.touch("runways")
	if not back.is_empty() and b.time > back.t:
		if rate != back.set: back = {}
		elif _agrees(back.was): rate = back.was; b.say("center", b.lines.pick(["Bay Center. We're back to %s an hour for you." % _many(rate), "Bay Center. That's over, then. It's %s an hour again." % _many(rate)]), "phone"); b.touch("runways"); back = {}
	for p in until.keys(): if until[p] > 0.0 and b.time > until[p]: b.w.open_runway(p, "boss"); until.erase(p); b.touch("runways")      # only his own closure: what an incident has closed stays closed
	for p in _opening.keys(): if b.time > _opening[p]: _opening.erase(p); seen[p] = b.time; b.after.list.erase(b.after.check_of(p)); open(p, true)        # somebody has looked at it: no risk
