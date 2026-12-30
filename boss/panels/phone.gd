extends BossPanel
## The phone and the microphone: who rings and why, who is on the line and what one can answer; what one could say to the team whose key is lit; and the book of numbers.

func _desk() -> BossDeskTop: return BossDeskTop.it if is_instance_valid(BossDeskTop.it) else null
func paint() -> void:
	if asleep("Phone", "Sit down, and it will ring."): return
	var w: Array = b.phones.waiting(); var ch: String = _desk().channel if _desk() != null else ""; var d: Dictionary = {}; for q in b.decisions: if q.get("via", "") == "phone": d = q
	if ch != "" and w.is_empty(): _speak(ch); return
	var x: Dictionary = hand.other(); if not x.is_empty() and w.is_empty(): _dial(x); return
	top("Phone", "%s rings" % w[0].name if w.size() == 1 else ("%s lines ring" % number(w.size()).capitalize() if w.size() > 1 else ("On the line: " + name_of(d.who) if not d.is_empty() else "Nobody rings")), UiKit.WAIT if not w.is_empty() else UiKit.DIM)
	var y := TOP
	for c: Dictionary in w:
		var r := Rect2(0, y, size.x, 84); var hot := touch(r, func() -> void: hand.pick_up(c.id)); draw_rect(r, UiKit.WAIT_BG if not hot else UiKit.UP2); draw_rect(Rect2(0, y, 7, 84), UiKit.WAIT if UiKit.blink(1.0) else UiKit.WAIT_BG)
		put(20, y + 6, 420, 40, c.name, 30, UiKit.ON, true); put(size.x - 190, y + 6, 172, 40, {"red": "red phone", "outside": "outside line", "inside": "inside line"}[c.line], C, UiKit.WAIT, false, UiKit.RIGHT); fit(20, y + 44, size.x - 36, 34, c.about, 26, UiKit.TEXT); UiKit.hline(self, 0, size.x, r.end.y); y += 84.0
	if not d.is_empty(): y = _talk(d, y)
	_log(y)
func _talk(d: Dictionary, y: float) -> float:
	y += 8.0; put(20, y, 420, 40, name_line(d), 30, UiKit.ON, true); y += 42.0
	for t in UiKit.wrap("“%s”" % d.text, size.x - 40, 27).slice(0, 4): put(20, y, size.x - 36, 36, t, 27); y += 36.0
	y += 6.0
	for k in d.options.size():
		var o: Dictionary = d.options[k]; var two: bool = o.note != ""; var h := 62.0 if two else 46.0; var r := Rect2(0, y, size.x, h); if touch(r, func() -> void: hand.take("question", d.id); hand.press_order(k)): draw_rect(r, UiKit.UP)
		UiKit.hline(self, 0, size.x, y); var key := Rect2(20, y + 8, 30, 30); draw_rect(key, UiKit.LINE2, false, 2.0); UiKit.label(self, key, str(k + 1), 22, UiKit.TEXT, UiKit.CENTER, true); fit(64, y + 4, size.x - 80, 38, o.label, 27, UiKit.ON, true)
		if two: fit(64, y + 36, size.x - 80, 26, o.note, 23, UiKit.DIM)
		y += h
	return y + 4.0
func name_line(d: Dictionary) -> String: return BossPhones.WHO[d.who][0] if BossPhones.WHO.has(d.who) else name_of(d.who)
func _log(y: float) -> void:
	UiKit.headline(self, y, size.x, "Book", "touch a name to call", "", UiKit.DIM, 1.15); y += UiKit.BAY_H * 1.15 + 2.0; var l: Array = []
	for p: Dictionary in b.phones.book(): for c: Dictionary in p.can: if c.ok: l.append([p.id, c.id, p.name, c.label])
	var most := int((size.y - y - 8.0) / 42.0); var log_: Array = b.phones.log.slice(-2) if most > 7 else []; most -= log_.size() + (1 if not log_.is_empty() else 0); var rank := ["center", "airline", "press", "ambulance", "police", "firm", "buses", "town_fire", "tanker"]
	l.sort_custom(func(p: Array, q: Array) -> bool: var a: int = rank.find(p[0]); var c: int = rank.find(q[0]); return (a if a >= 0 else 99) < (c if c >= 0 else 99))
	var before := ""
	for q: Array in l.slice(0, most):
		var r := Rect2(0, y, size.x, 42); if touch(r, func() -> void: hand.dial(q[0], q[1])): draw_rect(r, UiKit.UP)
		if q[0] != before: UiKit.hline(self, 0, size.x, y); fit(20, y, 268, 42, q[2], 24, UiKit.TEXT, true)
		before = q[0]; fit(296, y, size.x - 310, 42, q[3], 23, UiKit.DIM); y += 42.0
	UiKit.hline(self, 0, size.x, y)
	if not log_.is_empty():
		y += 6.0
		for q: Dictionary in log_: put(20, y, 76, 36, b.clock(q.t), 22, UiKit.FAINT); fit(100, y, size.x - 116, 36, "%s %s" % [q.name, {"answered": "called", "missed": "gave up", "made": "was called"}.get(q.how, q.how)], 23, UiKit.FAINT if q.how != "missed" else UiKit.ARR); y += 38.0
## A telephone is off its hook and nobody is on the line: whom one can call with the keys 1 to 6
func _dial(x: Dictionary) -> void:
	top("Phone", x.title, UiKit.WAIT); var y := TOP + 8.0
	for k in x.list.size():
		var o: Dictionary = x.list[k]; var r := Rect2(0, y, size.x, 76); if touch(r, func() -> void: hand.press_order(k)): draw_rect(r, UiKit.UP)
		var key := Rect2(20, y + 20, 34, 34); draw_rect(key, UiKit.WAIT if o.ok else UiKit.LINE2, false, 2.0); UiKit.label(self, key, str(k + 1), 24, UiKit.TEXT, UiKit.CENTER, true); fit(70, y + (4 if o.note != "" or not o.ok else 18), size.x - 86, 40, o.label, 28, UiKit.ON if o.ok else UiKit.FAINT); fit(70, y + 42, size.x - 86, 30, o.note if o.ok else o.why, 23, UiKit.DIM); UiKit.hline(self, 0, size.x, y + 76); y += 76.0
## The microphone is open to a team: what one can say
func _speak(ch: String) -> void:
	for c: Dictionary in b.desk.channels():
		if c.id != ch: continue
		top("Microphone", "to " + BossBrain.low(c.name), UiKit.WAIT); var y := TOP + 8.0
		for k in c.says.size():
			var s: Dictionary = c.says[k]; var r := Rect2(0, y, size.x, 76); if touch(r, func() -> void: hand.say_to(ch, s.id)): draw_rect(r, UiKit.UP)
			var key := Rect2(20, y + 20, 34, 34); draw_rect(key, UiKit.WAIT, false, 2.0); UiKit.label(self, key, str(k + 1), 24, UiKit.TEXT, UiKit.CENTER, true); fit(70, y + 4, size.x - 86, 40, "“%s.”" % s.label, 28, UiKit.ON); fit(70, y + 42, size.x - 86, 30, s.note, 23, UiKit.DIM); UiKit.hline(self, 0, size.x, y + 76); y += 76.0
		var heard: Array = b.events.slice(-1); put(20, size.y - 44, size.x - 40, 36, "Keys 1 to %d say it. The lit key ends it." % c.says.size(), 24, UiKit.DIM); if heard.is_empty(): pass
		return
