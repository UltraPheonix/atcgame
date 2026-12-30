class_name AirportMap
extends Control
## The live map of the airfield screen: the ground, both runways in their real condition, landing beams, wind, visibility, teams, birds, fire engines and stands.
## Four layers: a shader for everything that only moves (grass, wind, fog, water), a still plan, conditions (about once a second) and what drives or flies (ten times a second).
## Tapping anything opens a small card with one sentence about it and one thing to do.

signal picked(pair)                   ## a runway was tapped
signal ordered(text)                  ## something was ordered from a card

const C = preload("res://panels/airport_common.gd")
const Surf := preload("res://panels/surface_map.gd")
const PH := Aircraft.Phase
const SX := 0.355                     ## pixels per metre, west to east: leaves room beyond both runway ends for their names, beams and wind
const SZ := 0.36                      ## and north to south: the wide field is pressed together a little
const BAND := 46.0                    ## height of a runway in pixels (much wider than life, so that its surface can be seen)
const DEPOT := {"ops": Vector2(-786, 50), "winter": Vector2(-905, 40), "electric": Vector2(-700, 45)}
const TEAM_COL := {"ops": Color("f4d35e"), "winter": Color("ff9e4f"), "electric": Color("7fb7ff")}

var s := SX                           ## for the aircraft outlines
var hits := []                        ## [{r: Rect2, kind, id}] what can be tapped, front first
var selected := AirportField.PAIRS[0]
var _ground := ColorRect.new()
var _bands := {}
var _plan := Layer.new()
var _cond := Layer.new()
var _live := Layer.new()
var card: Bubble
var _hits_c := []
var _hits_l := []
var _full: Array[Rect2] = []          ## where words stand already: labels of what moves look for another place
var _full_c: Array[Rect2] = []
var _slow := 0.0

class Layer extends Control:
	var paint := Callable()
	func _draw() -> void: if paint.is_valid(): paint.call(self)

func m(p: Vector3) -> Vector2: return Vector2(800.0 + p.x * SX, 118.0 + (p.z + 800.0) * SZ)
func w(p: Vector2) -> Vector2: return Vector2(800.0 + p.x * SX, 118.0 + (p.y + 800.0) * SZ)
func band(pair: String) -> Rect2:
	var q: Dictionary = Airport.PAIRS[pair]; var a := m(Vector3(q.x0, 0, q.z)); var b := m(Vector3(q.x1, 0, q.z)); return Rect2(a.x, a.y - BAND * 0.5, b.x - a.x, BAND)

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ground.size = size; _ground.mouse_filter = Control.MOUSE_FILTER_IGNORE; _ground.material = _mat("airport_ground"); _ground.material.set_shader_parameter("size", size); add_child(_ground)
	for l in [_plan, _cond, _live]: l.size = size; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plan)
	for p in AirportField.PAIRS:
		var c := ColorRect.new(); var r := band(p); c.position = r.position; c.size = r.size; c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.material = _mat("airport_runway"); c.material.set_shader_parameter("size", r.size); c.material.set_shader_parameter("seed", 3.0 if p == AirportField.PAIRS[0] else 11.0)
		_bands[p] = c; add_child(c)
	add_child(_cond); add_child(_live); _plan.paint = _paint_plan; _cond.paint = _paint_cond; _live.paint = _paint_live
	card = Bubble.new(); card.visible = false; add_child(card); card.done.connect(func(t): ordered.emit(t))

static func _mat(n: String) -> ShaderMaterial:
	var q := ShaderMaterial.new(); q.shader = load("res://panels/%s.gdshader" % n); return q

func update(dt: float) -> void:
	var f := C.field(); _slow -= dt
	if _slow <= 0.0 or f == null: _slow = 0.5; _conditions(f); _cond.queue_redraw()
	_live.queue_redraw()
	if card.visible: card.refresh()

func changed_now() -> void: _slow = 0.0

func _conditions(f: AirportField) -> void:
	var g: ShaderMaterial = _ground.material
	if f == null: return
	var a := deg_to_rad(f.wind_dir + 180.0); g.set_shader_parameter("wind", Vector2(sin(a), -cos(a)) * f.wind_kt)
	g.set_shader_parameter("burst", Vector4.ZERO if f.burst.is_empty() else Vector4(w(f.burst.pos).x, w(f.burst.pos).y, f.burst.r * 0.4, f.burst.kt * f._burst_power()))
	var lie := 0.0
	for k in 2:
		var p: String = AirportField.PAIRS[k]; var fog := []; var u := []; var v := []
		for i in 3:
			var q: Dictionary = f.surface[p][i]; fog.append(clampf(1.0 - f.true_rvr(p, i) / 5000.0, 0.0, 1.0)); lie = maxf(lie, clampf((q.snow + q.slush) / 6.0, 0.0, 1.0))
			u.append(Vector4(q.water, q.snow, q.slush, q.ice)); v.append(Vector4(q.rubber, q.chem, fog[i], 0.0))
		g.set_shader_parameter("fog_n" if k == 0 else "fog_s", Vector3(fog[0], fog[1], fog[2])); _bands[p].material.set_shader_parameter("a", u); _bands[p].material.set_shader_parameter("b", v)
	g.set_shader_parameter("white", maxf(lie, clampf(f.snow, 0.0, 1.0) * 0.4 if f.temp_c <= 0.5 else 0.0)); g.set_shader_parameter("wet", clampf(f.rain * 1.4, 0.0, 1.0))

