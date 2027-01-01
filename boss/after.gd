class_name BossAfter
extends RefCounted
## What stays when an incident is over. Three endings: good (nobody outside noticed), slow (it is settled, and it has cost something), bad (the airport lives with it for the next hours).
## Every entry: {id, title, text, place, pair, stand, t, until, fx, incident, ending}. fx works like the fx of an open incident (boss/brain.gd fx_on): "rate:24" "late:8" "delay".

const HOLD_MIN := {"slow": [15.0, 25.0], "bad": [40.0, 75.0]}

var b: BossBrain
var list: Array = []
var count := {"good": 0, "slow": 0, "bad": 0}
var _id := 1

func _init(brain: BossBrain) -> void: b = brain
static func ending(i: Dictionary) -> String: return "bad" if i._worst >= 3 else ("slow" if i._worst == 2 else "good")
func fx() -> Array:
	var o := []; for a: Dictionary in list: o += a.fx
	return o
func rate() -> float:
	var r := 99.0; for v: String in fx(): if v.begins_with("rate:"): r = minf(r, float(v.substr(5)))
	return r
func add(i: Dictionary, title: String, text: String, minutes: float, fx_: Array, more := {}) -> Dictionary:
	var a := {"id": _id, "title": title, "text": text, "place": i.get("place", ""), "pair": "", "stand": "", "t": b.time, "until": b.time + minutes * 60.0, "fx": fx_, "incident": i.get("id", 0), "ending": i.get("ending", "bad")}; a.merge(more, true); _id += 1; list.append(a); if i.has("n"): i["_mark"] = title
	b.touch("incidents"); return a

func _crew(i: Dictionary) -> Array:
	var o := []; for t: Dictionary in i.tasks: if b.staff.p.has(t.who) and not o.has(t.who) and t.state in ["done", "working"]: o.append(t.who)
	return o
## An incident has just closed
func settle(i: Dictionary) -> void:
	var e := ending(i); i.ending = e; count[e] += 1; var crew := _crew(i); var far: Dictionary = b.phones.trust
	match e:
		"good":
			for w: String in crew: b.staff.p[w].bond = minf(100.0, b.staff.p[w].bond + 1.5)
			if i._trust != "" and b.staff.p.has(i._handed): var x: Dictionary = b.staff.p[i._handed]; x.bond = minf(100.0, x.bond + 3.0); x.mood = minf(100.0, x.mood + 4.0)      # it was his, and it went well. What he decides wrong costs him more (_bad), and with causes nobody sees at once that happens more often
			if i.large: far.center = minf(100.0, far.center + 5.0); far.press = minf(100.0, far.press + 5.0); far.airlines = minf(100.0, far.airlines + 3.0)
		"slow":
			for w: String in crew: b.staff.p[w].tired = minf(100.0, b.staff.p[w].tired + 6.0)
			far.airlines = maxf(0.0, far.airlines - 2.0); b.day.spend(2.0, "%s took too long" % i.title); var m := b.rng.randf_range(HOLD_MIN.slow[0], HOLD_MIN.slow[1])
			_late(i, m, 4)
		"bad": _bad(i, crew, far)
func _bad(i: Dictionary, crew: Array, far: Dictionary) -> void:
	for w: String in crew: var x: Dictionary = b.staff.p[w]; x.tired = minf(100.0, x.tired + 16.0); x.mood = maxf(0.0, x.mood - 12.0); x.bond = maxf(0.0, x.bond - 3.0)
	for k: String in ["center", "airlines", "press", "town"]: far[k] = maxf(0.0, far[k] - (5.0 if i.large else 3.0))
	b.day.spend(9.0 if i.large else 5.0, "Damage: %s" % i.title); var m := b.rng.randf_range(HOLD_MIN.bad[0], HOLD_MIN.bad[1]) * (1.3 if i.large else 1.0)
	if i.ref.pair != "" and i._k.team in ["airfield", "fire", "snow"] or i._k.src == "plane" and i.ref.pair != "":
		var other: Array = Airport.PAIRS.keys().filter(func(p: String) -> bool: return p != i.ref.pair and Sim.closed_runways.has(p)); var name_: String = BossWorld.rw(i.ref.pair)
		if other.is_empty() and not Sim.closed_runways.has(i.ref.pair): b.runways.close(i.ref.pair, int(m), "a check after %s" % _what(i), true); add(i, "Runway %s is closed" % name_, "It has to be checked on foot after what happened there.", m, [], {"pair": i.ref.pair}); return
		add(i, "One runway carries everything", "Center sends us fewer planes.", m, ["rate:22"], {"pair": i.ref.pair}); return
	if i.ref.stand != "" and Airport.stands.has(i.ref.stand): b.gates.close(i.ref.stand, int(m), i.title); add(i, "%s is out of use" % BossGates.place(i.ref.stand), "It has to be cleaned and repaired first.", m, ["late:4"], {"stand": i.ref.stand}); return
	if i.ref.desk != "":
		var w: String = b.staff.seat.get(i.ref.desk, ""); if b.staff.p.has(w): b.staff.p[w].tired = minf(100.0, b.staff.p[w].tired + 14.0)
		add(i, "Center sends fewer planes", "They have heard how full our desks are.", m, ["rate:24"]); return
	if i.system != "" and b.upkeep.cond.has(i.system): b.upkeep.cond[i.system] = minf(b.upkeep.cond[i.system], 14.0)
	if i.team == "technicians": add(i, "No spare: %s" % b.low(BossSystems.S[i.system][0]) if BossSystems.S.has(i.system) else "No spare left", "Until it has cooled down and is checked, Center sends us fewer planes.", m, ["rate:25"]); return
	_late(i, m, 7)

