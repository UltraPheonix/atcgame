extends FirmPanel
## The large screen in the office on floor 7: the whole airport from above, live. What is closed lies there in hatching with its price, what is being built is yellow. On the right the part that is chosen,
## the others, and how far it is to the next tower.

var _field := KitField.new()
var _ground := Control.new()
var _was := ""
var chosen := ""
const LIST := 820.0
## Where a part of the airport lies that has no gates of its own: x, z in metres
const AT := {"shops_hall": Vector2(-250, 106), "lounge": Vector2(40, 106), "car_park": Vector2(330, 186), "fuel_farm": Vector2(900, 60), "crew_rooms": Vector2(0, 186), "tower_systems": Vector2(-170, 186), "workshop": Vector2(-420, 186)}
func _title() -> String: return "The whole airport"

func build() -> void:
	_ground.set_anchors_preset(PRESET_FULL_RECT); _ground.size = size; _ground.show_behind_parent = true; _ground.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_ground); _ground.draw.connect(_paint_ground)
func _map() -> Rect2: return Rect2(0, TOP, size.x - LIST, size.y - TOP)
func _draw() -> void: _hits.clear(); _nums.clear(); shown.clear(); paint()                          # the ground lies behind and has its own black
func _paint_ground() -> void:
	_ground.draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG); var shut := {}; for p: String in Sim.closed_runways: shut[p] = true
	_field.draw(_ground, {"closed": shut, "use": Sim.rwy_config.get("arr", []) + Sim.rwy_config.get("dep", []), "letters": false, "numbers": false})
func tick(dt: float) -> void:
	_field.look(_map(), Vector2(0, -330), 3900.0, 1.0); var now := "%s %s" % [Sim.closed_runways.keys(), Sim.rwy_config]
	if now != _was: _was = now; _ground.queue_redraw()
	super(dt)

func paint() -> void:
	var n := Sim.aircraft.size(); top("The whole airport", "%d planes here or on the way" % n); var r := _map()
	for a: Aircraft in Sim.aircraft:
		if a.phase == PH.CRASHED or not a.on_ground and a.pos.y > 700.0: continue
		if r.grow(-8).has_point(_field.m(a.pos)): _field.plane(self, a, UiKit.ac_color(a) if not a.phase in [PH.PARKED, PH.ARRIVED] else UiKit.M_PARKED, 34.0)
	if co == null: draw_rect(Rect2(r.end.x, TOP, LIST, size.y), UiKit.BG); UiKit.vline(self, r.end.x, TOP, size.y); fit(r.end.x + EDGE, 200, LIST - EDGE * 2, 120, "With your own company you open closed parts of the airport here.", 32, UiKit.DIM); return
	var l: Array = co.growth.list(); l.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return _rank(a) < _rank(c) if _rank(a) != _rank(c) else a.price < c.price); var open := l.filter(func(g: Dictionary) -> bool: return g.status != "done")
	if chosen == "" or not l.any(func(g: Dictionary) -> bool: return g.id == chosen): chosen = open[0].id if not open.is_empty() else ""
	for g: Dictionary in open: _part(g)
	draw_rect(Rect2(r.end.x, TOP, LIST, size.y - TOP), UiKit.BG); UiKit.vline(self, r.end.x, TOP, size.y); _list(r.end.x + EDGE, l, open); _goal(r.end.x + EDGE)
	if note != "": super.paint()
func page() -> void: pass
static func _rank(g: Dictionary) -> int: return {"building": 0, "open": 1, "locked": 2, "done": 3}.get(g.status, 2)

## A closed part on the map
func _part(g: Dictionary) -> void:
	var d: Dictionary = co.growth.of(g.id); var on: bool = g.id == chosen; var col := UiKit.WAIT if g.status == "building" else (UiKit.ON if on else UiKit.DIM if g.status == "open" else UiKit.FAINT); var box := Rect2()
	if d.has("runway"): var p: Dictionary = Airport.PAIRS[d.runway]; var c := _field.at(0.0, p.z); box = Rect2(c - Vector2(1560.0 * _field.s, 17), Vector2(3120.0 * _field.s, 34))
	elif d.has("closed"):
		for s: String in d.closed: var q := _field.at(Airport.stands[s].x, Airport.stands[s].z); box = Rect2(q, Vector2.ZERO) if box.size == Vector2.ZERO and box.position == Vector2.ZERO else box.expand(q)
		box = box.grow_individual(16, 26, 16, 12)
	else: var c := _field.at(AT[g.id].x, AT[g.id].y); box = Rect2(c - Vector2(13, 13), Vector2(26, 26))
	touch(box.grow(6), func() -> void: chosen = g.id); var hot := box.grow(6).has_point(_hot)
	if d.has("runway") or d.has("closed"):
		draw_rect(box, Color(UiKit.BG, 0.55)); var x := box.position.x - box.size.y; while x < box.end.x: var a := Vector2(maxf(x, box.position.x), box.end.y - maxf(0.0, box.position.x - x)); var e := Vector2(minf(x + box.size.y, box.end.x), box.end.y - (minf(x + box.size.y, box.end.x) - x)); draw_line(a, e, Color(col, 0.35), 2.0, true); x += 15.0
	else: draw_rect(box.grow(-4), Color(col, 0.35))
	draw_rect(box, col, false, 3.0 if on or hot else 1.5); var t: String = "Ready tomorrow" if g.status == "building" and g.days_left <= 1 else ("%d days" % g.days_left if g.status == "building" else m(g.price)); var w := UiKit.width(t, 24, true) + 18.0; var ty := box.end.y + 5.0 if not d.has("runway") else box.position.y - 41.0
	if d.has("closed") and box.get_center().y < _field.at(0, -60).y: ty = box.position.y - 41.0
	var tag := Rect2(box.get_center().x - w * 0.5, ty, w, 34); draw_rect(tag, UiKit.BG); put(tag.position.x, tag.position.y, w, 34, t, 24, col, true, UiKit.CENTER)

