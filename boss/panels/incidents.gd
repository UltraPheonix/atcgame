extends BossPanel
## Incidents. Left: what needs you, and what somebody is working on. Right: the one you have opened: what is known, who is there, what has been said, whom you could send and what else
## you could do. Nothing here tells you what would be best; ask the people who are there.

const WIDE := 540.0
const NARROW := 318.0                     ## while a serious emergency has the middle for itself
const MID := 1120.0                      ## from here on: what one can do
var _from := 0
var LIST := WIDE
var _op := {"page": "now", "to": "", "last": "chief"}      ## the page of a serious emergency (boss/ops/page.gd)

func turn(way: int) -> bool: hand.step_incident(way); queue_redraw(); return true
func paint() -> void:
	if asleep("Incidents", "Sit down, and the airport reports to you."): return
	var l: Array = b.incidents.open(); var asks: Array = b.decisions.filter(func(d: Dictionary) -> bool: return d.get("via", "") != "phone"); var mine: Array = l.filter(_waits); var c := b.incidents.counts()
	var big: bool = hand.question().is_empty() and b.ops.of(hand.incident()) != null; LIST = NARROW if big else WIDE
	var fact := "Nothing is open" if l.is_empty() else "%d open" % l.size(); if c.danger > 0: fact += ", people in danger"
	top("Incidents", fact, UiKit.BAD if c.danger > 0 else UiKit.DIM); _list(mine, asks, l.filter(func(i: Dictionary) -> bool: return not mine.has(i))); UiKit.vline(self, LIST, TOP, size.y)
	var d := hand.question(); if not d.is_empty() and d.get("via", "") == "phone": d = {}
	if not d.is_empty(): _question(d)
	elif big: BossOpPage.draw(self, hand.incident(), LIST, _op)
	elif not hand.incident().is_empty(): _story(hand.incident())
	else: _quiet()
func _waits(i: Dictionary) -> bool: return (i.waits == "you" or not i.get("asks", []).is_empty()) and not i._left_alone

# ------------------------------------------------------------------ the list
func _list(mine: Array, asks: Array, held: Array) -> void:
	var rows := []; if not mine.is_empty() or not asks.is_empty(): rows.append("Needs you"); rows += asks.map(func(d: Dictionary) -> Array: return [d, true]) + mine.map(func(i: Dictionary) -> Array: return [i, false])
	if not held.is_empty(): rows.append("Somebody is on it"); rows += held.map(func(i: Dictionary) -> Array: return [i, false])
	if rows.is_empty():
		put(PAD, TOP + 8, LIST - 30, 40, "Quiet, for now.", M, UiKit.DIM); var y := TOP + 60.0
		for i: Dictionary in b.incidents.last_closed(8): draw_rect(Rect2(PAD, y + 13, 11, 11), {"good": UiKit.GO, "slow": UiKit.ARR, "bad": UiKit.WAIT}.get(i.get("ending", ""), UiKit.FAINT)); fit(PAD + 26, y, LIST - 60, 38, i.title, 25, UiKit.TEXT); fit(PAD + 26, y + 32, LIST - 60, 32, i.outcome, 22, UiKit.DIM); y += 76.0
		return
	var heads: int = rows.filter(func(q: Variant) -> bool: return q is String).size(); var room := size.y - TOP - heads * 36.0; var n := rows.size() - heads; var h := clampf(room / n, 58.0, 70.0); var y := TOP - _from * h; var open := hand.incident(); var ask := hand.question()
	var over := maxi(0, ceili((n * h - room) / h)); _from = clampi(_from, 0, over)
	for q: Variant in rows:
		var hh := 36.0 if q is String else h; var r := Rect2(0, y, LIST, hh); y += hh; if r.position.y < TOP - 1.0 or r.end.y > size.y + 1.0: continue
		if q is String: draw_rect(r, UiKit.UP); put(PAD, r.position.y, LIST, hh, q, 21, UiKit.WAIT if q == "Needs you" else UiKit.DIM, true); continue
		if q[1]: _row(r, q[0].title, "%s asks you" % name_of(q[0].who), UiKit.ARR, not ask.is_empty() and ask.id == q[0].id, func() -> void: hand.take("question", q[0].id))
		else:
			var i: Dictionary = q[0]; var on: bool = ask.is_empty() and open.get("id", 0) == i.id; var need := _waits(i)
			_row(r, b.incidents.called(i), ("%s, %s" % [i.where, _ago(i.t0)]) if need else i.status, UiKit.BAD if i.level == "danger" else (UiKit.WAIT if need else UiKit.FAINT), on, func() -> void: hand.take("incident", i.id))
	point_at(Rect2(4, TOP + 38, LIST - 10, maxf(1, mine.size() + asks.size()) * h - 4), "list")
	if over > 0: button(Rect2(LIST - 158, size.y - 44, 150, 38), "%d more" % over if _from == 0 else "Back up", func() -> void: _from = 0 if _from > 0 else over, {"sz": 21})
