extends RefCounted
## UiKit.Layer draws again only when it is given something new. That is safe as long as two things hold: it sees every change of what it is given, and it is given everything it shows.
## A plane or any other object breaks the second: it is always the same as itself, however much has changed in it, and the layer would go on showing the old words.
var fails := []
var drawn := 0
func ok(b: bool, t: String) -> void:
	if not b: fails.append(t)
	print("  %s %s" % ["ok  " if b else "FAIL", t])
static func _a(_ci: CanvasItem, _x: Variant, _y := 0) -> void: pass
static func _b(_ci: CanvasItem, _x: Variant, _y := 0) -> void: pass

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var v := SubViewport.new(); v.size = Vector2i(200, 200); v.disable_3d = true; tree.root.add_child(v); var page := Control.new(); v.add_child(page)
	var l := UiKit.Layer.on(page); l.draw.connect(func() -> void: drawn += 1); var list := [1, {"t": "Cleared to land"}]
	var again := func(f: Callable, args: Array) -> bool: drawn = 0; l.put(f, args); await tree.process_frame; await tree.process_frame; return drawn > 0
	await again.call(_a, [list])
	ok(not await again.call(_a, [list]), "the same again is not drawn again")
	ok(not await again.call(_a, [[1, {"t": "Cleared to land"}]]), "nor are the same words in a new list")
	list.append(2); ok(await again.call(_a, [list]), "a list that has grown since is drawn")
	list[1].t = "Go around"; ok(await again.call(_a, [list]), "a word changed deep inside is drawn")
	ok(await again.call(_a, [list, 1]), "one thing more is drawn"); ok(await again.call(_b, [list, 1]), "another picture of the same things is drawn")
	v.queue_free()

	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "rain", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false})
	for i in 3000: Sim.step(0.1)
	var n := 0; var pages := {}; var bad := {}
	for id: String in PanelRegistry.P:
		var s := SubViewport.new(); s.size = PanelRegistry.P[id].res; s.disable_3d = true; tree.root.add_child(s); var c := PanelScreen.make_content(id); s.add_child(c)
		for i in 12: await tree.process_frame
		for q in s.find_children("*", "Control", true, false):
			if not q is UiKit.Layer or not q._f.is_valid(): continue
			n += 1; pages[id] = true
			if _has_object(q._a): bad["%s gives %s an object" % [id, q._f.get_method()]] = true
			if not q._f.get_object() is Script: bad["%s: %s is no static function, it could ask somebody else" % [id, q._f.get_method()]] = true
		s.queue_free()
	Sim.running = false; print("  %d layers on %d pages: %s" % [n, pages.size(), ", ".join(pages.keys())])
	ok(n > 30, "the pages have layers"); ok(bad.is_empty(), "every layer is given words, numbers and colours only" + ("" if bad.is_empty() else ": " + "; ".join(bad.keys())))
	return fails
func _has_object(x: Variant) -> bool:
	if x is Object: return true
	if x is Dictionary: return _has_object(x.keys()) or _has_object(x.values())
	return x is Array and x.any(_has_object)
