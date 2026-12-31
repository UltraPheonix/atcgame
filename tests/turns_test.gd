extends RefCounted
## The pages of the tower share the time of a picture (core/turns.gd), a glass takes a new picture only when something was drawn on it (core/panel_screen.gd), and nobody is forgotten.
const Turns := preload("res://core/turns.gd")
var fails := []
func ok(yes: bool, what: String) -> void: if not yes: fails.append(what)

class Page extends PanelCommon:
	var n := 0
	func tick(_d: float) -> void:
		n += 1; var t := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t < 400: pass
		queue_redraw()

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var was := Turns.on; Turns.on = true; var l: Array = []
	for i in 24: var p := Page.new(); p.size = Vector2(100, 100); tree.root.add_child(p); l.append(p)
	for i in 30: await tree.process_frame
	for p: Page in l: p.n = 0; p._acc = 0.2       # all of them want to come in the same picture
	Turns.refused = 0; var most := 0; var before := 0
	for i in 60:
		await tree.process_frame; var now := 0; for p: Page in l: now += p.n
		most = maxi(most, now - before); before = now
	print("TURNS at most %d of 24 pages in one picture, %d times somebody waited" % [most, Turns.refused]); ok(most <= 7, "%d pages in one picture" % most); ok(Turns.refused > 0, "nobody ever waits")
	for p: Page in l: ok(p.n >= 2, "a page came %d times in a second" % p.n)
	for p: Page in l: p.queue_free()
	Turns.on = was
	# the glass
	var s := PanelScreen.new().setup("weather"); tree.root.add_child(s); PanelScreen.stand_in = {s: true}; for i in 30: await tree.process_frame
	s._moves = false; s.content.set_process(false); s._new = false; s._same = 0.0; var shots := 0
	for i in 60: s.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED; await tree.process_frame; shots += int(s.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	ok(shots >= 1 and shots <= 3, "a page on which nothing happens is photographed %d times a second" % shots); s.content.queue_redraw(); await tree.process_frame; await tree.process_frame; ok(s._new or s._same < 0.2, "a page that was drawn again is not noticed")
	PanelScreen.stand_in = {}; s.queue_free(); await tree.process_frame; return fails
