extends PanelCommon
## Planes: the electronic strips of one position in groups, one row each. They move from group to group by themselves as flights progress; the player can
## reorder them, pull one out sideways as a reminder ("cock" it), flag it (right click), and mark a runway as blocked by touching its headline.
## The metal under it: a knob that walks through the planes, whose planes are shown, and a key that puts them back in order.

const TOP := UiKit.TOP_H
const NAMES := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach"}
const NOTE_H := 40.0
const Long := preload("res://panels/strips_long.gd")

var inside := false              ## a part of the long glass of a desk (panels/work.gd): no title of its own, who calls stands on top in large rows, everybody else in one line
var only: Array = []             ## inside: just these groups, or with a minus all but these (panels/work_layout.gd: "waiting")
var top_h := TOP
var hovered := false             ## the pointer is over the rows
var _due := {}                   ## aircraft id -> what the brain says about a plane that calls (inside only)

var bays: Array = []             ## [{id, name, pair?, rwy?, lands?, starts?, list: [ids], manual: bool, y, h, sy}]
var strips := {}                 ## aircraft id -> FlightStrip
var view: PanelCommon.Scroller
var board: Control               ## the painted headlines behind the strips
var banner := {}                 ## the alert at the foot of the screen
var conflict := ""               ## clearance onto a runway that carries the blocked marker
var show := "mine"               ## "mine", "all" (and who will come later) or "later" (only those)
var _heads := {}                 ## pair -> the headline to touch
var later: Later                 ## "3 more" below the ones who come next (inside only)
var _w := 600.0
var _h := UiKit.STRIP_H
var _gap := 0.0
var _snap := true
var _seen_drag: FlightStrip = null
var _sound_t := 0.0
var _cfg := ""
var _waiting := 0
var _last := 0

func build() -> void:
	rate = 0.15; own_clock(); clock_face.visible = not inside; if inside: top_h = 0.0
	view = PanelCommon.Scroller.new(); view.position = Vector2(0, top_h); view.size = Vector2(size.x, size.y - top_h); view.bar_x = 6.0
	view.content.size = view.size; add_child(view)
	board = Control.new(); board.mouse_filter = Control.MOUSE_FILTER_IGNORE; board.draw.connect(_paint_bays); board.size = view.size; view.content.add_child(board)
	Bus.runway_config_changed.connect(func(_c): _make_bays())
	Bus.selection_changed.connect(func(_a): _mark_selected())
	Bus.staffing_changed.connect(queue_redraw)
	Bus.aircraft_removed.connect(func(a): _leave(a.id))
	view.mouse_entered.connect(func(): hovered = true); view.mouse_exited.connect(func(): hovered = view.get_global_rect().has_point(view.get_global_mouse_position()))
	if inside: later = Later.new(); later.panel = self; later.visible = false; view.content.add_child(later)
	_make_bays()

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	return [
		{"kind": "list", "id": "pick", "text": "Turn: next plane", "say": "next plane, press: who waits longest", "write": step, "press": _next_call},
		{"kind": "turn", "id": "show", "text": "Show", "names": ["Mine", "All", "Later"], "values": ["mine", "all", "later"], "read": func(): return show, "write": set_show},
		{"kind": "key", "id": "sort", "text": "Sort", "press": sort, "lamp": func(): return "wait" if bays.any(func(b): return b.manual) else ""}]

func set_show(v: String) -> void: show = v; tick(0.0)
## Back in the order of the traffic, after the player has dragged strips about.
func sort() -> void:
	for b in bays: b.manual = false
	for s in strips.values(): s.cocked = false
	tick(0.0)

