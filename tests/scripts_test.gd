extends RefCounted
## Every script of the game can be loaded. Parts that are loaded only when they are needed (a guide, a report, a replay) hide a typing mistake until a player gets there.
func run() -> Array:
	var out := []; var dirs := ["res://"]; var n := 0
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for x in DirAccess.get_directories_at(d): if not x.begins_with(".") and not (d == "res://" and x in ["tests", "build", "assets", "tools"]): dirs.append(d.path_join(x))
		for x in DirAccess.get_files_at(d):
			if not x.ends_with(".gd"): continue
			var s: Variant = load(d.path_join(x)); n += 1
			if not s is GDScript or not s.can_instantiate() and not s.is_abstract(): out.append("%s cannot be loaded" % d.path_join(x))
	print("  %d scripts" % n)
	return out
