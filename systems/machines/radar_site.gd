class_name RadarSite
extends MachinePart
## The approach radar outside: two motors turn the aerial, two transmitter channels feed it, dry air keeps the wave guide (the hollow pipe between
## them) from sparking, a heater keeps ice off the aerial. The station console in the radar room starts it; this cabinet keeps it alive.

const AIR := 0.35                        ## bar of dry air
const LOW := 0.12                        ## below this it sparks and trips

var motors := Pair.new()
var channels := Pair.new()
var dryers := Pair.new()
var air := AIR
var ice := 0.0                           ## 0..1
var heat := "AUTO"                       ## OFF | AUTO | ON
var heater_ok := true                    ## the automatic side of it
var refill := false

func _init(works: TowerWorks) -> void: super(works); motors.patience = 170.0; channels.patience = 170.0; dryers.patience = 240.0      # before the air is below LOW
func power() -> bool: return b.board.UPS
func heating() -> bool: return power() and (heat == "ON" or (heat == "AUTO" and heater_ok and b.outside_temp < 4.0))

func step(dt: float) -> void:
	for q in [["Radar motor", motors], ["Radar channel", channels], ["Air dryer", dryers]]:
		if power(): q[1].step(dt)
		if q[1].moved: by_itself(); say("%s %s has taken over by itself." % [q[0], "AB"[q[1].now - 1] if q[1] == channels else str(q[1].now)], "info"); w.noise("contactor", "radar"); w.changed.emit("radar")
	if not dryers.works(): air = maxf(0.0, air - dt * 0.0009)
	elif air < AIR: air = minf(AIR, air + dt * (0.02 if refill else 0.0016))
	if refill and air >= AIR: refill = false; w.noise("valve", "radar"); w.changed.emit("radar")
	ice = clampf(ice + dt * (-1.0 / 80.0 if heating() else (1.0 / 520.0 if b.outside_temp < 2.0 and b.damp > 0.7 or w.trouble_on("radar_ice") else -1.0 / 900.0)), 0.0, 1.0)
	var s := w.st; if s == null: return
	s.drive = (1.0 if motors.works() else 0.0) * (1.0 - 0.62 * ice); s.tube = 1.0 if channels.works() else 0.35
	if air < LOW and s.radar_tx == "AIR" and s.radar_trip == "" and not s.quiet(): s._trip("Damp air in the wave guide: it sparked, and the radar switched itself off. Fill it with dry air first.")

func set_heat(v: String) -> void: heat = v; w.noise("relay", "radar"); w.changed.emit("radar")
func set_refill(on: bool) -> void: refill = on and air < AIR; w.noise("hiss" if on else "valve", "radar"); w.changed.emit("radar")
func reset(which: String, n: int) -> void:
	var p: Pair = {"motor": motors, "channel": channels, "dryer": dryers}[which]; p.well[n] = true; w.noise("contactor", "radar"); w.changed.emit("radar")
func pair(which: String) -> Pair: return {"motor": motors, "channel": channels, "dryer": dryers}[which]
func pick(which: String, v: String) -> void: pair(which).set_pick(v); w.noise("relay", "radar"); w.changed.emit("radar")
func unit_lamp(which: String, n: int) -> String: var p := pair(which); return "off" if not power() else ("red blink" if not p.well[n] else ("green" if p.now == n else "white"))
func unit_words(which: String, n: int) -> String:
	var p := pair(which); var nm := "%s %s" % [{"motor": "Radar motor", "channel": "Radar channel", "dryer": "Air dryer"}[which], "AB"[n - 1] if which == "channel" else str(n)]
	return "%s: no electricity" % nm if not power() else ("%s has failed. Press its Reset" % nm if not p.well[n] else ("%s is working" % nm if p.now == n else "%s is ready and waits" % nm))
func ice_words() -> String: return "No ice on the aerial" if ice < 0.05 else "Ice on the aerial: %d %%. %s" % [roundi(ice * 100.0), "The heater is melting it" if heating() else "Turn the heater to On"]
func air_words() -> String: return "Dry air in the wave guide: %.2f bar, it should be %.2f" % [air, AIR]

func well() -> void:
	for p in [motors, channels, dryers]: p.well = {1: true, 2: true}
	air = AIR; ice = 0.0; heater_ok = true

