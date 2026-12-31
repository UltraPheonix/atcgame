extends Node
## The brain behind the radio glasses and the maps (panels/command.gd, panels/work.gd): the unsent call for Game.selected, sentence by sentence and blank by
## blank, who still has to be answered, the pilot's reply, points for clean calls, and the shortcuts. It draws nothing itself.
##
## A call is a list of commands (`stack`). Every command is an ordinary instruction Dictionary whose blanks (InstructionBook.slots) are
## simply absent until somebody fills them in: the player, the tower's computer (help level) or the memory of an earlier call.
## For the scopes and strips: propose(cmd), pending(), pending_cmd(t), is_open(), signal draft_changed.
## For co-workers and the shift: signal graded(result), streak, stats.

signal draft_changed                    ## the unsent call changed (radar and surface draw it)
signal selection_changed(same: bool)    ## another aircraft (or, same = true, its controller changed)
signal commands_changed                 ## what can be said changed
signal editing_changed(animate: bool)   ## another blank or page is open
signal parameters_changed               ## the scopes changed the command whose page is open
signal reply_changed
signal hint_changed
signal calls_changed                    ## who is waiting
signal graded(result: Dictionary)       ## one call was sent: {ac, points, clean, quick, right, total, issues, streak, seconds, touches, keys, types}

const MAX_CMDS := 5
const Fake := preload("res://ui/composer_fake.gd")

const KEYS := {"CLEARANCE": "C", "PUSHBACK": "P", "TAXI": "X", "TAXI_GATE": "X", "GIVE_WAY": "V", "HOLD_POSITION": "Z", "CONTINUE_TAXI": "U", "CROSS": "R", "LUAW": "L", "TAKEOFF": "K", "CANCEL_TAKEOFF": "X",
	"CONTINUE": "U", "LAND": "L", "GO_AROUND": "G", "EXIT": "X", "HEADING": "V", "ALTITUDE": "L", "SPEED": "K", "DIRECT": "I", "APPROACH": "P", "CANCEL_APPROACH": "X", "CONTACT": "O", "RADAR_CONTACT": "R", "ROGER": "Y", "WIND": "I", "TRAFFIC": "J", "STANDBY": "M", "SAY_AGAIN": "N", "LIGHT": "P", "ASK": "C", "TELL_GEAR": "Z"}
const KEY_POOL := "CGIJKLMNOPRUVXYZ" # not WASD, E, Q, B, F (next caller), H (help), T (transmit)
const CONFLICTS := [["HEADING", "DIRECT"], ["LUAW", "TAKEOFF", "HOLD_POSITION", "CANCEL_TAKEOFF"], ["LAND", "CONTINUE", "GO_AROUND"], ["HOLD_POSITION", "CONTINUE_TAXI", "TAXI", "TAXI_GATE"], ["HOLD_POSITION", "CROSS"], ["APPROACH", "CANCEL_APPROACH"], ["CLEARANCE", "CONTACT"]]
const ORDER := ["ROGER", "RADAR_CONTACT", "TELL_GEAR", "ASK", "TRAFFIC", "WIND", "CANCEL_APPROACH", "HEADING", "DIRECT", "ALTITUDE", "SPEED", "APPROACH", "CLEARANCE", "PUSHBACK", "GIVE_WAY", "TAXI", "TAXI_GATE", "CROSS", "LUAW", "LAND", "TAKEOFF", "EXIT", "CONTACT"]
const SHORT := {"HEADING": "Heading", "ALTITUDE": "Altitude", "SPEED": "Speed", "DIRECT": "Direct", "APPROACH": "Approach", "TAXI": "Taxi", "TAXI_GATE": "Taxi in", "LAND": "Land", "TAKEOFF": "Takeoff", "LUAW": "Line up", "CONTACT": "Contact", "CLEARANCE": "Clearance", "PUSHBACK": "Pushback",
	"CROSS": "Cross", "EXIT": "Exit", "GIVE_WAY": "Give way", "RADAR_CONTACT": "Radar contact", "TRAFFIC": "Traffic", "WIND": "Wind", "CONTINUE": "Continue", "LIGHT": "Light signal", "ASK": "Ask", "TELL_GEAR": "Wheels"}

## The choice that shapes the rest of the sentence. It is asked first, and the scopes only see a command once it is made.
const MAIN := {"HEADING": "hdg", "ALTITUDE": "ft", "SPEED": "kt", "EXIT": "name", "TRAFFIC": "id", "GIVE_WAY": "to", "DIRECT": "fix"}
## Changing the first empties the others: [type: {key: [keys]}]. "!" = even when the player had filled them in.
const DEPENDS := {"TAXI": {"runway": ["!entry", "!route", "!short"], "entry": ["!route", "!short"], "route": ["short"]}, "TAXI_GATE": {"stand": ["!route", "!short"], "route": ["short"]},
	"LAND": {"sequence": ["!follow", "!follow_nm"], "follow": ["!follow_nm"], "runway": ["!exit"]}, "CONTINUE": {"sequence": ["!follow", "!follow_nm"], "follow": ["!follow_nm"]},
	"HEADING": {"hdg": ["turn"]}, "ALTITUDE": {"ft": ["way"]}, "SPEED": {"kt": ["way"]}, "DIRECT": {"fix": ["then"]}, "APPROACH": {"kind": ["!alt", "!sight"]}, "CONTACT": {"pos": ["!freq"]}, "EXIT": {"name": ["side"]},
	"TRAFFIC": {"id": ["!clock", "!nm", "!dir", "!alt"]}, "GIVE_WAY": {"to": ["side"]}, "CROSS": {"runway": ["at"]}, "LUAW": {"runway": ["at"]}, "TAKEOFF": {"runway": ["at"]}}
## Decisions stay as they are once they stand in the sentence; measured values (distance, wind, who is on final) keep following the instruments.
const DECISIONS := ["route", "entry", "stand", "hdg", "ft", "kt", "fix", "to", "id", "face", "signal", "kind", "reason", "until", "then", "after", "heading", "follow"]
const YOURS := ["runway", "entry", "stand", "route", "short", "follow", "to", "id"]      ## what a controller who knows the call decides alone: where, and who first
const CALL_WEIGHT := 0.25               ## share of InstructionBook.grade that goes into the shift's points

var ac: Aircraft = null
var pos: StringName = &""               ## the player's position this aircraft is worked from ("" = not ours)
var stack: Array = []                   ## commands in the unsent call. Keys starting with "_" are notes of ours: _by {key: "you" | "game" | "memory"}
var editing := ""                       ## type of the command whose blanks are open, "" = the list of instructions
var blank := ""                         ## key of the blank whose picker is open, "" = the overview of all blanks
var entry := ""                         ## digits typed so far on the keyboard or a number pad
var descs: Array = []
var hint := ""                          ## a short-lived message, "" = none
var streak := 0                         ## clean calls in a row
var best_streak := 0
var stats: Array = []                   ## one entry per call this shift, see graded
var last := {}                          ## the latest entry
var touches := 0                        ## for the call being built
var keys := 0
var _t0 := -1.0
var _memory := {}                       ## sticky blanks: key or "TYPE/key" -> value
var _replies := {}                      ## aircraft id -> {text, atc, time, wait, can_correct, real}
var _sig := ""
var _t := 0.0
var _hint_until := 0
var _speaking: Dictionary = {}          ## pos -> message on the air
var _key_of := {}
var _drafts := {}                       ## aircraft id -> unsent stack, so switching back and forth loses nothing
var _slot_cache := {}

