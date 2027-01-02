extends RefCounted
## The lift, used the way a person uses it: W walks, the mouse turns the head, the game's own ray finds the button and E presses it. Nothing here calls the
## lift itself. Every stop and every ride between two stops, shut doors, doors that wait, electricity gone at any moment, fire alarm, a new shift on the way.
const S := 0.0021
var f := []
var p: Node
var t: Node3D
var fl: TowerFloors
var lift: TowerLift
var tree: SceneTree
var where := ""
var said: Array[String] = []

func check(ok: bool, what: String) -> bool:
	if not ok: f.append("%s: %s" % [where, what])
	return ok
func frames(n: int) -> void: for i in n: await tree.physics_frame
func loc() -> Vector3: return t.to_local(p.global_position)
func part(n: String) -> void: where = n; print("-- %s  (%d wrong so far)" % [n, f.size()])
func until(q: Callable, secs: float) -> bool:
	for i in int(secs * 60):
		if q.call(): return true
		await tree.physics_frame
	return q.call()

# ------------------------------------------------------------------ a person
## The mouse moves the view towards a direction, at most 9 degrees in a frame.
func _turn(yaw: float, pitch: float) -> float:
	var dy := wrapf(yaw - p.yaw, -PI, PI); var dp := pitch - float(p.pitch); var m := InputEventMouseMotion.new(); var s := S * float(Settings.get_v("control/mouse_sens"))
	m.screen_relative = Vector2(-clampf(dy, -0.16, 0.16) / s, -clampf(dp, -0.16, 0.16) / s); m.relative = m.screen_relative; p._unhandled_input(m); return maxf(absf(dy), absf(dp))

func look(at: Vector3) -> void:
	for i in 90:
		var d: Vector3 = (at - p.camera.global_position).normalized()
		if _turn(atan2(-d.x, -d.z), asin(d.y)) < 0.0015: break
		await tree.physics_frame
	await frames(3); await tree.process_frame; await tree.process_frame

func keys(a := {}) -> void:
	for k in ["walk_forward", "walk_back", "walk_left", "walk_right"]: if a.has(k): Input.action_press(k)
	else: Input.action_release(k)

func walk(x: float, z: float, secs := 9.0, say := true) -> bool:
	var stuck := 0; var last := loc()
	for n in int(secs * 60):
		var l := loc(); var d := Vector2(x - l.x, z - l.z)
		if d.length() < 0.12: keys(); await frames(8); return true
		_turn(atan2(-d.x, -d.y), -0.1); keys({"walk_forward": 1}); await tree.physics_frame
		stuck = stuck + 1 if l.distance_to(last) < 0.003 else 0; last = l
		if stuck > 45: break
	keys(); await frames(8); if say: check(false, "stuck at %s on the way to (%.2f, %.2f), against %s" % [loc().snappedf(0.01), x, z, _against()])
	return false

func _against() -> String:
	var q := PhysicsShapeQueryParameters3D.new(); var c := CapsuleShape3D.new(); c.radius = 0.36; c.height = 1.5; q.shape = c; q.transform = Transform3D(Basis(), p.global_position + Vector3(0, 0.95, 0)); q.collision_mask = p.collision_mask; q.exclude = [p.get_rid()]; var o: PackedStringArray = []
	for h in t.get_world_3d().direct_space_state.intersect_shape(q, 6): o.append("%s/%s" % [h.collider.get_parent().name, h.collider.name])
	return ", ".join(o)

func press_e() -> void:
	for down in [true, false]: var e := InputEventKey.new(); e.physical_keycode = KEY_E; e.pressed = down; p._unhandled_input(e); await frames(2)

## Look at a thing and press E. False when the ray does not find it.
func use(thing: Node3D, name: String) -> bool:
	await look(_middle(thing))
	if p._thing != thing: return check(false, "the aiming ray does not find %s but %s, standing at %s" % [name, p._thing.name if p._thing != null else "nothing", loc().snappedf(0.01)])
	await press_e(); return true

func _middle(n: Node3D) -> Vector3:
	for c in n.get_children(): if c is CollisionShape3D: return c.global_position
	return n.global_position

