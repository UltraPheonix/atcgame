extends RefCounted
## Stages accidents and near misses in the real simulation for the inquiry tests and pictures. Its own suite only checks that they happen.
## Every stage returns {event, record, clips, ids} or {} when nobody came near anybody.
const Kit := preload("res://tests/flight_kit_test.gd")
const Recorder := preload("res://inquiry/recorder.gd")
const Finding := preload("res://inquiry/finding.gd")
const P := Aircraft.Phase
const NM := 1852.0

static func fresh(o := {}) -> Recorder:
	Kit.fresh(o); Sim.wx.wind_kt = 3.0; Sim.wx.gust_kt = 0.0
	var r := Recorder.new(); r.attach()
	return r

static func on_final(cs: String, type: String, rw: String, nm: float, o := {}) -> Aircraft:
	var f := Airport.final_point(rw, nm)
	var d := {"phase": P.FINAL, "approach_runway": rw, "pos": Vector3(f.x, Airport.glide_y(nm * NM), f.z), "controller": &"TWR", "checked_in": true, "stand": "3"}
	d.merge(o, true)
	return Kit.arrival(cs, type, "KELPP", "3", d)

static func holding(cs: String, type: String, rw := "27L", o := {}) -> Aircraft:
	var d := {"phase": P.HOLD_SHORT, "assigned_runway": rw, "controller": &"TWR", "has_clearance": true, "checked_in": true}; d.merge(o, true)
	return Kit.departure(cs, type, "", "SALTY", d)

## Position relative to the final approach of 27R: miles out, miles to the right.
static func vect(cs: String, type: String, along: float, right: float, alt: float, hdg: float, o := {}) -> Aircraft:
	var f := Airport.final_point("27R", along)
	var d := {"pos": Vector3(f.x, Units.y_from_alt(alt), f.z - right * NM), "asg_heading": hdg, "heading": hdg, "track": hdg, "asg_alt": alt, "checked_in": true, "ias": 210.0}
	d.merge(o, true)
	return Kit.arrival(cs, type, "KELPP", "3", d)

## Waiting to cross 27L after landing on the north runway.
static func at_crossing(cs: String, type: String, x := 1120.0) -> Aircraft:
	return Kit.arrival(cs, type, "KELPP", "3", {"phase": P.VACATING, "controller": &"TWR", "checked_in": true, "pos": Vector3(x, 0, -540), "heading": 180.0, "approach_runway": "27R"})

## Runs until somebody collides or passes very close. each(t) may give instructions.
static func watch(r: Recorder, each: Callable, limit := 400.0) -> Dictionary:
	var hit := {}
	var on_crash := func(a, b, p): if hit.is_empty(): hit.merge({"kind": "crash", "a": a.id, "b": b.id if b != null else -1, "t": Sim.time, "pos": p, "d": 0.0, "h": 0.0, "v": 0.0})
	var on_close := func(i): if hit.is_empty(): hit.merge({"kind": "near", "a": i.a, "b": i.b, "t": i.t, "d": i.d, "h": i.h, "v": i.v, "what": i.kind})
	Bus.crash.connect(on_crash); r.very_close.connect(on_close)
	var t0: float = Sim.time; var after := 0.0
	var near := INF
	while Sim.time - t0 < limit and after < 1.5:
		each.call(Sim.time - t0); Sim.step(0.1); r.tick()
		if Sim.aircraft.size() > 1: near = minf(near, Sim.aircraft[0].pos.distance_to(Sim.aircraft[1].pos))
		if not hit.is_empty(): after += 0.1
	Bus.crash.disconnect(on_crash); r.very_close.disconnect(on_close)
	if hit.is_empty(): r.detach(); print("      nobody met: %.0f m, phases %s, alerts %s" % [near, Sim.aircraft.map(func(x): return x.phase_name()), Sim.separation.losses.map(func(l): return l.text)]); return {}
	hit.staffing = Game.staffing.duplicate()
	r.finish(); r.detach()
	return {"event": hit, "record": r.snapshot(), "clips": r.clips, "recorder": r}

static func cmd(a: Aircraft, c: Dictionary) -> void:
	var x: Dictionary = Sim.execute(a, c)
	if not x.ok: print("      refused %s %s: %s" % [a.callsign, c, x.reason])

# ------------------------------------------------------------------ the six that matter most
## In fog somebody is waiting on the runway, and the next arrival is cleared to land on top of it.
static func land_occupied(nm := 3.0, sick := false) -> Dictionary:
	var r := fresh({"weather": "fog"}); var b := holding("MBA214", "A320"); var a := on_final("SKL88", "B738", "27L", 7.0); var done := [false, false]
	if sick: a.emergency = "fuel" # no fuel for another round: it lands whatever is in the way
	return watch(r, func(t):
		if t > 1.0 and not done[0]: done[0] = true; cmd(b, {"t": "LUAW", "runway": "27L"})
		if not done[1] and -Airport.rwy_local("27L", a.pos).x < nm * NM: done[1] = true; cmd(a, {"t": "LAND", "runway": "27L"}))

## The player lets somebody cross with a landing seconds away.
static func cross_wrong(out := 0.35) -> Dictionary:
	var r := fresh(); var b := at_crossing("HBL4331", "E190"); var a := on_final("MBA77", "A321", "27L", 4.0); var done := [false, false]
	return watch(r, func(t):
		if t > 2.0 and not done[0]: done[0] = true; cmd(a, {"t": "LAND", "runway": "27L"})
		if not done[1] and -Airport.rwy_local("27L", a.pos).x < out * NM and b.request == &"CROSS": done[1] = true; cmd(b, {"t": "CROSS", "runway": "09R/27L"}))

