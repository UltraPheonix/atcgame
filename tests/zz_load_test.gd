extends RefCounted
func run() -> Array:
	for p in OS.get_cmdline_user_args(): if p.begins_with("res://"): var s: Variant = load(p); print("LOAD ", p, " ", s != null and s.can_instantiate())
	return []
