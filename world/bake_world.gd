extends SceneTree
## Offline step after tools/make_world.py: packs tools/cache/world/* into assets/world/world.res.
## A third word "land" changes only land and sea, "range" only the snowy range behind the land; the rest of the file stays as it is (when only "make_world.py height mesh", or "height range", was run).
## "tiles" alone only cuts what is in the file into pieces again, which every other run does at its end.
## AGENT=environment tools/gd.sh raw --headless --script res://world/bake_world.gd -- /abs/repo/tools/cache/world /abs/repo/assets/world/world.res
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2: print("usage: -- <cache dir> <output .res>"); quit(1); return
	var dir: String = a[0]; var part: String = a[2] if a.size() > 2 else ""; var land := part != ""; var d: WorldData = load(a[1]) if land else WorldData.new()
	if part in ["range", "tiles"]:
		if part == "range": _forget(d, "range_"); d.meshes["range_00"] = _mesh(dir, "range_00", false)
		_tiles(d); print("%s: err " % part, ResourceSaver.save(d, a[1], ResourceSaver.FLAG_COMPRESS)); quit(); return
	var mj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/mesh.json"))
	var sc: Dictionary = {"meshes": []} if land else JSON.parse_string(FileAccess.get_file_as_string(dir + "/scatter.json"))
	_forget(d, "terrain_"); _forget(d, "sea_")
	for k in ["terrain", "sea"]:
		for i in mj[k].size(): d.meshes["%s_%02d" % [k, i]] = _mesh(dir, "%s_%02d" % [k, i], false)
	if not land: d.meshes["range_00"] = _mesh(dir, "range_00", false)
	for n in sc.meshes: d.meshes[n] = _mesh(dir, n, true)
	for n in sc:
		if n == "meshes": continue
		d.info[n] = sc[n]
		if FileAccess.file_exists(dir + "/" + n + ".f32"): d.buffers[n] = FileAccess.get_file_as_bytes(dir + "/" + n + ".f32").to_float32_array()
	_tiles(d)
	var e := ResourceSaver.save(d, a[1], ResourceSaver.FLAG_COMPRESS)
	print("baked ", a[1], " err ", e, " meshes ", d.meshes.size(), " buffers ", d.buffers.keys())
	quit()

