extends RefCounted
## The co-workers in the real tower: everybody in the chair with the hands on the desk, no foot sliding, nobody in a wall or in step with somebody else,
## taking a desk over and giving it back, orders with an answer on arrival, stairs and lift, and what it all costs.
var f := []
var tree: SceneTree
var P: People
var t: Node3D
var pl: Node3D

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
	P = People.it; t = Game.tower; pl = Game.player; check(P != null, "no people module")
	if P == null: return f
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.5}); await wait(1.0)
	for a in OS.get_cmdline_user_args(): if a.begins_with("--seeds="):      # --seeds=4,5,6 --part=sitting: the hands on the keyboard in other shifts, too
		for n in a.trim_prefix("--seeds=").split(","): Game.start_shift({"seed": int(n), "events": false, "traffic": 1.0}); await wait(4.0 + int(n) % 5); await _sitting(); print("  seed %s: %d wrong" % [n, f.size()])
	for part in ["sitting", "walking", "takeover", "orders", "lift", "bumped", "solid", "zoom", "chat", "cost"]:
		if only != "" and part != only: continue
		var n := f.size(); await call("_" + part); print("  %-9s %s" % [part, "ok" if f.size() == n else "FAILED"])
	main.queue_free(); await tree.process_frame; return f

## The player looks at somebody, so that the whole pose is computed.
func look(p: Coworker, dist := 1.8, sidew := 1.0) -> void:
	var b := Basis(Vector3.UP, p.yaw); var q: Vector3 = p.at + b * Vector3(sidew, 0, 1.0).normalized() * dist; pl.global_position = t.to_global(q); var v := p.at + Vector3(0, 1.1, 0) - q - Vector3(0, 1.6, 0); pl.yaw = atan2(-v.x, -v.z); pl.pitch = atan2(v.y, Vector2(v.x, v.z).length()); pl.velocity = Vector3.ZERO

## No gesture is playing: nothing planned, and both hands have arrived at the keyboard.
func _types(p: Coworker) -> bool: return p.act == "type" and p.is_free() and p._hand.all(func(h: Dictionary) -> bool: return h.goal == "keys" and h.t >= 1.0)
func _sitting() -> void:
	check(P.all.size() == 7, "only %d people" % P.all.size()); var ran := Sim.running; Sim.running = false      # nobody calls meanwhile: who listens or talks has the hand somewhere else
	for d: StringName in [&"DEL", &"GND", &"APP", &"RAMP", &"SYS"]:
		var p := People.at(d); check(p != null and p.state == Coworker.SIT, "nobody sits at %s" % d)
		if p == null: continue
		look(p); await wait(1.5); var c: TowerChair = t.chairs[d]; check(c.occupied, "%s: the chair counts as empty" % d); check(t.to_local(c.global_position).distance_to(p.at) < 0.05, "%s: chair %.2f m from its person" % [d, t.to_local(c.global_position).distance_to(p.at)])
		for i in 5:                                        # again when the radio comes in between
			await until(func(): return p.is_free() and p.act != "radio" and p.act != "listen", 12.0); p.act = "type"; p.act_t = 4.0; p._enter_act(); await wait(2.2)
			if _types(p): break
		check(_types(p), "%s: never got to type (%s, hands %s)" % [d, p.act, p._hand.map(func(h): return h.goal)])
		for x in 2:
			var w: Vector3 = p.at + Basis(Vector3.UP, p.yaw) * p.body.wrist[x]; var tip: Vector3 = p.at + Basis(Vector3.UP, p.yaw) * (p.body.wrist[x] + p.body.hand_f[x] * 0.138 * p.body.m); var k: Vector3 = p.seat.keys
			check(tip.distance_to(k) < 0.17, "%s: hand %d ends %.2f m from the keyboard" % [d, x, tip.distance_to(k)]); check(w.y > k.y - 0.01 and w.y < k.y + 0.16, "%s: wrist %.2f m over the desk" % [d, w.y - k.y]); check(p.body.hand_at[x].distance_to(p.body.wrist[x]) < 0.02, "%s: hand %d does not reach (%.2f m short)" % [d, x, p.body.hand_at[x].distance_to(p.body.wrist[x])])
		var hy: float = p.body.hip.y; check(absf(hy - 0.588) < 0.06, "%s: hips at %.2f m" % [d, hy]); var belly: float = (p.seat.edge - (p.at + p._off)).dot(p.fwd()); check(belly > 0.22, "%s: the desk edge is %.2f m from the back bone" % [d, belly])
		for x in 2: check(p.body.knee[x].y < 0.66, "%s: knee %.2f m high, the desk begins at 0.66" % [d, p.body.knee[x].y])
		print("    %-5s %-7s hips %.2f knees %.2f %.2f, edge %.2f m, feet %.2f %.2f, lean %.2f" % [d, p.id, hy, p.body.knee[0].y, p.body.knee[1].y, belly, p._feet[0].p.y - p.at.y, p._feet[1].p.y - p.at.y, p.body.lean])
	Sim.running = ran
	var a: Array = []; var ps: Array = P.all.values()
	for i in 240:
		var row := []; for p: Coworker in ps: row.append(p.drift(3, 0.4))
		a.append(row); await tree.process_frame
	for i in ps.size(): for j in range(i + 1, ps.size()):
		var same := 0; for r: Array in a: if absf(r[i] - r[j]) < 0.02: same += 1
		check(same < 120, "%s and %s move in step" % [ps[i].id, ps[j].id])

