class_name AirportField
extends RefCounted
## The airport as a working machine: runway surfaces, landing aids, weather instruments, airfield teams, fire cover, fuel, stands,
## wildlife and electricity. No nodes and no real time: step(dt) with simulated seconds, then ask. Same idea as systems/building.gd.
##
## Every fault follows one rule: a fast way round it that the player can choose in the tower, and a slow real repair by a team.
## Vehicles never enter a runway by themselves: they drive to a holding point and ASK. permit(id) is a controller's decision.
##
## Thirds of a runway are counted from the west: 0 west, 1 middle, 2 east. Landing on 27L or 27R touches down in third 2.

signal changed(what)                    ## "surface" | "ils" | "lights" | "sensors" | "job" | "fire" | "fuel" | "stands" | "birds" | "drone" | "power" | "wind" | "alarm" | "procedures"
signal line(who, text, urgent)          ## somebody on the hotline speaks: "ops" | "fire" | "electric" | "fuel" | "terminal" | "met"

const PAIRS := ["09L/27R", "09R/27L"]
const ENDS := ["27R", "09L", "27L", "09R"]
const SIDE := {"27R": "09L/27R", "09L": "09L/27R", "27L": "09R/27L", "09R": "09R/27L"}
const OTHER := {"27R": "09L", "09L": "27R", "27L": "09R", "09R": "27L"}

# ---- runway condition codes as crews know them (6 dry .. 0 nothing left to brake on)
const BRAKING := ["nil", "poor", "medium to poor", "medium", "good to medium", "good", "dry"]
const GRIP := [0.10, 0.28, 0.40, 0.54, 0.68, 0.82, 1.0]                ## share of dry braking
const CROSSWIND := [0.0, 10.0, 15.0, 20.0, 25.0, 30.0, 35.0]          ## kt, typical airliner limits

# ---- airfield teams: kind -> [name, team, s of work, needs the runway, s to get off when called]
const JOBS := {
	"inspect": ["Runway inspection", "ops", 210.0, true, 20.0], "debris": ["Debris pick-up", "ops", 80.0, true, 20.0], "birds": ["Bird patrol", "ops", 150.0, true, 15.0],
	"sweep": ["Sweeping", "winter", 260.0, true, 45.0], "plough": ["Snow clearing", "winter", 420.0, true, 60.0], "deice": ["De-icing the runway", "winter", 230.0, true, 40.0],
	"rubber": ["Rubber removal", "winter", 1300.0, true, 90.0], "drain": ["Clearing a drain", "electric", 420.0, false, 0.0],
	"lamps": ["Changing lamps", "electric", 360.0, true, 40.0], "repair": ["Repair", "electric", 300.0, false, 0.0],
}
const TEAMS := {"ops": ["Ops 1", 55.0], "winter": ["Snow team", 95.0], "electric": ["Electrician", 80.0]}   ## call sign, s to the holding point

const FAULTS := {   ## prefix of a fault id -> [what is wrong, what to do now, repair s]
	"loc": ["Localizer transmitter down on %s", "Switch %s to its second transmitter", 540.0], "gp": ["Glide path transmitter down on %s", "Switch %s to its second transmitter", 540.0],
	"reg": ["Light regulator tripped: %s", "Half of these lights are dark. Send the electrician", 260.0], "wind": ["Wind sensor %s is stuck", "Use another sensor for the wind you read out", 300.0],
	"rvr": ["Visibility sensor %s is dirty", "Its numbers read too low. Send the electrician", 240.0], "pump": ["Fuel pump %s has stopped", "Fuelling is slower. Send the electrician", 420.0],
	"feed": ["Power line %s is down", "Switch the airport to the other line", 900.0], "truck": ["Fire engine %s is out of service", "Fire cover is lower until it is repaired", 700.0],
	"belt": ["Baggage belt %s is jammed", "Bags are late at some gates", 280.0], "bridge": ["Jet bridge at stand %s is stuck", "Send the next arrival to another stand", 480.0],
	"drain": ["Drain blocked beside runway %s", "Water is standing on the runway", 420.0], "bar": ["Stop bar %s is stuck on", "Crews there need a clear word from you", 220.0],
	"radar": ["The approach radar head has stopped", "Aircraft are shown by the backup radar: slower, with less detail", 800.0], "smr": ["The surface radar head has stopped", "Look out of the window: labels come from transponders only", 600.0],
}

# ================================================================== the outside world, set by whoever runs this
var hour := 12.0
var temp_c := 15.0
var dew_c := 8.0
var rain := 0.0                         ## 0..1
var snow := 0.0                         ## 0..1
var thunder := false
var wind_dir := 270.0
var wind_kt := 8.0
var gust_kt := 0.0
var rvr_ft := 6000.0
var ceiling_ft := 12000.0
var vis_sm := 10.0
var active := {"arr": ["27R"], "dep": ["27L"]}
var fuelling := 0                       ## aircraft taking fuel right now
var beam_blocked := {}                  ## runway end -> 0..1: something large stands in front of the landing beam

