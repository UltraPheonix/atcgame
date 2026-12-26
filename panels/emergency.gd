extends PanelCommon
## Crash alarm and emergency desk: the guarded alarm button, who is in trouble and with what, a checklist, and closing a runway.

const BTN := Rect2(14, 66, 282, 300)
const KIND := {
	"engine": ["Engine", ["Fire service called", "Runway kept free", "People and fuel asked", "Departures held", "Wind and runway given", "Stand and tow arranged"]],
	"medical": ["Medical", ["Ambulance asked for", "Priority to land", "Short taxi to the stand", "Kind of illness asked", "Stand free"]],
	"fuel": ["Fuel", ["Minutes of fuel asked", "Next to land", "Runway kept free", "Fire service called", "No go-around ahead"]],
	"gear": ["Gear", ["Low pass or go-around offered", "Holding height given", "Fire service called", "Runway kept free after landing", "Runway check after landing"]],
	"radio": ["Radio", ["Code 7600 seen", "Steady green light shown", "Runway kept free", "Guard frequency tried"]],
	"bird": ["Birds", ["Damage asked", "Fire service called", "Runway check ordered", "Others warned"]]}

var kind := "engine"
var ticks := {}                  ## "id:kind:index" -> bool
var lift := 0.0                  ## 0 cover shut .. 1 open
var _open := false
var _open_t := 0.0
var _press := 0.0
var _called := -999.0            ## Sim.time of the last alarm
var _seg: UiKit.Seg
var _close := {}                 ## pair -> Rocker
var _rows: Array = []            ## [[Aircraft, Rect2]]
var _boxes: Array = []           ## [Rect2] of the checklist

func build() -> void:
	_seg = UiKit.Seg.new(KIND.keys().map(func(k): return {"value": k, "label": KIND[k][0]}), kind, 20, 42.0); _seg.position = Vector2(312, 266); _seg.size = Vector2(474, 42); _seg.picked.connect(func(v): kind = v; queue_redraw()); add_child(_seg)
	PanelCommon.snug(_seg, 20, 474.0, 42.0)
	var y := 434.0
	for p in ["09L/27R", "09R/27L"]:
		var r := PanelCommon.Rocker.new(p, UiKit.ALERT, Vector2(258, 58)); r.position = Vector2(26, y); r.pressed.connect(toggle_closed.bind(p)); add_child(r); _close[p] = r; y += 66.0
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	Bus.emergency_started.connect(func(a, k): _show_kind(str(k)); if Game.selected == null and a != null: Game.select(a))
	Bus.selection_changed.connect(func(a): if a != null and a.emergency != "": _show_kind(a.emergency))

func fresh() -> void: ticks.clear(); _called = -999.0; _open = false

func _show_kind(k: String) -> void:
	if KIND.has(k): kind = k; tick(0.0)

func in_trouble() -> Array:
	var l := Sim.aircraft.filter(func(a): return a.emergency != "" or a.on_fire or a.phase == PH.CRASHED)
	l.sort_custom(func(a, b): return a.fuel_min < b.fuel_min)
	return l

func subject() -> Aircraft:
	var l := in_trouble()
	if Game.selected != null and Game.selected in l: return Game.selected
	return l[0] if not l.is_empty() else Game.selected

# ------------------------------------------------------------------ actions
func flip() -> void:
	_open = not _open; _open_t = 0.0; Bus.ui_sound.emit("switch"); queue_redraw()

func alarm() -> void:
	if not _open: return
	_press = 1.0; _called = Sim.time; Bus.ui_sound.emit("alarm"); var a := subject(); var ev = Sim.get("events"); var v = Sim.get("vehicles_mod")
	if ev != null and ev.has_method("alert_fire"): ev.alert_fire(a)
	elif v != null and v.has_method("respond") and a != null: v.respond(a)
	if a != null:
		for k in KIND: for i in KIND[k][1].size(): if KIND[k][1][i] == "Fire service called": ticks["%d:%s:%d" % [a.id, k, i]] = true
	Bus.toast.emit("Fire service called" + (" for " + a.callsign if a != null else ""), "warn"); tick(0.0)

func toggle_closed(p: String) -> void:
	PanelCommon.set_closed(p, PanelCommon.closed_reason(p) == ""); tick(0.0)

