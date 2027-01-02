class_name BossWorld
extends RefCounted
## Everything boss mode reads from and does to the real simulations: Sim, the tower's systems and the airfield. The rest of boss/ asks only here.

const P := Aircraft.Phase
const LEVEL := {"12": 12, "11": 11, "10": 10, "9": 9, "8": 8, "7": 7, "G": 0, "B": -1}
const LEVEL_Y := {12: 80.0, 11: 75.0, 10: 71.0, 9: 67.0, 8: 63.0, 7: 59.0, 0: 1.0, -1: -8.0}
const INSIDE := {"boss": 12, "ops": 9, "break": 8, "stairs": 9, "workshop": -1}
const OUTSIDE := {"station": Vector3(-820, 0, 60), "terminal": Vector3(-40, 0, 106), "bags": Vector3(-180, -4, 106), "farm": Vector3(900, 0, 40), "gate:west": Vector3(-980, 0, -40), "field": Vector3(60, 0, -300), "out": Vector3(-1500, 0, 420), "substation": Vector3(1000, 0, 120)}
const CAPACITY := {"DEL": 7.0, "GND": 9.0, "TWR": 7.0, "APP": 10.0}
const TEAM_OF := {"ops": "ops1", "winter": "snow", "electric": "electric"}
const ROAD_KT := 11.0                    ## m/s of a car on the service road, with the corners

class QuietStaff extends LinkStaff:      ## in boss mode the airfield people do what the boss, their rights or their patience tell them
	func second() -> void: pass

var b: BossBrain
var bld: Building
var works: TowerWorks
var f: AirportField
var air: AirportSystems
var sys: TowerSystems
var tr: TrafficManager
var cars := {}
var held := 0                            ## planes Center keeps for us
var stop_until := 0.0
var landed_t: Array = []
var _next_in := 0.0
var _was: LinkStaff
var _closed := {}                        ## incident id -> [pair]
var _load := {}
var _q := {}
var _breakers := {}

func _init(brain: BossBrain) -> void: b = brain

func attach(o := {}) -> void:
	var mods: Dictionary = Game.main.get("mods") if Game.main != null and Game.main.get("mods") is Dictionary else {}
	sys = o.get("sys", mods.get("systems")); air = o.get("air", AirportSystems.it); bld = o.get("building", Game.building); works = o.get("works", sys.works if sys != null else null); f = o.get("field", Game.field); tr = Sim.traffic
	if air != null and not air.staff is QuietStaff:
		_was = air.staff; var q := QuietStaff.new(air); air.parts[air.parts.find(_was)] = q; air.staff = q; q.reset(air.cfg)
	quiet()
## The brain is the only one who lets things go wrong
func quiet() -> void:
	if sys != null: sys.trouble.enabled = false
	if air != null: air.trouble.enabled = false; air.hazards = false
	if Sim.events != null: Sim.events.enabled = false
	if Sim.ai != null: Sim.ai._cfg_due = 1e12
func release() -> void:
	if air != null and is_instance_valid(air) and _was != null and air.staff is QuietStaff: air.parts[air.parts.find(air.staff)] = _was; air.staff = _was
	if Sim.ai != null: Sim.ai._cfg_due = -1.0
	for d in ["DEL", "GND", "TWR", "APP"]: desk_empty(d, false)
	b = null; sys = null; air = null; works = null; _was = null

# ------------------------------------------------------------------ places
static func level(place: String) -> int:
	if place.begins_with("desk:") or place.begins_with("beside:"): return 12
	if place.begins_with("level:"): return LEVEL.get(place.trim_prefix("level:"), 0)
	return INSIDE.get(place, 99)
static func pos(place: String) -> Vector3:
	var l := level(place); if l != 99: return Vector3({"boss": 1.5, "workshop": 4.0}.get(place, 0.0), LEVEL_Y[l], Airport.TOWER_POS.z)
	if place.begins_with("runway:"): var pr := place.trim_prefix("runway:"); return Vector3(0, 0, Airport.PAIRS[pr].z) if Airport.PAIRS.has(pr) else OUTSIDE.field
	if place.begins_with("stand:"): var s := place.trim_prefix("stand:"); return Vector3(Airport.stands[s].x, 0.0, Airport.stands[s].z) if Airport.stands.has(s) else OUTSIDE.terminal
	if place.begins_with("taxi:"): var n := place.trim_prefix("taxi:"); return Airport.nodes[n].p if Airport.nodes.has(n) else Vector3(100, 0, -145)
	return OUTSIDE.get(place, Vector3.ZERO)