# ================================================================== state
var surface := {}                       ## pair -> [west, middle, east]: {water, snow, slush, ice (mm), rubber 0..1, chem 0..1, drain 0..1, temp}
var debris := {}                        ## pair -> {x 0..1 from the west, text, known} or missing
var reported := {}                      ## pair -> {codes [w, m, e], t, by, text}: what the tower may tell crews. Grows old!
var ils := {}                           ## end -> {on, tx 1|2, check (s until the monitor is happy)}
var ils_auto := true                    ## follows the runways in use
var low_vis := false                    ## low visibility procedures
var fog_wait := 0.0                     ## s until the ground at the landing beams is clear (life/fog_steps.gd): before that no landings in thick fog
var regs := {}                          ## "27R/A".. light regulators: circuit/half -> on
var lamps := {}                         ## circuit -> share of lamps that work
var wind := {}                          ## end -> {dir, kt, gust}: what the instrument SAYS
var rvr := {}                           ## pair -> [w, m, e] ft: what the instrument SAYS
var burst := {}                         ## a microburst: {pos Vector2(x, z), r, kt, t, life}
var trucks := []                        ## 3 fire engines: {state station|out|refill|fault, water L, foam L, t}
var tank_l := 640000.0
var pumps := {"A": true, "B": true}
var fuel_stop := false                  ## the big red button
var stands := {}                        ## id -> {closed: ""}
var deicing := {"queue": [], "busy": {}, "fluid_l": 18000.0}      ## busy: aircraft id -> s left
var treated := {}                       ## aircraft id -> s of protection left
var flocks := []                        ## {id, pos Vector2, n, kind, away}
var bird_level := 0.2
var drone := {}                         ## {pos Vector2, t}
var grid := "north"                     ## the line in use: north | south
var grid_auto := false                  ## bought in career, or switched on by the player
var faults := {}                        ## id -> {t, fixing}
var jobs := []                          ## {id, kind, pair, target, state driving|asks|working|leaving, t, done 0..1, team, name, x 0..1}
var alarms := {}                        ## id -> {text, level, t, ack, do}
var journal := []                       ## {t, hour, who, text}: the last 200 lines
var time := 0.0
var rng := RandomNumberGenerator.new()

var _next := 1
var _noise := FastNoiseLite.new()
var _said := {}

func _init(seed_ := 1, stand_ids := []) -> void:
	rng.seed = hash("field") + seed_; _noise.seed = seed_; _noise.frequency = 0.01
	for p in PAIRS:
		surface[p] = []
		for i in 3: surface[p].append({"water": 0.0, "snow": 0.0, "slush": 0.0, "ice": 0.0, "rubber": rng.randf_range(0.15, 0.4) if i != 1 else 0.05, "chem": 0.0, "drain": 1.0, "temp": temp_c})
		rvr[p] = [6000.0, 6000.0, 6000.0]
		reported[p] = {"codes": [6, 6, 6], "t": 0.0, "by": "Ops 1", "text": "dry"}
	for e in ENDS:
		ils[e] = {"on": false, "tx": 1, "check": 0.0}; wind[e] = {"dir": wind_dir, "kt": wind_kt, "gust": gust_kt}; beam_blocked[e] = 0.0
	for c in circuits(): regs[c + "/A"] = true; regs[c + "/B"] = true; lamps[c] = rng.randf_range(0.975, 1.0)
	for i in 3: trucks.append({"state": "station", "water": 12000.0, "foam": 1500.0, "t": 0.0})
	for s in stand_ids: stands[str(s)] = {"closed": ""}
	_follow_runways(true)

static func circuits() -> Array: return ["09L/27R", "09R/27L", "als_27R", "als_09L", "als_27L", "als_09R", "taxi", "stopbars"]
static func third_of(x: float) -> int: return clampi(int(x * 3.0), 0, 2)
## Position along a runway, 0 at the west end, for something at touchdown / middle / rollout of a landing on `end`.
static func order(end: String) -> Array: return [2, 1, 0] if end.begins_with("27") else [0, 1, 2]

# ================================================================== questions
# ---- surface
func code(pair: String, third: int) -> int:
	var s: Dictionary = surface[pair][third]
	if s.ice > 0.15: return 0 if s.water > 0.3 or s.snow > 1.0 else 1
	if s.slush > 3.0 or s.water > 3.0: return 2
	if s.snow > 3.0: return 3
	if s.rubber > 0.75 and s.water > 0.1: return 3                  # slippery when wet
	if s.water > 0.1 or s.slush > 0.1 or s.snow > 0.1: return 5
	return 6
## Codes in the order a landing crew meets them: touchdown, middle, rollout.
func codes(end: String) -> Array: return order(end).map(func(i): return code(SIDE[end], i))
func told_codes(end: String) -> Array: return order(end).map(func(i): return reported[SIDE[end]].codes[i])
func worst(pair: String) -> int: return mini(code(pair, 0), mini(code(pair, 1), code(pair, 2)))
func grip(pair: String, x: float) -> float: return GRIP[code(pair, third_of(x))]
func crosswind_limit(pair: String) -> float: return CROSSWIND[worst(pair)]
func report_age(pair: String) -> float: return time - float(reported[pair].t)
## True when what crews are being told no longer matches the runway.
func report_wrong(pair: String) -> bool: return range(3).any(func(i): return absi(int(reported[pair].codes[i]) - code(pair, i)) >= 1)
func surface_text(pair: String, third: int) -> String:
	var s: Dictionary = surface[pair][third]
	if s.ice > 0.15: return "wet ice" if s.water > 0.3 else "ice"
	if s.slush > 0.1: return "slush %d mm" % maxi(1, roundi(s.slush))
	if s.snow > 0.1: return "snow %d mm" % maxi(1, roundi(s.snow))
	if s.water > 3.0: return "standing water %d mm" % roundi(s.water)
	if s.water > 0.1: return "wet, rubber" if s.rubber > 0.75 else "wet"
	return "dry"
## The sentence a controller reads out. Uses the last report, not the truth.
func braking_words(end: String) -> String:
	var c := told_codes(end)
	if c.min() >= 6: return ""
	return "Runway %s, condition codes %d, %d, %d, braking action %s" % [end, c[0], c[1], c[2], BRAKING[c.min()]]

# ---- landing aids
func ils_ok(end: String, part := "") -> bool:
	var s: Dictionary = ils[end]
	if not s.on or s.check > 0.0 or not has_power(): return false
	for k in (["loc", "gp"] if part == "" else [part]):
		if faults.has("%s_%s_%d" % [k, end, s.tx]): return false
	return true
