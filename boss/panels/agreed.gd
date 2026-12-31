class_name BossAgreedPage
extends RefCounted
## The page "Agreed" of the Talk screen (boss/panels/phone.gd draws it like the page Channels): by when, with whom, what, and how it stands now. "Now" is what the airport shows, never a verdict.
## Below: what there has been with the one that is marked (asked, said, became), and what one can still do: a word with them, take it back, let somebody else see to it.
## Orange only for what waits for you. A time that has passed is white. The wheel turns the list, E and Q go through it.

const TOP := BossPanel.TOP
const ROW := 62.0
const LOW := 226.0                       ## height of the part below
const SHOW := [["all", "All"], ["me", "Waits for me"], ["others", "By others"], ["over", "Over"]]

var p: BossPanel
var show := "all"
var mark := 0                            ## number of the marked request
var first := 0
var giving := false                      ## the names are out: who shall see to it?

func _init(panel: BossPanel) -> void: p = panel
var q: BossRequests:
	get: return p.b.phones.requests if p.b != null else null

func rows() -> Array:
	var l: Array = q.rows() if q != null else []
	match show:
		"me": return l.filter(func(r: Dictionary) -> bool: return r.waits)
		"others": return l.filter(func(r: Dictionary) -> bool: return not r.over and r.held != "boss")
		"over": l = l.filter(func(r: Dictionary) -> bool: return r.over); l.reverse(); return l
	return l.filter(func(r: Dictionary) -> bool: return not r.over)
func _take(id: int) -> void: mark = id; giving = false; p.queue_redraw()
func _room() -> int: return int((p.size.y - TOP - 42.0 - 46.0 - LOW) / ROW)
func wheel(_at: Vector2, way: int) -> bool: first = clampi(first - way, 0, maxi(0, rows().size() - _room())); return true
func turn(way: int) -> void:
	var l := rows(); if l.is_empty(): return
	var n := 0; for i in l.size(): if l[i].id == mark: n = i + way
	n = posmod(n, l.size()); _take(l[n].id); first = clampi(first, maxi(0, n - _room() + 1), n)
## The word for the page in the row of pages: how many wait for you
func word() -> String: var n: int = q.attention() if q != null else 0; return "Agreed" + (" (%d)" % n if n > 0 else "")

func paint() -> void:
	var y := TOP + 48.0; var all: Array = q.rows() if q != null else []
	p.tabs(6, y, SHOW.map(func(s: Array) -> Array: return [s[0], s[1], s[0] == "me" and all.any(func(r: Dictionary) -> bool: return r.waits)]), show, func(v: String) -> void: show = v; first = 0; giving = false; p.queue_redraw(), 36.0, 21); y += 40.0; UiKit.hline(p, 0, p.size.x, y)
	var l := rows(); var low := p.size.y - LOW
	if l.is_empty(): p.put(20, y, p.size.x - 40, low - y, {"all": "Nothing is agreed now. When you say yes to somebody, it stands here.", "me": "Nobody waits for you.", "others": "Your people have promised nothing.", "over": "Nothing is over yet."}[show], 23, UiKit.FAINT, false, UiKit.CENTER)
	if not l.is_empty() and not l.any(func(r: Dictionary) -> bool: return r.id == mark): mark = l[0].id
	first = clampi(first, 0, maxi(0, l.size() - _room())); var one := {}
	for r: Dictionary in l: if r.id == mark: one = r
	for r: Dictionary in l.slice(first, first + _room()): _row(r, y); y += ROW
	if l.size() > _room(): p.put(p.size.x - 190, TOP + 50, 176, 32, "%d more" % (l.size() - _room()), 20, UiKit.FAINT, false, UiKit.RIGHT)
	_below(one, low)
