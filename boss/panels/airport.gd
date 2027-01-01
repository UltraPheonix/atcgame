extends BossPanel
## The airport from above: every open incident where it is, every team on its way to it, what is closed. Pages: teams, everybody (planes and cars too), lights, surface. The wheel zooms in on the
## incident you have opened. On the right the two runways: how they are, and what you can have done to them; above them which way everybody lands and how many an hour.

var _field := KitField.new()
var _map := Control.new()
var _was := ""
var _labels := KitLabels.new(1.2)
const HOME := Vector2(0, -345)           ## the whole airport, with room for the names below the terminal
const WIDE := 4560.0
const CARDS := 760.0                      ## width of the right part
var _mid := HOME
var _wide := WIDE

func build() -> void:
	_map.set_anchors_preset(PRESET_FULL_RECT); _map.size = size; _map.show_behind_parent = true; _map.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_map); _map.draw.connect(_ground)
func _draw() -> void: _hits.clear(); _nums.clear(); shown.clear(); BossClerk.asked = {}; paint(); BossClerk.asked = null                          # the ground lies behind and has its own black
func _rect() -> Rect2: return Rect2(0, TOP, size.x - CARDS, size.y - TOP)
func wheel(at: Vector2, way: int) -> bool:
	if at.x > size.x - CARDS or b == null: return false
	hand._put(hand.airport, "zoom", clampf(hand.airport.zoom + way * 0.5, 1.0, 4.0), "airport"); return true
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
	top("Airport", fact, UiKit.BAD if not shut.is_empty() else UiKit.DIM); top_tabs([["teams", "Teams"], ["all", "Everybody"], ["lights", "Lights"], ["surface", "Surface"]], hand.airport.show, func(v: String) -> void: hand._put(hand.airport, "show", v, "airport")); _labels.begin(); var show_: String = hand.airport.show; var solid := []
	for p: String in Airport.PAIRS: solid.append([Rect2(_field.at(Airport.PAIRS[p].get("x0", -1800.0), Airport.PAIRS[p].z) - Vector2(0, 12), Vector2(3600.0 * _field.s, 24)), 20.0])
	_notes.clear(); runs.clear(); for q: Array in solid: runs.append((q[0] as Rect2).grow_individual(56, 4, 66, 4))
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
	if b != null: _teams(r); BossOpMap.draw(self, _field, _labels, r, solid); _incidents(open, r, solid)
	if show_ in ["lights", "surface"]: r.size.y -= 44.0      # the line at the bottom is no place for a name
	_places(r.grow(-6), solid); _labels.ground = 0.86; _labels.draw(self)
	draw_rect(Rect2(r.end.x, TOP, CARDS, size.y - TOP), UiKit.BG); UiKit.vline(self, r.end.x, TOP, size.y); if b != null: _runways(r.end.x)
## Every name gets the nearest free place beside its square: not on a runway, a mark or another name. A free team goes without a name when there is no room
func _places(r: Rect2, solid: Array) -> void:
	var hard: Array[Rect2] = []; hard.append_array(runs); hard.append_array(_notes); for q: Array in solid: if q[1] >= 60.0: hard.append(q[0])
	var l: Array = _labels.items.duplicate(); l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.prio > y.prio if x.prio != y.prio else str(x.key) < str(y.key)); _labels.rects = {}; var was := _off; _off = {}
	for it: Dictionary in l: hard.append(Rect2(it.p - Vector2(8, 8), Vector2(16, 16)))
	for it: Dictionary in l:
		var o: Variant = was.get(it.key); if o != null and not _fits(it, o, r, hard): o = null
		if o == null: o = _look_for(it, r, hard)
		if o == null: continue
		_off[it.key] = o; _labels.rects[it.key] = Rect2(it.p + o, it.size); hard.append(_labels.rects[it.key])
func _look_for(it: Dictionary, r: Rect2, hard: Array[Rect2]) -> Variant:
	for far: float in AROUND.slice(0, 4 if float(it.o.get("dim", 0.0)) > 0.0 else 9):
		for k in 16:
			var d := Vector2.from_angle(TAU * k / 16.0 - 0.6); var q := d * far + Vector2(0.0 if d.x > 0.2 else (-it.size.x if d.x < -0.2 else -it.size.x * 0.5), (d.y - 1.0) * it.size.y * 0.5)
			if _fits(it, q, r, hard): return q
	return null
