extends RefCounted
## The security cameras: the equipment room is there for its picture and gone again afterwards, wherever the player is; the camera that follows
## a plane only picks one that it can see.
var f := []

func check(ok: bool, what: String) -> void: if not ok: f.append(what)

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "tower,panels,systems,interior,floors,player"}; tree.root.add_child(main)
	for i in 6: await tree.process_frame
	Game.start_shift({"seed": 5, "events": false, "traffic": 0.6}); for i in 6: await tree.process_frame
	var cams := TowerCameras.it; var fl: Node3D = Game.tower.floors; var room: SystemRoom = main.mods.systems.room
	if cams == null or fl == null: return ["cameras or floors missing"]
	cams.set_process(false); cams._peek(false)
	for l in [&"12", &"9", &"B", &"11"]:
		fl.go(l); for i in 20: await tree.process_frame
		var was := _state(room); check(not was.any(func(x: bool) -> bool: return x) or l == &"11", "%s: the equipment room is drawn although nobody is in it" % l)
		cams._peek(true); check(_state(room).all(func(x: bool) -> bool: return x), "%s: walls or machines are missing in the picture" % l)
		room._see(); check(_state(room).all(func(x: bool) -> bool: return x), "%s: the room disappears before the picture is taken" % l)
		cams._peek(false); check(_state(room) == was, "%s: the room does not look as before after the picture" % l)
	# the player comes up while a picture is being taken: the room must not stay hidden for good
	fl.go(&"9"); for i in 5: await tree.process_frame
	cams._peek(true); fl.go(&"11"); cams._peek(false); check(room.visible, "the player came up during a picture and the room is gone")
	# who is followed
	for i in 3000: Sim.step(0.1)
	Sim.wx.vis_sm = 10.0; Sim.wx.ceiling_ft = 12000.0; var eye: Vector3 = TowerCameras.SPOTS.follow[0]; var n := 0
	for a in Sim.aircraft: if TowerCameras.in_sight(a): n += 1; check(a.pos.distance_to(eye) < TowerCameras.FAR_FOLLOW, "%s is behind the end of the lens" % a.callsign)
	check(n > 0, "no plane in sight in fair weather")
	var who := TowerCameras._interesting(); check(who != null and TowerCameras.in_sight(who), "follows a plane out of sight")
	for a in Sim.aircraft:
		if TowerCameras.in_sight(a): continue
		Game.selected = a; cams._watch("follow"); check(cams.target != a.callsign, "%s is selected but too far, and still followed" % a.callsign); break
	Game.selected = null; Sim.wx.vis_sm = 0.1; check(TowerCameras._interesting() == null or TowerCameras.in_sight(TowerCameras._interesting()), "follows a plane inside the fog")
	_often(cams); await _light(cams, room)
	main.queue_free(); await tree.process_frame
	return f

## How often a camera films: eight times a second for one screen, twelve for several together, never for nobody, and no oftener than a screen far away asks (core/panel_screen.gd: every 0.7 s).
func _often(c: TowerCameras) -> void:
	for q: Array in [[{"gates": 0.1}, 8.0], [{"gates": 0.1, "roof": 0.12}, 12.0], [{"gates": 0.1, "roof": 0.1, "terminal": 0.1, "runway_n": 0.12}, 12.0], [{"gates": 0.7}, 1.43], [{"gates": 0.1, "roof": 0.7}, 7.4], [{}, 0.0]]:
		for i in 300: c._process(1.0 / 60.0)      # the ones before have gone to sleep
		var was: int = c.filmed.values().reduce(func(a: int, b: int) -> int: return a + b, 0); var t := 0.0; var next := {}
		for i in 1200:
			for k: String in q[0]: if t >= next.get(k, 0.0): next[k] = t + q[0][k]; c.view(k)
			c._process(1.0 / 60.0); t += 1.0 / 60.0
		var per: float = (c.filmed.values().reduce(func(a: int, b: int) -> int: return a + b, 0) - was) / 20.0; print("FILMS %.1f a second for %s" % [per, q[0]])
		check(per <= q[1] * 1.06 + 0.05 and per >= q[1] * 0.88 - 0.05, "%s: %.1f pictures a second instead of %.1f" % [q[0], per, q[1]])

## The light of the equipment room in its last picture is the one that is there now: switched off by hand, the emergency lamps switched on by hand, after a power cut, and when the generator has taken over
func _light(c: TowerCameras, room: SystemRoom) -> void:
	var tree := Engine.get_main_loop() as SceneTree; var b: Building = Game.building; var shot := [Vector3.ZERO]; var now := func() -> Vector3: return Vector3(room._light.x, room._light.y, 0.0)
	var wait := func(secs: float) -> void:
		for i in int(secs * 60.0):
			var n: int = c.filmed.get("equipment", 0); c.view("equipment"); c._process(1.0 / 60.0); if c.filmed.get("equipment", 0) != n: shot[0] = now.call()
			await tree.process_frame
	var same := func(what: String) -> void: check(shot[0].distance_to(now.call()) < 0.15, "%s: the picture of the equipment room shows the light %.1v, and it is %.1v" % [what, shot[0], now.call()])
	await wait.call(12.0); same.call("at first"); var lit: Vector3 = now.call()
	room.put("room_light", false); await wait.call(8.0); check(now.call().x < 0.1 and lit.x > 0.5, "the switch does nothing"); same.call("light switched off"); room.put("room_light", true); await wait.call(8.0); same.call("light switched on")
	b.knobs.emergency_lights = "ON"; await wait.call(8.0); check(now.call().y > 0.9, "the emergency lamps do not light by hand"); same.call("emergency lamps switched on by hand"); b.knobs.emergency_lights = "AUTO"; await wait.call(8.0); same.call("emergency lamps back on automatic")
	b.fail_mains(); await wait.call(8.0); same.call("power cut"); for i in 6: await wait.call(5.0)
	check(b.on_gen, "the generator has not taken over"); same.call("on the generator"); b.restore_mains(); for i in 6: await wait.call(5.0)
	same.call("electricity is back")

func _state(room: SystemRoom) -> Array: return room._room_hw.filter(func(n: Node3D) -> bool: return n != room._probe).map(func(n: Node3D) -> bool: return n.is_visible_in_tree())
