class_name AfSigns
extends RefCounted
## Lit sign faces and lettering on buildings. Panels go to an AfKit (GLOW pattern), letters to one alpha-blended mesh using the glyph atlas.

const RED := Color(0.72, 0.05, 0.05); const YEL := Color(0.98, 0.76, 0.06); const BLK := Color(0.02, 0.02, 0.025); const WHT := Color(0.98, 0.98, 0.96)
var kit := AfKit.new()       ## panels, housings and legs
var mats: Array[ShaderMaterial] = []      ## of the signs beside the taxiways, whose lamps have a switch: airfield.gd gives them "power" and "fog_day"
var _split := 0                           ## so many corners of the lettering belong to them
var _v := PackedVector3Array(); var _n := PackedVector3Array(); var _c := PackedColorArray(); var _u := PackedVector2Array(); var _ix := PackedInt32Array()

## Letters centred on `at` (centre of the text block), readable from the side `face` points to. glow = night brightness 0..1.
func text(t: String, at: Vector3, face: Vector3, cap: float, col: Color, glow := 0.8, up := Vector3.UP) -> void:
	var r := up.cross(face).normalized()
	var x := -AfLines.text_width(t, cap) * 0.5
	var k := Color(col.r, col.g, col.b, glow)
	for ch in t:
		if ch == " ": x += cap * 0.4; continue
		var g: Dictionary = AfGlyphs.G[ch]; var b := _v.size()
		var o: Vector3 = at + r * (x + g.ox * cap) + up * (g.oy * cap - cap * 0.5) + face * 0.03
		var w: Vector3 = r * g.gw * cap; var h: Vector3 = up * g.gh * cap
		_v.append_array([o, o + w, o + w + h, o + h]); _n.append_array([face, face, face, face]); _c.append_array([k, k, k, k])
		_u.append_array([Vector2(g.u, g.v + g.h), Vector2(g.u + g.w, g.v + g.h), Vector2(g.u + g.w, g.v), Vector2(g.u, g.v)])
		_ix.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
		x += g.adv * cap

## Airfield guidance sign: panels = [[kind M|L|D|R, text], ...] left to right as read, standing at p, facing `face`.
func guidance(p: Vector3, face: Vector3, panels: Array, h := 1.25, both := false) -> void:
	var cap := h * 0.60; var total := 0.0; var ws := []
	for q in panels:
		var w := AfLines.text_width(q[1], cap) + h * 0.45; ws.append(w); total += w
	var r := Vector3.UP.cross(face).normalized(); var y0 := 0.32
	var t := Transform3D(Basis(r, Vector3.UP, face), p)
	kit.xf = t
	kit.box(Vector3(0, y0 - 0.05, -0.12), Vector3(total + 0.12, h + 0.12, 0.22), Color(0.14, 0.14, 0.14), AfKit.PAINT)
	var n := maxi(2, int(total / 1.6) + 1)
	for i in n: kit.box(Vector3(lerpf(-total * 0.5 + 0.25, total * 0.5 - 0.25, float(i) / (n - 1)), 0, -0.12), Vector3(0.08, y0, 0.08), Color(0.75, 0.42, 0.05))
	kit.box(Vector3(0, -0.03, -0.12), Vector3(total + 0.9, 0.05, 1.1), Color(0.5, 0.5, 0.48))
	if not both: # the back: grey sheet in a frame, stiffeners, the box with the lamps' feed
		kit.box(Vector3(0, y0 + 0.02, -0.235), Vector3(total - 0.06, h - 0.02, 0.02), Color(0.40, 0.41, 0.41), AfKit.PAINT); for i in n: kit.box(Vector3(lerpf(-total * 0.5 + 0.25, total * 0.5 - 0.25, float(i) / (n - 1)), y0, -0.26), Vector3(0.07, h, 0.05), Color(0.27, 0.28, 0.28), AfKit.PAINT)
		kit.box(Vector3(total * 0.5 - 0.55, y0 + 0.12, -0.29), Vector3(0.34, 0.26, 0.12), Color(0.55, 0.56, 0.55), AfKit.PAINT)
	for side in ([1.0, -1.0] if both else [1.0]):
		var x := -total * 0.5
		for i in panels.size():
			var kind: String = panels[i][0]; var bg: Color = {"M": RED, "L": BLK, "D": YEL, "R": BLK}[kind]; var fg: Color = {"M": WHT, "L": YEL, "D": BLK, "R": WHT}[kind]
			var z := 0.0 if side > 0.0 else -0.24
			var a := Vector3(x, y0 + h, z); var b := Vector3(x + ws[i], y0 + h, z)
			if side < 0.0: a.x = -a.x; b.x = -b.x
			var dn := Vector3(0, -h, 0)
			kit.quad(a, b, b + dn, a + dn, bg, AfKit.GLOW, 0.0, 0.42 if kind != "L" and kind != "R" else 0.2)
			text(panels[i][1], t * Vector3((x + ws[i] * 0.5) * side, y0 + h * 0.5, z), face * side, cap, fg, 0.75 if fg != BLK else 0.0)
			if kind == "L": # yellow border inside a location sign
				var m := 0.06
				for e in [[a + Vector3(m * side, -m, 0), b + Vector3(-m * side, -m, 0)], [a + Vector3(m * side, -h + m, 0), b + Vector3(-m * side, -h + m, 0)]]:
					var s := Vector3(0, 0.03, 0.005 * side); kit.quad(e[0] + s, e[1] + s, e[1] - Vector3(0, 0.03, -0.005 * side), e[0] - Vector3(0, 0.03, -0.005 * side), YEL, AfKit.GLOW, 0.0, 0.42)
			x += ws[i]
	kit.xf = Transform3D.IDENTITY

