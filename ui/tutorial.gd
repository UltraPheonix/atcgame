extends Control
## The guided first shift at the Tower desk. The player starts in the chair, the first plane calls within seconds (sim/first_shift.gd), and one card in the corner always
## names the ONE thing to do next: the plane, the order, the key. The cards follow what really happens at the airport: who needs something comes first, looking round the
## tower fills the quiet moments. A thing done twice loses its key names: from then on the card only says who waits. Nobody can fail here: a landing that the player did
## not clear in time is cleared by the supervisor, and the next one is another chance.

const P := Aircraft.Phase
const Talk := preload("res://panels/command_page.gd")      ## an order is called here what it is called on the screen
const LESSONS := ["land", "takeoff", "away", "cross", "ground", "look", "lean", "walk"]
const TITLE := {"land": "Let it land", "takeoff": "Send one into the air", "away": "Hand it on to Approach", "cross": "Bring it across the runway", "ground": "Hand it on to Ground",
	"look": "Look around", "lean": "Look closer", "walk": "Stretch your legs"}
const METAL := {"LAND": "Land", "TAKEOFF": "Take-off", "LUAW": "Line up", "CROSS": "Cross", "CONTACT": "Hand off", "GO_AROUND": "Break off"}      ## engraved under the radio screen
const RESCUE_NM := 1.4             ## this close to the runway without a clearance: the supervisor helps
const HELP := 2                    ## so often the card names the keys

var learnt := {}                   ## lesson -> how often the player has done it
var card_now := {}                 ## what the card says: {lesson, kind, title, body, key, act, more, ac, t}
var card := Rect2()                ## where it was last drawn; the hud keeps its own texts out of it
var t := 0.0
var _said := {}                    ## aircraft id + order that the player has sent and nobody has carried out yet
var _task := {}
var _next := 0.0
var _yaw := INF; var _turned := 0.0; var _stood := Vector3.INF; var _up := false
var _landed: Aircraft = null
var _helped := ""                  ## the supervisor did it: a word about that, until _helped_t
var _helped_t := 0.0
var _praise := ""; var _praise_t := 0.0
var _end := -1.0
var _brain: Node = null

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; theme = UiKit.theme()
	Bus.command_executed.connect(_on_command)
	Bus.player_focus_changed.connect(func(id: Variant) -> void: if str(id) != "": _learn("lean"))
	Bus.phase_changed.connect(func(ac: Aircraft, _o: int, n: int) -> void: if n == P.LANDING_ROLL and _landed == null: _landed = ac)

func _exit_tree() -> void: if is_instance_valid(_brain): _brain.first = null

func start(_id: String) -> void:
	t = 0.0; learnt.clear(); FirstShift.stage(Sim.traffic); _sit.call_deferred()

## In the chair from the first moment, in front of the screens and the runways.
func _sit() -> void:
	var p: Object = Game.player; var tw: Object = Game.tower
	if not is_instance_valid(p) or not is_instance_valid(tw) or not p.has_method("sit") or not tw.chairs.has(&"TWR"): return
	p._told = true; p._place(tw.seat_transform(&"TWR", true)); p.sit(tw.chairs[&"TWR"])

func brain() -> Node:
	if not is_instance_valid(_brain):
		_brain = UiKit.composer(); if _brain != null: _brain.graded.connect(func(r: Dictionary) -> void: for q in r.get("types", []): _said["%d %s" % [r.ac.id, q]] = Sim.time)
	return _brain

func _back() -> void: _up = false; _stood = Vector3.INF; _learn("walk")

func _learn(l: String) -> void:
	learnt[l] = int(learnt.get(l, 0)) + 1
	if learnt[l] == 1: _praise = l; _praise_t = 2.2; Bus.ui_sound.emit("confirm")

## Only what the player said himself counts: the other desks and the supervisor give orders as well.
func _on_command(ac: Aircraft, cmd: Dictionary) -> void:
	var k := "%d %s" % [ac.id, cmd.t]
	if not _said.has(k): return
	_said.erase(k); var l := _lesson(ac, str(cmd.t)); if l != "": _learn(l)

static func _lesson(ac: Aircraft, order: String) -> String:
	if order == "CONTACT": return "ground" if ac.is_arrival else "away"
	return {"LAND": "land", "TAKEOFF": "takeoff", "LUAW": "", "CROSS": "cross"}.get(order, "")

