extends SceneTree
## Loads every script, scene and shader that is in a finished package, so that nothing that only the project folder has is missing in it.
##   godot --headless --main-pack "Halden Tower.pck" -s tools/check_pack.gd      (tools/release.sh does it)
var n := 0
var bad := 0

func _initialize() -> void: _walk("res://"); print("Package: %d scripts, scenes and shaders load, %d do not" % [n - bad, bad]); quit(1 if bad > 0 or n < 100 else 0)

func _walk(d: String) -> void:
	for f in DirAccess.get_files_at(d):
		var p := d.path_join(f).trim_suffix(".remap"); var e := p.get_extension()
		if e == "gdc": p = p.get_basename() + ".gd"
		elif not e in ["gd", "gdshader", "tscn", "scn"]: continue
		n += 1; var r: Resource = load(p)
		if r == null or r is GDScript and not r.can_instantiate() and not r.is_abstract(): bad += 1; print("does not load: ", p)
	for s in DirAccess.get_directories_at(d): if not s.begins_with("."): _walk(d.path_join(s))