func trucks() -> String:
	var v = Sim.get("vehicles_mod")
	if v == null or not "list" in v: return "Called" if Sim.time - _called < 300.0 else "In the station"
	for t in v.list: if t.kind == "fire" and t.state == "respond": return "Fire trucks rolling"
	if v.has_method("trucks_ready") and v.trucks_ready(): return "Trucks in position"
	for t in v.list: if t.kind == "fire" and t.state == "return": return "Trucks going home"
	var f: AirportField = Game.field; var n := f.trucks_ready() if f != null else 3
	return "Fire station ready" if n == 3 else "%d of 3 fire engines ready" % n if n > 0 else "No fire engine is ready"

## Runways that nobody may use, and why: [[title, text]]. Debris and bird strikes tell their own story (sim/events.gd).
func closures() -> Array:
	var out := []; var ev = Sim.get("events"); var c: Dictionary = ev.current if ev != null and ev.get("current") is Dictionary else {}
	for p in ["09L/27R", "09R/27L"]:
		var why := PanelCommon.closed_reason(p); if why == "": continue
		if str(c.get("pair", "")) == p and str(c.get("text", "")) != "": why = str(c.text)
		out.append(["Runway %s is closed" % p, why[0].to_upper() + why.substr(1) + "."])
	return out

## Checklist items the systems can see for themselves.
func _known(a: Aircraft, item: String) -> bool:
	match item:
		"Fire service called": return trucks() in ["Fire trucks rolling", "Trucks in position"]
		"Code 7600 seen": return a.squawk == "7600"
		"Next to land": return a.approach_runway != "" and a.established
		"Steady green light shown": return a.emergency == "radio" and a.cleared_land
	return false

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		if e is InputEventMouseMotion: mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hot(e.position) else Control.CURSOR_ARROW
		return
	if BTN.has_point(e.position):
		accept_event()
		if _open and e.position.distance_to(_centre()) < 74.0: alarm()
		else: flip()
		return
	for q in _rows: if q[1].has_point(e.position): PanelCommon.pick(q[0]); _show_kind(q[0].emergency); accept_event(); return
	for i in _boxes.size():
		if _boxes[i].has_point(e.position):
			var a := subject(); var k := "%d:%s:%d" % [a.id if a != null else 0, kind, i]; ticks[k] = not ticks.get(k, false); Bus.ui_sound.emit("click"); queue_redraw(); accept_event(); return

func _hot(p: Vector2) -> bool: return BTN.has_point(p) or _rows.any(func(q): return q[1].has_point(p)) or _boxes.any(func(r): return r.has_point(p))
func _centre() -> Vector2: return BTN.position + Vector2(BTN.size.x * 0.5, 146)

func _process(d: float) -> void:
	super(d)
	if not visible_now(): return
	var want := 1.0 if _open else 0.0
	if lift != want: lift = move_toward(lift, want, d * 4.5); queue_redraw()
	if _press > 0.0: _press = maxf(0.0, _press - d * 3.0); queue_redraw()
	if _open: _open_t += d; if _open_t > 14.0: flip()

func tick(_d: float) -> void:
	_seg.value = kind
	for p in _close: var w := PanelCommon.closed_reason(p); _close[p].on = w != ""; _close[p].note = "Closed" if w != "" else "Open"
	queue_redraw()

# ------------------------------------------------------------------ painting
func paint() -> void:
	var l := in_trouble(); var hot := not l.is_empty()
	var fire := trucks(); title_bar("Crash alarm", fire, UiKit.ALERT if fire in ["Fire trucks rolling", "No fire engine is ready"] else (UiKit.WARN if fire == "Trucks in position" or fire.contains("of 3") else UiKit.DIM))
	_alarm_button()
	var c := Rect2(14, 378, 282, 208); UiKit.box(self, c, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(28, 384, 250, 40), "Close a runway", 22, UiKit.TEXT, UiKit.LEFT, true)
	var shut := closures(); var r := Rect2(308, 66, 478, 188); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.ALERT if hot else UiKit.WARN if not shut.is_empty() else UiKit.LINE, 2 if hot or not shut.is_empty() else 1); _rows.clear()
	if not hot and not shut.is_empty():
		var y := r.position.y + 10
		for q in shut:
			UiKit.label(self, Rect2(r.position.x + 18, y, r.size.x - 36, 34), q[0], 25, UiKit.WARN, UiKit.LEFT, true); y = para(Vector2(r.position.x + 18, y + 34), r.size.x - 36, q[1], 21 if shut.size() == 1 else 19, UiKit.TEXT, 1.25, 3) + 4
		if shut.size() == 1: UiKit.label(self, Rect2(r.position.x + 18, r.end.y - 40, r.size.x - 36, 34), "No aircraft in distress", 21, UiKit.DIM)
	elif not hot:
		UiKit.label(self, Rect2(r.position + Vector2(0, 50), Vector2(r.size.x, 40)), "No emergencies", 26, UiKit.DIM, UiKit.CENTER); UiKit.label(self, Rect2(r.position + Vector2(0, 92), Vector2(r.size.x, 34)), "Aircraft in distress are listed here", 21, UiKit.FAINT, UiKit.CENTER)
	for i in mini(l.size(), 2): _row(l[i], Rect2(r.position + Vector2(6, 6 + i * 88), Vector2(r.size.x - 12, 86)))
	if l.size() == 1:
		var y := para(r.position + Vector2(18, 98), r.size.x - 36, details(l[0]), 21, UiKit.TEXT, 1.25, 3)
		if not shut.is_empty() and y < r.end.y - 30: UiKit.label(self, Rect2(r.position.x + 18, r.end.y - 34, r.size.x - 36, 28), shut[0][0] if shut.size() == 1 else "Both runways are closed", 21, UiKit.WARN)
	if l.size() > 2: UiKit.label(self, Rect2(r.end.x - 90, r.position.y + 4, 80, 26), "+%d more" % (l.size() - 2), 20, UiKit.WARN, UiKit.RIGHT)
	_checklist(Rect2(308, 318, 478, 268))

