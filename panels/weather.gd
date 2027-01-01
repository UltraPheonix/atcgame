extends Control
## Tower weather display: wind rose with gust history, runway components, altimeter, visibility, RVR, ceiling, temperature, trend and METAR.

const HIST_STEP := 5.0          ## seconds between samples
const HIST_MAX := 240           ## 20 minutes
var hist: Array = []            ## [dir, kt (as felt, gusts included)] newest last
var _next := -1.0
var _t := 0.0
var _needle := -1.0
var _slow := 0.0
var _shear := ""
var _l := {}                    ## the layers of the page (UiKit.Layer): ten times a second only the arrow is drawn again, and the others when their words change
const C := Vector2(218, 276)    ## middle of the wind rose
const R := 168.0
var _screen: Node = null
static var _shared: Array = []  ## both weather screens draw the same record
static var _shared_next := -1.0
var _strip: AirportStrip        ## condition codes, wind of the right sensor, the worst warning (panels/airport_strip.gd)

func setup(_ctx: Dictionary) -> void: pass

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_PASS
	hist = _shared
	Bus.shift_started.connect(func(_c): _shared.clear(); _shared_next = -1.0)
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	for n: String in ["head", "face", "trail", "arrow", "hub", "mean", "runways", "tiles", "coming", "trend", "report"]: _l[n] = UiKit.Layer.on(self)
	_strip = AirportStrip.new(); _strip.position = Vector2(20, 522); _strip.size = Vector2(984, 50); add_child(_strip)

func _process(d: float) -> void:
	if Sim.time >= _shared_next or Sim.time < _shared_next - HIST_STEP * 2.0:
		_shared_next = Sim.time + HIST_STEP; _shared.append([Sim.wx.wind_dir, Sim.wx.wind_kt])
		while _shared.size() > HIST_MAX: _shared.pop_front()
	_t -= d; _slow -= d
	if _t > 0.0 or (_screen and not _screen.seen()): return
	_t = 0.1
	if _needle < 0.0: _needle = Sim.wx.wind_dir
	_needle = fposmod(_needle + Units.turn(_needle, Sim.wx.wind_dir) * 0.25, 360.0)
	var m := mean(); if _slow <= 0.0: _slow = 0.4; _words(m)
	_quick(m)      # after the words: they find out about wind shear, and the headline says it

## {dir, kt, gust} over the last two minutes: the same numbers as on the ATIS and the runway screen, or its own when there is no weather station.
func mean() -> Dictionary:
	var ws = Sim.get("weather"); if ws != null and "mean_dir" in ws and ws.mean_kt > 0.0: return {"dir": ws.mean_dir, "kt": ws.mean_kt, "gust": ws.mean_gust}
	var v := Vector2.ZERO; var top := 0.0; var lo := 999.0; var n := mini(hist.size(), int(120.0 / HIST_STEP)); var sum := 0.0
	for i in range(hist.size() - n, hist.size()):
		v += Vector2(0, -1).rotated(deg_to_rad(hist[i][0])) * maxf(hist[i][1], 0.1); top = maxf(top, hist[i][1]); lo = minf(lo, hist[i][1]); sum += hist[i][1]
	if n == 0: return {"dir": Sim.wx.wind_dir, "kt": Sim.wx.wind_kt, "gust": Sim.wx.gust_kt}
	var kt := sum / n
	return {"dir": fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0), "kt": kt, "gust": maxf(top, Sim.wx.gust_kt) if maxf(top, Sim.wx.gust_kt) > kt + 5.0 else 0.0}

## Why there is a wind shear alert, or "".
static func shear() -> String:
	for a in Sim.alerts.values():
		if (str(a.get("kind", "")) + str(a.get("text", ""))).to_upper().contains("SHEAR"): return str(a.get("text", "Wind shear alert"))
	var st: Variant = Sim.wx.get_meta("storm", {})
	if st is Dictionary and st.has("pos") and float(st.get("strength", 0.0)) > 0.35:
		for r in Sim.rwy_config.arr:
			for nm in [0.0, 1.5, 3.0]:
				if Units.dist_nm(Airport.final_point(r, nm), st.pos) < float(st.get("radius_nm", 4.0)): return "Wind shear on runway %s" % r if nm == 0.0 else "Wind shear on %d mile final, runway %s" % [int(ceilf(nm)), r]
	if Sim.wx.gust_kt - Sim.wx.wind_kt > 17.0 and Sim.wx.thunder: return "Gust front, wind shear possible"
	return ""

