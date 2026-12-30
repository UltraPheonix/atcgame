extends Control
## Tower weather display: wind rose with gust history, runway components, altimeter, visibility, RVR, ceiling, temperature, trend and METAR.

const HIST_STEP := 5.0          ## seconds between samples
const HIST_MAX := 240           ## 20 minutes
var hist: Array = []            ## [dir, kt (as felt, gusts included)] newest last
var _next := -1.0
var _t := 0.0
var _needle := -1.0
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
	_strip = AirportStrip.new(); _strip.position = Vector2(20, 522); _strip.size = Vector2(984, 50); add_child(_strip)

func _process(d: float) -> void:
	if Sim.time >= _shared_next or Sim.time < _shared_next - HIST_STEP * 2.0:
		_shared_next = Sim.time + HIST_STEP; _shared.append([Sim.wx.wind_dir, Sim.wx.wind_kt])
		while _shared.size() > HIST_MAX: _shared.pop_front()
	_t -= d
	if _t > 0.0 or (_screen and not _screen.on_screen.is_on_screen()): return
	_t = 0.1
	if _needle < 0.0: _needle = Sim.wx.wind_dir
	_needle = fposmod(_needle + Units.turn(_needle, Sim.wx.wind_dir) * 0.25, 360.0)
	queue_redraw()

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
	if wx.rvr_ft < 6000.0: s += " R%s/%04dFT" % [Sim.rwy_config.arr[0], int(snappedf(wx.rvr_ft, 100.0))]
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

func _tile(r: Rect2, cap: String, val: String, unit := "", col := UiKit.TEXT, note := "") -> void:
	UiKit.box(self, r, UiKit.RAISED, 6, UiKit.LINE, 1)
	UiKit.label(self, Rect2(r.position + Vector2(14, 7), Vector2(r.size.x - 24, 24)), cap, 20, UiKit.DIM)
	UiKit.text(self, r.position + Vector2(14, 70), val, 34, col, true)
	if unit != "": UiKit.text(self, r.position + Vector2(20 + UiKit.width(val, 34, true), 70), unit, 20, UiKit.DIM)
	if note != "": UiKit.label(self, Rect2(r.position + Vector2(14, 7), Vector2(r.size.x - 26, 24)), note, 20, col, UiKit.RIGHT)

