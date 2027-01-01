class_name BossPanel
extends PanelCommon
## Base of the twelve screens on the desk of the boss: his brain, his hand, a top line that can be read from the chair, colours of an incident, and what one can touch:
## touch() a row or a thing on a map, button() something that is done, tabs() the pages. The number keys press the buttons that show a number, E and Q walk through the list of the screen.

const K := 1.2                           ## top line, against a station screen
const TOP := 60.0
const S := 31                            ## what has to be read from the chair
const M := 28
const C := 24                            ## captions, facts one leans in for
const PAD := 18.0
const LOOSE := ["the", "a", "an", "and", "or", "with", "of", "to", "in", "at", "on", "by", "for", "from", "is", "are", "have", "has", "that", "who", "both", "its", "their", "your", "until", "about", "into", "over", "no", "not", "than", "as", "it", "they", "will", "can", "be", "when", "while", "if", "somebody", "one", "where", "after", "before"]

static var _spare: BossHand
var b: BossBrain:
	get: return BossMode.brain
var hand: BossHand:
	get:
		if is_instance_valid(BossDeskTop.it) and BossDeskTop.it.hand != null: return BossDeskTop.it.hand
		if _spare == null: _spare = BossHand.new(null)
		return _spare
var _hits: Array = []                    ## [Rect2, Callable] of this picture
var _nums := {}                          ## number key -> Callable
var shown: Array = []                    ## [words, what it does, can be pressed] of every button and page in this picture (tests press them)
var _hot := Vector2(-9, -9)
var _heard: BossHand

func _ready() -> void:
	super(); rate = 0.5; mouse_exited.connect(func() -> void: _hot = Vector2(-9, -9); queue_redraw())
func tick(_dt: float) -> void:
	rate = 0.25 if _screen != null and is_instance_valid(_screen) and (_screen.focused or _screen.hovered) else 0.5      # who works on it sees it at once: a touch draws by itself
	if _heard != hand: _heard = hand; hand.chosen.connect(func(_w: String) -> void: queue_redraw())
	again()
func _draw() -> void: _hits.clear(); _nums.clear(); shown.clear(); BossClerk.asked = {}; super(); BossClerk.asked = null

# ------------------------------------------------------------------ touch
## This part of the glass can be touched. True while the pointer is over it.
func touch(r: Rect2, f: Callable) -> bool: _hits.append([r, f]); return r.has_point(_hot)
func _under(p: Vector2) -> int:
	for i in range(_hits.size() - 1, -1, -1): if (_hits[i][0] as Rect2).has_point(p): return i
	return -1
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var was := _under(_hot); _hot = e.position; if _under(_hot) != was: queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var n := _under(e.position); if n >= 0: UiKit.click(); (_hits[n][1] as Callable).call(); accept_event(); queue_redraw()

## A number key. True when a button shows that number.
func key(n: int) -> bool:
	if not _nums.has(n): return false
	UiKit.click(); (_nums[n] as Callable).call(); queue_redraw(); return true

# ------------------------------------------------------------------ buttons and pages
## Something one can do. o: on (it is so already), dead (not now, the second line says why), sub (second line), tint (colour of its edge), n (number key), key (order that may ask back: hand.asks), sz
func button(r: Rect2, t: String, f: Callable, o := {}) -> void:
	var dead: bool = o.get("dead", false); var ask: bool = o.has("key") and hand.asks(o.key); var hot := not dead and touch(r, f); var n: int = o.get("n", 0); if n > 0 and not dead: _nums[n] = f
	shown.append([t, f, not dead])
	if ask: t = "Yes, do it"
	var on: bool = o.get("on", false); var edge: Color = UiKit.WAIT if ask else (UiKit.LINE if dead else (UiKit.TEXT if hot else o.get("tint", UiKit.LINE2)))
	if o.get("flat", false):           # a line in a list of orders: no box, only the hairline below it
		if ask or hot or on: draw_rect(r, UiKit.WAIT_BG if ask else UiKit.UP2)
		UiKit.hline(self, r.position.x, r.end.x, r.end.y); if ask: draw_rect(Rect2(r.position.x, r.position.y + 1, 5, r.size.y - 2), UiKit.WAIT)
	else: UiKit.box(self, r, UiKit.WAIT_BG if ask else (UiKit.UP if dead else (UiKit.UP3 if hot or on else UiKit.UP2)), 5, edge, 2); if on: draw_rect(Rect2(r.position.x + 5, r.end.y - 6, r.size.x - 10, 3), UiKit.ON)
	var sz: int = o.get("sz", 24); var col: Color = UiKit.WAIT if ask else (UiKit.FAINT if dead else UiKit.ON); var sub: String = o.get("sub", "") if not ask else ""; var x := r.position.x + 12.0; var w := r.size.x - 22.0
	point_at(r, t)
	if n > 0: put(x, r.position.y, 20, r.size.y, str(n), 20, UiKit.FAINT)
	if n > 0 or o.get("indent", false): x += 24.0; w -= 24.0      # indent: below buttons with numbers, without one of its own
	var al := UiKit.LEFT if n > 0 or sub != "" or o.get("left", false) else UiKit.CENTER; var pad := 4.0; if al == UiKit.CENTER: x -= 7.0; w += 14.0; pad = 0.0
	var l := _lay_two(t, sub, w, r.size.y - 6.0, sz); var y: float = r.get_center().y - l[4] * 0.5
	for q: String in l[1]: put(x, y, w + pad, l[0] * LINE_H, q, l[0], col, sub != "", al); y += l[0] * LINE_H
	for q: String in l[3]: put(x, y, w + 4.0, l[2] * LINE_H, q, l[2], UiKit.FAINT if dead else UiKit.DIM); y += l[2] * LINE_H
