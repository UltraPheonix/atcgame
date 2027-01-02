extends RefCounted
## Free play on the small island: from its page on the start page into the chair, whole days with few and with many planes, no money anywhere, the bed, the next morning, home, and on again from a file of its own.
var tree: SceneTree
var bad: Array[String] = []
const DIR := "user://test_free_"
func ok(c: bool, what: String) -> void: if not c: bad.append(what)
func _wait(s: float) -> void: for i in int(s * 60.0): await tree.process_frame
var words: Array = []                    ## every text the two screens, the book and the diary write

func _heard(_ci: CanvasItem, _p: Vector2, _w: float, _s: int, s: String, full: String) -> void:
	if s != full: ok(false, "cut: '%s' to '%s'" % [full, s])

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	if "--days" in OS.get_cmdline_user_args(): _days(); return bad
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world,tower,player,hud,menu"}; tree.root.add_child(main); await _wait(0.3); var menu: Node = Game.main.mods.menu
	# the way there: both pages lead to each other
	menu.show_page("setup"); await _wait(0.1); _touch(menu, "Small island"); await _wait(0.2); ok(menu._page_name == "island", "the big page leads to the island: " + menu._page_name)
	_touch(menu, "Big airport"); await _wait(0.2); ok(menu._page_name == "setup", "and back: " + menu._page_name); _touch(menu, "Small island"); await _wait(0.2); _touch(menu, "Many"); _touch(menu, "Rain"); _touch(menu, "Emergencies"); ok(menu._isle.planes == 2 and menu._isle.weather == "rain" and not menu._isle.trouble, "the choices are kept: %s" % menu._isle)
	menu._isle.hour = 15.0; var firm_before := SmallStation.saved()
	var m := SmallMode.play(menu._isle, 5, DIR); await _wait(0.4); var st := m.station; var f := st.field
	ok(Game.state == Game.State.SHIFT and st.carefree and st.days and m.guide == null, "he is at work on the island, without a first day"); ok(absf(f.t / 3600.0 - 15.0) < 0.02 and st.sky == "rain" and Sim.wx.precip == "rain", "at the hour and in the weather he chose: %.2f %s %s" % [f.t / 3600.0, st.sky, Sim.wx.precip]); ok("isl_radar" in f.built and "isl_hangar" in f.built, "everything stands")
	# no money on any screen
	var lp: SmallLaptop = m.place.room.panels["small_laptop"].content; ok(lp.keys() == SmallLaptop.FREE_KEYS, "the laptop has four pages")
	for p: String in lp.keys(): lp.open(p); await _wait(0.15); ok(lp.page == p, "the page opens: " + p)
	for k in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F7]: lp.key(k); ok(lp.page in lp.keys(), "no key leads to the bank: " + lp.page)
	Game.set_paused(true); await _wait(0.3); ok(_has(menu, "Leave") and not _has(menu, "End shift"), "the pause offers to leave"); Game.set_paused(false); await _wait(0.1)
	# the evening: nobody in the air, to bed, the diary, the next morning
	_work(st); ok(f.over(), "the day is over: %s" % SmallField.clock(f.t)); ok(f.moves.size() > 8, "many came: %d" % f.moves.size()); Game.player.stand_up(); await _wait(0.5)
	m.lie_down(); ok(m.night != null, "he lies down: " + st.why_awake()); await _wait(4.5); ok(m.night.open and st.co.s.day == 2, "the diary is open on the second day"); ok(not m.night.words().any(func(q: Array) -> bool: return "$" in str(q[0]) or "bank" in str(q[0]).to_lower()), "the diary counts no money: %s" % [m.night.words()])
	var e := InputEventKey.new(); e.keycode = KEY_SPACE; e.pressed = true; m.night._input(e); await _wait(2.5); ok(f.t < 7.1 * 3600.0 and not f.plan.is_empty() and st.co.s.loans.is_empty(), "a new morning with new planes: %s" % SmallField.clock(f.t))
	# home, and on again; the company knows nothing of it
	Game.end_shift(); await _wait(0.4); ok(Game.state == Game.State.MENU and SmallStation.saved(DIR).get("day", 0) == 2, "the file has the second day: %s" % SmallStation.saved(DIR)); ok(SmallStation.saved() == firm_before, "the company is as it was")
	var n := SmallMode.company(false, 0, DIR); await _wait(0.4); ok(n != null and n.station.carefree and n.station.co.s.day == 2 and n.guide == null, "and on again, still free"); Game.end_shift(); await _wait(0.3)
	preload("res://career/save_file.gd").erase(DIR, 1); main.queue_free(); await _wait(0.1); return bad

func _touch(menu: Node, t: String) -> void:
	for b: Node in menu.page.find_children("*", "", true, false): if b is UiKit.Btn and b.text == t and not b.is_queued_for_deletion(): b.pressed.emit(); return
	ok(false, "no button '%s' on page %s" % [t, menu._page_name])
func _has(menu: Node, t: String) -> bool: return menu.page.find_children("*", "", true, false).any(func(b: Node) -> bool: return b is Control and b.has_signal("pressed") and not b is UiKit.Btn and t in [b.get("title"), b.get("text"), b.get("caption"), b.get("t")])
func _work(st: SmallStation) -> void:
	var me := SmallPlayer.new(st.field); var n := 0
	while not st.field.over() and n < 60 * 60 * 30:
		n += 1
		if st.can_wait() and me.wait <= 0.0: st.wait(); st._pass(0.1); me.wait = 0.0
		else: st.passing = false; me.step(0.1)
		if st.field.dark(): st.field.lamps = true
	st.passing = false; for i in 1200: me.step(0.1)
	for q: String in me.faults: ok(false, q)

## Whole days without a picture: every amount of planes, every start, several days in a row.
func _days() -> void:
	for o: Dictionary in [{"planes": 0, "weather": "clear", "hour": 7.0, "full": false}, {"planes": 1, "weather": "mist", "hour": 9.0}, {"planes": 2, "weather": "fair", "hour": 7.0}, {"planes": 2, "weather": "overcast", "hour": 18.75, "trouble": false}]:
		var st := SmallStation.new(); tree.root.add_child(st); st.set_process(false); st.open_free(o, 11, DIR); var per := []
		for d in 2:
			_work(st); var f := st.field; ok(f.over(), "%s: day %d ends, %s" % [o, d + 1, SmallField.clock(f.t)]); ok(f.marks.close <= int(o.planes == 2) * 2, "%s: day %d is safe: %d" % [o, d + 1, f.marks.close]); var late := f.moves.filter(func(q: Dictionary) -> bool: return not q.on_time).size()
			per.append("%d planes, %d late, %s" % [f.moves.size(), late, st.sky]); ok(st.why_awake() == "", "%s: he can sleep: %s" % [o, st.why_awake()]); ok(f.moves.size() >= (4 if o.hour > 18.0 and d == 0 else 9), "%s: day %d has planes: %d" % [o, d + 1, f.moves.size()])
			var out := st.close_day(); ok(out.get("free", false) and out.bank.is_empty() and out.contracts.is_empty(), "no bank in the diary"); ok(st.co.s.cash == 100000 and st.co.s.equipment.radio.condition == 100.0, "nothing is missing and nothing wears out")
		print("  ", o, " -> ", per); st.queue_free()
	preload("res://career/save_file.gd").erase(DIR, 1)