# ------------------------------------------------------------------ what is to be done
## The next sensible order at this desk, from the same head that runs the desks of the colleagues: {ac, t} or {}.
func task() -> Dictionary:
	var b := brain()      # somebody is already picked for this: finish that first, as long as it is still right
	if b != null and not _task.is_empty() and Game.selected == _task.ac and b.ac == _task.ac and not _said.has("%d %s" % [_task.ac.id, _task.t]) and Sim.time - float(_task.since) < 45.0:
		var d: Dictionary = b.desc(_task.t); if not d.is_empty() and d.enabled and (d.get("primary", false) or _task.t in ["LAND", "CONTACT"]): return _task
	var s: Dictionary = Sim.ai.suggest(&"TWR"); if s.is_empty() or s.cmds.is_empty() or s.cmds[0].t in ["STANDBY", "ROGER"]: return {}
	return {"ac": s.ac, "t": str(s.cmds[0].t), "since": Sim.time if _task.is_empty() or _task.ac != s.ac or _task.t != str(s.cmds[0].t) else _task.since}

static func wants(ac: Aircraft, order: String) -> String:
	var rw: String = ac.approach_runway if ac.is_arrival and ac.approach_runway != "" else ac.assigned_runway
	match order:
		"LAND": return "%s is on the way down to runway %s. It may only land when you say so." % [ac.callsign, rw]
		"TAKEOFF": return "%s waits at runway %s. The runway is free." % [ac.callsign, rw]
		"LUAW": return "%s may roll onto runway %s now and wait there." % [ac.callsign, rw]
		"CROSS": return "%s has landed and must cross runway %s to reach its gate. Nobody is using it now." % [ac.callsign, StripLogic.cross_runway(ac)]
		"CONTACT": return "%s is off your runways. Ground shows it the way to the gate." % ac.callsign if ac.on_ground else "%s is in the air. The Approach desk looks after it from here." % ac.callsign
		"GO_AROUND": return "%s cannot land: the runway is not free. It must fly another round." % ac.callsign
	return "%s waits for an answer." % ac.callsign

func _think() -> Dictionary:
	var b := brain(); var pl: Object = Game.player
	if _end >= 0.0: return {"lesson": "", "kind": "end", "title": "The tower is yours", "body": "You have done everything that a tower does all day. The cards stop here, the planes do not.", "key": "H", "act": "Ask the supervisor, whenever you are not sure"}
	if _helped_t > 0.0: return {"lesson": "land", "kind": "helped", "title": "That was close", "body": _helped}
	# talking: listen to the end
	var talk: Aircraft = b.ac if b != null else null
	if talk != null and Game.selected == talk and _said.keys().any(func(k: String) -> bool: return k.begins_with("%d " % talk.id)) and (Radio.in_conversation(talk) or Radio.queue_len(&"TWR") > 0):
		return {"lesson": "", "kind": "listen", "title": "Listen", "body": "The pilot must repeat your order word for word.", "act": "Something wrong? Touch \"No, correct it\" on the radio screen", "ac": talk}
	if not _task.is_empty(): return _coach(_task.ac, _task.t)
	if b != null and b.ac != null and not b.stack.is_empty() and Game.selected == b.ac: return {"lesson": "", "kind": "undo", "title": "Wait with this one", "body": "%s: this order is not possible yet, or somebody is in the way." % b.ac.callsign, "key": "Backspace", "act": "Take the order back", "ac": b.ac}
	if _landed != null:
		if not learnt.has("look"): return {"lesson": "look", "kind": "look", "title": TITLE.look, "body": "Nobody needs you now. Both runways are out there in front of you, and the hills behind.", "key": "Mouse", "act": "Turn your head once from left to right"}
		if not learnt.has("lean"): return {"lesson": "lean", "kind": "lean", "title": TITLE.lean, "body": "The large screen in front of you is the airport from above. Yellow planes come, blue ones leave, orange ones want something from you.", "key": "Double-click", "act": "Lean in to it. Esc leans back"}
		if not learnt.has("walk"):
			if _up: return {"lesson": "walk", "kind": "sit", "title": TITLE.walk, "body": "The balcony door is behind you. When somebody calls, you must be at your desk.", "key": "3", "act": "Back to the Tower desk"}
			return {"lesson": "walk", "kind": "walk", "title": TITLE.walk, "body": "The tower is yours to walk through, with stairs and other rooms below.", "key": "E", "act": "Get up, then walk with W A S D"}
	return _quiet()

