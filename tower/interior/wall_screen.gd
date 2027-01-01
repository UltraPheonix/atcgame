extends Control
## One script for all wall screens. ctx.mode: wind | runways | arrivals | departures | field | systems | cctv | airspace | journal; ctx.camera: the first camera.
## Everything is drawn in a space 630 high (airspace: 720) and scaled to the real size, so the same page fits every screen. Made to be read from 4 m: one big answer
## first, then a few words. Touching works too: flights select, waiting teams are let on, alarms are acknowledged, cameras change.

const Flow := preload("res://tower/interior/flow.gd")
const Tags := preload("res://panels/radar_tags.gd")
const Coast := preload("res://panels/radar_coast.gd")
const Met := preload("res://panels/weather.gd")
const Power := preload("res://tower/interior/power_screen.gd")
const P := Aircraft.Phase
const BG := Color("060d14")
const CARD := Color("0c1823")
const EDGE := Color("16293a")
const WIND_STEP := 5.0
const WIND_N := 120             ## 10 minutes
const CCTV_TURN := 12.0         ## s per camera when it changes by itself
const CCTV_REST := 60.0         ## s after the last touch before it does so again
const SICK := {"engine": "Engine failure", "medical": "Medical", "fuel": "Low on fuel", "radio": "No radio", "gear": "Gear problem", "bird": "Bird strike", "hydraulic": "Hydraulics"}

var mode := "wind"
var u := 1.0                    ## real pixels per unit
var W := 1120.0
var H := 630.0
var hits := []                  ## [[Rect2 real px, Callable]]
var _t := 0.0
var _screen: Node = null
var _needle := -1.0
# cctv
var cam := "gates"
var grid := false
var _touched := -1e9
var _turned := 0.0
var _clock := 0.0
# airspace
var _still: Control
var _tags := Tags.new()
var _trail := {}                ## aircraft id -> PackedVector3Array (nm east, nm north, ft)
var _trail_t := -1e9
static var _wind: Array = []    ## [[dir, kt, gust]] shared by every wind screen
static var _wind_t := -1.0
static var _alerts: Array = []  ## [{hour, text, level}] what the safety computer said
static var _listening := false

func setup(ctx: Dictionary) -> void:
	mode = ctx.get("mode", "wind"); cam = ctx.get("camera", "gates" if mode != "cctv" else TowerCameras.NAMES[2])

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	H = 720.0 if mode == "airspace" else 630.0; u = size.y / H; W = size.x / u
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	if not _listening:
		_listening = true
		Bus.alert_raised.connect(func(a): _alerts.append({"hour": Sim.hour, "text": str(a.get("text", "")), "level": str(a.get("level", ""))}); if _alerts.size() > 60: _alerts.pop_front())
		Bus.shift_started.connect(func(_c): _alerts.clear(); _wind.clear(); _wind_t = -1.0)
	if mode == "airspace":
		_still = Control.new(); _still.size = size; _still.mouse_filter = Control.MOUSE_FILTER_IGNORE; _still.show_behind_parent = true; _still.draw.connect(_draw_land); add_child(_still)
		Bus.runway_config_changed.connect(func(_c = null): _still.queue_redraw())

const Turns := preload("res://core/turns.gd")
var _cost := 400.0               ## µs one turn takes (core/turns.gd)
var _waits := 0.0

func _process(d: float) -> void:
	_clock += d
	if mode == "wind": _sample_wind()
	if mode == "airspace": _sample_trails()
	if mode == "cctv" and get_meta("panel_id", "") == "wall_cctv" and not grid and _clock - _touched > CCTV_REST:
		_turned += d
		if _turned > CCTV_TURN: _turned = 0.0; _step(1)
	_t -= d; _slow -= d
	if _t > 0.0 or (_screen and not _screen.seen()): return
	if not Turns.may(_cost, _waits): _waits += d; return
	_waits = 0.0; _t = {"wind": 0.12, "cctv": 0.1, "airspace": 0.25}.get(mode, 0.5)
	if mode != "wind": queue_redraw(); return
	_needle = Sim.wx.wind_dir if _needle < 0.0 else fposmod(_needle + Units.turn(_needle, Sim.wx.wind_dir) * 0.25, 360.0)
	var all := _slow <= 0.0; if all: _slow = 0.5      # counted by the clock and not by turns: a screen far away or just woken has few of them, and its warning must not be an old one
	_see_wind(all)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hits.any(func(h): return h[0].has_point(e.position)) else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for h in hits:
			if h[0].has_point(e.position): UiKit.click(); h[1].call(); _t = 0.0; queue_redraw(); break
		accept_event()

func _draw() -> void:
	var t0 := Time.get_ticks_usec(); _page(); _cost = lerpf(_cost, Time.get_ticks_usec() - t0, 0.3)
func _page() -> void:
	hits.clear()
	if mode != "airspace": draw_rect(Rect2(Vector2.ZERO, size), BG)
	match mode:
		"wind": _see_wind(true)
		"runways": _draw_runways()
		"arrivals": _draw_board(true)
		"departures": _draw_board(false)
		"field": _draw_field()
		"systems": _draw_systems()
		"cctv": _draw_cctv()
		"airspace": _draw_air()
		"journal": _draw_journal()

# ================================================================== drawing in units
func r_(x: float, y: float, w: float, h: float) -> Rect2: return Rect2(x * u, y * u, w * u, h * u)
func p_(x: float, y: float) -> Vector2: return Vector2(x * u, y * u)
func say(x: float, y: float, w: float, h: float, s: String, sz: float, col := UiKit.TEXT, align := UiKit.LEFT, bold := false, mono := false) -> void:
	UiKit.label(self, r_(x, y, w, h), s, int(sz * u), col, align, bold, mono)
func wide(s: String, sz: float, bold := false, mono := false) -> float: return UiKit.width(s, int(sz * u), bold, mono) / u
## The biggest size up to `sz` at which every text of a list fits, so that one list has letters of one size. list: [[text, room in units]]
func fit(list: Array, sz: float, bold := false) -> float:
	for q in list:
		var w := wide(q[0], sz, bold)
		if w > q[1]: sz *= float(q[1]) / w * 0.99
	return sz
## Text over as many lines as it needs, all in one size; `lh` from line to line. Returns the height it took.
func tell(x: float, y: float, lines_: PackedStringArray, sz: float, lh: float, col := UiKit.TEXT, bold := false) -> float:
	for i in lines_.size(): say(x, y + i * lh, W, lh, lines_[i], sz, col, UiKit.LEFT, bold)
	return lines_.size() * lh
func cut(s: String, w: float, sz: float, bold := false) -> PackedStringArray: return UiKit.wrap(s, w * u, int(sz * u), bold)
func card(x: float, y: float, w: float, h: float, col := CARD, edge := EDGE, bw := 1) -> void: UiKit.box(self, r_(x, y, w, h), col, int(10 * u), edge, maxi(1, int(bw * u)))
func line(x0: float, y0: float, x1: float, y1: float, col: Color, w := 2.0) -> void: draw_line(p_(x0, y0), p_(x1, y1), col, w * u, true)
func dot(x: float, y: float, r: float, col: Color) -> void: draw_circle(p_(x, y), r * u, col, true, -1.0, true)
func touch(x: float, y: float, w: float, h: float, f: Callable) -> void: hits.append([r_(x, y, w, h), f])

func head(title: String, right := "", col := UiKit.TEXT) -> void:
	say(32, 0, W * 0.6, 80, title, 36, col, UiKit.LEFT, true); say(W - 332, 0, 300, 80, right if right != "" else UiKit.clock(), 36, UiKit.DIM, UiKit.RIGHT)
	line(32, 80, W - 32, 80, UiKit.LINE, 2.0)

func alarm_bar(text: String, level: String, y := 0.0, h := 80.0) -> void:
	var bad := level in ["warning", "bad", "alert"]; var on := UiKit.blink(1.2)
	draw_rect(r_(0, y, W, h), (Color("b32a1e") if on else Color("74190f")) if bad else (Color("6b4c12") if on else Color("49340d")))
	say(32, y, W - 64, h, text, 38, Color.WHITE, UiKit.CENTER, true)

# ================================================================== wind
static func _sample_wind() -> void:
	if Sim.time < _wind_t and Sim.time > _wind_t - WIND_STEP * 2.0: return
	_wind_t = Sim.time + WIND_STEP; _wind.append([Sim.wx.wind_dir, Sim.wx.wind_kt, maxf(Sim.wx.gust_kt, Sim.wx.wind_kt)])
	while _wind.size() > WIND_N: _wind.pop_front()

static func shear_text() -> String:
	if Game.field == null: return ""
	for e in Sim.rwy_config.arr + Sim.rwy_config.dep:
		if Game.field.SIDE.has(e):
			var s: String = Game.field.shear_words(e)
			if s != "": return s
	return Met.shear()      # no sensor feels it yet, but the storm stands over the runway: the weather page warns of that too

## The page is made of layers (UiKit.Layer): eight times a second only the arrow is drawn again, and the numbers when they change
var _l := {}
var _slow := 0.0
func _layer(n: String, f: Callable, a: Array) -> void:
	if not _l.has(n): _l[n] = UiKit.Layer.on(self)
	_l[n].put(f, [u] + a)
