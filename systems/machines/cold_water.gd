class_name ColdWater
extends MachinePart
## Chilled water for the computer rooms: two chillers and two pumps in the plant hall push it up to the cooling unit on level 11 and to the server
## hall. What arrives there is Building.chilled. Water that is lost, dirty, full of air or warm all ends the same way: hot computers.

const BAR := 2.0                         ## where the pressure should be
const FULL := 2.2                        ## the filling valve has a float: it shuts here

var pumps := Pair.new()
var chillers := Pair.new()
var bar := BAR
var leak := ""                           ## "" | "A" | "B": this branch drips
var branch := {"A": true, "B": true}     ## the two pipes up the tower
var filling := false
var air := 0.0                           ## 0..1 bubbles in the pump
var bleeding := false
var clog := 0.0                          ## 0..1 dirt in the filter
var bypass := false                      ## water goes round the filter
var fresh := false                       ## outside air is blown into the computer rooms instead
var supply := 7.0                        ## C of the water that goes up
var back_c := 12.0
var flow := 1.0                          ## 0..1
var puddle := 0.0                        ## 0..1 what one sees on the floor of the plant hall
var _bleed_end := 0.0
var _plumber := 0.0                    ## s until the closed pipe is mended

func power() -> bool: return b.live("cooling")
func goal_flow() -> float:
	if not power() or not pumps.works() or bar < 0.7: return 0.0
	var pipes := 0.5 * (float(branch.A) + float(branch.B)); if pipes == 0.0: return 0.0
	return (0.75 + 0.25 * pipes if pipes < 1.0 else 1.0) * (1.0 - 0.8 * air) * (0.92 if bypass else 1.0 - 0.85 * clog)
func chilling() -> bool: return power() and chillers.works() and flow > 0.12

func step(dt: float) -> void:
	for q in [["Water pump", pumps], ["Chiller", chillers]]:
		if power(): q[1].step(dt)
		if q[1].moved: by_itself(); say("%s %d has taken over by itself." % [q[0], q[1].now], "info"); w.noise("motor_start", "water"); w.changed.emit("water")
	flow = move_toward(flow, goal_flow(), dt * 0.25)
	supply += ((7.0 if chilling() else 24.0) - supply) * minf(1.0, dt / (70.0 if chilling() else 170.0))
	back_c = supply + 5.0 * clampf(0.4 + b.rack_temp / 40.0, 0.5, 1.6)
	if leak != "" and branch[leak]: bar = maxf(0.0, bar - dt * 0.011); puddle = minf(1.0, puddle + dt / 150.0)
	else: puddle = maxf(0.0, puddle - dt / 240.0)
	if filling:
		bar = minf(FULL, bar + dt * (0.011 if leak != "" and branch[leak] else 0.055))      # through an open pipe it only keeps up
		if bar >= FULL: filling = false; w.noise("valve", "water"); w.changed.emit("water")
	elif leak == "" and bar < BAR: bar = minf(BAR, bar + dt * 0.002)
	if bleeding:
		if air > 0.0:
			air = maxf(0.0, air - dt / 12.0)
			if air == 0.0: say("No more bubbles. The pump sounds round again.", "good")
		elif w.time > _bleed_end: bleeding = false; w.changed.emit("water")
	if leak != "" and not branch[leak]:
		_plumber -= dt
		if _plumber <= 0.0: branch[leak] = true; say("The plumber has mended pipe %s and opened it again." % leak, "good"); leak = ""; w.changed.emit("water")
	var cold := clampf(inverse_lerp(19.0, 10.0, supply), 0.0, 1.0) * clampf(flow * 1.5, 0.0, 1.0)
	b.chilled = maxf(cold, fresh_help() if fresh else 0.0)

## What the air outside can do: a lot in winter, little in summer.
func fresh_help() -> float: return clampf(inverse_lerp(36.0, 14.0, b.outside_temp), 0.2, 0.88) if b.live("cooling") else 0.0

# ------------------------------------------------------------------ switches
func set_fresh(on: bool) -> void:
	fresh = on; w.noise("fan_up" if on else "fan_down", "cooling"); w.changed.emit("water")
	if on: say("Outside air blows through the computer rooms: %d degrees." % roundi(b.outside_temp), "info")
