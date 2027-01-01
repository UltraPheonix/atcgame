extends BossPanel
## Gates: who stands where, who comes next, who has a problem, in words. On top one sentence about the most urgent thing. Below the plane you have chosen: what it still needs, and what you can do.
## Another place for a plane: the table turns into the list of the places it can go to, with what is true about each (free from when, how far to walk, who comes after it). Which one is better it does not say.
## An airline on the telephone (boss/airline_calls.gd): the screen turns to the plane they mean, says who wants what, and the answers stand below. After the call it is where it was before.

const SOON := 5400.0                     ## s: a plane that comes later than this is not told yet
const KIND := {"terminal": "gate", "cargo": "stand", "remote": "stand"}
const ANSWER_S := 16.0                   ## how long the last words of an airline stand here

var _all := BossTable.new([["", 28], ["Gate", 52, 23, true], ["Here now", 186], ["", 196], ["Leaves", 62], ["Next", 260], ["Comes", 62]])
var _fits := BossTable.new([["It fits", 110, 25, true], ["Free from", 250], ["Walk to the hall", 180], ["Who comes after it", 0]])
var _find := ""                          ## the plane that looks for another place
var _call := {}                          ## the call the screen has turned to, as BossAirlines.view gives it
var _back := {}                          ## where it was before: {call, page, plane}
var _queue: Array = []                   ## who waits for a place that is still taken

# ------------------------------------------------------------------ the call
func tick(dt: float) -> void: super(dt); follow()
## Somebody is on the telephone about a plane: there it goes, once. When the call is over: back
func follow() -> void:
	if b == null: _call = {}; _back = {}; _find = ""; return
	_call = b.phones.air.on_line()
	if _call.is_empty():
		if not _back.is_empty(): var o := _back; _back = {}; _find = ""; hand.gates_page = o.page; hand.take("plane", o.plane)
	elif _back.get("call", 0) != _call.call:
		if _back.is_empty(): _back = {"page": hand.gates_page, "plane": hand.plane}
		_back.call = _call.call; _show(_call)
func _show(q: Dictionary) -> void: hand.gates_page = q.page; hand.take("plane", q.plane.key)
func _places() -> bool: return _find != "" and _find == hand.plane or hand.stand != "" or _call.get("ref", {}).get("want", "") == "gate" and _call.plane.key == hand.plane

func paint() -> void:
	if asleep("Gates", "Sit down, and the ramp reports."): return
	if hand.stand != "": hand.gates_page = {"gate": "terminal", "cargo": "cargo"}.get(Airport.stands[hand.stand].kind, "remote")      # first the page, then what stands on it: else one picture shows the wrong one
	var rows: Array = b.gates.rows(hand.gates_page); _queue = b.clerk.gate_queue()
	if hand.stand == "" and b.gates.visit(hand.plane).is_empty(): var u: String = urgent().key; if u != "" and hand.planes().has(u): hand.plane = u      # nobody has chosen one: the one the sentence is about
	var v: Dictionary = hand.visit(); if _find != "" and _find != v.get("key", ""): _find = ""
	var free: int = rows.filter(func(q: Dictionary) -> bool: return _now(q).is_empty() and q.closed == "" and q.bridge != "stuck").size(); top("Gates", "%d of %d free" % [free, rows.size()]); top_tabs([["terminal", "Terminal"], ["cargo", "Cargo"], ["remote", "Outside"]], hand.gates_page, _page)
	if not v.is_empty() and _places(): _another(v, rows)
	else: _everything(v, rows)
func _page(p: String) -> void:
	hand.gates_page = p; hand.stand = ""; if _find == "" and _call.is_empty(): hand.plane = ""
	hand.chosen.emit("gates")