func _see_wind(all: bool) -> void:
	var wx := Sim.wx; if all: _shear = shear_text()
	if _needle < 0.0: _needle = wx.wind_dir
	_layer("head", _wind_head, [W, _shear, _shear != "" and UiKit.blink(1.2), UiKit.clock()])
	var tone := UiKit.ALERT if wx.wind_kt > 30.0 or wx.gust_kt > 38.0 else (UiKit.WARN if wx.gust_kt > 25.0 or wx.wind_kt > 20.0 else UiKit.ACCENT)
	# where the wind came from in the last ten minutes
	if all:
		_fan = [wx.wind_dir, 0.0, 0.0]
		for w in _wind: var o := Units.turn(wx.wind_dir, w[0]); _fan[1] = minf(_fan[1], o); _fan[2] = maxf(_fan[2], o)
	var by: float = Units.turn(_fan[0], wx.wind_dir)      # it has turned so far since they were looked through
	_layer("fan", _wind_fan, [[wx.wind_dir + minf(_fan[1] - by, -3.0), wx.wind_dir + maxf(_fan[2] - by, 3.0)] if _wind.size() > 3 and wx.wind_kt > 2.5 else [], tone])
	_layer("rose", _wind_rose, []); var blows := wx.wind_kt >= 2.0
	_layer("names", _wind_names, [[["N", 0], ["E", 90], ["S", 180], ["W", 270]].filter(func(q: Array) -> bool: return not blows or absf(Units.turn(_needle, q[1])) >= 14.0)])      # the arrow lies there
	_layer("runways", _wind_runways, [Sim.rwy_config.arr + Sim.rwy_config.dep]); _layer("arrow", _wind_arrow, [_needle if blows else -1.0, tone])
	# the numbers
	_layer("kt", _wind_numbers, [W, "%d" % roundi(wx.wind_kt) if blows else "", "from %s°" % Units.hdg3(snappedf(wx.wind_dir, 10.0)), "Gusts %d" % roundi(wx.gust_kt) if wx.gust_kt > wx.wind_kt + 4.0 else "", tone if tone != UiKit.ACCENT else UiKit.TEXT])
	var end: String = Sim.rwy_config.arr[0] if not Sim.rwy_config.arr.is_empty() else "27R"; var dir := wx.wind_dir; var kt := wx.wind_kt
	if Game.field != null and Game.field.wind.has(end): dir = Game.field.wind[end].dir; kt = Game.field.wind[end].kt
	var a := deg_to_rad(Units.turn(Airport.RWY[end].hdg, dir)); var hw := kt * cos(a); var cw := kt * sin(a)
	_layer("cards", _wind_cards, [W, end, ["Headwind" if hw >= 0.0 else "Tailwind", "%d" % roundi(absf(hw)), hw < -5.0], ["Cross" if absf(cw) < 1.0 else ("From right" if cw > 0.0 else "From left"), "%d" % roundi(absf(cw)), absf(cw) > 20.0]])
	if all: _layer("graph", _wind_graph, [W, _wind, tone])
var _shear := ""
var _fan := [0.0, 0.0, 0.0]               ## the direction when it was last looked through, and the furthest to the left and right of it in ten minutes
const WIND_AT := Vector2(300, 356)
const WIND_R := 218.0
static func _say(ci: CanvasItem, k: float, x: float, y: float, w: float, h: float, s: String, sz: float, col := UiKit.TEXT, align := UiKit.LEFT, bold := false) -> void: UiKit.label(ci, Rect2(x * k, y * k, w * k, h * k), s, int(sz * k), col, align, bold)
static func _wind_head(ci: CanvasItem, k: float, wide_: float, sh: String, lit: bool, clock: String) -> void:
	if sh != "": ci.draw_rect(Rect2(0, 0, wide_ * k, 80.0 * k), Color("b32a1e") if lit else Color("74190f")); _say(ci, k, 32, 0, wide_ - 64, 80, sh, 38, Color.WHITE, UiKit.CENTER, true); return
	_say(ci, k, 32, 0, wide_ * 0.6, 80, "Wind", 36, UiKit.TEXT, UiKit.LEFT, true); _say(ci, k, wide_ - 332, 0, 300, 80, clock, 36, UiKit.DIM, UiKit.RIGHT); ci.draw_line(Vector2(32 * k, 80 * k), Vector2((wide_ - 32) * k, 80 * k), UiKit.LINE, 2.0 * k, true)
static func _wind_fan(ci: CanvasItem, k: float, fan: Array, tone: Color) -> void:
	var c := WIND_AT * k; var r := WIND_R * k; ci.draw_circle(c, r, Color("0b1722"), true, -1.0, true); if fan.is_empty(): return
	var pts := PackedVector2Array([c]); for i in 25: pts.append(c + Vector2(0, -r).rotated(deg_to_rad(lerpf(fan[0], fan[1], i / 24.0))))
	ci.draw_colored_polygon(pts, Color(tone, 0.13))
static func _wind_rose(ci: CanvasItem, k: float) -> void:
	var c := WIND_AT * k; var r := WIND_R * k; ci.draw_arc(c, r, 0, TAU, 128, UiKit.LINE2, 3.0 * k, true)
	for i in range(0, 360, 10):
		var d := Vector2(0, -1).rotated(deg_to_rad(i)); var big := i % 30 == 0
		ci.draw_line(c + d * r, c + d * (r - (20.0 if big else 11.0) * k), UiKit.DIM if big else UiKit.FAINT, (3.0 if big else 2.0) * k, true)
static func _wind_names(ci: CanvasItem, k: float, l: Array) -> void:
	for q: Array in l: var d := Vector2(0, -1).rotated(deg_to_rad(q[1])) * (WIND_R * k - 46.0 * k); UiKit.label(ci, Rect2(WIND_AT * k + d - Vector2(24, 20) * k, Vector2(48, 40) * k), q[0], int(34 * k), UiKit.TEXT, UiKit.CENTER, true)
static func _wind_runways(ci: CanvasItem, k: float, used: Array) -> void:
	var c := WIND_AT * k
	for q in [[-26.0, "09L", "27R"], [26.0, "09R", "27L"]]:
		var y: float = q[0]; ci.draw_line(c + Vector2(-96, y) * k, c + Vector2(96, y) * k, Color("51636f"), 19.0 * k)
		for n in 5: ci.draw_line(c + Vector2(-72 + n * 32.0, y) * k, c + Vector2(-56 + n * 32.0, y) * k, Color("aebbc3"), 2.0 * k)
		for e in [[q[1], -1.0], [q[2], 1.0]]: if used.has(e[0]): UiKit.tri(ci, c + Vector2(e[1] * 113.0, y) * k, 11.0 * k, 270.0 if e[1] > 0 else 90.0, UiKit.ACCENT)
## The wind itself: an arrow from the rim, pointing the way it blows
static func _wind_arrow(ci: CanvasItem, k: float, deg: float, tone: Color) -> void:
	if deg < 0.0: return
	var c := WIND_AT * k; var r := WIND_R * k; var d := Vector2(0, -1).rotated(deg_to_rad(deg)); var n := Vector2(-d.y, d.x); var a := c + d * (r + 14.0 * k); var b := c + d * r * 0.42
	ci.draw_colored_polygon(PackedVector2Array([a + n * 17 * k, a - n * 17 * k, b + d * 40 * k - n * 9 * k, b + d * 40 * k + n * 9 * k]), tone)
	ci.draw_colored_polygon(PackedVector2Array([b, b + d * 48 * k + n * 27 * k, b + d * 48 * k - n * 27 * k]), tone)
const WIND_X := 580.0
static func _wind_numbers(ci: CanvasItem, k: float, wide_: float, kt: String, from: String, gusts: String, col: Color) -> void:
	var x := WIND_X
	if kt == "": _say(ci, k, x, 100, wide_ - x - 32, 150, "Calm", 110, UiKit.TEXT, UiKit.LEFT, true)
	else:
		_say(ci, k, x, 92, 300, 160, kt, 150, UiKit.TEXT, UiKit.LEFT, true); var x2 := x + UiKit.width(kt, int(150 * k), true) / k + 22.0
		_say(ci, k, x2, 108, wide_ - x2 - 20, 56, "knots", 40, UiKit.DIM); _say(ci, k, x2, 160, wide_ - x2 - 20, 70, from, 52, UiKit.TEXT, UiKit.LEFT, true)
	if gusts != "": _say(ci, k, x, 262, wide_ - x - 32, 48, gusts, 42, col, UiKit.LEFT, true)
	else: _say(ci, k, x, 262, wide_ - x - 32, 48, "Steady", 42, UiKit.DIM)
## Along the runway and across it: [word, number, too much]
static func _wind_cards(ci: CanvasItem, k: float, wide_: float, end: String, along: Array, across: Array) -> void:
	var w := (wide_ - WIND_X - 32 - 16) * 0.5
	for i in 2:
		var q: Array = [along, across][i]; var x := WIND_X + i * (w + 16); var bad: bool = q[2]
		UiKit.box(ci, Rect2(x * k, 326 * k, w * k, 118 * k), CARD, int(10 * k), UiKit.WARN if bad else EDGE, maxi(1, int((2 if bad else 1) * k))); _say(ci, k, x + 18, 330, w - 30, 46, q[0], 30, UiKit.DIM); _say(ci, k, x + 18, 372, w - 30, 66, q[1], 56, UiKit.WARN if bad else UiKit.TEXT, UiKit.LEFT, true)
		if i == 0: _say(ci, k, x + 100, 384, w - 118, 50, end, 34, UiKit.ARR, UiKit.RIGHT, true)
## Ten minutes of gusts
static func _wind_graph(ci: CanvasItem, k: float, wide_: float, was: Array, tone: Color) -> void:
	var g := Rect2(WIND_X, 470, wide_ - WIND_X - 38, 92); var top := 20.0
	for w in was: top = maxf(top, w[2] + 4.0)
	ci.draw_line(Vector2(g.position.x * k, g.end.y * k), Vector2((g.end.x + 6.0) * k, g.end.y * k), UiKit.LINE2, 2.0 * k, true); if was.size() < 2: return
	var area := PackedVector2Array(); var l := PackedVector2Array(); var hi := 0.0
	for i in was.size():
		var gx := g.end.x - (was.size() - 1 - i) * g.size.x / (WIND_N - 1); var v: float = was[i][2]; hi = maxf(hi, v); l.append(Vector2(gx * k, (g.end.y - v / top * g.size.y) * k))
	area.append_array(l); area.append(Vector2(l[-1].x, g.end.y * k)); area.append(Vector2(l[0].x, g.end.y * k))
	if l[-1].x - l[0].x > 2.0: ci.draw_colored_polygon(area, Color(tone, 0.16)); ci.draw_polyline(l, tone, 3.0 * k, true)
	ci.draw_circle(l[-1], 6.0 * k, tone, true, -1.0, true)
	_say(ci, k, g.position.x, 568, 260, 44, "last 10 minutes", 30, UiKit.FAINT); _say(ci, k, g.end.x - 254, 568, 260, 44, "highest %d" % roundi(hi), 30, UiKit.DIM, UiKit.RIGHT)

