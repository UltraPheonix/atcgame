extends BossPanel
## People: where everybody is, what he does and until when, who is tired. Pages: now, trust (what they may decide alone), shifts (the four desks and who could take over).

const X := [18.0, 172.0, 372.0, 664.0]
var _from := 0

func paint() -> void:
	if asleep("People", "Sit down, and your people report."): return
	match hand.people_page:
		"trust": _trust()
		"shifts": _shifts()
		_: _now()
func _fact(l: Array) -> Array:
	var worn: Array = l.filter(func(c: Dictionary) -> bool: return c.tired >= 72.0 and c.state != "break")
	if not worn.is_empty(): return ["%s %s a break" % [b.staff.The(worn[0].id), "needs"] if worn.size() == 1 else "%d people need a break" % worn.size(), UiKit.WAIT]
	return ["%d on duty, %d free" % [l.filter(func(c: Dictionary) -> bool: return c.state != "away").size(), l.filter(func(c: Dictionary) -> bool: return not b.staff.busy(c.id) and c.state == "free").size()], UiKit.DIM]
func _now() -> void:
	var l: Array = b.staff.list(); var f := _fact(l); top("People", f[0], f[1]); var on: String = hand.card().get("id", ""); var h := (size.y - TOP) / 16.0; var fits := 16; var at := 0
	for k in l.size(): if l[k].id == on: at = k
	_from = clampi(clampi(_from, at - fits + 1, at), 0, maxi(0, l.size() - fits))
	for k in range(_from, mini(l.size(), _from + fits)): _line(l[k], Rect2(0, TOP + (k - _from) * h, size.x, h), l[k].id == on)
func _line(c: Dictionary, r: Rect2, on: bool) -> void:
	var hot := touch(r, func() -> void: hand.take("person", c.id)); if on or hot: draw_rect(r, UiKit.UP2 if on else UiKit.UP)
	if c.id != "liaison": UiKit.hline(self, 0, size.x, r.end.y)
	var i: Dictionary = b.incidents.get_one(c.incident); var idle: bool = not b.staff.busy(c.id) and c.state == "free"; var doing: String = c.doing
	if c.desk != "": var q := b.w.desk_queue(c.desk); doing = "%d %s%s" % [q.planes, "plane" if q.planes == 1 else "planes", ", %d waiting" % q.waiting if q.waiting > 0 else ""]; if b.staff.p[c.id].ill: doing = "is not well"
	elif c.state == "away": doing = c.note if c.note != "" else "not here"
	elif idle: doing = "" if c.tired < 55.0 else c.tired_word
	put(X[0], r.position.y, X[1] - X[0] - 8, r.size.y, c.short, 26, UiKit.ON, true); fit(X[1], r.position.y, X[2] - X[1] - 10, r.size.y, str(c.place_name).replace("Clearance ", ""), 23, UiKit.DIM); fit(X[2], r.position.y, X[3] - X[2] - 12, r.size.y, doing, 24, UiKit.WAIT if c.desk != "" and b.staff.p[c.id].ill else UiKit.TEXT)
	if not i.is_empty(): square(Vector2(size.x - 126, r.get_center().y), i, 27)
	# right: until when, or how much there is to do
	var e := Rect2(size.x - 106, r.position.y, 92, r.size.y)
	if c.desk != "": var bar := Rect2(size.x - 128, r.get_center().y - 4, 114, 8); UiKit.bar(self, bar, c.load, UiKit.WAIT if c.load > 0.85 else (UiKit.ARR if c.load > 0.6 else UiKit.DEP))
	elif idle: put(e.position.x, e.position.y, e.size.x, e.size.y, "free", 24, UiKit.GO, false, UiKit.RIGHT)
	elif c.left_s > 0.0: put(e.position.x, e.position.y, e.size.x, e.size.y, b.clock(b.time + c.left_s), 24, UiKit.DIM, false, UiKit.RIGHT)
	# left edge: how tired
	if c.tired >= 55.0: draw_rect(Rect2(0, r.position.y + 2, 7, r.size.y - 4), UiKit.WAIT if c.tired >= 72.0 else UiKit.ARR)
	if on: draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)

