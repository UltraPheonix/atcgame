class_name BossChannelPage
extends RefCounted
## The page "Channels" of the Talk screen (boss/panels/phone.gd draws it as its first page): the voice system of the tower.
## Left: every channel with its lamp, the last words on it, whether you listen, and how loud. Right: the one in front, what has been said there, who is on it, and what you can say.
## Mouse: a row takes a channel, the loudspeaker beside it switches listening, the wheel over a row makes it louder or quieter, a line of the transcript picks the one who said it.
## Keys: E and Q go through the channels. Space opens your microphone, everybody else gets quieter and waits; then E and Q go through the sentences and Space says the marked one. 1 to 6 say one at once.

const LEFT := 306.0
const BAR := 9.0                         ## one step of the volume
const TOP := BossPanel.TOP

var p: BossPanel
var mark := 0                            ## the marked sentence while the microphone is open
var back := 0                            ## lines the transcript has been turned back
var _rows := {}                          ## id -> Rect2
var _words := Rect2()
var _now: Array = []                     ## what can be said in this picture
var _call := {}                          ## somebody chosen on another screen: {ch, way, key, text, t}

func _init(panel: BossPanel) -> void: p = panel
var c: BossChannels:
	get: return p.b.channels if p.b != null else null

# ------------------------------------------------------------------ what is chosen
## Something was chosen on another screen. When it can be called, one press does it
func chosen(what: String) -> void:
	if c == null: return
	var key: String = p.hand.plane if what == "plane" else (p.hand.person if what == "person" else ""); if key == "": return
	var ch := ""; var a := BossOnAir.plane(key) if what == "plane" else null
	if a != null: ch = String(a.controller) if String(a.controller) in BossChannels.AIR else ("guard" if not a.on_ground else "")
	elif what == "person" and p.b.staff.p.has(key): ch = c.of(key)
	if ch == "": return
	c.who[ch] = key; _call = {"ch": ch, "key": key, "text": "%s on %s" % [a.callsign if a != null else c.called(key), BossChannels.name_of(ch)], "t": p.b.time}
func _take(id: String) -> void: c.take(id); back = 0; mark = 0
func _ways() -> Array: return c.air.ways(c.front)
func _pick(key: String) -> void:
	c.who[c.front] = key; back = 0
	if key.begins_with("ac"): p.hand.take("plane", key)
	elif p.b.staff.p.has(key): p.hand.take("person", key)
	_call = {}

# ------------------------------------------------------------------ the picture
func paint() -> void: _list(); UiKit.vline(p, LEFT, TOP + 42, p.size.y); _open()
func _list() -> void:
	var y := TOP + 43.0; var h := (p.size.y - y) / BossChannels.LIST.size(); _rows.clear()
	for id: String in BossChannels.LIST:
		var r := Rect2(0, y, LEFT, h); _rows[id] = r; var on: bool = id == c.front; var e := c.last(id); var lamp := c.lamp(id); var who := c.speaks(id); var heard := c.hears(id)
		if p.touch(r, _take.bind(id)) or on: p.draw_rect(r, UiKit.UP2 if on else UiKit.UP)
		if on: p.draw_rect(Rect2(0, y, 4, h), UiKit.ON)
		var col: Color = {"talk": UiKit.GO, "serious": UiKit.BAD, "wants": UiKit.WAIT}.get(lamp, UiKit.LINE2); var lit: bool = lamp in ["", "talk"] or UiKit.blink(1.0); p.draw_rect(Rect2(12, y + 8, 11, 11), col if lit else UiKit.LINE)
		var n := BossChannels.name_of(id); p.put(32, y + 2, 150, 24, n, 21, UiKit.ON if on or heard else UiKit.TEXT, on)
		if id in BossChannels.AIR: p.put(36 + UiKit.width(n, 21, on), y + 3, 80, 24, BossChannels.under(id), 19, UiKit.FAINT)
		var said: String = "%s: %s" % [e.name, e.text] if not e.is_empty() else ("Quiet so far" if id in BossChannels.AIR else BossChannels.under(id)); if UiKit.width(said, 19) > LEFT - 40.0: said = _start(said, LEFT - 40.0)      # the whole sentence is on the right
		p.put(32, y + 24, LEFT - 38, 21, said, 19, UiKit.TEXT if who != "" else (UiKit.DIM if c.ch[id].fresh > 0 else UiKit.FAINT))
		_ear(id, Rect2(LEFT - 90, y + 2, 28, 24), heard); _loud(id, Rect2(LEFT - 60, y + 3, BAR * 5.0 + 4.0, 21), heard)
		UiKit.hline(p, 28, LEFT, y + h - 1.0); y += h
