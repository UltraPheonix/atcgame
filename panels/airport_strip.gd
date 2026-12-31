class_name AirportStrip
extends Control
## A slim strip with the most important things about the runways, for any other screen: condition codes, the wind of the right sensor, and the one warning that
## matters most. Put it anywhere, give it a size (52 high, 440 wide or more); it looks after itself, costs nothing while nothing changes, and is invisible without an airfield.
##   var s := AirportStrip.new(); s.size = Vector2(1000, 52); add_child(s)
##   s.runways = ["27R"]            only these; empty = the runways in use now
## tapped: somebody touched it. By itself it then opens the airfield screen, when the tower has one.

signal tapped
var runways: Array = []
var fs := 21                           ## text size; no text on the screens of the tower is smaller than 20
var frozen := false                    ## true: only update() refreshes it
var open_desk := true
var allow := true:                     ## false hides it, whatever happens
	set(v): allow = v; _t = 0.0; update()
var _t := 0.0
var _key := ""
var _d := {}
var _screen: PanelScreen               ## the screen of the tower it is on, if any

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; _screen = get_viewport().get_parent() as PanelScreen; update()
	_t = 0.4 * fposmod(get_instance_id() * 0.618, 1.0)           # not all of them in the same picture
func _process(dt: float) -> void:
	if frozen: return
	_t -= dt
	if _t <= 0.0 and (_screen == null or not _screen.hidden()): _t = 0.4; update()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event(); tapped.emit(); var t: Object = Game.tower; var p: Object = Game.player
		if open_desk and is_instance_valid(t) and "panels" in t and t.panels.has("airport") and is_instance_valid(p) and p.has_method("focus_panel"): Bus.ui_sound.emit("click"); p.focus_panel.call_deferred("airport")

## {runways: [{end, codes, wind, sensor, stuck}], warn, level}: what it shows. Also useful for anything that wants the same in words.
static func read(f: AirportField, only: Array = []) -> Dictionary:
	var ends := []
	for e in (only if not only.is_empty() else f.active.get("arr", []) + f.active.get("dep", [])): if AirportField.SIDE.has(e) and not e in ends: ends.append(e)
	var d := {"runways": [], "warn": "", "level": "good"}
	for e in ends.slice(0, 2): var w := AirportCommon.wind_for(f, e); d.runways.append({"end": e, "codes": f.told_codes(e), "wind": AirportCommon.wind_text(w), "sensor": w.end, "stuck": w.stuck})
	var say := func(t: String, l: String) -> void: if d.warn == "": d.warn = t; d.level = l
	for e in ends: var p: String = AirportField.SIDE[e]; if AirportCommon.shut(p): say.call("%s is closed" % e, "warning")
	for e in ends: if f.shear_words(e) != "": say.call(f.shear_words(e).replace(", runway ", " "), "warning")
	var sh := AirportCommon.storm_shear(); if sh != "" and (sh.begins_with("Gust") or ends.any(func(e): return sh.ends_with(e))): say.call("Gust front" if sh.begins_with("Gust") else "Wind shear %s %s" % ["on" if sh.begins_with("Wind shear on runway") else "near", sh.right(3)], "warning")
	for e in ends: var p: String = AirportField.SIDE[e]; if f.debris.has(p) and f.debris[p].known: say.call("Debris on %s" % p, "warning")
	for e in ends: var p: String = AirportField.SIDE[e]; var on := f.on_runway(p); if not on.is_empty(): say.call("%s is on %s" % [on[0].name, p], "caution")
	if not f.drone.is_empty(): say.call("Drone near the airport", "warning")
	for e in ends: if f.active.get("arr", []).has(e): var no := AirportCommon.no_landing(f, e); if not no.is_empty(): say.call("%s: no landings, %s" % [e, no[1]], "warning")
	for e in ends: if f.strike_risk(AirportField.SIDE[e]) > 0.12: say.call("Birds near %s" % e, "caution")
	for e in ends: if f.active.get("arr", []).has(e) and not f.approach(e).kind.begins_with("CAT"): say.call("%s: %s" % [e, "no landing beam" if f.approach(e).kind == "VISUAL" else "no glide path"], "caution")
	for e in ends: if f.report_wrong(AirportField.SIDE[e]): say.call("%s has changed: old report" % e, "info")
	for r in d.runways: if r.stuck: say.call("Wind sensor %s is stuck" % r.end, "info")
	return d

func update() -> void:
	var f: AirportField = Game.field; visible = f != null and allow
	if not visible: return
	_d = read(f, runways); var k := var_to_str(_d) + str(size)
	if k != _key: _key = k; queue_redraw()

func _draw() -> void:
	if _d.is_empty(): return
	var h := size.y; UiKit.box(self, Rect2(Vector2.ZERO, size), Color("0c1822"), 6, UiKit.LINE, 1); var x := 14.0; var warn: String = _d.warn; var col: Color = AirportCommon.LEVEL_COL.get(_d.level, UiKit.GOOD)
	var ww := minf(UiKit.width(warn, fs, true) + 34.0, size.x * 0.52) if warn != "" else 0.0; var room := size.x - ww - 14.0; var last := ""
	for r in _d.runways:
		var cw := 26.0; var need := UiKit.width(r.end, fs + 2, true) + 12.0 + cw * 3.0 + 14.0
		if x + need > room: break
		UiKit.label(self, Rect2(x, 0, 70, h), r.end, fs + 2, UiKit.TEXT, UiKit.LEFT, true); x += UiKit.width(r.end, fs + 2, true) + 10.0
		for c in r.codes: var cc: Color = AirportCommon.CODE_COL[c]; UiKit.box(self, Rect2(x, h * 0.5 - 14, cw - 3, 28), cc.darkened(0.70), 4, cc, 1); UiKit.label(self, Rect2(x, h * 0.5 - 14, cw - 3, 28), str(c), fs, cc.lightened(0.35), UiKit.CENTER, true); x += cw
		x += 10.0; var t: String = r.wind; var tw := UiKit.width(t, fs)
		if t + r.sensor != last and x + tw + 30.0 < room:
			var a: float = float(t.left(3)) if t.left(3).is_valid_int() else -1.0; if a >= 0.0: var c := Vector2(x + 11, h * 0.5); var d := Vector2(0, 1).rotated(deg_to_rad(a)); PanelCommon.arrow(self, c - d * 11.0, c + d * 11.0, UiKit.ACCENT, 2.5, 7.0)
			x += 30.0; UiKit.label(self, Rect2(x, 0, tw + 4, h), t, fs, UiKit.TEXT); x += tw + 6.0
			if r.stuck: var q := "(%s)" % r.sensor; if x + UiKit.width(q, 20) < room: UiKit.label(self, Rect2(x, 0, 80, h), q, 20, UiKit.WARN); x += UiKit.width(q, 20) + 6.0
			last = t + r.sensor
		x += 14.0
	if warn != "": var q := Rect2(size.x - ww - 6, 6, ww, h - 12); UiKit.box(self, q, Color(col, 0.14), 5, Color(col, 0.75), 1); UiKit.label(self, q.grow_individual(-10, 0, -10, 0), warn, fs, col.lightened(0.25), UiKit.CENTER, true)
	elif room - x > 150.0: UiKit.tick(self, Vector2(size.x - 128, h * 0.5), 7.0, UiKit.GOOD, 3.0); UiKit.label(self, Rect2(size.x - 112, 0, 104, h), "All normal", 20, UiKit.DIM)