## Takeoff on 27L while somebody lands on the same strip from the other end.
static func takeoff_against(out := 2.2) -> Dictionary:
	var r := fresh(); var b := holding("NTC360", "B738"); var a := on_final("AUR397", "A320", "09R", 6.0); var done := [false, false]
	return watch(r, func(t):
		if t > 2.0 and not done[0]: done[0] = true; cmd(a, {"t": "LAND", "runway": "09R"})
		if not done[1] and -Airport.rwy_local("09R", a.pos).x < out * NM: done[1] = true; cmd(b, {"t": "TAKEOFF", "runway": "27L", "heading": -1}))

## A small jet follows a heavy after half a minute. The simulation has no wake upsets of its own yet, so the loss of control is staged.
static func wake(gap := 35.0) -> Dictionary:
	var r := fresh(); var h := holding("RDG3758", "B77W"); var s := {"b": null, "off": INF, "go": false}
	return watch(r, func(t):
		if t > 1.0 and not s.go: s.go = true; cmd(h, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
		if s.off == INF and h.phase == P.CLIMB: s.off = Sim.time; s.b = holding("HBL12", "E190")
		if s.b != null and Sim.time - s.off > gap and not s.b.cleared_takeoff and s.b.phase == P.HOLD_SHORT: cmd(s.b, {"t": "TAKEOFF", "runway": "27L", "heading": -1, "wake": true})
		if s.b != null and s.b.phase == P.CLIMB and s.b.pos.y > 130.0: Sim.crash(s.b, null))

## Two arrivals side by side, one of them turned into the other.
static func turned_together(by := "PLAYER", more := Callable()) -> Dictionary:
	var r := fresh(); Game.staffing[&"APP"] = by
	var a := vect("SNT520", "A320", 14.0, 5.0, 4000.0, 90.0); var b := vect("SKL2913", "B738", 13.3, -1.0, 4000.0, 90.0, {"ias": 210.0}); var done := [0]
	return watch(r, func(t):
		if t > 5.0 and done[0] == 0: done[0] = 1; cmd(b, {"t": "SPEED", "kt": 210})
		if t > 20.0 and done[0] == 1: done[0] = 2; cmd(a, {"t": "HEADING", "hdg": 180, "turn": "R"})
		if t > 32.0 and done[0] == 2: done[0] = 3; cmd(b, {"t": "HEADING", "hdg": 360, "turn": "L"})
		if more.is_valid(): more.call(t, a, b))

## A crew goes over the holding line without anybody telling it to.
static func own_way(out := 0.35) -> Dictionary:
	var r := fresh(); var b := at_crossing("N446RW", "E190"); var a := on_final("MBA802", "A320", "27L", 4.0); var done := [false, false]
	return watch(r, func(t):
		if t > 2.0 and not done[0]: done[0] = true; cmd(a, {"t": "LAND", "runway": "27L"})
		if not done[1] and -Airport.rwy_local("27L", a.pos).x < out * NM and b.request == &"CROSS": done[1] = true; walk_over(b))

static func walk_over(b: Aircraft) -> void:
	var st = Sim.state_of(b)
	for x in st.stops: if x.kind == "cross" and not x.done: x.done = true; break
	b.holding = false; Sim.ground.refresh_limit(b, st)

## Tries a few timings until one of them ends badly.
static func force(f: Callable, tries: Array, crash_only := false) -> Dictionary:
	var kept := {}
	for x in tries:
		var s: Dictionary = f.call(x)
		if s.is_empty(): continue
		s["try"] = x
		if s.event.kind == "crash": return s
		if kept.is_empty() or s.event.d < kept.event.d: kept = s
	return {} if crash_only else kept

func run() -> Array:
	var out := []
	for c in [["land_occupied", [3.0]], ["cross_wrong", [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6]], ["takeoff_against", [1.2, 1.8, 2.4]], ["wake", [35.0]], ["own_way", [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6]]]:
		var s := force(Callable(get_script(), c[0]), c[1])
		print("  %-16s %s" % [c[0], "nothing happened" if s.is_empty() else "%s at %.1f s, try %s, %.0f m apart" % [s.event.kind, s.event.t, s.try, s.event.d]])
		if s.is_empty(): out.append(c[0] + ": nothing happened")
		else: tell(s)
	var q := turned_together()
	print("  turned_together  %s" % ["nothing" if q.is_empty() else "%s at %.1f s, %.0f m apart" % [q.event.kind, q.event.t, q.event.d]])
	if q.is_empty(): out.append("turned_together: nothing happened")
	else: tell(q)
	var z := land_occupied(3.0, true)
	if z.is_empty() or z.event.kind != "crash": out.append("no collision in the fog")
	else: tell(z)
	return out

static func tell(s: Dictionary) -> Dictionary:
	var f := Finding.make(s.record, s.event)
	print("    ---- %s, %s, %s (%s) at %s" % [f.kind, f.code, f.title, f.place, f.clock]); print("    %s\n    %s" % [f.headline, f.verdict])
	for c in f.chain: print("      %s %-9s %s%s | %s  <%s>" % [c.clock, c.kind, "* " if c.root else "", c.text, c.sub, c.by])
	for c in f.saw: print("      saw: %s: %s" % [c.callsign, c.text])
	for c in f.prevent: print("      way out: %s %s" % [c.text, "(until %s, %d s before)" % [c.clock, c.before] if c.clock != "" else ""])
	print("      shares %s  cost %s  lesson: %s" % [f.shares, f.cost, f.lesson])
	return f
