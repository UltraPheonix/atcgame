class_name Stories
extends RefCounted
## What happens in an emergency (EMERGENCIES.md). sim/events.gd decides when one begins and closes the book on it; this file is the emergency itself.
## Rules: it begins small ("stand by"), what it is becomes clear by asking, it runs on its own clock (fuel, fire, a patient, daylight), and nobody waits politely for the player.
## Every one has three endings: well, slowly, and nobody does anything (then the crews, the fire watch and the colleagues do what people do, later and at a price).
##   c = events.current: {kind, ac, t0, step, declared, known {nature, souls, plan, help}, story [{h, text}], pair, hurt, ...}
##   answer(ac, what)   what a crew says when it is asked ("nature", "souls", "plan", "help"); every crew can be asked, also the ones without trouble
##   asked(ac, what)    the question has gone out: ASK and TELL_GEAR in sim/commands.gd
const P := Aircraft.Phase
const G := preload("res://sim/data/approach_geometry.gd")
const URGENT := ["engine", "fuel"]
const WORD := {"engine": "engine failure", "bird": "bird strike", "medical": "a passenger is ill", "fuel": "almost no fuel", "gear": "nose gear not safe", "radio": "no radio"}
## seconds after the call for help until a crew stops waiting for the controller and flies in by itself
const PATIENCE := {"engine": 420.0, "bird": 600.0, "medical": 780.0, "fuel": 150.0, "gear": 900.0}

var ev: ShiftEvents
var sim
var rng: RandomNumberGenerator

func setup(e: ShiftEvents) -> void: ev = e; sim = e.sim; rng = e.rng

# ------------------------------------------------------------------ how people talk
func pilot(a: Aircraft, text: String, kind := &"POSITION", more := {}) -> void: Radio.pilot_call(a, kind, more.merged({"text": text}))
func fire(text: String, urgent := false) -> void: _line("fire", text, urgent)
func _line(who: String, text: String, urgent := false) -> void: if Game.field != null: Game.field.line.emit(who, text, urgent)

## Somebody in the room speaks: heard, and written under the picture like everything people say in the tower.
func colleague(text: String) -> void:
	if Game.free != null and Game.free.crew != null:
		for pos: StringName in [&"GND", &"DEL", &"TWR"]: if not ev._mine(pos): Game.free.tell(Game.free.crew.who(pos), text); return
	Bus.staff_said.emit("", text); Bus.toast.emit(text, "info")

func note(c: Dictionary, text: String) -> void:
	c.story.append({"h": float(sim.hour), "text": text}); if AirportSystems.it != null and AirportSystems.it.f != null: AirportSystems.it.note("tower", text)

func souls(a: Aircraft) -> int: return a.pax + (6 if a.airline != "" else (1 if a.type == "C172" else 2))
func fuel_words(a: Aircraft) -> String: return "more than an hour of fuel" if a.fuel_min > 75.0 else "%d minutes of fuel" % maxi(1, int(a.fuel_min))
func help_level() -> String: return str((sim.cfg if "cfg" in sim else {}).get("help", Settings.get_v("game/help")))
func mine() -> bool: return ev._mine(&"TWR")

# ------------------------------------------------------------------ the fire engines
func _engines() -> Array: var v = ev._mod("vehicles"); return v.list.filter(func(x): return x.kind == "fire") if v is GroundVehicles else []
func rolling() -> bool: return _engines().any(func(x): return x.state in ["respond", "standby"])
func beside(a: Aircraft) -> bool: return _engines().any(func(x): return x.state == "standby" and Units.dist_h(x.pos, a.pos) < 85.0)

## Who presses the crash alarm? The Tower desk. Somebody else only when it does not: a colleague late, the fire watch when it sees the plane itself.
func _alarm(c: Dictionary, a: Aircraft) -> void:
	if c.has("alarm"): return
	if rolling(): c.alarm = sim.time; note(c, "The fire engines were called %s" % _after(c)); return
	var t: float = sim.time - c.declared
	if not mine():
		if t > 9.0: sim.alert_rescue(a)
		return
	if t > 45.0 and not c.has("hint") and help_level() != "expert": c.hint = true; colleague("Shall we send the engines out for %s? The crash alarm is beside you." % a.callsign)
	if a.on_ground: sim.alert_rescue(a); c.alarm = sim.time; c.alarm_late = true; note(c, "Nobody had called the fire engines. The fire watch saw %s touch down and sent them" % a.callsign)

func _after(c: Dictionary) -> String: var m := roundi((sim.time - float(c.declared)) / 60.0); return "at once" if m < 1 else "%d minute%s after the call" % [m, "" if m == 1 else "s"]

