extends BossPanel
## People: where everybody is, what he does and until when, who is tired. Pages: now, the four desks, and what somebody may settle without asking. Below: the one you have chosen.

const FOOT := 148.0

func turn(way: int) -> bool:
	var l: Array = b.staff.p.keys() if b != null else []; if not l.is_empty(): hand.take("person", l[posmod(l.find(hand.person) + way, l.size())]); return true
	return false
func paint() -> void:
	if asleep("People", "Sit down, and your people report."): return
	var l: Array = b.staff.list(); var worn: Array = l.filter(func(c: Dictionary) -> bool: return c.tired >= 72.0 and c.state != "break"); var fact := "%d here, %d free" % [l.filter(func(c: Dictionary) -> bool: return c.state != "away").size(), l.filter(func(c: Dictionary) -> bool: return not b.staff.busy(c.id) and c.state == "free").size()]
	if not worn.is_empty(): fact = "%s is worn out" % worn[0].short if worn.size() == 1 else "%d are worn out" % worn.size()
	top("People", fact, UiKit.WAIT if not worn.is_empty() else UiKit.DIM); tabs(6, TOP, [["now", "Everybody"], ["shifts", "The desks"], ["trust", "On their own"]], hand.people_page, func(v: String) -> void: hand.people_page = v; hand.chosen.emit("people")); UiKit.hline(self, 0, size.x, TOP + 42)
	match hand.people_page:
		"trust": _alone()
		"shifts": _shifts()
		_: _now(l)
	_foot(hand.card())
func _now(l: Array) -> void:
	var y := TOP + 43.0; var h := (size.y - FOOT - y) / maxf(16.0, l.size()); for c: Dictionary in l: _line(c, Rect2(0, y, size.x, h), c.id == hand.person); y += h
func _line(c: Dictionary, r: Rect2, on: bool) -> void:
	var hot := touch(r, func() -> void: hand.take("person", c.id)); if on or hot: draw_rect(r, UiKit.UP2 if on else UiKit.UP)
	var i: Dictionary = b.incidents.get_one(c.incident); var idle: bool = not b.staff.busy(c.id) and c.state == "free"; var doing := _doing(c, i); var end := size.x - 14.0; var asks: bool = b.talk.waiting.has(c.id)
	fit(18, r.position.y, 136, r.size.y, c.short, 23, UiKit.ON, true)
	if c.desk != "": UiKit.bar(self, Rect2(size.x - 104, r.get_center().y - 4, 90, 8), c.load, UiKit.WAIT if c.load > 0.85 else (UiKit.ARR if c.load > 0.6 else UiKit.DEP)); end = size.x - 114.0
	elif idle: put(size.x - 104, r.position.y, 90, r.size.y, "free", 21, UiKit.GO, false, UiKit.RIGHT); end = size.x - 80.0
	elif c.state == "break" and c.left_s > 0.0: put(size.x - 134, r.position.y, 120, r.size.y, "until %s" % b.clock(b.time + c.left_s), 21, UiKit.DIM, false, UiKit.RIGHT); end = size.x - 130.0
	else: var said: Array = b.clerk.says(c.id); if said[0] != "": put(size.x - 134, r.position.y, 120, r.size.y, said[0], 21, UiKit.ARR if said[1] else UiKit.DIM, false, UiKit.RIGHT); end = size.x - 130.0
	if asks: doing = "wants to talk to you"
	fit(158, r.position.y, end - 164, r.size.y, doing, 21, UiKit.WAIT if asks or c.desk != "" and b.staff.p[c.id].ill else UiKit.DIM)
	if c.tired >= 55.0: draw_rect(Rect2(0, r.position.y + 2, 6, r.size.y - 4), UiKit.WAIT if c.tired >= 72.0 else UiKit.ARR)
	if on: draw_rect(r.grow(-1.0), UiKit.ON, false, 2.0)
func _doing(c: Dictionary, i: Dictionary) -> String:
	if c.desk != "": var q := b.w.desk_queue(c.desk); return "is not well" if b.staff.p[c.id].ill else "%s, %d %s%s" % [_desk(c.desk), q.planes, "plane" if q.planes == 1 else "planes", ", %d waiting" % q.waiting if q.waiting > 0 else ""]
	if c.state == "away": return c.note if c.note != "" else "not here"
	if c.state == "break": return "on a break"
	if not i.is_empty(): return "on the way" if c.state == "way" else "works %s" % b.w.spot(i.place)
	return BossBrain.low(str(c.place_name)) if c.doing == "" else c.doing
static func _desk(d: String) -> String: return {"TWR": "Tower", "GND": "Ground", "DEL": "Delivery", "APP": "Approach"}.get(d, d)

