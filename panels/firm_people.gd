extends FirmPanel
## Office on floor 7: who works for him. Left the boss table and the four desks with everybody who could sit there, right those who look for work and those who work here.

var side := "free"
func _title() -> String: return "Your people"
func setup(ctx := {}) -> void: side = str(ctx.get("side", side))
const DESKS := {"TWR": "Tower", "APP": "Approach", "GND": "Ground", "DEL": "Delivery"}

func page() -> void:
	var s: Dictionary = co.s; top("Your people", "%d of %d hired, %s a day" % [s.staff.size(), co.people.max_people(), m(co.people.wages() + Manager.wage(co))]); _table(); var y := 378.0
	for d: String in ["TWR", "APP", "GND", "DEL"]: _desk(d, y); y += 168.0
	var x := 1010.0; var w := size.x - x - EDGE; tabs(x, 84, [["free", "Looking for work"], ["mine", "Working for you"]], side, func(v: String) -> void: side = v, 44, 27); UiKit.hline(self, x, x + w, 130, UiKit.LINE2)
	if side == "mine": _mine(x, 142, w)
	else: _free(x, 142, w)

## The boss table: he himself, or a manager with a limit
func _table() -> void:
	var x := EDGE; var w := 940.0; var y := 84.0; var now := str(co.s.manager.who); var i := Manager.of(co); var here := Firm.it.chief.on; put(x, y, 260, 44, "Boss table", 30, UiKit.TEXT, true)
	fit(x + 250, y, w - 250, 44, "You do it yourself. Problems ring you at the desk where you sit." if i.is_empty() else "%s, %s a day. %s" % [i.name, m(Manager.wage(co)), "Has the table now." if here else "Takes over when you leave it."], C, UiKit.DIM, false, UiKit.RIGHT); y += 54
	var l := [["", "Nobody", "%s" % ("only you" if now == "" else "you again")]]; for k: String in Manager.WHO: l.append([k, Manager.WHO[k].name, "%s a day" % m(co.ledger.price(Manager.WHO[k].wage)) if k == now else "%s, then %s a day" % [m(co.ledger.price(Manager.WHO[k].hire)), m(co.ledger.price(Manager.WHO[k].wage))]])
	var bw := (w - 30.0) / 4.0
	for n in 4:
		var q: Array = l[n]; var r := Rect2(x + n * (bw + 10), y, bw, 84); var on: bool = now == q[0]
		if on: button(r, q[1], func() -> void: pass, {"on": true, "sub": q[2], "sz": 25})
		elif q[0] == "": twice(r, q[1], "Let %s go" % i.short, func() -> void: answer(Manager.dismiss(co)), {"sub": q[2], "sz": 25})
		else: twice(r, q[1], "Hire, %s" % m(co.ledger.price(Manager.WHO[q[0]].hire)), func() -> void: answer(Manager.hire(co, q[0])), {"sub": q[2], "sz": 25, "dead": co.s.cash < co.ledger.price(Manager.WHO[q[0]].hire)})
	y += 96
	if i.is_empty(): fit(x, y, w, 72, "A manager sees to everything at the boss table while you control planes, and rings you only for what costs more than your limit.", C, UiKit.DIM); return
	put(x, y, 250, 56, "Decides alone up to", 25, UiKit.DIM); var lw := (w - 250.0 - 40.0) / 5.0
	for n in Manager.LIMITS.size(): var v: int = Manager.LIMITS[n]; button(Rect2(x + 250 + n * (lw + 10), y + 2, lw, 52), m(v) if v > 0 else "Nothing", func() -> void: answer(Manager.limit(co, v)), {"on": int(co.s.manager.limit) == v, "sz": 23})

func _desk(d: String, y: float) -> void:
	var x := EDGE; var w := 940.0; var p: Dictionary = co.people.find(int(co.s.roster.get(d, 0))); var now := Firm.it.crew.who(d); UiKit.hline(self, x, x + w, y - 12, UiKit.LINE2); put(x, y, 250, 42, DESKS[d], 30, UiKit.TEXT, true)
	var t := "You sit there now" if now == "boss" else "Bay Center, %s for each plane" % m(Places.REGION_PLANE); var col := UiKit.ON if now == "boss" else UiKit.WAIT
	if not p.is_empty() and now != "boss": var c: Dictionary = co.people.card(p); t = "%s, %s, %s" % [p.name, c.tired_word, c.morale_word]; col = UiKit.WAIT if p.tired > 70.0 or p.morale < 35.0 else UiKit.TEXT; if now == "center": t += ", on a break or on the way"
	fit(x + 200, y, w - 200, 42, t, 26, col, false, UiKit.RIGHT); var can: Array = co.s.staff.filter(func(q: Dictionary) -> bool: return co.people.rated(q, d)); y += 54
	if can.is_empty(): fit(x, y, w, 64, "Nobody of yours can work this desk yet. Hire somebody, or send one of your people on a course." if co.s.staff.size() > 0 else "Nobody works for you yet. Bay Center does it from far away, more slowly.", C, UiKit.DIM); return
	var bw := minf((w - 10.0 * (can.size() - 1)) / can.size(), 228.0)
	for i in can.size():
		var q: Dictionary = can[i]; var at := ""; for o: String in co.s.roster: if int(co.s.roster[o]) == int(q.id) and o != d: at = DESKS[o]
		button(Rect2(x + i * (bw + 10), y, bw, 78), str(q.name).get_slice(" ", 0), func() -> void: answer(co.people.assign(d, int(q.id))), {"on": not p.is_empty() and p.id == q.id, "sub": "%d%%%s" % [roundi(q.skills[d]), ", now %s" % at if at != "" else ""], "sz": 25, "dead": not co.people.available(q)})

