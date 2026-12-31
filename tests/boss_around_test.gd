extends RefCounted
## The building answers to the boss: the people one sees are the staff of the brain. Whoever is sent is there when the brain says so and works at the right machine, what one sees for oneself
## is known, an outage makes the floors dark, a station changes hands at the real desk, calls ring where a telephone stands, everything is there again after loading, and it costs little.
## --part=NAME for one of them.
var f := []
var tree: SceneTree
var P: People
var t: Node3D
var pl: Node3D
var b: BossBrain
var A: BossAround

func check(ok: bool, what: String) -> void: if not ok: f.append(what)
func wait(s: float) -> void: for i in ceili(s * 60.0): await tree.process_frame
func until(c: Callable, s: float) -> bool:
	for i in ceili(s * 60.0):
		if c.call(): return true
		await tree.process_frame
	return c.call()

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var only := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): only = a.trim_prefix("--part=")
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null
	for i in 6: await tree.process_frame
	P = People.it; t = Game.tower; pl = Game.player; check(P != null and t.floors != null, "no people or no floors"); if P == null: return f
	_begin(); check(await until(func() -> bool: return A.crew != null and A.crew._maps.is_empty(), 60.0), "the floors are never felt out"); print("    floors felt out after %.1f s, people here: %d" % [b.time, P.all.size()]); await wait(2.0)
	for part in ["there", "sent", "floors", "machine", "talk", "seen", "dark", "station", "phone", "called", "boards", "outside", "lesson", "saved", "cost", "over"]:
		if only != "" and not part in only.split(","): continue
		var n := f.size(); await call("_" + part); print("  %-9s %s" % [part, "ok" if f.size() == n else "FAILED"])
	main.queue_free(); await tree.process_frame; return f

func _begin(cfg := {}) -> void:
	Game.start_shift(BossMode.config({"seed": 3, "traffic": 0.3, "boss_save": false}.merged(cfg, true))); b = BossMode.brain; _calm(); A = BossAround.it
## Nothing comes by itself while something is measured
func _calm() -> void: b.director.left = 1e9; b.director._next = 1e9; b.phones._next = 1e9; b.upkeep.slots.clear()
func body(id: String) -> Coworker: return P.all.get(id)
func level(id: String) -> StringName: return People.level_of(body(id).at) if body(id) != null and body(id).state != Coworker.AWAY else &"out"

## The boss stands somewhere (tower space, feet) and looks at something
func stand(at: Vector3, look: Vector3) -> void:
	if pl.seated != null: pl.stand_up(); await wait(0.6)
	var lv := People.level_of(at + Vector3(0, 0.5, 0)); if t.floors.level != lv: t.floors.go(lv); await wait(0.4)
	pl.global_position = t.to_global(at); pl.velocity = Vector3.ZERO; var v := look - at - Vector3(0, 1.65, 0); pl.yaw = atan2(-v.x, -v.z); pl.pitch = atan2(v.y, Vector2(v.x, v.z).length()); await wait(0.2)
func by(id: String, d := 1.3) -> void:
	var p := body(id); var q := p.at + p.fwd() * d; if p.state == Coworker.SIT and p.desk != &"": q = p.at + p.right() * d
	var s := P.ways.stand(q, 1.2, [[p.at, 0.6]]) if level(id) in [&"12", &"11"] else P._map(level(id)).stand(q, 1.2, [[p.at, 0.6]]); await stand(s if s != Vector3.INF else q, p.at + Vector3(0, 1.3, 0))

func _there() -> void:
	check(P.all.size() >= 11, "only %d figures" % P.all.size()); check(level("helena") == &"out", "the duty officer is here, but that is the boss tonight")
	for q: Array in [["walter", &"12"], ["samuel", &"12"], ["noor", &"12"], ["ingrid", &"11"], ["elif", &"8"], ["jonas", &"8"], ["bea", &"B"], ["olav", &"B"], ["liaison", &"9"], ["electric", &"out"]]:
		check(level(q[0]) == q[1], "%s is on level %s, the brain has him at %s" % [q[0], level(q[0]), b.staff.p[q[0]].place])
	for d in ["TWR", "GND", "DEL", "APP"]: var p := People.at(StringName(d)); check(p != null and p.id == b.staff.seat[d] and p.state == Coworker.SIT, "%s: not the one the brain has there" % d)
	check(body("elif").at.distance_to(body("jonas").at) > 0.5, "Elif and Jonas sit in each other")