## What the crew has told us, in words.
func details(a: Aircraft) -> String:
	var ev = Sim.get("events"); var c: Dictionary = ev.current if ev != null and ev.get("current") is Dictionary else {}
	if not c.is_empty() and c.get("ac") == a and str(c.get("text", "")) != "": return str(c.text) + "."
	return {"engine": "Lost an engine. Wants the shortest way back and a long runway.", "medical": "Somebody on board is seriously ill. Wants to land without delay.", "fuel": "Low on fuel. No delay and no go-around.",
		"gear": "Landing gear not confirmed down. May ask for a low pass or time to run the checklist.", "radio": "Cannot hear or speak. Show a light signal.", "bird": "Flew into birds. Damage unknown.", "hydraulic": "Trouble with the hydraulics. Needs a long runway and may not steer after landing."}.get(a.emergency, "On fire." if a.on_fire else "")

func _row(a: Aircraft, r: Rect2) -> void:
	_rows.append([a, r]); var on := a == Game.selected; var b := UiKit.blink(1.2)
	UiKit.box(self, r, Color(UiKit.ALERT, 0.20 if b else 0.11), 4, UiKit.ACCENT if on else Color(UiKit.ALERT, 0.5), 2 if on else 1); var x := r.position.x + 12
	UiKit.label(self, Rect2(x, r.position.y + 4, 170, 38), a.callsign, 28, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(x + 178, r.position.y + 4, r.size.x - 200, 38), "Crashed" if a.phase == PH.CRASHED else ("Fire, " if a.on_fire else "") + str(StripLogic.EMERG.get(a.emergency, a.emergency.capitalize())), 23, UiKit.ALERT.lightened(0.25), UiKit.RIGHT, true)
	var souls := "%d people" % (a.pax + (2 if a.pax < 50 else 6)); var fuel := "%d min fuel" % int(a.fuel_min) if a.fuel_min < 120.0 else "%d h fuel" % int(a.fuel_min / 60.0); var y := r.position.y + 46
	UiKit.label(self, Rect2(x, y, 118, 32), souls, 21, UiKit.TEXT); UiKit.label(self, Rect2(x + 134, y, 134, 32), fuel, 21, UiKit.ALERT.lightened(0.2) if a.fuel_min < 15.0 else UiKit.TEXT)
	UiKit.label(self, Rect2(x + 270, y, r.size.x - 294, 32), "on the ground" if a.on_ground else "%.0f nm, %s ft" % [Units.dist_nm(a.pos, Vector3.ZERO), PanelCommon.thousands(int(snappedf(a.alt(), 100.0)))], 21, UiKit.TEXT, UiKit.RIGHT)

func _checklist(r: Rect2) -> void:
	UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.LINE, 1); _boxes.clear(); var a := subject(); var items: Array = KIND[kind][1]
	for i in items.size():
		var q := Rect2(r.position + Vector2(8, 10 + i * 41), Vector2(r.size.x - 16, 40)); _boxes.append(q)
		var auto: bool = a != null and a.emergency != "" and _known(a, items[i]); var on: bool = auto or ticks.get("%d:%s:%d" % [a.id if a != null else 0, kind, i], false); var b := Rect2(q.position + Vector2(8, 7), Vector2(26, 26))
		UiKit.box(self, b, PanelCommon.WELL, 4, UiKit.GOOD if on else UiKit.LINE2, 2)
		if on: UiKit.tick(self, b.get_center(), 7.0, UiKit.GOOD, 3.0)
		UiKit.label(self, Rect2(q.position + Vector2(48, 0), Vector2(q.size.x - 60, 40)), items[i], 22, UiKit.DIM if on else UiKit.TEXT)