func _skills(x: float, y: float, p: Dictionary) -> void:
	for d: String in ["TWR", "APP", "GND", "DEL"]: var ok: bool = d in p.ratings; put(x, y, 150, 30, "%s %s" % [DESKS[d], str(roundi(p.skills[d])) if ok else "no"], 22, UiKit.TEXT if ok else UiKit.FAINT); UiKit.bar(self, Rect2(x, y + 32, 140, 6), float(p.skills[d]) / 100.0 if ok else 0.0, UiKit.ON); x += 158.0

func _free(x: float, y: float, w: float) -> void:
	var l: Array = co.people.applicants(); var full: bool = co.s.staff.size() >= co.people.max_people()
	if l.is_empty(): fit(x, y + 10, w, 80, "Nobody looks for work here now. Who has left comes back after a while.", M, UiKit.DIM); return
	for c: Dictionary in l:
		var who: String = co.s.pool.filter(func(p: Dictionary) -> bool: return p.id == c.id)[0].get("who", ""); put(x, y, w, 38, c.name, 28, UiKit.ON, true); put(x, y, w - 236, 38, "%s a day" % m(c.wage), 25, UiKit.TEXT, false, UiKit.RIGHT)
		fit(x, y + 38, w - 236, 34, FirmStaff.ABOUT.get(who, c.level), C, UiKit.DIM); _skills(x, y + 76, c)
		twice(Rect2(x + w - 216, y + 4, 216, 78), "Hire", "Yes, %s" % m(c.hire_cost), func() -> void: answer(co.people.hire(c.id)), {"sub": "%s once" % m(c.hire_cost), "sz": 26, "dead": full, "tint": UiKit.GO}); y += 128; UiKit.hline(self, x, x + w, y); y += 10

func _mine(x: float, y: float, w: float) -> void:
	var l: Array = co.people.list(); if l.is_empty(): fit(x, y + 10, w, 80, "Nobody works for you yet. Look who is looking for work.", M, UiKit.DIM); return
	for c: Dictionary in l:
		var p: Dictionary = co.people.find(c.id); var t := "%s, %s" % [c.tired_word, c.morale_word]; if not c.training.is_empty(): t = "On a course for %s, back in %d day%s" % [DESKS[c.training.desk], c.training.days_left, "" if c.training.days_left == 1 else "s"]
		if c.leaving_day > 0: t = "Leaves in %d days" % maxi(1, c.leaving_day - co.s.day)
		put(x, y, w, 38, c.name, 28, UiKit.ON, true); put(x, y, w, 38, "%s a day" % m(c.wage), 25, UiKit.TEXT, false, UiKit.RIGHT); fit(x, y + 36, w, 34, "%s, %s" % [c.level, t], C, UiKit.BAD if c.leaving_day > 0 else (UiKit.WAIT if c.morale < 35 or c.tired > 70 else UiKit.DIM)); _skills(x, y + 72, c); var by := y + 64; var bx := x + w - 216
		if not c.wish.is_empty():
			var raise: bool = c.wish.kind == "raise"; button(Rect2(bx - 226, by, 216, 52), "Pay %d%% more" % c.wish.percent if raise else "Give a free day", func() -> void: answer(co.people.answer_wish(c.id, true)), {"sz": 22, "tint": UiKit.WAIT}); button(Rect2(bx, by, 216, 52), "No", func() -> void: answer(co.people.answer_wish(c.id, false)), {"sz": 22})
		else:
			var tr: Array = co.people.train_options(p).filter(func(o: Dictionary) -> bool: return not o.rated); if tr.is_empty(): tr = co.people.train_options(p)
			tr.sort_custom(func(a: Dictionary, b_: Dictionary) -> bool: return a.skill > b_.skill); var o: Dictionary = tr[0]
			if c.promote == "": button(Rect2(x + w - 216, by, 216, 60), "Promote", func() -> void: answer(co.people.promote(c.id)), {"sz": 22, "sub": "earns more", "tint": UiKit.GO})
			else: twice(Rect2(x + w - 216, by, 216, 60), "Course, %s" % DESKS[o.desk], "Yes, %s" % m(o.price), func() -> void: answer(co.people.train(c.id, o.desk)), {"sz": 22, "sub": "%s, %d day%s" % [m(o.price), o.days, "" if o.days == 1 else "s"], "dead": not c.training.is_empty() or co.s.cash < o.price})
		y += 128; UiKit.hline(self, x, x + w, y); y += 10
	if y < size.y - 90.0: var c0: Dictionary = l[-1]; twice(Rect2(x + w - 330, size.y - 84, 330, 56), "Let %s go" % str(c0.name).get_slice(" ", 0), "Yes, two days' pay", func() -> void: answer(co.people.dismiss(c0.id)), {"sz": 22})
