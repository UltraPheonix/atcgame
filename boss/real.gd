class_name BossReal
extends RefCounted
## Makes an incident happen in the simulated machines, looks whether it is really over there, and does what an order says to the real switches.
## i._x is what the simulation knows about it: the trouble of systems/machines, {fault} of field/field.gd, {id} of systems/building.gd.

const P := Aircraft.Phase
const TRIPS := ["lift", "hvac_cab", "sockets", "glass_heat", "cab_lights"]
const SPARE := ["net_b", "flight_b", "voice_b", "radar_b"]
const ILS_KIND := ["loc", "gp"]

var b: BossBrain
var w: BossWorld
var _cut := {}

func _init(brain: BossBrain) -> void: b = brain; w = b.w
func bld() -> Building: return w.bld
func f() -> AirportField: return w.f
func _x(i: Dictionary) -> Dictionary: return i._x
func _pick(l: Array) -> Variant: return l[b.rng.randi() % l.size()] if not l.is_empty() else null

# ------------------------------------------------------------------ may it happen, and what is it about
func can(kind: String) -> bool:
	var k: Dictionary = BossKinds.K[kind]
	match k.src:
		"works": return w.works != null and not w.works.active.has(kind) and w.works.can(kind, SystemTrouble.KINDS[kind].part)
		"building":
			var d := bld(); if d == null: return false
			match kind:
				"power_cut", "brownout": return d.mains and not b.incidents.running("brownout" if kind == "power_cut" else "power_cut")
				"gen_stops": return not d.mains and not d.faults.has("gen_start") and Building.turning(d.gen)
				"cooling_fails": return d.live("cooling") and not d.faults.has("cooling")
				"breaker_trips": return TRIPS.any(func(c): return d.breakers[c] == "on")
				"server_hang": return not _servers().is_empty()
				"radar_down": return d.server_for("radar") != ""
				"radio_down": return d.live("radio_main") and not d.faults.has("radio_main")
		"field":
			if f() == null: return false
			match kind:
				"power_line": return f().has_power() and not f().faults.has("feed_north") and not f().faults.has("feed_south")
				"radar_head": return not f().faults.has("radar") and (w.works == null or not w.works.active.keys().any(func(x): return x.begins_with("radar_")))
				"debris": return f().debris.is_empty() and Sim.closed_runways.size() < 2
				"drone": return f().drone.is_empty()
				"fuel_pump_farm": return not f().faults.has("pump_A") or not f().faults.has("pump_B")
				"ils": return not w.f.usable(w.landing()).is_empty() and not ILS_KIND.any(func(x): return f().faults.has("%s_%s_1" % [x, w.landing()]) or f().faults.has("%s_%s_2" % [x, w.landing()]))
				"fire_engine": return f().trucks.any(func(t): return t.state == "station")
				"bridge", "fuel_spill", "big_spill": return not w.parked().is_empty()
				"frost": return f().temp_c < 3.0
			return true
		"plane": return _plane(kind) != null
	match kind:
		"holding": return _holding() >= 2
		"flat_tyre": return Sim.aircraft.any(func(a): return a.phase == P.TAXI_IN or a.phase == P.TAXI_OUT)
		"gate_blocked", "tow_broken", "flight_crew": return not w.parked().is_empty()
		"desk_ill": return b.staff.reserves("GND").any(func(c): return c.desk == "")
		"phones_dead": return bld() == null or bld().board.UPS
		"lift_stuck": return bld() == null or bld().live("lift")
		"blackout": return bld() != null and bld().mains and not bld().faults.has("gen_start") and bld().ups_share() > 0.9 and not b.incidents.running("brownout")
		"deaf": return bld() != null and bld().mains and bld().server_for("radar") != "" and bld().live("radio_main") and not bld().faults.has("radio_main")
		"tower_fire": return b.w.works == null or b.w.works.fire.alarm == "" and not b.desk.evacuated
		"big_storm": return BossOpWorld.can_storm() and not Sim.wx.thunder or Sim.wx.thunder and Sim.wx.gust_kt > 24.0
		"intruder": return Sim.closed_runways.is_empty()
	return true
func _servers() -> Array: return Building.SERVERS.keys().filter(func(s): return bld().servers[s].state == Building.Srv.RUN and not bld().faults.has(s) and not s.begins_with("radar"))
func _holding() -> int: return w.held + Sim.aircraft.filter(func(a): return a.phase == P.ARRIVAL and not a.on_ground).size() / 2
func _plane(kind: String) -> Aircraft:
	var l: Array
	match kind:
		"skid": l = Sim.aircraft.filter(func(a): return a.phase == P.ARRIVAL and a.emergency == "" and a.pax > 0 and a.airline != "" and not a.on_ground and BossOpWorld.eta(a) > 70.0 and BossOpWorld.eta(a) < 420.0 and Sim.closed_runways.is_empty())
		"bird_strike", "engine_fail": l = Sim.aircraft.filter(func(a): return a.phase == P.CLIMB and a.emergency == "" and a.airline != "" and a.alt() > 400.0 and a.alt() < 6000.0)
		_: l = Sim.aircraft.filter(func(a): return a.phase == P.ARRIVAL and a.emergency == "" and a.pax > 0 and a.airline != "")
	return _pick(l)

## A plane that still stands where another one is meant to come, the next one first. That one's name goes into r: {waiting, waiting_cs}
func _in_the_way(r: Dictionary) -> Aircraft:
	var best := {}; var on: Aircraft = null
	for a: Aircraft in w.parked():
		for v: Dictionary in b.gates._visits: if v.stand == a.stand and v.ac_id != 0 and v.ac_id != a.id and v.kind == "arrival" and v.state in ["inbound", "landed"] and v.callsign != "" and (best.is_empty() or v.t0 < best.t0): best = v; on = a
	if on != null: r.waiting = best.ac_id; r.waiting_cs = best.callsign
	return on
