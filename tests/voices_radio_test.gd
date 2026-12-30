extends RefCounted
## What a player meets on the frequency: wrong readbacks that can be put right, crews that are gone, radios that die, instructions that are overtaken.
const Ph := preload("res://tests/radio_phraseology_test.gd")
const P := Aircraft.Phase
var msgs := []
var flown := []
var t := 0.0
var f := []

func _plane(id: int, num: String, ctl: StringName, o := {}) -> Aircraft:
	var a := Ph.craft({"id": id, "callsign": "MBA" + num, "flight_no": num, "spoken_callsign": "Meridian " + num, "controller": ctl, "voice": id})
	for k in o: a.set(k, o[k])
	Sim.aircraft.append(a); return a

func _go(s: float) -> void:
	for i in roundi(s / 0.1): t += 0.1; Sim.time = t; Radio.step(0.1)

func _fresh(sd := 5, errors := 0.0) -> void:
	Game.config = {"seed": sd, "tutorial": ""}; Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}
	Sim.aircraft.clear(); t = 0.0; Sim.time = 0.0; Radio.stop_all(); msgs.clear(); flown.clear()
	Radio.error_rate = errors; Settings.data["game/readback_errors"] = errors > 0.0

func _fly(ac: Aircraft, cmd: Dictionary) -> Dictionary:
	if cmd.t == "CONTACT":
		if str(cmd.get("freq", "")) != str(Airport.FREQ[cmd.pos]): return {"ok": false, "reason": "Nobody answers on that frequency"}
		ac.controller = cmd.pos
	flown.append(cmd); return {"ok": true, "reason": ""}

## Sends the instruction until the crew reads it back wrong (the dice decide), and waits for the end of that readback.
func _mistake(ctl: StringName, o: Dictionary, cmds: Array) -> Aircraft:
	for s in 60:
		_fresh(300 + s, 1.0)
		var a := _plane(1, "214", ctl, o); Radio.transmit(ctl, a, cmds.duplicate(true))
		for i in 250:
			_go(0.1)
			if not Radio.pending_error(a).is_empty() and Radio.pending_error(a).left > 0.0: return a
	return null

func _said() -> String: return " / ".join(msgs.map(func(m): return "%s %s: %s" % [m.pos, m.from, m.text]))