# ------------------------------------------------------------------ public API
func is_open() -> bool: return ac != null and _live()
func _live() -> bool: return Game.state == Game.State.SHIFT

## The screens have their own pointer: nothing is ever laid over the view.
func wants_mouse() -> bool: return false

func pending() -> Array: return stack

func cmd_of(t: String) -> Dictionary:
	for c in stack: if c.t == t: return c
	return {}

## The command as far as others can use it: {} while its main choice is still open.
func pending_cmd(t: String) -> Dictionary:
	var c := cmd_of(t)
	return {} if c.is_empty() or (MAIN.has(t) and not c.has(MAIN[t])) else c

## Adds or updates a command for the selected aircraft (called by the radar, the surface display and the strips). False = not allowed now.
func propose(cmd: Dictionary) -> bool:
	if ac != Game.selected: _on_select(Game.selected)
	if ac == null or pos == &"": return false
	refresh()
	var d := desc(cmd.t)
	if d.is_empty() or not d.enabled: flash(d.get("reason", "") if not d.is_empty() else "Not possible for %s right now" % ac.callsign); return false
	var c := cmd_of(cmd.t); var known: bool = not c.is_empty() and editing == cmd.t
	if c.is_empty(): c = _add(d); if c.is_empty(): return false
	for k in cmd:
		if k == "t" or (k == "turn" and str(cmd[k]) == ""): continue
		if c.get(k) == cmd[k] and c.has(k): continue
		_drop_dependants(c, k, cmd[k]); c[k] = cmd[k]
		if not str(k).begins_with("_") and k != "via": c._by[k] = "you"
	_fill(c); editing = c.t; blank = _next(c, "")
	if known: parameters_changed.emit()
	else: editing_changed.emit(false)
	changed()
	return true

## Has anybody waiting, longest first.
func waiting(p := &"") -> Array:
	var o := Sim.aircraft.filter(func(a): return a.request != &"" and (a.controller == p if p != &"" else Game.is_player(a.controller)) and a.phase != Aircraft.Phase.CRASHED)
	o.sort_custom(func(a, b): return a.request_time < b.request_time)
	return o

func select_next() -> void:
	var n := next_caller()
	if n != null: Game.set_active_position(n.controller); Game.select(n)

var first: Aircraft = null              ## the guide of the first shift speaks of this one: F brings it before all others
## Whom the key F brings: most urgent first at all desks of the player, again and again down the list.
func next_caller() -> Aircraft:
	if first != null and first != ac and Sim.aircraft.has(first) and Game.is_player(first.controller): return first
	var w := []; var all := []
	for p in Airport.POSITIONS: if Game.is_player(p): all.append_array(due(p))
	w = all.filter(func(x): return x.calling)
	if w.is_empty(): w = all                             # nobody calls: then the ones that are finished here and go to the next desk
	if w.is_empty(): return null
	w.sort_custom(func(a, b): return a.rank > b.rank)
	var i := -1
	for k in w.size(): if w[k].ac == ac: i = k
	return w[(i + 1) % w.size()].ac

func reply() -> Dictionary: return _replies.get(ac.id, {}) if ac else {}
func busy() -> bool: return not _speaking.get(pos, {}).is_empty() or (pos != &"" and Radio.has_method("busy") and Radio.busy(pos))
func on_air(p: StringName) -> Dictionary: return _speaking.get(p, {})
func key_of(t: String) -> String: return key_label(_key_of.get(t, ""))
static func help() -> String:
	var h := str(Settings.get_v("game/help")); return h if h in InstructionBook.HELP else "trainee"

# ------------------------------------------------------------------ who needs an answer
const CALLS := {&"CLEARANCE": "Clearance", &"PUSH": "Pushback", &"TAXI": "Taxi", &"TAKEOFF": "Ready to go", &"CROSS": "Cross runway", &"LANDING": "On final", &"TAXI_IN": "Taxi to stand", &"CHECKIN": "Checking in", &"HANDOFF": "Next frequency",
	&"STUCK": "Cannot move", &"VECTOR": "Wants a heading"}

## Everybody who calls, or needs something soon, at one position: [{ac, text, calling, since (sim time), rank, tone}], most urgent first.
func due(p: StringName) -> Array:
	var P := Aircraft.Phase; var out := []
	for a: Aircraft in Sim.aircraft:
		if a.controller != p or a.phase == P.CRASHED: continue
		var q := Radio.pending_question(a) if Radio.has_method("pending_question") else {}
		var text := ""; var rank := 0.0; var calling := false; var since: float = a.request_time; var tone := "call"
		var nm := _final_nm(a) if a.is_arrival and not a.on_ground and a.approach_runway != "" else 99.0
		if not q.is_empty(): text = "Asks: " + _ask_word(q.key); rank = 420.0; calling = true; since = float(q.get("since", Sim.time)); tone = "ask"
		elif a.request != &"":
			text = CALLS.get(a.request, String(a.request).capitalize()); calling = true; rank = 100.0 + (Sim.time - a.request_time) * (0.5 if a.request != &"CLEARANCE" else 0.35)
			if a.request == &"LANDING": text = "Final, %d nm" % maxi(1, roundi(nm)); rank = 150.0 + maxf(0.0, 10.0 - nm) * 34.0
			elif a.request == &"HANDOFF": text = "Hand to " + _next_desk(a, p)
		elif p == &"TWR" and a.phase == P.FINAL and not a.cleared_land and nm < 9.0: text = "Final, %d nm" % maxi(1, roundi(nm)); rank = 60.0 + maxf(0.0, 9.0 - nm) * 34.0; tone = "due"
		elif p == &"TWR" and a.phase == P.LINED_UP and not a.cleared_takeoff: text = "Lined up"; rank = 180.0; tone = "due"
		elif p == &"TWR" and (a.phase == P.CLIMB and a.alt() > 900.0 or a.phase == P.GO_AROUND and a.alt() > 1500.0): text = "Hand to Approach"; rank = 45.0; tone = "due"
		elif p == &"TWR" and a.is_arrival and a.phase in [P.VACATING, P.TAXI_IN] and Airport.pair_of(a.pos) == "" and a.pos.z > -300.0: text = "Hand to Ground"; rank = 45.0; tone = "due"
		elif p == &"APP" and a.is_arrival and a.established: text = "Hand to Tower"; rank = 40.0; tone = "due"
		elif p == &"APP" and not a.is_arrival and a.checked_in and a.alt() > 8500.0: text = "Hand to Center"; rank = 35.0; tone = "due"
		if PanelCommon.sos(a): text = "Emergency" + (", " + text.left(1).to_lower() + text.substr(1) if text != "" else ""); rank += 900.0; tone = "emergency"
		if text != "": out.append({"ac": a, "text": text, "calling": calling, "since": since if calling else -1.0, "rank": rank, "tone": tone})
	out.sort_custom(func(x, y): return x.rank > y.rank if x.rank != y.rank else x.ac.id < y.ac.id)
	return out

