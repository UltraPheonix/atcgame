extends BossPanel
## Gates: who stands where in the next hour and a half, which two want the same gate, what is closed. Below: the plane you have chosen, what it still needs before it can leave (boss/ramp.gd),
## and the few people who can give it. Touch another gate to move it there.

const LEFT := 66.0
const ROWS := 13
const PAST := 420.0
const SPAN := 5700.0                     ## s from the left edge to the right one
const BELOW := 272.0
var _more := false                        ## the gates that did not go on the glass

func _x(t: float) -> float: return LEFT + (t - Sim.time + PAST) / SPAN * (size.x - LEFT)
func paint() -> void:
	if asleep("Gates", "Sit down, and the ramp reports."): return
	var rows: Array = b.gates.rows(hand.gates_page); var cl: Array = b.gates.clashes(90).filter(func(c: Dictionary) -> bool: return rows.any(func(r: Dictionary) -> bool: return r.id == c.stand)); var shut: int = rows.filter(func(r: Dictionary) -> bool: return r.closed != "").size()
	var kind: String = {"terminal": "terminal", "cargo": "cargo", "remote": "outside"}[hand.gates_page]; var v: Dictionary = hand.visit(); var fact := ""
	if not cl.is_empty(): fact = "%s wanted twice" % ("One gate is" if cl.size() == 1 else "%s gates are" % number(cl.size()).capitalize())
	else: fact = "Everybody has a place"
	if shut > 0 and cl.size() < 2: fact = "%s closed" % number(shut).capitalize() + (", one wanted twice" if cl.size() == 1 else "")
	_queue = b.clerk.gate_queue().filter(func(q: Dictionary) -> bool: return rows.any(func(r: Dictionary) -> bool: return r.id == q.stand))
	if not _queue.is_empty(): fact = "%s waits for %s %s" % [_queue[0].who, "gate" if kind == "terminal" else "stand", _queue[0].stand] if _queue.size() == 1 else "%s planes wait for a place" % number(_queue.size()).capitalize()
	top("Gates", fact, UiKit.WAIT if not cl.is_empty() or not _queue.is_empty() else UiKit.DIM); top_tabs([["terminal", "Terminal"], ["cargo", "Cargo"], ["remote", "Outside"]], hand.gates_page, func(p: String) -> void: hand.gates_page = p; hand.plane = ""; hand.stand = ""; hand.chosen.emit("gates"))
	# which rows: those that matter, in their order
	var worth := func(r: Dictionary) -> int:
		if r.id == v.get("stand", "") or r.id == hand.stand: return 5
		if r.closed != "" or r.bridge == "stuck" or r.incident != 0 or r.visits.any(func(x: Dictionary) -> bool: return x.clash != ""): return 4
		return 3 if r.visits.size() > 1 else (2 if r.visits.size() > 0 else 0)
	var pick := rows.duplicate(); pick.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: var a: int = worth.call(p); var c: int = worth.call(q); return a > c if a != c else rows.find(p) < rows.find(q)); var rest := pick.size() - ROWS
	pick = pick.slice(-ROWS) if _more and rest > 0 else pick.slice(0, ROWS); var show: Array = rows.filter(func(r: Dictionary) -> bool: return pick.has(r)); var free: Array = hand.stands() if not v.is_empty() else []
	if rest > 0: button(Rect2(6, TOP + 3, 56, 28), "+%d" % rest, func() -> void: _more = not _more, {"sz": 20, "on": _more})
	var y0 := TOP + 34.0; var h := (size.y - y0 - BELOW) / ROWS; var bottom := y0 + h * ROWS
	var t0 := Sim.time - PAST; var step := 1800.0; var first := ceilf((Sim.hour * 3600.0 - PAST) / step) * step - Sim.hour * 3600.0 + Sim.time
	for k in 5: var t := first + k * step; if t < t0 + SPAN: UiKit.vline(self, _x(t), y0, bottom, UiKit.LINE); put(clampf(_x(t) - 40, LEFT, size.x - 82), TOP, 80, 34, b.clock(b.time + t - Sim.time), 22, UiKit.DIM, false, UiKit.CENTER)
	now_cut.clear(); for k in show.size(): _row(show[k], y0 + k * h, h, v, free)
	draw_now(_x(Sim.time), y0, bottom); UiKit.hline(self, 0, size.x, bottom)
	_below(v, bottom)
