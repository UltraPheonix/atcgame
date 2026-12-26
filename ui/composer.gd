extends CanvasLayer
## The brain behind the command screens: the unsent transmission for Game.selected, what may be said to it, the words, the pilot's
## reply and the shortcuts. It draws nothing itself. The visible part is composer_window.gd, shown on the command touchscreen of every
## desk (composer_desk.gd); only while the tower has no such screens yet does this node put one window over the view.
## For the scopes: propose(cmd), pending(), pending_cmd(t), is_open(), signal draft_changed.

signal draft_changed                    ## the unsent transmission changed (radar and surface draw it)
signal selection_changed(same: bool)    ## another aircraft (or, same = true, its controller changed)
signal commands_changed                 ## what can be said changed
signal editing_changed(animate: bool)   ## a parameter page opened or closed
signal parameters_changed               ## the scopes changed the command whose page is open
signal reply_changed
signal hint_changed
signal calls_changed                    ## who is waiting

const MAX_CMDS := 5
const DESK := "res://panels/command.gd"
const Fake := preload("res://ui/composer_fake.gd")
const Wd := preload("res://ui/composer_widgets.gd")
const Win := preload("res://ui/composer_window.gd")

const KEYS := {"CLEARANCE": "C", "PUSHBACK": "P", "TAXI": "X", "TAXI_GATE": "X", "GIVE_WAY": "V", "HOLD_POSITION": "Z", "CONTINUE_TAXI": "U", "CROSS": "R", "LUAW": "L", "TAKEOFF": "K", "CANCEL_TAKEOFF": "X",
	"CONTINUE": "U", "LAND": "L", "GO_AROUND": "G", "EXIT": "X", "HEADING": "V", "ALTITUDE": "L", "SPEED": "K", "DIRECT": "I", "APPROACH": "P", "CANCEL_APPROACH": "X", "CONTACT": "O", "RADAR_CONTACT": "R", "ROGER": "Y", "WIND": "I", "TRAFFIC": "J", "STANDBY": "M", "SAY_AGAIN": "N", "LIGHT": "P"}
const KEY_POOL := "CGIJKLMNOPRUVXYZ" # not WASD, E, Q, B, F (next caller), H (help), T (transmit)
const CONFLICTS := [["HEADING", "DIRECT"], ["LUAW", "TAKEOFF", "HOLD_POSITION", "CANCEL_TAKEOFF"], ["LAND", "CONTINUE", "GO_AROUND"], ["HOLD_POSITION", "CONTINUE_TAXI", "TAXI", "TAXI_GATE"], ["HOLD_POSITION", "CROSS"], ["APPROACH", "CANCEL_APPROACH"], ["CLEARANCE", "CONTACT"]]
const ORDER := ["ROGER", "RADAR_CONTACT", "TRAFFIC", "WIND", "CANCEL_APPROACH", "HEADING", "DIRECT", "ALTITUDE", "SPEED", "APPROACH", "CLEARANCE", "PUSHBACK", "GIVE_WAY", "TAXI", "TAXI_GATE", "CROSS", "LUAW", "LAND", "TAKEOFF", "EXIT", "CONTACT"]
const SHORT := {"HEADING": "Hdg", "ALTITUDE": "Alt", "SPEED": "Speed", "DIRECT": "Direct", "APPROACH": "App", "TAXI": "Taxi", "TAXI_GATE": "Stand", "LAND": "Land", "TAKEOFF": "Takeoff", "LUAW": "Line up", "CONTACT": "Contact", "CLEARANCE": "Clearance", "PUSHBACK": "Push", "CROSS": "Cross", "EXIT": "Exit", "GIVE_WAY": "Give way"}

var ac: Aircraft = null
var pos: StringName = &""               ## the player's position this aircraft is worked from ("" = not ours)
var stack: Array = []                   ## commands in the unsent transmission
var editing := ""                       ## type of the command whose parameters are open
var descs: Array = []
var hint := ""                          ## a short-lived message, "" = none
var overlay_mode := &"auto"             ## auto: a window over the view until a desk screen shows up | always | never
var overlay: Control = null             ## the window over the view, only without desk screens
var _memory := {}                       ## "POS/TYPE" -> last command sent
var _replies := {}                      ## aircraft id -> {text, atc, time, wait, can_correct, real}
var _sig := ""
var _t := 0.0
var _hint_until := 0
var _speaking: Dictionary = {}          ## pos -> message on the air
var _key_of := {}
var _drafts := {}                       ## aircraft id -> unsent stack, so switching back and forth loses nothing

