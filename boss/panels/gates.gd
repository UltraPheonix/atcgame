extends BossPanel
## Gates: who stands where in the next hour and a half, which two want the same gate, what is closed. Below: the plane you have chosen, what it still needs before it can leave (boss/ramp.gd),
## and the few people who can give it. Touch another gate to move it there.

const LEFT := 66.0
const ROWS := 13
const PAST := 420.0
const SPAN := 5700.0                     ## s from the left edge to the right one
const BELOW := 268.0

func _x(t: float) -> float: return LEFT + (t - Sim.time + PAST) / SPAN * (size.x - LEFT)
func paint() -> void:
	if asleep("Gates", "Sit down, and the ramp reports."): return
	var rows: Array = b.gates.rows(hand.gates_page); var cl: Array = b.gates.clashes(90).filter(func(c: Dictionary) -> bool: return rows.any(func(r: Dictionary) -> bool: return r.id == c.stand)); var shut: int = rows.filter(func(r: Dictionary) -> bool: return r.closed != "").size()
	var kind: String = {"terminal": "terminal", "cargo": "cargo", "remote": "outside"}[hand.gates_page]; var v: Dictionary = hand.visit(); var fact := ""
	if not cl.is_empty(): fact = "%s wanted twice" % ("One gate is" if cl.size() == 1 else "%s gates are" % number(cl.size()).capitalize())
	else: fact = "%s, everybody has a place" % kind.capitalize()
	if shut > 0 and cl.size() < 2: fact = "%s closed" % number(shut).capitalize() + (", one wanted twice" if cl.size() == 1 else "")
	top("Gates", fact, UiKit.WAIT if not cl.is_empty() else UiKit.DIM); top_tabs([["terminal", "Terminal"], ["cargo", "Cargo"], ["remote", "Outside"]], hand.gates_page, func(p: String) -> void: hand.gates_page = p; hand.plane = ""; hand.stand = ""; hand.chosen.emit("gates"))
	# which rows: those that matter, in their order
	var worth := func(r: Dictionary) -> int:
		if r.id == v.get("stand", "") or r.id == hand.stand: return 5
		if r.closed != "" or r.bridge == "stuck" or r.incident != 0 or r.visits.any(func(x: Dictionary) -> bool: return x.clash != ""): return 4
		return 3 if r.visits.size() > 1 else (2 if r.visits.size() > 0 else 0)
	var pick := rows.duplicate(); pick.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: var a: int = worth.call(p); var c: int = worth.call(q); return a > c if a != c else rows.find(p) < rows.find(q)); pick = pick.slice(0, ROWS); var show: Array = rows.filter(func(r: Dictionary) -> bool: return pick.has(r))
	var y0 := TOP + 34.0; var h := (size.y - y0 - BELOW) / ROWS; var bottom := y0 + h * ROWS
	var t0 := Sim.time - PAST; var step := 1800.0; var first := ceilf((Sim.hour * 3600.0 - PAST) / step) * step - Sim.hour * 3600.0 + Sim.time
	for k in 5: var t := first + k * step; if t < t0 + SPAN: UiKit.vline(self, _x(t), y0, bottom, UiKit.LINE); put(clampf(_x(t) - 40, LEFT, size.x - 82), TOP, 80, 34, b.clock(b.time + t - Sim.time), 22, UiKit.DIM, false, UiKit.CENTER)
	for k in show.size(): _row(show[k], y0 + k * h, h, v)
	draw_rect(Rect2(_x(Sim.time) - 1.5, y0, 3, bottom - y0), UiKit.ON); UiKit.hline(self, 0, size.x, bottom)
	_below(v, bottom)