# ================================================================== the still plan
func _paint_plan(ci: Control) -> void:
	var slab := func(x0: float, x1: float, z0: float, z1: float, col: Color, edge := Color.TRANSPARENT) -> void:
		var a := m(Vector3(x0, 0, z0)); var r := Rect2(a, m(Vector3(x1, 0, z1)) - a); UiKit.box(ci, r, col, 3, edge, 1 if edge.a > 0.0 else 0)
	for r in [[-1390, 1390, -92, 70], [-1345, -1010, 40, 96], [1205, 1350, -60, 40]]: slab.call(r[0], r[1], r[2], r[3], Color("1b2a33"))
	var tx := Color("2c3f4a")
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a > e.b or e.kind == "runway" or e.kind == "stand": continue
		ci.draw_line(m(Airport.nodes[e.a].p), m(Airport.nodes[e.b].p), tx, 8.0, true)
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a < e.b and e.kind != "runway" and e.kind != "stand": ci.draw_line(m(Airport.nodes[e.a].p), m(Airport.nodes[e.b].p), Color("6e6235", 0.55), 1.0, true)
	var t: Dictionary = Airport.TERMINAL; slab.call(t.x0, t.x1, t.z0, t.z1, Color("0d1a23"), Color("3d6079"))
	for b in [[-1330, -1030, 104, 150], [770, 1060, 70, 104], [1225, 1335, 46, 80]]: slab.call(b[0], b[1], b[2], b[3], Color("0c1a24"), Color("2a4354"))
	for p in AirportField.PAIRS:
		var r := band(p); ci.draw_rect(r.grow_individual(14, 3, 14, 3), Color("0e181e"))
	# the words stand below the stands, the tower is the dot between them
	var tw := m(Airport.TOWER_POS); var a0 := m(Vector3(t.x0, 0, t.z0)); var a1 := m(Vector3(t.x1, 0, t.z1)); ci.draw_circle(Vector2(tw.x, a1.y - 12.0), 4.0, Color("8fb7cc"), true, -1.0, true)
	UiKit.label(ci, Rect2(a0.x, a1.y - 24.0, tw.x - a0.x, 24), "Terminal", 20, Color("6f90a4"), UiKit.CENTER); UiKit.label(ci, Rect2(tw.x + 12, a1.y - 24.0, 80, 24), "Tower", 20, Color("6f90a4"))

# ================================================================== conditions
func _paint_cond(ci: Control) -> void:
	_hits_c = []; _full = []; var f := C.field()
	if f == null: UiKit.label(ci, Rect2(0, 200, size.x, 40), "The airfield is asleep. It wakes up with the next shift.", 24, UiKit.DIM, UiKit.CENTER); return
	for e in AirportField.ENDS: _beam(ci, f, e)
	for p in AirportField.PAIRS: _runway(ci, f, p)
	for e in AirportField.ENDS: _wind_chip(ci, f, e)
	_stands(ci, f); _fire(ci, f); _supply(ci, f); _full_c = _full

func _runway(ci: Control, f: AirportField, pair: String) -> void:
	var r := band(pair); var white := Color(0.86, 0.90, 0.92, 0.85)
	if pair == selected: UiKit.box(ci, r.grow(5), Color.TRANSPARENT, 4, Color(UiKit.ACCENT, 0.55), 2)
	for sx in [r.position.x + 5.0, r.end.x - 21.0]: for i in 6: ci.draw_rect(Rect2(sx, r.position.y + 5.0 + i * 6.6 + (1.0 if i > 2 else 0.0), 16, 3), Color(white, 0.7))
	for x in range(int(r.position.x) + 40, int(r.end.x) - 50, 30): ci.draw_rect(Rect2(x, r.position.y + BAND * 0.5 - 0.8, 16, 1.6), Color(white, 0.42))
	var tw3 := r.size.x / 3.0; var closed := PanelCommon.closed_reason(pair) != ""; var foggy := false
	for i in 3:
		var tr := Rect2(r.position.x + tw3 * i, r.position.y, tw3, BAND); var c := f.code(pair, i); var words := f.surface_text(pair, i)
		if i > 0: ci.draw_line(tr.position, tr.position + Vector2(0, BAND), Color(0.7, 0.85, 0.9, 0.30), 1.5)
		var tw := UiKit.width(words, 22) if c < 6 else 0.0; var full := 36.0 + (tw + 22.0 if c < 6 else 0.0); var x := tr.get_center().x - full * 0.5; var y := tr.get_center().y - 17.0
		if f.debris.has(pair) and f.debris[pair].known: # the code steps aside for what lies there
			var dx: float = r.position.x + r.size.x * float(f.debris[pair].x); if dx > x - 18.0 and dx < x + full + 18.0: x = dx + 24.0 if dx < tr.get_center().x else dx - 24.0 - full
		if c < 6: UiKit.box(ci, Rect2(x + 14, y + 2, full - 14, 30), Color(0.02, 0.05, 0.07, 0.80), 6); UiKit.label(ci, Rect2(x + 44, y + 2, tw + 4, 30), words, 22, UiKit.TEXT)
		UiKit.box(ci, Rect2(x, y, 34, 34), Color(C.CODE_COL[c]).darkened(0.72 if c >= 5 else 0.55), 6, C.CODE_COL[c], 2); UiKit.label(ci, Rect2(x, y, 34, 34), str(c), 26, C.CODE_COL[c].lightened(0.35), UiKit.CENTER, true)
		_full.append(Rect2(x, y, full, 34)); _hits_c.append({"r": tr, "kind": "third", "id": [pair, i]})
		if f.rvr[pair][i] < 5900.0: foggy = true
	if closed: # a white cross at both ends, as painters do it
		for x in [r.position.x + 60, r.end.x - 60]: UiKit.cross(ci, Vector2(x, r.get_center().y), 15.0, Color("ffe9a8"), 6.0)
		_place(ci, Vector2(r.position.x + r.size.x * 0.75, r.get_center().y), [Vector2(0, -42)], "Closed", UiKit.ALERT, true)
	for i in 3 if foggy else 0:
		var v: float = f.rvr[pair][i]; var bad: bool = f.faults.has("rvr_%s_%d" % [pair, i]); var col := UiKit.TEXT if v >= 4000.0 else (UiKit.WARN if v >= 1800.0 else UiKit.ALERT); var t := ("%s ft" % PanelCommon.thousands(int(snappedf(v, 100.0 if v > 1000.0 else 50.0))) if v < 5900.0 else "clear") + (" ?" if bad else "")
		var rr := Rect2(r.position.x + tw3 * (i + 0.5) - 58, r.end.y + 6, 116, 26); UiKit.box(ci, rr, Color(0.02, 0.05, 0.07, 0.78), 13, Color(col, 0.5), 1); _eye(ci, rr.position + Vector2(18, 13), col); UiKit.label(ci, Rect2(rr.position.x + 32, rr.position.y, 80, 26), t, 20, col); _full.append(rr)
		_hits_c.append({"r": rr.grow(4), "kind": "rvr", "id": [pair, i]})
	if f.debris.has(pair) and f.debris[pair].known:
		var at := Vector2(r.position.x + r.size.x * f.debris[pair].x, r.get_center().y); _tag(ci, at, "Debris", UiKit.ALERT, true); _full.append(Rect2(at - Vector2(50, 42), Vector2(100, 26))); _hits_c.push_front({"r": Rect2(at - Vector2(50, 24), Vector2(100, 48)), "kind": "debris", "id": pair})

