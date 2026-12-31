extends "res://panels/work_card.gd"
## The card of Approach (panels/work.gd): what a plane in the air is told are nearly always a turn, a height and a speed, so all three stand here with arrows, and one key says them together.
## A touch on a value itself opens its dial on the radio glass. For a plane that has nothing to be told in the air the card is the usual one.

const FIELDS := [["HEADING", "hdg", 10], ["ALTITUDE", "ft", 1000], ["SPEED", "kt", 10]]
const FW := 208.0
var fields: Array = []                   ## [{t, cap, val, on}]

func _flies(b: Node) -> bool: return _ac != null and not _ac.on_ground and Answers.can(b, "HEADING") and not PanelCommon.sos(_ac) and not Answers.usual(b) in ["CONTACT", "LIGHT"] and b.cmd_of("CONTACT").is_empty()
func _more() -> Variant: return fields
func _more_h(wide: bool) -> float: return 0.0 if fields.is_empty() else 76.0 if wide else 54.0 * fields.size() + 6.0
func _more_w() -> float: return 0.0 if fields.is_empty() else FW * 3.0 + PAD * 4.0

func _other_keys(b: Node) -> void:
	fields = []; parts = []; if not _flies(b): return
	for f: Array in FIELDS: if Answers.can(b, f[0]): fields.append(_field(b, f))
	if b.stack.is_empty(): return
	var n: int = b.stack.size(); var open := []; for c in b.stack: for q in b.open_blanks(c): open.append([str(c.t), str(q.key)])
	var was := keys; keys = [{"id": "say_" + str(b.stack[0].t), "text": Words.first(Words.missing(open[0][0], open[0][1])) if not open.is_empty() else ["Say it", "Say both", "Say all three", "Say all four", "Say all five"][mini(n, 5) - 1], "main": open.is_empty(), "do": _say_it.bind(b, b.stack[0].t), "tell": ""}]
	if Answers.can(b, "APPROACH"): var on: bool = not b.cmd_of("APPROACH").is_empty(); keys.append({"id": "beam", "text": ("Without the beam " if on else "And the beam ") + StripLogic.landing_runway(_ac), "main": false, "do": _beam.bind(b), "tell": ""})
	keys.append({"id": "more", "text": "More", "main": false, "do": func(): b.touches += 1; house.to_radio(), "tell": ""})
	for k in keys: for o in was: if o.id == k.id and o.has("r"): k.r = o.r

func _beam(b: Node) -> void:
	b.touches += 1; if b.cmd_of("APPROACH").is_empty(): b.pick("APPROACH")
	else: b.remove("APPROACH")
const WAY := {"climb": "Up to", "descend": "Down to", "stay": "Stay at", "reduce": "Slow to", "increase": "Speed up to"}   ## the word that will be said, so the card and the call never differ
func _field(b: Node, f: Array) -> Dictionary:
	var c: Dictionary = b.cmd_of(f[0]); var on := c.has(f[1]); var v := float(c[f[1]]) if on else _now(f[0]); var t := ""; var cap := "Turn"
	match f[0]:
		"HEADING": var turn := str(c.get("turn", "")); var left := turn == "L" or turn != "R" and Units.turn(_ac.heading, v) < 0.0; t = ("left " if left else "right ") + Units.hdg3(int(v)) + "\u00b0" if on else Units.hdg3(roundi(v)) + "\u00b0"; cap = "Turn" if on else "Flies"
		"ALTITUDE": t = UiKit.thousands(roundi(v)) + " ft"; cap = WAY.get(str(c.get("way", "")), "Down to" if v < _ac.alt() - 100.0 else "Up to") if on else "Height"
		"SPEED": t = "%d kt" % roundi(v) if v > 0.0 else "as it likes"; cap = WAY.get(str(c.get("way", "")), "Slow to" if v < _ac.ias else "Speed up to") if on else "Speed"
	return {"t": f[0], "key": f[1], "step": f[2], "cap": cap, "val": t, "on": on}