# ------------------------------------------------------------------ beginnings
func begin(c: Dictionary, a: Aircraft, data: Dictionary) -> void:
	c.merge({"step": "signs", "known": {}, "story": [], "hurt": 0, "declared": -1.0, "until": sim.time + rng.randf_range(18.0, 34.0), "data": data})
	match c.kind:
		"engine":
			a.tags.situation = "engine"; c.fire = bool(data.get("fire", rng.randf() < 0.4)); c.burn = 0.0
			pilot(a, "stand by, we have a problem"); note(c, "%s climbs slowly and says stand by" % a.callsign)
		"bird":
			c.back = bool(data.get("back", rng.randf() < 0.5)); pilot(a, "we hit some birds just after takeoff, stand by"); note(c, "%s flew into birds" % a.callsign)
		"medical":
			c.health = 1.0; c.until = sim.time + rng.randf_range(70.0, 120.0); pilot(a, "any chance of a shortcut today? We would like to be quick"); note(c, "%s asks for a shortcut" % a.callsign)
		"fuel":
			a.fuel_min = float(data.get("fuel", rng.randf_range(25.0, 27.0))); pilot(a, "how long do you expect this to take?"); note(c, "%s asks how long it will take" % a.callsign)
		"gear" when data.has("tire"): c.real = false; c.tire = true; c.stays = true; c.chance = true; a.tags.situation = "gear"; note(c, "%s bursts a tire during its takeoff and cannot stop any more" % a.callsign)
		"gear":
			c.real = bool(data.get("real", rng.randf() < 0.35)); a.tags.gear_stuck = true; a.gear = 0.35 if c.real else 1.0; c.until = sim.time + 14.0
			pilot(a, "stand by, we are missing a green light here"); note(c, "%s misses a green light for the nose gear" % a.callsign)
		"radio":
			a.tags.old_squawk = a.squawk; a.emergency = "radio"; c.until = sim.time + 35.0
			if a.controller == &"APP": sim.set_controller(a, &"TWR")
			a.request = &""; note(c, "%s stops answering" % a.callsign)

func declare(c: Dictionary, a: Aircraft, urgent: bool, text: String, want: String) -> void:
	a.emergency = c.kind; a.tags.erase("situation"); c.declared = sim.time; c.patience = sim.time; c.step = "flying"; c.text = "%s has declared an emergency: %s" % [a.callsign, "engine fire" if a.on_fire else str(WORD.get(c.kind, "trouble"))]
	Radio.pilot_call(a, &"MAYDAY" if urgent else &"PAN", {"text": text, "intentions": want, "pos": a.controller}); note(c, "%s calls %s: %s" % [a.callsign, "mayday" if urgent else "pan-pan", text]); c.known.nature = true; c.get_or_add("said", {}).nature = text; c.said.plan = want
	Bus.emergency_started.emit(a, c.kind); ev._raise()

# ------------------------------------------------------------------ questions and answers
func _story_of(a: Aircraft) -> Dictionary: return ev.current if ev.current.get("ac") == a and ev.current.has("step") else {}

func answer(a: Aircraft, what: String) -> String:
	var c := _story_of(a)
	match what:
		"souls": return "%d people on board, %s" % [souls(a), fuel_words(a)]
		"plan":
			if c.get("kind", "") == "gear": return "we want to go through the checklist, a few minutes, then land"
			return "we want to land as soon as we can" if a.emergency != "" else ("we would like to land" if a.is_arrival else "we would like to go on as planned")
		"help":
			if c.is_empty(): return "nothing, thank you"
			return {"medical": "an ambulance at the gate, please", "fuel": "only a free runway"}.get(c.kind, "the fire engines beside the runway, please")
	if c.is_empty() or c.kind == "vip": return "everything is normal here"
	if c.declared < 0.0: return {"engine": "the left engine is losing power, we are working on it", "bird": "one engine shakes, we are looking at it", "medical": "a passenger is not feeling well, the crew is with them", "fuel": "we are getting short of fuel", "gear": "the light for the nose gear stays dark"}.get(c.kind, "stand by")
	if c.kind == "gear" and c.get("told", "") == "up": return "the nose gear is not down, you saw it too"
	return {"engine": "the engine is burning, we want to be on the ground" if a.on_fire else "one engine has failed, the other one runs", "bird": "one engine shakes since the birds", "medical": "the passenger is not awake, a doctor is helping", "fuel": "we are almost out of fuel", "gear": "the nose gear may not be down"}.get(c.kind, "stand by")

func asked(a: Aircraft, what: String) -> void:
	var c := _story_of(a); if c.is_empty(): return
	c.get_or_add("said", {})[what] = answer(a, what)      # the desk screens keep what the crew said
	if not c.known.has(what): c.known[what] = true; note(c, {"nature": "The tower asks %s what is wrong", "souls": "The tower asks %s how many people and how much fuel are on board", "plan": "The tower asks %s what they want to do", "help": "The tower asks %s what help they need"}.get(what, "The tower asks %s") % a.callsign)
	if what == "nature" and c.declared < 0.0 and c.kind != "radio": c.until = minf(c.until, sim.time + 9.0); if c.kind == "fuel": c.early = true
	if what == "help" and c.kind == "medical": _ambulance(c, "The ambulance was called when the crew asked for it")