# ================================================================== runways
## What is on a runway now: [{name, x 0..1 from the west, ac or null}]
static func on_runway(pair: String) -> Array:
	var out := []; var q: Dictionary = Airport.PAIRS[pair]
	for ac in Sim.aircraft:
		if ac.on_ground and Airport.pair_of(ac.pos, 6.0) == pair: out.append({"name": ac.callsign, "x": (ac.pos.x - q.x0) / (q.x1 - q.x0), "ac": ac})
	for v in Sim.vehicles:
		var p: Vector3 = v.get("pos", Vector3(0, 0, 9e5))
		if Airport.pair_of(p, 4.0) == pair: out.append({"name": "a vehicle" if not v.has("callsign") else str(v.callsign), "x": (p.x - q.x0) / (q.x1 - q.x0), "ac": null})
	if Game.field != null:
		for j in Game.field.on_runway(pair):
			if not out.any(func(o): return o.ac == null): out.append({"name": j.name, "x": float(j.get("x", 0.5)), "ac": null, "job": j})
	return out

## The next arrival for either end of a runway: {ac, t, end} or {}.
static func next_landing(pair: String) -> Dictionary:
	var best := {}
	for ac in Sim.aircraft:
		var t := Flow.landing_eta(ac)
		if t < 0.0 or Airport.RWY[Flow.arr_end(ac)].pair != pair: continue
		if best.is_empty() or t < best.t: best = {"ac": ac, "t": t, "end": Flow.arr_end(ac)}
	return best

func _draw_runways() -> void:
	head("Runways"); var y := 92.0
	for pair in ["09L/27R", "09R/27L"]: _runway(pair, y, 258.0); y += 270.0

func _runway(pair: String, y: float, h: float) -> void:
	var who := on_runway(pair); var nx := next_landing(pair); var closed: bool = Sim.closed_runways.has(pair); var f: AirportField = Game.field
	var soon: bool = not nx.is_empty() and nx.t < 45.0; var danger := soon and not who.filter(func(o): return o.ac != nx.ac).is_empty()
	var word := "Free"; var col := UiKit.GOOD
	if closed: word = "Closed"; col = UiKit.ALERT
	elif not who.is_empty():
		var o: Dictionary = who[0]; col = UiKit.WARN; word = o.name
		if o.ac: word += {P.TAKEOFF_ROLL: " takes off", P.LINED_UP: " lined up", P.LANDING_ROLL: " has landed", P.VACATING: " leaves it", P.CRASHED: " crashed"}.get(o.ac.phase, " crosses")
		elif o.has("job"): word += ": " + str(f.JOBS[o.job.kind][0]).to_lower()
		else: word += " is on it"
		if who.size() > 1: word += " +%d" % (who.size() - 1)
	if danger: word = "BLOCKED: " + word; col = Color.WHITE
	var on := UiKit.blink(1.6)
	card(24, y, W - 48, h, (Color("8f2115") if on else Color("5a1512")) if danger else (Color("1d1214") if closed else CARD), UiKit.ALERT if danger or closed else EDGE, 3 if danger else 1)
	# words
	var nw := 0.0
	if not nx.is_empty():
		var s: String = "%s in %s" % [nx.ac.callsign, UiKit.mmss(nx.t)] if nx.t >= 5.0 else "%s lands now" % nx.ac.callsign; nw = wide(s, 38, true) + 40.0; say(W - 48 - nw, y + 10, nw, 60, s, 38, Color.WHITE if danger else (UiKit.ARR if nx.t < 240.0 else UiKit.DIM), UiKit.RIGHT, true)
		var a: Aircraft = nx.ac; touch(W - 48 - nw, y + 6, nw, 66, func(): Game.select(a))
	say(48, y + 10, W - 110 - nw, 60, word, 46, col, UiKit.LEFT, true)
	# the runway from above, west on the left, both ends named
	var ends: Array = Array(pair.split("/")); var x0 := 148.0; var x1 := W - 148.0; var sy := y + 92.0; var sh := 62.0; var w := x1 - x0
	for i in 2:
		var e: String = ends[i]; var use: bool = Sim.rwy_config.arr.has(e) or Sim.rwy_config.dep.has(e)
		say(40 if i == 0 else x1 + 8, sy, 100, sh, e, 42, UiKit.TEXT if use else UiKit.FAINT, UiKit.CENTER, true)
	draw_rect(r_(x0, sy, w, sh), Color("26343e"))
	if f != null: # each third in the colour of what lies on it
		for i in 3:
			var c: int = f.code(pair, i); var s: Dictionary = f.surface[pair][i]
			if c < 6: draw_rect(r_(x0 + w * i / 3.0, sy, w / 3.0, sh), Color("9fd4e8", 0.34) if s.ice > 0.15 or s.snow > 0.1 else Color("3a7fb0", 0.18 + 0.05 * (5 - c)))
	draw_rect(r_(x0, sy, w, sh), Color(col, 0.9) if closed or danger else UiKit.LINE2, false, 2.0 * u)
	for k in 6: for x in [x0 + 10, x1 - 42]: draw_rect(r_(x, sy + 7 + k * 8.6, 32, 4), Color("aebbc3", 0.8))
	var nd := int((w - 160) / 62.0)
	for k in nd: draw_rect(r_(x0 + 84 + k * 62.0, sy + sh * 0.5 - 2, 34, 4), Color("aebbc3", 0.7))
	if closed: for x in [x0 + w * 0.2, x0 + w * 0.5, x0 + w * 0.8]: UiKit.cross(self, p_(x, sy + sh * 0.5), 20 * u, UiKit.ALERT, 8 * u)
	for o in who:
		var ox: float = x0 + clampf(o.x, 0.02, 0.98) * w
		if o.ac: _plane(p_(ox, sy + sh * 0.5), o.ac, 50.0 * u, UiKit.ac_color(o.ac) if not danger else Color.WHITE)
		else: UiKit.box(self, r_(ox - 17, sy + sh * 0.5 - 10, 34, 20), Color("f0a13c") if on else Color("a86a1c"), int(4 * u))
	if not nx.is_empty() and nx.t < 180.0: # the one on final comes in along the edge of the card
		var west: bool = nx.end.begins_with("09"); var k: float = clampf(nx.t / 180.0, 0.0, 1.0); var px := lerpf(x0, 40.0, k) if west else lerpf(x1, W - 40.0, k); _plane(p_(px, sy - 13), nx.ac, 26.0 * u, UiKit.ARR)
	# what it is used for and how it feels
	var use := []; for e in ends: if Sim.rwy_config.arr.has(e): use.append("landing " + e)
	for e in ends: if Sim.rwy_config.dep.has(e): use.append("take-off " + e)
	var t := " and ".join(use) if not use.is_empty() else "not in use"
	if closed: t = str(Sim.closed_runways[pair]).trim_prefix("closed ")      # nobody lands or takes off here now: say why instead
	say(48, y + 178, W * 0.5 - 60, 60, t[0].to_upper() + t.substr(1) if t != "" else "Closed by the tower", 34, Color.WHITE if danger else UiKit.ALERT if closed else UiKit.DIM)
	if f != null:
		var k: int = f.worst(pair); var third := 1
		for i in 3: if f.code(pair, i) == k: third = i
		var words: String = "Dry" if k >= 6 else "%s, braking %s" % [f.surface_text(pair, third).capitalize(), f.BRAKING[k]]
		var asks: Array = f.asking(pair)
		if not asks.is_empty():
			var j: Dictionary = asks[0]; var bw := 390.0; var bx := W - 40 - bw; UiKit.box(self, r_(bx, y + 172, bw, 70), Color("5a4312") if on else Color("33290f"), int(8 * u), UiKit.WARN, maxi(1, int(2 * u)))
			say(bx + 14, y + 172, bw - 28, 70, "Let %s on" % j.name, 36, UiKit.WARN, UiKit.CENTER, true); var id: int = j.id; touch(bx, y + 172, bw, 70, func(): Game.field.permit(id))
		else: say(W * 0.5, y + 178, W * 0.5 - 48, 60, words, 34, UiKit.TEXT if k >= 5 else (UiKit.WARN if k >= 3 else UiKit.ALERT), UiKit.RIGHT)

## A real outline seen from above, `len_px` long.
func _plane(p: Vector2, ac: Aircraft, len_px: float, col: Color, heading := -1.0) -> void:
	var k := len_px / float(ac.perf().len); draw_colored_polygon(Transform2D(deg_to_rad(ac.heading if heading < 0.0 else heading), Vector2(k, k), 0.0, p) * preload("res://panels/surface_map.gd").shape(ac.type), col)

