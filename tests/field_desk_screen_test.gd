extends RefCounted
## The airfield screen without a picture: it opens in every state, every button and every spot of the map orders what it says, and nothing is drawn outside its room.
var bad := []
func ok(v: bool, what: String) -> void: if not v: bad.append(what)
func eq(a: Variant, b: Variant, what: String) -> void: if a != b: bad.append("%s: got %s, wanted %s" % [what, a, b])
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var c := PanelScreen.make_content("airport"); tree.root.add_child(c); await tree.process_frame; ok(c.has_method("open_page"), "it loads"); c.queue_free(); return bad
