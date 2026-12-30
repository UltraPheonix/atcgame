extends PanelCommon
## Electronic flight strip bay of one position. Strips move from bay to bay by themselves as flights progress; the player can still
## reorder them, pull one out sideways as a reminder ("cock" it), flag it, and mark a runway as blocked.

const HEAD := 58.0
const LEGEND_H := 34.0
const FOOT := 38.0
const X := 12.0
const NEXT_W := 236.0
const RWY_H := 50.0
const BAY_H := 34.0

var bays: Array = []             ## [{id, name, pair?, rwy?, use?, list: [ids], manual: bool, y, h, sy}]
var strips := {}                 ## aircraft id -> FlightStrip
var view: PanelCommon.Scroller
var board: Control               ## the painted bays behind the strips
var banner := {}                 ## alert shown above the bays
var conflict := ""               ## clearance onto a runway that carries the blocked marker
var _next: UiKit.Btn
var _btns := {}                  ## pair -> block button
var _auto := {}                  ## bay id -> "Auto order" button
var _w := 876.0                  ## width of a strip: the whole board, less the scroll bar while there is one
var _h := 66.0
var _gap := 5.0
var _snap := true
var _seen_drag: FlightStrip = null
var _sound_t := 0.0
var _cfg := ""
var _legend: Control
var easy := true                 ## big print and plain words, unless the player works without help

func build() -> void:
	rate = 0.15
	view = PanelCommon.Scroller.new(); view.position = Vector2(0, HEAD + LEGEND_H); view.size = Vector2(size.x, size.y - HEAD - LEGEND_H - FOOT); view.bar_x = 8.0
	view.content.size = view.size; add_child(view)
	board = Control.new(); board.mouse_filter = Control.MOUSE_FILTER_IGNORE; board.draw.connect(_paint_bays); board.size = view.size; view.content.add_child(board)
	_next = UiKit.Btn.new("Next call", UiKit.Btn.NORMAL, 22, Vector2(NEXT_W, 42)); _next.position = Vector2(size.x - NEXT_W - 12, 8); _next.pressed.connect(_next_call); add_child(_next)
	_next.align = UiKit.LEFT; _next.deco = _count_waiting
	Bus.runway_config_changed.connect(func(_c): _make_bays())
	Bus.selection_changed.connect(func(_a): _mark_selected())
	Bus.staffing_changed.connect(queue_redraw)
	Bus.aircraft_removed.connect(func(a): _leave(a.id))
	_make_bays()

func fresh() -> void:
	for id in strips.keys(): strips[id].queue_free()
	strips.clear(); _snap = true; conflict = ""; banner = {}
	for b in bays: b.list = []; b.manual = false
	_make_bays()

func _make_bays() -> void:
	var sig := "%s" % [Sim.rwy_config]
	if sig == _cfg and not bays.is_empty(): return
	_cfg = sig
	var old := {}
	for b in bays: old[b.id] = b
	bays = StripLogic.bays(position_id)
	for b in bays:
		b.list = old.get(b.id, {}).get("list", []); b.manual = old.get(b.id, {}).get("manual", false); b.y = 0.0; b.sy = 0.0; b.h = 0.0
		if b.has("pair") and not _btns.has(b.pair):
			var k := UiKit.Btn.new("Block", UiKit.Btn.NORMAL, 20, Vector2(104, 34)); k.accent = UiKit.ALERT; k.tooltip_text = "Put a reminder on this runway"
			k.pressed.connect(_toggle_block.bind(b.pair)); view.content.add_child(k); _btns[b.pair] = k
		if not _auto.has(b.id):
			var a := UiKit.Btn.new("Auto order", UiKit.Btn.GHOST, 20, Vector2(130, 28)); a.pressed.connect(_auto_order.bind(b.id)); a.visible = false; view.content.add_child(a); _auto[b.id] = a
	board.queue_redraw()
	_layout()

func bay(id: String) -> Dictionary:
	for b in bays:
		if b.id == id: return b
	return {}

func _toggle_block(pair: String) -> void:
	PanelCommon.set_marker(pair, not PanelCommon.blocked.has(pair)); tick(0.0)

func _auto_order(id: String) -> void:
	bay(id).manual = false; tick(0.0)

