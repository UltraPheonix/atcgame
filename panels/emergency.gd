extends PanelCommon
## Crash alarm and emergency desk: the guarded alarm button, who is in trouble, what is known about them, and closing a runway.
## It never says what to do. What a crew has not told is "Not known yet" until somebody asks.

const BTN := Rect2(14, 66, 282, 300)
const FACTS := Rect2(308, 266, 478, 320)

var lift := 0.0                  ## 0 cover shut .. 1 open
var _open := false
var _open_t := 0.0
var _press := 0.0
var _called := -999.0            ## Sim.time of the last alarm
var _close := {}                 ## pair -> Rocker
var _rows: Array = []            ## [[Aircraft, Rect2]]

func build() -> void:
	var y := 434.0
	for p in ["09L/27R", "09R/27L"]:
		var r := PanelCommon.Rocker.new(p, UiKit.ALERT, Vector2(258, 58)); r.position = Vector2(26, y); r.pressed.connect(toggle_closed.bind(p)); add_child(r); _close[p] = r; y += 66.0
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	Bus.emergency_started.connect(func(a, _k): if Game.selected == null and a != null: Game.select(a))

func fresh() -> void: _called = -999.0; _open = false

func in_trouble() -> Array:
	var l := Sim.aircraft.filter(func(a): return PanelCommon.sos(a) or a.on_fire or a.phase == PH.CRASHED)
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
	_press = 1.0; _called = Sim.time; Bus.ui_sound.emit("alarm"); var a := subject(); var said: String = Sim.alert_rescue(a) if Sim.has_method("alert_rescue") else ""
	Bus.toast.emit("Fire station: " + said if said != "" else "Fire service called", "warn"); tick(0.0)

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

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		if e is InputEventMouseMotion: mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hot(e.position) else Control.CURSOR_ARROW
		return
	if BTN.has_point(e.position):
		accept_event()
		if _open and e.position.distance_to(_centre()) < 74.0: alarm()
		else: flip()
		return
	for q in _rows: if q[1].has_point(e.position): PanelCommon.pick(q[0]); accept_event(); return

func _hot(p: Vector2) -> bool: return BTN.has_point(p) or _rows.any(func(q): return q[1].has_point(p))
func _centre() -> Vector2: return BTN.position + Vector2(BTN.size.x * 0.5, 146)

func _process(d: float) -> void:
	super(d)
	if not visible_now(): return
	var want := 1.0 if _open else 0.0
	if lift != want: lift = move_toward(lift, want, d * 4.5); queue_redraw()
	if _press > 0.0: _press = maxf(0.0, _press - d * 3.0); queue_redraw()
	if _open: _open_t += d; if _open_t > 14.0: flip()

func tick(_d: float) -> void:
	for p in _close: var w := PanelCommon.closed_reason(p); _close[p].on = w != ""; _close[p].note = "Closed" if w != "" else "Open"
	again()

# ------------------------------------------------------------------ painting
## Everything the page shows, put together once; what is below draws only from it.
func find() -> Variant:
	var l := in_trouble(); var a := subject(); var fire := trucks(); var rolling := fire == "Fire trucks rolling"
	return {"clock": UiKit.clock(), "n": l.size(), "fire": fire, "rolling": rolling, "lit": rolling and UiKit.blink(1.6), "lift": lift, "press": _press, "shut": closures(), "rows": l.slice(0, 2).map(_facts), "details": details(l[0]) if l.size() == 1 else "",
		"call": a.callsign if a != null else "", "table": known(a) if a != null else station()}
