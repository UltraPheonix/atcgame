extends RefCounted
## Places data blocks around their targets without overlaps. Used by the radar, the surface display and the live table.
## Greedy: important blocks first, each tries 16 places round its target at a few distances and keeps the cheapest. A good place is kept
## as long as it stays good, so blocks do not hop about. Blocks glide to a new place.
## The words that belong to the map itself (taxiway letters, fixes, miles) are kept here too: they give way to a block that must lie on them.

const DIRS := [Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1),
	Vector2(0.5, -1), Vector2(-0.5, -1), Vector2(0.5, 1), Vector2(-0.5, 1), Vector2(1, -0.5), Vector2(1, 0.5), Vector2(-1, -0.5), Vector2(-1, 0.5)]
const NEVER := 40.0 ## from this weight on a fixed thing must not even be touched
var glide := true   ## false: a block stands at its new place at once
var state := {}     ## key -> {dir, len, off: Vector2 (drawn offset of the block centre), manual: Vector2 or null, age: s since it moved, rest: s until it looks again}

func forget(alive: Dictionary) -> void:
	for k in state.keys():
		if not alive.has(k): state.erase(k)

func set_manual(key: Variant, off: Variant) -> void:
	if not state.has(key): state[key] = {"dir": 0, "len": 0, "off": off if off != null else Vector2.ZERO, "manual": off, "age": 99.0, "rest": 0.0}
	else: state[key].manual = off

## items: [{key, p: Vector2 (target), size: Vector2, prio: float, line: Vector2 (optional: end of its track line)}]; returns key -> Rect2.
## `lens`: gaps between target and block to try. `fixed`: [[Rect2, weight]] things that blocks should leave free, from 3 (a pity) to 90 (never).
func place(items: Array, bounds: Rect2, lens: Array, dt := 1.0, radius := 12.0, fixed := []) -> Dictionary:
	items.sort_custom(func(a, b): return a.prio > b.prio or (a.prio == b.prio and a.key < b.key))
	var out := {}; var done: Array[Rect2] = []; var leads := []
	for it in items:
		var st: Dictionary = state.get(it.key, {})
		var fresh := st.is_empty()
		if fresh: st = {"dir": it.get("pref", 0), "len": 0, "off": Vector2.ZERO, "manual": null, "age": 99.0, "rest": 0.0}; state[it.key] = st
		st.age += dt; st.rest -= dt
		var want: Vector2
		if st.manual != null: want = st.manual
		else:
			var near := _near(it, items, done, leads, fixed, lens[-1], radius); var loyal := 0.0; var bc := INF; var bd: int = st.dir; var bl: int = mini(st.len, lens.size() - 1)
			if not fresh: loyal = 10.0 + maxf(0.0, 3.0 - st.age) * 3.0; bc = _cost(it, bd, bl, lens, near, bounds) # a block that has just moved stays put unless it is really in the way
			if bc > loyal and st.rest <= (0.0 if glide or bc < 75.0 else 0.3): # one that lies on another looks again soon
				for l in lens.size():
					for d in DIRS.size():
						var more := loyal if not fresh else (0.0 if d == it.get("pref", 0) else 1.0); var c := _cost(it, d, l, lens, near, bounds, bc - more) + more
						if c < bc: bc = c; bd = d; bl = l
					if bc <= loyal + (l + 1) * 6.0: break # further out cannot be better
				st.rest = 0.4
				if not fresh and (bd != st.dir or bl != st.len): st.age = 0.0
			st.dir = bd; st.len = bl; want = _offset(it.size, bd, lens[bl])
		st.off = want if fresh or not glide or st.off == Vector2.ZERO else st.off.lerp(want, clampf(dt * 6.0, 0.0, 1.0))
		var r := Rect2(it.p + st.off - it.size * 0.5, it.size); var w := Rect2(it.p + want - it.size * 0.5, it.size)
		out[it.key] = r; done.append(w.grow(radius * 0.2)); leads.append([it.p, attach(it.p, w)])
	return out

static func _offset(sz: Vector2, d: int, l: float) -> Vector2:
	var v: Vector2 = DIRS[d]
	return Vector2(v.x * (sz.x * 0.5 + l * (0.75 if v.y != 0.0 else 1.0)), v.y * (sz.y * 0.5 + l * (0.6 if v.x != 0.0 else 1.0)))