static func vis_text() -> String:
	var v := Sim.wx.vis_sm
	if v >= 2.75: return str(roundi(v))
	var q := maxi(1, roundi(v * 4.0)); var w := q / 4; var f: String = ["", "1/4", "1/2", "3/4"][q % 4]
	return (str(w) if w > 0 else "") + (" " if w > 0 and f != "" else "") + f

static func metar(m: Dictionary) -> String:
	var wx := Sim.wx; var z := int(fposmod(Sim.hour + _utc(), 24.0) * 60.0)
	var mm := 53 if z % 60 >= 53 else 53 - 60 # routine reports go out at 53 past
	var rz := posmod(z - (z % 60) + mm, 1440); var hhmm := "%02d%02d" % [rz / 60, rz % 60]
	var day := 15      # in endless play the date is real: the day in UTC at which this report went out
	if Sim.cfg.get("endless", false): day = Almanac.date(floori((Sim.now_h() + _utc() - fposmod(z - rz, 1440.0) / 60.0) / 24.0)).day
	var s := "KHDB %02d%sZ " % [day, hhmm]
	s += "00000KT" if m.kt < 2.5 else "%s%02d%sKT" % [Units.hdg3(snappedf(m.dir, 10.0)), roundi(m.kt), "G%02d" % roundi(m.gust) if m.gust > 0.0 else ""]
	s += " %sSM" % vis_text().replace(" ", " ")
	if wx.rvr_ft < 6000.0: s += " R%s/%04dFT" % [Startup.landing(), int(snappedf(wx.rvr_ft, 100.0))]
	if wx.precip != "none": s += " " + ("-" if wx.precip_rate < 0.35 else ("+" if wx.precip_rate > 0.75 else "")) + ("TS" if wx.thunder else "") + ("RA" if wx.precip == "rain" else "SN")
	elif wx.thunder: s += " TS"
	elif wx.vis_sm < 0.65: s += " FG"
	elif wx.vis_sm < 5.5: s += " BR"
	if wx.ceiling_ft > 50000.0 or wx.cover < 0.12: s += " CLR"
	else: s += " %s%03d%s" % ["OVC" if wx.cover > 0.87 else ("BKN" if wx.cover > 0.55 else ("SCT" if wx.cover > 0.3 else "FEW")), roundi(wx.ceiling_ft / 100.0), "CB" if wx.thunder else ""]
	s += " %s/%s A%04d" % [_t2(wx.temp_c), _t2(wx.dew_c), roundi(wx.altimeter * 100.0)]
	return s

static var _off := NAN
static func _utc() -> float: # the same offset from local time as the ATIS uses
	if is_nan(_off):
		_off = 0.0
		if ResourceLoader.exists("res://sim/atis.gd"): _off = float((load("res://sim/atis.gd") as GDScript).get_script_constant_map().get("UTC_OFFSET", 0.0))
	return _off

static func _t2(v: float) -> String: return ("M" if roundi(v) < 0 else "") + "%02d" % absi(roundi(v))

static func _tile(ci: CanvasItem, r: Rect2, cap: String, val: String, unit: String, col: Color, note: String) -> void:
	UiKit.box(ci, r, UiKit.RAISED, 6, UiKit.LINE, 1)
	UiKit.label(ci, Rect2(r.position + Vector2(14, 7), Vector2(r.size.x - 24, 24)), cap, 20, UiKit.DIM)
	UiKit.text(ci, r.position + Vector2(14, 70), val, 34, col, true)
	if unit != "": UiKit.text(ci, r.position + Vector2(20 + UiKit.width(val, 34, true), 70), unit, 20, UiKit.DIM)
	if note != "": UiKit.label(ci, Rect2(r.position + Vector2(14, 7), Vector2(r.size.x - 26, 24)), note, 20, col, UiKit.RIGHT)
static func _tiles(ci: CanvasItem, l: Array) -> void: for q: Array in l: _tile.callv([ci] + q)

