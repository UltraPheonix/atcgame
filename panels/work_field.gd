extends PanelCommon
## The airport from above on the map glass of a desk (panels/work.gd): the runways with what is on them, everybody who moves, and beside each landing runway the way in with those who come.
## A plane of this desk has its name and what it does; one that another desk talks to only its name, small and grey. The still part is drawn when something about it changes, the planes at most ten
## times a second (rate) and only when one has moved.

const Answers := preload("res://panels/work_answers.gd")
const Way := preload("res://panels/work_route.gd")
const Gate := preload("res://panels/work_gate.gd")
const Flow := StripLogic.Flow
const Style := UiKit.Style
const P := Aircraft.Phase
const WIDE := 5647.0                     ## metres from edge to edge when the whole field is shown
const TALL := 1.912                      ## then it is stretched so much north to south
const MID := {"WEST": Vector2(156.5, -313.8), "EAST": Vector2(-928.0, -313.8)}      ## what is in the middle: the way in needs its room at the side they come from
const LIST_W := 352.0                    ## the list lies over this much of it at the left
const GAP := 126.0                       ## from the end of the runway to the beginning of the way in: its name stands there
const MILE := 40.0                       ## pixels
const FAR := 10.0                        ## miles
const NAMES := {"fire": "fire truck", "ops": "field car", "follow": "guide car", "tug": "tug", "fuel": "fuel truck", "baggage": "baggage car", "bus": "bus"}

var house: Control
var f := KitField.new()
var labels := KitLabels.new()
var still := Control.new()
var over := Control.new()
var view := "field"                      ## field, 27R, 27L, gates, follow
var z := 1.0
var c := Vector2.ZERO
var opt := {"tags": true, "routes": true}
var occupied := {}                       ## runway pair -> what is on it
var danger := {}                         ## {text, ac: {id: true}, pairs}: two that get too close now
var _spots := {}                         ## plane id -> where it is drawn
var _lens := {}                          ## and how long, in pixels
var _out := []                           ## the cars that are on the field (_cars), asked once each turn
var _still_sig := 0
var _over_sig := 0
var _press := {}

func build() -> void:
	rate = 0.1; f.big = true; f.ways_named = position_id == &"GND"; labels.big = true; mouse_exited.connect(func(): Game.hovered = null)
	for q in [still, over]: q.mouse_filter = Control.MOUSE_FILTER_IGNORE; q.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(q)
	still.name = "Still"; over.name = "Planes"; still.draw.connect(_draw_still); over.draw.connect(_draw_over); resized.connect(refresh); set_view("field"); Bus.runway_config_changed.connect(func(_c): set_view(view)); Bus.selection_changed.connect(func(_a): if view == "follow": _follow())
func look() -> Variant: return size
func paint() -> void: draw_rect(Rect2(Vector2.ZERO, size), Style.M_GROUND)

# ------------------------------------------------------------------ what part of it is shown
static func east() -> bool: return str(Sim.rwy_config.get("flow", "WEST")) == "EAST"
func whole() -> bool: return z < 1.05
func set_view(v: String) -> void:
	view = v
	match v:
		"27R", "27L": var rw := StripLogic.active_end("09L/27R" if v == "27R" else "09R/27L"); var r: Dictionary = Airport.RWY[rw]; var p: Vector3 = r.thr + Units.dir(r.hdg) * 620.0; c = Vector2(p.x, p.z + 110.0); set_zoom(2.9)
		"gates": c = Vector2(0, -90); set_zoom(2.9)
		"follow": z = 3.5; _follow()
		_: view = "field"; set_zoom(1.0)
func set_zoom(v: float) -> void: z = clampf(v, 1.0, 8.0); refresh()
func zoom(k: float, at: Vector2) -> void:
	var w := f.back(at); if whole(): c = f.mid
	set_zoom(z * k); var q := f.back(at); if not whole(): c += Vector2(w.x - q.x, w.z - q.z); refresh()
func _follow() -> void:
	var a := Game.selected; if a == null or a.pos.length() > 4500.0: refresh(); return
	if c.distance_to(Vector2(a.pos.x, a.pos.z)) > 4.0: c = Vector2(a.pos.x, a.pos.z); refresh()