## False when it cannot happen now after all
func begin(i: Dictionary) -> bool:
	var k: String = i.kind; var r: Dictionary = i.ref; var n := {}
	if r.pair == "":
		r.end = w.landing() if b.rng.randf() < 0.6 or k in ["ils", "vis_sensor", "drone", "lights"] else w.departing(); r.pair = w.pair_of(r.end)
	if r.end == "": r.end = w.landing() if w.pair_of(w.landing()) == r.pair else w.departing()
	if i._k.place == "desk" and r.desk == "": r.desk = _busiest() if k == "desk_full" else ["DEL", "GND", "TWR", "APP"][b.rng.randi() % 4]
	if i._k.place == "stand" and r.stand == "":
		var a: Aircraft = _in_the_way(r) if k == "gate_blocked" else null
		if k in ["fuel_spill", "big_spill"]: for v in Sim.vehicles: if v is Dictionary and v.kind == "fuel" and v.state == "service": a = Sim.by_id(v.ac_id)
		if a == null or not Airport.stands.has(a.stand): a = _pick(w.parked())
		if a == null: r.stand = Airport.stands.keys()[b.rng.randi() % Airport.stands.size()]
		else: r.stand = a.stand; r.callsign = a.callsign; r.ac_id = a.id
	match String(i._k.src):
		"works":
			var part: String = SystemTrouble.KINDS[k].part; n = {"kind": k, "title": i.title, "large": false, "t": 0.0, "solved": false, "phase": "on", "left": 0.0, "opts": {}, "part": part}
			if k == "tx_stuck": n.opts.pos = _pick(["DEL", "GND", "TWR", "APP"])
			if k == "mast_stuck": n.opts.end = r.end
			w.works.begin(n)
			if k == "tx_stuck": r.desk = n.pos
			if k == "fibre_cut": w.works.fibre._mend[n.way] = 1e9          # nobody repairs a cable before somebody has called them
		"building":
			var d := bld()
			match k:
				"power_cut": d.fail_mains(-1.0, "town")
				"gen_stops": d.break_part("gen_start"); d._gen_stop()
				"cooling_fails": d.break_part("cooling")
				"breaker_trips":
					n.id = _pick(TRIPS.filter(func(c): return d.breakers[c] == "on"))
					if n.id == null: return false
					d.trip(n.id)
				"server_hang":
					n.id = r.machine if Building.SERVERS.has(r.machine) else _pick(_servers())
					if n.id == null: return false
					d.break_part(n.id); r.machine = n.id
				"radar_down": d.break_part("radar_a"); d.break_part("radar_b")
				"radio_down": d.break_part("radio_main")
				"brownout": n.volts = b.rng.randf_range(305.0, 330.0)
		"field": _field_begin(i, n)
		"plane":
			var a := _plane(k) if r.ac_id == 0 else Sim.by_id(r.ac_id); if a == null: return false
			r.callsign = a.callsign; r.ac_id = a.id; _plane_begin(k, a); if r.pair == "": r.pair = b.w.pair_of(a.runway if "runway" in a and str(a.runway) != "" else b.w.landing())
		_:
			match k:
				"flat_tyre":
					var a: Aircraft = _pick(Sim.aircraft.filter(func(o): return o.phase in [P.TAXI_IN, P.TAXI_OUT])); if a == null: return false
					r.callsign = a.callsign; r.ac_id = a.id; r.stand = a.stand; n.taxi = Airport.nearest_node(a.pos, ["taxi"]); i.place = "taxi:" + n.taxi; i.where = "Taxiway " + n.taxi.left(1)
				"deer", "stranger": pass
				"lift_stuck": if bld() != null and bld().breakers.lift == "on": bld().set_breaker("lift", false); n.lift = true
				"ground_power": b.plants.power = 0.0
				"deice_short": if f() != null: n.fluid = f().deicing.fluid_l; f().deicing.fluid_l = minf(f().deicing.fluid_l, 4200.0)
				"fence_hole": b.plants.fence_hole = true
				"desk_ill":
					var who: String = r.person if b.staff.p.has(r.person) else b.staff.seat.get(r.desk, ""); if not b.staff.p.has(who) or b.staff.p[who].ill and r.person == "": return false
					b.staff.p[who].ill = true; r.person = who
				"desk_full": r.person = b.staff.seat.get(r.desk, "")
				"close_call": r.desk = r.desk if r.person != "" else ("APP" if b.rng.randf() < 0.6 else "TWR"); r.person = b.staff.seat.get(r.desk, "") if r.person == "" else r.person
				"tyre_burst", "long_landing": _drop(i)
	i._x = n; return true
## It has begun a while ago, and is noticed only now
func begin_with(i: Dictionary, x: Dictionary) -> void:
	i._x = x; var r: Dictionary = i.ref; r.end = w.landing(); r.pair = w.pair_of(r.end)
func _busiest() -> String:
	var o := "GND"; for d in ["DEL", "TWR", "APP"]: if b.staff.load_of(d) > b.staff.load_of(o): o = d
	return o
