class_name KitLabels
extends RefCounted
## Labels beside moving things on a map: callsign and short lines without a box, a thin leader line, and never two on top of each other.
## The places are found by panels/radar_tags.gd: a label stays where it is as long as that is good, and glides when it must move.
##
##   var labels := KitLabels.new()
##   labels.begin()
##   labels.add(ac.id, pixel, ac.callsign, "B748 74 kt", UiKit.ac_color(ac), {"on": ac == Game.selected, "r": 14.0})
##   labels.solve(Rect2(0, 50, 1180, 700), delta, [[Rect2(...), 90.0]])     things to keep free: 3 a pity .. 90 never
##   labels.draw(self)                                                       lines first, then the words
## o: on (chosen), r (radius of the sign, the line starts there), prio, to (end of its track line), pref (0 above right, 1 below right, 2 above left, 3 below left), col2 (another colour for the first line), dim,
## at (a Rect2: this label has its place already, the others leave it free)

const Tags := preload("res://panels/radar_tags.gd")
var k := 1.0
var items := []
var rects := {}                      ## key -> Rect2, after solve()
var tags := Tags.new()
var big := false                     ## the map glass of a desk: larger, and with o.far only a small grey name
var ground := 0.0                    ## how dark the ground behind the words is, 0 = none (over a map with many lines)

func _init(scale_k := 1.0) -> void: k = scale_k
func begin() -> void: items = []

func add(key: Variant, p: Vector2, call_: String, line := "", side: Variant = "", o := {}) -> void:
	var it := {"key": key, "p": p, "size": UiKit.tag_size(call_, line, k) if not big else UiKit.Style.tag_big_size(call_, line, o.get("far", false)), "prio": float(o.get("prio", 3.0 if o.get("on", false) else 1.0)), "pref": int(o.get("pref", 0)), "call": call_, "text": line, "side": side, "o": o}
	if o.has("to"): it["line"] = o.to
	items.append(it)

func solve(bounds: Rect2, dt := 1.0, solid := [], lens := [20.0, 38.0, 64.0, 100.0, 145.0]) -> void:
	var alive := {}; for it in items: alive[it.key] = true
	var fixed := items.filter(func(it): return it.o.has("at")); var free := items if fixed.is_empty() else items.filter(func(it): return not it.o.has("at")); for it in fixed: solid = solid + [[it.o.at, 90.0]]
	tags.forget(alive); var far := 8.0
	for it in items: far = maxf(far, float(it.o.get("r", 12.0)))
	tags.glide = not big      # half way to its new place a name would lie on others; what keeps it from hopping about is _rest
	rects = tags.place(free, bounds, lens.map(func(l): return l * k), dt, far * 1.4, solid)
	for it in fixed: rects[it.key] = it.o.at
	if big: _rest(items, solid, bounds, dt)
	if big: # no room at all: the name of a plane that another desk talks to is left out, a touch on the plane shows it
		for it in items:
			if it.o.get("far", false) and rects.has(it.key) and items.any(func(q): return q.key != it.key and rects.has(q.key) and rects[q.key].grow(-2.0).intersects(rects[it.key].grow(-2.0))): rects.erase(it.key)

## A name that slides along with a fast plane cannot be read, and the picture of the room, which is put together from several frames, shows it twice. So a name stands still on whole pixels while its plane
## moves on, and catches up in one step after about two seconds, or when it would lie on something. The line from the plane shows whose name it is.
var view: Variant = null             ## what part of the map is shown: when that changes the names go along at once
var _held := {}                      ## key -> [Rect2, where its plane is, pixels per second]
var _view: Variant = null
func _rest(l: Array, solid: Array, bounds: Rect2, dt: float) -> void:
	if view != _view or dt <= 0.0: _view = view; _held.clear()
	for id in _held.keys(): if not rects.has(id): _held.erase(id)
	var new := {}      # the places as they were found, all of them free of each other
	for it in l:
		if not rects.has(it.key): continue
		var r := Rect2((rects[it.key] as Rect2).position.round(), rects[it.key].size); rects[it.key] = r; new[it.key] = r
		if not _held.has(it.key): _held[it.key] = [r, it.p, 0.0]; continue
		var q: Array = _held[it.key]; q[2] = lerpf(q[2], it.p.distance_to(q[1]) / dt, minf(dt * 2.0, 1.0)); q[1] = it.p; var h := Rect2(q[0].position, r.size); var way := h.position.distance_to(r.position); var slack := clampf(q[2] * 2.2, 5.0, 70.0)
		if way > slack and way < slack * 2.0 and not it.o.has("at"): # half a step ahead of a plane that rolls, so that the name rests longer
			var on := Rect2((r.position + (r.position - h.position) * 0.5).round(), r.size); h = on if bounds.encloses(on) else r
		elif way > slack: h = r
		if h != r and not _free(it, h, l, solid) and (way > slack or _free(it, r, l, solid)): h = r      # both lie on something: then it stays
		q[0] = h; rects[it.key] = h
	var ids := new.keys()      # one that rests may lie where the next one has to go: then both take their new places
	for i in ids.size():
		for j in i:
			if (rects[ids[i]] as Rect2).grow(-2.0).intersects((rects[ids[j]] as Rect2).grow(-2.0)) and not (new[ids[i]] as Rect2).grow(-2.0).intersects((new[ids[j]] as Rect2).grow(-2.0)):
				for id: Variant in [ids[i], ids[j]]: rects[id] = new[id]; _held[id][0] = new[id]
func _free(it: Dictionary, h: Rect2, l: Array, solid: Array) -> bool:
	if h.grow(float(it.o.get("r", 12.0)) * 0.8).has_point(it.p): return false
	for q in l: if q.key != it.key and (h.has_point(q.p) or rects.has(q.key) and h.intersects(rects[q.key])): return false
	return not solid.any(func(q): return q[1] >= Tags.NEVER and h.intersects(q[0]))

func draw(ci: CanvasItem) -> void:
	for it in items: # all lines before the first word
		if not rects.has(it.key): continue
		var q := Tags.attach(it.p, (rects[it.key] as Rect2).grow_individual(1.0, -4.0 * k, 1.0, -6.0 * k)); var d: Vector2 = q - it.p; var r0: float = float(it.o.get("r", 12.0)) * 0.9
		if d.length() > r0 + 2.0: UiKit.Style.leader(ci, it.p + d.normalized() * r0, q, it.side, it.o.get("on", false), k, 1.0 - float(it.o.get("dim", 0.0)))
	for it in items:
		if rects.has(it.key) and ground > 0.0: ci.draw_rect((rects[it.key] as Rect2).grow_individual(1.0, -2.0, 1.0, -1.0), Color(UiKit.BG, ground))
		if rects.has(it.key) and big: UiKit.Style.tag_big(ci, rects[it.key], it.call, it.text, it.o.get("col2", UiKit.DIM if it.o.get("far", false) else UiKit.side_col(it.side)), it.o.get("far", false), it.o.get("on", false))
		elif rects.has(it.key): UiKit.tag(ci, rects[it.key], it.call, it.text, it.side, it.o.get("on", false), k, 1.0 - float(it.o.get("dim", 0.0)), it.o.get("col2", Color.TRANSPARENT))

## The label under a point, or null.
func at(p: Vector2) -> Variant:
	for it in items: if rects.has(it.key) and (rects[it.key] as Rect2).has_point(p): return it.key
	return null