# ================================================================== boards
static func board(arrivals: bool) -> Array: ## [{ac, t (-1 = over), status, col}] emergencies first, then by time
	var out := []
	for ac in Sim.aircraft:
		if ac.is_arrival != arrivals or (ac.airline == "" and ac.phase == P.PARKED): continue
		var s := ""; var c := UiKit.DIM; var t := Flow.landing_eta(ac) if arrivals else Flow.takeoff_eta(ac)
		if arrivals:
			match ac.phase:
				P.ARRIVAL: s = "Expected"
				P.FINAL: s = "Cleared to land" if ac.cleared_land else "On final"; c = UiKit.GOOD if ac.cleared_land else UiKit.ARR
				P.GO_AROUND: s = "Going around"; c = UiKit.WARN
				P.LANDING_ROLL, P.VACATING: s = "Landed"; c = UiKit.GOOD; t = -1.0
				P.TAXI_IN: s = "To gate " + ac.stand; c = UiKit.TEXT; t = -1.0
				P.ARRIVED: s = "At gate " + ac.stand; t = -1.0
				_: continue
		else:
			match ac.phase:
				P.PARKED: s = "Gate " + ac.stand if ac.request != &"PUSH" else "Ready, gate " + ac.stand; c = UiKit.DIM if ac.request == &"" else UiKit.TEXT
				P.PUSHBACK: s = "Pushing back"; c = UiKit.TEXT
				P.TAXI_OUT: s = "Taxiing"; c = UiKit.DEP
				P.HOLD_SHORT: s = "At the runway"; c = UiKit.WARN
				P.LINED_UP: s = "Lined up"; c = UiKit.GOOD
				P.TAKEOFF_ROLL: s = "Taking off"; c = UiKit.GOOD
				P.CLIMB: s = "Departed"; c = UiKit.FAINT; t = -1.0
				_: continue
		if ac.emergency != "": s = SICK.get(ac.emergency, "Emergency"); c = Color.WHITE
		out.append({"ac": ac, "t": t, "status": s, "col": c})
	out.sort_custom(func(a, b): 
		if (a.ac.emergency != "") != (b.ac.emergency != ""): return a.ac.emergency != ""
		if (a.t < 0.0) != (b.t < 0.0): return b.t < 0.0      # what is over goes to the end
		if a.t == b.t: return a.ac.id < b.ac.id
		return a.t < b.t)
	return out

func _draw_board(arrivals: bool) -> void:
	var rows := board(arrivals); var tone := UiKit.ARR if arrivals else UiKit.DEP
	draw_rect(r_(0, 0, W, 84), Color("141d18") if arrivals else Color("101c2a")); draw_rect(r_(0, 80, W, 4), tone)
	UiKit.tri(self, p_(54, 42), 19 * u, 135.0 if arrivals else 45.0, tone); say(92, 0, 500, 80, "Arrivals" if arrivals else "Departures", 42, UiKit.TEXT, UiKit.LEFT, true); say(W - 232, 0, 200, 80, UiKit.clock(), 42, UiKit.TEXT, UiKit.RIGHT, true)
	var shut: Array = Airport.RWY.keys().filter(func(e): return Sim.closed_runways.has(Airport.RWY[e].pair)); var hit: Array = shut.filter(func(e): return rows.any(func(d): return d.t >= 0.0 and (Flow.arr_end(d.ac) if arrivals else Flow.dep_end(d.ac)) == e))
	if not hit.is_empty(): say(344, 0, 280, 80, "%s closed" % " and ".join(hit), 34, UiKit.ALERT, UiKit.LEFT, true)
	var cx := [32.0, 236.0, W - 566.0, W - 470.0, W - 130.0]      # flight, town, runway, status, minutes
	for q in [[cx[0], "Flight"], [cx[1], "From" if arrivals else "To"], [cx[2], "Rwy"], [cx[3], "Status"]]: say(q[0], 86, 200, 42, q[1], 26, UiKit.FAINT)
	say(cx[4], 86, 98, 42, "Min", 26, UiKit.FAINT, UiKit.RIGHT)
	var n := 8; var rh := (H - 132.0) / n
	if rows.is_empty(): say(0, 260, W, 80, "Nobody is on the way" if arrivals else "Nobody is leaving", 42, UiKit.FAINT, UiKit.CENTER)
	for i in mini(n, rows.size()):
		var d: Dictionary = rows[i]; var ac: Aircraft = d.ac; var y := 130.0 + i * rh; var bad := ac.emergency != ""; var sel: bool = ac == Game.selected
		if bad: draw_rect(r_(0, y, W, rh - 3), Color("a3271b") if UiKit.blink(1.2) else Color("6e1711"))
		elif sel: draw_rect(r_(0, y, W, rh - 3), Color("163544"))
		elif i % 2 == 0: draw_rect(r_(0, y, W, rh - 3), Color("0b1620"))
		var town := PanelCommon.city(ac.origin, ac.origin_name) if arrivals else PanelCommon.city(ac.destination, ac.dest_name)
		var over: bool = d.t < 0.0; var main := Color.WHITE if bad else (UiKit.TEXT if not over else UiKit.DIM); var rwy: String = Flow.arr_end(ac) if arrivals else Flow.dep_end(ac)
		say(cx[0], y, 196, rh - 3, ac.callsign, 38, main, UiKit.LEFT, true); say(cx[1], y, cx[2] - cx[1] - 16, rh - 3, town, 36, main if not over else UiKit.DIM)
		say(cx[2], y, 88, rh - 3, rwy if not over else "", 36, Color.WHITE if bad else UiKit.ALERT if shut.has(rwy) else tone, UiKit.LEFT, true); say(cx[3], y, cx[4] - cx[3] - 8, rh - 3, d.status, 36, d.col)
		say(cx[4], y, 98, rh - 3, "" if over else ("now" if d.t < 45.0 else str(ceili(d.t / 60.0))), 38, main, UiKit.RIGHT, true)
		touch(0, y, W, rh - 3, func(): Game.select(ac))
	if rows.size() > n: say(cx[3], 0, cx[4] - cx[3] - 110, 80, "%d more" % (rows.size() - n), 30, UiKit.FAINT, UiKit.RIGHT)

# ================================================================== airfield
## What is wrong at the airport now, most important first: [{text, level "warning" | "caution"}]. The alarms of the airfield do not know everything:
## a runway can also be closed by the tower, an event or an accident, and a beam can simply be switched off.
static func troubles() -> Array:
	var out := []; var f: AirportField = Game.field; var add := func(rank: int, text: String, level: String): out.append({"rank": rank * 100 + out.size(), "text": text, "level": level})
	for ac: Aircraft in Sim.aircraft:
		if ac.phase == P.CRASHED: add.call(0, "%s has crashed" % ac.callsign, "warning")
		elif ac.on_fire: add.call(1, "%s is on fire" % ac.callsign, "warning")
		elif ac.emergency != "": add.call(1, "%s: %s" % [ac.callsign, str(SICK.get(ac.emergency, "emergency")).to_lower()], "warning")
	for p in ["09L/27R", "09R/27L"]:
		if not Sim.closed_runways.has(p): continue
		var team: bool = f != null and not f.on_runway(p).is_empty()       # a car that was let on: closed, but nothing is wrong
		add.call(4 if team else 2, "Runway %s closed: %s" % [p, str(Sim.closed_runways[p]).trim_prefix("closed ")], "caution" if team else "warning")
	if f != null:
		for id in f.alarms:
			var a: Dictionary = f.alarms[id]
			if a.level == "info" or str(id).begins_with("debris_") and Sim.closed_runways.has(str(id).trim_prefix("debris_")): continue
			if id == "fire_cover" and f.fire_category() < 7: add.call(2, "No fire cover: every engine is out" if f.trucks_ready() == 0 else "Only one fire engine is ready", "warning")
			else: add.call(3 if a.level == "warning" else 4, a.text, a.level)
		for e in Sim.rwy_config.arr:
			var kind: String = f.approach(e).kind
			if f.ils[e].on and f.ils[e].check > 0.0: add.call(4, "The landing beam of %s is starting" % e, "caution")
			elif kind == "VISUAL" and not range(1, 3).any(func(i): return f.faults.has("loc_%s_%d" % [e, i])): add.call(3, "No landing beam on %s" % e, "warning")
			elif kind == "LOC" and not range(1, 3).any(func(i): return f.faults.has("gp_%s_%d" % [e, i])): add.call(4, "No glide path on %s" % e, "caution")
	if shear_text() != "": add.call(3, shear_text(), "warning")
	if Game.building != null:
		for p in Airport.PAIRS: if not Game.building.airfield_light(p): add.call(3, "The lights of runway %s are off" % p, "warning")
	out.sort_custom(func(a, b): return a.rank < b.rank)
	return out

## The big answer under the title: a lamp and one line when there is one thing to say, else the two most important and how many more there are.
func _answer(list: Array, calm: String, calm_col := UiKit.GOOD) -> void:
	var tone := func(l: String) -> Color: return {"warning": UiKit.ALERT, "caution": UiKit.WARN, "info": UiKit.ACCENT}.get(l, UiKit.WARN)
	if list.is_empty(): draw_circle(p_(56, 134), 17 * u, calm_col, true, -1.0, true); say(92, 94, W - 124, 80, calm, 46, UiKit.TEXT, UiKit.LEFT, true); return
	var on := UiKit.blink(1.0); var more := list.size() - 2; var mw := wide("+%d more" % more, 32) + 24.0 if more > 0 else 0.0
	if list.size() == 1:
		var c: Color = tone.call(list[0].level); var rows := cut(list[0].text, W - 124, 46, true); var sz := 46.0 if rows.size() == 1 else 36.0
		if rows.size() > 1: rows = cut(list[0].text, W - 124, 36, true)
		draw_circle(p_(56, 134), 17 * u, Color(c, 1.0 if on or list[0].level == "info" else 0.35), true, -1.0, true); tell(92, 134 - rows.size() * 21.0, rows, sz, 42, UiKit.TEXT if list[0].level == "info" else c, true); return
	var size_ := fit([[list[0].text, W - 124], [list[1].text, W - 124 - mw]], 38, true)
	for i in 2:
		var c: Color = tone.call(list[i].level); var y := 113.0 + i * 43.0
		draw_circle(p_(56, y), 12 * u, Color(c, 1.0 if on or list[i].level == "info" else 0.35), true, -1.0, true); say(92, y - 21, W - 124, 42, list[i].text, size_, UiKit.TEXT if list[i].level == "info" else c, UiKit.LEFT, true)
	if more > 0: say(W - 32 - mw, 135, mw, 42, "+%d more" % more, 32, UiKit.DIM, UiKit.RIGHT)

