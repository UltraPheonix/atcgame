class_name HwKit
extends RefCounted
## Shapes, materials and printing for switches and lamps. Useful for whoever builds a panel round them:
##
##   HwKit.sign("Essential board")                 an engraved plate with screws, in the same style as the switches (opts: cap, color, width, screws, lines "|")
##   HwKit.note("check fuel!")                     a strip of tape with something written on it by hand
##   HwKit.width("Main breaker", 0.007)            how long a text will be
##   HwKit.light(sky, room, lamp)                  room light for places outside the big tower; inside it the switches follow tower/tower_materials.gd by themselves
##   HwKit.merge_prints(panel)                     draws the lettering of a finished panel in one go (call it once, after everything is in place)

const COLORS := {"red": Color(0.62, 0.035, 0.03), "green": Color(0.03, 0.40, 0.13), "amber": Color(0.90, 0.43, 0.02), "blue": Color(0.04, 0.19, 0.55), "white": Color(0.88, 0.875, 0.84), "yellow": Color(0.90, 0.62, 0.03), "black": Color(0.055, 0.056, 0.06), "grey": Color(0.42, 0.43, 0.44), "cream": Color(0.80, 0.77, 0.66), "alu": Color(0.60, 0.61, 0.62)}
## what lamps shine with (they may be brighter than white)
const GLOW := {"red": Color(1.0, 0.025, 0.014), "green": Color(0.03, 1.0, 0.17), "amber": Color(1.0, 0.36, 0.01), "blue": Color(0.04, 0.27, 1.0), "white": Color(1.0, 0.88, 0.70), "yellow": Color(1.0, 0.64, 0.03)}
## colour (as on a screen), roughness, metallic, grain, wear (+ bare metal, - polished), bump (- brushed). Order = MATS in tools/make_switchgear.py
const MATS := [
	[Color(0.74, 0.745, 0.73), 0.50, 0.0, 0.10, -0.5, 0.45], [Color(0.215, 0.225, 0.235), 0.52, 0.0, 0.20, 0.55, 0.60], [Color(0.085, 0.087, 0.092), 0.40, 0.0, 0.22, -0.9, 0.55], [Color(0.10, 0.10, 0.10), 0.80, 0.0, 0.20, -0.2, 0.70],
	[Color(0.78, 0.785, 0.79), 0.17, 1.0, 0.03, -0.4, -0.10], [Color(0.60, 0.605, 0.61), 0.36, 1.0, 0.08, -0.6, -0.55], [Color(0.86, 0.70, 0.40), 0.28, 1.0, 0.10, -0.6, -0.35], [Color(0.84, 0.82, 0.75), 0.45, 0.0, 0.08, -0.4, 0.30],
	[Color(0.5, 0.5, 0.5), 0.36, 0.0, 0.10, -0.6, 0.45], [Color(0.5, 0.5, 0.5), 0.14, 0.0, 0.02, -0.1, 0.10], [Color(0.63, 0.04, 0.035), 0.34, 0.0, 0.08, -0.45, 0.35], [Color(0.90, 0.64, 0.04), 0.40, 0.0, 0.08, -0.5, 0.30],
	[Color(1.0, 0.36, 0.03), 0.50, 0.0, 0.05, 0.0, 0.20], [Color(0.018, 0.018, 0.020), 0.75, 0.0, 0.10, 0.0, 0.30], [Color(0.90, 0.885, 0.83), 0.55, 0.0, 0.03, 0.0, 0.10], [Color(0.70, 0.71, 0.72), 0.34, 1.0, 0.06, -0.5, -0.45],
	[Color(0.06, 0.055, 0.055), 0.42, 0.0, 0.0, 0.0, 0.0], [Color(0.02, 0.02, 0.022), 0.12, 0.0, 0.0, 0.0, 0.05], [Color(0.075, 0.115, 0.20), 0.36, 0.0, 0.14, -0.9, 0.45], [Color(0.92, 0.915, 0.89), 0.42, 0.0, 0.04, -0.2, 0.20],
	[Color(0.70, 0.69, 0.64), 0.32, 0.0, 0.02, 0.0, 0.12], [Color(0.10, 0.10, 0.10), 0.40, 0.0, 0.0, 0.0, 0.0], [Color(0.74, 0.745, 0.75), 0.24, 1.0, 0.05, -0.3, -0.25], [Color(0.065, 0.066, 0.07), 0.62, 0.0, 0.20, -0.5, 0.60],
	# plates: 24 engraved black, 25 charcoal, 26 painted grey, 27 white, 28 red, 29 yellow, 30 cream
	[Color(0.062, 0.063, 0.068), 0.36, 0.0, 0.05, -1.0, 0.07], [Color(0.17, 0.178, 0.188), 0.40, 0.0, 0.05, -1.0, 0.08], [Color(0.63, 0.645, 0.64), 0.42, 0.0, 0.05, 0.45, 0.16], [Color(0.86, 0.855, 0.83), 0.38, 0.0, 0.03, -0.6, 0.07],
	[Color(0.56, 0.035, 0.03), 0.36, 0.0, 0.05, -0.8, 0.07], [Color(0.88, 0.61, 0.03), 0.38, 0.0, 0.05, -0.8, 0.07], [Color(0.78, 0.745, 0.63), 0.40, 0.0, 0.05, -0.6, 0.07], [Color(0.5, 0.5, 0.5), 0.5, 0.0, 0.05, 0.0, 0.1]]
