extends BossPanel
## Incidents, three pages. Open: what waits for you, what somebody is on, what you have put aside; beside it the one you have touched: what is known and from whom, what was ordered and what came
## of it, what has been said, and one column of what one can do. Over today: what is settled. Log: everything that was reported, ordered and said, by what it was about.
## Nothing here tells you what would be best; ask the people who are there. Times are what somebody has said. The memory behind it: boss/book.gd, boss/clerk.gd

const WIDE := 836.0
const NARROW := 318.0                    ## while a serious emergency has the middle for itself
const MID := 1252.0                      ## from here on: what one can do
const FILTER := 44.0
const HEAD := 88.0
var LIST := WIDE
var _op := {"page": "now", "to": "", "last": "chief"}      ## the page of a serious emergency (boss/ops/page.gd)
var _open := BossTable.new([["", 30], ["What", 0, 23, true], ["Since", 60, 21], ["News", 66, 21], ["Who, and until when", 222, 21]])
var _short := BossTable.new([["", 30], ["", 0, 22, true]])
var _over := BossTable.new([["", 30], ["What", 520, 24, true], ["From, to", 170, 21], ["Who", 220, 22], ["What came of it", 0, 22]])
var _log := BossTable.new([["", 66, 21], ["", 34, 21, true], ["", 190, 22], ["", 0, 22]])
var _all := false                        ## the orders that do not go on the glass

func turn(way: int) -> bool: hand.incidents_page = "open"; hand.step_incident(way); _all = false; queue_redraw(); return true
## The wheel goes through the list; beside a serious emergency and over the orders there is nothing to turn
func wheel(at: Vector2, way: int) -> bool:
	if b == null or hand.incidents_page == "open" and at.x > LIST: return false
	var t: BossTable = {"over": _over, "log": _log}.get(hand.incidents_page, _short if LIST == NARROW else _open); t.from = maxi(0, t.from - way * 2); queue_redraw(); return true
func paint() -> void:
	if asleep("Incidents", "Sit down, and the airport reports to you."): return
	var c: Dictionary = b.incidents.counts(); var words: Array = b.clerk.words(); var fact: String = words[0] + (", " + words[1] if words[1] != "" else "") + (", people in danger" if c.danger > 0 else ""); var past: int = b.clerk.past.size()
	top("Incidents", fact, UiKit.BAD if c.danger > 0 else UiKit.DIM); top_tabs([["open", "Open"], ["over", "Over today %d" % past if past > 0 else "Over today"], ["log", "Log"]], hand.incidents_page, func(p: String) -> void: hand.incidents_page = p; queue_redraw())
	if hand.incidents_page == "over": _past(); return
	if hand.incidents_page == "log": _book(); return
	var d := hand.question(); if not d.is_empty() and d.get("via", "") == "phone": d = {}
	var i := hand.incident(); var big: bool = d.is_empty() and b.ops.of(i) != null; LIST = NARROW if big else WIDE; _list(big); UiKit.vline(self, LIST, TOP, size.y)
	if not d.is_empty(): _question(d)
	elif big: BossOpPage.draw(self, i, LIST, _op)
	elif not i.is_empty(): _one(i)
	else: _quiet()