func _draw_field() -> void:
	var f: AirportField = Game.field; head("Airfield"); var bad := troubles()
	if f == null: say(0, 280, W, 80, "No news from the airfield", 42, UiKit.FAINT, UiKit.CENTER); if bad.is_empty(): return
	if f == null: _answer(bad, ""); return
	var wait: Array = f.asking().filter(func(j): return not (preload("res://panels/airport_common.gd").told(f, j.id)))
	if wait.is_empty(): _answer(bad, "All good")
	else: _answer(bad, "%s waits for you" % wait[0].name if wait.size() == 1 else "%d teams wait for you" % wait.size(), UiKit.WARN)
	if f.alarms.values().any(func(a): return a.level != "info" and not a.ack): touch(0, 94, W, 80, func(): Game.field.acknowledge())
	# four answers
	var cat: int = f.fire_category(); var w := mini(f.worst(f.PAIRS[0]), f.worst(f.PAIRS[1])); var risk: float = maxf(f.strike_risk(f.PAIRS[0]), f.strike_risk(f.PAIRS[1])); var end: String = Sim.rwy_config.arr[0] if not Sim.rwy_config.arr.is_empty() else "27R"; var ap: Dictionary = f.approach(end)
	var beam: String = {"CAT III": "Fog ready", "CAT I": "Normal", "LOC": "No glide", "VISUAL": "None"}.get(ap.kind, ap.kind)
	var cs := [["Fire cover", str(cat), 0 if cat >= 9 else (1 if cat >= 7 else 2)], ["Braking", "Dry" if w >= 6 else str(f.BRAKING[w]).capitalize(), 0 if w >= 5 else (1 if w >= 3 else 2)], ["Birds", "Quiet" if risk < 0.05 else ("Some" if risk < 0.12 else "Many"), 0 if risk < 0.05 else (1 if risk < 0.2 else 2)], ["Beam " + end, beam, 0 if ap.kind.begins_with("CAT") else (1 if ap.kind == "LOC" else 2)]]
	var cw := (W - 64.0 - 3 * 16.0) / 4.0; var cz := fit(cs.map(func(q): return [q[1], (cw - 32.0) * (1.75 if str(q[1]).length() > 12 else 1.0)]), 50, true)      # the longest words of braking take two lines
	for i in 4:
		var x := 32.0 + i * (cw + 16.0); var col: Color = [UiKit.TEXT, UiKit.WARN, UiKit.ALERT][cs[i][2]]; card(x, 188, cw, 136, CARD, col if cs[i][2] > 0 else EDGE, 2 if cs[i][2] > 0 else 1)
		var rows := cut(cs[i][1], cw - 24, cz, true); say(x + 20, 194, cw - 30, 48, cs[i][0], 31, UiKit.DIM); tell(x + 20, 279.0 - rows.size() * cz * 0.6, rows, cz, cz * 1.2, col, true)
	# the three teams
	var tw := (W - 64.0 - 2 * 16.0) / 3.0; var k := 0; var jz := fit(f.jobs.filter(func(j): return j.state != "queued").map(func(j): return [f.JOBS[j.kind][0], tw - 36.0]), 34)
	for id in f.TEAMS:
		var x := 32.0 + k * (tw + 16.0); k += 1; var js: Array = f.jobs.filter(func(j): return j.team == id and j.state != "queued"); var j: Dictionary = js[0] if not js.is_empty() else {}; var ask: bool = not j.is_empty() and j.state == "asks"
		card(x, 342, tw, 168, (Color("4a370f") if UiKit.blink(1.2) else Color("2b2310")) if ask else CARD, UiKit.WARN if ask else EDGE, 2 if ask else 1)
		say(x + 20, 348, tw - 36, 52, f.TEAMS[id][0], 36, UiKit.TEXT, UiKit.LEFT, true)
		if j.is_empty(): say(x + 20, 396, tw - 36, 48, "Free", 36, UiKit.GOOD); say(x + 20, 446, tw - 36, 48, "at the station", 30, UiKit.FAINT); continue
		var job: Array = f.JOBS[j.kind]; say(x + 20, 396, tw - 36, 48, job[0], jz, UiKit.TEXT)
		if ask: say(x + 20, 444, tw - 36, 56, "Let them on " + str(j.pair), 34, UiKit.WARN, UiKit.LEFT, true); var jid: int = j.id; touch(x, 342, tw, 168, func(): Game.field.permit(jid))
		else:
			var part: float = clampf(float(j.done) / float(job[2]), 0.0, 1.0) if j.state == "working" else 0.0
			say(x + 20, 440, tw - 36, 40, {"driving": "on the way", "working": "at work, " + str(j.pair) if j.pair != "" else "at work", "leaving": "leaving the runway"}.get(j.state, j.state), 30, UiKit.DIM)
			UiKit.box(self, r_(x + 20, 488, tw - 40, 9), Color("1b2d3a"), int(4 * u)); if part > 0.01: UiKit.box(self, r_(x + 20, 488, (tw - 40) * part, 9), UiKit.ACCENT, int(4 * u))
	# the last line: trucks, low visibility, wind shear
	var n := f.trucks_ready(); var going := fire_out(); var bits := [[going if going != "" else "%s ready" % ("1 fire engine" if n == 1 else "%d fire engines" % n if n > 0 else "No fire engine"), UiKit.TEXT if n == 3 and going == "" else UiKit.WARN if n > 0 else UiKit.ALERT], ["Low visibility rules on" if f.low_vis else "Normal rules", UiKit.WARN if f.low_vis else UiKit.TEXT], ["%s power line" % str(f.grid).capitalize() if f.has_power() else "No power", UiKit.TEXT if f.has_power() else UiKit.ALERT]]
	var bz := fit(bits.map(func(q): return [q[0], tw - 40.0]), 34)
	for i in 3: dot(48 + i * (tw + 16.0), 572, 8, bits[i][1]); say(68 + i * (tw + 16.0), 546, tw - 40, 52, bits[i][0], bz, bits[i][1])

## The same words as on the crash alarm screen when the engines are on the road.
static func fire_out() -> String:
	for q in [["respond", "Fire trucks rolling"], ["standby", "Trucks in position"], ["return", "Trucks going home"]]:
		if Sim.vehicles.any(func(v): return v is Dictionary and v.get("kind", "") == "fire" and v.get("state", "") == q[0]): return q[1]
	return ""

# ================================================================== the tower's own machines
## What the machines of the tower want to tell, most important first: [{text, level}]. The alarms, with names instead of "a computer", and what somebody
## has switched off by hand: no alarm rings for that, but not everything works either.
static func machine_troubles(b: Building) -> Array:
	var out := []; var low := b.ups_minutes() < 8.0; var add := func(rank: int, text: String, level: String): out.append({"rank": rank * 100 + out.size(), "text": text, "level": level})
	if b.on_battery(): add.call(0 if low else 1, "On batteries: %s left" % Power.minutes(b), "warning" if low else "caution")
	for id in b.alarms:
		var a: Dictionary = b.alarms[id]; var text: String = a.text
		match str(id):
			"battery", "battery_low", "server": continue
			"breaker": var t: Array = b.breakers.keys().filter(func(c): return b.breakers[c] == "tripped"); text = "Breaker tripped: %s" % str(Building.CIRCUITS[t[0]][0]).to_lower() if t.size() == 1 else "%d breakers tripped" % t.size()
		add.call({"warning": 1, "caution": 2}.get(a.level, 4), text, a.level)
	for id in Building.SERVERS:
		var st: int = b.servers[id].state; if st == Building.Srv.RUN: continue
		var alone: bool = b.server_for(Building.job_of(id)) == "" and st != Building.Srv.UPDATE       # nobody does its work now
		add.call(1 if alone else 2 if st in [Building.Srv.FAULT, Building.Srv.HOT] else 3, "%s %s" % [Building.SERVERS[id][0], ["is off", "is starting", "", "has stopped", "is too hot", "installs software"][st]], "warning" if alone else "info" if st in [Building.Srv.BOOT, Building.Srv.UPDATE] else "caution")
	for p in Airport.POSITIONS: if not b.radio(p).ok and not b.alarms.has("radio"): add.call(1, "%s has no radio: %s" % [Airport.POSITION_NAMES[p], str(b.radio(p).why).to_lower()], "warning")
	if b.live("cooling") and b.knobs.get("cooling_on", true) == false or b.faults.has("cooling"): add.call(2, "The cooling has stopped", "caution")
	if b.mains and not b.main_breaker: add.call(1, "The main breaker is off", "warning")
	if b.mains and (b.gen_mode == "OFF" or b.transfer != "AUTO"): add.call(3, "The backup power is not on AUTO", "caution")
	if not b.ups_on: add.call(2, "The batteries are switched off", "caution")
	var out_: Array = b.breakers.keys().filter(func(c): return b.breakers[c] == "off"); if not out_.is_empty(): add.call(4, "%s switched off" % (str(Building.CIRCUITS[out_[0]][0]) if out_.size() == 1 else "%d circuits are" % out_.size()), "info")
	if out.any(func(q): return q.level != "info"): out = out.filter(func(q): return q.level != "info")      # good news does not count next to a problem
	out.sort_custom(func(p, q): return p.rank < q.rank)
	return out

