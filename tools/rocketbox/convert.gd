extends SceneTree
## Turns people of the Microsoft Rocketbox library (MIT licence) into the figures of people/: our joint names, no turned joints, looking along -z, extra joints in
## the arms and the neck against wringing, only the face shapes we use, and in COLOR how open each point is (r windows, g ceiling, b all round, a shine).
##   godot --headless --path DIR -s convert.gd -- id=NAME ...     (DIR: a project with in/NAME/NAME_facial.fbx and in/NAME/*_specular.png; writes out/id.scn)
const NAMES := {"Bip01": "hips", "Bip01 Pelvis": "hips", "Bip01 Spine": "spine1", "Bip01 Spine1": "spine2", "Bip01 Spine2": "spine3", "Bip01 Neck": "neck1", "Bip01 Head": "head", "Bip01 LEye": "eyeL", "Bip01 REye": "eyeR"}
const SIDE := {"Clavicle": "clav", "UpperArm": "uarm", "Forearm": "farm", "Hand": "hand", "Thigh": "thigh", "Calf": "shin", "Foot": "foot", "Toe0": "toes"}
const TREE := ["hips", "spine1", "spine2", "spine3", "neck1", "neck2", "head", "eyeL", "eyeR"]
const SHAPES := {"blinkL": {"AK_09_EyeBlinkLeft": 1.0}, "blinkR": {"AK_10_EyeBlinkRight": 1.0}, "jaw": {"AK_25_JawOpen": 0.75}, "oo": {"AK_38_MouthPucker": 0.7, "AK_32_MouthFunnel": 0.4}, "ee": {"AK_46_MouthStretchLeft": 0.5, "AK_47_MouthStretchRight": 0.5, "AA_VI_12_I": 0.4},
	"smile": {"AK_44_MouthSmileLeft": 0.8, "AK_45_MouthSmileRight": 0.8, "AK_07_CheekSquintLeft": 0.4, "AK_08_CheekSquintRight": 0.4}, "squint": {"AK_19_EyeSquintLeft": 1.0, "AK_20_EyeSquintRight": 1.0}}
const TURN := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))

func _our(n: String) -> String:
	if NAMES.has(n): return NAMES[n]
	var p := n.split(" ")
	if p.size() == 3 and p[1] in ["L", "R"]:
		if SIDE.has(p[2]): return SIDE[p[2]] + p[1]
		if p[2].begins_with("Finger"): var d := p[2].substr(6); return "f%d%d%s" % [int(d[0]) + 1, (int(d[1]) if d.length() > 1 else 0) + 1, p[1]]
	return "head"            # the small joints of the face: the shapes do their work

func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.contains("="): _one(a.get_slice("=", 0), a.get_slice("=", 1))
	quit()