# ------------------------------------------------------------------ the list
func _list(narrow: bool) -> void:
	var l: Dictionary = b.clerk.lists(); var y := TOP; if narrow: hand.incidents_show = "all"
	if not narrow:
		var n: int = b.incidents.open().size(); draw_rect(Rect2(0, y, LIST, FILTER), UiKit.UP); UiKit.hline(self, 0, LIST, y + FILTER)
		tabs(8.0, y + 2.0, [["all", "All %d" % n], ["mine", "Mine %d" % (l.mine.size() + l.asks.size())], ["quiet", "No news %d" % l.quiet.size()], ["aside", "Put aside %d" % l.aside.size()]], hand.incidents_show, func(v: String) -> void: hand.incidents_show = v; _open.from = 0, FILTER - 4.0, 22); y += FILTER
	var show: Array = hand.incidents(); var asks: Array = l.asks if hand.incidents_show in ["all", "mine"] else []; var rows := []; var now: int = hand.incident().get("id", 0); var q := hand.question()
	for g: Array in [["Needs you", l.mine], ["Somebody is on it", l.held], ["Put aside", l.aside]]:
		var some: Array = (g[1] as Array).filter(func(i: Dictionary) -> bool: return show.has(i)); var first: bool = g[0] == "Needs you"; if some.is_empty() and (not first or asks.is_empty()): continue
		rows.append({"group": g[0], "col": UiKit.WAIT if first else UiKit.DIM})
		if first: for d: Dictionary in asks: rows.append({"cells": ["?", d.title if narrow else [d.title, "%s asks you" % name_of(d.who)], "", "", ""].slice(0, 2 if narrow else 5), "cols": {0: UiKit.WAIT, 1: UiKit.ON}, "on": not q.is_empty() and q.id == d.id, "f": func() -> void: hand.take("question", d.id)})
		for i: Dictionary in some:
			var t: String = b.incidents.called(i); var w: Array = b.clerk.who_until(i); var news: float = b.clerk.news(i)
			rows.append({"mark": i, "cells": ["", t] if narrow else ["", [t, i.where], b.clock(i.t0), "now" if news < 60.0 else b.mins(news), w[0]], "cols": {1: UiKit.DIM if g[0] == "Put aside" else UiKit.ON, 2: UiKit.DIM, 3: UiKit.TEXT if news >= BossClerk.NO_NEWS else UiKit.DIM, 4: UiKit.ARR if w[1] else (UiKit.DIM if first else UiKit.TEXT)}, "on": q.is_empty() and now == i.id, "f": func() -> void: _all = false; hand.take("incident", i.id)})
	var r := Rect2(0, y, LIST, size.y - y); var table := _short if narrow else _open
	if rows.is_empty(): _nothing(y); return
	table.draw(self, r, rows); if table.places.has("Needs you"): point_at((table.places["Needs you"] as Rect2).grow(-3.0), "list")
func _nothing(y: float) -> void:
	if hand.incidents_show != "all": put(PAD, y + 10, LIST - 40, 40, {"mine": "Nothing waits for you.", "quiet": "From all of them somebody has said something in the last ten minutes.", "aside": "You have put nothing aside."}[hand.incidents_show], 24, UiKit.DIM); return
	put(PAD, y + 10, LIST - 40, 40, "Quiet, for now.", M, UiKit.DIM); var l: Array = b.clerk.past.slice(-7); l.reverse(); if l.is_empty(): return
	_over_small.draw(self, Rect2(0, y + 62, LIST, size.y - y - 62), [{"group": "Over today"}] + l.map(func(x: Dictionary) -> Dictionary: return {"cells": ["", [x.title, x.outcome], "%s to %s" % [b.clock(x.t0), b.clock(x.t1)]], "cols": {1: UiKit.TEXT, 2: UiKit.DIM}, "dot": END.get(x.ending, UiKit.FAINT)}))
const END := {"good": UiKit.GO, "slow": UiKit.ARR, "bad": UiKit.WAIT}
var _over_small := BossTable.new([["", 16], ["", 0, 24], ["", 170, 21]])

# ------------------------------------------------------------------ the one that is open
func _head(t: String, sub: String, i := {}) -> float:
	var x := LIST + 22.0; if not i.is_empty(): mark(Vector2(x + 17.0, TOP + 29.0), i, 34.0); x += 48.0
	fit(x, TOP + 6, size.x - x - 18, 46, t, 32, UiKit.ON, true); fit(x, TOP + 50, size.x - x - 18, 32, sub, 22, UiKit.DIM); UiKit.hline(self, LIST, size.x, TOP + HEAD); return TOP + HEAD
func _group(x: float, y: float, w: float, t: String, right := "") -> float:
	draw_rect(Rect2(x, y, w, 32), UiKit.UP); put(x + 20, y, w - 36, 32, t, 20, UiKit.DIM, true); if right != "": put(x + 20, y, w - 36, 32, right, 19, UiKit.FAINT, false, UiKit.RIGHT)
	UiKit.hline(self, x, x + w, y + 32); return y + 32.0