func _draw_systems() -> void:
	var b: Building = Game.building
	if b == null: head("Tower systems"); say(0, 280, W, 80, "No news from the machines", 42, UiKit.FAINT, UiKit.CENTER); return
	head("Tower systems"); _answer(machine_troubles(b), "Everything works")
	if b.alarms.values().any(func(a): return not a.ack): touch(0, 94, W, 80, func(): Game.building.acknowledge())
	# ---- where the electricity comes from: every source is a row, a lit wire runs from the one that carries the tower down to it
	var pw := W * 0.56; card(32, 188, pw, 410); var src: Array = _sources(b); var rh := 410.0 / maxi(src.size(), 4); var bus := 58.0
	line(bus, 188 + rh * 0.5, bus, 188 + rh * (src.size() - 0.5), Color("22384a"), 5.0)
	for i in src.size():
		var s: Dictionary = src[i]; var y := 188 + rh * (i + 0.5); var col: Color = UiKit.GOOD if s.on else (UiKit.ALERT if s.bad else UiKit.FAINT)
		if s.on:
			draw_circle(p_(bus, y), 19 * u, Color(UiKit.GOOD, 0.18 + 0.10 * sin(_clock * 3.0)), true, -1.0, true)
		draw_circle(p_(bus, y), 11 * u, col if s.on or s.bad else CARD, true, -1.0, true); draw_arc(p_(bus, y), 11 * u, 0, TAU, 32, col, 3 * u, true)
		say(92, y - 30, pw * 0.44, 60, s.name, 36, UiKit.TEXT if s.on else UiKit.DIM, UiKit.LEFT, s.on)
		say(32 + pw * 0.46, y - 30, pw * 0.54 - 24, 60, s.text, 34, UiKit.TEXT if s.on else (UiKit.ALERT if s.bad else UiKit.DIM), UiKit.RIGHT)
		if s.has("part"):
			UiKit.box(self, r_(92, y + 25, pw - 86, 7), Color("1b2d3a"), int(3 * u)); if s.part > 0.01: UiKit.box(self, r_(92, y + 25, (pw - 86) * s.part, 7), UiKit.GOOD if s.part > 0.35 else (UiKit.WARN if s.part > 0.15 else UiKit.ALERT), int(3 * u))
	# ---- four answers on the right
	var ok := 0; for s in b.servers: if b.running(s): ok += 1
	var tot: int = b.servers.size(); var load: float = b.load_kw.ESS if b.on_gen else (b.load_kw.MAIN if b.board.MAIN else b.load_kw.UPS); var lim: float = (b.MAINS_LIMIT if not b.on_gen else (b.GEN2_LIMIT if b.source() == "gen2" else b.GEN_LIMIT)) + b.solar_kw
	var radios := 0; for p in Airport.POSITIONS: if b.radio(p).ok: radios += 1
	var cs := [["Computers", "%d/%d" % [ok, tot], 0 if ok == tot else (1 if ok >= tot - 2 else 2)], ["Load", "%d kW" % roundi(load), 0 if load < lim * 0.94 else (1 if load < lim else 2)], ["Radios", "%d/4" % radios, 0 if radios == 4 else 2], ["Room", "%d°" % roundi(b.rack_temp), 0 if b.rack_temp < 30.0 else (1 if b.rack_temp < 36.0 else 2)]]
	var x0 := 32 + pw + 16; var cw := (W - 32 - x0 - 16) * 0.5; var cz := fit(cs.map(func(q): return [q[1], cw - 34.0]), 60, true)
	for i in 4:
		var x := x0 + (i % 2) * (cw + 16); var y := 188.0 + (i / 2) * 213.0; var col: Color = [UiKit.TEXT, UiKit.WARN, UiKit.ALERT][cs[i][2]]
		card(x, y, cw, 197, CARD, col if cs[i][2] > 0 else EDGE, 2 if cs[i][2] > 0 else 1); say(x + 18, y + 16, cw - 26, 48, cs[i][0], 31, UiKit.DIM); say(x + 18, y + 76, cw - 28, 90, cs[i][1], cz, col, UiKit.LEFT, true)

## [{name, text, on (carries the tower now), bad, part 0..1 (tank or battery)}]. Reads only what this building has.
static func _sources(b: Building) -> Array:
	var out := []; var src: String = b.source() if b.has_method("source") else ("gen" if b.on_gen else ("mains" if b.mains else ""))
	out.append({"name": "Outside line", "on": src == "mains" and b.board.MAIN, "bad": not b.mains, "text": "No power" if not b.mains else "%d volts" % roundi(b.mains_volts)})
	for g in [["Generator" if not "gen2" in b else "Generator 1", "gen", "gen_mode", "fuel", "TANK_L"], ["Generator 2", "gen2", "gen2_mode", "fuel2", "TANK2_L"]]:
		if not g[1] in b: continue
		var st: int = b.get(g[1]); var part := clampf(float(b.get(g[3])) / float(b.get(g[4]) if g[4] in b else (180.0 if g[1] == "gen" else 120.0)), 0.0, 1.0)
		out.append({"name": g[0], "on": src == g[1] and b.board.ESS, "bad": st == Building.Gen.FAILED, "part": part, "text": ["Ready" if b.get(g[2]) != "OFF" else "Starts by hand" if g[1] == "gen2" else "Switched off", "Starting", "Warming up", "Running", "Cooling", "Did not start"][st]})
	var m: float = b.ups_minutes(); var full: float = b.ups_share() if b.has_method("ups_share") else b.ups_kwh / b.UPS_KWH
	out.append({"name": "Batteries", "on": b.on_battery(), "bad": not b.ups_on, "part": clampf(full, 0.0, 1.0), "text": Power.minutes(b) if b.ups_on else "Switched off"})
	if "solar_kw" in b: out.append({"name": "Solar roof", "on": b.solar_kw > 0.5, "bad": false, "text": "%.1f kW" % b.solar_kw if b.solar_kw > 0.05 else "No sun"})
	return out

# ================================================================== cameras
func _step(d: int) -> void: var n: Array = TowerCameras.NAMES; cam = n[posmod(n.find(cam) + d, n.size())]
func _use(c: String) -> void: cam = c; grid = false; _touched = _clock; _turned = 0.0

func _draw_cctv() -> void:
	var names: Array = TowerCameras.NAMES
	if not grid:
		_picture(Rect2(0, 0, W, H), cam, true)
		touch(0, 0, W / 3.0, H, func(): _step(-1); _use(cam)); touch(W * 2 / 3.0, 0, W / 3.0, H, func(): _step(1); _use(cam)); touch(W / 3.0, 0, W / 3.0, H, func(): grid = true; _touched = _clock)
		for s in [-1.0, 1.0]:
			var x: float = W * 0.5 + s * (W * 0.5 - 42); draw_circle(p_(x, H * 0.5), 29 * u, Color(0, 0, 0, 0.38), true, -1.0, true); UiKit.tri(self, p_(x + s * 3, H * 0.5), 14 * u, 90 * s, Color(1, 1, 1, 0.8))
		return
	var i0 := names.find(cam)
	for i in 4:
		var n: String = names[(i0 + i) % names.size()]; var r := Rect2((i % 2) * W * 0.5, (i / 2) * H * 0.5, W * 0.5, H * 0.5); _picture(r.grow(-3), n, false); touch(r.position.x, r.position.y, r.size.x, r.size.y, func(): _use(n))

func _picture(r: Rect2, n: String, big: bool) -> void:
	var q := r_(r.position.x, r.position.y, r.size.x, r.size.y); var tex: Texture2D = null; var ok := TowerCameras.signal_ok()
	if TowerCameras.it != null and ok: tex = TowerCameras.it.view(n)
	if tex != null and TowerCameras.it.ready_to_show(n):
		var a := q.size.x / q.size.y; var ts := Vector2(TowerCameras.RES); var part := Rect2(Vector2.ZERO, ts)       # fill the rectangle, cut what is too much
		if ts.x / ts.y > a: part = Rect2((ts.x - ts.y * a) * 0.5, 0, ts.y * a, ts.y)
		else: part = Rect2(0, (ts.y - ts.x / a) * 0.5, ts.x, ts.x / a)
		draw_texture_rect_region(tex, q, part)
	else:
		draw_rect(q, Color("0a0f13")); var rng := RandomNumberGenerator.new(); rng.seed = int(_clock * 10.0) + hash(n)
		if not ok or TowerCameras.it == null:
			for i in 46: var y := q.position.y + rng.randf() * q.size.y; draw_rect(Rect2(q.position.x, y, q.size.x, rng.randf_range(1.0, 5.0) * u), Color(1, 1, 1, rng.randf_range(0.01, 0.07)))
		var m := "NO SIGNAL" if not ok or TowerCameras.it == null else "Connecting"; var c := r.get_center(); var w := wide(m, 40 if big else 30, true) + 56
		UiKit.box(self, r_(c.x - w * 0.5, c.y - 34, w, 68), Color(0, 0, 0, 0.75), int(6 * u), UiKit.LINE2, 1); say(c.x - w * 0.5, c.y - 34, w, 68, m, 40 if big else 30, UiKit.TEXT, UiKit.CENTER, true)
	# the caption a recorder burns into the picture
	var sz := 36.0 if big else 27.0; var h := 58.0 if big else 42.0; var t := TowerCameras.title(n); var w := wide(t, sz, true) + 40
	draw_rect(r_(r.position.x, r.position.y, w, h), Color(0, 0, 0, 0.55)); say(r.position.x + 20, r.position.y, w, h, t, sz, Color.WHITE, UiKit.LEFT, true)
	var clock := "%s:%02d" % [UiKit.clock(), int(fposmod(Sim.hour * 3600.0, 60.0))]; var cw := wide(clock, sz) + (74 if big else 56)
	draw_rect(r_(r.end.x - cw, r.position.y, cw, h), Color(0, 0, 0, 0.55)); say(r.end.x - cw, r.position.y, cw - 18, h, clock, sz, Color.WHITE, UiKit.RIGHT)
	var rec: bool = ok and (Game.building == null or Game.building.recording())
	if rec: dot(r.end.x - cw + (26 if big else 20), r.position.y + h * 0.5, 9 if big else 7, UiKit.ALERT if UiKit.blink(0.8) else Color(UiKit.ALERT, 0.25))

