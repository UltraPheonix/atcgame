extends BossPanel
## The airport from above: every open incident where it is, every team on its way to it, what is closed. Show: teams, all (planes and cars too), lights, surface. Zoom goes to the chosen incident.

var _field := KitField.new()
var _map := Control.new()
var _was := ""
var _labels := KitLabels.new(1.2)
const HOME := Vector2(0, -345)           ## the whole airport, with room for the names below the terminal
const WIDE := 4560.0
var _mid := HOME
var _wide := WIDE

func build() -> void:
	_map.set_anchors_preset(PRESET_FULL_RECT); _map.size = size; _map.show_behind_parent = true; _map.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_map); _map.draw.connect(_ground)
func _draw() -> void: _hits.clear(); paint()                          # the ground lies behind and has its own black
func _rect() -> Rect2: return Rect2(0, TOP, size.x, size.y - TOP)
func _ground() -> void:
	_map.draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG); var shut := {}; for p: String in Sim.closed_runways: shut[p] = true
	_field.draw(_map, {"closed": shut, "use": Sim.rwy_config.arr + Sim.rwy_config.dep, "letters": _field.close(), "numbers": _field.close()})
func tick(dt: float) -> void:
	var z: float = hand.airport.zoom; var i := hand.incident(); var goal := HOME; var wide := WIDE / z
	if z > 1.05: var p := _where(i) if not i.is_empty() else Vector3(0, 0, -200); goal = Vector2(p.x, p.z)
	_mid = _mid.lerp(goal, 1.0 - exp(-dt * 4.0)) if _mid.distance_to(goal) > 2.0 else goal; _wide = lerpf(_wide, wide, 1.0 - exp(-dt * 4.0)) if absf(_wide - wide) > 4.0 else wide
	_field.look(_rect(), _mid, _wide, 1.0 + 0.0 * z); var now := "%s %d %s %s %s" % [_mid.round(), int(_wide), Sim.closed_runways.keys(), Sim.rwy_config.arr, Sim.rwy_config.dep]
	if now != _was: _was = now; _map.queue_redraw()
	super(dt)
## Where to draw an incident: planes move, rooms are in the tower
func _where(i: Dictionary) -> Vector3:
	if int(i.ref.get("ac_id", 0)) != 0 and i.get("_k", {}).get("src", "") == "plane": var a: Aircraft = Sim.by_id(i.ref.ac_id); if a != null: return a.pos
	return i.pos if i.pos != Vector3.ZERO or b == null else b.place_pos(i.place)
static func _inside(place: String) -> bool: return BossWorld.level(place) != 99

func paint() -> void:
	var r := _rect(); var out := 0; var open: Array = b.incidents.open() if b != null else []
	if b != null: out = b.staff.p.values().filter(func(x: Dictionary) -> bool: return x.state in ["way", "work"] and not _inside(x.place)).size()
	var shut: Array = Sim.closed_runways.keys(); var fact := "%d open, %d %s out" % [open.size(), out, "team" if out == 1 else "teams"] if b != null else "all quiet from here"
	if not shut.is_empty(): fact = "runway %s closed" % " and ".join(PackedStringArray(shut.map(func(p: String) -> String: return p.split("/")[1] if Sim.rwy_config.flow == "WEST" else p.split("/")[0]))) + (", %d %s out" % [out, "team" if out == 1 else "teams"] if b != null else "")
	top("Airport", fact, UiKit.BAD if not shut.is_empty() else UiKit.DIM); _labels.begin(); var show_: String = hand.airport.show; var solid := []
	for p: String in Airport.PAIRS: solid.append([Rect2(_field.at(Airport.PAIRS[p].get("x0", -1800.0), Airport.PAIRS[p].z) - Vector2(0, 12), Vector2(3600.0 * _field.s, 24)), 20.0])
	match show_:
		"lights": _lights()
		"surface": _surface()
	for a: Aircraft in Sim.aircraft:
		if a.phase == PH.CRASHED or not a.on_ground and a.pos.y > 700.0: continue
		var p := _field.m(a.pos); if not r.grow(-8).has_point(p): continue
		var col := UiKit.ac_color(a) if show_ in ["all", "teams"] else UiKit.M_PARKED; if a.phase in [PH.PARKED, PH.ARRIVED] and a.request == &"": col = UiKit.M_PARKED
		if a.emergency != "": col = UiKit.BAD
		_field.plane(self, a, col, 24.0); if a.emergency != "" or show_ == "all" and not a.phase in [PH.PARKED, PH.ARRIVED]: _labels.add("a%d" % a.id, p, a.callsign, "", "arr" if a.is_arrival else "dep", {"r": 13.0})
	if show_ == "all": for v: Dictionary in Sim.vehicles: if v.get("who", "") == "" and v.has("pos") and r.has_point(_field.m(v.pos)): _field.car(self, v.pos, UiKit.M_PARKED)
	if b != null: _teams(r); _incidents(open, r, solid)
	_labels.solve(r.grow(-6), 0.25, solid, [18.0, 34.0, 58.0, 90.0, 130.0]); _tidy(r.grow(-4)); _labels.draw(self)
	if show_ == "teams" and b != null: _key(r)