## Who gets an aircraft that is finished at a desk.
static func _next_desk(a: Aircraft, p: StringName) -> String:
	match p:
		&"DEL": return "Ground"
		&"GND": return "Tower"
		&"TWR": return "Ground" if a.on_ground else "Approach"
	return "Tower" if a.is_arrival else "Center"

static func _ask_word(key: String) -> String:
	return {"wind": "the wind?", "runway": "which runway?", "approach": "which approach?", "route": "which way?", "entry": "which entry?", "short": "hold where?", "at": "which taxiway?", "freq": "the frequency?", "altimeter": "the altimeter?", "squawk": "the code?", "hdg": "which heading?",
		"ft": "how high?", "kt": "how fast?", "fix": "direct where?", "traffic": "runway clear?", "follow": "follow whom?", "expect": "which runway?", "face": "face where?", "stand": "which stand?"}.get(key, "a detail")

static func _final_nm(a: Aircraft) -> float:
	return -Airport.rwy_local(a.approach_runway, a.pos).x / Units.M_PER_NM if Airport.RWY.has(a.approach_runway) else 99.0

# ------------------------------------------------------------------ set-up
func _ready() -> void:
	UiKit.composer_node = self; process_mode = Node.PROCESS_MODE_ALWAYS
	Bus.selection_changed.connect(_on_select)
	Bus.aircraft_removed.connect(func(a):
		_drafts.erase(a.id); _replies.erase(a.id)
		if a == Game.selected: Game.select(null))
	Bus.request_raised.connect(func(_a): calls_changed.emit()); Bus.request_cleared.connect(func(_a): calls_changed.emit())
	Bus.controller_changed.connect(func(a, _o, _n):      # another desk has it now: a call that was begun here is of no use there
		if a == ac: _on_select(ac, true)
		else: _drafts.erase(a.id))
	Bus.phase_changed.connect(func(a, _o, _n): if a == ac: refresh())
	Bus.command_rejected.connect(func(a, _c, why):
		var r: Dictionary = _replies.get(a.id, {})
		if r.get("wait", false) and str(why).begins_with("No answer"):
			if r.has("grade") and Radio.out_of_order(a.controller) != "": _unsaid(a, r)
			r.wait = false; r.text = "No answer. Is it on this frequency?" if str(why).contains("frequency") else str(why) + "."
		if a == ac: flash(str(why)); reply_changed.emit())
	Bus.radio_message.connect(_on_radio)
	Bus.transmission_started.connect(func(m): _speaking[m.get("pos", &"")] = m; reply_changed.emit())
	Bus.transmission_ended.connect(func(m): _speaking.erase(m.get("pos", &"")); reply_changed.emit())
	Bus.staffing_changed.connect(func(): _on_select(ac, true); calls_changed.emit()); Bus.active_position_changed.connect(func(_p): calls_changed.emit())
	Bus.settings_changed.connect(_on_settings); Bus.game_state_changed.connect(_on_state); Bus.shift_started.connect(func(_c): _fresh())
	if Radio.has_signal("question_asked"): Radio.question_asked.connect(_on_question)
	_level = help(); _on_state(Game.state)

func _exit_tree() -> void:
	if UiKit.composer_node == self: UiKit.composer_node = null

func _on_state(s) -> void:
	if s == Game.State.MENU or s == Game.State.REPORT: _fresh()
	calls_changed.emit()

func _fresh() -> void:
	_drafts.clear(); _replies.clear(); _memory.clear(); _speaking.clear(); stats.clear(); last = {}; streak = 0; best_streak = 0; stack = []; editing = ""; blank = ""; entry = ""; _t0 = -1.0; touches = 0; keys = 0
	calls_changed.emit(); draft_changed.emit(); editing_changed.emit(false); reply_changed.emit()

var _level := "trainee"
func _on_settings() -> void:
	if help() == _level: return
	_level = help()
	for c in stack: _fill(c)
	if editing != "": blank = _next(cmd_of(editing), "")
	editing_changed.emit(false); changed()

# ------------------------------------------------------------------ selection
func _on_select(a, keep := false) -> void:
	if ac != null and not keep:
		if stack.is_empty(): _drafts.erase(ac.id)
		else: _drafts[ac.id] = stack
	if hint != "" and (a != ac or a == null): hint = ""; hint_changed.emit()    # it was about the plane before
	ac = a; entry = ""; _typed = {}; if not keep: left_empty = -1
	if not keep: touches = 0; keys = 0; _t0 = -1.0
	if ac == null: pos = &""; stack = []; descs = []; _sig = ""; editing = ""; blank = ""; selection_changed.emit(false); draft_changed.emit(); calls_changed.emit(); return
	pos = ac.controller if Game.is_player(ac.controller) else &""
	if not keep: stack = _drafts.get(ac.id, []); editing = ""; blank = ""
	elif pos == &"": stack = []; editing = ""; blank = ""
	refresh(); if not keep: stack = stack.filter(func(c): return c.has("_ask") or c.has("_fix") or c.has("_again") or not desc(c.t).is_empty())      # what this desk cannot say does not stand there
	if keep: # another desk's commands do not carry over
		stack = stack.filter(func(c): return not desc(c.t).is_empty())
		if editing != "" and cmd_of(editing).is_empty(): editing = ""; blank = ""
	elif stack.is_empty() and pos != &"": _open_question()
	elif not stack.is_empty(): _fill_all(); editing = stack[-1].t; blank = _next(stack[-1], "")
	selection_changed.emit(keep); draft_changed.emit(); calls_changed.emit()

# ------------------------------------------------------------------ commands
func _available() -> Array:
	if ac == null or pos == &"": return []
	return Fake.commands(ac, pos) if Fake.sim_is_stub() else Sim.available_commands(ac, pos)

func desc(t: String) -> Dictionary:
	for d in descs: if d.t == t: return d
	return {}

## What the tower thinks of a command that is possible but doubtful ("ALB416 is still rolling").
const NOT_ADVICE := ["Already", "Established", "Not ", "Has to", "No ", "Nobody", "Still"]
func warning(d: Dictionary) -> String:
	var w := str(d.get("warning", ""))
	if w != "" and str(d.get("t", "")) == "APPROACH" and ac != null: # a turn or a height in the same call comes first: the approach is judged with those
		var turn := cmd_of("HEADING"); var c := cmd_of("APPROACH"); var rw := str(c.get("runway", ""))
		if turn.has("hdg") and Airport.RWY.has(rw): w = str(Sim.nav.approach_check(ac, rw, str(c.get("kind", "ILS")), float(turn.hdg)).reason)
		if w.begins_with("Too high") and cmd_of("ALTITUDE").has("ft"): return ""
	if w == "" or not d.get("enabled", false) or not d.t in ["CROSS", "TAKEOFF", "LUAW", "LAND", "APPROACH"]: return ""
	for x in NOT_ADVICE: if w.begins_with(x): return ""
	return w