## The frame of the first evening: Grace means this place
func point_at(r: Rect2, what: String) -> void:
	if b == null or not b.lesson.on or b.lesson.help.is_empty() or b.lesson.help[0] != str((get_script() as Script).resource_path).get_file().get_basename() or not what.begins_with(b.lesson.help[1]): return
	draw_rect(r.grow(3.0), Color(UiKit.ACCENT, 0.35 + 0.65 * absf(sin(Time.get_ticks_msec() * 0.003))), false, 3.0)
## Pages: [[value, word, waits], ...] in one row, the open one is lit. Returns where they end
func tabs(x: float, y: float, l: Array, now: Variant, f: Callable, h := 40.0, sz := 23) -> float:
	for q: Array in l:
		var w := UiKit.width(q[1], sz) + 30.0; var r := Rect2(x, y, w, h); var on: bool = q[0] == now; shown.append([q[1], f.bind(q[0]), true]); var hot := touch(r, func() -> void: f.call(q[0])); var waits: bool = q.size() > 2 and q[2]
		if on or hot: draw_rect(r, UiKit.UP2 if on else UiKit.UP)
		UiKit.label(self, r, q[1], sz, UiKit.WAIT if waits and UiKit.blink(1.0) else (UiKit.ON if on else UiKit.DIM), UiKit.CENTER, on); if on: draw_rect(Rect2(x, r.end.y - 3, w, 3), UiKit.WAIT if waits else UiKit.ON)
		x += w + 2.0
	return x
## The same in the top line, right of the fact and left of the clock
func top_tabs(l: Array, now: Variant, f: Callable) -> void:
	var w := 0.0; for q: Array in l: w += UiKit.width(q[1], 22) + 32.0
	tabs(size.x - 142.0 - w, 0, l, now, f, TOP - 2.0, 22)

# ------------------------------------------------------------------ drawing
func top(title: String, fact := "", col := UiKit.DIM) -> void: UiKit.top(self, size.x, title, fact, K, col, Color.TRANSPARENT, "clock")
func put(x: float, y: float, w: float, h: float, s: String, sz := M, col := UiKit.TEXT, bold := false, al := UiKit.LEFT) -> void: UiKit.label(self, Rect2(x, y, w, h), s, sz, col, al, bold)
## The same, and no word is lost: a long text gets smaller, then stands in as many lines as there is room for. When even that is not enough its last words go, and `lost` hears of it: the test fails
func fit(x: float, y: float, w: float, h: float, s: String, sz := M, col := UiKit.TEXT, bold := false, al := UiKit.LEFT) -> void:
	if s == "": return
	var tw := UiKit.width(s, sz, bold)
	if tw <= w:      # nearly all of them: one line, as large as it was meant
		var lh_ := sz * LINE_H; var r := Rect2(x, y + (h - lh_) * 0.5, w + 1.0, lh_); var p := Vector2(r.position.x + (0.0 if al == UiKit.LEFT else (r.size.x - tw) * (1.0 if al == UiKit.RIGHT else 0.5)), r.position.y + r.size.y * 0.5 + sz * 0.36)      # the same sums as in label(): else a word may stand one pixel lower
		draw_string(UiKit.font(bold), p, s, UiKit.LEFT, -1, sz, col)
		if UiKit.spy.is_valid(): UiKit.spy.call(self, p, tw, sz, s, s)
		return
	var l := lay(s, w, h, sz, bold)
	if l.is_empty(): _lose(s, cut(s, w, LEAST, bold)); l = [LEAST, [cut(s, w, LEAST, bold)]]
	var lh: float = l[0] * LINE_H; var top_y: float = y + (h - lh * l[1].size()) * 0.5
	for q: String in l[1]: put(x, top_y, w + 1.0, lh, q, l[0], col, bold, al); top_y += lh
