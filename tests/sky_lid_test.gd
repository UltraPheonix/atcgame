extends RefCounted
## The sky behind the ceiling of the cab is not worked out (world/sky_half.gdshader, covered): from every place in the cab and on its stairs, no ray that the shader leaves out may get to the open sky, and
## it must leave out enough of them. Rays against the real walls and ceiling of the cab, with the sentences of the shader itself. Both sky shaders have the same ones, and the numbers outlive a change of the settings.
const SHADERS := ["res://world/sky_half.gdshader", "res://world/sky_quarter.gdshader"]
var f := []
var solid := []
var lid: Vector4
var covered: Object

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; RenderingServer.render_loop_enabled = false; var preset: Variant = Settings.data["gfx/preset"]
	var body := []; for p: String in SHADERS: var c := FileAccess.get_file_as_string(p); body.append(c.substr(c.find("bool covered("), c.find("\n}\n", c.find("bool covered(")) - c.find("bool covered("))); ok("if (covered(POSITION, rd)) c = vec4(0.0);" in c, p + " does not ask for the ceiling")
	ok(body[0].length() > 300 and body[0] == body[1], "the two skies have different ceilings"); covered = _gdscript(body[0]); if covered == null: return f
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world,tower,floors"}; tree.root.add_child(main); for i in 2: await tree.process_frame
	var m: ShaderMaterial = Game.world.sky_mat; var v: Variant = m.get_shader_parameter("lid"); ok(v is Vector4 and v.w > 0.0, "the sky does not know the ceiling"); if not f.is_empty(): return f
	lid = v; for s in OS.get_cmdline_user_args(): if s.begins_with("--wider="): lid.w += float(s.get_slice("=", 1))      # to see whether the test finds a wrong number
	var seen := {}
	for q: String in ["low", "ultra", "medium"]: Settings.data["gfx/preset"] = q; Game.world._on_settings(); seen[m.shader.resource_path] = true; ok(m.get_shader_parameter("lid") == v, "the sky forgets the ceiling with the preset " + q)
	ok(seen.size() == 2, "only one of the two skies was tried"); Settings.data["gfx/preset"] = preset; Game.world._on_settings()
	# everything of the tower one cannot see through
	for mi: MeshInstance3D in Game.tower.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or not (mi.material_override is ShaderMaterial) or not mi.material_override.shader.resource_path.get_file().begins_with("surf_"): continue
		var b := mi.global_transform * mi.get_aabb(); if b.end.y < lid.z - 0.6 or absf(b.get_center().x) > 12.0 or absf(b.get_center().z - lid.y) > 12.0: continue
		var faces := mi.mesh.get_faces(); var high := PackedVector3Array(); var x := mi.global_transform
		for i in range(0, faces.size(), 3):
			var t := [x * faces[i], x * faces[i + 1], x * faces[i + 2]]
			if maxf(maxf(t[0].y, t[1].y), t[2].y) > lid.z - 0.6: high.append_array(t)
		if not high.is_empty(): var tm := TriangleMesh.new(); tm.create_from_faces(high); solid.append([tm, high])
	ok(solid.size() > 0, "no ceiling found")
	# every place one can stand, sit or climb
	var n := [0, 0, 0, 0]
	for y: float in [79.3, 79.8, 80.5, 81.2, 81.7, 82.0, 82.6]:
		for ix in range(-9, 10): for iz in range(-9, 10):
			var eye := Vector3(ix * 0.78, y, lid.y + iz * 0.78); if not _place(eye): continue
			n[0] += 1; for k in 64: _ray(eye, _way(k, 64, ix * 3 + iz), n)
	# just inside the edge of what the shader leaves out, where a mistake would show, and a degree outside of it: the small picture of the sky is enlarged softly
	for i in 8000:
		var eye := Vector3(fposmod(i * 0.618034, 1.0) * 14.0 - 7.0, lerpf(79.2, 83.3, fposmod(i * 0.414214, 1.0)), lid.y + fposmod(i * 0.732051, 1.0) * 14.0 - 7.0); if not _place(eye): continue
		var a := i * 2.39996; var to := Vector3(lid.x + cos(a) * lid.w, lid.z, lid.y + sin(a) * lid.w); var s := (lid.w - 0.004) / _wide(to); to = Vector3(lid.x + cos(a) * lid.w * s, lid.z, lid.y + sin(a) * lid.w * s); var rd := (to - eye).normalized()
		if i % 2 == 1: rd = rd.rotated(rd.cross(Vector3.DOWN).normalized(), deg_to_rad(1.0))
		_ray(eye, rd, n, true, i % 2 == 0)
	print("  %d places in the cab: of %d rays upwards %d end at the ceiling and the shader leaves out %d" % n)
	ok(n[3] > n[2] * 0.5, "the shader leaves out too little"); ok(n[0] > 800, "too few places")
	# nowhere else
	for e: Vector3 in [Vector3(0, 76.7, 95), Vector3(0, 84.5, 95), Vector3(9, 81.7, 95), Vector3(40, 92, 60), Vector3(0, 81.7, 86), Vector3(-5.6, 81.7, 89.4), Vector3(300, 2, 0)]:
		for k in 64: ok(not _cov(e, _way(k, 64, 1)), "no sky seen from %.1v" % e)
	for i in 64: ok(not _cov(Vector3(0, 81.7, 95), Vector3(cos(i), -0.02 + i * 0.0004, sin(i)).normalized()), "no sky at the horizon")
	# nobody draws the cab while the player is on another floor. The replay "From the tower" looks out of it all the same, and there is no ceiling then
	var eye := Vector3(Airport.TOWER_POS.x, Airport.CAB_WORLD_Y + 1.7, Airport.TOWER_POS.z); var roof: Array = Game.tower.in_room.cab.filter(func(x: Variant) -> bool: return x is MeshInstance3D)
	for l: StringName in [&"9", &"B", &"11", &"Roof", &"8", &"7", &"12"]:
		TowerFloors.it._show(l); lid = m.get_shader_parameter("lid"); var drawn: bool = Game.tower._rooms_shown; ok(roof.size() > 0 and drawn == (l in [&"11", &"12", &"Roof"]), "floor %s: the cab is%s drawn" % [l, "" if drawn else " not"])
		ok(_cov(eye, Vector3(0.0, 0.5, -1.0).normalized()) == drawn, "on floor %s the ceiling is %s and the sky behind it is%s drawn" % [l, "there" if drawn else "gone", " not" if not drawn else ""])
	main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return f.slice(0, 12)