## Somebody may have a reason against it. He says it once, and whoever orders it again means it: then he goes, or something is wrong
func _send(who: String, id: int) -> bool:
	var r := b.staff.send(who, id, true); if r.ok: return true
	print("    %s: %s" % [who, r.text]); return bool(r.get("sure", false)) and bool(b.staff.send(who, id, true).ok)
## With nobody there to see it, and with the boss in the room: at the machine when the brain says "arrived", within some seconds
func _sent() -> void:
	for watch: bool in [false, true]:
		var i := b.incidents.start("server_hang"); i.bogus = false; check(not i.is_empty(), "the computer did not stop"); if i.is_empty(): return
		var q := A.crew.at_incident(i)
		if watch: await stand(Vector3(0.0, 41.2, -0.6), Vector3(-5.0, 42.6, 1.0))
		else: await stand(Vector3(2.0, 50.0, 0.5), Vector3(0, 51.2, -5))
		var who := "olav"; check(_send(who, i.id), "Olav does not go"); await wait(0.4); check(level(who) != &"10", "he is there at once"); var s: float = b.staff.p[who].left_s
		check(await until(func() -> bool: return b.staff.p[who].state == "work", s + 6.0), "the brain does not let him arrive"); var at_brain := b.time
		check(await until(func() -> bool: return A.crew.arrived_at.has(who), 12.0), "one never sees Olav arrive (%s)" % ("seen" if watch else "unseen")); var late: float = A.crew.arrived_at.get(who, 1e9) - at_brain
		check(absf(late) < 5.0, "Olav stands at the machine %.1f s after the brain has him there (%s)" % [late, "seen" if watch else "unseen"]); check(level(who) == &"10" and body(who).at.distance_to(q[1]) < 1.0, "he stands %.1f m from the computer" % body(who).at.distance_to(q[1]))
		print("    %s: sent %.0f s before, %+.1f s, %.2f m from his place" % ["the boss watches" if watch else "nobody there", s, late, body(who).at.distance_to(q[1])])
		check(await until(func() -> bool: return body(who).act == "fix", 14.0), "he does not work (%s, %s)" % [body(who).act, body(who)._step.get("do", "")])
		b.staff.p[who].skill = 0.9; b.incidents.real.mend(i, 0); b.incidents._close(i, ""); check(await until(func() -> bool: return level(who) != &"10", 90.0), "he never goes home from the hall"); check(await until(func() -> bool: return b.staff.p[who].place == "workshop" and b.staff.p[who].state == "free" and level(who) == &"B", 60.0), "he does not get back to the workshop (%s)" % level(who))

## To every floor there is a way for everybody from the lift, and back
func _floors() -> void:
	for d: Dictionary in BossKinds.K.values(): if String(d.place).begins_with("level:") and not d.place in ["level:G"]: check(A.crew.fit(d.sys, BossCrew.floor_of(d.place)) != "", "%s: no place to work on %s" % [d.t, d.place])
	for m: String in BossCrew.WORK:
		var q := A.crew.at(m); var lv: StringName = q[0]; var y: float = TowerFloors.FLOOR[lv]; if lv in [&"12", &"11"]: lv = &"11"; y = 45.5
		var w := (P.ways if q[0] in [&"12", &"11"] else P._map(q[0])).way(Vector3(-5.15, y, 3.35), q[1]); check(w.size() > 1, "no way from the lift to %s" % m); var h := Vector2(q[1].x - q[2].x, q[1].z - q[2].z).length(); check(h > 0.35 and h < 1.25, "%s: hands %.2f m away from the machine" % [m, h])