# ------------------------------------------------------------------ who is where
const FIXED := 204.0                     ## of the columns: mark, number, two times. The words share the rest, on a wider glass too
func _everything(v: Dictionary, rows: Array) -> void:
	var wide := (size.x - PAD * 2.0 - BossTable.GAP * 6.0 - FIXED) / 636.0; _all.cols[2][1] = 208.0 * wide; _all.cols[3][1] = 184.0 * wide; _all.cols[5][1] = 244.0 * wide; var half := PAD + 28.0 + 52.0 + 392.0 * wide + 62.0 + BossTable.GAP * 5.0 - 4.0
	var y := TOP; if _call.is_empty(): y = _sentence(y)
	else: y = _band(y, _call)
	var r := b.phones.air.ringing(); if not r.is_empty() and _call.is_empty(): y = _rings(y, r)
	var crew := size.y - (42.0 if _call.is_empty() else 0.0); var low := crew - (_low(v) if not v.is_empty() else 0.0); var free := []; var l := []
	for q: Dictionary in rows:
		var o := _row(q); if o.is_empty(): free.append(q.id)
		else: o.see = v.get("stand", "") == q.id; l.append(o)
	if not _call.is_empty(): free = []      # while somebody is on the telephone only what the call is about
	var gate: String = KIND[hand.gates_page]; _all.cols[1][0] = BossBrain.up(gate); var end := low - (8.0 + 34.0 * _lines(free, v) if not free.is_empty() else 0.0); _all.row = clampf((end - y - BossTable.HEAD - 2.0) / maxf(1.0, l.size()), 26.0, 40.0); _all.size = 21 if _all.row > 29.0 else 20; _all.pad = 2.0; _all.cols[1][2] = _all.size + 2
	if l.is_empty(): put(PAD, y, size.x, 60, "Nobody stands here, and nobody is on the way.", 24, UiKit.DIM)
	else: _all.draw(self, Rect2(0, y, size.x, end - y), l)
	for q: Dictionary in rows:      # the left half is the plane that stands there, the right half the one that comes
		if not _all.at.has(q.id): continue
		var box: Rect2 = _all.at[q.id]; var now := _now(q); var next := _next(q); if q.incident != 0: touch(Rect2(0, box.position.y, 44, box.size.y), func() -> void: hand.take("incident", q.incident))
		for z: Array in [[now, Rect2(54, box.position.y, half - 54.0, box.size.y)], [next, Rect2(half, box.position.y, size.x - half, box.size.y)]]:
			if z[0].is_empty(): continue
			var hot := touch(z[1], func() -> void: hand.take("plane", z[0].key)); if z[0].key == v.get("key", ""): draw_rect((z[1] as Rect2).grow_individual(4, -1, -3, -1), UiKit.ON, false, 2.0)
			elif hot: draw_rect((z[1] as Rect2).grow_individual(4, -1, -3, -1), UiKit.LINE2, false, 1.5)
	if not free.is_empty(): _free(end + 4.0, free, v)
	UiKit.hline(self, 0, size.x, low)
	if not v.is_empty(): _chosen(v, low)
	if _call.is_empty(): _crews(crew)
## The plane that stands there, and the next one that comes. {} = none
static func _now(q: Dictionary) -> Dictionary:
	for x: Dictionary in q.visits: if x.state in ["here", "leaving"]: return x
	return {}
static func _next(q: Dictionary) -> Dictionary:
	for x: Dictionary in q.visits: if x.state in ["landed", "inbound", "planned"] and x.t0 < Sim.time + SOON: return x
	return {}
func _row(q: Dictionary) -> Dictionary:
	var now := _now(q); var next := _next(q); var shut: bool = q.closed != "" or q.bridge == "stuck"; if now.is_empty() and next.is_empty() and not shut and q.incident == 0: return {}
	var cols := {0: UiKit.FAINT, 3: UiKit.DIM, 5: UiKit.DIM, 6: UiKit.DIM}; var c := ["", q.id, "", "", "", "", ""]; var on := _waits_for(q.id)
	if not now.is_empty(): c[2] = named(now); c[3] = _doing(now); c[4] = _at(now.t1) if now.kind == "departure" else ""
	elif shut: c[2] = "Closed" if q.closed != "" else "Its bridge is stuck"; c[3] = BossBrain.low(q.closed)
	else: c[2] = "free"; cols[2] = UiKit.DIM
	if not now.is_empty() and shut: c[3] = "the gate is closed" if q.closed != "" else "its bridge is stuck"
	if not next.is_empty(): c[5] = named(next); c[6] = "now" if next.callsign == on else "landed" if next.state == "landed" else _at(next.t0)
	if on != "": c[5] = named(next) + ", waits" if next.get("callsign", "") == on else on + " waits"; c[6] = "now"
	# one colour for what goes wrong, on the word that says so
	if on != "" or not next.is_empty() and (next.clash != "" or shut): cols[5] = UiKit.WAIT; cols[6] = UiKit.WAIT
	if shut: cols[2 if now.is_empty() else 3] = UiKit.WAIT; if now.is_empty(): cols[3] = UiKit.WAIT
	return {"id": q.id, "cells": c, "cols": cols, "mark": b.incidents.get_one(q.incident) if q.incident != 0 else {}}
