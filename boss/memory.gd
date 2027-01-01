class_name BossMemory
extends RefCounted
## The evening of the boss on paper: what is open, who sits where and how tired he is, what is planned, broken, closed and promised. core/freeplay.gd keeps it in the same file
## as the airport itself (clock, weather, machines). Planes are not kept, new ones come by the timetable, so an incident with a plane in the air is told as settled. The serious ones with a story (boss/ops/) go on where they were.
##   BossMemory.of(brain)                    everything as plain data
##   BossMemory.into(brain, data, hours)     lays it out again, `hours` later (0 = where it was left)

const PERSON := ["place", "state", "tired", "mood", "bond", "skill", "ill", "break_s", "desk", "talked"]
const UPKEEP := ["spent", "budget", "stock", "cond", "notes", "coming", "_slot"]
const DAY := ["number", "fig", "entries", "money", "_mean", "_n", "_t0"]
const OPEN := ["stage", "heat", "cause", "_hold", "_fx", "_safe", "_worst", "_handed", "_orders", "_left_alone", "story", "large", "quiet", "sure", "bogus", "_pace"]
const MORE := ["end", "snagged", "words"]      ## what only some of them have: how good the work was

static func _read(o: Object, names: Array) -> Dictionary:
	var d := {}; for n: String in names: var v: Variant = o.get(n); d[n] = v.duplicate(true) if v is Dictionary or v is Array else v
	return d
static func _lay(o: Object, d: Variant, names: Array) -> void:
	if not d is Dictionary: return
	for n: String in names: if d.has(n): o.set(n, Keep.fit(o.get(n), d[n]))

## Which part it is, out of i._x: without it an incident would come back about another machine than the one that is broken
const PART := ["id", "fault", "n", "card", "branch", "door", "cam", "way", "sites", "line", "pump", "pos", "end", "aerial", "kind", "part"]
static func of(b: BossBrain) -> Dictionary:
	var s := {"v": 2, "time": b.time, "hands": b._hands, "open": [], "people": {}, "seat": b.staff.seat.duplicate(), "helper": b.staff.helper.duplicate(), "joined": b.staff.joined.duplicate(), "upkeep": _read(b.upkeep, UPKEEP), "day": _read(b.day, DAY), "trust": b.phones.trust.duplicate(), "rights": b.trust.on.duplicate(), "wrong": b.trust.wrong.duplicate(), "used": b.trust.used.duplicate(),
		"after": b.after.list.duplicate(true), "count": b.after.count.duplicate(), "rate": b.runways.rate, "rate_back": [b.runways.back.was, b.runways.back.set, b.runways.back.t - b.time] if not b.runways.back.is_empty() else [], "seen": b.runways.seen.duplicate(), "until": b.runways.until.duplicate(), "stands": b.gates.closed_until.duplicate(), "why": {}, "debts": [], "slots": [], "director": _read(b.director, ["phase", "left", "waves", "made", "_next", "_large", "_story", "_recent"]),
		"lesson": b.lesson.at if b.lesson.on else -9, "calls": b.phones.log.slice(-12), "ops": b.ops.save(), "channels": b.channels.keep(), "book": b.book.save(), "clerk": b.clerk.save(), "next": b.incidents._next, "handled": b.incidents.done.size(), "landed": Sim.landed - b.day._landed0, "departed": Sim.departed - b.day._dep0, "last": b.incidents.last_closed(6).map(func(i: Dictionary) -> Dictionary: return {"title": i.title, "outcome": i.outcome, "ending": i.ending, "t1": i.t1})}
	s.door = b.door.save(); s.soon = b.incidents._soon.map(func(q: Dictionary) -> Dictionary: return {"left": q.t - b.time, "kind": q.kind, "ref": q.ref.duplicate(), "owed": q.get("owed", "-")})
	s.force = b.talk.force.keys(); s.stop = maxf(0.0, b.w.stop_until - Sim.time); s.close = maxf(0.0, b.talk.close_t - b.time)
	for p: String in b.runways.until: s.why[p] = str(Sim.closed_runways.get(p, ""))
	if b.incidents.minds != null: s.minds = b.incidents.minds.save()
	if b.incidents.found != null: s.found = b.incidents.found.save()
	if b.incidents.spare != null: s.spare = b.incidents.spare.save()
	if b.upkeep.window != null: s.window = b.upkeep.window.save()
	s.lines = b.lines.save(); s.airlines = b.phones.air.save()
	for id: String in b.staff.p: var x: Dictionary = b.staff.p[id]; s.people[id] = _pick(x, PERSON); if x.extra: s.people[id].extra = x.role
	for d: Dictionary in b.upkeep.debts: s.debts.append({"sys": d.sys, "kind": d.kind, "text": d.text, "t": d.t, "x": _pick(d.i._x, PART), "ref": d.i.ref.duplicate(), "system": d.i.system})
	for q: Dictionary in b.upkeep.slots: if q.state in ["planned", "walking", "working"]:
		var c := q.duplicate(); if q.state != "planned": c.t1 = b.time + maxf(60.0, float(c.t1) - float(c.t0)); c.t0 = b.time      # begun: it is taken up again at once, however long ago that was
		c.state = "planned"; s.slots.append(c)
	for i: Dictionary in b.incidents.list:
		if b.ops.of(i) != null: s.open.append({"kind": i.kind, "id": i.id, "n": i.n, "age": b.time - i.t0, "ref": i.ref.duplicate(), "story": i.story.duplicate(true), "handed": i._handed, "op": b.ops.of(i).save()}); continue      # it goes on where it was, with its plane
		if i._k.src == "plane" or i.kind == "flat_tyre": s.last.append({"title": i.title, "outcome": "The tyre was changed while you were away." if i.kind == "flat_tyre" else "It landed safely while you were away.", "ending": "good", "t1": b.time}); continue
		var o := _pick(i, OPEN + MORE); o.kind = i.kind; o.wait = i._wait.map(func(w: Dictionary) -> Array: return [w.w.id, w.t - b.time]); for p: Array in BossSpare.PLAYED.values(): if p[0] == i.title: o.title = i.title
		o.id = i.id; o.n = i.n; o.age = b.time - i.t0; o.ref = i.ref.duplicate(); o.ref.ac_id = 0; o.ref.callsign = ""; o.needs = i._needs.map(func(n: Dictionary) -> Dictionary: return {"done": n.done, "left": n.left, "work": n.work}); o.used = i._used.duplicate(); o.x = _pick(i._x, PART)
		o.services = i.services.filter(func(v: Dictionary) -> bool: return v.state in ["coming", "there", "working"]).map(func(v: Dictionary) -> Dictionary: return {"id": v.id, "left_s": v.left_s, "need": v.need, "state": "coming" if v.state == "coming" else "there", "work": v.work})
		o.who = i.tasks.filter(func(t: Dictionary) -> bool: return t.need >= 0 and t.state in ["waits", "going", "working"]).map(func(t: Dictionary) -> String: return t.who); s.open.append(o)
	if b.phones.requests != null: s.requests = b.phones.requests.save()
	if b.phones.claims != null: s.claims = b.phones.claims.save()
	return s