static func _eye(ci: CanvasItem, c: Vector2, col: Color) -> void:
	ci.draw_arc(c + Vector2(0, 5), 10.5, PI * 1.18, PI * 1.82, 10, col, 1.6, true); ci.draw_arc(c - Vector2(0, 5), 10.5, PI * 0.18, PI * 0.82, 10, col, 1.6, true); ci.draw_circle(c, 2.8, col, true, -1.0, true)

func _tag(ci: CanvasItem, at: Vector2, t: String, col: Color, pulse := false) -> void:
	var tw := UiKit.width(t, 20, true) + 20.0
	if pulse: ci.draw_arc(at, 15.0 + 7.0 * fposmod(Time.get_ticks_msec() * 0.001, 1.0), 0, TAU, 28, Color(col, 0.8 - 0.7 * fposmod(Time.get_ticks_msec() * 0.001, 1.0)), 2.5, true)
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -11), at + Vector2(11, 0), at + Vector2(0, 11), at + Vector2(-11, 0)]), col); UiKit.box(ci, Rect2(at.x - tw * 0.5, at.y - 42, tw, 26), Color(0.05, 0.03, 0.03, 0.88), 5, col, 1); UiKit.label(ci, Rect2(at.x - tw * 0.5, at.y - 42, tw, 26), t, 20, col.lightened(0.3), UiKit.CENTER, true)

func _beam(ci: Control, f: AirportField, e: String) -> void:
	var pair: String = AirportField.SIDE[e]; var r := band(pair); var east := e.begins_with("27"); var x0 := r.end.x + 16.0 if east else r.position.x - 16.0; var x1 := size.x if east else 0.0; var y := r.get_center().y; var s_: Dictionary = f.ils[e]; var ok := f.ils_ok(e); var wob := f.beam_wobble(e)
	if s_.on:
		var col := UiKit.GOOD if ok else (UiKit.ACCENT if s_.check > 0.0 and f.has_power() else UiKit.ALERT); if ok and wob > 0.15: col = UiKit.WARN
		var h0 := 5.0; var h1 := 14.0;  var a := 0.42 if ok or UiKit.blink(1.0) else 0.12
		if ok or s_.check > 0.0: ci.draw_polygon(PackedVector2Array([Vector2(x0, y - h0), Vector2(x1, y - h1), Vector2(x1, y + h1), Vector2(x0, y + h0)]), PackedColorArray([Color(col, a), Color(col, a * 0.25), Color(col, a * 0.25), Color(col, a)]))
		ci.draw_line(Vector2(x0, y - h0), Vector2(x1, y - h1), Color(col, 0.55), 1.4, true); ci.draw_line(Vector2(x0, y + h0), Vector2(x1, y + h1), Color(col, 0.55), 1.4, true)
		# the area nothing large may stand in while crews fly the beam
		var hold := r.grow_individual(0, 13, 0, 13); hold.position.x = r.position.x + (0.0 if east else r.size.x * 0.62); hold.size.x = r.size.x * 0.38; var hc := Color(UiKit.WARN, 0.75) if wob > 0.15 else Color(UiKit.GOOD, 0.34 if f.low_vis else 0.20)
		for q in [[hold.position, Vector2(hold.end.x, hold.position.y)], [Vector2(hold.position.x, hold.end.y), hold.end], [hold.position, Vector2(hold.position.x, hold.end.y)], [Vector2(hold.end.x, hold.position.y), hold.end]]: ci.draw_dashed_line(q[0], q[1], hc, 1.6, 7.0)
		if wob > 0.15: _place(ci, hold.get_center(), [Vector2(0, -52), Vector2(0, 52)], "Beam blocked: keep this clear", UiKit.WARN)
	# the name and both transmitters stand above the beam, the wind below it
	var nx := _beyond(r, east); UiKit.label(ci, Rect2(nx, y - 47, 62, 30), e, 28, UiKit.TEXT if s_.on or f.active.arr.has(e) or f.active.dep.has(e) else UiKit.DIM, UiKit.LEFT, true); _full.append(Rect2(nx, y - 47, 122, 30))
	for t in [1, 2]:
		var c := Vector2(nx + 78 + (t - 1) * 30, y - 31); var bad: bool = f.faults.has("loc_%s_%d" % [e, t]) or f.faults.has("gp_%s_%d" % [e, t]); var live: bool = s_.on and s_.tx == t
		var col := UiKit.ALERT if bad else (UiKit.GOOD if live and s_.check <= 0.0 else (UiKit.ACCENT if live else UiKit.FAINT))
		if live and (not s_.check > 0.0 or UiKit.blink()): ci.draw_circle(c, 11.5, Color(col, 0.9), true, -1.0, true); UiKit.label(ci, Rect2(c - Vector2(12, 12), Vector2(24, 24)), str(t), 20, UiKit.BG, UiKit.CENTER, true)
		else: ci.draw_circle(c, 11.5, Color(0.02, 0.05, 0.07, 0.8), true, -1.0, true); ci.draw_arc(c, 11.0, 0, TAU, 24, col, 1.6, true); UiKit.label(ci, Rect2(c - Vector2(12, 12), Vector2(24, 24)), str(t), 20, col, UiKit.CENTER)
		if bad: UiKit.cross(ci, c, 9.0, Color(UiKit.ALERT, 0.8), 2.0)
	_hits_c.append({"r": Rect2(nx - 4, y - 50, 136, 62), "kind": "ils", "id": e})

