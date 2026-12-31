extends PanelCommon
## Delivery's map (panels/work.gd): the gates in a row with who stands there, and above them the four ways out with how many still leave that way. The planes that need a route have a name.
## A touch on a plane chooses it; while its route is being filled in, a touch on a way out changes it.

const Answers := preload("res://panels/work_answers.gd")
const Out := preload("res://panels/departures.gd")
const Gate := preload("res://panels/work_gate.gd")
const Style := UiKit.Style
const P := Aircraft.Phase
const K := 0.651                         ## pixels per metre along the building
const MID := 1317.5                      ## where the middle of the terminal is
const ROW := 622.0                       ## where the planes stand
const APRON := Rect2(406, 497, 1823, 189)
const ROSE := Vector2(1400, 240)
const DIRS := {"SALTY": ["north", Vector2(0, -1)], "EMBER": ["east", Vector2(1, 0)], "DUNES": ["south", Vector2(0, 1)], "WESTN": ["west", Vector2(-1, 0)]}

var house: Control
var still := Control.new()
var over := Control.new()
var labels := KitLabels.new()
var opt := {"tags": true, "routes": true}
var danger := {}
var _spots := {}
var _sig := 0
var _under := Rect2()                    ## where the card lies: no word is written half under it
var _len := {}                           ## how large each plane is drawn: side by side they do not touch
var _hot := ""                           ## the way out under the pointer

func build() -> void:
	rate = 0.25; labels.big = true; still.name = "Still"; mouse_exited.connect(func(): Game.hovered = null; _hot = "")
	for q in [still, over]: q.mouse_filter = Control.MOUSE_FILTER_IGNORE; q.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(q)
	still.draw.connect(_draw_still); over.draw.connect(_draw_over)
func look() -> Variant: return size
func paint() -> void: draw_rect(Rect2(Vector2.ZERO, size), Style.M_GROUND)
func home() -> void: pass
func whole() -> bool: return true
func spot(a: Aircraft) -> Vector2: return _spots.get(a.id, Vector2.INF)
func ways() -> Array: return [[Rect2(APRON.position, Vector2(APRON.size.x, 226)), 24.0], [Rect2(ROSE - Vector2(420, 210), Vector2(840, 420)), 12.0]]
static func x_of(id: String) -> float: return MID + float(Airport.stands[id].x) * K

## The way out of a plane: what is being filled in, else what its plan says.
func way_of(a: Aircraft) -> String:
	var b := UiKit.composer(); var c: Dictionary = b.cmd_of("CLEARANCE") if b != null and b.ac == a and b.pos == position_id else {}
	if c.has("sid"): for k: String in Airport.DEP_FIXES: if Airport.DEP_FIXES[k].sid == c.sid: return k
	return Out.fix_of(a)
func _going(k: String) -> Array:
	var l := Sim.aircraft.filter(func(a): return not a.is_arrival and a.on_ground and a.phase != P.CRASHED and Out.fix_of(a) == k); var t := 1e9
	for a in l: t = minf(t, Out.off_at(a))
	return [l.size(), PanelCommon.clock_at(Sim.time + t) if t < 1e4 else ""]

## Orange is who waits for this desk. That a plane has its route already or needs it later stands at the left edge.
func _waits(a: Aircraft) -> bool: return a.request != &"" and a.controller == position_id

func tick(_d: float) -> void:
	_spots.clear(); labels.begin(); var slip: Rect2 = house.card_on(self) if house != null else Rect2(); var sig := [Game.selected, Game.hovered, _hot, opt, size, Gate.picked]; var l := []
	for a: Aircraft in Sim.aircraft:
		if not a.phase in [P.PARKED, P.ARRIVED] or not Airport.stands.has(a.stand): continue
		var sel := a == Game.selected; _spots[a.id] = Vector2(x_of(a.stand), ROW); sig.append([a.id, a.request, a.has_clearance, a.stand])
		if not (a.is_arrival or sel and slip.has_area() or not opt.tags and a != Game.hovered): l.append([a, 3 if sel or a == Game.hovered else 2 if _waits(a) else 1])
	if _under != slip.grow(4.0): _under = slip.grow(4.0); still.queue_redraw()
	for id: int in _spots:
		var gap := 60.0; for o: int in _spots: if o != id: gap = minf(gap, absf(_spots[o].x - _spots[id].x))
		_len[id] = minf(UiKit.plane_px(Sim.by_id(id).type, 40.0), maxf(gap, 22.0))
	_names(l, [slip.grow(6.0)] if slip.has_area() else [])
	labels.solve(Rect2(Vector2.ZERO, size), 0.0); for k: String in DIRS: sig.append(_going(k))
	for it in labels.items: sig.append([it.text, Vector2i(it.o.at.position)])
	if Game.selected != null: sig.append(way_of(Game.selected))
	for id: String in Airport.stands: if Gate.shut(id): sig.append(id)
	var h := hash(sig); if h != _sig: _sig = h; over.queue_redraw()

