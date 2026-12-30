extends BossPanel
## Incidents: every open one, what gets worse first on top; below it the chosen one: what is being done and until when, what has happened, what comes if it waits, and what
## the six numbered keys on the desk would order now. Questions of people stand in the same list.

const LIST_Y := 60.0
var SPLIT := 372.0                       ## the lower half starts here, and lower when more than eight are open
const MID := 822.0
const ROW := 34.8                        ## the smallest line that can be read from the chair: ten fit
var _from := 0                           ## first line shown when there are more than fit

func paint() -> void:
	if asleep("Incidents", "Sit down, and the airport reports to you."): return
	var l: Array = b.incidents.open(); var q: Array = b.decisions; var c := b.incidents.counts(); var fact := "Nothing is open"; var col := UiKit.DIM
	if not l.is_empty():
		var alone: int = l.filter(func(i: Dictionary) -> bool: return i.owner == "" and i.level in ["worse", "danger"]).size(); fact = "%d open" % l.size()
		if c.danger > 0: fact += ", people in danger"; col = UiKit.BAD
		elif alone > 0: fact += ", %s with nobody on it" % number(alone); col = UiKit.WAIT
		else: fact += ", somebody is on every one of them"
	top("Incidents", fact, col); SPLIT = clampf(LIST_Y + (l.size() + q.size()) * ROW, 372.0, 408.0)
	_list(l, q); UiKit.hline(self, 0, size.x, SPLIT); UiKit.vline(self, MID, SPLIT, size.y)
	var d := hand.question(); var x := hand.other()
	if not x.is_empty(): _head("", x.title, "on the air" if x.what == "say" else "off the hook", UiKit.WAIT); put(PAD, SPLIT + 52, MID - 40, 36, "The keys 1 to 6 now %s. %s" % (["say it", "Press the lit key again to end it."] if x.what == "say" else ["call them", "Put the phone down to end it."]), 26, UiKit.DIM)
	elif not d.is_empty(): _question(d)
	elif not hand.incident().is_empty(): _story(hand.incident())
	else: _quiet()
	if not hand.orders().is_empty(): _orders(hand.orders())

func _list(l: Array, q: Array) -> void:
	var all: Array = l.map(func(i: Dictionary) -> Array: return [i, false]) + q.map(func(d: Dictionary) -> Array: return [d, true]); var room := SPLIT - LIST_Y; var n := all.size()
	if n == 0:
		var done: Array = b.incidents.last_closed(6); var y := LIST_Y + 8.0
		if done.is_empty(): put(PAD, y, size.x, 50, "It is quiet. Look at the machines while it is.", S, UiKit.DIM)
		for i: Dictionary in done: _done_line(i, y); y += 50.0
		return
	var h := clampf(room / n, ROW, 52.0); var fit := int(room / h + 0.01); var at := -1; var chosen := hand.incident(); var ask := hand.question()
	for k in n: if (all[k][1] and not ask.is_empty() and all[k][0].id == ask.id) or (not all[k][1] and ask.is_empty() and all[k][0].id == chosen.get("id", 0)): at = k
	if at >= 0: _from = clampi(_from, at - fit + 1, at)
	_from = clampi(_from, 0, maxi(0, n - fit)); var sz := 30 if h >= 44.0 else (28 if h >= 38.0 else 26)
	for k in range(_from, mini(n, _from + fit)):
		var r := Rect2(0, LIST_Y + (k - _from) * h, size.x, h)
		if all[k][1]: _ask_line(all[k][0], r, sz, k == at)
		else: _line(all[k][0], r, sz, k == at)
	if n > fit: var more := n - fit - _from; put(size.x - 520, 0, 360, TOP, ("%s more below" % number(more).capitalize()) if more > 0 else "%s more above" % number(_from).capitalize(), C, UiKit.WAIT, false, UiKit.RIGHT)

const X := [62.0, 560.0, 830.0, 1212.0]
func _frame(r: Rect2, on: bool, hot: bool) -> void:
	if on or hot: draw_rect(r, UiKit.UP2 if on else UiKit.UP)
	UiKit.hline(self, 0, size.x, r.end.y)
	if on: draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)
