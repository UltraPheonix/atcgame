extends RefCounted
## Nothing may stick through a desk, a screen, a switch plate or another piece of furniture. Builds the whole tower as in the game and looks, floor by floor, for edges of one thing
## that go into another thing and come out of it on the other side (felt screens through a switch plate, binders through a desk, chairs in a table, pots in a wall).
## Things that are one model (the room of one floor, one desk, one switch plate with its switches) are left alone: they are looked after in the tools that build them.
##   --all lists the known joints as well.
const NEAR := 0.10          ## m, how far apart the way in and the way out may lie
const DEEP := 0.004         ## m, less than this on one side is a thing that lies on another one
const CELL := 0.25
## what is meant to go into each other: [one, the other, why]
const JOINTS := [
	["Systems/Room", "Systems/Room", "pipes, trays and hoses of the equipment room end in its machines"],
	["Systems/Room", "Tower/radar", "ceiling and wall plates of the equipment room"],
	["Systems/Room", "Tower/cab__laminate", "switch plates are let into the desk top"],
	["Tower/Panel_voice", "Tower/Desk", "the radio plate is let into the desk"],
	["Tower/handset", "Tower/cab__red", "the red handset lies in its cradle"],
	["Systems/Room/fridge_door", "Tower/cab", "the door hides the painted front of the fridge, its bottles stand behind it"],
	["Systems/Room/microwave", "Tower/cab__screen_small", "its clock lies on the painted one"],
	["Systems/Room/fire_cab", "Tower/cab__oak", "let into the wooden wall"], ["Systems/Room/smoke_cab", "Tower/cab__oak", "let into the ceiling"], ["Systems/Lights/EmergencyLight", "Tower/cab__oak", "let into the ceiling"],
	["Systems/Startup/console", "Tower/radar__fabric", "stands against the padded wall"], ["Systems/Startup/console", "Tower/radar__oak", "the rail of the wall ends at it"], ["Floors/Machines/Level11", "Tower/radar__f", "stands against the padded wall"],
	["Tower/", "Tower/glass", "window frames hold the glass"], ["Floors/LevelRoof", "Tower/", "edge of the roof"],
	["Interior/temp", "Tower/cab", "the gauge sits in the cover of the window column"], ["Interior/qnh", "Tower/cab", "the gauge sits in the cover of the window column"], ["Interior/wspd", "Tower/cab", "the gauge sits in the cover of the window column"], ["Interior/w", "Tower/cab__metal_dark", "gauge in the cover of the window column"],
	["Systems/Windows", "Tower/cab", "handles and hinges of the windows"],
	["Systems/Room/kettle_pod", "Tower/cab__oak", "stands on the worktop"],
	["Tower/Chair", "Tower/cab__steel", "castors on the steel ring in the floor"], ["Tower/Chair", "Tower/cab__brass", "castors on the brass line in the floor"], ["Tower/Chair", "Tower/cab__linen", "castors on the mat"], ["Interior/BossDesk", "Tower/cab__linen", "stands on the mat"], ["Tower/Chair_BOSS", "Tower/cab__velvet", "castors on the mat"], ["Interior/BossDesk", "Tower/cab__velvet", "stands on the mat"],
	["Floors/Lift", "Floors/Level", "doors of the lift in their frames"],
	["Floors/Machines", "Floors/Level", "pipes end in the machines"],
]
const SOFT := ["leaf", "leaves", "rug", "wool", "carpet", "plant", "bark", "soil", "shadow", "glow", "lashing"]      ## bends out of the way or is no thing at all
var f := []
var mesh_of := {}           ## Mesh -> [corners, TriangleMesh or null, cells or null]

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft", "player", "people"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Game.player = null
	for i in 6: await tree.process_frame
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.3})
	for i in 20: await tree.process_frame
	# the chairs as far in as somebody pulls them who works there
	for c: Node3D in Game.tower.chairs.values():
		c.set_physics_process(false); c.get_child(0).rotation.y = 0.0; if c.has_desk(): c.transform = c._desk * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, maxf(People.DESK[c.pos_id][3] + 0.40, People.DESK[c.pos_id][5] + 0.235) if People.DESK.has(c.pos_id) else 0.0))
	await tree.process_frame; var t: Node3D = Game.tower; var known := {}; var told := {}
	for l: StringName in [&"12", &"11", &"10", &"9", &"8", &"7", &"B"]:
		t.floors._show(l); for i in 3: await tree.process_frame
		var list := []; var t0 := Time.get_ticks_msec()
		for m: MeshInstance3D in tree.root.find_children("*", "MeshInstance3D", true, false):
			if m.mesh == null or m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or not m.is_visible_in_tree() or not (m.skin == null and m.skeleton.is_empty() or m.get_node_or_null(m.skeleton) is not Skeleton3D): continue
			var p := String(main.get_path_to(m)) if main.is_ancestor_of(m) else "Tower/" + String(t.get_path_to(m)); if p.begins_with("People") or p.begins_with("Tower/ext") or p.begins_with("Player"): continue
			for q: Array in _materials(m.mesh, p):
				if SOFT.any(func(s: String) -> bool: return q[0].get_file().contains(s)): continue
				var e := {"m": m, "mesh": q[1], "p": q[0], "who": _who(q[0]), "bb": m.global_transform * q[1].get_aabb()}; if e.bb.get_longest_axis_size() > 0.02: list.append(e)
		var n := 0
		for i in list.size(): for j in range(i + 1, list.size()):
			var a: Dictionary = list[i]; var b: Dictionary = list[j]; if a.who == b.who or not a.bb.intersects(b.bb): continue
			var key: String = "%d %d %d %d" % [a.m.get_instance_id(), a.mesh.get_instance_id(), b.m.get_instance_id(), b.mesh.get_instance_id()]; if known.has(key): continue
			known[key] = true; n += 1; var at := _through(a, b); if at == Vector3.INF: continue
			var why := _joint(a.p, b.p); var who: String = "%s and %s" % [a.who, b.who]; var here := t.to_local(at)
			if told.has(who + why): continue
			told[who + why] = true; var line := "%s go through each other at (%.2f %.2f %.2f): %s, %s" % [who, here.x, here.y, here.z, a.p.get_file(), b.p.get_file()]
			if why == "": f.append(line)
			elif OS.get_cmdline_user_args().has("--all"): print("  joint, ", why, ": ", line)
		print("level %s: %d meshes, %d pairs near each other, %d ms" % [l, list.size(), n, Time.get_ticks_msec() - t0])
	mesh_of.clear(); split.clear(); main.queue_free(); await tree.process_frame; return f