func ok(c: bool, t: String) -> void: if not c and not t in f: f.append(t)
func _wide(p: Vector3) -> float: var e := Vector2(absf(p.x - lid.x), absf(p.z - lid.y)); return maxf(maxf(e.x, e.y), (e.x + e.y) * 0.70711)
func _cov(eye: Vector3, rd: Vector3) -> bool: return covered.covered(eye, rd, lid)
## In the cab, and below its floor only on the stairs
func _place(p: Vector3) -> bool: return _wide(p) < 7.05 and (p.y > lid.z - 3.85 or p.x > -1.65 and p.x < 2.95 and p.z - lid.y > 2.8 and p.z - lid.y < 4.15)
## Direction k of n, evenly over the upper half
func _way(k: int, n: int, turn: int) -> Vector3: var y := (k + 0.5) / n; var a := k * 2.39996 + turn; return Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
func _ray(eye: Vector3, rd: Vector3, n: Array, edge := false, inside := true) -> void:
	var c := _cov(eye, rd); var hit := false
	if c or not edge or not inside:
		for t: Array in solid: if _front(t[0], t[1], eye, rd): hit = true; break
	if not edge: n[1] += 1; n[2] += int(hit); n[3] += int(c)
	elif inside and not c: ok(false, "the edge is not where it should be: the test does not test")
	if (c or edge) and not hit: ok(false, "the sky is missing from %.2v towards %.2v" % [eye, rd])

## Does the ray meet something that shows it its front? Backs are not drawn: from below there is no roof, only the ceiling.
func _front(tm: TriangleMesh, l: PackedVector3Array, eye: Vector3, rd: Vector3) -> bool:
	var at := eye
	for i in 8:
		var h := tm.intersect_ray(at, rd); if h.is_empty(): return false
		var k: int = h.face_index * 3; if Plane(l[k], l[k + 1], l[k + 2]).normal.dot(rd) < 0.0: return true
		at = h.position + rd * 0.001
	return false

## The sentences of the shader as a script: what is tested is what the card does
func _gdscript(c: String) -> Object:
	c = c.substr(c.find("{") + 1); var out := "extends RefCounted\nfunc covered(eye: Vector3, rd: Vector3, lid: Vector4) -> bool:\n"
	for l: String in c.split("\n"): for s: String in l.get_slice("//", 0).split(";"):
		s = s.strip_edges(); if s == "": continue
		for q in [["vec2 ", "var "], ["eye.xz", "Vector2(eye.x, eye.z)"], ["rd.xz", "Vector2(rd.x, rd.z)"], ["lid.xy", "Vector2(lid.x, lid.y)"], ["||", "or"]]: s = s.replace(q[0], q[1])
		if s.begins_with("if ("): var i := s.rfind(") return"); s = "if " + s.substr(4, i - 4) + ": return" + s.substr(i + 8)
		out += "\t" + s + "\n"
	var g := GDScript.new(); g.source_code = out; if g.reload() != OK: f.append("the sentences of the shader cannot be read: " + out); return null
	return g.new()