const LEAST := 19                        ## no letters smaller than this
const LINE_H := 1.22
static var lost := Callable()            ## tests/boss_glass_test.gd listens: (screen, the whole text, what is left of it)
func _lose(s: String, left: String) -> void: _cut = true; if lost.is_valid() and s != left: lost.call(self, s, left)
## How a text stands in a box: [size, lines], the largest letters that keep every word; one line is preferred to two that are only a little larger. [] = it does not go in
static var _lays := {}
static func lay(s: String, w: float, h: float, sz: int, bold := false) -> Array:
	if UiKit.width(s, sz, bold) <= w: return [sz, [s]]
	var k := [s, roundi(w), roundi(h), sz, bold]; if _lays.has(k): return _lays[k]
	if _lays.size() > 600: _lays.clear()
	var o := []; var one := mini(sz, floori(sz * w / UiKit.width(s, sz, bold))); while one >= LEAST and UiKit.width(s, one, bold) > w: one -= 1
	if one >= LEAST and one >= sz * 0.87: o = [one, [s]]
	else:
		for q in range(sz, LEAST - 1, -1):
			if q <= one: o = [one, [s]]; break
			var l := UiKit.wrap(s, w, q, bold); if l.size() * q * LINE_H <= h + 1.0 and not Array(l).any(func(t: String) -> bool: return UiKit.width(t, q, bold) > w): o = [q, _pause(s, w, q, bold, Array(l))]; break
	_lays[k] = o; return o
## Two lines break where one would pause: "Bea said 17:04, / 11 min over"
static func _pause(s: String, w: float, sz: int, bold: bool, l: Array) -> Array:
	if l.size() != 2: return l
	var n := maxi(s.rfind(", "), s.rfind(". "))
	while n > 0:
		var a := UiKit.width(s.left(n + 1), sz, bold); if a < w * 0.55: break      # a short first line looks torn
		if a <= w and UiKit.width(s.substr(n + 2), sz, bold) <= w: return [s.left(n + 1), s.substr(n + 2)]
		n = maxi(s.rfind(", ", n - 1), s.rfind(". ", n - 1))
	return l
## Two lines of about the same length: "Quick look, / then open" and not "Quick look, then / open"
static func _even(s: String, w: float, sz: int, bold: bool, l: PackedStringArray) -> PackedStringArray:
	if l.size() != 2: return l
	var o := l; var k := w * 0.94
	while k > w * 0.5:
		var n := UiKit.wrap(s, k, sz, bold); if n.size() != 2 or UiKit.width(n[0], sz, bold) > k or UiKit.width(n[1], sz, bold) > k: break
		o = n; k -= w * 0.06
	return o
## The height a flat button needs for its words
func tall(t: String, sub: String, w: float, sz: int, pad := 12.0) -> float:
	var a := lay(t, w - 22.0, 200.0, sz, sub != "")
	var s := lay(sub, w - 22.0, 1.0, 20) if sub != "" else [0, []]; if s.is_empty(): s = lay(sub, w - 22.0, 200.0, 20)
	return ((a[0] * a[1].size() if not a.is_empty() else sz) + (s[0] * s[1].size() if not s.is_empty() else 20)) * LINE_H + pad
## The words of a button and its second line: [size, lines, size, lines, height of all]
func _lay_two(t: String, sub: String, w: float, h: float, sz: int) -> Array:
	if sub == "" and UiKit.width(t, sz) <= w: return [sz, [t], 20, [], sz * LINE_H]
	var k := [t, sub, w, h, sz]; if _twos.has(k): return _twos[k]
	_cut = false; var o := _find_two(t, sub, w, h, sz); if _cut: return o      # the test wants to hear of every lost word, every time
	if _twos.size() > 600: _twos.clear()
	_twos[k] = o; return o
static var _twos := {}
static var _cut := false
func _find_two(t: String, sub: String, w: float, h: float, sz: int) -> Array:
	var bold := sub != ""
	for n: int in ([1, 2] if sub != "" else [0]):
		var hs := n * 20 * LINE_H; if n > 0 and h - hs < LEAST * LINE_H: break
		var a := lay(t, w, h - hs, sz, bold); var s := lay(sub, w, hs, 20) if n > 0 else [20, []]
		if not a.is_empty() and not s.is_empty(): return [a[0], Array(_even(t, w, a[0], bold, PackedStringArray(a[1]))), s[0], s[1], (a[0] * a[1].size() + s[0] * s[1].size()) * LINE_H]
	var a := lay(t, w, h - 20 * LINE_H if sub != "" else h, sz, bold); if a.is_empty(): a = [LEAST, [cut(t, w, LEAST, bold)]]; _lose(t, a[1][0])
	var c := cut(sub, w, LEAST) if sub != "" else ""; _lose(sub, c)
	return [a[0], a[1], LEAST, [c] if c != "" else [], (a[0] * a[1].size() + (LEAST if c != "" else 0)) * LINE_H]
