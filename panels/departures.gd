extends PanelCommon
## Departures: the four ways out of the airport as a small map with everybody who flies there now, and below it who leaves next, with the route, the time of
## the take-off and what is still missing. The metal under it: a knob that walks through the flights, which way out, which part of the trip, rain, and a hold.

const Coast := preload("res://panels/radar_coast.gd")
const Flow := preload("res://tower/interior/flow.gd")
const Turnaround := preload("res://tower/interior/ramp_list.gd")
const MAP_H := 420.0
const RADIUS := 172.0                ## px from the airport to the end of the ways out
const REACH := 39.0                  ## miles, the same
const WAYS := {"SALTY": "north", "EMBER": "east", "DUNES": "south", "WESTN": "west"}
const GATE := [Aircraft.Phase.PARKED]
const MOVING := [Aircraft.Phase.PUSHBACK, Aircraft.Phase.TAXI_OUT, Aircraft.Phase.HOLD_SHORT, Aircraft.Phase.LINED_UP, Aircraft.Phase.TAKEOFF_ROLL]

var way := ""                        ## a fix of Airport.DEP_FIXES, "" = all four
var show := "all"                    ## "all", "gate", "moving", "air"
var rain := true
var says := ""
var list := []                       ## the flights of the list, next one first
var rows := []
var tags := KitLabels.new()
var _says_t := 0.0
var _hot := 0
var _coast := []                     ## the shore in pixels, made once
var _shore := PackedVector2Array()   ## the part of it inside the rings, two points for every line

func build() -> void:
	rate = 0.25; mouse_exited.connect(func(): _hot = 0; tick(0.0)); Bus.selection_changed.connect(func(_a): tick(0.0))
	for line: Array in Coast.LINES:
		var pts := PackedVector2Array()
		for k in range(0, line.size(), 2): pts.append(px(Vector2(line[k], line[k + 1])))
		_coast.append(pts)
func fresh() -> void: says = ""; way = ""; show = "all"

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	return [
		{"kind": "list", "id": "pick", "text": "Turn: next flight", "write": step, "press": func(): if not list.is_empty(): PanelCommon.pick(list[0])},
		{"kind": "turn", "id": "way", "text": "Way out", "names": ["All", "N", "E", "S", "W"], "values": ["", "SALTY", "EMBER", "DUNES", "WESTN"], "read": func(): return way, "write": func(v): way = v; tick(0.0)},
		{"kind": "turn", "id": "show", "text": "Show", "names": ["All", "Gate", "Taxi", "Air"], "values": ["all", "gate", "moving", "air"], "read": func(): return show, "write": func(v): show = v; tick(0.0)},
		{"kind": "switch", "id": "rain", "text": "Rain", "read": func(): return rain, "write": func(v): rain = v; tick(0.0)},
		{"kind": "key", "id": "hold", "text": "Hold|5 min", "say": "hold the chosen flight at its gate for 5 minutes, or let it go", "press": hold, "lamp": func(): return "wait" if Game.selected != null and Turnaround.holds.has(Game.selected.id) else ""}]

func tell(t: String, good := true) -> void: says = t; _says_t = 6.0; UiKit.click("confirm" if good else "error"); tick(0.0)
func step(by: int) -> void:
	if list.is_empty(): return
	var i := list.find(Game.selected); PanelCommon.pick(list[posmod(i + by, list.size()) if i >= 0 else (0 if by > 0 else list.size() - 1)])
func hold() -> void:
	var a := Game.selected
	if a == null or a.is_arrival or a.phase != PH.PARKED: tell("Choose a flight at a gate first", false)
	elif Turnaround.holds.has(a.id): Turnaround.release(a); tell("%s may leave again" % a.callsign)
	elif a.request == &"PUSH": tell("%s has asked Ground already" % a.callsign, false)
	else: Turnaround.hold(a); tell("%s waits 5 minutes more" % a.callsign)

# ------------------------------------------------------------------ who leaves
static func leaving() -> Array:
	return Sim.aircraft.filter(func(a): return not a.is_arrival and not a.phase in [PH.CRASHED, PH.ARRIVED, PH.GO_AROUND] and (a.on_ground or a.phase == PH.CLIMB))
