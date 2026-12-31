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

## False when it cannot happen now after all
func begin(i: Dictionary) -> bool:
	var k: String = i.kind; var r: Dictionary = i.ref; var n := {}
	if r.pair == "":
		r.end = w.landing() if b.rng.randf() < 0.6 or k in ["ils", "vis_sensor", "drone", "lights"] else w.departing(); r.pair = w.pair_of(r.end)
	if r.end == "": r.end = w.landing() if w.pair_of(w.landing()) == r.pair else w.departing()
	if i._k.place == "desk" and r.desk == "": r.desk = _busiest() if k == "desk_full" else ["DEL", "GND", "TWR", "APP"][b.rng.randi() % 4]
	if i._k.place == "stand" and r.stand == "":
		var a: Aircraft = null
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
		"drone": if f() != null and not f().drone.is_empty(): f().drone.t = minf(f().drone.t, 300.0)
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
func _fly(i: Dictionary, dt: float) -> void:
	if i._landed: return
	var a: Aircraft = Sim.by_id(i.ref.ac_id)
	if a == null or a.phase == P.CRASHED: i._landed = true; i._eta = 0.0; i.heat = 0.99 if a != null else i.heat
	elif a.on_ground and a.gs < 30.0:
		i._landed = true; i._eta = 0.0; i.place = "runway:" + (w.pair_of(a.assigned_runway)); i.pos = a.pos; var late: bool = not i._needs[0].done
		b.incidents._tell(i, i.told.who, "It is on the ground%s." % (". Nobody is there yet" if late else ", and we are beside it")); b.say(i.told.who, "They're down%s." % ("! Where are the engines" if late else ""), "radio")
		if late: i.heat = minf(0.99, i.heat + 0.18); b.day.hit("people", 3.0, "%s landed and nobody was ready" % i.ref.callsign, i.id)
		else: b.day.good("safety", 3.0, "%s landed, everybody was ready" % i.ref.callsign)
	else:
		i._eta = 60.0 + Units.dist_nm(a.pos, Vector3.ZERO) / 165.0 * 3600.0; i.pos = a.pos
		if i.kind == "low_fuel": a.fuel_min = maxf(0.6, a.fuel_min - dt / 60.0)
		if i.kind == "gear_stuck" and b.time - i.t0 > 240.0: a.tags.erase("gear_stuck")
		if b.time - i.t0 > 1500.0:                                   # nobody has brought it down here: it goes to Port Alder while it still can
			i._landed = true; i._eta = 0.0; i.heat = maxf(i.heat, 0.9); a.emergency = ""; a.on_fire = false; b.day.hit("safety", 4.0, "%s had to land at Port Alder" % i.ref.callsign, i.id); b.day.hit("on_time", 3.0, "%s had to land at Port Alder" % i.ref.callsign, i.id); b.incidents._tell(i, i.told.who, "It could not wait for us. It has landed at Port Alder."); b.say(i.told.who, "They couldn't wait for us. They landed at Port Alder.", "radio"); Sim.traffic.plans.release(a); Sim.remove_aircraft(a); i._worst = 3; b.incidents._close(i, "Landed at Port Alder")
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
	match String(wy.id):
		"switch:grid": return "" if not f().faults.has("feed_" + ("south" if f().grid == "north" else "north")) else "The other line is dead too"
		"switch:tx": return "" if not f().faults.has("%s_%s_%d" % [String(i._x.fault).get_slice("_", 0), i.ref.end, 3 - f().ils[i.ref.end].tx]) else "The other transmitter is broken too"
		"switch:gen2": return "" if bld().fuel2 > 1.0 else "It has no fuel"
		"switch:generator", "switch:quick": if i.kind in ["brownout", "transformer_hot"] and bld().faults.has("gen_start"): return "The generator does not start"
		"tell:join": return "" if b.staff.p.has(b.staff.seat.get(_beside(i.ref.desk), "")) and b.staff.joined[i.ref.desk] == "" else "The neighbour has two desks already"
		"tell:relief": return "" if b.staff.reserves(i.ref.desk).any(func(c): return c.desk == "") else "Nobody is free to take over"
		"tell:gate": return "" if b.gates.free_stands("terminal").free > 0 else "No other gate is free"
		"close:rwy": return "" if Sim.closed_runways.size() - int(Sim.closed_runways.has(i.ref.pair)) < 1 else "The other runway is closed already"
	return ""
static func _beside(d: String) -> String: return {"DEL": "GND", "GND": "TWR", "TWR": "GND", "APP": "TWR"}[d]
## What the person answers when the order is given
func way(i: Dictionary, wy: Dictionary) -> String:
	return {"switch:quick": "Changed over.", "close:rwy": "Runway %s is closed." % i.ref.pair, "tell:spacing": "Good. I keep them eight miles apart.", "switch:fuel_stop": "All pumps have stopped.", "tell:indoors": "Everybody is coming in.", "tell:first": "They're number one. Everybody else waits.", "tell:clear": "We're clearing it now.", "call:police": "They're on their way.", "tell:center": "Center keeps them. Fifteen minutes."}.get(wy.id, "")
## The way works now: move the real switches
func way_done(i: Dictionary, wy: Dictionary) -> void:
	var x: Dictionary = i._x; var d := bld(); var r: Dictionary = i.ref
	match String(wy.id):
		"switch:quick": if i._k.src == "works": w.works.quick(i.kind); if i.kind == "hall_smoke": w.works.fire.hold()
		"switch:save": w.save_power(true)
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
		"tell:divert": w.divert(2, "we have waited too long")
		"tell:first": w.stop_until = maxf(w.stop_until, Sim.time + 240.0)
		"tell:turn", "tell:turn_later": b.runways.turn("EAST" if Sim.rwy_config.flow == "WEST" else "WEST", true)
		"tell:join": b.staff.join(r.desk, _beside(r.desk))
		"tell:relief": var c: Array = b.staff.reserves(r.desk).filter(func(o): return o.desk == ""); if not c.is_empty(): b.staff.relieve(r.desk, c[0].id, true)
		"tell:gate": b.gates.send_elsewhere(i)
		"tell:hurry", "tell:first_out": var a: Aircraft = Sim.by_id(r.ac_id) if r.ac_id != 0 else null; if a != null and a.phase == P.PARKED: a.sched_time = Sim.time + 120.0; a.tags.call_at = Sim.time + 5.0
		"send:sweep": if f() != null: for s in f().surface[r.pair]: s.water = 0.0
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
			"switch:save": w.save_power(false)
			"switch:fuel_stop": if f() != null and not b.incidents.list.any(func(o): return o._used.has("switch:fuel_stop")): f().set_fuel_stop(false)
			"switch:generator": bld().set_transfer("AUTO")
			"switch:gen2": bld().set_gen2_mode("AUTO")
			"switch:fresh": w.works.water.set_fresh(false)
			"switch:spare": for s in SPARE: bld().set_server(s, true)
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