func _line(i: Dictionary, r: Rect2, sz: int, on: bool) -> void:
	_frame(r, on, touch(r, func() -> void: hand.take("incident", i.id))); square(Vector2(34, r.get_center().y), i, r.size.y - (12.0 if r.size.y > 38.0 else 7.0))
	var a := 1.0 if i.level != "after" else 0.55; var known: String = str(i.known[0]) if not i.known.is_empty() else BossBrain.up(str(i.stage_word))
	fit(X[0], r.position.y, X[1] - X[0] - 16, r.size.y, i.title, sz, UiKit.fade(UiKit.ON, a), true); fit(X[1], r.position.y, X[2] - X[1] - 16, r.size.y, i.where, sz - 3, UiKit.fade(UiKit.DIM, a))
	fit(X[2], r.position.y, X[3] - X[2] - 16, r.size.y, known.trim_suffix("."), sz - 2, UiKit.fade(UiKit.TEXT, a)); fit(X[3], r.position.y, size.x - X[3] - 14, r.size.y, i.status, sz - 2, UiKit.fade({"danger": UiKit.BAD, "worse": UiKit.WAIT}.get(i.level, UiKit.DIM) if i.waits in ["you", "person"] or i.owner == "" else UiKit.TEXT, a))
func _ask_line(d: Dictionary, r: Rect2, sz: int, on: bool) -> void:
	_frame(r, on, touch(r, func() -> void: hand.take("question", d.id))); var c := Vector2(34, r.get_center().y); var h := r.size.y - 12.0
	draw_rect(Rect2(c - Vector2(h, h) * 0.5, Vector2(h, h)), UiKit.ARR, false, 2.0); UiKit.label(self, Rect2(c - Vector2(h, h) * 0.5, Vector2(h, h)), "?", int(h * 0.78), UiKit.ARR, UiKit.CENTER, true)
	put(X[0], r.position.y, X[2] - X[0] - 16, r.size.y, d.title, sz, UiKit.ON, true); put(X[2], r.position.y, X[3] - X[2] - 16, r.size.y, name_of(d.who) if b.staff.p.has(d.who) else "On the phone", sz - 2, UiKit.DIM); put(X[3], r.position.y, size.x - X[3] - 14, r.size.y, "Asks you", sz - 2, UiKit.ARR)
func _done_line(i: Dictionary, y: float) -> void:
	UiKit.hline(self, 0, size.x, y + 50); draw_rect(Rect2(28, y + 19, 12, 12), {"good": UiKit.GO, "slow": UiKit.ARR, "bad": UiKit.WAIT}.get(i.get("ending", ""), UiKit.FAINT))
	put(X[0], y, X[1] - X[0] - 16, 50, i.title, 28, UiKit.DIM, true); put(X[1], y, size.x - X[1] - 14, 50, i.outcome, 27, UiKit.DIM)

# ------------------------------------------------------------------ the chosen one
func _head(n: String, title: String, side: String, col := UiKit.DIM) -> float:
	var sw := UiKit.width(side, C); fit(PAD, SPLIT + 6, MID - sw - 50, 40, (n + "  " if n != "" else "") + title, 29, UiKit.ON, true); put(MID - sw - 16, SPLIT + 6, sw + 2, 40, side, C, col); return SPLIT + 48.0
func _story(i: Dictionary) -> void:
	var y := _head(str(i.n), i.title, BossBrain.up(str(i.stage_word)) + {"worse": ", gets worse", "better": ", gets better"}.get(i.trend, ""), inc_col(i) if i.level != "held" else UiKit.DIM); var h := 33.0; var bottom := size.y - 40.0; var w := MID - PAD * 2.0
	put(PAD, y - 4, w, 32, "%s%s" % [i.where, ", since %s" % b.clock(i.t0)], 25, UiKit.DIM); y += 30.0
	for t: Dictionary in i.tasks:
		if t.state == "stopped" or t.state == "done" or y > bottom - h * 2.0: continue
		var who := name_of(t.who); var end := ("until about " + b.clock(b.time + t.left_s)) if t.left_s > 0.0 else ""
		var words: String = {"waits": "cannot start yet", "going": "is on the way", "working": _lower(t.text)}.get(t.state, _lower(t.text)); put(PAD, y, w, h, "%s %s%s" % [who, words if t.state != "working" else "works: " + words, ", " + end if end != "" else ""], 26, UiKit.ON); y += h
	for s: Dictionary in i.services:
		if y > bottom - h * 2.0 or s.state == "leaving": continue
		put(PAD, y, w, h, "%s: %s%s" % [s.name, {"called": "called", "coming": "on the way", "there": "is there", "working": "works"}.get(s.state, s.state), ", here about " + b.clock(b.time + s.left_s) if s.state in ["called", "coming"] else ""], 26, UiKit.ON); y += h
	var p: Dictionary = i.proposal
	if not p.is_empty() and y < bottom - h: put(PAD, y, w, h, cut("%s: “%s”" % [name_of(p.who), p.text], w, 26), 26, UiKit.WAIT); y += h
	# what has happened, newest last, as much as there is room for
	var lines := []; var k: int = i.story.size() - 1; var room := int((bottom - y) / h)
	while k >= 0 and lines.size() < room:
		var s: Dictionary = i.story[k]; var t: String = s.text if s.who == "" else "%s: “%s”" % [name_of(s.who), s.text]; var ws := UiKit.wrap(t, w - 84.0, 25)
		if ws.size() > room - lines.size(): ws = ws.slice(0, room - lines.size())
		for q in range(ws.size() - 1, -1, -1): lines.push_front([s.clock if q == 0 else "", ws[q]])
		k -= 1
	for q in lines: put(PAD, y, 80, h, q[0], C, UiKit.FAINT); put(PAD + 84, y, w - 84, h, q[1], 25, UiKit.DIM); y += h
	if i.next != "": put(PAD, bottom - 2, w, 36, "If it waits: " + _lower(i.next), 25, UiKit.WAIT if i.level in ["worse", "danger"] else UiKit.DIM)
