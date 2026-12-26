extends RefCounted
## Stand-in for Sim.available_commands / Radio.preview while those modules are stubs (tests, --mock shots). Never used once the real ones exist.

static var force := false ## tests on frozen traffic

static func sim_is_stub() -> bool:
	return force or not Sim.has_method("publish_atis")

static func radio_is_stub() -> bool:
	return force or not Radio.has_method("preview")

static func _d(t: String, label: String, group: String, cmd := {}, params := [], enabled := true, reason := "", primary := false) -> Dictionary:
	cmd.t = t
	return {"t": t, "label": label, "group": group, "enabled": enabled, "reason": reason, "primary": primary, "cmd": cmd, "params": params}

static func commands(ac: Aircraft, pos: StringName) -> Array:
	var P := Aircraft.Phase; var o := []; var arr: Array = Sim.rwy_config.arr; var dep: Array = Sim.rwy_config.dep
	var rw := ac.assigned_runway if ac.assigned_runway != "" else str(dep[0])
	match pos:
		&"DEL":
			if not ac.has_clearance:
				o.append(_d("CLEARANCE", "IFR clearance", "Clearance", {"sid": ac.sid, "alt": 5000, "cruise": ac.cruise_fl, "squawk": ac.squawk}, [
					{"key": "sid", "label": "Departure", "kind": "choice", "value": ac.sid, "options": Airport.DEP_FIXES.keys().map(func(k): return {"value": Airport.DEP_FIXES[k].sid, "label": Airport.DEP_FIXES[k].sid, "note": k})},
					{"key": "alt", "label": "Initial altitude", "kind": "altitude", "value": 5000, "options": [3000, 4000, 5000, 6000].map(func(a): return {"value": a, "label": str(a), "note": ""})},
					{"key": "cruise", "label": "Cruise level", "kind": "choice", "value": ac.cruise_fl, "options": []},
					{"key": "squawk", "label": "Squawk", "kind": "choice", "value": ac.squawk, "options": []}], true, "", true))
			o.append(_d("CONTACT", "Contact Ground", "Handoff", {"pos": &"GND"}, [], ac.has_clearance, "No clearance yet", ac.has_clearance))
		&"GND":
			if ac.phase == P.PARKED:
				o.append(_d("PUSHBACK", "Push back", "Movement", {"face": "E"}, [{"key": "face", "label": "Tail swings so the nose faces", "kind": "choice", "value": "E", "options": [{"value": "E", "label": "Face east", "note": "towards A1"}, {"value": "W", "label": "Face west", "note": "towards A8"}]}], ac.request == &"PUSH", "Not ready yet", true))
			elif ac.is_arrival:
				o.append(_d("TAXI_GATE", "Taxi to stand", "Movement", {"stand": ac.stand}, [{"key": "route", "label": "Route", "kind": "route", "options": [], "value": []}], true, "", true))
			else:
				var c := {"runway": rw, "entry": Airport.entries(rw)[0].name}
				o.append(_d("TAXI", "Taxi", "Movement", c, [{"key": "runway", "label": "Runway", "kind": "runway", "value": rw, "options": dep.map(func(r): return {"value": r, "label": r, "note": ""})}, {"key": "entry", "label": "Entry", "kind": "choice", "value": c.entry, "options": Airport.entries(rw).map(func(e): return {"value": e.name, "label": e.name, "note": "%d m" % int(e.remaining)})}, {"key": "route", "label": "Route", "kind": "route", "options": [], "value": []}], true, "", true))
			if ac.phase in [P.TAXI_OUT, P.TAXI_IN, P.VACATING]:
				o.append(_d("GIVE_WAY", "Give way", "Traffic", {"to": ""}, [{"key": "to", "label": "Give way to", "kind": "choice", "value": "", "options": Sim.aircraft.filter(func(a): return a != ac and a.on_ground and a.engines_on).map(func(a): return {"value": a.callsign, "label": a.callsign, "note": a.type})}]))
			o.append(_d("HOLD_POSITION", "Hold position", "Movement", {}, [], ac.phase != P.PARKED, "Still on stand"))
			o.append(_d("CONTINUE_TAXI", "Continue taxi", "Movement", {}, [], ac.holding, "Not holding"))
			o.append(_d("CONTACT", "Contact Tower", "Handoff", {"pos": &"TWR"}, [], ac.phase == P.TAXI_OUT, "Not taxiing yet"))
		&"TWR":
			if ac.phase in [P.HOLD_SHORT, P.TAXI_OUT, P.LINED_UP]:
				o.append(_d("TAKEOFF", "Cleared for takeoff", "Runway", {"runway": rw, "heading": -1}, [{"key": "heading", "label": "After departure", "kind": "choice", "value": -1, "options": [{"value": -1, "label": "Follow the SID", "note": ac.sid}, {"value": 270, "label": "Runway heading", "note": "270"}, {"value": 250, "label": "Heading 250", "note": "left"}, {"value": 290, "label": "Heading 290", "note": "right"}]}], true, "", ac.phase == P.LINED_UP))
				o.append(_d("LUAW", "Line up and wait", "Runway", {"runway": rw}, [], ac.phase != P.LINED_UP, "Already lined up", ac.phase != P.LINED_UP))
				o.append(_d("CANCEL_TAKEOFF", "Cancel takeoff", "Runway", {}, [], ac.cleared_takeoff, "No takeoff clearance to cancel"))
			if ac.phase in [P.FINAL, P.ARRIVAL]:
				var ar: String = ac.approach_runway if ac.approach_runway != "" else str(arr[0])
				o.append(_d("LAND", "Cleared to land", "Runway", {"runway": ar}, [], not ac.cleared_land, "Already cleared", true))
				o.append(_d("CONTINUE", "Continue approach", "Runway"))
				o.append(_d("EXIT", "Plan runway exit", "Runway", {"name": ""}, [{"key": "name", "label": "Vacate at", "kind": "choice", "value": "", "options": Airport.exits(ar).map(func(e): return {"value": e.name, "label": e.name, "note": ("%d m" % int(e.dist)) + (", high speed" if e.hs else "")})}]))
				o.append(_d("GO_AROUND", "Go around", "Safety"))
			if ac.phase in [P.VACATING, P.TAXI_IN]:
				o.append(_d("CROSS", "Cross runway 09R/27L", "Runway", {"runway": "09R/27L"}, [], true, "", true))
			if ac.on_ground: o.append(_d("HOLD_POSITION", "Hold position", "Safety"))
			o.append(_d("WIND", "Wind check", "Information"))
			o.append(_d("TRAFFIC", "Traffic information", "Information", {"id": 0}, [{"key": "id", "label": "Traffic", "kind": "choice", "value": 0, "options": Sim.aircraft.filter(func(a): return a != ac and not a.on_ground).slice(0, 6).map(func(a): return {"value": a.id, "label": a.callsign, "note": a.type})}]))
			o.append(_d("CONTACT", "Contact Ground" if ac.on_ground else "Contact Approach", "Handoff", {"pos": &"GND" if ac.on_ground else &"APP"}))
		&"APP":
			o.append(_d("RADAR_CONTACT", "Radar contact", "Information", {}, [], not ac.checked_in, "Already identified", ac.request == &"CHECKIN"))
			o.append(_d("HEADING", "Heading", "Vectors", {"hdg": int(ac.heading), "turn": ""}, [{"key": "hdg", "label": "Heading", "kind": "heading", "options": [], "value": int(ac.heading)}]))
			o.append(_d("ALTITUDE", "Altitude", "Vectors", {"ft": 3000}, [{"key": "ft", "label": "Altitude", "kind": "altitude", "options": [2000, 3000, 4000, 5000, 6000, 8000, 10000].map(func(a): return {"value": a, "label": str(a), "note": ""}), "value": 3000}]))
			o.append(_d("SPEED", "Speed", "Vectors", {"kt": 180}, [{"key": "kt", "label": "Speed", "kind": "speed", "options": [], "value": 180}]))
			o.append(_d("DIRECT", "Direct to a fix", "Vectors", {"fix": "BRYNE"}, [{"key": "fix", "label": "Proceed direct", "kind": "choice", "value": "BRYNE", "options": Airport.FIXES.keys().map(func(k): return {"value": k, "label": k, "note": ""})}]))
			if ac.is_arrival:
				o.append(_d("APPROACH", "Cleared approach", "Approach", {"runway": arr[0], "kind": "ILS"}, [{"key": "runway", "label": "Runway", "kind": "runway", "value": arr[0], "options": Airport.RWY.keys().map(func(k): return {"value": k, "label": k, "note": ""})}, {"key": "kind", "label": "Type", "kind": "choice", "value": "ILS", "options": [{"value": "ILS", "label": "ILS", "note": ""}, {"value": "VIS", "label": "Visual", "note": ""}]}], true, "", true))
				o.append(_d("CANCEL_APPROACH", "Cancel approach", "Approach", {}, [], ac.approach_runway != "", "Not cleared for one"))
			o.append(_d("CONTACT", "Contact Tower" if ac.is_arrival else "Contact Center", "Handoff", {"pos": &"TWR" if ac.is_arrival else &"CTR"}, [], ac.established or not ac.is_arrival, "Not established yet"))
	return o