## Left edge of the words beyond a runway end. In the west a road for the teams passes between them and the runway.
func _beyond(r: Rect2, east: bool) -> float: return r.end.x + 24.0 if east else r.position.x - 184.0

func _pill(ci: CanvasItem, c: Vector2, t: String, col: Color, bold := false) -> Rect2:
	var r := _pill_at(c, t, bold); UiKit.box(ci, r, Color(0.02, 0.05, 0.07, 0.86), 13, Color(col, 0.7), 1); UiKit.label(ci, r, t, 20, col, UiKit.CENTER, bold); return r
func _pill_at(c: Vector2, t: String, bold := false) -> Rect2: var tw := UiKit.width(t, 20, bold) + 24.0; return Rect2(clampf(c.x - tw * 0.5, 4.0, size.x - tw - 4.0), clampf(c.y - 13.0, 4.0, size.y - 30.0), tw, 26)
## A pill beside `at`: the first of these places where no other words stand, else the one that covers the least of them.
func _place(ci: CanvasItem, at: Vector2, tries: Array, t: String, col: Color, bold := false) -> void:
	var best: Vector2 = tries[0]; var least := INF
	for d: Vector2 in tries:
		var r := _pill_at(at + d, t, bold).grow(2.0); var over := 0.0
		for q in _full: over += r.intersection(q).get_area()
		if over < least: least = over; best = d
		if over <= 0.0: break
	_full.append(_pill(ci, at + best, t, col, bold))

func _wind_chip(ci: Control, f: AirportField, e: String) -> void:
	var r := band(AirportField.SIDE[e]); var stuck: bool = f.faults.has("wind_" + e); var v: Dictionary = f.wind[e]; var nx := _beyond(r, e.begins_with("27")); var y := r.get_center().y; var gusts: bool = v.gust > v.kt + 4.0 and v.kt >= 1.5
	var sh := f.shear(e); var hot := absf(sh) >= 15.0; var col := UiKit.TEXT if not hot else (UiKit.ALERT if sh <= -30.0 else UiKit.WARN); if stuck: col = UiKit.WARN
	var box := Rect2(nx, y + 17, 146, 50 if gusts else 36); UiKit.box(ci, box, Color(0.02, 0.05, 0.07, 0.84), 8, Color(col, 0.8 if hot or stuck else 0.28), 2 if hot else 1); _full.append(box)
	var c := Vector2(box.position.x + 19, box.get_center().y); var d := Vector2(0, 1).rotated(deg_to_rad(v.dir)); ci.draw_arc(c, 14.0, 0, TAU, 28, Color(col, 0.25), 1.4, true)
	if v.kt >= 1.5: PanelCommon.arrow(ci, c - d * 13.0, c + d * 14.0, col if stuck or hot else UiKit.ACCENT, 3.0, 8.5)
	UiKit.label(ci, Rect2(box.position.x + 38, box.position.y + (2 if gusts else 6), 100, 24), C.wind_text({"dir": v.dir, "kt": v.kt, "gust": 0.0}), 21, col)
	if gusts: UiKit.label(ci, Rect2(box.position.x + 38, box.position.y + 25, 100, 24), "gusts %d" % roundi(v.gust), 21, col)
	if stuck: _place(ci, Vector2(nx + 70, y), [Vector2(0, -62)], "Sensor stuck", UiKit.WARN)
	elif hot: _place(ci, Vector2(nx + 70, y), [Vector2(0, -62)], "%d kt %s" % [int(snappedf(absf(sh), 5.0)), "lost" if sh < 0.0 else "gained"], col, true)
	_hits_c.append({"r": box.grow(6), "kind": "wind", "id": e})

func _stands(ci: Control, f: AirportField) -> void:
	var here := {}
	for ac: Aircraft in Sim.aircraft: if ac.stand != "" and ac.phase in [PH.PARKED, PH.PUSHBACK] : here[ac.stand] = ac
	for id in Airport.stands:
		var st: Dictionary = Airport.stands[id]; var p := m(Vector3(st.x, 0, st.z)); var shut: bool = not f.stand_ok(str(id)); var r := Rect2(p - Vector2(5, 9), Vector2(10, 17)); var ac: Aircraft = here.get(str(id))
		if ac != null:
			var col := UiKit.mix(UiKit.DIM, UiKit.LINE2, 0.5)
			if f.deicing.busy.has(ac.id): col = Color("63b8ff") if UiKit.blink(1.0) else Color("3a7fb8")
			elif f.treated.has(ac.id): col = Color("7fe3e0")
			elif ac.id in f.deicing.queue: col = UiKit.WARN
			UiKit.box(ci, r, col, 3)
		elif not LongStay.on(str(id)).is_empty(): UiKit.box(ci, r, UiKit.mix(UiKit.DIM, UiKit.LINE2, 0.75), 3)
		else: UiKit.box(ci, r, Color(0.05, 0.10, 0.14, 0.7), 3, Color(UiKit.LINE2, 0.8), 1)
		if shut: UiKit.cross(ci, r.get_center(), 8.0, UiKit.ALERT, 3.0)
		_hits_c.append({"r": r.grow_individual(3, 6, 3, 6), "kind": "stand", "id": str(id)})

## The fire station: three bays, each engine filled with as much water as it carries.
func _fire(ci: Control, f: AirportField) -> void:
	var y := 442.0; var cat := f.fire_category(); var col := UiKit.TEXT if cat >= 9 else (UiKit.WARN if cat >= 7 else UiKit.ALERT); var box := Rect2(m(Vector3(Airport.TERMINAL.x0, 0, 0)).x - 142, y - 28, 138, 62); UiKit.box(ci, box, Color("0d1a23"), 5, Color(col, 0.35) if cat < 9 else Color("35536a"), 1)
	var away := C.engines_out() != ""; UiKit.label(ci, Rect2(box.position.x, box.position.y + 1, box.size.x, 28), "Engines out" if away else "Fire cover %d" % cat, 20, UiKit.WARN if away else col, UiKit.CENTER)
	for i in 3:
		var t: Dictionary = f.trucks[i]; var r := Rect2(box.position.x + 6 + i * 43, y + 3, 40, 24); var k: float = t.water / 12000.0 if t.state != "refill" else lerpf(t.water / 12000.0, 1.0, clampf(1.0 - t.t / maxf(60.0 + (12000.0 - t.water) / 45.0, 1.0), 0.0, 1.0))
		_truck(ci, r, "out" if away and t.state == "station" else t.state, k)
	_hits_c.append({"r": box, "kind": "fire", "id": ""}); _full.append(box)

