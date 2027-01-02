extends RefCounted
## The company of the small tower over many days: a scripted owner lands planes, waits, builds, signs, sleeps. Money, name, file.   --days=8 --seeds=1,2 --log
var f := []
func check(ok: bool, what: String) -> void: if not ok and not what in f: f.append(what)
const DIR := "user://test_company_"
const START := 3        ## what stands on the island on the first day

func run() -> Array:
	var a := {"days": "9", "seeds": "3,8"}; for s in OS.get_cmdline_user_args(): if s.begins_with("--"): a[s.substr(2).get_slice("=", 0)] = s.get_slice("=", 1)
	await (Engine.get_main_loop() as SceneTree).process_frame; Game.state = Game.State.SHIFT
	if a.has("until"): for s: String in a.seeds.split(","): _until(int(s), int(a.until)); return f
	for s: String in a.seeds.split(","): _life(int(s), int(a.days), a.has("log"))
	if a.seeds == "3,8" or a.has("rest"): _early(); _broken()
	Game.state = Game.State.MENU; return f

func _tree(s: SmallStation) -> SmallStation: (Engine.get_main_loop() as SceneTree).root.add_child(s); s.set_process(false); return s
func _life(no: int, n: int, aloud: bool) -> void:
	var s := _tree(SmallStation.new()); s.found(no, DIR); check(s.co.s.cash == 3640 + 2600 and s.co.s.day == 1 and s.field.plan.size() > 5, "the company does not start as it should"); check(SmallStation.saved(DIR).get("day", 0) == 1, "nothing is saved at the start")
	if aloud: s.field.spoke.connect(func(l: Dictionary) -> void: print("%s %-16s %s" % [SmallField.clock(l.t, true), l.who, l.text]))
	var all := 0.0; var table := []
	for day in n:
		var me := SmallPlayer.new(s.field); var real := 0.0; var loaded := false; _office(s)
		while not s.field.over() and s.field.t < 24.0 * 3600.0:
			real += 0.1
			if s.can_wait() and me.wait <= 0.0: s.wait(); s._pass(0.1); me.wait = 0.0
			else: s.passing = false; me.step(0.1)
			if s.field.dark() and not s.field.lamps: s.field.lamps = true
			if not loaded and s.field.t > 11.3 * 3600.0 and day % 3 == 1:           # closed in the middle of the day, and opened again
				loaded = true; s.store(); var planes: int = s.field.pack().plan.size(); var t := s.field.t; var cash: int = s.co.s.cash; var moves := s.field.moves.size(); s.free(); s = _tree(SmallStation.new()); check(s.go_on(DIR), "the file cannot be opened"); check(absf(s.field.t - t) < 2.0 and s.co.s.cash == cash and s.field.moves.size() == moves and s.field.plan.size() == planes, "after opening the file something is different: %s %s %s %s" % [s.field.t - t, s.co.s.cash - cash, s.field.moves.size() - moves, s.field.plan.size() - planes]); me = SmallPlayer.new(s.field)
		check(s.field.over(), "day %d never ends: %s" % [day + 1, s.field.waiting()]); check(s.why_awake() == "" and s.still_to_come() == 0, "one cannot go to bed: " + s.why_awake()); for x in me.faults: check(false, x)
		var was: int = s.co.s.cash; var rep: float = s.co.s.reputation; var marks := s.field.marks.duplicate(); var news := s.field.news.map(func(q: Dictionary) -> String: return q.text); var at := s.field.t; var out := s.close_day(); all += real
		table.append("  day %d %s%s: %d min, %d landed %d left, %d around, over %s, in %d out %d net %d, bank %d, name %.1f -> %.1f  %s %s" % [day + 1, s.co.calendar.weather(day + 1) if day > 0 else "fair", "", real / 60.0, marks.landings, marks.takeoffs, marks.around, SmallField.clock(at), out.money.income, out.money.costs, out.money.net, s.co.s.cash, rep, s.co.s.reputation, news, out.projects.map(func(p: Dictionary) -> String: return p.id)])
		check(s.co.s.day == day + 2 and s.field.t < 7.0 * 3600.0, "the next morning does not come"); check(s.field.built.size() == s.co.s.projects_done.size(), "what was built is not there")
		var page := SmallNight.new(); page.st = s; page.out = out; check(page.words().size() > 0, "the diary is empty"); for w: Array in page.words(): check(not str(w[0]).contains("..") and str(w[0]).length() < 170, "badly written in the diary: " + str(w[0]))
		page.free()
	print("seed %d: %d min in all" % [no, all / 60.0]); for t: String in table: print(t)
	check(s.co.s.cash > 0, "a careful owner goes broke"); check(all / 60.0 / n > 20.0 and all / 60.0 / n < 75.0, "a day takes %d minutes" % (all / 60.0 / n)); s.free()

