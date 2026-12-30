extends RefCounted
## What a watcher at the window sees of an accident in the air and of a fire that has been put out: wrecks fall, the glow ends.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase

func run() -> Array:
	var out := []; var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	Kit.fresh(); Game.state = Game.State.MENU
	var L = load("res://aircraft/aircraft_layer.gd").new(); tree.root.add_child(L); L.set_process(false)
	# ---- two aircraft meet at 1500 ft over the field, two more over the sea
	for where in [Vector3(900, 450, 0), Vector3(3600, 450, 600)]:
		var a := Kit.arrival("FAL1", "A320", "KELPP", "", {"pos": where, "heading": 90.0, "track": 90.0, "asg_heading": 90.0, "asg_alt": 1500.0, "ias": 160.0})
		var b := Kit.arrival("FAL2", "B738", "KELPP", "", {"pos": where + Vector3(30, 0, 0), "heading": 90.0, "track": 90.0, "asg_heading": 90.0, "asg_alt": 1500.0, "ias": 160.0})
		Sim.running = true; var worst := 0.0
		for i in 300:
			Sim.step(0.1); L._process(0.1)
			for ac in [a, b]: worst = maxf(worst, (L.visual_of(ac) as Node3D).position.distance_to(ac.pos))
		if a.phase != P.CRASHED or not a.on_ground: out.append("the two aircraft did not collide and fall: %s at %.0f m" % [a.phase_name(), a.pos.y])
		if worst > 3.0: out.append("a wreck hangs %.0f m from where it is" % worst)
		if not L.visuals[a].wrecked: out.append("no wreck where it came down")
		Sim.remove_aircraft(a); Sim.remove_aircraft(b); Sim.crashed = false
	# ---- an engine fire is out: the airframe must stop glowing
	var c := Kit.arrival("FIR1", "A320", "KELPP", "", {"pos": Vector3(900, 300, 0), "heading": 90.0, "track": 90.0, "asg_heading": 90.0, "asg_alt": 1500.0, "ias": 160.0}); c.on_fire = true; c.emergency = "engine"
	for i in 20: Sim.step(0.1); L._process(0.1)
	var lit: float = _glow(L, c); c.on_fire = false; c.emergency = ""
	for i in 20: Sim.step(0.1); L._process(0.1)
	if lit <= 0.0: out.append("a burning engine does not light the airframe")
	if _glow(L, c) > 0.0: out.append("the airframe still glows at %.2f after the fire is out" % _glow(L, c))
	Sim.running = false; Sim.aircraft.clear(); L.queue_free(); return out

func _glow(L, a: Aircraft) -> float:
	var g = L.visuals[a].vis.mat.get_shader_parameter("glow"); return float(g) if g != null else 0.0