const FAR := 45.0                  ## nobody sees a switch from further away

static var _body: ShaderMaterial
static var _print: ShaderMaterial
static var _digits: ShaderMaterial
static var _models := {}           ## name -> [surface arrays, coarser levels]
static var _cache := {}
static var _boxes := {}

## "1 minute", "3 minutes"
static func many(n: int, word: String) -> String: return "%d %s%s" % [n, word, "" if n == 1 else "s"]

static func ink(c: Variant, other := Color.WHITE) -> Color:
	return c if c is Color else COLORS.get(str(c), other)
## The light of a lamp of this colour, linear, strongest part = 1
static func glow(c: Variant, other := Color.WHITE) -> Vector3:
	if not c is Color and GLOW.has(str(c)): var g: Color = GLOW[str(c)]; return Vector3(g.r, g.g, g.b)
	var l: Color = (c if c is Color else other).srgb_to_linear(); return Vector3(l.r, l.g, l.b) / maxf(maxf(l.r, l.g), maxf(l.b, 0.02))
static func lin(c: Color, a := 1.0) -> Vector4:
	var l := c.srgb_to_linear(); return Vector4(l.r, l.g, l.b, a)

# ================================================================== materials
static func body() -> ShaderMaterial:
	if _body == null:
		_body = ShaderMaterial.new(); _body.shader = load("res://systems/hardware/hw.gdshader"); var a := []; var b := []
		for m in MATS: a.append(lin(m[0], m[1])); b.append(Vector4(m[2], m[3], m[4], m[5]))
		_body.set_shader_parameter("base", a); _body.set_shader_parameter("prop", b); _body.set_shader_parameter("detail", load("res://assets/switchgear/detail.png")); _body.set_shader_parameter("normals", load("res://assets/switchgear/normals.png"))
	return _body

static func printing() -> ShaderMaterial:
	if _print == null: _print = ShaderMaterial.new(); _print.shader = load("res://systems/hardware/hw_print.gdshader"); _print.set_shader_parameter("letters", load("res://assets/switchgear/letters.png"))
	return _print

static func digits() -> ShaderMaterial:
	if _digits == null: _digits = ShaderMaterial.new(); _digits.shader = load("res://systems/hardware/hw_digits.gdshader")
	return _digits

static func light(sky: Vector3, room := Vector3.ZERO, lamp := Vector3.ZERO) -> void:
	for m in [body(), printing(), digits()]: m.set_shader_parameter("sky_l", sky); m.set_shader_parameter("room_l", room); m.set_shader_parameter("room_l2", room); m.set_shader_parameter("lamp_l", lamp)

## Lets the big tower drive our materials like its own (daylight, room lights, desk lamps, lightning). Asked now and then by HwHub.
static func join_tower() -> void:
	var t: Object = Game.tower
	if not is_instance_valid(t) or not ("mats" in t) or t.mats == null or not ("inner" in t.mats) or t.mats.inner.has("hw_body"): return
	t.mats.inner["hw_body"] = body(); t.mats.inner["hw_print"] = printing(); t.mats.inner["hw_digits"] = digits()

