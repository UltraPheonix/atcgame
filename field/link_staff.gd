class_name LinkStaff
extends RefCounted
## The people who run the airfield when the player does not: always the safe, slow thing, one at a time. Whoever does something at the
## airfield desk is left more time. `mine` tells an order of the staff from an order of the player.

const WAIT := {"warning": 45.0, "caution": 80.0, "info": 170.0}
const REST := {"inspect": 1100.0, "birds": 1300.0, "sweep": 500.0, "plough": 420.0, "deice": 420.0, "debris": 60.0, "lamps": 3000.0, "drain": 300.0, "repair": 0.0, "rubber": 9000.0}

var sys: AirportSystems
var mine := false                        ## an order is being given by the staff right now
var acts := 0                            ## orders by the staff
var player_acts := []                    ## [{t, what, id}] orders by the player
var _last := {}                          ## "kind/pair" -> time
var _good := 0.0                         ## s of good visibility
var _misty := true                       ## there was fog since the rules were switched on, so they may end with it
var _slick := {}                         ## pair -> since when the snow team is needed there
var _seen := 1
var _was := {}

func _init(s: AirportSystems) -> void: sys = s
func reset(_c: Dictionary) -> void:
	mine = false; acts = 0; player_acts.clear(); _last.clear(); _slick.clear(); _good = 0.0; _misty = true; _seen = sys.f._next
	sys.f.changed.connect(_on_changed); _was = _switches()

func _switches() -> Dictionary: return {"low_vis": sys.f.low_vis, "grid": sys.f.grid, "fuel_stop": sys.f.fuel_stop, "tx": AirportField.ENDS.map(func(e): return sys.f.ils[e].tx), "auto": sys.f.ils_auto}

## Notices what somebody at the desk does, so that it can be rewarded and nobody works against it.
func _on_changed(_what: String) -> void:
	var now := _switches(); if now.low_vis and not _was.low_vis and not mine: _misty = false
	for k in now: if now[k] != _was[k]: if not mine and not (k == "grid" and sys.f.grid_auto): player_acts.append({"t": Sim.time, "what": k, "id": 0})
	_was = now
	for j in sys.f.jobs: if j.id >= _seen: _seen = j.id + 1; if not mine: player_acts.append({"t": Sim.time, "what": j.kind, "id": j.id, "pair": j.pair, "target": j.target})

func by_player(what: String, since: float, target := "") -> bool:
	return player_acts.any(func(a): return a.what == what and a.t >= since and (target == "" or a.get("target", "") == target))
func at_desk() -> bool: return not player_acts.is_empty() and Sim.time - float(player_acts[-1].t) < 420.0

func _do(c: Callable) -> void: mine = true; c.call(); mine = false; acts += 1

func second() -> void:
	var f := sys.f; var slow := 2.2 if at_desk() else 1.0; _fog(slow)
	if int(Sim.time) % 3 != 0: return
	var ids := f.alarms.keys(); ids.sort_custom(func(p, q): return WAIT.get(f.alarms[p].level, 90.0) < WAIT.get(f.alarms[q].level, 90.0) or f.alarms[p].level == f.alarms[q].level and f.alarms[p].t < f.alarms[q].t)
	for id in ids:                                                           # what is worst first
		if not f.alarms.has(id): continue
		var a: Dictionary = f.alarms[id]; var age := f.time - float(a.t)
		if age < WAIT.get(a.level, 90.0) * slow * (1.6 if a.ack else 1.0): continue
		if id.begins_with("fault_"): _fault(id.trim_prefix("fault_")); continue
		var d: Dictionary = a.do
		if d.get("do", "") == "low_vis": _do(f.set_low_vis.bind(true))
		elif d.has("job") and not d.job in ["sweep", "deice", "plough"]: _order(d.job, d.get("pair", ""), d.get("target", ""))
	_winter()

func _fault(id: String) -> void:
	var f := sys.f; var k := id.get_slice("_", 0)
	if k in ["loc", "gp"]:                                                   # the other transmitter first, the repair after that
		var e := id.get_slice("_", 1); var tx := int(id.get_slice("_", 2))
		if f.ils[e].tx == tx and not f.faults.has("%s_%s_%d" % [k, e, 3 - tx]): _do(f.swap_transmitter.bind(e)); return
	elif k == "feed" and id == "feed_" + f.grid and not f.faults.has("feed_south" if f.grid == "north" else "feed_north"): _do(f.set_grid.bind("south" if f.grid == "north" else "north")); return
	if not f.faults[id].fixing: _order("drain" if k == "drain" else "repair", id.get_slice("_", 1) if k == "drain" else "", id)

func _order(kind: String, pair := "", target := "") -> void:
	var f := sys.f; var key := kind + "/" + pair + target; var team: String = AirportField.JOBS[kind][1]
	if Sim.time - float(_last.get(key, -9999.0)) < REST.get(kind, 300.0): return
	if f.jobs.filter(func(j): return j.team == team).size() >= (1 if AirportField.JOBS[kind][3] else 3): return
	if AirportField.JOBS[kind][3] and f.jobs.any(func(j): return AirportField.JOBS[j.kind][3] and j.pair != ""): return      # one runway job at a time is enough for everybody
	_last[key] = Sim.time; _do(func(): f.order_job(kind, pair, target))

## Snow, slush and ice: the worse runway first, never both at once.
func _winter() -> void:
	var f := sys.f; var best := ""; var need := 0.0; var kind := ""; var wait: float = WAIT.warning * (2.2 if at_desk() else 1.0)
	for p in AirportField.PAIRS:
		var ice := 0.0; var deep := 0.0
		for s in f.surface[p]: ice = maxf(ice, s.ice); deep = maxf(deep, s.snow / 5.0 + s.slush / 3.0)
		var n := maxf(ice * 8.0, deep); if p == AirportField.SIDE[Startup.landing()]: n *= 1.15
		if n <= 1.0: _slick.erase(p); continue
		if Sim.time - float(_slick.get_or_add(p, Sim.time)) < wait: continue      # the player may want to do it
		if n > need: need = n; best = p; kind = "deice" if ice > 0.15 and deep < 1.2 else "plough"
	if best != "": _order(kind, best)

func _fog(slow: float) -> void:
	var f := sys.f; _good = _good + 1.0 if f.rvr_ft > 4500.0 else 0.0
	if _good == 0.0: _misty = true
	if f.low_vis and _misty and _good > 240.0 * slow and not FogSteps.player_decides(): _do(f.set_low_vis.bind(false))
	elif not f.low_vis and f.rvr_ft < 2600.0 and not at_desk() and Sim.time > 120.0 and not FogSteps.player_decides(): _do(f.set_low_vis.bind(true))