static func _pick(x: Dictionary, names: Array) -> Dictionary:
	var d := {}; for n: String in names: if x.has(n): var v: Variant = x[n]; d[n] = v.duplicate(true) if v is Dictionary or v is Array else v
	return d

static func into(b: BossBrain, s: Dictionary, hours := 0.0) -> void:
	if int(Keep.fit(0, s.get("v", 0))) != 2: return
	b.mute = true; b.book.quiet = true; var gone := hours * 3600.0; b.time = Keep.fit(0.0, s.get("time")) + gone; b._hands = Keep.fit(false, s.get("hands")) or hours > 0.0
	_lay(b.upkeep, s.get("upkeep"), UPKEEP); _lay(b.day, s.get("day"), DAY); Keep.only(b.upkeep.cond, BossUpkeep.M.keys()); Keep.only(b.upkeep.stock, BossUpkeep.PART.keys()); b.upkeep.coming = b.upkeep.coming.filter(func(c: Variant) -> bool: return c is Dictionary and BossUpkeep.PART.has(c.get("part")) and c.has("t"))
	b.day._landed0 = Sim.landed - int(Keep.fit(0, s.get("landed"))); b.day._dep0 = Sim.departed - int(Keep.fit(0, s.get("departed")))
	b.channels.lay(s.get("channels")); b.phones.trust = Keep.fit(b.phones.trust, s.get("trust")); b.phones.log = Keep.fit([], s.get("calls")); for k: String in ["rights", "wrong", "used"]: var d: Dictionary = {"rights": b.trust.on, "wrong": b.trust.wrong, "used": b.trust.used}[k]; var v: Variant = s.get(k); if v is Dictionary: for r: String in d.keys(): d[r] = Keep.fit(d[r], v.get(r))
	b.after.count = Keep.fit(b.after.count, s.get("count")); b.runways.rate = clampi(Keep.fit(30, s.get("rate")), 10, 36); b.incidents._next = maxi(1, Keep.fit(1, s.get("next")))
	for p: String in Airport.PAIRS: b.runways.seen[p] = float(s.get("seen", {}).get(p, b.runways.seen[p]))
	if b.incidents.minds != null: b.incidents.minds.lay(s.get("minds"), gone)
	if b.incidents.found != null: b.incidents.found.lay(Keep.fit({}, s.get("found")), gone)
	if b.incidents.spare != null: b.incidents.spare.lay(Keep.fit({}, s.get("spare")), gone)
	if b.upkeep.window != null: b.upkeep.window.lay(Keep.fit({}, s.get("window")), gone)
	b.lines.lay(s.get("lines")); if gone < 2700.0: b.phones.air.lay(s.get("airlines"))      # what he has promised an airline
	_people(b, s, gone); _lay(b.director, s.get("director"), ["phase", "left", "waves", "made", "_next", "_large", "_story", "_recent"])
	# ---- what was closed stays closed
	for a: Variant in Keep.fit([], s.get("after")): if a is Dictionary and a.has_all(["title", "text", "until", "fx", "pair", "stand"]) and a.until > b.time: b.after.list.append(a)
	for p: String in Keep.fit({}, s.get("until")): if Airport.PAIRS.has(p) and (float(s.until[p]) <= 0.0 and gone <= 0.0 or float(s.until[p]) > b.time): b.w.close_runway(p, "boss", str(s.get("why", {}).get(p, "Closed by the boss"))); b.runways.until[p] = float(s.until[p])
	for d: String in Keep.fit({}, s.get("stands")): if Airport.stands.has(d) and float(s.stands[d]) > b.time: b.gates.close(d, int((float(s.stands[d]) - b.time) / 60.0) + 1, "Out of use")
	for q: Variant in Keep.fit([], s.get("slots")):
		if not q is Dictionary or not BossUpkeep.M.has(q.get("machine")) or not q.has("t0"): continue
		q.who = q.who if b.staff.p.has(q.get("who", "")) else ""; q.late = false
		if q.t0 > b.time - 600.0: b.upkeep.slots.append(q)
		elif gone > 0.0: b.upkeep.cond[q.machine] = maxf(b.upkeep.cond[q.machine], 84.0)
	for d: Variant in Keep.fit([], s.get("debts")): if d is Dictionary and BossUpkeep.M.has(d.get("sys")): _owe(b, d)
	# ---- and what was open is open, unless somebody had hours for it
	b.ops.lay(Keep.fit({}, s.get("ops")))
	if hours < 0.75:
		for o: Variant in Keep.fit([], s.get("open")): if o is Dictionary: _open(b, o)
	else:
		for o: Variant in Keep.fit([], s.get("open")): if o is Dictionary and BossKinds.K.has(o.get("kind")): var k: Dictionary = BossKinds.K[o.kind]; b.upkeep.wear(k.sys, 12.0); if k.left != "": b.upkeep.notes.append({"t": b.time, "sys": k.sys, "text": k.left})
	b.door.lay(s.get("door"), gone); if gone <= 0.0: for q: Variant in Keep.fit([], s.get("soon")): if q is Dictionary and BossKinds.K.has(q.get("kind")): b.incidents.later(q.kind, Keep.fit(60.0, q.get("left")), [], Keep.fit({}, q.get("ref"))); if str(q.get("owed", "-")) != "-": b.incidents._soon[-1].owed = str(q.owed)      # only patched: it asks whether somebody has mended it since
	if gone <= 0.0:                                                                # what he had told the desks, and Center
		for k: Variant in Keep.fit([], s.get("force")): if BossTalk.ORDERS.has(k): b.talk.force[k] = b.time
		var c: float = Keep.fit(0.0, s.get("close")); b.talk.close_t = b.time + c if c > 0.0 else 0.0
		var a: Array = Keep.fit([], s.get("rate_back")); if a.size() == 3: b.runways.back = {"was": clampi(int(a[0]), 10, 36), "set": int(a[1]), "t": b.time + float(a[2])}
		b.w.stop_until = Sim.time + float(Keep.fit(0.0, s.get("stop"))); b.talk._obey()
	b.ops.settle(); var l: int = Keep.fit(-9, s.get("lesson")); b.lesson.on = l != -9 and hours <= 0.0; b.lesson.at = -1; b.lesson.from = maxi(0, l)
	b.book.lay(Keep.fit({}, s.get("book"))); b.book.now = b.time; b.book.quiet = false; if hours >= 0.75: b.book.away("The team saw to it while you were away.")
	b.clerk.lay(Keep.fit({}, s.get("clerk")), hours)
	if b.phones.requests != null: b.phones.requests.lay(s.get("requests"), hours)
	if b.phones.claims != null: b.phones.claims.lay(s.get("claims"), hours)
	b.mute = false; b.gates.plan(); b.w.desk_count(); b.gates.refresh(); b.incidents.sort(); b.touch("incidents"); b.touch("staff"); b.touch("upkeep")

