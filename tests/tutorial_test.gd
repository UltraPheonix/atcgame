extends RefCounted
## "Your first shift", played by somebody who reads every card slowly and does exactly what it says, with the keys that it names, and once by somebody who does nothing.
## Measured: when the first pilot calls, when the first plane lands, and how long the player ever has nothing to do in the first eight minutes.
const READ := 5.0                  ## s that a new player needs for one card
const FIRST_CALL := 20.0
const FIRST_LANDING := 120.0
const NEXT_JOB := 40.0
const IDLE := 45.0
var out := []
var tree: SceneTree
func ok(b: bool, what: String) -> void:
	if not b and not out.has(what): out.append(what)
func frames(n := 3) -> void:
	for i in n: await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var had: Dictionary = Settings.data.duplicate(true); Settings.data["game/tutorial_done"] = false; Settings.data["game/help"] = "trainee"
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); await frames(6); var menu = main.mods.menu; var hud = main.mods.hud
	for lazy in [false, true]:
		menu._launch(menu.SCENARIOS[0]); await frames(3); Sim.running = false
		var tut = hud.tutorial; ok(tut != null, "no guide appears"); if tut == null: break
		ok(Game.player.seated != null and Game.player.seated.pos_id == &"TWR", "the player does not sit at the Tower desk")
		if not lazy: await corner(hud, tut)
		if lazy: idle(tut)
		else: await play(tut)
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
		var card: Rect2 = tut.card
		for x in l: if x[0] == hud.view: ok(not card.grow(-4.0).intersects(x[1]), "%s: '%s' is behind the card" % [where, x[2].left(50)])
	UiKit.spy = Callable(); hud.tip = {}; hud.lines = []; hud.toasts = []; Game.player.unfocus(); tut.learnt.clear(); tree.root.size = was; await frames(2)

func step(tut) -> void: Sim.step(0.1); tut._process(0.1); if tut.brain() != null: tut.brain()._process(0.1)

## Somebody who does not touch a thing: no card ticks itself, nobody crashes, and the first planes land all the same.
func idle(tut) -> void:
	for k in 6000: step(tut); if not is_instance_valid(tut) or tut.is_queued_for_deletion(): break
	ok(is_instance_valid(tut) and not tut.is_queued_for_deletion(), "the guide went away although nobody did anything"); if not is_instance_valid(tut): return
	ok(tut.learnt.is_empty(), "nobody touched anything, and the guide thinks these are learnt: %s" % [tut.learnt.keys()]); ok(Game.selected == null, "a plane is chosen by itself")
	ok(Sim.landed >= 2, "without help from the player %d planes land in ten minutes" % Sim.landed); ok(Sim.go_arounds == 0, "%d go-arounds while the supervisor should help" % Sim.go_arounds); ok(not Sim.crashed, "a crash in the first shift")

## Does what the card says, five seconds after it says it, with the key that stands on it.
func play(tut) -> void:
	var b = tut.brain(); var first_call := -1.0; var landing := -1.0; var job := -1.0; var quiet := 0.0; var worst := 0.0; var worst_at := 0.0; var card := ""; var since := 0.0; var story := []; var done_at := -1.0; var learnt := {}
	b.desks = [Desk.new()]
	while Sim.time < 900.0:
		step(tut)
		if not is_instance_valid(tut) or tut.is_queued_for_deletion(): done_at = Sim.time; break
		var c: Dictionary = tut.card_now; if c.is_empty(): continue
		if first_call < 0.0 and Sim.aircraft.any(func(a): return a.controller == &"TWR" and a.request == &"LANDING"): first_call = Sim.time
		if landing < 0.0 and tut._landed != null: landing = Sim.time
		if landing >= 0.0 and job < 0.0 and c.has("t"): job = Sim.time
		for l in tut.learnt: if not learnt.has(l): learnt[l] = roundi(Sim.time)
		# something to do: a card that asks for a hand, or a voice on the own frequency
		if c.kind in ["wait", "watch"] and not Radio.busy(&"TWR"):
			quiet += 0.1
			if quiet > worst and Sim.time < 480.0: worst = quiet; worst_at = Sim.time - quiet
		else: quiet = 0.0
		var name_ := "%s %s %s %s" % [c.kind, c.get("t", ""), c.ac.callsign if c.has("ac") else "", c.get("key", "")]
		if name_ != card: card = name_; since = Sim.time; story.append("%4d  %-12s %s | %s | [%s] %s" % [Sim.time, c.kind, c.title, c.body, c.get("key", ""), c.get("act", "")])
		if Sim.time - since < READ: continue
		since = Sim.time
		match c.kind:
			"select": b.select_next(); ok(Game.selected == c.ac, "F brings %s and the card speaks of %s" % [Game.selected.callsign if Game.selected else "nobody", c.ac.callsign])
			"order", "undo": ok(b.type_key(KEY_BACKSPACE if c.key == "Backspace" else OS.find_keycode_from_string(c.key)), "the key %s does nothing (%s)" % [c.key, c.act])
			"send": ok(b.type_key(KEY_SPACE), "Space does not say it")
			"alone": # knows how it goes by now
				if Game.selected != c.ac or b.ac != c.ac: Game.select(c.ac)
				elif b.cmd_of(c.t).is_empty(): b.pick(c.t)
				else: b.type_key(KEY_SPACE)
			"blank": ok(false, "a blank stays open at the easiest level: %s" % c.act)
			"look": tut._turned += 100.0; tut._learn("look")
			"lean": Bus.player_focus_changed.emit("asde_twr"); Bus.player_focus_changed.emit("")
			"walk": Game.player.stand_up(); tut._stood = Game.player.global_position + Vector3(3, 0, 0); tut._up = true
			"sit": Game.player._place(Game.tower.seat_transform(&"TWR", true)); Game.player._gliding = false; Game.player.sit(Game.tower.chairs[&"TWR"])
	for s in story: print("  ", s)
	print("  first call %.0f s, first landing %.0f s, next job %.0f s later, longest time without anything to do %.0f s (from %.0f s), learnt %s, over at %.0f s; landed %d, departed %d, go-arounds %d" % [first_call, landing, job - landing, worst, worst_at, learnt, done_at, Sim.landed, Sim.departed, Sim.go_arounds])
	ok(first_call >= 0.0 and first_call <= FIRST_CALL, "the first pilot calls after %.0f s" % first_call); ok(landing >= 0.0 and landing <= FIRST_LANDING, "the first landing comes after %.0f s" % landing)
	ok(job >= 0.0 and job - landing <= NEXT_JOB, "%.0f s after the landing there is something to do" % (job - landing)); ok(worst <= IDLE, "%.0f s without anything to do, from %.0f s on" % [worst, worst_at])
	ok(learnt.size() == tut.LESSONS.size() if is_instance_valid(tut) else learnt.size() == 8, "not everything was learnt: %s" % [learnt]); ok(done_at > 0.0, "the guide never ends")
	ok(Sim.go_arounds == 0, "%d go-arounds although every card was followed" % Sim.go_arounds); ok(Settings.get_v("game/tutorial_done"), "it is not ticked off in the menu")
	await frames(2)

## Stands in for the Talk screen: the player is always near enough.
class Desk extends Node:
	var position_id := &"TWR"
	func in_reach() -> bool: return true
