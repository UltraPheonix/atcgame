extends RefCounted
func run() -> Array:
	var o := []
	for d in ["res://boss", "res://boss/panels", "res://tower"]:
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".gd"): continue
			var s: Variant = load(d + "/" + f)
			if s == null or not s.can_instantiate(): o.append(d + "/" + f + " cannot be loaded")
	return o
