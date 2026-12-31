extends BossPanel
## The next hours in one picture: how many planes come and what the runways can take, weather and wind, what is closed, which work is planned and what is due, when people need a break,
## who arrives from outside. An incident stands at the time somebody has given for it. At the bottom: the job one has touched, how long it takes, what it takes out, and what is in its way.

const LEFT := 142.0
const LANE := 36.0
const LANES := 9
var _t0 := 0.0
var _span := 10800.0
var _fc: Array = []
var _fc_at := -99.0
var _fc_h := 0
var _y := 0.0
var _end := 0.0                          ## the right edge of what the last bar has drawn, its words included: the next one begins behind it

func _x(t: float) -> float: return LEFT + (t - _t0) / _span * (size.x - LEFT - 14.0)
func fresh() -> void: _fc_at = -99.0
func turn(way: int) -> bool:
	var l: Array = hand.bars() if b != null else []; if l.is_empty(): return false
	hand.bar_now(); hand.take("bar", l[posmod(l.find(hand.bar) + way, l.size())]); return true
func paint() -> void:
	if asleep("What comes", "Sit down, and you see what comes."): return
	var h: int = hand.hours; _span = h * 3600.0 + 600.0; _t0 = b.time - 600.0; top("What comes", "%s planned, %d due" % [count(b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.state in ["planned", "walking", "working"]).size(), "job"), b.upkeep.list(true).size()])
	top_tabs([[3, "3 hours"], [6, "6 hours"], [12, "12 hours"]], h, func(v: int) -> void: hand.hours = v; hand.chosen.emit("next"))
	if b.time - _fc_at > 8.0 or _fc_h != h or b.time < _fc_at: _fc = b.day.forecast(h); _fc_at = b.time; _fc_h = h
	var y0 := TOP + 32.0; var step := {3: 1800.0, 6: 3600.0, 12: 7200.0}[h] as float; var sod := Sim.hour * 3600.0; var t := ceilf((sod - 600.0) / step) * step - sod + b.time
	while t < _t0 + _span: UiKit.vline(self, _x(t), y0, y0 + LANE * LANES, UiKit.LINE); put(clampf(_x(t) - 45, LEFT, size.x - 92), TOP, 90, 32, b.clock(t), 22, UiKit.DIM, false, UiKit.CENTER); t += step
	var names := ["Planes", "Weather", "Wind"] + Airport.PAIRS.keys().map(func(p: String) -> String: return p.split("/")[1] if Sim.rwy_config.flow == "WEST" else p.split("/")[0]) + ["Incidents", "Repairs", "People", "Outside"]
	for k in LANES: put(18, y0 + k * LANE, LEFT - 24, LANE, names[k], 25, UiKit.DIM); UiKit.hline(self, 0, size.x, y0 + (k + 1) * LANE)
	now_cut.clear(); _y = y0; _planes(); _y += LANE; _weather(); _y += LANE; _wind(); _y += LANE
	for p: String in Airport.PAIRS: _runway(p); _y += LANE
	_open(); _y += LANE
	_repairs(); _y += LANE; _people(); _y += LANE; _outside()
	draw_now(_x(b.time), y0, y0 + LANE * LANES); _foot(y0 + LANE * LANES)
## Below: what does not go together, and at the right the job one has touched
func _foot(y: float) -> void:
	var x: Dictionary = hand.bar_now(); var h := size.y - y - 8.0; var end := size.x - 18.0
	if not x.is_empty():
		var l := [["Confirm" if not x.new else "Plan it", hand._confirm_bar, not x.new and hand.shift_min == 0.0], ["Later", hand._push.bind(10.0), false], ["Earlier", hand._push.bind(-10.0), b.time > float(x.t0) - 600.0]]
		for q: Array in l: end -= 124.0; button(Rect2(end, y + 5, 118, h), q[0], q[1], {"dead": q[2], "sz": 22, "tint": UiKit.WAIT if q[0] in ["Confirm", "Plan it"] and not q[2] else UiKit.LINE2, "key": "bar" + str(hand.bar) + str(hand.shift_min) if q[0] in ["Confirm", "Plan it"] else ""})
		var t: String = "%s, %s" % [x.name, b.clock(x.t0)]; var tw := UiKit.width(t, 24) + 4.0; end -= tw + 14.0; put(end, y, tw, size.y - y, t, 24, UiKit.ON); end -= 24.0
	var w := _job(x); fit(18, y, end - 30, size.y - y, w[0], 24, UiKit.WAIT if w[1] else UiKit.DIM)
