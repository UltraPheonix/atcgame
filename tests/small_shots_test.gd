extends RefCounted
## Pictures of the screens of the small tower with real work behind them.   --out=DIR --only=field,mail --min=38 --seed=7
var tree: SceneTree
func run() -> Array:
	var a := {"out": "user://", "min": "38", "seed": "7", "only": ""}; tree = Engine.get_main_loop()
	for s in OS.get_cmdline_user_args(): if s.begins_with("--"): a[s.substr(2).get_slice("=", 0)] = s.get_slice("=", 1)
	await tree.process_frame; var st := SmallStation.new(); st.running = false; tree.root.add_child(st); st.begin(int(a.seed)); var p := SmallPlayer.new(st.field)
	for i in int(float(a.min) * 600.0): p.step()
	for i in 30000:          # then a full moment, and nobody at the desk for a while
		if st.field.planes.filter(func(q: SmallPlane) -> bool: return q.alt > 5.0).size() >= 3: break
		p.step()
	for i in 1400:
		st.field.step(0.1)
		if st.field.waiting().size() >= 4: break
	var f := st.field; var w := f.waiting(); print("waiting: ", w.map(func(q: Dictionary) -> String: return q.id + " " + q.what)); print(p.faults)
	var vp := SubViewport.new(); vp.size = Vector2i(1280, 960); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(vp); var bad := []
	var tw := TowerPc.new(); tw.st = st; tw.size = vp.size; vp.add_child(tw); var lp := SmallLaptop.new(); lp.st = st; lp.size = vp.size; lp.visible = false; vp.add_child(lp)
	var land := ""; for q: SmallPlane in f.planes: if q.phase in [&"downwind", &"base", &"final"]: land = q.cs
	if land == "" and not w.is_empty(): land = w[0].id
	var jobs := [["field", func() -> void: tw.page = "Field"; tw.chosen = ""], ["ask", func() -> void: tw.choose(land)], ["air", func() -> void: tw.chosen = ""; tw.page = "Air"], ["plans", func() -> void: tw.page = "Plans"]]
	for k: String in ["Menu", "Mail", "Money", "Bank", "Build", "Weather", "Planes", "Repairs"]: jobs.append([k.to_lower(), func() -> void: tw.visible = false; lp.visible = true; lp.open(k)])
	jobs.append(["start", func() -> void: tw.visible = false; lp.visible = true; lp.boot = 5.6])
	for j: Array in jobs:
		if a.only != "" and not j[0] in a.only.split(","): continue
		j[1].call(); tw.queue_redraw(); lp.queue_redraw()
		for i in 4: await tree.process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%s.png" % [a.out, j[0]]); var n: OldKit = tw if tw.visible else lp
		for s in n.out_of_place: bad.append("%s: does not fit: %s" % [j[0], s])
	return bad