static func _truck(ci: CanvasItem, r: Rect2, state: String, k: float) -> void:
	if state == "out": UiKit.box(ci, r, Color.TRANSPARENT, 3, Color(UiKit.WARN, 0.7), 1); UiKit.label(ci, r, "out", 20, UiKit.WARN, UiKit.CENTER); return
	var red := Color("c8463a") if state != "fault" else Color("5a3a38"); var body := Rect2(r.position + Vector2(0, 2), Vector2(r.size.x * 0.70, r.size.y - 7)); UiKit.box(ci, body, Color("16080a"), 2, red, 2); var tank := body.grow(-3.0)
	ci.draw_rect(Rect2(tank.position.x, tank.position.y, tank.size.x * clampf(k, 0.0, 1.0), tank.size.y), Color("4aa8e8") if state != "refill" or UiKit.blink(1.0) else Color("2f6f9e"))
	UiKit.box(ci, Rect2(body.end.x + 1, r.position.y + 5, r.size.x * 0.27, r.size.y - 10), red, 2); for x in [0.18, 0.52, 0.84]: ci.draw_circle(Vector2(r.position.x + r.size.x * x, r.end.y - 4), 3.2, Color("9db0bc"), true, -1.0, true)
	if state == "fault": UiKit.cross(ci, r.get_center(), 9.0, UiKit.ALERT, 3.0)

## Fuel and electricity: two quiet chips that only take colour when something is wrong.
func _supply(ci: Control, f: AirportField) -> void:
	var fl := f.fuel_flow(); var fr := Rect2(16, 414, 178, 62); var fc := UiKit.TEXT if fl > 0.9 else (UiKit.WARN if fl > 0.0 else UiKit.ALERT); UiKit.box(ci, fr, Color("0d1a23"), 5, Color("35536a") if fl > 0.9 else Color(fc, 0.6), 1)
	UiKit.label(ci, Rect2(fr.position.x + 12, fr.position.y + 2, 160, 28), "Fuel stopped" if f.fuel_stop else "Fuel %d %%" % roundi(f.tank_l / 6400.0), 20, fc); PanelCommon.meter(ci, Rect2(fr.position.x + 12, fr.position.y + 34, 88, 16), f.tank_l / 640000.0, Color("5aa7c7"))
	for i in 2: var k := "AB"[i]; var on: bool = f.pumps[k] and not f.faults.has("pump_" + k) and fl > 0.0; PanelCommon.lamp(ci, Vector2(fr.position.x + 120 + i * 34, fr.position.y + 42), 7.0, UiKit.GOOD if on else UiKit.ALERT, true)
	_hits_c.append({"r": fr, "kind": "fuel", "id": ""}); _full.append(fr)
	var pr := Rect2(size.x - 194, 414, 178, 62); var good := f.has_power(); var both := not f.faults.has("feed_north") and not f.faults.has("feed_south"); var pc := UiKit.ALERT if not good else (UiKit.TEXT if both else UiKit.WARN); UiKit.box(ci, pr, Color("0d1a23"), 5, Color("35536a") if good and both else Color(pc, 0.6), 1)
	UiKit.label(ci, Rect2(pr.position.x + 12, pr.position.y + 2, 160, 28), "Electricity" if good else "No electricity", 20, pc)
	for i in 2:
		var g: String = ["north", "south"][i]; var use := f.grid == g; var dead: bool = f.faults.has("feed_" + g); var q := Rect2(pr.position.x + 12 + i * 80, pr.position.y + 31, 74, 24); var col := UiKit.ALERT if dead else (UiKit.GOOD if use else UiKit.FAINT)
		UiKit.box(ci, q, Color(col, 0.16) if use else Color.TRANSPARENT, 4, Color(col, 0.8), 1); UiKit.label(ci, q, g.capitalize(), 20, col.lightened(0.25), UiKit.CENTER); if dead: ci.draw_line(q.position + Vector2(4, 12), q.position + Vector2(70, 12), UiKit.ALERT, 2.0, true)
	_hits_c.append({"r": pr, "kind": "power", "id": ""}); _full.append(pr)

# ================================================================== what moves
func _paint_live(ci: Control) -> void:
	_hits_l = []; _full = _full_c.duplicate(); var f := C.field()
	if f == null: return
	for ac: Aircraft in Sim.aircraft:
		if ac.phase in [PH.PARKED, PH.ARRIVED] or ac.alt() > 3000.0: continue
		var p := m(ac.pos)
		if not Rect2(Vector2.ZERO, size).grow(30).has_point(p): continue
		var on := ac.on_ground and Airport.pair_of(ac.pos, 10.0) != ""; var col := UiKit.ac_color(ac); if ac.on_ground and not on: col = UiKit.mix(col, UiKit.DIM, 0.5)
		var k := (34.0 if on or not ac.on_ground else 22.0) / float(ac.perf().len); var pts := Transform2D(deg_to_rad(ac.heading), Vector2(k, k), 0.0, p) * (Surf.shape(ac.type) as PackedVector2Array); ci.draw_colored_polygon(pts, col)
		if on or not ac.on_ground: _place(ci, p, [Vector2(0, -36), Vector2(0, 36), Vector2(0, -64), Vector2(0, 64)], ac.callsign, col)
		if f.treated.has(ac.id): var left: float = f.treated[ac.id]; _place(ci, p, [Vector2(0, 26), Vector2(0, -26), Vector2(0, 54), Vector2(0, -54)], C.dur(left), Color("7fe3e0") if left > 300.0 else (UiKit.WARN if left > 120.0 else UiKit.ALERT))
	for v in Sim.vehicles:
		if v is Dictionary and v.has("pos") and str(v.get("kind", "")) == "fire" and v.pos.distance_to(Vector3(-820, 0, 46)) > 40.0: var p := m(v.pos); ci.draw_circle(p, 5.0, Color("ff6a55"), true, -1.0, true); if UiKit.blink(3.0): ci.draw_arc(p, 9.0, 0, TAU, 20, Color("6fb3ff"), 2.0, true)
	for fl in f.flocks: if not fl.away: _birds(ci, f, fl)
	if not f.drone.is_empty(): var p := w(f.drone.pos); _tag(ci, p, "Drone", UiKit.ALERT, true); _hits_l.append({"r": Rect2(p - Vector2(44, 44), Vector2(88, 66)), "kind": "drone", "id": ""})
	if not f.burst.is_empty() and f._burst_power() > 0.15: _place(ci, w(f.burst.pos), [Vector2.ZERO, Vector2(0, -40), Vector2(0, 40), Vector2(-160, 0), Vector2(-160, -40), Vector2(160, 0)], "Burst of wind", UiKit.WARN)
	for j in f.jobs: if j.state != "queued": _team(ci, f, j)