func refresh() -> void:
	if size.x < 10.0: return
	var r := Rect2(Vector2.ZERO, size); if whole(): f.look(r, MID["EAST" if east() else "WEST"], WIDE, TALL)
	else: c = Vector2(clampf(c.x, -1900, 1900), clampf(c.y, -950, 200)); f.look(r, c, WIDE / z, lerpf(TALL, 1.0, clampf((z - 1.0) / 1.5, 0.0, 1.0)))
	_still_sig = 0; if is_inside_tree(): tick(0.0)

# ------------------------------------------------------------------ where everybody is
## The way in to a runway: {at: its beginning, d: +1 to the right or -1}, {} while the map is shown larger.
func way_in(rw: String) -> Dictionary:
	if position_id != &"TWR" or not whole() or not Airport.RWY.has(rw) or not rw in Sim.rwy_config.arr: return {}
	var q: Dictionary = Airport.PAIRS[Airport.RWY[rw].pair]; var right: bool = rw.begins_with("27"); return {"at": f.at(q.x1 + 60.0, q.z) + Vector2(GAP, 0) if right else f.at(q.x0 - 60.0, q.z) - Vector2(GAP, 0), "d": 1.0 if right else -1.0}
static func _mile(w: Dictionary, m: float) -> Vector2: return w.at + Vector2(w.d * m * MILE, 0)

## The place of a plane on the map that is shown, INF = it is not on it.
func place(a: Aircraft) -> Vector2:
	if a.on_ground: return f.m(a.pos)
	var p := f.m(a.pos); if a.is_arrival and a.phase in [P.FINAL, P.ARRIVAL] and a.approach_runway != "" and whole():
		var w := way_in(a.approach_runway); if w.is_empty(): return Vector2.INF
		var l := Airport.rwy_local(a.approach_runway, a.pos); var d := -l.x / Units.M_PER_NM; if absf(l.y) > 900.0 or d > FAR + 0.3: return Vector2.INF
		return p if d <= 0.0 else f.m(Airport.RWY[a.approach_runway].thr).lerp(_mile(w, 0.4), d / 0.4) if d < 0.4 else _mile(w, d)
	return p if a.pos.y < 400.0 and Rect2(Vector2(360, 0), size - Vector2(360, 0)).grow(-20.0).has_point(p) else Vector2.INF
func spot(a: Aircraft) -> Vector2: return _spots.get(a.id, Vector2.INF)
## What the card should not cover, and how bad it would be: the runways with their names, the way in.
func ways() -> Array:
	var out := []
	for k: String in Airport.PAIRS: var q: Dictionary = Airport.PAIRS[k]; out.append([Rect2(f.at(q.x0 - 60.0, q.z), Vector2.ZERO).expand(f.at(q.x1 + 60.0, q.z)).grow_individual(150 if east() else 10, 26, 10 if east() else 170, 44), 26.0])
	for rw: String in Sim.rwy_config.arr: var w := way_in(rw); if not w.is_empty(): out.append([Rect2(w.at, Vector2.ZERO).expand(_mile(w, FAR)).grow_individual(24.0, 24.0, 24.0, 86.0), 16.0])
	return out
func home() -> void: set_view("field")
func _len(a: Aircraft) -> float: return f.len_px(a.type, Style.MAP_PLANE_BIG if a.controller == position_id or a == Game.selected else Style.MAP_PLANE_FAR) * (0.7 if _quiet(a) and not f.close() else 1.0)
static func _quiet(a: Aircraft) -> bool: return a.phase in [P.PARKED, P.ARRIVED] and a.request == &""