# ------------------------------------------------------------------ desks and breaks
func _shifts() -> void:
	var y := TOP + 43.0; var h := (size.y - FOOT - y) / 4.0
	for d: Dictionary in b.staff.desks():
		var r := Rect2(0, y, size.x, h); var x: Dictionary = b.staff.person(d.who) if b.staff.p.has(d.who) else {}; var hot: bool = not x.is_empty() and touch(r, func() -> void: hand.take("person", d.who)); if hot or d.who == hand.person and d.who != "": draw_rect(r, UiKit.UP2 if not hot else UiKit.UP)
		UiKit.hline(self, 0, size.x, r.end.y); put(18, y + 6, 200, 36, _desk(d.pos), 26, UiKit.ON, true); put(18, y + 42, 220, 32, ("You" if d.boss else name_of(d.who)) if d.who != "" else "Nobody", 24, UiKit.WAIT if d.who == "" else UiKit.TEXT)
		if d.helper != "": put(18, y + 72, 240, 30, "with %s" % name_of(d.helper), 21, UiKit.DIM)
		put(250, y + 6, size.x - 264, 34, "%d planes, %d waiting" % [d.planes, d.waiting], 23, {"bad": UiKit.WAIT, "watch": UiKit.ARR}.get(d.state, UiKit.TEXT)); var rule: String = b.talk.rule(d.pos); if rule != "": put(250, y + 66, size.x - 264, 30, "You said: " + rule, 21, UiKit.ARR)
		if not x.is_empty(): fit(250, y + 38, size.x - 264, 30, "%s, sitting there for %d min" % [x.tired_word, int(minf(x.since_min, 599.0))], 21, UiKit.WAIT if x.tired >= 72.0 else UiKit.DIM)
		y += h

# ------------------------------------------------------------------ what they settle without asking
func _alone() -> void:
	var y := TOP + 50.0; var c: Dictionary = hand.card(); var l: Array = b.trust.rights(c.id) if not c.is_empty() else []; put(18, y, size.x - 30, 34, "What %s may settle without asking you" % c.get("short", "somebody"), 24, UiKit.TEXT, true); y += 44.0
	if l.is_empty(): put(18, y, size.x - 30, 34, "Nothing. A desk is enough to decide." if c.get("desk", "") != "" else "Nothing.", 23, UiKit.DIM)
	for q: Dictionary in l:
		var ws := UiKit.wrap(q.text, size.x - 190.0, 23); var h := maxf(58.0, ws.size() * 30.0 + 38.0); for k in ws.size(): put(18, y + k * 30.0, size.x - 180, 30, ws[k], 23, UiKit.ON if q.on else UiKit.TEXT)
		fit(18, y + ws.size() * 30.0, size.x - 190, 28, "%d times%s" % [q.used, ", %d wrong" % q.mistakes if q.mistakes > 0 else ""] if q.used > 0 else "Not yet", 20, UiKit.FAINT); button(Rect2(size.x - 156, y + 2, 142, 44), "Asks you" if not q.on else "Decides alone", func() -> void: hand.trust_one(q.id), {"on": q.on, "sz": 21}); y += h

# ------------------------------------------------------------------ the chosen one
func _foot(c: Dictionary) -> void:
	var y := size.y - FOOT; draw_rect(Rect2(0, y, size.x, FOOT), UiKit.UP); UiKit.hline(self, 0, size.x, y); if c.is_empty(): return
	var i := hand.incident(); fit(18, y + 6, size.x - 30, 38, "%s, %s" % [c.name, _job(c)], 26, UiKit.ON, true); fit(18, y + 42, size.x - 30, 32, "%s. %s" % [BossBrain.up(_doing(c, b.incidents.get_one(c.incident))), BossBrain.up(c.tired_word)], 22, UiKit.WAIT if c.tired >= 72.0 else UiKit.DIM)
	var desk: String = BossTakeover.who_has(c.id); var can: bool = not i.is_empty() and b.staff.who_can(i.id).any(func(q: Dictionary) -> bool: return q.id == c.id); var w := (size.x - 36.0 - 24.0) / 4.0
	var l := [["Talk", func() -> void: hand.talk_to(c.id), false, ""], ["Send there", hand._send_person, not can, "person" + c.id], ["Take over" if not desk in b.holding else "Give back", hand._take_over.bind(false), desk == "", "take" + desk], ["Come back" if c.state == "break" else "Break", hand._break_person, false, "break" + c.id]]
	for k in 4: button(Rect2(18 + k * (w + 8.0), y + 84, w, 52), l[k][0], l[k][1], {"dead": l[k][2], "key": l[k][3], "sz": 23})
func _job(c: Dictionary) -> String:
	if c.desk != "": return _desk(c.desk)
	return {"controller": "controller", "technician": "technician", "airfield": "airfield car", "electrician": "electrician", "security": "guard", "fire": "fire chief", "ramp": "ramp", "snow": "snow team", "liaison": "your assistant"}.get(c.role, c.role)
