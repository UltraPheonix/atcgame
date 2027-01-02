extends RefCounted
## Boss mode the way a player goes through it: from the first page of the menu into the chair, the ten minutes with Grace, a pause, the way home with the report, the next evening,
## the menu again and "Continue"; and the other way in, by sitting down at the desk in an ordinary free game. Everything through the real menu, the real player and the real file.
var fails := []; var tree: SceneTree; var main: Node3D; var menu: Node
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func frames(n: int) -> void: for i in n: await tree.physics_frame
func btn(text: String) -> BaseButton:
	for x: Node in menu.page.find_children("*", "BaseButton", true, false): if not x.is_queued_for_deletion() and str(x.get("text") if x.get("text") != null else x.get("title")) == text: return x
	return null
func press(text: String) -> bool:
	var x := btn(text); ok(x != null and not x.disabled, "%s page: no button '%s'" % [menu._page_name, text]); if x != null: x.pressed.emit()
	return x != null
func go(s: float) -> void:                                             ## simulated time without pictures: the traffic, the machines and the boss
	var sys: TowerSystems = main.mods.get("systems"); var air := AirportSystems.it
	for i in int(s * 10.0):
		Sim.step(0.1); if sys != null and i % 10 == 0: sys._sim_t = Sim.time; sys.advance(1.0)
		if air != null and i % 10 == 0: air._sim_t = Sim.time; air.advance(1.0)
		if BossMode.brain != null: BossMode.it.advance()
