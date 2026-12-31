extends Control
## The words of the one who speaks, beside the plane on the map of the long glass, for as long as it is spoken: the pilot's with an edge in the colour of his plane, yours to him with a white one.
## It asks ten times a second where the plane is and is drawn only when that or the words have changed.

const Style := UiKit.Style
var page: Control                ## panels/work.gd
var msg := {}                    ## what is spoken, {} = silence
var lines := PackedStringArray()
var box := Rect2()
var at := Vector2.INF
var _t := 0.0
var _left := 0.0                 ## s it stays after the last word: a short call can be read too

func _init() -> void: name = "Speech"; mouse_filter = Control.MOUSE_FILTER_IGNORE; clip_contents = true
func _ready() -> void: Bus.transmission_started.connect(_begin); Bus.transmission_ended.connect(_end); Bus.shift_started.connect(func(_c): _clear())

func _begin(m: Dictionary) -> void:
	if m.get("pos", &"") != page.position_id or int(m.get("ac_id", -1)) < 0 or str(m.get("text", "")) == "": return
	msg = m; _left = 0.0; lines = UiKit.wrap(str(m.text), Style.BUBBLE_W - 34.0, Style.S_BUBBLE); if lines.size() > 4: lines = lines.slice(0, 4); lines[3] += " ..."
	place(true)
func _end(m: Dictionary) -> void: if not msg.is_empty() and m == msg: _left = 1.6
func _clear() -> void: if not msg.is_empty(): msg = {}; queue_redraw()

func _process(d: float) -> void:
	if msg.is_empty(): return
	if _left > 0.0: _left -= d; if _left <= 0.0: _clear(); return
	_t -= d; if _t > 0.0 or not page.visible_now(): return
	_t = 0.1; place()

func where(a: Aircraft) -> Vector2: return page.spot(a)

func place(anew := false) -> void:
	if msg.is_empty(): return
	var a: Aircraft = Sim.by_id(int(msg.ac_id)); if a == null: _clear(); return
	var p := where(a); if not anew and p.distance_to(at) < 1.0: return
	at = p; if anew or box.grow(6).has_point(p) or p.distance_to(p.clamp(box.position, box.end)) > 150.0: box = page.beside(p, Style.bubble_size(lines), a, page.keep.slice(1))
	queue_redraw()

func _draw() -> void:
	if msg.is_empty(): return
	var a: Aircraft = Sim.by_id(int(msg.ac_id)); var mine: bool = msg.get("from", "") != "PILOT"; Style.bubble(self, box, at, UiKit.ON if mine else UiKit.ac_color(a) if a != null else UiKit.TEXT, lines, mine)