static func preview(_pos: StringName, ac: Aircraft, cmds: Array) -> String:
	var parts := []
	for c in cmds:
		match c.t:
			"CLEARANCE": parts.append("cleared to %s, %s departure, climb and maintain %d, squawk %s" % [ac.destination, c.sid, c.alt, c.squawk])
			"PUSHBACK": parts.append("push back approved, face %s" % ("east" if c.face == "E" else "west"))
			"TAXI": parts.append("runway %s at %s, taxi via %s" % [c.runway, c.entry, ", ".join(c.get("via", []))])
			"TAXI_GATE": parts.append("taxi to stand %s via %s" % [c.stand, ", ".join(c.get("via", []))])
			"HEADING": parts.append(("turn left heading %03d" if c.turn == "L" else "turn right heading %03d" if c.turn == "R" else "fly heading %03d") % int(c.hdg))
			"ALTITUDE": parts.append("%s and maintain %s" % ["climb" if c.ft > ac.alt() else "descend", _th(int(c.ft))])
			"SPEED": parts.append("resume normal speed" if c.kt < 0 else "maintain %d knots" % c.kt)
			"DIRECT": parts.append("proceed direct %s" % c.fix)
			"APPROACH": parts.append("cleared %s runway %s approach" % ["ILS" if c.kind == "ILS" else "visual", c.runway])
			"LAND": parts.append("runway %s, cleared to land" % c.runway)
			"TAKEOFF": parts.append(("runway %s, " % c.runway) + ("" if c.get("heading", -1) < 0 else "fly heading %03d, " % c.heading) + "cleared for takeoff")
			"LUAW": parts.append("runway %s, line up and wait" % c.runway)
			"CROSS": parts.append("cross runway %s" % c.runway)
			"EXIT": parts.append("vacate at %s" % c.name)
			"GIVE_WAY": parts.append("give way to %s" % c.to)
			"CONTACT": parts.append("contact %s %s" % [Airport.RADIO_NAMES.get(c.pos, c.pos), Airport.FREQ.get(c.pos, "")])
			_: parts.append(String(c.t).to_lower().replace("_", " "))
	return "" if parts.is_empty() else "%s, %s." % [ac.spoken_callsign, ", ".join(parts)]

static func _th(n: int) -> String:
	return "%d,%03d" % [n / 1000, n % 1000] if n >= 1000 else str(n)

## Shows a transmission and a readback on the bus, so the window can be tried without the radio module.
static func pretend_radio(tree: SceneTree, pos: StringName, ac: Aircraft, words: String) -> void:
	var m := {"time": Sim.time, "pos": pos, "freq": Airport.FREQ.get(pos, ""), "from": "ATC", "callsign": ac.callsign, "ac_id": ac.id, "text": words, "spoken": words, "dur": 2.0, "kind": "INSTRUCTION", "player": true, "error": false}
	Bus.radio_message.emit(m); Bus.transmission_started.emit(m)
	await tree.create_timer(1.2).timeout
	Bus.transmission_ended.emit(m)
	var r := m.duplicate(); r.from = "PILOT"; r.player = false; r.kind = "READBACK"
	r.text = words.trim_prefix(ac.spoken_callsign + ", ").trim_suffix(".") + ", " + ac.spoken_callsign + "."
	Bus.radio_message.emit(r)