## The first words of a sentence, as many as fit, and "…": it goes on
static func _start(s: String, w: float) -> String:
	if _starts.has(s): return _starts[s]
	var l := s.split(" "); var n := l.size() - 1; while n > 1 and UiKit.width(" ".join(l.slice(0, n)) + "…", 19) > w: n -= 1
	if _starts.size() > 100: _starts.clear()
	_starts[s] = " ".join(l.slice(0, n)).rstrip(",.:;") + "…"; return _starts[s]
static var _starts := {}                 ## w is always the same
## A small loudspeaker: lit when you listen, struck through when not
func _ear(id: String, r: Rect2, on: bool) -> void:
	var hot := p.touch(r.grow(2.0), func() -> void: c.listen(id, not c.ch[id].on)); var col := UiKit.ON if on else (UiKit.TEXT if hot else UiKit.FAINT); var m := r.get_center() - Vector2(4, 0)
	p.shown.append(["Listen to " + BossChannels.name_of(id), func() -> void: c.listen(id, not c.ch[id].on), true])
	p.draw_colored_polygon(PackedVector2Array([m + Vector2(-8, -4), m + Vector2(-3, -4), m + Vector2(3, -9), m + Vector2(3, 9), m + Vector2(-3, 4), m + Vector2(-8, 4)]), col)
	if on: p.draw_arc(m + Vector2(3, 0), 6.0, -0.9, 0.9, 8, col, 2.0, true); p.draw_arc(m + Vector2(3, 0), 10.5, -0.9, 0.9, 10, col, 2.0, true)
	else: p.draw_line(m + Vector2(-9, 9), m + Vector2(10, -9), col, 2.0, true)
func _loud(id: String, r: Rect2, on: bool) -> void:
	var v := c.volume(id)
	for n in 5:
		var b := Rect2(r.position.x + n * (BAR + 1.0), r.position.y, BAR, r.size.y); var h := 5.0 + n * 3.6; var hot := p.touch(b, func() -> void: c.set_volume(id, (n + 1) * 2.0)); var lit := v >= n * 2.0 + 1.0
		p.draw_rect(Rect2(b.position.x, r.end.y - 2.0 - h, BAR - 3.0, h), UiKit.TEXT if hot else ((UiKit.ON if on else UiKit.DIM) if lit else UiKit.LINE2))

func _open() -> void:
	var id := c.front; var x := LEFT + 18.0; var w := p.size.x - x - 14.0; var y := TOP + 48.0; var open: bool = c.mic == id; var way := c.way_of(id); var tape := BossChannels.kind(id) == "tape"
	p.put(x, y, w - 170, 36, BossChannels.name_of(id), 27, UiKit.ON, true); if id in BossChannels.AIR: p.put(x + UiKit.width(BossChannels.name_of(id), 27, true) + 12.0, y + 2, 90, 34, BossChannels.under(id), 22, UiKit.DIM)
	if not tape: p.button(Rect2(p.size.x - 164, y, 150, 42), "On the air" if open else "Speak", _button, {"on": open, "tint": UiKit.WAIT if open else UiKit.LINE2, "sz": 22})
	var here := _here(id); var hh := 26.0 if UiKit.width(here, 20) <= w or not BossPanel.lay(here, w, 1.0, 20).is_empty() and BossPanel.lay(here, w, 1.0, 20)[1].size() == 1 else 50.0; p.fit(x, y + 40, w, hh, here, 20, UiKit.DIM); y += 46.0 + hh
	if not _call.is_empty() and (p.b.time - _call.t > 90.0 or _call.ch == id and c.key_of(id) == _call.key): _call = {}
	if not _call.is_empty(): p.button(Rect2(x, y, w, 36), "Call " + _call.text, func() -> void: _take(_call.ch); c.who[_call.ch] = _call.key; _call = {}, {"tint": UiKit.ACCENT, "sz": 21}); y += 42.0
	var l := _ways(); if l.size() > 1: p.tabs(x, y, l.map(func(q: Dictionary) -> Array: return [q.id, q.label]), way, func(v: String) -> void: c.way[id] = v; mark = 0, 34, 20); UiKit.hline(p, x, x + w, y + 35); y += 42.0
	var key := c.key_of(id); var t := _targets(id, way); y = _names(t, key, x, y, w)
	_now = c.air.says(id, way, key); var l_ := _now; _now = []; for g in 3: _now += l_.filter(func(q: Dictionary) -> bool: return _group(q) == g)
	var by := _sentences(id, way, key, x, w, open); UiKit.hline(p, LEFT, p.size.x, by - 7.0); _transcript(id, Rect2(x, y + 2.0, w, by - 14.0 - y))