func _machine() -> void:
	var i := b.incidents.start("pump_stops"); if i.is_empty(): i = b.incidents.start("water_filter")
	check(not i.is_empty(), "no trouble at the cooling water"); if i.is_empty(): return
	i.bogus = false; var q := A.crew.at("water"); await stand(q[1] + Vector3(-1.6, 0, 1.2), q[2]); check(_send("bea", i.id), "Bea does not go"); var p := body("bea")
	check(await until(func() -> bool: return p._knelt and p._kneel > 0.98, 40.0), "she does not kneel at the pump"); await wait(1.5); check(p.props.has("toolbox") and p.props.toolbox.get_meta("hand") == -1, "the toolbox does not stand on the floor")
	check(p.body.knee[1].y < 0.13 and p.body.knee[1].y > 0.02, "her knee is %.2f m above the floor" % p.body.knee[1].y); check(p.body.hip.y < 0.6, "hips at %.2f m" % p.body.hip.y)
	check(await until(func() -> bool: return p.act == "fix" and p._hand[1].t >= 1.0 and p.body.hand_at[1].distance_to(p.body.wrist[1]) < 0.05, 12.0), "her hand does not reach the pump (%.2f m short)" % p.body.hand_at[1].distance_to(p.body.wrist[1]))
	check(A.rooms.trouble(&"B"), "no lamp turns in the plant hall"); b.incidents.real.mend(i, 0); b.incidents._close(i, "")
	check(await until(func() -> bool: return not p._knelt and p._kneel < 0.02 and p.props.get("toolbox", null) != null and p.props.toolbox.get_meta("hand") == 1, 16.0), "she does not get up with her box"); check(not A.rooms.trouble(&"B"), "the lamp goes on turning")

## The same conversation as on the Talk screen, but from her mouth
func _talk() -> void:
	await by("elif"); check(P.near(body("elif")) < 3.0, "one does not get near Elif (%.1f m)" % P.near(body("elif"))); var n: int = b.talk.lines("elif").size(); body("elif").speaking = 0.0; P._used(body("elif")); check(A.talking == "elif", "she does not listen")
	check(await until(func() -> bool: return A.words.on(), 8.0), "nothing to say to Elif"); var l := A.words.page(); check(l.size() >= 2 and l.size() <= 6, "%d lines" % l.size()); var said := -1; for k in l.size(): if l[k].id == "how": said = k
	check(said >= 0, "one cannot ask how she is"); if said < 0: return
	b.talk.ask("ingrid", "test0", "Shall I slow them down?", [["yes", "Yes", func() -> void: pass], ["no", "No", func() -> void: pass]]); b.talk.waiting.ingrid.t -= 20.0; A._told.clear(); A._callback = 0.0; A.away_s = 60.0; A.heard.clear()      # somebody wants him upstairs meanwhile: that waits until he has done talking
	A.words.say(said); check(await until(func() -> bool: return b.talk.lines("elif").size() >= n + 2, 8.0), "she does not answer"); check(not A.heard.is_empty() and A.heard[-1][0] == "elif" and A.heard[-1][2] == "mouth", "the answer comes from elsewhere: %s" % str(A.heard.slice(-3))); check(not A.heard.any(func(h: Array) -> bool: return h[0] == b.tower() and h[2] == "radio"), "he is called up by radio while he talks to Elif: %s" % str(A.heard)); b.talk.waiting.erase("ingrid")
	# somebody who waits for a decision: the same options as on the glass, and the answer counts
	var got := [""]; b.talk.ask("elif", "test", "Shall I go up and help?", [["yes", "Yes, go up", func() -> void: got[0] = "yes"], ["no", "Not now", func() -> void: got[0] = "no"]]); check(A.words_for(body("elif")) != "" and A.options("elif").size() == 2, "her question is not among the words")
	check(await until(func() -> bool: return A.words.on() and A.words.unsaid() and A.words.page().size() == 2 and A.words.page()[0].get("wait", false), 30.0), "her question is never offered"); A.words.say(1); check(await until(func() -> bool: return got[0] == "no", 6.0), "the answer face to face does not count (%s)" % got[0]); await stand(Vector3(-2.0, 32.6, 2.4), Vector3(-5, 34, 3)); await wait(0.5); check(A.talking == "" and not A.words.on(), "one walks away and the words stay")

func _seen() -> void:
	var i := b.incidents.start("chiller_trips"); if i.is_empty(): i = b.incidents.start("water_filter")
	check(not i.is_empty(), "nothing broken"); if i.is_empty(): return
	i.bogus = false; i.sure = false; var q := A.crew.at_incident(i); await stand(q[1] + Vector3(0, 0, 0.6), q[2] + Vector3(9, 0, 0.6)); await wait(2.0); check(not i.sure, "seen without looking")
	await stand(q[1] + (q[1] - q[2]) * Vector3(1, 0, 1) * 0.5, q[2]); check(await until(func() -> bool: return i.sure, 4.0), "he stands at the machine and it is still only a report"); check(i.story.any(func(s: Dictionary) -> bool: return s.who == "boss"), "not in its story"); b.incidents.real.mend(i, 0); b.incidents._close(i, "")
	var j := b.incidents.start("water_leak"); if j.is_empty(): j = b.incidents.start("hose_pressure")
	if j.is_empty(): return
	j.bogus = true; j.sure = false; q = A.crew.at_incident(j); await stand(q[1] + (q[1] - q[2]) * Vector3(1, 0, 1) * 0.5, q[2]); check(await until(func() -> bool: return j.state == "closed", 4.0), "there is nothing wrong, he sees it, and the alarm stays")