## How much of each kind of light reaches a place in the tower, when nobody said so.
static func level_at(n: Node3D) -> Vector3:
	var t: Object = Game.tower
	if is_instance_valid(t) and t.has_method("light_at") and n.is_inside_tree(): var l: Vector3 = t.light_at((t as Node3D).to_local(n.global_position)); return Vector3(maxf(l.x, 0.05), maxf(l.y, 0.30), maxf(l.z, 0.05))
	return Vector3(0.45, 0.45, 0.2)

# ================================================================== shapes
static func model(n: String) -> Array:
	if _models.is_empty(): _models = load("res://assets/switchgear/shapes.res").get_meta("shapes"); _models["-"] = [[], {}]      # [surface arrays, {metres: indices of a coarser level}], tools/bake_switches.gd
	return _models.get(n, [[], {}])

## bits: [[model, where: Transform3D, stretch: Vector2 (m added to width and height), plate material or -1], ...] -> one mesh. The same list gives the same mesh, so equal switches are drawn together.
static func mesh(bits: Array) -> ArrayMesh:
	var key := var_to_str(bits)
	if _cache.has(key): return _cache[key]
	var V := PackedVector3Array(); var N := PackedVector3Array(); var T := PackedFloat32Array(); var C := PackedColorArray(); var U := PackedVector2Array(); var W := PackedVector2Array(); var I := PackedInt32Array()
	var put := []
	for q in bits:
		var a: Array = model(q[0])[0]
		if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null: continue
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate(); var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL].duplicate(); var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT].duplicate(); var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV].duplicate(); var w: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2].duplicate()
		var x: Transform3D = q[1]; var s: Vector2 = q[2] * 0.5; var from := V.size()
		if s != Vector2.ZERO:                                    # like a picture frame: corners stay as they are, only the straight pieces grow
			for i in v.size(): v[i] += Vector3(signf(v[i].x) * s.x, signf(v[i].y) * s.y, 0); if absf(n[i].z) > 0.5: u[i] = Vector2(v[i].x, -v[i].y) * 20.0
		if x != Transform3D.IDENTITY:
			var b := x.basis.orthonormalized(); v = x * v
			if not b.is_equal_approx(Basis()):      # most are only moved
				n = Transform3D(b, Vector3.ZERO) * n
				for i in v.size(): var tg := b * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2]); t[i * 4] = tg.x; t[i * 4 + 1] = tg.y; t[i * 4 + 2] = tg.z
		if q[3] >= 0:
			for i in w.size(): if int(w[i].x * 32.0) == 8: w[i].x = (q[3] + 0.5) / 32.0
		V.append_array(v); N.append_array(n); T.append_array(t); C.append_array(a[Mesh.ARRAY_COLOR]); U.append_array(u); W.append_array(w)
		for i in a[Mesh.ARRAY_INDEX]: I.append(from + i)
		put.append([q[0], from])
	var m := ArrayMesh.new()
	if V.size() > 0:
		var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = V; arr[Mesh.ARRAY_NORMAL] = N; arr[Mesh.ARRAY_TANGENT] = T; arr[Mesh.ARRAY_COLOR] = C; arr[Mesh.ARRAY_TEX_UV] = U; arr[Mesh.ARRAY_TEX_UV2] = W; arr[Mesh.ARRAY_INDEX] = I
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], _levels(put, I.size())); m.surface_set_material(0, body())
	_cache[key] = m; return m

## The coarser levels of several models that became one mesh: each has the coarsest one it owns that is not further off than that.
static func _levels(put: Array, last: int) -> Dictionary:
	var steps := {}; var out := {}; for q in put: steps.merge(model(q[0])[1])
	var l := steps.keys(); l.sort()
	for off: float in l:
		var ix := PackedInt32Array()
		for q in put:
			var m := model(q[0]); var best: PackedInt32Array = m[0][Mesh.ARRAY_INDEX]; var from: int = q[1]
			for k: float in m[1]: if k <= off: best = m[1][k]
			for i in best: ix.append(from + i)
		if ix.size() < last * 0.8: out[off] = ix; last = ix.size()
	return out