var slide := 0.0
var steps := 0
var worst := ""
var _last := {}
## Moves on while watching the feet of somebody: a foot that carries must not move.
func watch_feet(p: Coworker, c: Callable, secs: float) -> bool:
	for i in ceili(secs * 60.0):
		if c.call(): return true
		if P.near(p) > 2.6 or P.level_of(p.at) != P._room: look(p, 1.9, 1.3 if fmod(i / 300.0, 2.0) < 1.0 else -1.3)
		var b: Array = []; for x in 2: b.append([p._feet[x].p, p._feet[x].on])
		await tree.process_frame
		for x in 2:
			if b[x][1] < 0.0 and p._feet[x].on < 0.0:
				var m: float = (b[x][0] as Vector3).distance_to(p._feet[x].p); slide = maxf(slide, m)
				if m > 0.004: worst = "%s %s" % [p._step.get("do", "-"), m]
			elif b[x][1] >= 0.0 and p._feet[x].on < 0.0: steps += 1
			if p.state != Coworker.AWAY and p._seen_ok():
				var gap: float = (p.at + Basis(Vector3.UP, p.yaw) * p.body.ankle(x, p.body.foot_at[x], p.body.foot_yaw[x], p.body.foot_pitch[x])).distance_to(p.at + Basis(Vector3.UP, p.yaw) * (p.body.hip_joint[x])) - p.body.leg_len
				if gap > _last.get("gap", 0.0): _last.gap = gap; _last.where = "%s %.2f %s" % [p._step.get("do", "-"), p._g, p.at]
		if p.path.size() > 0 and p.speed > 0.1:
			var q := PhysicsShapeQueryParameters3D.new(); var s := CapsuleShape3D.new(); s.radius = 0.13; s.height = 1.2; q.shape = s; q.collision_mask = 1; q.exclude = P.ways._skip; q.transform = Transform3D(Basis(), t.to_global(p.at + Vector3(0, 1.0, 0)))
			if not t.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(): _last.wall = p.at
	return c.call()