## What the job is that one has touched: [words, does something stand in its way]
func _job(x: Dictionary) -> Array:
	if x.is_empty(): return ["No work is planned, and nothing is due.", false]
	var id := str(hand.bar.get("machine", "")); var who := str(x.get("who", "")); var late := false; if hand.bar.has("slot"): for s: Dictionary in b.upkeep.slots: if s.id == hand.bar.slot: id = s.machine; who = s.who; late = s.late
	var m: Dictionary = b.upkeep.machine(id); if m.is_empty(): return ["", false]
	var o := "Takes %s.%s" % [BossBrain.mins(m.needs_min * 60.0), " Meanwhile: %s." % BossBrain.low(m.closes) if m.closes != "" else ""]; if late: return [o + " Nobody is free to do it.", true]
	var c: Dictionary = b.upkeep.check(id, x.t0, who) if x.new or hand.shift_min != 0.0 else {"text": "Fine."}; return [o + (" " + c.text if c.text != "Fine." else ""), c.text != "Fine."]
## One bar in the lane that is being drawn. Its words may run out behind it when there is room
func _bar(t0: float, t1: float, s: String, col: Color, o := {}) -> Rect2:
	var a := maxf(_x(t0), LEFT); var e := minf(_x(t1), size.x - 6.0); _end = -INF; if e <= a or a > size.x - 8.0: return Rect2()
	var r := Rect2(a, _y + 4, maxf(e - a, 8), LANE - 8); draw_rect(r, UiKit.BG.lerp(col, 0.18)); draw_rect(r.grow(-1), UiKit.ON if o.get("on", false) else col, false, 3.0 if o.get("on", false) else 1.5)
	_end = r.end.x; var end: float = o.get("room", size.x - 8.0); var inside := minf(e, end) if end > a else e; var now := _x(b.time); var short: String = o.get("short", "")
	var word := func(x: float, to: float, t: String, sz := 22) -> bool:      # never under the line of the present time
		var w := UiKit.width(t, sz); var p := clear_of(x, w, now); if t == "" or p + w > to: return false
		put(p, _y, w + 2, LANE, t, sz, UiKit.TEXT); _end = maxf(_end, p + w); return true
	if word.call(a + 8.0, inside - 6.0, s) or word.call(e + 6.0, end - 6.0, s): return r
	var before := a - UiKit.width(s, 22) - 8.0; if o.has("from") and before > float(o.from) + 6.0 and clear_of(before, a - 8.0 - before, now) == before and word.call(before, a, s): return r      # or before it
	if word.call(a + 6.0, inside - 4.0, short) or word.call(e + 6.0, end - 6.0, short): return r
	var name_: String = o.get("name", ""); if word.call(a + 6.0, inside - 4.0, s, 19) or word.call(e + 6.0, end - 2.0, name_, 19): return r
	var w := UiKit.width(name_, 19)      # else only the name in the bar, or the bar alone: with fewer hours on the glass its words come back
	if name_ != "" and w + 8.0 < inside - a:
		put(a + 5.0, _y, w + 2, LANE, name_, 19, UiKit.TEXT); _end = maxf(_end, a + 5.0 + w); if clear_of(a + 5.0, w, now) != a + 5.0: now_cut.append(r)
	return r