## Without the computer of the ground radar nobody can be seen here: the map stays, the planes are gone, and it says so.
func blind() -> bool: return Game.building != null and Game.building.server_for("surface") == ""
func _scan() -> void:
	occupied.clear(); danger = {}; var ids := {}
	for a: Aircraft in Sim.aircraft: if a.on_ground and not a.phase in [P.PARKED, P.ARRIVED]: var p := Airport.pair_of(a.pos, 6.0); if p != "": occupied[p] = occupied.get(p, []) + [a]
	for v: Dictionary in Sim.vehicles: var p := Airport.pair_of(v.get("pos", Vector3(0, 0, 9e5)), 4.0); if p != "": occupied[p] = occupied.get(p, []) + [v]
	for a: Aircraft in Sim.aircraft:
		if not a.is_arrival or a.on_ground or a.phase != P.FINAL or not Airport.RWY.has(a.approach_runway): continue
		var eta := Flow.landing_eta(a); var pair: String = Airport.RWY[a.approach_runway].pair; var l: Array = occupied.get(pair, []).filter(func(o): return not is_same(o, a))
		if eta >= 0.0 and eta < 20.0 and not l.is_empty() and danger.is_empty(): var o: Variant = l[0]; danger = {"text": "Runway %s: %s is on it, %s lands in %d s" % [a.approach_runway, o.callsign if o is Aircraft else "a vehicle", a.callsign, int(eta)], "ac": {a.id: true}, "pairs": [pair]}; if o is Aircraft: danger.ac[o.id] = true
	for q: Dictionary in Sim.alerts.values():
		if str(q.get("level", "alert")) != "alert" and str(q.get("level", "")) != "warning": continue
		for x: Variant in q.get("ac", []): for a: Aircraft in Sim.aircraft: if is_same(x, a) or x is int and a.id == x or x is String and a.callsign == x: ids[a.id] = true
	if not ids.is_empty(): danger = {"text": danger.get("text", ""), "ac": ids.merged(danger.get("ac", {})), "pairs": danger.get("pairs", [])}

## Beside each runway in use: [name, what is on it, colour, at the right end?]
func _ends() -> Dictionary:
	var out := {}
	for pair: String in Airport.PAIRS:
		var e := StripLogic.active_end(pair); var shut := PanelCommon.closed_reason(pair) != ""; var on: Array = occupied.get(pair, []); var t := "free"; var col := UiKit.GO; var sos: Aircraft = null
		for a: Aircraft in Sim.aircraft: if a.is_arrival and not a.on_ground and PanelCommon.sos(a) and a.approach_runway in pair.split("/") and Flow.landing_eta(a) < 420.0: sos = a
		if shut: t = "closed"; col = UiKit.BAD
		elif PanelCommon.blocked.has(pair): t = "your note: closed"; col = UiKit.BAD
		elif not on.is_empty():
			var o: Variant = on[0]; col = UiKit.ARR; t = "a vehicle on it" if not o is Aircraft else o.callsign + (" takes off" if o.phase == P.TAKEOFF_ROLL else " on it"); if on.size() > 1: t = "%d on it" % on.size()
		elif sos != null: t = "for " + sos.callsign; col = UiKit.BAD
		elif not e in Sim.rwy_config.arr and not e in Sim.rwy_config.dep: t = "not in use"; col = UiKit.DIM
		if position_id == &"GND" and col in [UiKit.GO, UiKit.DIM]: t = "Tower has it"; col = UiKit.DIM
		out[pair] = [e, t, col, e.begins_with("27")]
	return out

func _end_rect(k: String, e: Array) -> Rect2:
	var q: Dictionary = Airport.PAIRS[k]; var w := maxf(UiKit.width(e[1], Style.S_MAP_STATE), 80.0); var p := f.at(q.x1 + 60.0, q.z) + Vector2(18, 0) if e[3] else f.at(q.x0 - 60.0, q.z) - Vector2(18 + w, 0)
	return Rect2(p.x - 4, p.y - 30, w + 8, 76)
## Tower: a touch on the name of a runway writes a note on it that it is closed, or takes the note away. It stops nobody.
func _note_at(p: Vector2) -> bool:
	if position_id != &"TWR" or not whole(): return false
	var e := _ends()
	for k: String in e: if _end_rect(k, e[k]).has_point(p): PanelCommon.set_marker(k, not PanelCommon.blocked.has(k)); UiKit.click(); tick(0.0); return true
	return false