func _draw() -> void:
	var wx := Sim.wx; var m := mean()
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)
	# header
	UiKit.text(self, Vector2(20, 36), "Halden Bay", 24, UiKit.TEXT, true); UiKit.text(self, Vector2(32 + UiKit.width("Halden Bay", 24, true), 36), UiKit.clock(), 24, UiKit.DIM)
	var stale: bool = Sim.atis.get("stale", false); var let := str(Sim.atis.get("letter", "A")); var at := "Information %s" % let + (", out of date" if stale else ""); var aw := UiKit.width(at, 21, true) + 28.0
	var on := stale and UiKit.blink(1.0); UiKit.box(self, Rect2(size.x - aw - 18, 10, aw, 38), Color("4a370f") if on else (Color("33290f") if stale else UiKit.RAISED), 5, UiKit.WARN if stale else UiKit.LINE, 1); UiKit.label(self, Rect2(size.x - aw - 18, 10, aw, 38), at, 21, UiKit.WARN if stale else UiKit.TEXT, UiKit.CENTER, true)
	var sh := shear()
	if sh != "":
		var r := Rect2(300, 8, size.x - aw - 18 - 316, 42); UiKit.box(self, r, Color("b32a1e") if UiKit.blink(1.6) else Color("611510"), 5, UiKit.ALERT, 2); UiKit.label(self, r.grow_individual(-10, 0, -10, 0), sh, 22, Color.WHITE, UiKit.CENTER, true)
	draw_line(Vector2(0, 58), Vector2(size.x, 58), UiKit.LINE, 2.0)
	_rose(Vector2(218, 276), 168.0, m)
	_components(Rect2(444, 74, 562, 232))
	# tiles
	var w := 178.0; var y := 320.0; var x := 444.0
	var over := wx.cover >= 0.55 and wx.ceiling_ft < 30000.0      # a few or scattered clouds are no ceiling: the same rule as the ATIS
	var low := over and wx.ceiling_ft < 1000.0; var ceil_txt := "None" if not over else UiKitNum(snappedf(wx.ceiling_ft, 100.0))
	var tend: String = Sim.weather.tendency()[1] if Sim.get("weather") != null and Sim.weather.has_method("tendency") else "steady"
	_tile(Rect2(x, y, w, 90), "Altim." if tend != "steady" else "Altimeter", "%.2f" % wx.altimeter, "in", UiKit.TEXT, tend.replace("falling fast", "falls fast").replace("rising fast", "rises fast") if tend != "steady" else "")
	_tile(Rect2(x + 192, y, w, 90), "Visibility", vis_text() + ("+" if wx.vis_sm >= 9.5 else ""), "mi", UiKit.WARN if wx.vis_sm < 3.0 else UiKit.TEXT)
	_tile(Rect2(x + 384, y, w, 90), "Ceiling", ceil_txt, "ft" if ceil_txt != "None" else "", UiKit.WARN if low else UiKit.TEXT)
	_tile(Rect2(x, y + 102, w, 90), "Runway range", "6,000+" if wx.rvr_ft >= 6000.0 else UiKitNum(snappedf(wx.rvr_ft, 100.0)), "ft", UiKit.WARN if wx.rvr_ft < 6000.0 else UiKit.TEXT)
	_tile(Rect2(x + 192, y + 102, w, 90), "Temperature", "%d°" % roundi(wx.temp_c), "dew %d°" % roundi(wx.dew_c))
	var fr := "Good" if wx.wetness < 0.25 else ("Medium" if wx.wetness < 0.75 and wx.precip != "snow" else ("Wet" if wx.precip != "snow" else "Poor")); if wx.wetness >= 0.25 and wx.wetness < 0.75: fr = "Damp"
	if fr == "Good": fr = "Dry"
	var cap := "Runways"; var fc := UiKit.WARN if fr == "Poor" else UiKit.TEXT
	if Game.field != null and AirportField.SIDE.has(Sim.rwy_config.arr[0]): var cc := Game.field.told_codes(Sim.rwy_config.arr[0]); cap = "Grip on %s" % Sim.rwy_config.arr[0]; fr = AirportCommon.code_text(cc); fc = AirportCommon.CODE_COL[cc.min()] if cc.min() < 5 else UiKit.TEXT
	_tile(Rect2(x + 384, y + 102, w, 90), cap, fr, "", fc)
	var low_part := Rect2(20, 582, size.x - 40, 102) if _strip.visible else Rect2(20, 530, size.x - 40, 150); var coming := AirportCommon.forecast() if Sim.cfg.get("endless", false) else []
	if not coming.is_empty(): var fw := low_part.size.x * 0.53; _coming(Rect2(low_part.end.x - fw, low_part.position.y, fw, low_part.size.y), coming); low_part.size.x -= fw + 12.0
	_trend(low_part)
	# report line
	var rl := Rect2(20, 694, size.x - 40, 56); UiKit.box(self, rl, Color("0b161f"), 5, UiKit.LINE, 1); UiKit.label(self, rl.grow_individual(-14, 0, -14, 0), metar(m), 23, Color("bfe3c8"), UiKit.LEFT, false, true)

static func UiKitNum(v: float) -> String: return "%d,%03d" % [int(v) / 1000, int(v) % 1000] if v >= 1000.0 else str(int(v))