func _row(r: Dictionary, y: float, h: float, v: Dictionary) -> void:
	var to: bool = r.id == hand.stand and not v.is_empty(); put(6, y, LEFT - 16, h, r.id, 26, UiKit.ON if to or r.id == v.get("stand", "") else UiKit.DIM, true, UiKit.RIGHT); UiKit.hline(self, 0, size.x, y + h)
	if touch(Rect2(0, y, size.x, h), func() -> void: if hand.stands().has(r.id): hand.take("stand", r.id)): draw_rect(Rect2(LEFT, y + 1, size.x - LEFT, h - 2), UiKit.UP)
	var shut: bool = r.closed != "" or r.bridge == "stuck"; var ends := LEFT; var last := -INF
	if shut: var q := Rect2(LEFT + 2, y + 4, size.x - LEFT - 6, h - 9); draw_rect(q, UiKit.BAD_BG); draw_rect(q, UiKit.BAD, false, 1.5)
	for x: Dictionary in r.visits:
		if x.state == "gone" or x.t0 > Sim.time - PAST + SPAN: continue
		var a := maxf(LEFT + 1, _x(x.t0)); var e := minf(size.x - 2, _x(x.t1)); if e < LEFT + 8: continue
		var bad: bool = x.clash != ""; var low := bad and last > a; var col := UiKit.WAIT if bad else (UiKit.DEP if x.kind == "departure" or x.state == "here" else UiKit.ARR); var q := Rect2(a, y + (10 if low else 4), maxf(e - a, 10), h - (13 if low else 9)); last = maxf(last, e); var on: bool = x.key == v.get("key", "")
		draw_rect(q, UiKit.BG.lerp(col, 0.30 if bad else 0.15)); draw_rect(q.grow(-1), UiKit.ON if on else col, false, 3.0 if on else 1.5)
		if x.late_s > 300.0 and x.state != "planned": var lx := maxf(a, _x(x.t1 - x.late_s)); if e - lx > 4.0: draw_rect(Rect2(lx, q.end.y - 5, e - lx, 4), UiKit.WAIT)
		var t: String = x.callsign if x.ac_id != 0 else x.type; var tw := UiKit.width(t, 22); ends = maxf(ends, e)
		if q.size.x > tw + 14.0: put(q.position.x + 8, q.position.y, tw + 2, q.size.y, t, 22, UiKit.ON if on else UiKit.TEXT)
		elif not shut and not r.visits.any(func(z: Dictionary) -> bool: return z != x and _x(z.t0) > a and _x(z.t0) < e + tw + 16.0): put(e + 8, y, tw + 2, h, t, 22, UiKit.ON if on else UiKit.DIM); ends = e + tw + 12.0
		touch(q, func() -> void: hand.take("plane", x.key))
	if shut and size.x - ends > 150.0: fit(ends + 12, y, size.x - ends - 24, h, ("Closed: " + BossBrain.low(r.closed)) if r.closed != "" else "Its bridge is stuck", 23, UiKit.TEXT)
	if to: var a := maxf(LEFT + 1, _x(v.t0)); var e := clampf(_x(v.t1), a + 20, size.x - 3); UiKit.dash(self, PackedVector2Array([Vector2(a, y + 5), Vector2(e, y + 5), Vector2(e, y + h - 5), Vector2(a, y + h - 5), Vector2(a, y + 5)]), UiKit.ON, 2.0)