func _walking() -> void:
	var p := People.get_person("samuel"); slide = 0.0; steps = 0; _last = {}; var done := [false]
	check(People.send(p, "coffee", "", func(): done[0] = true), "an order is refused"); check(await watch_feet(p, func(): return done[0], 40.0), "samuel never gets to the coffee: %s at %s, plan %s" % [p._step, p.at, p.plan.size()])
	print("    %d steps, a standing foot moves %.1f mm at most (%s), legs %.0f mm short at most, %s" % [steps, slide * 1000.0, worst, _last.get("gap", 0.0) * 1000.0, _last.get("where", "") + " never in a wall" if not _last.has("wall") else "in a wall at %s" % _last.wall])
	check(steps > 10, "only %d steps" % steps); check(slide < 0.004, "feet slide %.1f mm in a frame (%s)" % [slide * 1000.0, worst]); check(_last.get("gap", 0.0) < 0.03, "a leg is %.0f mm too short" % (_last.get("gap", 0.0) * 1000.0)); check(not _last.has("wall"), "walked into something at %s" % _last.get("wall", ""))
	People.release(p); check(await until(func(): return p.state == Coworker.SIT and p.is_free(), 40.0), "samuel does not sit down again: %s at %s" % [p._step, p.at]); check(People.at(&"GND") == p, "GND has nobody after the break")
	# down the stairs and back
	var q := People.get_person("helena"); slide = 0.0; steps = 0; _last = {}; done = [false]; People.send(q, "power", "look", func(): done[0] = true); var low := [99.0]
	check(await watch_feet(q, func(): low[0] = minf(low[0], q.at.y); return done[0], 60.0), "helena does not get down the stairs: %s at %s" % [q._step, q.at]); check(absf(q.at.y - 45.5) < 0.05, "helena ends at height %.2f" % q.at.y)
	print("    stairs: %d steps, slide %.1f mm, legs %.0f mm short, %s" % [steps, slide * 1000.0, _last.get("gap", 0.0) * 1000.0, _last.get("where", "") + str(_last.get("wall", " never in a wall"))]); check(slide < 0.004, "feet slide on the stairs, %.1f mm (%s)" % [slide * 1000.0, worst]); check(_last.get("gap", 0.0) < 0.05, "a leg is %.0f mm too short on the stairs" % (_last.get("gap", 0.0) * 1000.0))
	People.release(q); check(await until(func(): return q.state == Coworker.SIT and q.is_free(), 60.0), "helena does not come back: %s at %s" % [q._step, q.at])

func _takeover() -> void:
	var p := People.at(&"GND"); if p == null: check(false, "nobody at GND"); return
	pl.go_to_position(&"GND"); await wait(1.5); var e: Vector3 = t.to_local(pl.camera.global_position); check(Vector2(e.x - p.at.x, e.z - p.at.z).length() > 0.5, "the player stands inside the person at the desk (%.2f m)" % Vector2(e.x - p.at.x, e.z - p.at.z).length())
	await wait(0.5); P.act_free(p); var i: Interactable = P._touch[p.id]; await until(func(): return i.enabled, 5.0); check(i.enabled and i.prompt.begins_with("Take over"), "no prompt to take over: '%s'" % i.prompt); i.use(pl); check(p.speaking > 0.0 and p.line != "", "no words at the handover"); print("    \"%s\"" % p.line)
	check(await until(func(): return Game.is_player(&"GND"), 12.0), "the desk does not change hands: %s" % p._step); var fr := Engine.get_process_frames(); check(await until(func(): return pl.seated == t.chairs[&"GND"], 6.0), "the player does not sit: %s" % [P.all.values().filter(func(o: Coworker) -> bool: return o.at.distance_to(P.seat_of(&"GND", p).at) < 1.6).map(func(o: Coworker) -> String: return "%s %.2f m away, %s" % [o.id, o.at.distance_to(P.seat_of(&"GND", p).at), o._step.get("do", "")])]); print("    the player sits after %.1f s" % ((Engine.get_process_frames() - fr) / 60.0)); await wait(1.2); check(p.at.distance_to(t.to_local(pl.global_position)) > 0.55, "the colleague stands in the player"); check(People.at(&"GND") == null, "two at one desk")
	await wait(8.0); check(p.state == Coworker.STAND, "the colleague does not stand by"); pl.stand_up(); await wait(1.0); check(Game.is_player(&"GND"), "the desk is given back at once"); pl.global_position = t.to_global(Vector3(3.5, 50.0, 2.0)); await wait(3.5)
	check(not Game.is_player(&"GND"), "the colleague does not take the desk back"); check(await until(func(): return p.state == Coworker.SIT and p.desk == &"GND" and p.is_free(), 40.0), "the colleague does not sit down again: %s at %s" % [p._step, p.at])
	check(t.chairs[&"GND"].occupied and t.to_local(t.chairs[&"GND"].global_position).distance_to(p.at) < 0.08, "the chair is not under its person")
	# by the board on the wall
	Game.set_staffing(&"DEL", "PLAYER"); var n := People.get_person("noor"); check(await until(func(): return n.state == Coworker.STAND and n.seat.is_empty(), 12.0), "noor keeps sitting at the player's desk"); await wait(4.0); Game.set_staffing(&"DEL", "AI"); check(await until(func(): return n.state == Coworker.SIT and n.is_free(), 40.0), "noor does not come back: %s at %s" % [n._step, n.at])
	check(People.at(&"TWR") == null, "somebody sits at the player's own desk")

