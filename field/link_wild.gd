class_name LinkWild
extends RefCounted
## Birds that are really there hit engines, and a drone near the final stops the landings on that side.

const P := Aircraft.Phase
const NEAR := 700.0                      ## m from the line an aircraft flies

var sys: AirportSystems
var strikes := 0
var drone_pair := ""

func _init(s: AirportSystems) -> void: sys = s
func reset(_c: Dictionary) -> void: strikes = 0; drone_pair = ""
func forget(_ac: Aircraft) -> void: pass

func phase(ac: Aircraft, old, now) -> void:
	if now == P.CLIMB and old == P.TAKEOFF_ROLL: _birds(ac, ac.assigned_runway)
	elif now == P.LANDING_ROLL: _birds(ac, ac.approach_runway)

func _birds(ac: Aircraft, rw: String) -> void:
	if not sys.hazards or not AirportField.SIDE.has(rw) or ac.emergency != "": return
	if sys.rng.randf() < sys.f.strike_risk(AirportField.SIDE[rw]) * 0.09: hit(ac, rw)

## A flock meets this aircraft. On departure sim/events.gd carries on from here; after a landing the runway needs a look.
func hit(ac: Aircraft, rw: String) -> void:
	strikes += 1; var p: String = AirportField.SIDE[rw]; var fl := sys.f.flocks.filter(func(x): return not x.away and absf(x.pos.y - Airport.PAIRS[p].z) < 260.0)
	var what: String = fl[0].kind if not fl.is_empty() else "birds"; sys.note("ops", "%s hit %s at runway %s" % [ac.callsign, what, rw])
	for x in fl.slice(0, 1): x.away = true
	if not ac.is_arrival and Sim.events != null and Sim.events.trigger("bird", {"ac": ac}): return
	Radio.pilot_call(ac, &"BIRD_STRIKE", {"text": "we hit %s %s, there may be remains on runway %s" % [what, "on landing" if ac.is_arrival else "on departure", rw], "pos": &"TWR"})
	if not sys.f.debris.has(p): sys.f.drop_debris(p, clampf(inverse_lerp(Airport.PAIRS[p].x0, Airport.PAIRS[p].x1, ac.pos.x), 0.05, 0.95), "bird remains"); sys.f.debris[p].known = true

func second() -> void:
	var d: Dictionary = sys.f.drone; var pair := ""
	if not d.is_empty():
		var best := INF      # both runways, not only those in use: with everything on the other one because of it, it is still there
		for e in ["27R", "27L"] if Sim.rwy_config.get("flow", "WEST") == "WEST" else ["09L", "09R"]:
			var l := Airport.rwy_local(e, Vector3(d.pos.x, 0.0, d.pos.y))
			if l.x > -6000.0 and l.x < 3600.0 and absf(l.y) < minf(best, NEAR): best = absf(l.y); pair = AirportField.SIDE[e]
	if pair != drone_pair:
		if drone_pair != "": sys.open_runway(drone_pair, "drone"); sys.free_runway(drone_pair, "drone")
		drone_pair = pair
		if pair != "":
			sys.close_runway(pair, "drone", "there is a drone near it"); sys.avoid_runway(pair, "drone"); sys.note("ops", "Drone near runway %s: no landings or takeoffs there" % pair)
			if sys.tower_is_player(): sys.say_to_player("A drone flies near runway %s. Use the other runway until the police have it." % pair, "warn")
	if pair == "": return
	for ac: Aircraft in Sim.aircraft:
		if ac.phase == P.FINAL and AirportField.SIDE.get(ac.approach_runway, "") == pair and ac.emergency == "" and sys.final_nm(ac) < 3.0 and sys.final_nm(ac) > 0.4: sys.aids.around(ac, "there is a drone in front of us")