const PLATES := {"black": 24, "charcoal": 25, "grey": 26, "light": 26, "white": 27, "alu": 15, "red": 28, "yellow": 29, "cream": 30, "steel": 5}
## A plate of w x h metres, 2.2 mm thick, with 0, 2 (at the sides) or 4 screws; to be put into mesh().
static func plate(w: float, h: float, at := Vector2.ZERO, color := "black", screws := 4) -> Array:
	var x := Transform3D(Basis(), Vector3(at.x, at.y, 0)); var s := Vector2(w - 0.060, h - 0.060); var out := [["plate", x, s, PLATES.get(color, 2)]]
	if screws == 4: out.append(["plate_screws4", x, s, -1])
	elif screws == 2: out.append(["plate_screws2", x, Vector2(s.x, 0), -1])
	return out

static func ink_on(color: String) -> Color:
	return Color(0.90, 0.89, 0.85) if color in ["black", "charcoal", "red"] else Color(0.055, 0.055, 0.06)

static func show_mesh(m: Mesh, mat: Material = null, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat; mi.visibility_range_end = FAR; mi.layers = 2; mi.extra_cull_margin = 0.05
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; return mi

## A new shape for a switch or a lamp; it throws a shadow if it is big enough for one. What stands out less than LOW from its panel only does so while a lamp is lit that can show it (near_lamp): the
## shadow map of the sun cannot, not even with the sun full on the panel (9:30 and 17:30), and it cost four draw calls for each knob.
const LOW := 0.05
static var _near := false

static func wear(mi: MeshInstance3D, m: Mesh) -> void:
	var s := m.get_aabb().size; var flat := TowerShade.flat(s); mi.mesh = m
	if s.z < LOW and not flat: mi.add_to_group("low_switch")
	elif mi.is_in_group("low_switch"): mi.remove_from_group("low_switch")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not flat and (_near or s.z >= LOW) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The torch, a battery light or the lamp over the desk is lit, or none of them.
static func near_lamp(tree: SceneTree, on: bool) -> void:
	if on != _near: _near = on; tree.set_group("low_switch", "cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

## A room that was out of the world comes back into it: near_lamp() did not reach its knobs there.
static func came_back(room: Node) -> void:
	for mi in room.find_children("*", "MeshInstance3D", true, false): if mi.is_in_group("low_switch"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ================================================================== printing
static func width(s: String, cap: float, hand := false) -> float:
	var f: Dictionary = HwFont.HAND if hand else HwFont.PRINT; var em := cap / (HwFont.HAND_CAP if hand else HwFont.CAP); var w := 0.0
	for ch in (s.to_upper() if hand else s): w += (f[ch][0] if f.has(ch) else HwFont.SPACE) * em
	return w

## Breaks a text into lines no wider than w (at spaces, evenly).
static func broken(s: String, cap: float, w: float, most := 3) -> PackedStringArray:
	if s.contains("|"): return s.split("|")
	if width(s, cap) <= w or not s.contains(" "): return PackedStringArray([s])
	var words := s.split(" ")
	for n in range(2, most + 1):
		var goal := width(s, cap) / n; var best := PackedStringArray()
		for slack in [1.0, 1.12, 1.25, 1.4, 1.6]:
			var out := PackedStringArray(); var line := ""
			for q in words:
				if line != "" and width(line + " " + q, cap) > goal * slack: out.append(line); line = q
				else: line = q if line == "" else line + " " + q
			out.append(line)
			if out.size() <= n: best = out; break
		var ok := not best.is_empty()
		for l in best: if width(l, cap) > w: ok = false
		if ok or n == most: return best if not best.is_empty() else PackedStringArray([s])
	return PackedStringArray([s])

## Collects letters, lines, shadows and glass for one thing; commit() makes a single mesh of it.
class Print:
	var V := PackedVector3Array(); var N := PackedVector3Array(); var C := PackedColorArray(); var U := PackedVector2Array(); var W := PackedVector2Array(); var I := PackedInt32Array()
	var z := 0.0023                  ## height above the panel at which it prints
	var part := 0                    ## which moving part it sticks to
	func quad(a: Vector2, b: Vector2, ua: Vector2, ub: Vector2, col: Color, mode: int, x := Transform2D.IDENTITY) -> void:
		var n := V.size(); var w := Vector2((mode + 0.5) / 8.0, (part + 0.5) / 4.0)
		for k in [[a.x, a.y, ua.x, ua.y], [b.x, a.y, ub.x, ua.y], [b.x, b.y, ub.x, ub.y], [a.x, b.y, ua.x, ub.y]]:
			var p := x * Vector2(k[0], k[1]); V.append(Vector3(p.x, p.y, z)); N.append(Vector3(0, 0, 1)); C.append(col); U.append(Vector2(k[2], k[3])); W.append(w)
		I.append_array(PackedInt32Array([n, n + 2, n + 1, n, n + 3, n + 2]))
	## align: 0 centre, -1 starts at `at`, 1 ends at `at`; `at` is the middle of the line (vertically: half a capital letter)
	func text(s: String, at: Vector2, cap: float, col: Color, align := 0.0, engraved := true, angle := 0.0, hand := false) -> void:
		var f: Dictionary = HwFont.HAND if hand else HwFont.PRINT; var em := cap / (HwFont.HAND_CAP if hand else HwFont.CAP); var x := -HwKit.width(s, cap, hand) * (0.5 + 0.5 * align); var xf := Transform2D(angle, at); var c := col.srgb_to_linear(); var i := 0
		for ch in (s.to_upper() if hand else s):
			i += 1
			if not f.has(ch): x += HwFont.SPACE * em; continue
			var g: Array = f[ch]; var y := -cap * 0.5 + (sin(i * 2.7 + s.length()) * cap * 0.05 if hand else 0.0)
			quad(Vector2(x + g[1] * em, y + g[2] * em), Vector2(x + g[3] * em, y + g[4] * em), Vector2(g[5], g[8]), Vector2(g[7], g[6]), c, 1 if engraved else 0, xf); x += g[0] * em
	func lines(l: PackedStringArray, top: float, x: float, cap: float, col: Color, align := 0.0, engraved := true, lead := 1.45) -> float:
		for s in l: text(s, Vector2(x, top - cap * 0.5), cap, col, align, engraved); top -= cap * lead
		return top + cap * (lead - 1.0)          # the foot of the last line
	func line(a: Vector2, b: Vector2, w: float, col: Color) -> void:
		var d := b - a; var h := Vector2(d.length() * 0.5, w * 0.5); var g := h + Vector2.ONE * 0.0002; quad(-g, g, -g / h, g / h, col.srgb_to_linear(), 3, Transform2D(d.angle(), (a + b) * 0.5))
	func disc(at: Vector2, r: float, col: Color) -> void:
		var g := Vector2.ONE * (r + 0.0002); quad(-g, g, -g / r, g / r, col.srgb_to_linear(), 4, Transform2D(0.0, at))
	func arc(at: Vector2, r: float, from: float, to: float, w: float, col: Color) -> void:      # angles in radians, counter-clockwise from +x
		var n := maxi(3, int(absf(to - from) * 16.0)); var h := w * 0.5; var g := h + 0.0002; var base := V.size(); var c := col.srgb_to_linear(); var kind := Vector2(3.5 / 8.0, (part + 0.5) / 4.0)
		for i in n + 1:
			var d := Vector2.from_angle(lerpf(from, to, float(i) / n))
			for q: float in [-1.0, 1.0]: var p := at + d * (r + q * g); V.append(Vector3(p.x, p.y, z)); N.append(Vector3(0, 0, 1)); C.append(c); U.append(Vector2(0.0, q * g / h)); W.append(kind)
			if i < n:
				var j := base + i * 2
				I.append_array(PackedInt32Array([j, j + 2, j + 1, j + 1, j + 2, j + 3]) if to > from else PackedInt32Array([j, j + 1, j + 2, j + 1, j + 3, j + 2]))
	## Soft shadow of something with half size h and corner radius r standing here
	func shadow(at: Vector2, h: Vector2, r: float, k := 0.55) -> void:
		var g := h + Vector2.ONE * 0.014; quad(-g, g, -g * 100.0, g * 100.0, Color(h.x * 10.0, h.y * 10.0, r * 10.0, k), 2, Transform2D(0.0, at))
	func glass(h: Vector2) -> void: quad(-h, h, Vector2(-1, -1), Vector2(1, 1), Color.WHITE, 5)
	func move(by: Vector3) -> void:
		for i in V.size(): V[i] += by
	func commit() -> ArrayMesh:
		var m := ArrayMesh.new()
		if V.is_empty(): return m
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = V; a[Mesh.ARRAY_NORMAL] = N; a[Mesh.ARRAY_COLOR] = C; a[Mesh.ARRAY_TEX_UV] = U; a[Mesh.ARRAY_TEX_UV2] = W; a[Mesh.ARRAY_INDEX] = I
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m

# ================================================================== plates without a switch
static func sign(s: String, o := {}) -> Node3D:
	var cap: float = o.get("cap", 0.008); var color: String = o.get("color", "black"); var l := broken(s, cap, float(o.get("wrap", 0.5))); var w := 0.0; var n := Node3D.new(); n.name = "Sign"
	for q in l: w = maxf(w, width(q, cap))
	var screws: int = o.get("screws", 2); w = maxf(w + cap * 1.6 + (0.020 if screws > 0 else 0.0), float(o.get("width", 0.0))); var h: float = cap * (l.size() * 1.45 - 0.45) + cap * 1.5
	h = ceilf(h * 500.0) / 500.0; w = ceilf(w * 500.0) / 500.0
	n.add_child(show_mesh(mesh(plate(w, h, Vector2.ZERO, color, screws)), body())); var p := Print.new(); p.lines(l, h * 0.5 - cap * 0.75, 0.0, cap, ink_on(color)); n.add_child(show_mesh(p.commit(), printing(), false)); n.set_meta("size", Vector2(w, h))
	n.ready.connect(func(): set_level(n, o.get("level", level_at(n))))
	return n

static func note(s: String, o := {}) -> Node3D:
	var cap: float = o.get("cap", 0.008); var w: float = width(s, cap, true) + cap * 1.6; var h: float = cap * 2.1; var n := Node3D.new(); n.name = "Note"; var p := Print.new(); p.z = 0.0004
	p.shadow(Vector2(0, -0.0006), Vector2(w, h) * 0.5, 0.0005, 0.35); p.z = 0.0006; p.line(Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), h, o.get("color", Color(0.90, 0.875, 0.78))); p.z = 0.0008; p.text(s, Vector2.ZERO, cap, o.get("ink", Color(0.05, 0.08, 0.22)), 0.0, false, 0.0, true)
	n.add_child(show_mesh(p.commit(), printing(), false)); n.rotation.z = o.get("tilt", sin(hash(s) % 100) * 0.035); n.ready.connect(func(): set_level(n, o.get("level", level_at(n)))); return n

static func set_level(n: Node, l: Vector3) -> void:
	for c in n.get_children(): if c is MeshInstance3D: c.set_instance_shader_parameter("level", l)

## All lettering under `panel` that does not move becomes one mesh. Changing a label afterwards has no effect.
static func merge_prints(panel: Node3D) -> MeshInstance3D:
	var st := SurfaceTool.new(); var n := 0; var l := Vector3.ZERO
	for mi: MeshInstance3D in panel.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override != printing() or mi.has_meta("moves") or mi.mesh == null or mi.mesh.get_surface_count() == 0: continue
		var at := mi.transform; var up := mi.get_parent()                                   # step by step, because boards are often built before they join the tree
		while up != panel and up is Node3D: at = (up as Node3D).transform * at; up = up.get_parent()
		st.append_from(mi.mesh, 0, at); n += 1; var q: Variant = mi.get_instance_shader_parameter("level"); l += q if q is Vector3 else Vector3(0.45, 0.45, 0.2); mi.visible = false
	if n == 0: return null
	var out := show_mesh(st.commit(), printing(), false); out.set_instance_shader_parameter("level", l / n); panel.add_child(out); return out
