extends Control
## The guidebook on the screen: a ring binder that lies open. Draws at 1600x1000 and scales to whatever size it gets, so it works
## over the pause menu, over the running game and inside the SubViewport of a panel.
##   const View := preload("res://guide/guide_view.gd")
##   var v := View.new(); v.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(v); v.closed.connect(...)
##   v.open("t_power_cut")      any page id of guide/book.gd; "" = the page that was open last
##   v.own_keys = false         when somebody else passes the keys on: v.key(event) returns true if the book used it
## Keys: left and right turn pages, up and down change the chapter, / or Ctrl+F searches, Escape goes back out.

signal closed

const Book := preload("res://guide/book.gd")
const Pics := preload("res://guide/pictures.gd")
const SIZE := Vector2(1600, 1000)
const COL_W := 632.0
const COL_X := [82.0, 838.0]
const TOP := 140.0
const TITLE_H := 92.0
const BOTTOM := 868.0
const FS := 24
const LH := 34.0
const PAPER := Color("f7f2e6")
const INK := Color("24323c")
const SOFT := Color("66747c")
const LABEL := Color("0f4c81")
const COVER := Color("1d3143")
const GAP := {"h": 20.0, "p": 10.0, "n": 9.0, "li": 9.0, "step": 12.0, "tip": 16.0, "warn": 16.0, "say": 12.0, "row": 0.0, "link": 10.0, "pic": 14.0, "place": 6.0, "facts": 4.0, "head": 18.0}

static var last := "c_start"

var own_keys := true
var page_id := ""
var spread := 0
var cols := []                    ## [[{h, gap, draw: Callable(y)}]] all columns of this page
var clipped := []                 ## texts that did not fit, for the test
var searching := false
var query := ""
var _hits := []                   ## [[Rect2, Callable, enabled]]
var _hot := -1
var _back := []                   ## pages we came from: [id, spread]
var _turn := 1.0                  ## 0 .. 1 while a page turns
var _turn_dir := 1
var _live := ""                   ## what the live page showed last
var _t := 0.0
var pics: Pics

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP; clip_contents = true; focus_mode = Control.FOCUS_NONE; pics = Pics.new(self)

func _ready() -> void:
	resized.connect(queue_redraw); if page_id == "": open("")

# ------------------------------------------------------------------ turning pages
func open(id := "", remember := true) -> void:
	if id == "": id = last
	id = Book.page_for(id)
	if remember and page_id != "" and page_id != id: _back.append([page_id, spread]); if _back.size() > 40: _back.pop_front()
	var dir := 1 if page_id == "" or Book.order().find(id) >= Book.order().find(page_id) else -1
	page_id = id; last = id; spread = 0; searching = false; query = ""; _flow(); _flip(dir)

func _flip(dir: int) -> void:
	if is_visible_in_tree() and _turn >= 1.0: UiKit.click("page")
	_turn = 0.0; _turn_dir = dir; _hot = -1; queue_redraw()

func spreads() -> int: return maxi(1, ceili(cols.size() / 2.0))
func next() -> void:
	if spread + 1 < spreads(): spread += 1; _flip(1); return
	var o := Book.order(); var i := o.find(page_id); if i + 1 < o.size(): open(o[i + 1])
func prev() -> void:
	if spread > 0: spread -= 1; _flip(-1); return
	var o := Book.order(); var i := o.find(page_id)
	if i > 0: open(o[i - 1]); spread = spreads() - 1; queue_redraw()
func chapter(step: int) -> void:
	var ch: String = Book.page(page_id).chapter
	for i in Book.CHAPTERS.size(): if Book.CHAPTERS[i][0] == ch: open("c_" + Book.CHAPTERS[posmod(i + step, Book.CHAPTERS.size())][0]); return
func back() -> void:
	if _back.is_empty(): return
	var b: Array = _back.pop_back(); open(b[0], false); spread = clampi(b[1], 0, spreads() - 1); queue_redraw()
func close() -> void: searching = false; query = ""; closed.emit()

func set_query(q: String) -> void: query = q; spread = 0; _flow(); queue_redraw()
func search_on(b := true) -> void: UiKit.click(); searching = b; query = "" if not b else query; spread = 0; _flow(); queue_redraw()

