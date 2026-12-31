class_name BossAgreedPage
extends RefCounted
## The page "Agreed" of the Talk screen (boss/panels/phone.gd draws it like the page Channels): every word you have given. By when, with whom, what, and how it stands now: what the airport shows,
## never a verdict. What is open stands on top, the next one first; what is over stays below it, dim. Touching a line marks it and shows the thing on its own screen: the plane on Gates, the machine
## on Systems. Below: how they think of you, and what one can still do. Orange only for what waits for you. The wheel turns the list, E and Q go through it.

const TOP := BossPanel.TOP
const ROW := 62.0
const LOW := 124.0                       ## height of the part below
const OWN := -1                          ## numbers below zero: what you have promised one of your own (boss/minds/minds.gd)

var p: BossPanel
var mark := 0                            ## number of the marked line
var first := 0
var giving := false                      ## the names are out: who gets it?

func _init(panel: BossPanel) -> void: p = panel
var q: BossRequests:
	get: return p.b.phones.requests if p.b != null else null

func rows() -> Array:
	var l: Array = _own() + (q.rows() if q != null else []); var open := l.filter(func(r: Dictionary) -> bool: return not r.over); var over := l.filter(func(r: Dictionary) -> bool: return r.over)
	open.sort_custom(func(a: Dictionary, o: Dictionary) -> bool: return a.by < o.by); over.sort_custom(func(a: Dictionary, o: Dictionary) -> bool: return a.by > o.by); return open + over
## A break in twenty minutes is a word as well
func _own() -> Array:
	var m: BossMinds = p.b.incidents.minds if p.b != null else null; var o := []; if m == null: return o
	for n in m.given.size(): var g: Dictionary = m.given[n]; var x: Dictionary = p.b.staff.p.get(g.who, {}); if not x.is_empty() and g.what == "break": o.append({"id": OWN - n, "by": g.due, "who": x.name, "what": "A break for %s" % x.short, "now": BossBrain.low(p.b.clerk.doing(p.b.staff.person(g.who))) if g.state == "open" else "", "held": "boss", "waits": g.state == "open", "over": g.state != "open", "state": g.state, "party": "own:" + g.who})
	return o
func _take(r: Dictionary) -> void:
	mark = r.id; giving = false; var o := q.one(r.id) if q != null else {}; p.queue_redraw(); if o.is_empty() or r.over: return
	var v := BossPromise.visit(p.b, o.ref); if not v.is_empty(): p.hand.gates_page = {"gate": "terminal", "cargo": "cargo"}.get(Airport.stands.get(v.stand, {}).get("kind", "gate"), "remote"); p.hand.take("plane", v.key)
	elif BossSystems.S.has(o.ref.get("machine", "")): p.hand.take("system", o.ref.machine)
func _room() -> int: return int((p.size.y - TOP - 43.0 - LOW) / ROW)
func wheel(_at: Vector2, way: int) -> bool: first = clampi(first - way, 0, maxi(0, rows().size() - _room())); return true
func turn(way: int) -> void:
	var l := rows(); if l.is_empty(): return
	var n := 0; for i in l.size(): if l[i].id == mark: n = i + way
	n = posmod(n, l.size()); _take(l[n]); first = clampi(first, maxi(0, n - _room() + 1), n)
func waits() -> int: return rows().filter(func(r: Dictionary) -> bool: return r.waits).size() if p.b != null else 0

func paint() -> void:
	var y := TOP + 43.0; var l := rows(); var low := p.size.y - LOW
	if l.is_empty(): p.put(20, y, p.size.x - 40, low - y, "Nothing is agreed now. When you say yes to somebody, it stands here.", 23, UiKit.FAINT, false, UiKit.CENTER); return
	if not l.any(func(r: Dictionary) -> bool: return r.id == mark): mark = l[0].id
	first = clampi(first, 0, maxi(0, l.size() - _room())); var one := {}
	for r: Dictionary in l: if r.id == mark: one = r
	for r: Dictionary in l.slice(first, first + _room()): _row(r, y); y += ROW
	_below(one, low)