func _button_at(l: StringName) -> Node3D: return lift.calls[l] if lift.calls.has(l) else TowerLift._room().controls.lift_call

# ------------------------------------------------------------------ what a person does with a lift
## From anywhere in the lobby: to the button, press, wait for the doors, walk in.
func call_and_enter(l: StringName) -> bool:
	if not await walk(-4.95, 3.05): return false
	if not (lift.at == l and lift.state in ["open", "opening"]):
		if not await use(_button_at(l), "the call button on " + l): return false
		if not check(await until(func() -> bool: return lift.at == l and lift.state == "open", 26.0), "called to %s, but it is %s at %s, doors %.1f" % [l, lift.state, lift.at, lift.doors]): return false
	return await enter(l)

func enter(l: StringName) -> bool:
	if not await walk(-5.15, 3.35): return false
	if not await walk(-5.15, 4.95): return false
	return check(lift.inside() and fl.level == l, "walked in on %s, but stands at %s on level %s" % [l, loc().snappedf(0.01), fl.level])

func ride(to: StringName) -> bool:
	if not await use(lift.buttons[to], "the button for " + to): return false
	if not check(await until(func() -> bool: return lift.at == to and lift.state == "open", 26.0), "pressed %s, but it is %s at %s" % [to, lift.state, lift.at]): return false
	check(lift.inside() and absf(loc().y - TowerFloors.FLOOR[to]) < 0.08 and fl.level == to, "after the ride to %s stands at %s on level %s" % [to, loc().snappedf(0.01), fl.level]); return true

func leave() -> bool: return await walk(-5.15, 3.0)

func safe(what: String) -> void:
	var l := loc(); check(TowerFloors.FLOOR.values().any(func(y: float) -> bool: return absf(l.y - y) < 0.12), "%s: feet at height %.2f" % [what, l.y])
	var q := PhysicsShapeQueryParameters3D.new(); var c := CapsuleShape3D.new(); c.radius = 0.24; c.height = 1.6; q.shape = c; q.transform = Transform3D(Basis(), p.global_position + Vector3(0, 0.95, 0)); q.collision_mask = 1 | 32; q.exclude = [p.get_rid()]
	for h in t.get_world_3d().direct_space_state.intersect_shape(q, 3): check(false, "%s: stands inside %s/%s at %s" % [what, h.collider.get_parent().name, h.collider.name, l.snappedf(0.01)])