func _birds(ci: Control, f: AirportField, fl: Dictionary) -> void:
	var c := w(fl.pos); var t := Time.get_ticks_msec() * 0.001; var risk: bool = absf(fl.pos.y + 800.0) < 170.0 or absf(fl.pos.y + 400.0) < 170.0; var col := UiKit.WARN if risk else Color("9fb4bf")
	if not Rect2(Vector2.ZERO, size).grow(-24.0).has_point(c): return      # out over the bay, off the map
	for i in mini(9, 3 + int(fl.n / 8.0)):
		var p := c + Vector2(sin(i * 2.4) * (8.0 + i * 3.1), cos(i * 1.7) * (5.0 + i * 1.3)); var up := sin(t * 6.0 + i * 1.3) * 3.0; ci.draw_polyline(PackedVector2Array([p + Vector2(-6, -2.0 - up), p, p + Vector2(6, -2.0 - up)]), col, 1.8, true)
	if risk: _place(ci, c, [Vector2(0, 28), Vector2(0, -32), Vector2(0, 56), Vector2(0, -58)], "%d %s" % [fl.n, fl.kind], col)
	_hits_l.append({"r": Rect2(c - Vector2(38, 26), Vector2(76, 68)), "kind": "birds", "id": fl.id})

const FAULT_AT := {"feed": Vector2(1370, 60), "pump": Vector2(-1500, 60), "truck": Vector2(-822, 60), "radar": Vector2(560, 100), "smr": Vector2(0, 95), "belt": Vector2(300, 100), "reg": Vector2(900, 80), "bar": Vector2(300, -310)}
static func fault_at(id: String) -> Vector2:
	var p := id.split("_")
	match p[0]:
		"loc": var e := AirportField.end_pos(p[1]); return Vector2(-e.x + (-150.0 if e.x > 0.0 else 150.0), e.y)
		"gp": return AirportField.end_pos(p[1]) + Vector2(-300.0 if p[1].begins_with("27") else 300.0, 110.0)
		"wind": return AirportField.end_pos(p[1]) + Vector2(-420.0 if p[1].begins_with("27") else 420.0, 120.0)
		"rvr", "drain": var q: Dictionary = Airport.PAIRS[p[1]]; return Vector2(lerpf(q.x0, q.x1, (int(p[2]) + 0.5) / 3.0), q.z + 110.0)
		"bridge": var st: Dictionary = Airport.stands.get(p[1], {}); return Vector2(st.x, st.z) if not st.is_empty() else Vector2(0, 60)
	return FAULT_AT.get(p[0], Vector2(0, 60))

## Where a team is now: on its way along the taxiways, at the holding point, on the runway or beside it. [Vector2 (x, z), heading along x]
static func team_at(f: AirportField, j: Dictionary) -> Vector2:
	var from: Vector2 = DEPOT[j.team]; var on: bool = AirportField.JOBS[j.kind][3] and j.pair != ""; var hold := Vector2.ZERO; var way := [from]
	if on:
		var q: Dictionary = Airport.PAIRS[j.pair]; hold = Vector2(q.x0 + 40.0, q.z + 95.0)
		if j.pair == "09L/27R": way.append_array([Vector2(from.x, -220), Vector2(-1790, -220), Vector2(-1790, -600), Vector2(-1360, -600)])
		else: way.append_array([Vector2(from.x, -220), Vector2(-1660, -220)])
	else: hold = fault_at(j.target) if j.target != "" else Vector2(0, -220); way.append(Vector2(from.x, -145)); way.append(Vector2(hold.x, -145))
	way.append(hold)
	match j.state:
		"asks": return hold
		"working": return Vector2(lerpf(Airport.PAIRS[j.pair].x0, Airport.PAIRS[j.pair].x1, j.x), Airport.PAIRS[j.pair].z) if on else hold
		"leaving": var q: Dictionary = Airport.PAIRS[j.pair]; return Vector2(lerpf(q.x0, q.x1, j.x), q.z + 105.0 * clampf(1.0 - j.t / maxf(float(AirportField.JOBS[j.kind][4]), 18.0), 0.0, 1.0))
	var full := 0.0
	for i in way.size() - 1: full += way[i].distance_to(way[i + 1])
	var go := full * clampf(1.0 - j.t / float(AirportField.TEAMS[j.team][1]), 0.0, 1.0)
	for i in way.size() - 1:
		var l: float = way[i].distance_to(way[i + 1])
		if go <= l: return way[i].lerp(way[i + 1], go / maxf(l, 0.1))
		go -= l
	return hold