# ------------------------------------------------------------------ public API
func is_open() -> bool: return ac != null and _live()
func _live() -> bool: return Game.state == Game.State.SHIFT

## True while the player needs a mouse pointer for a window over the view. Desk screens have their own pointer.
func wants_mouse() -> bool: return overlay != null and is_open()

func pending() -> Array: return stack

func pending_cmd(t: String) -> Dictionary:
	for c in stack:
		if c.t == t: return c
	return {}

## Adds or updates a command for the selected aircraft (called by the radar and the surface display). Opens its controls. False = not allowed now.
func propose(cmd: Dictionary) -> bool:
	if ac != Game.selected: _on_select(Game.selected)
	if ac == null or pos == &"": return false
	refresh()
	var d := desc(cmd.t)
	if d.is_empty() or not d.enabled: flash(d.get("reason", "") if not d.is_empty() else "Not possible for %s right now" % ac.callsign); return false
	var c := pending_cmd(cmd.t)
	if c.is_empty(): c = _add(d)
	for k in cmd: c[k] = cmd[k]
	if editing != cmd.t: open_editor(cmd.t, false)
	else: parameters_changed.emit()
	changed()
	return true

## Has anybody waiting, longest first.
func waiting(p := &"") -> Array:
	var o := Sim.aircraft.filter(func(a): return a.request != &"" and (a.controller == p if p != &"" else Game.is_player(a.controller)) and a.phase != Aircraft.Phase.CRASHED)
	o.sort_custom(func(a, b): return a.request_time < b.request_time)
	return o

func select_next() -> void:
	var w := waiting().filter(func(a): return a != ac)
	if w.is_empty(): return
	Game.set_active_position(w[0].controller); Game.select(w[0])

func reply() -> Dictionary: return _replies.get(ac.id, {}) if ac else {}
func busy() -> bool: return not _speaking.get(pos, {}).is_empty() or (pos != &"" and Radio.has_method("busy") and Radio.busy(pos))
func key_of(t: String) -> String: return key_label(_key_of.get(t, ""))

# ------------------------------------------------------------------ set-up
func _ready() -> void:
	layer = 20; UiKit.composer_node = self; process_mode = Node.PROCESS_MODE_ALWAYS
	Bus.selection_changed.connect(_on_select)
	Bus.aircraft_removed.connect(func(a):
		_drafts.erase(a.id); _replies.erase(a.id)
		if a == Game.selected: Game.select(null))
	Bus.request_raised.connect(func(_a): calls_changed.emit()); Bus.request_cleared.connect(func(_a): calls_changed.emit())
	Bus.controller_changed.connect(func(a, _o, _n): if a == ac: _on_select(ac, true))
	Bus.phase_changed.connect(func(a, _o, _n): if a == ac: refresh())
	Bus.command_rejected.connect(func(a, _c, why):
		var r: Dictionary = _replies.get(a.id, {})
		if r.get("wait", false) and str(why).begins_with("No answer"): r.wait = false; r.text = "No answer. Is it on this frequency?"
		if a == ac: flash(str(why)); reply_changed.emit())
	Bus.radio_message.connect(_on_radio)
	Bus.transmission_started.connect(func(m): _speaking[m.get("pos", &"")] = m; reply_changed.emit())
	Bus.transmission_ended.connect(func(m): _speaking.erase(m.get("pos", &"")); reply_changed.emit())
	Bus.staffing_changed.connect(func(): _on_select(ac, true); calls_changed.emit()); Bus.active_position_changed.connect(func(_p): calls_changed.emit())
	Bus.game_state_changed.connect(_on_state)
	if overlay_mode == &"always" or (overlay_mode == &"auto" and not ResourceLoader.exists(DESK)): overlay = Win.new(self, true); add_child(overlay)
	_on_state(Game.state)

func _on_state(s) -> void:
	if s == Game.State.MENU or s == Game.State.REPORT: _drafts.clear(); _replies.clear(); _memory.clear()
	calls_changed.emit()

