class_name BossPanel
extends PanelCommon
## Base of the twelve screens on the desk of the boss: his brain, his hand, a top line that can be read from the chair, colours of an incident, and places on the glass one can touch.
## Pure glass: nothing here looks like a button. What one touches is chosen (hand.take), the keys under the screen do the work.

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
var _hot := Vector2(-9, -9)
var _heard: BossHand

func _ready() -> void:
	super(); rate = 0.25; mouse_exited.connect(func() -> void: _hot = Vector2(-9, -9); queue_redraw())
func tick(_dt: float) -> void:
	if _heard != hand: _heard = hand; hand.chosen.connect(func(_w: String) -> void: queue_redraw())
	queue_redraw()
func _draw() -> void: _hits.clear(); super()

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
## The square with the number of an incident, the same on every screen. Only the most urgent one pulses.
func square(c: Vector2, i: Dictionary, h := 32.0) -> void:
	var col := inc_col(i); var r := Rect2(c - Vector2(h, h) * 0.5, Vector2(h, h)); var held: bool = i.get("level", "") in ["held", "after"]
	if i.get("pulse", false) and not UiKit.blink(1.0): col = col.darkened(0.45)
	draw_rect(r, UiKit.UP2 if held else col)
	if held: draw_rect(r.grow(-1.0), col, false, 2.0)
	UiKit.label(self, r, str(i.get("n", 0)), int(h * 0.78), col if held else UiKit.WAIT_INK, UiKit.CENTER, true)
static func good_col(state: String) -> Color: return {"good": UiKit.GO, "watch": UiKit.ARR, "bad": UiKit.WAIT, "off": UiKit.FAINT}.get(state, UiKit.TEXT)
static func number(n: int) -> String: return ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][n] if n < 10 else str(n)
func name_of(who: String) -> String:
	if who == "boss": return "You"
	return b.staff.name_of(who) if b != null and who != "" else ""