# ------------------------------------------------------------------ keeping up with the traffic
func tick(d: float) -> void:
	_sound_t -= d; easy = PanelCommon.help() != "expert"
	var here := {}
	for ac in Sim.aircraft:
		var id := StripLogic.bay_of(ac, position_id)
		if id == "" or bay(id).is_empty(): continue
		here[ac.id] = true
		var s: FlightStrip = strips.get(ac.id)
		if s == null: s = _new_strip(ac)
		if s.leaving: s.leaving = false
		if s.bay != id: _move(s, id)
	for id in strips.keys():
		if not here.has(id): _leave(id)
	for b in bays: _order(b)
	_alerts()
	_layout()
	var wake_next := {}          # only the first in line shows the wake countdown of its runway
	for b in bays:
		for id in b.list:
			var s: FlightStrip = strips.get(id)
			if s == null: continue
			s.wake = {}; s.easy = easy; s.bay_pos = position_id
			if position_id == &"TWR" and not s.ac.is_arrival and s.ac.phase in [PH.HOLD_SHORT, PH.LINED_UP, PH.TAXI_OUT] and not wake_next.has(s.ac.assigned_runway) and (s.ac.phase != PH.TAXI_OUT or b.id != "hold"):
				var w := StripLogic.wake_wait(s.ac)
				if not w.is_empty(): s.wake = w; wake_next[s.ac.assigned_runway] = true
			s.selected = s.ac == Game.selected
			s.show_fields(StripLogic.fields(s.ac, position_id))
	var c := _calls()
	_waiting = c.size(); _next.set_disabled_soft(c.is_empty()); _next.text = "Next call" if c.is_empty() else "Next " + _after(c).callsign
	_next.kind = UiKit.Btn.NORMAL if c.is_empty() else UiKit.Btn.PRIMARY
	conflict = ""
	for p in Airport.PAIRS:
		var who := StripLogic.blocked_conflict(p)
		if who != "": conflict = "%s is cleared onto %s runway %s" % [who, "closed" if PanelCommon.closed_reason(p) != "" else "blocked", StripLogic.active_end(p)]
	for p in _btns: _btns[p].on = PanelCommon.blocked.has(p); _btns[p].text = "Unblock" if _btns[p].on else "Block"
	board.queue_redraw(); queue_redraw()

## How many wait, inside the button.
var _waiting := 0
func _count_waiting(b: UiKit.Btn) -> void:
	if _waiting < 1: return
	var c := Vector2(b.size.x - 24.0, b.size.y * 0.5); b.draw_circle(c, 14.0, UiKit.WARN, true, -1.0, true)
	UiKit.label(b, Rect2(c - Vector2(13, 14), Vector2(26, 28)), str(_waiting), 20, Color("201400"), UiKit.CENTER, true)

func _new_strip(ac: Aircraft) -> FlightStrip:
	var s := FlightStrip.new(ac); s.full_w = _w; s.size = Vector2(_w, _h)
	s.picked.connect(func(x): Bus.ui_sound.emit("strip"); PanelCommon.pick(x.ac)); s.dragged.connect(_while_drag); s.dropped.connect(_drop); s.grabbed.connect(func(x): _seen_drag = x; view.drag_scroll = false)
	s.cocked_changed.connect(func(_x): Bus.ui_sound.emit("strip"))
	view.content.add_child(s); strips[ac.id] = s
	return s

func _move(s: FlightStrip, id: String) -> void:
	var from := s.bay
	for b in bays: b.list.erase(s.ac.id)
	s.bay = id; s.runway_col = id.begins_with("rwy:")
	bay(id).list.append(s.ac.id)
	if from == "":
		s.position = Vector2(X - 60.0, bay(id).y + bay(id).h) # slides in from the left into its bay
	else:
		s.moved(); s.cocked = false
	if not _snap and _sound_t <= 0.0 and Game.is_player(position_id) and Game.state == Game.State.SHIFT: _sound_t = 0.6; Bus.ui_sound.emit("strip")

func _leave(id: int) -> void:
	if not strips.has(id): return
	var s: FlightStrip = strips[id]
	strips.erase(id); s.leaving = true; s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b in bays: b.list.erase(id)
	if _seen_drag == s: _seen_drag = null; view.drag_scroll = true
	if not visible_now() or _snap: s.queue_free()