## Builds what it can pay with something left over, signs what is offered, keeps the things in order.
## How long until he can buy the big tower, when he builds the first so many projects and then saves (--until=0 builds nothing)
func _until(no: int, builds: int) -> void:
	var s := _tree(SmallStation.new()); s.found(no, DIR); var all := 0.0; var line := ""
	for day in 26:
		var me := SmallPlayer.new(s.field); _office(s, builds); var was: int = s.co.s.cash
		while not s.field.over() and s.field.t < 24.0 * 3600.0:
			all += 0.1
			if s.can_wait() and me.wait <= 0.0: s.wait(); s._pass(0.1); me.wait = 0.0
			else: s.passing = false; me.step(0.1)
			if s.field.dark() and not s.field.lamps: s.field.lamps = true
		s.close_day(); line += " %d" % (s.co.s.cash - was)
		if Places.can_buy(s.co).is_empty(): break
	print("UNTIL builds %d seed %d: day %d, %.1f h, cash %d, name %.0f, planes %d, built %d, %s | a day:%s" % [builds, no, s.co.s.day, all / 3600.0, s.co.s.cash, s.co.s.reputation, s.co.s.stats.movements, s.co.s.projects_done.size(), "can buy" if Places.can_buy(s.co).is_empty() else str(Places.can_buy(s.co)), line]); s.free(); preload("res://career/save_file.gd").erase(DIR, 1)

func _office(s: SmallStation, most := 99) -> void:
	for o: Dictionary in s.co.s.offers.duplicate(): s.co.contracts.answer(int(o.id), "accept")
	for e: Dictionary in s.co.equipment.list(): if e.model > 0 and e.condition < 45 and s.co.s.cash > e.service_price + 600: s.co.equipment.service(e.kind)
	for g: Dictionary in s.co.growth.list(): if g.status == "open" and s.co.s.cash > g.price + 900 and s.co.s.projects_done.size() + s.co.s.projects_active.size() < most + (START if most < 99 else 0): s.co.growth.start(g.id)

## To bed at noon: the others land somewhere else, and that costs the name.
func _early() -> void:
	var s := _tree(SmallStation.new()); s.found(5, DIR); var me := SmallPlayer.new(s.field); while s.field.marks.landings < 1: me.step(0.1)
	while s.why_awake() != "": me.step(0.1)
	var n := s.still_to_come(); var rep: float = s.co.s.reputation; check(n > 3, "nobody else would have come"); var out := s.close_day(); check(out.left == n and s.co.s.reputation < rep, "sleeping through the day costs nothing"); s.free()
func _broken() -> void:
	var p: String = preload("res://career/save_file.gd").path(DIR, 1); for q: String in [p, p + ".bak"]: var w := FileAccess.open(q, FileAccess.WRITE); w.store_string("{ nothing"); w.close()
	check(SmallStation.saved(DIR).is_empty(), "a damaged file is offered"); var s := _tree(SmallStation.new()); check(not s.go_on(DIR), "a damaged file is opened"); s.free(); preload("res://career/save_file.gd").erase(DIR, 1)