# ------------------------------------------------------------------ keys and mouse
func _input(e: InputEvent) -> void:
	if own_keys and is_visible_in_tree() and e is InputEventKey and key(e): get_viewport().set_input_as_handled()

func key(e: InputEventKey) -> bool:
	if not e.pressed: return false
	var c := e.keycode
	if searching:
		match c:
			KEY_ESCAPE: search_on(false)
			KEY_BACKSPACE: set_query(query.left(-1))
			KEY_ENTER, KEY_KP_ENTER: var r := Book.search(query); if not r.is_empty(): open(r[0])
			KEY_LEFT: if spread > 0: spread -= 1; queue_redraw()
			KEY_RIGHT: if spread + 1 < spreads(): spread += 1; queue_redraw()
			_: if e.unicode >= 32 and query.length() < 28 and not e.is_command_or_control_pressed(): set_query(query + char(e.unicode))
		return true
	match c:
		KEY_ESCAPE: close()
		KEY_RIGHT, KEY_PAGEDOWN, KEY_SPACE: next()
		KEY_LEFT, KEY_PAGEUP: prev()
		KEY_DOWN: chapter(1)
		KEY_UP: chapter(-1)
		KEY_BACKSPACE: back()
		KEY_HOME: open("c_start")
		KEY_SLASH: search_on()
		KEY_F when e.is_command_or_control_pressed(): search_on()
		_: return false
	return true

func _scale() -> float: return minf(size.x / SIZE.x, size.y / SIZE.y)
func _off() -> Vector2: return (size - SIZE * _scale()) * 0.5
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _find((e.position - _off()) / _scale()); if h != _hot: _hot = h; queue_redraw()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h >= 0 else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			var h := _find((e.position - _off()) / _scale()); if h >= 0: (_hits[h][1] as Callable).call()
			elif searching and query == "": search_on(false)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and _turn >= 1.0: next()
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and _turn >= 1.0: prev()
	accept_event()

func _find(p: Vector2) -> int:
	for i in range(_hits.size() - 1, -1, -1): if (_hits[i][0] as Rect2).has_point(p): return i
	return -1

func hit(r: Rect2, f: Callable) -> bool: _hits.append([r, f]); return _hot == _hits.size() - 1

func _process(d: float) -> void:
	if not is_visible_in_tree(): return
	if _turn < 1.0: _turn = minf(1.0, _turn + d / 0.26); queue_redraw()
	_t += d
	if _t > 0.5:
		_t = 0.0; if searching: queue_redraw()
		var live: bool = page_id == "now" or Book.page(page_id).get("blocks", []).any(func(b): return b.k == "step" or b.k == "pic" and b.what == "steps")
		if live and not searching:
			var s := str(Book.now()) + str(Startup.progress().done) if page_id == "now" else str(Startup.progress().done)
			if s != _live: _live = s; _flow(); queue_redraw()

# ------------------------------------------------------------------ setting the text: blocks -> items -> columns
func _flow() -> void:
	var blocks := _results() if searching else _blocks(page_id); var items := []
	_align(blocks)
	for i in blocks.size(): items.append_array(_items(blocks[i], blocks[i - 1] if i > 0 else {}))
	cols = [[]]; var y := TOP + TITLE_H
	for i in items.size():
		var it: Dictionary = items[i]; var need: float = it.h; var j := i
		while items[j].get("keep", false) and j + 1 < items.size(): j += 1; need += items[j].gap + items[j].h
		var gap: float = it.gap if not cols[-1].is_empty() else 0.0
		if y + gap + need > BOTTOM and not cols[-1].is_empty():
			cols.append([]); gap = 0.0; y = TOP + (TITLE_H if cols.size() <= 1 else 0.0)
			if cols.size() == 2: y = TOP
		y += gap; it.y = y; cols[-1].append(it); y += it.h
		if y > BOTTOM + 0.5: _clip("%s: a block is taller than the page" % page_id)

func _clip(s: String) -> void: if not s in clipped: clipped.append(s)

func _blocks(id: String) -> Array:
	var out := []
	for b in Book.page(id).get("blocks", []):
		if b.k == "contents": out.append_array(_contents(Book.page(id).chapter))
		elif b.k == "now": out.append_array(_now_blocks())
		else: out.append(b)
	return out