func refresh() -> void:
	descs = _available().filter(func(d): return d.enabled or d.t != "RADAR_CONTACT")
	var s := String(pos)
	for d in descs: s += "|%s,%s,%s,%s,%s,%s" % [d.t, d.label, d.enabled, d.get("primary", false), d.get("reason", ""), d.get("warning", "")]
	if not stack.is_empty(): _fill_all()
	if s == _sig: return
	_sig = s; _assign_keys(); commands_changed.emit()

## Measured values follow the instruments until the call is sent.
func _fill_all() -> void:
	_slot_cache.clear(); var was := hash(stack)
	for c in stack: _fill(c)
	if hash(stack) != was: draft_changed.emit()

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

## The player touches an instruction: into the sentence it goes, and the first open blank opens with it.
func pick(t: String) -> void:
	var d := desc(t)
	if d.is_empty(): return
	if not d.enabled: flash(str(d.get("reason", ""))); return
	var c := cmd_of(t)
	if not c.is_empty():
		if slots(c).is_empty(): remove(t)
		else: open_editor(t)
		return
	c = _add(d)
	if c.is_empty(): return
	if slots(c).is_empty(): editing = c.t; blank = ""; editing_changed.emit(true)
	else: open_editor(t)
	changed()

func _add(d: Dictionary) -> Dictionary:
	if d.is_empty(): return {}
	if is_fix(): stack = _covered()
	if stack.size() >= MAX_CMDS: flash("That is enough for one call"); return {}
	var c := {"t": d.t, "_by": {}}
	for g in CONFLICTS:
		if g.has(c.t): stack = stack.filter(func(q): return q.t == c.t or not g.has(q.t))
	stack.append(c)
	stack.sort_custom(func(a, b): return _rank(a.t) < _rank(b.t))
	if _t0 < 0.0: _t0 = Sim.time
	_fill(c); _follow(c.t)
	return c

func _rank(t: String) -> int:
	var i := ORDER.find(t); return i if i >= 0 else ORDER.size() - 2

func remove(t: String) -> void:
	stack = stack.filter(func(c): return c.t != t)
	if editing == t: editing = ""; blank = ""; entry = ""; editing_changed.emit(true)
	if stack.is_empty(): _t0 = -1.0; if ac != null: left_empty = ac.id      # taken back is taken back, with Backspace as with Erase all
	_follow(t); changed()

var left_empty := -1                    ## the plane whose call the player has erased: nothing is proposed for it again until it asks for something else
func erase() -> void: clear(); if ac != null: left_empty = ac.id
func clear() -> void:
	stack = []; editing = ""; blank = ""; entry = ""; _t0 = -1.0; editing_changed.emit(true); changed()

func changed() -> void: _slot_cache.clear(); draft_changed.emit(); hint_changed.emit()

# ------------------------------------------------------------------ blanks
## The blanks of a command with everything that can go into them. Options the book cannot know (stands, levels, codes) come from the simulation.
func slots(c: Dictionary) -> Array:
	if c.is_empty() or ac == null: return []
	if _slot_cache.has(c.t): return _slot_cache[c.t]
	var out := InstructionBook.slots(c, ac, pos)
	for s in out:
		if s.options.is_empty() or s.key in ["squawk"]:
			for p in desc(c.t).get("params", []): if p.key == s.key: s.options = p.get("options", [])
		elif s.key in ["to", "id", "name", "entry", "sid", "kt", "ft", "alt", "runway"]:   # the same choices, but the simulation knows more about them
			for p in desc(c.t).get("params", []):
				if p.key != s.key: continue
				var notes := {}
				for o in p.get("options", []): notes[str(o.value)] = str(o.get("note", ""))
				for o in s.options: if notes.get(str(o.value), "") != "": o.note = notes[str(o.value)]
		if s.kind == "altitude" and s.options.is_empty() and c.t == "APPROACH":
			var l := [1500] + range(2000, 11001, 1000); var now := int(ac.asg_alt if ac.asg_alt > 0.0 else snappedf(ac.alt(), 100.0))
			for ft in [now, int(InstructionBook.told(stack))]: if ft >= 1000 and ft <= 11000 and not ft in l: l.append(ft); l.sort()      # what it flies now can always be said: over the hills that is 2,500
			s.options = l.map(func(a): return {"value": a, "label": "%d,%03d" % [a / 1000, a % 1000], "note": ""})
	_slot_cache[c.t] = out
	return out

func slot(c: Dictionary, key: String) -> Dictionary:
	for s in slots(c): if s.key == key: return s
	return {}

func current_slot() -> Dictionary: return slot(cmd_of(editing), blank) if blank != "" else {}
func by(c: Dictionary, key: String) -> String: return c.get("_by", {}).get(key, "")
func open_blanks(c: Dictionary) -> Array: return [] if c.has("_fix") else slots(c).filter(func(s): return not s.optional and not c.has(s.key))
func open_count() -> int:
	var n := 0
	for c in stack: n += open_blanks(c).size()
	return n
func ready_to_send() -> bool: return not stack.is_empty() and open_count() == 0

## The next empty blank after `key`, going round once; first the choice the others follow from. "" when all are filled.
func _next(c: Dictionary, key: String) -> String:
	var l := open_blanks(c)
	if l.is_empty(): return ""
	if MAIN.has(c.t) and _level != "expert" and not c.has(MAIN[c.t]): return MAIN[c.t]
	if c.has("_ask"): for s in l: if s.key in c._ask: return s.key
	var all := slots(c); var from := -1
	for i in all.size(): if all[i].key == key: from = i
	for i in all.size():
		var s: Dictionary = all[(from + 1 + i) % all.size()]
		if not s.optional and not c.has(s.key): return s.key
	return ""

func open_editor(t: String, animate := true) -> void:
	var c := cmd_of(t)
	if c.is_empty(): return
	editing = t; entry = ""; _typed = {}; blank = _next(c, "")
	if blank == "" and _level == "trainee" and MAIN.has(t) and t in ["HEADING", "ALTITUDE", "SPEED", "DIRECT"] and by(c, MAIN[t]) == "game": blank = MAIN[t]  # a suggestion, but the choice is the player's
	editing_changed.emit(animate); hint_changed.emit()

func open_blank(t: String, key: String) -> void:
	if slot(cmd_of(t), key).is_empty(): return
	editing = t; blank = key; entry = ""; _typed = {}; editing_changed.emit(true)

## Back to the list of instructions, keeping what is written.
func close_editor(animate := true) -> void:
	if editing == "" and blank == "": return
	editing = ""; blank = ""; entry = ""; editing_changed.emit(animate); hint_changed.emit()

func overview() -> void: blank = ""; entry = ""; editing_changed.emit(true)