# ------------------------------------------------------------------ selection
func _on_select(a, keep := false) -> void:
	if ac != null and not keep:
		if stack.is_empty(): _drafts.erase(ac.id)
		else: _drafts[ac.id] = stack
	ac = a
	if ac == null: pos = &""; stack = []; descs = []; _sig = ""; editing = ""; selection_changed.emit(false); draft_changed.emit(); calls_changed.emit(); return
	pos = ac.controller if Game.is_player(ac.controller) else &""
	if not keep: stack = _drafts.get(ac.id, []); editing = ""
	elif pos == &"": stack = []; editing = ""
	refresh()
	if keep: # another desk's commands do not carry over
		stack = stack.filter(func(c): return not desc(c.t).is_empty())
		if editing != "" and pending_cmd(editing).is_empty(): editing = ""
	selection_changed.emit(keep); draft_changed.emit(); calls_changed.emit()

# ------------------------------------------------------------------ commands
func _available() -> Array:
	if ac == null or pos == &"": return []
	return Fake.commands(ac, pos) if Fake.sim_is_stub() else Sim.available_commands(ac, pos)

func desc(t: String) -> Dictionary:
	for d in descs:
		if d.t == t: return d
	return {}

## What the tower thinks of a command that is possible but doubtful ("ALB416 is still rolling").
const NOT_ADVICE := ["Already", "Established", "Not ", "Has to", "No ", "Nobody", "Still"]
func warning(d: Dictionary) -> String:
	var w := str(d.get("warning", ""))
	if w == "" or not d.get("enabled", false) or not d.t in ["CROSS", "TAKEOFF", "LUAW", "LAND", "APPROACH"]: return ""
	for x in NOT_ADVICE: if w.begins_with(x): return ""
	return w

func refresh() -> void:
	descs = _available().filter(func(d): return d.enabled or d.t != "RADAR_CONTACT")
	var s := String(pos)
	for d in descs: s += "|%s,%s,%s,%s,%s" % [d.t, d.label, d.enabled, d.get("primary", false), d.get("reason", "")]
	if s == _sig: return
	_sig = s; _assign_keys(); commands_changed.emit()

func _assign_keys() -> void:
	_key_of.clear(); var used := {}; var late := []
	for d in descs:
		var k: String = KEYS.get(d.t, "")
		if k != "" and not used.has(k): used[k] = d.t; _key_of[d.t] = k
		else: late.append(d)
	for d in late:
		for ch in str(d.label).to_upper() + KEY_POOL:
			if KEY_POOL.contains(ch) and not used.has(ch): used[ch] = d.t; _key_of[d.t] = ch; break

static func key_label(k: String) -> String:
	if k == "": return ""
	var c := DisplayServer.keyboard_get_label_from_physical(OS.find_keycode_from_string(k)) if DisplayServer.get_name() != "headless" else KEY_NONE
	var s := OS.get_keycode_string(c) if c != KEY_NONE else ""
	return s if s.length() == 1 else k

func pick(t: String) -> void:
	var d := desc(t)
	if d.is_empty(): return
	if not d.enabled: flash(str(d.get("reason", ""))); return
	var c := pending_cmd(t); var has_params: bool = not d.get("params", []).is_empty()
	if not c.is_empty():
		if has_params: open_editor(t)
		else: remove(t)
		return
	if stack.size() >= MAX_CMDS: flash("That is enough for one transmission"); return
	_add(d)
	if has_params: open_editor(t)
	changed()

func _add(d: Dictionary) -> Dictionary:
	var c: Dictionary = d.cmd.duplicate(true); c.t = d.t
	_recall(c, d)
	for g in CONFLICTS:
		if g.has(c.t): stack = stack.filter(func(q): return q.t == c.t or not g.has(q.t))
	stack.append(c)
	stack.sort_custom(func(a, b): return _rank(a.t) < _rank(b.t))
	return c

func _rank(t: String) -> int:
	var i := ORDER.find(t); return i if i >= 0 else ORDER.size() - 2

func remove(t: String) -> void:
	stack = stack.filter(func(c): return c.t != t)
	if editing == t: close_editor()
	changed()

## Re-use the last choice where the same answer is usually right again, and only if it is still offered.
func _recall(c: Dictionary, d: Dictionary) -> void:
	var m: Dictionary = _memory.get("%s/%s" % [pos, c.t], {})
	if m.is_empty(): return
	var keys: Array = {"APPROACH": ["runway", "kind"], "EXIT": ["name"], "LIGHT": ["signal"], "TAXI": ["entry"]}.get(c.t, [])
	for k in keys:
		if not m.has(k): continue
		if c.t == "TAXI" and m.get("runway") != c.get("runway"): continue
		if c.t == "APPROACH" and k == "runway" and not Sim.rwy_config.arr.has(m[k]): continue
		for p in d.get("params", []):
			if p.key == k and p.get("options", []).any(func(o): return str(o.value) == str(m[k])):
				if c.t == "TAXI" and c.get(k) != m[k]: c.erase("route"); c.erase("via")
				c[k] = m[k]