func _still_opt() -> Dictionary:
	var o := {"busy": {}, "closed": {}, "bad": {}, "ends": _ends() if whole() else {}, "use": Sim.rwy_config.arr + Sim.rwy_config.dep}
	for k: String in Airport.PAIRS:
		if PanelCommon.closed_reason(k) != "": o.closed[k] = true
		elif k in danger.get("pairs", []) or o.ends.has(k) and str(o.ends[k][1]).begins_with("for "): o.bad[k] = true
		elif occupied.has(k): o.busy[k] = true
	return o

# ------------------------------------------------------------------ now and then
func tick(d: float) -> void:
	if view == "follow": _follow_soft()
	_scan(); f.planes = []; _spots.clear(); _lens.clear(); _out = _cars()
	if not blind():
		for a: Aircraft in Sim.aircraft: var p := place(a); if p != Vector2.INF: _spots[a.id] = p; _lens[a.id] = _len(a); f.planes.append([p, _lens[a.id] * 0.45]); if a.request == &"CROSS" and a.controller == position_id: _beside(a, p)
	var slip: Rect2 = house.card_on(self) if house != null else Rect2(); f.veil = slip      # no letter half under the card
	var o := _still_opt(); var sig := hash([o, f.letters().map(func(n): return Vector2i(n[1])), f.s, f.mid, size]); if sig != _still_sig: _still_sig = sig; still.queue_redraw()
	_label(maxf(d, 0.0), o); sig = _moving_sig(); if sig != _over_sig: _over_sig = sig; over.queue_redraw()
func _follow_soft() -> void: var a := Game.selected; if a != null and a.pos.length() < 4500.0 and c.distance_to(Vector2(a.pos.x, a.pos.z)) > 12.0: c = Vector2(a.pos.x, a.pos.z); var r := Rect2(Vector2.ZERO, size); f.look(r, c, WIDE / z, lerpf(TALL, 1.0, clampf((z - 1.0) / 1.5, 0.0, 1.0)))

static func _miles(a: Aircraft, ok := false) -> String: var n := maxi(roundi(PanelCommon.final_nm(a)), 0); return "%d mi, cleared" % n if ok else "1 mile" if n == 1 else "%d miles" % n
## What stands under a name: what it does, or in orange what it asks for.
func word_of(a: Aircraft) -> Array:
	if a.controller == position_id and a.request != &"":
		match String(a.request):
			"CROSS": return ["cross %s?" % StripLogic.cross_runway(a), UiKit.WAIT]
			"TAKEOFF": return ["%s, ready" % Answers.doing(a), UiKit.WAIT]
			"LANDING": return [_miles(a), UiKit.WAIT]
			"PUSH": return ["push back?", UiKit.WAIT]
			"TAXI": return ["taxi?", UiKit.WAIT]
			"TAXI_IN": return ["to gate %s?" % a.stand, UiKit.WAIT]
			"CLEARANCE": return ["wants its route", UiKit.WAIT]
		return [Answers.doing(a), UiKit.WAIT]
	if not a.on_ground and a.is_arrival and a.phase == P.FINAL: return [_miles(a, a.cleared_land), UiKit.ac_color(a)]
	return [Answers.doing(a), UiKit.ac_color(a)]