## 0 steady .. 1 useless: vehicles or tails in front of the aerials bend the beam.
func beam_wobble(end: String) -> float: return clampf(beam_blocked[end], 0.0, 1.0)
## What crews may fly to this runway now: {kind "CAT III|CAT II|CAT I|LOC|VISUAL", ceiling_ft, rvr_ft, missing [what stands between here and the next better kind]}
func approach(end: String) -> Dictionary:
	var pair: String = SIDE[end]; var als := light("als_" + end); var edge := light(pair)
	if not ils_ok(end, "loc"): return {"kind": "VISUAL", "ceiling_ft": 1000.0, "rvr_ft": 6000.0, "missing": ["Localizer"]}
	if not ils_ok(end, "gp"): return {"kind": "LOC", "ceiling_ft": 400.0, "rvr_ft": 4000.0, "missing": ["Glide path"]}
	var miss := []
	if not low_vis: miss.append("Low visibility procedures")
	elif fog_wait > 0.0: miss.append("Clear ground at the beams")
	if faults.has("loc_%s_%d" % [end, 3 - ils[end].tx]) or faults.has("gp_%s_%d" % [end, 3 - ils[end].tx]): miss.append("Second transmitter")
	if range(3).filter(func(i): return not faults.has("rvr_%s_%d" % [pair, i])).size() < 2: miss.append("Two visibility sensors")
	if light("stopbars") < 0.9: miss.append("Stop bars")
	if edge < 0.95 or als < 0.95: miss.append("95 % of the runway lights")
	if als < 0.4: return {"kind": "CAT I", "ceiling_ft": 200.0, "rvr_ft": 4000.0, "missing": ["Approach lights"] + miss}
	if not miss.is_empty(): return {"kind": "CAT I", "ceiling_ft": 200.0, "rvr_ft": 1800.0, "missing": miss}
	return {"kind": "CAT III", "ceiling_ft": 0.0, "rvr_ft": 600.0, "missing": []}
## Can an aircraft land on this end in the present weather?
func usable(end: String) -> Dictionary:
	var a := approach(end); var td: float = true_rvr(SIDE[end], order(end)[0])
	if worst(SIDE[end]) == 0: return {"ok": false, "why": "no braking on the runway"}
	if a.kind == "VISUAL": return {"ok": vis_sm >= 3.0 and ceiling_ft >= 1000.0, "why": "no landing beam, and the weather is too poor to land by eye"}
	if td < a.rvr_ft or ceiling_ft < a.ceiling_ft: return {"ok": false, "why": "%s needs %d ft of visibility, the runway has %d" % [a.kind, int(a.rvr_ft), int(td)] if td < a.rvr_ft else "clouds are too low for %s" % a.kind}
	return {"ok": true, "why": ""}

# ---- lights: 0..1 of the lamps that shine, brightness not counted
func light(circuit: String) -> float:
	if not has_power(): return 0.0
	return (0.5 * float(regs[circuit + "/A"] and not faults.has("reg_%s/A" % circuit)) + 0.5 * float(regs[circuit + "/B"] and not faults.has("reg_%s/B" % circuit))) * lamps[circuit]

# ---- instruments and the real air
func true_wind(at: Vector2) -> Vector2:                 ## air moving TOWARDS, kt, x east, y south
	var a := deg_to_rad(wind_dir + 180.0); var v := Vector2(sin(a), -cos(a)) * wind_kt
	v *= 1.0 + 0.14 * _noise.get_noise_3d(at.x * 0.02, at.y * 0.02, time * 0.6)
	if not burst.is_empty():
		var d: Vector2 = at - burst.pos; var q: float = d.length() / burst.r
		v += d.normalized() * burst.kt * q * exp(0.5 * (1.0 - q * q)) * _burst_power()
	return v
func _burst_power() -> float: return clampf(minf(burst.t / 60.0, (burst.life - burst.t) / 120.0), 0.0, 1.0)
static func end_pos(end: String) -> Vector2:
	return Vector2({"27R": 1600.0, "09L": -1400.0, "27L": 1700.0, "09R": -1700.0}[end], -800.0 if SIDE[end] == "09L/27R" else -400.0)
## Headwind a landing aircraft loses (-) or gains (+) between two miles out and the middle of the runway, kt.
func shear(end: String) -> float:
	var p := end_pos(end); var w := 1.0 if end.begins_with("27") else -1.0
	var head := func(at: Vector2) -> float: return true_wind(at).x * w
	var out: float = head.call(p + Vector2(w * 3000.0, 0)); var mid: float = head.call(p + Vector2(-w * 700.0, 0)); var thr: float = head.call(p)
	var a: float = mid - thr; var b: float = thr - out; var c: float = mid - out
	return [a, b, c].reduce(func(m, x): return x if absf(x) > absf(m) else m)
func shear_words(end: String) -> String:
	var s := shear(end)
	if absf(s) < 15.0: return ""
	return "%s, runway %s, %d knot %s" % ["Microburst alert" if s <= -30.0 else "Wind shear alert", end, int(snappedf(absf(s), 5.0)), "loss" if s < 0.0 else "gain"]
func true_rvr(pair: String, third: int) -> float:
	if rvr_ft >= 6000.0: return 6000.0
	return clampf(rvr_ft * (1.0 + 0.3 * _noise.get_noise_2d(time * 0.35 + third * 90.0, 40.0 if pair == PAIRS[0] else 300.0)), 150.0, 6000.0)

# ---- fire cover
func trucks_ready() -> int: return trucks.filter(func(t): return t.state == "station" and t.water > 8000.0 and t.foam > 700.0).size()
## Engines on the way to a runway, or waiting beside it, for somebody still in the air can be at any other plane as fast as from the station: they count.
var standing_by := 0
const AWAY := 900.0
func fire_category() -> int: return [0, 5, 7, 9][mini(3, trucks_ready() + standing_by)]
static func category_needed(length_m: float) -> int:
	for c in [[9.0, 1], [12.0, 2], [18.0, 3], [24.0, 4], [28.0, 5], [39.0, 6], [49.0, 7], [61.0, 8], [76.0, 9]]:
		if length_m < c[0]: return c[1]
	return 10
