extends RefCounted
## The airfield teams as drawn: they reach the holding point when AirportField says so, never touch a runway without permission, work at job.x and go home.
## --only=plough,lamps   just these jobs   --trace   print what happens
const DT := 0.1
var fails := []
var f: AirportField
var w: FieldWorld
var trace := false

func ok(c: bool, m: String) -> void: if not c and fails.size() < 40: fails.append(m)

func fresh(snow := 0.0, temp := 9.0, rain := 0.0) -> void:
	f = AirportField.new(5, Airport.stands.keys()); f.temp_c = temp; f.snow = snow; f.rain = rain; f.wind_kt = 6.0; Game.field = f; w.advance(0.0)

## Seconds go by; returns when `until` says so (or after `most` seconds).
func go(most: float, until: Callable, each := Callable()) -> float:
	var t := 0.0
	while t < most:
		f.step(1.0)
		for i in 10: w.advance(DT); t += DT; if each.is_valid(): each.call()
		if until.call(): break
	return t

func off_runways(why: String, own := "") -> void:
	for t in w.crews.teams:
		for u in t.units:
			for q in [u.v] + ([u.v.trailer] if u.v.trailer != null else []):
				for pair in Airport.PAIRS:
					var r: Dictionary = Airport.PAIRS[pair]
					if pair != own and absf(q.pos.z - r.z) < 62.0 and q.pos.x > r.x0 - 60.0 and q.pos.x < r.x1 + 60.0: ok(false, "%s: a %s is on runway %s at %s" % [why, q.kind, pair, q.pos])

func one(kind: String, pair: String) -> void:
	var name_ := kind + " " + pair; fresh(0.4 if kind in ["plough", "sweep"] else 0.0, -3.0 if kind in ["plough", "sweep", "deice"] else 9.0)
	if kind == "lamps": f.lamps["edge_" + pair] = 0.5
	if kind == "debris": f.drop_debris(pair)
	var id: Variant = f.order_job(kind, pair); var j: Dictionary = f.jobs[0] if not f.jobs.is_empty() else {}
	if j.is_empty(): ok(false, name_ + ": the field took no job (%s)" % id); return
	go(200.0, func(): return j.state == "asks", func(): off_runways(name_ + " driving"))
	ok(j.state == "asks", name_ + ": never asked"); if w.crews.teams.is_empty(): ok(false, name_ + ": nobody drove"); return
	go(6.0, func(): return false, func(): off_runways(name_ + " waiting"))
	var t: FieldCrews.Team = w.crews.teams[0]; var hold := FieldCrews.hold_point(pair); var d: float = t.units[0].v.pos.distance_to(hold); ok(d < 4.0, "%s: %.1f m from the holding point" % [name_, d])
	if trace: print(name_, " at the hold, ", snappedf(d, 0.1), " m away, column: ", t.units.map(func(u): return snappedf(u.v.pos.distance_to(hold), 1)))
	f.permit(j.id); var r: Dictionary = Airport.PAIRS[pair]; var worst := [0.0, 0.0]; var began := f.time
	var track := func() -> void:
		off_runways(name_ + " working", pair)
		if j.state != "working": return
		var x: float = r.x0 + (r.x1 - r.x0) * float(j.x); var e: float = absf(t.units[0].v.pos.x - x); var frac: float = float(j.x)
		if frac > 0.30: worst[0] = maxf(worst[0], e)
		if frac > 0.30: for u in t.units: worst[1] = maxf(worst[1], absf(u.v.pos.z - r.z))
	go(470.0 if kind != "rubber" else 200.0, func(): return j.state != "working", track)
	if kind == "rubber": f.recall(j.id)                                    # nine minutes of work: call them off instead
	ok(j.state != "working", name_ + ": never finished")
	var clear := go(120.0, func(): return not f.jobs.has(j)); var late := go(60.0, func(): return w.crews.teams.all(func(q): return q.units.all(func(u): return absf(u.v.pos.z - r.z) > 45.0))); ok(late < 14.0, "%s: still on the runway %.0f s after the field called it clear" % [name_, late])
	var lim: float = {"lamps": 130.0, "debris": 50.0}.get(kind, 30.0); ok(worst[0] < lim, "%s: up to %.0f m away from where the field says it works" % [name_, worst[0]]); ok(worst[1] < 24.0, "%s: %.0f m off the centre line" % [name_, worst[1]])
	var home := go(400.0, func(): return w.crews.teams.is_empty(), func(): off_runways(name_ + " going home", pair))
	ok(w.crews.teams.is_empty(), name_ + ": still not home"); if trace: print(name_, " worked ", f.time - began - home, " s, worst x error ", snappedf(worst[0], 0.1), " widest ", snappedf(worst[1], 0.1), ", off after ", snappedf(clear, 1), "+", snappedf(late, 1), " s, home after ", snappedf(home, 1), " s")

func run() -> Array:
	trace = OS.get_cmdline_user_args().has("--trace"); var only := []
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7).split(",")
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; Sim.aircraft.clear(); w = FieldWorld.new(); tree.root.add_child(w); w.set_process(false)
	var t0 := Time.get_ticks_msec()
	for q in [["inspect", "09R/27L"], ["plough", "09R/27L"], ["sweep", "09L/27R"], ["deice", "09R/27L"], ["rubber", "09L/27R"], ["lamps", "09R/27L"], ["birds", "09L/27R"], ["debris", "09R/27L"]]: if only.is_empty() or q[0] in only: one(q[0], q[1])
	if trace: print("took ", (Time.get_ticks_msec() - t0) / 1000.0, " s")
	w.queue_free(); Game.field = null; await tree.process_frame; return fails
