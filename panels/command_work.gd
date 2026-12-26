extends "res://panels/command_pick.gd"
## The working half of the screen. It shows one of three pages: what can be said now, the picker of the open blank, or all blanks of
## the instruction at a glance.

const LEAD := ["RADAR_CONTACT", "CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "HEADING", "ALTITUDE", "SPEED", "LUAW", "CONTINUE", "DIRECT", "APPROACH", "EXIT", "CONTACT", "GO_AROUND", "CANCEL_TAKEOFF", "CANCEL_APPROACH", "HOLD_POSITION", "CONTINUE_TAXI", "GIVE_WAY"]
const SMALL := ["TRAFFIC", "WIND", "ROGER", "STANDBY", "SAY_AGAIN", "LIGHT"]
const REQUEST := {&"CLEARANCE": ["CLEARANCE"], &"PUSH": ["PUSHBACK"], &"TAXI": ["TAXI"], &"TAKEOFF": ["TAKEOFF", "LUAW"], &"CROSS": ["CROSS"], &"LANDING": ["LAND", "CONTINUE"], &"TAXI_IN": ["TAXI_GATE"], &"CHECKIN": ["RADAR_CONTACT"], &"HANDOFF": ["CONTACT"], &"STUCK": ["PUSHBACK", "TAXI", "TAXI_GATE"]}
const EXPLAIN := ["CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "LUAW", "APPROACH", "CONTACT"]   ## shown even when impossible, with the reason
const HEAD := 60.0
## What an instruction does, in a few plain words (beginners see it on the keys)
const DOES := {"RADAR_CONTACT": "Tells it that you see it", "CLEARANCE": "Gives it the route and height", "PUSHBACK": "Lets it leave its stand", "TAXI": "Sends it to the runway", "TAXI_GATE": "Sends it to its stand", "CROSS": "Lets it cross the runway",
	"LAND": "Lets it land", "TAKEOFF": "Lets it take off now", "LUAW": "It waits on the runway", "CONTINUE": "Keeps coming, may not land yet", "HEADING": "Turns it", "ALTITUDE": "Lets it climb or go down", "SPEED": "Faster or slower", "DIRECT": "Straight to a point on the map",
	"APPROACH": "Lets it fly in along the beam", "EXIT": "Where it leaves the runway", "CONTACT": "Sends it to the next desk", "HOLD_POSITION": "Stops it", "CONTINUE_TAXI": "Lets it go on", "GIVE_WAY": "Lets another plane go first", "TRAFFIC": "Tells it who is near",
	"WIND": "Tells it the wind", "ROGER": "I heard you", "STANDBY": "Wait a moment", "SAY_AGAIN": "I did not hear you", "LIGHT": "Light signal, without radio", "CANCEL_APPROACH": "Stops the approach"}
var _more := false                       ## the page with the rare and the impossible things
var _more_for := -1

func page() -> String:
	if panel.ac() == null: return ""
	if not panel.mine(): return "other"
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
	var lead := []; var rest := []; var by_t := {}; var a: Aircraft = panel.ac(); var lvl: String = brain.help(); var first := {}
	if a.id != _more_for: _more_for = a.id; _more = false
	for d in brain.descs: by_t[d.t] = d
	for t in LEAD: if by_t.has(t): if by_t[t].enabled: lead.append(by_t[t])
	for t in SMALL: if by_t.has(t) and by_t[t].enabled: rest.append(by_t[t])
	for t in by_t: if not t in LEAD and not t in SMALL and by_t[t].enabled: rest.append(by_t[t])
	for t in EXPLAIN: if by_t.has(t) and not by_t[t].enabled: rest.append(by_t[t])
	if lvl == "trainee": for d in lead: if d.get("primary", false) and brain.cmd_of(d.t).is_empty(): first = d; break
	if lead.is_empty(): lead = rest; rest = []
	elif _more: lead = rest; first = {}
	elif rest.size() == 1 and rest[0].enabled: lead.append(rest[0]); rest = []
	if not first.is_empty(): lead.erase(first)
	var asked: Array = REQUEST.get(a.request, []); var y := 0.0; var n := lead.size() + (1 if not rest.is_empty() else 0); var rows := ceili(n / 2.0); var top := 0.0
	if not first.is_empty(): top = 140.0
	var h := minf((size.y - (top + GAP if top > 0.0 else 0.0) - (rows - 1) * GAP) / maxf(rows, 1.0), 104.0); var w := (size.x - GAP) * 0.5
	if not first.is_empty(): _say_key(first, Rect2(0, 0, size.x, top), {"kind": "go", "fs": 46}, lvl); y = top + GAP
	for i in lead.size():
		var d: Dictionary = lead[i]; var o := {"fs": 32, "align": UiKit.LEFT}
		if lvl == "controller" and d.t in asked: o.kind = "hint"
		_say_key(d, Rect2((i % 2) * (w + GAP), y + (i / 2) * (h + GAP), w, h), o, lvl)
	if not rest.is_empty():
		var i := lead.size(); key("more", Rect2((i % 2) * (w + GAP), y + (i / 2) * (h + GAP), w, h), "Back" if _more else "More", func(): _more = not _more; queue_redraw(), {"kind": "plain", "fs": 32, "align": UiKit.LEFT})

func _say_key(d: Dictionary, r: Rect2, o: Dictionary, lvl: String) -> void:
	var warn: String = brain.warning(d); o.cap = brain.key_of(d.t); o.on = not brain.cmd_of(d.t).is_empty()
	if lvl == "trainee" and r.size.y > 78.0: o.note = DOES.get(d.t, "")
	if not d.enabled: o.off = str(d.reason); o.erase("cap")
	if d.enabled and d.t in ["GO_AROUND", "CANCEL_TAKEOFF"]: o.kind = "danger"; o.note = "Goes out at once"
	if d.enabled and warn != "" and lvl != "expert": o.note = warn; o.note_col = UiKit.WARN
	key("say_" + d.t, r, _name(d), _say.bind(d.t), o)

static func _name(d: Dictionary) -> String:
	return {"RADAR_CONTACT": "Radar contact", "CLEARANCE": "Clearance", "TAXI_GATE": "Taxi to stand", "LAND": "Cleared to land", "TAKEOFF": "Cleared for takeoff", "TRAFFIC": "Traffic", "WIND": "Wind", "DIRECT": "Direct to", "APPROACH": "Cleared approach", "EXIT": "Runway exit", "CONTINUE": "Continue"}.get(d.t, str(d.label))

## Emergencies of the moment go out with one touch: the words are already right.
func _say(t: String) -> void:
	if t in ["GO_AROUND", "CANCEL_TAKEOFF"]:
		brain.stack = []; brain.pick(t); brain.transmit(); return
	_more = false; brain.pick(t)

# ------------------------------------------------------------------ one blank
func _pick() -> void:
	var s: Dictionary = brain.current_slot(); var c: Dictionary = brain.cmd_of(brain.editing); var lvl: String = brain.help()
	txt(Rect2(4, 0, 420, HEAD - 8), s.label, 32, UiKit.TEXT, UiKit.LEFT, true)
	var x := 4.0 + minf(UiKit.width(s.label, 32, true), 420.0) + 22.0
	if s.optional: txt(Rect2(x, 0, 120, HEAD - 8), "if you like", 24, UiKit.DIM); x += 130.0
	var where := str(s.where); var w := minf(UiKit.width(where, 24) + 46.0, size.x - x - 200.0)
	if w > 80.0:
		UiKit.box(self, Rect2(x, 8, w, 36), Color(UiKit.ACCENT, 0.09), 18, Color(UiKit.ACCENT, 0.35), 1); draw_circle(Vector2(x + 19, 26), 5.0, UiKit.ACCENT, false, 2.0, true); draw_circle(Vector2(x + 19, 26), 1.8, UiKit.ACCENT, true, -1.0, true); txt(Rect2(x + 32, 8, w - 42, 36), where, 24, Color("9bdcf0"))
	arrow_key("prev", Rect2(size.x - 186, 0, 58, 48), 270.0, brain.step_blank.bind(-1)); arrow_key("next", Rect2(size.x - 122, 0, 58, 48), 90.0, brain.step_blank.bind(1))
	key("all", Rect2(size.x - 58, 0, 58, 48), "", brain.overview, {"kind": "plain"})
	for i in 3: draw_line(Vector2(size.x - 41, 16 + i * 8), Vector2(size.x - 17, 16 + i * 8), SOFT, 2.5)
	var y := HEAD
	if lvl == "trainee":
		var why := InstructionBook.why(c, s.key)
		if why != "": txt(Rect2(4, y - 6, size.x - 8, 34), why, 25, SOFT); y += 36.0
	picker(s, Rect2(0, y, size.x, size.y - y))

# ------------------------------------------------------------------ all blanks of one instruction
func _form() -> void:
	var c: Dictionary = brain.cmd_of(brain.editing); var l: Array = brain.slots(c); var lvl: String = brain.help()
	txt(Rect2(4, 0, 600, HEAD - 8), brain.chip_text(c), 32, UiKit.TEXT, UiKit.LEFT, true)
	key("drop", Rect2(size.x - 170, 0, 170, 48), "Remove", brain.remove.bind(c.t), {"kind": "plain", "fs": 24, "bold": false})
	if l.is_empty():
		txt(Rect2(0, HEAD, size.x, size.y - HEAD - 40), "Nothing to fill in. Ready to send.", 28, SOFT, UiKit.CENTER); return
	var two: bool = l.size() > 4; var cols := 2 if two else 1; var rows := ceili(l.size() / float(cols)); var w := (size.x - GAP * (cols - 1)) / cols; var h := minf((size.y - HEAD - GAP * (rows - 1)) / rows, 104.0)
	for i in l.size():
		var s: Dictionary = l[i]; var r := Rect2((i / rows) * (w + GAP), HEAD + (i % rows) * (h + GAP), w, h); var id: String = "row_" + s.key; var has: bool = c.has(s.key); var hov := hot == id
		surface(r, Color(KEY_HI if hov else KEY, 0.9 if has else 0.5), Color(EDGE, 0.9) if has else Color(UiKit.ACCENT, 0.6))
		var who: String = brain.by(c, s.key); var sub: bool = h > 76.0 and not has and lvl == "trainee" and not two and str(s.where) != "Your decision"
		var v := InstructionBook.value_text(s, c.get(s.key)) if has else ("Optional" if s.optional else "Open")
		var name_: String = {"Minutes after departure": "Minutes", "Traffic on the runway": "On the runway", "Departure frequency": "Frequency"}.get(s.label, s.label) if two else str(s.label)
		var lw := clampf(52.0 + UiKit.width(name_, 27) + 14.0, w * 0.36, w - 46.0 - minf(UiKit.width(v, 32, has) + 4.0, w * 0.46))
		if has: UiKit.tick(self, Vector2(r.position.x + 28, r.position.y + h * 0.5), 9.0, UiKit.GOOD if who != "game" else Color("6f93a5"), 4.0)
		else: draw_circle(Vector2(r.position.x + 28, r.position.y + h * 0.5), 9.0, UiKit.ACCENT if not s.optional else UiKit.FAINT, false, 3.0, true)
		txt(Rect2(r.position.x + 52, r.position.y + (h * 0.5 - 34 if sub else 0.0), lw - 54, 34 if sub else h), name_, 27, SOFT)
		if sub: txt(Rect2(r.position.x + 52, r.position.y + h * 0.5 + 2, lw - 56, 30), "See: " + str(s.where), 24, UiKit.DIM)
		txt(Rect2(r.position.x + lw, r.position.y, w - lw - 46, h), v, 32, UiKit.TEXT if has else (UiKit.DIM if s.optional else UiKit.ACCENT), UiKit.RIGHT, has)
		UiKit.tri(self, Vector2(r.end.x - 24, r.position.y + h * 0.5), 7.0, 90.0, UiKit.FAINT if not hov else UiKit.ACCENT)
		target(id, r, brain.open_blank.bind(c.t, s.key))

## The selected plane is not on this frequency (the guide on top says where it is): no orders, only the way back to the own callers.
func _other() -> void:
	var a: Aircraft = panel.ac(); var r := Rect2(0, 0, size.x, 300); var name_: String = SHORT_POS.get(a.controller, ""); surface(r, Color(SURF, 0.6))
	var n: int = panel.rail.list.filter(func(x): return x.calling).size(); var here := Game.is_player(panel.position_id)
	var why := "The computer works this desk" if a.controller == panel.position_id else ("Only %s can talk to it" % name_ if name_ != "" else "You can talk to it once it calls you")
	txt(Rect2(20, 34, r.size.x - 40, 48), why, 36, UiKit.TEXT, UiKit.CENTER)
	if a.controller != panel.position_id and name_ != "": txt(Rect2(20, 84, r.size.x - 40, 38), "You work that desk too. Its orders are on the %s desk" % name_ if Game.is_player(a.controller) else ("It has left your airspace" if a.controller == &"CTR" else "The computer works that desk"), 26, SOFT, UiKit.CENTER)
	key("back", Rect2(20, 150, r.size.x - 40, 120), "Back to your planes" if here else "Close", func(): Game.select(null), {"kind": "go", "fs": 42, "note": ("Nobody is waiting for you" if n == 0 else ("%s waiting for you" % (many(n, "plane") + (" is" if n == 1 else " are")))) if here else ""})