func _one(i: Dictionary) -> void:
	var who: String = "%s sees it through" % b.staff.The(i._handed) if i._handed != "" else ""; var y := _head(b.incidents.called(i), "%s, since %s%s" % [i.where, b.clock(i.t0), ". " + who if who != "" else ""], i); UiKit.vline(self, MID, y, size.y); _orders(i, y)
	var talk := _there(i); var end := size.y - (62.0 if talk != "" else 6.0); var x := LIST + 20.0; var w := MID - x - 16.0
	if talk != "":
		var by := size.y - 54.0; var bx := x; UiKit.hline(self, LIST, MID, end)
		for n in 3: var q: Array = [["sees", "What do you see?", 173], ["long", "How long?", 108], ["faster", "Hurry up", 0]][n]; var bw: float = q[2] if q[2] > 0 else MID - 8.0 - bx; button(Rect2(bx, by, bw, 46), q[1], func() -> void: b.talk.speak(talk, q[0]), {"sz": 20}); bx += bw + 6.0
	var said := _new(i); var room := 0.0 if said.is_empty() else 100.0; var words: Array = b.book.words(BossClerk.key(i)).filter(func(q: Dictionary) -> bool: return q.who != "boss")      # room for the last things that were said, and for the last orders
	y = _asked(i, x, y, w); y = _facts(i, x, y, w, end - room - (0.0 if words.is_empty() else minf(36.0 + words.size() * 46.0, 130.0))); y = _ordered(i, words, x, y, w, end - room); _said(said, x, y, w, end)
## Whoever works on it has a question. Nobody has to answer it
func _asked(i: Dictionary, x: float, y: float, w: float) -> float:
	for q: Dictionary in i.asks.slice(0, 1):
		put(x, y + 6, w, 28, "%s asks" % name_of(q.who), 21, UiKit.WAIT, true); y += 36.0
		for t: String in UiKit.wrap(q.text, w, 24): put(x, y, w + 4, 31, t, 24, UiKit.ON); y += 31.0
		y += 6.0; for o: Array in q.opts: var h := tall(o[1], "", w, 23, 16.0); button(Rect2(x, y, w, h), o[1], func() -> void: b.ops.answer(i, q.id, o[0]); hand.chosen.emit("incident"), {"sz": 23, "left": true}); y += h + 6.0
		y += 4.0
	return y
## Walter says so, and then Ops 1 has seen the same: one line, from whoever is surest. The other one stays in the log
static func once(l: Array) -> Array:
	return l.filter(func(f: Dictionary) -> bool: return f.sure == "wrong" or not l.any(func(q: Dictionary) -> bool: return q.id != f.id and q.text == f.text and q.sure != "wrong" and (q.sure == "confirmed" and f.sure != "confirmed" or q.sure == f.sure and q.id < f.id)))
## Newest first. A square that is full: somebody has seen it, or it is measured. Only an edge: somebody says so. What turned out to be wrong stays, struck through, with who found out
func _facts(i: Dictionary, x: float, y: float, w: float, end: float) -> float:
	var top_ := y; y += 37.0; var l: Array = b.book.facts(BossClerk.key(i)); l.reverse(); var rows := []; var seen := false
	for f: Dictionary in once(l):
		if f.sure == "wrong":
			var by := {}; for q: Dictionary in l: if q.fixes == f.id: by = q
			rows.append([f.text, "wrong, says %s %s" % [b.staff.the(by.who), b.clock(by.t)] if not by.is_empty() else "wrong", 2])
		else: seen = seen or f.sure == "confirmed"; rows.append([f.text, "The pilot, passed on by %s, %s" % [b.staff.the(f.who), b.clock(f.t)] if f.how == "heard" and i._k.src == "plane" else "%s %s, %s" % [b.staff.The(f.who), {"seen": "has seen it" if f.sure == "confirmed" else "sees it from the window", "gauge": "has it on a panel", "heard": "has heard it"}.get(f.how, "says so"), b.clock(f.t)], 1 if f.sure == "confirmed" else 0])
	rows.sort_custom(func(p: Array, q: Array) -> bool: return p[2] != 2 and q[2] == 2 if (p[2] == 2) != (q[2] == 2) else rows.find(p) < rows.find(q)); var g: Array = b.clerk.gauges(i); for q: Array in g: rows.push_front([q[0], q[1], 1])
	if not seen and g.is_empty() and rows.size() > 0 and i.team != "controllers": rows.append(["Nobody has been there yet.", "", 3])
	var n_ := 0; for r: Array in rows:
		var t := str(r[0]).trim_suffix(".") + "."; var ls := UiKit.wrap(t, w - 24.0, 23); var last := UiKit.width(ls[-1], 23) + 12.0; var sw := UiKit.width(r[1], 19); var inline: bool = r[1] == "" or last + sw <= w - 24.0; var h := ls.size() * 29.0 + (0.0 if inline else 25.0) + 5.0; if y + h > end: break
		n_ += 1
		var sq := Rect2(x, y + 9, 12, 12); if r[2] == 1: draw_rect(sq, UiKit.TEXT)
		elif r[2] == 0: UiKit.dash(self, PackedVector2Array([sq.position, Vector2(sq.end.x, sq.position.y), sq.end, Vector2(sq.position.x, sq.end.y), sq.position]), UiKit.TEXT, 2.0, 3.0, 2.0)
		elif r[2] == 2: draw_rect(sq.grow(-1.0), UiKit.FAINT, false, 2.0)
		for n in ls.size():
			put(x + 24, y, w - 20, 29, ls[n], 23, UiKit.FAINT if r[2] == 2 else (UiKit.DIM if r[2] == 3 else UiKit.ON)); if r[2] == 2: draw_line(Vector2(x + 24, y + 16), Vector2(x + 24 + UiKit.width(ls[n], 23), y + 16), UiKit.FAINT, 2.0)
			if n < ls.size() - 1 or not inline: y += 29.0
		if r[1] != "": put(x + 24 + (last if inline else 0.0), y + (1.0 if inline else 0.0), sw + 4.0, 29 if inline else 25, r[1], 19, UiKit.DIM)
		y += (29.0 if inline else 25.0) + 5.0
	_group(LIST, top_, MID - LIST, "What we know", "from whom, when" if n_ == rows.size() else "%d older in the log" % (rows.size() - n_)); return y + 3.0