## The names stand over the planes like flags, each on a line straight down: planes close together are one group, its left half has the names to the left, the right half to the right, and the higher
## the nearer to the middle, so no line runs through a name. Where a group is too large, who waits keeps his name; the others stand in the list, and a touch on the plane shows it.
const ROWS := 5
const STEP := 29.0
func _names(l: Array, taken: Array) -> void:
	l.sort_custom(func(p, q): return _spots[p[0].id].x < _spots[q[0].id].x); var group := []
	for i in l.size():
		group.append(l[i]); if i + 1 < l.size() and _spots[l[i + 1][0].id].x - _spots[l[i][0].id].x < 210.0: continue
		if group.size() > ROWS * 2: var best := group.duplicate(); best.sort_custom(func(p, q): return p[1] > q[1]); best = best.slice(0, ROWS * 2); group = group.filter(func(q): return best.any(func(b): return is_same(b, q)))
		var n := group.size()
		for k in n:
			var left := k < n / 2; var a: Aircraft = group[k][0]; var big: bool = group[k][1] > 1; var p: Vector2 = _spots[a.id]; var sz := Style.tag_big_size(a.callsign, "", not big); var y := ROW - 34.0 - sz.y - (k if left else n - 1 - k) * STEP
			var x := p.x - sz.x * 0.5 if n == 1 else p.x + 6.0 - sz.x if left else p.x - 6.0; var r := Rect2(clampf(x, APRON.position.x + 6.0, size.x - 8.0 - sz.x), y, sz.x, sz.y); if taken.any(func(t): return t.intersects(r)): continue
			labels.add(a.id, p, a.callsign, "", UiKit.DEP, {"on": group[k][1] == 3, "far": not big, "r": 18.0, "col2": UiKit.WAIT if _waits(a) else UiKit.DEP, "at": r})
		group = []

func _draw_still() -> void:
	still.draw_rect(APRON, UiKit.M_APRON); still.draw_rect(APRON, UiKit.M_EDGE, false, 2.0); var t: Dictionary = Airport.TERMINAL; var x0: float = MID + t.x0 * K; var x1: float = MID + t.x1 * K; var y := APRON.end.y + 34.0; var m := (x0 + x1) * 0.5
	var pts := PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + 85), Vector2(m + 152, y + 85), Vector2(m + 152, y + 122), Vector2(m - 152, y + 122), Vector2(m - 152, y + 85), Vector2(x0, y + 85)]); still.draw_colored_polygon(pts, UiKit.M_BUILD); pts.append(pts[0]); still.draw_polyline(pts, UiKit.M_BUILD_EDGE, 2.0, true)
	UiKit.label(still, Rect2(x0, y + 14, x1 - x0, 36), "Terminal" if not _under.intersects(Rect2(m - 60.0, y + 14, 120, 36)) else "", Style.S_CARD_TEXT, UiKit.FAINT, UiKit.CENTER); var last := -100.0
	var ids := Airport.stands.keys(); ids.sort_custom(func(a, b): return Airport.stands[a].x < Airport.stands[b].x)
	for id in ids: var x := x_of(id); UiKit.vline(still, x, APRON.end.y - 34.0, APRON.end.y - 8.0, UiKit.M_STAND); if x - last > 27.0 and not _under.intersects(Rect2(x - 14, APRON.end.y + 4, 28, 26)): UiKit.label(still, Rect2(x - 24, APRON.end.y + 4, 48, 26), str(id), 19, UiKit.FAINT, UiKit.CENTER); last = x
	for r in [60.0, 120.0, 180.0]: still.draw_arc(ROSE, r, 0, TAU, 96, UiKit.M_RING, 2.0, true)
	still.draw_rect(Rect2(ROSE - Vector2(14, 5), Vector2(28, 4)), UiKit.ON); still.draw_rect(Rect2(ROSE + Vector2(-15, 2), Vector2(30, 4)), UiKit.ON)

