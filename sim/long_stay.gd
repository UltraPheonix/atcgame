class_name LongStay
extends RefCounted
## Planes that stand at the airport and go nowhere for now: night stoppers, spare planes, parcel freighters waiting for the evening, two at the hangars,
## the flying club. They are no flights: Sim.aircraft does not know them, nobody talks to them, the ground radar shows them grey.
## They fill the stands the traffic leaves free and always give way: a flight that finds no stand gets one of theirs (make_room). sim/traffic.gd owns
## the clockwork (setup, tick), everybody may ask on(stand). Drawn by aircraft/aircraft_parked.gd.

const P := Aircraft.Phase
## Stands that stay free of them by day and by night. Stands promised to flights on their way in count as taken.
const KEEP := {"mid": [1, 0], "big": [1, 0], "remote": [0, 0], "ga": [0, 0], "cargo": [0, 0]}
const MOST := 14                                 ## long-stay planes on stands by day, more only while the airport looks emptier than FULL; at night every free one
const FULL := 0.76
## Places that are no stands: [type, x, z of the nose, heading, airline or "" for private]. In front of the hangars, inside one, and the grass-roots flyers.
const EXTRA := [["B738", -884.0, 47.0, 180.0, "NTC"], ["A320", -931.0, 47.0, 180.0, "MBA"], ["AT76", -918.0, 112.0, 180.0, "HBL"],
	["C172", 1222.0, 27.0, 200.0, ""], ["C172", 1288.0, 33.0, 180.0, ""], ["C172", 1303.0, 33.0, 180.0, ""], ["C56X", 1322.0, 36.0, 180.0, ""]]

static var list: Array = []                      ## [{id, stand, type, airline, reg, seed, pos, heading, covers: on the engines, crew: who works on it, bridge: docked, ac: Aircraft}]
static var _rng := RandomNumberGenerator.new()
static var _n := 0
static var _t := 0.0

static func clear() -> void: list.clear()

static func on(stand: String) -> Dictionary:
	for q in list: if q.stand == stand and stand != "": return q
	return {}

static func stands() -> Array: return list.filter(func(q): return q.stand != "").map(func(q): return q.stand)

## At the start of a shift, when the flights have their stands.
static func setup(tr) -> void:
	list.clear(); _n = 0; _t = 20.0
	var cfg: Dictionary = tr.sim.cfg if "cfg" in tr.sim else {}
	if cfg.get("empty", false): return
	_rng.seed = hash("long stay") + int(cfg.get("seed", 1))
	for e in EXTRA:
		var q := _make(e[0], e[4], ""); q.heading = e[3]; q.pos = Vector3(e[1], 0, e[2]) - Units.dir(e[3]) * float(AircraftTypes.T[e[0]].nose)
	for i in 40: if not _add(tr): break

## Once a second.
static func tick(tr) -> void:
	for a in tr.sim.aircraft:                    # somebody was sent there all the same (a saved game, an order of the boss)
		if a.stand != "" and (a.is_arrival or a.phase in [P.PARKED, P.PUSHBACK, P.ARRIVED]): drop(a.stand)
	_t -= 1.0
	if _t > 0.0: return
	_t = 10.0
	var night: bool = tr._night(); var free := _free(tr)
	for c in KEEP:
		if free[c].size() < KEEP[c][int(night)]: _yield(c); return
	_add(tr)

## A flight of this type finds no stand: the first long-stay plane that is on a good one is towed away.
static func make_room(type: String, cargo: bool) -> bool:
	var t := AircraftTypes.get_type(type); var kinds: Array = ["cargo"] if cargo else (["ga"] if t.size == 1 else (["remote", "mid", "big"] if t.size == 2 else (["mid", "big"] if t.size == 3 else ["big"])))
	for c in kinds: if _yield(c): return true
	return false

static func drop(stand: String) -> void:
	for q in list: if q.stand == stand: list.erase(q); return

## A flight that stays where it is, on its stand, until somebody has repaired it.
static func keep(a: Aircraft) -> void:
	drop(a.stand); var q := _make(a.type, a.airline, a.stand); q.reg = a.reg; q.ac.reg = a.reg; q.ac.callsign = a.reg; q.covers = true; q.crew = ""; q.since = -1e4      # shown at once, also while somebody looks

