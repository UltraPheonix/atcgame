class_name FireSite
extends MachinePart
## Fire protection: smoke detectors in seven zones, dampers in the air ducts, a gas that puts out a fire in the server hall without wetting it, and the
## pump that keeps pressure in the hoses. Left alone the gas goes by itself after a minute: the fire is out, but the hall is out as well for a while.

const ZONES := {"hall": ["Server hall", "10"], "telecom": ["Telecom room", "10"], "battery": ["Battery room", "10"], "equipment": ["Equipment room", "11"], "cab": ["Cab", "12"], "plant": ["Plant hall", "B"], "workshop": ["Workshop", "B"]}
const COUNT_S := 60.0
const HOLD_S := 90.0
const DARK_S := 100.0                    ## s the racks in the hall stay off after the gas
const BAR := 7.0

var smoke := {}                          ## zone -> 0..1
var burning := false                     ## something smoulders in rack C
var gas := "ready"                       ## ready | count | out | empty
var count := 0.0
var held := 0.0
var dampers := "AUTO"                    ## SHUT | AUTO | OPEN
var alarm := ""                          ## the zone that rang, until somebody resets it
var silent := false
var bar := BAR
var pump_ok := true                      ## the small one that keeps the pressure
var pump_run := 0.0                      ## s the big one still runs
var dark := 0.0
var quit_t := 0.0
var _smouldered := 0.0

func _init(works: TowerWorks) -> void: super(works); for z in ZONES: smoke[z] = 0.0
func dampers_shut() -> bool: return dampers == "SHUT" or (dampers == "AUTO" and (gas == "count" or gas == "out"))

func step(dt: float) -> void:
	if burning and not b.live("rack_c"):
		burning = false; say("The rack is without electricity. The smouldering stops%s." % (", and the gas stays in its bottles" if gas == "count" else ""), "good")
		if gas == "count": gas = "ready"; count = 0.0; held = 0.0
		w.changed.emit("fire")
	if burning: smoke.hall = minf(1.0, smoke.hall + dt / 70.0); _smouldered += dt
	else: smoke.hall = maxf(0.0, smoke.hall - dt / (170.0 if dampers_shut() else 45.0))
	if alarm == "":
		for z in smoke: if smoke[z] > 0.22: _ring(z)
	if gas == "count":
		if not burning and smoke.hall < 0.12: gas = "ready"; count = 0.0; say("The smoke is thinning. The gas stays in its bottles.", "good"); w.changed.emit("fire")
		elif held > 0.0:
			held -= dt
			if held <= 0.0: say("The clock for the gas runs again.", "warn"); w.noise("alarm", "fire")
		else:
			count -= dt
			if count <= 0.0: _release()
	if gas == "out":
		smoke.hall = maxf(0.0, smoke.hall - dt / 12.0); quit_t += dt
		if quit_t > DARK_S: gas = "empty"; w.changed.emit("fire")
	if dark > 0.0:
		dark -= dt
		if dark <= 0.0: for s in ["flow", "display", "camera"]: b.set_server(s, true)
	if alarm != "" and gas in ["ready", "empty"] and smoke[alarm] < 0.05 and not burning:       # it forgives after a minute of clean air
		_quiet += dt
		if _quiet > 60.0: reset()
	else: _quiet = 0.0
	if pump_run > 0.0:
		pump_run -= dt; bar = minf(BAR, bar + dt * 0.45)
		if pump_run <= 0.0: w.noise("motor_stop", "fire_pump"); w.changed.emit("fire")
	elif pump_ok: bar = minf(BAR, bar + dt * 0.05)
	else: bar = maxf(1.2, bar - dt * 0.02)
var _quiet := 0.0

func _ring(z: String) -> void:
	alarm = z; silent = false; b.note("Smoke alarm: %s" % ZONES[z][0]); w.noise("alarm", "fire")
	if z == "hall" and gas == "ready": gas = "count"; count = COUNT_S; held = 0.0
	w.changed.emit("fire")
func _release() -> void:
	gas = "out"; count = 0.0; burning = false; quit_t = 0.0; dark = DARK_S; w.noise("hiss", "fire"); b.note("Fire gas released in the server hall")
	for s in ["flow", "display", "camera"]: b.set_server(s, false)
	say("The gas has put the fire out. Flow desk, wall screens and cameras are off for about two minutes.", "warn"); w.changed.emit("fire")

func hold() -> void:
	if gas != "count": say("The gas is not counting. Nothing to hold.", "info"); return
	held = HOLD_S; w.noise("relay", "fire"); say("The gas waits for a minute and a half. Switch rack C off, then the fire has no food.", "warn"); w.changed.emit("fire")
func release() -> void:
	if gas in ["ready", "count"]: _release()
	else: say("The bottles are empty. New ones come after the shift.", "info")
func silence() -> void: silent = true; w.changed.emit("fire")
func reset() -> void:
	if alarm == "": return
	if smoke[alarm] > 0.12 or burning: say("There is still smoke in the %s. It would ring again at once." % ZONES[alarm][0].to_lower(), "warn"); return
	alarm = ""; silent = false; held = 0.0; if gas == "count": gas = "ready"
	w.noise("relay", "fire"); say("The fire panel is quiet again.", "good"); w.changed.emit("fire")
