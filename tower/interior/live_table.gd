extends Control
## The live table: the whole airport as a dark plan on a 2 m touch table. You stand at the south side, so north is up.
## Touch a plane to select it, a runway to give orders for it (inspect, sweep, clear snow, scare birds, lights, close), a waiting team to let it on.
## Layers: a shader for the ground, a still plan, lights and runway condition (when something changed), the words and the planes at the gates, and everything that moves (25 times a second).
## Beyond the ends of the runways the scale is squeezed, so that the last 12 miles of a landing fit on the edge of the table: the ticks say how far.

const C := preload("res://panels/airport_common.gd")
const Surf := preload("res://panels/surface_map.gd")
const Tags := preload("res://panels/radar_tags.gd")
const Flow := preload("res://tower/interior/flow.gd")
const Wall := preload("res://tower/interior/wall_screen.gd")
const P := Aircraft.Phase
const SX := 0.462                ## pixels per metre from west to east
const SZ := 0.72                 ## and from north to south: stretched, so that the taxiways stand apart
const TOP := 176.0               ## where the north runway lies
const BAND := 40.0
const DOCK := Rect2(24, 934, 2000, 196)
const FINAL_NM := 12.0
const TICKS := [1, 2, 4, 6, 9]
const NAMES := {"09L/27R": "North runway", "09R/27L": "South runway"}
const LEVELS := ["Off", "Very low", "Low", "Medium", "High", "Full"]
const PLATE := Color("0e1b24")
const RIM := Color("223845")
const LAMP := Color("ffd98a")
const GROUPS := [["1-6", -474.0], ["7-13", -100.0], ["14-21", 444.0], ["31-38", 916.0], ["41-44", 1278.0], ["51-54", -1178.0]]
const TEAM_COL := {"ops": Color("f4d35e"), "winter": Color("ff9e4f"), "electric": Color("7fb7ff")}

var s := SX                      ## for the outlines and hold bars of surface_map.gd
var sel := ""                    ## the runway whose orders are open, "" = none
var news := {"text": "", "until": 0.0, "good": true}
var hits_dock := []              ## [[Rect2, Callable]]
var hits_live := []              ## [[Rect2, Callable]] moving planes and teams, front first
var hits_still := []             ## [[Rect2, Callable]] planes at the gates
var _ground := ColorRect.new()
var _plan := Layer.new()
var _lamps := Layer.new()        ## the lights as they shine outside and the condition of the runways: hundreds of dots, drawn again only when _lit() says something new
var _shown := {}
var _cond := Layer.new()
var _live := Layer.new()
var _dock := Layer.new()
var _names := Layer.new()        ## the letters of the taxiways and the miles: they step aside when a label must lie on them
var _words := []
var _words_for := ""             ## the runways in use for which _words was made
var _solid_lamps := []           ## the part of _solid that was drawn with the lights
var _solid := []                 ## [[Rect2, weight]] what the labels of the planes should leave free: runway numbers and lines of text ...
var _pills := []                 ## ... and the signs at birds and crews, which move
var _tags := Tags.new()
var _want := {}                  ## aircraft id -> where its label belongs, from the plane; looked for five times a second
var _off := {}                   ## and where it is now: it glides there
var _hot := {}                   ## runway -> somebody is on it
var _n := 0
var _trail := {}                 ## aircraft id -> {p: PackedVector2Array on the table, t: when it was there, w: Vector3 where it was last}
var _trail_t := -1e9
var _t := 0.0
var _slow := 0.0
var _clock := 0.0
var _screen: Node = null
static var _dot: Texture2D

class Layer extends Control:
	var paint := Callable()
	func _draw() -> void: if paint.is_valid(): paint.call(self)

func setup(_ctx: Dictionary) -> void: pass

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	if _dot == null:
		var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 1.0]); g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.18), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new(); t.gradient = g; t.width = 32; t.height = 32; t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); _dot = t
	var sh := Shader.new(); sh.code = GROUND; var mt := ShaderMaterial.new(); mt.shader = sh; mt.set_shader_parameter("size", size); _ground.material = mt
	_ground.size = size; _ground.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_ground)
	for l in [_plan, _lamps, _cond, _names, _live, _dock]: l.size = size; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(l)
	_plan.paint = _paint_plan; _lamps.paint = _paint_lamps; _cond.paint = _paint_cond; _live.paint = _paint_live; _names.paint = func(ci): Tags.write(ci, _words); _dock.paint = _paint_dock
	Bus.lighting_changed.connect(_wake); Bus.selection_changed.connect(_selected); Bus.shift_started.connect(_restart)

func _wake(_l = null) -> void: _slow = 0.0
func _selected(a) -> void:
	if a != null: sel = ""
	_slow = 0.0
func _restart(_c = null) -> void: _trail.clear(); _off.clear(); _want.clear(); sel = ""; news.until = 0.0; _slow = 0.0

func _process(d: float) -> void:
	_clock += d; _sample()
	_t -= d; _slow -= d
	if _t > 0.0 or (_screen and not _screen.seen()): return
	_t = 0.04; _live.queue_redraw()
	if _slow <= 0.0: _slow = 0.4; _weather(); _light_up(); _cond.queue_redraw(); _dock.queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion: mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _find(e.position).is_valid() else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var f := _find(e.position)
		if f.is_valid(): UiKit.click(); f.call()
		else: sel = ""; Game.select(null)
		_slow = 0.0; _t = 0.0; accept_event()

## What a finger at this place does. In the dock its buttons, on the map planes and teams first, then the runways.
func _find(p: Vector2) -> Callable:
	if DOCK.has_point(p):
		for h in hits_dock: if h[0].has_point(p): return h[1]
		return func(): pass
	for h in hits_live + hits_still: if h[0].has_point(p): return h[1]
	for k in Airport.PAIRS: if band(k).grow_individual(20, 32, 20, 32).has_point(p): return open_runway.bind(k)
	return Callable()

func open_runway(pair: String) -> void:
	var want := "" if sel == pair else pair
	if want != "": Game.select(null)
	sel = want; news.until = 0.0

func tell(text: String, good := true) -> void: news = {"text": text, "until": _clock + 7.0, "good": good}

# ================================================================== places
func m(p: Vector3) -> Vector2: return Vector2(1024.0 + p.x * SX, TOP + (p.z + 800.0) * SZ)
func band(pair: String) -> Rect2:
	var q: Dictionary = Airport.PAIRS[pair]; var a := m(Vector3(q.x0, 0, q.z)); var b := m(Vector3(q.x1, 0, q.z)); return Rect2(a.x, a.y - BAND * 0.5, b.x - a.x, BAND)

## Pixels from the end of a runway for so many miles, when `room` pixels are left to the edge of the table.
static func squeeze(nm: float, room: float) -> float: return room * (1.0 - exp(-nm / 3.6)) / (1.0 - exp(-FINAL_NM / 3.6))