static func fix_of(a: Aircraft) -> String:
	if Airport.DEP_FIXES.has(a.fix): return a.fix
	for k in Airport.DEP_FIXES: if Airport.DEP_FIXES[k].sid == a.sid: return k
	return ""
## Seconds until it leaves the ground, for the order; those in the air come after everybody else.
static func off_at(a: Aircraft) -> float:
	var t := Flow.takeoff_eta(a); return t if t >= 0.0 else 1e5 + Units.dist_nm(a.pos, Vector3.ZERO)

func _part(a: Aircraft) -> String: return "gate" if a.phase in GATE else "moving" if a.phase in MOVING else "air"

func tick(d: float) -> void:
	_says_t -= d; if _says_t <= 0.0: says = ""
	list = leaving().filter(func(a): return (way == "" or fix_of(a) == way) and (show == "all" or _part(a) == show))
	var key := {}; for a in list: key[a.id] = (-1e6 if PanelCommon.sos(a) else 0.0) + off_at(a)
	list.sort_custom(func(a, b): return key[a.id] < key[b.id]); again()

func look() -> Variant:
	var l := [UiKit.clock_s(), way, show, rain, says, _hot, Game.selected.id if Game.selected != null else 0]
	for a in list.slice(0, 8): l.append(cells(a))
	for a in leaving(): if not a.on_ground: l.append(Vector2i(_at(a)))
	for k in WAYS: l.append(_way(k))
	return l

# ------------------------------------------------------------------ the page
func px(nm: Vector2) -> Vector2: return Vector2(size.x * 0.5, UiKit.TOP_H + MAP_H * 0.5) + Vector2(nm.x, -nm.y) * RADIUS / REACH
func _at(a: Aircraft) -> Vector2: return px(Vector2(a.pos.x, -a.pos.z) / Units.M_PER_NM)

## [how many wait for this way out, time of the next one, how many are flying it, a storm on the way]
func _way(k: String) -> Array:
	var l := leaving().filter(func(a): return fix_of(a) == k); var ground := l.filter(func(a): return a.on_ground); var best := 1e9
	for a in ground: best = minf(best, off_at(a))
	return [ground.size(), clock_at(Sim.time + best) if best < 1e8 else "", l.size() - ground.size(), _storm(k)]

static func _cells_of_rain() -> Array:
	var w: Variant = Sim.weather; return w.cells() if w != null and w.has_method("cells") else []
static func _storm(k: String) -> bool:
	var e: Vector2 = Airport.FIXES[k]
	for c in _cells_of_rain():
		if c.kind == "wide" or float(c.strength) < 0.5: continue
		var p := Vector2(c.pos.x, -c.pos.z) / Units.M_PER_NM
		if Geometry2D.get_closest_point_to_segment(p, e.normalized() * 4.0, e).distance_to(p) < float(c.radius_nm): return true
	return false

func paint() -> void:
	var l := leaving(); var n := {"gate": 0, "moving": 0, "air": 0}; for a in l: n[_part(a)] += 1
	if says != "": UiKit.top(self, size.x, "Departures", says, 1.0, UiKit.ON)
	else: UiKit.top(self, size.x, "Departures", "%d at the gates, %d moving, %d in the air" % [n.gate, n.moving, n.air])
	_map(); var y := UiKit.TOP_H + MAP_H; rows.clear()
	UiKit.headline(self, y, size.x, "Next to leave" if show != "air" else "On the way", ("to the " + WAYS[way]) if way != "" else "", str(list.size()) if list.size() > 1 else ("nobody" if list.is_empty() else "")); y += UiKit.BAY_H
	var room := int((size.y - y + 2.0) / UiKit.STRIP_H); var h := (size.y - y) / room
	for i in mini(room, list.size()):
		var a: Aircraft = list[i]; var r := Rect2(0, y, size.x, h); rows.append([r, a]); UiKit.row(self, r, cells(a), {"fit": 760.0, "side": "dep" if not PanelCommon.sos(a) else UiKit.BAD, "on": a == Game.selected, "hot": _hot == a.id}); y += h
	if list.is_empty(): UiKit.label(self, Rect2(18, y, size.x - 36, 82), "Nobody on this way. Turn the metal knobs to see more", UiKit.S_FACT, UiKit.DIM)