func _contents(ch: String) -> Array:
	var out := []; var part := ""
	for id in Book.chapter_pages(ch):
		var s: String = Book.section(id)
		if s != part and s != "": out.append({"k": "h", "t": s})
		part = s; out.append({"k": "link", "to": id})
	return out

func _now_blocks() -> Array:
	var l := Book.now(); var out := []
	if l.is_empty():
		out.append({"k": "p", "t": "Nothing is wrong right now." if Game.state in [Game.State.SHIFT, Game.State.PAUSED] else "No shift is running, so nothing can be wrong."})
		out.append({"k": "tip", "t": "A quiet moment is the best time to look at the computers, the fuel and the batteries. What you find now cannot surprise you later."})
		for to in ["calm", "alarm_list", "sys"]: out.append({"k": "link", "to": to})
		return out
	out.append({"k": "p", "t": "%s. The most urgent comes first. Touch a line to read what to do." % ("One thing needs you" if l.size() == 1 else "%d things need you" % l.size())})
	for x in l: out.append({"k": "link", "to": x.id, "why": x.why, "level": x.level})
	out.append({"k": "h", "t": "Is it something else?"}); out.append({"k": "link", "to": "alarm_list"}); out.append({"k": "link", "to": "c_trouble"})
	return out

func _results() -> Array:
	if query.strip_edges() == "":
		var out := [{"k": "p", "t": "Type a word, for example:"}]
		for w in ["radio", "breaker", "fog", "wake", "generator"]: out.append({"k": "try", "t": w})
		return out
	var r := Book.search(query)
	if r.is_empty(): return [{"k": "p", "t": "Nothing found for \"%s\"." % query}, {"k": "tip", "t": "Try a shorter word. For example: light instead of lighting."}, {"k": "link", "to": "c_words"}]
	return r.slice(0, 16).map(func(id): return {"k": "link", "to": id, "why": Book.snippet(id, query), "find": true})

## Styled words -> lines. A line is [[text, style, x, width]]; styles: "" "b" label, "k" key
func lines(t: String, w: float, fs := FS) -> Array:
	var units := []; var unit := []; var style := ""; var cur := ""
	for ch in t + " ":
		if ch == "*" or (ch == "[" and style == "") or (ch == "]" and style == "k") or ch == " " and style != "k":
			if cur != "": unit.append([cur, style]); cur = ""
			if ch == "*": style = "" if style == "b" else "b"
			elif ch == "[": style = "k"
			elif ch == "]": style = ""
			elif not unit.is_empty(): units.append(unit); unit = []
		else: cur += ch
	var out := []; var line := []; var x := 0.0; var space := UiKit.width(" ", fs)
	for u in units:
		var uw := 0.0; for p in u: uw += _w(p, fs)
		if x > 0.0 and x + space + uw > w: out.append(line); line = []; x = 0.0
		if x > 0.0: x += space
		if uw > w + 0.5: _clip("%s: '%s' is wider than its column" % [page_id, u])
		for p in u: var pw := _w(p, fs); line.append([p[0], p[1], x, pw]); x += pw
	if not line.is_empty(): out.append(line)
	return out

func _w(p: Array, fs: int) -> float: return UiKit.width(p[0], fs, p[1] != "") + (18.0 if p[1] == "k" else 0.0)

func put(ls: Array, x: float, y: float, fs := FS, col := INK, lh := LH) -> void:
	for i in ls.size():
		var by := y + i * lh + lh * 0.5 + fs * 0.36
		for p in ls[i]:
			if p[1] == "k":
				var r := Rect2(x + p[2], y + i * lh + 2, p[3], lh - 5); UiKit.box(self, r, Color.WHITE, 6, Color("9aa6ac"), 2); UiKit.text(self, Vector2(r.position.x + 9, by), p[0], fs, INK, true)
			else: UiKit.text(self, Vector2(x + p[2], by), p[0], fs, LABEL if p[1] == "b" else col, p[1] == "b")

