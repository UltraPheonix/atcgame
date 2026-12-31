class_name BossOpPage
extends RefCounted
## The page of a serious emergency on the Incidents screen: what we know and from whom, who is there and who is on the way, what is being asked, and what one can say to whom.
## Nothing on it says what would be best. The words of the last minutes stand in the middle; the whole evening is on the page "Log".

const HEAD := 92.0
const FACTS := 452.0                     ## width of what we know
const CARS := 392.0                      ## width of who is there
const SURE := {"reported": "says so", "confirmed": "has seen it", "wrong": "was wrong"}

## log: the second page. to: whom one speaks to. Both belong to the screen and come back changed
static func draw(p: BossPanel, i: Dictionary, x0: float, me: Dictionary) -> void:
	var op: BossOp = p.b.ops.of(i); var w := p.size.x; var x := x0 + 22.0; var y := BossPanel.TOP
	var lead: String = "%s leads it" % p.b.staff.The(i._handed) if i._handed != "" else str(BossOp.WORD.get(op.d.phase, "Under way")); var tw := 196.0
	p.fit(x, y + 8, w - x - tw - 20.0, 44, i.title, 34, UiKit.ON, true); p.fit(x, y + 50, w - x - tw - 20.0, 32, "%s, since %s. %s" % [i.where, p.b.clock(i.t0), lead], 24, UiKit.DIM)
	p.tabs(w - tw, y + 24, [["now", "Now"], ["log", "Log"]], me.page, func(v: String) -> void: me.page = v, 46.0, 24); y += HEAD; UiKit.hline(p, x0, w, y)
	if me.page == "log": _log(p, op, i, x0, y, w - x0, 5000); return
	var a := x0 + FACTS; var c := a + CARS; UiKit.vline(p, a, y, p.size.y); UiKit.vline(p, c, y, p.size.y)
	_facts(p, op, x, y + 8.0, FACTS - 40.0); var y2 := _there(p, op, i, a + 18.0, y + 8.0, CARS - 34.0); UiKit.hline(p, a, c, y2); _log(p, op, i, a - 4.0, y2, CARS, 14); _say(p, op, i, c + 18.0, y + 8.0, w - c - 34.0, me)

static func head(p: BossPanel, x: float, y: float, w: float, t: String) -> float: p.put(x, y, w, 30, t, 21, UiKit.DIM, true); return y + 34.0

# ------------------------------------------------------------------ what we know
## Newest first. A square that is full: somebody has seen it. Only an edge: somebody says so. What turned out to be wrong stays, struck through
static func _facts(p: BossPanel, op: BossOp, x: float, y: float, w: float) -> void:
	y = head(p, x, y, w, "What we know"); var l: Array = op.d.facts.duplicate(); var at := {}; for k in l.size(): at[l[k]] = k
	l.sort_custom(func(q: Dictionary, r: Dictionary) -> bool: return (q.sure == "wrong") != (r.sure == "wrong") and r.sure == "wrong" or (q.sure == "wrong") == (r.sure == "wrong") and (q.t > r.t if q.t != r.t else at[q] > at[r]))
	if l.is_empty(): p.put(x, y, w, 34, "Nothing yet.", 25, UiKit.FAINT); return
	for f: Dictionary in l:
		var bad: bool = f.sure == "wrong"; var ws := UiKit.wrap(f.text, w - 26.0, 25); if bad: ws = ws.slice(0, 1)
		var h := ws.size() * 32.0 + 28.0 + 10.0; if y + h > p.size.y + 4.0: break
		var r := Rect2(x, y + 10, 13, 13); if f.sure == "confirmed": p.draw_rect(r, UiKit.TEXT)
		else: p.draw_rect(r.grow(-1.0), UiKit.FAINT if bad else UiKit.WAIT, false, 2.5)
		for t: String in ws:
			p.put(x + 26, y, w - 26, 32, t, 25, UiKit.FAINT if bad else UiKit.TEXT); if bad: p.draw_line(Vector2(x + 26, y + 18), Vector2(x + 26 + UiKit.width(t, 25), y + 18), UiKit.FAINT, 2.0)
			y += 32.0
		p.fit(x + 26, y, w - 26, 26, "%s, %s %s" % [p.b.clock(f.t), _short(p, op, f.who), SURE[f.sure]], 21, UiKit.FAINT if bad else UiKit.DIM); y += 28.0 + 10.0