func _can() -> float: return maxf(1.0, b.runways.possible() / 6.0)
func _planes() -> void:
	var m := 60 if hand.hours > 6 else (20 if hand.hours > 3 else 10); var can := _can() * m / 10.0; var n := int(hand.hours * 60 / m); var c := PackedFloat32Array(); c.resize(n)
	for p: Dictionary in Sim.traffic.pending: var k := int((p.slot - Sim.time) / (m * 60.0)); if k >= 0 and k < n: c[k] += 1.0
	var known: float = (Sim.traffic.pending[-1].slot - Sim.time) if not Sim.traffic.pending.is_empty() else 0.0
	for k in n: if k * m * 60.0 > known: c[k] = Sim.traffic.demand(Sim.time + (k + 0.5) * m * 60.0) * 0.5 * m / 60.0 * Sim.traffic.rate / 30.0
	var top_ := can * 1.7; for v in c: top_ = maxf(top_, v)
	for k in n: var a := _x(b.time + k * m * 60.0); var hh := (LANE - 8) * c[k] / top_; draw_rect(Rect2(a + 1, _y + LANE - 3 - hh, _x(b.time + (k + 1) * m * 60.0) - a - 2, hh), UiKit.WAIT if c[k] > can + 0.4 else (UiKit.M_PARKED if k * m * 60.0 <= known else UiKit.FAINT))
	var y := _y + LANE - 3 - (LANE - 8) * can / top_; var say := "this many we can take"; var ww := UiKit.width(say, 21) + 14.0; UiKit.dash(self, PackedVector2Array([Vector2(_x(b.time), y), Vector2(size.x - ww - 8, y)]), UiKit.TEXT, 1.5); put(size.x - ww, clampf(y - 14.0, _y, _y + LANE - 28.0), ww, 28, say, 21, UiKit.DIM)
func _segments(key: Callable) -> Array:
	var o := []
	for x: Dictionary in _fc:
		var v: Variant = key.call(x); if o.is_empty() or o[-1][2] != v: o.append([x.t, x.t + 900.0, v, x])
	for k in o.size(): o[k][1] = o[k + 1][0] if k + 1 < o.size() else _t0 + _span
	if not o.is_empty(): o[0][0] = _t0
	return o
func _weather() -> void:
	for q: Array in _segments(func(x: Dictionary) -> String: return x.words): _bar(q[0], q[1], q[2], {"Thunderstorm": UiKit.WAIT, "Fog": UiKit.WAIT, "Snow": UiKit.WAIT, "Heavy rain": UiKit.ARR, "Rain": UiKit.ARR, "Mist": UiKit.ARR}.get(q[2], UiKit.DEP), {"room": 0.0, "short": {"Thunderstorm": "Storm", "Heavy rain": "Rain"}.get(q[2], "")})
func _wind() -> void:
	for q: Array in _segments(func(x: Dictionary) -> String: return x.flow):
		var lo := 99.0; var hi := 0.0
		for x: Dictionary in _fc: if x.t >= q[0] - 1.0 and x.t < q[1]: lo = minf(lo, x.wind_kt); hi = maxf(hi, maxf(x.wind_kt, x.gust_kt))
		_bar(q[0], q[1], "%s, %s kt" % ["West" if q[2] == "WEST" else "East", "%d to %d" % [int(lo), int(hi)] if int(lo) < int(hi) else str(int(hi))], UiKit.DEP if q[2] == Sim.rwy_config.flow else UiKit.WAIT, {"room": 0.0, "short": "West" if q[2] == "WEST" else "East"})
func _runway(p: String) -> void:
	var l := []; for s: Dictionary in b.upkeep.slots: if s.closes != "" and s.state in ["planned", "walking", "working"] and p.split("/")[1] in str(s.closes): l.append([s.t0, s.t1, s.name, UiKit.DEP, {}])
	var here: Array = b.incidents.open().filter(func(i: Dictionary) -> bool: return i.ref.pair == p and str(i.place).begins_with("runway")); var shut: bool = Sim.closed_runways.has(p)
	if shut or not here.is_empty(): l = l.filter(func(q: Array) -> bool: return q[0] > b.time)      # what goes on there now is one bar; the work itself stands under Repairs
	if shut:
		var u: float = b.runways.until.get(p, 0.0); l.push_front([b.time - 120.0, u if u > b.time else b.time + 1500.0, "Closed%s: %s" % ["" if u > b.time else ", no time given", BossBrain.low(str(Sim.closed_runways[p]))], UiKit.BAD, {"short": "Closed"}])
	elif not here.is_empty(): l.push_front([here[0].t0, maxf(b.clerk.end_of(here[0]), b.time + 120.0), b.incidents.called(here[0]), inc_col(here[0]) if here[0].level != "held" else UiKit.DEP, {}])
	else: var due: float = b.runways.seen[p] + 7200.0; l.append([maxf(due, b.time), maxf(due, b.time) + 480.0, "Look at it", UiKit.ARR if due > b.time else UiKit.WAIT, {}])
	_row(l)