## One category below is allowed for a while. Two below is not.
func fire_cover_ok(length_m: float) -> bool: return fire_category() >= category_needed(length_m) - 1
## Seconds until enough engines are on call for a plane of this size. Nobody can say when those with a burning plane come home: a quarter of an hour, as the chief would guess.
func cover_in(length_m: float) -> float:
	if fire_cover_ok(length_m): return 0.0
	var need := category_needed(length_m) - 1; var n := (1 if need <= 5 else (2 if need <= 7 else 3)) - standing_by; if n <= 0: return 0.0
	var l := trucks.map(func(t): return 0.0 if t.state == "station" else (maxf(t.t, 0.0) if t.state == "refill" else AWAY)); l.sort(); return l[n - 1]

# ---- fuel, stands, ice on aircraft
func fuel_flow() -> float:                              ## 0..1 of normal speed
	if fuel_stop or not has_power() or tank_l < 5000.0: return 0.0
	var n := int(pumps.A and not faults.has("pump_A")) + int(pumps.B and not faults.has("pump_B"))
	return clampf(n * 6.0 / maxf(1.0, fuelling), 0.0, 1.0) if n > 0 else 0.0
func stand_ok(id: String) -> bool: return not stands.has(id) or (stands[id].closed == "" and not faults.has("bridge_" + id))
func bags_flow() -> float: return 1.0 - 0.3 * range(1, 4).filter(func(i): return faults.has("belt_%d" % i)).size()
func needs_deicing() -> bool: return temp_c <= 2.0 and (snow > 0.0 or rain > 0.0 or temp_c - dew_c < 1.5)
func holdover_s() -> float:                             ## how long the fluid protects a wing
	if rain > 0.0 and temp_c <= 0.0: return 900.0
	return 5400.0 if snow <= 0.0 else lerpf(3000.0, 1200.0, clampf(snow, 0.0, 1.0))

# ---- power
func has_power() -> bool: return not faults.has("feed_" + grid)

# ---- wildlife
## Chance that one takeoff or landing on this runway meets birds.
func strike_risk(pair: String) -> float:
	var z := -800.0 if pair == PAIRS[0] else -400.0; var r := 0.0
	for f in flocks:
		if not f.away: r += clampf(1.0 - absf(f.pos.y - z) / 170.0, 0.0, 1.0) * minf(0.35, 0.02 + f.n * 0.004)
	return minf(r, 0.6)

# ---- jobs
func job(id: int) -> Dictionary:
	for j in jobs: if j.id == id: return j
	return {}
func on_runway(pair: String) -> Array: return jobs.filter(func(j): return j.pair == pair and JOBS[j.kind][3] and j.state in ["working", "leaving"])
func asking(pair := "") -> Array: return jobs.filter(func(j): return j.state == "asks" and (pair == "" or j.pair == pair))
func team_busy(team: String) -> bool: return jobs.any(func(j): return j.team == team)

# ================================================================== orders
## Sends a team. target: a fault id for "repair" (pair may be ""). {ok, text, id}
func order_job(kind: String, pair := "", target := "") -> Dictionary:
	if not JOBS.has(kind): return {"ok": false, "text": "Nobody does that here.", "id": 0}
	var d: Array = JOBS[kind]; var team: String = d[1]
	for j in jobs:
		if j.kind == kind and j.pair == pair and j.target == target: return {"ok": false, "text": "%s is already on it." % j.name, "id": j.id}
	if kind == "repair" and not faults.has(target): return {"ok": false, "text": "Nothing is broken there.", "id": 0}
	var wait := jobs.filter(func(j): return j.team == team).size()
	var j := {"id": _next, "kind": kind, "pair": pair, "target": target, "state": "queued" if wait > 0 else "driving", "t": TEAMS[team][1], "done": 0.0, "team": team, "name": TEAMS[team][0], "x": 0.0}
	_next += 1; jobs.append(j)
	if kind == "repair": faults[target].fixing = true
	_note(team, "%s: %s%s" % [j.name, d[0].to_lower(), (", runway " + pair) if pair != "" else ""]); changed.emit("job")
	line.emit(team, "%s, %s." % ["Roger" if wait == 0 else "We will do that next", d[0].to_lower() + ((", runway " + pair) if pair != "" else "")], false)
	return {"ok": true, "text": "%s is %s." % [j.name, "on the way" if wait == 0 else "busy and will do it next"], "id": j.id}
## The controller lets a waiting team onto the runway.
func permit(id: int) -> bool:
	var j := job(id)
	if j.is_empty() or j.state != "asks": return false
	j.state = "working"; j.t = 0.0; line.emit(j.team, "%s entering runway %s." % [j.name, j.pair], false); changed.emit("job"); return true
func recall(id: int) -> bool:
	var j := job(id)
	if j.is_empty() or j.state == "leaving": return false
	if j.state == "working" and JOBS[j.kind][3]: j.state = "leaving"; j.t = JOBS[j.kind][4]; line.emit(j.team, "%s leaving the runway now." % j.name, false)
	else: _drop(j)
	changed.emit("job"); return true
func set_ils(end: String, on: bool) -> void:            ## only one end of a runway may transmit
	ils_auto = false; _ils(end, on)
func swap_transmitter(end: String) -> void:
	ils[end].tx = 3 - ils[end].tx; ils[end].check = 8.0; _note("electric", "ILS %s on transmitter %d" % [end, ils[end].tx]); changed.emit("ils")
func set_low_vis(on: bool) -> void:
	if low_vis == on: return
	low_vis = on; _note("ops", "Low visibility procedures %s" % ("in force" if on else "cancelled")); changed.emit("procedures")
func set_regulator(id: String, on: bool) -> void:
	if regs.has(id): regs[id] = on; changed.emit("lights")
func set_grid(which: String) -> void:
	if which == grid or not which in ["north", "south"]: return
	grid = which; _note("electric", "Airport supply from the %s line" % which); changed.emit("power")
