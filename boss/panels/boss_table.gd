class_name BossTable
extends RefCounted
## A table on the glass, the same on every screen of the boss: a thin row of headings, headlines for groups, and under them rows of cells that lose no word (a long one gets a second line, and
## its row gets higher). What does not go on the glass is one touch away ("4 more").
##   var t := BossTable.new([["", 44], ["What", 0], ["Where", 120], ["Since", 70, 22, true]])        [heading, width (0 = the rest), size of its letters, bold, right]
##   t.draw(self, Rect2(...), rows)      rows: {"group": "Needs you", "col": ...}  or  {"cells": ["", "The lift stands still", "Lift", "16:30"], "cols": {3: UiKit.ON}, "mark": incident, "on": bool, "f": Callable}
## A cell may also be ["The lift stands still", "Lift, between 6 and 7"]: a second thing in small letters below the first.

const HEAD := 30.0
const GROUP := 34.0
const GAP := 14.0                        ## between two columns
var cols: Array
var row := 44.0                          ## the least height of a row
var size := 22                           ## letters of a cell, when its column says nothing
var pad := 8.0                           ## above and below the words of a row, together
var from := 0
var places := {}                         ## name of a group -> where its rows stand (the frame of the first evening points at it)
var at := {}                             ## "id" of a row -> its Rect2, for what lies on top of it
var _on := -2                            ## the row that was lit last time: when another one is, the table goes there

func _init(c: Array) -> void: cols = c
func _widths(w: float) -> Array:
	var left := w - GAP * (cols.size() - 1); var free := 0
	for c: Array in cols: left -= c[1]; free += 1 if c[1] == 0 else 0
	return cols.map(func(c: Array) -> float: return float(c[1]) if c[1] != 0 else left / free)
func _size(n: int) -> int: return cols[n][2] if cols[n].size() > 2 else size
func _bold(n: int) -> bool: return cols[n].size() > 3 and cols[n][3]
func height(q: Dictionary, ws: Array) -> float:
	if q.has("group"): return GROUP
	var h: float = q.get("h", row)
	for n in q.cells.size():
		var two: bool = q.cells[n] is Array; var t: String = q.cells[n][0] if two else q.cells[n]; if t == "": continue
		var under := _tall(q.cells[n][1], ws[n], SUB, false) if two else 0.0; h = maxf(h, _tall(t, ws[n], _size(n), _bold(n), h - pad + 2.0 - under) + under + pad)
	return h
var _known := {}                         ## [cells, least height] -> height: the same words in the same columns are as high as last time
var _for := 0                            ## the columns and letters for which that holds
func _heights(rows: Array, ws: Array) -> Array:
	var now := hash([ws, cols, size, pad]); if now != _for or _known.size() > 300: _for = now; _known.clear()
	return rows.map(func(q: Dictionary) -> float:
		if q.has("group"): return GROUP
		var k := [q.cells, q.get("h", row)]; var h: float = _known.get(k, -1.0); if h < 0.0: h = height(q, ws); _known[k] = h
		return h)
const SUB := 20                          ## the small letters below
static func _tall(t: String, w: float, sz: int, bold: bool, h := 0.0) -> float:
	if t == "": return 0.0
	var l := BossPanel.lay(t, w, h, sz, bold); if l.is_empty(): l = BossPanel.lay(t, w, 200.0, sz, bold)
	return l[0] * l[1].size() * BossPanel.LINE_H if not l.is_empty() else sz * BossPanel.LINE_H
