extends RefCounted
## How many graphics programs the start of the game prepares, and who asks for them. Needs a picture: xvfb-run or a Mac.
const M := {"canvas": Performance.PIPELINE_COMPILATIONS_CANVAS, "mesh": Performance.PIPELINE_COMPILATIONS_MESH, "surface": Performance.PIPELINE_COMPILATIONS_SURFACE, "draw": Performance.PIPELINE_COMPILATIONS_DRAW, "special": Performance.PIPELINE_COMPILATIONS_SPECIALIZATION}
var t0 := Time.get_ticks_msec()
func say(w: String) -> void: print("START %6.1f s  %-26s %s" % [(Time.get_ticks_msec() - t0) / 1000.0, w, M.keys().map(func(k): return "%s %d" % [k, Performance.get_monitor(M[k])])])
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; say("before")
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if a.has("q"): Settings.data["gfx/preset"] = a.q
	var main: Node3D = load("res://core/main.gd").new(); if a.has("mods"): main.args = {"mods": a.mods}
	tree.root.add_child(main); say("everything is built")
	for i in int(a.get("frames", "12")): await tree.process_frame; await RenderingServer.frame_post_draw; say("picture %d" % (i + 1))
	return []
