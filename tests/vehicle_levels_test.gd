extends RefCounted
## The coarser levels of the ground vehicles (vehicles/bake_vehicles.gd). The card takes one when its number of metres is less than a dot: so none may be further off than it says, and nothing may be
## missing that one could see there. The cones once were a scrap of orange from a hundred metres on, because the level said less than it did.
func run() -> Array:
	var f := []; var kinds := 0
	for file in DirAccess.get_files_at("res://assets/vehicles/whole"):
		var name := file.trim_suffix(".remap"); if not name.ends_with(".res"): continue
		var m: ArrayMesh = load("res://assets/vehicles/whole/" + name); var d := RenderingServer.mesh_get_surface(m.get_rid(), 0); var a := m.surface_get_arrays(0); var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; var wide: bool = d.vertex_count > 65535; kinds += 1
		var full := _about(p, c, a[Mesh.ARRAY_INDEX]); var last: int = a[Mesh.ARRAY_INDEX].size(); var lods: Array = d.get("lods", [])
		if lods.is_empty(): f.append("%s has no levels" % name)
		for l: Dictionary in lods:
			var ix := PackedInt32Array(); var raw: PackedByteArray = l.index_data; for i in raw.size() / (4 if wide else 2): ix.append(raw.decode_u32(i * 4) if wide else raw.decode_u16(i * 2))
			var off: float = l.edge_length; if ix.is_empty(): f.append("%s: nothing is left at %.2f m" % [name, off]); continue
			if ix.size() >= last: f.append("%s: the level of %.2f m is no lighter" % [name, off])
			last = ix.size(); var now := _about(p, c, ix); var gap: float = maxf((full[0].position - now[0].position).length(), (full[0].end - now[0].end).length())
			# a rod that is thinner than a sixth of a dot may be gone
			if gap > maxf(off * 1.2, 0.3): f.append("%s: the level that says %.2f m is %.2f m smaller" % [name, off, gap])
			if off < 0.1 or name.begins_with("cone"): for mat: int in full[1]: if not now[1].has(mat): f.append("%s: material %d is gone at %.2f m" % [name, mat, off])
	if kinds < 20: f.append("only %d vehicles found" % kinds)
	return f

func _about(p: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array) -> Array:
	var b := AABB(p[ix[0]], Vector3.ZERO); var m := {}
	for i in ix: b = b.expand(p[i]); m[roundi(c[i].r * 255.0)] = true
	return [b, m]
