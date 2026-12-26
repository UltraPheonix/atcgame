extends Node
## godot --headless res://tests/runner.tscn -- --suite=airport   (runs res://tests/<suite>_test.gd; run() may be async and returns an Array of failures)
func _ready() -> void:
	var fails := 0
	var names := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--suite="): names = a.substr(8).split(",")
	if names.is_empty() or names[0] == "all":
		names = []
		for f in DirAccess.get_files_at("res://tests"):
			if f.ends_with("_test.gd"): names.append(f.trim_suffix("_test.gd"))
	for n in names:
		var s = load("res://tests/%s_test.gd" % n)
		if s == null: print("FAIL ", n, ": cannot load"); fails += 1; continue
		var r = await s.new().run()
		if r == null: r = ["suite returned null (script error?)"]
		for x in r: print("  FAIL ", n, ": ", x)
		print("SUITE ", n, " ", "OK" if r.is_empty() else "FAILED (%d)" % r.size()); fails += r.size()
	get_tree().quit(1 if fails else 0)