func _question(d: Dictionary) -> void:
	var y := _head("", d.title, "Asks you", UiKit.ARR); var w := MID - PAD * 2.0
	for t in UiKit.wrap("%s: “%s”" % [name_of(d.who), d.text], w, 27).slice(0, 3): put(PAD, y, w, 35, t, 27); y += 35.0
	for f: Array in d.facts.slice(0, 2): put(PAD, y, w, 33, "%s: %s" % [f[0], f[1]], 25, UiKit.DIM); y += 33.0
	put(PAD, size.y - 42, w, 36, "Without you: " + _lower(str(d.get("by_itself", d.options[-1].label if not d.options.is_empty() else ""))), 25, UiKit.DIM)
func _quiet() -> void:
	var y := _head("", "Since you came", ""); var f: Dictionary = b.day.figures(); var c := b.incidents.counts()
	put(PAD, y, MID - 40, 36, "%d incidents, all of them over." % c.today if c.today > 0 else "No incident yet.", 27, UiKit.DIM)
	put(PAD, y + 38, MID - 40, 36, "Safety %d, on time %d, people %d, machines %d of 100." % [f.safety, f.on_time, f.people, f.machines], 27, UiKit.DIM)
	var w: Array = b.systems.worst(3).filter(func(r: Dictionary) -> bool: return r.state != "good")
	put(MID + 18, SPLIT + 6, 600, 40, "Worth a look now", 29, UiKit.ON, true)
	for k in w.size(): put(MID + 18, y + k * 38.0, 780, 36, "%s: %s" % [w[k].name, w[k].text], 27, UiKit.DIM)

# ------------------------------------------------------------------ the six keys
func x_empty() -> bool: return hand.other().is_empty()
func _orders(l: Array) -> void:
	var w := (size.x - MID) * 0.5; var h := (size.y - SPLIT) / 3.0; var best := hand._keep("best", hand._best) as String if hand.question().is_empty() and x_empty() else ""
	for n in l.size():
		var o: Dictionary = l[n]; var r := Rect2(MID + (n % 2) * w, SPLIT + int(n / 2) * h, w, h)
		if n % 2 == 1: UiKit.vline(self, r.position.x, r.position.y, r.end.y)
		if n >= 2: UiKit.hline(self, r.position.x, r.end.x, r.position.y)
		if o.id == "": continue
		if touch(r, func() -> void: hand.press_order(n)): draw_rect(r.grow(-2), UiKit.UP)
		var ok: bool = o.ok; var up := 0.0 if h > 72.0 else -6.0; var key := Rect2(r.position.x + 14, r.position.y + 17 + up, 32, 32); draw_rect(key, UiKit.WAIT if o.id == best and ok else (UiKit.LINE2 if ok else UiKit.LINE), false, 2.0); UiKit.label(self, key, str(n + 1), 23, UiKit.TEXT if ok else UiKit.FAINT, UiKit.CENTER, true)
		fit(r.position.x + 58, r.position.y + 9 + up, w - 70, 40, o.label, 28, UiKit.ON if ok else UiKit.FAINT, true); fit(r.position.x + 58, r.position.y + 44 + up * 1.7, w - 70, 28, o.note if ok else o.why, 23, UiKit.DIM if ok else UiKit.FAINT)

static func _lower(s: String) -> String: return BossBrain.low(s)
