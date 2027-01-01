extends RefCounted
## core/start_files.gd (what the start loads and compiles in the background, core/ahead.gd) still fits the game: nothing in it is gone, and the big files and the scripts the start really needs are in it. New list: tools/start_files.py
## And nothing can make the loading and the compiling wait for each other or for the main thread for ever: see _alone and _still.
##   --suite=start_files --unused   names files in assets/ that nothing has loaded after walking through all floors, and that no script names
const MISSING := 25
const LATE := 6                     ## scripts that are still compiled while the airport is built
const STILL := 8000                 ## ms without a step forward: it waits for the main thread
var tree: SceneTree
func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var bad := []; var all := files("res://assets")
	var Ahead: GDScript = load("res://core/ahead.gd"); var list: Array = Ahead.FILES; var code: Array = Ahead.SCRIPTS; var game := files("res://", false).filter(func(f: String) -> bool: return f.ends_with(".gd")); _alone(Ahead, game, bad)
	if code.size() < 20: bad.append("only %d scripts in the list" % code.size())
	for p: String in code: if not ResourceLoader.exists(p): bad.append("%s is in the list of scripts and does not exist any more: run tools/start_files.py" % p)
	if list.size() < 100: bad.append("only %d files in the list" % list.size())
	for p: String in list: if p.ends_with(".gdshader"): bad.append("%s is asked for by itself. core/shaders.tres brings it, and asked for twice it makes the others wait for a picture (see _still)" % p); break
	for p: String in list: if not ResourceLoader.exists(p): bad.append("%s is in the list and does not exist any more: run tools/start_files.py" % p)
	var t0 := Time.get_ticks_msec(); var ahead: RefCounted = Ahead.new(); await _still(ahead, bad); var ready := game.filter(func(f: String) -> bool: return ResourceLoader.has_cached(f))
	if ahead.compiled != code.size(): bad.append("%d of %d scripts compiled in the background" % [ahead.compiled, code.size()])
	var t1 := Time.get_ticks_msec(); var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); ahead.end(); print("  scripts compiled in %.1f s, built in %.1f s" % [(t1 - t0) / 1000.0, (Time.get_ticks_msec() - t1) / 1000.0]); for i in 3: await tree.process_frame
	var late := game.filter(func(f: String) -> bool: return ResourceLoader.has_cached(f) and not f in ready and f != "res://core/main.gd"); print("  scripts ready before the building %d, compiled during it %d %s" % [ready.size(), late.size(), late.slice(0, 6)])
	if late.size() > LATE: bad.append("%d scripts are compiled while the airport is built and not in the list, such as %s: run tools/start_files.py" % [late.size(), late.slice(0, 4)])
	var now := all.filter(func(f: String) -> bool: return ResourceLoader.has_cached(f)); var miss := now.filter(func(f: String) -> bool: return not f in list); print("  list %d, loaded files in assets/ %d, of these not in the list %d %s" % [list.size(), now.size(), miss.size(), miss.slice(0, 6)])
	if miss.size() > MISSING: bad.append("%d files are loaded at the start and not in the list, such as %s: run tools/start_files.py" % [miss.size(), miss.slice(0, 4)])
	if OS.get_cmdline_user_args().has("--unused"):
		for l: StringName in TowerFloors.FLOOR: TowerFloors.it.go(l); for i in 30: await tree.process_frame
		var text := ""; for s: String in files("res://", false): if s.ends_with(".gd") or s.ends_with(".gdshader"): text += FileAccess.get_file_as_string(s)
		for x: String in all: if not ResourceLoader.has_cached(x): print("  not loaded: %s%s" % [x, "" if not text.contains(x.get_file().get_basename()) else "   (its name stands in a script)"])
	main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return bad