static func cells(a: Aircraft) -> Array:
	var out := [{"head": true, "w": 206, "val": a.callsign, "cap": "to " + PanelCommon.city(a.destination, a.dest_name)}, {"w": 128, "cap": "Route", "val": a.sid if a.sid != "" else (a.fix if a.fix != "" else "free")}]
	var slot := TakeoffSlots.words(a); if not slot.is_empty(): out[1].merge({"cap": slot[0], "val": slot[1], "wait": slot[2]}, true)
	var t := Flow.takeoff_eta(a); out.append({"w": 118, "cap": "Takes off" if t >= 0.0 else "Took off", "val": clock_at(Sim.time + t) if t >= 0.0 else (clock_at(float(a.tags.airborne_time)) if a.tags.has("airborne_time") else "in the air")})
	if PanelCommon.sos(a): out.append({"cap": trouble(a), "val": "Needs help", "bad": true}); return out
	match a.phase:
		PH.PARKED:
			if a.request == &"CLEARANCE": out.append({"cap": "Asks for its route", "val": UiKit.mmss(waited(a)), "wait": true})
			elif a.request == &"PUSH": out.append({"cap": "Wants to push back", "val": "Asks Ground"})
			elif Turnaround.holds.has(a.id): out.append({"cap": "Gate %s" % a.stand, "val": "Held 5 min", "col": UiKit.WAIT})
			else: out.append({"cap": "Gate %s" % a.stand, "val": "Has its route" if a.has_clearance else "Not called yet", "col": UiKit.GO if a.has_clearance else UiKit.TEXT})
		PH.PUSHBACK: out.append({"cap": "Now", "val": "Pushing back"})
		PH.TAXI_OUT: out.append({"cap": "Now", "val": "Taxiing"})
		PH.HOLD_SHORT: out.append({"cap": "At the runway", "val": "Entering" if a.luaw or a.cleared_takeoff else "Waits"})
		PH.LINED_UP: out.append({"cap": "On the runway", "val": "May go" if a.cleared_takeoff else "Waits"})
		PH.TAKEOFF_ROLL: out.append({"cap": "Now", "val": "Taking off"})
		_: out.append({"cap": "In the air, " + desk_name(a.controller), "val": StripLogic.feet(a.alt())})
	return out

func _map() -> void:
	var box := Rect2(0, UiKit.TOP_H, size.x, MAP_H); var o := px(Vector2.ZERO); var ring := Rect2(o - Vector2.ONE * (RADIUS + 14.0), Vector2.ONE * (RADIUS + 14.0) * 2.0)
	draw_circle(o, RADIUS + 6.0, UiKit.UP, true, -1.0, true)
	if rain:
		for c in _cells_of_rain():
			if float(c.strength) < 0.15: continue
			var p := px(Vector2(c.pos.x, -c.pos.z) / Units.M_PER_NM); var r: float = float(c.radius_nm) * RADIUS / REACH
			if p.distance_to(o) + r > RADIUS + 6.0: r = minf(r, RADIUS + 6.0 - p.distance_to(o))
			if r < 3.0: continue
			var col := UiKit.WAIT if float(c.strength) >= 0.5 and c.kind != "wide" else UiKit.DEP
			for i in 3: draw_circle(p, r * (1.0 - i * 0.28), Color(col, 0.09), true, -1.0, true)
	if _shore.is_empty():
		for pts: PackedVector2Array in _coast:
			for i in pts.size() - 1: if pts[i].distance_to(o) < RADIUS and pts[i + 1].distance_to(o) < RADIUS: _shore.append(pts[i]); _shore.append(pts[i + 1])
	if not _shore.is_empty(): draw_multiline(_shore, UiKit.M_WATER, 1.5, true)
	for i in [1, 2, 3]: draw_arc(o, i * 10.0 * RADIUS / REACH, 0, TAU, 64, UiKit.M_RING, 1.5, true); UiKit.label(self, Rect2(o.x + 5, o.y - i * 10.0 * RADIUS / REACH + 2, 30, 18), str(i * 10), 17, UiKit.M_RING_NO)
	draw_arc(o, RADIUS + 6.0, 0, TAU, 72, UiKit.LINE2, 2.0, true); draw_line(o - Vector2(7, 0), o + Vector2(7, 0), UiKit.TEXT, 4.0)
	var sel := fix_of(Game.selected) if Game.selected != null and not Game.selected.is_arrival else ""
	for k: String in WAYS:
		var e := px(Airport.FIXES[k]); var d := (e - o).normalized(); var on := k == sel or k == way; var col := UiKit.ON if on else (Color(UiKit.DEP, 0.65) if way == "" else UiKit.LINE2)
		UiKit.dash(self, PackedVector2Array([o + d * 14.0, e - d * 8.0]), col, 2.5 if on else 2.0, 9.0, 6.0); UiKit.tri(self, e, 8.0, rad_to_deg(atan2(d.x, -d.y)), col)
		_way_words(k, box, col if on else UiKit.TEXT)
	tags.begin(); var solid := []
	for k in WAYS: solid.append([Rect2(px(Airport.FIXES[k]), Vector2.ZERO).grow(12.0), 8.0])
	for i in [1, 2, 3]: solid.append([Rect2(o.x + 5, o.y - i * 10.0 * RADIUS / REACH + 2, 24, 18), 24.0])      # the miles on the rings
	for a in leaving():
		if a.on_ground: continue
		var p := _at(a); if p.distance_to(o) > RADIUS + 4.0: continue
		var on: bool = a == Game.selected; var c: Color = UiKit.BAD if PanelCommon.sos(a) else UiKit.DEP
		UiKit.plane(self, p, a.track, c, 22.0, a.type); if on: draw_arc(p, 16.0, 0, TAU, 32, UiKit.ON, 2.0, true)
		tags.add(a.id, p, a.callsign, "" if not PanelCommon.sos(a) else trouble(a), c, {"on": on, "r": 11.0})
	tags.solve(ring, 9.0, solid, [18.0, 34.0, 54.0]); tags.draw(self)