# ================================================================== logbook
## [{hour, text, col}], newest first, from the tower, the airfield and the safety computer.
static func lines(n: int) -> Array:
	var out := []
	if Game.building != null:
		var now: float = Game.building.get("_time") if "_time" in Game.building else 0.0
		for j in Game.building.journal.slice(-n): out.append({"hour": Sim.clock_at(Sim.time - (now - j.t)), "text": j.text, "col": UiKit.ACCENT, "who": "Tower"})
	if Game.field != null:
		for j in Game.field.journal.slice(-n): out.append({"hour": j.hour, "text": j.text, "col": UiKit.GOOD, "who": "Airfield"})
	if BossBoard.on(): out.append_array(BossBoard.journal(n))
	for a in _alerts.slice(-n): out.append({"hour": a.hour, "text": a.text, "col": UiKit.ALERT if a.level == "alert" else UiKit.WARN, "who": "Safety"})
	out.sort_custom(func(a, b): return fposmod(Sim.hour - a.hour + 0.01, 24.0) < fposmod(Sim.hour - b.hour + 0.01, 24.0))      # by age, also across midnight
	return out.slice(0, n)

func _draw_journal() -> void:
	head("Logbook"); var y := 92.0; var pins := []; var kx := 32.0 + wide("Logbook", 36, true) + 46.0
	for k in [["Tower", UiKit.ACCENT], ["Airfield", UiKit.GOOD], ["Safety", UiKit.WARN]]: draw_rect(r_(kx, 24, 6, 35), k[1]); say(kx + 16, 2, 200, 80, k[0], 28, UiKit.DIM); kx += 50.0 + wide(k[0], 28)
	for o in [Game.building, Game.field]:
		if o != null: for id in o.alarms: if o.alarms[id].level != "info" and not o.alarms[id].ack and not pins.any(func(q): return q[1].text == o.alarms[id].text): pins.append([o, o.alarms[id]])
	pins.sort_custom(func(a, b): return a[1].level == "warning" and b[1].level != "warning")
	for i in mini(3, pins.size()):
		var a: Dictionary = pins[i][1]; var o: Object = pins[i][0]; var bad: bool = a.level == "warning"; var c := UiKit.ALERT if bad else UiKit.WARN; var rows := cut(a.text, W - 232, 34, true); var h := 28.0 + rows.size() * 38.0
		card(24, y, W - 48, h, Color("4d1611") if bad else Color("33290f"), c, 2); tell(44, y + 14, rows, 34, 38, UiKit.TEXT, true)
		var x := W - 172.0; var by := y + h * 0.5 - 25.0; UiKit.box(self, r_(x, by, 138, 50), c, int(7 * u)); say(x, by, 138, 50, "Seen", 32, Color("14100a"), UiKit.CENTER, true); touch(x - 12, y, 160, h, func(): o.acknowledge())
		y += h + 8.0
	if pins.size() > 3: say(44, y - 4, W - 88, 40, "1 more alarm" if pins.size() == 4 else "%d more alarms" % (pins.size() - 3), 30, UiKit.WARN); y += 42.0
	var ls := lines(12)
	if ls.is_empty() and pins.is_empty(): say(0, 280, W, 80, "Nothing has happened yet", 42, UiKit.FAINT, UiKit.CENTER)
	for i in ls.size(): # a long line takes a second row: no word is cut and every line has the same letters
		var l: Dictionary = ls[i]; var rows := cut(l.text, W - 210, 32); var h := 20.0 + rows.size() * 36.0
		if y + h > H - 8.0: break
		if i > 0: line(56, y, W - 32, y, Color("12212d"), 1.0)
		draw_rect(r_(32, y + 11, 6, h - 22), l.col); say(56, y + 10, 110, 36, UiKit.clock(l.hour), 32, UiKit.DIM); tell(178, y + 10, rows, 32, 36, UiKit.TEXT if i < 3 else UiKit.mix(UiKit.TEXT, UiKit.DIM, 0.5)); y += h

# ================================================================== the big picture: the whole area seen from high up in the south, flights at their height
const EYE := Vector3(0, -112, 82)          ## nm east, north, up
const PITCH := 0.6405                      ## rad down
const LENS := 1960.0
const TALL := 3.1                          ## heights are drawn this many times too high
const SIDE_W := 540.0

## A place (nm east, nm north, ft) on the screen, in real pixels.
func see(x: float, y: float, ft := 0.0) -> Vector2:
	var d := Vector3(x, y, ft / 6076.0 * TALL) - EYE; var depth := d.y * cos(PITCH) - d.z * sin(PITCH); var up := d.y * sin(PITCH) + d.z * cos(PITCH)
	return Vector2((W - SIDE_W) * 0.5 + d.x / depth * LENS, H * 0.5 + 6.0 - up / depth * LENS) * u

func _path(pts: Array, closed := false) -> PackedVector2Array:
	var o := PackedVector2Array(); for p in pts: o.append(see(p.x, p.y))
	if closed: o.append(o[0])
	return o

func _draw_land() -> void:
	var c := _still; var full := Rect2(Vector2.ZERO, size)
	c.draw_rect(full, Color("051019"))
	# land: everything west of the shore
	var shore := []; for k in [23, 0, 24]:
		var l: Array = Coast.LINES[k]; var part := []
		for i in range(0, l.size(), 2): part.append(Vector2(l[i], l[i + 1]))
		if k == 23: part.reverse()
		shore.append_array(part if k != 0 else part.slice(1, -1))
	var land := shore + [Vector2(-140, -62), Vector2(-140, 62)]
	var poly := _path(land); var cols := PackedColorArray()
	for q in poly: cols.append(Color("0f2129").lerp(Color("0a171f"), clampf(1.0 - q.y / size.y, 0.0, 1.0)))
	c.draw_polygon(poly, cols)
	for w in [[Color("2f8fa8", 0.10), 22.0], [Color("2f8fa8", 0.16), 10.0], [Color("57b3c9", 0.85), 2.4]]: c.draw_polyline(_path(shore), w[0], w[1] * u, true)
	for k in range(1, 23):
		var l: Array = Coast.LINES[k]; var q := PackedVector2Array(); for i in range(0, l.size(), 2): q.append(see(l[i], l[i + 1]))
		c.draw_polyline(q, Color("3b8297", 0.7), 1.6 * u, true)
	# a quiet grid every 10 miles gives the depth, rings the distance
	for i in range(-12, 13):
		c.draw_line(see(i * 10.0, -48), see(i * 10.0, 62), Color("17303d", 0.55), 1.0 * u, true)
		if absi(i) <= 6: c.draw_line(see(-140, i * 10.0), see(140, i * 10.0), Color("17303d", 0.55), 1.0 * u, true)
	for r in [10, 20, 30, 40]:
		var q := PackedVector2Array(); for i in 129: var a := TAU * i / 128.0; q.append(see(sin(a) * r, cos(a) * r))
		c.draw_polyline(q, Color("4f9e84", 0.55) if r == 40 else Color("2c4f60", 0.9), (2.4 if r == 40 else 1.4) * u, true)
		var p := see(r * 0.71, -r * 0.71); UiKit.label(c, Rect2(p + Vector2(4, 2) * u, Vector2(60, 26) * u), str(r), int(21 * u), Color("5d8296"))
	# where the crews come in and go out
	for f in Airport.FIXES:
		var a: Vector2 = Airport.FIXES[f]; var arr: bool = Airport.ARR_FIXES.has(f); var dep: bool = Airport.DEP_FIXES.has(f)
		if not arr and not dep: continue
		var col := UiKit.ARR if arr else UiKit.DEP
		var p := see(a.x, a.y); var to: Vector2 = Airport.FIXES[Airport.ARR_FIXES[f].via] if arr else a.normalized() * 4.0; var q := see(to.x, to.y)
		var name_ := Rect2(p + Vector2(-40, -10) * u, Vector2(80, 48) * u); var from := p; for i in 40: if name_.has_point(from): from = from.move_toward(q, 2.0 * u)      # the line begins beside the name, not under it
		if arr: c.draw_line(from, q, Color(col, 0.22), 2.0 * u, true)
		else: c.draw_dashed_line(q, from, Color(col, 0.22), 2.0 * u, 10.0 * u)
		UiKit.tri(c, p, 8.0 * u, 0, Color(col, 0.75)); UiKit.label(c, Rect2(p + Vector2(-60, 10) * u, Vector2(120, 28) * u), f, int(21 * u), Color(col, 0.65), UiKit.CENTER, false, true)
	# runways with the last miles in front of the ends in use
	for e in Sim.rwy_config.arr:
		var r: Dictionary = Airport.RWY[e]; var o := Vector2(r.thr.x, -r.thr.z) / Units.M_PER_NM; var s := 1.0 if r.hdg > 180.0 else -1.0
		for i in 15: c.draw_line(see(o.x + s * (i + 0.12), o.y), see(o.x + s * (i + 0.88), o.y), Color(UiKit.ARR, 0.55 - i * 0.025), 2.0 * u, true)
	for k in Airport.PAIRS: var q: Dictionary = Airport.PAIRS[k]; c.draw_line(see(q.x0 / 1852.0, -q.z / 1852.0), see(q.x1 / 1852.0, -q.z / 1852.0), Color("eef6f2"), 3.6 * u, true)
	# the edges fade into the wall
	var x1 := (W - SIDE_W) * u; c.draw_polygon(PackedVector2Array([Vector2(x1 - 120 * u, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x1 - 120 * u, size.y)]), PackedColorArray([Color(0.02, 0.05, 0.08, 0), Color(0.02, 0.05, 0.08, 1), Color(0.02, 0.05, 0.08, 1), Color(0.02, 0.05, 0.08, 0)]))
	c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, 90 * u), Vector2(0, 90 * u)]), PackedColorArray([Color(0.02, 0.05, 0.08, 0.9), Color(0.02, 0.05, 0.08, 0.9), Color(0.02, 0.05, 0.08, 0), Color(0.02, 0.05, 0.08, 0)]))
	c.draw_rect(Rect2(x1, 0, SIDE_W * u, size.y), Color("060e15"))

