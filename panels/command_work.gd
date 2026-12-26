extends "res://panels/command_pick.gd"
## The working half of the screen. It shows one of three pages: what can be said now, the picker of the open blank, or all blanks of
## the instruction at a glance.

const LEAD := ["RADAR_CONTACT", "CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "HEADING", "ALTITUDE", "SPEED", "LUAW", "CONTINUE", "DIRECT", "APPROACH", "EXIT", "CONTACT", "GO_AROUND", "CANCEL_TAKEOFF", "CANCEL_APPROACH", "HOLD_POSITION", "CONTINUE_TAXI", "GIVE_WAY"]
const SMALL := ["TRAFFIC", "WIND", "ROGER", "STANDBY", "SAY_AGAIN", "LIGHT"]
const REQUEST := {&"CLEARANCE": ["CLEARANCE"], &"PUSH": ["PUSHBACK"], &"TAXI": ["TAXI"], &"TAKEOFF": ["TAKEOFF", "LUAW"], &"CROSS": ["CROSS"], &"LANDING": ["LAND", "CONTINUE"], &"TAXI_IN": ["TAXI_GATE"], &"CHECKIN": ["RADAR_CONTACT"], &"HANDOFF": ["CONTACT"], &"STUCK": ["PUSHBACK", "TAXI", "TAXI_GATE"]}
const EXPLAIN := ["CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "LUAW", "APPROACH", "CONTACT"]   ## shown even when impossible, with the reason
const HEAD := 58.0

func page() -> String:
	if panel.ac() == null: return ""
	if brain.pos == &"": return "other"
	if brain.editing == "" or brain.cmd_of(brain.editing).is_empty(): return "list"
	return "pick" if not brain.current_slot().is_empty() else "form"

func sync() -> void: map.visible = page() == "pick" and brain.current_slot().kind == "route"; queue_redraw()

func paint() -> void:
	match page():
		"list": _list()
		"pick": _pick()
		"form": _form()
		"other": _other()

# ------------------------------------------------------------------ what can be said now
func _list() -> void:
	var lead := []; var small := []; var by_t := {}; var a: Aircraft = panel.ac()
	for d in brain.descs: by_t[d.t] = d
	for t in LEAD: if by_t.has(t) and (by_t[t].enabled or t in EXPLAIN): lead.append(by_t[t])
	for t in SMALL: if by_t.has(t): small.append(by_t[t])
	for t in by_t: if not t in LEAD and not t in SMALL and by_t[t].enabled: small.append(by_t[t])
	var asked: Array = REQUEST.get(a.request, []); var lvl: String = brain.help()
	var cols := 3; var rows := ceili(lead.size() / 3.0); var srows := ceili(small.size() / 4.0); var sh := 64.0
	var h := minf((size.y - srows * (sh + GAP) - (rows - 1) * GAP) / maxf(rows, 1.0), 126.0); var w := (size.x - GAP * (cols - 1)) / cols
	for i in lead.size():
		var d: Dictionary = lead[i]; var r := Rect2((i % cols) * (w + GAP), (i / cols) * (h + GAP), w, h); var o := {"fs": 29, "cap": brain.key_of(d.t), "align": UiKit.LEFT, "on": not brain.cmd_of(d.t).is_empty()}
		var warn: String = brain.warning(d)
		if not d.enabled: o.off = str(d.reason); o.erase("cap")
		elif lvl == "trainee" and d.get("primary", false): o.kind = "go"; o.note = "Do this next"
		elif lvl == "controller" and d.t in asked: o.kind = "hint"
		if d.enabled and d.t in ["GO_AROUND", "CANCEL_TAKEOFF"]: o.kind = "danger"; o.note = "Goes out at once"
		if d.enabled and warn != "" and lvl != "expert": o.note = warn; o.note_col = UiKit.WARN
		key("say_" + d.t, r, _name(d), _say.bind(d.t), o)
	var sw := (size.x - GAP * 3.0) / 4.0; var y := size.y - srows * (sh + GAP) + GAP
	for i in small.size():
		var d: Dictionary = small[i]; var o := {"fs": 24, "bold": false, "cap": brain.key_of(d.t), "align": UiKit.LEFT, "on": not brain.cmd_of(d.t).is_empty()}
		if not d.enabled: o.off = ""; o.erase("cap")
		key("say_" + d.t, Rect2((i % 4) * (sw + GAP), y + (i / 4) * (sh + GAP), sw, sh), _name(d), _say.bind(d.t), o)

static func _name(d: Dictionary) -> String:
	return {"RADAR_CONTACT": "Radar contact", "CLEARANCE": "Clearance", "TAXI_GATE": "Taxi to stand", "LAND": "Cleared to land", "TAKEOFF": "Cleared for takeoff", "TRAFFIC": "Traffic", "WIND": "Wind", "DIRECT": "Direct to", "APPROACH": "Cleared approach", "EXIT": "Runway exit", "CONTINUE": "Continue"}.get(d.t, str(d.label))

## Emergencies of the moment go out with one touch: the words are already right.
func _say(t: String) -> void:
	if t in ["GO_AROUND", "CANCEL_TAKEOFF"]:
		brain.stack = []; brain.pick(t); brain.transmit(); return
	brain.pick(t)

# ------------------------------------------------------------------ one blank
func _pick() -> void:
	var s: Dictionary = brain.current_slot(); var c: Dictionary = brain.cmd_of(brain.editing); var lvl: String = brain.help()
	txt(Rect2(4, 0, 420, HEAD - 8), s.label, 32, UiKit.TEXT, UiKit.LEFT, true)
	var x := 4.0 + minf(UiKit.width(s.label, 32, true), 420.0) + 22.0
	if s.optional: txt(Rect2(x, 0, 120, HEAD - 8), "if you like", 22, UiKit.DIM); x += 130.0
	var where := str(s.where); var w := minf(UiKit.width(where, 21) + 46.0, size.x - x - 200.0)
	if w > 80.0:
		UiKit.box(self, Rect2(x, 8, w, 36), Color(UiKit.ACCENT, 0.09), 18, Color(UiKit.ACCENT, 0.35), 1); draw_circle(Vector2(x + 19, 26), 5.0, UiKit.ACCENT, false, 2.0, true); draw_circle(Vector2(x + 19, 26), 1.8, UiKit.ACCENT, true, -1.0, true); txt(Rect2(x + 32, 8, w - 42, 36), where, 21, Color("9bdcf0"))
	arrow_key("prev", Rect2(size.x - 186, 0, 58, 48), 270.0, brain.step_blank.bind(-1)); arrow_key("next", Rect2(size.x - 122, 0, 58, 48), 90.0, brain.step_blank.bind(1))
	key("all", Rect2(size.x - 58, 0, 58, 48), "", brain.overview, {"kind": "plain"})
	for i in 3: draw_line(Vector2(size.x - 41, 16 + i * 8), Vector2(size.x - 17, 16 + i * 8), SOFT, 2.5)
	var y := HEAD
	if lvl == "trainee":
		var why := InstructionBook.why(c, s.key)
		if why != "": txt(Rect2(4, y - 6, size.x - 8, 28), why, 21, SOFT); y += 30.0
	picker(s, Rect2(0, y, size.x, size.y - y))

# ------------------------------------------------------------------ all blanks of one instruction
func _form() -> void:
	var c: Dictionary = brain.cmd_of(brain.editing); var l: Array = brain.slots(c); var lvl: String = brain.help()
	txt(Rect2(4, 0, 600, HEAD - 8), brain.chip_text(c), 32, UiKit.TEXT, UiKit.LEFT, true)
	key("drop", Rect2(size.x - 170, 0, 170, 48), "Take it out", brain.remove.bind(c.t), {"kind": "plain", "fs": 22, "bold": false})
	if l.is_empty():
		txt(Rect2(0, HEAD, size.x, size.y - HEAD - 40), "Nothing to fill in. Ready to send.", 28, SOFT, UiKit.CENTER); return
	var two: bool = l.size() > 4; var cols := 2 if two else 1; var rows := ceili(l.size() / float(cols)); var w := (size.x - GAP * (cols - 1)) / cols; var h := minf((size.y - HEAD - GAP * (rows - 1)) / rows, 104.0)
	for i in l.size():
		var s: Dictionary = l[i]; var r := Rect2((i / rows) * (w + GAP), HEAD + (i % rows) * (h + GAP), w, h); var id: String = "row_" + s.key; var has: bool = c.has(s.key); var hov := hot == id
		surface(r, Color(KEY_HI if hov else KEY, 0.9 if has else 0.5), Color(EDGE, 0.9) if has else Color(UiKit.ACCENT, 0.6))
		var who: String = brain.by(c, s.key); var lw := w * (0.55 if two else 0.36)
		txt(Rect2(r.position.x + 18, r.position.y + (h * 0.5 - 30 if h > 64 else 0.0), lw - 24, 32 if h > 64 else h), s.label, 23, SOFT)
		if h > 64: txt(Rect2(r.position.x + 18, r.position.y + h * 0.5 + 2, lw - 24, 26), s.where if lvl == "trainee" or not has else {"you": "Your choice", "memory": "As before", "game": "From the computer"}.get(who, ""), 20, UiKit.DIM)
		var v := InstructionBook.value_text(s, c.get(s.key)) if has else ("Optional" if s.optional else "Open")
		txt(Rect2(r.position.x + lw, r.position.y, w - lw - 46, h), v, 28, (UiKit.TEXT if who != "game" else Color("c5d6df")) if has else (UiKit.DIM if s.optional else UiKit.ACCENT), UiKit.RIGHT, has)
		UiKit.tri(self, Vector2(r.end.x - 24, r.position.y + h * 0.5), 7.0, 90.0, UiKit.FAINT if not hov else UiKit.ACCENT)
		target(id, r, brain.open_blank.bind(c.t, s.key))

func _other() -> void:
	var a: Aircraft = panel.ac(); surface(Rect2(0, 0, size.x, 220), Color(SURF, 0.6)); var who := UiKit.pos_name(a.controller)
	txt(Rect2(0, 62, size.x, 44), "%s is with %s" % [a.callsign, who], 32, UiKit.TEXT, UiKit.CENTER, true)
	txt(Rect2(0, 112, size.x, 34), "It listens to %s, so you cannot talk to it from here" % Phraseology.frequency_text(str(Airport.FREQ.get(a.controller, ""))), 22, SOFT, UiKit.CENTER)