## The tower looked at the wheels: "down", "up", "unseen".
func gear_seen(a: Aircraft, what: String) -> void:
	var c := _story_of(a); if c.get("kind", "") != "gear": return
	c.told = what; note(c, {"down": "The tower says that the nose gear looks down", "up": "The tower sees that the nose gear is not down"}.get(what, "The tower cannot see the gear"))
func can_see_gear(a: Aircraft) -> bool:
	var c := _story_of(a); return c.get("kind", "") == "gear" and a.is_airborne() and Units.dist_nm(a.pos, Airport.TOWER_POS) < minf(3.5, sim.wx.vis_sm * 0.8) and a.alt() < minf(4000.0, sim.wx.ceiling_ft)

func _ambulance(c: Dictionary, why: String) -> void: if not c.has("amb"): c.amb = sim.time + 420.0; note(c, why)

# ------------------------------------------------------------------ every second
func tick(c: Dictionary, a: Aircraft) -> void:
	if a != null and c.step in ["signs", "flying", "roll"] and c.get("fire", false) and c.declared >= 0.0: c.burn += 1.0 / 840.0
	match c.step:
		"signs": _signs(c, a)
		"flying": _flying(c, a)
		"roll": _roll(c, a)
		"stands": _stands(c, a)
		"people": if sim.time > c.until: _tow(c, a)
		"tow": _tow_off(c, a)
		"stand": _at_stand(c, a)
		"dirty": _dirty(c)

func _signs(c: Dictionary, a: Aircraft) -> void:
	match c.kind:
		"radio": _radio(c, a); return
		"gear": _gear_signs(c, a); return
		"fuel": _fuel_signs(c, a); return
	if sim.time < c.until: return
	match c.kind:
		"engine":
			a.on_fire = c.fire; ev._return_to_field(a, 4000.0); declare(c, a, true, "we have a fire in one engine" if c.fire else "we have lost an engine", "we want to come straight back")
		"bird":
			c.pair = Airport.RWY[a.assigned_runway].pair if Airport.RWY.has(a.assigned_runway) else "09R/27L"
			if c.back: ev._return_to_field(a, 4000.0); declare(c, a, false, "one engine shakes since the birds", "we want to come back")
			else: pilot(a, "everything looks normal, we carry on. You may want to look at the runway"); a.tags.erase("situation"); dirty(c, c.pair, "bird remains")
		"medical": declare(c, a, false, "a passenger is unconscious", "we need to land first, and an ambulance at the gate")

func _flying(c: Dictionary, a: Aircraft) -> void:
	if c.kind != "medical": _alarm(c, a)
	if c.kind == "medical": _patient(c, a)
	if not mine() and not c.known.has("souls") and sim.time - c.declared > 24.0 and a.controller != &"" and not ev._mine(a.controller): c.known.souls = true; Radio.transmit(a.controller, a, [{"t": "ASK", "what": "souls"}])
	if c.kind == "gear": _gear_air(c, a)
	if c.kind == "fuel": _fuel_air(c, a)
	if a.on_ground and a.controller == &"APP": sim.set_controller(a, &"TWR"); a.checked_in = true      # it came in by itself: from here the tower sees it
	if a.on_ground: c.step = "roll"; c.landed = sim.time; note(c, "%s touches down, %d minutes after its call" % [a.callsign, maxi(1, roundi((sim.time - c.declared) / 60.0))]); return
	if not c.has("own") and (a.tags.has("returning") or absf(angle_difference(deg_to_rad(a.track), deg_to_rad(Units.bearing(a.pos, Vector3.ZERO)))) > 1.6) and a.approach_runway == "" and not c.has("guided") and sim.time - float(c.patience) > 50.0 and sim.time > float(c.get("near_t", 0.0)) and Units.dist_nm(a.pos, Vector3.ZERO) > 8.0: # nobody tells it where to fly: it does not leave
		if not c.has("near_t"): pilot(a, "we turn around and stay close to the airport"); note(c, "Nobody gives %s a heading, so it turns back towards the airport" % a.callsign)
		c.near_t = sim.time + 40.0; c.steering = true; sim.commands.execute(a, {"t": "HEADING", "hdg": fposmod(roundf(Units.bearing(a.pos, Vector3(0, 0, 3000.0 if a.pos.z > -600.0 else -4200.0))) - 1.0, 360.0) + 1.0, "turn": ""}); c.erase("steering")
	if a.approach_runway != "" and a.established and not a.cleared_land and ev._final_nm(a) < 1.5 and sim.separation.landing_blocked_by(a) == null: # a captain in trouble does not go around because nobody answers
		a.cleared_land = true; c.alone = true; pilot(a, "nobody answers us, we are landing on %s" % a.approach_runway); note(c, "Nobody clears %s to land, so it lands on its own decision" % a.callsign)
	if c.has("own"): _steer(c, a)
	elif _free(a) and sim.time - float(c.patience) > float(PATIENCE.get(c.kind, 600.0)) * (0.6 if a.on_fire else 1.0) and not c.has("wait"): own_way(c, a, "we cannot wait any longer")

