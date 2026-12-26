extends RefCounted
## Writes every pavement triangle (x, z as 32-bit floats) for tools/make_airfield_edges.py. Only with --out=FILE; otherwise it does nothing.
func run() -> Array:
	var out := ""
	for s in OS.get_cmdline_user_args(): if s.begins_with("--out="): out = s.trim_prefix("--out=")
	if out == "": return []
	var p := AfPavement.new(AfLayout.new(), AfLandside.roads(), AfLandside.paving()); var f := FileAccess.open(out, FileAccess.WRITE)
	for k in p._v: for v in p._v[k]: f.store_float(v.x); f.store_float(v.z)
	f.close(); p.root.free(); return []
