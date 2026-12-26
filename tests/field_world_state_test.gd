extends RefCounted
## What the drawn airfield says must match AirportField: runway surface, birds, de-icing trucks, hydrant, radar, microburst, sounds; and what it costs.
const DT := 0.1
var fails := []
var f: AirportField
var w: FieldWorld
var cam: Camera3D

func ok(c: bool, m: String) -> void: if not c: fails.append(m)
func fresh(snow := 0.0, temp := 9.0, rain := 0.0) -> void: f = AirportField.new(5, Airport.stands.keys()); f.temp_c = temp; f.snow = snow; f.rain = rain; f.wind_kt = 6.0; Game.field = f; w.advance(0.0)
func go(t: float) -> void:
	for i in int(t):
		f.step(1.0)
		for k in 10: w.advance(DT)
func near(pair: String, k: int) -> Array: var q: Dictionary = Airport.PAIRS[pair]; return w.surface.at(Vector3(lerpf(q.x0, q.x1, (k + 0.5) / 3.0), 0, q.z))

func surface() -> void:
	fresh(0.0, 6.0, 0.9); go(240.0)
	for k in 3: var s: Dictionary = f.surface["09R/27L"][k]; ok(absf(near("09R/27L", k)[0] - s.water) < 0.12 + s.water * 0.1, "water on third %d: drawn %.2f, real %.2f" % [k, near("09R/27L", k)[0], s.water])
	f.break_part("drain_09R/27L_1"); go(400.0); ok(near("09R/27L", 1)[0] > near("09R/27L", 0)[0] * 1.4, "no puddles over the blocked drain")
	fresh(0.6, -4.0); go(420.0); var snow := near("09R/27L", 1)[1] as float; var real: float = f.surface["09R/27L"][1].snow; ok(absf(snow - real) < 0.3 + real * 0.15, "snow: drawn %.1f mm, real %.1f" % [snow, real]); ok(w.surface.cover > 0.9, "the grass is not white: %.2f" % w.surface.cover); ok(w.surface._passes.is_empty() or w.surface._passes[0][0].material_overlay != null, "no snow on the taxiways")
	f.order_job("plough", "09R/27L"); var j: Dictionary = f.jobs[0]; while j.state != "asks": go(5.0)
	f.permit(j.id); while j.state == "asks" or j.x < 0.5: go(2.0)
	var r: FieldSurface.Runway = w.surface.rwys["09R/27L"]; var e: float = r.edges.min(); var behind := w.surface.at(Vector3(e - 60.0, 0, -400)); var ahead := w.surface.at(Vector3(r.edges.max() + 60.0, 0, -400)); ok(behind[1] < 0.6, "%.1f mm of snow behind the ploughs" % behind[1]); ok(ahead[1] > 1.0, "%.1f mm of snow in front of the ploughs" % ahead[1]); ok(behind[6] > 4.0, "no ridge beside the ploughed part"); ok(r.edges.max() - r.edges.min() > 60.0, "the convoy is not in echelon")
	while j.state != "leaving": go(4.0)
	go(30.0); for k in 3: ok(near("09R/27L", k)[1] < 1.5, "third %d still has %.1f mm after the ploughs" % [k, near("09R/27L", k)[1]])
	fresh(0.0, 12.0); ok(w.surface.cover == 0.0, "snow on a warm day")

func life() -> void:
	fresh(); Sim.aircraft.clear(); f.flocks.append({"id": 1, "pos": Vector2(300, -330), "kind": "gulls", "n": 40, "away": false, "t": 0.0}); go(3.0); ok(w.life.flocks.size() == 1, "the flock is not drawn"); var b: FieldLife.Flock = w.life.flocks[1]; b.want_up = false; b.rest = 200.0; go(14.0); ok(b.up < 0.05, "the flock does not settle"); ok(absf(b.pos.z + 400.0) > 30.0, "birds sit on the runway")
	var ac := Aircraft.new(); ac.id = 501; ac.type = "A320"; ac.pos = Vector3(250, 0, -400); ac.heading = 90.0; ac.on_ground = true; ac.gs = 120.0; Sim.aircraft.append(ac); go(3.0); ok(b.fear > 0.6 and b.up > 0.5, "the birds do not mind an aircraft: fear %.2f, up %.2f" % [b.fear, b.up]); ok(w.sound.heard.any(func(h): return h[0] == "flutter"), "no wings heard"); Sim.aircraft.clear()
	f.flocks.clear(); go(45.0); ok(w.life.flocks.is_empty(), "a flock that has gone is still there"); f.drop_debris("09R/27L"); go(1.0); ok(w.life.debris.size() == 1, "nothing lies on the runway"); f.start_drone(Vector2(100, -200)); go(2.0); ok(w.life.drone != null, "no drone"); f.drone = {}; go(30.0); ok(w.life.drone == null, "the drone stays")