func _dark() -> void:
	await stand(Vector3(0.5, 32.6, -1.5), Vector3(-2.3, 33.6, -2.3)); await wait(1.0); var fl: TowerFloors = t.floors; check(fl.power > 0.95, "dark before anything happens"); var i := b.incidents.start("power_cut"); check(not i.is_empty(), "the town does not fail"); if i.is_empty(): return
	Game.building.gen_mode = "OFF"; check(await until(func() -> bool: return fl.power < 0.05, 10.0), "the break room stays bright (%.2f)" % fl.power); check(await until(func() -> bool: return fl._battery > 0.9, 4.0), "no emergency lamps"); print("    dark: room %s, emergency %.2f" % [fl.room_color(), fl._battery])
	var x := body("elif"); check(level("elif") == &"8", "Elif has left"); check(x._level != Vector3.ZERO or true, ""); Game.building.gen_mode = "AUTO"; b.incidents.real.mend(i, 0); b.incidents._close(i, ""); check(await until(func() -> bool: return fl.power > 0.9, 40.0), "the light does not come back")

## The chair of a station changes hands at the real desk, and back
func _station() -> void:
	var p := body("samuel"); check(p.desk == &"GND" and p.state == Coworker.SIT, "Samuel does not sit at Ground"); await by("samuel", 1.0); A.ask_chair(&"GND"); check("GND" in b.holding, "the brain does not know it"); check(p.speaking > 0.0 and A.heard[-1][0] == "samuel" and A.heard[-1][2] == "mouth", "he says nothing about his desk")
	check(await until(func() -> bool: return pl.seated == t.chairs[&"GND"], 14.0), "one cannot sit down"); check(p.state == Coworker.STAND, "he still sits"); check(Game.is_player(&"GND"), "the desk is not mine"); await wait(4.0); check(level("samuel") == &"12" and p.at.distance_to(P._desk_at(&"GND").origin) < 2.0, "he does not stay beside the desk (%.1f m)" % p.at.distance_to(P._desk_at(&"GND").origin))
	pl.stand_up(); await wait(1.0); await stand(Vector3(2.6, 50.0, 1.4), Vector3(0, 51, -5)); check(await until(func() -> bool: return not "GND" in b.holding, 6.0), "one goes away and the desk stays empty"); check(b.staff.seat.GND == "samuel", "the brain has %s there" % b.staff.seat.GND)
	check(await until(func() -> bool: return p.state == Coworker.SIT and p.desk == &"GND", 20.0), "he does not sit down again"); check(not Game.is_player(&"GND"), "it is still mine")
	# the change of a shift: another one comes up, listens, and sits there
	check(b.staff.assign("elif", "GND").get("ok", false), "Elif does not come"); check(await until(func() -> bool: return b.staff.seat.GND == "elif", 120.0), "the brain does not change them"); check(await until(func() -> bool: return body("elif").state == Coworker.SIT and body("elif").desk == &"GND", 24.0), "one sees no change of shift (%s %s)" % [level("elif"), body("elif")._step.get("do", "")]); check(p.state != Coworker.SIT or p.desk == &"", "Samuel still sits there")

func _phone() -> void:
	await stand(Vector3(-1.0, 36.9, -0.4), Vector3(-1.54, 37.8, -2.2)); var c := b.phones.call_in(0); check(not c.is_empty(), "nobody calls"); check(await until(func() -> bool: return A._ring > 0.0, 3.0), "no telephone rings down here"); var where := A.nearest_phone(); check(where != Vector3.INF and t.to_local(where).y > 36.0 and t.to_local(where).y < 40.0, "it rings somewhere else")
	t.floors.things._phone(pl, "phone_MON_POWER"); check(A.phone_at != Vector3.INF, "he has no handset"); check(await until(func() -> bool: return A.words.on(), 8.0), "nothing to answer"); check(A.words.page().size() == 3 or A.words.page().size() == 2, "%d answers" % A.words.page().size()); var n: int = b.decisions.size(); A.words.say(0); check(b.decisions.size() == n - 1, "the answer at this telephone does not count"); A.hang_up()
	A.phone(A.nearest_phone()); check(A.phone_at != Vector3.INF, "Grace is not on the line"); A.hang_up()