## The same files and scripts as at the start, but without a single picture meanwhile: the main thread does only what it does when the program ends in the middle of it (core/ahead.gd, halt). Whatever needs more
## than that can stop the game for ever: at the end, when halt() waits for the script at hand, and at the start, when a part of the airport waits with load() for a file that is still on its way. It happened
## with the shaders: one that includes another file and was asked for by itself made core/shaders.tres wait for a picture, and everything behind it in the queue as well.
func _still(ahead: RefCounted, bad: Array) -> void:
	ahead.begin(PackedStringArray(["res://core/shaders.tres"]) + ahead.people(People.ROLES.keys())); var at := [0, Time.get_ticks_msec(), false]
	await ahead.compile(func(_share: float) -> void:
		if at[2]: await tree.process_frame; return
		if ahead.compiled != at[0]: at[0] = ahead.compiled; at[1] = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - at[1] > STILL: at[2] = true; bad.append("compiling stops for ever in %s when no picture is drawn meanwhile: it waits for the main thread" % ahead.SCRIPTS[mini(at[0], ahead.SCRIPTS.size() - 1)])
		RenderingServer.force_sync(); OS.delay_msec(2))
	var t := Time.get_ticks_msec(); var last := -1; var open := []
	while Time.get_ticks_msec() - t < STILL:
		ahead._lock.lock(); open = Array(ahead._asked).filter(func(p: String) -> bool: return ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS) + Array(ahead._todo); ahead._lock.unlock(); if open.is_empty(): return
		if open.size() != last: last = open.size(); t = Time.get_ticks_msec()
		RenderingServer.force_sync(); OS.delay_msec(5)
	bad.append("%d files of the start are never ready when no picture is drawn meanwhile, such as %s: load() of one of them in the main thread stops the game for ever" % [open.size(), open.slice(0, 3)])

## Files load on several cores while one thread compiles the scripts. Whoever compiles holds a lock until he is done. A file that needs a script waits for that lock, so a script that waits for such a file, or a
## file that waits for a script nobody has compiled yet, can stop the start for ever, and only on some computers on some days. So: a file of the start may need only scripts that are there before it all
## begins (the autoloads and what core/ahead.gd itself preloads), and no script at all may preload a file that needs one.
func _alone(Ahead: GDScript, game: Array, bad: Array) -> void:
	var need := {}; for p: String in Ahead.FILES + ["res://core/shaders.tres"] + Array(Ahead.people(People.ROLES.keys())): for s in _scripts(p): need[s] = p
	print("  scripts that files of the start need: %s" % ", ".join(need.keys()))
	for s: String in need: if not ResourceLoader.has_cached(s): bad.append("%s needs %s, which is not compiled before the files are asked for: preload it in core/ahead.gd" % [need[s], s])
	var find := RegEx.create_from_string("preload\\(\\s*\"([^\"]+)\"\\s*\\)"); var n := 0
	for f: String in game:
		for m in find.search_all(FileAccess.get_file_as_string(f)):
			var p := m.get_string(1); if not p.begins_with("res://"): p = f.get_base_dir().path_join(p).simplify_path()
			if p.ends_with(".gd"): continue
			n += 1; var s := _scripts(p); if not s.is_empty(): bad.append("%s preloads %s, which needs the script %s: with load() in a function the start cannot stop there" % [f, p, s[0]])
	if n < 20: bad.append("only %d preloaded files found in %d scripts" % [n, game.size()])
## The scripts a file needs, itself or through others
func _scripts(p: String, seen := {}) -> Array:
	var o := []; if seen.has(p): return o
	seen[p] = true
	for d in ResourceLoader.get_dependencies(p):
		var q := d.get_slice("::", d.get_slice_count("::") - 1); if q.ends_with(".gd"): o.append(q)
		elif not q.ends_with(".gdshaderinc"): o.append_array(_scripts(q, seen))
	return o

## Everything that can be loaded below a folder
static func files(dir: String, assets := true) -> Array:
	var o := []; for d in DirAccess.get_directories_at(dir): if not d.begins_with(".") and not d in ["tests", "tools", "build", "vendor", "docs", "installer"] and (assets or d != "assets"): o.append_array(files(dir.path_join(d), assets))
	for f in DirAccess.get_files_at(dir):
		var n := f.trim_suffix(".import").trim_suffix(".remap"); var p := dir.path_join(n); if not p in o and ResourceLoader.exists(p): o.append(p)
	return o
