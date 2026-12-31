extends PanelCommon
## The bar above the four screens of a station, in one piece or, on the desk with three faces, in three (ctx.part): "left" time and weather, "middle" both runways and
## the information letter, "right" the warning and what works. It shows time, wind, altimeter, visibility, clouds, both runways, information letter, the one warning that
## matters, and what works: radars, landing beams, radio, power, network. Everything comes from the simulation, what is not known is left out.

var k := 1.0                     ## size of the words: as large as there is room for, so that it can be read from the chair
var part := ""                   ## "", "left", "middle" or "right"
const ROW := 134.0               ## height of the first row of "more"
var _hist: Array = []            ## [[sim time, altimeter]], one a minute: which way the pressure goes
var _x := 0.0

func setup(ctx: Dictionary) -> void: super(ctx); part = str(ctx.get("part", "")); clip_contents = part == "more"
func build() -> void:
	rate = 0.25
	if part in ["", "left"]: own_clock(); clock_face.tail = true      # "more": what the top line of a long glass (work.gd) has no room for
func fresh() -> void: _hist = []
func tick(_d: float) -> void:
	if _hist.is_empty() or Sim.time - float(_hist[-1][0]) >= 60.0 or Sim.time < float(_hist[-1][0]):
		if not _hist.is_empty() and Sim.time < float(_hist[-1][0]): _hist = []
		_hist.append([Sim.time, Sim.wx.altimeter]); while _hist.size() > 31: _hist.pop_front()
	again()

func look() -> Variant:
	var l := []; var b: Building = Game.building; var wx := Sim.wx; var w = Sim.get("weather")
	var kt: float = w.mean_kt if w != null else wx.wind_kt; var gust: float = w.mean_gust if w != null else wx.gust_kt
	if part in ["", "left", "more"]: l.append([UiKit.clock(), Sim.day_no, wx.altimeter, trend(), clouds(), sight(), wx.rvr_ft < 6000.0, roundi(w.mean_dir if w != null else wx.wind_dir), roundi(kt), kt >= 2.5, kt >= 1.0, roundi(gust), gust > kt + 4.0, b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == ""), b == null or b.cloud_meter])
	if part in ["", "middle"]:
		for q in StripLogic.bays(&"TWR"): if q.has("pair"): l.append(runway(q.pair))
		l.append([Sim.atis.get("letter", ""), Sim.atis.get("stale", false), Sim.atis.get("time", 0.0)])
	if part in ["", "right", "more"]: l.append([warnings(position_id), health(position_id)])
	return l

## "falling", "rising" or "steady" over the last half hour, "" as long as nobody can know.
func trend() -> String:
	if _hist.size() < 6: return ""
	var d: float = Sim.wx.altimeter - float(_hist[0][1]); return "steady" if absf(d) < 0.01 else ("rising" if d > 0.0 else "falling")

static func clouds() -> Array: # [value, unit]
	var wx := Sim.wx
	if wx.ceiling_ft >= 60000.0 or wx.cover < 0.05: return ["Clear", "sky"]
	var ft := snappedf(wx.ceiling_ft, 100.0 if wx.ceiling_ft < 3000.0 else 500.0); return [PanelCommon.thousands(int(ft)), "few" if wx.cover < 0.3 else ("scattered" if wx.cover < 0.55 else ("broken" if wx.cover < 0.88 else "overcast"))]

static func sight() -> Array:
	var wx := Sim.wx
	if wx.rvr_ft < 6000.0: return [PanelCommon.thousands(int(snappedf(wx.rvr_ft, 100.0))), "feet on the runway"]
	return ["10", "miles or more"] if wx.vis_sm >= 9.5 else [PanelCommon.miles(wx.vis_sm).get_slice(" mile", 0), "miles" if wx.vis_sm > 1.1 else "mile"]

