extends RefCounted
## The way of a plane over the taxiways, drawn with a finger on Ground's map (panels/work_field.gd) or put together from letters on the radio glass (panels/talk_page.gd). It is always the way that
## stands in the order of the shared brain (ui/composer.gd: `b`), so the map, the card and the sentence show the same one. The letters that somebody chose himself are kept in the order as `_drawn`.

const ORDERS := ["TAXI", "TAXI_GATE"]

static func order(b: Node) -> Dictionary:
	if b != null: for t: String in ORDERS: var c: Dictionary = b.cmd_of(t); if not c.is_empty(): return c
	return {}

## The taxiways of the way that is being given, or that somebody drives already
static func of(b: Node) -> Array: return order(b).get("route", [])

## Ways to the same goal: the next one of the two or three that make sense.
static func others(b: Node) -> Array:
	var c := order(b); if c.is_empty(): return []
	var g := SurfaceRoute.goal_of(c); return SurfaceRoute.suggestions(b.ac, g) if g != "" and g != "S" else []
static func another(b: Node) -> void:
	var l := others(b); var c := order(b); if l.size() < 2: return
	var i := -1; for k in l.size(): if l[k].value == c.get("route", []): i = k
	_give(b, c, l[(i + 1) % l.size()].value, [])

## One letter more, or one less.
static func letter(b: Node, n: String) -> void:
	var c := order(b); if c.is_empty(): return
	var l: Array = c.get("_drawn", []).duplicate(); if l.has(n): l.erase(n)
	else: l.append(n)
	draw(b, l)
static func undo(b: Node) -> void: var l: Array = order(b).get("_drawn", []).duplicate(); l.pop_back(); draw(b, l)
static func draw(b: Node, l: Array) -> void:
	var c := order(b); if c.is_empty(): return
	var q: Dictionary = {"t": c.t, "entry": c.get("entry", ""), "stand": c.get("stand", "")}; if SurfaceRoute.fill(b.ac, q, l): _give(b, c, q.route, l)
static func _give(b: Node, c: Dictionary, route: Array, l: Array) -> void: b.touches += 1; b.editing = c.t; b.set_value("route", route); if b.cmd_of(c.t).is_empty(): return
	b.cmd_of(c.t)["_drawn"] = l

## A touch on the pavement: a holding point of a runway is where it goes, a taxiway is one it uses. False when it was neither.
static func touch(b: Node, p: Vector3, px_per_m: float) -> bool:
	if b == null or b.ac == null or b.pos != &"GND": return false
	var c := order(b); var reach := maxf(20.0, 16.0 / px_per_m)
	if c.is_empty(): # the first touch opens the order
		if not b.stack.is_empty() and not WorkScreen.untouched(b.stack): return false
		var t := ""; for o: String in ORDERS: var d: Dictionary = b.desc(o); if not d.is_empty() and d.enabled: t = o
		if t == "" or _entry(p, reach) == "" and not SurfaceRoute.names().has(str(SurfaceRoute.taxiway_at(p, reach).name)): return false
		b.clear(); b.pick(t); c = b.cmd_of(t); if c.is_empty(): return false
	var e := _entry(p, reach) if c.t == "TAXI" else ""
	if e != "": 
		for rw: String in [str(c.get("runway", ""))] + Sim.rwy_config.dep + Airport.RWY.keys(): if Airport.RWY.has(rw) and Airport.entries(rw).any(func(q): return q.name == e):
			b.touches += 1; b.editing = c.t; if str(c.get("runway", "")) != rw: b.set_value("runway", rw)
			b.editing = c.t; b.set_value("entry", e); return true
		return true
	var n := str(SurfaceRoute.taxiway_at(p, reach).name); if not SurfaceRoute.names().has(n): return false
	letter(b, n); return true
static func _entry(p: Vector3, reach: float) -> String:
	var out := ""; var bd := reach * 1.3
	for e: String in Airport.EXITS: var q: float = Airport.nodes["H_" + e].p.distance_to(p); if q < bd: bd = q; out = e
	return out
