class_name WorldWeatherFx
extends Node3D
## Rain, snow, rain curtains, drifting fog and dawn mist, lightning bolts.

const TOWER := Vector3(0, 0, 95)
var world: Node3D
var _rain: MeshInstance3D
var _snow: MeshInstance3D
var _curtain: MeshInstance3D
var _mist: MultiMeshInstance3D
var _bolt: MeshInstance3D
var _flash: DirectionalLight3D
var _bolt_life := 0.0
var _t := 0.0
var _rain_way := Vector2.ZERO      ## how far the wind has carried them. The wind of now times all the time passed would throw every drop about whenever the wind changes
var _snow_way := Vector2.ZERO
var _bank_way := Vector2.ZERO

func _sm(shader: String, prio := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://world/" + shader); m.render_priority = prio; return m

func _node(mesh: Mesh, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = mesh; n.material_override = m; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 3e4, 2e5)); n.visible = false; add_child(n); return n

func setup(w: Node3D) -> void:
	world = w
	_rain = _node(null, _sm("rain.gdshader", 20)); _snow = _node(null, _sm("snow.gdshader", 20))
	var noise: Texture2D = load("res://assets/world/detail.png"); var cm: Texture2D = load("res://assets/world/cloudmap.png")
	_curtain = _node(_cylinders([34.0, 120.0, 520.0, 2600.0]), _sm("rain_curtain.gdshader", 10)); _curtain.material_override.set_shader_parameter("noise", noise)
	_flash = DirectionalLight3D.new(); _flash.light_color = Color(0.78, 0.85, 1.0); _flash.shadow_enabled = false; _flash.light_cull_mask = 0xFFFFF & ~2; _flash.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY; _flash.visible = false; add_child(_flash)
	_bolt = _node(null, _sm("bolt.gdshader", 5))
	_build_mist(cm); set_quality(Settings.quality())

var _q := -1                       ## the level the drops were made for: making them takes 9 ms
func set_quality(q: int) -> void:
	if q == _q: return
	_q = q; _rain.mesh = _drops([2500, 4500, 8000, 14000][q]); _snow.mesh = _drops([2000, 4000, 7000, 12000][q])

## n quads whose corners carry a random point of the unit cube; the shaders wrap them round the camera.
func _drops(n: int) -> ArrayMesh:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var ix := PackedInt32Array(); var r := RandomNumberGenerator.new(); r.seed = 5; v.resize(n * 4); uv.resize(n * 4); uv2.resize(n * 4); ix.resize(n * 6)
	for i in n:
		var p := Vector3(r.randf(), r.randf(), r.randf()); var s := Vector2(r.randf(), r.randf())
		for k in 4: v[i * 4 + k] = p; uv[i * 4 + k] = Vector2(k & 1, k >> 1); uv2[i * 4 + k] = s
		var o := i * 4; var j := i * 6; ix[j] = o; ix[j + 1] = o + 1; ix[j + 2] = o + 2; ix[j + 3] = o + 1; ix[j + 4] = o + 3; ix[j + 5] = o + 2
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m

func _cylinders(radii: Array) -> ArrayMesh: # far to near so that they blend in order
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var ix := PackedInt32Array(); var R := radii.duplicate(); R.reverse()
	for l in R.size():
		var n := 48; var h: float = 2.2 * R[l]; h = minf(h, 1900.0)
		for i in n + 1:
			var a := float(i) / n * TAU
			for k in 2: v.append(Vector3(sin(a) * R[l], -h * 0.45 if k == 0 else h * 0.75, -cos(a) * R[l])); uv.append(Vector2(float(i) / n, k)); uv2.append(Vector2(R[l], h))
			if i < n: var b := v.size() - 2; for q in [0, 1, 2, 1, 3, 2]: ix.append(b + q)
	var a2 := []; a2.resize(Mesh.ARRAY_MAX); a2[Mesh.ARRAY_VERTEX] = v; a2[Mesh.ARRAY_TEX_UV] = uv; a2[Mesh.ARRAY_TEX_UV2] = uv2; a2[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2); return m

func _build_mist(noise: Texture2D) -> void:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; var q := QuadMesh.new(); q.size = Vector2.ONE; mm.mesh = q; var r := RandomNumberGenerator.new(); r.seed = 3
	var rows := []
	for i in 26: rows.append([Vector3(r.randf_range(-7500, 5200), -2.0, r.randf_range(-6000, -1900)), Vector2(r.randf_range(1100, 2300), r.randf_range(60, 150)), 0.0])     # dawn mist on the bay
	for i in 14: rows.append([Vector3(r.randf_range(-9000, -2800), 6.0, r.randf_range(1200, 6500)), Vector2(r.randf_range(900, 1900), r.randf_range(18, 38)), 0.0])          # and in the fields
	for i in 22: rows.append([Vector3(r.randf(), 0.0, r.randf()), Vector2(r.randf_range(160, 420), r.randf_range(34, 80)), 1.0])                                            # banks drifting across the field in fog
	mm.instance_count = rows.size()
	for i in rows.size(): mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(rows[i][1].x, rows[i][1].y, 1)), rows[i][0])); mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), rows[i][2], 0))
	_mist = MultiMeshInstance3D.new(); _mist.multimesh = mm; _mist.material_override = _sm("mist.gdshader", -20); _mist.material_override.set_shader_parameter("noise", noise); _mist.custom_aabb = AABB(Vector3(-12000, -50, -12000), Vector3(24000, 300, 24000)); _mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _mist.visible = false; add_child(_mist)

