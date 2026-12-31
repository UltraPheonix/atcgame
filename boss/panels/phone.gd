extends BossPanel
## Talk: you and your people. "Channels": the voice system, listening in and speaking on every channel (boss/panels/channels.gd). "Talk": one of them, what has been said, and what you can say now. "Calls": who rings, who is on the line, the numbers you can dial. "Agreed": every word you have given (boss/panels/agreed.gd). "To all": a whole team at once.
## Nobody is a menu: they answer from what is really going on, object when they see it differently (boss/talk.gd), and come to you with their own trouble.

const NAMES := 207.0

var page := BossChannelPage.new(self)
var agreed := BossAgreedPage.new(self)
var _step := -99

func _ready() -> void: super(); hand.chosen.connect(page.chosen)
func enter() -> void: if hand.talk_page == "channels" and b != null: page.enter(); queue_redraw()
func wheel(at: Vector2, way: int) -> bool: queue_redraw(); return hand.talk_page == "agreed" and b != null and agreed.wheel(at, way) or hand.talk_page == "channels" and b != null and page.wheel(at, way)
func turn(way: int) -> bool:
	if hand.talk_page == "channels" and b != null: page.turn(way); queue_redraw(); return true
	if hand.talk_page == "agreed" and b != null: agreed.turn(way); queue_redraw(); return true
	if hand.talk_page != "talk" or b == null: return false
	var l := _people(); hand.take("person", l[posmod(l.find(hand.person) + way, l.size())]); return true
func paint() -> void:
	if asleep("Talk", "Sit down, and it will ring."): return
	if b.lesson.on and _step != b.lesson.at and not b.lesson.help.is_empty() and b.lesson.help[0] == "phone": _step = b.lesson.at; hand.talk_page = "calls" if b.lesson.help[1] == "Answer" else "talk"      # Grace points at a button of that page
	var w: Array = b.phones.waiting(); var d := _line(); var n: int = b.talk.waiting.size(); var fact := "%s rings" % w[0].name if w.size() == 1 else ("%s lines ring" % BossBrain.up(number(w.size())) if w.size() > 1 else ("on the line: " + _caller(d) if not d.is_empty() else ("%s to talk to you" % (name_of(b.talk.waiting.keys()[0]) + " wants" if n == 1 else BossBrain.up(number(n)) + " want") if n > 0 else "")))
	top("Talk", fact, UiKit.WAIT if not w.is_empty() or n > 0 else UiKit.DIM)
	tabs(6, TOP, [["channels", "Channels", not b.channels.alerts().is_empty()], ["talk", "One of them", n > 0], ["calls", "Calls" + (" (%d)" % w.size() if not w.is_empty() else ""), not w.is_empty() or not d.is_empty()], ["agreed", "Agreed", agreed.waits() > 0], ["all", "A whole team"]], hand.talk_page, func(v: String) -> void: hand.talk_page = v; hand.chosen.emit("phone")); UiKit.hline(self, 0, size.x, TOP + 42)
	match hand.talk_page:
		"channels": page.paint()
		"calls": _calls(w, d)
		"agreed": agreed.paint()
		"all": _team()
		_: _talk()
func _line() -> Dictionary:
	for q: Dictionary in b.decisions: if q.get("via", "") == "phone": return q
	return {}
func _caller(d: Dictionary) -> String: return d.name if d.get("name", "") != "" else BossPhones.WHO[d.who][0] if BossPhones.WHO.has(d.who) else name_of(d.who)

# ------------------------------------------------------------------ one of them
func _people() -> Array:
	var o := []; for k: String in BossTalk.DESKS: var who: String = b.staff.seat.get(k, ""); if b.staff.p.has(who) and not o.has(who): o.append(who)
	for id: String in b.staff.p: if not o.has(id) and b.staff.p[id].state != "away": o.append(id)
	return o
