class_name SmallNight
extends CanvasLayer
## Lying down in the small tower: the eyes close, and by the light of the bedside lamp the day is written into a diary. Any key turns the page to the next morning.
## The picture is black meanwhile, so that the page covers nothing.

const PAGE := Vector2(860, 900)
var out := {}                            ## what the evening brought (SmallStation.close_day)
var st: Node                             ## who keeps the day: small/station.gd, or career/firm.gd at the big airport
var open := false                        ## the page can be read
var _dark := 0.0
var _up := false
var _read := 0.0
var _black: ColorRect
var _page: Control
var hand: Font = load("res://assets/fonts/Kalam-Regular.ttf")
var type: Font = load("res://assets/fonts/B612-Regular.ttf")
const INK := Color("2a2f4c"); const RED := Color("9a2c22"); const GREEN := Color("2d6440")
signal woke

func _init() -> void: layer = 90; name = "Night"; process_mode = Node.PROCESS_MODE_ALWAYS
func begin(s: Node) -> SmallNight: st = s; return self
func _ready() -> void:
	_black = ColorRect.new(); _black.color = Color(0, 0, 0, 0); _black.set_anchors_preset(Control.PRESET_FULL_RECT); _black.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(_black)
	_page = Control.new(); _page.set_anchors_preset(Control.PRESET_FULL_RECT); _page.mouse_filter = Control.MOUSE_FILTER_IGNORE; _page.draw.connect(_draw_page); _page.modulate.a = 0.0; add_child(_page)
func _process(d: float) -> void:
	_dark = clampf(_dark + (d / 1.5 if not _up else -d / 1.8), 0.0, 1.0); _black.color.a = smoothstep(0.0, 1.0, _dark)
	if not _up and _dark >= 1.0 and out.is_empty(): out = st.close_day(); _page.queue_redraw()
	if not out.is_empty() and not _up: _read += d; _page.modulate.a = clampf((_read - 0.4) / 0.9, 0.0, 1.0); open = _read > 1.0
	if _up: _page.modulate.a = move_toward(_page.modulate.a, 0.0, d * 2.5); if _dark <= 0.0: queue_free()
func _input(e: InputEvent) -> void:
	if _up: return
	get_viewport().set_input_as_handled()
	if open and (e is InputEventKey and e.pressed and not e.echo or e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT): up()
func up() -> void: _up = true; woke.emit()

func _money(v: float) -> String: return ("-" if v < 0.0 else "") + preload("res://career/ledger.gd").money(absf(v))
var _k := 1.0
var _o := Vector2.ZERO
func _pen(x: float, y: float, s: String, size_ := 27, c := INK, right := false) -> void:
	var h := hash(s + str(int(y))); var w := hand.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x; _page.draw_set_transform(_o + Vector2((x - w if right else x) + float(h % 5) - 2.0, y + float(h / 7 % 3) - 1.0) * _k, (float(h / 31 % 9) - 4.0) * 0.0014, Vector2.ONE * _k); _page.draw_string(hand, Vector2.ZERO, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, c); _page.draw_set_transform(_o, 0.0, Vector2.ONE * _k)