const AROUND := [14.0, 28.0, 44.0, 64.0, 88.0, 116.0, 150.0, 190.0, 240.0]
var _off := {}                           ## where a name stood last time, from its square: it stays there as long as the place is free
var runs: Array[Rect2] = []              ## the runways with their numbers, as they lie on the glass: no word on them
static func _fits(it: Dictionary, o: Vector2, r: Rect2, hard: Array[Rect2]) -> bool:
	var q := Rect2(it.p + o, it.size); if not r.encloses(q): return false
	for h: Rect2 in hard: if h.intersects(q): return false
	return true
## Where somebody is on the map: at his job on the runway, otherwise where the staff has him
func _car(id: String) -> Vector3:
	if b.w.f != null: for j: Dictionary in b.w.f.jobs: if j.id == b.staff.p[id].task.get("job", -1) and j.get("pair", "") != "": return Vector3(lerpf(-1800.0, 1800.0, float(j.get("x", 0.5))), 0, Airport.PAIRS[j.pair].z)
	return b.staff.pos_of(id)
func _teams(r: Rect2) -> void:
	var rest := {}
	for id: String in b.staff.p:
		var x: Dictionary = b.staff.p[id]; if x.desk != "" or x.state in ["away", "break"] or _inside(x.place) and (x.state != "way" or _inside(x.from)): continue
		var home: bool = x.state == "free"; var w := _car(id)
		var p := _field.m(w); if not r.grow(-4).has_point(p): continue
		if home and hand.airport.show != "teams": continue
		var col := UiKit.CAR if not home else UiKit.M_PARKED
		if x.state == "way": var to := _field.m(b.place_pos(x.place)); if to.distance_to(p) > 16.0: UiKit.dash(self, PackedVector2Array([p, to]), UiKit.fade(UiKit.CAR, 0.8), 2.0, 7.0, 6.0, Time.get_ticks_msec() * 0.02)
		draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), col, id == hand.person or not home); if id == hand.person: draw_rect(Rect2(p - Vector2(11, 11), Vector2(22, 22)), UiKit.ON, false, 2.0)
		touch(Rect2(p - Vector2(16, 16), Vector2(32, 32)), func() -> void: hand.take("person", id))
		if home: rest.get_or_add((p / 14.0).round(), [p, []])[1].append(x.short); continue
		var said: Array = b.clerk.says(id); _labels.add("p" + id, p, x.short, said[0], "car", {"r": 9.0, "col2": UiKit.ARR if said[1] else UiKit.CAR, "prio": 2})
	for k: Vector2 in rest: _labels.add("rest%s" % k, rest[k][0], ", ".join(PackedStringArray(rest[k][1])), "", "car", {"r": 9.0, "col2": UiKit.CAR, "dim": 0.4, "prio": 0})      # who waits at the same place has one name for all
func _incidents(open: Array, r: Rect2, solid: Array) -> void:
	var tower := []; var air := []; var spots := []
	for i: Dictionary in open:
		var w := _where(i); if _inside(i.place): tower.append(i); continue
		if i.place == "out" or w.y > 60.0 or not r.grow(-16).has_point(_field.m(w)): air.append(i); continue
		spots.append([_field.m(w), i])
	# two at the same place stand side by side
	var taken := []
	for q: Array in spots:
		var p: Vector2 = q[0]; while taken.any(func(o: Vector2) -> bool: return o.distance_to(p) < 34.0) or _notes.any(func(o: Rect2) -> bool: return o.grow(20.0).has_point(p)): p += Vector2(36, 0)
		taken.append(p); _spot(p, q[1]); solid.append([Rect2(p - Vector2(18, 18), Vector2(36, 36)), 90.0])
	# what is inside the tower stands in one line below, always at the same place
	if not tower.is_empty():
		var x := r.position.x + 18.0; var y := r.end.y - 25.0; put(x, y - 17, 140, 34, "In the tower", 24, UiKit.DIM); for k in tower.size(): _spot(Vector2(x + 168 + k * 36, y), tower[k])
		solid.append([Rect2(x - 4, y - 20, 160.0 + 36.0 * tower.size(), 40), 90.0])
	if not air.is_empty(): put(r.position.x + 18, r.position.y + 8, 130, 34, "Not here", 24, UiKit.DIM); for k in air.size(): _spot(Vector2(r.position.x + 148 + k * 36, r.position.y + 25), air[k])