func look() -> Variant: return found()
func paint() -> void:
	var f: Dictionary = found(); var hot: bool = f.n > 0
	var fire: String = f.fire; title_bar("Crash alarm", fire, UiKit.ALERT if fire in ["Fire trucks rolling", "No fire engine is ready"] else (UiKit.WARN if fire == "Trucks in position" or fire.contains("of 3") else UiKit.DIM))
	_alarm_button(f)
	var c := Rect2(14, 378, 282, 208); UiKit.box(self, c, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(28, 384, 250, 40), "Close a runway", 22, UiKit.TEXT, UiKit.LEFT, true)
	var shut: Array = f.shut; var r := Rect2(308, 66, 478, 188); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.ALERT if hot else UiKit.WARN if not shut.is_empty() else UiKit.LINE, 2 if hot or not shut.is_empty() else 1); _rows.clear()
	if not hot and not shut.is_empty():
		var y := r.position.y + 10
		for q in shut:
			UiKit.label(self, Rect2(r.position.x + 18, y, r.size.x - 36, 34), q[0], 25, UiKit.WARN, UiKit.LEFT, true); y = para(Vector2(r.position.x + 18, y + 34), r.size.x - 36, q[1], 21 if shut.size() == 1 else 19, UiKit.TEXT, 1.25, 3) + 4
		if shut.size() == 1: UiKit.label(self, Rect2(r.position.x + 18, r.end.y - 40, r.size.x - 36, 34), "No aircraft in distress", 21, UiKit.DIM)
	elif not hot:
		UiKit.label(self, Rect2(r.position + Vector2(0, 50), Vector2(r.size.x, 40)), "No emergencies", 26, UiKit.DIM, UiKit.CENTER); UiKit.label(self, Rect2(r.position + Vector2(0, 92), Vector2(r.size.x, 34)), "Aircraft in distress are listed here", 21, UiKit.FAINT, UiKit.CENTER)
	for i in f.rows.size(): _row(f.rows[i], Rect2(r.position + Vector2(6, 6 + i * 88), Vector2(r.size.x - 12, 86)))
	if f.n == 1:
		var y := para(r.position + Vector2(18, 98), r.size.x - 36, f.details, 21, UiKit.TEXT, 1.25, 3)
		if not shut.is_empty() and y < r.end.y - 30: UiKit.label(self, Rect2(r.position.x + 18, r.end.y - 34, r.size.x - 36, 28), shut[0][0] if shut.size() == 1 else "Both runways are closed", 21, UiKit.WARN)
	if f.n > 2: UiKit.label(self, Rect2(r.end.x - 90, r.position.y + 4, 80, 26), "+%d more" % (f.n - 2), 20, UiKit.WARN, UiKit.RIGHT)
	_table(FACTS, "What is known" if f.call != "" else "Fire station", f.call, f.table)

## What the crew has told us, in words.
func details(a: Aircraft) -> String:
	var ev = Sim.get("events"); var c: Dictionary = ev.current if ev != null and ev.get("current") is Dictionary else {}
	if not c.is_empty() and c.get("ac") == a and str(c.get("text", "")) != "": return str(c.text) + "."
	return {"engine": "An engine has failed.", "medical": "Somebody on board is very ill.", "fuel": "It is low on fuel.", "gear": "The landing gear may not be down.", "radio": "It cannot hear or speak.",
		"bird": "It flew into birds. Nobody knows the damage yet.", "hydraulic": "It is hard to steer and the brakes are weak."}.get(a.emergency, "On fire." if a.on_fire else "")

## [[caption, text]] about one plane: first what the crew has said ("" = nobody has asked), then the flight plan and the radar.
func known(a: Aircraft) -> Array:
	var out := PanelCommon.crew(a).map(func(q): return [q.cap, q.val]); var where := "On the ground" if a.on_ground else place(a)
	if a.phase == PH.CRASHED: var p := Airport.pair_of(a.pos, 70.0); out = [["Place", "On runway " + p if p != "" else "Beside the runways"]]
	elif a.emergency == "radio" and PanelCommon.sos(a): out = [["Radio", "Silent, it sends the code %s" % a.squawk], ["Last told", last_told(a)], ["Now", where]]
	elif out.is_empty(): out = ([["On board", "%d people, %s" % [Sim.events.stories.souls(a), Sim.events.stories.fuel_words(a)]]] if PanelCommon.sos(a) and Sim.events != null else []) + [["Now", where]]      # a plane of the boss has no story of its own: his Tower has asked for him
	var arr := a.is_arrival; var city := PanelCommon.city(a.origin, a.origin_name) if arr else PanelCommon.city(a.destination, a.dest_name); var rw := a.approach_runway if a.approach_runway != "" else a.assigned_runway
	out.append(["Plane", str(AircraftTypes.get_type(a.type).name) + (", %s %s" % ["from" if arr else "to", city] if city != "" else "")])
	if rw != "" and a.phase != PH.CRASHED: out.append(["Runway", rw + (", cleared to land" if a.cleared_land else ", cleared for takeoff" if a.cleared_takeoff else "")])
	if out.size() < 6 and a.stand != "": out.append(["Stand", a.stand])
	if out.size() < 6: out.append(["Talks to", PanelCommon.desk_name(a.controller).capitalize()])
	return out