## Breaks a sentence into lines that fit and writes them. Returns where the next line goes.
func _write(x: float, y: float, s: String, w: float, size_ := 27, c := INK) -> float:
	var l := ""; for q: String in s.split(" "):
		if l != "" and hand.get_string_size(l + " " + q, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > w: _pen(x, y, l, size_, c); y += 36.0; l = q
		else: l = q if l == "" else l + " " + q
	_pen(x, y, l, size_, c); return y + 36.0

## The sentences of the day, the most important first: [text, colour]
func words() -> Array:
	var o := []; var n: int = out.movements
	if n == 0: o.append(["Nobody came today.", INK])
	else: o.append(["%d plane%s came or left, %d of them on time." % [n, "" if n == 1 else "s", out.on_time.ok], INK])
	for h: Dictionary in out.highlights: o.append([h.text + ("" if str(h.text).ends_with(".") else "."), GREEN if h.good else RED])
	if int(out.left) > 0: o.append(["%d more wanted to land, but I had gone to bed." % out.left, RED])
	for c: Dictionary in out.contracts: o.append(["%s %s." % [c.party, str(c.text).trim_suffix(".")], GREEN if c.good else RED])
	var g: Dictionary = out.get("other", {}); if not g.is_empty(): o.append(["The big airport %s %s." % ["sent me" if g.net >= 0 else "cost me", _money(absi(int(g.net)))], GREEN if g.net >= 0 else RED])
	for p: Dictionary in out.projects: o.append(["The builders are done: %s." % (str(p.name).left(1).to_lower() + str(p.name).substr(1)), GREEN])
	for b: String in out.bank: o.append([b, RED])
	for e: Dictionary in out.equipment: o.append([str(e.text) + ("" if str(e.text).ends_with(".") else "."), GREEN if e.good else RED])
	return o

func _draw_page() -> void:
	if out.is_empty(): return
	var v := _page.get_viewport_rect().size; _k = minf(v.y / (PAGE.y + 110.0), v.x / (PAGE.x + 80.0)); _o = Vector2((v.x - PAGE.x * _k) * 0.5, (v.y - 70.0 * _k - PAGE.y * _k) * 0.5); _page.draw_set_transform(_o, 0.0, Vector2.ONE * _k)
	_page.draw_rect(Rect2(0, 0, PAGE.x, PAGE.y), Color("d9cba6"))          # paper by the light of a small lamp: brighter above on the left, darker towards the edges
	for i in 26: _page.draw_rect(Rect2(i * 7.0, i * 7.5, PAGE.x - i * 14.0, PAGE.y - i * 15.0), Color(1.0, 0.93, 0.76, 0.030))
	for i in 20: _page.draw_line(Vector2(50, 150 + i * 36.0), Vector2(PAGE.x - 50, 150 + i * 36.0), Color(0.35, 0.45, 0.55, 0.28), 1.5)
	_pen(56, 92, str(out.date), 44); var y := 144.0
	for w: Array in words().slice(0, 9): if y < 500.0: y = _write(56, y, w[0], PAGE.x - 120, 27, w[1])
	y = maxf(y + 22.0, 432.0)
	y = _sums(y) if not out.get("free", false) else _count(y)
	var r: float = out.rep_after - out.rep_before; y = _write(56, y + 10, ("People speak better of this airport than yesterday." if r > 1.5 else "People like what they see here." if r > 0.2 else "Nobody speaks about this airport." if r > -0.3 else "People begin to talk about this airport, and not kindly."), PAGE.x - 120, 27, GREEN if r > 0.2 else INK if r > -0.3 else RED)
	var t: String = out.get("wake", "Press any key to wake up. It is %s." % st.co.calendar.date_text()); var s := 26; _page.draw_string(type, Vector2((PAGE.x - type.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x) * 0.5, PAGE.y + 58), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(0.78, 0.74, 0.66))
## What the day has earned, and what is in the bank.
func _sums(y: float) -> float:
	var m: Dictionary = out.money; _pen(56, y, "Came in"); _pen(PAGE.x - 60, y, _money(m.income), 27, INK, true); y += 36.0; _pen(56, y, "Went out"); _pen(PAGE.x - 60, y, _money(m.costs), 27, INK, true); _page.draw_line(Vector2(PAGE.x - 230, y + 9), Vector2(PAGE.x - 52, y + 7), INK, 2.0); y += 40.0
	_pen(56, y, "Left over", 31, GREEN if m.net >= 0 else RED); _pen(PAGE.x - 60, y, _money(m.net), 31, GREEN if m.net >= 0 else RED, true); y += 46.0
	_pen(56, y, "In the bank"); _pen(PAGE.x - 60, y, _money(out.cash_after), 27, INK if out.cash_after >= 0 else RED, true); y += 36.0; var owe: int = st.co.bank.debt(); if owe > 0: _pen(56, y, "I still owe the bank"); _pen(PAGE.x - 60, y, _money(owe), 27, INK, true); y += 36.0
	return y
## Free play: nobody counts the money, only the planes.
func _count(y: float) -> float:
	_pen(56, y, "Planes on this island so far"); _pen(PAGE.x - 60, y, str(int(out.get("all", 0))), 27, INK, true); return y + 46.0
