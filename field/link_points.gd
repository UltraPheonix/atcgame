class_name LinkPoints
extends RefCounted
## Points for deciding well, and the few that are lost when crews are told the wrong thing. Only when the player holds the position.

const P := Aircraft.Phase

var sys: AirportSystems
var last_use := {}                       ## runway pair -> time of the last landing or takeoff on it
var given: Array = []                    ## [{t, pts, text}]
var _team := {}                          ## runway pair -> {t, before}: when a team left it, for the tight gap
var _fog := false
var _paid := {}

func _init(s: AirportSystems) -> void: sys = s
func reset(_c: Dictionary) -> void: last_use.clear(); given.clear(); _team.clear(); _fog = false; _paid.clear()

func add(pts: int, text: String, ac: Aircraft = null, notable := false) -> void:
	given.append({"t": Sim.time, "pts": pts, "text": text}); sys.note("ops", "%s (%+d)" % [text, pts])
	if Sim.scoring != null: Sim.scoring.add(pts, text, "airfield", ac, notable)

func phase(ac: Aircraft, _old, now) -> void:
	if not now in [P.LANDING_ROLL, P.TAKEOFF_ROLL]: return
	var p: String = AirportField.SIDE.get(ac.approach_runway if now == P.LANDING_ROLL else ac.assigned_runway, ""); if p == "": return
	last_use[p] = Sim.time; var g: Dictionary = _team.get(p, {}); if g.is_empty(): return
	_team.erase(p)
	if g["in"] - g.before < 60.0 and Sim.time - g.t < 75.0 and Sim.time - g.t > 3.0: add(40, "Tight gap: %s on and off runway %s between two aircraft" % [g.name, sys.end_in_use(p)], null, true)

func team_done(j: Dictionary, s: Dictionary) -> void:
	if not sys.tower_is_player() or s.auto: return
	if j.done >= 1.0: _team[j.pair] = {"t": Sim.time, "in": s["in"], "before": s.last, "name": j.name}; add(10, "%s finished on runway %s" % [j.name, sys.end_in_use(j.pair)])

func told_right(ac: Aircraft, r: Dictionary) -> void:
	if sys.tower_is_player() and r.told.min() < 5 and not _paid.has(r.pair + str(r.told)): _paid[r.pair + str(r.told)] = true; add(15, "%s found the runway just as you reported it" % ac.callsign, ac)
func told_wrong(ac: Aircraft, r: Dictionary) -> void:
	var old: Dictionary = sys.f.alarms.get("old_" + r.pair, {}); var warned: bool = not old.is_empty() and sys.f.time - float(old.t) > 90.0
	if sys.tower_is_player() and warned: add(-25, "%s was told braking %s and found %s" % [ac.callsign, AirportField.BRAKING[r.told.min()], AirportField.BRAKING[r.worst]], ac)
func slid(ac: Aircraft, r: Dictionary) -> void:
	if sys.tower_is_player(): add(-150 if r.told.min() > r.worst else -60, "%s slid off runway %s" % [ac.callsign, r.rw], ac, true)
func went_around(_ac: Aircraft, _why: String) -> void: pass
func diverted(ac: Aircraft, to: String, _why: String) -> void:
	if Game.is_player(&"APP") or Game.is_player(&"TWR"): sys.say_to_player("%s goes to %s instead." % [ac.callsign, to], "info")

## Sending somebody around for a good reason is not a mistake.
func command(ac: Aircraft, cmd: Dictionary) -> void:
	if cmd.get("t", "") != "GO_AROUND" or not sys.tower_is_player(): return
	var h := sys.aids.hazard(ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway)
	if h != "" and not _paid.has("ga%d" % ac.id): _paid["ga%d" % ac.id] = true; add(20, "%s sent around in time: %s" % [ac.callsign, h], ac)

func second() -> void:
	var f := sys.f; var fog := minf(f.true_rvr(AirportField.PAIRS[0], 1), f.true_rvr(AirportField.PAIRS[1], 1)) < 1800.0
	if fog and not _fog and not _paid.has("fog") and Sim.time > 60.0:
		_paid.fog = true
		if f.low_vis and sys.staff.by_player("low_vis", 0.0) and Sim.rwy_config.arr.all(func(e): return f.approach(e).kind == "CAT III"): add(60, "Ready for the fog before it came", null, true)
	_fog = fog
