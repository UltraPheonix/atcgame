class_name PowerFeed
extends MachinePart
## Where the electricity comes from: two lines from the town, the transformer in the plant hall, the big fuel tank with its two pumps for the day
## tanks of both generators, and the four battery strings on level 10.

const STORE_L := 2000.0
const PUMP_LPM := 40.0
const LEAK_LPM := 14.0
const TRIP_C := 105.0
const GAP := 1.4                         ## s the change-over needs: the batteries cover it
const STRINGS := 4

var line_ok := {"A": true, "B": true}
var pick := "AUTO"                       ## A | AUTO | B
var now := "A"
var stuck := false                       ## the change-over does not move by itself any more
var fan := true                          ## the fan of the transformer runs
var oil := 58.0                          ## C
var tripped := false
var pumps := Pair.new()
var valve := {1: true, 2: true}          ## to the day tank of generator 1 and 2
var back := false                        ## the return valve of day tank 1 leaks: it empties into the big tank
var store := 1840.0
var filling := {1: false, 2: false}
var strings: Array = []                  ## [{health 0..1, on, tested}]
var _gap := 0.0
var _line_t := {"A": 0.0, "B": 0.0}      ## s until the electricity company has repaired it

func _init(works: TowerWorks) -> void:
	super(works)
	for i in STRINGS: strings.append({"health": 1.0 - 0.02 * i, "on": true, "tested": 0.0})

# ------------------------------------------------------------------ the two lines
func volts(l: String) -> float:
	return 0.0 if not line_ok[l] or b.outages.has("town") or b.outages.has("airport") else 10.4 + 0.05 * sin(w.time * 0.6 + (1.0 if l == "B" else 0.0))      # thousands of volts
func fed() -> bool: return line_ok[now] and not tripped and _gap <= 0.0
func set_pick(v: String) -> void: pick = v; w.noise("relay", "lines"); w.changed.emit("power")
func reset_change() -> void:
	if not stuck: say("The change-over is fine.", "info"); return
	stuck = false; w.noise("contactor", "lines"); say("The change-over moves by itself again.", "good"); w.changed.emit("power")
func load_share() -> float: return b.load_kw.MAIN / Building.MAINS_LIMIT
func oil_goal() -> float: return 40.0 + (30.0 if fan else 84.0) * load_share()
func reset_fan() -> void:
	if not fan: fan = true; w.noise("fan_up", "transformer"); say("The transformer fan turns again.", "good")
	if tripped and oil < 90.0: tripped = false; w.noise("contactor", "transformer"); say("The transformer is back in service.", "good")
	elif tripped: say("The transformer is still too hot. Let the fan cool it below 90 degrees, then press again.", "warn")
	w.changed.emit("power")

func _lines(dt: float) -> void:
	for l in _line_t:
		if not line_ok[l]:
			_line_t[l] -= dt
			if _line_t[l] <= 0.0: line_ok[l] = true; say("The electricity company has repaired town line %s." % l, "good"); w.changed.emit("power")
	var want := now
	if pick != "AUTO": want = pick
	elif not line_ok[now] and line_ok["B" if now == "A" else "A"] and not stuck: want = "B" if now == "A" else "A"
	if want != now:
		if _gap <= 0.0: w.noise("relay_big", "lines")
		_gap += dt
		if _gap >= GAP: now = want; _gap = 0.0; w.noise("relay_big", "lines"); b.note("The tower lives on town line %s" % now); w.changed.emit("power")
	else: _gap = 0.0
	oil = lerpf(oil, oil_goal(), minf(1.0, dt / (300.0 if fan else 170.0)))
	if oil > TRIP_C and not tripped: tripped = true; w.noise("breaker_trip", "transformer"); w.changed.emit("power")
	if tripped and fan and oil < 72.0: tripped = false                    # it dares again by itself, much later
	if fed() and b.outages.has("line"): b.blip = false; b.restore_mains("line")
	elif not fed() and not b.outages.has("line"): b.blip = _gap > 0.0 and line_ok[want]; b.fail_mains(-1.0, "line")

