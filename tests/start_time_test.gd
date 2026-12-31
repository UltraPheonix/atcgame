extends RefCounted
## How long the start takes without the graphics card: loading the files, then building each part. Three ways, one per run, because what is loaded stays loaded:
##   --suite=start_time              as the game does it: the files in the background while the parts are built
##   --suite=start_time --way=one    one after the other, as needed (how it was before)
##   --suite=start_time --way=apart  first all files, then the parts: what is loading and what is work of the scripts
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var way := "ahead"; for a in OS.get_cmdline_user_args(): if a.begins_with("--way="): way = a.get_slice("=", 1)
	var ahead: RefCounted = load("res://core/ahead.gd").new(); var t0 := Time.get_ticks_msec(); var files := 0
	if way != "one": ahead.begin(["res://core/shaders.tres"])
	if way == "apart": ahead.wait(); files = Time.get_ticks_msec() - t0
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); var all := Time.get_ticks_msec() - t0; ahead.end(); var o := []; for m: String in main.built: o.append("%s %d" % [m, main.built[m]])
	print("  start, way '%s', %d cores: %d ms%s | %s" % [way, OS.get_processor_count(), all, ", the files %d ms" % files if files > 0 else "", ", ".join(PackedStringArray(o))])
	main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return []