func set_dampers(v: String) -> void: dampers = v; w.noise("valve", "fire"); w.changed.emit("fire")
func run_pump() -> void: pump_run = 14.0; w.noise("motor_start", "fire_pump"); w.changed.emit("fire")
func reset_pump() -> void: pump_ok = true; w.noise("contactor", "fire_pump"); w.changed.emit("fire")

func zone_lamp(z: String) -> String: return "red blink" if alarm == z and not silent else ("red" if alarm == z else ("amber" if smoke[z] > 0.08 else "off"))
func zone_words(z: String) -> String: return "%s, level %s: %s" % [ZONES[z][0], ZONES[z][1], "smoke!" if smoke[z] > 0.22 else ("the alarm rang here" if alarm == z else ("a little smoke" if smoke[z] > 0.05 else "clean air"))]
func gas_lamp() -> String: return {"ready": "green", "count": "amber" if held > 0.0 else "red fast", "out": "red", "empty": "amber"}[gas]
func gas_words() -> String:
	match gas:
		"count": return "Gas waits, " + many(ceili(held), "second") if held > 0.0 else "Gas goes in %s. Press Hold to stop the clock" % many(ceili(count), "second")
		"out": return "Gas is in the server hall. The fire is out"
		"empty": return "The bottles are empty. New ones come after the shift"
	return "The gas is ready"
func seconds() -> int: return ceili(held if held > 0.0 else count) if gas == "count" else 0

func well() -> void:
	pump_ok = true; bar = BAR
	if burning or gas == "count": return
	for z in smoke: smoke[z] = 0.0
	if alarm != "": reset()

func status() -> Array:
	var o := []
	if gas == "count": o.append(line("smoke", "Smoke detectors", "10", "Server hall", "fault", "Smoke in the server hall! %s." % gas_words(), "The gas puts it out but switches flow desk, wall screens and cameras off for two minutes.", "Switch off the breaker \"Rack C\" on power board 2, or press \"Hold the gas\" and use the switch on the rack in the server hall, level 10."))
	elif alarm != "": o.append(line("smoke", "Smoke detectors", ZONES[alarm][1], ZONES[alarm][0], "fault" if smoke[alarm] > 0.12 or burning else "warn", "%s: %s." % [ZONES[alarm][0], "smoke" if smoke[alarm] > 0.12 else "the air is clean again"], "The bells ring until somebody resets the panel.", "Press Reset on the fire panel, server hall, when the smoke is gone%s." % (". Then switch rack C on again" if not b.live("rack_c") else "")))
	elif gas == "empty": o.append(line("smoke", "Smoke detectors", "10", "Server hall", "warn", "All is quiet, but the gas bottles are empty.", "The next fire would have to be fought by hand.", "Nothing to do. New bottles come after the shift.", false))
	else: o.append(line("smoke", "Smoke detectors", "10", "Server hall", "ok", "Clean air in all seven zones."))
	if bar < 5.0 or not pump_ok: o.append(line("fire_pump", "Fire pump", "B", "Plant hall", "fault" if bar < 3.0 else "warn", "The hoses lose pressure: %.1f bar instead of %d." % [bar, int(BAR)], "Without pressure the fire crew needs more time.", ("Press \"Fire pump\" on the remote board to fill them now. " if bar < 5.0 else "") + "Then press Reset on the small pump, plant hall."))
	else: o.append(line("fire_pump", "Fire pump", "B", "Plant hall", "ok", "%.1f bar in the hoses." % bar))
	return o

func can(kind: String) -> bool:
	if kind == "hall_smoke": return gas == "ready" and alarm == "" and b.live("rack_c") and dark <= 0.0
	return pump_ok and alarm == ""
func begin(x: Dictionary) -> void:
	if x.kind == "hall_smoke": burning = true; _smouldered = 0.0; x.gas = false; smoke.hall = maxf(smoke.hall, 0.23)
	else: pump_ok = false; bar = minf(bar, 4.8)
	w.changed.emit("fire")
func ok(x: Dictionary) -> bool:
	if x.kind == "hall_smoke": x.gas = x.gas or gas == "out"; return not burning and not x.gas
	return bar > 6.0
func over(x: Dictionary) -> bool:
	if x.kind == "hall_smoke":
		x.auto_over = x.gas; return not burning and smoke.hall < 0.05 and alarm == "" and dark <= 0.0
	return pump_ok and bar > 5.5
func repair(x: Dictionary) -> void:
	if x.kind == "hall_smoke":
		burning = false; smoke.hall = 0.0
		if gas == "count": gas = "ready"
	else: pump_ok = true; bar = BAR
	if alarm != "": reset()
	if x.kind == "hall_smoke" and b.breakers.rack_c != "on": b.set_breaker("rack_c", true)
	w.changed.emit("fire")
func quick(kind: String) -> bool:
	if kind == "hall_smoke": b.set_breaker("rack_c", false)
	else: run_pump()
	return true