## The next plane on the board, or the one before.
func step(dir: int) -> void:
	var l := []; for b in bays: l.append_array(b.list)
	if l.is_empty(): return
	var i := l.find(Game.selected.id) if Game.selected != null else -1
	PanelCommon.pick(strips[l[posmod(i + dir, l.size()) if i >= 0 else (0 if dir > 0 else l.size() - 1)]].ac)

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
	bays = StripLogic.bays(position_id) if not inside else Long.bays(position_id)
	if not only.is_empty(): bays = bays.filter(func(b): return b.id in only or str(only[0]).begins_with("-") and not "-" + str(b.id) in only)
	for b in bays:
		b.list = old.get(b.id, {}).get("list", []); b.manual = old.get(b.id, {}).get("manual", false); b.y = 0.0; b.sy = 0.0; b.h = 0.0
		if b.has("pair") and not _heads.has(b.pair):
			var k := Control.new(); k.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; k.set_meta("hot", false); k.size = Vector2(size.x, UiKit.BAY_H)
			k.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _toggle_block(b.pair); Bus.ui_sound.emit("strip"); k.accept_event())
			k.mouse_entered.connect(func(): k.set_meta("hot", true); board.queue_redraw()); k.mouse_exited.connect(func(): k.set_meta("hot", false); board.queue_redraw())
			view.content.add_child(k); _heads[b.pair] = k
	board.queue_redraw()
	_layout()

func bay(id: String) -> Dictionary:
	for b in bays:
		if b.id == id: return b
	return {}

func _toggle_block(pair: String) -> void:
	PanelCommon.set_marker(pair, not PanelCommon.blocked.has(pair)); tick(0.0)

# ------------------------------------------------------------------ keeping up with the traffic
func tick(d: float) -> void:
	_sound_t -= d
	var here := {}; var soon := []; var gone := []
	if inside: _due = Long.calling(position_id)
	for ac in Sim.aircraft:
		var id := StripLogic.bay_of(ac, position_id) if show != "later" else ""
		if _due.has(ac.id) and show != "later": id = "calls"
		if id == "" and show != "mine": id = StripLogic.coming(ac, position_id)
		if PanelCommon.sos(ac) and ac.controller != position_id and not ac.phase in [PH.CRASHED, PH.ARRIVED]: id = "sos"      # trouble on another desk is everybody's business
		if id == "" and StripLogic.next_here(ac, position_id): soon.append(ac); continue
		if id == "" and show == "all" and ac.controller != position_id and not ac.phase in [PH.CRASHED, PH.ARRIVED, PH.PARKED]: id = "rest"      # everybody who moves
		if id == "" or bay(id).is_empty(): continue
		if id == "ground" and show == "mine" and ac != Game.selected: gone.append(ac); continue
		here[ac.id] = true
		var s: FlightStrip = strips.get(ac.id)
		if s == null: s = _new_strip(ac)
		if s.leaving: s.leaving = false
		if s.bay != id: _move(s, id)
	# Delivery is finished with these: only as many as there is room for, never half a row
	if position_id == &"DEL": bay("ground")["all"] = gone.size()
	gone.sort_custom(func(x, y): return x.sched_time < y.sched_time)
	for ac in gone.slice(0, maxi(0, int((view.size.y - _own_need(here)) / _hb("ground")))):
		here[ac.id] = true; var s: FlightStrip = strips.get(ac.id)
		if s == null: s = _new_strip(ac)
		s.leaving = false
		if s.bay != "ground": _move(s, "ground")
	# the room below the own planes: who comes to this desk next, dimmed
	var key := {}; for ac in soon: key[ac.id] = StripLogic.calls_in(ac, position_id)
	soon.sort_custom(func(x, y): return key[x.id] < key[y.id])
	var room := maxi(0, int((view.size.y - _own_need(here) - UiKit.BAY_H) / _hb("soon"))) if show == "mine" else 99
	if bay("soon").is_empty(): soon = []
	if inside: room = later.share(soon, room) if show == "mine" else later.off(room)
	for ac in soon.slice(0, room):
		here[ac.id] = true; var s: FlightStrip = strips.get(ac.id)
		if s == null: s = _new_strip(ac)
		s.leaving = false
		if s.bay != "soon": _move(s, "soon")
	for id in strips.keys():
		if not here.has(id): _leave(id)
	_write(_todo.size()); for b in bays: _order(b)
	_alerts()
	_layout()
	var wake_next := {}          # only the first in line shows the wake countdown of its runway
	for b in bays:
		for id in b.list:
			var s: FlightStrip = strips.get(id)
			if s == null: continue
			s.wake = {}; s.bay_pos = position_id; s.due = _due.get(id, {})
			if position_id == &"TWR" and not s.ac.is_arrival and s.ac.phase in [PH.HOLD_SHORT, PH.LINED_UP] and not wake_next.has(s.ac.assigned_runway):
				var w := StripLogic.wake_wait(s.ac)
				if not w.is_empty(): s.wake = w; wake_next[s.ac.assigned_runway] = true
			s.selected = s.ac == Game.selected
			if _in_turn and not s.f.is_empty(): _todo.append(s)
			else: s.show_fields(StripLogic.fields(s.ac, position_id))
	_waiting = _calls().size()
	conflict = ""
	for p in Airport.PAIRS:
		var who := StripLogic.blocked_conflict(p)
		if who != "": conflict = "%s is cleared onto %s runway %s" % [who, "closed" if PanelCommon.closed_reason(p) != "" else "blocked", StripLogic.active_end(p)]
	view.size.y = size.y - top_h - (NOTE_H if conflict != "" or not banner.is_empty() else 0.0)
	if _out_of_sight(): _last = 0; return
	clock_face.look(); var now := hash([show, conflict, banner.get("text", ""), PanelCommon.is_urgent(banner), Game.is_player(position_id), _mine(), _w, size.y, _bays_look()])
	if now != _last: _last = now; board.queue_redraw(); queue_redraw()