## Only the black behind it. Whoever has it drawn again also gets every word looked at again
func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG); var m := mean(); _words(m); _quick(m)
## What moves from second to second: the arrow, the wind in the middle, what blinks
func _quick(m: Dictionary) -> void:
	var wx := Sim.wx; _l.arrow.put(_arrow, [_needle, m.gust > 0.0, m.dir] if wx.wind_kt >= 2.5 else [-1.0, false, 0.0])
	var calm := wx.wind_kt < 2.5; _l.hub.put(_hub, [calm, "Calm" if calm else str(roundi(wx.wind_kt)), Units.hdg3(wx.wind_dir) + "°"])
	var stale: bool = Sim.atis.get("stale", false); _l.head.put(_head, [size.x, UiKit.clock(), "Information %s" % str(Sim.atis.get("letter", "A")) + (", out of date" if stale else ""), stale, stale and UiKit.blink(1.0), _shear, _shear != "" and UiKit.blink(1.6)])
## Everything else
func _words(m: Dictionary) -> void:
	var wx := Sim.wx; _shear = shear(); _l.face.put(_face, [])
	# where the wind has been: ten minutes, fading
	var full := maxf(30.0, ceilf(maxf(m.gust, m.kt) / 10.0 + 0.5) * 10.0); var was := hist.slice(-120); _l.trail.put(_trail, [was, was.map(func(h: Array) -> bool: return h[1] > m.kt + 6.0), full])
	_l.mean.put(_mean, ["Two-minute mean " + ("calm" if m.kt < 2.5 else "%s at %d" % [Units.hdg3(snappedf(m.dir, 10.0)), roundi(m.kt)] + (", gusts %d" % roundi(m.gust) if m.gust > 0.0 else "")), m.gust > 0.0])
	_l.runways.put(_components, [Rect2(444, 74, 562, 232), _rows()])
	# tiles
	var w := 178.0; var y := 320.0; var x := 444.0
	var over := wx.cover >= 0.55 and wx.ceiling_ft < 30000.0      # a few or scattered clouds are no ceiling: the same rule as the ATIS
	var low := over and wx.ceiling_ft < 1000.0; var ceil_txt := "None" if not over else UiKitNum(snappedf(wx.ceiling_ft, 100.0))
	var tend: String = Sim.weather.tendency()[1] if Sim.get("weather") != null and Sim.weather.has_method("tendency") else "steady"
	var fr := "Good" if wx.wetness < 0.25 else ("Medium" if wx.wetness < 0.75 and wx.precip != "snow" else ("Wet" if wx.precip != "snow" else "Poor")); if wx.wetness >= 0.25 and wx.wetness < 0.75: fr = "Damp"
	if fr == "Good": fr = "Dry"
	var cap := "Runways"; var fc := UiKit.WARN if fr == "Poor" else UiKit.TEXT
	if Game.field != null and AirportField.SIDE.has(Startup.landing()): var cc := Game.field.told_codes(Startup.landing()); cap = "Grip on %s" % Startup.landing(); fr = AirportCommon.code_text(cc); fc = AirportCommon.CODE_COL[cc.min()] if cc.min() < 5 else UiKit.TEXT
	_l.tiles.put(_tiles, [[
		[Rect2(x, y, w, 90), "Altim." if tend != "steady" else "Altimeter", "%.2f" % wx.altimeter, "in", UiKit.TEXT, tend.replace("falling fast", "falls fast").replace("rising fast", "rises fast") if tend != "steady" else ""],
		[Rect2(x + 192, y, w, 90), "Visibility", vis_text() + ("+" if wx.vis_sm >= 9.5 else ""), "mi", UiKit.WARN if wx.vis_sm < 3.0 else UiKit.TEXT, ""],
		[Rect2(x + 384, y, w, 90), "Ceiling", ceil_txt, "ft" if ceil_txt != "None" else "", UiKit.WARN if low else UiKit.TEXT, ""],
		[Rect2(x, y + 102, w, 90), "Runway range", "6,000+" if wx.rvr_ft >= 6000.0 else UiKitNum(snappedf(wx.rvr_ft, 100.0)), "ft", UiKit.WARN if wx.rvr_ft < 6000.0 else UiKit.TEXT, ""],
		[Rect2(x + 192, y + 102, w, 90), "Temperature", "%d°" % roundi(wx.temp_c), "dew %d°" % roundi(wx.dew_c), UiKit.TEXT, ""],
		[Rect2(x + 384, y + 102, w, 90), cap, fr, "", fc, ""]]])
	var low_part := Rect2(20, 582, size.x - 40, 102) if _strip.visible else Rect2(20, 530, size.x - 40, 150); var coming := AirportCommon.forecast() if Sim.cfg.get("endless", false) else []
	if not coming.is_empty(): var fw := low_part.size.x * 0.53; _l.coming.put(_coming, [Rect2(low_part.end.x - fw, low_part.position.y, fw, low_part.size.y), _expected(coming, 2 if low_part.size.y < 130.0 else 3)]); low_part.size.x -= fw + 12.0
	else: _l.coming.put(_coming, [Rect2(), []])
	var d := 0.0 # tendency: last two minutes against the two before
	if hist.size() >= 48:
		for i in 24: d += (hist[hist.size() - 1 - i][1] - hist[hist.size() - 25 - i][1]) / 24.0
	_l.trend.put(_trend, [low_part, hist, "steady" if absf(d) < 2.0 else ("rising" if d > 0.0 else "falling")])
	_l.report.put(_report, [size.x, metar(m)])