func _flight(cs: String) -> Dictionary:
	for x: Dictionary in b.gates._visits: if x.callsign == cs: return x
	return {}
func _waits_for(stand: String) -> String:
	for q: Dictionary in _queue: if q.stand == stand: return q.who
	return ""
func _at(t: float) -> String: return b.clock(b.time + maxf(0.0, t - Sim.time))
## "NTC704 Northcoast"; one that is still far has no flight number yet
static func named(v: Dictionary) -> String:
	var n := BossAirlines.brand(v.airline); return ("%s %s" % [v.callsign, n]).strip_edges() if v.ac_id != 0 else ("%s, still far" % (n if n != "" else "A plane"))
static func called(v: Dictionary) -> String: return v.callsign if v.ac_id != 0 else "a plane of %s" % BossAirlines.brand(v.airline) if v.airline != "" else "a plane"
## What a plane that stands there is doing
func _doing(v: Dictionary) -> String:
	if v.state == "leaving": return "being pushed back"
	var a: Aircraft = Sim.by_id(v.ac_id); if v.kind == "arrival": return "people get off" if v.people > 0 else "unloading"
	var t: Dictionary = b.ramp.turn_of(v.key); if t.is_empty() and a != null and a.sched_time - Sim.time > BossRamp.START: return "nothing to do yet"
	var k: String = b.ramp.missing(t) if not t.is_empty() else ""; var o := "ready to go"; var j: Dictionary = t.jobs[k] if k != "" else {}
	if k == "": pass
	elif b.ramp.stopped() != "" and k in ["fuel", "bags"]: o = "stopped: lightning"
	else:
		match j.state:
			"work": o = {"fuel": "fuel %d %%", "bags": "bags %d %%", "clean": "cleaning %d %%", "board": "boarding %d %%"}[k] % int(100.0 * (1.0 - j.left / j.need))
			"way": o = {"fuel": "fuel truck comes", "bags": "loaders come", "clean": "cleaners come"}[k]
			_: o = {"fuel": "waits for fuel", "bags": "waits for bags", "clean": "waits for cleaners", "board": "boards soon"}[k]
	return "ready, %d min late" % roundi(v.late_s / 60.0) if k == "" and v.late_s > 300.0 else o
## Free places, each one can be touched: then the plane that is chosen can go there. On some of them stands a plane that has nothing to do and is towed away when a flight needs its place
func _free(y: float, l: Array, v: Dictionary) -> void:
	for g: Array in _groups(l, v):
		var at: Vector2 = g[3]; put(at.x, y + at.y, g[2], 36, g[0], 21, UiKit.DIM); var x: float = at.x + g[2]
		for id: String in g[1]:
			var r := Rect2(x, y + at.y + 2.0, 38, 32); if touch(r, _touch.bind(id, v)): draw_rect(r, UiKit.UP2)
			put(x, y + at.y, 38, 36, id, 23, UiKit.TEXT if g[4] else UiKit.FAINT, true, UiKit.CENTER); x += 40.0
## [[words, places, width of the words, where, does the chosen plane fit there], ...]. Where it does not fit, the words say why; with nothing to move there is nothing to explain
func _groups(l: Array, v: Dictionary) -> Array:
	var can: Array = hand.stands() if not v.is_empty() else []; if can.is_empty(): can = l
	var d := {"Free": [], "A parked plane makes room": []}
	for id: String in l:
		var why: String = "Free" if LongStay.on(id).is_empty() else "A parked plane makes room"; if not can.has(id): why = _short(str(b.gates.can_use(v.key, id).why))
		if not d.has(why): d[why] = []
		d[why].append(id)
	var o := []; var at := Vector2(PAD, 0.0)
	for why: String in d:
		if d[why].is_empty(): continue
		var w := UiKit.width(why, 21) + 12.0; var all: float = w + d[why].size() * 40.0
		if at.x > PAD and at.x + all > size.x - PAD: at = Vector2(PAD, at.y + 34.0)
		o.append([why, d[why], w, at, can.has(d[why][0])]); at.x += all + 26.0
	return o