## Where a flight is on the table, INF when it is not on it. In the air near a runway it is drawn in line with that runway.
func place(ac: Aircraft) -> Vector2:
	if ac.on_ground: return m(ac.pos)
	var pair := ""; var bd := 1700.0
	for k in Airport.PAIRS:
		var d: float = absf(ac.pos.z - Airport.PAIRS[k].z)
		if d < bd: bd = d; pair = k
	if ac.is_arrival and ac.approach_runway != "" and absf(ac.pos.z - Airport.RWY[ac.approach_runway].thr.z) < 1700.0: pair = Airport.RWY[ac.approach_runway].pair
	if pair == "" or ac.alt() > 4600.0: return Vector2.INF
	var q: Dictionary = Airport.PAIRS[pair]; var r := band(pair); var y := r.get_center().y + clampf((ac.pos.z - q.z) * 0.10, -62.0, 62.0)
	var x := _east(pair, ac.pos.x)
	if not (ac.is_arrival and ac.approach_runway != "") and ac.pos.z > -800.0 and ac.pos.z < -400.0: # it turns from one runway's line to the other's: no jump
		y = m(ac.pos).y; x = lerpf(_east("09L/27R", ac.pos.x), _east("09R/27L", ac.pos.x), (ac.pos.z + 800.0) / 400.0)
	return Vector2(x, y) if is_finite(x) else Vector2.INF

## How far right on the table something in line with this runway is, INF when it is too far out.
func _east(pair: String, x: float) -> float:
	var q: Dictionary = Airport.PAIRS[pair]; var r := band(pair); var nm := maxf(x - q.x1, q.x0 - x) / Units.M_PER_NM
	if nm <= 0.0: return m(Vector3(x, 0, 0)).x
	if nm >= FINAL_NM: return INF
	return r.end.x + squeeze(nm, size.x - 24.0 - r.end.x) if x > q.x1 else r.position.x - squeeze(nm, r.position.x - 24.0)

## Where everybody was in the last 25 seconds. On the ground the trail follows the line of the taxiway round its corners, also when time has made a jump.
func _sample() -> void:
	if Sim.time < _trail_t: _trail.clear()
	elif Sim.time < _trail_t + 1.6: return
	var gap := Sim.time - _trail_t; _trail_t = Sim.time; var alive := {}
	for ac in Sim.aircraft:
		if ac.phase in [P.PARKED, P.ARRIVED]: continue
		var p := place(ac)
		if p == Vector2.INF: continue
		alive[ac.id] = true; var q: Dictionary = _trail.get(ac.id, {})
		if not q.is_empty() and gap > 4.0:
			var way := _between(ac, q.w) if ac.on_ground else PackedVector2Array()
			if way.is_empty(): q = {}      # nobody saw how it got here: a straight line would be a guess
			for i in way.size(): q.p.append(way[i]); q.t.append(Sim.time - gap * (1.0 - float(i + 1) / (way.size() + 1)))
		if q.is_empty(): q = {"p": PackedVector2Array(), "t": PackedFloat32Array(), "w": ac.pos}
		if q.p.is_empty() or q.p[-1].distance_to(p) > 2.0: q.p.append(p); q.t.append(Sim.time)
		q.w = ac.pos
		var old := 0
		while old < q.t.size() and q.t[old] < Sim.time - 25.0: old += 1
		if old > 0: q.p = q.p.slice(old); q.t = q.t.slice(old)
		_trail[ac.id] = q
	for id in _trail.keys(): if not alive.has(id): _trail.erase(id)

