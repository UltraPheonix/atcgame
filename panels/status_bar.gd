extends PanelCommon
## The long bar above the four screens of a station: time, wind, altimeter, visibility, clouds, both runways, information letter, the one warning that
## matters, and what works: radars, landing beams, radio, power, network. Everything comes from the simulation, what is not known is left out.

const K := 1.0
var _hist: Array = []            ## [[sim time, altimeter]], one a minute: which way the pressure goes
var _x := 0.0

func build() -> void: rate = 0.25
func fresh() -> void: _hist = []
func tick(_d: float) -> void:
	if _hist.is_empty() or Sim.time - float(_hist[-1][0]) >= 60.0 or Sim.time < float(_hist[-1][0]):
		if not _hist.is_empty() and Sim.time < float(_hist[-1][0]): _hist = []
		_hist.append([Sim.time, Sim.wx.altimeter]); while _hist.size() > 31: _hist.pop_front()
	queue_redraw()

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

## The one warning that matters: [text, urgent] or [].
static func warning() -> Array:
	var best := {}; var score := -1
	for a in Sim.alerts.values():
		var s: int = {"alert": 3, "warning": 2, "caution": 1}.get(str(a.get("level", "")), 0)
		if s > score or s == score and float(a.time) > float(best.time): score = s; best = a
	if not best.is_empty(): return [str(best.text), score >= 2]
	if Sim.wx.thunder: return ["Thunderstorm in the area", false]
	return []

func _cell(cap: String, val: String, col := UiKit.ON, more := "", vs := UiKit.S_STAT) -> void:
	_x += UiKit.status(self, Vector2(_x, 24), cap, val, col, K, true, more, vs) + 52.0

func paint() -> void:
	var wx := Sim.wx; var w = Sim.get("weather"); var dir: float = w.mean_dir if w != null else wx.wind_dir; var kt: float = w.mean_kt if w != null else wx.wind_kt; var gust: float = w.mean_gust if w != null else wx.gust_kt
	_x = 26.0
	UiKit.text(self, Vector2(_x, 50), "Local time", UiKit.S_FACT, UiKit.DIM); var t := UiKit.clock(); UiKit.text(self, Vector2(_x, 102), t, UiKit.S_CLOCK, UiKit.ON, true); var tw := UiKit.width(t, UiKit.S_CLOCK, true)
	UiKit.text(self, Vector2(_x + tw + 2, 102), ":%02d" % int(fposmod(Sim.hour * 3600.0, 60.0)), 30, UiKit.DIM); _x += tw + 78.0; UiKit.vline(self, _x, 10, 130); _x += 26.0
	UiKit.wind(self, Vector2(_x + 50, 70), 46.0, dir, kt, 1.0, 90.0); _x += 122.0
	var b: Building = Game.building
	if b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == ""): _cell("Weather masts", "No data", UiKit.WAIT); _runways(); return
	if kt < 2.5: _cell("Wind", "Calm")
	else: _cell("Wind", "%s°" % Units.hdg3(snappedf(dir, 10.0)), UiKit.ON, "%d kt%s" % [roundi(kt), ", gusts %d" % roundi(gust) if gust > kt + 4.0 else ""])
	_cell("Altimeter", "%.2f" % wx.altimeter, UiKit.ON, trend())
	var v := sight(); _cell("Visibility", v[0], UiKit.WAIT if wx.rvr_ft < 6000.0 else UiKit.ON, v[1]); var c := clouds()
	if b == null or b.cloud_meter: _cell("Clouds", c[0], UiKit.ON, c[1])
	_runways()

func _runways() -> void:
	var bays := StripLogic.bays(&"TWR")
	for b in bays: if b.has("pair"): var r := runway(b.pair); _cell(r[0], r[1], r[2], _short(r[3], 236.0))
	var stale: bool = Sim.atis.get("stale", false); _cell("Information", str(Sim.atis.get("letter", "A")), UiKit.WAIT if stale else UiKit.ON, "out of date" if stale else (PanelCommon.clock_at(float(Sim.atis.time)) if Sim.atis.has("time") else ""))
	# the warning, and under it what works
	var room := size.x - _x - 20.0; var warn := warning()
	if not warn.is_empty(): UiKit.label(self, Rect2(_x, 22, room, 40), _short(warn[0], room, 26, true), 26, UiKit.BAD if warn[1] else UiKit.WAIT, UiKit.LEFT, true)
	else: UiKit.label(self, Rect2(_x, 22, room, 40), "No warnings", 22, UiKit.FAINT)
	var x := _x
	for h in health(position_id):
		var hw := UiKit.width(h[0], 20) + 20.0
		if x + hw > size.x - 10.0: break
		draw_rect(Rect2(x, 90, 11, 11), h[1]); UiKit.text(self, Vector2(x + 20, 103), h[0], 20, UiKit.DIM if h[1] == UiKit.GO else h[1]); x += hw + 22.0

## Whole words that fit.
static func _short(s: String, w: float, fs := 24, bold := false) -> String:
	return s if UiKit.width(s, fs, bold) <= w else UiKit.wrap(s, w, fs, bold)[0].trim_suffix(",").trim_suffix(" and")