func _lines(l: Array, v: Dictionary) -> int: var g := _groups(l, v); return 0 if g.is_empty() else 1 + roundi(g[-1][3].y / 34.0)
func _touch(id: String, v: Dictionary) -> void:
	if v.is_empty(): return
	if hand.stands().has(id): hand.take("stand", id)
	else: hand.tell("%s: %s." % [BossBrain.up(BossAirlines.spot(id)), str(b.gates.can_use(v.key, id).why)])

# ------------------------------------------------------------------ the most urgent thing, in one sentence
func _sentence(y: float) -> float:
	var s := urgent(); var h := 50.0; var r := Rect2(0, y, size.x, h)
	if touch(r, func() -> void: _find = ""; if s.key != "": hand.gates_page = {"gate": "terminal", "cargo": "cargo"}.get(Airport.stands.get(b.gates.visit(s.key).get("stand", ""), {}).get("kind", "gate"), "remote"); hand.take("plane", s.key)) and s.key != "": draw_rect(r, UiKit.UP)
	if s.bad: draw_rect(Rect2(0, y + 7, 6, h - 14), UiKit.WAIT)
	fit(PAD, y, size.x - PAD * 2.0, h, s.text, 23, UiKit.ON if s.bad else UiKit.DIM); UiKit.hline(self, 0, size.x, y + h); return y + h
## {text, key: the plane it is about, bad}
func urgent() -> Dictionary:
	var air := b.phones.air; if not air.last.is_empty() and b.time - air.last.t < ANSWER_S: return {"text": "%s: “%s”" % [air.last.name, air.last.text], "key": air.plane({"cs": air.last.cs}).get("key", ""), "bad": false}
	var vs: Array = b.gates._visits
	for q: Dictionary in _queue:
		var w := _flight(q.who); var on := _flight(q.by); if w.is_empty() or on.is_empty(): continue
		var ready: bool = b.ramp.missing(b.ramp.turn_of(on.key)) == "" if not b.ramp.turn_of(on.key).is_empty() else false; var more := " %s more %s too." % [BossBrain.up(number(_queue.size() - 1)), "waits" if _queue.size() == 2 else "wait"] if _queue.size() > 1 else ""
		return {"text": "%s has landed. %s still stands on its %s and %s.%s" % [q.who, q.by, BossAirlines.spot(q.stand), "is being pushed back" if on.state == "leaving" else ("has only just come" if on.kind == "arrival" else "leaves in %s" % BossBrain.span(on.t1 - Sim.time) if ready else "is not ready: %s" % _doing(on)), more], "key": w.key, "bad": true}
	var next: Array = vs.filter(func(x: Dictionary) -> bool: return x.state in ["landed", "inbound", "planned"] and x.t0 < Sim.time + SOON); next.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.t0 < q.t0)
	for x: Dictionary in next:
		if b.w.f != null and not b.w.f.stand_ok(x.stand): return {"text": "%s comes at %s, but its %s %s." % [BossBrain.up(called(x)), _at(x.t0), BossAirlines.spot(x.stand), "is closed" if b.w.f.stands[x.stand].closed != "" else "has a bridge that is stuck"], "key": x.key, "bad": true}
	for x: Dictionary in next:
		if x.clash == "": continue
		var o: Dictionary = b.gates.visit(x.clash); if o.is_empty() or o.t0 > x.t0: continue
		return {"text": "%s comes to %s at %s, but %s stands there until %s." % [BossBrain.up(called(x)), BossAirlines.spot(x.stand), _at(x.t0), called(o), _at(o.t1)], "key": x.key, "bad": true}
	for o: Dictionary in air.open: if o.want == "gate": return {"text": "You promised %s: %s, by %s." % [BossAirlines.brand(o.code), BossBrain.low(o.text), b.clock(o.due)], "key": air.plane(o).get("key", ""), "bad": false}
	if b.ramp.stopped() != "": return {"text": "Lightning close by. Nobody works outside: no fuel, no bags.", "key": "", "bad": true}
	var late: Array = vs.filter(func(x: Dictionary) -> bool: return x.kind == "departure" and x.state == "here" and x.late_s > 300.0); late.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.late_s > q.late_s)
	if not late.is_empty(): return {"text": "%s at %s is %s late. %s" % [late[0].callsign, BossAirlines.spot(late[0].stand), BossBrain.span(late[0].late_s), "It is ready and waits for the tower." if _doing(late[0]).begins_with("ready") else BossBrain.up(_doing(late[0]).get_slice(",", 0)) + "."], "key": late[0].key, "bad": false}
	return {"text": "Every plane has its place, and nobody waits for one.", "key": "", "bad": false}