func set_fuel_stop(on: bool) -> void:
	fuel_stop = on; _note("fuel", "Fuel emergency stop %s" % ("pressed" if on else "released")); line.emit("fuel", "All fuelling has stopped." if on else "Pumps are running again.", on); changed.emit("fuel")
func close_stand(id: String, why: String) -> void:
	if stands.has(id): stands[id].closed = why; changed.emit("stands")
func call_fire(n := 3) -> int:                          ## crash alarm or a precaution. Returns the engines that left
	var gone := 0
	for t in trucks:
		if gone < n and t.state == "station": t.state = "out"; t.t = 0.0; gone += 1
	_note("fire", "%d fire engine%s out" % [gone, "" if gone == 1 else "s"]); changed.emit("fire"); return gone
func fire_return(used_l := 0.0) -> void:
	for t in trucks:
		if t.state == "out":
			t.water = maxf(0.0, t.water - used_l); t.foam = maxf(0.0, t.foam - used_l * 0.06)
			t.state = "refill"; t.t = 60.0 + (12000.0 - t.water) / 45.0
	changed.emit("fire")
func deice(ac_id: int) -> void:
	if not ac_id in deicing.queue and not deicing.busy.has(ac_id): deicing.queue.append(ac_id); changed.emit("stands")
func forget_aircraft(ac_id: int) -> void:
	deicing.queue.erase(ac_id); deicing.busy.erase(ac_id); treated.erase(ac_id)
func acknowledge() -> void:
	for a in alarms.values(): a.ack = true
	changed.emit("alarm")
## A crew that has just landed says how it was. Better than an old report.
func pilot_report(end: String, callsign: String) -> String:
	var p: String = SIDE[end]; var c := worst(p); reported[p] = {"codes": [code(p, 0), code(p, 1), code(p, 2)], "t": time, "by": callsign, "text": surface_text(p, 1)}
	changed.emit("surface"); return BRAKING[c]
## Every landing leaves a little rubber where the wheels touch.
func landed(end: String, length_m: float) -> void:
	var s: Dictionary = surface[SIDE[end]][order(end)[0]]; s.rubber = minf(1.0, s.rubber + 0.0012 * length_m / 40.0)

# ================================================================== trouble (chosen elsewhere: field/trouble.gd)
func break_part(id: String) -> bool:                    ## "loc_27R_1", "reg_taxi/A", "wind_27L", "rvr_09L/27R_2", "pump_A", "feed_north", "truck_1", "belt_2", "bridge_12", "drain_09R/27L_1", "bar_A1", "radar", "smr"
	var k := id.get_slice("_", 0)
	if faults.has(id) or not FAULTS.has(k): return false
	faults[id] = {"t": time, "fixing": false}
	if k == "truck": trucks[int(id.get_slice("_", 1)) - 1].state = "fault"
	if k == "drain": surface[id.get_slice("_", 1)][int(id.get_slice("_", 2))].drain = 0.08
	if k == "feed" and id == "feed_" + grid and grid_auto: _said.swap = time + 3.0
	_note("electric", fault_text(id)); changed.emit(_area(k)); return true
func fix_part(id: String) -> void:
	if not faults.has(id): return
	var k := id.get_slice("_", 0); faults.erase(id)
	if k == "truck": var t: Dictionary = trucks[int(id.get_slice("_", 1)) - 1]; t.state = "station" if t.water > 11000.0 else "refill"; t.t = 60.0 + (12000.0 - t.water) / 45.0
	if k == "drain": surface[id.get_slice("_", 1)][int(id.get_slice("_", 2))].drain = 1.0
	_note("electric", "Repaired: " + (FAULTS[k][0] % _part(id) if "%s" in FAULTS[k][0] else FAULTS[k][0]).to_lower()); changed.emit(_area(k))
func fault_text(id: String) -> String:
	var t: String = FAULTS[id.get_slice("_", 0)][0]; return t % _part(id) if "%s" in t else t
func fault_help(id: String) -> String:
	if id.begins_with("feed_") and id != "feed_" + grid: return "The airport runs on the other line. Send the electrician"
	if id.get_slice("_", 0) in ["loc", "gp"] and ils[id.get_slice("_", 1)].tx != int(id.get_slice("_", 2)): return "The other transmitter is in use. Send the electrician"
	var t: String = FAULTS[id.get_slice("_", 0)][1]; return t % _part(id) if "%s" in t else t
func drop_debris(pair: String, x := -1.0, text := "a piece of tire") -> void:
	debris[pair] = {"x": rng.randf_range(0.2, 0.8) if x < 0.0 else x, "text": text, "known": false}; changed.emit("surface")
func start_burst(at: Vector2, kt := 28.0, r := 1100.0) -> void: burst = {"pos": at, "r": r, "kt": kt, "t": 0.0, "life": 420.0}
func start_drone(at: Vector2) -> void:
	drone = {"pos": at, "t": 0.0}; line.emit("ops", "Somebody reports a drone near the field.", true); changed.emit("drone")
func _part(id: String) -> String:
	var a := id.split("_"); var k := a[0]
	if k in ["loc", "gp"]: return a[1]
	if k == "reg": return light_name(id.trim_prefix("reg_").get_slice("/", 0) if not id.contains("27") or id.contains("als") else id.trim_prefix("reg_").left(7)) + (", half A" if id.ends_with("A") else ", half B")
	if k == "rvr": return "%s, %s" % [a[1], ["west", "middle", "east"][int(a[2])]]
	return a[1] if a.size() > 1 else ""
static func light_name(c: String) -> String:
	if c == "taxi": return "taxiway lights"
	if c == "stopbars": return "stop bars"
	return "approach lights " + c.trim_prefix("als_") if c.begins_with("als_") else "runway %s lights" % c