func step_blank(d: int) -> void:
	var c := cmd_of(editing); var l := slots(c)
	if l.is_empty(): return
	var i := -1
	for k in l.size(): if l[k].key == blank: i = k
	open_blank(editing, l[posmod(i + d, l.size())].key if i >= 0 else (l[0].key if d > 0 else l[-1].key))

## The player fills in a blank. next: go on to the next empty one (pickers with several parts stay open until done).
func set_value(key: String, v: Variant, next := true) -> void:
	var c := cmd_of(editing); var s := slot(c, key)
	if c.is_empty() or s.is_empty(): return
	if not c.has(key) or typeof(c[key]) != typeof(v) or c[key] != v: _drop_dependants(c, key, v)
	c[key] = v; c._by[key] = "you"; entry = ""; hint = ""
	if key == "route": c.via = SurfaceRoute.say_names(v)
	if s.sticky: _memory[_mem_key(c.t, key)] = v
	_slot_cache.clear(); _fill(c); _slot_cache.clear(); _follow(c.t)
	if next:
		blank = _next(c, key)
		if blank == "": for o in stack: if o != c and not open_blanks(o).is_empty(): editing = o.t; blank = _next(o, ""); break
		editing_changed.emit(true)
	changed()

## A new height in the call is also the height until established, unless the player has said another one.
func _follow(t: String) -> void:
	var c := cmd_of("APPROACH") if t == "ALTITUDE" else {}
	if not c.is_empty(): _slot_cache.clear(); _fill(c); _slot_cache.clear()

func _mem_key(t: String, key: String) -> String: return key if key in ["wind", "altimeter", "info"] else t + "/" + key

func _drop_dependants(c: Dictionary, key: String, v: Variant = null) -> void:
	for k in DEPENDS.get(c.t, {}).get(key, []):
		var hard: bool = k.begins_with("!"); var n: String = k.trim_prefix("!")
		if c.t == "APPROACH" and (str(v) == "VIS") == (n == "sight"): continue      # a height stays when only the kind of beam changes
		if c.has(n) and (hard or by(c, n) != "you"): c.erase(n); c._by.erase(n); if n == "route": c.erase("via")

## Fills in what the help level allows, and what was said before and does not change in between.
func _fill(c: Dictionary) -> void:
	if c.has("_fix"): return
	var b: Dictionary = c._by; var lvl := "trainee" if c.t in InstructionBook.URGENT else _level
	for k in b.keys():
		if b[k] == "game" and not (k in DECISIONS and lvl != "expert"): c.erase(k); b.erase(k)
	var add := {}
	match lvl:
		"trainee": add = _suggest(c)
		"controller":
			var trial := _public(c)
			if c.t == "CONTACT": add.pos = desc(c.t).get("cmd", {}).get("pos", &"GND"); trial.merge(add)
			for i in 2:
				var k := InstructionBook.known(trial, ac, pos, InstructionBook.told(stack))
				for n in k: if not trial.has(n): trial[n] = k[n]; add[n] = k[n]
		"expert": if c.t == "CONTACT": add.pos = desc(c.t).get("cmd", {}).get("pos", &"GND")
	if lvl == "controller" and PanelCommon.guide(c.t) == 0:      # ten clean ones: from now on the real decisions stay open
		for k in YOURS: add.erase(k)
	if lvl == "controller": add.merge(_asked(c), true)
	var allowed := {}
	var trial2 := _public(c); trial2.merge(add)
	for s in InstructionBook.slots(trial2, ac, pos):
		allowed[s.key] = true
		if s.sticky and not c.has(s.key) and not add.has(s.key) and _memory.has(_mem_key(c.t, s.key)) and not _stale(c, s.key, lvl): c[s.key] = _memory[_mem_key(c.t, s.key)]; b[s.key] = "memory"
	for k in add:
		if c.has(k) or not (allowed.has(k) or k == "via"): continue
		c[k] = add[k]
		if k != "via": b[k] = "game"

## What the pilot has named himself stands in the answer to it at every level but the last: he asks to cross 27L, so 27L it is, and then he goes on. It can still be changed.
const ASKED := {"CROSS/CROSS": ["runway", "after"], "TAKEOFF/TAKEOFF": ["runway"], "TAKEOFF/LUAW": ["runway"], "LANDING/LAND": ["runway"], "LANDING/CONTINUE": ["runway"], "TAXI_IN/TAXI_GATE": ["stand"]}
func _asked(c: Dictionary) -> Dictionary:
	var keys: Array = ASKED.get("%s/%s" % [ac.request, c.t], []); var out := {}; if keys.is_empty(): return out
	var t := InstructionBook.truth(_public(c), ac, pos); t["after"] = ""; if ac.stand != "": t["stand"] = ac.stand
	for k in keys: if t.has(k): out[k] = t[k]
	return out

## The wind has turned since it was last said: the blank opens again. An expert has to notice that alone.
func _stale(c: Dictionary, key: String, lvl: String) -> bool:
	if lvl == "expert": return false
	var q := _public(c); q[key] = _memory[_mem_key(c.t, key)]
	return InstructionBook.check(q, ac, pos).any(func(i): return i.key == key and i.level != "missing")

func _public(c: Dictionary) -> Dictionary:
	var q := {}
	for k in c: if not str(k).begins_with("_"): q[k] = c[k]
	return q

## Everything right, the way an instructor would fill it in.
func _suggest(c: Dictionary) -> Dictionary:
	var full := _public(c); var base: Dictionary = desc(c.t).get("cmd", {}).duplicate(true)
	if c.t == "CROSS" and InstructionBook.truth(full, ac, pos).has("runway"): base.erase("runway")
	if c.t == "TAXI":
		if full.has("runway") and full.runway != base.get("runway"): base.erase("entry"); base.erase("route"); base.erase("via")
		if full.has("entry") and full.entry != base.get("entry"): base.erase("route"); base.erase("via")
	if c.t == "TAXI_GATE" and full.has("stand") and full.stand != base.get("stand"): base.erase("route"); base.erase("via")
	if full.has("route"): base.erase("route"); base.erase("via")
	full.merge(base)
	if c.t == "TAXI" and not full.has("entry") and Airport.RWY.has(full.get("runway", "")): full.entry = Airport.entries(full.runway)[0].name
	if c.t in ["TAXI", "TAXI_GATE"] and full.get("route", []).is_empty(): SurfaceRoute.fill(ac, full, [])
	return InstructionBook.complete(full, ac, pos, InstructionBook.told(stack))

# ------------------------------------------------------------------ the call
func chip_text(c: Dictionary) -> String: return SHORT.get(c.t, str(desc(c.t).get("label", String(c.t).capitalize().to_lower().capitalize())))

func _clean(cmds: Array) -> Array: return cmds.map(_public)

func _opts() -> Dictionary: return {"book": true, "answer": stack.any(func(c): return c.has("_ask"))}

func preview() -> String:
	if stack.is_empty(): return ""
	if is_fix(): return str(Phraseology.correction(pos, ac, _public(stack[0])).text)
	return Fake.preview(pos, ac, _clean(stack).map(func(c): return InstructionBook.complete(c, ac, pos))) if Fake.radio_is_stub() else str(Radio.preview(pos, ac, _clean(stack), _opts()))

