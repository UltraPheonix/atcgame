extends "res://panels/command_area.gd"
## The title bar (desk, frequency, who is on the air, clean calls in a row, points, clock) and the card of the selected aircraft.

const BAR := 60.0
const P := Aircraft.Phase
const SHORT_POS := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Center"}

func paint() -> void:
	_bar()
	if panel.ac() != null: _card(Rect2(16, 276, size.x - 32, 96))

func _bar() -> void:
	var al := _alert(); var here := Game.is_player(panel.position_id)
	if not al.is_empty():
		var hot_: bool = PanelCommon.is_urgent(al); var on := hot_ and UiKit.blink(1.6)
		draw_rect(Rect2(0, 0, size.x, BAR), Color("8c241b") if on else (Color("571d18") if hot_ else Color("3a2c0e")))
		txt(Rect2(20, 0, size.x - 260, BAR), str(al.get("text", "")), 26, Color("ffe9e5"), UiKit.LEFT, true)
		var who := PanelCommon.alert_aircraft(al)
		if not who.is_empty(): target("alert", Rect2(0, 0, size.x - 230, BAR), panel.choose.bind(who[0]))
	else:
		draw_rect(Rect2(0, 0, size.x, BAR), Color("0a151e"))
		var n := UiKit.pos_name(panel.position_id); txt(Rect2(20, 0, 250, BAR), n, 28, UiKit.TEXT, UiKit.LEFT, true)
		var x := 20.0 + minf(UiKit.width(n, 28, true), 250.0) + 18.0
		txt(Rect2(x, 0, 110, BAR), Phraseology.frequency_text(str(Airport.FREQ.get(panel.position_id, ""))), 26, UiKit.ACCENT if here else UiKit.DIM, UiKit.LEFT, false, true); x += 112.0
		var m: Dictionary = brain.on_air(panel.position_id); var c := Vector2(x + 12, BAR * 0.5)
		draw_circle(c, 7.0, (UiKit.GOOD if m.get("from") == "ATC" else UiKit.WARN) if not m.is_empty() else Color("22333f"), true, -1.0, true)
		var dead := PanelCommon.radio_fault(panel.position_id)
		if dead != "": txt(Rect2(x + 28, 0, 300, BAR), "Radio dead", 22, UiKit.ALERT)
		elif not m.is_empty(): txt(Rect2(x + 28, 0, 270, BAR), "You" if m.get("player", false) else (str(m.get("callsign", "")) if m.get("from") == "PILOT" else "Computer"), 22, UiKit.TEXT)
		else: txt(Rect2(x + 28, 0, 270, BAR), "Quiet" if here else "Worked by the computer", 22, UiKit.DIM)
	# clean calls in a row: ten small lamps, then the points of the shift
	var x1 := size.x - 20.0; txt(Rect2(x1 - 90, 0, 90, BAR), UiKit.clock(), 26, UiKit.TEXT, UiKit.RIGHT)
	if here and al.is_empty():
		var pts := int(Sim.score.get("points", 0)); txt(Rect2(x1 - 200, 0, 92, BAR), PanelCommon.thousands(pts) if pts >= 0 else str(pts), 22, SOFT, UiKit.RIGHT, false, true)
		for i in 10:
			var lit: bool = i < brain.streak
			UiKit.box(self, Rect2(x1 - 328 + i * 11.0, BAR * 0.5 - 8, 6, 16), (UiKit.GOOD if brain.streak < 10 else Color("8df0b4")) if lit else Color("1a2a35"), 2)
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
	txt(Rect2(r.position + Vector2(30, 58), Vector2(270, 28)), AircraftTypes.get_type(a.type).name + (", heavy" if a.wake() in ["H", "J"] else ""), 20, SOFT)
	var facts := _facts(a); var x := r.position.x + 300.0; var room := r.size.x - 300.0 - 140.0; var need := []; var sum := 0.0
	for f in facts: need.append(maxf(maxf(UiKit.width(f[0], 20), UiKit.width(f[1], 26)), 60.0) + 26.0); sum += need[-1]
	for i in facts.size(): # wide facts take from the narrow ones
		var w: float = need[i] * minf(1.0, room / sum) + maxf(0.0, room - sum) / facts.size()
		draw_line(Vector2(x - 12, r.position.y + 18), Vector2(x - 12, r.end.y - 18), UiKit.LINE, 1.0)
		txt(Rect2(x, r.position.y + 12, w - 22, 26), facts[i][0], 20, UiKit.DIM); txt(Rect2(x, r.position.y + 42, w - 22, 38), facts[i][1], 26, UiKit.TEXT); x += w
	var right := Rect2(r.end.x - 142, r.position.y, 126, r.size.y)
	if a.emergency != "": txt(Rect2(right.position + Vector2(-20, 14), Vector2(146, 30)), "Emergency", 24, UiKit.ALERT, UiKit.RIGHT, true)
	if brain.pos == &"": txt(Rect2(right.position + Vector2(-20, 50), Vector2(146, 30)), "With " + SHORT_POS.get(a.controller, "nobody") if a.controller != panel.position_id else "Computer", 20, UiKit.WARN, UiKit.RIGHT)
	elif a.request != &"":
		var t := PanelCommon.waited(a); txt(Rect2(right.position + Vector2(0, 12), Vector2(126, 26)), "Waiting", 20, UiKit.DIM, UiKit.RIGHT); txt(Rect2(right.position + Vector2(0, 40), Vector2(126, 42)), UiKit.mmss(t), 34, PanelCommon.wait_color(t), UiKit.RIGHT, false, true)
	elif brain.pos != panel.position_id: txt(Rect2(right.position + Vector2(-20, 50), Vector2(146, 30)), "On " + SHORT_POS.get(brain.pos, ""), 20, UiKit.ACCENT, UiKit.RIGHT)