## Draws the rows into r and returns the y below the last one
func draw(p: BossPanel, r: Rect2, rows: Array) -> float:
	var x := r.position.x + BossPanel.PAD; var ws := _widths(r.size.x - BossPanel.PAD * 2.0); var y := r.position.y; places.clear(); at.clear()
	if cols.any(func(c: Array) -> bool: return c[0] != ""):
		var cx := x; for n in cols.size(): p.put(cx, y, ws[n], HEAD, cols[n][0], 19, UiKit.FAINT, false, _al(n)); cx += ws[n] + GAP
		y += HEAD; UiKit.hline(p, r.position.x, r.end.x, y)
	var hs := _heights(rows, ws); var room := r.end.y - y; var all: float = hs.reduce(func(a: float, h: float) -> float: return a + h, 0.0)
	var more := all > room + 1.0; if more: room -= 46.0
	var last := 0; var s := 0.0; for n in range(rows.size() - 1, -1, -1): s += hs[n]; last = n; if s > room: last = n + 1; break
	if not more: last = 0
	from = clampi(from, 0, last); var on := -1; for n in rows.size(): if rows[n].get("on", rows[n].get("see", false)): on = n      # "see": it has to be on the glass, without a frame
	if on != _on: _on = on; if on >= 0 and more: from = _show(on, hs, room, last)
	var n := from; var end := y + room; var group := ""
	while n < rows.size() and y + hs[n] <= end + 1.0:
		var q: Dictionary = rows[n]; var b := Rect2(r.position.x, y, r.size.x, hs[n]); y += hs[n]; n += 1
		if q.has("group"):
			group = q.group; p.draw_rect(b, UiKit.UP); p.put(x, b.position.y, b.size.x - 30.0, GROUP, group, 21, q.get("col", UiKit.DIM), true); if q.has("note"): p.put(x, b.position.y, b.size.x - BossPanel.PAD * 2.0, GROUP, q.note, 20, UiKit.DIM, false, UiKit.RIGHT)
			places[group] = Rect2(b.position.x, b.end.y, b.size.x, 0.0); continue
		if places.has(group): places[group] = places[group].merge(b)
		if q.has("id"): at[q.id] = b
		var f: Callable = q.get("f", Callable()); var hot := f.is_valid() and p.touch(b, f); if q.get("on", false) or hot: p.draw_rect(b, UiKit.UP2 if q.get("on", false) else UiKit.UP)
		UiKit.hline(p, b.position.x, b.end.x, b.end.y); if q.has("dot"): p.draw_rect(Rect2(x, b.get_center().y - 5.0, 11, 11), q.dot)
		var cx := x
		for c in q.cells.size():
			var cr := Rect2(cx, b.position.y + 1.0, ws[c], b.size.y - 2.0); cx += ws[c] + GAP
			if c == 0 and q.get("mark", {}) is Dictionary and not q.get("mark", {}).is_empty(): p.mark(Vector2(cr.position.x + 15.0, cr.get_center().y), q.mark)
			if q.cells[c] is Array:
				var under := _tall(q.cells[c][1], ws[c], SUB, false); var over := _tall(q.cells[c][0], ws[c], _size(c), _bold(c), cr.size.y - 6.0 - under); var cy := cr.get_center().y - (over + under) * 0.5
				p.fit(cr.position.x, cy, cr.size.x, over, q.cells[c][0], _size(c), q.get("cols", {}).get(c, UiKit.TEXT), _bold(c)); p.fit(cr.position.x, cy + over, cr.size.x, under, q.cells[c][1], SUB, UiKit.DIM)
			elif q.cells[c] != "": p.fit(cr.position.x, cr.position.y, cr.size.x, cr.size.y, q.cells[c], _size(c), q.get("cols", {}).get(c, UiKit.TEXT), _bold(c), _al(c))
		if q.get("on", false): p.draw_rect(b.grow(-1.5), UiKit.ON, false, 2.0)
	if more:
		var rest := rows.slice(n).filter(func(q: Dictionary) -> bool: return not q.has("group")).size(); var by := r.end.y - 42.0
		if from > 0: p.button(Rect2(r.end.x - 324.0, by, 150, 38), "Back up", func() -> void: from = 0, {"sz": 21})
		if rest > 0: var step := maxi(1, n - from - 1); p.button(Rect2(r.end.x - 164.0, by, 150, 38), "%d more" % rest, func() -> void: from += step, {"sz": 21})
	return y
func _al(n: int) -> HorizontalAlignment: return UiKit.RIGHT if cols[n].size() > 4 and cols[n][4] else UiKit.LEFT
func _show(on: int, hs: Array, room: float, last: int) -> int:
	if on < from: return on if on > 1 else 0
	var f := from; while f < last and hs.slice(f, on + 1).reduce(func(a: float, h: float) -> float: return a + h, 0.0) > room: f += 1
	return f