func _now(t: String) -> float:
	match t:
		"HEADING": return _ac.asg_heading if _ac.asg_heading >= 0.0 else _ac.heading
		"ALTITUDE": return _ac.asg_alt if _ac.asg_alt > 0.0 else snappedf(_ac.alt(), 100.0)
	return _ac.asg_speed if _ac.asg_speed > 0.0 else snappedf(_ac.ias, 10.0)

## An arrow: one step more or less. The first touch puts the order into the sentence.
func _step(f: Dictionary, d: int) -> void:
	var b := UiKit.composer(); var v := _now(f.t); b.touches += 1; var c: Dictionary = b.cmd_of(f.t); if c.has(f.key): v = float(c[f.key])
	if c.is_empty(): b._add(b.desc(f.t)); if b.cmd_of(f.t).is_empty(): return
	var n := int(floorf(v / f.step + 0.001) if d < 0 and fmod(v, f.step) > 0.5 else roundf(v / f.step)) * int(f.step) + (0 if d < 0 and fmod(v, f.step) > 0.5 else d * int(f.step))
	n = (posmod(n - 1, 360) + 1) if f.t == "HEADING" else clampi(n, 2000, 17000) if f.t == "ALTITUDE" else clampi(n, 110, 320); b.editing = f.t; b.set_value(f.key, n, false); b.editing_changed.emit(false); fill(); again()
func _dial(f: Dictionary) -> void:
	var b := UiKit.composer(); b.touches += 1; if b.cmd_of(f.t).is_empty(): b._add(b.desc(f.t))
	b.open_blank(f.t, f.key); b.changed(); house.to_radio()

func _paint_more(y: float) -> void:
	parts = []; var w := (size.x - PAD * 2.0 - 9.0 * (fields.size() - 1)) / maxi(fields.size(), 1) if not tall else size.x - PAD * 2.0; var h := 66.0 if not tall else 48.0
	for i in fields.size():
		var f: Dictionary = fields[i]; var r := Rect2(PAD + i * (w + 9.0), y - 2.0, w, h) if not tall else Rect2(PAD, y - 2.0 + i * 54.0, w, h); UiKit.box(self, r, UiKit.BG, Style.RADIUS, UiKit.LINE2, 2)
		UiKit.label(self, Rect2(r.position.x + 14, r.position.y + (2 if not tall else 0), 150, 30 if not tall else h), f.cap, Style.S_NOTE, UiKit.DIM); var x := 14.0 if not tall else 150.0
		UiKit.label(self, Rect2(r.position.x + x, r.position.y + (28 if not tall else 0), w - x - 44, 34 if not tall else h), f.val, Style.S_CARD_TEXT, UiKit.ON if f.on else UiKit.DIM, UiKit.LEFT, f.on)
		var up := Rect2(r.end.x - 48, r.position.y, 48, h * 0.5); var down := Rect2(up.position + Vector2(0, h * 0.5), up.size)
		UiKit.tri(self, up.get_center() + Vector2(0, 3), 8.0, 0.0, UiKit.ON if _hot == "up_" + f.t else UiKit.DIM); UiKit.tri(self, down.get_center() - Vector2(0, 3), 8.0, 180.0, UiKit.ON if _hot == "down_" + f.t else UiKit.DIM)
		parts.append({"id": "up_" + f.t, "r": up, "do": _step.bind(f, 1)}); parts.append({"id": "down_" + f.t, "r": down, "do": _step.bind(f, -1)}); parts.append({"id": "dial_" + f.t, "r": Rect2(r.position, Vector2(w - 48, h)), "do": _dial.bind(f)})
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		for q in parts: if q.id.begins_with("dial_") and q.r.grow_individual(0, 0, 48, 0).has_point(e.position): for f in fields: if q.id == "dial_" + f.t: _step(f, 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1); accept_event(); return
	super(e)