## What the tower's computer has on this flight: three short facts for the phase it is in.
func _facts(a: Aircraft) -> Array:
	var alt := PanelCommon.alt_text(maxf(a.alt(), 0.0)) + " ft"; var app := (str(InstructionBook.APPROACH.get(a.approach_kind, a.approach_kind)) + " " + a.approach_runway).strip_edges()
	match a.phase:
		P.FINAL: return [["Cleared to land" if a.cleared_land else "On approach", app.substr(0, 1).to_upper() + app.substr(1)], ["To the runway", "%.1f nm" % maxf(0.0, PanelCommon.final_nm(a))], ["Speed", "%d kt" % roundi(a.gs)]]
		P.ARRIVAL, P.GO_AROUND: return [["Altitude", alt], ["Heading", Units.hdg3(a.heading)], ["Speed", "%d kt" % roundi(a.ias)]]
		P.CLIMB: return [["Altitude", alt], ["Heading", Units.hdg3(a.heading)], ["Departure", a.sid if a.sid != "" else a.fix]]
		P.PARKED, P.PUSHBACK: return [["Stand", a.stand], ["To", a.dest_name if a.dest_name != "" else a.destination], ["Runway", a.assigned_runway if a.assigned_runway != "" else "Not given"]]
		P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP, P.TAKEOFF_ROLL:
			var at := Phraseology.hold_point(a); return [["Runway", a.assigned_runway], ["Position", ("At " + at) if at != "" and a.phase == P.HOLD_SHORT else str(a.phase_name())], ["Departure", a.sid if a.sid != "" else a.fix]]
		P.TAXI_IN, P.VACATING, P.LANDING_ROLL:
			var at := Phraseology.hold_point(a); return [["Stand", a.stand if a.stand != "" else "None yet"], ["Position", ("At " + at) if at != "" else str(a.phase_name())], ["From", a.approach_runway if a.approach_runway != "" else "The runway"]]
	return [["State", str(a.phase_name())]]

func lively() -> bool: return not _alert().is_empty() and panel.awake()