## [caption, value, colour, small word] of a runway pair.
static func runway(pair: String) -> Array:
	var rw := StripLogic.active_end(pair); var arr: bool = rw in Sim.rwy_config.arr; var dep: bool = rw in Sim.rwy_config.dep
	var cap := "Runway %s, %s" % [rw, "both" if arr and dep else ("landing" if arr else ("take-off" if dep else "not in use"))]; var st := StripLogic.runway_state(pair)
	if st.level == 3: return [cap, "Closed", UiKit.BAD, str(st.text).trim_prefix("Closed: ")]
	if PanelCommon.blocked.has(pair): return [cap, "Blocked", UiKit.BAD, "your note"]
	if st.level == 2: return [cap, "Occupied", UiKit.ARR, str(st.text).trim_prefix("Occupied by ").replace("Vehicle on the runway", "a vehicle")]
	if st.level == 1: return [cap, "Clear", UiKit.ON, str(st.text).replace(" lands in ", " in ")]      # "ALB638 in 1:22": the caption says that it lands
	var sep = Sim.get("separation"); var last: Dictionary = sep.dep_log.get(pair, {}) if sep != null else {}
	return [cap, "Clear", UiKit.ON, "last take-off %s ago" % UiKit.mmss(Sim.time - float(last.time)) if dep and not last.is_empty() and Sim.time - float(last.time) < 1800.0 else ""]

## What works: [[name, colour], ...]. Green works, orange works on its spare, red does not.
static func health(pos: StringName) -> Array:
	var b: Building = Game.building; if b == null: return []
	var ok := func(id: String) -> Color: return UiKit.GO if b.screen(id).state == "ok" else UiKit.BAD
	var out := [["Radar", ok.call("radar_" + String(pos).to_lower())], ["Ground radar", ok.call("asde_" + String(pos).to_lower())]]
	var f: AirportField = Game.field
	if f != null:
		for rw in Sim.rwy_config.arr:
			if f.ils.has(rw): out.append(["Beam " + rw, UiKit.GO if f.ils_ok(rw) and b.links.ils else (UiKit.WAIT if f.ils[rw].on and f.ils[rw].check > 0.0 and b.links.ils else UiKit.BAD)])
	out.append(["Radio", (UiKit.GO if b.radio_sel.get(pos, "MAIN") == "MAIN" else UiKit.WAIT) if b.radio(pos).ok else UiKit.BAD])
	out.append(["Power", {"mains": UiKit.GO, "": UiKit.BAD}.get(b.source(), UiKit.WAIT)])
	out.append(["Network", UiKit.BAD if b.server_for("net") == "" else (UiKit.GO if b.running("net_a") and b.running("net_b") else UiKit.WAIT)])
	return out

## What matters now, worst first: [[text, urgent], ...]. A plane in trouble stands in front of everything, whoever talks to it.
static func warnings(pos := &"") -> Array:
	var out := []; var seen := {}
	for a: Aircraft in PanelCommon.emergencies(pos):
		seen[a.callsign] = true; var land := StripLogic.Flow.landing_eta(a) if a.is_arrival and not a.on_ground else INF
		out.append(["%s %s, with %s%s" % [a.callsign, PanelCommon.trouble(a).to_lower(), "you" if a.controller == pos else PanelCommon.desk_name(a.controller), ", lands in " + UiKit.mmss(land) if land < 1800.0 else ""], true])
	var l := Sim.alerts.values(); var rank := {"alert": 3, "warning": 2, "caution": 1}
	l.sort_custom(func(a, b): var x: int = rank.get(str(a.get("level", "")), 0); var y: int = rank.get(str(b.get("level", "")), 0); return x > y if x != y else float(a.time) > float(b.time))
	for a in l:
		var t := str(a.text); if seen.keys().any(func(c): return t.contains(c)) and not str(a.get("level", "")) == "alert": continue # already said, and shorter
		out.append([t, rank.get(str(a.get("level", "")), 0) >= 2])
	if l.is_empty() and pos != &"": # a red lamp in this bar never stands under "No warnings"
		for h in health(pos): if h[1] == UiKit.BAD: out.append([DEAD.get(h[0], "%s does not work" % h[0]), false])
	if Sim.wx.thunder: out.append(["Thunderstorm in the area", false])
	return out