## The call as words, filled blanks and open blanks: [{t, words: [{text, key, state}]}]
func sentence() -> Array:
	if is_fix(): return [{"t": stack[0].t, "words": _fix_words()}]
	var order := Phraseology.sorted(stack) if Phraseology else stack
	return order.map(func(c): return {"t": c.t, "words": InstructionBook.tokens(_public(c), ac, pos)})

## What stands before the orders: the name of the plane, at the first call also one's own, and "negative" when a wrong readback is put right
func head() -> String:
	if ac == null: return ""
	var n := Phraseology.callsign_text(ac); if is_fix(): return n + ", negative,"
	var own: bool = Radio._greeted.get(ac.id, &"") != pos and pos != &"" and not stack.any(func(c): return c.t in ["GO_AROUND", "CANCEL_TAKEOFF", "LIGHT"]); return "%s, %s," % [n, Phraseology.facility(pos, ac)] if own else n + ","

func seconds() -> float: return maxf(0.0, Sim.time - _t0) if _t0 >= 0.0 else 0.0

func transmit() -> void:
	if ac == null or pos == &"" or stack.is_empty(): return
	refresh()
	if is_fix() or stack[0].has("_again") and stack[0]._again == hash(_clean(stack)): _once_more(); return
	for c in stack:
		var d := desc(c.t)
		if (d.is_empty() or not d.enabled) and not c.has("_ask"): flash("%s is no longer possible%s" % [str(d.get("label", chip_text(c))), ": " + str(d.reason).to_lower() if str(d.get("reason", "")) != "" else ""]); return
	if Radio.has_method("out_of_order") and Radio.out_of_order(pos) != "" and stack.any(func(c): return c.t != "LIGHT"):      # only static: the sentence stays, and nobody counts it. A light signal needs no radio
		Game.set_active_position(pos); Radio.transmit(pos, ac, _clean(stack), _opts())
		stack = stack.filter(func(c): return c.t != "LIGHT")
		if cmd_of(editing).is_empty(): editing = ""; blank = ""
		changed(); return
	var cmds := _clean(stack); var opts := _opts(); var words := preview(); var answer: bool = opts.answer; var said := stack; var light: bool = cmds.all(func(c): return c.t == "LIGHT")
	_replies[ac.id] = {"text": "", "light": light, "atc": words if not light else words.get_slice(": ", 1).left(1).to_upper() + words.get_slice(": ", 1).substr(1), "time": Sim.time, "wait": true, "msg": {}, "can_correct": false, "any": cmds.size() == 1 and cmds[0].t == "SAY_AGAIN", "idle": 0.0}
	Game.set_active_position(pos)
	UiKit.click("confirm")
	_grade(cmds, answer); _replies[ac.id].merge({"grade": last, "stack": said})
	stack = []; _drafts.erase(ac.id); editing = ""; blank = ""; entry = ""; _t0 = -1.0; touches = 0; keys = 0
	Radio.transmit(pos, ac, cmds, opts)
	if Fake.radio_is_stub(): Fake.pretend_radio(get_tree(), pos, ac, words)
	editing_changed.emit(true); changed(); reply_changed.emit()

## The radio died in the middle of the sentence. Nobody heard it, so it does not count, and it is there to be said again.
func _unsaid(a: Aircraft, r: Dictionary) -> void:
	var g: Dictionary = r.grade; r.erase("grade")
	if int(g.points) != 0 and "scoring" in Sim and Sim.scoring != null:
		if g.clean and int(g.streak) == streak and streak > 0: streak -= 1
		Sim.scoring.add(-int(g.points), "Nobody heard the call to %s" % a.callsign, "call", a)
	if a != ac: _drafts.get_or_add(a.id, r.stack)
	elif stack.is_empty() and pos != &"": stack = r.stack; changed()

## Clean calls in a row are worth more and more; one wrong or missing blank ends the row.
func _grade(cmds: Array, answer: bool) -> void:
	var g := InstructionBook.grade(cmds, ac, pos, maxf(seconds(), 0.1), _level)
	var r := {"ac": ac, "ac_id": ac.id, "pos": pos, "types": cmds.map(func(c): return c.t), "points": 0, "clean": g.clean, "quick": g.quick, "right": g.right, "total": g.total, "issues": g.issues, "seconds": seconds(), "touches": touches, "keys": keys, "help": _level, "streak": streak, "time": Sim.time, "real": Time.get_ticks_msec(), "answer": answer}
	var routine: bool = g.total > 0 and not answer and not cmds.any(func(c): return c.t in InstructionBook.URGENT)
	if routine:
		if g.issues.is_empty(): streak += 1; best_streak = maxi(best_streak, streak)
		else: streak = 0
		_learn(cmds, g.issues.is_empty())
		r.streak = streak
		r.points = roundi(g.points * CALL_WEIGHT * ((1.0 + minf(streak, 10) * 0.05) if g.points > 0 else 1.0))
		if r.points != 0 and "scoring" in Sim and Sim.scoring != null and Sim.scoring.has_method("add"):
			Sim.scoring.add(r.points, "Clean call to %s" % ac.callsign if g.issues.is_empty() else "%s: %s %s" % [ac.callsign, {"danger": "dangerously wrong", "wrong": "wrong", "missing": "left out"}[g.issues[0].level], str(g.issues[0].label).to_lower()], "call", ac)
	last = r; stats.append(r)
	if stats.size() > 600: stats.pop_front()
	graded.emit(r)

## How often each kind of call went out without a mistake. At Normal the help fades with it (PanelCommon.guide): five clean ones and the lamp stays dark,
## ten and nothing is filled in that you have to decide. A wrong call takes two back.
func clean_calls(kind: String) -> int: return int((Settings.get_v("game/clean_calls") as Dictionary).get(kind, 0))
func _learn(cmds: Array, clean: bool) -> void:
	if _level != "controller": return
	var n: Dictionary = (Settings.get_v("game/clean_calls") as Dictionary).duplicate()
	for c in cmds: n[c.t] = maxi(0, int(n.get(c.t, 0)) + (1 if clean else -2))
	Settings.set_v("game/clean_calls", n)

func _on_radio(m: Dictionary) -> void:
	if m.get("from") != "PILOT": return
	var id: int = m.get("ac_id", -1)
	if str(m.get("kind", "")) == "BLOCKED": return
	var r: Dictionary = _replies.get(id, {"atc": "", "wait": false})
	# every readback can be challenged, right or wrong: spotting the bad ones is the player's job
	var k := str(m.get("kind", "READBACK")); var answer: bool = k in ["READBACK", "UNABLE", "SAY_AGAIN", "QUESTION"] or r.get("any", false)
	if r.get("wait", false) and not answer: r.text = str(m.text); _replies[id] = r; return # its own call crossed ours
	r.can_correct = r.get("wait", false) and k == "READBACK"; r.wait = false; r.text = str(m.text); r.time = Sim.time; r.msg = m; r.real = Time.get_ticks_msec()
	_replies[id] = r
	if ac != null and id == ac.id: reply_changed.emit()