func _row(r: Dictionary, y: float) -> void:
	var on: bool = r.id == mark; var a := Rect2(0, y, p.size.x, ROW); if p.touch(a, _take.bind(r)) or on: p.draw_rect(a, UiKit.UP2 if on else UiKit.UP)
	if on: p.draw_rect(Rect2(0, y, 4, ROW), UiKit.ON)
	if r.waits: p.draw_rect(Rect2(8, y + 24, 11, 11), UiKit.WAIT)
	var gone: bool = not r.over and p.b.time > r.by; var side := 250.0; var x := 104.0; var w := p.size.x - x - side - 24.0
	p.put(28, y + 4, 72, 32, p.b.clock(r.by), 24, UiKit.ON if gone else (UiKit.FAINT if r.over else UiKit.TEXT), gone)
	p.fit(x, y + 4, w, 32, BossBrain.up(str(r.what)).replace(" by " + p.b.clock(r.by), ""), 23, UiKit.DIM if r.over else UiKit.ON); p.fit(x, y + 33, w, 26, str(r.who), 20, UiKit.DIM)
	p.fit(p.size.x - side - 14, y + 4, side, 32, _now(r), 21, UiKit.WAIT if r.waits else (UiKit.DIM if r.over else UiKit.TEXT), false, UiKit.RIGHT)
	if not r.over and r.held != "boss": p.fit(p.size.x - side - 14, y + 33, side, 26, "%s has it" % BossRequests.OWN.get(r.held, p.name_of(r.held)), 20, UiKit.DIM, false, UiKit.RIGHT)
	UiKit.hline(p, 28, p.size.x, y + ROW - 1.0)
static func _now(r: Dictionary) -> String:
	if not r.over: return r.now
	return {"kept": "Kept", "late": "Kept, but late", "broken": "Not kept", "declined": "You said no" if r.now == "no" else BossBrain.up(str(r.now)), "missed": "Nobody answered"}.get(r.state, BossBrain.up(str(r.now)))
## The one that is marked: how they think of you, and the buttons
func _below(r: Dictionary, y: float) -> void:
	if r.is_empty(): UiKit.hline(p, 0, p.size.x, y); return
	UiKit.headline(p, y, p.size.x, str(r.who), "", BossRequests.words_for(q.trust(r.party)) if q != null and not str(r.party).begins_with("own:") else "", UiKit.DIM, 1.0)
	y = p.size.y - 66.0; var w := (p.size.x - 40.0 - 16.0) / 3.0
	if r.over: p.put(20, y, p.size.x - 40, 56, "This is over.", 21, UiKit.FAINT); return
	if r.id < 0: var who_: String = r.party.trim_prefix("own:"); p.button(Rect2(20, y, w, 56), "Talk to %s" % p.name_of(who_), func() -> void: p.hand.talk_to(who_), {"tint": UiKit.WAIT, "n": 1}); return
	var who: Array = q.hands(r.id)
	if giving and not who.is_empty():
		w = (p.size.x - 40.0 - 8.0 * who.size()) / (who.size() + 1.0)
		for n in who.size(): var id: String = who[n]; p.button(Rect2(20 + n * (w + 8.0), y, w, 56), BossRequests.OWN.get(id, p.name_of(id)), func() -> void: giving = false; p.hand.give("agreed%d" % r.id, func(_s: bool) -> Dictionary: return q.give(r.id, id)), {"sub": p.cut(q._able(id), w - 24.0, 20), "n": n + 1})
		p.button(Rect2(20 + who.size() * (w + 8.0), y, w, 56), "Keep it", func() -> void: giving = false; p.queue_redraw()); return
	p.button(Rect2(20, y, w, 56), "Call them", func() -> void: p.hand.give("ring%d" % r.id, func(_s: bool) -> Dictionary: return p.b.phones.call_back(r.id)); if r.state == "callback": p.hand.talk_page = "calls", {"tint": UiKit.WAIT if r.state == "callback" else UiKit.LINE2, "n": 1})
	p.button(Rect2(28 + w, y, w, 56), "It won't work out", func() -> void: p.hand.give("back%d" % r.id, func(_s: bool) -> Dictionary: return q.back(r.id)), {"n": 2})
	p.button(Rect2(36 + w * 2.0, y, w, 56), "Give it to somebody", func() -> void: giving = true; p.queue_redraw(), {"dead": who.is_empty(), "n": 3})