## The name of a runway as everybody says it now: by the end they land on
static func rw(pair: String) -> String: return pair if not "/" in pair else (pair.get_slice("/", 1) if Sim.rwy_config.get("flow", "WEST") == "WEST" else pair.get_slice("/", 0))
func place_name(place: String) -> String:
	if place.begins_with("desk:") or place.begins_with("beside:"): return "%s desk" % Airport.POSITION_NAMES.get(StringName(place.get_slice(":", 1)), "")
	if place.begins_with("level:"): return {"B": "Plant hall, basement", "G": "Ground floor", "8": "Level 8", "7": "Your office"}.get(place.get_slice(":", 1), "Level " + place.get_slice(":", 1))
	if place.begins_with("runway:"): return "Runway " + rw(place.trim_prefix("runway:"))
	if place.begins_with("stand:"): return "Stand " + place.trim_prefix("stand:")
	if place.begins_with("taxi:"): return "Taxiway " + place.trim_prefix("taxi:").left(1)
	return {"boss": "Your desk", "ops": "Operations room", "break": "Break room", "stairs": "Stairs", "workshop": "Workshop", "station": "Fire station", "terminal": "Terminal", "bags": "Baggage hall", "farm": "Fuel farm", "gate:west": "West gate", "field": "Airfield", "out": "Off the airport"}.get(place, place.capitalize())
## The same place the way somebody says it: "in the plant hall", "at stand 7"
func spot(place: String) -> String:
	if place.begins_with("desk:") or place.begins_with("beside:"): return "at the %s desk" % Airport.POSITION_NAMES.get(StringName(place.get_slice(":", 1)), "")
	if place.begins_with("level:"): return {"B": "down in the plant hall", "G": "on the ground floor"}.get(place.get_slice(":", 1), "on level " + place.get_slice(":", 1))
	if place.begins_with("runway:"): return "on runway " + rw(place.trim_prefix("runway:"))
	if place.begins_with("stand:"): return "at stand " + place.trim_prefix("stand:")
	if place.begins_with("taxi:"): return "on taxiway " + place.trim_prefix("taxi:").left(1)
	return {"boss": "at your desk", "ops": "in the operations room", "break": "in the break room", "stairs": "on the stairs", "workshop": "in the workshop", "station": "at the fire station", "terminal": "in the terminal", "bags": "in the baggage hall", "farm": "at the fuel farm", "gate:west": "at the west gate", "field": "out on the airfield", "out": "away from the airport"}.get(place, "at " + place_name(place).to_lower())
## s from one place to another: lift or stairs, then on foot, then by car
func travel(from: String, to: String, role := "") -> float:
	if from == to: return 2.0
	var a := level(from); var c := level(to); var lift: bool = (bld == null or bld.live("lift")) and not b.fx_on("lift")
	if a != 99 and c != 99: return 8.0 if a == c else (18.0 + 3.0 * absi(a - c) if lift else 12.0 + 11.0 * absi(a - c))
	var s := 0.0
	for l in [a, c]: if l != 99: s += (25.0 + 3.0 * absi(l) if lift else 15.0 + 11.0 * absi(l)) + 25.0
	var p := pos(from) if a == 99 else Vector3(0, 0, 95); var q := pos(to) if c == 99 else Vector3(0, 0, 95)
	return s + 12.0 + (absf(p.x - q.x) + absf(p.z - q.z)) / (ROAD_KT * (1.7 if role == "fire" else 1.0)) * (1.25 if wx().vis_sm < 1.0 else 1.0)

# ------------------------------------------------------------------ cars people drive
func car(id: int) -> Dictionary: return cars.get(id, {}) if id != 0 else {}
func send_car(x: Dictionary, place: String, s: float) -> void:
	if level(place) != 99 or Sim.vehicles_mod == null or not b.with_cars or x.role in ["technician", "controller", "liaison", "airfield", "electrician", "snow"]: return
	if x.role == "fire":                 # the engines themselves
		if place == "station": Sim.vehicles_mod.recall()
		else: Sim.vehicles_mod._trucks_to(pos(place) + Vector3(0, 0, 30.0 if pos(place).z > -100.0 else -20.0))
		return
	var v: Dictionary = car(x.car)
	if v.is_empty(): v = Sim.vehicles_mod._make("follow", pos(x.from) + Vector3(6.0 + 3.0 * cars.size(), 0, 8.0), 90.0); v.who = x.id; cars[v.id] = v; x.car = v.id
	var goal := pos(place) + Vector3(7.0, 0, 9.0)
	if place.begins_with("runway") or place.begins_with("taxi") or place == "field": Sim.vehicles_mod._taxiway_drive(v, goal)
	else: var pts: Array = Sim.vehicles_mod._to_road(v.pos); pts.append(Vector3(goal.x, 0, GroundVehicles.ROAD_Z)); pts.append(goal); Sim.vehicles_mod._drive(v, pts)
	v.state = "respond"; v.lights = true

