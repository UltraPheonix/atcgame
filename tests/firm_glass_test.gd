extends RefCounted
## The three screens of the office on floor 7 as flat pictures, with a company behind them that has been at the big airport for a few days: every page, text that is cut, and every button once.
##   --suite=firm_glass --out=/dir     also saves the pictures
const T := preload("res://tests/firm_test.gd")
var fails := []; var lines := {}; var tree: SceneTree; var out := ""; var only := ""
func ok(c: bool, t: String) -> void: if not c and not fails.has(t): fails.append(t)
func _heard(ci: CanvasItem, p: Vector2, w: float, fs: int, s: String, full: String) -> void:
	var k := ci.get_instance_id(); if not lines.has(k): lines[k] = []
	lines[k].append([Rect2(p.x, p.y - fs * 0.74, w, fs * 0.78), s, full])
func _lose(p: Control, full: String, left: String) -> void: if p is FirmPanel: ok(false, "%s loses words: “%s” is only “%s”" % [str((p.get_script() as Script).resource_path).get_file().get_basename(), full, left])

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; for s in OS.get_cmdline_user_args(): if s.begins_with("--out="): out = s.trim_prefix("--out=")
	for s in OS.get_cmdline_user_args(): if s.begins_with("--only="): only = s.trim_prefix("--only=")
	RenderingServer.render_loop_enabled = false; var had: Dictionary = Settings.data.duplicate(true); Settings.set_v("boss/taught", true); T.wipe(); var h := T.new(); h.tree = tree
	var main: Node3D = load("res://core/main.gd").new(); h.main = main; tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft", "composer", "hud"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; tree.root.disable_3d = true; for i in 6: await tree.process_frame
	var c := T.company(60000); c.free(); var r := Firm.go_on(T.DIR, T.BAY); ok(r == "", "it does not open: " + r); for i in 10: await tree.process_frame
	if not Firm.live(): return fails
	var co: Node = Firm.it.co; for who: String in ["walter", "samuel"]: for p: Dictionary in co.s.pool.duplicate(): if p.get("who", "") == who: co.people.hire(p.id)
	Manager.hire(co, Manager.WHO.keys()[1]); co.growth.start("gates_west"); h.go(300.0); print("  ready after %d ms" % Time.get_ticks_msec())
	co.s.last_page = {"date": "Thursday 1 October", "movements": 41, "ok": 33, "all": 41, "income": 21480, "costs": 9120, "net": 12360, "cash": co.s.cash, "rep": 49.0, "groups": [], "other": {"planes": 22, "net": 410}, "away": {"n": 12, "ok": 8, "money": 3367}}
	co.s.history = []; for i in 9: co.s.history.append({"day": i + 1, "worked": true, "earned": 9000 + i * 1700, "income": 9000 + i * 1700, "costs": 7000 + (i * 7919) % 9000})
	for v: SubViewport in main.find_children("*", "SubViewport", true, false): v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	RenderingServer.render_loop_enabled = true
	for q: Array in [["firm_money", Vector2i(1920, 1080), [["air", {"side": "air"}], ["bank", {"side": "bank"}]]], ["firm_people", Vector2i(1920, 1080), [["free", {"side": "free"}], ["mine", {"side": "mine"}]]], ["firm_wall", Vector2i(2560, 1080), [["map", {}]]]]:
		if only == "" or only == q[0]: for w: Array in q[2]: await _one(q[0], q[1], w[0], w[1])
	Firm.it.close() if Firm.it.has_method("close") else null; main.queue_free(); T.wipe(); Settings.data = had; return fails

func _one(id: String, res: Vector2i, tag: String, ctx: Dictionary) -> void:
	var v := SubViewport.new(); v.size = res; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(v); var p: Control = load("res://panels/%s.gd" % id).new(); p.size = res; p.setup(ctx); BossPanel.lost = _lose; v.add_child(p)
	for i in 30: await tree.process_frame
	Engine.time_scale = 0.0; for i in 3: await tree.process_frame      # the clock stands still, otherwise two times lie on each other
	UiKit.spy = _heard; lines.clear(); p.queue_redraw(); for i in 6: await tree.process_frame
	Engine.time_scale = 1.0;UiKit.spy = Callable(); var n := 0; var name_ := "%s %s" % [id, tag]
	for k: int in lines:
		n += lines[k].size()
		for q: Array in lines[k]:
			if q[1] != q[2]: ok(false, "%s: “%s” is cut to “%s”" % [name_, q[2], q[1]])
			if not Rect2(Vector2.ZERO, Vector2(res)).grow(1.0).encloses(q[0]): ok(false, "%s: “%s” leaves the glass" % [name_, q[1]])
		var l: Array = lines[k]; var seen := {}; var uniq := []; for q: Array in l: var key: String = str(q[0]) + str(q[1]); if not seen.has(key): seen[key] = true; uniq.append(q)
		for i in uniq.size(): for j in range(i + 1, uniq.size()): if (uniq[i][0] as Rect2).grow(-2.0).intersects((uniq[j][0] as Rect2).grow(-2.0)): ok(false, "%s: “%s” lies on “%s”" % [name_, uniq[i][1], uniq[j][1]])
	print("  %s: %d words and lines, %d buttons" % [name_, n, p.shown.size()]); ok(n > 15, name_ + " is empty"); ok(p.shown.size() > 2, name_ + " has no buttons")
	if out != "": await RenderingServer.frame_post_draw; v.get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, tag])
	for q: Array in p.shown.duplicate(): if q[2] and (q[1] as Callable).is_valid() and not str(q[0]) in ["On the island"]: (q[1] as Callable).call(); p.queue_redraw(); await tree.process_frame
	v.queue_free(); await tree.process_frame
