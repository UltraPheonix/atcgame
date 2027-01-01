extends Node
class Watch extends Logger:          ## a script error stops a suite half way, and the half that ran may look fine: count them
	var hits := []
	func _log_error(_f: String, file: String, line: int, code: String, why: String, _n: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT: hits.append("%s:%d %s" % [file.get_file(), line, why if why != "" else code])
	func _log_message(_m: String, _e: bool) -> void: pass
var _real := false                   ## a suite with const REAL_TIME listens to sound, which --fixed-fps would leave behind
var _last := 0
func _process(_d: float) -> void:
	if not _real: return
	OS.delay_usec(maxi(0, 16600 - (Time.get_ticks_usec() - _last))); _last = Time.get_ticks_usec()
## godot --headless res://tests/runner.tscn -- --suite=airport   (runs res://tests/<suite>_test.gd; run() may be async and returns an Array of failures)
## --blind   draw without a window (tests/blind.gd): for pictures and speed on a Mac whose screen is locked
func _ready() -> void:
	var fails := 0
	var names := []
	var watch := Watch.new(); OS.add_logger(watch)
	if OS.get_cmdline_user_args().has("--blind"): add_child(load("res://tests/blind.gd").new())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--suite="): names = a.substr(8).split(",")
	if names.is_empty() or names[0] == "all":
		names = []
		for f in DirAccess.get_files_at("res://tests"):
			if f.ends_with("_test.gd"): names.append(f.trim_suffix("_test.gd"))
	for n in names:
		watch.hits.clear()
		var s = load("res://tests/%s_test.gd" % n)
		if s == null or not s.can_instantiate(): print("FAIL ", n, ": cannot load"); fails += 1; continue
		_real = s.get_script_constant_map().has("REAL_TIME")
		var r = await s.new().run()
		if r == null: r = ["suite returned null (script error?)"]
		r = Array(r).duplicate()
		for h in watch.hits.slice(0, 6): r.append("script error: " + h)
		for x in r: print("  FAIL ", n, ": ", x)
		print("SUITE ", n, " ", "OK" if r.is_empty() else "FAILED (%d)" % r.size()); fails += r.size()
	get_tree().quit(1 if fails else 0)