## What the boss has ordered, or somebody does without an order, and what became of it, newest last. Times are what somebody said; one that has passed says by how much, in sand
func _ordered(i: Dictionary, l: Array, x: float, y: float, w: float, end: float) -> float:
	if l.is_empty(): return y
	var rows := []; var first := {}
	for q: Dictionary in l:
		var k_: String = str(q.who) + str(q.text); if q.state == "back" and l.any(func(z: Dictionary) -> bool: return z.id > q.id and z.who == q.who and z.text == q.text): first.get_or_add(k_, q); continue      # he has given another time: one order, one line
		var was: Dictionary = first.get(k_, {}); var d: Array = b.clerk.due(q); if not was.is_empty() and d[0] != "" and not d[1]: d = [d[0] + ", first said %s" % b.clock(was.due), false]
		var open: bool = q.state in ["open", "late"]; var t: String = str(q.text) if i._ways.any(func(v: Dictionary) -> bool: return v.label == q.text) else b.clerk.name_of(q.who) + ", " + BossBrain.low(str(q.text))
		if b.clerk.on_his_own(i, q) and not l.any(func(z: Dictionary) -> bool: return z.id > q.id and z.who == q.who): t += ", without an order"
		rows.append([b.clock(was.get("t", q.t)), t, d[0] if open else BossBrain.low(str(q.note)), UiKit.ARR if d[1] and open else (UiKit.TEXT if open else UiKit.DIM), open, q.state == "broken"])
	y = _group(LIST, y, MID - LIST, "What we do", "what came of it") + 4.0; var hs := rows.map(func(r: Array) -> float: return _ordered_h(r, w)); var from := 0
	while from < rows.size() - 1 and y + hs.slice(from).reduce(func(a: float, h: float) -> float: return a + h, 0.0) > end: from += 1
	for n in range(from, rows.size()):
		var r: Array = rows[n]; var rw := UiKit.width(r[2], 20); var ls := UiKit.wrap(r[1], w - 64.0, 22); var inline := _inline(r, w)
		put(x, y, 60, 28, r[0], 20, UiKit.FAINT); for q in ls.size(): put(x + 64, y, w - 60, 28, ls[q], 22, UiKit.ON if r[4] else UiKit.TEXT); y += 28.0 if q < ls.size() - 1 or not inline else 0.0
		if r[2] != "": put(x + 64, y, w - 64, 28, r[2], 20, UiKit.WAIT if r[5] else r[3], false, UiKit.RIGHT if inline and rw < w else UiKit.LEFT)
		y += 28.0 + 4.0
	return y + 2.0