## Planes that leave late because of it: which ones, and why. The names change as they go
func _late(i: Dictionary, minutes: float, n: int) -> void: var a := add(i, "Late planes: %s" % b.low(i.title), "", minutes, ["late:%d" % n], {"why": i.title}); a.text = names(i.title)
func names(why: String) -> String:
	var l := late().filter(func(a: Aircraft) -> bool: return b.gates.why.get(a.id, "") == why).map(func(a: Aircraft) -> String: return a.callsign)
	return "The next ones at the gates leave later." if l.is_empty() else ("%s leaves late because of it." % l[0] if l.size() == 1 else "%s and %s leave late because of it." % [", ".join(PackedStringArray(l.slice(0, 3 if l.size() > 3 else -1))), l[-1] if l.size() <= 3 else "%d more" % (l.size() - 3)])
## Every plane that stands five minutes longer than planned. All screens count these, and nothing else
func late() -> Array: return Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == Aircraft.Phase.PARKED and Sim.time - a.sched_time > 300.0)
## And none of them without a reason: what it waits for, when nothing has happened to it
const ASKS := {&"CLEARANCE": "DEL", &"PUSH": "GND", &"TAXI": "GND"}
func _reason(a: Aircraft) -> String:
	if Sim.closed_runways.size() >= Airport.PAIRS.size(): return "Both runways are closed"
	for k: String in ["no_push", "no_clearance"]: if b.talk.force.has(k): return "You hold them at the gates"
	if ASKS.has(a.request): var d: String = ASKS[a.request]; return "Nobody sits at the %s desk" % Airport.POSITION_NAMES[StringName(d)] if b.staff.seat.get(d, "") == "" else "%s has not answered yet" % Airport.POSITION_NAMES[StringName(d)]
	return "It came in late"
func _reasons() -> void:
	for a: Aircraft in late():
		var w: String = b.gates.why.get(a.id, ""); if w == "" or _own.get(a.id, "") == w: _own[a.id] = _reason(a); b.gates.why[a.id] = _own[a.id]
	for id: int in _own.keys(): if Sim.by_id(id) == null: _own.erase(id)
	for e: Dictionary in list: if e.get("why", "") != "": e.text = names(e.why)
var _own := {}                           ## plane -> the reason we have found ourselves: that one may change
var _look := 0.0
## What it was, short enough for a line on the glass
func _what(i: Dictionary) -> String: return {"fire": "the fire engines", "snow": "ice", "airfield": "the damage"}.get(i._k.team, "the landing") if i._k.src != "plane" else "the landing"

## The check that still keeps a runway closed, or {}
func check_of(pair: String) -> Dictionary:
	for a: Dictionary in list: if a.pair == pair and pair != "" and a.title.ends_with("is closed") and b.time < a.until: return a
	return {}
## Opened before it was looked at from end to end: the less of it is done, the more likely something still lies there
func skipped(a: Dictionary) -> void:
	var left := clampf((a.until - b.time) / maxf(1.0, a.until - a.t), 0.0, 1.0); list.erase(a); b.touch("incidents"); var x: Dictionary = b.staff.p.get("ops1", {}); if not x.is_empty(): x.bond = maxf(0.0, x.bond - 4.0)
	if b.rng.randf() < left * 0.8: b.incidents.later("debris", b.rng.randf_range(90.0, 420.0), [], {"pair": a.pair})
func tick(dt: float) -> void:
	_look -= dt; if _look <= 0.0: _look = 10.0; _reasons()
	for a: Dictionary in list.duplicate(): if b.time >= a.until: list.erase(a); b.happened("after", "Over: %s" % b.low(a.title), a.place, "good", a.incident); b.touch("incidents")