func _row(r: Dictionary, y: float, h: float, v: Dictionary, free: Array) -> void:
	var to: bool = r.id == hand.stand and not v.is_empty(); put(6, y, LEFT - 16, h, r.id, 26, UiKit.ON if to or r.id == v.get("stand", "") else (UiKit.TEXT if free.has(r.id) else UiKit.FAINT), true, UiKit.RIGHT); UiKit.hline(self, 0, size.x, y + h)
	if touch(Rect2(0, y, size.x, h), _choose.bind(r, v)): draw_rect(Rect2(LEFT, y + 1, size.x - LEFT, h - 2), UiKit.UP)
	var shut: bool = r.closed != "" or r.bridge == "stuck"; var ends := LEFT; var last := -INF
	if shut: var q := Rect2(LEFT + 2, y + 4, size.x - LEFT - 6, h - 9); draw_rect(q, UiKit.BAD_BG); draw_rect(q, UiKit.BAD, false, 1.5)
	for x: Dictionary in r.visits:
		if x.state == "gone" or x.t0 > Sim.time - PAST + SPAN: continue
		var a := maxf(LEFT + 1, _x(x.t0)); var e := minf(size.x - 2, _x(x.t1)); if e < LEFT + 8: continue
		var bad: bool = x.clash != ""; var low := bad and last > a; var col := UiKit.WAIT if bad else (UiKit.DEP if x.kind == "departure" or x.state == "here" else UiKit.ARR); var q := Rect2(a, y + (10 if low else 4), maxf(e - a, 10), h - (13 if low else 9)); last = maxf(last, e); var on: bool = x.key == v.get("key", "")
		draw_rect(q, UiKit.BG.lerp(col, 0.30 if bad else 0.15)); draw_rect(q.grow(-1), UiKit.ON if on else col, false, 3.0 if on else 1.5)
		if x.late_s > 300.0 and x.state != "planned": var lx := maxf(a, _x(x.t1 - x.late_s)); if e - lx > 4.0: draw_rect(Rect2(lx, q.end.y - 5, e - lx, 4), UiKit.WAIT)
		var t: String = x.callsign if x.ac_id != 0 else x.type; var tw := UiKit.width(t, 22); ends = maxf(ends, e)
		var nx := _x(Sim.time); var in_ := clear_of(a + 8.0, tw, nx); var out_ := clear_of(e + 8.0, tw, nx)
		if q.end.x - in_ > tw + 6.0: put(in_, q.position.y, tw + 2, q.size.y, t, 22, UiKit.ON if on else UiKit.TEXT)
		elif not shut and not r.visits.any(func(z: Dictionary) -> bool: return z != x and _x(z.t0) > a and _x(z.t0) < out_ + tw + 8.0): put(out_, y, tw + 2, h, t, 22, UiKit.ON if on else UiKit.DIM); ends = out_ + tw + 4.0
		elif q.size.x > tw + 14.0: put(a + 8.0, q.position.y, tw + 2, q.size.y, t, 22, UiKit.ON if on else UiKit.TEXT); now_cut.append(q)      # no other place: here the line of the present time stops
		touch(q, func() -> void: hand.take("plane", x.key))
	if shut:      # the whole reason, or only "Closed": then a touch says why
		var why: String = ("Closed: " + BossBrain.low(r.closed)) if r.closed != "" else "Its bridge is stuck"; ends = clear_of(ends + 12.0, 200.0, _x(Sim.time)) - 12.0; var room := size.x - ends - (24.0 if r.incident == 0 else 54.0)
		if lay(why, room, h, 23).is_empty(): why = "Closed" if r.closed != "" else "Stuck"
		if room > UiKit.width(why, 23): put(ends + 12, y, room, h, why, 23, UiKit.TEXT)
		elif room > 70.0: fit(ends + 12, y, room, h, why, 23, UiKit.TEXT)
	if to: var a := maxf(LEFT + 1, _x(v.t0)); var e := clampf(_x(v.t1), a + 20, size.x - 3); UiKit.dash(self, PackedVector2Array([Vector2(a, y + 5), Vector2(e, y + 5), Vector2(e, y + h - 5), Vector2(a, y + h - 5), Vector2(a, y + 5)]), UiKit.ON, 2.0)
	if r.incident != 0: var i: Dictionary = b.incidents.get_one(r.incident); draw_rect(Rect2(size.x - 38, y + 1, 38, h - 2), UiKit.BG); mark(Vector2(size.x - 19, y + h * 0.5), i, 26.0); touch(Rect2(size.x - 38, y, 38, h), func() -> void: hand.take("incident", i.id))
