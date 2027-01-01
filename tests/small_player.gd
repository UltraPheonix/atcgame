class_name SmallPlayer
extends RefCounted
## Somebody who works the small tower the plain way: the longest wait first, one on the runway at a time.
var x: SmallField
var wait := 0.0
var told := {}
var faults := []
var careful := true                      ## lifts the red phone and the signal lamp when somebody needs them
var _shone := {}
func _init(field: SmallField) -> void: x = field
func step(d := 0.1) -> void:
	x.step(d); wait -= d
	if careful:
		if x.planes.any(func(a: SmallPlane) -> bool: return a.trouble in ["engine!", "ill!"] and x.rescue["for"] != a.cs): x.call_rescue()
		for a in x.planes: if a.deaf and not a.cleared and a.phase in [&"base", &"downwind"] and x.holder in ["", a.cs]: x.light(a.cs, "green")
	var q := x.waiting()
	q.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _first(a) > _first(b));  if q.is_empty() or wait > 0.0: return
	for w: Dictionary in q:
		if w.kind == "silent": continue
		var o := x.orders(w.id); if o.is_empty(): _bad("%s (%s) wants something and there is no answer" % [w.id, w.what]); continue
		var p := x.find(w.id)
		if p != null and p.phase in [&"downwind", &"base", &"final", &"holding"] and x.holder != "" and x.holder != p.cs: continue
		if p != null and x.birds_there() and x.birds.seen and p.phase in [&"downwind", &"base", &"final", &"holding", &"lineup"]: continue
		if p != null and p.phase == &"holding" and x.planes.any(func(n: SmallPlane) -> bool: return n.phase in [&"base", &"final"]): continue
		if w.id == SmallField.CARS and x.planes.any(func(n: SmallPlane) -> bool: return n.phase in [&"downwind", &"base", &"final", &"lineup", &"takeoff"]): continue
		if p != null and p.phase == &"holding" and p.ifr and p.released < x.t:
			if p.has_meta("asked"): continue
			var l := o.filter(func(y: Dictionary) -> bool: return y.id == "RELEASE"); p.set_meta("asked", 1); x.give(p.cs, l[0]); wait = 8.0; return
		for y: Dictionary in o:
			var s := SmallField.sentence(y); told[y.id] = s
			if not (s.ends_with(".") or s.ends_with("?")) or s.contains("  ") or s.contains(", ,") or s.contains(",."): _bad("badly built: " + s)
		if o[0].id == "NOW" and careful:
			for part: Variant in o[0].parts: if part is Dictionary and part.k == "rwy": part.v = x._near_end(p)
		x.give(w.id, o[0]); wait = 4.0; return
func _first(w: Dictionary) -> int: var p := x.find(w.id); return 1 if p != null and p.trouble in ["engine!", "ill!"] else 0
func _bad(s: String) -> void: if not s in faults: faults.append(s)
