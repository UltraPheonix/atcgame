extends RefCounted
## "Your first shift" from the first card to the last, played by somebody who does what the cards say, slowly, and once by somebody who does nothing.
var out := []
var tree: SceneTree
func ok(b: bool, what: String) -> void:
	if not b: out.append(what)
func frames(n := 3) -> void:
	for i in n: await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var had: Dictionary = Settings.data.duplicate(true); Settings.data["game/tutorial_done"] = false
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); await frames(6); var menu = main.mods.menu; var hud = main.mods.hud
	for lazy in [false, true]:
		menu._launch(menu.SCENARIOS[0]); await frames(2); Sim.running = false
		var tut = hud.tutorial; ok(tut != null, "no guide appears"); if tut == null: break
		if not lazy: await corner(hud, tut)
		if lazy: await idle(tut)
		else: await walk(tut)
		Game.to_menu(); await frames(2)
	Settings.data = had; Settings.save_file(); main.queue_free(); await frames(3)
	return out

## The card, the supervisor's tip and what the pilot says share the lower left: nothing may lie on anything else, standing and leaning over the command screen.
func corner(hud, tut) -> void:
	var was := tree.root.size; tree.root.size = Vector2i(1600, 900); var seen := []; Radio.stop_all()
	UiKit.spy = func(ci, p, w, s, t, full): seen.append([ci, Rect2(p.x, p.y - s * 0.8, w, s), t, full])
	for desk in [false, true]:
		if desk: Game.player.focus_panel("command_twr")
		for i in 6: hud.toasts.clear(); hud.lines.clear(); await frames(1)
		hud.tip = {"title": "Supervisor", "body": "Clear of the runways: Ground takes it from here, send it on before the next landing.", "say": "Meridian 214, contact Ground 121.9.", "t": 60.0}
		hud.lines = [{"msg": {"from": "PILOT", "pos": &"TWR", "callsign": "MBA214", "text": "Number two, follow the Boeing 737 on a three mile final, runway 27R, cleared to land, Meridian 214 heavy, and we have the traffic in sight."}, "t": 60.0}]
		hud.toast("The main breaker will not hold: no electricity arrives. Pull the isolator to On first, it is on the left.", "warn")
		seen.clear(); await frames(3); var last := {}
		for x in seen: if x[0] == hud.view or x[0] == tut: last[str(x[0].get_instance_id()) + x[2] + str(x[1])] = x
		var l: Array = last.values(); ok(l.size() > 8, "only %d texts are drawn" % l.size()); var where := "leaning over the screen" if desk else "standing"
		for i in l.size():
			ok(l[i][2] == l[i][3], "%s: '%s' is cut to '%s'" % [where, l[i][3], l[i][2]])
			for j in range(i + 1, l.size()): if (l[i][1] as Rect2).grow(-1.0).intersects(l[j][1]): out.append("%s: '%s' and '%s' lie on top of each other" % [where, l[i][2].left(40), l[j][2].left(40)])
		var card: Rect2 = tut.get("card") if tut.get("card") != null else Rect2(18, tut.size.y - 176.0, 432, 146)
		for x in l: if x[0] == hud.view: ok(not card.grow(-4.0).intersects(x[1]), "%s: '%s' is behind the card" % [where, x[2].left(50)])
	UiKit.spy = Callable(); hud.tip = {}; hud.lines = []; hud.toasts = []; Game.player.unfocus(); tree.root.size = was; await frames(2)

## Somebody who does not touch a thing: the cards must not tick themselves.
func idle(tut) -> void:
	tut._turned = 200.0; tut._from = Vector3(900, 0, 0); tut.seen.focus = "x"
	var done := []
	for k in 6000:
		Sim.step(0.1); tut._process(0.1)
		if tut.i >= 3 and not done.has(tut.i): done.append(tut.i)
	ok(tut.i <= 3 and Game.selected == null, "nobody touched anything, and the guide is at '%s'" % tut.steps[mini(tut.i, tut.steps.size() - 1)].title)
	var given: Array = tut.seen.keys().filter(func(k): return str(k) in ["CONTACT", "to_ground", "to_approach"]); ok(given.is_empty(), "the other desks sent planes on, and the guide thinks it was the player: %s" % [given])

func walk(tut) -> void:
	var at := {}; var last := -1; var wait := 0.0; var first_plane := -1.0; var tw: Vector3 = Game.player.global_position
	while Sim.time < 1500.0:
		Sim.step(0.1)
		if not is_instance_valid(tut) or tut.is_queued_for_deletion(): break
		tut._process(0.1); wait -= 0.1
		if first_plane < 0.0 and not Sim.aircraft.is_empty(): first_plane = Sim.time
		if tut.i != last: last = tut.i; at[last] = roundi(Sim.time); wait = 12.0       # reading takes a while
		if tut.i >= tut.steps.size(): break
		match tut.i:
			0: tut._turned += 2.0
			1: if wait < 0.0: Game.player.global_position = tw + Vector3(3, 0, 0)
			2: if wait < 0.0: Bus.player_focus_changed.emit("asde_twr"); Bus.player_focus_changed.emit("")
			_:
				if wait > 0.0 or Radio.busy(&"TWR") or Radio.queue_len(&"TWR") > 0: continue
				var s: Dictionary = Sim.ai.suggest(&"TWR")
				if tut.i == 3:
					if not tut._mine().is_empty(): Game.select(tut._mine()[0])
				elif not s.is_empty(): Game.select(s.ac); Radio.transmit(&"TWR", s.ac, s.cmds); wait = 14.0
	print("  cards begin at (s): ", at, " landed ", Sim.landed, " departed ", Sim.departed, " go-arounds ", Sim.go_arounds)
	ok(first_plane >= 0.0, "not a single aircraft in the first shift")
	ok(at.size() >= 12 and (not is_instance_valid(tut) or tut.is_queued_for_deletion() or tut.i >= tut.steps.size()), "the guide stops at card %d of 12: %s" % [last + 1, tut.steps[last].title if is_instance_valid(tut) and last < tut.steps.size() else ""])
	ok(Sim.time < 1300.0, "it takes %d minutes, the shift has 25" % roundi(Sim.time / 60.0)); ok(Sim.go_arounds == 0, "%d go-arounds although every card was followed" % Sim.go_arounds)
	ok(Settings.get_v("game/tutorial_done"), "it is not ticked off in the menu")
	await frames(2)