## The crew stops waiting: it turns in by itself and says so. Everybody else has to get out of the way.
## It flies, but on no approach: nobody has given it one, or it has gone around.
func _free(a: Aircraft) -> bool: return a.approach_runway == "" or a.phase == P.GO_AROUND
func own_way(c: Dictionary, a: Aircraft, why: String) -> void:
	if c.has("own"): return
	c.own = true; c.steer = 0.0; c.alone = true; a.checked_in = true
	pilot(a, "%s, we are turning in for runway %s now" % [why, sim.ai.approach.rwy_for(a)], &"PAN" if not c.kind in URGENT else &"MAYDAY", {"intentions": "keep everybody away from it"}); note(c, "%s hears nothing that helps and turns in by itself" % a.callsign)
## Somebody gives it headings again: the crew follows.
func helped(c: Dictionary) -> void:
	if c.has("steering"): return
	c.patience = sim.time; c.guided = sim.time
	if c.has("own") and not c.has("firm"): c.erase("own"); c.erase("alone")
func _steer(c: Dictionary, a: Aircraft) -> void:
	if sim.time < c.steer or a.phase == P.GO_AROUND and a.alt() < 1600.0: return
	c.steer = sim.time + 4.0; var b: ApproachBrain = sim.ai.approach
	if a.approach_runway != "" and a.established:
		if -Airport.rwy_local(a.approach_runway, a.pos).x / Units.M_PER_NM < 4.0 and not a.cleared_land: a.cleared_land = true; pilot(a, "we are landing on %s" % a.approach_runway)
		return
	# a tight circuit, as a crew flies it with the runway in sight: out on one side, a short base leg, in
	var rw: String = b.rwy_for(a); var dn: Vector2 = G.to_dn(a.pos, rw); var side := signf(dn.y) if absf(dn.y) > 0.05 else 1.0; var far := absf(dn.y); var way := Vector2(-1.0, -side * 0.75); var ft := 2000.0; var turn_in: bool = dn.x > 3.6
	if not turn_in: way = Vector2(1.0, side * (0.7 if far < 1.7 else 0.0)); ft = 2500.0
	elif far > 1.3: var goal := Vector2(clampf(dn.x - far, 3.4, 9.0), 0.0); way = goal - dn
	c.steering = true
	for x: Dictionary in [{"t": "HEADING", "hdg": fposmod(roundf(G.hdg_dn(way, rw)) - 1.0, 360.0) + 1.0, "turn": ""}, {"t": "ALTITUDE", "ft": maxf(ft, ceilf(b._mva(a.pos) / 100.0) * 100.0)}, {"t": "SPEED", "kt": 180.0 if turn_in else 200.0}]: sim.commands.execute(a, x)
	if turn_in and far < 4.0 and _free(a): sim.commands.execute(a, {"t": "APPROACH", "runway": rw, "kind": "VIS" if sim.wx.vis_sm > 3.5 and sim.wx.ceiling_ft > 1800.0 else "ILS"})
	c.erase("steering")

# ------------------------------------------------------------------ fuel
func _fuel_signs(c: Dictionary, a: Aircraft) -> void:
	if a.on_ground: c.step = "roll"; c.declared = maxf(c.declared, c.t0); c.landed = sim.time; c.alarm = sim.time; note(c, "%s is down before it became serious" % a.callsign); return
	if a.fuel_min < 21.0 and not c.has("min") or c.has("early") and not c.has("min") and sim.time > c.until: c.min = true; Radio.pilot_call(a, &"MIN_FUEL"); note(c, "%s has no fuel for a delay" % a.callsign)
	if a.fuel_min < 14.0 or _too_far(a): declare(c, a, true, "we are down to %d minutes of fuel" % int(a.fuel_min), "we need the nearest runway now")
