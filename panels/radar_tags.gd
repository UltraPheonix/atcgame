extends RefCounted
## Places data blocks around their targets without overlaps. Used by the radar and the surface display.
## Greedy: important blocks first, each tries 8 directions at a few distances and keeps the cheapest; staying put is cheap,
## so blocks do not hop about. Blocks glide to a new place.

const DIRS := [Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]
var state := {}     ## key -> {dir, len, off: Vector2 (drawn offset of the block centre), manual: Vector2 or null}

func forget(alive: Dictionary) -> void:
	for k in state.keys():
		if not alive.has(k): state.erase(k)

func set_manual(key: Variant, off: Variant) -> void:
	if not state.has(key): state[key] = {"dir": 0, "len": 0, "off": off if off != null else Vector2.ZERO, "manual": off}
	else: state[key].manual = off

## items: [{key, p: Vector2 (target), size: Vector2, prio: float}]; returns key -> Rect2. `lens`: gaps between target and block to try.
func place(items: Array, bounds: Rect2, lens: Array, dt := 1.0, radius := 12.0) -> Dictionary:
	items.sort_custom(func(a, b): return a.prio > b.prio or (a.prio == b.prio and a.key < b.key))
	var out := {}; var done: Array[Rect2] = []; var leads := []
	for it in items:
		var st: Dictionary = state.get(it.key, {})
		var fresh := st.is_empty()
		if fresh: st = {"dir": it.get("pref", 0), "len": 0, "off": Vector2.ZERO, "manual": null}; state[it.key] = st
		var want: Vector2
		if st.manual != null: want = st.manual
		else:
			var bc := INF; var bd := 0; var bl := 0
			for l in lens.size():
				for d in DIRS.size():
					var c := _cost(it, _offset(it.size, d, lens[l]), items, done, leads, bounds, radius)
					c += l * 3.0 + (0.0 if d < 4 else 2.0) + (0.0 if d == st.dir and l == st.len else (6.0 if not fresh else (0.0 if d == it.get("pref", 0) else 1.0)))
					if c < bc: bc = c; bd = d; bl = l
				if bc < 1.0: break
			st.dir = bd; st.len = bl; want = _offset(it.size, bd, lens[bl])
		st.off = want if fresh or st.off == Vector2.ZERO else st.off.lerp(want, clampf(dt * 9.0, 0.0, 1.0))
		var r := Rect2(it.p + st.off - it.size * 0.5, it.size)
		out[it.key] = r; done.append(Rect2(it.p + want - it.size * 0.5, it.size)); leads.append([it.p, it.p + want])
	return out

static func _offset(sz: Vector2, d: int, l: float) -> Vector2:
	var v: Vector2 = DIRS[d]
	return Vector2(v.x * (sz.x * 0.5 + l * (0.75 if v.y != 0.0 else 1.0)), v.y * (sz.y * 0.5 + l * (0.6 if v.x != 0.0 else 1.0)))

func _cost(it: Dictionary, off: Vector2, items: Array, done: Array, leads: Array, bounds: Rect2, radius: float) -> float:
	var r := Rect2(it.p + off - it.size * 0.5, it.size); var c := 0.0
	if not bounds.encloses(r): c += 60.0
	for q in done:
		if q.intersects(r): c += 40.0 + 60.0 * q.intersection(r).get_area() / r.get_area()
	for o in items:
		if o.key != it.key and r.grow(radius * 0.5).has_point(o.p): c += 22.0
	for l in leads:
		if Geometry2D.segment_intersects_segment(l[0], l[1], it.p, it.p + off) != null: c += 9.0
	return c

## Where the leader line meets the block.
static func attach(p: Vector2, r: Rect2) -> Vector2:
	return Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