func _spot(p: Vector2, i: Dictionary) -> void:
	if i.id == hand.incident().get("id", 0): draw_rect(Rect2(p - Vector2(20, 20), Vector2(40, 40)), UiKit.ON, false, 2.5)
	mark(p, i, 28.0); touch(Rect2(p - Vector2(18, 18), Vector2(36, 36)), func() -> void: hand.take("incident", i.id))
# ------------------------------------------------------------------ the two runways
func _runways(x: float) -> void:
	var lanes: Dictionary = b.runways.lanes(); var turning: bool = b.runways.turning > 0.0; var y := TOP + 8.0; var land: Array = b.clerk.landings(); var real: int = land[0]; var other: String = "09" if Sim.rwy_config.flow == "WEST" else "27"; var w := CARDS
	put(x + 18, y, 190, 30, "Landings an hour", 21, UiKit.DIM); put(x + 18, y + 26, 90, 40, str(real), 34, UiKit.WAIT if real < land[1] - 4 else UiKit.ON, true); fit(x + 74, y + 28, 142, 38, "asked for %d" % land[1], 21, UiKit.DIM)
	button(Rect2(x + 222, y + 6, 58, 54), "–", func() -> void: _rate(-2), {"sz": 32}); button(Rect2(x + 288, y + 6, 58, 54), "+", func() -> void: _rate(2), {"sz": 32})
	var t := "East" if Sim.rwy_config.flow == "WEST" else "West"; button(Rect2(x + 366, y + 6, w - 384, 54), "Turning, %d min left" % ceili(b.runways.turning / 60.0) if turning else "Land the other way, runways %s" % other, func() -> void: hand.give("turn", func(sure: bool) -> Dictionary: return b.runways.turn(t.to_upper(), sure), "Land the other way, runways %s." % other), {"dead": turning, "key": "turn", "sz": 23})
	UiKit.hline(self, x, size.x, y + 70); y += 78.0; var cw := w * 0.5; var k := 0; UiKit.vline(self, x + cw, y - 8, size.y)
	for p: String in Airport.PAIRS: _card(p, lanes[p], Rect2(x + k * cw, y, cw, size.y - y)); k += 1