## Text on one line that must fit; the test hears about it if it does not
func fit(r: Rect2, s: String, fs := FS, col := INK, align := UiKit.LEFT, bold := false, mono := false) -> void:
	if UiKit.width(s, fs, bold, mono) > r.size.x + 0.5: _clip("%s '%s' needs %d of %d px" % [s if s.length() < 14 else page_id, s, UiKit.width(s, fs, bold, mono), r.size.x])
	UiKit.label(self, r, s, fs, col, align, bold, mono)

func _item(k: String, h: float, draw: Callable, keep := false) -> Dictionary: return {"h": h, "gap": GAP.get(k, 10.0), "draw": draw, "keep": keep}

func _items(b: Dictionary, before: Dictionary) -> Array:
	var col := Book.colour(page_id); var w := COL_W
	match b.k:
		"p": var l := lines(b.t, w); return [_item("p", l.size() * LH, func(x, y): put(l, x, y))]
		"h": return [_item("h", 40.0, func(x, y): fit(Rect2(x, y, w, 40), b.t, 28, col.darkened(0.15), UiKit.LEFT, true), true)]
		"n", "li", "step":
			var l := lines(b.t, w - 52); var m := lines(b.more, w - 52, 24) if b.get("more", "") != "" else []; var ready: bool = b.k == "step" and Startup.it != null and Startup.it.cold and Startup.it.done(b.id)
			return [_item(b.k, maxf(36.0, (l.size() + m.size()) * LH), func(x, y):
				if b.k == "li": draw_circle(Vector2(x + 20, y + 17), 5, col, true, -1, true)
				elif ready: draw_circle(Vector2(x + 18, y + 18), 17, Color("2e7d5b"), true, -1, true); UiKit.tick(self, Vector2(x + 18, y + 18), 9.0, Color.WHITE, 3.5)
				else: draw_circle(Vector2(x + 18, y + 18), 17, col, true, -1, true); fit(Rect2(x, y, 36, 36), str(b.n), 22, Color.WHITE, UiKit.CENTER, true)
				put(l, x + 52, y); put(m, x + 52, y + l.size() * LH, 24, SOFT))]
		"tip", "warn":
			var l := lines(b.t, w - 80); var h := l.size() * LH + 24
			return [_item(b.k, h, func(x, y):
				var warn: bool = b.k == "warn"; var c := Color("b8352f") if warn else Color("c08a16")
				UiKit.box(self, Rect2(x, y, w, h), Color("fbe2dc") if warn else Color("fdf0c8"), 8); UiKit.box(self, Rect2(x, y, 8, h), c, 4)
				draw_circle(Vector2(x + 36, y + 29), 15, c, true, -1, true); fit(Rect2(x + 21, y + 14, 30, 30), "!" if warn else "i", 22, Color.WHITE, UiKit.CENTER, true); put(l, x + 64, y + 12))]
		"say":
			var me: bool = b.who == "You"; var l := lines(b.t, w - 96); var h := l.size() * LH + 44.0; var bw := 0.0
			for a in l: bw = maxf(bw, a[-1][2] + a[-1][3])
			bw = maxf(bw + 32.0, 150.0)
			return [_item("say", h, func(x, y):
				var bx: float = x + (w - bw if not me else 0.0); UiKit.box(self, Rect2(bx, y, bw, h), Color("dcebf5") if me else Color("e9e5da"), 14)
				fit(Rect2(bx + 16, y + 6, bw - 24, 28), b.who, 22, LABEL if me else SOFT, UiKit.LEFT, true); put(l, bx + 16, y + 34))]
		"row": return [_row(b, before)]
		"place": var l := lines(b.t, w - 40); return [_item("place", l.size() * LH, func(x, y): pics.pin(Vector2(x + 13, y + 27), 9.0, Color("d6382f")); put(l, x + 36, y, FS, SOFT), true)]
		"facts": return [_item("facts", 64.0, func(x, y): _facts(b, x, y))]
		"try": return [_item("link", 46.0, func(x, y): _button(Rect2(x, y, 260, 46), b.t, func(): set_query(b.t)))]
		"link": return [_link(b, before)]
		"pic":
			var h: float = pics.height(b.what, b.args, w); return [_item("pic", h, func(x, y): pics.paint(b.what, b.args, Rect2(x, y, w, h)))]
	push_error("guidebook: unknown block " + str(b)); return []