## Automatic order, unless the player has arranged this bay by hand: then newcomers simply join at the end.
func _order(b: Dictionary) -> void:
	b.list = b.list.filter(func(i): return strips.has(i))
	if b.manual:
		if b.list.size() < 2: b.manual = false
		return
	var key := {}
	for i in b.list: key[i] = StripLogic.sort_key(strips[i].ac, b.id)
	b.list.sort_custom(func(x, y): return key[x] < key[y] if absf(key[x] - key[y]) > 0.05 else x < y)

func _alerts() -> void:
	banner = {}
	var hit := {}
	for al in Sim.alerts.values():
		var acs := PanelCommon.alert_aircraft(al); var mine := acs.any(func(a): return strips.has(a.id))
		if not mine: continue
		if PanelCommon.is_urgent(al):
			for a in acs: hit[a.id] = true
		if banner.is_empty() or PanelCommon.is_urgent(al) and not PanelCommon.is_urgent(banner): banner = al
	for id in strips: strips[id].alerted = hit.has(id)

func _mark_selected() -> void:
	for id in strips:
		var s: FlightStrip = strips[id]; var on := s.ac == Game.selected
		if s.selected != on: s.selected = on; s.show_fields(s.f)
		if on and s.target.y - view.goal < 0.0: view.goal = maxf(0.0, s.target.y - 44.0)
		elif on and s.target.y + _h - view.goal > view.size.y: view.goal = clampf(s.target.y + _h + 8.0 - view.size.y, 0.0, view.room())

## Who waits here, in the order of the order screens and of the key F: an emergency or a plane close to the runway before the longest wait.
func _calls() -> Array:
	var brain := UiKit.composer()
	if brain == null: return PanelCommon.callers(position_id)
	return brain.due(position_id).filter(func(d): return d.calling).map(func(d): return d.ac)

func _after(c: Array) -> Aircraft: return c[(c.find(Game.selected) + 1) % c.size()]

func _next_call() -> void:
	var c := _calls()
	if not c.is_empty(): PanelCommon.pick(_after(c)); Bus.ui_sound.emit("strip")

# ------------------------------------------------------------------ where everything goes
func _bay_head(b: Dictionary) -> float: return RWY_H if b.has("pair") else BAY_H

func _need(h: float, gap: float) -> float:
	var t := 0.0
	for b in bays:
		var n: int = b.list.size() + (1 if b.has("pair") and PanelCommon.blocked.has(b.pair) else 0)
		t += _bay_head(b) + (maxi(n, 1) * (h + gap) if n > 0 or b.has("pair") else 34.0) + 10.0
	return t

func _layout() -> void:
	var want := 78.0 if easy else 66.0; var gap := 6.0 if easy else 5.0
	if _need(want, gap) > view.size.y: want = 62.0 if easy else 54.0; gap = 4.0
	_h = want; _gap = gap
	var need := _need(want, gap); _w = size.x - X * 2.0 - (14.0 if need - 6.0 > view.size.y else 0.0)
	var y := 4.0; var spare := maxf(0.0, view.size.y - 4.0 - need); var room := _spread(spare)
	for b in bays:
		b.y = y; y += _bay_head(b); b.sy = y
		var n: int = b.list.size(); var mark: bool = b.has("pair") and PanelCommon.blocked.has(b.pair)
		if mark: y += _h + _gap
		for id in b.list:
			var s: FlightStrip = strips[id]
			s.full_w = _w
			if s.size.y != _h: s.size.y = _h; s.queue_redraw()
			s.target = Vector2(X, y); y += _h + _gap
		if n == 0 and not mark: y += _h + _gap if b.has("pair") else 34.0
		y += room.get(b.id, 0.0)
		b.h = y - b.y; y += 10.0
		if b.has("pair"): _btns[b.pair].position = Vector2(X + _w - 112, b.y + 8)
		_auto[b.id].position = Vector2(X + _w - (130 if not b.has("pair") else 250), b.y + (3 if not b.has("pair") else 11)); _auto[b.id].visible = b.manual
	view.content.size = Vector2(size.x, maxf(y, view.size.y)); board.size = view.content.size; view.content_h = y - 10.0