func _orders() -> void:
	var p := People.get_person("walter"); var hit := []; check(People.send("walter", "desk:GND", "talk", func(): hit.append(1)), "walter refuses"); check(await until(func(): return hit.size() == 1, 40.0), "walter does not arrive at GND: %s at %s" % [p._step, p.at]); check(p.at.distance_to(People.at(&"GND").at) < 1.7, "walter stands %.1f m from the desk: %s, the desk %s, %s, step %s" % [p.at.distance_to(People.at(&"GND").at), p.at, People.at(&"GND").at, People.at(&"GND").id, p._step])
	People.say("walter", "Hello there."); check(p.speaking > 0.5 and p.line == "Hello there.", "say() does nothing"); p.tired = 0.9; await wait(1.0); look(p); await wait(1.0); check(p.body.round_ > 0.6, "tired does not show"); p.tired = 0.1; People.release("walter"); await wait(0.5); check(People.find(&"GND") == People.at(&"GND"), "find() by desk")

func _lift() -> void:
	var p := People.get_person("olav"); var hit := [false]; People.send(p, "servers", "repair", func(): hit[0] = true); pl.global_position = t.to_global(Vector3(3.0, 50.0, 1.5)); check(await until(func(): return hit[0], 120.0), "olav never arrives in the server hall: %s at %s state %d" % [p._step, p.at, p.state]); check(P.level_of(p.at) == &"10", "olav is on level %s" % P.level_of(p.at)); check(p.props.has("toolbox") or p.plan.size() > 0 or p.act == "work", "no toolbox")
	People.release(p); await wait(1.0); hit[0] = false; People.send(p, "out", "", func(): hit[0] = true); check(await until(func(): return hit[0], 90.0), "olav cannot leave: %s" % p._step); check(p.state == Coworker.AWAY and not p.visible, "olav is still there")
	hit[0] = false; People.send(p, "coffee", "", func(): hit[0] = true); check(await until(func(): return hit[0], 150.0), "olav does not come back up: %s at %s" % [p._step, p.at]); People.release(p)

func _bumped() -> void:
	var p := People.at(&"APP"); if p == null: check(false, "nobody at APP"); return
	pl.go_to_position(&"APP"); await wait(1.5); pl.sit(t.chairs[&"APP"]); await wait(1.5); check(pl.seated == t.chairs[&"APP"], "sit() on an occupied chair fails"); check(p.state == Coworker.STAND and p.at.distance_to(t.to_local(pl.global_position)) > 0.5, "ingrid is still in the chair"); pl.stand_up(); await wait(0.5); pl.global_position = t.to_global(Vector3(2.5, 45.5, 1.6)); check(await until(func(): return p.state == Coworker.SIT and p.is_free(), 40.0), "ingrid does not sit down again: %s at %s" % [p._step, p.at])