static func _area(k: String) -> String:
	return {"loc": "ils", "gp": "ils", "reg": "lights", "bar": "lights", "wind": "sensors", "rvr": "sensors", "radar": "sensors", "smr": "sensors", "pump": "fuel", "feed": "power", "truck": "fire", "belt": "stands", "bridge": "stands", "drain": "surface"}[k]

# ================================================================== time
func step(dt: float) -> void:
	time += dt; hour = fposmod(hour + dt / 3600.0, 24.0)
	_surfaces(dt); _instruments(dt); _teams(dt); _fire(dt); _ramp(dt); _birds(dt)
	if ils_auto: _follow_runways(false)
	for e in ENDS: ils[e].check = maxf(0.0, ils[e].check - dt)
	if not burst.is_empty():
		burst.t += dt
		if burst.t > burst.life: burst = {}; changed.emit("wind")
	if not drone.is_empty():
		drone.t += dt; drone.pos += Vector2(cos(time * 0.05), sin(time * 0.07)) * 6.0 * dt
		if drone.t > 480.0: drone = {}; line.emit("ops", "The drone has gone. The police have its owner.", false); changed.emit("drone")
	if _said.has("swap") and time > _said.swap: _said.erase("swap"); set_grid("south" if grid == "north" else "north")
	_alarms()

func _surfaces(dt: float) -> void:
	for p in PAIRS:
		for i in 3:
			var s: Dictionary = surface[p][i]; var was := code(p, i)
			s.temp = move_toward(s.temp, temp_c, dt * 0.004 * maxf(0.4, absf(temp_c - s.temp)))
			var melt: float = clampf(s.temp / 4.0, 0.0, 1.0) + s.chem * clampf((s.temp + 14.0) / 14.0, 0.0, 1.0)
			s.water += rain * 0.0090 * dt; s.snow += snow * 0.0070 * dt                          # 32 mm rain, 25 mm snow an hour at most
			var m: float = minf(s.snow, melt * 0.010 * dt); s.snow -= m; s.slush += m * 0.6
			m = minf(s.slush, melt * 0.012 * dt); s.slush -= m; s.water += m * 0.7
			m = minf(s.ice, melt * 0.004 * dt); s.ice -= m; s.water += m
			s.water -= s.water * s.drain * dt / 110.0                                              # grooves lead it to the drains
			if rain <= 0.0: s.water = maxf(0.0, s.water - (0.0004 + 0.00005 * maxf(0.0, s.temp) + 0.00003 * wind_kt) * dt)   # sun and wind dry the rest
			if s.temp < -0.3 and s.chem < 0.25: m = minf(s.water, 0.0035 * dt); s.water -= m; s.ice += m
			s.chem = maxf(0.0, s.chem - (0.00012 + 0.0006 * rain + 0.0004 * snow) * dt)
			if code(p, i) != was: changed.emit("surface")
	for id in treated.keys():
		treated[id] -= dt
		if treated[id] <= 0.0: treated.erase(id); changed.emit("stands")

func _instruments(dt: float) -> void:
	for e in ENDS:
		if faults.has("wind_" + e): continue
		var v := true_wind(end_pos(e)); var g := maxf(gust_kt, v.length() * 1.1); var w: Dictionary = wind[e]; var k := clampf(dt / 12.0, 0.0, 1.0)      # a slow average, as real displays show
		var old := deg_to_rad(w.dir + 180.0); var mix: Vector2 = (Vector2(sin(old), -cos(old)) * w.kt).lerp(v, k)
		w.kt = mix.length(); w.dir = fposmod(rad_to_deg(atan2(mix.x, -mix.y)) + 180.0, 360.0) if w.kt > 0.3 else w.dir; w.gust = g if g > w.kt + 5.0 else 0.0
	for p in PAIRS:
		for i in 3: rvr[p][i] = minf(true_rvr(p, i), 1400.0) if faults.has("rvr_%s_%d" % [p, i]) else true_rvr(p, i)
	for c in lamps: lamps[c] = maxf(0.6, lamps[c] - 0.0000011 * dt)

func _teams(dt: float) -> void:
	for j in jobs.duplicate():
		var d: Array = JOBS[j.kind]
		match j.state:
			"queued":
				if jobs.filter(func(o): return o.team == j.team)[0] == j: j.state = "driving"; changed.emit("job")
			"driving":
				j.t -= dt
				if j.t <= 0.0:
					j.state = "asks" if d[3] and j.pair != "" else "working"; j.t = 0.0; changed.emit("job")
					if j.state == "asks": line.emit(j.team, "Tower, %s, holding short of runway %s, request to enter for %s." % [j.name, j.pair, d[0].to_lower()], false)
			"working":
				var need: float = FAULTS[j.target.get_slice("_", 0)][2] if j.kind == "repair" and faults.has(j.target) else d[2]
				var a: float = j.done; j.done = minf(1.0, a + dt / need); j.x = j.done; _work(j, a, j.done)
				if j.done >= 1.0:
					_finish(j)
					if d[3]: j.state = "leaving"; j.t = 18.0
					else: _drop(j)
					changed.emit("job")
			"leaving":
				j.t -= dt
				if j.t <= 0.0: line.emit(j.team, "%s is clear of runway %s." % [j.name, j.pair], false); _drop(j); changed.emit("job")
func _drop(j: Dictionary) -> void:
	jobs.erase(j)
	if j.kind == "repair" and faults.has(j.target): faults[j.target].fixing = false