## The corners of its taxi route between a place where it was and where it is now, empty when it did not follow the route.
func _between(ac: Aircraft, from: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array(); var a := _nearest(ac.taxi_path, from); var b := _nearest(ac.taxi_path, ac.pos)
	if a < 0 or b < a: return out
	for i in range(a, b + 1): out.append(m(ac.taxi_path[i]))
	return out

static func _nearest(path: PackedVector3Array, p: Vector3) -> int:
	var best := -1; var bd := 15.0
	for i in path.size():
		var d := path[i].distance_to(p)
		if d < bd: bd = d; best = i
	return best

func _weather() -> void:
	var g: ShaderMaterial = _ground.material; var f: AirportField = Game.field; var white := 0.0; var fog := Vector3.ZERO
	if f != null:
		for i in 3: fog[i] = clampf(1.0 - minf(f.true_rvr(f.PAIRS[0], i), f.true_rvr(f.PAIRS[1], i)) / 4500.0, 0.0, 1.0)
		white = clampf(f.snow, 0.0, 1.0) * 0.5 if f.temp_c <= 0.5 else 0.0
	g.set_shader_parameter("fog", fog); g.set_shader_parameter("white", white)

# ================================================================== the still plan
func _paint_plan(ci: Control) -> void:
	for r in [[-1390, 1390, -92, 60], [-1345, -1010, 40, 100], [1205, 1350, -60, 40]]: var a := m(Vector3(r[0], 0, r[2])); ci.draw_rect(Rect2(a, m(Vector3(r[1], 0, r[3])) - a), Color("13212b"))
	_roads(ci, 17.0, Color("35505e")); _roads(ci, 14.0, Color("1f323d"))
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a < e.b and e.kind != "runway": ci.draw_line(m(Airport.nodes[e.a].p), m(Airport.nodes[e.b].p), Color("8a7a3c", 0.55 if e.kind != "stand" else 0.35), 1.2, true)
	# buildings: plain blocks with a clear edge
	var t: Dictionary = Airport.TERMINAL; _house(ci, t.x0, t.x1, t.z0 + 6.0, t.z1 + 14.0, "Terminal")
	for b in [[-1330, -1030, 104, 164, "Cargo"], [770, 1060, 80, 128, "Hangars"], [1225, 1335, 78, 118, ""], [-960, -680, 62, 104, "Crews, fire"]]: _house(ci, b[0], b[1], b[2], b[3], b[4])
	for g in GROUPS:
		var c := m(Vector3(g[1], 0, 78.0 if absf(g[1]) < 640.0 else 58.0)); var w := UiKit.width(g[0], 20) + 14.0; UiKit.box(ci, Rect2(c.x - w * 0.5, c.y - 13, w, 26), Color("0a141b"), 4); UiKit.label(ci, Rect2(c.x - w * 0.5, c.y - 13, w, 26), g[0], 20, Color("8fa9b6"), UiKit.CENTER)
	for k in Airport.PAIRS: # runways
		var r := band(k); ci.draw_rect(r.grow_individual(16, 3, 16, 3), Color("50646f")); ci.draw_rect(r.grow_individual(15, 2, 15, 2), Color("2a3942")); ci.draw_rect(r, Color("33444e"))
		for sx in [r.position.x + 8.0, r.end.x - 34.0]: for i in 6: ci.draw_rect(Rect2(sx, r.position.y + 4.0 + i * 5.6, 26, 3), Color("dfe6e8", 0.8))
		var x := r.position.x + 62.0
		while x < r.end.x - 74.0: ci.draw_rect(Rect2(x, r.get_center().y - 1.0, 20, 2.0), Color("dfe6e8", 0.55)); x += 38.0
		for sx in [r.position.x + 148.0, r.end.x - 176.0]: for dy in [-9.0, 6.0]: ci.draw_rect(Rect2(sx, r.get_center().y + dy, 28, 3.5), Color("dfe6e8", 0.7))
	var tw := m(Airport.TOWER_POS); ci.draw_circle(tw, 8.0, Color("0a141b"), true, -1.0, true); ci.draw_arc(tw, 8.0, 0, TAU, 32, UiKit.ACCENT, 2.0, true); ci.draw_circle(tw, 3.0, UiKit.ACCENT, true, -1.0, true)

func _roads(ci: Control, w: float, col: Color) -> void:
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a > e.b or e.kind == "runway" or e.kind == "stand": continue
		var a := m(Airport.nodes[e.a].p); var b := m(Airport.nodes[e.b].p); ci.draw_line(a, b, col, w, true); ci.draw_circle(a, w * 0.5, col, true, -1.0, true); ci.draw_circle(b, w * 0.5, col, true, -1.0, true)

func _house(ci: Control, x0: float, x1: float, z0: float, z1: float, title: String) -> void:
	var a := m(Vector3(x0, 0, z0)); var r := Rect2(a, m(Vector3(x1, 0, z1)) - a); UiKit.box(ci, r, Color("0c1a24"), 3, Color("3d5a6a"), 2)
	if title != "": UiKit.label(ci, r.grow(-4) if title != "Terminal" else Rect2(r.position.x, r.end.y - 38, r.size.x, 32), title, 22, Color("7f9cab"), UiKit.CENTER)

# ================================================================== lights and conditions
func glow(ci: CanvasItem, p: Vector2, r: float, col: Color) -> void: ci.draw_texture_rect(_dot, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

## Everything the lights and the condition of the runways show. _paint_lamps draws from this and from nothing else, and only when it is not the same as last time.
func _lit() -> Dictionary:
	var f: AirportField = Game.field; var li: Dictionary = Game.lighting; var o := {"twy": li.get("twy", 0) if PanelCommon.powered("twy") else 0, "sel": sel, "use": Sim.rwy_config.duplicate(true), "ways": {}}
	for k in Airport.PAIRS:
		o.ways[k] = {"closed": Sim.closed_runways.has(k), "lv": li.get("rwy", {}).get(k, 0) if PanelCommon.powered(k) else 0, "al": li.get("als", {}).get(k, 0) if PanelCommon.powered("als") else 0, "share": f.light(k) if f != null and f.lamps.has(k) else 1.0,
			"thirds": range(3).map(func(i: int) -> Array: var c: int = f.code(k, i); return [c, f.surface_text(k, i) + ("" if c >= 5 else ", braking " + str(f.BRAKING[c])) if c < 6 else ""]) if f != null else []}
	return o
func _light_up() -> void: var o := _lit(); if o != _shown: _shown = o; _lamps.queue_redraw()
func _paint_lamps(ci: Control) -> void:
	if _shown.is_empty(): _shown = _lit()
	_solid_lamps = []; var tl: int = _shown.twy
	if tl > 0: # the green lights along the middle of the taxiways
		var c := Color(0.36, 0.95, 0.60, 0.26 + 0.11 * tl)
		for k in Airport.edges:
			var e: Dictionary = Airport.edges[k]
			if e.a > e.b or e.kind == "runway" or e.kind == "stand": continue
			var a := m(Airport.nodes[e.a].p); var b := m(Airport.nodes[e.b].p); var n := maxi(1, int(a.distance_to(b) / 24.0))
			for i in n: glow(ci, a.lerp(b, (i + 0.5) / n), 3.6 + tl * 0.3, c)
	for k in Airport.PAIRS:
		var r := band(k); var w_: Dictionary = _shown.ways[k]; var closed: bool = w_.closed; var tw := r.size.x / 3.0
		for i in w_.thirds.size(): # each third in the colour of its braking
			var c: int = w_.thirds[i][0]
			if c >= 6: continue
			var words: String = w_.thirds[i][1]; var q := Rect2(r.position.x + tw * i, r.position.y, tw, BAND)
			ci.draw_rect(q, Color(C.CODE_COL[c], 0.26)); ci.draw_line(q.position, q.position + Vector2(0, BAND), Color(1, 1, 1, 0.35), 2.0)
			var w := UiKit.width(words, 22) + 24.0; var pr := Rect2(q.get_center().x - w * 0.5, q.get_center().y - 15, w, 30); _solid_lamps.append([pr, 30.0]); UiKit.box(ci, pr, Color(0.03, 0.06, 0.08, 0.86), 4); UiKit.label(ci, pr, words, 22, UiKit.TEXT, UiKit.CENTER)
		# runway lights as they shine outside
		var lv: int = w_.lv; var al: int = w_.al; var share: float = w_.share
		if lv > 0:
			var x := r.position.x + 14.0; var i := 0
			while x < r.end.x:
				i += 1; var last := minf(x - r.position.x, r.end.x - x) < 270.0
				for y in [r.position.y - 3.0, r.end.y + 3.0]: if fposmod(sin(i * 12.99 + y) * 437.5, 1.0) <= share: glow(ci, Vector2(x, y), 3.4 + lv * 0.6, Color(1.0, 0.88 if last else 0.97, 0.58 if last else 0.92, 0.3 + 0.13 * lv))
				x += 27.0
			for i2 in 6:
				var y := r.position.y + 2.0 + i2 * 7.2
				for e in [[r.position.x - 8.0, "09"], [r.end.x + 8.0, "27"]]: glow(ci, Vector2(e[0], y), 4.0 + lv * 0.5, Color(0.35, 1.0, 0.55, 0.9) if _lands(k, e[1]) else Color(1.0, 0.30, 0.25, 0.9))
		for east in [false, true]: _final(ci, k, east, al, closed)
		if closed:
			ci.draw_rect(r, Color(0.45, 0.07, 0.05, 0.5)); for x in [0.08, 0.36, 0.64, 0.92]: UiKit.cross(ci, Vector2(lerpf(r.position.x, r.end.x, x), r.get_center().y), 16.0, UiKit.ALERT, 6.0)
		if k == _shown.sel: UiKit.box(ci, r.grow(11), Color.TRANSPARENT, 4, UiKit.ACCENT, 3)

## The words above the runways, the bars at the holding points, the planes at the gates and the title.
func _paint_cond(ci: Control) -> void:
	_solid = _solid_lamps.duplicate(); for k in Airport.PAIRS: _caption(ci, k, band(k), Sim.closed_runways.has(k))
	if _words_for != str(Sim.rwy_config) + str(Sim.closed_runways): _words_for = str(Sim.rwy_config) + str(Sim.closed_runways); _make_words()
	for k in Airport.PAIRS: _hot[k] = not Wall.on_runway(k).is_empty()
	Surf.hold_bars(ci, self, _hot); _parked(ci); _head(ci)

## Everything written on the plan that may step aside: the letters of the taxiways and the miles in front of the runways in use for landing.
func _make_words() -> void:
	_words = Surf.names(self, {"side": 44.0})
	for k in Airport.PAIRS: for east in [false, true]:
		if not _lands(k, "27" if east else "09"): continue
		var look := {"fs": 20, "col": UiKit.DIM if Sim.closed_runways.has(k) else Color(UiKit.ARR, 0.85), "back": Color(0.03, 0.05, 0.06, 0.6)}
		var r := band(k); var y := r.get_center().y; var thr := r.end.x if east else r.position.x; var d := 1.0 if east else -1.0
		for n in TICKS: if n != 1: var x := thr + d * squeeze(n, (size.x - thr if east else thr) - 24.0); Tags.word(_words, str(n), [Vector2(x, y - 27), Vector2(x, y + 27)], 14.0, look)
	_names.queue_redraw()

## The planes at the gates. They do not move, so they are drawn with the lights and not 25 times a second.
func _parked(ci: Control) -> void:
	hits_still = []
	for ac: Aircraft in Sim.aircraft:
		if not ac.phase in [P.PARKED, P.ARRIVED]: continue
		var p := m(ac.pos); var picked: bool = ac == Game.selected; var bad := ac.emergency != ""; var col := Color.WHITE if picked else (UiKit.ALERT if bad else (Color("5f7d8c") if ac.request == &"" else UiKit.DEP))
		ci.draw_colored_polygon(Transform2D(deg_to_rad(ac.heading), Vector2.ONE * SX, 0.0, p) * (Surf.shape(ac.type) as PackedVector2Array), col)
		if picked or bad: ci.draw_arc(p, 24.0, 0, TAU, 40, UiKit.ALERT if bad else UiKit.ACCENT, 3.0, true)
		hits_still.append([Rect2(p - Vector2(11, 34), Vector2(22, 68)), _pick.bind(ac)])

static func _lands(pair: String, side: String) -> bool: return Sim.rwy_config.arr.any(func(e): return e.begins_with(side) and Airport.RWY[e].pair == pair)
static func _starts(pair: String, side: String) -> bool: return Sim.rwy_config.dep.any(func(e): return e.begins_with(side) and Airport.RWY[e].pair == pair)

## The way in at one end: a centre line with miles on it when crews land here, only the number when they do not.
func _final(ci: Control, pair: String, east: bool, als: int, closed: bool) -> void:
	var r := band(pair); var y := r.get_center().y; var d := 1.0 if east else -1.0; var thr := r.end.x if east else r.position.x; var x0 := thr + d * 18.0; var x1 := size.x if east else 0.0; var side := "27" if east else "09"; var end := ""
	for e in pair.split("/"): if e.begins_with(side): end = e
	var use := _lands(pair, side)
	if use: # a closed runway keeps its miles, but grey: there may still be planes on the way in
		var c := UiKit.DIM if closed else UiKit.ARR; ci.draw_line(Vector2(x0, y), Vector2(x1, y), Color(c, 0.45), 1.6, true)
		for n in TICKS:
			var x := thr + d * squeeze(n, absf(x1 - thr) - 24.0); ci.draw_line(Vector2(x, y - 10), Vector2(x, y + 10), Color(c, 0.6), 2.0, true)
	if als > 0 and use:
		for i in 6: for j in [-1, 0, 1]: glow(ci, Vector2(x0 + d * (8.0 + i * 11.0), y + j * (5.0 + (4.0 if i == 3 else 0.0))), 3.2 + als * 0.4, Color(1.0, 0.97, 0.88, 0.22 + 0.12 * als))
	var q := Rect2(x0 + (4 if east else -72), y + 24, 68, 34); _solid_lamps.append([q, 90.0]); UiKit.label(ci, q, end, 30, UiKit.TEXT if use or _starts(pair, side) else UiKit.FAINT, UiKit.CENTER, true)
	if _starts(pair, side) and not use: UiKit.tri(ci, Vector2(x0 + d * 38.0, y), 12.0, -90.0 if east else 90.0, UiKit.DEP)      # they start here, this way

## One line above each runway: its name, who is on it, who comes next.
func _caption(ci: Control, pair: String, r: Rect2, closed: bool) -> void:
	var y := r.position.y - 58.0; var who := Wall.on_runway(pair); var nx := Wall.next_landing(pair); var text := "Free"; var col := UiKit.GOOD
	if closed: text = "Closed: %s" % str(Sim.closed_runways[pair]).to_lower(); col = UiKit.ALERT
	elif not who.is_empty(): text = ", ".join(who.slice(0, 2).map(func(o): return o.name)) + (" is on it" if who.size() == 1 else " are on it"); col = UiKit.WARN
	var danger: bool = not nx.is_empty() and nx.t < 45.0 and not who.filter(func(o): return o.ac != nx.ac).is_empty()
	if danger: col = UiKit.ALERT; text = "BLOCKED: " + text
	var line := "Nobody is coming in" if nx.is_empty() else ("%s lands in %s" % [nx.ac.callsign, UiKit.mmss(nx.t)] if nx.t >= 5.0 else "%s lands now" % nx.ac.callsign); text = text[0].to_upper() + text.substr(1)
	var x := 540.0      # between the taxiways M and P, so that nothing runs through the words
	_solid.append([Rect2(x, y, UiKit.width(NAMES[pair], 28, true) + 60.0 + minf(UiKit.width(text, 26, danger), 420.0), 38), 90.0]); _solid.append([Rect2(1508.0 - UiKit.width(line, 26), y, UiKit.width(line, 26), 38), 90.0])
	UiKit.label(ci, Rect2(x, y, 220, 38), NAMES[pair], 28, UiKit.TEXT, UiKit.LEFT, true); x += UiKit.width(NAMES[pair], 28, true) + 34.0
	ci.draw_circle(Vector2(x, y + 19), 8.0, col, true, -1.0, true); UiKit.label(ci, Rect2(x + 18, y, 480 if nx.is_empty() else 420, 38), text, 26, col, UiKit.LEFT, danger)
	UiKit.label(ci, Rect2(1048, y, 460, 38), line, 26, UiKit.FAINT if nx.is_empty() else UiKit.ARR, UiKit.RIGHT)

func _head(ci: Control) -> void:
	var wx := Sim.wx; var c := Vector2(size.x * 0.5 - 210.0, 42)
	UiKit.label(ci, Rect2(32, 14, 460, 56), "Halden Bay airfield", 34, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(ci, Rect2(size.x - 232, 14, 200, 56), UiKit.clock(), 38, UiKit.TEXT, UiKit.RIGHT, true)
	ci.draw_arc(c, 24.0, 0, TAU, 40, Color("3d5a6a"), 2.0, true)
	var w := PanelCommon.mean_wind(); var ws = Sim.get("weather"); var calm := w == "calm" # the two-minute average, as on the other screens
	if not calm: UiKit.tri(ci, c, 14.0, (float(ws.mean_dir) if ws != null and "mean_dir" in ws else wx.wind_dir) + 180.0, UiKit.TEXT)
	UiKit.label(ci, Rect2(c.x + 42, 14, 560, 56), "Calm" if calm else (w.replace(" at ", "° at ") + " knots" if not "," in w else w.replace(" at ", "° at ").replace(",", " knots,")), 30, UiKit.TEXT)

# ================================================================== everything that moves
func _paint_live(ci: Control) -> void:
	hits_live = []; _pills = []; var f: AirportField = Game.field; var items := []; var alive := {}; _n += 1
	if Game.selected != null and is_instance_valid(Game.selected) and Sim.aircraft.has(Game.selected): _route(ci, Game.selected)
	for v in Sim.vehicles:
		if v is Dictionary and v.has("pos"): _car(ci, m(v.pos), deg_to_rad(float(v.get("heading", 90.0))), Color("ff6a55") if str(v.get("kind", "")) == "fire" else Color("cdb266"), 0.55)
	for ac: Aircraft in Sim.aircraft:
		if ac.phase in [P.PARKED, P.ARRIVED]: continue
		var p := place(ac)
		if p == Vector2.INF: continue
		var bad := ac.emergency != ""; var picked: bool = ac == Game.selected; var col := UiKit.ALERT if bad else UiKit.ac_color(ac); var l := maxf(float(ac.perf().len) * SX * 1.15, 38.0)
		var q: PackedVector2Array = _trail[ac.id].p.duplicate() if _trail.has(ac.id) else PackedVector2Array(); q.append(p)
		if q.size() > 2:
			var cl := PackedColorArray()
			for i in q.size(): cl.append(Color(col, 0.5 * i / q.size()))
			ci.draw_polyline_colors(q, cl, 3.0, true)
		alive[ac.id] = true; var w := UiKit.width(ac.callsign, 24, true) + 20.0
		items.append({"key": ac.id, "p": p, "ac": ac, "size": Vector2(w, 32), "prio": 3.0 if picked or bad else (2.0 if _hot.get(Airport.pair_of(ac.pos, 10.0), false) else 1.0), "pref": 6 if p.y < 500.0 else 7})
		ci.draw_colored_polygon(Transform2D(deg_to_rad(ac.heading), Vector2.ONE * (l / float(ac.perf().len)), 0.0, p) * (Surf.shape(ac.type) as PackedVector2Array), Color.WHITE if picked else col)
		if picked or (bad and UiKit.blink(1.4)): ci.draw_arc(p, maxf(l * 0.78, 24.0), 0, TAU, 40, UiKit.ALERT if bad else UiKit.ACCENT, 3.0, true)
		hits_live.append([Rect2(p - Vector2(46, 46), Vector2(92, 92)), _pick.bind(ac)])
	if f != null: _wild(ci, f); _crews(ci, f)
	if _n % 5 == 1 or items.size() != _want.size():
		var solid := _solid + _pills; var under: Array[Rect2] = []; var on := Rect2(8, 92, size.x - 16, DOCK.position.y - 100)
		for w in _words: solid.append([w.r, w.w])
		for g in GROUPS: solid.append([Rect2(m(Vector3(g[1], 0, 78.0 if absf(g[1]) < 640.0 else 58.0)), Vector2.ZERO).grow_individual(36, 13, 36, 13), 12.0])
		for h in hits_still: solid.append([Rect2(h[0].get_center(), Vector2.ZERO).grow(12.0), 6.0])
		_tags.forget(alive); var rects := _tags.place(items.duplicate(), on, [20.0, 42.0, 70.0, 104.0], 0.2, 30.0, solid); _want = {}
		for i in items: under.append(rects[i.key].grow(2.0)); under.append(Rect2(i.p, Vector2.ZERO).grow(20.0 if i.ac.on_ground else 15.0))
		for q in _pills: under.append(q[0])
		if Tags.settle(_words, under): _names.queue_redraw()
		for i in items: _want[i.key] = rects[i.key].position - i.p
	for i in items:
		var ac: Aircraft = i.ac; var p: Vector2 = i.p; var to: Vector2 = _want.get(ac.id, Vector2(20, -50)); _off[ac.id] = (_off.get(ac.id, to) as Vector2).lerp(to, 0.25)
		i.r = Rect2(p + _off[ac.id], i.size); i.col = UiKit.ALERT if ac.emergency != "" else UiKit.ac_color(ac); var e := Tags.attach(p, i.r)
		if e.distance_to(p) > 24.0: ci.draw_line(p + (e - p).normalized() * 20.0, e, Color(i.col, 0.5), 1.5, true)
	for i in items:
		var ac: Aircraft = i.ac; var r: Rect2 = i.r; var col: Color = i.col; var picked: bool = ac == Game.selected
		UiKit.box(ci, r, Color(0.03, 0.06, 0.08, 0.86) if not picked else Color("1d4c60"), 4, Color(col, 0.6) if not picked else UiKit.ACCENT, 1 if not picked else 2); UiKit.label(ci, r, ac.callsign, 24, col if not picked else Color.WHITE, UiKit.CENTER, true)
		hits_live.push_front([r.grow(8), _pick.bind(ac)])

func _pick(ac: Aircraft) -> void: sel = ""; Game.select(ac)

## The way the selected plane has been told to go.
func _route(ci: Control, ac: Aircraft) -> void:
	if not ac.on_ground or ac.taxi_path.size() < 2: return
	var q := PackedVector2Array(); for p in ac.taxi_path: q.append(m(p))
	var bi := 0; var bd := INF; var at := m(ac.pos)
	for i in q.size(): if q[i].distance_to(at) < bd: bd = q[i].distance_to(at); bi = i
	q = q.slice(bi); q.insert(0, at)
	if q.size() < 2: return
	ci.draw_polyline(q, Color(UiKit.ACCENT, 0.85), 4.0, true); ci.draw_circle(q[-1], 7.0, UiKit.ACCENT, true, -1.0, true)

func _car(ci: Control, p: Vector2, a: float, col: Color, k := 1.0) -> void:
	ci.draw_set_transform(p, a - PI * 0.5, Vector2(k, k)); ci.draw_rect(Rect2(-15, -9, 30, 18), Color(0.02, 0.04, 0.05, 0.9)); ci.draw_rect(Rect2(-13, -7, 26, 14), col); ci.draw_rect(Rect2(3, -5, 5, 10), Color(0.04, 0.08, 0.1, 0.9)); ci.draw_set_transform(Vector2.ZERO)

func _wild(ci: Control, f: AirportField) -> void:
	for fl in f.flocks:
		if fl.away: continue
		var c := m(Vector3(fl.pos.x, 0, fl.pos.y)); var near: bool = absf(fl.pos.y + 800.0) < 170.0 or absf(fl.pos.y + 400.0) < 170.0; var col := UiKit.WARN if near else Color("a9c0ca")
		if not Rect2(0, 90, size.x, DOCK.position.y - 100).has_point(c): continue
		for i in mini(9, 3 + int(fl.n / 8.0)):
			var p := c + Vector2(sin(i * 2.4 + _clock * 0.25) * (10.0 + i * 3.6), cos(i * 1.7 + _clock * 0.2) * (6.0 + i * 2.0)); ci.draw_polyline(PackedVector2Array([p + Vector2(-7, -4), p, p + Vector2(7, -4)]), col, 2.0, true)
		if near: _pill(ci, c + Vector2(0, 38), "%d %s" % [fl.n, fl.kind], col)
	if not f.drone.is_empty(): var c := m(Vector3(f.drone.pos.x, 0, f.drone.pos.y)); UiKit.cross(ci, c, 10.0, UiKit.ALERT, 4.0); ci.draw_arc(c, 20.0, 0, TAU, 32, UiKit.ALERT, 2.5, true); _pill(ci, c + Vector2(0, 40), "Drone", UiKit.ALERT)

func _crews(ci: Control, f: AirportField) -> void:
	for j in f.jobs:
		if j.state == "queued": continue
		var w := AirportMap.team_at(f, j); var p := m(Vector3(w.x, 0, w.y)); var col: Color = TEAM_COL.get(j.team, UiKit.WARN); var asks: bool = j.state == "asks" and not C.told(f, j.id); var work: bool = j.state == "working" and AirportField.JOBS[j.kind][3]
		if asks: var k := fposmod(_clock * 0.7, 1.0); ci.draw_arc(p, 18.0 + k * 30.0, 0, TAU, 40, Color(UiKit.ACCENT, 1.0 - k), 3.0, true)
		if work and j.pair != "": var r := band(j.pair); ci.draw_line(Vector2(r.position.x, r.end.y + 9), Vector2(p.x, r.end.y + 9), col, 3.0, true)
		for i in (3 if work and j.team == "winter" else 1): _car(ci, p + Vector2(-i * 26.0, (i - 1) * 13.0 if work and j.team == "winter" else 0.0), PI * 0.5, col)
		_pill(ci, p + Vector2(0, 36), "Let %s on" % j.name if asks else j.name, UiKit.ACCENT if asks else col, asks)
		hits_live.push_front([Rect2(p - Vector2(70, 46), Vector2(140, 104)), _let_on.bind(j.id, j.name) if asks else (open_runway.bind(j.pair) if j.pair != "" else func(): pass)])

func _let_on(id: int, who: String) -> void:
	if Game.field != null and C.let_on(Game.field, id): tell("%s is going on." % who)

func _call_off(id: int, who: String) -> void:
	if Game.field != null: var ok := C.call_off(Game.field, id); tell("%s is leaving." % who if ok else "%s cannot be reached." % who, ok)

func _pill(ci: CanvasItem, c: Vector2, t: String, col: Color, full := false) -> void:
	var w := UiKit.width(t, 22, true) + 24.0; var r := Rect2(clampf(c.x - w * 0.5, 6.0, size.x - w - 6.0), c.y - 16, w, 32); _pills.append([r, 30.0]); UiKit.box(ci, r, col if full else Color(0.03, 0.06, 0.08, 0.88), 4, Color(col, 0.7), 1); UiKit.label(ci, r, t, 22, Color("06202a") if full else col, UiKit.CENTER, true)

# ================================================================== the dock at the near edge: what your hands do
func _paint_dock(ci: Control) -> void:
	hits_dock = []; UiKit.box(ci, DOCK, Color("0b161e", 0.98), 8, RIM, 2)
	var ac: Aircraft = Game.selected if Game.selected != null and is_instance_valid(Game.selected) and Sim.aircraft.has(Game.selected) else null
	if sel != "": _dock_runway(ci)
	elif ac != null: _dock_flight(ci, ac)
	else: _dock_crews(ci)

## One big button. note: a second line; tone: the colour of the edge and the note; part: a bar of progress 0..1, -1 = none
func _button(ci: Control, r: Rect2, text: String, note: String, tone: Color, run: Callable, on := false, part := -1.0) -> void:
	var live := run.is_valid(); UiKit.box(ci, r, (UiKit.mix(PLATE, tone, 0.25) if on else Color("152732")) if live else Color("0d1a22"), 6, Color(tone, 0.8) if live else Color(RIM, 0.6), 3 if on else 2)
	UiKit.label(ci, Rect2(r.position + Vector2(10, 22 if note != "" else (r.size.y - 52) * 0.5), Vector2(r.size.x - 20, 52)), text, 28, UiKit.TEXT if live else UiKit.FAINT, UiKit.CENTER, true)
	var lines := UiKit.wrap(note, r.size.x - 24, 21)
	for i in mini(2, lines.size()): UiKit.label(ci, Rect2(r.position + Vector2(10, 76 + i * 28), Vector2(r.size.x - 20, 28)), lines[i], 21, UiKit.mix(UiKit.DIM, tone, 0.75 if tone != UiKit.ACCENT else 0.0) if live else UiKit.FAINT, UiKit.CENTER)
	if part >= 0.0: ci.draw_rect(Rect2(r.position + Vector2(14, r.size.y - 18), Vector2(r.size.x - 28, 6)), Color("1b3646")); ci.draw_rect(Rect2(r.position + Vector2(14, r.size.y - 18), Vector2((r.size.x - 28) * part, 6)), tone)
	if live: hits_dock.append([r, run])

func _dock_runway(ci: Control) -> void:
	var f: AirportField = Game.field; var y := DOCK.position.y; var h := DOCK.size.y - 28.0; var closed: bool = Sim.closed_runways.has(sel); var pair := sel
	UiKit.label(ci, Rect2(DOCK.position + Vector2(28, 12), Vector2(420, 52)), "%s %s" % [NAMES[pair], pair], 30, UiKit.TEXT, UiKit.LEFT, true)
	var msg := ""; var mc := UiKit.DIM
	if _clock < news.until: msg = news.text; mc = UiKit.GOOD if news.good else UiKit.WARN
	elif f != null: var g := C.gap(f, pair); msg = g.words if g.verdict != "fits" else "Free for %s" % C.dur(maxf(g.left - C.MARGIN, 0.0)); mc = C.VERDICT_COL.get(g.verdict, UiKit.DIM)
	var ls := UiKit.wrap(msg, 410, 25)
	for i in mini(3, ls.size()): UiKit.label(ci, Rect2(DOCK.position + Vector2(28, 72 + i * 34), Vector2(420, 34)), ls[i], 25, mc)
	var bs := []
	if f != null:
		var kinds := ["inspect"]; var wants := C.cleaning(f, pair)
		if f.debris.has(pair) and f.debris[pair].known: kinds.append("debris")
		kinds.append(wants if wants in ["plough", "deice"] else "sweep"); kinds.append("birds")
		if f.lamps.has(pair) and f.light(pair) < 0.95: kinds.append("lamps")
		for k in kinds: bs.append(_order(f, pair, k, wants))
	var x := DOCK.position.x + 470.0; var lw := 320.0; var cw := 200.0; var right := DOCK.end.x - 16.0
	var bw := minf(((right - x) - lw - cw - 14.0 * (bs.size() + 1)) / maxf(bs.size(), 1.0), 300.0)
	for b in bs: _button(ci, Rect2(x, y + 14, bw, h), b.text, b.note, b.tone, b.run, b.get("on", false), b.get("part", -1.0)); x += bw + 14.0
	# lights: weaker, stronger
	var lx := right - cw - 14.0 - lw; var lv: int = Game.lighting.rwy.get(pair, 0); var fed := PanelCommon.powered(pair)
	UiKit.box(ci, Rect2(lx, y + 14, lw, h), Color("152732"), 6, Color(RIM, 1.0), 2); UiKit.label(ci, Rect2(lx + 92, y + 34, lw - 184, 44), "Lights", 26, UiKit.TEXT, UiKit.CENTER, true); UiKit.label(ci, Rect2(lx + 92, y + 78, lw - 184, 40), LEVELS[clampi(lv, 0, 5)] if fed else "No power", 24, LAMP if fed else UiKit.ALERT, UiKit.CENTER)
	for i in 5: ci.draw_rect(Rect2(lx + lw * 0.5 - 59 + i * 24.0, y + 134, 20, 12), LAMP if i < lv and fed else Color("22343f"))
	for d in [-1, 1]:
		var q := Rect2(lx + 8 if d < 0 else lx + lw - 90, y + 22, 82, h - 16); var ok: bool = lv + d >= 0 and lv + d <= 5; UiKit.box(ci, q, Color("22404f") if ok else Color("101e27"), 5); var c := q.get_center(); var kc := UiKit.TEXT if ok else UiKit.FAINT
		ci.draw_line(c - Vector2(16, 0), c + Vector2(16, 0), kc, 5.0)
		if d > 0: ci.draw_line(c - Vector2(0, 16), c + Vector2(0, 16), kc, 5.0)
		if ok: hits_dock.append([q, _light.bind(pair, d)])
	_button(ci, Rect2(right - cw, y + 14, cw, h), "Open" if closed else "Close", "let traffic use it" if closed else "no landings, no takeoffs", UiKit.GOOD if closed else UiKit.ALERT, _toggle.bind(pair, not closed), closed)

func _light(pair: String, d: int) -> void:
	var lv := clampi(int(Game.lighting.rwy.get(pair, 0)) + d, 0, 5); Game.lighting["auto"] = false; Game.set_lighting("rwy", lv, pair); Game.set_lighting("als", lv, pair); tell("Runway lights: %s." % LEVELS[lv].to_lower())

func _toggle(pair: String, on: bool) -> void: PanelCommon.set_closed(pair, on); tell("Runway %s is %s." % [pair, "closed" if on else "open again"], not on)

func _send(pair: String, kind: String) -> void:
	if Game.field != null: var r: Dictionary = Game.field.order_job(kind, pair); tell(r.text, r.ok)

## The button for one kind of work on one runway: order it, let the team on, or call it off.
func _order(f: AirportField, pair: String, kind: String, wants: String) -> Dictionary:
	var title := str({"inspect": "Inspect", "deice": "De-ice", "plough": "Clear snow"}.get(kind, C.JOB_SHORT.get(kind, kind)))
	for j in f.jobs:
		if j.kind != kind or j.pair != pair: continue
		if j.state == "asks" and not C.told(f, j.id): return {"text": "Let them on", "note": "%s waits at the runway" % j.name, "tone": UiKit.ACCENT, "on": true, "run": _let_on.bind(j.id, j.name)}
		if j.state == "leaving": return {"text": title, "note": "%s leaves the runway" % j.name, "tone": UiKit.WARN, "on": true, "run": Callable()}
		return {"text": "Call off", "note": {"queued": "%s does it next", "driving": "%s is on the way", "asks": "%s has been told to go"}.get(j.state, "%s is at work") % j.name, "tone": UiKit.WARN, "on": true, "part": float(j.done) if j.state == "working" else -1.0, "run": _call_off.bind(j.id, j.name)}
	var note := ""; var need := false
	match kind:
		"inspect": note = "and measure the braking"; need = f.report_wrong(pair)
		"sweep": note = "water and grit"; need = wants == "sweep"
		"birds": var n: int = f.flocks.filter(func(b): return not b.away and absf(b.pos.y - Airport.PAIRS[pair].z) < 170.0).size(); need = n > 0; note = "%d flock%s near it" % [n, "" if n == 1 else "s"] if n > 0 else "none near it now"
		"lamps": note = "%d of 100 work" % roundi(f.light(pair) * 100.0); need = f.light(pair) < 0.8
		_: note = "something lies there" if kind == "debris" else "needed now"; need = true
	return {"text": title, "note": note, "tone": UiKit.WARN if need else UiKit.ACCENT, "run": _send.bind(pair, kind)}

func _dock_crews(ci: Control) -> void:
	var f: AirportField = Game.field; var y := DOCK.position.y + 14.0; var h := DOCK.size.y - 28.0; var x := DOCK.position.x + 16.0
	if f == null: UiKit.label(ci, DOCK, "Touch a runway or a plane", 34, UiKit.DIM, UiKit.CENTER); return
	var w := 384.0
	for id in C.TEAM_ORDER:
		var j := C.team_job(f, id); var r := Rect2(x, y, w, h); x += w + 14.0; var asks: bool = not j.is_empty() and j.state == "asks" and not C.told(f, j.id)
		UiKit.box(ci, r, Color("152732") if not asks else UiKit.mix(PLATE, UiKit.ACCENT, 0.375 if UiKit.blink(1.2) else 0.25), 6, UiKit.ACCENT if asks else Color(RIM, 1.0), 3 if asks else 2); ci.draw_rect(Rect2(r.position + Vector2(16, 28), Vector2(6, h - 56)), TEAM_COL[id])
		UiKit.label(ci, Rect2(r.position + Vector2(40, 16), Vector2(w - 56, 48)), AirportField.TEAMS[id][0], 30, UiKit.TEXT, UiKit.LEFT, true)
		UiKit.label(ci, Rect2(r.position + Vector2(40, 66), Vector2(w - 56, 40)), "At the station" if j.is_empty() else ("Touch to let them on" if asks else C.job_words(f, j)), 24, UiKit.DIM if j.is_empty() else (UiKit.ACCENT if asks else UiKit.TEXT))
		UiKit.label(ci, Rect2(r.position + Vector2(40, 106), Vector2(w - 56, 40)), "Ready" if j.is_empty() else "%s%s" % [AirportField.JOBS[j.kind][0], ", " + j.pair if j.pair != "" else ""], 23, UiKit.GOOD if j.is_empty() else UiKit.DIM)
		if asks: hits_dock.append([r, _let_on.bind(j.id, j.name)])
		elif not j.is_empty() and j.pair != "": hits_dock.append([r, open_runway.bind(j.pair)])
	var bw := 262.0; var bx := DOCK.end.x - 16.0 - bw * 2.0 - 14.0; var out: Array = f.jobs.filter(func(j): return j.pair != "" and j.state in ["working", "asks", "driving"]); var hw := bx - 14.0 - x
	if _clock < news.until:
		var ls := UiKit.wrap(news.text, hw - 16, 24)
		for i in mini(4, ls.size()): UiKit.label(ci, Rect2(x + 6, y + 16 + i * 34, hw - 12, 34), ls[i], 24, UiKit.GOOD if news.good else UiKit.WARN, UiKit.CENTER)
	else: for i in 3: UiKit.label(ci, Rect2(x + 6, y + 26 + i * 38, hw - 12, 38), ["For orders", "touch a runway", "or a plane"][i], 24, UiKit.DIM, UiKit.CENTER)
	_button(ci, Rect2(bx, y, bw, h), "Low visibility", "rules are on" if f.low_vis else "rules are off", UiKit.WARN if f.low_vis else UiKit.ACCENT, _low_vis, f.low_vis)
	_button(ci, Rect2(bx + bw + 14.0, y, bw, h), "Clear runways", "every car leaves now" if not out.is_empty() else "no cars out there", UiKit.ALERT, _clear if not out.is_empty() else Callable())

func _low_vis() -> void: if Game.field != null: Game.field.set_low_vis(not Game.field.low_vis)

func _clear() -> void:
	var f: AirportField = Game.field; var n := 0
	if f == null: return
	for j in f.jobs.duplicate(): if j.pair != "" and j.state in ["working", "asks", "driving"] and C.call_off(f, j.id): n += 1
	tell("%d team%s called back." % [n, " is" if n == 1 else "s are"])

func _dock_flight(ci: Control, ac: Aircraft) -> void:
	var o := DOCK.position; var col := UiKit.ALERT if ac.emergency != "" else UiKit.ac_color(ac); ci.draw_rect(Rect2(o + Vector2(24, 28), Vector2(6, 140)), col)
	UiKit.label(ci, Rect2(o + Vector2(52, 24), Vector2(330, 76)), ac.callsign, 56, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(ci, Rect2(o + Vector2(52, 108), Vector2(330, 44)), str(ac.perf().get("name", ac.type)), 26, UiKit.DIM)
	var t := Flow.landing_eta(ac) if ac.is_arrival else Flow.takeoff_eta(ac); var town := (ac.origin_name if ac.origin_name != "" else ac.origin) if ac.is_arrival else (ac.dest_name if ac.dest_name != "" else ac.destination)
	var rows := [["From" if ac.is_arrival else "To", town if town != "" else "local flight"], ["Runway", Flow.arr_end(ac) if ac.is_arrival else Flow.dep_end(ac)], ["Gate", ac.stand if ac.stand != "" else "none"], [("Lands in" if ac.is_arrival else "Leaves in") if t >= 0.0 else ("Landing" if ac.is_arrival else "Takeoff"), UiKit.mmss(t) if t >= 0.0 else "done"], ["Now", ac.phase_name()], ["Speaks to", UiKit.pos_name(ac.controller)]]
	var ws := [330.0, 150.0, 150.0, 190.0, 260.0, 240.0]; var x := o.x + 410.0
	for i in rows.size(): UiKit.label(ci, Rect2(x, o.y + 34, ws[i] - 20, 40), rows[i][0], 23, UiKit.DIM); var v: String = rows[i][1]; UiKit.label(ci, Rect2(x, o.y + 80, ws[i] - 20, 60), v.left(1).to_upper() + v.substr(1), 34, UiKit.TEXT, UiKit.LEFT, true); x += ws[i]
	_button(ci, Rect2(DOCK.end.x - 206, o.y + 14, 190, DOCK.size.y - 28), "Done", "", UiKit.ACCENT, func(): Game.select(null))

const GROUND := """
shader_type canvas_item;
uniform vec2 size = vec2(2048.0, 1152.0); uniform float white = 0.0; uniform vec3 fog = vec3(0.0);
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV * size; float land = n(p * 0.006) * 0.6 + n(p * 0.021 + 5.0) * 0.4;
	vec3 c = mix(vec3(0.018, 0.034, 0.040), vec3(0.024, 0.045, 0.050), land);
	vec2 g = abs(fract((p - vec2(1024.0, 176.0)) / vec2(231.0, 360.0)) - 0.5) * vec2(231.0, 360.0); c += vec3(0.014, 0.024, 0.028) * (1.0 - smoothstep(0.0, 1.1, 0.5 * vec2(231.0, 360.0).x - max(g.x, 231.0 * 0.5 - (180.0 - g.y))));      // every 500 m
	c = mix(c, vec3(0.16, 0.20, 0.22), white * smoothstep(0.35, 0.65, land));
	float u = UV.x * 3.0 - 0.5; float fg = u < 1.0 ? mix(fog.x, fog.y, smoothstep(0.0, 1.0, u)) : mix(fog.y, fog.z, smoothstep(1.0, 2.0, u)); c = mix(c, vec3(0.13, 0.16, 0.18), fg * (0.4 + 0.4 * n(p * 0.007 + vec2(TIME * 0.02, 0.0))));
	COLOR = vec4(c, 1.0);
}
"""