## The words printed on the map (fixes and the miles of the rings): the plates of the flights go round them. [[Rect2 in real pixels, weight]]
var _printed := []
func _printed_words() -> Array:
	if _printed.is_empty():
		for r in [10, 20, 30, 40]: _printed.append([Rect2(see(r * 0.71, -r * 0.71) + Vector2(-2, 0) * u, Vector2(42, 32) * u), 45.0])
		for f in Airport.FIXES: if Airport.ARR_FIXES.has(f) or Airport.DEP_FIXES.has(f): _printed.append([Rect2(see(Airport.FIXES[f].x, Airport.FIXES[f].y) + Vector2(-40, -10) * u, Vector2(80, 48) * u), 45.0])
	return _printed

func _sample_trails() -> void:
	if Sim.time < _trail_t + 4.0 and Sim.time >= _trail_t: return
	if Sim.time < _trail_t: _trail.clear()
	_trail_t = Sim.time; var alive := {}
	for ac in Sim.aircraft:
		if ac.on_ground: continue
		alive[ac.id] = true; var q: PackedVector3Array = _trail.get(ac.id, PackedVector3Array()); q.append(Vector3(ac.pos.x / 1852.0, -ac.pos.z / 1852.0, ac.alt()))
		if q.size() > 45: q.remove_at(0)
		_trail[ac.id] = q
	for id in _trail.keys(): if not alive.has(id): _trail.erase(id)

func _draw_air() -> void:
	var fly := Sim.aircraft.filter(func(a): return not a.on_ground); var x1 := (W - SIDE_W) * u; var items := []; var alive := {}
	# a storm stands on the map as a red cloud
	var st: Variant = Sim.wx.get_meta("storm", {})
	if st is Dictionary and st.has("pos"):
		var o := Vector2(st.pos.x, -st.pos.z) / 1852.0; var rr: float = st.get("radius_nm", 4.0); var k: float = clampf(st.get("strength", 0.5), 0.0, 1.0)
		for i in 4:
			var q := PackedVector2Array(); for j in 40: var a := TAU * j / 40.0; var w := rr * (1.0 - i * 0.22) * (1.0 + 0.10 * sin(a * 3.0 + i) + 0.06 * sin(a * 7.0 + _clock * 0.2)); q.append(see(o.x + sin(a) * w, o.y + cos(a) * w, i * 7000.0))
			draw_colored_polygon(q, Color([Color("2d8f5a"), Color("b8a531"), Color("d06a25"), Color("d13a4a")][i], 0.26 * k))
	fly.sort_custom(func(a, b): return a.pos.z < b.pos.z)      # far ones first
	for ac in fly:
		var x: float = ac.pos.x / 1852.0; var y: float = -ac.pos.z / 1852.0; var p := see(x, y, ac.alt()); var g := see(x, y); var bad: bool = ac.emergency != "" or ac.phase == P.GO_AROUND; var sel: bool = ac == Game.selected; var col := UiKit.ALERT if ac.emergency != "" else UiKit.ac_color(ac)
		if p.x > x1 - 10.0 * u or p.x < 0.0 or p.y < -40.0 or p.y > size.y + 60.0: continue
		var tr: PackedVector3Array = _trail.get(ac.id, PackedVector3Array())
		if tr.size() > 1:
			var q := PackedVector2Array(); var cl := PackedColorArray(); var n := tr.size()
			for i in n: q.append(see(tr[i].x, tr[i].y, tr[i].z)); cl.append(Color(col, 0.75 * float(i) / n))
			q.append(p); cl.append(Color(col, 0.75)); draw_polyline_colors(q, cl, (4.0 if sel else 3.0) * u, true)
		draw_line(g, p, Color(col, 0.35), 1.6 * u, true); draw_circle(g, 3.6 * u, Color(col, 0.5), true, -1.0, true)
		draw_circle(p, 20.0 * u, Color(col, 0.13), true, -1.0, true)
		if sel or (bad and UiKit.blink(1.2)): draw_arc(p, 23.0 * u, 0, TAU, 40, UiKit.ACCENT if not bad else UiKit.ALERT, 3.0 * u, true)
		var ah := deg_to_rad(ac.track); var q2 := see(x + sin(ah) * 1.4, y + cos(ah) * 1.4, ac.alt()) - p; UiKit.tri(self, p, 11.0 * u, rad_to_deg(atan2(q2.x, -q2.y)), Color.WHITE if sel else col)
		alive[ac.id] = true; items.append({"key": ac.id, "p": p, "ac": ac, "size": Vector2(maxf(UiKit.width(ac.callsign, int(27 * u), true), 96.0 * u) + 14.0 * u, 56.0 * u), "prio": 3.0 if sel or bad else (2.0 if ac.phase == P.FINAL else 1.0), "pref": 0 if y > 0.0 else 1})
		hits.append([Rect2(p - Vector2(30, 30) * u, Vector2(60, 60) * u), func(): Game.select(ac)])
	_tags.forget(alive); var by := {}; for i in items: by[i.key] = i.ac
	var rects := _tags.place(items, Rect2(8 * u, 84 * u, x1 - 16 * u, size.y - 92 * u), [18.0 * u, 44.0 * u, 80.0 * u, 120.0 * u], 0.12, 24.0 * u, _printed_words())
	for id in rects:
		var ac: Aircraft = by[id]; var r: Rect2 = rects[id]; var p := see(ac.pos.x / 1852.0, -ac.pos.z / 1852.0, ac.alt()); var e := Tags.attach(p, r); var d := e - p; var col := UiKit.ALERT if ac.emergency != "" else UiKit.ac_color(ac)
		if d.length() > 22.0 * u: draw_line(p + d.normalized() * 20.0 * u, e, Color(col, 0.4), 1.4 * u, true)
		UiKit.box(self, r, Color(0.024, 0.055, 0.083, 0.62), int(5 * u))
		UiKit.label(self, Rect2(r.position + Vector2(7, 1) * u, Vector2(r.size.x - 10 * u, 29 * u)), ac.callsign, int(27 * u), Color.WHITE if ac == Game.selected else col, UiKit.LEFT, true)
		var arrow := " ↓" if ac.vs < -300.0 else (" ↑" if ac.vs > 300.0 else ""); var alt := PanelCommon.alt_text(ac.alt())
		UiKit.label(self, Rect2(r.position + Vector2(7, 29) * u, Vector2(r.size.x - 10 * u, 25 * u)), alt + arrow, int(23 * u), Color("a9bcc6"))
	# title
	say(32, 8, 700, 66, "Halden Bay airspace", 38, UiKit.TEXT, UiKit.LEFT, true)
	var tx := 32.0 + wide("Halden Bay airspace", 38, true) + 40
	for q in [["arriving", UiKit.ARR], ["departing", UiKit.DEP]]: dot(tx + 8, 42, 8, q[1]); say(tx + 28, 8, 200, 66, q[0], 27, UiKit.DIM); tx += 60.0 + wide(q[0], 27)
	_air_side(W - SIDE_W + 14.0, fly)

func _air_side(x: float, fly: Array) -> void:
	var w := SIDE_W - 46.0; say(x, 4, w, 78, UiKit.clock(), 58, UiKit.TEXT, UiKit.RIGHT, true); say(x, 10, 200, 66, Sim.wx.wind_text(), 28, UiKit.DIM)
	var ground := Sim.aircraft.filter(func(a): return a.on_ground and a.phase not in [P.PARKED, P.ARRIVED]).size(); var cs := [["in the air", fly.size()], ["moving", ground], ["landed", Sim.landed], ["departed", Sim.departed]]; var cw := (w - 3 * 12.0) / 4.0
	for i in 4: card(x + i * (cw + 12), 90, cw, 118); say(x + i * (cw + 12), 94, cw, 68, str(cs[i][1]), 50, UiKit.TEXT, UiKit.CENTER, true); say(x + i * (cw + 12) + 6, 160, cw - 12, 38, cs[i][0], 24, UiKit.DIM, UiKit.CENTER)
	var ev := []
	for ac in Sim.aircraft:
		var t := Flow.landing_eta(ac); if t >= 0.0: ev.append([t, ac, "lands " + Flow.arr_end(ac)]); continue
		if ac.phase in [P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP, P.TAKEOFF_ROLL]: ev.append([Flow.takeoff_eta(ac), ac, "leaves " + Flow.dep_end(ac)])
	ev.sort_custom(func(a, b): return a[0] < b[0])
	say(x, 218, w, 48, "Next", 30, UiKit.DIM, UiKit.LEFT, true)
	if ev.is_empty(): say(x, 268, w, 60, "All quiet", 36, UiKit.FAINT)
	for i in mini(7, ev.size()):
		var ac: Aircraft = ev[i][1]; var y := 266.0 + i * 63.0; var bad := ac.emergency != ""
		card(x, y, w, 57, Color("6e1711") if bad else (Color("163544") if ac == Game.selected else CARD), UiKit.ALERT if bad else EDGE); draw_rect(r_(x, y + 9, 5, 39), UiKit.ac_color(ac))
		var shut: bool = Sim.closed_runways.has(Airport.RWY[ev[i][2].get_slice(" ", 1)].pair)
		say(x + 20, y, 96, 57, UiKit.mmss(ev[i][0]) if ev[i][0] >= 5.0 else "now", 32, UiKit.TEXT); say(x + 132, y, 162, 57, ac.callsign, 32, UiKit.TEXT, UiKit.LEFT, true); say(x + 290, y, w - 306, 57, ev[i][2] if not shut else ev[i][2].get_slice(" ", 1) + " closed", 30, UiKit.ac_color(ac) if not shut or bad else UiKit.ALERT, UiKit.RIGHT)
		touch(x, y, w, 57, func(): Game.select(ac))