func _cost() -> void:
	pl.global_position = t.to_global(Vector3(-0.4, 50.17, -1.9)); pl.yaw = 0.3; pl.pitch = -0.2; await wait(4.0); var u: Array = []; var n := {}
	for i in 400:
		await tree.process_frame; u.append(P.frame_us)
		for p: Coworker in P.all.values(): if P._seen.get(p.id, false): n[p.id] = int(n.get(p.id, 0)) + 1
	u.sort(); var p := People.at(&"GND"); var one: Array = []; var body: Array = []
	for i in 400: var a := Time.get_ticks_usec(); p.update(0.016, true, true); one.append(Time.get_ticks_usec() - a); a = Time.get_ticks_usec(); p.body.pose(); body.append(Time.get_ticks_usec() - a)
	one.sort(); body.sort(); var r: Array = []
	for i in 60:                                        # a known piece of work, to compare this machine with another one
		var a := Time.get_ticks_usec(); var v := Vector3.ONE; var b := Basis(Vector3.UP, 0.01); for j in 2000: v = b * v + Vector3(0.001, 0, 0)
		r.append(Time.get_ticks_usec() - a)
	r.sort(); var fps := 60.0; check(u[40] < 1500, "costs %.2f ms a frame on this machine even in its quiet moments" % (u[40] / 1000.0))
	print("    all of them, %s in sight: %.2f ms a frame in quiet moments, %.2f in the middle; one complete person %.0f us (bones %.0f); 2000 turns of a vector %.0f us" % [n.keys(), u[40] / 1000.0, u[200] / 1000.0, one[40], body[40], r[6]])

func _chat() -> void:
	var a := People.get_person("walter"); var b := People.at(&"GND"); a.stop(); P._visit(a); a.plan.clear(); a._step = {}; await until(func(): return b.speaking <= 0.0, 8.0); a.speaking = 0.0; P._chat(a, b); check(a.speaking > 0.0, "walter says nothing"); var first := a.line
	check(await until(func(): return b.speaking > 0.0 and b.line != "", 8.0), "samuel does not answer"); print("    \"%s\" \"%s\"" % [first, b.line]); check(await until(func(): return a.get_meta("chat", 0) == 0, 9.0), "the talk never ends")
	P._chat(a, b); Bus.game_state_changed.emit(Game.State.MENU); check(P._todo.is_empty() and a.state == Coworker.AWAY, "people stay when the shift is left"); P.begin(); await wait(0.5); check(People.at(&"GND") != null, "nobody comes for the next shift")

func _zoom() -> void:
	var p := People.at(&"GND"); pl.go_to_position(&"GND"); await wait(1.5); check(p.look.root.visible, "samuel is not to be seen from his side"); pl.focus_panel("work_gnd"); await wait(1.5); check(not p.look.root.visible, "samuel sits between the player and the screen (head %.2f m from the eye)" % P._cam.distance_to(p.eyes())); pl.unfocus(); await wait(1.5); check(p.look.root.visible, "samuel does not come back after the look at his screen")

func _solid() -> void:
	var p := People.at(&"GND"); await until(func(): return p.is_free(), 10.0); var b := Basis(Vector3.UP, p.yaw); pl.global_position = t.to_global(p.at + b * Vector3(0, 0, 1.5)); pl.yaw = p.yaw; await wait(1.0)
	Input.action_press("walk_forward"); await wait(1.5); Input.action_release("walk_forward"); var q: Vector3 = t.to_local(pl.global_position); check(Vector2(q.x - p.at.x, q.z - p.at.z).length() > 0.35, "the player walks into the seated person (%.2f m)" % Vector2(q.x - p.at.x, q.z - p.at.z).length())
	print("    stopped %.2f m from the back of the chair's person" % Vector2(q.x - p.at.x, q.z - p.at.z).length())