# ------------------------------------------------------------------ fuel
func pump_words() -> String:
	if not b.board.ESS: return "The fuel pumps have no electricity"
	return "Fuel pump %d %s" % [pumps.now, ("is filling" if filling[1] or filling[2] else "is ready") if pumps.works() else "does not pump"]
func set_valve(n: int, open: bool) -> void:
	valve[n] = open; w.noise("valve", "fuel")
	if n == 1 and not open and back: back = false; say("The return valve has seated again. Open the valve now.", "good")
	w.changed.emit("fuel")
func set_pump(v: String) -> void: pumps.set_pick(v); w.noise("relay", "fuel"); w.changed.emit("fuel")
func reset_pump(n: int) -> void: pumps.well[n] = true; w.noise("motor_start", "fuel"); w.changed.emit("fuel")
func _fuel(dt: float) -> void:
	pumps.step(dt); if pumps.moved: by_itself(); say("Fuel pump %d has taken over by itself." % pumps.now, "info"); w.changed.emit("fuel")
	var none: bool = w.no_generator; var can_pump: bool = b.board.ESS and pumps.works() and store > 1.0 and not none
	if back and valve[1]: var q := minf(b.fuel, dt * LEAK_LPM / 60.0); b.fuel -= q; store = minf(STORE_L, store + q)
	for n in [1, 2]:
		var have: float = b.fuel if n == 1 else b.fuel2; var full: float = Building.TANK_L if n == 1 else Building.TANK2_L
		if have < full * 0.55: filling[n] = true
		elif have > full * 0.96: filling[n] = false
		if not (filling[n] and can_pump and valve[n]): continue
		var q := minf(dt * PUMP_LPM / 60.0, store); store -= q
		if n == 1: b.fuel = minf(full, b.fuel + q)
		else: b.fuel2 = minf(full, b.fuel2 + q)

# ------------------------------------------------------------------ battery strings
func string_word(i: int) -> String:
	var s: Dictionary = strings[i]
	if not s.on: return "off"
	return "green" if s.health > 0.6 else "red blink"
func string_volts(i: int) -> float: var s: Dictionary = strings[i]; return 0.0 if s.health <= 0.0 else 12.0 * (0.72 + 0.31 * s.health) - (0.5 * (1.0 - s.health) + 0.2 if s.tested > 0.0 else 0.0)
func string_words(i: int) -> String:
	var s: Dictionary = strings[i]
	if s.health <= 0.6: return "String %d is weak: %.1f volts. %s" % [i + 1, string_volts(i), "Fit a new battery from the shelf" if not s.on else "Pull its switch down, then change the battery"]
	return "String %d: %.1f volts, healthy%s" % [i + 1, string_volts(i), "" if s.on else ". Its switch is open"]
func test_string(i: int) -> void: strings[i].tested = 8.0; w.noise("hum", "strings"); say(string_words(i) + ".", "info" if strings[i].health > 0.6 else "warn")
func set_string(i: int, on: bool) -> void: strings[i].on = on; w.noise("contactor", "strings"); w.changed.emit("battery")
func swap_battery(i: int) -> void:
	var s: Dictionary = strings[i]
	if w.hand != "battery": say(string_words(i) + "." if s.health <= 0.6 else "This string is healthy. Keep the spare for later.", "info"); return
	if s.health > 0.6: say("String %d is healthy. Keep the spare for later." % (i + 1), "info"); return
	if s.on: say("Pull the switch of string %d down first: it is live." % (i + 1), "warn"); w.noise("buzzer", "strings"); return
	s.health = 1.0; s.tested = 0.0; w.spend("strings"); say("New battery fitted. Push the switch of string %d up again." % (i + 1), "good"); w.changed.emit("battery")
func weak() -> int:
	for i in STRINGS: if strings[i].health <= 0.6: return i
	return -1
func _batteries(dt: float) -> void:
	var sum := 0.0; var drags := 0.0
	for s in strings:
		s.tested = maxf(0.0, s.tested - dt)
		if s.on: sum += 1.0; if s.health <= 0.6: drags = 0.55                    # a weak one drags the healthy ones down
	b.ups_health = maxf(0.0, sum / STRINGS - drags)