## Everything the headlines say, to know whether they have to be drawn again.
func _bays_look() -> Array:
	var l := []
	for b in bays:
		l.append_array([b.y, b.h, b.list.size(), b.get("all", 0), b.manual])
		if b.has("pair"): l.append(_pair_words(b)); l.append(int(Sim.time - PanelCommon.blocked[b.pair]) if PanelCommon.blocked.has(b.pair) else -1)
		else: l.append(_bay_name(b))
	return l

## What the groups of this desk take, without the ones that only come.
func _own_need(here: Dictionary) -> float:
	var need := 0.0; var n := {}
	for id in here: var s: FlightStrip = strips.get(id); if s != null: n[s.bay] = n.get(s.bay, 0) + 1
	for b in bays:
		if b.id in ["soon", "rest"]: continue
		var k: int = n.get(b.id, 0) + (1 if b.has("pair") and PanelCommon.blocked.has(b.pair) else 0)
		need += 0.0 if k == 0 and _hides(b) else UiKit.BAY_H + ceili(k / float(_cols(b.id))) * _hb(b.id)
	return need

## How high the rows of a group are: on the long glass only who calls gets a large one.
func _hb(id: String) -> float: return _h if not inside else (Long.CALL_H if id in ["calls", "sos"] else Long.LINE_H)

## How many of them stand beside each other
func _cols(id: String) -> int: return maxi(1, int(size.x / Long.CARD_W)) if inside and id in ["calls", "sos"] else 1

## Groups that show no headline while nobody is in them.
func _hides(b: Dictionary) -> bool: return b.id in ["sos", "soon", "rest"] or inside and not b.has("pair") and b.id != "calls" or not b.has("pair") and position_id == &"TWR"

func _new_strip(ac: Aircraft) -> FlightStrip:
	var s := FlightStrip.new(ac); s.full_w = _w; s.size = Vector2(_w, _h); s.inside = inside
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
		s.position = Vector2(-60.0, bay(id).y + bay(id).h) # slides in from the left into its bay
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
	if b.id == "calls" and hovered and b.list.size() > 1: return      # nothing moves away under a pointing finger
	var key := {}
	for i in b.list: key[i] = StripLogic.sort_key(strips[i].ac, b.id, position_id) if b.id != "calls" else -float(_due.get(i, {}).get("rank", 0.0))
	b.list.sort_custom(func(x, y): return key[x] < key[y] if absf(key[x] - key[y]) > 0.05 else x < y)

func _alerts() -> void:
	banner = {}
	var hit := {}
	for al in Sim.alerts.values():
		var acs := PanelCommon.alert_aircraft(al); var mine := acs.any(func(a): return strips.has(a.id))
		if not mine or acs.any(func(a): return PanelCommon.sos(a)): continue # that one lies in red on the board already
		if PanelCommon.is_urgent(al):
			for a in acs: hit[a.id] = true
		if banner.is_empty() or PanelCommon.is_urgent(al) and not PanelCommon.is_urgent(banner): banner = al
	for id in strips: strips[id].alerted = hit.has(id)