func set_branch(n: String, open: bool) -> void:
	branch[n] = open; w.noise("valve", "water"); w.changed.emit("water")
	if n == leak and not open: _plumber = 300.0; say("The dripping stops. Now open the filling valve until the needle is in the green.", "good")
func set_filling(on: bool) -> void:
	filling = on; w.noise("valve", "water"); w.changed.emit("water")
	if on and leak != "" and branch[leak]: say("The water runs out as fast as you fill it. Close pipe %s first: that is where it drips." % leak, "warn")
func set_bleeding(on: bool) -> void: bleeding = on; _bleed_end = w.time + 20.0; w.noise("hiss" if on else "valve", "water"); w.changed.emit("water")
func set_bypass(on: bool) -> void: bypass = on; w.noise("valve", "water"); w.changed.emit("water")
func clean_filter() -> void:
	if not bypass and flow > 0.4 and clog < 0.2: say("The filter is clean.", "info"); return
	clog = 0.0; w.noise("hiss", "water"); say("The filter is washed out.%s" % (" You can close the way round it." if bypass else ""), "good"); w.changed.emit("water")
func set_pick(which: String, v: String) -> void: (pumps if which == "pump" else chillers).set_pick(v); w.noise("relay", "water"); w.changed.emit("water")
func reset(which: String, n: int) -> void:
	var p: Pair = pumps if which == "pump" else chillers; p.well[n] = true; w.noise("motor_start", "water"); w.changed.emit("water")

func bar_words() -> String: return "%.1f bar of water, it should be %.0f" % [bar, BAR]
func supply_words() -> String: return "Water up to the computers: %.0f degrees, it should be 7" % supply
func flow_words() -> String: return "The water flows at %d %%" % roundi(flow * 100.0)
func unit_lamp(which: String, n: int) -> String:
	var p: Pair = pumps if which == "pump" else chillers
	return "off" if not power() else ("red blink" if not p.well[n] else ("green" if p.now == n else "white"))
func unit_words(which: String, n: int) -> String:
	var p: Pair = pumps if which == "pump" else chillers; var nm := "%s %d" % ["Water pump" if which == "pump" else "Chiller", n]
	return "%s: no electricity" % nm if not power() else ("%s has stopped. Press its Reset" % nm if not p.well[n] else ("%s is working" % nm if p.now == n else "%s is ready and waits" % nm))

func well() -> void:
	for p in [pumps, chillers]: p.well = {1: true, 2: true}
	bar = BAR; leak = ""; branch = {"A": true, "B": true}; air = 0.0; clog = 0.0; bleeding = false; filling = false

# ------------------------------------------------------------------ words
func status() -> Array:
	var o := []; var cost := "The computers get hot: %d degrees in the racks now." % roundi(b.rack_temp)
	if not power(): return [line("chillers", "Chillers", "B", "Plant hall", "off", "No electricity: the breaker \"Equipment cooling\" is off."), line("water", "Cooling water", "B", "Plant hall", "off", "The pumps stand still.")]
	var c := chillers
	if not c.works(): o.append(line("chillers", "Chillers", "B", "Plant hall", "fault", "Chiller %d has stopped, the water gets warm: %d degrees." % [c.now, roundi(supply)], cost, "Turn \"Chiller\" to %d on the remote board, then press Reset on number %d in the plant hall." % [c.other(), c.now]))
	elif not c.spare(): o.append(line("chillers", "Chillers", "B", "Plant hall", "warn", "Chiller %d works alone, number %d has stopped." % [c.now, c.other()], "No reserve.", "Press Reset on number %d, plant hall." % c.other(), false))
	else: o.append(line("chillers", "Chillers", "B", "Plant hall", "ok", "Chiller %d sends water of %d degrees up the tower." % [c.now, roundi(supply)]))
	if leak != "" and branch[leak]: o.append(line("water", "Cooling water", "B", "Plant hall", "fault", "Water runs out of a pipe in the plant hall: %.1f bar left." % bar, cost + " Below 0.7 bar the cooling stops.", "Switch \"Outside air\" on at the remote board. In the plant hall close pipe %s, then fill up to 2 bar." % leak))
	elif bar < 1.5: o.append(line("water", "Cooling water", "B", "Plant hall", "fault" if bar < 0.7 else "warn", "Too little water in the pipes: %.1f bar." % bar, cost, "Open the filling valve in the plant hall until the needle is in the green."))
	elif not pumps.works(): o.append(line("water", "Cooling water", "B", "Plant hall", "fault", "Water pump %d has stopped." % pumps.now, cost, "Turn \"Water pump\" to %d on the remote board, then press Reset on number %d in the plant hall." % [pumps.other(), pumps.now]))
	elif air > 0.3: o.append(line("water", "Cooling water", "B", "Plant hall", "warn", "Air in the pipes: the pump gurgles.", cost, "Switch \"Outside air\" on at the remote board. Then open the air valve in the plant hall until the bubbles stop."))
	elif clog > 0.45 and not bypass: o.append(line("water", "Cooling water", "B", "Plant hall", "warn", "The water filter is dirty: only %d %% gets through." % roundi(flow * 100.0), cost, "Open the way round the filter, then press Wash, plant hall."))
	elif not (branch.A or branch.B): o.append(line("water", "Cooling water", "B", "Plant hall", "fault", "Both pipes up the tower are closed.", cost, "Open one of them, plant hall."))
	elif not pumps.spare(): o.append(line("water", "Cooling water", "B", "Plant hall", "warn", "Pump %d works alone, number %d has stopped." % [pumps.now, pumps.other()], "No reserve.", "Press Reset on number %d, plant hall." % pumps.other(), false))
	elif leak != "": o.append(line("water", "Cooling water", "B", "Plant hall", "warn", "Pipe %s is closed, the plumber is mending it." % leak, "Pipe %s carries everything." % ("B" if leak == "A" else "A"), "Nothing to do.", false))
	else: o.append(line("water", "Cooling water", "B", "Plant hall", "ok", "%.1f bar, pump %d runs, the filter is %s." % [bar, pumps.now, "clean" if clog < 0.2 else "a little dirty"]))
	return o

