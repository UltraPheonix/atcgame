extends RefCounted
## Aircraft among each other on the ground: who goes first, giving way, holding, nose to nose, and a busy half hour without a scratch.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
var out := []

func taxiing(cs: String, type: String, x: float, z: float, hdg: float, rw := "27L", o := {}) -> Aircraft:
	var d := {"phase": P.TAXI_OUT, "assigned_runway": rw, "controller": &"GND", "has_clearance": true, "checked_in": true, "pos": Vector3(x, 0, z), "heading": hdg}
	d.merge(o, true)
	return Kit.departure(cs, type, "", "SALTY", d)

func take(k: Kit, what: String) -> void:
	for f in k.fails: out.append(what + ": " + f)

func gap(a: Aircraft, b: Aircraft) -> float:
	var s = Sim.separation
	var sa: Array = s._shape(a, Sim.state_of(a)); var sb: Array = s._shape(b, Sim.state_of(b))
	return minf(s._seg_gap(sa[0], sa[1], sb[0], sb[1]), minf(s._seg_gap(sa[0], sa[1], sb[2], sb[3]), minf(s._seg_gap(sa[2], sa[3], sb[0], sb[1]), s._seg_gap(sa[2], sa[3], sb[2], sb[3]))))

func watch(k: Kit, l: Array, min_gap: Array) -> void:
	for i in l.size():
		for j in range(i + 1, l.size()):
			if l[i] in Sim.aircraft and l[j] in Sim.aircraft and l[i].on_ground and l[j].on_ground: min_gap[0] = minf(min_gap[0], gap(l[i], l[j]))

func run() -> Array:
	for f in [_follow, _crossroads, _give_way, _hold, _nose_to_nose, _wait_for_push, _reroute, _pending, _soak.bind("WEST"), _soak.bind("EAST")]:
		var n := out.size()
		f.call()
		print("  %-16s %s" % [f.get_method().trim_prefix("_"), "ok" if out.size() == n else "FAILED"])
	return out

func _follow() -> void:
	var k := Kit.new(); Kit.fresh(); var g := [999.0]
	var a := taxiing("FOL1", "B77W", -400, -220, 90.0); var b := taxiing("FOL2", "A320", -640, -220, 90.0); var c := taxiing("FOL3", "C172", -760, -220, 90.0)
	k.until(func(): watch(k, [a, b, c], g); return a.phase == P.HOLD_SHORT and b.gs < 0.1 and c.gs < 0.1, 600.0, "three in a queue")
	if g[0] < 6.0 or g[0] > 60.0: k.bad("queue gap %.1f m" % g[0])
	for i in 100: k.step()
	print("    queue: gaps %.0f and %.0f m" % [gap(a, b), gap(b, c)])
	if gap(a, b) > 60.0 or gap(b, c) > 60.0: k.bad("the queue does not close up")
	k.cmd(a, {"t": "CONTACT", "pos": &"TWR"}); k.cmd(a, {"t": "TAKEOFF", "runway": "27L", "heading": -1})
	k.until(func(): return b.phase == P.HOLD_SHORT, 200.0, "the next one to move up")
	take(k, "follow")

func _crossroads() -> void:
	# one along A eastbound, one coming up connector G to join A: both reach the junction together
	for types in [["A320", "A320"], ["B748", "B77W"], ["C172", "A333"]]:
		var k := Kit.new(); Kit.fresh(); var g := [999.0]
		var a := taxiing("CRO1", types[0], 130, -220, 90.0); var b := taxiing("CRO2", types[1], 350, -70, 90.0)
		var r: Array = ["K_G", "B_G", "A_G"]
		b.pos = Vector3(290, 0, -70); k.cmd(b, {"t": "TAXI", "runway": "27L", "via": ["G", "A"], "entry": "A1"})
		k.until(func(): watch(k, [a, b], g); return a.phase == P.HOLD_SHORT or b.phase == P.HOLD_SHORT, 700.0, "both through the junction")
		if g[0] < 3.0: k.bad("%s and %s came within %.1f m" % [types[0], types[1], g[0]])
		print("    junction %s/%s: closest %.0f m, first %s" % [types[0], types[1], g[0], "A" if a.phase == P.HOLD_SHORT else "B"]); r.clear()
		take(k, "crossroads")

func _give_way() -> void:
	var k := Kit.new(); Kit.fresh(); var g := [999.0]
	var a := taxiing("GIV1", "A320", 200, -220, 90.0); var b := taxiing("GIV2", "A320", 200, -70, 90.0)
	k.cmd(b, {"t": "TAXI", "runway": "27L", "via": ["G", "A"], "entry": "A1"})
	k.cmd(a, {"t": "GIVE_WAY", "to": "GIV2"})
	k.until(func(): watch(k, [a, b], g); return b.phase == P.HOLD_SHORT or a.phase == P.HOLD_SHORT, 700.0, "to get there")
	if b.phase != P.HOLD_SHORT: k.bad("did not give way")
	if a.give_way_to != "": k.bad("still giving way")
	if g[0] < 3.0: k.bad("came within %.1f m" % g[0])
	take(k, "give way")