func _field_begin(i: Dictionary, n: Dictionary) -> void:
	var a := f(); var r: Dictionary = i.ref; var z: float = Airport.PAIRS[r.pair].z; var e := AirportField.end_pos(r.end)
	match i.kind:
		"drain": n.fault = "drain_%s_%d" % [r.pair, b.rng.randi() % 3]
		"frost": for s in a.surface[r.pair]: if s.chem < 0.25: s.ice = maxf(s.ice, b.rng.randf_range(0.25, 0.6)); s.temp = minf(s.temp, -1.0)
		"birds": a.flocks.append({"id": a._next, "pos": Vector2(b.rng.randf_range(-900.0, 1100.0), z + b.rng.randf_range(-70.0, 70.0)), "n": b.rng.randi_range(35, 60), "kind": "gulls", "away": false, "t": 0.0}); n.flock = a._next; a._next += 1; a.changed.emit("birds")
		"power_line": n.fault = "feed_" + a.grid
		"lights": n.fault = "reg_als_%s/%s" % [r.end, "A" if b.rng.randf() < 0.5 else "B"]
		"ils": n.fault = "%s_%s_%d" % [ILS_KIND[b.rng.randi() % 2], r.end, a.ils[r.end].tx]; i.system = "ils_" + r.end
		"debris": a.drop_debris(r.pair, -1.0, ["a piece of tyre", "a metal strip", "a wheel cover"][b.rng.randi() % 3]); i.system = "runway_n" if r.pair == AirportField.PAIRS[0] else "runway_s"
		"fire_engine": n.fault = "truck_%d" % (1 + maxi(0, a.trucks.find_custom(func(t): return t.state == "station")))
		"fuel_pump_farm": n.fault = "pump_A" if not a.faults.has("pump_A") else "pump_B"
		"bags": n.fault = "belt_%d" % (1 + b.rng.randi() % 3)
		"bridge": n.fault = "bridge_" + r.stand
		"wind_sensor": n.fault = "wind_" + r.end
		"vis_sensor": n.fault = "rvr_%s_%d" % [r.pair, AirportField.order(r.end)[0]]
		"radar_head": n.fault = "radar"
		"drone": a.start_drone(e + Vector2(signf(e.x) * b.rng.randf_range(500.0, 1800.0), -300.0 if r.pair == AirportField.PAIRS[0] else 260.0))
		"fuel_spill": a._note("fuel", "Fuel spill at stand %s" % r.stand)
	if i.kind == "frost": i.system = "runway_n" if r.pair == AirportField.PAIRS[0] else "runway_s"
	if n.has("fault"): a.break_part(n.fault)
func _plane_begin(k: String, a: Aircraft) -> void:
	if BossKinds.K[k].has("op"):                       # the story says what the pilot says
		if k == "skid": return                           # nobody knows it yet
		a.emergency = {"engine_fail": "engine", "gear_stuck": "gear"}.get(k, "medical"); a.sched_time = maxf(a.sched_time, Sim.time + 380.0) if a.phase == P.ARRIVAL else a.sched_time
		if k == "engine_fail": Sim.events._return_to_field(a, 4000.0)
		if k == "gear_stuck": a.tags.gear_stuck = true; a.gear = 0.35
		return
	a.emergency = {"bird_strike": "bird", "engine_fail": "engine", "smoke_cabin": "medical", "low_fuel": "fuel", "gear_stuck": "gear"}[k]
	match k:
		"bird_strike", "engine_fail": Sim.events._return_to_field(a, 4000.0); a.on_fire = k == "engine_fail" and b.rng.randf() < 0.3; _call(a, &"MAYDAY" if k == "engine_fail" else &"PAN", {"intentions": "request vectors for an immediate return"})
		"smoke_cabin": _call(a, &"MAYDAY", {"text": "we have smoke in the cabin", "intentions": "request the nearest runway and the fire engines"})
		"low_fuel": a.fuel_min = b.rng.randf_range(20.0, 24.0); _call(a, &"MAYDAY", {"text": "we are down to %d minutes of fuel" % int(a.fuel_min), "intentions": "request priority to the nearest runway"})
		"gear_stuck": a.tags.gear_stuck = true; a.gear = 0.35; _call(a, &"PAN", {"text": "one wheel does not come down", "intentions": "request a long final and the fire engines"})
	Bus.emergency_started.emit(a, a.emergency)
func _call(a: Aircraft, kind: StringName, data := {}) -> void: if b.with_radio: Radio.pilot_call(a, kind, data)
## Which plane it was: the one that is on the runway now, or the last that landed
func _drop(i: Dictionary) -> void:
	for a: Aircraft in Sim.aircraft: if a.phase in [P.LANDING_ROLL, P.VACATING] and a.airline != "": i.ref.callsign = a.callsign; return

# ------------------------------------------------------------------ while it goes on
func tick(i: Dictionary, dt: float) -> void:
	var x: Dictionary = i._x
	match i.kind:
		"brownout": if bld().mains and i._hold > 0.0: bld().mains_volts = minf(bld().mains_volts, x.volts + 6.0 * sin(b.time * 2.3) + 4.0 * sin(b.time * 7.1))
		"drone": if f() != null and not f().drone.is_empty(): f().drone.t = minf(f().drone.t, 300.0) if not Firm.single() else maxf(f().drone.t, 220.0)      # over the only runway it is gone after four minutes at the latest
		"deice_short": if f() != null: f()._said.erase("fluid")
		"gate_blocked", "bridge", "tow_broken", "flight_crew", "flat_tyre": _stay(i, dt)
		"fuel_spill", "stand_fire", "truck_crash": if f() != null and f().fuel_stop: _pressed(i, "switch:fuel_stop")
		"gen_stops": if bld().gen2_mode == "RUN" and Building.turning(bld().gen2): _pressed(i, "switch:gen2")
	if x.has("t") and x.has("part"): x.t += dt
	if i._k.src == "plane": _fly(i, dt)
	if i.kind == "drone" and x.has("t") == false: x.t = 0.0
## It cannot leave while this is not settled
func _stay(i: Dictionary, dt: float) -> void:
	var a: Aircraft = Sim.by_id(i.ref.ac_id) if i.ref.ac_id != 0 else null; if a == null: return
	if a.phase == P.PARKED: w.delay(a, dt); b.gates.why[a.id] = i.title
	if i.kind == "flat_tyre" and a.phase in [P.TAXI_IN, P.TAXI_OUT]: _halt(a, true)
func _halt(a: Aircraft, on: bool) -> void:
	var st: Variant = Sim.state_of(a); if st != null: st.hold_cmd = on; a.holding = on or st.at_stop
	if on: a.tags["stuck"] = "We can't move, we've got a flat tire"
	else: a.tags.erase("stuck")