# ------------------------------------------------------------------ desks
func desk_count() -> void:
	_q.clear()
	for a: Aircraft in Sim.aircraft:
		var d := String(a.controller); if not CAPACITY.has(d) or a.phase in [P.ARRIVED, P.CRASHED] or a.phase == P.PARKED and a.request == &"": continue
		var q: Dictionary = _q.get_or_add(d, {"planes": 0, "waiting": 0, "wait": 0.0, "cs": []}); q.planes += 1; q.cs.append(a.callsign)
		if a.request != &"": q.waiting += 1; q.wait = maxf(q.wait, Sim.time - a.request_time)
func desk_queue(d: String) -> Dictionary: return _q.get(d, {"planes": 0, "waiting": 0, "wait": 0.0, "cs": []})
func desk_load(d: String) -> float:
	var q := desk_queue(d); var air_t: float = Sim.ai.load_of(StringName(d)) if Sim.ai != null else 0.0
	return clampf(0.10 + 0.72 * q.planes / CAPACITY[d] + 0.22 * air_t + 0.03 * q.waiting + (0.08 if wx().vis_sm < 2.0 else 0.0), 0.05, 1.15)
func any_callsign(d: String) -> String: var c: Array = desk_queue(d).cs; return c[b.rng.randi() % c.size()] if not c.is_empty() else ""
## An empty desk is silent, except in a company: there Bay Center works it from far away (career/firm_staff.gd)
func desk_empty(d: String, on: bool) -> void:
	if Firm.live() and b != null: if on: b.staff.seat[d] = "center"
	if Sim.ai != null: Sim.ai.holds[StringName(d)] = on and not Firm.live()
	if Firm.live() and Firm.it.crew != null: Firm.it.crew.pace()
func desk_words(d: String) -> String:
	var q := desk_queue(d); var n: int = q.planes
	if n == 0: return "Nobody on the frequency. All yours."
	return "%s on the frequency%s, %s. All yours." % [["No planes", "One plane", "Two planes", "Three planes", "Four planes", "Five planes", "Six planes", "Seven planes", "Eight planes"][mini(n, 8)], "" if q.waiting == 0 else (", one waits for an answer" if q.waiting == 1 else ", %d wait for an answer" % q.waiting), "the wind is turning" if b.runways != null and b.runways.wind_turning() else "%s is next" % q.cs[0]]

# ------------------------------------------------------------------ teams on the airfield (field/field.gd does the work)
func order_job(kind: String, i: Dictionary, who: String) -> int:
	if f == null or TEAM_OF.get(AirportField.JOBS[kind][1], "") != who: return 0
	var target: String = i._x.get("fault", ""); if kind == "repair" and not f.faults.has(target): return 0
	return int(f.order_job(kind, i.ref.pair if kind != "repair" else "", target).get("id", 0))
func job_state(id: int) -> String: var j: Dictionary = f.job(id) if f != null else {}; return j.get("state", "gone")
func job(id: int, work: float, dt: float) -> Dictionary:
	var j: Dictionary = f.job(id); if j.is_empty() or j.state == "leaving": return {"state": "gone", "done": 1.0}
	if j.state == "working":
		var need: float = AirportField.FAULTS[j.target.get_slice("_", 0)][2] if j.kind == "repair" and f.faults.has(j.target) else AirportField.JOBS[j.kind][2]
		var more := maxf(0.0, dt * (1.0 / maxf(20.0, work) - 1.0 / need)); if j.done > 0.98: more = 0.0      # the last step is the team's own
		f._work(j, j.done, minf(0.99, j.done + more)); j.done = maxf(j.done, minf(0.99, j.done + more))
	return {"state": j.state, "done": j.done}
func drop_job(id: int) -> void: if f != null and not f.job(id).is_empty(): f.recall(id)

# ------------------------------------------------------------------ runways, stands, rate
func pair_of(rw: String) -> String: return AirportField.SIDE.get(rw, "09L/27R")
func landing() -> String: return Sim.rwy_config.arr[0] if not Sim.rwy_config.arr.is_empty() else "27R"
func departing() -> String: return Sim.rwy_config.dep[0] if not Sim.rwy_config.dep.is_empty() else "27L"
var _shut := {}
func close_runway(pair: String, key: String, why: String) -> void:
	if air != null: air.close_runway(pair, key, why, true); air.avoid_runway(pair, key)
	else:                                                                    # without the airport's systems (tests): the same rule, every reason for itself
		if not _shut.has(pair): _shut[pair] = {}
		_shut[pair][key] = why; Sim.closed_runways[pair] = why; if Sim.ai != null: Sim.ai.closed[pair] = why