## Work moves along the runway from west to east, so a team that is called off early leaves the rest undone.
func _work(j: Dictionary, a: float, b: float) -> void:
	if j.pair == "": return
	var s: Dictionary = surface[j.pair][third_of(b - 0.0001)]; var f := clampf((b - a) * 3.0, 0.0, 1.0) * 4.0
	match j.kind:
		"sweep":
			for k in ["snow", "slush", "water"]: s[k] = maxf(0.0, s[k] - s[k] * f)
		"plough":
			for k in ["snow", "slush", "water"]: s[k] = maxf(0.0, s[k] - s[k] * f * 1.6)
			s.ice = maxf(0.0, s.ice - s.ice * f * 0.3)
		"deice": s.chem = minf(1.0, s.chem + f); s.ice = maxf(0.0, s.ice - s.ice * f * 0.8)
		"rubber": s.rubber = maxf(0.03, s.rubber - s.rubber * f)
	if j.kind in ["inspect", "sweep", "debris", "birds"] and debris.has(j.pair) and debris[j.pair].x >= a and debris[j.pair].x <= b:
		line.emit(j.team, "%s has found %s on runway %s and picked it up." % [j.name, debris[j.pair].text, j.pair], false); debris.erase(j.pair); changed.emit("surface")

func _finish(j: Dictionary) -> void:
	match j.kind:
		"inspect", "sweep", "plough", "deice":
			reported[j.pair] = {"codes": [code(j.pair, 0), code(j.pair, 1), code(j.pair, 2)], "t": time, "by": j.name, "text": surface_text(j.pair, 1)}
			var c: Array = reported[j.pair].codes; line.emit(j.team, "%s: runway %s, codes %d, %d, %d from the west, %s, braking %s." % [j.name, j.pair, c[0], c[1], c[2], reported[j.pair].text, BRAKING[c.min()]], false)
			if j.kind == "inspect":
				for k in [j.pair]:
					if lamps[k] < 0.95: line.emit(j.team, "%d of 100 lamps are dark on runway %s." % [roundi((1.0 - lamps[k]) * 100.0), k], false)
			changed.emit("surface")
		"birds":
			for f in flocks:
				if absf(f.pos.y - (-800.0 if j.pair == PAIRS[0] else -400.0)) < 320.0: f.away = true
			bird_level = maxf(0.05, bird_level - 0.35); line.emit(j.team, "The birds near runway %s are gone for now." % j.pair, false); changed.emit("birds")
		"lamps":
			for c in circuits():
				if c in [j.pair, "taxi", "stopbars"] or j.pair.contains(c.trim_prefix("als_")): lamps[c] = 1.0
			changed.emit("lights")
		"drain", "repair":
			if j.target != "": line.emit(j.team, "%s: that is repaired." % j.name, false); fix_part(j.target)

func _fire(dt: float) -> void:
	for t in trucks:
		if t.state != "refill": continue
		t.t -= dt
		if t.t <= 0.0: t.state = "station"; t.water = 12000.0; t.foam = 1500.0; line.emit("fire", "Another engine is full and ready. Fire cover is category %d." % fire_category(), false); changed.emit("fire")

func _ramp(dt: float) -> void:
	if deicing.fluid_l < 3000.0 and not _said.has("fluid"): _said.fluid = time + 600.0; line.emit("terminal", "The de-icing fluid runs low. A tanker is on its way, ten minutes.", false)
	if _said.has("fluid") and time > _said.fluid: _said.erase("fluid"); deicing.fluid_l = 18000.0; line.emit("terminal", "The tanker was here. The de-icing trucks are full.", false); changed.emit("stands")
	tank_l = maxf(0.0, tank_l - fuelling * 14.0 * fuel_flow() * dt)
	while deicing.busy.size() < 2 and not deicing.queue.is_empty() and deicing.fluid_l > 300.0: deicing.busy[deicing.queue.pop_front()] = 230.0; changed.emit("stands")
	for id in deicing.busy.keys():
		deicing.busy[id] -= dt; deicing.fluid_l = maxf(0.0, deicing.fluid_l - 1.7 * dt)
		if deicing.busy[id] <= 0.0: deicing.busy.erase(id); treated[id] = holdover_s(); changed.emit("stands")

func _birds(dt: float) -> void:
	var d := minf(absf(hour - 6.7), absf(hour - 18.5)); var goal := clampf(1.0 - d / 2.2, 0.0, 1.0) * 0.8 + 0.12
	if hour > 21.0 or hour < 5.0: goal = 0.04
	if rain > 0.6 or thunder: goal *= 0.4
	bird_level = move_toward(bird_level, goal, dt / 1500.0)
	for f in flocks.duplicate():
		f.t += dt; var v := Vector2(cos(f.t * 0.02 + f.id), sin(f.t * 0.031 + f.id * 2.0)) * 3.0
		f.pos += (v if not f.away else Vector2(4.0, -14.0)) * dt
		if f.away and f.pos.y < -2200.0 or f.t > 1500.0: flocks.erase(f); changed.emit("birds")
	if flocks.size() < int(bird_level * 5.0) and rng.randf() < dt / 70.0:
		var pair: String = PAIRS[rng.randi() % 2]; var gull := rng.randf() < 0.6
		flocks.append({"id": _next, "pos": Vector2(rng.randf_range(-1500.0, 1600.0), (-800.0 if pair == PAIRS[0] else -400.0) + rng.randf_range(-240.0, 240.0)), "n": rng.randi_range(8, 60) if gull else rng.randi_range(3, 14), "kind": "gulls" if gull else "geese", "away": false, "t": 0.0}); _next += 1; changed.emit("birds")

func _ils(end: String, on: bool) -> void:
	if ils[end].on == on: return
	ils[end].on = on
	if on: ils[end].check = 20.0; ils[OTHER[end]].on = false
	_note("electric", "ILS %s switched %s" % [end, "on" if on else "off"]); changed.emit("ils")
func _follow_runways(now: bool) -> void:
	for e in active.arr:
		if ils.has(e) and not ils[e].on: _ils(e, true); if now: ils[e].check = 0.0

func _alarm(id: String, on: bool, text: String, level := "caution", what := {}) -> void:
	if on == alarms.has(id):
		if on: alarms[id].text = text
		return
	if on: alarms[id] = {"text": text, "level": level, "t": time, "ack": false, "do": what}
	else: alarms.erase(id)
	changed.emit("alarm")