## He has done it with the real button, wherever that is: then the incident knows, and does not offer it once more
func _pressed(i: Dictionary, id: String) -> void:
	if i._used.has(id): return
	for wy: Dictionary in i._ways:
		if wy.id != id: continue
		i._used[id] = "yes"; i._hold = minf(i._hold, wy.get("hold", 1.0)); i.proposal = {}
		for v: String in String(wy.get("fx", "")).split(" ", false): i._fx.append(v)
		b.incidents._refresh(i)
## How it gets worse once the plane stands: what the crew said in the air is over
const DOWN := ["%s stands on the runway, and it can't move before somebody has looked at it.", "The crew of %s wants to know where the fire engines are.", "They've opened the doors of %s themselves. There are people walking on the runway!"]
func _fly(i: Dictionary, dt: float) -> void:
	if i._landed: return
	var a: Aircraft = Sim.by_id(i.ref.ac_id)
	if a == null or a.phase == P.CRASHED: i._landed = true; i._eta = 0.0; i.heat = 0.99 if a != null else i.heat
	elif a.on_ground and a.gs < 30.0:
		i._landed = true; i._eta = 0.0; i.place = "runway:" + (w.pair_of(a.assigned_runway)); i.pos = a.pos; var late := not _ready_for(i)
		b.incidents._tell(i, i.told.who, "%s is down, and %s." % [i.ref.callsign, "nobody's there yet" if late else "we're right beside it"]); b.say(i.told.who, "%s is down. Where are the engines?" % i.ref.callsign if late else "%s is down, and the engines are right behind it." % i.ref.callsign, "radio")
		for n: int in i._needs.size():      # nobody has to clear the way for it any more
			if i._needs[n].role != "liaison" or i._needs[n].done: continue
			i._needs[n].done = true; i._needs[n].task = 0; for t: Dictionary in i.tasks: if t.need == n and t.state in ["waits", "going", "working"]: b.incidents._free(t)
		if late: i.heat = minf(0.99, i.heat + 0.18); b.day.hit("people", 3.0, "%s landed and nobody was ready" % i.ref.callsign, i.id)
		else: b.day.good("safety", 3.0, "%s landed, everybody was ready" % i.ref.callsign)
	else:
		i._eta = 60.0 + Units.dist_nm(a.pos, Vector3.ZERO) / 165.0 * 3600.0; i.pos = a.pos
		if i.kind == "low_fuel": a.fuel_min = maxf(0.6, a.fuel_min - dt / 60.0)
		if i.kind == "gear_stuck" and b.time - i.t0 > 240.0: a.tags.erase("gear_stuck")
		if b.time - i.t0 > 1500.0:                                   # nobody has brought it down here: it goes to Port Alder while it still can
			i._landed = true; i._eta = 0.0; i.heat = maxf(i.heat, 0.9); a.emergency = ""; a.on_fire = false; b.day.hit("safety", 4.0, "%s had to go to Port Alder" % i.ref.callsign, i.id); b.day.hit("on_time", 3.0, "%s had to go to Port Alder" % i.ref.callsign, i.id); b.incidents._tell(i, i.told.who, "It could not wait for us. It goes to Port Alder."); b.say(i.told.who, "They couldn't wait for us. They're going to Port Alder.", "radio"); b.w.leave(a, "we can't wait any longer"); i._worst = 3; b.incidents._close(i, "Gone to Port Alder")
## The engines stand at the runway: they wait there, or they have been there. Who else has something to do for it does not count
func _ready_for(i: Dictionary) -> bool:
	for n: int in i._needs.size(): if i._needs[n].role == "fire" and (i._needs[n].done or i.tasks.any(func(t: Dictionary) -> bool: return t.need == n and t.state == "working")): return true
	return false
## The tower works well enough by some way round
func eased(i: Dictionary) -> bool:
	match String(i._k.src):
		"works": return i._x.t > 3.0 and w.works.ok(i._x)
		"field": return i.kind == "ils" and f().ils[i.ref.end].tx != int(String(i._x.fault).right(1)) or i.kind == "power_line" and i._x.fault != "feed_" + f().grid
	return i.kind == "power_cut" and bld().gen2 == Building.Gen.RUN
## Really repaired, by whoever it was: a person who was sent, a switch the boss turned himself, a colleague
func fixed(i: Dictionary) -> bool:
	var x: Dictionary = i._x
	if b.time - i.t0 < 5.0: return false
	match String(i._k.src):
		"works": return w.works.over(x)
		"building":
			var d := bld()
			match i.kind:
				"power_cut": return not d.outages.has("town")
				"gen_stops": return not d.faults.has("gen_start") and (d.mains or Building.turning(d.gen))
				"cooling_fails": return not d.faults.has("cooling") and d.live("cooling")
				"breaker_trips": return d.breakers[x.id] == "on"
				"server_hang": return d.running(x.id)
				"radar_down": return d.running("radar_a") and d.running("radar_b")
				"radio_down": return not d.faults.has("radio_main")
		"field":
			if x.has("fault"): return not f().faults.has(x.fault)
			match i.kind:
				"frost": return f().surface[i.ref.pair].all(func(s): return s.ice < 0.04)
				"birds": return not f().flocks.any(func(o): return o.id == x.flock and not o.away)
				"debris": return not f().debris.has(i.ref.pair)
				"drone": return f().drone.is_empty()
	return i.kind == "wind_turned" and b.runways.tail(w.landing()) < 5.0
func may_close(i: Dictionary) -> bool: return i._k.src != "plane" or i._landed