## tools/make_merge.py makes one mesh of all surfaces of a family; here they are told apart again: [[path with the name of the material, mesh]]
var split := {}
func _materials(m: Mesh, p: String) -> Array:
	var fam := p.get_slice("__fam_", 1).get_slice("__", 0) if p.contains("__fam_") else ""
	if not TowerMaterials.FAMILY.has(fam): return [[p, m]]
	if not split.has(m):
		var a := m.surface_get_arrays(0); var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var by := {}; split[m] = []
		for i in range(0, ix.size(), 3): var w := roundi(c[ix[i]].a * 255.0); if not by.has(w): by[w] = PackedInt32Array(); by[w].append(ix[i]); by[w].append(ix[i + 1]); by[w].append(ix[i + 2])
		for w: int in by:
			var q := []; q.resize(Mesh.ARRAY_MAX); q[Mesh.ARRAY_VERTEX] = PackedVector3Array(Array(by[w]).map(func(i: int) -> Vector3: return a[Mesh.ARRAY_VERTEX][i])); var o := ArrayMesh.new(); o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q); split[m].append([TowerMaterials.FAMILY[fam][w], o])
	return split[m].map(func(q: Array) -> Array: return [p.replace("fam_" + fam, q[0]), q[1]])

## Which thing a mesh belongs to.
static func _who(p: String) -> String:
	var a := p.split("/")
	if a[0] == "Tower": return "Tower/" + a[1].get_slice("__", 0).replace("stair", "radar")
	if a[0] in ["Systems", "Floors"] and a.size() > 2 and not a[1].begins_with("Level"): return "/".join(a.slice(0, 3))
	return "/".join(a.slice(0, 2))

static func _joint(a: String, b: String) -> String:
	a = a.replace("Tower/stair__", "Tower/radar__"); b = b.replace("Tower/stair__", "Tower/radar__")
	for j in JOINTS: if (a.begins_with(j[0]) and b.begins_with(j[1])) or (b.begins_with(j[0]) and a.begins_with(j[1])): return j[2]
	return ""