## Somebody rings about a plane, and nobody has answered yet
func _rings(y: float, q: Dictionary) -> float:
	var h := 56.0; draw_rect(Rect2(0, y, size.x, h), UiKit.WAIT_BG); draw_rect(Rect2(0, y, 6, h), UiKit.WAIT if UiKit.blink(1.0) else UiKit.WAIT_BG); fit(PAD, y, size.x - 180.0, h, "%s rings: %s." % [q.name, q.q.about], 23, UiKit.ON, true)
	button(Rect2(size.x - 146, y + 6, 132, h - 12), "Answer", func() -> void: hand.pick_up(q.call), {"tint": UiKit.WAIT, "sz": 23}); return y + h
## Who is on the telephone, which flight, what they want
func _band(y: float, q: Dictionary) -> float:
	var h := 104.0; draw_rect(Rect2(0, y, size.x, h), UiKit.WAIT_BG); draw_rect(Rect2(0, y, 6, h), UiKit.WAIT); put(PAD, y + 4, 500, 32, q.name, 24, UiKit.ON, true); put(size.x - 220, y + 4, 202, 32, "on the telephone", 20, UiKit.DIM, false, UiKit.RIGHT)
	fit(PAD, y + 34, size.x - PAD * 2.0, 34, q.is, 22, UiKit.TEXT); fit(PAD, y + 66, size.x - PAD * 2.0, 34, q.want, 23, UiKit.ON, true); return y + h

# ------------------------------------------------------------------ the plane that is chosen
func _low(v: Dictionary) -> float: return 46.0 + ceilf(_needs(v).size() / 2.0) * 28.0 + 66.0
## What it still needs, one line each: [[name, how far it is], ...]; or one sentence
func _needs(v: Dictionary) -> Array:
	var o := []; var l: Array = b.ramp.info(v.key)
	for q: Array in l:
		if q[4] == "done": continue
		var w: String = {"way": "is on the way", "waits": q[1]}.get(q[4], ""); if q[4] == "work": w = q[1] if q[1] == "stopped" else "%d %%, %s to go" % [int(q[2] * 100.0), q[1]]
		if q[4] == "waits" and q[1] == "nobody yet": w = "nobody is there yet"
		o.append([q[0], w])
	if o.is_empty(): o = [["", _waits(v)]]
	return o
func _chosen(v: Dictionary, y: float) -> void:
	var what: String = "%s%s" % [named(v) if v.ac_id != 0 else BossBrain.up(called(v)), ", %d people" % v.people if v.people > 0 else ""]; var where: String = {"here": "%s, leaves at %s" % [BossAirlines.spot(v.stand), _at(v.t1)], "leaving": BossAirlines.spot(v.stand)}.get(v.state, "comes to %s at %s" % [BossAirlines.spot(v.stand), _at(v.t0)]) if v.kind == "departure" or v.state != "here" else BossAirlines.spot(v.stand)
	if v.late_s > 300.0: where += ", %d min late" % roundi(v.late_s / 60.0)
	var m := size.x * 0.52; fit(PAD, y + 4, m - PAD - 8.0, 38, what, 25, UiKit.ON, true); fit(m, y + 4, size.x - m - PAD, 38, where, 22, UiKit.DIM, false, UiKit.RIGHT); y += 44.0
	var l := _needs(v); var w := (size.x - PAD * 2.0) * 0.5
	if l[0][0] == "": fit(PAD, y, size.x - PAD * 2.0, 28, l[0][1], 21, UiKit.TEXT)
	else: for n in l.size(): var x := PAD + (n % 2) * w; var yy := y + int(n / 2.0) * 28.0; put(x, yy, 100, 28, l[n][0], 21, UiKit.DIM); fit(x + 104, yy, w - 116, 28, l[n][1], 21, UiKit.TEXT)
	y += ceilf(l.size() / 2.0) * 28.0 + 4.0; _buttons(Rect2(PAD, y, size.x - PAD * 2.0, 56), _answers() if not _call.is_empty() and _call.plane.key == v.key else _orders(v))