func ramp() -> void:
	fresh(0.3, -4.0); Sim.aircraft.clear(); var ac := Aircraft.new(); ac.id = 77; ac.type = "A320"; ac.pos = Airport.nodes["S" + str(Airport.stands.keys()[4])].p; ac.heading = 180.0; ac.on_ground = true; Sim.aircraft.append(ac); f.deice(77); go(110.0)
	var t: FieldRamp.Truck = w.ramp.trucks[0]; ok(f.deicing.busy.has(77), "de-icing did not begin"); ok(t.flow > 0.8, "truck 1 does not spray after 110 s (way left %.0f)" % (t.way.len - t.s if t.way != null else -1.0)); ok(t.v.pos.distance_to(ac.pos) < 45.0, "truck 1 is %.0f m away" % t.v.pos.distance_to(ac.pos)); ok(w.ramp.trucks[1].flow > 0.8, "truck 2 does not spray")
	for q in w.ramp.trucks: var l: Vector3 = Transform3D(Basis(Vector3.UP, Units.yaw(ac.heading)), ac.pos).affine_inverse() * q.v.pos; ok(absf(l.x) > 6.0, "a truck stands inside the fuselage: %s" % l)
	go(200.0); go(110.0); ok(w.ramp.trucks.all(func(q): return q.parked), "the trucks do not drive back"); Sim.aircraft.clear()

func machines() -> void:
	fresh(); var d := Node3D.new(); w.props._dish = d; w.add_child(d); f.break_part("radar"); w.advance(DT); var at := d.rotation.y; d.rotation.y += 0.4; w.advance(DT); ok(is_equal_approx(d.rotation.y, at), "the radar turns although it has failed"); f.fix_part("radar"); d.rotation.y += 0.4; w.advance(DT); ok(not is_equal_approx(d.rotation.y, at), "the radar is stuck for ever")
	f.start_burst(Vector2(600, -900)); go(90.0); ok(w.burst.strength > 0.9 and w.burst.shaft.visible, "no microburst to see"); ok(w.sound.level("burst") > 0.9, "no microburst to hear"); f.order_job("birds", "09R/27L"); var j: Dictionary = f.jobs[0]; while j.state != "asks": go(5.0)
	f.permit(j.id); go(50.0); ok(w.sound.heard.any(func(h): return h[0] == "bang"), "no bangs against the birds"); ok(w.sound.level("hum") > 0.0, "the substation is silent")
	for n in FieldSound.T: for i in maxi(1, FieldSound.T[n][1]): ok(ResourceLoader.exists(FieldSound.path(n, i + 1)), "missing sound " + FieldSound.path(n, i + 1))

func cost() -> void:
	fresh(0.6, -4.0); for i in 4: f.flocks.append({"id": i, "pos": Vector2(-500 + i * 300, -330), "kind": "gulls", "n": 50, "away": false, "t": 0.0})
	f.order_job("plough", "09R/27L"); var j: Dictionary = f.jobs[0]; while j.state != "asks": go(10.0)
	f.permit(j.id); go(40.0); var each := {}; var t0 := Time.get_ticks_usec(); for i in 400: w.advance(0.02)
	print("cost with everything out: ", snappedf((Time.get_ticks_usec() - t0) / 400000.0, 0.001), " ms a frame here; ", w.census())

func run() -> Array:
	var only := []; for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7).split(",")
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; Sim.aircraft.clear(); w = FieldWorld.new(); tree.root.add_child(w); w.set_process(false); cam = Camera3D.new(); tree.root.add_child(cam); cam.position = Vector3(0, 51.7, 92); cam.make_current()
	for q in ["surface", "life", "ramp", "machines", "cost"]: if only.is_empty() or q in only: call(q)
	w.queue_free(); cam.queue_free(); Game.field = null; await tree.process_frame; return fails