func _rose(c: Vector2, r: float, m: Dictionary) -> void:
	draw_circle(c, r, Color("0b161f"), true, -1.0, true); draw_arc(c, r, 0, TAU, 128, UiKit.LINE2, 2.0, true)
	for k in [0.33, 0.66]: draw_arc(c, r * k, 0, TAU, 96, Color(UiKit.LINE, 0.7), 1.0, true)
	for i in range(0, 360, 10):
		var d := Vector2(0, -1).rotated(deg_to_rad(i)); var big := i % 30 == 0
		draw_line(c + d * (r - (16.0 if big else 8.0)), c + d * (r - 2.0), UiKit.DIM if big else UiKit.FAINT, 2.0 if big else 1.2, true)
		if big: UiKit.label(self, Rect2(c + d * (r + 21.0) - Vector2(20, 12), Vector2(40, 24)), {0: "N", 90: "E", 180: "S", 270: "W"}.get(i, "%02d" % (i / 10)), 20, UiKit.TEXT if i % 90 == 0 else UiKit.DIM, UiKit.CENTER, i % 90 == 0)
	# the two runways
	for z in [-9.0, 9.0]: draw_line(c + Vector2(-r * 0.6, z), c + Vector2(r * 0.6, z), Color("2b3a45"), 9.0)
	# where the wind has been: ten minutes, fading
	var full := maxf(30.0, ceilf(maxf(m.gust, m.kt) / 10.0 + 0.5) * 10.0); var n := mini(hist.size(), 120)
	for i in n:
		var h: Array = hist[hist.size() - n + i]; var a := float(i + 1) / n; var d := Vector2(0, -1).rotated(deg_to_rad(h[0]))
		draw_circle(c + d * r * 0.9 * clampf(h[1] / full, 0.0, 1.0), 3.0, Color(UiKit.WARN if h[1] > m.kt + 6.0 else Color("4f8fae"), 0.12 + 0.5 * a * a), true, -1.0, true)
	if Sim.wx.wind_kt >= 2.5:
		var d := Vector2(0, -1).rotated(deg_to_rad(_needle)); var tip := c + d * r * 0.34
		if m.gust > 0.0: draw_line(c + d * (r - 4.0), c + d * (r - 4.0 - 0.6 * r * 0.5), Color(UiKit.WARN, 0.35), 15.0, true)
		draw_line(c + d * (r - 3.0), tip + d * 14.0, UiKit.ACCENT, 5.0, true); UiKit.tri(self, tip + d * 10.0, 15.0, _needle + 180.0, UiKit.ACCENT)
		var md := Vector2(0, -1).rotated(deg_to_rad(m.dir)); UiKit.tri(self, c + md * (r - 7.0), 8.0, m.dir + 180.0, UiKit.TEXT)
	draw_circle(c, 47.0, Color("0b161f"), true, -1.0, true); draw_arc(c, 47.0, 0, TAU, 64, UiKit.LINE2, 1.5, true)
	var calm := Sim.wx.wind_kt < 2.5
	UiKit.label(self, Rect2(c.x - 44, c.y - 31, 88, 40), "Calm" if calm else str(roundi(Sim.wx.wind_kt)), 24 if calm else 38, UiKit.TEXT, UiKit.CENTER, true); if not calm: UiKit.label(self, Rect2(c.x - 40, c.y + 10, 80, 22), Units.hdg3(Sim.wx.wind_dir) + "°", 20, UiKit.DIM, UiKit.CENTER)
	var s := "calm" if m.kt < 2.5 else "%s at %d" % [Units.hdg3(snappedf(m.dir, 10.0)), roundi(m.kt)] + (", gusts %d" % roundi(m.gust) if m.gust > 0.0 else "")
	UiKit.label(self, Rect2(c.x - 198, c.y + r + 36, 396, 28), "Two-minute mean " + s, 21, UiKit.WARN if m.gust > 0.0 else UiKit.TEXT, UiKit.CENTER)

func _components(r: Rect2) -> void:
	UiKit.box(self, r, UiKit.RAISED, 6, UiKit.LINE, 1)
	for h in [["Runway", 14.0, 100.0], ["Head or tail", 190.0, 160.0], ["Crosswind", 384.0, 160.0]]: UiKit.text(self, r.position + Vector2(h[1], 28), h[0], 20, UiKit.DIM)
	var y := r.position.y + 40.0; var ids := ["27R", "27L", "09L", "09R"]
	if Sim.rwy_config.flow == "EAST": ids = ["09L", "09R", "27R", "27L"]
	for id in ids:
		var c := Sim.wx.components(Airport.RWY[id].hdg); var arr: bool = Sim.rwy_config.arr.has(id); var dep: bool = Sim.rwy_config.dep.has(id); var use := arr or dep
		if use: UiKit.box(self, Rect2(r.position.x + 6, y, r.size.x - 12, 44), Color("132f3d"), 4)
		var fg := UiKit.TEXT if use else UiKit.DIM
		UiKit.label(self, Rect2(r.position.x + 14, y, 56, 44), id, 24, fg, UiKit.LEFT, true)
		var shut: bool = PanelCommon.closed_reason(Airport.RWY[id].pair) != ""; if shut: UiKit.label(self, Rect2(r.position.x + 74, y, 104, 44), "closed", 20, UiKit.ALERT)
		elif use: UiKit.label(self, Rect2(r.position.x + 74, y, 104, 44), ("land" if arr else "") + (", " if arr and dep else "") + ("depart" if dep else ""), 20, UiKit.ARR if arr else UiKit.DEP)
		var tail := c.x < -0.5; var hc := UiKit.ALERT if c.x < -10.0 else (UiKit.WARN if c.x < -5.0 else fg)
		UiKit.tri(self, Vector2(r.position.x + 202, y + 22), 9.0, 0.0 if tail else 180.0, hc if absf(c.x) >= 0.5 else UiKit.FAINT)
		UiKit.label(self, Rect2(r.position.x + 222, y, 150, 44), "%d kt %s" % [absi(roundi(c.x)), "tail" if tail else "head"], 22, hc, UiKit.LEFT, use)
		var cc := UiKit.ALERT if absf(c.y) > 30.0 else (UiKit.WARN if absf(c.y) > 20.0 else fg)
		UiKit.tri(self, Vector2(r.position.x + 396, y + 22), 9.0, 270.0 if c.y > 0.0 else 90.0, cc if absf(c.y) >= 0.5 else UiKit.FAINT) # points the way the air moves
		UiKit.label(self, Rect2(r.position.x + 416, y, 140, 44), "%d kt %s" % [absi(roundi(c.y)), "" if absf(c.y) < 0.5 else ("right" if c.y > 0.0 else "left")], 22, cc, UiKit.LEFT, use)
		y += 47.0

