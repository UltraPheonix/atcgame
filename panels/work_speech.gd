extends Control
## The words of the one who speaks, beside the plane on the map of the long glass, for as long as it is spoken: the pilot's with an edge in the colour of his plane, yours to him with a white one.
## It asks ten times a second where the plane is and is drawn only when that or the words have changed.

const W := 330.0
const FS := 21
const LH := 28.0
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
	msg = m; _left = 0.0; lines = UiKit.wrap(str(m.text), W - 34.0, FS); if lines.size() > 4: lines = lines.slice(0, 4); lines[3] += " ..."
	place(true)
func _end(m: Dictionary) -> void: if not msg.is_empty() and m == msg: _left = 1.6
func _clear() -> void: if not msg.is_empty(): msg = {}; queue_redraw()

func _process(d: float) -> void:
	if msg.is_empty(): return
	if _left > 0.0: _left -= d; if _left <= 0.0: _clear(); return
	_t -= d; if _t > 0.0 or not page.visible_now(): return
	_t = 0.1; place()

## Where the plane is on the map that is shown: on the field, on the final from the side, on the radar; else the edge of the map in its direction.
func where(a: Aircraft) -> Vector2:
	var m: Control = page.the_map()
	if m == page.air: return m._px(a.pos).clamp(Vector2(12, 12), size - Vector2(12, 12))
	var v: Control = m.main_view; var p: Vector2 = v.position + v.m(a.pos)
	if Rect2(v.position, v.size).grow(-6).has_point(p): return p
	if m.side != null: for f in m._side_planes(): if f.ac == a: return m.side.position + UiKit.final_at(Rect2(Vector2.ZERO, m.side.size), minf(f.d, 10.2), minf(a.alt(), 3600.0))
	return p.clamp(v.position + Vector2(12, 12), v.position + v.size - Vector2(12, 12))

func place(anew := false) -> void:
	if msg.is_empty(): return
	var a: Aircraft = Sim.by_id(int(msg.ac_id)); if a == null: _clear(); return
	var p := where(a); if not anew and p.distance_to(at) < 1.0: return
	at = p; var sz := Vector2(0, lines.size() * LH + 14.0); for l in lines: sz.x = maxf(sz.x, UiKit.width(l, FS))
	sz.x += 32.0
	if anew or box.grow(6).has_point(p) or p.distance_to(p.clamp(box.position, box.end)) > 150.0: box = _best(p, sz, a)
	queue_redraw()

## The side of the plane where it covers the fewest others.
func _best(p: Vector2, sz: Vector2, a: Aircraft) -> Rect2:
	var room := Rect2(Vector2(8, 66), size - Vector2(16, 74)); var best := Rect2(); var least := INF; var m: Control = page.the_map(); var pts := []
	for b: Aircraft in Sim.aircraft: if b != a and not (b.phase == Aircraft.Phase.PARKED and b.request == &""): pts.append(where(b))
	var rects: Array = [] if m == page.air else m.main_view.labels.rects.values(); var ways: Array = []
	if m == page.field: for k in Airport.PAIRS: var e: PackedStringArray = k.split("/"); ways.append(Rect2(m.main_view.m(Airport.RWY[e[0]].thr), Vector2.ZERO).expand(m.main_view.m(Airport.RWY[e[1]].thr)).grow(14))
	for gap: float in [34.0, 80.0, 140.0]:
		for d: Vector2 in [Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0)]:
			var q := Rect2(p + Vector2(d.x * gap + (0.0 if d.x > 0 else -sz.x if d.x < 0 else -sz.x * 0.5), d.y * gap + (0.0 if d.y > 0 else -sz.y if d.y < 0 else -sz.y * 0.5)), sz); var c := gap * 0.02
			if not room.encloses(q): c += 40.0; q.position = q.position.clamp(room.position, room.end - sz)
			for b in pts: if q.grow(8).has_point(b): c += 6.0
			for r: Rect2 in rects: if q.intersects(r.grow(4)): c += 4.0
			for r: Rect2 in ways: if q.intersects(r): c += 1.5
			if c < least: least = c; best = q
	return best

func _draw() -> void:
	if msg.is_empty(): return
	var a: Aircraft = Sim.by_id(int(msg.ac_id)); var mine: bool = msg.get("from", "") != "PILOT"; var col: Color = UiKit.ON if mine else UiKit.ac_color(a) if a != null else UiKit.TEXT
	var e := at.clamp(box.position, box.end); draw_line(at, e, col, 2.0, true); draw_circle(at, 4.0, col, true, -1.0, true)
	draw_rect(box, Color(UiKit.UP2, 0.96)); draw_rect(Rect2(box.position, Vector2(4, box.size.y)), col); draw_rect(box, UiKit.fade(col, 0.55), false, 1.5)
	for i in lines.size(): UiKit.text(self, box.position + Vector2(18, 8 + 21 + i * LH), lines[i], FS, UiKit.ON if not mine else UiKit.TEXT)