func _talk() -> void:
	var l := _people(); if not l.has(hand.person): hand.person = b.talk.waiting.keys()[0] if not b.talk.waiting.is_empty() else l[0]
	var y := TOP + 43.0; var h := (size.y - y) / maxf(16.0, l.size())
	for id: String in l:
		var r := Rect2(0, y, NAMES, h); var x: Dictionary = b.staff.p[id]; var on: bool = id == hand.person; var wants: bool = b.talk.waiting.has(id); if touch(r, func() -> void: hand.take("person", id)) or on: draw_rect(r, UiKit.UP2 if on else UiKit.UP)
		if wants: draw_rect(Rect2(0, y + 2, 6, h - 4), UiKit.WAIT if UiKit.blink(1.0) else UiKit.WAIT_BG)
		fit(16, y, 92 if x.desk != "" else NAMES - 26, h, x.short, 22, UiKit.WAIT if wants else (UiKit.ON if on or x.desk != "" else UiKit.TEXT), on or x.desk != ""); if x.desk != "": put(104, y, NAMES - 112, h, {"TWR": "Tower", "GND": "Ground", "DEL": "Delivery", "APP": "Approach"}[x.desk], 19, UiKit.DIM, false, UiKit.RIGHT)
		y += h
	UiKit.vline(self, NAMES, TOP + 42, size.y)
	var id: String = hand.person; var c: Dictionary = b.staff.person(id); var x := NAMES + 18.0; var w := size.x - x - 16.0; var ask: Dictionary = b.talk.waiting.get(id, {})
	fit(x, TOP + 48, w, 36, c.name, 27, UiKit.ON, true); fit(x, TOP + 82, w, 28, _state(c), 21, UiKit.DIM); UiKit.hline(self, NAMES, size.x, TOP + 116)
	# what one can say now, from the bottom up
	var bh := 52.0; var by := size.y - 8.0
	if not ask.is_empty():
		var o: Array = ask.options; var hs := o.map(func(q: Dictionary) -> float: return maxf(bh, tall(q.label, "", w - 24.0, 24))); for h_: float in hs: by -= h_ + 8.0
		var oy := by; for n in o.size(): button(Rect2(x, oy, w, hs[n]), o[n].label, func() -> void: b.talk.decide(id, o[n].id), {"n": n + 1, "tint": UiKit.WAIT, "sz": 24}); oy += hs[n] + 8.0
	else:
		# what one can ask, and a little apart what one can order
		var can: Array = b.talk.can(id); var bw := (w - 8.0) * 0.5; var two := [can.filter(func(o: Dictionary) -> bool: return o.group == "ask"), can.filter(func(o: Dictionary) -> bool: return o.group != "ask")].filter(func(l_: Array) -> bool: return not l_.is_empty())
		for g: Array in two: by -= ceili(g.size() / 2.0) * (bh + 8.0)
		by -= 10.0 * (two.size() - 1); var gy := by
		for g: Array in two:
			for n in g.size(): var o: Dictionary = g[n]; button(Rect2(x + (n % 2) * (bw + 8.0), gy + int(n / 2.0) * (bh + 8.0), bw, bh), o.label, func() -> void: b.talk.speak(id, o.id), {"on": o.get("on", false), "sz": 22})
			gy += ceili(g.size() / 2.0) * (bh + 8.0) + 10.0
	UiKit.hline(self, NAMES, size.x, by - 10.0); _said(id, Rect2(x, TOP + 124, w, by - 18.0 - TOP - 124))
func _state(c: Dictionary) -> String:
	if c.desk != "": var q := b.w.desk_queue(c.desk); return "%d %s, %d waiting for an answer" % [q.planes, "plane" if q.planes == 1 else "planes", q.waiting]
	return BossBrain.up(b.clerk.doing(c))
## What has been said, like letters: he on the left, you on the right, newest at the bottom
func _said(id: String, r: Rect2) -> void:
	var l: Array = hand._keep("talk" + id, b.clerk.talk.bind(id)); var y := r.end.y; var k := l.size() - 1
	if l.is_empty(): put(r.position.x, r.position.y, r.size.x, 40, "You haven't spoken yet today.", 23, UiKit.FAINT); return
	while k >= 0:
		var q: Dictionary = l[k]; var ws := UiKit.wrap(q.text, r.size.x * 0.80 - 24.0, 23); var w := 0.0; for t: String in ws: w = maxf(w, UiKit.width(t, 23))
		var h := ws.size() * 30.0 + 12.0; y -= h; if y < r.position.y: break
		if q.get("note", false):      # what he did without being told: nobody said it, so it is no letter
			for n in ws.size(): put(r.position.x, y + 6 + n * 30.0, w + 4, 30, ws[n], 23, UiKit.DIM)
			y -= 8.0; k -= 1; continue
		var x := r.end.x - w - 24.0 if q.me else r.position.x; draw_rect(Rect2(x, y, w + 24.0, h), UiKit.UP2 if q.me else UiKit.UP); draw_rect(Rect2(x if not q.me else r.end.x - 4.0, y, 4.0, h), UiKit.ON if q.me else UiKit.CAR)
		for n in ws.size(): put(x + 14, y + 6 + n * 30.0, w + 4, 30, ws[n], 23, UiKit.TEXT if q.me else UiKit.ON)
		put(r.position.x if q.me else r.end.x - 70, y + h - 30, 70, 26, b.clock(q.t), 19, UiKit.FAINT, false, UiKit.LEFT if q.me else UiKit.RIGHT); y -= 8.0; k -= 1