# ------------------------------------------------------------------ repairs and ways
## Somebody has finished this need. Number 0 is the thing itself
func mend(i: Dictionary, n: int) -> void:
	if n != 0: return
	var x: Dictionary = i._x; var d := bld()
	match String(i._k.src):
		"works": if not w.works.over(x): w.works.repair(x)
		"building":
			match i.kind:
				"power_cut": d.restore_mains("town")
				"gen_stops": d.faults.erase("gen_start"); d.reset_gen(); d.set_gen_mode("AUTO")
				"cooling_fails": d.set_breaker("cooling", true); d.set_knob("cooling_on", true); d.fix_part("cooling")
				"breaker_trips": d.set_breaker(x.id, true)
				"server_hang": d.set_breaker(Building.SERVERS[x.id][1], true); if not d.running(x.id): d.restart_server(x.id)
				"radar_down": for s in ["radar_a", "radar_b"]: if not d.running(s): d.restart_server(s)
				"radio_down": d.fix_part("radio_main"); for q in d.radio_sel: d.set_radio(q, "MAIN")
		"field":
			if x.has("fault"): f().fix_part(x.fault)
			match i.kind:
				"frost": for s in f().surface[i.ref.pair]: s.ice = minf(s.ice, 0.02); s.chem = maxf(s.chem, 0.6)
				"birds": for o in f().flocks: if o.id == x.flock: o.away = true
				"debris": f().debris.erase(i.ref.pair)
				"drone": f().drone = {}; f().changed.emit("drone")
		_:
			match i.kind:
				"ground_power": b.plants.power = 1.0
				"deice_short": if f() != null: f().deicing.fluid_l = 18000.0
				"fence_hole": b.plants.fence_hole = false
				"gate_blocked": b.gates.clear_stand(i)
				"holding": w.stop_until = Sim.time + 240.0

func way_block(i: Dictionary, wy: Dictionary) -> String:
	var so := already(i, wy); if so != "": return so
	match String(wy.id):
		"switch:grid": return "" if not f().faults.has("feed_" + ("south" if f().grid == "north" else "north")) else "The other line is dead too"
		"switch:tx": return "" if not f().faults.has("%s_%s_%d" % [String(i._x.fault).get_slice("_", 0), i.ref.end, 3 - f().ils[i.ref.end].tx]) else "The other transmitter is broken too"
		"switch:gen2": return "" if bld().fuel2 > 1.0 else "It has no fuel"
		"switch:generator", "switch:quick": if i.kind in ["brownout", "transformer_hot"]: return _no_generator()
		"tell:join": return "" if b.staff.p.has(b.staff.seat.get(_beside(i.ref.desk), "")) and b.staff.joined[i.ref.desk] == "" else "The neighbour has two desks already"
		"tell:relief": return "" if b.staff.reserves(i.ref.desk).any(func(c): return c.desk == "") else "Nobody is free to take over"
		"tell:gate": return "" if b.gates.free_stands("terminal").free > 0 else "No other gate is free"
		"close:rwy", "tell:one_runway": return "" if Sim.closed_runways.size() - int(Sim.closed_runways.has(i.ref.pair)) < 1 else "The other runway is closed already"
	return ""
## Why neither generator can take the tower now, "" = one of them can
func _no_generator() -> String:
	var d := bld(); if d.gen == Building.Gen.RUN or d.gen2 == Building.Gen.RUN: return ""
	if d.faults.has("gen_start"): return "The generator does not start"
	if d.gen_mode == "OFF": return "They're working on the generator" if b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == "gen1" and s.state == "working") else "Its key is on Off"
	return "" if d.fuel > 1.0 else "It has no fuel"
## What the machines show has happened, whoever did it: by itself, on the Systems screen, or because of another incident. Nobody can order it once more
func already(i: Dictionary, wy: Dictionary) -> String:
	var d := bld(); var fire: FireSite = w.works.fire if w.works != null else null; var water: Object = w.works.water if w.works != null else null
	match String(wy.id):
		"switch:gas": if fire != null and fire.gas in ["out", "empty"]: return "The gas is in already" if fire.gas == "out" else "The bottles are empty"
		"switch:quick":
			if i.kind == "hall_smoke" and d != null and not d.live("rack_c"): return "Rack C is off already"
			if i.kind in ["water_leak", "water_air", "water_filter"] and water != null and water.fresh: return "The flaps are open already"
		"switch:fresh": if water != null and water.fresh: return "The flaps are open already"
		"switch:bypass": if water != null and water.bypass: return "It goes round the filter already"
		"switch:branch": if water != null and not water.branch.get(str(i._x.get("branch", "A")), true): return "That pipe is shut already"
		"switch:gen2": if d != null and d.gen2_mode == "RUN": return "It's running already"
		"switch:generator": if d != null and d.transfer == "GEN": return "The generator has it already"
		"switch:spare": if d != null and not SPARE.any(func(s: String) -> bool: return bool(d.server_switch.get(s, true))): return "They're off already"
		"switch:save":
			if d != null and i.kind == "gen_stops" and d.breakers["rack_c"] == "off": return "They're off already"
			if d != null and i.kind == "transformer_hot" and not ["glass_heat", "sockets"].any(func(c: String) -> bool: return d.breakers[c] == "on"): return "They're off already"
		"switch:standby": if d != null and not d.radio_sel.values().any(func(v: String) -> bool: return v != "STANDBY"): return "They all have the spare radio already"
		"switch:lock": if w.works != null and not w.works.doors.open.has(i._x.get("door", "")): return "It's shut already"
		"switch:fuel_stop": if f() != null and f().fuel_stop: return "All pumps are off already"
		"switch:lowvis": if f() != null and f().low_vis: return "The fog rules are on already"
		"switch:camera": if d != null and not d.live("rack_c") or w.works != null and w.works.fire.dark > 0.0: return "The cameras are dark"
		"close:stand", "close:apron": if f() != null and not w.neighbours(i.ref.stand).any(func(s: String) -> bool: return str(f().stands.get(s, {}).get("closed", "x")) == ""): return "They're closed already"
	return ""