# ------------------------------------------------------------------ troubles
func can(kind: String) -> bool:
	if not power() or b.faults.has("cooling"): return false
	match kind:
		"pump_stops": return pumps.spare() and leak == ""
		"chiller_trips": return chillers.spare()
		"water_leak": return leak == "" and bar > 1.8
		"water_air": return air == 0.0
		"water_filter": return clog < 0.3 and not bypass
	return true
func likely(kind: String) -> float: return 1.0 + 3.0 * smoothstep(24.0, 34.0, b.outside_temp) if kind == "chiller_trips" else 1.0
func hint(x: Dictionary) -> void: if x.kind == "pump_stops": x.was = pumps.now
func begin(x: Dictionary) -> void:
	match x.kind:
		"pump_stops": x.n = pumps.now; pumps.well[x.n] = false; w.noise("motor_stop", "water")
		"chiller_trips": x.n = chillers.now; chillers.well[x.n] = false; w.noise("breaker_trip", "water")
		"water_leak": leak = "A" if w.rng.randf() < 0.5 else "B"; branch[leak] = true; x.branch = leak; w.noise("drip", "water")
		"water_air": air = 1.0
		"water_filter": clog = 0.95
	w.changed.emit("water")
func saved(x: Dictionary) -> bool: return x.kind == "pump_stops" and pumps.now != x.was
func ok(x: Dictionary) -> bool:
	match x.kind:
		"pump_stops": return pumps.works()
		"chiller_trips": return chillers.works()
		"water_leak", "water_air": return fresh or over(x)
		"water_filter": return fresh or bypass or over(x)
	return true
func over(x: Dictionary) -> bool:
	match x.kind:
		"pump_stops": return pumps.well[x.n]
		"chiller_trips": return chillers.well[x.n]
		"water_leak": return (leak != x.branch or not branch[x.branch]) and bar >= 1.7
		"water_air": return air <= 0.0
		"water_filter": return clog < 0.2
	return true
func repair(x: Dictionary) -> void:
	match x.kind:
		"pump_stops": pumps.well[x.n] = true
		"chiller_trips": chillers.well[x.n] = true
		"water_leak": leak = ""; branch = {"A": true, "B": true}; bar = BAR
		"water_air": air = 0.0; bleeding = false
		"water_filter": clog = 0.0; bypass = false
	if x.kind.begins_with("water_") and fresh: fresh = false
	w.changed.emit("water")
func quick(kind: String) -> bool:
	match kind:
		"pump_stops": pumps.set_pick(str(pumps.other()))
		"chiller_trips": chillers.set_pick(str(chillers.other()))
		_: set_fresh(true)
	w.changed.emit("water"); return true
