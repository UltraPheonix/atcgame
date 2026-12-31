class_name BossOpMap
## A serious emergency on the map of the airport: the scene, the west gate where the city's cars wait, every car on its way with the road before it and its minutes.

static func draw(p: BossPanel, field: KitField, labels: KitLabels, r: Rect2, solid: Array) -> void:
	var cars := []      # [where, key, name, words]: cars that drive close together share one label
	for o: BossOp in p.b.ops.live.values():
		var at := field.m(p.b.ops.spot(o)); var out: bool = BossWorld.level(o.scene()) == 99 and r.grow(-10).has_point(at) and o.scene() != "out"; var big: bool = o.i.id == p.hand.incident().get("id", 0)
		if out: p.draw_arc(at, 34.0, 0, TAU, 40, UiKit.fade(UiKit.BAD if o.i.stage >= 2 else UiKit.WAIT, 0.9 if big else 0.5), 2.5, true)
		var gate := field.m(p.b.place_pos(BossOps.MEET)); var city: bool = BossOp.CITY.any(o.mine)
		if city and r.has_point(gate): UiKit.box(p, Rect2(gate - Vector2(9, 9), Vector2(18, 18)), UiKit.BG, 2, UiKit.TEXT, 2); labels.add("gate%d" % o.i.id, gate, "West gate", "open" if o.on("gate") else "shut", "", {"r": 13.0}); solid.append([Rect2(gate - Vector2(11, 11), Vector2(22, 22)), 60.0])
		var stand := {}
		for u: String in p.b.ops.units:
			var x: Dictionary = p.b.ops.units[u]; if x.op != o.i.id: continue
			var c := field.m(p.b.ops.at(u))
			if x.state == "there":
				if u in BossOp.CITY and not o.there(u): c = gate + Vector2(0, 22 + 16 * stand.get("g", 0)); stand.g = int(stand.get("g", 0)) + 1
				elif not out: continue
				else: var n: int = stand.get("s", 0); stand.s = n + 1; c = at + Vector2.from_angle(-2.4 + 0.62 * n) * 34.0
			if not r.grow(-6).has_point(c): c = c.clamp(r.position + Vector2(14, 14), r.end - Vector2(14, 14))
			if x.state == "way": _road(p, field, p.b.ops.way(u), p.b.ops.gone(u), r)
			p.draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), UiKit.CAR); if x.state != "way": continue
			var called := BossBrain.up(BossOps.name_of(u).trim_prefix("The ")); var with := cars.filter(func(q: Array) -> bool: return q[0].distance_to(c) < 70.0)
			if with.is_empty(): cars.append([c, "u" + u, called, "there " + p.b.clock(x.t)])
			else: with[0][3] += "\n%s %s" % [called, p.b.clock(x.t)]
	for q: Array in cars: labels.add(q[1], q[0], q[2], q[3], "car", {"r": 9.0})
## The rest of its way, along the roads it takes
static func _road(p: BossPanel, field: KitField, w: FieldKit.Way, k: float, r: Rect2) -> void:
	var l := PackedVector2Array([field.m(w.pos(w.len * k))]); for n in w.p.size(): if w.at[n] > w.len * k: l.append(field.m(w.p[n]))
	for n in l.size(): l[n] = l[n].clamp(r.position + Vector2(4, 4), r.end - Vector2(4, 4))
	if l.size() > 1: UiKit.dash(p, l, UiKit.fade(UiKit.CAR, 0.85), 2.0, 7.0, 6.0, Time.get_ticks_msec() * 0.02)
