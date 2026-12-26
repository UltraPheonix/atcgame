extends RefCounted
## Pictures of the guidebook, to look at. xvfb-run -a godot --audio-driver Dummy --resolution 1600x1000 res://tests/runner.tscn -- --suite=guide_shots --out=DIR
## --pages=a,b,c limits it (default: every page); "find:radio" shows the search for a word
const View := preload("res://guide/guide_view.gd")
const Book := preload("res://guide/book.gd")

func run() -> Array:
	if DisplayServer.get_name() == "headless": print("guide_shots needs a screen, skipped"); return []
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var out := "user://guide"; var want: Array = Book.order()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--pages="): want = Array(a.substr(8).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	var sv := SubViewport.new(); sv.size = Vector2i(1600, 1000); sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(sv)
	var bg := ColorRect.new(); bg.color = Color("31414c"); bg.size = Vector2(1600, 1000); sv.add_child(bg); var v := View.new(); v.own_keys = false; v.size = Vector2(1600, 1000); sv.add_child(v); var fails := []
	for id in want:
		if id.begins_with("find:"): v.open("welcome"); v.search_on(); v.set_query(id.substr(5))
		else: v.open(id)
		for i in v.spreads():
			v.spread = i; v._turn = 1.0; v.queue_redraw(); await tree.process_frame; await tree.process_frame; await RenderingServer.frame_post_draw
			var f := "%s/%s%s.png" % [out, id.replace(":", "_"), "" if i == 0 else "_%d" % (i + 1)]; if sv.get_texture().get_image().save_png(f) != OK: fails.append("cannot write " + f)
	sv.queue_free(); return fails