func _mark_selected() -> void:
	for id in strips:
		var s: FlightStrip = strips[id]; var on := s.ac == Game.selected
		if s.selected != on: s.selected = on; s.show_fields(s.f)
		if on and s.target.y - view.goal < 0.0: view.goal = maxf(0.0, s.target.y - 44.0)
		elif on and s.target.y + s.size.y - view.goal > view.size.y: view.goal = clampf(s.target.y + s.size.y + 8.0 - view.size.y, 0.0, view.room())

## Who waits here, in the order of the order screens and of the key F: an emergency or a plane close to the runway before the longest wait.
func _calls() -> Array:
	var brain := UiKit.composer()
	if brain == null: return PanelCommon.callers(position_id)
	return brain.due(position_id).filter(func(d): return d.calling).map(func(d): return d.ac)

func _after(c: Array) -> Aircraft: return c[(c.find(Game.selected) + 1) % c.size()]

func _next_call() -> void:
	var c := _calls()
	if not c.is_empty(): PanelCommon.pick(_after(c)); Bus.ui_sound.emit("strip")
	else: Bus.toast.emit("Nobody waits for you right now", "info")

# ------------------------------------------------------------------ where everything goes
func _layout() -> void:
	var y := 0.0; _w = size.x; var need := 0.0
	for b in bays: need += _need(b)
	if need > view.size.y: _w -= 8.0
	for b in bays:
		b.y = y; var n: int = b.list.size(); var mark: bool = b.has("pair") and PanelCommon.blocked.has(b.pair)
		if n == 0 and _hides(b): b.h = 0.0; b.sy = y; continue # nobody there: no headline either
		var h := _hb(b.id); y += UiKit.BAY_H; b.sy = y
		if mark: y += h
		var cols := _cols(b.id); var cw := _w / cols
		for i in n:
			var s: FlightStrip = strips[b.list[i]]; s.full_w = cw
			if s.size.y != h: s.size.y = h; s.queue_redraw()
			s.target = Vector2((i % cols) * cw, y + (i / cols) * h)
		y += ceili(n / float(cols)) * h
		if inside and b.id == "soon" and later.visible: later.position = Vector2(0, y); later.size = Vector2(_w, Long.LINE_H); y += Long.LINE_H
		b.h = y - b.y
		if b.has("pair"): _heads[b.pair].position = Vector2(0, b.y); _heads[b.pair].size.x = _w
	view.content.size = Vector2(size.x, maxf(y, view.size.y)); board.size = view.content.size; view.content_h = y

func _need(b: Dictionary) -> float:
	var n: int = b.list.size() + (1 if b.has("pair") and PanelCommon.blocked.has(b.pair) else 0)
	return 0.0 if n == 0 and _hides(b) else UiKit.BAY_H + ceili(n / float(_cols(b.id))) * _hb(b.id) + (Long.LINE_H if inside and b.id == "soon" and later.visible else 0.0)

## The words on the strips follow in the next pictures, a few at a time.
var _todo := []
var _in_turn := false
func _write(n: int) -> void:
	for i in mini(n, _todo.size()):
		var s: Variant = _todo.pop_back()
		if is_instance_valid(s) and not s.leaving: s.show_fields(StripLogic.fields(s.ac, position_id))

func _process(d: float) -> void:
	_write(4); _in_turn = d <= 0.04; super(d); _in_turn = false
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
		if y > strips[id].target.y + strips[id].size.y * 0.5: i += 1
	b.list.insert(i, s.ac.id); b.manual = true
	_layout()

func _drop(s: FlightStrip) -> void:
	_seen_drag = null; view.drag_scroll = true; Bus.ui_sound.emit("strip"); s.queue_redraw(); _layout()