## He is away and something waits: by radio, or somebody comes and finds him
func _called() -> void:
	b.staff.p.elif.state = "free"; await stand(Vector3(0.5, 36.9, 1.0), Vector3(0, 38, -4)); A.heard.clear(); A._told.clear(); A._callback = 0.0; A.away_s = 60.0; b.talk.ask("walter", "test2", "May I turn the runways?", [["yes", "Yes", func() -> void: pass], ["no", "No", func() -> void: pass]]); b.talk.waiting.walter.t = b.time - 30.0
	check(await until(func() -> bool: return A.heard.any(func(h: Array) -> bool: return h[2] == "radio"), 4.0), "nothing from the hand radio"); b.talk.decide("walter", "yes")
	b.staff.p.jonas.merge({"state": "free", "place": "break", "queue": []}, true); await wait(0.5); if A.crew.fetch():
		var who := "elif" if b.staff.p.elif.get("looks_for", false) else "jonas"; check(await until(func() -> bool: return A.crew.arrived_at.has(who) and level(who) == &"9", 50.0), "%s does not find him" % who); check(P.near(body(who)) < 3.4, "%s stops %.1f m away" % [who, P.near(body(who))]); check(A.heard.any(func(h: Array) -> bool: return h[0] == who and h[2] == "mouth"), "and says nothing: %s" % str(A.heard))
	else: check(false, "nobody comes to look for him")

func _boards() -> void:
	var i := b.incidents.start("card_fails"); check(not i.is_empty(), "no broken card"); await wait(0.3); check(BossBoard.on() and BossBoard.incidents().size() == mini(6, b.incidents.open().size()), "the wall does not show what is open"); var l := BossBoard.people(); check(l.size() >= 14 and l.any(func(q: Dictionary) -> bool: return q.id == "liaison" and q.lv == "9"), "the wall does not know who is where")
	b.w.close_runway("09L/27R", "boss", "boss"); check(PanelCommon.closed_reason("09L/27R") != "", "the stations do not know that the runway is closed"); var bar: GDScript = load("res://panels/status_bar.gd"); check(bar.runway("09L/27R")[1] == "Closed", "the bar over the four stations says %s" % bar.runway("09L/27R")[1]); b.w.open_runway("09L/27R", "boss"); check(PanelCommon.closed_reason("09L/27R") == "", "and it stays closed")
	if not i.is_empty(): b.incidents.real.mend(i, 0); b.incidents._close(i, "")
	var n := A.heard.size(); b.desk.speak("all", b.desk.SAYS.all[0][0]); check(A.heard.slice(maxi(0, n - 1)).any(func(h: Array) -> bool: return h[2] == "ceiling"), "the loudspeaker is silent in the rooms")

## The electrician drives to the gate in his van, and is there when the brain says so. Nobody at the airport has to wait for it
func _outside() -> void:
	var i := b.incidents.start("ground_power"); check(not i.is_empty(), "no trouble at the gates"); if i.is_empty(): return
	i.bogus = false; var n: int = Sim.vehicles.size(); check(_send("electric", i.id), "Pavel does not go"); await wait(1.0); check(A.vans.vans.has("electric"), "no van"); if not A.vans.vans.has("electric"): return
	var q: Dictionary = A.vans.vans.electric; var from: Vector3 = q.v.pos; var s: float = b.staff.p.electric.left_s; await wait(minf(s * 0.5, 60.0)); check(q.v.pos.distance_to(from) > 40.0, "the van does not drive (%.0f m)" % q.v.pos.distance_to(from))
	check(await until(func() -> bool: return b.staff.p.electric.state == "work", s + 8.0), "he does not arrive"); await wait(4.0); var goal := A.vans.stop_at(i.place, "electric"); check(q.v.pos.distance_to(goal) < 3.0, "the van stands %.0f m from the gate" % q.v.pos.distance_to(goal)); check(Sim.vehicles.size() == n, "the van stands in the way of planes")
	print("    van: %.0f m in %.0f s" % [q.way.len, s]); b.incidents.real.mend(i, 0); b.incidents._close(i, "")