## The crew misses a blank: the answer is written already, only that blank is open.
func _on_question(a: Aircraft, q: Dictionary) -> void:
	q.since = Sim.time
	calls_changed.emit()
	if a == ac and stack.is_empty() and pos != &"": _open_question(); editing_changed.emit(true); changed()

func _open_question() -> void:
	var q: Dictionary = Radio.pending_question(ac) if Radio.has_method("pending_question") else {}
	if q.is_empty(): return
	var c: Dictionary = q.cmd.duplicate(true); c._by = {}; c._ask = q.keys
	for k in c: if not str(k).begins_with("_") and k != "t": c._by[k] = "you"
	for k in q.keys: c.erase(k); c._by.erase(k)
	stack = [c]; _t0 = Sim.time; _slot_cache.clear(); _fill(c); editing = c.t; blank = _next(c, "")

## "Correct" after any readback, "Repeat" when the pilot asked to hear it again.
func correct() -> void:
	var r: Dictionary = _replies.get(ac.id, {}) if ac else {}
	if r.is_empty(): return
	if wants_repeat():
		if Radio.repeat_last(ac): r.wait = true; r.can_correct = false; UiKit.click("confirm")
	elif r.get("can_correct", false):
		r.can_correct = false
		if Radio.has_method("correct") and Radio.correct(ac): r.wait = true; UiKit.click("confirm")
		else: flash("The readback matched what you said")
	reply_changed.emit()

# ------------------------------------------------------------------ put right, or said once more: it stands there as a sentence first, and goes out like any other
func is_fix() -> bool: return not stack.is_empty() and stack[0].has("_fix")
## A wrong readback as far as the game tells it: {key, right, wrong, cmd}, {} = none, or nobody says so (expert)
func wrong() -> Dictionary: return Radio.pending_error(ac) if can_correct() and _level != "expert" else {}
## The right words, ready to be said. A second touch takes them away again.
func fix() -> void:
	if is_fix(): put_back(); return
	if not can_correct(): return
	var e: Dictionary = Radio.pending_error(ac)
	if e.is_empty(): _replies[ac.id].can_correct = false; flash("It was repeated as you said it"); reply_changed.emit(); return
	var c: Dictionary = e.cmd.duplicate(true); c._by = {}; c._fix = {"cmd": e.cmd, "key": e.key, "before": stack}; for k in e.cmd: if k != "t": c._by[k] = "you"
	stack = [c]; editing = ""; blank = ""; entry = ""; _t0 = Sim.time; editing_changed.emit(true); changed()
## A correction lies on top of the call that was begun: when it is said or put away, that one is there again.
func _covered() -> Array: return stack[0]._fix.before.filter(func(c): return not desc(c.t).is_empty()) if is_fix() else []
func put_back() -> void: var l := _covered(); clear(); if not l.is_empty(): stack = l; _t0 = Sim.time; _fill_all(); changed()
func _fix_words() -> Array:
	var c := _public(stack[0]); var k: String = stack[0]._fix.key; var t := Phraseology.fill(Phraseology._atc_part(c, pos, ac, [c]).replace("{wind}, ", ""), ac); var s := slot(stack[0], k); var v := InstructionBook.value_text(s, c.get(k)).trim_suffix(" kt") if not s.is_empty() else ""; var i := t.find(v) if v != "" else -1
	return [{"text": t.left(i), "key": "", "state": ""}, {"text": v, "key": k, "state": "set"}, {"text": t.substr(i + v.length()), "key": "", "state": ""}].filter(func(w): return w.text != "") if i >= 0 else [{"text": t, "key": k if not s.is_empty() else "", "state": "set" if not s.is_empty() else ""}]
## The pilot has asked to hear it again: the last call stands there by itself, once.
var _offered := {}
func _offer_again() -> void:
	if not wants_repeat(): _offered.erase(ac.id if ac != null else -1); return
	if not stack.is_empty() or _offered.has(ac.id) or not Radio._last_cmds.has(ac.id): return
	_offered[ac.id] = true; stack = Radio._last_cmds[ac.id].cmds.duplicate(true)
	for c in stack: c._by = {}; for k in c.keys(): if k != "t" and not str(k).begins_with("_"): c._by[k] = "you"
	stack[0]._again = hash(_clean(stack)); editing = ""; blank = ""; _t0 = Sim.time; editing_changed.emit(true); changed()
func _once_more() -> void:
	var words := preview(); var c := _public(stack[0]); var ok: bool = c == stack[0]._fix.cmd and Radio.correct(ac) if is_fix() else Radio.repeat_last(ac)
	if not ok and is_fix(): Radio.transmit(pos, ac, [c], {"book": true})      # too late, or another value: then it is a new order
	_replies[ac.id] = {"text": "", "atc": words, "time": Sim.time, "wait": true, "msg": {}, "can_correct": false, "idle": 0.0}; Game.set_active_position(pos); UiKit.click("confirm")
	stack = _covered(); _drafts.erase(ac.id); editing = ""; blank = ""; entry = ""; _t0 = -1.0 if stack.is_empty() else Sim.time; touches = 0; keys = 0; editing_changed.emit(true); changed(); reply_changed.emit()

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

## Radio screens the player can reach from where they stand. The shortcuts only work at a desk: away from it, run back.
## p: only the desk of this position counts, because an aircraft hears nobody else.
var desks: Array = []
func add_desk(d: Object) -> void: desks.append(d)
func at_desk(p := &"") -> bool:
	return desks.any(func(d): return is_instance_valid(d) and d.in_reach() and (p == &"" or d.get("position_id") in [null, p]))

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
		if ac != null: _offer_again()
	calls_changed.emit()

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo or not _live() or not at_desk(): return
	if e.ctrl_pressed or e.meta_pressed or e.alt_pressed or get_viewport().gui_get_focus_owner() is LineEdit: return
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if k == KEY_F and not (blank != "" and current_slot().get("kind", "") == "letter") and not (Game.main and "mods" in Game.main and Game.main.mods.has("hud")): select_next(); get_viewport().set_input_as_handled(); return
	if not is_open() or (pos != &"" and not at_desk(pos)): return
	if type_key(k): keys += 1; get_viewport().set_input_as_handled()

