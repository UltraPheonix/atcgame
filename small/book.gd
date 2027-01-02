class_name SmallBook
extends Control
## The account book of the small airport, written by hand: on the left what came in and went out today, on the right what the last days left over.

const W := 672.0          ## one page; the picture is two pages wide
const H := 480.0
const INK := Color("232a4a"); const RED := Color("a5281f"); const PRINT := Color("7d8f8b"); const RULE := Color(0.42, 0.56, 0.62, 0.45)
var st: SmallStation
var hand: Font = load("res://assets/fonts/Kalam-Regular.ttf")
var type: Font = load("res://assets/fonts/B612-Regular.ttf")
var _wait := 0.0

func _init() -> void: clip_contents = true
func _process(d: float) -> void:
	_wait -= d; if _wait < 0.0: _wait = 1.5; queue_redraw()
## Nobody writes dead straight: every word sits a hair off its line, always the same one.
func _pen(x: float, y: float, s: String, size_ := 21, c := INK, right := false) -> void:
	var k := hash(s + str(int(y))); var w := hand.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x; draw_set_transform(Vector2((x - w if right else x) + float(k % 5) - 2.0, y + float(k / 7 % 3) - 1.0) * _k, (float(k / 31 % 9) - 4.0) * 0.0016, _k); draw_string(hand, Vector2.ZERO, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, c); draw_set_transform(Vector2.ZERO, 0.0, _k)
func _print(x: float, y: float, s: String, size_ := 11) -> void: draw_string(type, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, PRINT)
func _cut(s: String, w: float, size_ := 21) -> String:
	if hand.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x <= w: return s
	while s.length() > 3 and hand.get_string_size(s + "..", HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > w: s = s.left(-1)
	return s.strip_edges() + ".."
var _k := Vector2.ONE
static func sum(v: float) -> String: return ("-" if v < 0.0 else "") + preload("res://career/ledger.gd").money(absf(v))

func _draw() -> void:
	_k = size / Vector2(W * 2.0, H); draw_set_transform(Vector2.ZERO, 0.0, _k); draw_rect(Rect2(0, 0, W * 2.0, H), Color("efe8d2"))
	for p in 2:
		var x := p * W; for i in 15: draw_line(Vector2(x + 26, 84 + i * 26), Vector2(x + W - 26, 84 + i * 26), RULE, 1.0)
		draw_line(Vector2(x + 84, 62), Vector2(x + 84, 448), Color(0.72, 0.30, 0.26, 0.35), 1.0); draw_line(Vector2(x + W - 138, 62), Vector2(x + W - 138, 448), Color(0.72, 0.30, 0.26, 0.35), 1.0)
	for i in 14: draw_rect(Rect2(W - 14 + i, 0, 1, H), Color(0.25, 0.20, 0.12, 0.012 * i)); draw_rect(Rect2(W + 14 - i, 0, 1, H), Color(0.25, 0.20, 0.12, 0.012 * i))      # the shadow in the fold
	var s := st if st != null else SmallStation.it; if s == null or s.co == null: return
	if s.carefree: _flights(s); return
	_today(s); _pay(s)

func _today(s: SmallStation) -> void:
	_pen(34, 50, s.co.calendar.date_text(), 27); _print(40, 76, "time"); _print(96, 76, "what"); _print(W - 130, 76, "dollars")
	var l: Array = s.co.s.today; var y := 104.0; var all := 0
	for q: Dictionary in l: all += int(q.amount)
	for q: Dictionary in l.slice(-11): _pen(36, y, str(q.t).left(5), 18); _pen(96, y, _cut(str(q.text), W - 250)); _pen(W - 40, y, sum(q.amount), 21, RED if q.amount < 0 else INK, true); y += 26.0
	if l.is_empty(): _pen(96, y, "Nothing yet")
	_pen(96, 442, "So far today", 23); draw_line(Vector2(W - 134, 420), Vector2(W - 34, 418), INK, 1.5); _pen(W - 40, 442, sum(all), 23, RED if all < 0 else INK, true)

## Free play: a log book. Who came and went today on the left, the last days on the right.
func _flights(s: SmallStation) -> void:
	_pen(34, 50, s.co.calendar.date_text(), 27); _print(40, 76, "time"); _print(96, 76, "who"); _print(W - 130, 76, "on time"); var y := 104.0
	for q: Dictionary in s.field.moves.slice(-12): _pen(36, y, str(q.clock).left(5), 18); _pen(96, y, "%s %s" % [q.callsign, "landed" if q.landing else "took off"]); _pen(W - 40, y, "yes" if q.on_time else "late", 21, INK if q.on_time else RED, true); y += 26.0
	if s.field.moves.is_empty(): _pen(96, y, "Nobody yet")
	_pen(W + 34, 50, "The last days", 27); _print(W + 40, 76, "planes"); _print(W + 96, 76, "day"); y = 104.0; var l: Array = s.co.s.history.slice(-12)
	for q: Dictionary in l: _pen(W + 40, y, str(int(q.movements))); _pen(W + 96, y, _cut(s.co.calendar.date_text(int(q.day)), W - 130)); y += 26.0
	if l.is_empty(): _pen(W + 96, y, "This is the first one")

## The last days, one line each. Nobody else works here: what is left over is his.
func _pay(s: SmallStation) -> void:
	_pen(W + 34, 50, "The last days", 27); _print(W + 40, 76, "planes"); _print(W + 96, 76, "day"); _print(W * 2.0 - 130, 76, "left over"); var y := 104.0; var l: Array = s.co.s.history.slice(-9)
	for q: Dictionary in l: _pen(W + 40, y, str(int(q.movements))); _pen(W + 96, y, _cut(s.co.calendar.date_text(int(q.day)), W - 250)); _pen(W * 2.0 - 40, y, sum(q.income - q.costs), 21, RED if q.income < q.costs else INK, true); y += 26.0
	if l.is_empty(): _pen(W + 96, y, "This is the first one")
	_pen(W + 96, 416, "In the bank", 21); _pen(W * 2.0 - 40, 416, sum(s.co.s.cash), 21, INK if s.co.s.cash >= 0 else RED, true); var owed: int = s.co.bank.debt()
	if owed > 0: _pen(W + 96, 442, "I owe the bank", 21, RED); _pen(W * 2.0 - 40, 442, sum(owed), 21, RED, true)