## Three small steps, always the one that is due: pick the plane, choose the order, say it.
func _coach(ac: Aircraft, order: String) -> Dictionary:
	var b := brain(); var l := _lesson(ac, order); if order == "LUAW": l = "takeoff"
	var c := {"lesson": l, "title": TITLE.get(l, "Somebody needs you"), "body": wants(ac, order), "ac": ac, "t": order}
	if b == null: return c
	if not b.at_desk(&"TWR"):
		var in_screen := is_instance_valid(Game.player) and str(Game.player.get("focused_panel_id")) != ""      # there the numbers are the metal keys below the screen
		c.merge({"kind": "desk", "key": "Esc", "act": "Lean back from this screen first"} if in_screen else {"kind": "desk", "key": "3", "act": "Back to the Tower desk"}); return c
	if int(learnt.get(l, 0)) >= HELP and l != "": c.merge({"kind": "alone", "act": "You know how this goes"}); return c      # who waits, and nothing else
	if Game.selected != ac or b.ac != ac: c.merge({"kind": "select", "key": "F", "act": "Pick the plane that calls"}); return c
	if not b.stack.is_empty() and b.cmd_of(order).is_empty() and not WorkScreen.untouched(b.stack): c.merge({"kind": "undo", "key": "Backspace", "act": "Take the other order back"}); return c
	if b.cmd_of(order).is_empty():
		var d: Dictionary = b.desc(order)
		if d.is_empty() or not d.enabled: return _quiet()
		c.merge({"kind": "order", "key": b.key_of(order), "act": "Choose \"%s\"" % Talk.name_of(d), "more": "or the metal key \"%s\" below the radio screen" % METAL[order] if METAL.has(order) else ""}); return c
	var open: Array = b.open_blanks(b.cmd_of(order))
	if not open.is_empty(): c.merge({"kind": "blank", "key": "Click", "act": "Fill in what is orange: %s" % str(open[0].label).to_lower(), "more": "on the radio screen, at the right"}); return c
	c.merge({"kind": "send", "key": "Space", "act": "Say it: this is the key Transmit", "body": "The usual answer is filled in already. The whole sentence stands at the foot of the map. Read it once.", "more": "or click the white key beside the plane"}); return c

## Nobody needs anything: say what comes next.
func _quiet() -> Dictionary:
	var best: Aircraft = null; var eta := INF; var P2 := P
	for a: Aircraft in Sim.aircraft:
		if a.is_arrival and not a.on_ground: var e := StripLogic.Flow.landing_eta(a); if e < eta: eta = e; best = a
	if _landed == null and not learnt.has("land") and best != null and not best.cleared_land: return {"lesson": "land", "kind": "wait", "title": "This is your desk", "body": "%s is coming in to land. In a few seconds you will hear the pilot call the tower: that is you." % best.callsign, "act": "Listen"}
	var hold: Array = Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.controller == &"TWR" and a.phase in [P2.HOLD_SHORT, P2.VACATING] and a.request != &"")
	if best != null and eta < 60.0: return {"lesson": "", "kind": "watch", "title": "Watch it land", "body": "%s touches down in %s. It comes from the right." % [best.callsign, UiKit.mmss(eta)] if Airport.RWY[best.assigned_runway].hdg > 180.0 else "%s touches down in %s. It comes from the left." % [best.callsign, UiKit.mmss(eta)], "key": "B", "act": "Binoculars, and again to put them away"}
	if not hold.is_empty(): return {"lesson": "", "kind": "wait", "title": "Not yet", "body": "%s is ready, but the runway is not free or the air behind the last plane is still rough." % hold[0].callsign, "act": "Wait a moment"}
	return {"lesson": "", "kind": "wait", "title": "All quiet", "body": "Nobody needs you now.%s" % (" The next one, %s, lands in %s." % [best.callsign, UiKit.mmss(eta)] if best != null and eta < 900.0 else ""), "key": Controls.sign_on(KEY_BRACKETRIGHT), "act": "Let the time run faster"}

# ------------------------------------------------------------------ time
func _process(d: float) -> void:
	if Game.state != Game.State.SHIFT: visible = false; return
	visible = true; t += d; _praise_t -= d; _helped_t -= d; _next -= d
	var cam := get_viewport().get_camera_3d()
	if cam != null and _landed != null and not learnt.has("look"):
		var y := cam.global_rotation_degrees.y; if _yaw != INF: _turned += absf(Units.turn(_yaw, y))
		_yaw = y; if _turned > 90.0: _learn("look")
	var pl: Object = Game.player
	if is_instance_valid(pl) and pl.get("seated") == null and t > 3.0:
		if _stood == Vector3.INF: _stood = pl.global_position
		var near: bool = brain() != null and brain().at_desk(&"TWR")      # key 3 brings him back on his feet, not into the chair: in reach of the desk is back
		if not _up: _up = pl.global_position.distance_to(_stood) > 1.2 and not near
		elif near and not pl.get("_gliding"): _back()
	elif _up: _back()
	else: _stood = Vector3.INF
	if _next <= 0.0:
		_next = 0.25; _rescue(); _task = task(); if learnt.size() >= LESSONS.size() and _end < 0.0 and _praise_t < 0.0: _end = 20.0
		for k: String in _said.keys(): if Sim.time - float(_said[k]) > 40.0: _said.erase(k)      # never carried out
		card_now = _think(); if _brain != null: _brain.first = card_now.get("ac") if card_now.get("kind", "") == "select" else null
	if _end >= 0.0: _end -= d; if _end < 0.0: Settings.set_v("game/tutorial_done", true); queue_free(); return
	queue_redraw()

