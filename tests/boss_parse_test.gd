extends RefCounted
func run() -> Array:
	var o := []; for f in DirAccess.get_files_at("res://boss"): if f.ends_with(".gd"): var s = load("res://boss/" + f); if s == null or not s.can_instantiate(): o.append(f + " cannot be loaded")
	return o