func _below(v: Dictionary, y: float) -> void:
	# the people on the ramp
	var w := size.x / 3.0; var k := 0; var stop := b.ramp.stopped()
	for kind: String in BossRamp.KINDS:
		var c: Dictionary = b.ramp.crew_state(kind); var x := k * w; var short: bool = c.waiting > 0 and c.busy >= c.all - c.down; put(x + 18, y + 4, w - 100, 32, c.name, 23, UiKit.ON, true)
		fit(x + 18, y + 34, w - 110, 28, stop if stop != "" and kind != "clean" else "%d of %d out%s%s" % [c.busy, c.all, ", %d wait" % c.waiting if c.waiting > 0 else "", ", %d broken" % c.down if c.down > 0 else ""], 21, UiKit.WAIT if short or c.down > 0 or stop != "" and kind != "clean" else UiKit.DIM)
		button(Rect2(x + w - 92, y + 12, 80, 42), "+1" if c.coming == 0 else "comes", func() -> void: hand.give("more" + kind, func(sure: bool) -> Dictionary: return b.ramp.more(kind, sure)), {"key": "more" + kind, "sz": 21, "dead": c.coming > 0}); if k > 0: UiKit.vline(self, x, y, y + 66)
		k += 1
	UiKit.hline(self, 0, size.x, y + 66); y += 72.0
	if v.is_empty(): put(18, y, size.x, 40, "No plane stands here now.", 26, UiKit.DIM); return
	fit(18, y, size.x - 30, 36, visit_words(v), 25, UiKit.WAIT if v.clash != "" else UiKit.TEXT); y += 42.0
	# what it still needs
	var l: Array = b.ramp.info(v.key); var bw := (size.x - 36.0 - 48.0) / 4.0; var ready: bool = not l.is_empty() and l.all(func(q: Array) -> bool: return q[4] == "done")
	if l.is_empty(): put(18, y + 6, size.x - 30, 34, "Nothing to do on it yet." if v.state in ["here", "leaving"] else "Not here yet.", 23, UiKit.DIM)
	for n in l.size():
		var q: Array = l[n]; var x := 18.0 + n * (bw + 16.0); var col: Color = {"done": UiKit.GO, "work": UiKit.CAR, "way": UiKit.ARR}.get(q[4], UiKit.WAIT); put(x, y, bw * 0.5, 30, q[0], 22, UiKit.TEXT, true); fit(x + bw * 0.40, y, bw * 0.60, 30, q[1], 20, col if q[4] != "done" else UiKit.GO, false, UiKit.RIGHT); UiKit.bar(self, Rect2(x, y + 34, bw, 9), q[2], col)
	y += 60.0
	# what one can do with it
	var kind: String = "gate" if hand.stand != "" and Airport.stands[hand.stand].kind == "gate" else "stand"; var here: bool = v.state in ["here", "leaving"]; var can: Dictionary = b.gates.can_use(v.key, hand.stand) if hand.stand != "" else {}; var note := "no other place is free"
	if hand.stand != "": note = "%s%s%s" % ["%d min more to walk" % can.walk_min if can.walk_min > 1 else "same pier", ", by bus" if Airport.stands[hand.stand].kind == "remote" else "", ", waits %s" % BossBrain.mins(can.late_s) if can.late_s > 0.0 else ""]
	var turn: Dictionary = b.ramp.turn_of(v.key); w = (size.x - 36.0 - 24.0) / 4.0; var o: String = ("tow" if here else "move") + v.key + hand.stand
	button(Rect2(18, y, w + 40.0, 62), "%s to %s %s" % ["Tow" if here else "Send", kind, hand.stand] if hand.stand != "" else "Another place", hand._move.bind(here), {"sub": note, "dead": hand.stand == "", "key": o, "tint": UiKit.WAIT if v.clash != "" else UiKit.LINE2})
	point_at(Rect2(18, y, w + 40.0, 62), "move")
	button(Rect2(66 + w, y, w - 13.0, 62), "Serve it first", func() -> void: hand.give("first" + v.key, func(_s: bool) -> Dictionary: return b.ramp.first(v.key)), {"dead": turn.is_empty() or ready, "on": not turn.is_empty() and turn.first, "sz": 23})
	button(Rect2(61 + w * 2.0, y, w - 13.0, 62), "Close the doors", func() -> void: hand.give("hurry" + v.key, func(s_: bool) -> Dictionary: return b.gates.hurry(v.key, s_)), {"dead": turn.is_empty() or ready, "sub": "bags stay here" if not turn.is_empty() and not ready else "", "sz": 22})
	button(Rect2(56 + w * 3.0, y, w - 13.0, 62), "Wait 5 minutes", func() -> void: hand.give("hold" + v.key, func(s_: bool) -> Dictionary: return b.gates.hold(v.key, 5, s_)), {"dead": not here, "sz": 23})
func visit_words(v: Dictionary) -> String:
	var o: String = "%s, %s" % [v.callsign, v.type] + (", %d people" % v.people if v.people > 0 else "")
	if v.clash != "": var q: Dictionary = b.gates.visit(v.clash); return "%s and %s both want %s at %s" % [v.callsign, q.get("callsign", "another"), v.stand, b.clock(b.time + maxf(v.t0, q.get("t0", v.t0)) - Sim.time)]
	if not v.holds.is_empty(): return o + ". Late: " + BossBrain.low(str(v.holds[0]))
	if v.late_s > 300.0: return o + ", %s late" % BossBrain.mins(v.late_s)
	return o + (", here until %s" % b.clock(b.time + v.t1 - Sim.time) if v.state in ["here", "leaving"] else ", at the gate %s" % b.clock(b.time + v.t0 - Sim.time))