## The way home, and some minutes to land: with less than that no crew flies on, whatever it is told.
func _too_far(a: Aircraft) -> bool: return a.fuel_min < Units.dist_nm(a.pos, Vector3.ZERO) / 3.2 + 6.0
func _fuel_air(c: Dictionary, a: Aircraft) -> void:
	if (a.fuel_min < 9.5 or _too_far(a)) and _free(a) and not c.has("firm"): c.firm = true; own_way(c, a, "we have %d minutes left" % int(a.fuel_min))
	if a.fuel_min > 0.0: return
	var near: bool = a.approach_runway != "" and -Airport.rwy_local(a.approach_runway, a.pos).x / Units.M_PER_NM < minf(6.0, a.alt() / 300.0)
	if not c.has("quiet"): c.quiet = true; pilot(a, "both engines have stopped", &"MAYDAY", {"intentions": "we glide in" if near else "we do not reach the airport"}); note(c, "The engines of %s stop %s" % [a.callsign, "on final" if near else "%d miles from the runway" % roundi(Units.dist_nm(a.pos, Vector3.ZERO))])
	a.fuel_min = 0.0
	a.engines_on = false; var st = sim.state_of(a)
	if near and st != null and st.loc and a.alt() < Units.alt_ft(Airport.glide_y(-Airport.rwy_local(a.approach_runway, a.pos).x)): a.tags.erase("glide")      # it just reaches the glide path
	else: a.tags.glide = true      # sim/flight.gd: it only goes down now, and the ground decides
	if not near and a.is_airborne() and a.alt() < 2500.0 and not c.has("low"): c.low = true; pilot(a, "we are at %d feet. We are going down %d miles from you. Send help" % [roundi(a.alt() / 100.0) * 100, maxi(1, roundi(Units.dist_nm(a.pos, Vector3.ZERO)))], &"MAYDAY")

# ------------------------------------------------------------------ nose gear
func _gear_signs(c: Dictionary, a: Aircraft) -> void:
	if c.has("tire"):
		if a.is_airborne() and a.alt() > 900.0: ev._return_to_field(a, 3000.0); declare(c, a, false, "we have burst a tire during takeoff", "we want to come back and land here")
		return
	if a.phase == P.GO_AROUND: _gear_around(c, a); return
	if sim.time > c.until or ev._final_nm(a) < 1.6:
		if sim.execute(a, {"t": "GO_AROUND"}).get("ok", false): Radio.pilot_call(a, &"GOING_AROUND", {"reason": "the light for the nose gear stays dark", "pos": a.controller})
		_gear_around(c, a)
func _gear_around(c: Dictionary, a: Aircraft) -> void:
	a.tags.event_go_around = true; c.wait = true; c.until = sim.time + 210.0
	declare(c, a, false, "the light for the nose gear stays dark", "we need a few minutes for the checklist. Can you see our wheels from the tower?")
func _gear_air(c: Dictionary, a: Aircraft) -> void:
	if not c.has("wait"): return
	a.gear = 0.35 if c.real else 1.0
	if can_see_gear(a) and not c.has("told") and not mine() and sim.time - c.declared > 20.0: gear_seen(a, "up" if c.real else "down")
	if sim.time < c.until: return
	if not c.has("list"):
		c.list = true
		if c.real and not c.data.has("real") and rng.randf() < 0.4: c.real = false; a.gear = 1.0
		if not c.real: a.tags.erase("gear_stuck"); c.erase("wait"); c.patience = sim.time; pilot(a, "we have three green lights now, ready to land"); note(c, "The nose gear of %s is down" % a.callsign); return
		if c.get("told", "") == "down": c.erase("wait"); c.patience = sim.time; pilot(a, "you say it looks down, so we land like that"); return      # they trust what they were told
		c.until = sim.time + 150.0; pilot(a, "it does not come down. We get the cabin ready, two more minutes"); note(c, "%s will land without a nose wheel and prepares the passengers" % a.callsign); return
	c.ready = true; c.erase("wait"); c.patience = sim.time; pilot(a, "the cabin is ready, we can land")

# ------------------------------------------------------------------ somebody ill
func _patient(c: Dictionary, a: Aircraft) -> void:
	c.health -= 1.0 / 1860.0
	if sim.time - c.declared > 100.0: _ambulance(c, "Nobody had called the ambulance, so a colleague did")
	if c.health < 0.45 and not c.has("nag") and a.is_airborne(): c.nag = true; pilot(a, "it is getting worse, how much longer?")
	if c.health <= 0.0 and not c.has("lost"): c.lost = true; pilot(a, "there is no more hurry"); note(c, "The passenger dies on board")