func _inline(r: Array, w: float) -> bool: var ls := UiKit.wrap(r[1], w - 64.0, 22); return r[2] == "" or UiKit.width(ls[-1], 22) + 14.0 + UiKit.width(r[2], 20) <= w - 64.0
func _ordered_h(r: Array, w: float) -> float: return UiKit.wrap(r[1], w - 64.0, 22).size() * 28.0 + (0.0 if _inline(r, w) else 28.0) + 4.0
## What has been said, newest last: the story of the incident and what whoever is there has answered. All of it is on the page Log
func _new(i: Dictionary) -> Array: var known: Array = b.book.facts(BossClerk.key(i)); return _talk(i).filter(func(s: Array) -> bool: return not known.any(func(f: Dictionary) -> bool: return f.text == s[2]))      # what stands above as a fact is not said twice
func _said(l: Array, x: float, y: float, w: float, end: float) -> void:
	if l.is_empty() or end - y < 66.0: return
	y = _group(LIST, y, MID - LIST, "Said") + 5.0; var lines := []; var room := int((end - y) / 28.0); var k := l.size() - 1
	while k >= 0 and lines.size() < room:
		var s: Array = l[k]; k -= 1; var ws := UiKit.wrap(s[2] if s[1] == "" else "%s: “%s”" % [name_of(s[1]), s[2]], w - 64.0, 22); if ws.size() > room - lines.size(): break
		for q in range(ws.size() - 1, -1, -1): lines.push_front([b.clock(s[0]) if q == 0 else "", ws[q], s[1] == "boss"])
	for q: Array in lines: put(x, y, 60, 28, q[0], 20, UiKit.FAINT); put(x + 64, y, w - 60, 28, q[1], 22, UiKit.DIM if q[2] else UiKit.TEXT); y += 28.0
## [t, who, words] of an incident, oldest first
func _talk(i: Dictionary) -> Array:
	var o: Array = i.story.map(func(s: Dictionary) -> Array: return [s.t, s.who, b.clerk.words_of(s.text)]); var on := {}; for t: Dictionary in i.tasks: if t.state in ["going", "working"]: on[t.who] = t.t0
	for id: String in on: for q: Dictionary in b.talk.lines(id): if q.t >= on[id] and not o.any(func(s: Array) -> bool: return s[2] == q.text and absf(s[0] - q.t) < 60.0): o.append([q.t, "boss" if q.me else id, q.text])
	var at := {}; for n in o.size(): at[o[n]] = n
	o.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0] if p[0] != q[0] else at[p] < at[q]); return o
## Whom one can ask: somebody of ours who works on it
func _there(i: Dictionary) -> String:
	for t: Dictionary in i.tasks: if t.state in ["working", "going"] and b.staff.p.has(t.who): return t.who
	return ""

# ------------------------------------------------------------------ one column of what one can do
## "3 min away", or what he would have to leave: "on: 27R"
func _busy(o: Dictionary) -> String:
	var s: String = o.note if o.ok else o.why; if not s.begins_with("on: ") or not b.staff.p.has(o.who): return s
	var i := b.incidents.get_one(int(b.staff.p[o.who].task.get("incident", 0))); return s if i.is_empty() else "on: " + b.clerk.place(i)