## What is written beside the end of a way out: its name, who waits, who flies it, and a storm.
func _way_words(k: String, box: Rect2, col: Color) -> void:
	var w := _way(k); var e := px(Airport.FIXES[k]); var a := UiKit.LEFT; var r: Rect2
	match k:
		"SALTY": r = Rect2(e.x + 34, box.position.y + 12, 250, 84)
		"DUNES": r = Rect2(e.x + 34, box.end.y - 90, 250, 84)
		"EMBER": r = Rect2(box.end.x - 214, e.y - 42, 200, 84); a = UiKit.RIGHT      # beside the end of its arrow
		_: r = Rect2(16, e.y - 42, 200, 84)
	if k in ["SALTY", "DUNES"]: r.position.x = box.end.x - 214; r.size.x = 200; a = UiKit.RIGHT
	UiKit.label(self, Rect2(r.position, Vector2(r.size.x, 28)), "%s %s" % [Airport.DEP_FIXES[k].sid, WAYS[k]], 21, col, a, true)
	UiKit.label(self, Rect2(r.position + Vector2(0, 28), Vector2(r.size.x, 26)), "%d to go%s" % [w[0], ", next " + w[1] if w[1] != "" else ""] if w[0] > 0 else "nobody waits", 19, UiKit.DIM, a)
	UiKit.label(self, Rect2(r.position + Vector2(0, 54), Vector2(r.size.x, 26)), "Storm on the way" if w[3] else ("%d flying there" % w[2] if w[2] > 0 else ""), 19, UiKit.WAIT if w[3] else UiKit.DIM, a)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := 0
		for r in rows: if r[0].has_point(e.position): h = r[1].id
		if h != _hot: _hot = h; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != 0 else Control.CURSOR_ARROW; tick(0.0)
	elif e is InputEventMouseButton and e.pressed:
		accept_event()
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: step(-1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: step(1)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			for r in rows: if r[0].has_point(e.position): PanelCommon.pick(r[1]); Bus.ui_sound.emit("strip"); return
			var o := px(Vector2.ZERO)
			if e.position.y < UiKit.TOP_H + MAP_H and e.position.distance_to(o) < RADIUS + 20.0 and e.position.distance_to(o) > 30.0: # touching a way out shows only that one
				var v: Vector2 = e.position - o; var k := "EMBER" if v.x > absf(v.y) else "WESTN" if -v.x > absf(v.y) else "SALTY" if v.y < 0.0 else "DUNES"
				way = "" if way == k else k; UiKit.click(); tick(0.0)