func _label(d: float, o: Dictionary) -> void:
	labels.begin(); var solid := f.solid().map(func(q): return [q[0], 60.0 if q[1] >= 20.0 else q[1]]); var room := Rect2(Vector2(352, 4), size - Vector2(360, 8)); var slip: Rect2 = house.card_on(self) if house != null else Rect2()
	for k: String in o.ends: solid.append([_end_rect(k, o.ends[k]), 90.0])
	for rw: String in Sim.rwy_config.arr: var w := way_in(rw); if not w.is_empty(): solid.append([Rect2(w.at, Vector2.ZERO).expand(_mile(w, FAR)).grow_individual(4, 9, 4, 9), 60.0])
	if slip.has_area(): solid.append([slip.grow(6.0), 90.0])
	for q: Rect2 in house.keeps(self) if house != null else []: solid.append([q, 90.0])
	var coming := []
	for a: Aircraft in Sim.aircraft:
		var p: Vector2 = _spots.get(a.id, Vector2.INF); if p == Vector2.INF or not room.grow(-4.0).has_point(p): continue
		var sel := a == Game.selected; var hot := a == Game.hovered; var bad: bool = danger.get("ac", {}).has(a.id) or PanelCommon.sos(a); var r: float = _lens[a.id] * 0.5; if slip.has_point(p) and not sel and not bad: continue      # it is under the card
		if _quiet(a) and not sel and not hot and not bad or sel and slip.has_area() or not opt.tags and not sel and not hot and not bad: solid.append([Rect2(p, Vector2.ZERO).grow(r * (0.8 if not sel else 1.6)), 26.0 if not sel else 60.0]); continue
		var far := a.controller != position_id and not sel and not bad and (a.on_ground or position_id == &"GND" and not a.is_arrival); var w := word_of(a) if not far else ["", UiKit.DIM]; var in_: Dictionary = way_in(a.approach_runway) if not a.on_ground else {}
		if not in_.is_empty() and (p.x - in_.at.x) * in_.d > -4.0: coming.append([a, p, w, r, sel or hot, bad]); continue
		if sel: r += 9.0; solid.append([Rect2(p, Vector2.ZERO).grow(r), 60.0])      # its ring
		labels.add(a.id, p, a.callsign, w[0], UiKit.ac_color(a), {"far": far, "on": sel or hot, "r": r, "prio": 3.0 if sel or bad else 2.0 if not far else 1.0, "pref": 0, "col2": UiKit.BAD if bad and not far else w[1]})
	_in_line(coming, room, slip, o.ends)
	for q: Dictionary in _cars_named(): labels.add(q.id, q.p, q.name, "", "car", {"far": true, "r": 9.0, "prio": 1.5, "col2": UiKit.CAR})
	var b := UiKit.composer(); if b != null and b.ac != null and b.pos == position_id and Way.order(b).get("t", "") == "TAXI": var g := _goal(b, Way.of(b)); if not g.is_empty(): solid.append([g[2], 90.0])
	labels.view = [f.s, f.mid]; labels.solve(room, d, solid, [14.0, 28.0, 48.0, 76.0, 110.0, 150.0, 200.0])
	for id in labels.rects.keys(): if not Rect2(Vector2.ZERO, size).encloses(labels.rects[id]): labels.rects.erase(id)

## Who comes in has his name right below him, one beside the other; only where that is too narrow a name goes one row lower.
func _in_line(l: Array, room: Rect2, slip: Rect2, ends: Dictionary) -> void:
	var last := {}; var no := []
	for k: String in ends: var e: Array = ends[k]; var q: Dictionary = Airport.PAIRS[k]; var w := maxf(UiKit.width(e[1], Style.S_MAP_STATE), 80.0) + 34.0; no.append([f.at(0, q.z).y, f.at(q.x1 + 60.0, q.z).x + w if e[3] else f.at(q.x0 - 60.0, q.z).x - w, e[3]])
	l.sort_custom(func(p, q): return p[1].x < q[1].x)
	for q: Array in l:
		var a: Aircraft = q[0]; var p: Vector2 = q[1]; var sz := Style.tag_big_size(a.callsign, q[2][0]); var x := clampf(p.x - sz.x * 0.5, room.position.x, room.end.x - sz.x); var row := 0
		for n: Array in no: if absf(n[0] - p.y) < 4.0: x = maxf(x, n[1]) if n[2] else minf(x, n[1] - sz.x)
		for i in 2:
			var end: float = last.get([p.y, i], -INF); if row != i or x >= end: continue
			if end - x < 44.0 and end + sz.x < room.end.x: x = end
			else: row = i + 1
		var r := Rect2(x, p.y + 20.0 + row * 60.0, sz.x, sz.y); if slip.has_area() and slip.grow(4.0).intersects(r): r.position.y = p.y - 20.0 - sz.y if p.y - 20.0 - sz.y > 0.0 else r.position.y
		last[[p.y, row]] = r.end.x + 10.0; labels.add(a.id, p, a.callsign, q[2][0], UiKit.ac_color(a), {"on": q[4], "r": q[3], "col2": UiKit.BAD if q[5] else q[2][1], "at": r})