# ------------------------------------------------------------------
static func _class(id: String) -> String:
	var s: Dictionary = Airport.stands[id]; return s.kind if s.kind != "gate" else ("big" if s.size == 4 else "mid")

static func _free(tr) -> Dictionary:
	var out := {"mid": [], "big": [], "remote": [], "ga": [], "cargo": []}; var taken: Array = tr.taken_stands() + stands()
	for a in tr.sim.aircraft: if a.phase == P.ARRIVED: taken.append(a.stand)
	for id in Airport.stands:
		if not taken.has(id) and (Game.field == null or Game.field.stand_ok(id)): out[_class(id)].append(id)
	return out

static func _yield(c: String) -> bool:
	for i in range(list.size() - 1, -1, -1):
		if list[i].stand != "" and _class(list[i].stand) == c: list.remove_at(i); return true
	return false

## One more, on a stand of the kind that has most to spare. False when nothing may be taken any more.
static func _add(tr) -> bool:
	var night: bool = tr._night(); var free := _free(tr); var best := ""; var spare := 0.0
	if not night and stands().size() >= MOST:
		var here: int = tr.sim.aircraft.filter(func(a): return a.phase in [P.PARKED, P.ARRIVED]).size() + stands().size()
		if stands().size() >= MOST + 8 or here >= FULL * Airport.stands.size(): return false
	for c in KEEP:
		var s: float = (free[c].size() - KEEP[c][int(night)]) * {"mid": 1.0, "big": 1.6, "remote": 0.8, "ga": 0.9, "cargo": 1.1}[c]
		if s > spare: spare = s; best = c
	if best == "": return false
	var id: String = free[best][_rng.randi() % free[best].size()]
	for i in 2: var other: String = free[best][_rng.randi() % free[best].size()]; if absf(Airport.stands[other].x) < absf(Airport.stands[id].x): id = other      # rather where the tower looks
	var sizes: Array = {"mid": [3, 3, 3, 2], "big": [4], "remote": [2], "ga": [1], "cargo": [4]}[best]; var size: int = sizes[_rng.randi() % sizes.size()]
	if best == "ga": _make("C56X" if _rng.randf() < 0.6 else "C172", "", id); return true
	var w := []                                  # an airline and one of its types, by the size of its fleet
	for a in FlightPlans.airlines():
		if bool(a.cargo) != (best == "cargo"): continue
		for t in a.fleet: if int(AircraftTypes.get_type(t).size) == size: w.append([float(a.share) * float(a.fleet[t]), a.code, t])
	if w.is_empty(): return false
	var sum := 0.0; for x in w: sum += x[0]
	var r := _rng.randf() * sum; var pick: Array = w[-1]
	for x in w:
		r -= x[0]
		if r <= 0.0: pick = x; break
	_make(pick[2], pick[1], id); return true

static func _make(type: String, airline: String, stand: String) -> Dictionary:
	_n += 1; var s := _rng.randf(); var l := "ABCDEFGHJKLMNPQRSTUVWXYZ"
	var q := {"id": _n, "stand": stand, "type": type, "airline": airline, "seed": s, "heading": 180.0, "pos": Airport.stand_pos(stand, type) if stand != "" else Vector3.ZERO,
		"reg": "N%d%s%s" % [100 + int(s * 811.0) % 899, airline.substr(0, 1) if airline != "" else "T", l[_rng.randi() % l.length()]],
		"covers": _rng.randf() < 0.62, "crew": ["", "clean", "fuel", "load", "stairs"][_rng.randi() % 5] if stand != "" and airline != "" else "",
		"bridge": _rng.randf() < 0.55}
	var a := Aircraft.new(); a.type = type; a.airline = airline; a.reg = q.reg; a.callsign = q.reg; a.stand = stand; a.pos = q.pos; a.heading = 180.0; a.track = 180.0; a.phase = P.PARKED; a.on_ground = true; a.gear = 1.0
	a.sched_time = INF; a.tags.long = q; q.ac = a        # not a flight: only for those who dress a stand (vehicles/, airfield/af_ramp.gd)
	list.append(q); return q