func _mesh(dir: String, n: String, colours: bool) -> ArrayMesh:
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes(dir + "/" + n + ".pos").to_vector3_array()
	arr[Mesh.ARRAY_NORMAL] = FileAccess.get_file_as_bytes(dir + "/" + n + ".nrm").to_vector3_array()
	arr[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(dir + "/" + n + ".idx").to_int32_array()
	if colours:
		var c := FileAccess.get_file_as_bytes(dir + "/" + n + ".col").to_vector3_array(); var o := PackedColorArray(); o.resize(c.size())
		for i in c.size(): o[i] = Color(c[i].x, c[i].y, c[i].z)
		arr[Mesh.ARRAY_COLOR] = o
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

static func _forget(d: WorldData, what: String) -> void: for k: String in d.meshes.keys(): if k.begins_with(what): d.meshes.erase(k)

# ------------------------------------------------------------------ pieces
## What is drawn in one call is drawn whole as soon as a corner of its box is in the view. A town of 9000 houses behind the eye was drawn for every picture of the runway cameras, so was the whole north of
## the land. So everything is cut into pieces that are small enough to drop out, and no smaller: a call costs about as much as 2500 triangles.
## These numbers are the best of some fifty that were tried for the eyes in the tower (60 pictures a second) and the cameras (8).
## what: [triangles one thing has, a piece with no more than that stays whole, so does one no wider than that (m)]
const TILES := {"terrain": [1, 30000, 6000.0], "range": [1, 20000, 9000.0], "b_box": [10, 30000, 3000.0], "b_gable": [14, 30000, 4000.0], "trees": [2, 20000, 4000.0], "lights": [2, 12000, 4000.0]}

static func _tiles(d: WorldData) -> void:
	for what: String in TILES:
		var t: Array = TILES[what]
		if d.buffers.has(what): _tile_things(d, what, t)
		else: _tile_land(d, what, t)

## The woods next to the airport throw shadows and stay apart from the others: info.near says how many of the pieces those are.
static func _tile_things(d: WorldData, what: String, t: Array) -> void:
	var inf: Dictionary = d.info[what]; var st := int(inf.stride); var buf: PackedFloat32Array = d.buffers[what]; var n := buf.size() / st; var at := PackedVector2Array(); at.resize(n); var parts := []
	for i in n: at[i] = Vector2(buf[i * st + 3], buf[i * st + 11])
	var near := 0; for i in int(inf.get("near", 0)): near += int(inf.chunks[i])
	if near > 0: _cut(at, range(near), t[0], 1000, 1500.0, parts); inf.near = parts.size()
	_cut(at, range(near, n), t[0], t[1], t[2], parts); var out := PackedFloat32Array(); inf.chunks = []
	for p: Array in parts: inf.chunks.append(p.size()); for i: int in p: out.append_array(buf.slice(i * st, (i + 1) * st))
	d.buffers[what] = out; print("%s: %d pieces, the largest has %d of %d" % [what, parts.size(), inf.chunks.max(), n])

static func _tile_land(d: WorldData, what: String, t: Array) -> void:
	var v := PackedVector3Array(); var no := PackedVector3Array(); var ix := PackedInt32Array()
	for k: String in d.meshes: if k.begins_with(what + "_"): var a: Array = (d.meshes[k] as ArrayMesh).surface_get_arrays(0); var from := v.size(); v.append_array(a[Mesh.ARRAY_VERTEX]); no.append_array(a[Mesh.ARRAY_NORMAL]); for i: int in a[Mesh.ARRAY_INDEX]: ix.append(from + i)
	_forget(d, what + "_"); var n := ix.size() / 3; var at := PackedVector2Array(); at.resize(n); var parts := []; var most := 0
	for i in n: var m := (v[ix[i * 3]] + v[ix[i * 3 + 1]] + v[ix[i * 3 + 2]]) / 3.0; at[i] = Vector2(m.x, m.z)
	_cut(at, range(n), t[0], t[1], t[2], parts)
	for k in parts.size():
		var is_in := {}; var a := []; a.resize(Mesh.ARRAY_MAX); var pv := PackedVector3Array(); var pn := PackedVector3Array(); var pi := PackedInt32Array(); most = maxi(most, parts[k].size())
		for i: int in parts[k]: for e in 3:
			var j := ix[i * 3 + e]; if not is_in.has(j): is_in[j] = pv.size(); pv.append(v[j]); pn.append(no[j])
			pi.append(is_in[j])
		a[Mesh.ARRAY_VERTEX] = pv; a[Mesh.ARRAY_NORMAL] = pn; a[Mesh.ARRAY_INDEX] = pi; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _levels(a)); d.meshes["%s_%02d" % [what, k]] = m
	print("%s: %d pieces, the largest has %d of %d triangles" % [what, parts.size(), most, n])

## Coarser ones for the same piece (error in metres -> triangles). Their edges stay where they are, so no gap opens between two pieces. The land has hardly a triangle too many for the big picture:
## they are for the small ones of the cameras, see lod_bias in world/scenery.gd.
static func _levels(a: Array) -> Dictionary:
	var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a); im.generate_lods(25.0, 60.0, []); var o := {}
	for l in im.get_surface_lod_count(0): o[im.get_surface_lod_size(0, l)] = im.get_surface_lod_indices(0, l)
	return o

## Halves, always across the longer side and through the widest gap near the middle, until a piece is small enough.
static func _cut(at: PackedVector2Array, who: Array, each: int, enough: int, wide: float, out: Array) -> void:
	if who.is_empty(): return
	var lo := at[who[0]]; var hi := lo; for i: int in who: lo = lo.min(at[i]); hi = hi.max(at[i])
	var s := hi - lo; var ax := 0 if s.x >= s.y else 1
	if who.size() * each <= enough or s[ax] <= wide: out.append(who); return
	var mid := PackedFloat32Array(); for i: int in who: var x := at[i][ax]; if x > lo[ax] + s[ax] * 0.3 and x < lo[ax] + s[ax] * 0.7: mid.append(x)
	mid.sort(); var gap := -1.0; var cut := lo[ax] + s[ax] * 0.5
	for i in mid.size() - 1: if mid[i + 1] - mid[i] > gap: gap = mid[i + 1] - mid[i]; cut = (mid[i] + mid[i + 1]) * 0.5
	var a := who.filter(func(i: int) -> bool: return at[i][ax] < cut); var b := who.filter(func(i: int) -> bool: return at[i][ax] >= cut)
	_cut(at, a, each, enough, wide, out); _cut(at, b, each, enough, wide, out)