func _at_stand(c: Dictionary, a: Aircraft) -> void:
	_patient(c, a)
	if a.controller == &"TWR" and mine() and sim.time - maxf(c.landed, float(c.get("moved", 0.0))) > 120.0: # nobody at the desk answers it: a colleague does, with somebody ill on board
		if not c.has("moved"): colleague("%s waits with somebody ill on board, I take it from here." % a.callsign); note(c, "%s waits for an answer, a colleague brings it to its stand" % a.callsign)
		c.moved = sim.time
		if a.request == &"CROSS":
			if sim.separation.crossing_advice(a, "09R/27L").get("ok", false): sim.commands.execute(a, {"t": "CROSS", "runway": ""})
			else: c.moved = sim.time - 108.0                                          # somebody is landing there, look again soon
		else: sim.commands.execute(a, {"t": "CONTACT", "pos": &"GND"})
	if a.phase != P.ARRIVED: return
	if sim.time < float(c.get("amb", sim.time)):
		if not c.has("missing"): c.missing = true; _line("terminal", "%s is at its stand, but the ambulance is not here yet." % a.callsign, true)
	else:
		a.emergency = ""; var m := maxi(1, roundi((sim.time - c.t0) / 60.0))
		if c.has("lost"): _line("terminal", "We have taken the passenger of %s off. Thank you for trying." % a.callsign); ev._finish(false, "A passenger of %s died before a doctor could help. It took %d minutes to the stand" % [a.callsign, m], -60)
		elif c.health > 0.26: _line("terminal", "The ambulance has the passenger of %s. She is awake." % a.callsign); ev._finish(true, "The passenger of %s reached the hospital in time, %d minutes after the first call" % [a.callsign, m], 130)
		else: _line("terminal", "The ambulance has the passenger of %s. It does not look good." % a.callsign); ev._finish(false, "The passenger of %s is in hospital, badly ill. It took %d minutes to the stand" % [a.callsign, m], -20)

# ------------------------------------------------------------------ on the runway
func _roll(c: Dictionary, a: Aircraft) -> void:
	if c.kind == "medical": c.step = "stand"; return
	_alarm(c, a); var pair := Airport.pair_of(a.pos)
	if c.get("real", false): a.gear = 0.35
	var stays: bool = a.on_fire or c.get("real", false) or a.fuel_min <= 0.0 or c.has("stays")
	if a.gs < 60.0 and not c.has("chance"): c.chance = true; if c.kind == "engine" and rng.randf() < 0.35: c.stays = true
	if stays and pair != "" and a.gs < 70.0:
		var st = sim.state_of(a); if st != null: st.hold_cmd = true
		sim.commands.clear_request(a); a.holding = true
		if a.gs < 1.0: _stop(c, a, pair)
		return
	if a.gs < 30.0 and pair == "" or sim.time - c.landed > 150.0: # it can roll by itself; the crews look at it on the taxiway
		if not c.has("look"): c.look = sim.time + 60.0
		elif sim.time > c.look: _done(c, a)

func _stop(c: Dictionary, a: Aircraft, pair: String) -> void:
	c.step = "stands"; c.pair = pair; c.stop = sim.time; c.shut = sim.time; _shut(pair, "%s stands on it" % a.callsign); a.tags.excursion = true
	if a.on_fire: pilot(a, "we are stopping here and getting everybody out")
	elif c.has("tire") or c.has("burst"): pilot(a, "we are stopping here, one tire is gone")
	elif c.get("real", false): pilot(a, "we are down on the nose, everybody is getting out")
	elif a.fuel_min <= 0.0: pilot(a, "we are down, but the engines have stopped. We need a tug")
	else: pilot(a, "we are stopping here, please have the fire crews look at the engine")
	note(c, "%s stops on the runway. %s is closed" % [a.callsign, pair])
	if c.get("real", false) and not c.has("ready"): c.hurt += rng.randi_range(3, 8); note(c, "Nobody in the cabin was prepared for it")
	if c.get("real", false) and not rolling() and rng.randf() < 0.4: a.on_fire = true; c.fire = true
	if not rolling() or c.has("alarm_late"): c.late_engines = true
	sim.alert_rescue(a)

func _stands(c: Dictionary, a: Aircraft) -> void:
	var near: bool = beside(a) or sim.time - c.stop > 420.0
	if a.on_fire and not near: c.burn = float(c.get("burn", 0.0)) + 1.0 / 260.0
	if not near: return
	if not c.has("near"):
		c.near = sim.time; var wait: float = sim.time - c.stop
		if a.on_fire: c.hurt += maxi(0, int((wait - 80.0) / 30.0)) + (rng.randi_range(2, 6) if c.burn > 1.0 else 0)
		note(c, "The fire engines reach it %d seconds after it stopped" % int(wait))
	var work: float = (50.0 if a.on_fire or c.has("was_fire") else 30.0)
	if sim.time - c.near < work: return
	if a.on_fire: a.on_fire = false; c.was_fire = true; c.near = sim.time - 30.0; fire("The fire on %s is out." % a.callsign); note(c, "The fire is out"); return
	if not c.known.has("souls"): # they have to know for whom they are looking
		if not c.has("count"): c.count = sim.time + 130.0; fire("How many people were on board %s? We are counting." % a.callsign, true)
		if sim.time < c.count: return
		note(c, "Nobody knew how many people were on board, so the crews searched the cabin twice")
	var n := souls(a); fire("All %d are off %s%s" % [n, a.callsign, ". Nobody is hurt." if c.hurt == 0 else ". %d of them are hurt, the ambulances are here." % c.hurt])
	note(c, "All %d people are off, %s" % [n, "nobody is hurt" if c.hurt == 0 else "%d are hurt" % c.hurt]); c.step = "people"; c.until = sim.time + 60.0 + minf(n, 220) * 0.8