# ------------------------------------------------------------------ the telephones
func _calls(w: Array, d: Dictionary) -> void:
	var y := TOP + 52.0
	for c: Dictionary in w:      # touching it shows the plane they mean on Gates, before one has answered
		var ws := UiKit.wrap(BossBrain.up(c.about) + ".", 560.0, 23); var h := 46.0 + ws.size() * 30.0; var r := Rect2(0, y, size.x, h); var q: Dictionary = b.phones.air.view(c); if not q.is_empty(): touch(r, _on_gates.bind(q))
		draw_rect(r, UiKit.WAIT_BG); draw_rect(Rect2(0, y, 7, h), UiKit.WAIT if UiKit.blink(1.0) else UiKit.WAIT_BG); put(20, y + 4, 560, 38, c.name, 27, UiKit.ON, true); for n in ws.size(): put(20, y + 40 + n * 30.0, 564, 30, ws[n], 23, UiKit.TEXT)
		button(Rect2(size.x - 190, y + h * 0.5 - 26, 174, 52), "Answer", func() -> void: hand.pick_up(c.id), {"tint": UiKit.WAIT}); y += h + 6.0
	if not d.is_empty():
		put(20, y, 760, 38, _caller(d), 27, UiKit.ON, true); y += 42.0; for t in UiKit.wrap("“%s”" % d.text, size.x - 44, 27): put(20, y, size.x - 40, 36, t, 27); y += 36.0
		y += 8.0; var q: Dictionary = b.phones.air.view(d); var n := 0; var l: Array = d.options
		if not q.is_empty():      # about a plane: how it stands with it, the same words as on Gates
			var ws := lay(q.is, size.x - 40.0, 62.0, 22); if ws.is_empty(): ws = [22, [q.is]]
			for t: String in ws[1]: put(20, y, size.x - 40, 30, t, ws[0], UiKit.DIM); y += 29.0
			if q.ref.want == "gate" and hand.plane == q.plane.key and hand.stand != "" and b.phones.air.does(q.ref, hand.stand).ok: var s: String = hand.stand; n = 1; y += 8.0; button(Rect2(20, y, size.x - 40, 58), "Give them %s" % BossAirlines.spot(s), func() -> void: if hand.give("call%d%s" % [d.id, s], func(sure: bool) -> Dictionary: return b.phones.air.give(d, s, sure), "%s for %s." % [BossBrain.up(BossAirlines.spot(s)), q.plane.callsign]): hand.chosen.emit("phone"), {"key": "call%d%s" % [d.id, s], "n": 1, "tint": UiKit.WAIT}); y += 58.0
			elif q.ref.want == "gate": put(20, y, size.x - 40, 30, "Every place it could go to is on the Gates screen now.", 22, UiKit.DIM); y += 30.0
		y += 8.0; var cols := 1 if l.size() <= 5 else 2; var bw := (size.x - 32.0) / cols; var bh := minf(66.0, (size.y - y - 4.0) / ceilf(l.size() / float(cols)))
		for k in l.size(): var o: Dictionary = l[k]; button(Rect2(20 + (k % cols) * bw, y + int(k / float(cols)) * bh, bw - 8.0, bh - 8.0), str(o.label), func() -> void: hand.answer(d, o.id), {"sub": str(o.note), "n": k + 1 + n, "dead": not o.get("ok", true)})
		return
	UiKit.headline(self, y, size.x, "Numbers", "touch one to call", "", UiKit.DIM, 1.1); y += UiKit.BAY_H * 1.1 + 8.0; var l: Array = []
	for p: Dictionary in b.phones.book(): for c: Dictionary in p.can: if c.ok: l.append([p.id, c.id, p.name, c.label])
	var rank := ["center", "airline", "press", "ambulance", "police", "firm", "buses", "town_fire", "tanker"]; l.sort_custom(func(p: Array, q: Array) -> bool: var a: int = rank.find(p[0]); var c: int = rank.find(q[0]); return (a if a >= 0 else 99) < (c if c >= 0 else 99) if a != c else str(p[1]) < str(q[1]))
	var log_: Array = b.phones.log.slice(-3); var bw := (size.x - 48.0) * 0.5; var most := int((size.y - y - log_.size() * 34.0 - 14.0) / 66.0) * 2
	for n in mini(most, l.size()): var q: Array = l[n]; button(Rect2(20 + (n % 2) * (bw + 8.0), y + int(n / 2.0) * 66.0, bw, 58), q[2], func() -> void: hand.dial(q[0], q[1]), {"sub": q[3], "key": "dial" + q[0] + q[1]})
	y = size.y - log_.size() * 34.0 - 6.0; for q: Dictionary in log_: put(20, y, 76, 32, b.clock(q.t), 21, UiKit.FAINT); fit(100, y, size.x - 116, 32, str(q.line) if q.get("line", "") != "" else "%s %s" % [q.name, {"answered": "called", "missed": "gave up", "made": "was called"}.get(q.how, q.how)], 22, UiKit.DIM if q.how != "missed" else UiKit.ARR); y += 34.0

func _on_gates(q: Dictionary) -> void: hand.gates_page = q.page; hand.take("plane", q.plane.key)

# ------------------------------------------------------------------ a whole team
func _team() -> void:
	var y := TOP + 52.0
	for c: Dictionary in b.desk.channels():
		var on: bool = c.id == hand.channel; button(Rect2(20, y, 230, 52), c.name, func() -> void: hand.channel = c.id; hand.chosen.emit("phone"), {"on": on, "left": true, "sz": 23}); y += 60.0
		if not on: continue
		var yy := TOP + 52.0; for s: Dictionary in c.says: button(Rect2(274, yy, size.x - 294, 58), s.label, func() -> void: hand.say_to(c.id, s.id), {"left": true}); yy += 68.0