## An arrival that nobody has cleared: the supervisor says the words, so that the first shift does not begin with a go-around.
func _rescue() -> void:
	for a: Aircraft in Sim.aircraft:
		if a.controller != &"TWR" or a.phase != P.FINAL or a.cleared_land or Sim.separation.landing_blocked_by(a) != null: continue
		var nm := StripLogic.final_nm(a)
		if nm < 0.85: a.cleared_land = true
		elif nm < RESCUE_NM and not a.has_meta("rescued") and not Radio.busy(&"TWR") and not _said.has("%d LAND" % a.id):
			a.set_meta("rescued", true); Radio.transmit(&"TWR", a, [InstructionBook.complete({"t": "LAND"}, a, &"TWR")])
			_helped = "Your supervisor has cleared %s to land for you. The next one is yours." % a.callsign; _helped_t = 9.0

# ------------------------------------------------------------------ the card
func _draw() -> void:
	if card_now.is_empty(): return
	var c := card_now; var ok := _praise_t > 0.0; var w := 440.0; var key := str(c.get("key", "")); var act := str(c.get("act", "")); var more := str(c.get("more", ""))
	var kw := UiKit.width(key, 18, true) + 22.0 if key != "" else 0.0; var ax := 20.0 + (kw + 12.0 if key != "" else 0.0)
	var body := UiKit.wrap(str(c.body), w - 40.0, 17); var acts := UiKit.wrap(act, w - ax - 18.0, 18, true) if act != "" else PackedStringArray()
	var h := 62.0 + body.size() * 23.0 + (14.0 + maxf(34.0, acts.size() * 24.0 + 6.0) if act != "" else 0.0) + (22.0 if more != "" else 0.0) + 10.0; var r := Rect2(18, size.y - h - 30.0, w, h); card = r
	draw_rect(r, Color(UiKit.BG, 0.94)); draw_rect(r, UiKit.GO if ok else UiKit.LINE2, false, 1.0); draw_rect(Rect2(r.position, Vector2(5, h)), UiKit.GO if ok else UiKit.DEP)
	var n := LESSONS.size(); var tw := (w - 40.0 - (n - 1) * 5.0) / n      # one tick for every thing to learn
	for k in n: draw_rect(Rect2(r.position.x + 20.0 + k * (tw + 5.0), r.position.y + 12.0, tw, 3.0), UiKit.GO if learnt.has(LESSONS[k]) else (UiKit.ON if LESSONS[k] == c.get("lesson", "") else UiKit.LINE2))
	UiKit.text(self, r.position + Vector2(20, 44), str(c.title), 21, UiKit.ON, true)
	if ok: UiKit.text(self, r.position + Vector2(w - 20.0 - UiKit.width("Done: " + TITLE[_praise].to_lower(), 16, true), 43), "Done: " + TITLE[_praise].to_lower(), 16, UiKit.GO, true)
	var y := r.position.y + 70.0
	for q in body: UiKit.text(self, Vector2(r.position.x + 20, y), q, 17, UiKit.TEXT); y += 23.0
	if act == "": return
	y += 2.0
	if key != "": var kr := Rect2(r.position.x + 20, y - 6.0, kw, 32); UiKit.box(self, kr, UiKit.UP2, 4, UiKit.ON, 1); UiKit.label(self, kr, key, 18, UiKit.ON, UiKit.CENTER, true)
	y += 16.0
	for q in acts: UiKit.text(self, Vector2(r.position.x + ax, y), q, 18, UiKit.WAIT if str(c.get("kind", "")) in ["select", "order", "blank", "send", "desk", "undo"] else UiKit.ON, true); y += 24.0
	if more != "": UiKit.text(self, Vector2(r.position.x + ax, y), more, 16, UiKit.DIM)