## The dotted line over the runway: no letter under it.
func _beside(a: Aircraft, p: Vector2) -> void:
	var rw := StripLogic.cross_runway(a); if not Airport.RWY.has(rw): return
	var to := f.at(a.pos.x, Airport.PAIRS[Airport.RWY[rw].pair].z).y; for i in 6: f.planes.append([Vector2(p.x, lerpf(p.y, to, i / 5.0)), 4.0])

## Fire engines, airfield cars and tugs that are out on the taxiways or runways, and one name for several of a kind.
func _cars() -> Array: return [] if blind() else Sim.vehicles.filter(func(v): return v.has("pos") and (v.pos.z < -105.0 or v.kind in ["fire", "ops", "follow"] and v.get("lights", false)))
func _cars_named() -> Array:
	var by := {}; for v in _out: by.get_or_add(v.kind, []).append(v)
	var out := []
	for k in by: var n: String = NAMES.get(k, "vehicle"); var v: Dictionary = by[k][0]; out.append({"id": -1000 - hash(k) % 900, "p": f.m(v.pos), "name": ("%d %ss" % [by[k].size(), n]) if by[k].size() > 1 else n})
	return out

func _moving_sig() -> int:
	var b := UiKit.composer(); var l := [Game.selected, Game.hovered, blind(), danger, opt, f.s, f.mid, b.stack if b != null and b.pos == position_id else [], Gate.picked]
	for a: Aircraft in Sim.aircraft: if _spots.has(a.id): l.append([a.id, Vector2i(_spots[a.id] * 2.0), roundi(a.heading / 2.0), a.phase, a.request, a.controller, a.taxi_path.size(), a.luaw, a.cleared_takeoff])
	for v in _out: l.append(Vector2i(f.m(v.pos) * 2.0))
	for it in labels.items: l.append([it.key, it.call, it.text, it.o.get("col2", 0), Vector2i(labels.rects[it.key].position) if labels.rects.has(it.key) else 0])
	return hash(l)

# ------------------------------------------------------------------ drawing
func _draw_still() -> void:
	for rw: String in Sim.rwy_config.arr:
		var w := way_in(rw); if w.is_empty(): continue
		UiKit.dash(still, PackedVector2Array([w.at, _mile(w, FAR)]), UiKit.LINE2, 2.0, 10.0, 8.0); for m: int in [2, 4, 6, 8, 10]: UiKit.vline(still, _mile(w, m).x, w.at.y - 6.0, w.at.y + 6.0, UiKit.LINE2)
	f.draw(still, _still_opt())

func _path(a: Aircraft) -> Array:
	if a.taxi_path.size() > 1:
		var i0 := 0; var bd := INF; for i in a.taxi_path.size(): var d: float = a.taxi_path[i].distance_squared_to(a.pos); if d < bd: bd = d; i0 = i
		return [a.pos] + Array(a.taxi_path).slice(i0 + 1)
	return Array(Airport.smooth_path(Airport.node_points(a.taxi_nodes), 40.0)) if a.taxi_nodes.size() > 1 else []