func _orders(i: Dictionary, y: float) -> void:
	var l: Array = hand.orders(); var w := size.x - MID; var rows := []; var k := func(o: Dictionary) -> String: return hand.order_key(i, o.id)
	for g: Array in [["Send somebody", ["send"]], ["Do something", ["switch", "close", "call", "tell"]]]:
		var some: Array = l.filter(func(o: Dictionary) -> bool: return o.group in g[1]); if some.is_empty(): continue
		rows.append([g[0]]); for o: Dictionary in some: rows.append([b.staff.The(o.who) if o.group == "send" else o.label, _busy(o), func() -> void: hand.order(o.id), {"dead": not o.ok, "key": k.call(o)}])
	rows.append(["This one"]); rows.append(["aside"])
	for o: Dictionary in l: if o.group == "hand": rows.append(["%s, see this one through" % b.staff.name_of(o.who), "", func() -> void: hand.order(o.id), {"key": k.call(o)}])
	var sizes := [[24, 13.0], [22, 9.0], [21, 5.0]]; var sz := 24; var pad := 13.0; var hs := []; var room := size.y - y; var total := func(a: float, h: float) -> float: return a + h
	for q: Array in sizes: sz = q[0]; pad = q[1]; hs = rows.map(func(r: Array) -> float: return 32.0 if r.size() == 1 and r[0] != "aside" else (40.0 if r.size() == 1 else tall(r[0], r[1], w - 10.0, sz, pad))); if hs.reduce(total, 0.0) <= room and rows.all(func(r: Array) -> bool: return r.size() == 1 or UiKit.width(r[0], sz, r[1] != "") <= w - 30.0 or UiKit.width(r[0], 21, r[1] != "") > w - 30.0): break      # the same letters for all of them
	var from := 0; var n := rows.size(); if hs.reduce(total, 0.0) > room + 1.0:
		room -= 40.0; if _all: n = rows.size(); from = n - 1; while from > 0 and hs.slice(from - 1).reduce(total, 0.0) <= room: from -= 1
		else: while n > 1 and hs.slice(0, n).reduce(total, 0.0) > room: n -= 1
		button(Rect2(size.x - 174, size.y - 39, 160, 36), "Back up" if _all else "%d more" % rows.slice(n).filter(func(r: Array) -> bool: return r.size() > 1 or r[0] == "aside").size(), func() -> void: _all = not _all, {"sz": 21})
	var box := Rect2()
	for q in range(from, n):
		var r: Array = rows[q]; var at := Rect2(MID, y, w, hs[q]); y += hs[q]
		if r.size() == 1 and r[0] == "aside": _aside(i, at)
		elif r.size() == 1: _group(MID, at.position.y, w, r[0]); box = at if r[0] == "Send somebody" else box
		else: button(Rect2(MID + 8, at.position.y, w - 8, at.size.y), r[0], r[2], {"sub": r[1], "sz": sz, "left": true, "flat": true}.merged(r[3])); if box.has_area() and q > 0 and (rows[q][3].key as String).contains("send:"): box = box.merge(at)
	if box.has_area(): point_at(box.grow(-2.0), "send")
## It waits until a time he chooses. It comes back by itself then, or when it gets worse
func _aside(i: Dictionary, r: Rect2) -> void:
	if b.clerk.aside.has(i.id): button(Rect2(r.position.x + 8, r.position.y, r.size.x - 8, r.size.y), "Take it up again", func() -> void: b.clerk.take_back(i.id); hand.chosen.emit("incident"), {"sz": 22, "left": true, "flat": true}); return
	var x := r.position.x + 20.0; put(x, r.position.y, 146, r.size.y, "Put aside until", 20, UiKit.TEXT); x += 146.0; var w := (r.end.x - 8.0 - x) / 3.0
	for m: int in [10, 30, 60]:
		var t: float = b.time + m * 60.0; t += fposmod(-_minute(t) * 60.0, 300.0); button(Rect2(x, r.position.y + 2.0, w - 4.0, r.size.y - 4.0), b.clock(t + 1.0), func() -> void: hand.give("aside%d" % i.id, func(_s: bool) -> Dictionary: return b.clerk.put_aside(i.id, t)); hand.chosen.emit("incident"), {"sz": 21}); x += w
	UiKit.hline(self, MID, size.x, r.end.y)
func _minute(t: float) -> float: var c: PackedStringArray = b.clock(t).split(":"); return float(c[1])

func _question(d: Dictionary) -> void:
	var y := _head(d.title, "%s asks you" % name_of(d.who)) + 16.0; var x := LIST + 22.0; var w := size.x - x - 30.0
	for t in UiKit.wrap("“%s”" % d.text, w, 28): put(x, y, w + 4, 38, t, 28); y += 38.0
	y += 8.0; for f: Array in d.facts: for t: String in UiKit.wrap("%s: %s" % [f[0], f[1]], w, 23): put(x, y, w + 4, 31, t, 23, UiKit.DIM); y += 31.0
	y += 16.0; for n in d.options.size():
		var o: Dictionary = d.options[n]; var sub: String = str(o.get("note", "")) if o.get("ok", true) else str(o.get("why", "")); var h := maxf(58.0, tall(o.label, sub, w - 24.0, 24, 14.0)); button(Rect2(x, y, w, h), o.label, func() -> void: hand.answer(d, o.id), {"sub": sub, "dead": not o.get("ok", true), "n": n + 1}); y += h + 8.0