func _one(id: String, src: String) -> void:
	var t0 := Time.get_ticks_msec(); var a: Node3D = load("res://in/%s/%s_facial.fbx" % [src, src]).instantiate(); var sk: Skeleton3D = a.find_children("*", "Skeleton3D", true, false)[0]; var mi: MeshInstance3D = a.find_children("*", "MeshInstance3D", true, false)[0]; var mesh: ArrayMesh = mi.mesh
	# ---- places of the joints
	var at := {}
	for i in sk.get_bone_count(): var n := _our(sk.get_bone_name(i)); var o: Vector3 = TURN * sk.get_bone_global_rest(i).origin; if not at.has(n) or sk.get_bone_name(i) == "Bip01 Head": at[n] = o
	at.hips += Vector3(0, 0.010, 0.055); at["neck2"] = (at.neck1 as Vector3).lerp(at.head, 0.5)
	var order := TREE.duplicate(); var par := {"spine1": "hips", "spine2": "spine1", "spine3": "spine2", "neck1": "spine3", "neck2": "neck1", "head": "neck2", "eyeL": "head", "eyeR": "head"}
	for s in ["L", "R"]:
		at["uarmt" + s] = (at["uarm" + s] as Vector3).lerp(at["farm" + s], 0.30); at["farmt" + s] = (at["farm" + s] as Vector3).lerp(at["hand" + s], 0.50)
		var last := "spine3"; for n in ["clav", "uarm", "uarmt", "farm", "farmt", "hand"]: order.append(n + s); par[n + s] = last; last = n + s
		for g in range(1, 6): last = "hand" + s; for j in range(1, 4): order.append("f%d%d%s" % [g, j, s]); par["f%d%d%s" % [g, j, s]] = last; last = "f%d%d%s" % [g, j, s]
		last = "hips"; for n in ["thigh", "shin", "foot", "toes"]: order.append(n + s); par[n + s] = last; last = n + s
	var out := Node3D.new(); out.name = id; var ns := Skeleton3D.new(); ns.name = "Skeleton3D"; out.add_child(ns); ns.owner = out; var idx := {}; var skin := Skin.new()
	for n in order:
		idx[n] = ns.add_bone(n); var o: Vector3 = at[n]
		if par.has(n): ns.set_bone_parent(idx[n], idx[par[n]]); o -= at[par[n]]
		ns.set_bone_rest(idx[n], Transform3D(Basis.IDENTITY, o)); ns.set_bone_pose_position(idx[n], o); skin.add_named_bind(n, Transform3D(Basis.IDENTITY, -(at[n] as Vector3)))
	# ---- the skin as it stands in its first pose
	var sm := []; var to := []
	for i in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(i); if b < 0: b = sk.find_bone(mi.skin.get_bind_name(i))
		sm.append(Transform3D(TURN, Vector3.ZERO) * sk.get_bone_global_rest(b) * mi.skin.get_bind_pose(i)); to.append(_our(sk.get_bone_name(b)))
	var shape_i := {}; for i in mesh.get_blend_shape_count(): shape_i[String(mesh.get_blend_shape_name(i)).trim_prefix("blendShape1.")] = i
	var parts := {}; var solid := PackedVector3Array()
	for s in mesh.get_surface_count():
		var mn := String(mesh.surface_get_material(s).resource_name).to_lower(); var kind := "head" if mn.contains("head") else ("hair" if mn.contains("opacity") else ("glasses" if mn.contains("glass") else "body")); var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]; var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]; var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]; var k := bo.size() / v.size()
		var nv := PackedVector3Array(); var n2 := PackedVector3Array(); var t2 := PackedFloat32Array(); var b2 := PackedInt32Array(); var w2 := PackedFloat32Array(); var turn: Array[Basis] = []
		for i in v.size():
			var m := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO); var sum := 0.0
			for j in k: var w := we[i * k + j]; if w > 0.0: var x: Transform3D = sm[bo[i * k + j]]; m.basis.x += x.basis.x * w; m.basis.y += x.basis.y * w; m.basis.z += x.basis.z * w; m.origin += x.origin * w; sum += w
			m = Transform3D(Basis(m.basis.x / sum, m.basis.y / sum, m.basis.z / sum), m.origin / sum); var p := m * v[i]; nv.append(p); turn.append(m.basis); n2.append((m.basis * nn[i]).normalized())
			if tg.size() > 0: var q := (m.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized(); t2.append_array([q.x, q.y, q.z, tg[i * 4 + 3]])
			var have := {}
			for j in k:
				var w := we[i * k + j] / sum; if w <= 0.0: continue
				var n: String = to[bo[i * k + j]]
				for pair in [["uarm", "uarmt", "farm", 0.30], ["farm", "farmt", "hand", 0.50], ["neck1", "neck2", "head", 0.5]]:
					var sd := n.right(1) if n.right(1) in ["L", "R"] else ""
					if n == pair[0] + sd or (n == "neck1" and pair[0] == "neck1"):
						var e: String = pair[2] if pair[0] == "neck1" else pair[2] + sd; var f: Vector3 = at[n]; var l: Vector3 = at[e] - f; var u := clampf((p - f).dot(l) / l.length_squared(), 0.0, 1.0); var g := smoothstep(pair[3] - 0.22, pair[3] + 0.22, u); var o: String = pair[1] + ("" if pair[0] == "neck1" else sd)
						have[o] = have.get(o, 0.0) + w * g; w *= 1.0 - g; break
				have[n] = have.get(n, 0.0) + w
			var ks := have.keys(); ks.sort_custom(func(x, y): return have[x] > have[y]); var tot := 0.0; for j in mini(4, ks.size()): tot += have[ks[j]]
			for j in 4: b2.append(idx[ks[j]] if j < ks.size() else 0); w2.append(have[ks[j]] / tot if j < ks.size() else 0.0)
		arr[Mesh.ARRAY_VERTEX] = nv; arr[Mesh.ARRAY_NORMAL] = n2; arr[Mesh.ARRAY_TANGENT] = t2 if t2.size() > 0 else null; arr[Mesh.ARRAY_BONES] = b2; arr[Mesh.ARRAY_WEIGHTS] = w2; arr[Mesh.ARRAY_TEX_UV2] = null
		if kind in ["head", "body"]: for i: int in arr[Mesh.ARRAY_INDEX]: solid.append(nv[i])
		# ---- the shapes of the face
		var bs := []
		if kind != "body":
			var all := mesh.surface_get_blend_shape_arrays(s); var rel := mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
			for n in SHAPES:
				var dv := PackedVector3Array(); dv.resize(v.size()); var dn := PackedVector3Array(); dn.resize(v.size())
				for q in SHAPES[n]:
					var x: Array = all[shape_i[q]]; var f: float = SHAPES[n][q]; for i in v.size(): dv[i] += turn[i] * ((x[0][i] - (Vector3.ZERO if rel else v[i])) * f); dn[i] += turn[i] * ((x[1][i] - (Vector3.ZERO if rel else nn[i])) * f)
				var o := []; o.resize(Mesh.ARRAY_MAX); for i in v.size(): dv[i] += nv[i]; dn[i] = (n2[i] + dn[i]).normalized()
				o[0] = dv; o[1] = dn; o[2] = arr[Mesh.ARRAY_TANGENT]; bs.append(o)
		parts[kind] = {"a": arr, "bs": bs}
	# ---- how open every point is, and how much it shines
	var tri := TriangleMesh.new(); tri.create_from_faces(solid); var dirs: Array[Vector3] = []
	for i in 72: var y := 1.0 - 2.0 * (i + 0.5) / 72.0; var r := sqrt(1.0 - y * y); dirs.append(Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r))
	for kind in parts:
		var arr: Array = parts[kind].a; var v: PackedVector3Array = arr[0]; var n: PackedVector3Array = arr[1]; var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]; var c := PackedColorArray(); var sp: Image = null
		for f in DirAccess.get_files_at("res://in/" + src): if f.ends_with("_%s_specular.png" % kind): sp = Image.load_from_file(ProjectSettings.globalize_path("res://in/%s/%s" % [src, f]))
		for i in v.size():
			var o := v[i] + n[i] * 0.006; var s := [0.0, 0.0, 0.0]; var h := [1e-4, 1e-4, 1e-4]
			for d in dirs:
				var w := d.dot(n[i]); if w <= 0.02: continue
				var hit := tri.intersect_ray(o, d); var open := 1.0
				if not hit.is_empty(): open = smoothstep(0.03, 0.55, (hit.position as Vector3).distance_to(o))
				var ws := [w * (1.0 - absf(d.y)), w * maxf(d.y, 0.0), w]; for q in 3: s[q] += ws[q] * open; h[q] += ws[q]
			var low := 0.45 if kind in ["hair", "glasses"] else 0.12; var x := uv[i].posmod(1.0)
			c.append(Color(lerpf(low, 1.0, s[0] / h[0]) if h[0] > 0.05 else 0.6, lerpf(low, 1.0, s[1] / h[1]) if h[1] > 0.05 else 0.5, lerpf(low, 1.0, s[2] / h[2]), sp.get_pixel(int(x.x * (sp.get_width() - 1)), int(x.y * (sp.get_height() - 1))).get_luminance() if sp else 0.2))
		arr[Mesh.ARRAY_COLOR] = c
	for pn in {"body": ["body"], "face": ["head", "glasses"], "hair": ["hair"]}:
		var kinds: Array = {"body": ["body"], "face": ["head", "glasses"], "hair": ["hair"]}[pn]; var m := ArrayMesh.new(); m.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		if pn != "body": for n in SHAPES: m.add_blend_shape(n)
		for kd in kinds:
			if not parts.has(kd): continue
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts[kd].a, parts[kd].bs); var mt := StandardMaterial3D.new(); mt.resource_name = kd; m.surface_set_material(m.get_surface_count() - 1, mt)
		if m.get_surface_count() == 0: continue
		var o := MeshInstance3D.new(); o.name = pn; o.mesh = m; o.skin = skin; ns.add_child(o); o.owner = out; o.skeleton = NodePath("..")
	var ps := PackedScene.new(); ps.pack(out); DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out")); var err := ResourceSaver.save(ps, "res://out/%s.scn" % id, ResourceSaver.FLAG_COMPRESS)
	print("PERSON ", id, " err ", err, " tall %.2f m" % (parts.head.a[0] as PackedVector3Array)[0].y, " top ", tri.get_faces().size() / 3, " triangles, ", parts.keys(), " ", Time.get_ticks_msec() - t0, " ms")
