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
	super(); rate = 0.25; mouse_exited.connect(func() -> void: _hot = Vector2(-9, -9); queue_redraw())
func tick(_dt: float) -> void:
	if _heard != hand: _heard = hand; hand.chosen.connect(func(_w: String) -> void: queue_redraw())
	queue_redraw()
func _draw() -> void: _hits.clear(); _nums.clear(); shown.clear(); super()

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
	UiKit.box(self, r, UiKit.WAIT_BG if ask else (UiKit.UP if dead else (UiKit.UP3 if hot or on else UiKit.UP2)), 5, edge, 2); if on: draw_rect(Rect2(r.position.x + 5, r.end.y - 6, r.size.x - 10, 3), UiKit.ON)
	var sz: int = o.get("sz", 24); var col: Color = UiKit.WAIT if ask else (UiKit.FAINT if dead else UiKit.ON); var sub: String = o.get("sub", ""); var x := r.position.x + 12.0; var w := r.size.x - 22.0
	point_at(r, t)
	if n > 0: put(x, r.position.y, 20, r.size.y, str(n), 20, UiKit.FAINT); x += 24.0; w -= 24.0
	if sub != "": fit(x, r.position.y + r.size.y * 0.5 - 29.0, w, 32, t, sz, col, true); fit(x, r.position.y + r.size.y * 0.5 + 1.0, w, 26, sub, 20, UiKit.FAINT if dead else UiKit.DIM)
	else:
		while sz > 19 and UiKit.width(t, sz) > w: sz -= 1
		fit(x, r.position.y, w, r.size.y, t, sz, col, false, UiKit.LEFT if n > 0 or o.get("left", false) else UiKit.CENTER)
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
## The same, but a long text loses its last words before the letters get too small to read
func fit(x: float, y: float, w: float, h: float, s: String, sz := M, col := UiKit.TEXT, bold := false, al := UiKit.LEFT) -> void: UiKit.label(self, Rect2(x, y, w, h), cut(s, w / 0.86, sz, bold), sz, col, al, bold)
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
## The mark of an incident, the same on every screen: a square in its colour. In hand: only its edge.
func square(c: Vector2, i: Dictionary, h := 32.0) -> void:
	var col := inc_col(i); h = minf(h * 0.62, 20.0); var r := Rect2(c - Vector2(h, h) * 0.5, Vector2(h, h)); var held: bool = i.get("level", "") in ["held", "after"]
	draw_rect(r.grow(2.0), UiKit.BG); draw_rect(r, UiKit.UP2 if held else col); if held: draw_rect(r.grow(-1.0), col, false, 2.5)
static func good_col(state: String) -> Color: return {"good": UiKit.GO, "watch": UiKit.ARR, "bad": UiKit.WAIT, "off": UiKit.FAINT}.get(state, UiKit.TEXT)
static func number(n: int) -> String: return ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][n] if n < 10 else str(n)
func name_of(who: String) -> String:
	if who == "boss": return "You"
	return b.staff.name_of(who) if b != null and who != "" else ""