func place(a: Aircraft) -> String: return "%.0f miles out, %s ft" % [Units.dist_nm(a.pos, Vector3.ZERO), PanelCommon.thousands(int(snappedf(a.alt(), 100.0)))]
## A crew that hears nothing does what it was told last.
func last_told(a: Aircraft) -> String:
	var l: PackedStringArray = []
	if a.cleared_land: l.append("land")
	if a.approach_runway != "" and not a.cleared_land: l.append("approach " + a.approach_runway)
	if a.approach_runway == "" and a.asg_heading >= 0.0: l.append("heading " + Units.hdg3(a.asg_heading))
	if a.approach_runway == "" and a.asg_alt > 0.0: l.append(PanelCommon.alt_text(a.asg_alt) + ("" if a.asg_alt >= 18000.0 else " ft"))
	return "Nothing yet" if l.is_empty() else l[0].left(1).to_upper() + ", ".join(l).substr(1)

## While nobody is in trouble: the fire engines, and for what they are enough.
func station() -> Array:
	var f: AirportField = Game.field; var out := []
	if f != null:
		for i in f.trucks.size(): var t: Dictionary = f.trucks[i]; out.append(["Engine %d" % (i + 1), {"station": "In the station, tanks full", "out": "On the way", "refill": "Fills its tanks", "fault": "Broken, in the workshop"}.get(t.state, "In the station")])
		out.append(["Fire cover", "Category %d" % f.fire_category()]); var big: Aircraft = null
		for a: Aircraft in Sim.aircraft: if a.phase != PH.ARRIVED and (big == null or a.perf().len > big.perf().len): big = a
		if big != null: out.append(["Largest plane", "%s, category %d" % [AircraftTypes.get_type(big.type).name, AirportField.category_needed(big.perf().len)]])
	else: out.append(["Engines", trucks()])
	out.append(["Wind", PanelCommon.mean_wind()]); return out

func _facts(a: Aircraft) -> Dictionary:
	return {"ac": a, "on": a == Game.selected, "blink": UiKit.blink(1.2), "call": a.callsign, "what": "Crashed" if a.phase == PH.CRASHED else ("Fire, " if a.on_fire else "") + str(StripLogic.EMERG.get(a.emergency, a.emergency.capitalize())), "where": "On the ground" if a.on_ground else place(a), "with": "with " + PanelCommon.desk_name(a.controller) if a.phase != PH.CRASHED else ""}
func _row(q: Dictionary, r: Rect2) -> void:
	_rows.append([q.ac, r]); var on: bool = q.on; var b: bool = q.blink
	UiKit.box(self, r, Color(UiKit.ALERT, 0.20 if b else 0.11), 4, UiKit.ACCENT if on else Color(UiKit.ALERT, 0.5), 2 if on else 1); var x := r.position.x + 12
	UiKit.label(self, Rect2(x, r.position.y + 4, 170, 38), q.call, 28, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(x + 178, r.position.y + 4, r.size.x - 200, 38), q.what, 23, UiKit.ALERT.lightened(0.25), UiKit.RIGHT, true)
	var y := r.position.y + 46
	UiKit.label(self, Rect2(x, y, 256, 32), q.where, 21, UiKit.TEXT); UiKit.label(self, Rect2(x + 262, y, r.size.x - 286, 32), q.with, 21, UiKit.TEXT, UiKit.RIGHT)

## A card with one fact on each line. Long ones take two lines, and the lines share the height, so the card is never half empty.
func _table(r: Rect2, head: String, side: String, rows: Array) -> void:
	UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(r.position + Vector2(14, 6), Vector2(290, 40)), head, 22, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(r.end.x - 170, r.position.y + 6, 156, 40), side, 21, UiKit.DIM, UiKit.RIGHT)
	var w := r.size.x - 158.0; var y := r.position.y + 48.0; var lines := rows.map(func(q): return UiKit.wrap(q[1], w, 21).slice(0, 2)); var need := 0.0
	for l in lines: need += 36.0 if l.size() < 2 else 58.0
	var more := clampf((r.end.y - 4.0 - y - need) / maxf(rows.size(), 1.0), 0.0, 12.0)
	for i in rows.size():
		var l: Array = lines[i]; var h := (36.0 if l.size() < 2 else 58.0) + more
		if y + h > r.end.y: break
		UiKit.hline(self, r.position.x + 1, r.end.x - 1, y); UiKit.label(self, Rect2(r.position.x + 14, y, 124, h), rows[i][0], 20, UiKit.DIM)
		if rows[i][1] == "": UiKit.label(self, Rect2(r.position.x + 144, y, w, h), "Not known yet", 21, UiKit.DIM)
		for k in l.size(): UiKit.label(self, Rect2(r.position.x + 144, y + (0.0 if l.size() < 2 else more * 0.5 + 2.0 + k * 27.0), w, h if l.size() < 2 else 27.0), l[k], 21, UiKit.TEXT)
		y += h