## The bars of one lane, one behind the other: [from, to, words, colour, {short, name}]. What would begin under the words of the one before it is left out; the first of two that begin together wins
func _row(l: Array) -> void:
	for k in l.size(): l[k].append(k)
	l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0] or p[0] == q[0] and p[5] < q[5]); var last := -INF; var now := _x(b.time) + 6.0
	for k in l.size():
		var q: Array = l[k]; if q[0] >= _t0 + _span or maxf(_x(q[0]), LEFT) < last: continue
		_bar(q[0], q[1], q[2], q[3], (q[4] as Dictionary).merged({"room": clampf(_x(l[k + 1][0]), LEFT, size.x - 8.0) if k + 1 < l.size() else size.x - 8.0, "from": maxf(last, now)})); last = maxf(last, _end + 4.0)
## Every open incident, its mark at the time somebody has said it will be over; its name behind it when there is room for all of it. Those nobody has given a time for stand together at the right.
## Behind them what a bad ending has left
func _open() -> void:
	var l := []; var none := []; var on: int = hand.incident().get("id", 0)
	for i: Dictionary in b.incidents.open(): var u := b.clerk.end_of(i); (l if u >= 0.0 and u < _t0 + _span - 1500.0 else none).append([maxf(_x(u), LEFT + 16.0), i])
	l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0]); var word := "no time given"; var ww := UiKit.width(word, 21) + 12.0; var edge := size.x - 8.0
	if not none.is_empty():
		edge -= none.size() * 34.0 + ww; put(edge, _y, ww, LANE, word, 21, UiKit.DIM); var nx := edge + ww + 14.0
		for q: Array in none: _open_mark(Vector2(nx, _y + LANE * 0.5), q[1], on, 0.0); nx += 34.0
	var x := LEFT; var now := _x(b.time)
	for k in l.size():
		x = maxf(x + 32.0 if k > 0 else x, l[k][0]); if absf(x - now) < 19.0: x = now + 19.0
		var till: float = l[k + 1][0] - 18.0 if k + 1 < l.size() else edge - 16.0; var t: String = b.incidents.called(l[k][1]); var tw := UiKit.width(t, 21); var tx := clear_of(x + 20.0, tw, now); var room := till - tx > tw
		if room: put(tx, _y, tw + 2, LANE, t, 21, UiKit.ON if l[k][1].id == on else UiKit.TEXT)
		_open_mark(Vector2(x, _y + LANE * 0.5), l[k][1], on, tx - x + tw - 10.0 if room else 0.0); if room: x = tx + tw - 28.0
	var left_: Array = b.after.list.filter(func(a: Dictionary) -> bool: return a.until > b.time); left_.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.until > q.until); x += 40.0 if not l.is_empty() else 10.0
	for a: Dictionary in left_: var t := "%s, until %s" % [a.title, b.clock(a.until)]; var tw := UiKit.width(t, 21); x = clear_of(x, tw, now); if x + tw < edge - 10.0: put(x, _y, tw + 2, LANE, t, 21, UiKit.ARR); x += tw + 30.0
	if l.is_empty() and none.is_empty() and left_.is_empty(): put(x, _y, 700, LANE, "Nothing is open", 22, UiKit.FAINT)
