class_name SmallPlayer
extends RefCounted
## Somebody who works the small tower the plain way: the longest wait first, one on the runway at a time.
var x: SmallField
var wait := 0.0
var told := {}
var faults := []
func _init(field: SmallField) -> void: x = field
func step(d := 0.1) -> void:
	x.step(d); wait -= d; var q := x.waiting(); if q.is_empty() or wait > 0.0: return
	for w: Dictionary in q:
		var o := x.orders(w.id); if o.is_empty(): _bad("%s (%s) wants something and there is no answer" % [w.id, w.what]); continue
		var p := x.find(w.id)
		if p != null and p.phase in [&"downwind", &"base", &"final", &"holding"] and x.holder != "" and x.holder != p.cs: continue
		if p != null and p.phase == &"holding" and x.planes.any(func(n: SmallPlane) -> bool: return n.phase in [&"base", &"final"]): continue
		if w.id == SmallField.CARS and x.planes.any(func(n: SmallPlane) -> bool: return n.phase in [&"downwind", &"base", &"final", &"lineup", &"takeoff"]): continue
		if p != null and p.phase == &"holding" and p.ifr and p.released < x.t:
			if p.has_meta("asked"): continue
			var l := o.filter(func(y: Dictionary) -> bool: return y.id == "RELEASE"); p.set_meta("asked", 1); x.give(p.cs, l[0]); wait = 8.0; return
		for y: Dictionary in o:
			var s := SmallField.sentence(y); told[y.id] = s
			if not (s.ends_with(".") or s.ends_with("?")) or s.contains("  ") or s.contains(", ,") or s.contains(",."): _bad("badly built: " + s)
		x.give(w.id, o[0]); wait = 4.0; return
func _bad(s: String) -> void: if not s in faults: faults.append(s)