func _hold() -> void:
	var k := Kit.new(); Kit.fresh(); var a := taxiing("HOL1", "A320", 0, -220, 90.0)
	for i in 250: k.step()
	var v := a.gs; var p := a.pos
	k.cmd(a, {"t": "HOLD_POSITION"})
	k.until(func(): return a.holding and a.gs == 0.0, 30.0, "to stop")
	if v < 14.0 or v > 21.0: k.bad("taxis at %.0f kt" % v)
	if a.pos.distance_to(p) > 90.0: k.bad("needed %.0f m to stop" % a.pos.distance_to(p))
	p = a.pos
	for i in 200: k.step()
	if a.pos.distance_to(p) > 0.1: k.bad("creeps while holding")
	k.cmd(a, {"t": "CONTINUE_TAXI"})
	k.until(func(): return a.phase == P.HOLD_SHORT, 500.0, "to go on")
	take(k, "hold")

func _nose_to_nose() -> void:
	var k := Kit.new(); Kit.fresh(); var g := [999.0]
	var a := taxiing("NOS1", "A320", -300, -220, 90.0); var b := taxiing("NOS2", "B738", 500, -220, 270.0, "09R")
	k.until(func(): watch(k, [a, b], g); return a.request == &"STUCK" or b.request == &"STUCK" or (a.phase == P.HOLD_SHORT and b.phase == P.HOLD_SHORT), 400.0, "to notice that they are nose to nose")
	if g[0] < 3.0: k.bad("came within %.1f m" % g[0])
	var s := a if a.request == &"STUCK" else b
	var l: Array = Sim.available_commands(s, &"GND").filter(func(d): return d.primary)
	print("    stuck: %s asks at %.0f s, offered: %s, gap %.0f m" % [s.callsign, Sim.time, l.map(func(d): return d.label), gap(a, b)])
	if l.is_empty(): k.bad("nothing offered to the one that is stuck")
	k.cmd(s, {"t": "PUSHBACK", "face": ""})
	k.until(func(): watch(k, [a, b], g); return a.phase == P.HOLD_SHORT and b.phase == P.HOLD_SHORT, 900.0, "to get out of each other's way")
	if g[0] < 3.0: k.bad("came within %.1f m later" % g[0])
	take(k, "nose to nose")

func _wait_for_push() -> void:
	var k := Kit.new(); Kit.fresh(); var g := [999.0]
	var a := taxiing("PSH1", "A320", -350, -70, 90.0, "27L"); k.cmd(a, {"t": "TAXI", "runway": "27L", "via": ["K"], "entry": "A1"})
	var b := Kit.departure("PSH2", "B77W", "10", "SALTY", {"controller": &"GND", "has_clearance": true, "checked_in": true, "assigned_runway": "27L"})
	k.cmd(b, {"t": "PUSHBACK", "face": "E"})
	k.until(func(): watch(k, [a, b], g); return b.request == &"TAXI", 400.0, "to finish the push")
	k.cmd(b, {"t": "TAXI", "runway": "27L", "entry": "A1"})
	k.until(func(): watch(k, [a, b], g); return a.phase == P.HOLD_SHORT or b.phase == P.HOLD_SHORT, 900.0, "to reach the runway")
	if g[0] < 3.0: k.bad("came within %.1f m" % g[0])
	take(k, "push")

func _reroute() -> void:
	var k := Kit.new(); Kit.fresh(); var a := taxiing("RER1", "B738", -300, -220, 90.0)
	for i in 200: k.step()
	var d: Array = Sim.available_commands(a, &"GND").filter(func(x): return x.t == "TAXI")
	if d.is_empty(): k.bad("no taxi command while taxiing"); take(k, "reroute"); return
	var o: Array = d[0].params[2].options
	print("    routes offered: %s" % [o.map(func(x): return x.label + " (" + x.note + ")")])
	if o.size() < 2: k.bad("only %d route offered" % o.size())
	for x in o:
		k.cmd(a, {"t": "TAXI", "runway": "27L", "entry": "A1", "route": x.value, "via": x.via})
		for i in 60: k.step()
	k.until(func(): return a.phase == P.HOLD_SHORT, 700.0, "to arrive after three changes of mind")
	take(k, "reroute")

