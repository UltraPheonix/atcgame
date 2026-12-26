extends "res://inquiry/ink.gd"
## The finding, written out: what happened, how it came to it step by step, what the crews saw, what would have prevented it, whose part it was, what it costs.
const WHO := [["you", "You", UiKit.ACCENT], ["colleague", "A colleague", Color("4f8fb8")], ["crew", "The crew", Color("a9bcc6")], ["equipment", "Equipment", UiKit.WARN], ["chance", "Chance", UiKit.FAINT]]

static func money(v: int) -> String:
	var s := str(absi(v)); var o := ""
	while s.length() > 3: o = "," + s.right(3) + o; s = s.left(-3)
	return ("-" if v < 0 else "") + "$" + s + o

static func kind_color(k: String) -> Color:
	return {"order": UiKit.ACCENT, "missing": UiKit.ACCENT, "alert": UiKit.ALERT, "equipment": UiKit.WARN}.get(k, Color("a9bcc6"))

func _head(s: String) -> void:
	y += 26.0; line(Vector2(0, y), Vector2(size.x, y), UiKit.LINE); y += 16.0
	para(0, size.x, s, 19, UiKit.TEXT, true); y += 6.0

func write(f: Dictionary, w: float) -> void:
	size.x = w; custom_minimum_size.x = w; clear()
	para(0, w, f.headline, 19, UiKit.TEXT, false, 1.45); y += 8.0
	para(0, w, f.verdict, 17, UiKit.DIM)
	_head("How it came to this")
	_chain(f.chain, w)
	if not f.saw.is_empty():
		_head("What the crews saw")
		for s in f.saw:
			if s.callsign != "": put(0, 0, s.callsign, 16, UiKit.DIM, true); y += 25.0
			para(0, w, s.text, 17); y += 8.0
	if not f.prevent.is_empty():
		_head("What would have prevented it")
		for p in f.prevent:
			dot(Vector2(7, y + 13), 4.0, UiKit.GOOD); para(26, w - 26, p.text, 17)
			if p.until < INF and p.before > 1.0: para(26, w - 26, "Possible until %s, %s before." % [p.clock, preload("res://inquiry/finding.gd").secs(p.before)], 15, UiKit.DIM)
			y += 9.0
	_head("Whose part it was")
	_shares(f.shares, w)
	_head("What it costs")
	_costs(f.cost, w)
	if f.lesson != "":
		_head("For next time"); para(0, w, f.lesson, 18, UiKit.TEXT, false, 1.45)
	finish_page(30.0)

func _chain(chain: Array, w: float) -> void:
	var nodes := []
	for i in chain.size():
		var e: Dictionary = chain[i]; var top := y; var x := 128.0
		if e.root: y += 12.0; put(x, 0, "The cause", 15, UiKit.WARN, true); y += 23.0
		var row := y; var col := kind_color(e.kind)
		put(0, 1, e.clock, 15, UiKit.DIM, false, true); nodes.append([Vector2(101, row + 13), col, e, i])
		para(x, w - x - 8, e.text, 17, UiKit.TEXT, e.root)
		if e.sub != "": y += 1.0; para(x, w - x - 8, e.sub, 15, UiKit.DIM)
		if e.root: y += 10.0; rect(Rect2(x - 14, top + 3, w - x + 14, y - top - 5), Color(0.24, 0.17, 0.05, 0.42), 6, Color(UiKit.WARN, 0.45), true)
		link(Rect2(-8, (top if not e.root else top + 3) - 3, w + 8, y - top + 4), i)
		y += 13.0
	for i in nodes.size() - 1: line(nodes[i][0] + Vector2(0, 14), nodes[i + 1][0] - Vector2(0, 14), UiKit.LINE2, 1.5)
	for n in nodes: _node(n[0], n[1], n[2], n[3])

func _node(p: Vector2, col: Color, e: Dictionary, i: int) -> void:
	var c := UiKit.WARN if e.root else col
	if e.kind == "missing": dot(p, 10.5, UiKit.BG); dot(p, 10.5, c, 2.0)
	else: dot(p, 11.0, c)
	var s := str(i + 1); var w := UiKit.width(s, 14, true)
	ops.append(["t", p + Vector2(-w * 0.5, 5.0), s, 14, c if e.kind == "missing" else Color("06121a"), true, false])

func _shares(sh: Dictionary, w: float) -> void:
	var x := 0.0; var list := WHO.filter(func(q): return sh.get(q[0], 0.0) >= 0.02); var sum := 0.0
	for q in list: sum += sh[q[0]]
	if sum <= 0.0: return
	y += 4.0
	for q in list:
		var ww: float = (w - 3.0 * (list.size() - 1)) * sh[q[0]] / sum
		rect(Rect2(x, y, ww, 14), q[2], 3); x += ww + 3.0
	y += 26.0; x = 0.0
	for q in list:
		var s := "%s %d%%" % [q[1], roundi(sh[q[0]] / sum * 100.0)]; var ww := UiKit.width(s, 16) + 42.0
		if x + ww - 20.0 > w: x = 0.0; y += 26.0
		dot(Vector2(x + 6, y + 12), 5.0, q[2]); put(x + 18, 0, s, 16, UiKit.TEXT); x += ww
	y += 26.0

func _costs(c: Dictionary, w: float) -> void:
	for l in c.lines:
		put(0, 0, l[0], 17, UiKit.TEXT); put(w, 0, money(-l[1]), 17, UiKit.TEXT, false, true, true); y += 28.0
	y += 4.0; line(Vector2(0, y), Vector2(w, y), UiKit.LINE); y += 8.0
	put(0, 0, "In all", 18, UiKit.TEXT, true); put(w, 0, money(c.money), 18, UiKit.TEXT, true, true, true); y += 30.0
	put(0, 0, "Reputation", 17, UiKit.TEXT); put(w, 0, "%.1f" % c.reputation, 17, UiKit.TEXT, false, true, true); y += 27.0