func status() -> Array:
	var room := "Telecom room"; var cost := "Approach has no radar picture."; var o := []; var s := w.st
	if not power() or s == null: return [line("radar_drive", "Radar aerial", "10", room, "off", "No electricity.")]
	if not motors.works(): o.append(line("radar_drive", "Radar aerial", "10", room, "fault", "Motor %d has failed: the aerial stands still." % motors.now, cost, "Turn \"Radar motor\" to %d on the remote board. Then press Reset on motor %d, telecom room, level 10." % [motors.other(), motors.now]))
	elif ice > 0.25: o.append(line("radar_drive", "Radar aerial", "10", room, "fault" if ice > 0.6 else "warn", "Ice on the aerial: it turns with %d %% of its speed." % roundi((1.0 - 0.62 * ice) * 100.0), "The picture gets slow, then it is lost.", "Turn \"Aerial heating\" to On, remote board or telecom room."))
	elif not motors.spare(): o.append(line("radar_drive", "Radar aerial", "10", room, "warn", "Motor %d turns the aerial alone." % motors.now, "No reserve.", "Press Reset on motor %d, telecom room, level 10." % motors.other(), false))
	else: o.append(line("radar_drive", "Radar aerial", "10", room, "ok", "Turns %.1f times a minute with motor %d." % [s.rpm, motors.now]))
	if not channels.works(): o.append(line("radar_tx", "Radar transmitter", "10", room, "fault", "Channel %s has lost its strength." % "AB"[channels.now - 1], cost, "Turn \"Radar channel\" to %s on the remote board. Then press Reset on channel %s, telecom room, level 10." % ["AB"[channels.other() - 1], "AB"[channels.now - 1]]))
	elif air < 0.27 or not dryers.works(): o.append(line("radar_tx", "Radar transmitter", "10", room, "fault" if air < LOW else "warn", "%s: %.2f bar in the wave guide." % ["Air dryer %d has failed" % dryers.now if not dryers.works() else "Too little dry air", air], "Below %.2f bar it sparks and the radar switches itself off." % LOW, ("Turn \"Air dryer\" to %d on the remote board. " % dryers.other() if not dryers.works() else "") + "Then open the air bottle and press Reset on the dryer, telecom room, level 10."))
	elif not channels.spare() or not dryers.spare(): o.append(line("radar_tx", "Radar transmitter", "10", room, "warn", "It works, but without a reserve.", "The next failure stops the radar.", "Press the Reset with the red lamp, telecom room, level 10.", false))
	else: o.append(line("radar_tx", "Radar transmitter", "10", room, "ok", "Channel %s sends, %.2f bar of dry air." % ["AB"[channels.now - 1], air]))
	return o

func can(kind: String) -> bool:
	if not power() or w.st == null or not b.links.radar or (Game.field != null and Game.field.faults.has("radar")): return false
	match kind:
		"radar_motor": return motors.spare()
		"radar_channel": return channels.spare()
		"radar_air": return dryers.spare() and air > 0.34
		"radar_ice": return heat != "ON" and ice < 0.2
	return true
func likely(kind: String) -> float: return (8.0 if b.outside_temp < 1.0 and b.damp > 0.7 else 1.0 if b.outside_temp < 3.0 else 0.0) if kind == "radar_ice" else 1.0
func hint(x: Dictionary) -> void: x.was = motors.now if x.kind == "radar_motor" else channels.now
func begin(x: Dictionary) -> void:
	match x.kind:
		"radar_motor": x.n = motors.now; motors.well[x.n] = false; w.noise("motor_stop", "radar")
		"radar_channel": x.n = channels.now; channels.well[x.n] = false; w.noise("breaker_trip", "radar")
		"radar_air": x.n = dryers.now; dryers.well[x.n] = false; w.noise("hiss", "radar")
		"radar_ice": heater_ok = false; ice = maxf(ice, 0.3)
	w.changed.emit("radar")
func saved(x: Dictionary) -> bool:
	match x.kind:
		"radar_motor": return motors.now != x.was
		"radar_channel": return channels.now != x.was
	return false
func ok(x: Dictionary) -> bool:
	match x.kind:
		"radar_motor": return motors.works() and w.st.rpm > 8.0
		"radar_channel": return channels.works()
		"radar_air": return dryers.works()
		"radar_ice": return heating()
	return true
func over(x: Dictionary) -> bool:
	match x.kind:
		"radar_motor": return motors.well[x.n]
		"radar_channel": return channels.well[x.n]
		"radar_air": return dryers.well[x.n] and air > 0.27
		"radar_ice": return ice < 0.1
	return true
func repair(x: Dictionary) -> void:
	match x.kind:
		"radar_motor": motors.well[x.n] = true
		"radar_channel": channels.well[x.n] = true
		"radar_air": dryers.well[x.n] = true; air = AIR; if w.st.radar_trip != "" and w.st.is_open: w.st.reset_radar(); w.st.radar_tx = "AIR"
		"radar_ice": heater_ok = true; ice = 0.0; heat = "AUTO"
	w.changed.emit("radar")
func quick(kind: String) -> bool:
	match kind:
		"radar_motor": pick("motor", str(motors.other()))
		"radar_channel": pick("channel", str(channels.other()))
		"radar_air": pick("dryer", str(dryers.other()))
		"radar_ice": set_heat("ON")
	return true