## This gate for the plane that is chosen; when it cannot go there, why
func _choose(r: Dictionary, v: Dictionary) -> void:
	if v.is_empty() or r.id == v.stand: return
	if hand.stands().has(r.id): hand.take("stand", "" if hand.stand == r.id else r.id)
	else: hand.tell("%s: %s." % [r.name, str(b.gates.can_use(v.key, r.id).why)])
func _below(v: Dictionary, y: float) -> void:
	# the people on the ramp
	var w := size.x / 3.0; var k := 0; var stop := b.ramp.stopped()
	for kind: String in BossRamp.KINDS:
		var c: Dictionary = b.ramp.crew_state(kind); var x := k * w; var short: bool = c.waiting > 0 and c.busy >= c.all - c.down; put(x + 18, y + 4, w - 100, 32, c.name, 23, UiKit.ON, true)
		fit(x + 18, y + 36, w - 30, 28, stop if stop != "" and kind != "clean" else "%d of %d out%s%s" % [c.busy, c.all, ", %d wait" % c.waiting if c.waiting > 0 else "", ", %d broken" % c.down if c.down > 0 else ""], 21, UiKit.WAIT if short or c.down > 0 or stop != "" and kind != "clean" else UiKit.DIM)
		button(Rect2(x + w - 88, y + 5, 76, 32), "+1" if c.coming == 0 else "comes", func() -> void: hand.give("more" + kind, func(sure: bool) -> Dictionary: return b.ramp.more(kind, sure), "%s: one more, please." % c.name), {"key": "more" + kind, "sz": 21, "dead": c.coming > 0}); if k > 0: UiKit.vline(self, x, y, y + 66)
		k += 1
	UiKit.hline(self, 0, size.x, y + 66); y += 72.0
	if v.is_empty(): put(18, y, size.x, 40, "No plane stands here now.", 26, UiKit.DIM); return
	fit(18, y, size.x - 30, 36, visit_words(v), 25, UiKit.WAIT if v.clash != "" else UiKit.TEXT); y += 42.0
	# what it still needs
	var l: Array = b.ramp.info(v.key); var bw := (size.x - 36.0 - 48.0) / 4.0; var ready: bool = not l.is_empty() and l.all(func(q: Array) -> bool: return q[4] == "done")
	if l.is_empty(): put(18, y + 6, size.x - 30, 34, _waits(v), 23, UiKit.DIM)
	for n in l.size():
		var q: Array = l[n]; var x := 18.0 + n * (bw + 16.0); var col: Color = {"done": UiKit.GO, "work": UiKit.CAR, "way": UiKit.ARR}.get(q[4], UiKit.WAIT); put(x, y - 2, bw, 28, q[0], 22, UiKit.TEXT, true); UiKit.bar(self, Rect2(x, y + 28, bw, 8), q[2], col); fit(x, y + 39, bw, 26, q[1], 20, col if q[4] != "done" else UiKit.GO)
	y += 72.0
	# what one can do with it
	var kind: String = "gate" if hand.stand != "" and Airport.stands[hand.stand].kind == "gate" else "stand"; var here: bool = v.state in ["here", "leaving"]; var can: Dictionary = b.gates.can_use(v.key, hand.stand) if hand.stand != "" else {}; var note := "no other place is free" if hand.stands().is_empty() else "touch a free one above"
	if hand.stand != "": note = "%s%s%s" % ["%d min more to walk" % can.walk_min if can.walk_min > 1 else "same pier", ", by bus" if Airport.stands[hand.stand].kind == "remote" else "", ", waits %s" % BossBrain.mins(can.late_s) if can.late_s > 0.0 else ""]; note = note if can.ok else str(can.why)
	var turn: Dictionary = b.ramp.turn_of(v.key); var bh := 78.0; w = 205.0; var o: String = ("tow" if here else "move") + v.key + hand.stand
	button(Rect2(18, y, 285, bh), "%s to %s %s" % ["Tow" if here else "Send", kind, hand.stand] if hand.stand != "" else "Another place", hand._move.bind(here), {"sub": note, "sz": 23, "dead": hand.stand == "" or not can.ok, "key": o, "tint": UiKit.WAIT if v.clash != "" else UiKit.LINE2})
	point_at(Rect2(18, y, 285, bh), "move")
	button(Rect2(311, y, w, bh), "Serve it first", func() -> void: hand.give("first" + v.key, func(_s: bool) -> Dictionary: return b.ramp.first(v.key), "%s: serve it first." % v.callsign), {"dead": turn.is_empty() or ready, "on": not turn.is_empty() and turn.first, "sz": 23})
	button(Rect2(311 + w + 8, y, w, bh), "Close the doors", func() -> void: hand.give("hurry" + v.key, func(s_: bool) -> Dictionary: return b.gates.hurry(v.key, s_), "%s: close the doors." % v.callsign), {"dead": turn.is_empty() or ready, "sub": "bags stay here" if not turn.is_empty() and not ready else "", "sz": 22})
	button(Rect2(311 + w * 2.0 + 16, y, w, bh), "Wait 5 minutes", func() -> void: hand.give("hold" + v.key, func(s_: bool) -> Dictionary: return b.gates.hold(v.key, 5, s_), "%s: wait 5 minutes." % v.callsign), {"dead": not here, "sz": 23})