func _row(r: Rect2, t: String, sub: String, col: Color, on: bool, f: Callable) -> void:
	var hot := touch(r, f); if on or hot: draw_rect(r, UiKit.UP2 if on else UiKit.UP)
	draw_rect(Rect2(r.position.x, r.position.y + 1, 7, r.size.y - 2), col); UiKit.hline(self, 0, LIST, r.end.y); var m := r.get_center().y; fit(PAD + 6, m - 31, LIST - 34, 34, t, 25, UiKit.ON, true); fit(PAD + 6, m + 1, LIST - 34, 28, sub, 22, UiKit.DIM)
	if on: draw_rect(r.grow(-1.5), UiKit.ON, false, 2.5)
func _ago(t: float) -> String: var m := int((b.time - t) / 60.0); return "just now" if m < 1 else "%d min ago" % m

# ------------------------------------------------------------------ the one that is open
func _head(t: String, sub: String) -> float:
	var x := LIST + 24.0; fit(x, TOP + 8, size.x - x - 20, 44, t, 34, UiKit.ON, true); fit(x, TOP + 50, size.x - x - 20, 32, sub, 24, UiKit.DIM); UiKit.hline(self, LIST, size.x, TOP + 92); return TOP + 100.0
func _story(i: Dictionary) -> void:
	var y := _head(b.incidents.called(i), "%s, since %s" % [i.where, b.clock(i.t0)]); var x := LIST + 24.0; var w := MID - x - 24.0; UiKit.vline(self, MID, TOP + 92, size.y); y = _asked(i, x, y, w)
	fit(x, y, w, 30, BossOpSmall.source(b, i) + ".", 22, UiKit.DIM if i.sure else UiKit.WAIT); y += 32.0
	for k: String in i.known.slice(0, 4): for t: String in UiKit.wrap(k.trim_suffix(".") + ".", w, 25).slice(0, 2): put(x, y, w, 34, t, 25, UiKit.TEXT); y += 34.0
	for t: Dictionary in i.tasks:
		if t.state in ["stopped", "done"]: continue
		var end := (", there " if t.state == "going" else ", until about ") + b.clock(b.time + (b.staff.p[t.who].left_s if t.state == "going" else t.left_s)) if t.left_s > 0.0 else ""
		y = _who(x, y, w, "%s %s%s" % [name_of(t.who), {"waits": "cannot start yet", "going": "is on the way", "working": "is working on it"}.get(t.state, "is there"), end if t.state != "waits" else ""])
	for s: Dictionary in i.services: if s.state != "leaving": y = _who(x, y, w, "%s %s" % [s.name, "will be here about " + b.clock(b.time + s.left_s) if s.state in ["called", "coming"] else ("is there" if s.state == "there" else "is working")])
	# what has been said, newest last
	UiKit.hline(self, LIST, MID, y + 6); y += 12.0; var talk := _there(i); var bottom := size.y - (64.0 if talk != "" else 10.0); var lines := []; var room := int((bottom - y) / 31.0); var k: int = i.story.size() - 1
	while k >= 0 and lines.size() < room:
		var s: Dictionary = i.story[k]; var ws := UiKit.wrap(s.text if s.who == "" else "%s: “%s”" % [name_of(s.who), s.text], w - 76.0, 23); if ws.size() > room - lines.size(): break
		for q in range(ws.size() - 1, -1, -1): lines.push_front([s.clock if q == 0 else "", ws[q], s.who == "boss"])
		k -= 1
	for q: Array in lines: put(x, y, 70, 31, q[0], 21, UiKit.FAINT); put(x + 76, y, w - 76, 31, q[1], 23, UiKit.DIM if q[2] else UiKit.TEXT); y += 31.0
	if talk != "":
		var bw := (w - 16.0) / 3.0; var by := size.y - 56.0
		for n in 3: var q: Array = [["sees", "What do you see?"], ["long", "How long?"], ["faster", "Hurry, please"]][n]; button(Rect2(x + n * (bw + 8.0), by, bw, 46), q[1], func() -> void: b.talk.speak(talk, q[0]), {"sz": 22})
	_orders(i)
