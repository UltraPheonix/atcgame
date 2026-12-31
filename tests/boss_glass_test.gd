extends RefCounted
## The twelve screens of the boss desk as flat pictures, with a running brain behind them and planes that are only clocks (boss_rig_test, light). Checks every one of them for text that
## is cut off, overlaps or leaves the glass, and that none of them is still without a picture of its own.
##   --only=incidents,people --out=/dir --min=25 --boss_level=normal --boss_bot=trust --pick=1 --page=trust --weather=storm --hour=17 --off (nobody on duty)
const Rig := preload("res://tests/boss_rig_test.gd")
const ALL := ["incidents", "people", "gates", "systems", "phone", "bar_l", "bar", "bar_r", "sky", "camera", "airport", "next"]
var a := {}; var lines := {}; var fails := []; var tree: SceneTree
func _heard(ci: CanvasItem, p: Vector2, w: float, fs: int, s: String, full: String) -> void:
	var k := ci.get_instance_id(); if not lines.has(k): lines[k] = []
	lines[k].append([Rect2(p.x, p.y - fs * 0.74, w, fs * 0.78), s, full, fs])
func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var rig := Rig.new(); var c := {"boss_level": a.get("boss_level", "normal"), "weather": a.get("weather", "fair"), "hour": float(a.get("hour", 16.5)), "seed": int(a.get("seed", 7))}; if a.has("boss_bot"): c.boss_bot = a.boss_bot
	var br := await rig.start(c); rig.go(float(a.get("min", 25)) * 60.0); if not a.has("off"): BossMode.brain = br
	if a.has("pages"): await _pages(br)
	else: await _look(a.get("tag", ""))
	BossMode.brain = null; rig.stop(); return fails
## The pages of the menu that belong to boss mode, on an empty background: --pages=title,boss,pause,home
func _pages(br: BossBrain) -> void:
	BossMode.brain = null; var m: Node = load("res://ui/main_menu.gd").new(); tree.root.add_child(m); for i in 3: await tree.process_frame
	for n: String in ("title,boss,pause,home" if a.pages == "1" else a.pages).split(","):
		if n in ["pause", "home"]: BossMode.brain = br; Game.free.file = BossMode.PATH; Sim.cfg = br.cfg.merged({"endless": true, "day": Almanac.start_day("autumn")}, true); Game.config = Sim.cfg; Game.state = Game.State.PAUSED
		m.show_page(n); for i in 3: await tree.process_frame
		UiKit.spy = _heard; lines.clear(); for x: Node in m.page.find_children("*", "Control", true, false): x.queue_redraw()
		for i in 30: await tree.process_frame
		UiKit.spy = Callable(); var l := []; for k: int in lines: l.append_array(lines[k])
		print("  %s: %d words and lines" % [n, l.size()])
		for q: Array in l: if q[1] != q[2]: fails.append("%s: “%s” is cut to “%s”" % [n, q[2], q[1]])
		if a.has("out"): await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/page_%s.png" % [a.out, n])
	m.queue_free(); Game.free.file = ""
## The Channels page: --front=GND the channel in front, --way=whisper how he speaks there, --listen=TWR,ramp what else he hears
func _channel(c: BossChannels, k: String, v: String) -> void:
	if k == "front": c.take(v)
	elif k == "way": c.way[c.front] = v
	elif k == "listen": for id in v.split(","): c.listen(id, true)
func _look(tag: String) -> void:
	var boxes := []
	for n: String in (a.only.split(",") if a.has("only") else ALL):
		var id := "boss_" + n; var d: Dictionary = PanelRegistry.P[id]
		if not ResourceLoader.exists(d.script): fails.append("%s has no picture yet" % id); continue
		var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.msaa_2d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(v); var p := PanelScreen.make_content(id); v.add_child(p); boxes.append([n, v, p])
		if p is BossPanel:
			if a.has("pick"): var l: Array = p.b.incidents.open(); if not l.is_empty(): p.hand.take("incident", l[mini(int(a.pick), l.size() - 1)].id)
			for k in ["people_page", "gates_page", "systems_page", "talk_page"]: if a.has(k): p.hand.set(k, a[k])
			for k in ["front", "way", "listen"]: if a.has(k): _channel(p.b.channels, k, a[k])
	for i in 40: await tree.process_frame
	UiKit.spy = _heard; lines.clear(); for x in boxes: x[2].queue_redraw()
	await tree.process_frame; await tree.process_frame; UiKit.spy = Callable()
	for x in boxes:
		var l: Array = lines.get(x[2].get_instance_id(), []); var glass := Rect2(Vector2.ZERO, x[1].size).grow(1.0)
		if l.is_empty(): fails.append("%s: nothing is written on it" % x[0])
		for q: Array in l:
			if not glass.encloses(q[0]): fails.append("%s: “%s” leaves the glass at %s" % [x[0], q[1], q[0].position])
			if q[1] != q[2]: fails.append("%s: “%s” is cut to “%s”" % [x[0], q[2], q[1]])
			if q[3] < 19: fails.append("%s: “%s” is only %d high" % [x[0], q[1], q[3]])
		for i in l.size(): for j in range(i + 1, l.size()): if l[i][0].grow(-2.0).intersects(l[j][0].grow(-2.0)) and l[i][1] != l[j][1]: fails.append("%s: “%s” over “%s”" % [x[0], l[j][1], l[i][1]])
		if a.has("out"): await RenderingServer.frame_post_draw; x[1].get_texture().get_image().save_png("%s/%s%s.png" % [a.out, x[0], tag])
	for x in boxes: x[1].queue_free()