var _queue: Array = []                   ## who waits for a place that is still taken
## What a plane without work on it waits for
func _waits(v: Dictionary) -> String:
	var a: Aircraft = Sim.by_id(v.ac_id) if v.ac_id != 0 else null; var kind: String = "gate" if Airport.stands[v.stand].kind == "gate" else "stand"
	for q: Dictionary in _queue: if q.who == v.callsign: var on: Array = b.gates.rows().filter(func(r: Dictionary) -> bool: return r.id == q.stand)[0].visits.filter(func(x: Dictionary) -> bool: return x.callsign == q.by); return "%s still stands on %s %s%s." % [q.by, kind, q.stand, ", until %s" % b.clock(b.time + on[0].t1 - Sim.time) if not on.is_empty() else ""]
	match v.state:
		"here": return "The people are getting off." if a != null and a.phase == Aircraft.Phase.ARRIVED else "Fuel, bags, cleaning and boarding begin at %s." % b.clock(b.time + maxf(a.sched_time - BossRamp.START - Sim.time, 60.0)) if a != null else ""
		"leaving": return "It is being pushed back."
		"landed": return "It has landed and is on its way to %s %s." % [kind, v.stand]
		"inbound": return "It is still in the air."
	return "It is not in our airspace yet."
func visit_words(v: Dictionary) -> String:
	var o: String = "%s, %s" % [v.callsign, v.type] + (", %d people" % v.people if v.people > 0 else "")
	if v.clash != "": var q: Dictionary = b.gates.visit(v.clash); return "%s and %s both want %s at %s" % [v.callsign, q.get("callsign", "another"), v.stand, b.clock(b.time + maxf(v.t0, q.get("t0", v.t0)) - Sim.time)]
	for q: Dictionary in _queue:
		if q.by == v.callsign and q.stand == v.stand: return "%s. %s waits for this place" % [o, q.who]
		if q.who == v.callsign: return "%s. Its place is still taken" % o
	if not v.holds.is_empty(): return o + ". Late: " + BossBrain.low(str(v.holds[0]))
	if v.late_s > 300.0: return o + ", %s late" % BossBrain.mins(v.late_s)
	return o + (", here until %s" % b.clock(b.time + v.t1 - Sim.time) if v.state in ["here", "leaving"] else ", at the gate %s" % b.clock(b.time + v.t0 - Sim.time))