func _wide(t: String) -> float: var l := lines(t, 10000.0); return 0.0 if l.is_empty() else (l[0][-1][2] + l[0][-1][3] if l.size() == 1 else 10000.0)

## A run of rows with long names and short answers, such as the list of points: the answers stand at the end of the line, all of them or none.
func _align(blocks: Array) -> void:
	var rows := []
	for i in blocks.size() + 1:
		if i < blocks.size() and blocks[i].k == "row": rows.append(blocks[i]); continue
		var short: bool = rows.size() > 0 and rows.all(func(r): return r.to == "" and _wide(r.a) + _wide(r.b) + 24.0 <= COL_W and _wide(r.b) < 170.0) and rows.any(func(r): return _wide(r.a) > 200.0)
		for r in rows: r.end = short
		rows.clear()

func _row(b: Dictionary, before: Dictionary) -> Dictionary:
	var first: bool = before.get("k", "") != "row"; var aw := 214.0; var la := lines(b.a, 10000.0); var wide := _wide(b.a); var to: String = b.to
	var stack := wide > aw - 14.0; if b.get("end", false): aw = COL_W - _wide(b.b); stack = false
	var l := lines(b.b, COL_W - (28.0 if stack else aw) - (30.0 if to != "" else 0.0) + 1.0)
	if stack: la = lines(b.a, COL_W - 40.0)
	var h := (la.size() + l.size() if stack else maxi(la.size(), l.size())) * LH + 12.0
	var it := _item("row", h, func(x, y):
		var hot := hit(Rect2(x - 8, y, COL_W + 16, h), open.bind(to)) if to != "" else false
		if hot: draw_rect(Rect2(x - 8, y, COL_W + 16, h), Color(0.06, 0.3, 0.5, 0.09))
		draw_line(Vector2(x, y + h), Vector2(x + COL_W, y + h), Color("d9d1bd"), 1.5); if first: draw_line(Vector2(x, y), Vector2(x + COL_W, y), Color("d9d1bd"), 1.5)
		put(la, x, y + 6, FS, INK); put(l, x + (28.0 if stack else aw), y + 6 + (la.size() * LH if stack else 0.0), FS, SOFT if stack else INK)
		if to != "": UiKit.tri(self, Vector2(x + COL_W - 10, y + h * 0.5), 8.0, 90.0, SOFT))
	if first: it.gap = 10.0
	return it

func _link(b: Dictionary, before: Dictionary) -> Dictionary:
	var why := lines(b.why, COL_W - 76.0) if b.get("why", "") != "" else []; if b.has("find") and why.size() > 1: why = [why[0]]; why[0].append(["…", "", why[0][-1][2] + why[0][-1][3], 20.0])
	var h := 46.0 + (why.size() * 32.0 + 8.0 if not why.is_empty() else 0.0); var c := Book.colour(b.to); if b.has("level"): c = [Color("b8352f"), Color("c08a16"), Color("2f6f9f")][clampi(b.level, 0, 2)]
	var it := _item("link", h, func(x, y):
		var r := Rect2(x, y, COL_W, h); var hot := hit(r, open.bind(b.to)); UiKit.box(self, r, Color.WHITE if hot else Color("fdfaf2"), 8, c if hot else Color("d3c9b1"), 2); UiKit.box(self, Rect2(x, y, 10, h), c, 5)
		fit(Rect2(x + 28, y, COL_W - 76, 46), Book.title(b.to), FS, INK, UiKit.LEFT, true); UiKit.tri(self, Vector2(x + COL_W - 26, y + 23), 9.0, 90.0, c)
		put(why, x + 28, y + 42, 24, SOFT, 32.0))
	it.gap = 8.0 if before.get("k", "") == "link" else 18.0
	return it

func _facts(b: Dictionary, x: float, y: float) -> void:
	var a := [["Kind", "Major" if b.large else "Minor"], ["Points", "none" if b.points <= 0 else "up to %d" % b.points], ["Full points", "-" if b.points <= 0 else "within " + _span(b.par)]]; var w := [150.0, 180.0, 290.0]
	for i in 3:
		var r := Rect2(x, y, w[i], 64); UiKit.box(self, r, Color("ece5d3"), 8); fit(Rect2(x + 14, y + 4, w[i] - 20, 26), a[i][0], 20, SOFT); fit(Rect2(x + 14, y + 30, w[i] - 20, 30), a[i][1], 24, Color("b8352f") if i == 0 and b.large else INK, UiKit.LEFT, true); x += w[i] + 6.0