func _open_mark(c: Vector2, i: Dictionary, on: int, w: float) -> void:
	mark(c, i, 26.0); if i.id == on: draw_rect(Rect2(c.x - 17, c.y - 17, 34, 34), UiKit.ON, false, 2.0)
	touch(Rect2(c.x - 16, _y, 32.0 + w, LANE), func() -> void: hand.take("incident", i.id))
func _repairs() -> void:
	var bars: Array = hand.bars(); var now: Dictionary = hand.bar_now(); var l := []
	for s: Dictionary in b.upkeep.slots: if s.state in ["walking", "working"]: l.append([s.t0, maxf(s.t1, b.time + 120.0), s.name, UiKit.GO, {}])
	for q: Dictionary in bars:
		var on: bool = q == hand.bar; var need := 600.0; var t := 0.0; var nm := ""; var col := UiKit.DEP
		if q.has("machine") and not on: continue
		if q.has("slot"): for s: Dictionary in b.upkeep.slots: if s.id == q.slot: t = s.t0; need = s.t1 - s.t0; nm = s.name; col = UiKit.WAIT if s.late else UiKit.DEP
		if on:
			t = now.t0; nm = now.name + (", due" if now.new else "")
			if now.new: col = UiKit.ARR; need = b.upkeep.machine(str(q.machine)).get("needs_min", 10.0) * 60.0
		l.append([t, t + need, nm, col, q])
	l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for k in l.size():
		var q: Array = l[k]; var r := _bar(q[0], q[1], q[2], q[3], {"on": q[4] == hand.bar and not q[4].is_empty(), "room": _x(l[k + 1][0]) if k + 1 < l.size() else size.x - 8.0})
		if r.size.x > 0.0 and not q[4].is_empty(): touch(r, func() -> void: hand.take("bar", q[4]))
	if l.is_empty(): put(LEFT + 10, _y, 700, LANE, "Nothing planned", 22, UiKit.FAINT)
func _people() -> void:
	var l := []
	for id: String in b.staff.p:
		var x: Dictionary = b.staff.p[id]; var n: String = b.staff.The(id)
		if x.state == "break" and x.break_s > 0.0: l.append([b.time - 60.0, b.time + x.break_s, "%s rests" % n, UiKit.DEP, {"short": x.short, "name": x.short}])
		elif x.desk != "":
			var to: float = b.time + maxf(0.0, 72.0 - x.tired) / maxf(0.1, 0.25 + 0.75 * b.staff.load_of(x.desk)) * 60.0; if to < _t0 + _span: l.append([to, to + 480.0, "%s needs a break" % n, UiKit.WAIT if to < b.time + 600.0 else UiKit.ARR, {"short": "%s: break" % x.short, "name": x.short}])
	for hh: float in BossDay.HANDOVER: var t: float = b.time + fposmod(hh - Sim.hour, 24.0) * 3600.0; l.append([t, t + 600.0, "New shift", UiKit.DEP, {"short": "Shift"}])
	_row(l)
func _outside() -> void:
	var l := []
	for i: Dictionary in b.incidents.open(): for s: Dictionary in i.services: if s.state in ["called", "coming"]: l.append([b.time + s.left_s, BossBrain.up(str(s.name).trim_prefix("The "))])
	for x: Dictionary in b.upkeep.coming: l.append([x.t, BossUpkeep.PART[x.part][0]])
	var last := -INF; if b.w.stop_until > Sim.time: _bar(b.time, b.time + b.w.stop_until - Sim.time, "No landings", UiKit.WAIT); last = _end + 8.0
	l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for q: Array in l:
		var x := _x(q[0]); if q[0] >= _t0 + _span or x <= last: continue
		draw_rect(Rect2(x - 3, _y + 6, 7, LANE - 12), UiKit.ON); var w := UiKit.width(q[1], 22); last = x + w + 24.0
		if x + 12 + w < size.x: put(x + 12, _y, w + 2, LANE, q[1], 22, UiKit.TEXT)
	if l.is_empty() and b.w.stop_until <= Sim.time: put(_x(b.time) + 8, _y, 700, LANE, "Nobody is on the way", 22, UiKit.FAINT)