func _rate(by: int) -> void: var now: int = b.runways.wish if b.runways.wish > 0 else b.runways.rate; hand.give("rate", func(_s: bool) -> Dictionary: return b.runways.set_rate(now + by), "%d landings an hour, please." % (now + by))
## "good braking". A dry runway brakes well: the word dry is said once
static func _brakes(s: String) -> String: return {"dry": "good braking", "nil": "no braking"}.get(s, s + " braking")
func _card(p: String, st: Dictionary, r: Rect2) -> void:
	var x := r.position.x + 18.0; var w := r.size.x - 34.0; var y := r.position.y; var end: String = p.split("/")[1] if Sim.rwy_config.flow == "WEST" else p.split("/")[0]; var shut: bool = Sim.closed_runways.has(p); var u: float = b.runways.until.get(p, 0.0); var use := []
	if end in Sim.rwy_config.arr: use.append("landing")
	if end in Sim.rwy_config.dep: use.append("take-off")
	put(x, y, 90, 44, end, 34, UiKit.ON, true); fit(x + 92, y + 2, w - 92, 42, ("Closed" + (" until " + b.clock(u) if u > b.time else "")) if shut else ("Somebody works on it" if st.state == "works" else "Open, " + " and ".join(PackedStringArray(use))), 24, UiKit.BAD if shut else UiKit.TEXT, shut, UiKit.RIGHT); y += 46.0
	var f := b.w.f; var ice: int = 6 if f == null else f.worst(p); fit(x, y, w, 30, BossBrain.up(str(Sim.closed_runways[p]).replace(" of the runway", "").replace(" on the runway", "").replace(" near the planes", "")) if shut and str(Sim.closed_runways[p]) != "" else "%s, %s" % [st.surface, _brakes(BossBrain.low(str(st.braking)))], 22, UiKit.WAIT if ice < 4 or shut else UiKit.DIM); y += 30.0
	var n := -1.0; for a: Aircraft in Sim.aircraft: if a.phase == PH.ARRIVAL and not a.on_ground and AirportField.SIDE.get(a.approach_runway if a.approach_runway != "" else a.assigned_runway, "") == p: var d := final_nm(a); if d >= 0.0 and (n < 0.0 or d < n): n = d
	var near: String = ("Next one is about to land" if n < 1.5 else "Next one %.0f miles out" % n) if n >= 0.0 else "Nobody on the approach"; put(x, y, w, 26, near, 21, UiKit.DIM); put(x, y + 26, w, 26, "Checked %s ago" % (BossBrain.mins(st.inspected_min * 60.0) if st.inspected_min < 120 else "%d hours" % int(st.inspected_min / 60.0)) + (", due" if st.due else ""), 21, UiKit.WAIT if st.due else UiKit.DIM); y += 58.0
	var bw := (w - 8.0) * 0.5; var bh := minf(56.0, (r.end.y - y - 20.0) / 3.0); var l := []
	var team := func(t: String, what: String, g: Callable) -> Array: return [t, func() -> void: hand.give(what + p, g, "Runway %s: %s." % [end, BossBrain.low(t)]), what + p]
	if shut: l = [team.call("Quick look, then open", "quick", func(s_: bool) -> Dictionary: return b.runways.reopen(p, "quick look", s_)), team.call("Full check, then open", "full", func(s_: bool) -> Dictionary: return b.runways.reopen(p, "full", s_)), team.call("Open it now", "open", func(s_: bool) -> Dictionary: return b.runways.reopen(p, "at once", s_)), team.call("Sweep it", "sweep", func(s_: bool) -> Dictionary: return b.runways.clean(p, "sweep", s_))]
	else: l = [team.call("Inspect it", "inspect", func(s_: bool) -> Dictionary: return b.runways.inspect(p, s_)), team.call("Chase the birds", "birds", func(s_: bool) -> Dictionary: return b.runways.birds(p, s_)), team.call("Sweep it", "sweep", func(s_: bool) -> Dictionary: return b.runways.clean(p, "sweep", s_)), team.call("Close 10 min", "close10", func(s_: bool) -> Dictionary: return b.runways.close(p, 10, "Closed for ten minutes", s_)), team.call("Close it", "close", func(s_: bool) -> Dictionary: return b.runways.close(p, 0, "", s_))]
	if f != null and Sim.wx.precip == "snow" and not shut: l[2] = team.call("Clear the snow", "plough", func(s_: bool) -> Dictionary: return b.runways.clean(p, "plough" if AirportField.JOBS.has("plough") else "sweep", s_))
	for q in l.size(): button(Rect2(x + (q % 2) * (bw + 8.0), y + int(q / 2.0) * (bh + 8.0), bw, bh), l[q][0], l[q][1], {"key": l[q][2], "sz": 22})