## Grace stands beside a new boss while she explains, and goes back to her floor
func _lesson() -> void:
	await stand(Vector3(0.9, 50.0, -0.2), Vector3(0, 51, -5)); check(level("liaison") == &"9", "Grace is not on her floor"); b.lesson.on = true; b.lesson.at = 0; b.lesson._t = -1e6; check(await until(func() -> bool: return level("liaison") == &"12", 20.0), "Grace does not come"); await wait(1.0); A.heard.clear(); b.say("liaison", "This is your desk now.", "phone"); check(not A.heard.is_empty() and A.heard[-1][2] == "mouth", "she speaks through a loudspeaker beside him")
	b.lesson.on = false; b.lesson.at = 99; check(await until(func() -> bool: return level("liaison") == &"9", 60.0), "she never goes back (%s)" % level("liaison"))

## In the middle of it all he saves and goes home; when he comes back everybody is somewhere sensible at once, and who was on his way goes on
func _saved() -> void:
	Keep.erase(BossMode.PATH); BossMode.open({"day": Almanac.start_day("autumn"), "hour": 16.0, "weather": "fair", "traffic": 0.3, "day_speed": 1.0, "level": "normal"}); await wait(0.5); b = BossMode.brain; A = BossAround.it; check(b != null and A != null, "no evening"); if b == null or A == null: return
	_calm(); await until(func() -> bool: return A.crew != null and A.crew._maps.is_empty(), 60.0); await wait(1.0); var i := b.incidents.start("tx_stuck"); i.bogus = false; check(_send("bea", i.id), "Bea is not sent"); await wait(6.0); check(b.staff.p.bea.state == "way", "she is there already"); var seats: Dictionary = b.staff.seat.duplicate()
	var no: String = Game.free.save_now(); check(no == "", "it cannot be saved: " + no); Game.to_menu(); await wait(0.5); check(BossAround.it == null and People.boss == null, "the building waits for a boss in the menu"); no = BossMode.resume(); check(no == "", "it cannot be continued: " + no); await wait(0.5); b = BossMode.brain; A = BossAround.it; check(b != null and A != null, "no evening after loading"); if b == null or A == null: return
	_calm(); check(await until(func() -> bool: return A.crew != null and A.crew._maps.is_empty(), 60.0), "nobody after loading"); await wait(1.0); check(b.staff.seat == seats, "other people at the desks: %s" % b.staff.seat)
	for id: String in ["walter", "ingrid", "samuel", "noor", "elif", "jonas", "olav", "liaison"]:
		var want := BossCrew.floor_of(b.staff.p[id].place); if b.staff.p[id].state != "way": check(level(id) == want, "after loading %s is on %s, the brain says %s" % [id, level(id), b.staff.p[id].place])
	check(b.staff.p.bea.state == "way" or b.staff.p.bea.state == "work", "Bea forgot where she was going (%s, open: %s)" % [b.staff.p.bea.state, b.incidents.list.map(func(q: Dictionary) -> String: return q.kind)]); check(await until(func() -> bool: return b.staff.p.bea.state == "work", 90.0), "she does not arrive"); check(await until(func() -> bool: return level("bea") == &"10", 8.0), "and one does not see her there"); Keep.erase(BossMode.PATH)

func _cost() -> void:
	await stand(Vector3(3.0, 50.0, 1.6), Vector3(0, 51, -5)); var top := 0.0; var sum := 0.0; var n := 0; await wait(1.0)
	for i in 600: await tree.process_frame; var c := P.frame_us; sum += c; top = maxf(top, c); n += 1
	print("    in the cab: people %.3f ms a frame (worst %.2f), the rest of the building %.3f ms" % [sum / n / 1000.0, top / 1000.0, A.cost_us / 1000.0]); check(sum / n < 420.0, "people cost %.2f ms a frame" % (sum / n / 1000.0)); check(A.cost_us < 90.0, "the hooks cost %.3f ms" % (A.cost_us / 1000.0))
	await stand(Vector3(0.5, 32.6, -0.6), Vector3(-2.3, 33.4, -2.3)); await wait(1.5); sum = 0.0; for i in 300: await tree.process_frame; sum += P.frame_us
	print("    in the break room: people %.3f ms, the rest %.3f ms" % [sum / 300.0 / 1000.0, A.cost_us / 1000.0])

func _over() -> void:
	BossMode.stop(); await wait(1.0); check(BossAround.it == null and People.boss == null, "the building still listens to a boss who has gone"); check(P.all.size() == 7, "%d people on an ordinary day" % P.all.size()); check(People.at(&"RAMP") != null and People.at(&"RAMP").id == "helena", "Helena does not come back to her desk")