func _row(r: Dictionary, y: float) -> void:
	var on: bool = r.id == mark; var a := Rect2(0, y, p.size.x, ROW); if p.touch(a, _take.bind(r.id)) or on: p.draw_rect(a, UiKit.UP2 if on else UiKit.UP)
	if on: p.draw_rect(Rect2(0, y, 4, ROW), UiKit.ON)
	if r.waits: p.draw_rect(Rect2(8, y + 24, 11, 11), UiKit.WAIT)
	var gone: bool = not r.over and p.b.time > r.by; var side := 250.0; var x := 104.0; var w := p.size.x - x - side - 24.0
	p.put(28, y + 4, 72, 32, p.b.clock(r.by), 24, UiKit.ON if gone else (UiKit.FAINT if r.over else UiKit.TEXT), gone)
	p.fit(x, y + 4, w, 32, BossBrain.up(str(r.what)), 23, UiKit.DIM if r.over else UiKit.ON); p.fit(x, y + 33, w, 26, str(r.who), 20, UiKit.DIM)
	p.fit(p.size.x - side - 14, y + 4, side, 32, _now(r), 21, UiKit.WAIT if r.waits else (UiKit.DIM if r.over else UiKit.TEXT), false, UiKit.RIGHT)
	if not r.over and r.held != "boss": p.fit(p.size.x - side - 14, y + 33, side, 26, "%s sees to it" % BossRequests.OWN.get(r.held, p.name_of(r.held)), 20, UiKit.DIM, false, UiKit.RIGHT)
	UiKit.hline(p, 28, p.size.x, y + ROW - 1.0)
static func _now(r: Dictionary) -> String:
	if not r.over: return r.now
	return {"kept": "Kept", "late": "Kept, but late", "broken": "Not kept", "declined": "You said no" if r.now == "no" else BossBrain.up(str(r.now)), "missed": "Nobody answered"}.get(r.state, BossBrain.up(str(r.now)))
## The one that is marked: its story with you, and the buttons
func _below(r: Dictionary, y: float) -> void:
	if r.is_empty(): UiKit.hline(p, 0, p.size.x, y); return
	var h: Array = q.history(r.party); UiKit.headline(p, y, p.size.x, BossRequests.name_of(r.party), "", "asked %s" % ("once" if h.size() == 1 else "%s times" % BossPanel.number(h.size())), UiKit.DIM, 1.0); y += UiKit.BAY_H + 5.0
	for e: Array in h.slice(0, 3): p.put(20, y, 70, 30, p.b.clock(e[0]), 20, UiKit.FAINT); p.fit(92, y, p.size.x - 92 - 256, 30, e[1], 21, UiKit.TEXT); p.fit(p.size.x - 250, y, 236, 30, e[2], 20, UiKit.DIM, false, UiKit.RIGHT); y += 31.0
	y = p.size.y - 70.0; var who: Array = q.hands(r.id); var w := (p.size.x - 40.0 - 16.0) / 3.0
	if r.over: p.put(20, y, p.size.x - 40, 56, "This is over.", 21, UiKit.FAINT); return
	if giving and not who.is_empty():
		w = (p.size.x - 40.0 - 8.0 * who.size()) / (who.size() + 1.0)
		for n in who.size(): var id: String = who[n]; p.button(Rect2(20 + n * (w + 8.0), y, w, 56), BossRequests.OWN.get(id, p.name_of(id)), func() -> void: giving = false; p.hand.give("agreed%d" % r.id, func(_s: bool) -> Dictionary: return q.give(r.id, id)), {"sub": p.cut(q._able(id), w - 24.0, 20), "n": n + 1})
		p.button(Rect2(20 + who.size() * (w + 8.0), y, w, 56), "Nobody", func() -> void: giving = false; p.queue_redraw()); return
	p.button(Rect2(20, y, w, 56), "Call them", func() -> void: p.hand.give("ring%d" % r.id, func(_s: bool) -> Dictionary: return p.b.phones.call_back(r.id)); if r.state == "callback": p.hand.talk_page = "calls", {"tint": UiKit.WAIT if r.state == "callback" else UiKit.LINE2, "n": 1})
	p.button(Rect2(28 + w, y, w, 56), "It won't work out", func() -> void: p.hand.give("back%d" % r.id, func(_s: bool) -> Dictionary: return q.back(r.id)), {"n": 2})
	p.button(Rect2(36 + w * 2.0, y, w, 56), "Give it to somebody", func() -> void: giving = true; p.queue_redraw(), {"dead": who.is_empty(), "n": 3})