func _tow(c: Dictionary, a: Aircraft) -> void:
	c.step = "tow"; c.until = sim.time + (240.0 if c.get("real", false) else 140.0); a.tags.towed = false; _line("terminal", "The passengers of %s are in the buses." % a.callsign); _line("ops", "The tug is at %s. We need a few minutes." % a.callsign)
## The tug hooks on (sim/vehicles.gd sends it), pulls the plane off the runway, and Ground says to which stand it goes. There it stays (sim/traffic.gd).
func _tow_off(c: Dictionary, a: Aircraft) -> void:
	var v = ev._mod("vehicles"); var st = sim.state_of(a); if st == null: return
	if not a.tags.get("towed", false):
		if sim.time < c.until or v is GroundVehicles and not v.tug_there(a) and sim.time < c.until + 240.0: return
		if not a.is_arrival: a.is_arrival = true; a.approach_runway = a.assigned_runway; a.tags.erase("rejected"); a.stand = sim.traffic.pick_stand(a.type) if sim.traffic is TrafficManager else ""      # it wanted to leave
		if v is GroundVehicles: v.recall()
		a.tags.towed = true; c.pulls = sim.time; a.emergency = ""; a.gear = 1.0; a.engines_on = false; a.holding = false; st.hold_cmd = false
		for t in ["excursion", "gear_stuck", "event_go_around", "situation"]: a.tags.erase(t)
		_line("ops", "The tug has %s on the hook and pulls it off the runway." % a.callsign); return
	if st.on_rwy == "" and Airport.pair_of(a.pos, 30.0) == "": _towed(c, a)
	elif sim.time - c.pulls > 420.0: _towed(c, a); sim.remove_aircraft(a)      # something holds it there: the runway has to open some day
func _towed(c: Dictionary, a: Aircraft) -> void:
	_line("ops", "%s is off the runway. We sweep it and look for parts." % a.callsign); note(c, "%s has been towed away" % a.callsign); c.name = a.callsign; c.landed_after = c.landed - c.declared; c.ac = null; a.emergency = ""
	var v = ev._mod("vehicles"); if v is GroundVehicles: v.recall()
	_open_again(c.pair); ev._close(c.pair, "it is being swept"); c.stage = 5; c.after = true

## Its own closure, beside those of the airfield.
func _shut(pair: String, why: String) -> void:
	if AirportSystems.it != null and AirportSystems.it.f != null: AirportSystems.it.close_runway(pair, "story", why)
	else: sim.closed_runways[pair] = why; sim.ai.closed[pair] = why
func _open_again(pair: String) -> void:
	if AirportSystems.it != null and AirportSystems.it.f != null: AirportSystems.it.open_runway(pair, "story")
	else: sim.closed_runways.erase(pair); sim.ai.closed.erase(pair)

func _done(c: Dictionary, a: Aircraft) -> void:
	a.emergency = ""; a.on_fire = false; a.tags.erase("event_go_around"); a.tags.erase("situation"); var v = ev._mod("vehicles"); if v is GroundVehicles: v.recall()
	if rolling() or c.has("alarm") and c.kind != "fuel": fire("We have looked at %s, it can go on to its stand." % a.callsign)
	c.name = a.callsign; c.landed_after = c.landed - c.declared; close_book(c)

## The runway is open again or the plane rolls to its stand: what is left to say. Called by events.gd too, when a closure ends.
func close_book(c: Dictionary) -> void:
	var m := maxi(1, roundi(float(c.get("landed_after", 60.0)) / 60.0)); var t: String = "%s was on the ground %d minute%s after its call" % [c.get("name", "The plane"), m, "" if m == 1 else "s"]
	if c.has("burst"): t = "%s burst a tire on something that lay on the runway" % c.get("name", "A plane")
	if c.has("alone"): t += ", without help from us"
	if c.hurt > 0: t += ". %d people were hurt" % c.hurt
	elif c.kind != "bird" or c.get("back", false): t += ". Nobody was hurt"
	if c.has("shut"): t += ". Runway %s was closed for %d minutes" % [c.pair, roundi((sim.time - c.shut) / 60.0)]
	var good: bool = c.hurt == 0 and not (c.has("burst") and c.mine) and not c.has("alone") and not c.has("alarm_late"); ev._finish(good, t, 150 if good else (-120 if c.hurt > 0 else -40))