func changed() -> void: draft_changed.emit(); hint_changed.emit()

func open_editor(t: String, animate := true) -> void:
	if desc(t).is_empty() or pending_cmd(t).is_empty(): return
	editing = t; editing_changed.emit(animate); hint_changed.emit()

func close_editor(animate := true) -> void:
	if editing == "": return
	editing = ""; editing_changed.emit(animate); hint_changed.emit()

# ------------------------------------------------------------------ transmission
func chip_text(c: Dictionary) -> String:
	var n: String = SHORT.get(c.t, "")
	match c.t:
		"HEADING": return "%s %03d%s" % [n, int(c.hdg), " " + c.turn if str(c.get("turn", "")) != "" else ""]
		"ALTITUDE": return Wd.Tape.fmt(float(c.ft)) + " ft"
		"SPEED": return "Normal speed" if float(c.kt) < 0.0 else "%d kt" % int(c.kt)
		"DIRECT": return "%s %s" % [n, c.fix]
		"APPROACH": return "%s %s" % ["ILS" if c.get("kind") == "ILS" else "Visual", c.runway]
		"TAXI": return "%s %s %s" % [n, c.runway, c.get("entry", "")]
		"TAXI_GATE": return "%s %s" % [n, c.get("stand", "")]
		"CONTACT": return "%s %s" % [n, c.get("pos", "")]
		"PUSHBACK": return "Tug" if str(c.get("face", "")) == "" else "%s %s" % [n, "east" if c.get("face") == "E" else "west"]
		"EXIT": return "%s %s" % [n, c.get("name", "")]
		"GIVE_WAY": return "%s %s" % [n, c.get("to", "")]
		"LAND", "LUAW", "TAKEOFF": return "%s %s" % [n, c.get("runway", "")]
	if n != "": return n
	var d := desc(c.t); return str(d.label) if not d.is_empty() else String(c.t).capitalize()

func _clean(cmds: Array) -> Array:
	var out := []
	for c in cmds:
		var q := {}
		for k in c:
			if not str(k).begins_with("_"): q[k] = c[k]
		if _book() != null: q = _book().complete(q, ac, pos)
		out.append(q)
	return out

## The instruction book fills in what this window does not ask for (wind, taxiway, altimeter), once the game has help levels.
static var _book_script: GDScript
static func _book() -> GDScript:
	if _book_script == null and Settings.DEFAULTS.has("game/help") and ResourceLoader.exists("res://core/instruction_book.gd"): _book_script = load("res://core/instruction_book.gd")
	return _book_script

func preview() -> String:
	if stack.is_empty(): return ""
	return Fake.preview(pos, ac, _clean(stack)) if Fake.radio_is_stub() else str(Radio.preview(pos, ac, _clean(stack)))

func transmit() -> void:
	if ac == null or pos == &"" or stack.is_empty(): return
	for c in stack:
		var d := desc(c.t)
		if d.is_empty() or not d.enabled: flash("%s is no longer possible%s" % [str(d.get("label", chip_text(c))), ": " + str(d.reason).to_lower() if str(d.get("reason", "")) != "" else ""]); return
	var cmds := _clean(stack)
	for c in cmds: _memory["%s/%s" % [pos, c.t]] = c
	var words := preview()
	_replies[ac.id] = {"text": "", "atc": words, "time": Sim.time, "wait": true, "msg": {}, "can_correct": false, "any": cmds.size() == 1 and cmds[0].t == "SAY_AGAIN", "idle": 0.0}
	Game.set_active_position(pos)
	UiKit.click("confirm")
	stack = []; _drafts.erase(ac.id); close_editor()
	Radio.transmit(pos, ac, cmds)
	if Fake.radio_is_stub(): Fake.pretend_radio(get_tree(), pos, ac, words)
	changed()