## Who works on this channel and how it is there, in a few words
func _here(id: String) -> String:
	var who := c.speaks(id); if who != "" and who != "You": return "%s is speaking" % who
	if id in BossChannels.AIR:
		if Game.is_player(StringName(id)): return "This is your own desk now"
		var dead := Radio.out_of_order(StringName(id)); if dead != "": return BossBrain.up(dead)
		var s: String = p.b.staff.seat.get(id, ""); return "Nobody works there" if not p.b.staff.p.has(s) else "%s, %s" % [p.b.staff.p[s].short, "very busy" if p.b.staff.load_of(id) > 0.8 else ("busy" if p.b.staff.load_of(id) > 0.45 else "quiet")]
	return BossChannels.under(id)
## Everybody one can speak to, as small names in two rows. The rest one finds with the arrow
func _names(l: Array, key: String, x: float, y: float, w: float) -> float:
	if l.is_empty(): return y
	var xx := x; var row := 0; var h := 32.0; var first: int = c.page.get(c.front, 0); if first >= l.size(): first = 0
	var shown := 0
	for n in range(first, l.size()):
		var q: Dictionary = l[n]; var ww := UiKit.width(q.name, 20) + 20.0; var room := w - (56.0 if row == 1 and n < l.size() - 1 or first > 0 and row == 1 else 0.0)
		if xx + ww > x + room:
			if row == 1: break
			row = 1; xx = x; y += h + 4.0
		var on: bool = q.key == key; var r := Rect2(xx, y, ww, h); var hot := p.touch(r, _pick.bind(q.key)); p.shown.append([q.name, _pick.bind(q.key), true])
		UiKit.box(p, r, UiKit.UP3 if on or hot else UiKit.UP, 3, UiKit.ON if on else (UiKit.WAIT if q.hot else UiKit.LINE), 1); p.put(xx, y, ww, h, q.name, 20, UiKit.ON if on else (UiKit.WAIT if q.hot else UiKit.TEXT), false, UiKit.CENTER); xx += ww + 6.0; shown += 1
	if shown < l.size(): var next := first + shown if first + shown < l.size() else 0; var ch := c.front; p.button(Rect2(x + w - 50, y, 50, h), "+%d" % (l.size() - shown), func() -> void: c.page[ch] = next, {"sz": 19})
	y += h + 2.0
	for q: Dictionary in l: if q.key == key and q.sub != "": p.fit(x, y, w, 26, "%s: %s" % [q.name, BossBrain.low(q.sub)], 20, UiKit.WAIT if q.hot else UiKit.DIM); y += 26.0; break
	return y
const GAP := 14.0
## What he answers to somebody who waits, what he asks, what he says or orders
static func _group(q: Dictionary) -> int: return 0 if str(q.id).begins_with("answer:") else (1 if str(q.label).ends_with("?") else 2)
## The sentences, from the bottom up, all as wide as each other: first what one can ask, then, a little apart, what one can say or order. Returns where they begin
func _sentences(id: String, way: String, key: String, x: float, w: float, open: bool) -> float:
	if _now.is_empty(): var t := "Nobody is on this frequency now." if id in BossChannels.AIR or id == "guard" else "Choose somebody first."; p.put(x, p.size.y - 42, w, 34, t, 21, UiKit.FAINT); return p.size.y - 44.0
	if open: mark = clampi(mark, 0, _now.size() - 1)
	var gaps := 0.0; for n in range(1, _now.size()): if _group(_now[n]) != _group(_now[n - 1]): gaps += GAP
	var hs := []; var h := 0.0; var air := 5.0
	for k: Array in [[40.0, 12.0, 5.0, 0.52], [34.0, 8.0, 3.0, 0.60], [30.0, 7.0, 2.0, 0.68]]:      # many sentences: lower rows, fewer old words above them
		air = k[2]; hs = _now.map(func(q: Dictionary) -> float: return maxf(k[0], p.tall(q.label, q.get("sub", ""), w - 24.0, 20, k[1]))); h = gaps; for one: float in hs: h += one + air
		if h <= p.size.y * k[3]: break
	var y := p.size.y - 6.0 - h; var top_ := y
	for n in _now.size():
		var q: Dictionary = _now[n]; if n > 0 and _group(q) != _group(_now[n - 1]): y += GAP
		p.button(Rect2(x, y, w, hs[n]), q.label, say.bind(id, way, key, q.id), {"n": n + 1 if n < 6 else 0, "on": q.get("on", false) or open and n == mark, "dead": q.get("dead", false), "sub": q.get("sub", ""), "tint": UiKit.WAIT if q.get("hot", false) else UiKit.LINE2, "sz": 20, "left": true, "indent": n >= 6, "key": _key(id, way, key, q.id)}); y += hs[n] + air
	return top_