## Free height goes to the bays that hold the most work, so that a quiet board still fills the screen evenly.
func _spread(spare: float) -> Dictionary:
	var out := {}
	if spare <= 0.0: return out
	for b in bays: out[b.id] = floorf(spare / bays.size())
	return out

func _process(d: float) -> void:
	super(d)
	if not visible_now(): _snap = true; return
	for c in view.content.get_children():
		if not c is FlightStrip: continue
		c.animate(d, _snap)
		if c.leaving and c.born <= 0.0: c.queue_free()
	_snap = false

# ------------------------------------------------------------------ dragging
func _while_drag(s: FlightStrip, y: float) -> void:
	var b := bay(s.bay)
	if b.is_empty(): return
	b.list.erase(s.ac.id)
	var i := 0
	for id in b.list:
		if y > strips[id].target.y + _h * 0.5: i += 1
	b.list.insert(i, s.ac.id); b.manual = true
	_layout()

func _drop(s: FlightStrip) -> void:
	_seen_drag = null; view.drag_scroll = true; Bus.ui_sound.emit("strip"); s.queue_redraw(); _layout()

# ------------------------------------------------------------------ painting
func paint() -> void:
	var own := Game.is_player(position_id); var name := UiKit.pos_name(position_id)
	draw_rect(Rect2(0, 0, size.x, HEAD), Color("0a151e")); draw_line(Vector2(0, HEAD), Vector2(size.x, HEAD), UiKit.LINE, 2.0)
	UiKit.text(self, Vector2(20, 39), name, 28, UiKit.TEXT, true)
	var x := 20.0 + UiKit.width(name, 28, true) + 18.0
	PanelCommon.lamp(self, Vector2(x + 8, HEAD * 0.5), 6.0, UiKit.ACCENT if own else UiKit.DIM, own)
	UiKit.label(self, Rect2(x + 26, 0, 150, HEAD), PanelCommon.staff_name(position_id), 22, UiKit.ACCENT if own else UiKit.DIM)
	UiKit.label(self, Rect2(size.x - NEXT_W - 12 - 110, 0, 90, HEAD), UiKit.clock(), 26, UiKit.TEXT, UiKit.RIGHT)
	var r := Rect2(0, HEAD + 1, size.x, LEGEND_H - 1)
	if conflict != "" or not banner.is_empty():
		var bad := conflict != "" or PanelCommon.is_urgent(banner); var col := UiKit.ALERT if bad else UiKit.WARN
		draw_rect(r, Color(col, 0.30 if UiKit.blink(1.2) and bad else 0.16)); UiKit.label(self, r.grow_individual(-20, 0, -20, 0), conflict if conflict != "" else str(banner.get("text", "")), 22, Color.WHITE if bad else col, UiKit.LEFT, bad)
	elif easy:
		var n := _waiting
		UiKit.label(self, r.grow_individual(-20, 0, -20, 0), "Nobody is waiting. Touch a strip to pick that plane." if n == 0 else ("1 plane is waiting for you. Touch its strip." if n == 1 else "%d planes are waiting for you. Next picks the most urgent." % n), 22, UiKit.DIM.lightened(0.2) if n == 0 else UiKit.WARN)
	else:
		var names: Array = StripLogic.LEGEND[position_id] if StripLogic.LEGEND.has(position_id) else StripLogic.LEGEND[&"TWR"]
		for i in 6: UiKit.label(self, Rect2(X + FlightStrip.COL[i], r.position.y, FlightStrip.WID[i] if i < 5 else 200.0, r.size.y), names[i], 20, UiKit.FAINT, UiKit.CENTER if i in [1, 2] else UiKit.LEFT)
	var fr := Rect2(0, size.y - FOOT, size.x, FOOT); draw_rect(fr, Color("0a151e")); draw_line(fr.position, fr.position + Vector2(size.x, 0), UiKit.LINE, 1.0)
	UiKit.label(self, Rect2(20, fr.position.y, 660, FOOT), "Drag to reorder, pull sideways to mark, right click to flag", 20, UiKit.FAINT)
	UiKit.label(self, Rect2(size.x - 200, fr.position.y, 180, FOOT), "%d strip%s" % [strips.size(), "" if strips.size() == 1 else "s"], 20, UiKit.DIM, UiKit.RIGHT)

