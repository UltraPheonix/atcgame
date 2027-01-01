extends RefCounted
## How long the start takes without the graphics card: loading the files, compiling the scripts, building each part. One way per run, because what is loaded stays loaded:
##   --suite=start_time              as the game does it (core/main.gd _start): the files in the background, meanwhile all scripts in a thread of their own, then the parts
##   --suite=start_time --way=files  the files in the background, every part compiles its own scripts while it is built (how it was up to 0.4.0)
##   --suite=start_time --way=one    one after the other, as needed (--no-ahead)
##   --suite=start_time --way=apart  first all files, then the parts: what is loading and what is work of the scripts
##   --close=0.3                     closes the window after so many seconds: the game has to end by itself, and cleanly
## The start as the player gets it, for tests without a window. The suite itself must not end when the game would.
class Start extends "res://core/main.gd":
	var scripts := true              ## false: no thread for them
	var left := 0                    ## how often the game wanted to end
	var later: Callable              ## called with what is shown behind the picture only once
	func _ready() -> void: Game.main = self; add_child(Trackpad.new())
	func _compile(a: Ahead, l: LoadingScreen) -> bool: return await super(a, l) if scripts else true
	func _leave() -> void: left += 1
	func _later() -> Node3D: var n := super(); (later.call(n) if later.is_valid() else null); return n

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var way := "game"; var close := 0.0
	for a in OS.get_cmdline_user_args(): var v := a.get_slice("=", 1); way = v if a.begins_with("--way=") else way; close = float(v) if a.begins_with("--close=") else close
	var t0 := Time.get_ticks_msec(); var main: Node3D; var files := 0; var longest := [0]; var was := [t0]; var clock := func() -> void: longest[0] = maxi(longest[0], Time.get_ticks_msec() - was[0]); was[0] = Time.get_ticks_msec()
	if way == "apart":
		var ahead: RefCounted = load("res://core/ahead.gd").new(); ahead.begin(["res://core/shaders.tres"]); ahead.wait(); files = Time.get_ticks_msec() - t0; main = load("res://core/main.gd").new(); tree.root.add_child(main)
	else:
		Engine.max_fps = 60; main = Start.new(); main.scripts = way == "game"; main.args = {"bench": "1"}; if way == "one": main.args["no-ahead"] = "1"
		if close > 0.0: tree.create_timer(close).timeout.connect(func() -> void: print("  the window is closed after %.2f s, %d parts stand" % [(Time.get_ticks_msec() - t0) / 1000.0, main.mods.size()]); tree.root.close_requested.emit())
		tree.process_frame.connect(clock); tree.root.add_child(main); await main._start(); tree.process_frame.disconnect(clock); Engine.max_fps = 0
		if main.left > 0: print("  the game ends after %.2f s" % ((Time.get_ticks_msec() - t0) / 1000.0)); tree.quit(); return []
	var all := Time.get_ticks_msec() - t0; var o := []; for m: String in main.built: o.append("%s %d" % [m, main.built[m]])
	print("  start, way '%s', %d cores: %d ms%s, longest picture %d ms | %s" % [way, OS.get_processor_count(), all, ", the files %d ms" % files if files > 0 else "", longest[0], ", ".join(PackedStringArray(o))])
	main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return []