func _data(m: Mesh) -> Array:
	if not mesh_of.has(m): mesh_of[m] = [m.get_faces(), null, null]
	return mesh_of[m]

## The corners of the triangles of a mesh that touch a box (all in the space of the mesh). Big meshes are sorted into cells once.
func _near(m: Mesh, bb: AABB) -> PackedVector3Array:
	var d := _data(m); var v: PackedVector3Array = d[0]; var out := PackedVector3Array(); var lo := bb.position; var hi := bb.end
	if v.size() < 6000 or bb.encloses(m.get_aabb()):
		for i in range(0, v.size(), 3):
			var a := v[i]; var b := v[i + 1]; var c := v[i + 2]; var p := a.min(b).min(c); var q := a.max(b).max(c)
			if p.x <= hi.x and p.y <= hi.y and p.z <= hi.z and q.x >= lo.x and q.y >= lo.y and q.z >= lo.z: out.append(a); out.append(b); out.append(c)
		return out
	if d[2] == null:
		var g := {}
		for i in range(0, v.size(), 3):
			var p := Vector3i((v[i].min(v[i + 1]).min(v[i + 2]) / CELL).floor()); var q := Vector3i((v[i].max(v[i + 1]).max(v[i + 2]) / CELL).floor())
			for x in range(p.x, q.x + 1): for y in range(p.y, q.y + 1): for z in range(p.z, q.z + 1):
				var k := Vector3i(x, y, z); if g.has(k): g[k].append(i)
				else: g[k] = [i]
		d[2] = g
	var seen := {}; var l := Vector3i((lo / CELL).floor()); var h := Vector3i((hi / CELL).floor())
	for x in range(l.x, h.x + 1): for y in range(l.y, h.y + 1): for z in range(l.z, h.z + 1):
		for i: int in d[2].get(Vector3i(x, y, z), []):
			if seen.has(i): continue
			seen[i] = true; var a := v[i]; var b := v[i + 1]; var c := v[i + 2]; var p := a.min(b).min(c); var q := a.max(b).max(c)
			if p.x <= hi.x and p.y <= hi.y and p.z <= hi.z and q.x >= lo.x and q.y >= lo.y and q.z >= lo.z: out.append(a); out.append(b); out.append(c)
	return out

## Where edges of one go in and out of the other, or INF.
func _through(a: Dictionary, b: Dictionary) -> Vector3:
	var box: AABB = a.bb.intersection(b.bb).grow(0.01)
	if minf(box.size.x, minf(box.size.y, box.size.z)) < 0.0215: return Vector3.INF         # they only touch
	for w in [[a, b], [b, a]]:
		var from: MeshInstance3D = w[0].m; var into: MeshInstance3D = w[1].m; var x := into.global_transform.affine_inverse() * from.global_transform
		var v := _near(w[0].mesh, from.global_transform.affine_inverse() * box); if v.is_empty(): continue
		var d := _data(w[1].mesh); if d[1] == null: d[1] = w[1].mesh.generate_triangle_mesh()
		var tm: TriangleMesh = d[1]; if tm == null: continue
		var hits := []; var bb: AABB = w[1].mesh.get_aabb().grow(0.001); var k := into.global_transform.basis.get_scale().x; var done := {}
		for i in v.size(): v[i] = x * v[i]
		for i in v.size():
			var o := v[i]; var q := v[i + 1 if i % 3 < 2 else i - 2]; if not bb.intersects_segment(o, q): continue
			var e := Vector3i(((o + q) * 1000.0).round()); if done.has(e): continue
			done[e] = true
			for s in 2:
				var h := tm.intersect_segment(o, q); var c := o; o = q; q = c; if h.is_empty(): continue
				var n: Vector3 = h.normal; var p: Vector3 = h.position; if minf(absf(n.dot(o - p)), absf(n.dot(q - p))) * k < DEEP: continue
				for y in hits: if n.dot(y[1]) < -0.6 and p.distance_to(y[0]) * k < NEAR and absf(n.dot(p - y[0])) * k > 0.002: return into.global_transform * p
				if hits.size() < 60 and not hits.any(func(y: Array) -> bool: return y[1].dot(n) > 0.9 and p.distance_to(y[0]) * k < 0.02): hits.append([p, n])
	return Vector3.INF