func run() -> Array:
	Sim.running = false; Game.state = Game.State.SHIFT
	var keep: Callable = Radio.execute; var had = Game.building; var kc: Callable = Radio.console; var rate: float = Radio.error_rate
	var on_msg := func(m): msgs.append(m)
	Bus.radio_message.connect(on_msg)
	Radio.execute = _fly; Radio.console = Callable()
	var air := {"on_ground": false, "is_arrival": true, "phase": P.ARRIVAL}

	# an aircraft that is gone while it was speaking never calls again
	_fresh(); var a := _plane(1, "214", &"APP", {"on_ground": false, "request": &"CHECKIN"}); Radio.pilot_call(a, &"CHECKIN")
	for i in 100:
		_go(0.1)
		if not Radio.speaking(&"APP").is_empty(): break
	if Radio.speaking(&"APP").is_empty(): f.append("the check-in never came")
	Sim.aircraft.erase(a); Bus.aircraft_removed.emit(a); var n := msgs.size(); _go(400.0)
	if msgs.size() != n or Radio.waiting_time(a) >= 0.0: f.append("an aircraft that is gone calls again: " + _said())

	# a wrong frequency nobody corrected: the crew notices, says the right one in full and only once, on this frequency
	for to in [&"GND", &"APP"]:
		a = _mistake(&"TWR", {"on_ground": to == &"GND", "is_arrival": to == &"GND"}, [{"t": "CONTACT", "pos": to, "freq": Airport.FREQ[to]}])
		if a == null: f.append("no wrong frequency in 60 tries"); continue
		var wrong: String = str(Radio.pending_error(a).wrong).rstrip("0"); var heard: String = msgs[-1].text
		if not heard.contains(wrong): f.append("the wrong frequency %s cannot be heard: %s" % [wrong, heard])
		n = msgs.size(); _go(30.0)
		if a.controller != to: f.append("after a wrong frequency the crew never changed to " + to)
		var after := msgs.slice(n)
		if after.size() != 1 or after[0].pos != &"TWR": f.append("wrong frequency to %s: expected one correction on TWR, got %s" % [to, _said()])
		elif after[0].text.contains(", correction.") or not after[0].text.contains(str(Airport.FREQ[to]).rstrip("0").trim_prefix("121")): f.append("the correction does not say the frequency: " + after[0].text)

	# the radio dies in the middle of the wrong readback: the mistake is still flown, nothing hangs for ever
	var b := Building.new(); Game.building = b; b.step(0.1)
	var cut := false
	for s in 60:
		_fresh(200 + s, 1.0); b.faults.erase("radio_main"); a = _plane(1, "214", &"APP", air); Radio.transmit(&"APP", a, [{"t": "HEADING", "hdg": 260}])
		for i in 140:
			_go(0.1)
			if not Radio.pending_error(a).is_empty(): break
		if not Radio.pending_error(a).is_empty(): cut = Radio.pending_error(a).left < 0.0; break
	if not cut: f.append("could not cut a wrong readback")
	b.faults["radio_main"] = true; _go(1.0)
	if Radio.out_of_order(&"APP") == "": f.append("the test did not break the radio")
	var before := Radio.pending_error(a).duplicate()
	Radio.correct(a)
	if Radio.pending_error(a).is_empty() and not before.is_empty(): f.append("a correction nobody heard counts as a correction")
	_go(30.0)
	if not Radio.pending_error(a).is_empty(): f.append("a mistake read back when the radio died hangs for ever: %s" % [Radio.pending_error(a)])
	if flown.is_empty(): f.append("the crew neither flew the right nor the wrong heading")
	b.faults.erase("radio_main"); Game.building = had

	# a newer order overtakes a mistake
	for x in [[&"TWR", {"on_ground": true, "is_arrival": false, "phase": P.LINED_UP}, {"t": "TAKEOFF", "runway": "27L", "heading": 280.0}, "CANCEL_TAKEOFF"],
			[&"TWR", {"on_ground": false, "is_arrival": true, "phase": P.FINAL}, {"t": "LAND", "runway": "27R"}, "GO_AROUND"], [&"APP", air, {"t": "HEADING", "hdg": 260}, "DIRECT"], [&"APP", air, {"t": "APPROACH", "kind": "ILS", "runway": "27R"}, "CANCEL_APPROACH"]]:
		a = _mistake(x[0], x[1], [x[2]])
		if a == null: f.append("no wrong %s in 60 tries" % x[2].t); continue
		Radio.error_rate = 0.0; flown.clear(); Radio.transmit(x[0], a, [{"t": x[3], "fix": "COVES"}] if x[3] == "DIRECT" else [{"t": x[3]}]); _go(40.0)
		if flown.map(func(c): return c.t) != [x[3]]: f.append("%s after a wrong readback of %s: flown %s" % [x[3], x[2].t, flown])

	# a crew sent to the next frequency can only have misheard the frequency
	for s in 40:
		_fresh(500 + s, 1.0); a = _plane(1, "214", &"APP", air); Radio.transmit(&"APP", a, [{"t": "SPEED", "kt": 170}, {"t": "CONTACT", "pos": &"TWR", "freq": Airport.FREQ[&"TWR"]}]); _go(16.0)
		var e := Radio.pending_error(a)
		if not e.is_empty() and e.key != "freq": f.append("%s misread by a crew that has left the frequency" % e.key); break

	# the short answer to a question is never what gets repeated
	_fresh(); a = _plane(1, "214", &"TWR", {"on_ground": false, "is_arrival": true, "approach_runway": "27R", "approach_kind": "ILS", "phase": P.FINAL, "request": &"LANDING"}); a.pos = Airport.final_point("27R", 5.0)
	var land := {"t": "LAND", "runway": "27R", "sequence": 1, "approach": "ILS", "traffic": ""}
	Radio.transmit(&"TWR", a, [land], {"book": true}); _go(15.0)
	if not "wind" in Radio.pending_question(a).get("keys", []): f.append("the crew does not ask for the wind")
	land = land.duplicate(); land.wind = InstructionBook.wind_now()
	Radio.transmit(&"TWR", a, [land], {"book": true, "answer": true}); _go(15.0); Radio.repeat_last(a); _go(20.0)
	if not Radio.pending_question(a).is_empty(): f.append("repeating the last instruction makes the crew ask again: " + _said())
	if msgs.any(func(m): return m.from == "PILOT" and m.text.contains("runway?")): f.append("asked for something already said: " + _said())

	Radio.execute = keep; Radio.console = kc; Radio.error_rate = rate; Bus.radio_message.disconnect(on_msg); Radio.stop_all(); Sim.aircraft.clear(); Game.state = Game.State.MENU
	return f