static func UiKitNum(v: float) -> String: return "%d,%03d" % [int(v) / 1000, int(v) % 1000] if v >= 1000.0 else str(int(v))

static func _head(ci: CanvasItem, wide: float, clock: String, at: String, stale: bool, lit: bool, sh: String, sh_lit: bool) -> void:
	UiKit.text(ci, Vector2(20, 36), "Halden Bay", 24, UiKit.TEXT, true); UiKit.text(ci, Vector2(32 + UiKit.width("Halden Bay", 24, true), 36), clock, 24, UiKit.DIM); var aw := UiKit.width(at, 21, true) + 28.0
	UiKit.box(ci, Rect2(wide - aw - 18, 10, aw, 38), Color("4a370f") if lit else (Color("33290f") if stale else UiKit.RAISED), 5, UiKit.WARN if stale else UiKit.LINE, 1); UiKit.label(ci, Rect2(wide - aw - 18, 10, aw, 38), at, 21, UiKit.WARN if stale else UiKit.TEXT, UiKit.CENTER, true)
	if sh != "":
		var r := Rect2(300, 8, wide - aw - 18 - 316, 42); UiKit.box(ci, r, Color("b32a1e") if sh_lit else Color("611510"), 5, UiKit.ALERT, 2); UiKit.label(ci, r.grow_individual(-10, 0, -10, 0), sh, 22, Color.WHITE, UiKit.CENTER, true)
	ci.draw_line(Vector2(0, 58), Vector2(wide, 58), UiKit.LINE, 2.0)
static func _report(ci: CanvasItem, wide: float, words: String) -> void:
	var rl := Rect2(20, 694, wide - 40, 56); UiKit.box(ci, rl, Color("0b161f"), 5, UiKit.LINE, 1); UiKit.label(ci, rl.grow_individual(-14, 0, -14, 0), words, 23, Color("bfe3c8"), UiKit.LEFT, false, true)

static func _face(ci: CanvasItem) -> void:
	ci.draw_circle(C, R, Color("0b161f"), true, -1.0, true); ci.draw_arc(C, R, 0, TAU, 128, UiKit.LINE2, 2.0, true)
	for k in [0.33, 0.66]: ci.draw_arc(C, R * k, 0, TAU, 96, Color(UiKit.LINE, 0.7), 1.0, true)
	for i in range(0, 360, 10):
		var d := Vector2(0, -1).rotated(deg_to_rad(i)); var big := i % 30 == 0
		ci.draw_line(C + d * (R - (16.0 if big else 8.0)), C + d * (R - 2.0), UiKit.DIM if big else UiKit.FAINT, 2.0 if big else 1.2, true)
		if big: UiKit.label(ci, Rect2(C + d * (R + 21.0) - Vector2(20, 12), Vector2(40, 24)), {0: "N", 90: "E", 180: "S", 270: "W"}.get(i, "%02d" % (i / 10)), 20, UiKit.TEXT if i % 90 == 0 else UiKit.DIM, UiKit.CENTER, i % 90 == 0)
	# the two runways
	for z in [-9.0, 9.0]: ci.draw_line(C + Vector2(-R * 0.6, z), C + Vector2(R * 0.6, z), Color("2b3a45"), 9.0)
static func _trail(ci: CanvasItem, l: Array, strong: Array, full: float) -> void:
	for i in l.size():
		var a := float(i + 1) / l.size(); var d := Vector2(0, -1).rotated(deg_to_rad(l[i][0]))
		ci.draw_circle(C + d * R * 0.9 * clampf(l[i][1] / full, 0.0, 1.0), 3.0, Color(UiKit.WARN if strong[i] else Color("4f8fae"), 0.12 + 0.5 * a * a), true, -1.0, true)