func _alarms() -> void:
	for id in faults: _alarm("fault_" + id, true, fault_text(id), "warning" if id.get_slice("_", 0) in ["feed", "loc", "gp", "radar"] else "caution", {"job": "repair", "target": id})
	for a in alarms.keys():
		if a.begins_with("fault_") and not faults.has(a.trim_prefix("fault_")): _alarm(a, false, "")
	for p in PAIRS:
		var w := worst(p); _alarm("grip_" + p, w <= 2, "Runway %s: braking %s" % [p, BRAKING[w]], "warning" if w <= 1 else "caution", {"job": "deice" if w <= 1 else "sweep", "pair": p})
		_alarm("old_" + p, report_wrong(p) and w < 6, "Runway %s has changed since the last report" % p, "info", {"job": "inspect", "pair": p})
		_alarm("birds_" + p, strike_risk(p) > 0.12, "Birds near runway %s" % p, "caution", {"job": "birds", "pair": p})
		_alarm("debris_" + p, debris.has(p) and debris[p].known, "Debris on runway %s" % p, "warning", {"job": "debris", "pair": p})
	var sh := ""
	for e in active.arr + active.dep:
		if SIDE.has(e) and shear_words(e) != "": sh = shear_words(e); break
	_alarm("shear", sh != "", sh, "warning")
	_alarm("fire_cover", fire_category() < 9, "Fire cover is down to category %d" % fire_category(), "caution")
	_alarm("low_vis", minf(true_rvr(PAIRS[0], 1), true_rvr(PAIRS[1], 1)) < 1800.0 and not low_vis, "Visibility is low: low visibility procedures are not in force", "caution", {"do": "low_vis"})
	_alarm("drone", not drone.is_empty(), "Drone near the airport", "warning")
	_alarm("fuel", fuel_stop, "Fuelling is stopped at every stand", "caution", {"do": "fuel_stop"})

func _note(who: String, text: String) -> void:
	journal.append({"t": time, "hour": hour, "who": who, "text": text})
	if journal.size() > 200: journal.pop_front()

# ================================================================== one line for everything, for status boards
## [{id, name, state "good|watch|bad", text}]
func overview() -> Array:
	var out := []; var add := func(id: String, n: String, st: String, t: String): out.append({"id": id, "name": n, "state": st, "text": t})
	for p in PAIRS:
		var w := worst(p); add.call("rwy_" + p, "Runway " + p, "good" if w >= 5 else "watch" if w >= 3 else "bad", "%s, braking %s" % [surface_text(p, 1).capitalize(), BRAKING[w]] if w < 6 else "Dry")
	for e in active.arr:
		var a := approach(e); add.call("ils_" + e, "Landing aids " + e, "good" if a.kind.begins_with("CAT") else "watch" if a.kind == "LOC" else "bad", {"CAT III": "Ready for fog", "CAT I": "Normal approaches", "LOC": "No glide path", "VISUAL": "No landing beam"}[a.kind])
	var li: float = circuits().map(func(c): return light(c)).min(); add.call("lights", "Airfield lights", "good" if li > 0.93 else "watch" if li > 0.4 else "bad", "%d of 100 lamps work on the weakest circuit" % roundi(li * 100.0))
	var c := fire_category(); add.call("fire", "Fire cover", "good" if c >= 9 else "watch" if c >= 7 else "bad", "Category %d, %d of 3 engines ready" % [c, trucks_ready()])
	add.call("power", "Electricity", "good" if has_power() and not faults.has("feed_north") and not faults.has("feed_south") else "watch" if has_power() else "bad", "%s line in use" % grid.capitalize() if has_power() else "%s line is down" % grid.capitalize())
	var fl := fuel_flow(); add.call("fuel", "Fuel", "good" if fl > 0.9 else "watch" if fl > 0.0 else "bad", "Stopped" if fl <= 0.0 else "%d %% speed, %d thousand liters" % [roundi(fl * 100.0), roundi(tank_l / 1000.0)])
	var b: float = maxf(strike_risk(PAIRS[0]), strike_risk(PAIRS[1])); add.call("birds", "Birds", "good" if b < 0.05 else "watch" if b < 0.2 else "bad", "Quiet" if b < 0.05 else "%d flocks near the runways" % flocks.filter(func(f): return not f.away).size())
	var broken := faults.keys().filter(func(id): return id.get_slice("_", 0) in ["wind", "rvr", "radar", "smr"]).size(); add.call("sensors", "Instruments", "good" if broken == 0 else "watch" if broken < 3 and not faults.has("radar") else "bad", "All working" if broken == 0 else "%d out of order" % broken)
	return out

# ================================================================== the endless airport remembers (core/freeplay.gd). Weather, birds and aircraft are new when you come back
const FORGET := ["hour", "temp_c", "dew_c", "rain", "snow", "thunder", "wind_dir", "wind_kt", "gust_kt", "rvr_ft", "ceiling_ft", "vis_sm", "active", "fuelling", "beam_blocked", "burst", "treated", "flocks", "bird_level", "drone", "alarms", "wind", "rvr"]
func save() -> Dictionary: return Keep.of(self, FORGET)
func load(d: Dictionary) -> void:
	Keep.into(self, d, FORGET); Keep.only(lamps, circuits()); deicing.queue = []; deicing.busy = {}
	for id in faults.keys(): if not FAULTS.has(id.get_slice("_", 0)): faults.erase(id)
	jobs = jobs.filter(func(j): return JOBS.has(j.kind) and TEAMS.has(j.team)); _next = 1; for j in jobs: _next = maxi(_next, int(j.id) + 1)
	for id in faults: faults[id].fixing = jobs.any(func(j): return j.kind == "repair" and j.target == id)      # nobody waits for a team that has no order
	for t in trucks: if t.state == "out": t.state = "refill"; t.t = 60.0 + (12000.0 - t.water) / 45.0          # the plane they went out for is not kept, so nobody would call them home
	changed.emit("surface"); changed.emit("job")
