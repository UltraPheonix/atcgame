extends RefCounted
## Pictures of the screens of the small tower with real work behind them.   --out=DIR --only=field,mail --min=38 --seed=7   --days=2 --free: after two days of free play
var tree: SceneTree
func run() -> Array:
	var a := {"out": "user://", "min": "38", "seed": "7", "only": ""}; tree = Engine.get_main_loop()
	for s in OS.get_cmdline_user_args(): if s.begins_with("--"): a[s.substr(2).get_slice("=", 0)] = s.get_slice("=", 1)
	await tree.process_frame; var st := SmallStation.new(); st.running = false; tree.root.add_child(st); var life: bool = a.has("days")
	if life:                 # a company that has lived some days: what it can pay is built, and its letters are real
		st.running = true; Game.state = Game.State.SHIFT; st.set_process(false); if a.has("free"): st.open_free({"planes": 2}, int(a.seed), "user://shots_free_")
		else: st.found(int(a.seed), "user://shots_")
		for day in int(a.days): _day(st)
		_office(st)
	else: st.begin(int(a.seed))
	var p := SmallPlayer.new(st.field); if life: while st.field.t < float(a.get("hour", "9")) * 3600.0 and not st.field.over(): _step(st, p)
	if a.has("quiet"): while not st.can_wait(): _step(st, p)
	for i in int(float(a.min) * 600.0) if not life else 0: p.step()
	for i in 30000 if not a.has("quiet") else 0:          # then a full moment, and nobody at the desk for a while
		if st.field.planes.filter(func(q: SmallPlane) -> bool: return q.alt > 5.0).size() >= 3: break
		p.step()
	for i in 1400 if not a.has("quiet") else 0:
		st.field.step(0.1)
		if st.field.waiting().size() >= 4: break
	st.passing = false; var f := st.field; var w := f.waiting(); print("waiting: ", w.map(func(q: Dictionary) -> String: return q.id + " " + q.what)); print(p.faults)
	var vp := SubViewport.new(); vp.size = Vector2i(1280, 960); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(vp); var bad := []
	var tw := TowerPc.new(); tw.st = st; tw.size = vp.size; vp.add_child(tw); var lp := SmallLaptop.new(); lp.st = st; lp.size = vp.size; lp.visible = false; vp.add_child(lp)
	var land := ""; for q: SmallPlane in f.planes: if q.phase in [&"downwind", &"base", &"final"]: land = q.cs
	if land == "" and not w.is_empty(): land = w[0].id
	var jobs := [["field", func() -> void: tw.page = "Field"; tw.chosen = ""], ["ask", func() -> void: tw.choose(land)], ["air", func() -> void: tw.chosen = ""; tw.page = "Air"], ["plans", func() -> void: tw.page = "Plans"]]
	var bk := SmallBook.new(); bk.st = st; bk.size = vp.size; bk.size.y = 480.0 / 1344.0 * 1280.0; bk.visible = false; vp.add_child(bk)
	for k: String in lp.keys(): jobs.append([k.to_lower(), func() -> void: tw.visible = false; lp.visible = true; lp.open(k)])
	jobs.append(["start", func() -> void: tw.visible = false; lp.visible = true; lp.boot = 5.6])
	jobs.append(["book", func() -> void: lp.visible = false; tw.visible = false; bk.visible = true])
	for j: Array in jobs:
		if a.only != "" and not j[0] in a.only.split(","): continue
		j[1].call(); tw.queue_redraw(); lp.queue_redraw()
		for i in 4: await tree.process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%s.png" % [a.out, j[0]]); var n: OldKit = tw if tw.visible else lp
		for s in n.out_of_place: bad.append("%s: does not fit: %s" % [j[0], s])
	return bad

func _step(st: SmallStation, p: SmallPlayer) -> void:
	if st.can_wait() and p.wait <= 0.0: st.wait(); st._pass(0.1); p.wait = 0.0
	else: st.passing = false; p.step(0.1)
	if st.field.dark(): st.field.lamps = true
func _day(st: SmallStation) -> void:
	_office(st); var p := SmallPlayer.new(st.field)
	while not st.field.over(): _step(st, p)
	st.close_day()
func _office(st: SmallStation) -> void:
	for o: Dictionary in st.co.s.offers.duplicate(): st.co.contracts.answer(int(o.id), "accept")
	for g: Dictionary in st.co.growth.list(): if g.status == "open" and st.co.s.cash > g.price + 900: st.co.growth.start(g.id)