static func _short(p: BossPanel, op: BossOp, w: String) -> String: return p.b.staff.the(w) if p.b.staff.p.has(w) else BossBrain.low(op.name_of(w)) if op.name_of(w).begins_with("The ") else op.name_of(w)

# ------------------------------------------------------------------ who is there
static func rows(op: BossOp) -> Array:           ## [name, "there" / "in 3 min", what, is there, s]
	var o := []; var b := op.b
	for u: String in b.ops.units:
		var q: Dictionary = b.ops.units[u]; if q.op != op.i.id: continue
		var gate: bool = q.place == BossOps.MEET; o.append([BossOps.name_of(u), ("at the west gate" if gate else "there") if q.state == "there" else _in(q.t - b.time), "to the west gate" if gate and q.state == "way" else "", q.state == "there", q.t - b.time])
	for id: String in op.d.people:
		var q: Dictionary = op.d.people[id]; var x: Dictionary = b.staff.p[id]; var way: bool = x.state == "way"; o.append([b.staff.The(id), _in(x.left_s) if way else ("there" if q.work <= 0.0 else "until " + b.clock(b.time + maxf(30.0, q.left))), str(q.what), not way, x.left_s if way else 0.0])
	o.sort_custom(func(l: Array, r: Array) -> bool: return l[3] and not r[3] if l[3] != r[3] else l[4] < r[4]); return o
static func _in(s: float) -> String: return "in 1 min" if s < 75.0 else "in %d min" % ceili(s / 60.0)
static func _there(p: BossPanel, op: BossOp, _i: Dictionary, x: float, y: float, w: float) -> float:
	y = head(p, x, y, w, "There, and on the way"); var l := rows(op); if l.is_empty(): p.put(x, y, w, 34, "Nobody yet.", 25, UiKit.FAINT); return y + 44.0
	var most := 8; for q: Array in l.slice(0, most):
		p.draw_rect(Rect2(x, y + 12, 10, 10), UiKit.CAR if q[3] else UiKit.UP2); if not q[3]: p.draw_rect(Rect2(x + 1, y + 13, 8, 8), UiKit.CAR, false, 2.0)
		var tw := UiKit.width(q[1], 23) + 8.0; p.put(x + w - tw, y, tw, 34, q[1], 23, UiKit.TEXT if q[3] else UiKit.ARR, false, UiKit.RIGHT); p.fit(x + 22, y, w - 26.0 - tw, 34, q[0], 24, UiKit.ON if q[3] else UiKit.TEXT); y += 34.0
	if l.size() > most: p.put(x + 22, y, w, 30, "and %d more" % (l.size() - most), 21, UiKit.DIM); y += 30.0
	return y + 10.0

# ------------------------------------------------------------------ what has been said
static func _log(p: BossPanel, op: BossOp, i: Dictionary, x: float, y: float, w: float, _most: int) -> void:
	x += 22.0; w -= 40.0; y += 8.0; var big := w > 700.0; var sz := 24 if big else 22; var h := 34.0 if big else 29.0; var room := int((p.size.y - y - 8.0) / h); var k: int = i.story.size() - 1; var lines := []; var tw := 82.0 if big else 0.0
	while k >= 0 and lines.size() < room:
		var s: Dictionary = i.story[k]; var who := op.name_of(s.who) if s.who != "" and s.who != "boss" else ("You" if s.who == "boss" else ""); var ws := UiKit.wrap(s.text if who == "" else "%s: %s" % [who, s.text], w - tw - 6.0, sz); if ws.size() > room - lines.size(): break
		for q in range(ws.size() - 1, -1, -1): lines.push_front([s.clock if q == 0 else "", ws[q], s.who == "boss", s.who == ""])
		k -= 1
	for q: Array in lines:
		if big: p.put(x, y, tw, h, q[0], 21, UiKit.FAINT)
		if q[2]: p.draw_rect(Rect2(x + tw - 10.0, y + 3, 3, h - 6), UiKit.DIM)
		p.put(x + tw, y, w - tw, h, q[1], sz, UiKit.ON if q[2] else (UiKit.DIM if q[3] else UiKit.TEXT)); y += h

