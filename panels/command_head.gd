extends "res://panels/command_area.gd"
## The title bar (desk, frequency, who is on the air, clock), the guide that says what to do next, and the card of the selected aircraft.

const BAR := 60.0
const P := Aircraft.Phase

func paint() -> void:
	_bar(); _guide(Rect2(16, 68, size.x - 32, 62))
	if panel.ac() != null: _card(Rect2(16, 240, size.x - 32, 98))

## Which of the three steps the player is at, and what to do now in one short sentence.
func guide() -> Array:
	var a: Aircraft = panel.ac(); var here := Game.is_player(panel.position_id)
	if PanelCommon.radio_fault(panel.position_id) != "" and here: return [0, _way_out(), UiKit.ALERT]
	if a == null:
		if not here: return [0, "You are not working this desk", SOFT]
		if panel.rail.list.is_empty(): return [1, "Wait for the next call", SOFT]
		return [1, "Touch Answer" if panel.rail.list[0].calling else "Touch a plane to talk to it", UiKit.ACCENT]
	if not panel.mine(): return [0, whereabouts(a) if a.controller != panel.position_id else "The computer talks to " + a.callsign, UiKit.TEXT]
	if not brain.stack.is_empty():
		var n: int = brain.open_count()
		if n == 0: return [3, "Read it. All right? Touch Transmit", UiKit.GOOD]
		var s: Dictionary = brain.current_slot(); return [2, "Fill in: %s" % str(s.label).to_lower() if not s.is_empty() else "Fill in the %d open blank%s" % [n, "" if n == 1 else "s"], UiKit.ACCENT]
	if brain.wants_repeat(): return [3, "The pilot did not hear it. Touch Repeat", UiKit.WARN]
	if not brain.reply().is_empty() and brain.reply().wait: return [3, "Sent. Listen for the answer", SOFT]
	if brain.can_correct(): return [3, "Did the pilot repeat it right? If not, touch Correct", UiKit.WARN]
	return [2, "Choose what to say", UiKit.ACCENT] if a.request != &"" or a.emergency != "" else [2, "Nothing asked. Say something, or close", SOFT]

## The radio of this desk is dead: does the other one still work?
func _way_out() -> String:
	var b: Building = Game.building; var main: bool = str(b.radio_sel.get(panel.position_id, "MAIN")) == "MAIN"; var c := "radio_stby" if main else "radio_main"
	if not b.live(c) or b.faults.has(c) or not main and b.server_for("voice") == "": return "Both radios are dead"
	return "The radio is dead. Change to the %s radio" % ("standby" if main else "main")

func _guide(r: Rect2) -> void:
	var g := guide(); var step: int = g[0]; var x := r.position.x + 28.0; var y := r.get_center().y; var col: Color = g[2]
	for i in 3:
		var n := i + 1; var c := Vector2(x + i * 58.0, y); var done := n < step
		if i > 0: draw_line(c - Vector2(37, 0), c - Vector2(21, 0), UiKit.GOOD if n <= step else EDGE, 3.0)
		draw_circle(c, 20.0, col if n == step else (Color("1d4a33") if done else Color("142430")), true, -1.0, true)
		if done: UiKit.tick(self, c, 8.0, UiKit.GOOD, 4.0)
		else: txt(Rect2(c - Vector2(20, 20), Vector2(40, 40)), str(n), 26, Color("06131b") if n == step else UiKit.DIM, UiKit.CENTER, true)
	txt(Rect2(x + 158, r.position.y, r.end.x - x - 158, r.size.y), g[1], 34, UiKit.TEXT if step > 0 else col, UiKit.LEFT, true)

func _bar() -> void:
	var al := _alert(); var here := Game.is_player(panel.position_id)
	if not al.is_empty():
		var hot_: bool = PanelCommon.is_urgent(al); var on := hot_ and UiKit.blink(1.6)
		draw_rect(Rect2(0, 0, size.x, BAR), Color("8c241b") if on else (Color("571d18") if hot_ else Color("3a2c0e")))
		var w := size.x - 190.0; var said := str(al.get("text", "")); var lines := [said] if UiKit.width(said, 24, true) <= w else Array(UiKit.wrap(said, w, 24, true))
		for i in lines.size(): txt(Rect2(20, (BAR - lines.size() * 28.0) * 0.5 + i * 28.0, w, 28), lines[i], 26 if lines.size() == 1 else 24, Color("ffe9e5"), UiKit.LEFT, true)
		var who := PanelCommon.alert_aircraft(al)
		if not who.is_empty(): target("alert", Rect2(0, 0, size.x - 160, BAR), panel.choose.bind(who[0]))
	else:
		draw_rect(Rect2(0, 0, size.x, BAR), Color("0a151e"))
		var n := UiKit.pos_name(panel.position_id); txt(Rect2(20, 0, 250, BAR), n, 28, UiKit.TEXT, UiKit.LEFT, true)
		var x := 20.0 + minf(UiKit.width(n, 28, true), 250.0) + 18.0
		var freq := str(Airport.FREQ.get(panel.position_id, "")); txt(Rect2(x, 0, 130, BAR), freq, 26, UiKit.ACCENT if here else UiKit.DIM); x += UiKit.width(freq, 26) + 16.0
		var m: Dictionary = brain.on_air(panel.position_id); var c := Vector2(x + 12, BAR * 0.5)
		draw_circle(c, 7.0, (UiKit.GOOD if m.get("from") == "ATC" else UiKit.WARN) if not m.is_empty() else Color("22333f"), true, -1.0, true)
		var dead := PanelCommon.radio_fault(panel.position_id)
		if dead != "": txt(Rect2(x + 28, 0, 300, BAR), "Radio dead", 26, UiKit.ALERT)
		elif not m.is_empty(): txt(Rect2(x + 28, 0, 330, BAR), "You" if m.get("player", false) else (str(m.get("callsign", "")) if m.get("from") == "PILOT" else "Computer"), 26, UiKit.TEXT)
		else: txt(Rect2(x + 28, 0, 330, BAR), "Quiet" if here else "Computer", 26, UiKit.DIM)
	txt(Rect2(size.x - 130, 0, 110, BAR), UiKit.clock(), 30, UiKit.TEXT, UiKit.RIGHT)
	draw_line(Vector2(0, BAR), Vector2(size.x, BAR), UiKit.LINE, 2.0)