func _quiet() -> void:
	var f: Dictionary = b.day.figures(); var n: int = b.clerk.past.size(); var y := _head("Nothing is open", "No incident yet today" if n == 0 else ("One today, and it is over" if n == 1 else "%d today, all of them over" % n)) + 14.0; var x := LIST + 22.0; var w := size.x - x - 30.0
	for q: Array in [["Safety", f.safety], ["On time", f.on_time], ["Passengers", f.people], ["Machines", f.machines]]: put(x, y, 180, 36, q[0], 24, UiKit.DIM); put(x + 180, y, 200, 36, "%d of 100" % q[1], 24, UiKit.TEXT); y += 36.0
	var l: Array = b.systems.worst(8).filter(func(r: Dictionary) -> bool: return r.state != "good"); if l.is_empty(): return
	y = _group(LIST, y + 14.0, size.x - LIST, "Not in order, and nobody has reported it") + 6.0; for q: Dictionary in l: if y < size.y - 40.0: put(x, y, 330, 36, q.name, 23, UiKit.TEXT); fit(x + 340, y, w - 340, 36, q.text, 23, UiKit.DIM); y += 38.0

# ------------------------------------------------------------------ over today, and the log
func _past() -> void:
	var l: Array = b.clerk.past.duplicate(); l.reverse(); if l.is_empty(): put(PAD, TOP + 12, 900, 40, "Nothing is over yet today.", M, UiKit.DIM); return
	_over.row = 50.0; _over.draw(self, Rect2(0, TOP, size.x, size.y - TOP), l.map(func(x: Dictionary) -> Dictionary: return {"cells": [str(x.n), [x.title, x.where], "%s to %s" % [b.clock(x.t0), b.clock(x.t1)], b.clerk.name_of(x.who), " ".join(PackedStringArray([x.outcome] + x.leaves))], "cols": {0: UiKit.DIM, 1: UiKit.ON, 2: UiKit.DIM, 3: UiKit.TEXT, 4: UiKit.WAIT if x.ending == "bad" else UiKit.TEXT}}))
func _book() -> void:
	var i := hand.incident(); var f := [["all", "All"]]; if not i.is_empty(): f.append(["one", "Only number %d" % i.n])
	elif hand.log_show == "one": hand.log_show = "all"
	draw_rect(Rect2(0, TOP, size.x, FILTER), UiKit.UP); UiKit.hline(self, 0, size.x, TOP + FILTER)
	tabs(8.0, TOP + 2.0, f + [["orders", "Your orders"], ["calls", "Calls"], ["machines", "Machines"], ["runways", "Runways"], ["ramp", "Ramp"], ["people", "People"]], hand.log_show, func(v: String) -> void: hand.log_show = v; _log.from = 0, FILTER - 4.0, 22); var rows := []
	if hand.log_show == "one":
		for s: Array in _talk(i): rows.append([s[0], i.n, s[1], s[2] if s[1] in ["", "boss"] else "“%s”" % s[2], i.id])
		for q: Dictionary in b.book.facts(BossClerk.key(i)): if q.fixes != 0: rows.append([q.t, i.n, q.who, "It is not so: “%s”" % q.was, i.id])
		for q: Dictionary in b.book.words(BossClerk.key(i)): if q.note != "": rows.append([q.t, i.n, q.who, "%s. %s." % [q.text, str(q.note)], i.id])
		var at := {}; for n in rows.size(): at[rows[n]] = n
		rows.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0] if p[0] != q[0] else at[p] < at[q])
	else: for e: Dictionary in b.clerk.log: if hand.log_show == "all" or e.cat == hand.log_show: rows.append([e.t, e.n, e.who, e.text, e.id])
	rows = rows.slice(-150); rows.reverse(); if rows.is_empty(): put(PAD, TOP + FILTER + 12, 900, 40, "Nothing yet.", M, UiKit.DIM); return
	_log.row = 37.0; _log.draw(self, Rect2(0, TOP + FILTER, size.x, size.y - TOP - FILTER), rows.map(func(q: Array) -> Dictionary:
		var o := {"cells": [b.clock(q[0]), str(q[1]) if q[1] > 0 else "", b.clerk.name_of(q[2]) if q[2] != "" else "", q[3]], "cols": {0: UiKit.FAINT, 1: UiKit.DIM, 2: UiKit.DIM, 3: UiKit.TEXT}}; var id: int = q[4]; if hand.log_show != "one" and not b.incidents.get_one(id).is_empty() and b.incidents.get_one(id).state != "closed": o.f = func() -> void: hand.incidents_page = "open"; hand.take("incident", id)
		return o))
