extends RefCounted
## Pictures of the investigation and the debrief in the real game. Does nothing without a screen. In the private copy:
##   xvfb-run -a -s "-screen 0 960x540x24" godot --audio-driver Dummy --rendering-method forward_plus --resolution 960x540 res://tests/runner.tscn -- --suite=inquiry_shots --out=/tmp/x --shift --mods=world,airfield,aircraft,tower,menu --hour=17.8 --do=page
const StageT := preload("res://tests/inquiry_stage_test.gd")
const P := Aircraft.Phase
var tree: SceneTree
var a := {}
var inq
var menu
var main

func snap(n: String, frames := 2) -> void:
	for k in frames: await tree.process_frame
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("%s/%s.png" % [a.out, n]); print("shot ", n, " at ", Time.get_ticks_msec() / 1000, " s")

func run_until(f: Callable, limit := 300.0, each := Callable()) -> bool:
	var t := 0.0
	while t < limit and not f.call():
		if each.is_valid(): each.call()
		Sim.step(0.1); inq.recorder.tick(); inq.goals.tick(); t += 0.1
	return f.call()

func live(s: float) -> void:
	var t := 0.0
	while t < s:
		inq._process(0.1); t += 0.1
		if inq.stage.is_open: inq.stage._process(0.1)
		if inq.page != null: inq.page._process(0.1)

func at(t: float, m := "guided") -> void:
	inq.page._seek(t); inq.stage.mode = m; inq.page._camera(m); inq.stage._process(0.001); inq.page._process(0.001)

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("out"): return []
	tree = Engine.get_main_loop(); Settings.data["gfx/preset"] = a.get("q", "medium"); Settings.data["gfx/vsync"] = false; Settings.data["audio/voices"] = false
	await tree.process_frame; main = load("res://core/main.tscn").instantiate(); tree.root.add_child(main); Sim.set_process(false)
	menu = main.mods.menu; inq = main.mods.inquiry; inq.set_process(false); inq.stage.set_process(false)
	Game.config.title = "Evening rush"
	var warp := float(a.get("warm", "120")); run_until(func(): return Sim.time > warp, 900.0)
	print("ready at ", Time.get_ticks_msec() / 1000)
	var w: Node = main.mods.get("world")
	for what in a.get("do", "page").split(","):
		match what:
			"page": await _page()
			"debrief": await _debrief()
	return []

func _cross() -> void:
	for x in Sim.aircraft.duplicate(): if not x.phase in [P.PARKED, P.TAXI_OUT, P.ARRIVED] : Sim.remove_aircraft(x)
	Game.staffing[&"TWR"] = "PLAYER"
	var f := StageT.on_final("MBA77", "A321", "27L", 4.0, {"airline": "MBA"}); var c := StageT.at_crossing("HBL4331", "E190"); c.airline = "HBL"
	var done := [false, false]; var out := float(a.get("cross", "0.3")); var hit := [false]
	var h := func(_a, _b, _p): hit[0] = true
	Bus.crash.connect(h)
	var t0: float = Sim.time; var near := [INF]
	run_until(func(): return hit[0], 130.0, func():
		if Sim.time > t0 + 3.0 and not done[0]: done[0] = true; StageT.cmd(f, {"t": "LAND", "runway": "27L"})
		if not done[1] and -Airport.rwy_local("27L", f.pos).x < out * 1852.0: done[1] = true; StageT.cmd(c, {"t": "CROSS", "runway": "09R/27L"})
		var d := f.pos.distance_to(c.pos)
		if done[1] and d > near[0] + 0.5 and near[0] < 200.0 and not hit[0]: Sim.crash(f, c)
		near[0] = minf(near[0], d))
	Bus.crash.disconnect(h); print("met: ", hit[0], " nearest ", near[0], " at ", Sim.time)

func _page() -> void:
	_cross(); inq._go_dark(); await tree.process_frame; await tree.process_frame
	inq._line1.modulate.a = 1.0; inq._line2.modulate.a = 1.0
	if a.has("dark"): await snap("dark")
	inq._black.visible = false; inq._phase = inq.PAGE; inq._c = 9.0; inq.page.begin()
	print("steps: ", inq.finding.chain.map(func(c): return "%s %s" % [c.clock, c.text]))
	var m: float = inq.finding.t; var st = inq.stage
	tree.root.scaling_3d_scale = 0.12
	for k in 10: await tree.process_frame
	tree.root.scaling_3d_scale = 1.0
	for s in a.get("at", "guided:-4").split(","):
		var q: PackedStringArray = s.split(":")
		if q[0].begins_with("+"): inq.page.show_finding(); inq.page._open = 1.0; inq.page._layout()
		at(m + float(q[1]), q[0].trim_prefix("+"))
		if q.size() > 2: inq.page._scroll.scroll_vertical = int(q[2])
		if st.track(st.a) != null:
			for e in inq.finding.record.events: if e.kind == "radio" and e.t <= st.t and e.t > st.t - 4.0 and e.ids.has(st.a): inq.page.over.say(e.cs if e.from == "PILOT" else "You, Tower", e.text, 60.0, e.from != "PILOT")
		await snap("page_%s_%s%s" % [q[0].trim_prefix("+"), q[1].trim_prefix("-"), "_f" if q[0].begins_with("+") else ""] + ("_" + q[2] if q.size() > 2 else ""))

func _debrief() -> void:
	Game.staffing[&"TWR"] = "PLAYER"
	Game.end_shift(); await tree.process_frame
	var rep: Dictionary = menu._report
	print(rep.get("counts")); print("clips: ", inq.recorder.clips.map(func(c): return "%s %s %.0f" % [c.kind, c.title, c.score]))
	menu.page.modulate.a = 1.0
	var d = menu.page.get_child(0); d.set_process(false)
	for i in 14: d._process(0.1)
	tree.root.scaling_3d_scale = 0.12
	for k in 10: await tree.process_frame
	tree.root.scaling_3d_scale = 1.0
	for i in 30: d._process(0.1)
	for s in a.get("clip", "9").split(","):
		inq.stage.seek(inq.stage.t0 + float(s)); inq.stage._process(0.05); menu.page.modulate.a = 1.0
		await snap("debrief_" + s)