## One key of the keyboard. False = not for us.
func type_key(k: int) -> bool:
	var ch := OS.get_keycode_string(k).trim_prefix("Kp ")
	match k:
		KEY_SPACE, KEY_T:
			if k == KEY_T and current_slot().get("kind", "") == "letter": return type_char("T")
			if stack.is_empty(): return false
			if entry != "": accept_entry()
			transmit()
		KEY_ENTER, KEY_KP_ENTER:
			if stack.is_empty(): return false
			if entry != "" and accept_entry(): return true
			if blank == "": transmit(); return true
			var c := cmd_of(editing); var s := current_slot(); var v: Variant = c.get(blank)
			if v == null and not s.options.is_empty(): v = s.options[0].value
			if v != null: set_value(blank, v); UiKit.click()
		KEY_TAB:
			if editing == "": return false
			step_blank(1); UiKit.click("page")
		KEY_ESCAPE:
			if entry != "": entry = ""; changed()
			elif editing != "": close_editor(); UiKit.click("page")
			else: return false # leaves the desk screen
		KEY_BACKSPACE:
			if entry != "": entry = entry.left(-1); changed()
			elif editing != "": close_editor(); UiKit.click("page")
			elif not stack.is_empty(): remove(stack[-1].t); UiKit.click()
			else: return false
		_:
			if ch.length() != 1: return false
			if ch.is_valid_int() and _goes_on(ch): return true
			if blank != "" and type_char(ch): UiKit.click(); return true
			if blank != "" and ch.is_valid_int() and _leaning(): flash("A word is open: choose one, or press Esc"); return true
			var hit := ""
			for t in _key_of: if _key_of[t] == ch: hit = t
			if hit == "" or pos == &"": return false
			UiKit.click(); pick(hit)
	return true

## More digits belong to the number that was typed last, for a moment: 2 is 2,000 at once, and with 5 0 0 behind it 2,500. None of them reaches the metal keys, where 5 erases everything.
const TYPING_MS := 1500
var _typed := {}
func _goes_on(ch: String) -> bool:
	if _typed.is_empty() or entry != "" or Time.get_ticks_msec() - int(_typed.ms) > TYPING_MS: _typed = {}; return false
	var s := current_slot(); var c := cmd_of(_typed.t); if c.is_empty(): _typed = {}; return false
	var takes: bool = PAD.has(str(s.get("kind", ""))) or s.get("kind", "") == "choice" and s.options.any(func(o): return o.value is int)
	if takes and not (_typed.feet and ch in ["0", "5"]): _typed = {}; return false      # it begins the number after that one; none of them begins with 0 or 5
	_typed.ms = Time.get_ticks_msec(); _typed.s += ch; if not _typed.feet: return true
	var e := editing; var b := blank; editing = _typed.t; var v: Variant = _feet(slot(c, _typed.k), int(_typed.s))
	if v != null and int(v) != int(c.get(_typed.k, 0)): set_value(_typed.k, v, false)
	editing = e; blank = b; changed(); return true
## 2, 25 or 2500: the height that is meant, null = none that can be given here
func _feet(s: Dictionary, n: int) -> Variant:
	var l: Array = s.options.map(func(o): return int(o.value)); var hundreds: bool = editing in ["ALTITUDE", "APPROACH"]
	if l.is_empty(): return null if n <= 0 else n * 100 if n < 1000 else int(snappedf(n, 100.0))      # another plane: 45 or 4500
	for v in [n * 1000, n * 100, n]: if v in l or hundreds and not l.is_empty() and v % 100 == 0 and v >= l.min() and v <= l.max(): return v
	return null
## Somebody leans in to the radio screen: the numbers are its metal keys then
func _leaning() -> bool: return desks.any(func(d): return is_instance_valid(d) and d.get("position_id") in [null, pos] and (d.get("_screen") == null or d._screen.get("focused") == true))

## Digits (and letters for the ATIS) go straight into the open blank. True = used.
func type_char(ch: String) -> bool:
	var s := current_slot()
	if s.is_empty(): return false
	if s.kind == "letter": if ch >= "A" and ch <= "Z": set_value(blank, ch); return true
	if not ch.is_valid_int(): return false
	match str(s.kind):
		"choice", "runway", "traffic", "route": # only where the words are numbers themselves: in a list nobody sees which one is the third
			var o: Array = s.options
			if not o.is_empty() and o.all(func(x): return x.value is int) and s.kind == "choice" and s.key != "cruise": # numbers mean themselves
				for x in o:
					if entry + ch != str(x.value): continue
					if o.any(func(y): return str(y.value).length() > (entry + ch).length() and str(y.value).begins_with(entry + ch)): entry += ch; changed(); return true
					set_value(blank, x.value); return true
				if entry != "" or not o.any(func(y): return str(y.value).begins_with(ch)): return false
				entry = ch; changed(); return true
			return false
	return _digit(s, ch)

const PAD := {"heading": 3, "altitude": 3, "speed": 3, "wind": 7, "miles": 2, "altimeter": 4, "code": 4, "clock": 2}
func _digit(s: Dictionary, ch: String) -> bool:
	if not PAD.has(s.kind) or (s.kind == "code" and int(ch) > 7): return false
	if entry.length() >= int(PAD[s.kind]): entry = ""
	entry += ch
	var full: bool = entry.length() == int(PAD[s.kind])
	if s.kind == "altitude" and not s.options.is_empty() and entry != "1": full = true   # thousands: 4 = 4,000
	if s.kind == "miles" and int(entry) > 4 or s.kind == "clock" and entry != "1": full = true
	if s.kind == "wind" and entry.length() == 5: _take(s, false); return true
	var was := {"t": editing, "k": blank, "s": entry, "feet": s.kind == "altitude", "ms": Time.get_ticks_msec()}
	if full and accept_entry(): _typed = was
	elif full: entry = ""; flash("That is not possible here")
	changed()
	return true

## What the typed digits mean, null when they make no sense.
func entry_value(s: Dictionary) -> Variant:
	if entry == "": return null
	var n := int(entry)
	match str(s.kind):
		"heading": return null if n > 360 or entry.length() < 3 and n > 36 else ((360 if n == 0 else n) if entry.length() == 3 else n * 10)
		"altitude":
			return _feet(s, n)
		"speed": return n if n >= 100 and n <= 350 else null
		"miles": return n if n > 0 else null
		"clock": return n if n >= 1 and n <= 12 else null
		"altimeter": return n if n >= 2800 and n <= 3100 else null
		"code": return entry if entry.length() == 4 else null
		"choice": return n
		"wind":
			if entry.length() < 5: return null
			var d := int(entry.left(3)); if d > 360: return null
			return {"dir": 360 if d == 0 else roundi(d / 10.0) * 10, "kt": int(entry.substr(3, 2)), "gust": int(entry.substr(5, 2)) if entry.length() == 7 else 0}
	return null

func accept_entry() -> bool:
	var s := current_slot(); var v: Variant = entry_value(s)
	if s.is_empty() or v == null: return false
	set_value(s.key, v); return true

func _take(s: Dictionary, next: bool) -> void:
	var v: Variant = entry_value(s); var e := entry
	if v == null: entry = ""; flash("That is not possible here"); return
	set_value(s.key, v, next); entry = e; changed()

## Ways to taxi, best first: [{value, via, label, note}]
func route_options() -> Array:
	var c := cmd_of(editing); var goal := SurfaceRoute.goal_of(c)
	if ac == null or goal == "" or goal == "S": return []
	var o := SurfaceRoute.suggestions(ac, goal)
	if o.is_empty():
		var q := {"t": c.t, "entry": c.get("entry", ""), "stand": c.get("stand", "")}
		if SurfaceRoute.fill(ac, q, []): o = [{"value": q.route, "via": q.via, "label": ", ".join(q.via), "note": SurfaceRoute.describe(q.route)}]
	return o
