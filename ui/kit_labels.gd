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
	rects = tags.place(free, bounds, lens.map(func(l): return l * k), dt, far * 1.4, solid)
	for it in fixed: rects[it.key] = it.o.at
	if big: # no room at all: the name of a plane that another desk talks to is left out, a touch on the plane shows it
		for it in items:
			if it.o.get("far", false) and rects.has(it.key) and items.any(func(q): return q.key != it.key and rects.has(q.key) and rects[q.key].grow(-2.0).intersects(rects[it.key].grow(-2.0))): rects.erase(it.key)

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