func _draw_over() -> void:
	var sel := Game.selected; var b := UiKit.composer(); var talk: bool = b != null and b.ac != null and b.pos == position_id; var on := {}; if talk: for q in b.stack: on[q.t] = q
	if opt.routes: # who asks to cross: a dotted line over the runway to where he goes
		for a: Aircraft in Sim.aircraft: if a.request == &"CROSS" and a.controller == position_id and _spots.has(a.id): _across(a, UiKit.WAIT)
	if sel != null and _spots.has(sel.id):
		var plan: Array = Way.of(b) if talk else []; if sel.on_ground and not on.has("CROSS"): var w := _path(sel) if plan.size() < 2 else [sel.pos] + plan; if w.size() > 1: f.way(over, w, UiKit.ON)
		var g := _goal(b, plan) if talk else []; if not g.is_empty(): Style.words(over, g[1], g[0], Style.S_MAP_STATE, UiKit.ON)
		if on.has("CROSS"): _across(sel, UiKit.ON)
		if (on.has("TAKEOFF") or on.has("LUAW")) and Airport.RWY.has(sel.assigned_runway): _way_out(sel, on.get("TAKEOFF", {}), on.has("TAKEOFF"))
		if on.has("LAND") and not sel.on_ground: _way_down(sel)
	for v in _cars(): var p := f.m(v.pos); over.draw_rect(Rect2(p - Vector2(10, 6), Vector2(20, 12)), UiKit.CAR)
	if blind(): UiKit.label(over, Rect2(LIST_W, size.y * 0.5 - 90.0, size.x - LIST_W, 50), "No picture from the ground radar", Style.S_NAME, UiKit.BAD, UiKit.CENTER, true); UiKit.label(over, Rect2(LIST_W, size.y * 0.5 - 40.0, size.x - LIST_W, 40), "Look out of the window, or ask the pilots", Style.S_LIST, UiKit.TEXT, UiKit.CENTER); return
	for q in LongStay.list: var p := f.m(q.pos); if Rect2(Vector2.ZERO, size).grow(50).has_point(p): UiKit.plane(over, p, f.turn(q.heading), Color(UiKit.M_PARKED, 0.45), f.len_px(q.type, Style.MAP_PLANE_FAR) * (0.7 if not f.close() else 1.0), q.type)
	for a: Aircraft in Sim.aircraft:
		if not _spots.has(a.id): continue
		var p: Vector2 = _spots[a.id]; var bad: bool = danger.get("ac", {}).has(a.id) or a.phase == P.CRASHED or PanelCommon.sos(a); var mine := a.controller == position_id; var l := _len(a)
		var col := UiKit.BAD if bad else Color(UiKit.M_PARKED, 0.75) if _quiet(a) else UiKit.WAIT if mine and a.request != &"" else UiKit.ac_color(a) if mine else Color(UiKit.ac_color(a), 0.72); UiKit.plane(over, p, f.turn(a.heading) if a.on_ground or not whole() else (90.0 if a.approach_runway.begins_with("09") else 270.0) if a.is_arrival else f.turn(a.heading), col, l, a.type)
		if a == sel: Style.ring(over, p, l * 0.5)
		elif a == Game.hovered: over.draw_arc(p, l * 0.5 + 6.0, 0, TAU, 48, UiKit.DIM, 2.0, true)
	labels.draw(over)

## From the plane to its runway, and along it to where it will stand. The name of the runway stays free.
func _way_down(a: Aircraft) -> void:
	if not Airport.RWY.has(a.approach_runway): return
	var r: Dictionary = Airport.RWY[a.approach_runway]; var w := way_in(a.approach_runway); var from: Vector2 = _spots[a.id]; var u := Units.dir(r.hdg); var thr := f.m(r.thr); if not w.is_empty() and (from.x - w.at.x) * w.d > 0.0: UiKit.dash(over, PackedVector2Array([from, w.at]), UiKit.ON, 3.0, 12.0, 8.0); from = thr
	UiKit.dash(over, PackedVector2Array([from, f.m(r.thr + u * 1500.0)]), UiKit.ON, 3.0, 12.0, 8.0)

## Where the way ends that is being given, "hold short of 27L" beside the holding point: [words, where, how large], [] = nowhere.
func _goal(b: Node, plan: Array) -> Array:
	if plan.size() < 2: return []
	var o: Dictionary = Way.order(b); if o.t != "TAXI" or not Airport.nodes.has(plan[-1]): return []
	var p := f.m(Airport.nodes[plan[-1]].p); var t := "hold short of " + Answers.one(str(o.get("runway", ""))); var w := UiKit.width(t, Style.S_MAP_STATE); var at := p + Vector2(24.0 if p.x + w + 40.0 < size.x else -24.0 - w, 6); return [t, at, Rect2(at.x - 6.0, at.y - 24.0, w + 12.0, 34.0)]

