extends "res://panels/work_layout.gd"
## The map from edge to edge, everything else over it: the planes and the radio at the left, the answer beside the plane that is chosen, the sentence with its key across the foot.

const BAR := 76.0
const LIST := 440.0
const ORDER := 560.0
var _at := Rect2()               ## where the answer stands
var _for := -1                   ## and the plane it belongs to

func parts() -> Dictionary: return {"top": {}, "planes": {}, "order": {"shows": ["who", "said", "answer"]}, "say": {"shows": ["say"]}, "radio": {}, "modes": {}}
func map() -> Rect2: return Rect2(0, TOP, w.size.x, w.size.y - TOP - BAR)
func final() -> Rect2: var m := map(); return Rect2(m.size.x - 910.0, m.size.y - 226.0, 900.0, 216.0)
func lines() -> Array: return [Rect2(0, w.size.y - BAR, w.size.x, 2.0)]
func over() -> Array: return ["planes", "radio", "order"]
func tied() -> String: return "order"
func moves() -> bool: return true

func place() -> Dictionary:
	var m := map(); var out := {"top": Rect2(0, 0, w.size.x, TOP), "modes": Rect2(m.position + Vector2(10, 10), Vector2(190, 46)), "planes": Rect2(10, TOP + 70, LIST, 620), "radio": Rect2(10, m.end.y - 226.0, LIST, 216), "say": Rect2(0, m.end.y + 2.0, w.size.x, BAR - 2.0),
		"status": Rect2(m.position, Vector2(m.size.x, STATUS_H))}
	var a: Aircraft = w.chosen(); if a == null: _for = -1; return out
	var sz := Vector2(ORDER, minf(w.need("order"), m.size.y - 24.0)); var p: Vector2 = w.spot(a) + m.position; var far := p.distance_to(p.clamp(_at.position, _at.end))
	if a.id != _for or sz != _at.size or _at.grow(20.0).has_point(p) or far > 260.0: # it stays where it is as long as that is a good place: nothing slides away under the finger
		_for = a.id; _at = w.beside(p - m.position, sz, a, [out.planes, out.radio, out.modes].map(func(r: Rect2): return Rect2(r.position - m.position, r.size))); _at.position += m.position
	out.order = _at; return out
