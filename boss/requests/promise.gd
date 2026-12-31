class_name BossPromise
extends RefCounted
## Is a promise kept? One look at the airport as it is now, never at what somebody has pressed: a plane is here or gone, a stand is free or not, a runway closed or open.
##   BossPromise.look(b, terms, data) -> {state, now, busy, due}
##     state: "wait" nothing has been done for it yet   "on" it is on its way or holds so far   "done"   "fail" it cannot be kept any more   "lost" the thing itself is gone, nobody's fault
##     now:   how it stands, a few words for the page "Agreed". A fact, never a verdict        busy: they are at it, so the time agreed no longer counts        due: it moves with the plane (b.time, only when there is one)
## terms.what (and what else is in it):
##   wait     cs until             the plane is still here at `until`
##   leave    cs                   the plane has pushed back
##   first    cs job               the truck is at this plane
##   stand    key cs kinds list apart truck     the plane comes to a stand of these kinds (or one of the list), a free one; apart: m around it without passengers
##   line     t0 spare             Pavel is at the switch when they begin, then the spare line is off as long as they need it
##   runway   pair minutes hard    the runway is closed for them until they are off it
##   rate     max from until       no more landings an hour than that, from then on
##   machine  id who               its service has begun

const P := Aircraft.Phase
const JOB := {"fuel": "a fuel truck", "bags": "its bags", "clean": "the cleaners", "board": "its passengers"}

static func look(b: BossBrain, t: Dictionary, x: Dictionary) -> Dictionary:
	match str(t.get("what", "")):
		"wait": return _wait(b, t)
		"leave": return _leave(b, t)
		"first": return _first(b, t)
		"stand": return _stand(b, t, x)
		"line": return _line(b, t, x)
		"runway": return _runway(b, t, x)
		"rate": return _rate(b, t, x)
		"machine": return _machine(b, t)
	return _is("lost", "")
static func _is(state: String, now: String, more := {}) -> Dictionary: return {"state": state, "now": now, "busy": false, "due": -1.0}.merged(more, true)

# ------------------------------------------------------------------ finding it again
static func plane(cs: String) -> Aircraft: return Sim.find(cs)
static func gone(a: Aircraft) -> bool: return a == null or a.phase == P.CRASHED
## The plan of a plane, also of one that had no call sign yet when somebody spoke about it (key "in12"): it gets one when it comes into sight
static func visit(b: BossBrain, t: Dictionary) -> Dictionary:
	var key: String = t.get("key", ""); var cs: String = t.get("cs", ""); if key == "" and cs == "": return {}
	for v: Dictionary in b.gates._visits: if cs != "" and v.ac_id != 0 and v.callsign == cs or key != "" and v.key == key: return v
	if key == "": return {}
	for a: Aircraft in Sim.aircraft: if a.tags.get("boss_key", "") == key and a.is_arrival: t.cs = a.callsign; return b.gates.visit("ac%d" % a.id)
	return {}
static func at(t: float, b: BossBrain) -> String: return b.clock(b.time + t - Sim.time)
static func spot(stand: String) -> String: return ("gate " if Airport.stands.get(stand, {}).get("kind", "") == "gate" else "stand ") + stand
## Stands within so many metres
static func near(stand: String, m: float) -> Array:
	var s: Dictionary = Airport.stands.get(stand, {}); if s.is_empty(): return []
	return Airport.stands.keys().filter(func(o: String) -> bool: return o != stand and Airport.stands[o].kind == s.kind and absf(Airport.stands[o].x - s.x) <= m)
## Planes with people in or around them on these stands. An empty plane that is parked for the night bothers nobody
static func people_at(b: BossBrain, l: Array, but := "") -> Array:
	return b.gates._visits.filter(func(v: Dictionary) -> bool: return v.stand in l and v.callsign != but and v.people > 0 and v.state in ["here", "leaving", "landed"])

# ------------------------------------------------------------------ planes
static func _wait(b: BossBrain, t: Dictionary) -> Dictionary:
	var a := plane(t.cs); var here: bool = a != null and a.phase == P.PARKED
	if b.time >= t.until - 15.0 and (here or a != null and a.on_ground): return _is("done", "waited until %s" % b.clock(t.until))
	if a == null: return _is("lost", "isn't here any more")
	if not here: return _is("fail", "has left")
	var goes := b.time + a.sched_time - Sim.time; if goes >= t.until - 45.0: return _is("on", "%s, waits until %s" % [spot(a.stand), b.clock(goes)])
	return _is("wait", "%s, leaves at %s" % [spot(a.stand), b.clock(maxf(goes, b.time + 60.0))])
static func _leave(b: BossBrain, t: Dictionary) -> Dictionary:
	var a := plane(t.cs); if gone(a): return _is("lost", "isn't here any more")
	if a.phase != P.PARKED: return _is("done", "rolling")
	var u: Dictionary = b.ramp.turn_of("ac%d" % a.id); var m: String = b.ramp.missing(u) if not u.is_empty() else ""
	if m == "": return _is("on", "%s, ready to go" % spot(a.stand))
	return _is("on" if u.first else "wait", "%s, waits for %s" % [spot(a.stand), JOB[m]] if u.jobs[m].state in ["waits", "way"] else "%s, %s, %s" % [spot(a.stand), {"fuel": "fuelling", "bags": "loading", "clean": "cleaning", "board": "boarding"}[m], BossBrain.mins(b.ramp.ready_in(u))])