## The way over the runway: dotted, to the other side.
func _across(a: Aircraft, col: Color) -> void:
	var rw := StripLogic.cross_runway(a); if not Airport.RWY.has(rw): return
	var q: Dictionary = Airport.PAIRS[Airport.RWY[rw].pair]; var from: Vector2 = _spots[a.id]; var d := signf(q.z - a.pos.z); var to := f.at(a.pos.x, q.z + d * 150.0); var y := from.y + d * _len(a) * 0.6
	while (to.y - y) * d > 0.0: over.draw_circle(Vector2(from.x, y), 2.6, col, true, -1.0, true); y += d * 12.0
## Along the runway and away, with the heading it is given.
func _way_out(a: Aircraft, cmd: Dictionary, away: bool) -> void:
	var r: Dictionary = Airport.RWY[a.assigned_runway]; var q: Dictionary = Airport.PAIRS[r.pair]; var west: bool = Units.dir(r.hdg).x < 0.0; var from: Vector2 = _spots[a.id]; var on := f.at(a.pos.x, q.z); var e := f.at(q.x0 if west else q.x1, q.z); var pts := PackedVector2Array([from]); if from.distance_to(on) > 8.0: pts.append(on)
	if not away: UiKit.dash(over, pts, UiKit.DEP, 4.0, 12.0, 10.0); return
	pts.append(e); var h := int(cmd.get("heading", -1)); var turn := Units.turn(r.hdg, float(h)) if h >= 0 else 0.0
	if whole():
		var u := Vector2(-1.0 if west else 1.0, 0.0); var s := u.rotated(deg_to_rad(clampf(turn, -60.0, 60.0))); pts.append(e + u * 22.0 + s * 34.0)
		if h > 0: Style.words(over, pts[-1] + Vector2(-30.0, 34.0 if turn < 0.0 == west else -16.0), "%s\u00b0" % Units.hdg3(h), Style.S_MAP_STATE, UiKit.DEP)
	UiKit.dash(over, pts, UiKit.DEP, 4.0, 12.0, 10.0)

# ------------------------------------------------------------------ the pointer
func pick_at(p: Vector2) -> Aircraft:
	var best: Aircraft = null; var bd := INF
	for a: Aircraft in Sim.aircraft: if _spots.has(a.id): var d: float = p.distance_to(_spots[a.id]); if d < maxf(20.0, _len(a) * 0.55) and d < bd: bd = d; best = a
	if best == null: var id: Variant = labels.at(p); if id is int: best = Sim.by_id(id)
	return best

func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse: return
	if e is InputEventMouseButton:
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: zoom(1.18 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18, e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE] and e.pressed: _press = {"p": e.position, "c": c, "moved": false, "b": e.button_index}
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE] and not _press.is_empty(): var q := _press; _press = {}; _let_go(q, e.position)
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed: Game.select(null)
	elif e is InputEventMouseMotion:
		if _press.is_empty(): _over(pick_at(e.position))
		elif not whole() and (_press.moved or e.position.distance_to(_press.p) > 8.0): _press.moved = true; var d: Vector2 = e.position - _press.p; c = _press.c - Vector2(d.x / f.s, d.y / f.sz); if view == "follow": view = "field"
		if _press.get("moved", false): refresh()
	accept_event()
func _let_go(q: Dictionary, p: Vector2) -> void: if not q.moved and q.b == MOUSE_BUTTON_LEFT: click(p)
func _over(a: Aircraft) -> void: if a != Game.hovered: Game.hovered = a; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if a != null else Control.CURSOR_ARROW
## A touch: a plane is chosen; a place that an open word asks for is filled in; beside everything nobody is chosen any more.
func click(p: Vector2) -> void:
	var a := pick_at(p)
	if a != null and a != Game.selected: UiKit.click(); PanelCommon.pick(a)
	elif a == null and (house == null or not house.take_from_map(f.back(p), f.s)) and not _note_at(p):
		Game.select(null); if position_id == &"GND": Gate.picked = _gate_at(f.back(p))
## The gate at this place, "" = none; only when the map is shown large enough to hit one.
func _gate_at(p: Vector3) -> String:
	var out := ""; var bd := 16.0; if f.close(): for id: String in Airport.stands: var s: Dictionary = Airport.stands[id]; if absf(p.z - s.z - 20.0) < 45.0 and absf(p.x - s.x) < bd: bd = absf(p.x - s.x); out = id
	return out