# ------------------------------------------------------------------ all of it
func step(dt: float) -> void: _lines(dt); _fuel(dt); _batteries(dt)

func well() -> void:
	stuck = false; pick = "AUTO"; fan = true; if tripped: oil = minf(oil, 89.0)      # a dead line is for the electricity company
	tripped = false; pumps.well = {1: true, 2: true}; back = false; valve = {1: true, 2: true}
	for s in strings: s.health = maxf(s.health, 0.94); s.on = true

func status() -> Array:
	var o := []; var town: bool = b.outages.has("town"); var line_name := "Town line %s" % now
	if town: o.append(line("lines", "Town lines", "B", "Plant hall", "fault", "Both town lines are dead: the whole town is dark.", "The tower lives on generator and batteries.", "Wait, and watch the fuel. The company is working on it.", false))
	elif b.outages.has("airport"): o.append(line("lines", "Town lines", "B", "Plant hall", "fault", "The power line of the whole airport is down.", "The tower lives on generator and batteries.", "Nothing to repair in the tower. Turn \"Line\" to the other side at the airfield desk.", false))
	elif not line_ok[now]: o.append(line("lines", "Town lines", "B", "Plant hall", "fault", "%s is dead and the change-over is stuck." % line_name, "The generator burns fuel, the lift and the everyday lights are dark.", "Turn the switch \"Town line\" to %s, on the remote board." % ("B" if now == "A" else "A")))
	elif stuck: o.append(line("lines", "Town lines", "B", "Plant hall", "warn", "The tower lives on line %s, but the change-over is stuck." % now, "Nothing helps by itself if this line fails too.", "Hold \"Free the change-over\" at the transformer, plant hall."))
	elif not line_ok["B" if now == "A" else "A"]: o.append(line("lines", "Town lines", "B", "Plant hall", "warn", "One of the two town lines is dead.", "There is no reserve until it is repaired.", "Nothing to do. The electricity company is on it.", false))
	else: o.append(line("lines", "Town lines", "B", "Plant hall", "ok", "Both lines are alive, the tower uses line %s." % now))
	if tripped: o.append(line("transformer", "Transformer", "B", "Plant hall", "fault", "The transformer got too hot and switched itself off.", "No electricity from the town.", "Press Reset on its fan, plant hall, below 90 degrees."))
	elif not fan: o.append(line("transformer", "Transformer", "B", "Plant hall", "warn", "The transformer fan stands still: %d degrees, it stops at %d." % [roundi(oil), int(TRIP_C)], "It will switch the tower off.", "Turn the change-over switch to Generator, equipment room: that takes the load off. Then press Reset on the fan, plant hall."))
	else: o.append(line("transformer", "Transformer", "B", "Plant hall", "ok", "%d degrees, the fan runs." % roundi(oil)))
	if back or not pumps.well[1] or not pumps.well[2]:
		var bad := 1 if not pumps.well[1] else 2
		o.append(line("fuel_store", "Fuel store", "B", "Plant hall", "fault" if b.fuel < 40.0 else "warn", "The day tank of generator 1 runs empty: %d litres left. %s." % [roundi(b.fuel), pump_words()] if back else "Fuel pump %d has stopped. %s." % [bad, pump_words()], "Without fuel the generator stops in the next power cut.",
			"Turn \"Fuel pump\" to %d on the remote board, then close and open valve 1 and press Reset, plant hall." % pumps.other() if back and not pumps.works() else "Close valve 1 in the plant hall, then open it again." if back else "Press Reset on pump %d, plant hall." % bad))
	elif not valve[1] or not valve[2]: o.append(line("fuel_store", "Fuel store", "B", "Plant hall", "warn", "The valve to a day tank is closed.", "That generator gets no new fuel.", "Open it again, plant hall."))
	else: o.append(line("fuel_store", "Fuel store", "B", "Plant hall", "ok", "%d litres in the big tank. %s." % [roundi(store), pump_words()]))
	var k := weak(); var off := strings.filter(func(s): return not s.on).size()
	if k >= 0: o.append(line("strings", "Battery strings", "10", "Battery room", "warn", "Battery string %d is weak%s." % [k + 1, "" if strings[k].on else " and switched off"], "The batteries last %s instead of 30." % many(roundi(b.ups_minutes()), "minute") if strings[k].on else "A quarter less battery time.",
		("Switch it off: press \"Weak battery off\" on the remote board. " if strings[k].on else "") + "Then fit a new battery, battery room, level 10."))
	elif off > 0: o.append(line("strings", "Battery strings", "10", "Battery room", "warn", "%d of %d battery strings are switched off." % [off, STRINGS], "Less battery time.", "Push their switches up, battery room, level 10."))
	else: o.append(line("strings", "Battery strings", "10", "Battery room", "ok", "Four healthy strings, %s together." % many(roundi(minf(b.ups_minutes(), 99.0)), "minute")))
	return o