static func _span(s: float) -> String: return "%d seconds" % int(s) if s < 100.0 else "%s minutes" % str(snappedf(s / 60.0, 0.5)).trim_suffix(".0")

func _button(r: Rect2, t: String, f: Callable, bg := Color("fdfaf2"), fg := INK, on := true) -> void:
	var hot := hit(r, f) if on else false; UiKit.box(self, r, bg.lightened(0.12) if hot else bg, 10, Color(fg, 0.35 if on else 0.12), 2); fit(r.grow_individual(-12, 0, -12, 0), t, FS, fg if on else Color(fg, 0.35), UiKit.CENTER, true)

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	_hits.clear(); draw_set_transform(_off(), 0.0, Vector2.ONE * _scale()); var col := Book.colour(page_id)
	UiKit.box(self, Rect2(16, 14, 1500, 976), Color(0, 0, 0, 0.35), 24); UiKit.box(self, Rect2(10, 6, 1500, 976), COVER, 22, COVER.lightened(0.18), 2)
	_tabs()
	for i in 4: UiKit.box(self, Rect2(38 + i * 2, 96 + i * 2, 1444 - i * 4, 824), PAPER.darkened(0.16 - i * 0.035), 6)
	for x0 in [40.0, 764.0]: draw_rect(Rect2(x0, 98, 716, 814), PAPER)
	for i in 14:        # the paper bends towards the rings
		var a := 0.075 * pow(1.0 - i / 14.0, 2.0); draw_rect(Rect2(756.0 - (i + 1) * 5.0, 98, 5, 814), Color(0.2, 0.15, 0.05, a)); draw_rect(Rect2(764.0 + i * 5.0, 98, 5, 814), Color(0.2, 0.15, 0.05, a))
	draw_rect(Rect2(756, 98, 8, 814), COVER.darkened(0.35))
	for y in [190.0, 400.0, 610.0, 820.0]: _ring(y)
	_head(col); _body(); _foot()
	if _turn < 1.0: _sheet()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ring(y: float) -> void:
	for x in [738.0, 782.0]: draw_circle(Vector2(x, y), 7.5, Color("3a3328"), true, -1, true)
	draw_arc(Vector2(760, y + 1), 23, PI * 1.02, PI * 1.98, 28, Color(0, 0, 0, 0.35), 11.0, true); draw_arc(Vector2(760, y - 3), 23, PI, TAU, 28, Color("8f9aa1"), 9.0, true); draw_arc(Vector2(760, y - 5), 23, PI * 1.12, PI * 1.6, 20, Color("eef3f5"), 3.0, true)

func _tabs() -> void:
	var ch: String = Book.page(page_id).get("chapter", "start"); var y := 104.0; var st := tab_step(); var h := st - 7.0
	for c in Book.CHAPTERS:
		var on: bool = c[0] == ch and not searching; var r := Rect2(1470, y, 124 if on else 114, h); var hot := hit(Rect2(1484, y, r.size.x - 14, h), open.bind("c_" + c[0]))
		UiKit.box(self, r, (c[2] as Color).lightened(0.14 if hot or on else 0.0), 12, Color(1, 1, 1, 0.5 if on else 0.12), 2); var l := UiKit.wrap(c[1], 98, 21, true)
		for i in l.size(): fit(Rect2(1485, y + h * 0.5 - l.size() * 14 + i * 28, r.size.x - 17, 28), l[i], 21, Color.WHITE, UiKit.CENTER, true)
		y += st
## The tabs share the edge of the book, however many chapters it has
static func tab_step() -> float: return minf(115.0, 944.0 / Book.CHAPTERS.size())

