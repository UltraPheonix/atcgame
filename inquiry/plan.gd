extends Control
## A small map of the replay seen from above, north up: runways, taxiways, where both aircraft came from and where they are.
const COL_A := UiKit.ARR
const COL_B := UiKit.DEP
var stage                          ## replay_stage.gd
var _c := Vector2.ZERO
var _s := 0.1                      ## pixels a metre
var _trail := {}
var _roads := PackedVector3Array() ## taxiway lines, two points each
var _wait := 0.0

func setup(s) -> void:
	stage = s; _trail.clear(); _roads.clear()
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.kind != "runway" and e.kind != "stand" and e.a < e.b: _roads.append(Airport.nodes[e.a].p); _roads.append(Airport.nodes[e.b].p)
	for id in [stage.a, stage.b]:
		if id < 0: continue
		var tr = stage.track(id); var pts := PackedVector3Array(); var t: float = maxf(stage.t0, tr.first_t())
		while t <= minf(stage.stop_at, tr.last_t()): pts.append(tr.pos(t)); t += 1.0
		pts.append(tr.pos(minf(stage.stop_at, tr.last_t()))); _trail[id] = pts
	_fit(true)

func _process(d: float) -> void: # fifteen pictures a second are plenty for a map
	_wait -= d
	if _wait > 0.0 or stage == null or not is_visible_in_tree(): return
	_wait = 0.066; _fit(false); queue_redraw()

## Shows both aircraft and the place where they met, closing in as they do.
func _fit(now: bool) -> void:
	if stage == null or stage.rec == null or not stage.is_open: return
	var lo := Vector2(INF, INF); var hi := -lo
	for id in _trail:
		for p in [stage.track(id).pos(stage.t), stage.track(id).pos(stage.stop_at)]: lo = lo.min(Vector2(p.x, p.z)); hi = hi.max(Vector2(p.x, p.z))
	var span := maxf(maxf(hi.x - lo.x, (hi.y - lo.y) * size.x / maxf(size.y, 1.0)) * 1.35, 900.0); var c := (lo + hi) * 0.5; var s := size.x / span; var k := 1.0 if now else 0.2
	_c = _c.lerp(c, k); _s = exp(lerpf(log(_s), log(s), k))

func _p(v: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(v.x, v.z) - _c) * _s

func _draw() -> void:
	UiKit.box(self, Rect2(Vector2.ZERO, size), Color(UiKit.BG, 0.80), 7, Color(UiKit.LINE, 0.7), 1)
	if stage == null or stage.rec == null or not stage.is_open: return
	var inside := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	if _s > 0.045:
		for k in _roads.size() / 2: _seg(inside, _p(_roads[k * 2]), _p(_roads[k * 2 + 1]), Color(UiKit.LINE2, 0.55), maxf(1.0, 22.0 * _s))
	for k in Airport.PAIRS:
		var r: Dictionary = Airport.PAIRS[k]; var a := _p(Vector3(r.x0, 0, r.z)); var b := _p(Vector3(r.x1, 0, r.z))
		_seg(inside, a, b, Color("5d7180"), maxf(3.0, 45.0 * _s))
		var n: PackedStringArray = k.split("/")
		if _s * 3000.0 > 70.0:
			for q in [[a, n[0], 1.0], [b, n[1], -1.0]]:
				var at: Vector2 = q[0] + Vector2(q[2] * 20.0, -maxf(6.0, 24.0 * _s) - 6.0)
				if inside.grow(-16).has_point(at): UiKit.label(self, Rect2(at - Vector2(22, 9), Vector2(44, 18)), q[1], 13, UiKit.DIM, UiKit.CENTER)
	for id in _trail:
		var col: Color = COL_A if id == stage.a else COL_B; var pts: PackedVector3Array = _trail[id]
		for j in pts.size() - 1:
			var past: bool = maxf(stage.t0, stage.track(id).first_t()) + j <= stage.t
			_seg(inside, _p(pts[j]), _p(pts[j + 1]), Color(col, 0.9 if past else 0.22), 2.0 if past else 1.0)
		var tr = stage.track(id); var p := _p(tr.pos(stage.t))
		if inside.grow(-6).has_point(p):
			UiKit.tri(self, p, 8.0, tr.val(stage.t, 4), col)
	# scale
	var m := 200.0
	for x in [500.0, 1000.0, 1852.0, 3704.0, 9260.0]: if m * _s < 46.0: m = x
	var y := size.y - 14.0; draw_line(Vector2(14, y), Vector2(14 + m * _s, y), UiKit.DIM, 2.0); UiKit.text(self, Vector2(20 + m * _s, y + 5), "%d m" % m if m < 1500.0 else "%d miles" % roundi(m / 1852.0) if m > 2000.0 else "1 mile", 13, UiKit.DIM)

## A line cut off at the edge of the map.
func _seg(r: Rect2, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var d := b - a; var lo := 0.0; var hi := 1.0
	for q in [[d.x, r.position.x - a.x, r.end.x - a.x], [d.y, r.position.y - a.y, r.end.y - a.y]]:
		if absf(q[0]) < 0.0001:
			if q[1] > 0.0 or q[2] < 0.0: return
			continue
		var u: float = q[1] / q[0]; var v: float = q[2] / q[0]
		lo = maxf(lo, minf(u, v)); hi = minf(hi, maxf(u, v))
	if lo < hi: draw_line(a + d * lo, a + d * hi, col, w)