static func _first(b: BossBrain, t: Dictionary) -> Dictionary:
	var a := plane(t.cs); if gone(a): return _is("lost", "isn't here any more")
	var u: Dictionary = b.ramp.turn_of("ac%d" % a.id); if a.phase != P.PARKED or u.is_empty(): return _is("done", "has its fuel")
	var j: Dictionary = u.jobs[t.job]; if j.state in ["work", "done"]: return _is("done", "the truck is there" if j.state == "work" else "has its fuel")
	if j.state == "way": return _is("on", "the truck is on its way")
	var n: int = b.ramp._before(u, t.job); return _is("on" if u.first else "wait", "next in line" if n <= 0 else "%s before it" % ("one" if n == 1 else str(n)))
static func good_stand(b: BossBrain, t: Dictionary, stand: String) -> bool:
	if not Airport.stands.has(stand): return false
	if not (t.get("list", []) as Array).is_empty() and not stand in t.list or (t.get("list", []) as Array).is_empty() and not Airport.stands[stand].kind in t.kinds: return false
	return float(t.get("apart", 0.0)) <= 0.0 or people_at(b, near(stand, t.apart), t.get("cs", "")).is_empty()
static func _stand(b: BossBrain, t: Dictionary, x: Dictionary) -> Dictionary:
	var v := visit(b, t); if v.is_empty(): return _is("lost", "isn't coming here any more")
	var ok := good_stand(b, t, v.stand); var where := spot(v.stand); var o: Aircraft = b.w.at_stand(v.stand)
	if v.state == "here" or v.kind == "departure":
		if not ok: return _is("fail", "stands at %s" % where)
		if t.get("truck", false) and not x.get("truck_in", false): return _is("on", "%s, no truck yet" % where, {"due": b.time + 60.0} if b.time < x.get("doors", INF) else {})
		return _is("done", "at %s" % where)
	var lands: String = at(v.t0, b); var due: float = b.time + v.t0 - Sim.time + 420.0
	if not ok: return _is("wait", ("%s, people next door" if good_stand(b, t.merged({"apart": 0.0}, true), v.stand) else "booked at %s") % where, {"due": due})
	if o != null and o.id != v.ac_id: return _is("wait", "%s, %s is still on it" % [where, o.callsign], {"due": due})
	if b.w.f != null and not b.w.f.stand_ok(v.stand): return _is("wait", "%s is closed" % where, {"due": due})
	return _is("on", "%s is free, here at %s" % [where, lands], {"due": due})

# ------------------------------------------------------------------ the ground, the power, the numbers
static func _slot(b: BossBrain, m: String, from: float, to: float) -> Dictionary:
	for s: Dictionary in b.upkeep.slots: if s.machine == m and (s.state in ["walking", "working"] or s.state in ["planned", "done"] and s.t0 >= from and s.t0 <= to): return s
	return {}
## Pavel is where the switch is: his work on the lines is booked for that time, or he has begun it
static func at_switch(b: BossBrain, t: Dictionary) -> bool: var s := _slot(b, "grid", t.t0 - 420.0, t.t0 + 360.0); return not s.is_empty() and s.state in ["walking", "working", "done"]
static func _line(b: BossBrain, t: Dictionary, x: Dictionary) -> Dictionary:
	if x.get("back", 0.0) > 0.0: return _is("done", "back since %s" % b.clock(x.back))
	if x.get("off", 0.0) > 0.0: return _is("on", "off since %s" % b.clock(x.off), {"busy": true})
	if at_switch(b, t): return _is("on", "%s is on it" % b.staff.The("electric"))      # he has opened the switch himself: that is the line they want
	if b.w.f == null or b.w.f.faults.has("feed_north") or b.w.f.faults.has("feed_south"): return _is("lost", "one line is dead anyway")
	var s := _slot(b, "grid", t.t0 - 420.0, t.t0 + 360.0); return _is("on", "%s goes at %s" % [b.staff.name_of("electric"), b.clock(s.t0)]) if not s.is_empty() else _is("wait", "nobody at the switch yet")
static func _runway(b: BossBrain, t: Dictionary, x: Dictionary) -> Dictionary:
	var shut: bool = Sim.closed_runways.has(t.pair)
	if x.get("out", 0.0) > 0.0: return _is("done", "off it since %s" % b.clock(x.out))
	if x.get("chased", false): return _is("fail", "opened too early")
	if x.get("start", 0.0) > 0.0: return _is("on", "working since %s" % b.clock(x.start), {"busy": true})
	return _is("on", "closed, they drive in", {"busy": true}) if shut else _is("wait", "still open")
static func _rate(b: BossBrain, t: Dictionary, x: Dictionary) -> Dictionary:
	var r: int = b.runways.rate; if b.time >= t.until: return _is("done", "%d an hour" % r)
	if r <= t.max: x.over = 0.0; return _is("on", "%d an hour now" % r, {"busy": true})
	if b.time < t.from: return _is("on" if b.runways.wish > 0 and b.runways.wish <= t.max else "wait", "%d an hour now" % r)
	x.over = float(x.get("over", 0.0)) if float(x.get("over", 0.0)) > 0.0 else b.time; return _is("fail" if b.time - x.over > 150.0 else "wait", "%d an hour now" % r)
static func _machine(b: BossBrain, t: Dictionary) -> Dictionary:
	var s := _slot(b, t.id, t.t - 60.0, INF)
	if not s.is_empty() and s.state in ["working", "done"]: return _is("done", "%s is on it" % b.staff.The(s.who) if s.state == "working" else "done")
	if not s.is_empty(): return _is("on", "%s goes there now" % b.staff.name_of(s.who) if s.state == "walking" else ("planned for %s" % b.clock(s.t0) if s.t0 > b.time else "nobody is free for it"), {})
	return _is("wait", "not planned yet")