## Endless play: the next two or three changes the weather office expects, with their clock time.
func _coming(r: Rect2, l: Array) -> void:
	UiKit.box(self, r, UiKit.RAISED, 6, UiKit.LINE, 1); UiKit.text(self, r.position + Vector2(14, 28), "Expected", 20, UiKit.DIM)
	for i in mini(l.size(), 2 if r.size.y < 130.0 else 3):
		var y := r.position.y + 36.0 + i * 31.0; var w: String = l[i].words; var bad: bool = l[i].kind in ["fog", "thunder", "front", "snow", "heavy"]
		UiKit.label(self, Rect2(r.position.x + 14, y, 80, 30), UiKit.clock(floorf(l[i].clock * 6.0) / 6.0), 22, UiKit.WARN if bad else UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(r.position.x + 92, y, r.size.x - 104, 30), w.left(1).to_upper() + w.substr(1), 20, UiKit.WARN if bad else UiKit.TEXT)

func _trend(r: Rect2) -> void:
	UiKit.box(self, r, UiKit.RAISED, 6, UiKit.LINE, 1); UiKit.text(self, r.position + Vector2(14, 28), "Wind speed, last 20 minutes" if r.size.x > 600.0 else "Wind, last 20 min", 20, UiKit.DIM)
	var g := Rect2(r.position + Vector2(56, 50), r.size - Vector2(150, 64)); var top := 20.0
	for h in hist: top = maxf(top, h[1])
	top = ceilf(top / 10.0) * 10.0
	for k: float in ([0.0, 0.5, 1.0] if g.size.y > 60.0 else [0.0, 1.0]):
		var y := g.end.y - g.size.y * k; draw_line(Vector2(g.position.x, y), Vector2(g.end.x, y), Color(UiKit.LINE, 0.8), 1.0); UiKit.label(self, Rect2(r.position.x + 6, y - 12, 42, 24), str(int(top * k)), 20, UiKit.FAINT, UiKit.RIGHT)
	if hist.size() > 1:
		var pts := PackedVector2Array(); var n := hist.size()
		for i in n: pts.append(Vector2(g.end.x - (n - 1 - i) * g.size.x / (HIST_MAX - 1.0), g.end.y - g.size.y * clampf(hist[i][1] / top, 0.0, 1.0)))
		var fill := pts.duplicate(); fill.append(Vector2(pts[-1].x, g.end.y)); fill.append(Vector2(pts[0].x, g.end.y))
		if n > 2 and pts[-1].x - pts[0].x > 2.0: draw_colored_polygon(fill, Color(UiKit.ACCENT, 0.12))
		draw_polyline(pts, UiKit.ACCENT, 2.5, true); draw_circle(pts[-1], 5.0, UiKit.ACCENT, true, -1.0, true)
	var d := 0.0 # tendency: last two minutes against the two before
	if hist.size() >= 48:
		for i in 24: d += (hist[hist.size() - 1 - i][1] - hist[hist.size() - 25 - i][1]) / 24.0
	var word := "steady" if absf(d) < 2.0 else ("rising" if d > 0.0 else "falling"); UiKit.label(self, Rect2(r.end.x - 90, r.position.y + 44, 80, 26), word, 20, UiKit.DIM if word == "steady" else UiKit.WARN, UiKit.CENTER)
	if word != "steady": UiKit.tri(self, Vector2(r.end.x - 50, r.position.y + 90), 11.0, 0.0 if d > 0.0 else 180.0, UiKit.WARN)
	else: draw_line(Vector2(r.end.x - 64, r.position.y + 90), Vector2(r.end.x - 36, r.position.y + 90), UiKit.DIM, 3.0)