## What one can do with it: [[words, what, options], ...], never more than three
func _orders(v: Dictionary) -> Array:
	var turn: Dictionary = b.ramp.turn_of(v.key); var open: bool = not turn.is_empty() and b.ramp.missing(turn) != ""; var cs: String = v.callsign; var o := []; var wanted: bool = _waits_for(v.stand) != "" and v.state == "here" or v.clash != ""
	if v.state == "leaving" or v.kind == "arrival" and v.state == "here": return []
	if open:
		o.append(["Serve it first", func() -> void: hand.give("first" + v.key, func(_s: bool) -> Dictionary: return b.ramp.first(v.key), "%s: serve it first." % cs), {"on": turn.first}])
		if turn.jobs.bags.state != "done" or turn.jobs.board.state != "done": o.append(["Leave without the late bags", func() -> void: hand.give("hurry" + v.key, func(s_: bool) -> Dictionary: return b.gates.hurry(v.key, s_), "%s: close the doors, the late bags stay here." % cs), {}])
	if v.state == "here" and not (open and wanted): o.append(["Hold it 5 minutes", func() -> void: hand.give("hold" + v.key, func(s_: bool) -> Dictionary: return b.gates.hold(v.key, 5, s_), "%s: wait 5 minutes." % cs), {}])
	if o.size() < 3: o.append(["Tow it to another place" if v.state == "here" else "Send it to another %s" % KIND[hand.gates_page], func() -> void: _find = v.key; queue_redraw(), {"key": "", "move": true, "tint": UiKit.WAIT if wanted else UiKit.LINE2}])
	return o
## The answers of the call. The number keys press them
func _answers(gate := false) -> Array:
	var d: Dictionary = _call.q; var many: bool = d.options.size() > 3; var here: Array = ["no"] if gate else ["yes", "no"]; var o := []      # never more than three buttons: the rest of a long card is said on the Talk screen
	for q: Dictionary in d.options: if not many or q.id in here: o.append([str(q.label).trim_suffix("."), func() -> void: hand.answer(d, q.id), {"sub": str(q.note), "dead": not q.get("ok", true), "n": o.size() + 1}])
	if many: o.append(["Say something else", func() -> void: hand.talk_page = "calls"; hand.chosen.emit("phone"), {"sub": "On the Talk screen"}])
	return o
## Side by side, each as wide as its words need, and what is left over in equal parts
func _buttons(r: Rect2, l: Array) -> void:
	var need := []; var all := 0.0
	for q: Array in l: var sub: String = q[2].get("sub", ""); var w: float = maxf(UiKit.width(q[0], 22, true), UiKit.width(sub, 20)) + (56.0 if q[2].has("n") else 32.0); need.append(w); all += w
	var room := r.size.x - 8.0 * (l.size() - 1); var x := r.position.x; var even: bool = l.is_empty() or need.max() <= room / l.size()
	for n in l.size():
		var w: float = room / l.size() if even else need[n] * room / all; var q := Rect2(x, r.position.y, w, r.size.y); x += w + 8.0
		button(q, l[n][0], l[n][1], l[n][2].merged({"sz": 22})); if l[n][2].get("move", false): point_at(q, "move")