func _paint_bays() -> void:
	for b in bays:
		var r := Rect2(X - 6, b.y, _w + 12, b.h)
		if b.has("pair"): _paint_runway(b, r); continue
		UiKit.box(board, r, Color("09141c"), 5, Color(UiKit.LINE, 0.6), 1)
		UiKit.label(board, Rect2(r.position.x + 14, r.position.y, 300, BAY_H), b.name, 22, UiKit.TEXT, UiKit.LEFT, true)
		if b.list.size() > 0: UiKit.label(board, Rect2(r.position.x + 22 + UiKit.width(b.name, 22, true), r.position.y, 60, BAY_H), str(b.list.size()), 22, UiKit.DIM, UiKit.LEFT, false, true)
		else: UiKit.label(board, Rect2(r.position.x + 14, b.sy, 400, 26), "None", 20, UiKit.FAINT)

func _paint_runway(b: Dictionary, r: Rect2) -> void:
	var st := StripLogic.runway_state(b.pair); var mark: bool = PanelCommon.blocked.has(b.pair); var red: bool = mark or st.level == 3
	UiKit.box(board, r, Color("1b1012") if red else Color("14191d"), 5, UiKit.ALERT if red else (Color(st.col, 0.75) if st.level == 2 else UiKit.LINE2), 2)
	# pavement: threshold bars, then the dashed centreline behind the strips
	var cy: float = b.sy + (_h * 0.5)
	for i in 5: board.draw_rect(Rect2(r.position.x + 12, b.sy + 6 + i * (_h - 12) / 5.0, 26, (_h - 12) / 5.0 - 4), Color(1, 1, 1, 0.10))
	var x := r.position.x + 56
	while x < r.end.x - 40: board.draw_rect(Rect2(x, cy - 2, 34, 4), Color(1, 1, 1, 0.10)); x += 62
	UiKit.label(board, Rect2(r.position.x + 14, b.y, 84, RWY_H), b.rwy, 32, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(board, Rect2(r.position.x + 98, b.y, 200, RWY_H), b.use, 20, UiKit.ARR if b.use.begins_with("Landing") else (UiKit.DEP if b.use == "Departing" else UiKit.DIM))
	var tx := r.position.x + 104 + UiKit.width(b.use, 20) + 16; var w := X + _w - 124 - tx - (134 if b.manual else 0)
	var words: String = st.text; var tint: Color = st.col if st.level > 0 else UiKit.GOOD
	if st.level < 2:
		var wk := StripLogic.wake_behind(b.pair, "M")
		if not wk.is_empty(): words = "Wake of %s, %s" % [wk.behind, UiKit.mmss(wk.left)]; tint = UiKit.WARN
	PanelCommon.lamp(board, Vector2(tx + 6, b.y + RWY_H * 0.5), 7.0, UiKit.ALERT if red else tint, true)
	UiKit.label(board, Rect2(tx + 24, b.y, w - 24, RWY_H), words, 21, UiKit.ALERT.lightened(0.2) if red and st.level == 3 else tint)
	if mark:
		var q := Rect2(X, b.sy, _w, _h); UiKit.box(board, q, Color("4a1613"), 4, UiKit.ALERT, 2)
		var hx := q.position.x + 14
		while hx < q.end.x - 40: board.draw_colored_polygon(PackedVector2Array([Vector2(hx, q.end.y - 3), Vector2(hx + 14, q.end.y - 3), Vector2(hx + 28, q.end.y - 11), Vector2(hx + 14, q.end.y - 11)]), Color(UiKit.ALERT, 0.55)); hx += 30
		UiKit.label(board, Rect2(q.position.x + 20, q.position.y, 420, q.size.y - 8), "RUNWAY BLOCKED", 26, Color("ffe1dc"), UiKit.LEFT, true)
		UiKit.label(board, Rect2(q.position.x + 440, q.position.y, q.size.x - 460, q.size.y - 8), "for " + UiKit.mmss(Sim.time - PanelCommon.blocked[b.pair]), 22, Color("ffb9af"), UiKit.RIGHT)