func _team(ci: Control, f: AirportField, j: Dictionary) -> void:
	var p := w(team_at(f, j)); var col: Color = TEAM_COL[j.team]; var asks: bool = j.state == "asks"; var n: int = 3 if j.kind in ["plough", "sweep"] and j.state == "working" else 1; var t := fposmod(Time.get_ticks_msec() * 0.001, 1.4) / 1.4
	if asks: for i in 2: var q := fposmod(t + i * 0.5, 1.0); ci.draw_arc(p, 14.0 + q * 26.0, 0, TAU, 32, Color(UiKit.ACCENT, (1.0 - q) * 0.9), 3.0, true)
	if j.state == "working" and AirportField.JOBS[j.kind][3]: # the part that is done
		var r := band(j.pair); ci.draw_line(Vector2(r.position.x, r.position.y - 5), Vector2(p.x, r.position.y - 5), Color(col, 0.9), 3.0, true)
	for i in n: _car(ci, p + Vector2(-i * 19.0, (i - (n - 1) * 0.5) * 13.0), col)
	var north := p.y < 200.0; var ty := p.y + (31.0 if asks or j.state == "driving" or not north else -40.0)
	if j.state == "working" and AirportField.JOBS[j.kind][3]: ty = band(j.pair).position.y - 22.0
	_place(ci, Vector2(p.x, ty), [Vector2.ZERO, Vector2(0, p.y * 2.0 - ty * 2.0), Vector2(90, 0), Vector2(0, 28), Vector2(0, -28)], "%s asks" % j.name if asks else j.name, UiKit.ACCENT if asks else col, asks); _hits_l.append({"r": Rect2(p - Vector2(46, 34), Vector2(92, 74)), "kind": "team", "id": j.id})

static func _car(ci: CanvasItem, p: Vector2, col: Color) -> void:
	UiKit.box(ci, Rect2(p - Vector2(12, 7), Vector2(24, 14)), Color(0.02, 0.04, 0.05, 0.9), 4); UiKit.box(ci, Rect2(p - Vector2(10.5, 5.5), Vector2(21, 11)), col, 3); ci.draw_rect(Rect2(p + Vector2(3, -4), Vector2(3.5, 8)), Color(0.05, 0.08, 0.1, 0.85))
	if UiKit.blink(2.2): ci.draw_circle(p + Vector2(-3, 0), 3.0, Color("fff2c4"), true, -1.0, true); ci.draw_circle(p + Vector2(-3, 0), 8.0, Color(1.0, 0.8, 0.3, 0.30), true, -1.0, true)

# ================================================================== tapping
func hit(p: Vector2) -> Dictionary:
	for l in [_hits_l, _hits_c]: for h in l: if h.r.has_point(p): return h
	return {}

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT): return
	accept_event(); var h := hit(e.position)
	if h.is_empty() or C.field() == null: card.close(); return
	Bus.ui_sound.emit("click")
	if h.kind == "third": selected = h.id[0]; picked.emit(h.id[0]); _slow = 0.0
	card.open(h, e.position, size)

## The small card about one thing.
class Bubble extends Control:
	signal done(text)
	var about := {}
	var btn := UiKit.Btn.new("", UiKit.Btn.PRIMARY, 21, Vector2(200, 46))
	var x := UiKit.Btn.new("", UiKit.Btn.GHOST, 20, Vector2(40, 40))
	var info := {}
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP; x.closable = true; add_child(btn); add_child(x); x.pressed.connect(close)
		btn.pressed.connect(func():
			var f := AirportCommon.field(); if f == null or not info.has("run"): return
			var r: Variant = info.run.call(); done.emit(str(r.get("text", "")) if r is Dictionary else ""); close())
	func close() -> void: visible = false; about = {}
	func open(h: Dictionary, at: Vector2, room: Vector2) -> void:
		about = h; refresh()
		if info.is_empty(): close(); return
		visible = true; size = Vector2(430, 70.0 + _rows().size() * 27.0 + (58.0 if info.has("run") else 0.0))
		position = Vector2(clampf(at.x + 24.0 if at.x < room.x - 480.0 else at.x - size.x - 24.0, 8.0, room.x - size.x - 8.0), clampf(at.y - 40.0, 8.0, room.y - size.y - 8.0)); x.position = Vector2(size.x - 48, 8); btn.position = Vector2(20, size.y - 62); btn.size = Vector2(size.x - 40, 46)
	func _rows() -> Array:
		var out := []
		for l in info.get("lines", []): out.append_array(Array(UiKit.wrap(l, 390, 20)))
		return out
	func refresh() -> void:
		var f := AirportCommon.field(); info = AirportMap.about(f, about) if f != null and not about.is_empty() else {}
		if info.is_empty(): close()
		else: btn.visible = info.has("run"); btn.text = info.get("label", ""); queue_redraw()
	func _draw() -> void:
		UiKit.box(self, Rect2(Vector2(0, 5), size), Color(0, 0, 0, 0.45), 9); UiKit.box(self, Rect2(Vector2.ZERO, size), Color("10202c"), 8, UiKit.LINE2, 1); UiKit.label(self, Rect2(20, 10, size.x - 70, 36), info.get("title", ""), 24, UiKit.TEXT, UiKit.LEFT, true); var y := 50.0
		for l in _rows(): UiKit.label(self, Rect2(20, y, 392, 27), l, 20, Color("b7c8d2")); y += 27.0

static func _engines(f: AirportField, home: bool) -> void:
	if home: f.fire_return(0.0); Sim.recall_rescue()
	else: Sim.alert_rescue(null, 2)

