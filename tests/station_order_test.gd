extends RefCounted
## The screens around a chair: voice panel, map, radio. A and D go from left to right without leaving one out, no glass lies over another or over its neighbour's metal strip, also not
## over one of the desk beside it, and every screen stands on the desk it belongs to. Only the places, no tower.
const L := preload("res://tower/layout.gd")
const P := preload("res://tower/station_places.gd")
const Player := preload("res://tower/player.gd")
const OLD := ["strips", "asde", "gates", "order", "departures", "command", "bar", "delivery"]      ## the separate screens there were before
var fails: Array = []
func check(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	var boxes := {}; check(P.DESKS.size() == 4, "%d desks" % P.DESKS.size()); for id: String in L.PANELS: check(not id.get_slice("_", 0) in OLD, "the old screen %s still stands somewhere" % id)
	for st: String in P.SCREENS:
		var desk: Transform3D = P.at(P.DESKS[st]); var ids: Array = ["voice", "map", "radio"].map(func(k): return P.SCREENS[st][k]); var last := -INF; var row: Array = []
		for r: Array in Player.NEIGHBOURS: if r.has(ids[0]): row = r
		for i in ids.size():
			var id: String = ids[i]; check(L.PANELS.has(id) and PanelRegistry.P.has(id), "%s: no %s" % [st, id]); check(str(PanelRegistry.P[id].ctx.get("position", "")) == st, "%s belongs to %s" % [id, PanelRegistry.P[id].ctx])
			var at := desk.affine_inverse() * P.at(L.PANELS[id]); var turn := rad_to_deg(atan2(at.origin.x, -at.origin.z)); check(turn > last + 5.0, "%s: %s stands at %.0f degrees, the one before at %.0f" % [st, id, turn, last]); last = turn
			if i > 0: check(row.find(id) == row.find(ids[i - 1]) + 1, "%s: D does not go from %s to %s" % [st, ids[i - 1], id])
			var d: Dictionary = PanelRegistry.P[id]; check(absf(float(d.res.x) / d.res.y - d.size.x / d.size.y) < 0.01, "%s: %s is drawn %s for a glass of %s" % [st, id, d.res, d.size]); var t := P.at(L.PANELS[id])
			boxes[id] = [t, d.size]; var s: Dictionary = d.get("strip", {})
			boxes[id + " (metal)"] = [t * Transform3D(Basis(), Vector3(float(s.get("x", 0.0)), -d.size.y * 0.5 - 0.013 - ControlStrip.H * 0.5, 0)), Vector2(float(s.get("width", d.size.x + 0.014)), ControlStrip.H)]
	var names: Array = boxes.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Array = boxes[names[i]]; var b: Array = boxes[names[j]]
			if _over(a, b) and _over(b, a): fails.append("%s and %s lie over each other" % [names[i], names[j]])
	return fails

## Do the corners or the middles of the edges of b reach into a?
func _over(a: Array, b: Array) -> bool:
	var inv: Transform3D = (a[0] as Transform3D).affine_inverse(); var q := []
	for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: q.append(inv * ((b[0] as Transform3D) * Vector3(k.x * b[1].x * 0.5, k.y * b[1].y * 0.5, 0)))
	var lo := Vector3.INF; var hi := -Vector3.INF
	for p: Vector3 in q: lo = lo.min(p); hi = hi.max(p)
	return lo.x < a[1].x * 0.5 - 0.002 and hi.x > -a[1].x * 0.5 + 0.002 and lo.y < a[1].y * 0.5 - 0.002 and hi.y > -a[1].y * 0.5 + 0.002 and lo.z < 0.004 and hi.z > -0.004