func build(parent: Node3D) -> void:
	if not kit.v.is_empty(): var pn := kit.node("SignPanels", false); pn.material_override = AfKit.material().duplicate(); mats.append(pn.material_override); parent.add_child(pn)
	if _v.is_empty(): return
	var mat := ShaderMaterial.new(); mat.shader = load("res://airfield/letters.gdshader"); mat.set_shader_parameter("glyphs", load("res://assets/airfield/glyphs.png")); mat.render_priority = -5
	var m := ArrayMesh.new()
	for part in [_ix.slice(0, _split), _ix.slice(_split)]:
		if part.is_empty(): continue
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = _v; a[Mesh.ARRAY_NORMAL] = _n; a[Mesh.ARRAY_COLOR] = _c; a[Mesh.ARRAY_TEX_UV] = _u; a[Mesh.ARRAY_INDEX] = part; m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var own := mat; if m.get_surface_count() == 1 and _split > 0: own = mat.duplicate(); own.render_priority = -5; mats.append(own)
		m.surface_set_material(m.get_surface_count() - 1, own)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.name = "Lettering"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(mi)

# ------------------------------------------------------------------ where the airfield signs stand
## Signs stand left of the taxiway (as the pilot sees it), clear of the shoulder.
func airfield(lay: AfLayout) -> void:
	var off := AfLayout.HW + 6.2
	for id in Airport.nodes:
		var nd: Dictionary = Airport.nodes[id]
		if nd.kind != "hold": continue
		var d := AfMarkings.to_runway(id); var r := AfLayout.right(d); var t := AfMarkings.hold_text(nd); var tw := ""
		for n in nd.names: if n != "": tw = n
		guidance(nd.p - r * (off + 2.0) - d * 0.6, -d, [["L", tw], ["M", t]])
		guidance(nd.p + r * (off + 2.0) - d * 0.6, -d, [["M", t], ["L", tw]])
		# leaving the runway: which taxiway this is, and which runway is behind (back of the hold line)
		guidance(nd.p + r * (off + 1.0) + d * 9.0, d, [["L", tw]], 1.05)
	# direction signs ahead of each junction on the long taxiways
	for n in ["A", "B", "C"]:
		var z: float = Airport.PARALLELS[n][0]; var here := []
		for id in Airport.nodes:
			var nd: Dictionary = Airport.nodes[id]
			if absf(nd.p.z - z) < 1.0 and nd.kind == "taxi": here.append(nd)
		here.sort_custom(func(a, b): return a.p.x < b.p.x)
		var last := {1.0: -1e9, -1.0: 1e9}
		for i in here.size():
			var nd: Dictionary = here[i]
			for dirx in [1.0, -1.0]:
				var x: float = nd.p.x - dirx * 47.0
				if x < Airport.PARALLELS[n][1] + 20.0 or x > Airport.PARALLELS[n][2] - 20.0: continue
				var left := []; var right := []
				for other in nd.names:
					if other == n: continue
					var l: Array = lay.lines[other]; var far: Vector3 = l[0] if absf(l[0].z - z) > absf(l[1].z - z) else l[1]
					for q in [l[0], l[1]]:
						if absf(q.z - z) < 5.0: continue
						var v: Vector3 = (q - nd.p).normalized(); var ang := Units.turn(90.0 * dirx, Units.hdg_of(v))
						if absf(ang) > 125.0: continue
						var ar: String = ("{" if ang > -60.0 else "<") if ang < 0.0 else ("}" if ang < 60.0 else ">")
						if ang < 0.0: left.append(["D", ar + other])
						else: right.append(["D", other + ar])
				if left.is_empty() and right.is_empty(): continue
				if lay.on_taxiway(Vector3(x, 0, z - dirx * off), -1.5): continue
				guidance(Vector3(x, 0, z - dirx * (off + 1.0)), Vector3(-dirx, 0, 0), left + [["L", n]] + right, 1.05)
	# runway distance remaining, both faces, every 1000 ft on the north sides
	for q in Airport.PAIRS:
		var p: Dictionary = Airport.PAIRS[q]; var len: float = p.x1 - p.x0
		for k in range(1, int(len / 304.8)):
			var x: float = p.x0 + (len - floorf(len / 304.8) * 304.8) * 0.5 + k * 304.8
			var e := int(round((p.x1 - x) / 304.8)); var w := int(round((x - p.x0) / 304.8)); var side: float = -1.0
			var at := Vector3(x, 0, p.z + side * 45.0)
			if lay.on_taxiway(at, -9.0): at.x += 34.0
			if lay.on_taxiway(at, -9.0): continue
			_distance(at, str(e), str(w))
	_split = _ix.size()

func _distance(p: Vector3, east: String, west: String) -> void:
	kit.box(p + Vector3(0, 0.35, 0), Vector3(0.25, 1.35, 1.25), Color(0.10, 0.10, 0.10), AfKit.PAINT)
	for s in [-0.45, 0.45]: kit.box(p + Vector3(0, 0, s), Vector3(0.08, 0.35, 0.08), Color(0.75, 0.42, 0.05))
	kit.box(p - Vector3(0, 0.03, 0), Vector3(1.0, 0.05, 1.9), Color(0.5, 0.5, 0.48))
	text(east, p + Vector3(-0.13, 1.02, 0), Vector3(-1, 0, 0), 0.95, WHT); text(west, p + Vector3(0.13, 1.02, 0), Vector3(1, 0, 0), 0.95, WHT)