# ------------------------------------------------------------------ painting
func paint() -> void:
	var n := _mine(); var own := Game.is_player(position_id)
	if not inside: UiKit.top(self, size.x, "Planes", NAMES.get(position_id, "") + (", %d on your frequency" % n if own else ", a colleague, %d planes" % n) if show != "later" else "Who comes next")
	if conflict == "" and banner.is_empty(): return
	var bad := conflict != "" or PanelCommon.is_urgent(banner); var r := Rect2(0, size.y - NOTE_H, size.x, NOTE_H)
	draw_rect(r, UiKit.BAD_BG if bad else UiKit.WAIT_BG); UiKit.hline(self, 0, size.x, r.position.y); draw_rect(Rect2(r.position, Vector2(6, r.size.y)), UiKit.BAD if bad else UiKit.WAIT)
	UiKit.label(self, r.grow_individual(-UiKit.SIDE, 0, -10, 0), _fit(conflict if conflict != "" else str(banner.get("text", "")), size.x - UiKit.SIDE - 10.0), 21, UiKit.BAD if bad else UiKit.WAIT)

func _mine() -> int:
	var n := 0; for a: Aircraft in Sim.aircraft: if a.controller == position_id and a.phase != PH.CRASHED and a.phase != PH.ARRIVED: n += 1
	return n

## What the headline of a runway says: [word, what stands at its end, colour of that]
func _pair_words(b: Dictionary) -> Array:
	var st := StripLogic.runway_state(b.pair); var word := ""; var col := UiKit.DIM
	if st.level == 3: word = st.text; col = UiKit.BAD
	elif not b.lands and not b.starts: word = "not in use"
	elif b.lands: word = _landing_word(b)
	else: word = _start_word(b)
	if _heads[b.pair].get_meta("hot"): return [word, "touch: free again" if PanelCommon.blocked.has(b.pair) else "touch: mark as blocked", UiKit.TEXT]
	return [word, _spacing(b) if b.lands else _in_line(b), col]

## Whole words that fit on the line, from the first sentence on.
func _fit(t: String, w: float) -> String:
	if UiKit.width(t, 21) * 0.72 <= w: return t
	var l := UiKit.wrap(t, w * 1.3, 21); return l[0].trim_suffix(",").trim_suffix(".")

func _paint_bays() -> void:
	for b in bays:
		if b.h <= 0.0: continue
		var word := ""; var state := ""; var col := UiKit.DIM; var n: int = b.list.size()
		if b.has("pair"):
			var mark: bool = PanelCommon.blocked.has(b.pair); var say := _pair_words(b); word = say[0]; state = say[1]; col = say[2]
			if inside: word = Long.short(word); state = Long.short(state)
			UiKit.headline(board, b.y, _w, b.name if b.name != "" else b.rwy, word, state, col)
			if mark:
				var h := _hb(b.id); var q := Rect2(0, b.sy, _w, h); board.draw_rect(q, UiKit.BAD_BG); board.draw_rect(Rect2(q.position, Vector2(6, h)), UiKit.BAD); UiKit.hline(board, 0, _w, q.end.y)
				UiKit.label(board, Rect2(18, q.position.y, 340, h), "Runway blocked", 27 if not inside else 23, UiKit.BAD, UiKit.LEFT, true); UiKit.label(board, Rect2(_w - 218 if inside else 360.0, q.position.y, 200 if inside else _w - 378, h), "for " + UiKit.mmss(Sim.time - PanelCommon.blocked[b.pair]), 23, UiKit.DIM, UiKit.RIGHT)
		else:
			var all := maxi(n, int(b.get("all", 0))); UiKit.headline(board, b.y, _w, _bay_name(b), "" if all > 0 else ("nobody" if b.id != "calls" else "nobody right now"), str(all) if all == n and n > 1 else ("%d of %d" % [n, all] if all > n and not inside else str(all) if all > n else ""))
			if b.id == "sos": board.draw_rect(Rect2(0, b.y, _w, UiKit.BAY_H), UiKit.BAD_BG); UiKit.label(board, Rect2(UiKit.SIDE, b.y, _w - 36, UiKit.BAY_H), b.name, UiKit.S_HEAD, UiKit.BAD, UiKit.LEFT, true)
		if b.manual: UiKit.label(board, Rect2(_w - 330, b.y, 200, UiKit.BAY_H), "your order", 20, UiKit.WAIT, UiKit.RIGHT) if state.length() < 14 else null