static func _beside(d: String) -> String: return {"DEL": "GND", "GND": "TWR", "TWR": "GND", "APP": "TWR"}[d]
## What it is like now, in the words of whoever did it. An order that only holds it must not sound as if everything were all right again. "kind/order" comes before "order"
const NOW := {
	"switch:quick": "Changed over.", "line_fails/switch:quick": "Changed over. The other line's carrying it now.", "transformer_hot/switch:quick": "The generator's carrying it now. The transformer can cool down.", "fuel_pump/switch:quick": "The other pump's running. The generator's getting its fuel.",
	"battery_string/switch:quick": "That string is off. The others carry it.", "pump_stops/switch:quick": "The other pump's running. The water's moving again.", "chiller_trips/switch:quick": "The other chiller's running.", "water_leak/switch:quick": "We've got outside air in the hall now. The water still runs out.",
	"water_air/switch:quick": "The hall gets its air from outside now. The pipes still gurgle, though.", "water_filter/switch:quick": "The flaps are open, and the hall can breathe. The filter's still dirty.", "hose_pressure/switch:quick": "The big pump's filling them.", "card_fails/switch:quick": "It's got less to carry now. It still needs a new card.",
	"hall_smoke/switch:quick": "Rack C is off. Somebody still has to look inside.", "fibre_cut/switch:quick": "The most important line goes by radio link now. The others are still dead.", "tx_stuck/switch:quick": "That desk is on the spare radio.", "aerial_wet/switch:quick": "We're on the other aerial now.",
	"radar_motor/switch:quick": "The other motor's turning it now.", "radar_channel/switch:quick": "The other transmitter's sending now.", "radar_air/switch:quick": "The other dryer's running.", "radar_ice/switch:quick": "The heating's on. It'll thaw.", "camera_dirty/switch:quick": "The camera's clean. We can see again.",
	"mast_stuck/switch:quick": "We read the wind from another mast now. That one's still stuck.", "cloud_dirty/switch:quick": "Somebody looks up every few minutes now. It works, but it isn't a machine.",
	"transformer_hot/switch:save": "The heaters and the sockets are off. It's got less to carry.", "gen_stops/switch:save": "The wall screens and the cameras are off. The batteries last longer now.", "switch:gen2": "Generator 2 is starting.", "switch:breaker": "The breaker's in again.", "switch:generator": "We're on the generator now.", "switch:cooling": "The cooling's running again.", "switch:fresh": "Outside air's coming in. That gives us time, it doesn't mend it.",
	"switch:spare": "The spare computers are off. Less heat, and nothing in reserve.", "switch:branch": "That pipe's shut. It doesn't run any more, but the hole's still there.", "switch:bypass": "The water goes round the filter now.", "switch:restart": "The computer's up again.", "switch:gas": "The gas is in. Nobody goes up there now.",
	"switch:standby": "All desks are on the spare radios.", "switch:lock": "The door's locked.", "switch:heat": "The mast's moving again.", "switch:wash": "The cloud gauge is clean again.", "switch:grid": "Changed over. The other line's carrying it now.", "switch:tx": "The second transmitter's sending.",
	"switch:belt": "The belt's moving again.", "switch:horn": "Some of them went up. Not all of them.", "switch:lights": "The other half's brighter now. The dark ones are still dark.", "switch:camera": "The west camera's on it. I'll see anybody who comes near.", "switch:lowvis": "Fog rules are on. It's slower now, and safer.",
	"switch:shutters": "The fire doors are down.", "switch:fuel_stop": "All pumps have stopped.",
	"close:stand": "The stands round it are closed.", "close:apron": "Both sides are being cleared.",
	"tell:out": "Everybody's on the way out.", "tell:lift": "I'm talking to them. They're calmer now. They're still stuck, though.", "tell:mobile": "They've got the mobile numbers. It's slow, but we can reach each other.", "tell:wet": "The crews know. It's still flooded there.", "tell:ice": "The crews know. It's still slippery.",
	"tell:birds": "Every crew hears it now. The birds are still there.", "tell:visual": "They're landing by eye. That works as long as they can see us.", "tell:big": "The largest ones go somewhere else tonight.", "tell:wind": "I'm reading out the wind of the other end now.", "tell:look": "I'm looking out myself now, every few minutes.",
	"tell:spacing": "Good. I keep them eight miles apart.", "tell:stop": "Nothing moves near him now. He's still out there.", "tell:ground": "They go round it now. It takes longer.", "tell:indoors": "Everybody is coming in.", "tell:trucks": "The trucks are doing it. Slower, but it works.",
	"tell:fuel_first": "The next ones out get fuel first. The others wait.", "tell:bags": "The urgent bags go by hand. The rest stays here for now.", "tell:stairs": "They're using the stairs. The bridge is still stuck.", "tell:gate": "The next one's going to another gate.", "tell:push_other": "Another tug does the next one. This one still has to go.",
	"tell:apu": "They're running their own engines. Loud, but they've got power.", "tell:thin": "Only wings and tail from now on. That makes the fluid last longer.", "tell:clear": "We're clearing it now.", "tell:food": "The blankets are going round. They still want to go home.", "tell:truth": "I've told them how it is. It's quieter now.",
	"tell:press": "They've got what they came for.", "tell:later": "I've told them later. They're waiting.", "tell:doctor": "I've asked over the loudspeakers. Let's hope there's one.", "tell:move_people": "They're moving over to hall 2.", "tell:first_out": "They're off the gate in time. The others wait.", "tell:hotel": "The flight's cancelled. The buses to the hotel are ordered.",
	"tell:three": "Three of them, then. Center finds somebody for the others.", "tell:join": "The neighbour's got that desk too now.", "tell:slow": "Fewer planes from now on. It doesn't make anybody well.", "tell:fewer": "Center sends fewer. It'll take a few minutes until you notice.", "tell:relief": "Somebody else is sitting there now.",
	"tell:goon": "Then we go on. We talk about it later.", "tell:listen": "They've both said it now. They're working again.", "tell:enough": "It's quiet. They've stopped talking.", "tell:first": "They're number one. Everybody else waits.", "tell:one_runway": "Everybody uses the other runway now.", "tell:center": "Center keeps them. Fifteen minutes.",
	"tell:turn": "We're turning them round. Four minutes with few landings.", "call:buses": "The buses are on their way. The people are still in there.", "call:town_fire": "The town's engine is here. We've got enough again."}