const DEAD := {"Radar": "The radar is dead", "Ground radar": "The ground radar is dead", "Radio": "Your radio is dead", "Power": "No electricity", "Network": "The network is dead"}
## The one warning that matters: [text, urgent] or [].
static func warning(pos := &"") -> Array: var l := warnings(pos); return l[0] if not l.is_empty() else []

var _row: Array = []             ## the cells of this bar: [width, func(x)]
func _cell(cap: String, val: String, col := UiKit.ON, more := "") -> void:
	var w := maxf(UiKit.width(cap, UiKit.S_FACT), UiKit.width(val, UiKit.S_STAT, true) + (UiKit.width(more, 24) + 10.0 if more != "" else 0.0))
	_row.append([w, func(x: float) -> void: UiKit.status(self, Vector2(x, _top()), cap, val, col, k, false, more, UiKit.S_STAT)])
func _top() -> float: return 70.0 - 46.0 * k

## Puts the cells side by side with a hairline between them; in a bar of its own they share the whole width.
func _lay(share: bool) -> void:
	var sum := 0.0; for c in _row: sum += c[0]
	var gap := 52.0
	if share and not _row.is_empty(): k = clampf((size.x - 40.0 - _row.size() * 36.0) / sum, 1.0, 1.3); sum *= k; gap = clampf((size.x - 36.0 - sum) / _row.size(), 22.0, 300.0)
	elif sum + gap * _row.size() > size.x - 800.0: gap = 34.0
	if part == "more" and sum > 0.0: k = clampf((size.x - 40.0 - _row.size() * gap) / sum, 0.75, 1.0)
	for i in _row.size():
		var c: Array = _row[i]; (c[1] as Callable).call(_x); _x += c[0] * k + gap
		if i < _row.size() - 1 or not (share or part == "more"): UiKit.vline(self, _x - gap * 0.5, 10, 130)
	_row.clear()

func paint() -> void:
	_x = 26.0; _row.clear(); k = 1.0
	if part in ["", "left", "more"]: _weather()
	if part in ["", "middle"]: _runways()
	if part != "right": _lay(not part in ["", "more"])
	if part in ["", "right"]: _state()
	if part == "more": # two rows over the map: the weather, below it the warnings and what works
		_x = 26.0; k = 1.0; UiKit.hline(self, 0, size.x, ROW); draw_set_transform(Vector2(0, ROW)); _state(); draw_set_transform(Vector2.ZERO); draw_rect(Rect2(0, size.y - 3, size.x, 3), UiKit.LINE2)

func _weather() -> void:
	var wx := Sim.wx; var w = Sim.get("weather"); var dir: float = w.mean_dir if w != null else wx.wind_dir; var kt: float = w.mean_kt if w != null else wx.wind_kt; var gust: float = w.mean_gust if w != null else wx.gust_kt
	var t := UiKit.clock(); var tw := UiKit.width(t, UiKit.S_CLOCK, true); var day := Almanac.date_words(Sim.day_no)
	if part == "more": _cell("Today", day.get_slice(" ", 0), UiKit.ON, day.substr(day.find(" ") + 1))
	else: _row.append([maxf(tw + 46.0, UiKit.width(day, UiKit.S_FACT)), func(x: float) -> void:
		UiKit.text(self, Vector2(x, _top() + 30.0 * k), day, int(UiKit.S_FACT * k), UiKit.DIM); UiKit.text(self, Vector2(x, _top() + 77.0 * k), t, int(UiKit.S_CLOCK * k), UiKit.ON, true)
		clock_face.put(Rect2(x + tw * k + 2, _top() + 77.0 * k, 60.0 * k, 40.0 * k), int(30 * k), UiKit.DIM)])
	var b: Building = Game.building
	if b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == ""): _cell("Weather masts", "No data", UiKit.WAIT); return
	var words := "%s°" % Units.hdg3(snappedf(dir, 10.0)) if kt >= 2.5 else "Calm"; var more := "%d kt%s" % [roundi(kt), ", gusts %d" % roundi(gust) if gust > kt + 4.0 else ""] if kt >= 2.5 else ""
	_row.append([122.0 + maxf(UiKit.width(words, UiKit.S_STAT, true) + UiKit.width(more, 24) + 10.0, 60.0), func(x: float) -> void:
		UiKit.wind(self, Vector2(x + 50 * k, 70), 46.0 * k, dir, kt, 1.0, 90.0); UiKit.status(self, Vector2(x + 122.0 * k, _top()), "Wind", words, UiKit.ON, k, false, more, UiKit.S_STAT)])
	_cell("Altimeter", "%.2f" % wx.altimeter, UiKit.ON, trend())
	var v := sight(); _cell("Visibility", v[0], UiKit.WAIT if wx.rvr_ft < 6000.0 else UiKit.ON, v[1]); var c := clouds()
	if b == null or b.cloud_meter: _cell("Clouds", c[0], UiKit.ON, c[1])