## Title, a sentence or two and one thing to do for whatever was tapped
static func about(f: AirportField, h: Dictionary) -> Dictionary:
	var o := func(title: String, lines: Array, label := "", run := Callable()) -> Dictionary:
		var d := {"title": title, "lines": lines}; if label != "": d.label = label; d.run = run
		return d
	match str(h.kind):
		"third":
			var p: String = h.id[0]; var i: int = h.id[1]; var c := f.code(p, i); var way := C.cleaning(f, p); var told: int = f.reported[p].codes[i]
			var l := ["Condition code %d: %s. The surface is %s." % [c, C.CODE_WORD[c], f.surface_text(p, i)], "Pilots hear code %d. %s looked %s ago." % [told, f.reported[p].by, C.about(f.report_age(p))]]
			if PanelCommon.closed_reason(p) != "": l.push_front("This runway is closed: %s." % C.closed_words(p))
			var kind := way if way != "" and not f.team_busy("winter") else "inspect"
			return o.call("Runway %s, %s third" % [p, ["west", "middle", "east"][i]], l, "" if f.jobs.any(func(j): return j.kind == kind and j.pair == p) else "%s it: %s" % [C.JOB_SHORT[kind] if kind != "plough" else "Clear", AirportField.TEAMS[AirportField.JOBS[kind][1]][0]], func(): return f.order_job(kind, p))
		"rvr":
			var id := "rvr_%s_%d" % h.id; var bad: bool = f.faults.has(id); return o.call("Visibility, runway %s" % h.id[0], ["A pilot sees %d feet along the runway here (RVR)." % roundi(f.rvr[h.id[0]][h.id[1]]) if not bad else "This sensor is dirty and reads too low."], "Send electrician" if bad and not f.faults[id].fixing else "", func(): return f.order_job("repair", "", id))
		"ils":
			var e: String = h.id; var s_: Dictionary = f.ils[e]; var other: int = 3 - s_.tx; var spare: bool = not f.faults.has("loc_%s_%d" % [e, other]) and not f.faults.has("gp_%s_%d" % [e, other])
			if not s_.on: return o.call("Landing beam %s" % e, ["The beam (ILS) is off. Only one end of a runway can have it: %s has it now." % AirportField.OTHER[e]], "Switch it to %s" % e, func(): f.set_ils(e, true))
			return o.call("Landing beam %s" % e, ["Transmitter %d %s." % [s_.tx, "is on the air" if f.ils_ok(e) else ("is being checked, %d s" % ceili(s_.check) if s_.check > 0.0 else "has failed")], "Transmitter %d %s." % [other, "is ready to take over" if spare else "is out of order"]], "Use transmitter %d" % other if spare else "", func(): f.swap_transmitter(e))
		"wind":
			var e: String = h.id; var bad: bool = f.faults.has("wind_" + e); var use := C.wind_for(f, e); return o.call("Wind at %s" % e, ["This sensor is stuck. Read out %s: %s." % [use.end, C.wind_text(use)] if bad else "It blows from %s knots." % C.wind_text(f.wind[e]), f.shear_words(e) + "." if f.shear_words(e) != "" else "No sudden changes on the way in."], "Send electrician" if bad and not f.faults["wind_" + e].fixing else "", func(): return f.order_job("repair", "", "wind_" + e))
		"debris": return o.call("On the runway", ["Crews have seen %s here. Nobody should land on it." % f.debris[h.id].text], "Send Ops 1", func(): return f.order_job("debris", h.id)) if f.debris.has(h.id) else {}
		"drone": return o.call("Drone", ["It is %s. It could hit an aircraft. The police are looking for its owner." % C.where(f.drone.pos)]) if not f.drone.is_empty() else {}
		"birds":
			for b in f.flocks: if b.id == h.id and not b.away: var p: String = AirportField.PAIRS[0] if b.pos.y < -600.0 else AirportField.PAIRS[1]; return o.call("%d %s" % [b.n, b.kind], ["They are %s." % C.where(b.pos)], "Send Ops 1", func(): return f.order_job("birds", p))
			return {}
		"team":
			var j := f.job(h.id); if j.is_empty(): return {}
			if j.state == "asks": return o.call(j.name, ["Waits at runway %s." % j.pair, C.gap(f, j.pair, j).words + "."], "Let them on", func(): Hotline.main().let_on(j.id))
			return o.call(j.name, [C.job_words(f, j) + "."], "Call them off" if j.state != "leaving" else "", func(): C.call_off(f, j.id))
		"stand":
			var id: String = h.id; var shut: String = f.stands.get(id, {}).get("closed", ""); var l := []; var stuck: bool = f.faults.has("bridge_" + id)
			for ac: Aircraft in Sim.aircraft: if ac.stand == id and ac.phase in [PH.PARKED, PH.PUSHBACK]: l.append("%s to %s is here." % [ac.callsign, ac.dest_name if ac.dest_name != "" else ac.destination] if not ac.is_arrival else "%s is here." % ac.callsign); if f.treated.has(ac.id): l.append("Protected against ice for %s." % C.dur(f.treated[ac.id]))
			if stuck: l.append("The jet bridge is stuck.")
			if shut != "": l.append("Closed: %s." % shut)
			if l.is_empty(): l.append("Free.")
			if not f.stands.has(id): return o.call("Stand " + id, l)
			return o.call("Stand " + id, l, "Open it again" if shut != "" else "Close this stand", func(): f.close_stand(id, "" if shut != "" else "closed by the tower"))
		"fire":
			var out: bool = f.trucks.any(func(t): return t.state == "out"); return o.call("Fire and rescue", [{"": "%d of 3 engines ready: category %d. Big aircraft need category 9." % [f.trucks_ready(), f.fire_category()], "respond": "The engines are on their way to an aircraft in trouble.", "standby": "The engines stand by for an aircraft in trouble.", "return": "The engines are driving home."}[C.engines_out()]], "Send them home" if out else ("Send two out, just in case" if f.trucks_ready() > 0 and C.engines_out() == "" else ""), func(): _engines(f, out))
		"fuel": return o.call("Fuel", ["%d thousand liters left. %s" % [roundi(f.tank_l / 1000.0), "The emergency stop is pressed." if f.fuel_stop else "The pumps run at %d %%." % roundi(f.fuel_flow() * 100.0)]], "Start the pumps" if f.fuel_stop else "Stop all fuelling", func(): f.set_fuel_stop(not f.fuel_stop))
		"power":
			var o_ := "south" if f.grid == "north" else "north"; return o.call("Electricity", ["The airport runs on the %s line. The %s line is %s." % [f.grid, o_, "down" if f.faults.has("feed_" + o_) else "ready"]] , "Change to the %s line" % o_ if not f.faults.has("feed_" + o_) else "", func(): f.set_grid(o_))
	return {}