## Everything a block of this target could possibly touch, so that trying a place is cheap.
func _near(it: Dictionary, items: Array, done: Array, leads: Array, fixed: Array, far: float, radius: float) -> Dictionary:
	var sz: Vector2 = it.size + Vector2(far, far); var z := Rect2(it.p - sz, sz * 2.0); var o := {"blocks": [], "points": [], "lines": [], "leads": [], "fixed": []}
	for q in done: if q.intersects(z): o.blocks.append(q)
	for l in leads: if Rect2(l[0], Vector2.ZERO).expand(l[1]).grow(1.0).intersects(z): o.leads.append(l)
	for f in fixed: if (f[0] as Rect2).intersects(z): o.fixed.append(f)
	for t in items:
		if t.key != it.key and z.has_point(t.p): o.points.append(Rect2(t.p, Vector2.ZERO).grow(radius * 0.5))
		if t.has("line") and Rect2(t.p, Vector2.ZERO).expand(t.line).grow(1.0).intersects(z): o.lines.append([t.p, t.line, 11.0, 0.0] if t.key == it.key else [t.p, t.line, 14.0, radius * 0.6]) # the track of another plane that ends at a block looks like the leader line of that block
	return o

## `most`: as soon as it costs that much it is no better than what was found already, and nobody asks how much worse it is.
func _cost(it: Dictionary, d: int, l: int, lens: Array, near: Dictionary, bounds: Rect2, most := INF) -> float:
	var c := l * 6.0 + (0.0 if d < 4 else (1.0 if d >= 8 else 2.0)); if c >= most: return INF
	var r := Rect2(it.p + _offset(it.size, d, lens[l]) - it.size * 0.5, it.size); var q := attach(it.p, r)
	if not bounds.encloses(r): c += 90.0; if c >= most: return INF
	for b: Rect2 in near.blocks:
		if b.intersects(r): c += 75.0 + 60.0 * b.intersection(r).get_area() / r.get_area()
		elif _cuts(it.p, q, b): c += 18.0
		if c >= most: return INF
	for f in near.fixed:
		var b: Rect2 = f[0]; var w: float = f[1]
		if b.intersects(r): c += w if w >= NEVER else w * (0.5 + 0.5 * b.intersection(r).get_area() / b.get_area())
	if c >= most: return INF
	for b: Rect2 in near.points: if b.intersects(r): c += 26.0
	for s in near.leads:
		if _cuts(s[0], s[1], r): c += 18.0
		elif Geometry2D.segment_intersects_segment(s[0], s[1], it.p, q) != null: c += 9.0
	for s in near.lines: if _cuts(s[0], s[1], r.grow(s[3])): c += s[2]
	return c

static func _cuts(a: Vector2, b: Vector2, r: Rect2) -> bool:
	return Geometry2D.segment_intersects_segment(a, b, r.position, r.end) != null or Geometry2D.segment_intersects_segment(a, b, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y)) != null

## Where the leader line meets the block.
static func attach(p: Vector2, r: Rect2) -> Vector2:
	return Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))

# ------------------------------------------------------------------ words of the map
## Adds a word. spots: centres where it may stand, best first; w: how much a block should avoid it (see place()). look: {fs, col, bold, mono, back}
static func word(words: Array, n: String, spots: Array, w: float, look: Dictionary) -> void:
	var fs: int = look.fs; var sz := Vector2(UiKit.width(n, fs, look.get("bold", false), look.get("mono", false)) + fs * 0.4, fs * 1.1); var ok := []
	for p: Vector2 in spots:
		var r := Rect2(p - sz * 0.5, sz); var fits := true
		if ok.is_empty(): for o in words: if (o.r as Rect2).grow(2.0).intersects(r): fits = false; break
		if fits: ok.append(p)
	if not ok.is_empty(): words.append({"n": n, "spots": ok, "sz": sz, "w": w, "look": look, "r": Rect2(ok[0] - sz * 0.5, sz), "at": 0})

## Lets the words give way: one that lies under something moves to its next place, or waits unseen until a place is free. True when one of them changed.
static func settle(words: Array, blocked: Array) -> bool:
	var changed := false; var moved: Array[Rect2] = []
	for o in words:
		var at := -1; var order := range(o.spots.size())
		if o.w < 5.0 and o.at > 0: order.erase(o.at); order.push_front(o.at) # one of many: it stays where it went, the others come back to their own place
		for i: int in order:
			var r := Rect2(o.spots[i] - o.sz * 0.5, o.sz); var g := r if i == o.at else r.grow(1.0 if o.at < 0 else (4.0 if o.at == 0 else 12.0)); var fits := true
			for b: Rect2 in blocked: if b.intersects(g): fits = false; break
			if fits and i > 0:
				for q in moved: if q.intersects(r): fits = false; break
				for q in words: if fits and (q.r as Rect2).intersects(r) and not is_same(q, o): fits = false
			if fits: at = i; break
		if at > 0: moved.append(Rect2(o.spots[at] - o.sz * 0.5, o.sz))
		if at != o.at: o.at = at; changed = true
	return changed

static func write(ci: CanvasItem, words: Array) -> void:
	for o in words:
		if o.at < 0: continue
		var r := Rect2(o.spots[o.at] - o.sz * 0.5, o.sz); var k: Dictionary = o.look
		UiKit.box(ci, r, k.back, 3); UiKit.label(ci, r.grow(1.0), o.n, k.fs, k.col, UiKit.CENTER, k.get("bold", false), k.get("mono", false))