func open_runway(pair: String, key: String) -> void:
	if air != null: air.open_runway(pair, key); air.free_runway(pair, key)
	else:
		if _shut.has(pair): _shut[pair].erase(key); if not _shut[pair].is_empty(): Sim.closed_runways[pair] = _shut[pair].values()[-1]; return
		Sim.closed_runways.erase(pair); if Sim.ai != null: Sim.ai.closed.erase(pair)
func close_stand(id: String, why: String) -> void: if f != null: f.close_stand(id, why)
func neighbours(id: String) -> Array:
	if not Airport.stands.has(id): return []
	var s: Dictionary = Airport.stands[id]; return Airport.stands.keys().filter(func(o): return o != id and absf(Airport.stands[o].x - s.x) < 75.0 and Airport.stands[o].kind == s.kind)
func at_stand(id: String) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.stand == id and a.phase in [P.PARKED, P.ARRIVED, P.PUSHBACK]: return a
	return null
func parked(kinds := ["gate"]) -> Array: return Sim.aircraft.filter(func(a): return a.phase == P.PARKED and Airport.stands.get(a.stand, {}).get("kind", "") in kinds)
## This plane leaves later. It has not called yet, or it waits with its request
func delay(ac: Aircraft, s: float) -> void: ac.sched_time += s; if ac.request == &"" and not ac.has_clearance: ac.tags.call_at = maxf(ac.tags.get("call_at", 0.0), Sim.time) + s
## n planes go to Port Alder, the one that somebody has just talked about first. In sight they turn and fly away, they do not vanish
func divert(n: int, why: String, cs := "") -> int:
	var l := Sim.aircraft.filter(func(a): return a.phase == P.ARRIVAL and a.emergency == "" and not a.on_ground); l.sort_custom(func(x, y): return x.callsign == cs if (x.callsign == cs) != (y.callsign == cs) else x.pos.length_squared() > y.pos.length_squared()); var k := 0
	for a in l.slice(0, n): if air != null: air.aids.divert(a, why, "Port Alder"); k += 1
	return k
func leave(a: Aircraft, why: String) -> void:
	if air != null: air.aids.divert(a, why, "Port Alder")
	else: Sim.traffic.plans.release(a); Sim.remove_aircraft(a)
func clear() -> bool: return wx().vis_sm >= 4.0 and wx().ceiling_ft > 1500.0
func wx() -> WeatherState: return Sim.wx

## Center lets them in one by one, as fast as we have agreed and as the trouble allows
func flow(dt: float) -> void:
	if tr == null or tr.paused: return
	var r := b.runways.effective(); held = tr.pending.filter(func(p): return p.has("late")).size()
	if tr.pending.is_empty(): return
	var p: Dictionary = tr.pending[0]; if p.spawn > Sim.time + 1.0: return
	if Sim.time < stop_until or Sim.time < _next_in: p.spawn = Sim.time + 1.0 + dt; p.slot += dt; p.late = true
	else: _next_in = Sim.time + 3600.0 / maxf(4.0, r)

# ------------------------------------------------------------------ electricity one can do without
func save_power(on: bool) -> void:
	if bld == null: return
	for c in ["glass_heat", "sockets", "hvac_cab"]:
		if on: _breakers[c] = bld.breakers[c]; bld.set_breaker(c, false)
		elif _breakers.get(c, "") == "on": bld.set_breaker(c, true)
func remote_ok() -> String:
	if bld == null: return ""
	if not bld.board.UPS: return "No electricity for the remote control. Somebody has to go there"
	if bld.server_for("net") == "": return "The network is down. Somebody has to go there"
	return ""

func forecast(t: float) -> Dictionary: return Sim.weather._state(t) if Sim.weather != null and not Sim.weather.frames.is_empty() else {"t": t, "dir": wx().wind_dir, "wind_kt": wx().wind_kt, "gust_kt": wx().gust_kt, "vis_sm": wx().vis_sm, "ceiling_ft": wx().ceiling_ft, "cover": wx().cover, "precip_rate": wx().precip_rate, "temp_c": wx().temp_c, "dew_c": wx().dew_c, "altimeter": 29.9, "thunder": wx().thunder}