var _notes: Array = []                   ## what is written on the runways: no mark may lie on it
func _note(x: float, y: float, s: String, col: Color, al := UiKit.CENTER) -> void: var w := UiKit.width(s, 24); _notes.append(Rect2(x - w * 0.5, y - 14, w, 28)); draw_rect(Rect2(x - w * 0.5 - 6, y - 13, w + 12, 26), UiKit.fade(UiKit.BG, 0.82)); put(x - 260, y - 16, 520, 32, s, 24, col, false, al)
func _lights() -> void:
	var f: AirportField = b.w.f if b != null else Game.field; if f == null: return
	for p: String in Airport.PAIRS:
		var v := f.light(p); var z: float = Airport.PAIRS[p].z; var col := UiKit.WAIT if v < 0.9 else UiKit.GO; for k in 41: draw_circle(_field.at(lerpf(Airport.PAIRS[p].x0, Airport.PAIRS[p].x1, k / 40.0), z - 34.0), 2.5, col if k / 40.0 <= maxf(v, 0.02) else UiKit.FAINT); draw_circle(_field.at(lerpf(Airport.PAIRS[p].x0, Airport.PAIRS[p].x1, k / 40.0), z + 34.0), 2.5, col if k / 40.0 <= maxf(v, 0.02) else UiKit.FAINT)
		_note(_field.at(0, z).x, _field.at(0, z).y, "%d of 100 lamps work, step %d" % [int(round(v * 100.0)), int(Game.lighting.rwy.get(p, 0))], col if v < 0.9 else UiKit.TEXT)
	for e: String in AirportField.ENDS:
		var v := f.light("als_" + e); var west: bool = e.begins_with("09"); var z: float = Airport.PAIRS[AirportField.SIDE[e]].z; var x0: float = Airport.PAIRS[AirportField.SIDE[e]].x0 - 260.0 if west else Airport.PAIRS[AirportField.SIDE[e]].x1 + 320.0      # behind the name of the runway
		for k in 6: draw_circle(_field.at(x0 + (-1.0 if west else 1.0) * 34.0 * k, z), 3.5, (UiKit.GO if v > 0.9 else UiKit.WAIT) if k / 6.0 < maxf(v, 0.02) or v > 0.9 else UiKit.FAINT)
	var tx := f.light("taxi"); var sb := f.light("stopbars"); put(_foot_x(), size.y - 42, 900, 34, "Taxiways %s, stop bars %s" % ["lit" if tx > 0.9 else ("dark" if tx < 0.05 else "%d of 100" % int(tx * 100.0)), "work" if sb > 0.9 else "do not all work"], 25, UiKit.TEXT if minf(tx, sb) > 0.9 else UiKit.WAIT)
## The line at the bottom begins behind "In the tower" and its marks
func _foot_x() -> float: var n: int = b.incidents.open().filter(func(i: Dictionary) -> bool: return _inside(i.place)).size() if b != null else 0; return 18.0 if n == 0 else 200.0 + n * 36.0
func _surface() -> void:
	var f: AirportField = b.w.f if b != null else Game.field; if f == null: return
	var dots: Array = [] if b == null else b.staff.p.keys().filter(func(id: String) -> bool: return b.staff.p[id].state in ["way", "work"] and b.staff.p[id].desk == "").map(func(id: String) -> Vector2: return _field.m(_car(id)))
	for p: String in Airport.PAIRS:
		var z: float = Airport.PAIRS[p].z
		for k in 3:
			var c := f.code(p, k); var x0: float = Airport.PAIRS[p].x0 - 60.0; var part: float = (Airport.PAIRS[p].x1 + 60.0 - x0) / 3.0; var a := _field.at(x0 + part * k, z - 30.0); var e := _field.at(x0 + part * (k + 1), z + 30.0); var col := UiKit.GO if c >= 5 else (UiKit.ARR if c >= 3 else UiKit.WAIT); draw_rect(Rect2(a, e - a).grow_individual(-3, 5, -3, 5), UiKit.fade(col, 0.24)); draw_rect(Rect2(a, e - a).grow_individual(-3, 5, -3, 5), col, false, 1.5)
			var m := (a + e) * 0.5; var brakes := _brakes(AirportField.BRAKING[c]); var full := "%s, %s" % [f.surface_text(p, k), brakes]; var at := [full, 0.0]; var found := false
			for say: String in [full, brakes]:      # beside the car that works there, not under it; where it is tight only how it brakes
				var half := UiKit.width(say, 24) * 0.5 + 12.0; var free := maxf(0.0, (e.x - a.x) * 0.5 - half + 5.0)
				for d: float in [0.0, -free, free]: if not found and not dots.any(func(o: Vector2) -> bool: return absf(o.x - m.x - d) < half and absf(o.y - m.y) < 22.0): at = [say, d]; found = true
			_note(m.x + at[1], m.y, at[0], UiKit.TEXT)
	var birds: int = f.flocks.filter(func(o: Dictionary) -> bool: return not o.away).size(); put(_foot_x(), size.y - 42, 900, 34, "%s near the runways, wind %03d at %d" % ["No birds" if birds == 0 else ("One flock of birds" if birds == 1 else "%d flocks of birds" % birds), int(Sim.wx.wind_dir), int(Sim.wx.wind_kt)], 25, UiKit.TEXT)