## What a plane waits for on which nobody works
func _waits(v: Dictionary) -> String:
	var a: Aircraft = Sim.by_id(v.ac_id) if v.ac_id != 0 else null; var at: String = BossAirlines.spot(v.stand)
	for q: Dictionary in _queue: if q.who == v.callsign: return "It has landed and waits: %s is still on %s." % [q.by, at]
	var n := {}; if v.stand != "": for r: Dictionary in b.gates.rows("", v.stand): n = _next(r)
	match v.state:
		"here":
			if v.kind == "arrival": return "The people are getting off. After that it is made ready for the next flight."
			if a == null: return ""
			if b.ramp.turn_of(v.key).is_empty() and a.sched_time - Sim.time > BossRamp.START: return "Fuel, bags, cleaning and boarding begin at %s." % _at(a.sched_time - BossRamp.START)
			return "It is ready and waits for the tower.%s" % (" %s comes to this place at %s." % [BossBrain.up(called(n)), _at(n.t0)] if not n.is_empty() else "")
		"leaving": return "It is being pushed back. The place is free in a minute."
		"landed": return "It has landed and is on its way to %s." % at
		"inbound": return "It is still in the air. From %s it is %s to the hall." % [at, "a bus" if BossAirlines.outside(v.stand) else "%s on foot" % BossBrain.span(BossAirlines.walk(v.stand) * 60.0)]
	return "It is not in our airspace yet, so its place is easy to change."

## The people outside, in one line: each has a third of it, words on the left, button on the right. The longest words that have room
func _crews(y: float) -> void:
	UiKit.hline(self, 0, size.x, y); var third := (size.x - PAD * 2.0 + 24.0) / 3.0; var x := PAD
	for kind: String in BossRamp.KINDS:
		var c: Dictionary = b.ramp.crew_state(kind); var short: bool = c.waiting > 0 and c.busy >= c.all - c.down; var stop: bool = b.ramp.stopped() != "" and kind != "clean"; var n: Array = {"fuel": ["Fuel trucks", "Fuel"], "bags": ["Baggage", "Bags"], "clean": ["Cleaners"]}[kind]; var say := ["%d of %d busy" % [c.busy, c.all], "all busy" if c.busy >= c.all else "%d free" % (c.all - c.busy)]
		if stop: say = ["stopped"]
		elif short: say = ["1 plane waits" if c.waiting == 1 else "%d planes wait" % c.waiting, "%d waits" % c.waiting if c.waiting == 1 else "%d wait" % c.waiting]
		elif c.down > 0: say = ["%d broken" % c.down]
		var room := third - 24.0 - ONE_MORE - 10.0; var t := ""
		for w: String in say: for m: String in n: if t == "" and UiKit.width("%s: %s" % [m, w], 19) <= room: t = "%s: %s" % [m, w]
		fit(x, y, room, 42, t if t != "" else "%s: %s" % [n[-1], say[-1]], 19, UiKit.TEXT if short or stop or c.down > 0 else UiKit.DIM)
		button(Rect2(x + third - 24.0 - ONE_MORE, y + 5, ONE_MORE, 33), "One more" if c.coming == 0 else "Comes", func() -> void: hand.give("more" + kind, func(sure: bool) -> Dictionary: return b.ramp.more(kind, sure), "%s: one more, please." % c.name), {"key": "more" + kind, "sz": 19, "dead": c.coming > 0}); x += third
const ONE_MORE := 112.0                  ## width of these buttons