## No name leaves the glass; a team that waits at home gives way to one that works
func _tidy(r: Rect2) -> void:
	for it: Dictionary in _labels.items:
		if not _labels.rects.has(it.key): continue
		var q: Rect2 = _labels.rects[it.key]; q.position = q.position.clamp(r.position, r.end - q.size); _labels.rects[it.key] = q
		if float(it.o.get("dim", 0.0)) <= 0.0: continue
		for o: Dictionary in _labels.items:
			if o.key != it.key and _labels.rects.has(o.key) and (_labels.rects[o.key] as Rect2).intersects(q): _labels.rects.erase(it.key); break
func _teams(r: Rect2) -> void:
	var jobs: Array = b.w.f.jobs if b.w.f != null else []
	for id: String in b.staff.p:
		var x: Dictionary = b.staff.p[id]; if x.desk != "" or x.state in ["away", "break"] or _inside(x.place) and (x.state != "way" or _inside(x.from)): continue
		var home: bool = x.state == "free"; var w := b.staff.pos_of(id); for j: Dictionary in jobs: if j.id == x.task.get("job", -1) and j.get("pair", "") != "": w = Vector3(lerpf(-1800.0, 1800.0, float(j.get("x", 0.5))), 0, Airport.PAIRS[j.pair].z)
		var p := _field.m(w); if not r.grow(-4).has_point(p): continue
		if home and hand.airport.show != "teams": continue
		var col := UiKit.CAR if not home else UiKit.M_PARKED
		if x.state == "way": var to := _field.m(b.place_pos(x.place)); if to.distance_to(p) > 16.0: UiKit.dash(self, PackedVector2Array([p, to]), UiKit.fade(UiKit.CAR, 0.8), 2.0, 7.0, 6.0, Time.get_ticks_msec() * 0.02)
		draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), col, id == hand.person or not home); if id == hand.person: draw_rect(Rect2(p - Vector2(11, 11), Vector2(22, 22)), UiKit.ON, false, 2.0)
		touch(Rect2(p - Vector2(16, 16), Vector2(32, 32)), func() -> void: hand.take("person", id)); _labels.add("p" + id, p, x.short, "" if home else ("there " + b.clock(b.time + x.left_s) if x.state == "way" else ("until " + b.clock(b.time + b.staff.left(id)) if b.staff.left(id) > 0.0 else "")), "car", {"r": 9.0, "dim": 0.4 if home else 0.0, "prio": 0 if home else 2})
func _incidents(open: Array, r: Rect2, solid: Array) -> void:
	var tower := []; var air := []; var spots := []
	for i: Dictionary in open:
		var w := _where(i); if _inside(i.place): tower.append(i); continue
		if i.place == "out" or w.y > 60.0 or not r.grow(-16).has_point(_field.m(w)): air.append(i); continue
		spots.append([_field.m(w), i])
	# two at the same place stand side by side
	var taken := []
	for q: Array in spots:
		var p: Vector2 = q[0]; while taken.any(func(o: Vector2) -> bool: return o.distance_to(p) < 34.0): p += Vector2(36, 0)
		taken.append(p); _spot(p, q[1]); solid.append([Rect2(p - Vector2(18, 18), Vector2(36, 36)), 90.0])
	# what is inside the tower stands in one line below, always at the same place
	if not tower.is_empty():
		var x := r.position.x + 18.0; var y := r.end.y - 25.0; put(x, y - 17, 140, 34, "In the tower", 24, UiKit.DIM); for k in tower.size(): _spot(Vector2(x + 168 + k * 36, y), tower[k])
		solid.append([Rect2(x - 4, y - 20, 160.0 + 36.0 * tower.size(), 40), 90.0])
	if not air.is_empty(): put(r.position.x + 18, r.position.y + 8, 130, 34, "Not here", 24, UiKit.DIM); for k in air.size(): _spot(Vector2(r.position.x + 148 + k * 36, r.position.y + 25), air[k])