func _runways() -> void:
	var bays := StripLogic.bays(&"TWR")
	for b in bays: if b.has("pair"): var r := runway(b.pair); _cell(r[0], r[1], r[2], _short(r[3], 250.0))
	var stale: bool = Sim.atis.get("stale", false); _cell("Information", str(Sim.atis.get("letter", "A")), UiKit.WAIT if stale else UiKit.ON, "out of date" if stale else (PanelCommon.clock_at(float(Sim.atis.time)) if Sim.atis.has("time") else ""))

## The warning, and under it what works.
func _state() -> void:
	var l := warnings(position_id); var room := size.x - _x - 24.0; var sos: bool = not l.is_empty() and l[0][1]; k = 1.3 if part == "right" else 1.0; var fs := int(26 * k); var much := 110.0 * k
	if sos and part == "right": draw_rect(Rect2(Vector2.ZERO, size), UiKit.BAD_BG); draw_rect(Rect2(0, 0, 6, size.y), UiKit.BAD)
	elif sos: draw_rect(Rect2(_x - 25.0, 0, size.x - _x + 25.0, size.y), UiKit.BAD_BG); draw_rect(Rect2(_x - 25.0, 0, 6, size.y), UiKit.BAD)
	if l.is_empty(): UiKit.label(self, Rect2(_x, 20, room, 44), "No warnings", int(24 * k), UiKit.DIM)
	else:
		var x := _x; var n := 0
		for w in l: # as many as there is room for, whole ones only
			var col := UiKit.BAD if w[1] else UiKit.WAIT; var ww := UiKit.width(w[0], fs, true)
			if n == 0: var t := _short(w[0], room - (0.0 if l.size() == 1 else much), fs, true); UiKit.label(self, Rect2(x, 20, room, 44), t, fs, col, UiKit.LEFT, true); x += UiKit.width(t, fs, true) + 34.0
			elif x + ww < size.x - 24.0 - (much if n < l.size() - 1 else 0.0): draw_rect(Rect2(x - 18.0, 30, 2, 24), UiKit.LINE2); UiKit.label(self, Rect2(x, 20, ww + 4.0, 44), w[0], fs, col, UiKit.LEFT, true); x += ww + 34.0
			else: UiKit.label(self, Rect2(x, 20, much, 44), "+ %d more" % (l.size() - n), int(UiKit.S_FACT * k), UiKit.DIM); break
			n += 1
	var lights := health(position_id); var hs := int(20 * k); var gap := 22.0
	if part == "right" and not lights.is_empty(): var sum := 0.0; for h in lights: sum += UiKit.width(h[0], hs) + 24.0; gap = clampf((room - sum) / lights.size(), 14.0, 120.0)
	var hx := _x
	for h in lights:
		var hw := UiKit.width(h[0], hs) + 24.0
		if hx + hw > size.x - 10.0: break
		draw_rect(Rect2(hx, 90, 14, 14), h[1]); UiKit.text(self, Vector2(hx + 24, 104), h[0], hs, UiKit.DIM if h[1] == UiKit.GO else h[1]); hx += hw + gap

## Whole words that fit.
static func _short(s: String, w: float, fs := 24, bold := false) -> String:
	return s if UiKit.width(s, fs, bold) <= w else UiKit.wrap(s, w, fs, bold)[0].trim_suffix(",").trim_suffix(" and")