# ------------------------------------------------------------------ troubles
func can(kind: String) -> bool:
	match kind:
		"line_fails": return b.mains and line_ok.A and line_ok.B and not tripped
		"transformer_hot": return b.mains and fan
		"fuel_pump": return not w.no_generator and pumps.spare() and b.gen == Building.Gen.OFF
		"battery_string": return b.ups_on and weak() < 0
	return true
func likely(kind: String) -> float:
	match kind:
		"line_fails": return 1.0 + 3.0 * smoothstep(25.0, 45.0, w.gust())
		"transformer_hot": return 0.0 if load_share() < 0.5 else 1.0 + 3.0 * smoothstep(24.0, 34.0, b.outside_temp)
	return 1.0
func hint(x: Dictionary) -> void: x.was = now
func begin(x: Dictionary) -> void:
	match x.kind:
		"line_fails": line_ok[now] = false; _line_t[now] = 560.0; stuck = true; x.line = now; if pick == now: pick = "AUTO"
		"transformer_hot": fan = false; w.noise("fan_down", "transformer")
		"fuel_pump": pumps.well[pumps.now] = false; x.pump = pumps.now; back = true; pumps.patience = 240.0; w.noise("motor_stop", "fuel")
		"battery_string": x.n = w.rng.randi() % STRINGS; strings[x.n].health = w.rng.randf_range(0.18, 0.42)
	w.changed.emit("power")
func saved(x: Dictionary) -> bool: return x.kind == "line_fails" and now != x.was
func ok(x: Dictionary) -> bool:
	match x.kind:
		"line_fails": return fed()
		"transformer_hot": return fan or (not tripped and oil_goal() < TRIP_C - 4.0)
		"fuel_pump": return not back or pumps.works()
		"battery_string": return strings[x.n].health > 0.6 or not strings[x.n].on
	return true
func over(x: Dictionary) -> bool:
	match x.kind:
		"line_fails": return fed() and not stuck
		"transformer_hot": return fan and not tripped
		"fuel_pump": return not back and pumps.well[x.pump]
		"battery_string": return strings[x.n].health > 0.6 and strings[x.n].on
	return true
func repair(x: Dictionary) -> void:
	match x.kind:
		"line_fails": stuck = false; pick = "AUTO"
		"transformer_hot": fan = true; if tripped: oil = minf(oil, 89.0); tripped = false
		"fuel_pump": back = false; valve[1] = true; pumps.well[x.pump] = true; pumps.pick = "AUTO"
		"battery_string": strings[x.n].health = 1.0; strings[x.n].on = true
	w.changed.emit("power")
func quick(kind: String) -> bool:
	match kind:
		"line_fails": set_pick("B" if now == "A" else "A"); return true
		"transformer_hot": b.set_transfer("GEN")
		"fuel_pump": pumps.set_pick(str(pumps.other()))
		"battery_string": return weak_off()
	return true
func weak_off() -> bool:
	var i := weak()
	if i < 0 or not strings[i].on: say("No weak battery is connected.", "info"); return false
	set_string(i, false); say("String %d is switched off. The other three carry on." % (i + 1), "good"); return true