func _list(x: float, l: Array, open: Array) -> void:
	var w := LIST - EDGE * 2.0; var y := 84.0
	if open.is_empty(): y = head(x, y, w, "Everything is open"); fit(x, y, w, 80, "Every part of this airport works, and all of it is yours.", M, UiKit.DIM); return
	var g: Dictionary = l.filter(func(q: Dictionary) -> bool: return q.id == chosen)[0]; var d: Dictionary = co.growth.of(g.id); y = head(x, y, w, g.name, m(g.price) if g.status != "done" else "open"); fit(x, y, w, 76, g.text if g.status != "done" else g.visible, 26, UiKit.TEXT); y += 82
	var b := []; if float(d.get("rate", 0.0)) > 0.0: b.append("about %d more planes an hour" % roundi(d.rate))
	if d.has("pax"): b.append("$%.2f more for every passenger" % d.pax)
	if d.has("tonne"): b.append("$%.2f for every tonne that leaves" % d.tonne)
	b.append("%s a day to keep" % m(co.ledger.price(d.upkeep))); fit(x, y, w, 62, BossBrain.up(", ".join(PackedStringArray(b))) + ".", C, UiKit.DIM); y += 68
	match g.status:
		"open": twice(Rect2(x, y, w, 66), "Build it, %s" % m(g.price), "Yes, spend %s" % m(g.price), func() -> void: answer(co.growth.start(g.id)), {"sz": 28, "tint": UiKit.GO})
		"building": fit(x, y, w, 60, "The builders are at work. Ready in %d day%s." % [g.days_left, "" if g.days_left == 1 else "s"], M, UiKit.WAIT)
		"locked": fit(x, y, w, 62, " ".join(PackedStringArray(g.reasons)), 26, UiKit.WAIT)
	y += 86; var left := open.filter(func(q: Dictionary) -> bool: return q.id != chosen); var h := minf(50.0, (800.0 - y) / maxi(left.size(), 1))
	for q: Dictionary in left:
		var r := Rect2(x, y, w, h - 2); var hot := touch(r, func() -> void: chosen = q.id); shown.append([q.name, func() -> void: chosen = q.id, true]); if hot: draw_rect(r, UiKit.UP2)
		var c := UiKit.FAINT if q.status == "locked" else (UiKit.WAIT if q.status == "building" else UiKit.TEXT); fit(x + 6, y, w - 180, h - 2, q.name, 25, c); put(x, y, w - 6, h - 2, m(q.price) if q.status != "building" else "building", 25, c if co.s.cash >= q.price or q.status == "building" else UiKit.FAINT, false, UiKit.RIGHT); UiKit.hline(self, x, x + w, y + h - 1); y += h
## How far it is to the next tower
func _goal(x: float) -> void:
	var g := Places.goal(co); var w := LIST - EDGE * 2.0; var y := 826.0; y = head(x, y, w, g.name, m(g.price))
	for i: Dictionary in g.items:
		put(x, y, 330, 42, i.text, 24, UiKit.DIM); UiKit.bar(self, Rect2(x + 320, y + 17, w - 560, 9), float(i.now) / float(i.need), UiKit.GO if i.done else UiKit.ON)
		put(x, y, w, 42, "%s of %s" % [m(i.now), m(i.need)] if i.id == "cash" else "%d of %d" % [i.now, i.need], 23, UiKit.GO if i.done else UiKit.TEXT, false, UiKit.RIGHT); y += 44
	if g.done: fit(x, y + 2, w, 34, "You could buy it. It comes with the next version, and your money waits.", 23, UiKit.GO)