# ------------------------------------------------------------------ something lies on a runway
## The runway stays open until somebody closes it. With an empty chair at Tower the computer does; the player is asked, and after a while the airfield car decides.
func dirty(c: Dictionary, pair: String, what: String) -> void:
	c.step = "dirty"; c.pair = pair; c.what = what; c.since = sim.time; c.x = float(c.get("x", rng.randf_range(-500.0, 700.0))); c.seen = {}; c.text = "Something lies on runway %s" % pair; note(c, "%s reported on runway %s" % [what.capitalize(), pair])
	if not mine(): c.auto = sim.time + 6.0
func _shut_by_hand(pair: String) -> bool:
	if sim.closed_runways.has(pair): return true
	return Game.field != null and Game.field.jobs.any(func(j): return j.pair == pair and j.kind in ["inspect", "debris", "sweep"])
func _dirty(c: Dictionary) -> void:
	var t: float = sim.time - c.since
	if _shut_by_hand(c.pair): c.by_hand = true; note(c, "The tower closes runway %s after %d seconds" % [c.pair, int(t)]); _sweep(c); return
	for o: Aircraft in sim.aircraft: # a wheel at speed over something hard
		if not o.on_ground or o.gs < 55.0 or c.seen.has(o.id) or Airport.pair_of(o.pos) != c.pair or absf(o.pos.x - c.x) > 90.0: continue
		c.seen[o.id] = true
		if rng.randf() < float(c.data.get("burst", 0.3)) and c.what != "bird remains": _burst(c, o); return
	if t > 40.0 and not c.has("hint") and help_level() != "expert" and mine(): c.hint = true; colleague("Something lies on %s. Shall we close it and send the car?" % c.pair)
	if sim.time > float(c.get("auto", c.since + 150.0)):
		if mine(): _line("ops", "Tower, we heard about runway %s. We close it and have a look." % c.pair, true); note(c, "Nobody closed runway %s, so the airfield crew did" % c.pair)
		_sweep(c)
func _sweep(c: Dictionary) -> void: c.text = "Runway %s is closed until the airfield car has looked at it" % c.pair; ev._close(c.pair, c.what); c.spot = Vector3(c.x, 0, c.spot.z); c.stage = 5; ev._raise()
## Somebody rolled over it: that plane is the trouble now.
func _burst(c: Dictionary, o: Aircraft) -> void:
	note(c, "%s rolls over it and bursts a tire" % o.callsign)
	if o.phase == P.TAKEOFF_ROLL and o.gs > 95.0: # too fast to stop: it flies, and comes back later. The runway is swept meanwhile
		_sweep(c); ev.step_aside(); ev.trigger("gear", {"ac": o, "tire": true}); return
	c.ac = o; c.kind = "gear"; c.real = false; c.stays = true; c.declared = sim.time; c.patience = sim.time; c.landed = sim.time; c.known = {"nature": true}; c.chance = true; c.burst = true; o.emergency = "gear"; o.cleared_takeoff = false
	pilot(o, "we have burst a tire, we are stopping on the runway"); c.step = "roll"; c.text = "%s has burst a tire on runway %s" % [o.callsign, c.pair]; Bus.emergency_started.emit(o, "gear"); ev._raise()
	if o.phase == P.TAKEOFF_ROLL: sim.execute(o, {"t": "CANCEL_TAKEOFF"})

# ------------------------------------------------------------------ no radio
func _radio(c: Dictionary, a: Aircraft) -> void:
	if sim.time > c.until and a.squawk != "7600": a.squawk = "7600"; c.declared = sim.time; c.text = "%s sends the code for a dead radio" % a.callsign; Bus.emergency_started.emit(a, "radio"); ev._raise(); note(c, "%s sends the code for a dead radio" % a.callsign)
	if a.cleared_land and not c.has("light"): c.light = true; note(c, "The tower shows %s a green light" % a.callsign)
	var back := func() -> void: a.emergency = ""; a.squawk = a.tags.get("old_squawk", a.squawk); Radio.pilot_call(a, &"RADIO_CHECK", {"text": "we have the second radio working, sorry about that"})
	if a.phase in [P.GO_AROUND, P.ARRIVAL] and a.alt() > 1500.0: back.call(); ev._finish(true, "%s found its second radio after going around" % a.callsign); return
	if not a.on_ground or a.gs > 25.0: return
	if not c.has("landed"): c.landed = sim.time
	elif sim.time - c.landed > 20.0:
		back.call()
		if c.has("light"): ev._finish(true, "%s landed without a radio, on a green light from the tower" % a.callsign, 100 if mine() else 0)
		else: ev._finish(false, "%s landed without a radio, and nobody showed it a light" % a.callsign, -40 if mine() else 0)