func update(delta: float, s: Dictionary) -> void:
	_t = fposmod(_t + delta, 3600.0); _rain_way = (_rain_way + s.wind * 0.75 * delta).posmod(56.0); _snow_way = (_snow_way + s.wind * 0.8 * delta).posmod(50.0); _bank_way = (_bank_way + s.wind * 0.8 * delta).posmodv(Vector2(2600, 1700))      # the boxes of the shaders
	var cam := get_viewport().get_camera_3d(); var cp := cam.global_position if cam else Vector3(0, 81.7, 92)
	var light: Vector3 = s.haze * 0.9 + s.sun_col * 0.10
	_rain.visible = s.rain > 0.02; _curtain.visible = s.rain > 0.02 or s.snowfall > 0.05; _snow.visible = s.snowfall > 0.02
	if _rain.visible: _feed(_rain, {"t": _t, "way": _rain_way, "rate": s.rain, "wind": s.wind, "light": light})
	if _snow.visible: _feed(_snow, {"t": _t, "way": _snow_way, "rate": s.snowfall, "light": light})
	if _curtain.visible: _curtain.position = cp; _feed(_curtain, {"t": _t, "rate": maxf(s.rain, s.snowfall * 0.6), "slow": 1.0 if s.snowfall > s.rain else 0.0, "light": s.haze * 0.94, "wind": s.wind})
	var dawn: float = smoothstep(-1.6, -0.4, s.get("hour", 12.0) - s.get("rise", 6.8)) * smoothstep(2.2, 0.6, s.get("hour", 12.0) - s.get("rise", 6.8)) * s.get("damp", 1.0) * smoothstep(9.0, 4.5, s.wind_ms) * (1.0 - s.stratus) * smoothstep(9000.0, 20000.0, s.vis_m)
	_mist.visible = dawn > 0.02 or s.fogbank > 0.02
	if _mist.visible: _feed(_mist, {"t": _t, "way": _bank_way, "dawn": dawn, "bank": s.fogbank, "light": s.haze * 0.92 + s.sun_col * 0.05, "wind": s.wind})
	if _bolt_life > 0.0:
		_bolt_life -= delta; _bolt.visible = _bolt_life > 0.0; _bolt.material_override.set_shader_parameter("power", clampf(world.flash * 1.6, 0.0, 1.6) + 0.10 * clampf(_bolt_life * 3.0, 0.0, 1.0))

func _feed(n: GeometryInstance3D, d: Dictionary) -> void:
	for k in d: n.material_override.set_shader_parameter(k, d[k])

func flash_light(power: float, dir: Vector3) -> void:
	_flash.visible = power > 0.01
	if _flash.visible: _flash.light_energy = power * 0.9; _flash.basis = Basis.looking_at(-Vector3(dir.x, maxf(dir.y, 0.5), dir.z).normalized(), Vector3.UP)

## A forked bolt from the cloud base down to p.
func strike(p: Vector3, base: float) -> void:
	var v := PackedVector3Array(); var nrm := PackedVector3Array(); var c := PackedColorArray(); var r := RandomNumberGenerator.new(); r.randomize()
	var seg := func(a: Vector3, b: Vector3, w: float) -> void:
		var d := (b - a).normalized()
		for k in [[a, 0.0], [a, 1.0], [b, 0.0], [a, 1.0], [b, 1.0], [b, 0.0]]: v.append(k[0]); nrm.append(d); c.append(Color(k[1], w, 0))
	var stack := [[Vector3(p.x + r.randf_range(-500, 500), base * 1.05, p.z + r.randf_range(-500, 500)), Vector3(p.x, -6.0, p.z), 1.0, 0]]
	while not stack.is_empty():
		var s: Array = stack.pop_back(); var a: Vector3 = s[0]; var b: Vector3 = s[1]; var n := maxi(4, int(a.distance_to(b) / 24.0)); var prev := a; var off := Vector3.ZERO; var j: float = a.distance_to(b) * 0.042
		for i in range(1, n + 1):
			var f := float(i) / n; off += Vector3(r.randfn(0, j * 0.38), 0, r.randfn(0, j * 0.38)); off *= 0.95; var q := a.lerp(b, f) + off * (1.0 - f * f); seg.call(prev, q, s[2] * (1.0 - 0.4 * f))
			if s[3] < 2 and r.randf() < 0.11: stack.append([q, q + Vector3(r.randfn(0, base * 0.35), -base * r.randf_range(0.15, 0.5), r.randfn(0, base * 0.35)), s[2] * 0.38, s[3] + 1])
			prev = q
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nrm; arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); _bolt.mesh = m; _bolt_life = 0.5; _bolt.visible = true