# ------------------------------------------------------------------ what one can say, and to whom
static func _say(p: BossPanel, op: BossOp, i: Dictionary, x: float, y: float, w: float, me: Dictionary) -> void:
	var n := 0
	for q: Dictionary in i.asks.slice(0, 2):
		if n > 0 and y > p.size.y - 330.0: p.fit(x, y, w, 30, "%s waits for an answer too." % op.name_of(q.who), 22, UiKit.WAIT); y += 36.0; break
		var ws := UiKit.wrap(q.text, w - 30.0, 25); var bh := 0.0; for o: Array in q.opts: bh += _height(o[1], w - 30.0) + 7.0
		var r := Rect2(x - 6, y, w + 10, 40.0 + ws.size() * 32.0 + bh + 10.0); UiKit.box(p, r, UiKit.UP, 5, UiKit.WAIT, 2); y += 6.0; p.fit(x + 8, y, w - 20, 32, "%s asks" % op.name_of(q.who), 22, UiKit.WAIT, true); y += 32.0
		for t: String in ws: p.put(x + 8, y, w - 20, 32, t, 25, UiKit.ON); y += 32.0
		y += 5.0
		for o: Array in q.opts: var h := _height(o[1], w - 30.0); _button(p, Rect2(x + 6, y, w - 16, h), o[1], func() -> void: p.b.ops.answer(i, q.id, o[0]); p.hand.chosen.emit("incident"), {"n": n * 3 + q.opts.find(o) + 1}); y += h + 7.0
		y += 14.0; n += 1
	var l: Array = p.b.incidents.orders(i.id); var who := []; for o: Dictionary in l: if not who.has(o.who): who.append(o.who)
	if who.is_empty(): if n == 0: p.put(x, y, w, 34, "Nothing to say at the moment.", 24, UiKit.FAINT)
	if who.is_empty() or y > p.size.y - 120.0: return
	var keep: Array = p.b.staff.p.keys(); who.sort_custom(func(s: String, t: String) -> bool: return _place(keep, s) < _place(keep, t)); if not who.has(me.to): me.to = str(me.last) if who.has(me.last) else who[0]
	# whom one speaks to
	y = head(p, x, y, w, "Speak to"); var cx := x; var ch := 42.0
	for s: String in who:
		var t := p.b.staff.The(s) if p.b.staff.p.has(s) else op.name_of(s); t = t.trim_prefix("The ") if t.begins_with("The ") else t; t = BossBrain.up(t); var cw := UiKit.width(t, 22) + 26.0; if cx + cw > x + w: cx = x; y += ch + 6.0
		p.button(Rect2(cx, y, cw, ch), t, func() -> void: me.to = s, {"on": s == me.to, "sz": 22}); cx += cw + 6.0
	y += ch + 12.0; me.last = me.to
	for o: Dictionary in l:
		if o.who != me.to: continue
		var h := _height(o.label if o.ok else o.label, w - 28.0) + (0.0 if o.ok else 24.0); if y + h > p.size.y - 4.0: break
		_button(p, Rect2(x, y, w, h), o.label, func() -> void: p.hand.order(o.id), {"dead": not o.ok, "why": o.why, "key": BossHand.order_key(i, o.id)}); y += h + 7.0
static func _place(keep: Array, s: String) -> int: var k := keep.find(s); return k if k >= 0 else 99
static func _height(t: String, w: float) -> float: return UiKit.wrap(t, w - 6.0, 24).size() * 30.0 + 16.0
## A sentence one can say. Long ones have two lines
static func _button(p: BossPanel, r: Rect2, t: String, f: Callable, o: Dictionary) -> void:
	var dead: bool = o.get("dead", false); var ask: bool = o.has("key") and p.hand.asks(o.key); var hot := not dead and p.touch(r, f); var n: int = o.get("n", 0); if n > 0 and not dead: p._nums[n] = f
	p.shown.append([t, f, not dead]); var edge: Color = UiKit.WAIT if ask else (UiKit.LINE if dead else (UiKit.TEXT if hot else UiKit.LINE2)); UiKit.box(p, r, UiKit.WAIT_BG if ask else (UiKit.UP if dead else (UiKit.UP3 if hot else UiKit.UP2)), 5, edge, 2); var y := r.position.y + 8.0
	if ask: p.put(r.position.x + 14, r.position.y, r.size.x - 20, r.size.y, "Yes, do it", 24, UiKit.WAIT, true); return
	for s: String in UiKit.wrap(t, r.size.x - 34.0, 24): p.put(r.position.x + 14, y, r.size.x - 20, 30, s, 24, UiKit.FAINT if dead else UiKit.ON); y += 30.0
	if dead: p.fit(r.position.x + 14, y - 2, r.size.x - 24, 24, str(o.get("why", "")), 20, UiKit.DIM)