static func _arrow(ci: CanvasItem, deg: float, gusts: bool, mean_deg: float) -> void:
	if deg < 0.0: return
	var d := Vector2(0, -1).rotated(deg_to_rad(deg)); var tip := C + d * R * 0.34
	if gusts: ci.draw_line(C + d * (R - 4.0), C + d * (R - 4.0 - 0.6 * R * 0.5), Color(UiKit.WARN, 0.35), 15.0, true)
	ci.draw_line(C + d * (R - 3.0), tip + d * 14.0, UiKit.ACCENT, 5.0, true); UiKit.tri(ci, tip + d * 10.0, 15.0, deg + 180.0, UiKit.ACCENT)
	var md := Vector2(0, -1).rotated(deg_to_rad(mean_deg)); UiKit.tri(ci, C + md * (R - 7.0), 8.0, mean_deg + 180.0, UiKit.TEXT)
static func _hub(ci: CanvasItem, calm: bool, kt: String, from: String) -> void:
	ci.draw_circle(C, 47.0, Color("0b161f"), true, -1.0, true); ci.draw_arc(C, 47.0, 0, TAU, 64, UiKit.LINE2, 1.5, true)
	UiKit.label(ci, Rect2(C.x - 44, C.y - 31, 88, 40), kt, 24 if calm else 38, UiKit.TEXT, UiKit.CENTER, true); if not calm: UiKit.label(ci, Rect2(C.x - 40, C.y + 10, 80, 22), from, 20, UiKit.DIM, UiKit.CENTER)
static func _mean(ci: CanvasItem, s: String, gusts: bool) -> void: UiKit.label(ci, Rect2(C.x - 198, C.y + R + 36, 396, 28), s, 21, UiKit.WARN if gusts else UiKit.TEXT, UiKit.CENTER)

## One row for every end of a runway: [name, in use, [what it is used for, colour], [which way the wind comes along it, colour, words, colour], the same across it]
func _rows() -> Array:
	var ids := ["27R", "27L", "09L", "09R"]; var o := []
	if Sim.rwy_config.flow == "EAST": ids = ["09L", "09R", "27R", "27L"]
	for id in ids:
		var c := Sim.wx.components(Airport.RWY[id].hdg); var arr: bool = Sim.rwy_config.arr.has(id); var dep: bool = Sim.rwy_config.dep.has(id); var use := arr or dep; var fg := UiKit.TEXT if use else UiKit.DIM; var job := ["", fg]
		if PanelCommon.closed_reason(Airport.RWY[id].pair) != "": job = ["closed", UiKit.ALERT]
		elif use: job = [("land" if arr else "") + (", " if arr and dep else "") + ("depart" if dep else ""), UiKit.ARR if arr else UiKit.DEP]
		var tail := c.x < -0.5; var hc := UiKit.ALERT if c.x < -10.0 else (UiKit.WARN if c.x < -5.0 else fg); var cc := UiKit.ALERT if absf(c.y) > 30.0 else (UiKit.WARN if absf(c.y) > 20.0 else fg)
		o.append([id, use, job, [0.0 if tail else 180.0, hc if absf(c.x) >= 0.5 else UiKit.FAINT, "%d kt %s" % [absi(roundi(c.x)), "tail" if tail else "head"], hc],
			[270.0 if c.y > 0.0 else 90.0, cc if absf(c.y) >= 0.5 else UiKit.FAINT, "%d kt %s" % [absi(roundi(c.y)), "" if absf(c.y) < 0.5 else ("right" if c.y > 0.0 else "left")], cc]])      # across: it points the way the air moves
	return o