## Whoever works on it has a question. Nobody has to answer it
func _asked(i: Dictionary, x: float, y: float, w: float) -> float:
	for q: Dictionary in i.asks.slice(0, 1):
		put(x, y, w, 30, "%s asks" % name_of(q.who), 22, UiKit.WAIT, true); y += 30.0
		for t: String in UiKit.wrap(q.text, w, 25).slice(0, 4): put(x, y, w, 33, t, 25, UiKit.ON); y += 33.0
		y += 4.0; for o: Array in q.opts: button(Rect2(x, y, w, 46), o[1], func() -> void: b.ops.answer(i, q.id, o[0]); hand.chosen.emit("incident"), {"sz": 24, "left": true}); y += 52.0
		UiKit.hline(self, LIST, MID, y + 2); y += 10.0
	return y
## Whom one can ask: somebody of ours who works on it
func _there(i: Dictionary) -> String:
	for t: Dictionary in i.tasks: if t.state in ["working", "going"] and b.staff.p.has(t.who): return t.who
	return ""
func _who(x: float, y: float, w: float, t: String) -> float: draw_rect(Rect2(x, y + 12, 10, 10), UiKit.CAR); fit(x + 22, y, w - 22, 34, t, 25, UiKit.ON); return y + 34.0
func _orders(i: Dictionary) -> void:
	var l: Array = hand.orders(); var x := MID + 20.0; var w := size.x - x - 16.0; var y := TOP + 98.0; var half := (w - 10.0) * 0.5
	var send: Array = l.filter(func(o: Dictionary) -> bool: return o.group == "send"); var do: Array = l.filter(func(o: Dictionary) -> bool: return not o.group in ["send", "hand"]); var lead: Array = l.filter(func(o: Dictionary) -> bool: return o.group == "hand")
	var rows := ceili(send.size() / 2.0) + ceili(do.size() / 2.0) + (1 if not lead.is_empty() else 0); var h := clampf((size.y - y - 78.0) / maxf(1.0, rows) - 8.0, 46.0, 64.0)
	for g: Array in [["Send somebody", send], ["Do something", do]]:
		if (g[1] as Array).is_empty(): continue
		put(x, y, w, 30, g[0], 21, UiKit.DIM, true); y += 33.0
		for n in (g[1] as Array).size():
			var o: Dictionary = g[1][n]; var r := Rect2(x + (n % 2) * (half + 10.0), y + int(n / 2.0) * (h + 8.0), half, h); var label: String = b.staff.The(o.who) if o.group == "send" else o.label
			button(r, label, func() -> void: hand.order(o.id), {"sub": (o.note if o.ok else o.why) if h > 52.0 else "", "dead": not o.ok, "key": hand.order_key(i, o.id), "left": true})
		if g[0] == "Send somebody": point_at(Rect2(x - 4, y - 4, w + 8, ceili(send.size() / 2.0) * (h + 8.0)), "send")
		y += ceili((g[1] as Array).size() / 2.0) * (h + 8.0) + 6.0
	if not lead.is_empty() and y + 46.0 < size.y: var o: Dictionary = lead[0]; button(Rect2(x, y + 2, w, 46), "%s, take care of this one" % b.staff.name_of(o.who), func() -> void: hand.order(o.id), {"sz": 23, "key": hand.order_key(i, o.id)})

func _question(d: Dictionary) -> void:
	var y := _head(d.title, "%s asks you" % name_of(d.who)) + 14.0; var x := LIST + 24.0; var w := size.x - x - 60.0
	for t in UiKit.wrap("“%s”" % d.text, w, 30).slice(0, 4): put(x, y, w, 42, t, 30); y += 42.0
	y += 8.0; for f: Array in d.facts.slice(0, 3): put(x, y, w, 34, "%s: %s" % [f[0], f[1]], 24, UiKit.DIM); y += 34.0
	y += 16.0; for n in d.options.size(): var o: Dictionary = d.options[n]; button(Rect2(x, y, minf(w, 720.0), 64), o.label, func() -> void: hand.answer(d, o.id), {"sub": str(o.get("note", "")) if o.get("ok", true) else str(o.get("why", "")), "dead": not o.get("ok", true), "n": n + 1}); y += 74.0
func _quiet() -> void:
	var f: Dictionary = b.day.figures(); var c := b.incidents.counts(); var y := _head("Nothing is open", "%d today, all of them over" % c.today if c.today > 0 else "No incident yet today") + 10.0; var x := LIST + 24.0
	put(x, y, 900, 36, "Safety %d, on time %d, passengers %d, machines %d of 100." % [f.safety, f.on_time, f.people, f.machines], 26, UiKit.DIM); y += 60.0
	var w: Array = b.systems.worst(4).filter(func(r: Dictionary) -> bool: return r.state != "good"); if not w.is_empty(): put(x, y, 600, 36, "Worth a look while it is quiet", 24, UiKit.DIM, true); y += 42.0
	for q: Dictionary in w: put(x, y, 900, 36, "%s: %s" % [q.name, q.text], 26, UiKit.TEXT); y += 38.0