func _bay_name(b: Dictionary) -> String:
	if b.id == "calls": return "Waiting for you" if Game.is_player(position_id) else "Waiting for the computer"
	if b.id != "vac" or b.list.is_empty(): return b.name
	return "Crossing " + StripLogic.cross_runway(strips[b.list[0]].ac) if b.list.any(func(i): return strips.has(i) and strips[i].ac.request == &"CROSS" or strips.has(i) and strips[i].ac.tags.get("cross_ok", false)) else b.name

## Who belongs to a runway: its rows, and on the long glass also the ones that stand on top because they call.
func _all_of(b: Dictionary) -> Array:
	if not inside: return b.list
	return b.list + _due.keys().filter(func(i): return strips.has(i) and StripLogic.bay_of(strips[i].ac, position_id) == b.id)

func _on_final(b: Dictionary) -> Array:
	return _all_of(b).filter(func(i): return strips.has(i) and strips[i].ac.is_arrival and not strips[i].ac.on_ground and strips[i].ac.phase in [PH.FINAL, PH.ARRIVAL] and strips[i].ac.approach_runway != "").map(func(i): return strips[i].ac)

func _landing_word(b: Dictionary) -> String:
	var l := _on_final(b); if l.is_empty(): return "nobody on final"
	var eta: float = StripLogic.Flow.landing_eta(l[0]); return "next in " + UiKit.mmss(eta) if eta >= 5.0 else "landing now"

func _spacing(b: Dictionary) -> String:
	var l := _on_final(b); return "" if l.size() < 2 else ("spacing %.1f miles" if not inside else "gap %.1f miles") % absf(PanelCommon.final_nm(l[1]) - PanelCommon.final_nm(l[0]))

## When the next one may go: the runway must be free, and the wake of the last one gone.
func _start_word(b: Dictionary) -> String:
	var st := StripLogic.runway_state(b.pair)
	if st.level == 2: return "runway taken"
	for i in _all_of(b):
		var ac: Aircraft = strips[i].ac if strips.has(i) else null
		if ac != null and not ac.is_arrival and ac.phase in [PH.HOLD_SHORT, PH.LINED_UP]:
			var w := StripLogic.wake_wait(ac); return "next slot now" if w.is_empty() else "next slot in " + UiKit.mmss(w.left)
	return "nobody ready"

func _in_line(b: Dictionary) -> String:
	var n: int = _all_of(b).filter(func(i): return strips.has(i) and not strips[i].ac.is_arrival and strips[i].ac.phase in [PH.HOLD_SHORT, PH.TAXI_OUT] and strips[i].ac.controller == position_id).size()
	return "" if n == 0 else "%d waiting" % n

## The line below the ones who come next: how many more there are. A touch shows them all, another one only the first.
class Later extends Control:
	var panel: Control
	var all := false
	var more := 0
	var hot := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; mouse_entered.connect(func(): hot = true; queue_redraw()); mouse_exited.connect(func(): hot = false; queue_redraw())
	func words() -> String: return "Show fewer" if all else ("%d more" % more if more > 0 else "")
	func off(room: int) -> int: all = false; more = 0; visible = false; panel.bay("soon").erase("all"); return room
	## How many of them are shown. The chosen plane is always among them.
	func share(l: Array, room: int) -> int:
		var was := words(); all = all and l.size() > Long.NEXT; var most := l.size() if all else mini(room, Long.NEXT)
		if most < l.size(): most = mini(most, maxi(0, room - 1))      # the line itself needs a place
		var i := l.find(Game.selected); if i >= most and most > 0: l.insert(most - 1, l.pop_at(i))
		more = maxi(0, l.size() - most); panel.bay("soon")["all"] = l.size(); visible = words() != "" and most > 0
		if words() != was: queue_redraw()
		return most
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: all = not all; UiKit.click("click"); panel.tick(0.0); accept_event()
	func _draw() -> void:
		if hot: draw_rect(Rect2(Vector2.ZERO, size), UiKit.UP)
		UiKit.label(self, Rect2(150, 0, size.x - 174, size.y), words(), 20, UiKit.TEXT if hot else UiKit.DIM); UiKit.tri(self, Vector2(UiKit.SIDE + 8.0, size.y * 0.5), 6.0, 0.0 if all else 180.0, UiKit.TEXT if hot else UiKit.DIM); UiKit.hline(self, 0, size.x, size.y)