## What takes a moment: it is not done yet, and he says so
const SOON := {"tell:turn_later": "Four more this way, then we turn. About three minutes.", "tell:hurry": "They're closing the doors without those bags. Two minutes.", "tell:desk": "I'm calling the owner now. Give it a minute.", "call:town_fire": "The town's sending one. About five minutes."}
## What has not worked
const NOT := {"switch:cooling": "The cooling started, and stopped again.", "switch:restart": "The computer hangs again.", "switch:heat": "The mast shook, but it's still stuck.", "switch:wash": "I've washed the cloud gauge, and it still shows nonsense.", "switch:belt": "The belt moved a bit and stopped again.", "tell:desk": "Nobody's come for the bag.", "tell:first_out": "That crew didn't make it. They've run out of hours."}
## Orders to somebody at a desk: he answers himself, and nobody says "done" on top of it
const HIMSELF := ["tell:turn", "tell:turn_later", "tell:join", "tell:relief"]
## What the person answers when the order is given
func way(i: Dictionary, wy: Dictionary) -> String:
	if i._x.get("heard", "") != "": return i._x.heard
	match String(wy.id):
		"close:rwy": return b.runways.shut_words(i.ref.pair)
		"switch:save": if i.kind == "power_cut": return "The %s are off. The fuel lasts longer now." % ("approach lights" if i._x.get("off", "lights_als") == "lights_als" else "taxiway lights")
		"tell:divert": var n: int = i._x.get("sent", 2); return "I've sent %s of them somewhere else. The others still circle." % ["none", "one", "two"][clampi(n, 0, 2)] if n > 0 else "None of them is far enough out to send away."
		"tell:none": return "Understood. One of them hasn't got much fuel. If it can't make it any further, it comes to you anyway." if i._x.get("comes", false) else "Understood. We send them further on. We'll remember it, though."
	return NOW.get("%s/%s" % [i.kind, wy.id], NOW.get(wy.id, "%s. That's on its way." % wy.label))
## Without the town the heaters are dead anyway: then what counts hangs on the generator, or on the batteries
func _save(i: Dictionary, on: bool) -> void:
	if i.kind == "transformer_hot": w.save_power(on); return
	if i.kind == "gen_stops": bld().set_breaker("rack_c", not on); return
	if on: i._x.off = "lights_als" if w.clear() else "lights_twy"; bld().set_breaker(i._x.off, false); return
	for c: String in ["lights_als", "lights_twy"]: if i._x.get("off", c) == c and bld().breakers[c] == "off": bld().set_breaker(c, true)
func way_soon(wy: Dictionary) -> String: return SOON.get(wy.id, "I'm on it. Give me a moment.")
func way_not(wy: Dictionary) -> String: return NOT.get(wy.id, "That didn't work.")
## The way works now: move the real switches
func way_done(i: Dictionary, wy: Dictionary) -> void:
	var x: Dictionary = i._x; var d := bld(); var r: Dictionary = i.ref
	match String(wy.id):
		"switch:quick": if i._k.src == "works": w.works.quick(i.kind); if i.kind == "hall_smoke": w.works.fire.hold()
		"switch:save": _save(i, true)
		"switch:gen2": d.set_gen2_mode("RUN")
		"switch:breaker": d.set_breaker(x.id, true)
		"switch:generator": d.set_transfer("GEN")
		"switch:cooling": d.set_breaker("cooling", true); d.set_knob("cooling_on", true); d.fix_part("cooling")
		"switch:fresh": w.works.water.set_fresh(true)
		"switch:spare": for s in SPARE: d.set_server(s, false)
		"switch:branch": w.works.water.set_branch(x.branch, false)
		"switch:bypass": w.works.water.set_bypass(true)
		"switch:restart": for s in ([x.id] if i.kind == "server_hang" else ["radar_a", "radar_b"]): d.restart_server(s)
		"switch:gas": w.works.fire.release()
		"switch:standby": for q in d.radio_sel: d.set_radio(q, "STANDBY")
		"switch:lock": w.works.doors.set_door(x.door, false)
		"switch:heat", "switch:wash": w.works.repair(x)
		"switch:grid": f().set_grid("south" if f().grid == "north" else "north")
		"switch:tx": f().swap_transmitter(r.end)
		"switch:belt": f().fix_part(x.fault)
		"switch:fuel_stop": if f() != null: f().set_fuel_stop(true)
		"switch:lowvis": if f() != null: f().set_low_vis(true)
		"close:rwy", "tell:one_runway": if r.pair != "": w.close_runway(r.pair, "boss%d" % i.id, i.title); _cut[i.id] = r.pair
		"close:stand", "close:apron": for s in w.neighbours(r.stand): w.close_stand(s, i.title)
		"tell:center": w.stop_until = Sim.time + 900.0
		"tell:divert": x.sent = w.divert(2, "we have waited too long")
		"tell:first": w.stop_until = maxf(w.stop_until, Sim.time + 240.0)
		"tell:turn", "tell:turn_later": x.heard = b.runways.turn("EAST" if Sim.rwy_config.flow == "WEST" else "WEST", true).text
		"tell:join": x.heard = b.staff.join(r.desk, _beside(r.desk)).text
		"tell:relief": var c: Array = b.staff.reserves(r.desk).filter(func(o): return o.desk == ""); if not c.is_empty(): x.heard = b.staff.relieve(r.desk, c[0].id, true).text
		"tell:gate": b.gates.send_elsewhere(i)
		"tell:hurry", "tell:first_out": var a: Aircraft = Sim.by_id(r.ac_id) if r.ac_id != 0 else null; if a != null and a.phase == P.PARKED: a.sched_time = Sim.time + 120.0; a.tags.call_at = Sim.time + 5.0
		"send:sweep": if f() != null: for s in f().surface[r.pair]: s.water = 0.0
		"tell:none":                          # they have to go somewhere: Center remembers it, and one of them may not get any further. It comes instead of the next problem, not on top of it
			b.phones.trust.center = maxf(0.0, b.phones.trust.center - 10.0); x.comes = b.rng.randf() < 0.5
			x.own = true; if x.comes: b.incidents.later("low_fuel", b.rng.randf_range(120.0, 260.0), [i.id]); b.director.took()