## A red mushroom button under a hinged, see-through cover with a hazard frame.
func _alarm_button(f: Dictionary) -> void:
	var r := BTN; UiKit.box(self, r, Color("1a1d1f"), 6, UiKit.LINE2, 1); var plate := Rect2(r.position + Vector2(26, 20), Vector2(r.size.x - 52, 238))
	draw_rect(plate, Color("d9a520")); var x := plate.position.x - 240.0
	draw_set_transform(Vector2.ZERO)
	while x < plate.end.x: # hazard stripes, clipped by hand to the plate
		var pts := PackedVector2Array([Vector2(x, plate.end.y), Vector2(x + 18, plate.end.y), Vector2(x + 18 + 238, plate.position.y), Vector2(x + 238, plate.position.y)])
		for g in Geometry2D.intersect_polygons(pts, PackedVector2Array([plate.position, Vector2(plate.end.x, plate.position.y), plate.end, Vector2(plate.position.x, plate.end.y)])): draw_colored_polygon(g, Color("16181a"))
		x += 36.0
	var well := plate.grow(-16); UiKit.box(self, well, Color("2a2f33"), 5, Color("0a0c0d"), 2)
	var c := _centre(); var rolling: bool = f.rolling; var lit: bool = f.lit; var dn: float = 5.0 * f.press
	draw_circle(c + Vector2(0, 8), 72, Color(0, 0, 0, 0.45), true, -1.0, true); draw_circle(c, 70, Color("3b4147"), true, -1.0, true); draw_arc(c, 69, 0, TAU, 64, Color(1, 1, 1, 0.12), 2.0, true)
	var red := Color("c22a20") if not lit else Color("ff5240"); var o := c + Vector2(0, dn - 5)
	if lit: draw_circle(o, 84, Color(1, 0.3, 0.2, 0.16), true, -1.0, true)
	draw_circle(o + Vector2(0, 5), 56, red.darkened(0.5), true, -1.0, true); draw_circle(o, 56, red, true, -1.0, true); draw_circle(o, 47, red.lightened(0.07), true, -1.0, true); draw_arc(o, 50, PI * 1.12, PI * 1.88, 32, Color(1, 1, 1, 0.35), 3.0, true)
	UiKit.label(self, Rect2(o - Vector2(50, 30), Vector2(100, 32)), "CRASH", 24, Color.WHITE, UiKit.CENTER, true); UiKit.label(self, Rect2(o - Vector2(50, 2), Vector2(100, 30)), "ALARM", 22, Color.WHITE, UiKit.CENTER, true)
	# the cover swings up around its top edge
	var k := cos(f.lift * PI * 0.55); var top := well.position.y + 2; var h := (well.size.y - 4) * k
	var cov := Rect2(well.position.x + 4, top if h >= 0.0 else top + h, well.size.x - 8, absf(h))
	if cov.size.y > 3.0:
		UiKit.box(self, cov, Color(0.75, 0.88, 0.95, 0.13 if h > 0 else 0.22), 6, Color(0.85, 0.94, 1.0, 0.55), 2)
		if h > 60.0:
			draw_line(cov.position + Vector2(18, 14), cov.position + Vector2(60, 14), Color(1, 1, 1, 0.35), 3.0, true); draw_colored_polygon(PackedVector2Array([cov.position + Vector2(20, cov.size.y * 0.75), cov.position + Vector2(76, 26), cov.position + Vector2(100, 26), cov.position + Vector2(34, cov.size.y * 0.8)]), Color(1, 1, 1, 0.05))
			UiKit.box(self, Rect2(cov.get_center().x - 36, cov.end.y - 16, 72, 12), Color(0.85, 0.94, 1.0, 0.45), 4)
	for s in [-1.0, 1.0]: UiKit.box(self, Rect2(well.get_center().x + s * 70 - 14, top - 7, 28, 11), Color("6b757d"), 3)
	var t: String = f.fire if rolling else "Lift the cover" if f.lift < 0.5 else ("Press for " + f.call if f.call != "" else "Press to call")
	UiKit.label(self, Rect2(r.position.x + 8, r.end.y - 38, r.size.x - 16, 32), t, 21, UiKit.WARN if rolling else UiKit.DIM, UiKit.CENTER)