const REF := {"pair": "", "end": "", "stand": "", "desk": "", "machine": "", "ac_id": 0, "callsign": "", "person": ""}
## A repair that is still owed knows what it has to repair. Files from before knew only the words
static func _owe(b: BossBrain, d: Dictionary) -> void:
	b.upkeep.cond[d.sys] = minf(b.upkeep.cond[d.sys], 24.0); var k: String = str(d.get("kind", "")); var text := str(d.get("text", ""))
	if not BossKinds.K.has(k) or not d.get("x") is Dictionary or not d.get("ref") is Dictionary: b.upkeep.notes.append({"t": b.time, "sys": d.sys, "text": text}); return
	b.upkeep.debts.append({"sys": d.sys, "kind": k, "text": text, "t": b.time, "i": {"kind": k, "_k": BossKinds.K[k], "_x": d.x, "ref": Keep.fit(REF, d.ref), "system": str(d.get("system", ""))}})

# ---- around the machines, which core/freeplay.gd loads after the brain
## Before: an incident that is opened again has broken a part to begin with. The file knows which one it really was
static func before_machines(m: Dictionary) -> void:
	if Game.building != null and m.get("building") is Dictionary: Game.building.faults.clear(); Game.building.outages.clear()
	if Game.field != null and m.get("field") is Dictionary: Game.field.faults.clear()