func _draw_over() -> void:
	var sel := Game.selected; var way := way_of(sel) if sel != null and not sel.is_arrival else ""
	for k: String in DIRS:
		var d: Vector2 = DIRS[k][1]; var on := k == way; var e := ROSE + d * 185.0; var c := UiKit.ON if on or k == _hot else UiKit.DEP; var n := _going(k)
		if on: over.draw_line(ROSE + d * 22.0, e, c, 4.0, true)
		else: UiKit.dash(over, PackedVector2Array([ROSE + d * 22.0, e]), c, 2.0, 10.0, 8.0)
		UiKit.tri(over, e, 12.0, rad_to_deg(atan2(d.x, -d.y)), c); var r := way_rect(k); var al := UiKit.RIGHT if d.x < 0.0 else UiKit.LEFT
		UiKit.label(over, Rect2(r.position, Vector2(r.size.x, 34)), "%s, %s" % [Airport.DEP_FIXES[k].sid, DIRS[k][0]], Style.S_LIST_ROW, UiKit.ON if on or k == _hot else UiKit.TEXT, al, true); UiKit.label(over, Rect2(r.position + Vector2(0, 32), Vector2(r.size.x, 30)), ("%d to go" % n[0] + (", next " + n[1] if n[1] != "" else "")) if n[0] > 0 else "nobody now", Style.S_NOTE, UiKit.DIM, al)
	for a: Aircraft in Sim.aircraft:
		if not _spots.has(a.id): continue
		var c := Color(UiKit.M_PARKED, 0.7) if a.is_arrival else UiKit.WAIT if _waits(a) else UiKit.DEP; UiKit.plane(over, _spots[a.id], 0.0, c, _len.get(a.id, 30.0), a.type)
		if a == sel: Style.ring(over, _spots[a.id], 22.0)
		elif a == Game.hovered: over.draw_arc(_spots[a.id], 27.0, 0, TAU, 40, UiKit.DIM, 2.0, true)
	if Gate.picked != "" and sel == null: over.draw_rect(Rect2(x_of(Gate.picked) - 16.0, ROW - 34.0, 32, 94), UiKit.ON, false, 2.0)
	for id: String in Airport.stands: if Gate.shut(id): UiKit.cross(over, Vector2(x_of(id), ROW + 14.0), 9.0, UiKit.BAD, 3.0)
	labels.draw(over)
static func way_rect(k: String) -> Rect2:
	var d: Vector2 = DIRS[k][1]; return Rect2(ROSE + (Vector2(24, d.y * 185.0 - (4.0 if d.y < 0.0 else 58.0)) if d.x == 0.0 else Vector2(208 if d.x > 0.0 else -548, -32)), Vector2(340, 64))

# ------------------------------------------------------------------ the pointer
func pick_at(p: Vector2) -> Aircraft:
	var best: Aircraft = null; var bd := 30.0
	for a: Aircraft in Sim.aircraft: if _spots.has(a.id) and p.distance_to(_spots[a.id]) < bd: bd = p.distance_to(_spots[a.id]); best = a
	if best == null: var id: Variant = labels.at(p); if id is int: best = Sim.by_id(id)
	return best
func _way_at(p: Vector2) -> String:
	for k: String in DIRS: var d: Vector2 = DIRS[k][1]; if way_rect(k).has_point(p) or Geometry2D.get_closest_point_to_segment(p, ROSE + d * 40.0, ROSE + d * 200.0).distance_to(p) < 22.0: return k
	return ""
func _gate_at(p: Vector2) -> String:
	var out := ""; var bd := 14.0; if p.y > ROW - 40.0 and p.y < APRON.end.y + 34.0: for id: String in Airport.stands: if absf(x_of(id) - p.x) < bd: bd = absf(x_of(id) - p.x); out = id
	return out
func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse: return
	var a := pick_at(e.position); var b := UiKit.composer(); var w := _way_at(e.position) if a == null and b != null and b.pos == position_id and not b.cmd_of("CLEARANCE").is_empty() else ""
	if e is InputEventMouseMotion: Game.hovered = a; _hot = w; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if a != null or w != "" else Control.CURSOR_ARROW; soon()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if a != null: UiKit.click(); PanelCommon.pick(a)
		elif w != "": UiKit.click("click"); b.touches += 1; b.editing = "CLEARANCE"; b.set_value("sid", Airport.DEP_FIXES[w].sid)
		else: Game.select(null); Gate.picked = _gate_at(e.position); soon()
	accept_event()