func _alert() -> Dictionary:
	var best := {}
	for a in Sim.alerts.values():
		if not PanelCommon.is_urgent(a): continue
		var mine: bool = PanelCommon.alert_aircraft(a).any(func(q): return Game.is_player(q.controller))
		if mine and (best.is_empty() or float(a.get("time", 0.0)) > float(best.get("time", 0.0))): best = a
	return best

func _card(r: Rect2) -> void:
	var a: Aircraft = panel.ac(); surface(r); UiKit.box(self, Rect2(r.position + Vector2(10, 14), Vector2(6, r.size.y - 28)), UiKit.ac_color(a), 3)
	txt(Rect2(r.position + Vector2(30, 8), Vector2(250, 50)), a.callsign, 42, UiKit.TEXT, UiKit.LEFT, true)
	txt(Rect2(r.position + Vector2(30, 58), Vector2(290, 32)), _type_name(a), 24, SOFT)
	var facts := _facts(a); var x := r.position.x + 330.0; var room := r.size.x - 330.0 - 130.0; var need := []; var sum := 0.0
	for f in facts: need.append(maxf(maxf(UiKit.width(f[0], 24), UiKit.width(f[1], 30)), 60.0) + 26.0); sum += need[-1]
	while sum > room + 1.0: # only the widest fact gives way
		var m := need.find(need.max()); need[m] -= minf(sum - room, 12.0); sum = need.reduce(func(q, v): return q + v, 0.0)
	for i in facts.size():
		var w: float = need[i] + maxf(0.0, room - sum) / facts.size()
		draw_line(Vector2(x - 12, r.position.y + 18), Vector2(x - 12, r.end.y - 18), UiKit.LINE, 1.0)
		txt(Rect2(x, r.position.y + 12, w - 22, 30), facts[i][0], 24, UiKit.DIM); txt(Rect2(x, r.position.y + 44, w - 22, 42), facts[i][1], 30, UiKit.TEXT); x += w
	var right := Rect2(r.end.x - 142, r.position.y, 126, r.size.y)
	if a.emergency != "": txt(Rect2(right.position + Vector2(-20, 14), Vector2(146, 30)), "Emergency", 26, UiKit.ALERT, UiKit.RIGHT, true)
	if panel.mine() and a.request != &"":
		var t := PanelCommon.waited(a); txt(Rect2(right.position + Vector2(0, 12), Vector2(126, 26)), "Waiting", 24, UiKit.DIM, UiKit.RIGHT); txt(Rect2(right.position + Vector2(0, 40), Vector2(126, 42)), UiKit.mmss(t), 34, PanelCommon.wait_color(t), UiKit.RIGHT)

static func _type_name(a: Aircraft) -> String:
	var n: String = AircraftTypes.get_type(a.type).name + (", heavy" if a.wake() in ["H", "J"] else "")
	return n.trim_prefix("Boeing ").trim_prefix("Airbus ") if n.length() > 20 else n

## What the tower's computer has on this flight: three short facts for the phase it is in.
func _facts(a: Aircraft) -> Array:
	var alt := feet(a.alt()); var app := (str(InstructionBook.APPROACH.get(a.approach_kind, a.approach_kind)) + " " + a.approach_runway).strip_edges()
	match a.phase:
		P.FINAL: return [["Cleared" if a.cleared_land else "On approach", app.substr(0, 1).to_upper() + app.substr(1)], ["To the runway", "%.1f nm" % maxf(0.0, PanelCommon.final_nm(a))], ["Speed", "%d kt" % roundi(a.gs)]]
		P.ARRIVAL, P.GO_AROUND: return [["Altitude", alt], ["Heading", Units.hdg3(a.heading)], ["Speed", "%d kt" % roundi(a.ias)]]
		P.CLIMB: return [["Altitude", alt], ["Heading", Units.hdg3(a.heading)], ["Departure", a.sid if a.sid != "" else a.fix]]
		P.PARKED, P.PUSHBACK: return [["Stand", a.stand], ["To", PanelCommon.city(a.destination, a.dest_name if a.dest_name != "" else a.destination)], ["Runway", a.assigned_runway if a.assigned_runway != "" else "Not given"]]
		P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP, P.TAKEOFF_ROLL:
			var at := Phraseology.hold_point(a); return [["Runway", a.assigned_runway], ["Position", ("At " + at) if at != "" and a.phase == P.HOLD_SHORT else str(a.phase_name())], ["Departure", a.sid if a.sid != "" else a.fix]]
		P.TAXI_IN, P.VACATING, P.LANDING_ROLL:
			var at := Phraseology.hold_point(a); return [["Stand", a.stand if a.stand != "" else "None yet"], ["Position", ("At " + at) if at != "" else str(a.phase_name())], ["From", a.approach_runway if a.approach_runway != "" else "The runway"]]
	return [["State", str(a.phase_name())]]

func lively() -> bool: return not _alert().is_empty() and panel.awake()