## After: stands that were closed for something nobody goes on with. away: hours he was not there
static func after_machines(away := 0.0) -> void:
	var f: AirportField = Game.field; var b := BossMode.brain; if f == null or Game.free.setup.boss == "": return
	for id: String in f.stands:
		var why: String = f.stands[id].closed; if why == "": continue
		if why == BossGates.TOW or away >= 0.75 and (b == null or not b.gates.closed_until.has(id)): f.close_stand(id, "")
	if away >= 0.75 and f.fuel_stop: f.set_fuel_stop(false)

static func _people(b: BossBrain, s: Dictionary, gone: float) -> void:
	var l: Dictionary = Keep.fit({}, s.get("people")); var seat: Dictionary = Keep.fit({}, s.get("seat"))
	for id: String in l: if l[id] is Dictionary and l[id].has("extra") and not b.staff.p.has(id): b.staff.extra(str(l[id].extra)); b.upkeep.spent = maxf(0.0, b.upkeep.spent - 4.0)
	for id: String in b.staff.p:
		if not l.get(id) is Dictionary: continue
		var x: Dictionary = b.staff.p[id]; for k: String in PERSON: if l[id].has(k) and k != "desk": x[k] = Keep.fit(x[k], l[id][k])
		x.tired = clampf(x.tired - gone / 3600.0 * 7.0, 4.0, 100.0); if gone > 7200.0: x.ill = false; x.state = "free"; x.break_s = 0.0
		if x.state in ["way", "work"] or x.place.begins_with("beside:") or x.place == "out" and x.state != "away" or BossWorld.pos(x.place) == Vector3.ZERO and not x.place.begins_with("desk:"): x.place = x.home if not str(x.home).begins_with("desk:") else "break"; x.state = "free"
		x.from = x.place; x.desk = ""; x.task = {}; x.queue = []
	if gone > 0.0: return
	for d: String in ["DEL", "GND", "TWR", "APP"]: b.staff.seat[d] = ""
	var waits := []; for o: Variant in Keep.fit([], s.get("open")): if o is Dictionary and o.get("kind") == "desk_ill" and o.get("ref") is Dictionary: waits.append(str(o.ref.get("person", "")))      # ill, and still at the desk: nobody has relieved him
	for d: String in ["DEL", "GND", "TWR", "APP"]:
		var id: String = str(seat.get(d, "")); if id == "boss" or not b.staff.p.has(id) or b.staff.p[id].ill and not waits.has(id): var r := b.staff.reserves(d).filter(func(c: Dictionary) -> bool: return c.desk == "" and not b.staff.p[c.id].ill); id = r[0].id if not r.is_empty() else ""
		if id != "": b.staff._sit(id, d); b.w.desk_empty(d, false)
		else: b.w.desk_empty(d, true)
	for id: String in b.staff.p: if b.staff.p[id].desk == "" and str(b.staff.p[id].place).begins_with("desk:"): b.staff.p[id].place = "break"; b.staff.p[id].from = "break"; b.staff.p[id].state = "free"