## Only for what somebody has said and for logs, where the whole text can be read somewhere else
func cut(s: String, w: float, sz: int, bold := false) -> String:                ## as many whole words as fit
	if UiKit.width(s, sz, bold) <= w: return s
	var o := ""; var end := s.rfind(". ")               # whole sentences first
	while end > 0:
		if UiKit.width(s.left(end), sz, bold) <= w: return s.left(end)
		end = s.rfind(". ", end - 1)
	end = s.rfind(", ")                                 # then whole parts of a sentence
	while end > 0:
		if UiKit.width(s.left(end), sz, bold) <= w: return s.left(end)
		end = s.rfind(", ", end - 1)
	for t in s.split(" "):
		var n := t if o == "" else o + " " + t
		if UiKit.width(n, sz, bold) > w: break
		o = n
	while " " in o and o.get_slice(" ", o.get_slice_count(" ") - 1).to_lower().trim_suffix(",").trim_suffix(":") in LOOSE: o = o.left(o.rfind(" "))      # never end on "with the"
	return o.trim_suffix(",").trim_suffix(":") if o != "" else s.get_slice(" ", 0)
## While no boss is on duty: calm glass that says what to do
func asleep(title: String, what: String) -> bool:
	if b != null: return false
	top(title); put(0, TOP, size.x, size.y - TOP, what, M, UiKit.FAINT, false, UiKit.CENTER); return true

# ------------------------------------------------------------------ words and colours every screen shares
static func inc_col(i: Dictionary) -> Color:
	return {"danger": UiKit.BAD, "worse": UiKit.WAIT, "held": UiKit.TEXT}.get(i.get("level", ""), UiKit.FAINT)
var now_line := Rect2()                  ## the white line of the present time, for the test: no word may lie on it
var now_cut: Array = []                  ## where it stops for a word that has no other place: [Rect2, ...]
## Words that would lie under a line begin right of it
static func clear_of(x: float, w: float, line: float) -> float: return line + 8.0 if x < line + 4.0 and x + w > line - 4.0 else x
func draw_now(x: float, y0: float, y1: float) -> void:
	now_line = Rect2(x - 1.5, y0, 3, y1 - y0); var y := y0; now_cut.sort_custom(func(p: Rect2, q: Rect2) -> bool: return p.position.y < q.position.y)
	for c: Rect2 in now_cut: draw_rect(Rect2(x - 1.5, y, 3, maxf(0.0, c.position.y - y)), UiKit.ON); y = c.end.y
	draw_rect(Rect2(x - 1.5, y, 3, maxf(0.0, y1 - y)), UiKit.ON)
## The mark of an incident, the same on every screen: a small square with its number. Orange and slowly blinking: new. Orange: waits for you. Only an edge: somebody is on it. Dashed: somebody has only
## told it, nobody has seen it. Red: people in danger. Dark: put aside
func mark(c: Vector2, i: Dictionary, h := 26.0) -> void:
	var q: Dictionary = b.clerk.look(i); var n := str(i.get("n", "")); var r := Rect2(c - Vector2(h, h) * 0.5, Vector2(h, h)).abs(); if n.length() > 1: r = r.grow_individual(h * 0.14, 0, h * 0.14, 0)
	var hue: Color = UiKit.BAD if q.danger else (UiKit.WAIT if q.mine else (UiKit.FAINT if q.aside else UiKit.DIM)); var full: bool = (q.mine or q.danger) and not q.told and not q.aside; var dark: bool = q.new and not UiKit.blink(0.8)
	draw_rect(r.grow(2.0), UiKit.BG); draw_rect(r, (hue if not dark else hue.darkened(0.6)) if full else UiKit.UP2)
	if q.told: UiKit.dash(self, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), hue if not dark else hue.darkened(0.5), 2.0, 5.0, 4.0)
	elif not full: draw_rect(r.grow(-1.0), hue, false, 2.0)
	put(r.position.x, r.position.y, r.size.x, r.size.y, n, int(h * 0.76), (UiKit.BG if not dark else UiKit.ON) if full else (hue if q.mine or q.danger else (UiKit.FAINT if q.aside else UiKit.TEXT)), true, UiKit.CENTER)
static func good_col(state: String) -> Color: return {"good": UiKit.GO, "watch": UiKit.ARR, "bad": UiKit.WAIT, "off": UiKit.FAINT}.get(state, UiKit.TEXT)
static func count(n: int, what: String) -> String: return "%d %s%s" % [n, what, "" if n == 1 else "s"]
static func number(n: int) -> String: return ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][n] if n < 10 else str(n)
func name_of(who: String) -> String:
	if who == "boss": return "You"
	return b.staff.name_of(who) if b != null and who != "" else ""