func sits() -> bool: return Game.player.seated != null and Game.player.seated.pos_id == &"BOSS"

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	var had: Dictionary = Settings.data.duplicate(true); Keep.erase(BossMode.PATH); Keep.erase(FreePlay.PATH); Settings.set_v("boss/taught", false); Settings.set_v("boss/level", "normal")
	main = load("res://core/main.gd").new(); tree.root.add_child(main); for m in ["world", "airfield", "aircraft", "hud", "composer"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; for i in 6: await tree.process_frame
	menu = main.mods.get("menu"); ok(menu != null, "no menu"); if menu == null: return fails
	await _from_the_menu(); await _grace(); await _home_and_back(); await _sit_down()
	Game.to_menu(); Settings.data = had; Settings.save() if Settings.has_method("save") else null; Keep.erase(BossMode.PATH); Keep.erase(FreePlay.PATH); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return fails

func _from_the_menu() -> void:
	menu.show_page("title"); await tree.process_frame; if not press("Free play"): return
	await tree.process_frame; if not press("Boss table"): return
	await tree.process_frame; ok(menu._page_name == "boss", "the strip opens the page " + menu._page_name); ok(btn("Continue") == null, "Continue without a saved evening")
	var show: BaseButton = btn("Grace shows me the desk"); ok(show != null and show.on, "a new boss is not offered the lesson"); press("Hard"); press("Normal"); press("Sit down at the desk"); await frames(200); var b := BossMode.brain
	ok(b != null and Game.state == Game.State.SHIFT, "the desk does not open"); if b == null: return
	ok(b.level == "normal" and b.lesson.on, "level %s, lesson %s" % [b.level, b.lesson.on]); ok(BossMode.mine(), "it is no boss airport"); ok(sits(), "he does not sit at the desk: %s" % Game.player.seated); ok(DayCurve.on(Sim.cfg), "the evening ends by itself"); for p in Airport.POSITIONS: ok(not Game.is_player(p), "%s is left to the player" % p)
	print("  from the menu: at the desk, level %s, %s" % [b.level, UiKit.clock(Sim.hour)])

## The first ten minutes, by somebody who does what Grace asks, with the controls of the desk
func _grace() -> void:
	var b := BossMode.brain; if b == null: return
	var d := BossDeskTop.it; var h := d.hand; var l := b.lesson; var t0 := b.time; var seen := []; var most := 0; var last := -1
	Sim.running = false
	while l.on and b.time - t0 < 900.0:
		go(4.0); await tree.process_frame; if not l.on: break
		if l.at < 0 or l.at >= l.STEPS.size(): continue
		var id: String = l.STEPS[l.at].id; if l.at != last: last = l.at; seen.append(id); most = maxi(most, b.incidents.list.size()); ok(l.text != "", "%s: she says nothing" % id)
		if not l.help.is_empty(): var x: Control = PanelScreen.make_content("boss_" + l.help[0]); x.size = Vector2(PanelRegistry.P["boss_" + l.help[0]].res); Engine.get_main_loop().root.add_child(x); await tree.process_frame; ok(x is BossPanel, "%s: there is no screen %s" % [id, l.help]); x.queue_free()
		match id:
			"first", "second": h.take("incident", b.incidents.list[-1].id); for o: Dictionary in h.orders(): if o.ok: h.order(o.id); h.order(o.id); break
			"phone": if not b.phones.waiting().is_empty(): h.pick_up(b.phones.waiting()[0].id); await tree.process_frame; if not b.decisions.is_empty(): b.answer(b.decisions[0].id, b.decisions[0].options[0].id)
			"tired": var r: Array = b.staff.reserves("TWR").filter(func(c: Dictionary) -> bool: return c.desk == ""); h.take("person", "walter"); for n in 2: h._break_person()
			"gate": for v: String in h.planes(): if b.gates.visit(v).clash != "": h.take("plane", v); for n in 2: h._move(false)
			"talk": h.talk_to("ingrid"); b.talk.speak("ingrid", b.talk.can("ingrid")[0].id)
	print("  Grace: %s, the boss did %s himself, %.0f minutes, at most %d open" % [seen, l.done, (b.time - t0) / 60.0, most]); ok(not l.on, "the lesson does not end"); ok(b.time - t0 < 660.0, "it takes %.0f minutes" % ((b.time - t0) / 60.0)); ok(l.done.size() >= 5, "only %s count as done" % [l.done]); ok(bool(Settings.get_v("boss/taught")), "he has to do it again tomorrow")

func _opened(b: BossBrain) -> Array: var l: Array = b.incidents.list.filter(func(i: Dictionary) -> bool: return i._k.src != "plane" and i.kind != "flat_tyre").map(func(i: Dictionary) -> String: return "%02d %s %d" % [i.n, i.kind, i.stage]); l.sort(); return l
func _picture(b: BossBrain) -> Dictionary: return {"open": _opened(b), "seat": b.staff.seat.duplicate(), "trust": b.trust.given().map(func(r: Dictionary) -> String: return r.id), "money": b.upkeep.spent, "minds": [b.incidents.minds.tally.values().map(func(n: Variant) -> int: return int(n)), b.incidents.minds.mem.size(), b.incidents.minds.used.size(), b.incidents.minds.given.map(func(g: Dictionary) -> String: return g.who + g.state)] if b.incidents.minds != null else ["nobody remembers anything"], "count": b.after.count.duplicate(), "after": b.after.list.map(func(a: Dictionary) -> String: return a.title), "faith": b.phones.trust.duplicate(), "slots": b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.state in ["planned", "walking", "working"]).size(), "closed": Sim.closed_runways.has("09L/27R")}
func _home_and_back() -> void:
	var b := BossMode.brain; if b == null: return
	Sim.running = false; go(900.0); b.runways.close("09L/27R", 60, "Closed by the boss", true); b.after.add({"id": 0, "place": "", "ending": "bad"}, "Late planes", "Test", 60.0, ["late:4"]); b.upkeep.plan("lifts", b.time + 3600.0, "", true); b.incidents.minds.promise("walter", "break", 1200.0); b.incidents.minds.remember("olav", {"what": "refused"}); await tree.process_frame; var was := _picture(b); var hour := Sim.hour; ok(b.incidents.list.size() > 0, "nothing is open after a quarter of an hour")
	Game.set_paused(true); await tree.process_frame; ok(menu._page_name == "pause", "Escape shows " + menu._page_name); Game.set_paused(false); await tree.process_frame; ok(Game.free.save_now() == "", "it cannot be saved: %s" % Game.free.save_now())
	Game.to_menu(); await frames(4); ok(BossMode.brain == null, "the brain works on in the menu"); ok(FileAccess.file_exists(BossMode.PATH) and not FileAccess.file_exists(FreePlay.PATH), "the evening is in the wrong file"); menu.show_page("boss"); await tree.process_frame; var c := btn("Continue"); ok(c != null, "nothing to continue"); if c == null: return
	print("  Continue: ", c.note); press("Continue"); await frames(30); b = BossMode.brain; ok(b != null, "it does not go on"); if b == null: return
	Sim.running = false; var now := _picture(b); for k: String in was: ok(str(was[k]) == str(now[k]) or k == "money" and absf(was.money - now.money) < 0.5 or k == "faith" and absf(was.faith.center - now.faith.center) < 1.0, "%s was %s and is %s" % [k, was[k], now[k]])
	ok(absf(Sim.hour - hour) < 0.05, "it is %s and not %s" % [UiKit.clock(Sim.hour), UiKit.clock(hour)]); await frames(200); ok(sits(), "after Continue he does not sit at the desk")
	# home: the report, and tomorrow
	Game.set_paused(true); await tree.process_frame; menu.show_page("home"); await tree.process_frame; var f := BossMenu.facts(); ok(f.count == b.after.count and f.landed >= 0, "the report: %s" % f); ok(btn("Stay at the desk") != null, "no way back from the report"); var ways: Array = Game.free.returns(); ok(ways.size() > 0, "one cannot come back")
	Sim.running = true; press(ways[0].text); await frames(20); ok(BossMode.brain != null and Game.state == Game.State.SHIFT, "the next day has no boss"); if BossMode.brain != null: Sim.running = false; ok(absf(fposmod(Sim.hour - float(ways[0].hour) + 12.0, 24.0) - 12.0) < 0.1, "he comes back at %s" % UiKit.clock(Sim.hour)); go(300.0); print("  the next time: %s, %d open, trust given %s" % [FreePlay.when_words(Game.free.day(), Sim.hour), BossMode.brain.incidents.list.size(), BossMode.brain.trust.given().size()])
	Game.to_menu(); await frames(4)

func _sit_down() -> void:
	Game.free.open({"day": Almanac.start_day("autumn"), "hour": 9.0, "weather": "fair", "traffic": 0.5, "events": false, "day_speed": 1.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}); await frames(20); ok(BossMode.brain == null, "an ordinary free game has a boss"); ok(not BossMode.mine(), "it lives in the file of the boss")
	var p := Game.player; p.go_to_position(&"BOSS"); await frames(110); p.sit(Game.tower.chairs[&"BOSS"]); await frames(120); ok(BossMode.brain != null, "sitting down at the desk does nothing"); ok(not Game.is_player(&"TWR"), "Tower is empty while he sits here"); if BossMode.brain == null: return
	ok(not BossMode.brain.lesson.on, "Grace explains it again"); Sim.running = false; go(420.0); ok(BossMode.brain.incidents.list.size() + BossMode.brain.incidents.done.size() > 0, "nothing happens at the desk"); Game.set_paused(true); await tree.process_frame; menu.show_page("pause"); await tree.process_frame
	press("Give the desk to Grace"); await tree.process_frame; ok(BossMode.brain == null, "he is still the boss"); ok(btn("Give the desk to Grace") == null, "it is offered twice"); Game.set_paused(false); await frames(6); ok(Game.free.save_now() == "" and FileAccess.file_exists(FreePlay.PATH), "the free game is not saved in its own file")