static func _open(b: BossBrain, o: Dictionary) -> void:
	var k: String = str(o.get("kind", "")); if not BossKinds.K.has(k) or b.incidents.running(k): return
	# not incidents.can(): that asks whether it may happen now, in a building that is not loaded yet and has everything whole. It has happened
	var ref: Dictionary = Keep.fit(REF, o.get("ref"))
	if ref.stand != "" and not Airport.stands.has(ref.stand) or ref.desk != "" and not b.staff.seat.has(ref.desk): return
	if o.get("op") is Dictionary:
		ref.ac_id = 0; var e := _again(b, o, ref, "", o.op); if e.is_empty(): return
		e.t0 = b.time - float(Keep.fit(0.0, o.get("age"))); e.story = Keep.fit([], o.get("story")); var h := str(o.get("handed", "")); e._handed = h if b.staff.p.has(h) else ""; return
	var i := _again(b, o, ref, str(o.get("cause", ""))); if i.is_empty(): return
	if o.get("x") is Dictionary:
		for q: String in PART: if o.x.has(q): i._x[q] = Keep.fit(i._x.get(q), o.x[q])
		if k == "server_hang": i.ref.machine = i._x.id
		if k == "tx_stuck" and i._x.has("pos"): i.ref.desk = i._x.pos
	for q: String in OPEN: if o.has(q): i[q] = Keep.fit(i[q], o[q])
	for q: String in MORE: if o.has(q): i[q] = o[q]
	for a: Variant in Keep.fit([], o.get("wait")): if a is Array and a.size() == 2: for w: Dictionary in i._ways: if w.id == a[0]: i._wait.append({"t": b.time + float(a[1]), "w": w})      # it is on its way, and paid for
	i.stage = clampi(i.stage, 0, 3); i.stage_word = BossKinds.STAGE[i.stage]; i.t0 = b.time - float(o.get("age", 0.0)); i._used = Keep.fit({}, o.get("used")); for u: String in i._used.keys(): if i._used[u] == "going" and not i._wait.any(func(a: Dictionary) -> bool: return a.w.id == u): i._used.erase(u)
	i.told.text = i._k.say[i.stage]; for p: Array in BossSpare.PLAYED.values(): if p[0] == o.get("title", ""): i.title = p[0]; i.told.text = p[1] if i.stage == 0 else i.told.text
	if b.incidents.minds != null: b.incidents.minds.again(i)
	for st: int in i.stage + 1: b.incidents.real.stage(i, st)                      # what an earlier stage has closed is closed too
	if i._used.get("close:rwy", "") == "yes" or i._used.get("tell:one_runway", "") == "yes": b.incidents.real.way_done(i, {"id": "close:rwy"})
	var n: Array = Keep.fit([], o.get("needs"))
	for q in mini(n.size(), i._needs.size()): i._needs[q].done = Keep.fit(false, n[q].get("done")); i._needs[q].left = Keep.fit(60.0, n[q].get("left")); i._needs[q].work = Keep.fit(60.0, n[q].get("work"))
	for v: Variant in Keep.fit([], o.get("services")):
		if not v is Dictionary or not BossIncidents.SERVICE.has(v.get("id")): continue
		var need: int = Keep.fit(-1, v.get("need")); i.services.append({"id": v.id, "name": BossIncidents.SERVICE[v.id][0], "state": v.state, "left_s": Keep.fit(60.0, v.get("left_s")), "work": Keep.fit(60.0, v.get("work")), "need": need if need < i._needs.size() else -1, "act": ""}); if need >= 0 and need < i._needs.size(): i._needs[need].service = v.id
	for w: Variant in Keep.fit([], o.get("who")): if w is String and b.staff.p.has(w): b.incidents._send(i, w, true, "boss")
	b.incidents._refresh(i)
## It begins once more under the number it had: the book speaks about "inc:12"
static func _again(b: BossBrain, o: Dictionary, ref: Dictionary, cause: String, kept := {}) -> Dictionary:
	var nx := b.incidents._next; var id: int = Keep.fit(0, o.get("id")); if id > 0 and not b.incidents.by_id.has(id): b.incidents._next = id
	var i := b.incidents.start(str(o.kind), ref, [], cause, kept); b.incidents._next = maxi(nx, b.incidents._next); if i.is_empty(): return i
	var no: int = Keep.fit(i.n, o.get("n")); if no > 0 and no < 100 and not b.incidents.list.any(func(x: Dictionary) -> bool: return x != i and x.n == no): i.n = no      # at once, also a large story: else the next one finds its number taken
	return i