func _on_radio(m: Dictionary) -> void:
	if m.get("from") != "PILOT": return
	var id: int = m.get("ac_id", -1)
	if str(m.get("kind", "")) == "BLOCKED": return
	var r: Dictionary = _replies.get(id, {"atc": "", "wait": false})
	# every readback can be challenged, right or wrong: spotting the bad ones is the player's job
	var k := str(m.get("kind", "READBACK")); var answer: bool = k in ["READBACK", "UNABLE", "SAY_AGAIN"] or r.get("any", false)
	if r.get("wait", false) and not answer: r.text = str(m.text); _replies[id] = r; return # its own call crossed ours
	r.can_correct = r.get("wait", false) and k == "READBACK"; r.wait = false; r.text = str(m.text); r.time = Sim.time; r.msg = m; r.real = Time.get_ticks_msec()
	_replies[id] = r
	if ac != null and id == ac.id: reply_changed.emit()

## "Correct" after any readback, "Repeat" when the pilot asked to hear it again.
func correct() -> void:
	var r: Dictionary = _replies.get(ac.id, {}) if ac else {}
	if r.is_empty(): return
	if wants_repeat():
		if Radio.repeat_last(ac): r.wait = true; r.can_correct = false
	elif r.get("can_correct", false):
		r.can_correct = false
		if Radio.has_method("correct") and Radio.correct(ac): r.wait = true; UiKit.click("confirm")
		else: flash("The readback matched what you said")
	reply_changed.emit()

func wants_repeat() -> bool:
	return ac != null and pos != &"" and Radio.has_method("needs_repeat") and Radio.needs_repeat(ac)

func can_correct() -> bool:
	var r := reply(); return r.get("can_correct", false) and pos != &"" and Time.get_ticks_msec() - r.get("real", 0) < 30000

func flash(s: String) -> void:
	if s == "": return
	hint = s; _hint_until = Time.get_ticks_msec() + 3500; UiKit.click("error"); hint_changed.emit()

## The tower's own judgement about what is queued up: traffic too close, too high and so on.
func advice() -> String:
	for c in stack:
		var w := warning(desc(c.t))
		if w != "": return w
	return ""

## Command screens the player can reach from where they stand. The shortcuts only work at a desk: away from it, run back.
var desks: Array = []
func add_desk(d: Node) -> void:
	desks.append(d)
	if overlay and overlay_mode != &"always": overlay.queue_free(); overlay = null
func at_desk() -> bool: return overlay != null or desks.any(func(d): return is_instance_valid(d) and d.in_reach())

# ------------------------------------------------------------------ frame, input
func _process(d: float) -> void:
	if not _live(): return
	if hint != "" and Time.get_ticks_msec() > _hint_until: hint = ""; hint_changed.emit()
	_t -= d
	if _t > 0.0: return
	_t = 0.35
	for id in _replies: # nobody is talking to it any more: stop waiting for an answer that is not coming
		var q: Dictionary = _replies[id]
		if not q.get("wait", false) or not Radio.has_method("in_conversation"): continue
		var a: Aircraft = Sim.by_id(id)
		q.idle = 0.0 if a != null and (Radio.in_conversation(a) or Radio.busy(a.controller)) else q.get("idle", 0.0) + 0.35
		if q.idle > 6.0: q.wait = false; reply_changed.emit()
	if ac != null:
		var np: StringName = ac.controller if Game.is_player(ac.controller) else &""
		if np != pos: _on_select(ac, true)
		else: refresh()
	calls_changed.emit()

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo or not _live() or not at_desk(): return
	if e.ctrl_pressed or e.meta_pressed or e.alt_pressed or get_viewport().gui_get_focus_owner() is LineEdit: return
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if k == KEY_F and not (Game.main and "mods" in Game.main and Game.main.mods.has("hud")): select_next(); get_viewport().set_input_as_handled(); return
	if not is_open(): return
	match k:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_T:
			if stack.is_empty(): return
			transmit()
		KEY_ESCAPE:
			if editing != "": close_editor()
			elif overlay != null: Game.select(null)
			else: return # leaves the desk screen
		KEY_BACKSPACE:
			if editing != "": close_editor()
			elif not stack.is_empty(): remove(stack[-1].t)
			else: return
		_:
			var s := OS.get_keycode_string(k); var hit := ""
			for t in _key_of:
				if _key_of[t] == s: hit = t
			if hit == "" or pos == &"": return
			UiKit.click(); pick(hit)
	get_viewport().set_input_as_handled()