static func _key(id: String, way: String, key: String, what: String) -> String: return "air%s%s%s%s" % [id, way, key, what]
func say(id: String, way: String, key: String, what: String) -> void: back = 0; p.hand.give(_key(id, way, key, what), func(sure: bool) -> Dictionary: return c.air.say(id, way, key, what, sure)); p.hand.chosen.emit("phone")

## What has been said, newest at the bottom: time, name, words. What only one person has heard says so
func _transcript(id: String, r: Rect2) -> void:
	_words = r; var l := c.lines(id); back = clampi(back, 0, maxi(0, l.size() - 3)); var y := r.end.y; var k := l.size() - 1 - back
	if l.is_empty(): p.put(r.position.x, r.position.y + 4, r.size.x, 30, "Nothing has been said here yet.", 21, UiKit.FAINT); return
	while k >= 0:
		var e: Dictionary = l[k]; var n: String = e.name + {"low": ", only to you" if not e.me else ", not on the air", "hall": ", loudspeaker"}.get(e.how, ""); var nw := UiKit.width(n, 20, true) + 12.0; var x := r.position.x + 58.0; var w := r.size.x - 58.0; var ws := _wrap(e.text, w, nw, 21); var h := ws.size() * 26.0 + 5.0
		y -= h; if y < r.position.y: break
		var key := _key_of(e); var hot := key != "" and p.touch(Rect2(r.position.x, y, r.size.x, h), _pick.bind(key)); var live: bool = p.b.time < e.until and k == l.size() - 1
		if hot: p.draw_rect(Rect2(r.position.x - 6, y - 1, r.size.x + 8, h), UiKit.UP)
		p.put(r.position.x, y, 58, 26, p.b.clock(e.t), 19, UiKit.FAINT); p.put(x, y, nw, 26, n, 20, UiKit.ON if e.me else (UiKit.WAIT if e.lvl >= 2 else (UiKit.GO if live else UiKit.CAR)), true)
		for i in ws.size(): p.put(x + (nw if i == 0 else 0.0), y + i * 26.0, w - (nw if i == 0 else 0.0) + 6.0, 26, ws[i], 21, UiKit.ON if e.me or live else UiKit.TEXT)
		k -= 1
	if back > 0: p.button(Rect2(r.end.x - 110, r.position.y, 110, 30), "Newest", func() -> void: back = 0, {"sz": 19})
func _targets(id: String, way: String) -> Array: return BossClerk.once("to" + id + way, c.air.targets.bind(id, way))
func _key_of(e: Dictionary) -> String:
	if e.ac > 0 and Sim.by_id(e.ac) != null and not e.me: return "ac%d" % e.ac
	return e.who if _targets(c.front, c.way_of(c.front)).any(func(q: Dictionary) -> bool: return q.key == e.who) else ""
## Lines of a text whose first line begins further right, behind the name
static var _wrapped := {}
static func _wrap(t: String, w: float, first: float, sz: int) -> PackedStringArray:
	var k := [t, w, first, sz]; if _wrapped.has(k): return _wrapped[k]
	if _wrapped.size() > 200: _wrapped.clear()
	_wrapped[k] = _wrap_anew(t, w, first, sz); return _wrapped[k]
static func _wrap_anew(t: String, w: float, first: float, sz: int) -> PackedStringArray:
	var o := PackedStringArray(); var l := ""; var room := w - first
	for s: String in t.split(" ", false):
		var n := s if l == "" else l + " " + s
		if UiKit.width(n, sz) > room and l != "" or l == "" and o.is_empty() and UiKit.width(n, sz) > room: o.append(l); l = s; room = w
		else: l = n
	o.append(l); return o

# ------------------------------------------------------------------ keys and wheel
func _button() -> void:
	if c.mic != "": c.shut(); return
	c.open(); mark = 0
func enter() -> void:
	if c == null: return
	UiKit.click()
	if c.mic != c.front: c.open(); mark = 0; return
	if mark < _now.size() and not _now[mark].get("dead", false): var q: Dictionary = _now[mark]; var id := c.front; say(id, c.way_of(id), c.key_of(id), q.id); if p.hand.asks(_key(id, c.way_of(id), c.key_of(id), q.id)): c.open()
func turn(way: int) -> void:
	if c == null: return
	if c.mic != "": mark = posmod(mark + way, maxi(1, _now.size())); c._mic_t = p.b.time
	else: c.step(way); back = 0; mark = 0
func wheel(at: Vector2, way: int) -> bool:
	if c == null: return false
	for id: String in _rows: if (_rows[id] as Rect2).has_point(at): c.set_volume(id, c.volume(id) + way); return true
	if _words.has_point(at): back = maxi(0, back + way); return true
	return false
