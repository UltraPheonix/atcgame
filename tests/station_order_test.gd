extends RefCounted
## The screens around a chair: A and D go from left to right without leaving one out, W goes up to the part of the bar that stands above, no glass lies over another or over
## its neighbour's metal strip, and every screen stands on the desk it belongs to. Only the places, no tower.
const L := preload("res://tower/layout.gd")
const P := preload("res://tower/station_places.gd")
const Player := preload("res://tower/player.gd")
const DESK := {"DEL": ["voice_del", "strips_del", "delivery", "departures_del", "command_del"], "GND": ["voice_gnd", "strips_gnd", "asde_gnd", "gates_gnd", "command_gnd"],
	"TWR": ["voice_twr", "strips_twr", "asde_twr", "radar_twr", "command_twr"], "APP": ["voice_app", "strips_app", "radar_app", "order_app", "command_app"]}
var fails: Array = []
func check(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	for st: String in DESK:
		var desk: Transform3D = P.at(P.DESKS[st]); var ids: Array = DESK[st]; var bars := ["bar_%s_l" % st.to_lower(), "bar_%s" % st.to_lower(), "bar_%s_r" % st.to_lower()]; var last := -INF; var row: Array = []
		for r: Array in Player.NEIGHBOURS: if r.has(ids[0]): row = r
		for i in ids.size():
			var id: String = ids[i]; check(L.PANELS.has(id) and PanelRegistry.P.has(id), "%s: no %s" % [st, id])
			var at := desk.affine_inverse() * P.at(L.PANELS[id]); var turn := rad_to_deg(atan2(at.origin.x, -at.origin.z)); check(turn > last + 5.0, "%s: %s stands at %.0f degrees, the one before at %.0f" % [st, id, turn, last]); last = turn
			if i > 0: check(row.find(id) == row.find(ids[i - 1]) + 1, "%s: D does not go from %s to %s" % [st, ids[i - 1], id])
			var bar := Player.above(id); check(bar in bars, "%s: W on %s goes to \"%s\"" % [st, id, bar])
			if bar in bars: var b := desk.affine_inverse() * P.at(L.PANELS[bar]); check(b.origin.y > at.origin.y + 0.15 and b.basis.x.angle_to(at.basis.x) < 0.02, "%s: %s does not stand above %s" % [st, bar, id])
		var all := ids + bars; var boxes := {}
		for id: String in all:
			var d: Dictionary = PanelRegistry.P[id]; check(absf(float(d.res.x) / d.res.y - d.size.x / d.size.y) < 0.01, "%s: %s is drawn %s for a glass of %s" % [st, id, d.res, d.size]); var t := P.at(L.PANELS[id])
			boxes[id] = [t, d.size]; var s: Dictionary = d.get("strip", {})
			if not id.begins_with("bar"): boxes[id + " (metal)"] = [t * Transform3D(Basis(), Vector3(float(s.get("x", 0.0)), -d.size.y * 0.5 - 0.013 - ControlStrip.H * 0.5, 0)), Vector2(float(s.get("width", d.size.x + 0.014)), ControlStrip.H)]
		var names: Array = boxes.keys()
		for i in names.size():
			for j in range(i + 1, names.size()):
				var a: Array = boxes[names[i]]; var b: Array = boxes[names[j]]
				if _over(a, b) and _over(b, a): fails.append("%s: %s and %s lie over each other" % [st, names[i], names[j]])
	return fails

## Do the corners or the middles of the edges of b reach into a?
func _over(a: Array, b: Array) -> bool:
	var inv: Transform3D = (a[0] as Transform3D).affine_inverse(); var q := []
	for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: q.append(inv * ((b[0] as Transform3D) * Vector3(k.x * b[1].x * 0.5, k.y * b[1].y * 0.5, 0)))
	var lo := Vector3.INF; var hi := -Vector3.INF
	for p: Vector3 in q: lo = lo.min(p); hi = hi.max(p)
	return lo.x < a[1].x * 0.5 - 0.002 and hi.x > -a[1].x * 0.5 + 0.002 and lo.y < a[1].y * 0.5 - 0.002 and hi.y > -a[1].y * 0.5 + 0.002 and lo.z < 0.004 and hi.z > -0.004