func _spot(p: Vector2, i: Dictionary) -> void:
	if i.id == hand.incident().get("id", 0): draw_rect(Rect2(p - Vector2(20, 20), Vector2(40, 40)), UiKit.ON, false, 2.5)
	square(p, i, 30.0); touch(Rect2(p - Vector2(18, 18), Vector2(36, 36)), func() -> void: hand.take("incident", i.id))
func _key(r: Rect2) -> void:
	put(r.end.x - 330, r.end.y - 36, 314, 30, "violet: teams, squares: incidents", 21, UiKit.FAINT, false, UiKit.RIGHT)
func _note(x: float, y: float, s: String, col: Color, al := UiKit.CENTER) -> void: put(x - 260, y - 16, 520, 32, s, 24, col, false, al)
func _lights() -> void:
	var f: AirportField = b.w.f if b != null else Game.field; if f == null: return
	for p: String in Airport.PAIRS:
		var v := f.light(p); var z: float = Airport.PAIRS[p].z; var col := UiKit.WAIT if v < 0.9 else UiKit.GO; for k in 41: draw_circle(_field.at(-1800.0 + 90.0 * k, z - 34.0), 2.5, col if k / 40.0 <= maxf(v, 0.02) else UiKit.FAINT); draw_circle(_field.at(-1800.0 + 90.0 * k, z + 34.0), 2.5, col if k / 40.0 <= maxf(v, 0.02) else UiKit.FAINT)
		_note(_field.at(0, z).x, _field.at(0, z).y, "%d of 100 lamps work, step %d" % [int(round(v * 100.0)), int(Game.lighting.rwy.get(p, 0))], col if v < 0.9 else UiKit.TEXT)
	for e: String in AirportField.ENDS:
		var v := f.light("als_" + e); var west: bool = e.begins_with("09"); var z: float = Airport.PAIRS[AirportField.SIDE[e]].z; var x0 := -1880.0 if west else 1880.0
		for k in 6: draw_circle(_field.at(x0 + (-1.0 if west else 1.0) * 34.0 * k, z), 3.5, (UiKit.GO if v > 0.9 else UiKit.WAIT) if k / 6.0 < maxf(v, 0.02) or v > 0.9 else UiKit.FAINT)
	var tx := f.light("taxi"); var sb := f.light("stopbars"); put(18, size.y - 40, 900, 34, "Taxiways %s, stop bars %s" % ["lit" if tx > 0.9 else ("dark" if tx < 0.05 else "%d of 100" % int(tx * 100.0)), "work" if sb > 0.9 else "do not all work"], 25, UiKit.TEXT if minf(tx, sb) > 0.9 else UiKit.WAIT)
func _surface() -> void:
	var f: AirportField = b.w.f if b != null else Game.field; if f == null: return
	for p: String in Airport.PAIRS:
		var z: float = Airport.PAIRS[p].z
		for k in 3:
			var c := f.code(p, k); var a := _field.at(-1800.0 + 1200.0 * k, z - 30.0); var e := _field.at(-600.0 + 1200.0 * k, z + 30.0); var col := UiKit.GO if c >= 5 else (UiKit.ARR if c >= 3 else UiKit.WAIT); draw_rect(Rect2(a, e - a).grow_individual(-3, 5, -3, 5), UiKit.fade(col, 0.24)); draw_rect(Rect2(a, e - a).grow_individual(-3, 5, -3, 5), col, false, 1.5)
			_note((a.x + e.x) * 0.5, (a.y + e.y) * 0.5, "%s, %s" % [f.surface_text(p, k), AirportField.BRAKING[c]], UiKit.TEXT)
		if b != null: var st: Dictionary = b.runways.state().runways[p]; put(18, _field.at(0, z).y + 20.0, 900, 32, "%s: looked at %s ago%s" % [p, BossBrain.mins(st.inspected_min * 60.0) if st.inspected_min < 120 else "%d hours" % int(st.inspected_min / 60.0), ", due" if st.due else ""], 23, UiKit.WAIT if st.due else UiKit.DIM)
	var birds: int = f.flocks.filter(func(o: Dictionary) -> bool: return not o.away).size(); put(18, size.y - 40, 900, 34, "%s near the runways, wind %03d at %d" % ["No birds" if birds == 0 else ("One flock of birds" if birds == 1 else "%d flocks of birds" % birds), int(Sim.wx.wind_dir), int(Sim.wx.wind_kt)], 25, UiKit.TEXT)