# ------------------------------------------------------------------ another place for it
func _another(v: Dictionary, rows: Array) -> void:
	var y := TOP; var gate: bool = _call.get("ref", {}).get("want", "") == "gate" and _call.plane.key == v.key; var ref: Dictionary = _call.ref if gate else b.phones.air.promise_for(v.callsign); var word: String = KIND[hand.gates_page]
	if gate: y = _band(y, _call)
	else: y = _where(y, v)
	var l := []; var no := {}
	for q: Dictionary in rows:
		if q.id == v.stand: continue
		var c: Dictionary = b.gates.can_use(v.key, q.id); var d: Dictionary = b.phones.air.does(ref, q.id) if not ref.is_empty() else {"ok": true}
		if not c.ok or not d.ok: var why: String = _short(str(c.why)) if not c.ok else d.why; if not no.has(why): no[why] = []
		if not c.ok or not d.ok: no[_short(str(c.why)) if not c.ok else d.why].append(q.id); continue
		l.append({"id": q.id, "cells": [q.name, _from(q, v), _foot(q.id, v), _after(q, v)], "cols": {1: UiKit.TEXT, 2: UiKit.TEXT, 3: UiKit.DIM}, "on": q.id == hand.stand, "f": func() -> void: hand.take("stand", "" if hand.stand == q.id else q.id)})
	var by := size.y - 78.0; var low := by - 10.0 - no.size() * 30.0; _fits.row = clampf((low - y - 10.0 - BossTable.HEAD) / maxf(1.0, l.size()), 28.0, 46.0); _fits.pad = 2.0; _fits.size = 23 if _fits.row > 32.0 else 21; _fits.cols[0][2] = _fits.size + 2
	if l.is_empty(): put(PAD, y + 8, size.x, 50, "No %s fits it now." % word, 25, UiKit.TEXT)
	else: _fits.draw(self, Rect2(0, y, size.x, low - y - 8.0), l)
	UiKit.hline(self, 0, size.x, low - 4.0)
	for why: String in no: fit(PAD, low, 230, 30, why, 20, UiKit.DIM); fit(256, low, size.x - 256 - PAD, 30, ", ".join(no[why]), 20, UiKit.DIM); low += 30.0
	var o := []; var here: bool = v.state == "here"; var to: String = BossAirlines.spot(hand.stand) if hand.stand != "" else ""; var can: Dictionary = b.gates.can_use(v.key, hand.stand) if to != "" else {}
	if gate:
		var d: Dictionary = _call.q; o.append(["Give them %s" % (to if to != "" else "a " + word), func() -> void: _give(d), {"dead": to == "" or not can.ok, "sub": "Choose one above" if to == "" else ("" if can.ok else str(can.why)), "key": "call%d%s" % [d.id, hand.stand], "tint": UiKit.WAIT}])
		o.append_array(_answers(true))
	else:
		o.append(["%s to %s" % ["Tow it" if here else "Send it", to if to != "" else "another " + word], hand._move.bind(here), {"dead": to == "" or not can.ok, "sub": "Choose one above" if to == "" else ("" if can.ok else str(can.why)), "key": ("tow" if here else "move") + v.key + hand.stand, "move": true, "tint": UiKit.WAIT}])
		o.append(["Leave it at %s" % BossAirlines.spot(v.stand), func() -> void: _find = ""; hand.take("stand", ""), {}])
	_buttons(Rect2(PAD, by, size.x - PAD * 2.0, 66), o)
func _give(d: Dictionary) -> void:
	var s: String = hand.stand; if hand.give("call%d%s" % [d.id, s], func(sure: bool) -> Dictionary: return b.phones.air.give(d, s, sure), "%s for %s." % [BossBrain.up(BossAirlines.spot(s)), _call.plane.callsign]): hand.chosen.emit("phone"); follow()
func _where(y: float, v: Dictionary) -> float:
	var h := 76.0; put(PAD, y + 4, size.x - PAD * 2.0, 36, "Where should %s go?" % called(v), 25, UiKit.ON, true); fit(PAD, y + 38, size.x - PAD * 2.0, 34, b.phones.air._is({"want": ""}, v), 21, UiKit.DIM); UiKit.hline(self, 0, size.x, y + h); return y + h
## Why not, in two or three words
static func _short(why: String) -> String:
	if why.begins_with("It is too wide"): return "Too small"
	if why.begins_with("Closed"): return "Closed"
	return "Taken by others" if why.ends_with("is there") else ("Bridge is stuck" if "bridge" in why else why)
## From when: "now", "17:05", "17:20, so it waits 6 min"
func _from(q: Dictionary, v: Dictionary) -> String:
	var t := 0.0; for x: Dictionary in q.visits: if x.key != v.key and x.t0 <= maxf(v.t0, Sim.time) and x.t1 > Sim.time: t = maxf(t, x.t1)
	if t == 0.0: return "now"
	var s := t - maxf(v.t0, Sim.time); return _at(t) + (", so it waits %s" % BossBrain.mins(s) if s > 30.0 else "")
func _foot(id: String, v: Dictionary) -> String: return "" if v.people <= 0 else ("by bus" if BossAirlines.outside(id) else "%d min" % BossAirlines.walk(id))
func _after(q: Dictionary, v: Dictionary) -> String:
	for x: Dictionary in q.visits: if x.key != v.key and x.t0 > maxf(v.t0, Sim.time): return "%s at %s" % [BossBrain.up(called(x)), _at(x.t0)]
	return "nobody yet"