# ------------------------------------------------------------------ what they may decide alone
func _trust() -> void:
	var g := b.trust.given().size(); top("People", "%s may decide alone" % ("Nobody" if g == 0 else "%d things they" % g)); var on: Dictionary = hand.card(); var l: Array = b.staff.list().filter(func(c: Dictionary) -> bool: return b.trust.rights(c.id).size() > 0); var h := 45.0; var y := TOP
	for c: Dictionary in l:
		var r := Rect2(0, y, 254, h); var all: Array = b.trust.rights(c.id); var n: int = all.filter(func(q: Dictionary) -> bool: return q.on).size(); var hot := touch(r, func() -> void: hand.take("person", c.id))
		if c.id == on.id or hot: draw_rect(r, UiKit.UP2 if c.id == on.id else UiKit.UP)
		put(18, y, 150, h, c.short, 26, UiKit.ON if n > 0 else UiKit.DIM, true); put(166, y, 76, h, "%d of %d" % [n, all.size()], 23, UiKit.GO if n > 0 else UiKit.FAINT, false, UiKit.RIGHT); UiKit.hline(self, 0, 254, y + h)
		if c.id == on.id: draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)
		y += h
	UiKit.vline(self, 254, TOP, size.y); var x := 270.0; var w := size.x - x - 16.0; y = TOP + 8.0
	put(x, y, w, 40, on.name, 29, UiKit.ON, true); put(x, y, w, 40, "%s, trusts you %s" % [on.tired_word, "a lot" if on.bond > 70 else ("" if on.bond > 40 else "little")] if on.bond > 70 or on.bond <= 40 else on.tired_word, 23, UiKit.DIM, false, UiKit.RIGHT); y += 46.0
	var mine: Array = b.trust.rights(on.id)
	if mine.is_empty(): put(x, y, w, 36, "Decides nothing alone. The desk is enough.", 25, UiKit.DIM)
	for q: Dictionary in mine:
		var lines := UiKit.wrap(q.text, w - 90.0, 25); var r := Rect2(254, y, size.x - 254, lines.size() * 32.0 + 42.0); var hot := touch(r, func() -> void: hand.trust_one(q.id)); if hot: draw_rect(r, UiKit.UP)
		UiKit.hline(self, 254, size.x, r.position.y); for k in lines.size(): put(x, y + 6 + k * 32.0, w - 90, 32, lines[k], 25, UiKit.ON if q.on else UiKit.DIM)
		put(size.x - 100, y + 6, 84, 32, "alone" if q.on else "asks", 25, UiKit.GO if q.on else UiKit.FAINT, false, UiKit.RIGHT)
		fit(x, y + 6 + lines.size() * 32.0, w, 28, "Used %d times%s%s" % [q.used, ", %d wrong" % q.mistakes if q.mistakes > 0 else "", ". Last: " + q.last if q.last != "" else ""] if q.used > 0 else "Not used yet", 23, UiKit.FAINT); y = r.end.y
	if not b.trust.book.is_empty():
		var by := b.trust.book.filter(func(e: Dictionary) -> bool: return e.who == on.id).slice(-3); by.reverse(); y += 10.0
		for e: Dictionary in by: if y < size.y - 34.0: put(x, y, 76, 32, e.clock, 23, UiKit.FAINT); fit(x + 80, y, w - 80, 32, e.text, 23, UiKit.DIM if e.good else UiKit.WAIT); y += 32.0

# ------------------------------------------------------------------ desks and breaks
func _shifts() -> void:
	var l: Array = b.staff.list(); var f := _fact(l); top("People", f[0], f[1]); var y := TOP; var on: String = hand.card().get("id", "")
	for d: Dictionary in b.staff.desks():
		var r := Rect2(0, y, size.x, 74); UiKit.hline(self, 0, size.x, r.end.y); var x: Dictionary = b.staff.person(d.who) if b.staff.p.has(d.who) else {}
		if not x.is_empty() and touch(r, func() -> void: hand.take("person", d.who)): draw_rect(r, UiKit.UP)
		if d.who == on and on != "": draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)
		put(18, y + 4, 156, 36, str(d.name).replace("Clearance ", ""), 26, UiKit.ON, true); put(18, y + 38, 160, 30, ("You" if d.boss else name_of(d.who)) if d.who != "" else "Nobody", 24, UiKit.WAIT if d.who == "" else UiKit.DIM)
		if not x.is_empty(): _worn(Rect2(180, y + 16, 130, 10), x.tired); put(180, y + 34, 200, 32, "%s, %d min" % [x.tired_word, int(minf(x.since_min, 599.0))], 22, UiKit.DIM)
		var res: Array = b.staff.reserves(d.pos).filter(func(c: Dictionary) -> bool: return c.desk == ""); var who := "Nobody could take over" if res.is_empty() else "%s could take over" % name_of(res[0].id)
		put(400, y + 4, 384, 34, "%d planes, %d waiting" % [d.planes, d.waiting], 24, {"bad": UiKit.WAIT, "watch": UiKit.ARR}.get(d.state, UiKit.TEXT)); fit(400, y + 38, 384, 30, who, 23, UiKit.DIM); y += 74.0
	var rest: Array = l.filter(func(c: Dictionary) -> bool: return c.desk == ""); rest.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.tired > q.tired); var h := (size.y - y) / 6.0; var w := size.x * 0.5
	for k in mini(12, rest.size()):
		var c: Dictionary = rest[k]; var r := Rect2((k % 2) * w, y + int(k / 2.0) * h, w, h); if touch(r, func() -> void: hand.take("person", c.id)) or c.id == on: draw_rect(r, UiKit.UP2)
		put(r.position.x + 18, r.position.y, 150, h, c.short, 24, UiKit.TEXT, true); _worn(Rect2(r.position.x + 176, r.get_center().y - 5, 84, 10), c.tired); fit(r.position.x + 272, r.position.y, w - 280, h, "on a break" if c.state == "break" else c.tired_word, 22, UiKit.WAIT if c.tired >= 72.0 else UiKit.DIM)
		if c.id == on: draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)
	UiKit.vline(self, w, y, size.y)
func _worn(r: Rect2, t: float) -> void: UiKit.bar(self, r, t / 100.0, UiKit.WAIT if t >= 72.0 else (UiKit.ARR if t >= 55.0 else UiKit.DEP))
