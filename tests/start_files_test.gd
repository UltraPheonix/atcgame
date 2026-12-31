extends RefCounted
## core/start_files.gd (what the start loads in the background, core/ahead.gd) still fits the game: no file in it is gone, and the big files the start really needs are in it. New list: tools/start_files.py
##   --suite=start_files --unused   names files in assets/ that nothing has loaded after walking through all floors, and that no script names
const MISSING := 25
var tree: SceneTree
func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var bad := []; var list: Array = load("res://core/start_files.gd").FILES; var all := files("res://assets")
	if list.size() < 100: bad.append("only %d files in the list" % list.size())
	for p: String in list: if not ResourceLoader.exists(p): bad.append("%s is in the list and does not exist any more: run tools/start_files.py" % p)
	var t0 := Time.get_ticks_msec(); var ahead: RefCounted = load("res://core/ahead.gd").new(); ahead.begin(); var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); ahead.end(); print("  built in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0)); for i in 3: await tree.process_frame
	var now := all.filter(func(f: String) -> bool: return ResourceLoader.has_cached(f)); var miss := now.filter(func(f: String) -> bool: return not f in list); print("  list %d, loaded files in assets/ %d, of these not in the list %d %s" % [list.size(), now.size(), miss.size(), miss.slice(0, 6)])
	if miss.size() > MISSING: bad.append("%d files are loaded at the start and not in the list, such as %s: run tools/start_files.py" % [miss.size(), miss.slice(0, 4)])
	if OS.get_cmdline_user_args().has("--unused"):
		for l: StringName in TowerFloors.FLOOR: TowerFloors.it.go(l); for i in 30: await tree.process_frame
		var text := ""; for s: String in files("res://", false): if s.ends_with(".gd") or s.ends_with(".gdshader"): text += FileAccess.get_file_as_string(s)
		for x: String in all: if not ResourceLoader.has_cached(x): print("  not loaded: %s%s" % [x, "" if not text.contains(x.get_file().get_basename()) else "   (its name stands in a script)"])
	main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return bad

## Everything that can be loaded below a folder
static func files(dir: String, assets := true) -> Array:
	var o := []; for d in DirAccess.get_directories_at(dir): if not d.begins_with(".") and not d in ["tests", "tools", "build", "vendor", "docs", "installer"] and (assets or d != "assets"): o.append_array(files(dir.path_join(d), assets))
	for f in DirAccess.get_files_at(dir):
		var n := f.trim_suffix(".import").trim_suffix(".remap"); var p := dir.path_join(n); if not p in o and ResourceLoader.exists(p): o.append(p)
	return o