func _head(col: Color) -> void:
	fit(Rect2(48, 26, 400, 50), "TOWER GUIDEBOOK", 28, Color("f1ead8"), UiKit.LEFT, true)
	var s := Rect2(470, 26, 430, 50); var hot := hit(s, search_on); UiKit.box(self, s, Color.WHITE if searching or hot else Color("e8edf0"), 25, UiKit.ACCENT if searching else Color(0, 0, 0, 0), 3)
	draw_arc(Vector2(498, 48), 9, 0, TAU, 24, SOFT, 3.0, true); draw_line(Vector2(505, 55), Vector2(512, 62), SOFT, 4.0, true)
	fit(Rect2(526, 26, 360, 50), (query + ("|" if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.5 else "")) if searching else "Search", FS, INK if searching else SOFT)
	var bad := _bad(); _button(Rect2(918, 26, 340, 50), "What is wrong now?", open.bind("now"), Color("b8352f") if bad else Color("2e5f54"), Color.WHITE)
	_button(Rect2(1276, 26, 110, 50), "Back", back, COVER.lightened(0.12), Color.WHITE, not _back.is_empty()); _button(Rect2(1400, 26, 92, 50), "Close", close, COVER.lightened(0.12), Color.WHITE)
	if spread == 0:
		var p := Book.page(page_id); var ch := ""
		for c in Book.CHAPTERS: if c[0] == p.chapter: ch = c[1]
		if searching: ch = "Search"
		fit(Rect2(COL_X[0], TOP - 26, COL_W, 28), ch.to_upper() if not page_id.begins_with("c_") or searching else "CHAPTER", 20, col, UiKit.LEFT, true)
		fit(Rect2(COL_X[0], TOP + 4, COL_W, 50), "Results" if searching and query != "" else "Search the book" if searching else p.title, 36, INK, UiKit.LEFT, true); draw_rect(Rect2(COL_X[0], TOP + 64, 90, 6), col)

func _bad() -> bool: return Book.now().any(func(x): return x.level <= 1)

func _body() -> void:
	for side in 2:
		var i := spread * 2 + side
		if i >= cols.size(): _empty(side); continue
		for it in cols[i]: (it.draw as Callable).call(COL_X[side], it.y)

func _empty(side: int) -> void:      ## lines to write on, like in a real binder
	if side == 1:
		fit(Rect2(COL_X[1], TOP, COL_W, 30), "My notes", FS, Color("b9ae95"))
		for i in 17: draw_line(Vector2(COL_X[1], TOP + 74 + i * 38.0), Vector2(COL_X[1] + COL_W, TOP + 74 + i * 38.0), Color("e3dac5"), 1.5)

func _foot() -> void:
	var o := Book.order(); var n: int = o.find(page_id) + 1
	if not searching: fit(Rect2(COL_X[0], 876, 300, 28), "Page %d" % n, 20, SOFT); fit(Rect2(COL_X[1] + COL_W - 300, 876, 300, 28), "" if spreads() < 2 else "Sheet %d of %d" % [spread + 1, spreads()], 20, SOFT, UiKit.RIGHT)
	_button(Rect2(48, 928, 170, 46), "Previous", prev, COVER.lightened(0.12), Color.WHITE, spread > 0 or (n > 1 and not searching)); _button(Rect2(1312, 928, 170, 46), "Next", next, COVER.lightened(0.12), Color.WHITE, spread + 1 < spreads() or (n < o.size() and not searching))
	fit(Rect2(240, 928, 1050, 46), "Escape ends the search. Enter opens the first page." if searching else "Arrow keys turn the pages. Escape closes the book.", 20, Color("b7c6cf"), UiKit.CENTER)

## the sheet that is being turned: it narrows towards the rings and widens on the other side
func _sheet() -> void:
	var k := smoothstep(0.0, 1.0, _turn); var c := cos(k * PI) * _turn_dir; var w := 716.0 * absf(c); var lift := 26.0 * sin(k * PI); var x := 764.0 if c > 0.0 else 756.0 - w; var far := x + w if c > 0.0 else x; var near := 764.0 if c > 0.0 else 756.0
	draw_colored_polygon(PackedVector2Array([Vector2(near, 98), Vector2(far, 98 - lift), Vector2(far, 912 + lift * 0.4), Vector2(near, 912)]), PAPER.darkened(0.04 + 0.10 * sin(k * PI)))
	for i in 12: var s := far + (i + 1) * 5.0 * signf(c); draw_line(Vector2(s, 98), Vector2(s, 912), Color(0, 0, 0, 0.09 * (1.0 - i / 12.0) * sin(k * PI)), 5.0)