## A red mushroom button under a hinged, see-through cover with a hazard frame.
func _alarm_button() -> void:
	var r := BTN; UiKit.box(self, r, Color("1a1d1f"), 6, UiKit.LINE2, 1); var plate := Rect2(r.position + Vector2(26, 20), Vector2(r.size.x - 52, 238))
	draw_rect(plate, Color("d9a520")); var x := plate.position.x - 240.0
	draw_set_transform(Vector2.ZERO)
	while x < plate.end.x: # hazard stripes, clipped by hand to the plate
		var pts := PackedVector2Array([Vector2(x, plate.end.y), Vector2(x + 18, plate.end.y), Vector2(x + 18 + 238, plate.position.y), Vector2(x + 238, plate.position.y)])
		for g in Geometry2D.intersect_polygons(pts, PackedVector2Array([plate.position, Vector2(plate.end.x, plate.position.y), plate.end, Vector2(plate.position.x, plate.end.y)])): draw_colored_polygon(g, Color("16181a"))
		x += 36.0
	var well := plate.grow(-16); UiKit.box(self, well, Color("2a2f33"), 5, Color("0a0c0d"), 2)
	var c := _centre(); var rolling := trucks() == "Fire trucks rolling"; var lit := rolling and UiKit.blink(1.6); var dn := 5.0 * _press
	draw_circle(c + Vector2(0, 8), 72, Color(0, 0, 0, 0.45), true, -1.0, true); draw_circle(c, 70, Color("3b4147"), true, -1.0, true); draw_arc(c, 69, 0, TAU, 64, Color(1, 1, 1, 0.12), 2.0, true)
	var red := Color("c22a20") if not lit else Color("ff5240"); var o := c + Vector2(0, dn - 5)
	if lit: draw_circle(o, 84, Color(1, 0.3, 0.2, 0.16), true, -1.0, true)
	draw_circle(o + Vector2(0, 5), 56, red.darkened(0.5), true, -1.0, true); draw_circle(o, 56, red, true, -1.0, true); draw_circle(o, 47, red.lightened(0.07), true, -1.0, true); draw_arc(o, 50, PI * 1.12, PI * 1.88, 32, Color(1, 1, 1, 0.35), 3.0, true)
	UiKit.label(self, Rect2(o - Vector2(50, 30), Vector2(100, 32)), "CRASH", 24, Color.WHITE, UiKit.CENTER, true); UiKit.label(self, Rect2(o - Vector2(50, 2), Vector2(100, 30)), "ALARM", 22, Color.WHITE, UiKit.CENTER, true)
	# the cover swings up around its top edge
	var k := cos(lift * PI * 0.55); var top := well.position.y + 2; var h := (well.size.y - 4) * k
	var cov := Rect2(well.position.x + 4, top if h >= 0.0 else top + h, well.size.x - 8, absf(h))
	if cov.size.y > 3.0:
		UiKit.box(self, cov, Color(0.75, 0.88, 0.95, 0.13 if h > 0 else 0.22), 6, Color(0.85, 0.94, 1.0, 0.55), 2)
		if h > 60.0:
			draw_line(cov.position + Vector2(18, 14), cov.position + Vector2(60, 14), Color(1, 1, 1, 0.35), 3.0, true); draw_colored_polygon(PackedVector2Array([cov.position + Vector2(20, cov.size.y * 0.75), cov.position + Vector2(76, 26), cov.position + Vector2(100, 26), cov.position + Vector2(34, cov.size.y * 0.8)]), Color(1, 1, 1, 0.05))
			UiKit.box(self, Rect2(cov.get_center().x - 36, cov.end.y - 16, 72, 12), Color(0.85, 0.94, 1.0, 0.45), 4)
	for s in [-1.0, 1.0]: UiKit.box(self, Rect2(well.get_center().x + s * 70 - 14, top - 7, 28, 11), Color("6b757d"), 3)
	var a := subject(); var t := "Lift the cover" if lift < 0.5 else ("Press for " + a.callsign if a != null else "Press to call"); if rolling: t = trucks()
	UiKit.label(self, Rect2(r.position.x + 8, r.end.y - 38, r.size.x - 16, 32), t, 21, UiKit.WARN if rolling else UiKit.DIM, UiKit.CENTER)