## By the stairs, to be somewhere without the lift.
func stairs(to: StringName) -> void: fl.go(to); await frames(12)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	if Game.tower == null or Game.player == null: return ["tower or player did not load"]
	if not main.mods.has("floors"): return ["floors is not in MODULES of core/main.gd"]
	for m in ["hud", "composer", "world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].free(); main.mods.erase(m)
	Game.world = null; t = Game.tower; p = Game.player; fl = main.mods.floors; lift = fl.lift; Bus.toast.connect(func(x: String, _k: String) -> void: said.append(x))
	Game.start_shift({"seed": 3, "events": false, "minutes": 0.0}); await frames(20)
	await _first(); await _all_rides(); await _calls(); await _shut(); await _between(); await _walls(); await _cut(); await _fire(); await _new_shift()
	keys(); print("rides ", lift.rides); return f

func _first() -> void:
	part("from the radar desk to the lift"); p.go_to_position(&"APP"); await until(func() -> bool: return not p._gliding, 4.0); await frames(30)
	if p.seated: await press_e(); await until(func() -> bool: return not p._gliding, 3.0)
	for q in [Vector2(-1.6, -2.6), Vector2(-3.6, 0.4), Vector2(-4.7, 2.2)]: if not await walk(q.x, q.y): fl.go(&"11"); await frames(6); break
	await walk(-4.95, 3.05); await look(_middle(_button_at(&"11"))); check(p.prompt_text.contains("lift"), "the hint at the button says '%s'" % p.prompt_text)

## Every ride from one stop to another, out into the lobby and back in between.
func _all_rides() -> void:
	part("every ride between two stops"); if not await call_and_enter(&"11"): return
	var left := {}; for a in TowerLift.STOPS: left[a] = TowerLift.STOPS.filter(func(b: StringName) -> bool: return b != a)
	var stack: Array[StringName] = [&"11"]; var way: Array[StringName] = []
	while not stack.is_empty():
		var a: StringName = stack.back()
		if left[a].is_empty(): way.push_front(stack.pop_back())
		else: stack.append(left[a].pop_front())
	var n := 0
	for i in range(1, way.size()):
		if not await ride(way[i]): return
		n += 1; if not await leave(): return
		safe("got out on " + way[i]); check(t.zone_of(p.camera.global_position) != &"lift", "still in the lift on " + way[i])
		if not await call_and_enter(way[i]): return
	print("   %d different rides" % n); await leave()

## Called while it stands on another floor.
func _calls() -> void:
	part("called from every stop while it is elsewhere")
	for l: StringName in [&"10", &"9", &"8", &"7", &"B", &"11"]:
		await stairs(l); await walk(-4.95, 3.05); check(lift.at != l, "it is already on " + l); if not await call_and_enter(l): continue
		var away: StringName = {&"10": &"8", &"9": &"B", &"8": &"10", &"7": &"11", &"B": &"7", &"11": &"9"}[l]; if await ride(away): await leave()
	where = "sent away, then called back"; await stairs(&"10"); if await call_and_enter(&"10"):
		if await use(lift.buttons[&"8"], "the button for 8"): await walk(-5.15, 3.0)                 # pressed and got out again
		check(await until(func() -> bool: return lift.at == &"8" and lift.state == "open", 20.0), "the empty lift does not go"); check(fl.level == &"10", "went along although outside"); safe("outside"); if await call_and_enter(&"10"): await leave()

func _shut() -> void:
	part("shut doors are shut")
	for l: StringName in [&"11", &"10", &"9", &"8", &"7", &"B"]:
		await stairs(l); await walk(-5.15, 3.2); if not await until(func() -> bool: return lift.state == "shut" or lift.at != l, 25.0): check(false, "doors never shut on " + l)
		await walk(-5.15, 4.9, 2.0, false); check(loc().z < 4.0, "walked through the shut doors on %s" % l); safe("in front of the shut doors on " + l); await walk(-5.15, 3.0)

## Walks in at every moment while the doors move.
func _between() -> void:
	part("between moving doors"); await stairs(&"9"); if not await call_and_enter(&"9"): return
	await leave()
	for i in 16:
		where = "between moving doors, try %d" % i
		if not (lift.at == &"9" and lift.state == "open"): if not await call_and_enter(&"9"): return
		else: await leave()
		elif lift.inside(): await leave()
		await walk(-5.15, 3.2); await until(func() -> bool: return lift.state == "closing", 14.0); await frames(i * 6); await walk(-5.15, 4.95, 2.5, false); safe("after squeezing")
		if lift.inside(): check(await until(func() -> bool: return lift.state == "open", 5.0), "shut in: %s" % lift.state); await leave()
		else: await walk(-5.15, 3.0)
		check(loc().z < 3.6, "did not get out again, stands at %s" % loc().snappedf(0.01))
	where = "somebody in the doorway"; if not await call_and_enter(&"9"): return
	if await use(lift.buttons[&"8"], "the button for 8"): await walk(-5.15, 4.12); await frames(60 * 14); check(lift.doors > 0.95 and lift.at == &"9", "doors at %.2f, lift on %s" % [lift.doors, lift.at]); safe("in the doorway"); await walk(-5.15, 3.0)

## Runs against every wall during a ride.
func _walls() -> void:
	part("running against the walls on the way"); await stairs(&"9"); if not await call_and_enter(&"9"): return
	for to: StringName in [&"B", &"11", &"8"]:
		if not await use(lift.buttons[to], "the button for " + to): return
		await until(func() -> bool: return lift.state == "moving", 6.0); var n := 0; Input.action_press("walk_fast")
		while not (lift.at == to and lift.state == "opening") and n < 60 * 20: keys({["walk_forward", "walk_left", "walk_back", "walk_right"][(n / 25) % 4]: 1}); _turn(p.yaw + 0.05, 0.0); await tree.physics_frame; n += 1; if not lift.inside(): break
		keys(); Input.action_release("walk_fast"); check(lift.inside(), "left the cabin on the way to %s: %s" % [to, loc().snappedf(0.01)]); await until(func() -> bool: return lift.state == "open", 6.0); safe("after the ride to " + to); await walk(-5.15, 4.95)
	await leave()

func _power(on: bool) -> void: Game.building.breakers["lift"] = "on" if on else "off"

func _cut() -> void:
	part("electricity gone"); await stairs(&"9")
	for q in [["doors shutting", 0.0], ["just left", 0.05], ["half way", 0.45], ["past the middle", 0.6], ["nearly there", 0.95]]:
		where = "electricity gone, " + q[0]; _power(true); await frames(10); if not await call_and_enter(fl.level): return
		var from := fl.level; var to: StringName = &"8" if from != &"8" else &"10"; if not await use(lift.buttons[to], "the button for " + to): return
		if q[1] == 0.0: await until(func() -> bool: return lift.state == "closing", 6.0); await frames(40)
		else: await until(func() -> bool: return lift.state == "moving" and lift.k >= q[1], 16.0)
		_power(false); await frames(5); check(not TowerLift.live(), "still has electricity")
		check(await until(func() -> bool: return lift.state == "open", 14.0), "nobody gets out: %s, doors %.2f" % [lift.state, lift.doors]); await leave(); safe("rescued"); check(loc().z < 3.6, "still inside")
		var was := said.size(); if await use(_button_at(fl.level), "the call button in the dark"): check(said.size() > was and said.back().contains("stairs"), "the button says nothing about the stairs")
	where = "electricity gone, called from another floor"; await stairs(&"11"); await walk(-4.95, 3.05); await use(_button_at(&"11"), "the call button on 11"); await frames(60 * 9); check(lift.at != &"11", "it came without electricity")
	_power(true); await frames(20); if await call_and_enter(&"11"): if await ride(&"9"): await leave()

func _fire() -> void:
	part("fire alarm"); var room := TowerLift._room(); if not check(room != null, "no equipment room"): return
	await stairs(&"9"); if not await call_and_enter(&"9"): return
	if not await use(lift.buttons[&"B"], "the button for B"): return
	await until(func() -> bool: return lift.state == "moving" and lift.k > 0.3, 12.0); room.set_fire("fire_cab", true); check(await until(func() -> bool: return lift.state == "open", 14.0), "alarm on the way: %s" % lift.state); await leave(); safe("after the alarm"); check(loc().z < 3.6, "still inside")
	await frames(60 * 14); check(lift.state == "open", "with the alarm on the doors are %s" % lift.state); var was := said.size(); var l := lift.at
	await enter(fl.level); await use(lift.buttons[&"9"], "a button during the alarm"); await frames(60 * 6); check(lift.at == l and lift.state == "open", "it drives during the alarm"); check(said.size() > was and said.back().contains("stairs"), "no word about the stairs"); await leave()
	where = "fire alarm, lift on another floor"; await stairs(&"10"); await walk(-4.95, 3.05); await use(_button_at(&"10"), "the call button during the alarm"); await frames(60 * 9); check(lift.at == l, "it came during the alarm")
	room.set_fire("fire_cab", false); await frames(30); where = "after the fire alarm"; if await call_and_enter(&"10"): if await ride(&"11"): await leave()

func _new_shift() -> void:
	part("a new shift begins on the way"); await stairs(&"8"); if not await call_and_enter(&"8"): return
	if not await use(lift.buttons[&"B"], "the button for B"): return
	await until(func() -> bool: return lift.state == "moving" and lift.k > 0.4, 12.0); Game.start_shift({"seed": 4, "events": false, "minutes": 0.0}); await frames(40); safe("a new shift"); check(not lift.inside(), "still in the cabin")
	await stairs(&"8"); if await call_and_enter(&"8"): await leave()