static func _components(ci: CanvasItem, r: Rect2, rows: Array) -> void:
	UiKit.box(ci, r, UiKit.RAISED, 6, UiKit.LINE, 1)
	for h in [["Runway", 14.0, 100.0], ["Head or tail", 190.0, 160.0], ["Crosswind", 384.0, 160.0]]: UiKit.text(ci, r.position + Vector2(h[1], 28), h[0], 20, UiKit.DIM)
	var y := r.position.y + 40.0
	for q: Array in rows:
		if q[1]: UiKit.box(ci, Rect2(r.position.x + 6, y, r.size.x - 12, 44), Color("132f3d"), 4)
		UiKit.label(ci, Rect2(r.position.x + 14, y, 56, 44), q[0], 24, UiKit.TEXT if q[1] else UiKit.DIM, UiKit.LEFT, true); UiKit.label(ci, Rect2(r.position.x + 74, y, 104, 44), q[2][0], 20, q[2][1])
		UiKit.tri(ci, Vector2(r.position.x + 202, y + 22), 9.0, q[3][0], q[3][1]); UiKit.label(ci, Rect2(r.position.x + 222, y, 150, 44), q[3][2], 22, q[3][3], UiKit.LEFT, q[1])
		UiKit.tri(ci, Vector2(r.position.x + 396, y + 22), 9.0, q[4][0], q[4][1]); UiKit.label(ci, Rect2(r.position.x + 416, y, 140, 44), q[4][2], 22, q[4][3], UiKit.LEFT, q[1])
		y += 47.0

## Endless play: the next two or three changes the weather office expects, with their clock time.
static func _expected(l: Array, n: int) -> Array: return l.slice(0, n).map(func(q: Dictionary) -> Array: var w: String = q.words; return [UiKit.clock(floorf(q.clock * 6.0) / 6.0), w.left(1).to_upper() + w.substr(1), q.kind in ["fog", "thunder", "front", "snow", "heavy"]])
static func _coming(ci: CanvasItem, r: Rect2, l: Array) -> void:
	if l.is_empty(): return
	UiKit.box(ci, r, UiKit.RAISED, 6, UiKit.LINE, 1); UiKit.text(ci, r.position + Vector2(14, 28), "Expected", 20, UiKit.DIM)
	for i in l.size():
		var y := r.position.y + 36.0 + i * 31.0; var col := UiKit.WARN if l[i][2] else UiKit.TEXT
		UiKit.label(ci, Rect2(r.position.x + 14, y, 80, 30), l[i][0], 22, col, UiKit.LEFT, true); UiKit.label(ci, Rect2(r.position.x + 92, y, r.size.x - 104, 30), l[i][1], 20, col)

static func _trend(ci: CanvasItem, r: Rect2, was: Array, word: String) -> void:
	UiKit.box(ci, r, UiKit.RAISED, 6, UiKit.LINE, 1); UiKit.text(ci, r.position + Vector2(14, 28), "Wind speed, last 20 minutes" if r.size.x > 600.0 else "Wind, last 20 min", 20, UiKit.DIM)
	var g := Rect2(r.position + Vector2(56, 50), r.size - Vector2(150, 64)); var top := 20.0
	for h in was: top = maxf(top, h[1])
	top = ceilf(top / 10.0) * 10.0
	for k: float in ([0.0, 0.5, 1.0] if g.size.y > 60.0 else [0.0, 1.0]):
		var y := g.end.y - g.size.y * k; ci.draw_line(Vector2(g.position.x, y), Vector2(g.end.x, y), Color(UiKit.LINE, 0.8), 1.0); UiKit.label(ci, Rect2(r.position.x + 6, y - 12, 42, 24), str(int(top * k)), 20, UiKit.FAINT, UiKit.RIGHT)
	if was.size() > 1:
		var pts := PackedVector2Array(); var n := was.size()
		for i in n: pts.append(Vector2(g.end.x - (n - 1 - i) * g.size.x / (HIST_MAX - 1.0), g.end.y - g.size.y * clampf(was[i][1] / top, 0.0, 1.0)))
		var fill := pts.duplicate(); fill.append(Vector2(pts[-1].x, g.end.y)); fill.append(Vector2(pts[0].x, g.end.y))
		if n > 2 and pts[-1].x - pts[0].x > 2.0: ci.draw_colored_polygon(fill, Color(UiKit.ACCENT, 0.12))
		ci.draw_polyline(pts, UiKit.ACCENT, 2.5, true); ci.draw_circle(pts[-1], 5.0, UiKit.ACCENT, true, -1.0, true)
	UiKit.label(ci, Rect2(r.end.x - 90, r.position.y + 44, 80, 26), word, 20, UiKit.DIM if word == "steady" else UiKit.WARN, UiKit.CENTER)
	if word != "steady": UiKit.tri(ci, Vector2(r.end.x - 50, r.position.y + 90), 11.0, 0.0 if word == "rising" else 180.0, UiKit.WARN)
	else: ci.draw_line(Vector2(r.end.x - 64, r.position.y + 90), Vector2(r.end.x - 36, r.position.y + 90), UiKit.DIM, 3.0)