func stage(i: Dictionary, st: int) -> void:
	for v in i._k.get("fx", {}).get(st, []):
		match v:
			"rwy": if i.ref.pair != "" and not _cut.has(i.id): w.close_runway(i.ref.pair, "boss%d" % i.id, i.title); _cut[i.id] = i.ref.pair
			"stand": if i.ref.stand != "": w.close_stand(i.ref.stand, i.title)
	if i.kind == "fuel_spill" and st >= 1 or i.kind in ["stand_fire", "truck_crash"]: w.close_stand(i.ref.stand, i.title)
func sent(_i: Dictionary, _t: Dictionary) -> void: pass
func opened(i: Dictionary) -> void: stage(i, 0)
## The incident is over: everything that was only stopped because of it goes on
func close(i: Dictionary) -> void:
	var x: Dictionary = i._x; var k: String = i.kind; var used: Dictionary = i._used
	if _cut.has(i.id): w.open_runway(_cut[i.id], "boss%d" % i.id); _cut.erase(i.id)
	if i._k.src == "works" and w.works.over(x): w.works.finish(x)
	for u in used:
		if used[u] != "yes": continue
		match String(u):
			"switch:save": _save(i, false)
			"switch:fuel_stop": if f() != null and not b.incidents.list.any(func(o): return o._used.has("switch:fuel_stop")): f().set_fuel_stop(false)
			"switch:generator": bld().set_transfer("AUTO")
			"switch:gen2": bld().set_gen2_mode("AUTO")
			"switch:fresh": w.works.water.set_fresh(false)
			"switch:spare", "help:spares": for s in SPARE: bld().set_server(s, true)
			"help:lights": for c: String in ["lights_twy", "lights_als"]: bld().set_breaker(c, true)
			"help:spare_radios": if not bld().faults.has("radio_main"): for q: String in bld().radio_sel: bld().set_radio(q, "MAIN")
			"try:fresh": w.works.water.set_fresh(false)
			"close:stand", "close:apron": for s in w.neighbours(i.ref.stand): w.close_stand(s, "")
			"switch:lowvis": if f() != null and w.clear(): f().set_low_vis(false)
	if k in ["fuel_spill", "stand_fire", "truck_crash"] and f() != null: f().close_stand(i.ref.stand, "")
	if k == "transformer_hot" and used.has("switch:quick"): bld().set_transfer("AUTO")
	if k == "lift_stuck" and x.get("lift", false): bld().set_breaker("lift", true)
	if k == "desk_ill" and b.staff.p.has(i.ref.person): var q: Dictionary = b.staff.p[i.ref.person]; q.tired = maxf(q.tired, 70.0);
	if k == "drone" and f() != null: f().drone = {}
	if k == "flat_tyre": var a: Aircraft = Sim.by_id(i.ref.ac_id); if a != null and a.phase in [P.TAXI_IN, P.TAXI_OUT]: _halt(a, false)
	if i._k.has("op"): return
	if i._k.src == "plane": var a: Aircraft = Sim.by_id(i.ref.ac_id); if a != null: a.emergency = ""; a.on_fire = false; a.tags.erase("gear_stuck"); a.tags.erase("event_go_around")
	if i.large and w.f != null and Sim.vehicles_mod != null and b.with_cars: Sim.vehicles_mod.recall()
## What the next incident in the chain is about
func hand_on(i: Dictionary, kind: String) -> Dictionary:
	var r := {}; for q in ["pair", "end", "stand", "desk"]: if i.ref[q] != "": r[q] = i.ref[q]
	if kind in ["gate_blocked", "stand_fire"] and i.ref.stand != "": r.callsign = i.ref.callsign; r.ac_id = i.ref.ac_id
	return r

# ------------------------------------------------------------------ what one knows about it
func facts(i: Dictionary) -> Array:
	var o := []; var x: Dictionary = i._x
	match String(i._k.src):
		"works": var l: Dictionary = w.works.find(TowerWorks.SPEAKS.get(i.kind, "")); if not l.is_empty(): o.append(l.text); if l.cost != "": o.append(l.cost)
		"building": if i.kind in ["power_cut", "gen_stops", "brownout"]: o.append("Batteries for %s" % b.span(bld().ups_minutes() * 60.0)); o.append("Generator: %d litres of fuel" % int(bld().fuel)) 
		"field": if x.has("fault") and f().faults.has(x.fault): o.append(f().fault_text(x.fault)); if i.ref.pair != "" and i._k.place == "runway": o.append("Braking %s" % AirportField.BRAKING[f().worst(i.ref.pair)])
		"plane": var a: Aircraft = Sim.by_id(i.ref.ac_id); if a != null: o.append("%d people on board, %s" % [a.pax + 6, AircraftTypes.get_type(a.type).name]); if not a.on_ground: o.append("%d miles away" % int(Units.dist_nm(a.pos, Vector3.ZERO)))
	if i.kind in ["cooling_fails", "pump_stops", "chiller_trips", "water_leak", "water_air", "water_filter"] and bld() != null: o.append("Server hall %d degrees" % int(bld().rack_temp))
	if i.cause != "" and i.stage >= 1: o.append("Reason: " + String(i.cause).left(1).to_lower() + String(i.cause).substr(1))
	return o
