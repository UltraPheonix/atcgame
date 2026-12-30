class_name Logbook
extends RefCounted
## What stays between shifts.

static func read(path: String, empty: Variant) -> Variant:
	if not FileAccess.file_exists(path): return empty
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)); return j if typeof(j) == typeof(empty) else empty

static func write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".new", FileAccess.WRITE); if f == null: return
	f.store_string(JSON.stringify(data)); f.close(); DirAccess.rename_absolute(path + ".new", path)      # never half a file