func _pending() -> void:
	var k := Kit.new(); Kit.fresh(); var a := Kit.departure("PEN1", "E190", "5", "EMBER", {"controller": &"GND", "has_clearance": true, "checked_in": true, "assigned_runway": "27L"})
	k.cmd(a, {"t": "PUSHBACK", "face": "E"})
	for i in 200: k.step()
	var d: Array = Sim.available_commands(a, &"GND").filter(func(x): return x.t == "TAXI")
	if d.is_empty() or not d[0].enabled: k.bad("no taxi command during the push")
	else: k.cmd(a, d[0].cmd)
	k.until(func(): return a.phase == P.TAXI_OUT, 120.0, "to taxi by itself after the push")
	if a.request == &"TAXI": k.bad("asks for taxi although it has it")
	take(k, "taxi during push")

## Half an hour of dense traffic, every aircraft handled with the suggested command only.
func _soak(flow: String) -> void:
	var k := Kit.new(); Kit.fresh({"flow": flow}); Sim.time_scale = 1.0
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var arr: String = Sim.rwy_config.arr[0]; var types := ["A320", "B738", "E190", "A321", "AT76", "B77W", "CRJ9", "A333"]; var n := 0
	var g := [999.0]; var done := [0, 0]; var stuck := {}; var worst := {}; var next_arr := 0.0; var next_dep := 5.0
	var t0 := Time.get_ticks_msec()
	var on_phase := func(a, _o, p):
		if p == P.CRASHED: k.bad("%s crashed at %s (t=%.0f)" % [a.callsign, a.pos, Sim.time])
	Bus.phase_changed.connect(on_phase)
	while Sim.time < 2400.0:
		k.step()
		if Sim.time >= next_arr and Sim.time < 1500.0:
			next_arr = Sim.time + 110.0; n += 1
			var ty: String = types[rng.randi() % types.size()]; var f := Airport.final_point(arr, 9.0)
			var taken: Array = Sim.aircraft.map(func(a): return a.stand)
			var s: String = Airport.find_stand(ty, taken)
			if s != "": Kit.arrival("SOA%d" % n, ty, "KELPP", s, {"phase": P.FINAL, "approach_runway": arr, "pos": Vector3(f.x, Airport.glide_y(9.0 * 1852.0), f.z), "controller": &"TWR", "checked_in": true})
		if Sim.time >= next_dep and Sim.time < 1400.0:
			next_dep = Sim.time + 95.0; n += 1
			var ty: String = types[rng.randi() % types.size()]
			var taken: Array = Sim.aircraft.map(func(a): return a.stand)
			var s: String = Airport.find_stand(ty, taken)
			if s != "": Kit.departure("SOD%d" % n, ty, s, ["SALTY", "EMBER", "DUNES", "WESTN"][n % 4], {"controller": &"GND", "has_clearance": true, "sched_time": 0.0})
		if int(Sim.time * 10) % 10 == 0:
			for a: Aircraft in Sim.aircraft.duplicate():
				if a.phase == P.ARRIVED and Sim.time - a.tags.arrived_time > 100.0: done[0] += 1; Sim.remove_aircraft(a); continue
				if a.controller == &"CTR" or a.phase == P.CLIMB and a.alt() > 4000.0: done[1] += 1; Sim.remove_aircraft(a); continue
				if a.request == &"PUSH" and Sim.aircraft.any(func(o): return o != a and o.on_ground and o.phase == P.PUSHBACK and absf(o.pos.x - a.pos.x) < 200.0): continue
				k.primary(a)
				if a.request == &"STUCK": stuck[a.callsign] = true
				var st = Sim.state_of(a)
				if a.phase in [P.TAXI_OUT, P.TAXI_IN, P.VACATING] and st.v == 0.0 and st.stopped_t > worst.get(a.callsign, [0])[0]: worst[a.callsign] = [st.stopped_t, st.block_why, a.pos, st.limit_kind, a.request]
			var l: Array = Sim.aircraft.filter(func(a): return a.on_ground and not a.phase in [P.PARKED, P.ARRIVED, P.CRASHED])
			watch(k, l, g)
			if g[0] < 2.5: k.bad("two came within %.1f m at t=%.0f" % [g[0], Sim.time]); break
	Bus.phase_changed.disconnect(on_phase)
	var slow := []
	for c in worst:
		if worst[c][0] > 150.0: slow.append([c, worst[c]])
	print("    soak %s: %d in, %d out, %d left, closest %.1f m, stuck calls %s, losses %s, long stops %s (%d ms)" % [flow, done[0], done[1], Sim.aircraft.size(), g[0], stuck.keys(), Sim.separation.losses.map(func(x): return x.text), slow, Time.get_ticks_msec() - t0])
	for a in Sim.aircraft: k.bad("%s is still there: %s at %s, %s, request %s, blocked by %s (%s)" % [a.callsign, a.phase_name(), a.pos, a.controller, a.request, Sim.state_of(a).block_by, Sim.state_of(a).block_why])
	take(k, "soak " + flow)
