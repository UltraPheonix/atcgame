extends PanelCommon
## Flight plan: the flight that Delivery gives its route to. On top who it is; then a table with what the plan says, what you are going to say and what the
## pilot read back; below it the facts to compare before you speak, a compass with the ways out, the whole sentence, and what the white key does next.
## The values are set with the metal knobs under the screen. Plans can carry mistakes: the page lays the facts side by side and leaves it to the player to see it.

const COL := [0.0, 262.0, 612.0, 956.0]                       ## caption, plan, you say, read back
const HALF := 760.0                                               ## where the lower half is parted: what to compare, the compass
const HEARD := [["dest", "Flies to"], ["sid", "Way out"], ["alt", "First height"], ["cruise", "Later height"], ["freq", "Radio after take-off"], ["squawk", "Radar code"]]
const FL_NOTE := ["even", "odd"]
const HEAD_H := 90.0
const ROW_H := 66.0
const FACT_H := 50.0

var ac: Aircraft = null
var work := {}                   ## aircraft id -> {draft, stage: draft|sent|heard|done|handed, cmd, heard, text, t, note, checks}
var _words := ""
var _new := ""                   ## the code the computer gave
var _check_y := 0.0

func build() -> void:
	Bus.selection_changed.connect(func(_a): tick(0.0)); Bus.radio_message.connect(_on_radio); Bus.aircraft_removed.connect(func(a): work.erase(a.id); if ac == a: ac = null)
	Bus.staffing_changed.connect(func(): tick(0.0)); Bus.settings_changed.connect(func(): tick(0.0))

func fresh() -> void:
	work.clear(); ac = null

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	var ways: Array = ["SALTY", "EMBER", "DUNES", "WESTN"].map(func(k): return Airport.DEP_FIXES[k].sid)
	return [
		{"kind": "list", "id": "pick", "text": "Turn: next flight", "say": "next flight, press: who waits longest", "write": step, "press": _longest},
		{"kind": "turn", "id": "way", "text": "Way out", "names": ["N", "E", "S", "W"], "values": ways, "read": func(): return _now("sid"), "write": func(v): _set_value("sid", v)},
		{"kind": "turn", "id": "height", "text": "First height", "names": ["3", "4", "5", "6", "7"], "values": [3000, 4000, 5000, 6000, 7000], "read": func(): return _now("alt"), "write": func(v): _set_value("alt", v)},
		{"kind": "knob", "id": "cruise", "text": "Later height", "min": 30.0, "max": 430.0, "step": 10.0, "read": _cruise, "write": func(v): _set_value("cruise", int(v))},
		{"kind": "keys", "cols": 3, "keys": [
			{"id": "code", "text": "New code", "say": "ask the computer for another radar code", "press": _new_code, "lamp": func(): return "wait" if ac != null and PanelCommon.guide("CLEARANCE") == 2 and _stage() == "draft" and not _used(str(_now("squawk"))).is_empty() else ""},
			{"id": "standby", "text": "Stand by", "say": "tell the pilot to wait a moment", "press": stand_by},
			{"id": "correct", "text": "Correct it", "say": "the pilot read it back wrong: say it again", "press": correct, "lamp": func(): return "wait" if _stage() == "heard" else ""}]},
		{"kind": "wide", "id": "go", "text": "Next step", "say": func(): return next_step(), "press": go, "lamp": func(): return "white" if _stage() in ["draft", "heard", "done"] and mine() else ""}]

func _longest() -> void: var w := waiting(); if not w.is_empty(): PanelCommon.pick(w[0])
func _stage() -> String: return str(job().get("stage", ""))
func _cruise() -> float: var v: Variant = _now("cruise"); return float(v) if v != null else 30.0
func _now(k: String) -> Variant: var w := job(); return null if w.is_empty() else (w.draft if w.stage == "draft" else w.cmd).get(k)

## Everybody who can stand on this desk, in the order of the knob: who calls, who has the route already, who comes later.
func queue() -> Array:
	var l := Sim.aircraft.filter(func(a): return handles(a) and a.request == &""); l.sort_custom(func(a, b): return a.sched_time < b.sched_time if a.has_clearance == b.has_clearance else a.has_clearance); return waiting() + l
func step(by: int) -> void:
	var l := queue(); if l.is_empty(): return
	var i := l.find(ac); PanelCommon.pick(l[posmod(i + by, l.size()) if i >= 0 else 0]); tick(0.0)

## What the white key does now.
func next_step() -> String:
	if ac == null: return "Nobody is on this screen"
	match _stage():
		"draft": return "Say it to %s" % ac.callsign if missing().is_empty() else "Still to choose: " + ", ".join(missing())
		"sent": return "Wait for the pilot"
		"heard": return "Everything is right"
		"done": return "Send %s to Ground" % ac.callsign
	return "Next flight"
func go() -> void:
	if not mine() or ac == null: UiKit.click("error"); return
	var st := _stage()
	if st == "draft" and missing().is_empty(): read()
	elif st == "heard" and _progress(job()) >= 1.0: accept()
	elif st == "done" and ac.has_clearance: hand_over()
	elif st == "handed": step(1)
	else: UiKit.click("error")
func stand_by() -> void:
	if ac == null or not mine() or ac.request == &"" or _stage() != "draft": UiKit.click("error"); return
	Radio.transmit(&"DEL", ac, [{"t": "STANDBY"}]); job().note = "They wait until you call"; tick(0.0)

# ------------------------------------------------------------------ the flight on the desk
func mine() -> bool: return Game.is_player(&"DEL")

static func handles(a: Aircraft) -> bool:
	return a != null and not a.is_arrival and a.phase == Aircraft.Phase.PARKED and a.controller in [&"DEL", &""]

func waiting() -> Array:
	var l := Sim.aircraft.filter(func(a): return handles(a) and a.request != &"")
	l.sort_custom(func(a, b): return a.request_time < b.request_time)
	return l

func _choose() -> void:
	if handles(Game.selected) and Sim.aircraft.has(Game.selected): _show(Game.selected); return
	if ac != null and Sim.aircraft.has(ac) and handles(ac): return
	var w := queue() # nobody at the gates any more: the last one that went to Ground stays to be read
	if w.is_empty(): w = Sim.aircraft.filter(func(a): return not a.is_arrival and a.on_ground and a.phase != PH.CRASHED)
	_show(w[0] if not w.is_empty() else null)

func _show(a: Aircraft) -> void:
	if a == ac: return
	ac = a; _new = ""

func job() -> Dictionary:
	if ac == null: return {}
	if not work.has(ac.id):
		# Easy: everything is filled in. Normal: what the computer knows by itself; the way out and the first height are yours. Expert: nothing
		var full := filed(ac); var draft: Dictionary = full if PanelCommon.guide("CLEARANCE") == 2 else ({"cruise": full.cruise, "squawk": full.squawk} if PanelCommon.help() == "controller" else {})
		work[ac.id] = {"stage": "draft", "draft": draft.duplicate(), "cmd": {}, "heard": {}, "text": "", "t": 0.0, "note": "", "checks": {}, "filed": filed(ac)}
	var w: Dictionary = work[ac.id]
	if ac.has_clearance and w.stage in ["draft", "sent"] and w.cmd.is_empty(): w.stage = "done"; w.cmd = {"dest": ac.destination, "sid": ac.sid, "alt": ac.initial_alt, "cruise": ac.cruise_fl, "squawk": ac.squawk, "freq": Airport.FREQ[&"APP"]}; w.heard = w.cmd
	_unanswered(w)
	return w

## A call that nobody answered: the radio is dead, or the crew did not take it. The page must not wait for ever.
func _unanswered(w: Dictionary) -> void:
	if not w.stage in ["sent", "handed"] or _under_way(ac): return
	if w.stage == "sent":
		var c: Dictionary = w.cmd; var taken: bool = ac.has_clearance and ac.sid == str(c.get("sid", "")) and ac.initial_alt == int(c.get("alt", 0)) and ac.cruise_fl == int(c.get("cruise", 0)) and ac.squawk == str(c.get("squawk", ""))
		for k in ["sid", "alt", "cruise", "squawk"]: if c.has(k): w.draft[k] = c[k]
		w.stage = "done" if taken else "draft"; w.note = "" if taken else _nobody("No answer. Say it once more")
	elif ac.controller == &"DEL" and Radio.pending_error(ac).is_empty(): w.stage = "done"; w.note = _nobody("No answer. Send it once more")

static func _nobody(else_say: String) -> String: return "Nobody heard that. The radio is dead" if Radio.out_of_order(&"DEL") != "" else else_say
## Still on its way to this crew: waiting for a free moment, on the air, or about to be answered.
static func _under_way(a: Aircraft) -> bool: return Radio.in_conversation(a) or Radio.channels[&"DEL"].queue.any(func(q): return q.type == "ATC" and q.ac == a)

static func filed(a: Aircraft) -> Dictionary:
	return {"sid": a.sid if a.sid != "" else str(Airport.DEP_FIXES.get(a.fix, {}).get("sid", "")), "alt": 5000, "cruise": a.cruise_fl, "squawk": a.squawk}

static func level_text(fl: int) -> String:
	return "FL%03d" % fl if fl >= 180 else PanelCommon.thousands(fl * 100)

func _set_value(k: String, v: Variant) -> void:
	var w := job()
	if w.is_empty() or w.stage != "draft": return
	w.draft[k] = v; w.note = ""
	var c := UiKit.composer() # already being written on the command screen: keep both the same
	if c != null and c.has_method("pending_cmd") and Game.selected == ac and not c.pending_cmd("CLEARANCE").is_empty(): c.propose(command())
	tick(0.0)

## A code nobody else uses. A filed code that is free stays: the computer never swaps one without a reason.
func _new_code() -> void:
	var w := job()
	if w.is_empty(): return
	var planned := str(ac.tags.get("plan", {}).get("squawk", ""))
	if same_code(ac).is_empty() and (planned == "" or planned == ac.squawk): _set_value("squawk", ac.squawk); w.note = "%s is free: the computer keeps it" % ac.squawk; return
	if planned != "" and planned != ac.squawk: _new = planned; _set_value("squawk", planned); return
	var used := {}
	for a in Sim.aircraft: used[a.squawk] = true
	var c := "";
	for i in 200:
		c = "%d%d%d%d" % [randi_range(1, 6), randi_range(0, 7), randi_range(0, 7), randi_range(1, 7)]
		if not used.has(c): break
	_new = c; _set_value("squawk", c)

static func same_code(a: Aircraft) -> Array:
	return Sim.aircraft.filter(func(o): return o != a and o.squawk == a.squawk and a.squawk != "" and o.phase != Aircraft.Phase.ARRIVED)
func _used(code: String) -> Array: return Sim.aircraft.filter(func(o): return o != ac and o.squawk == code and code != "" and code != "<null>" and o.phase != PH.ARRIVED)

func command() -> Dictionary:
	var c := {"t": "CLEARANCE", "dest": ac.destination, "after": 10, "freq": Airport.FREQ[&"APP"]}
	c.merge(job().draft, true)
	return c

func missing() -> Array:
	var d: Dictionary = job().get("draft", {}); var out := []
	for k in [["sid", "the way out"], ["alt", "the first height"], ["cruise", "the later height"], ["squawk", "a code"]]:
		if not d.has(k[0]) or str(d[k[0]]) == "": out.append(k[1])
	return out

# ------------------------------------------------------------------ talking
func read() -> void:
	if ac == null or not mine() or not missing().is_empty(): return
	var w := job(); w.cmd = command(); w.stage = "sent"; w.t = Sim.time; w.heard = {}; w.text = ""; w.note = ""
	Radio.transmit(&"DEL", ac, [w.cmd])
	tick(0.0)

func _on_radio(m: Dictionary) -> void:
	if m.get("pos", &"") != &"DEL": return
	var id: int = m.get("ac_id", -1); var a: Aircraft = null
	for x in Sim.aircraft: if x.id == id: a = x
	if a == null: return
	if m.from == "ATC":
		if m.get("kind", "") != "CLEARANCE" and m.get("kind", "") != "NEGATIVE": return
		if not m.get("player", false): return
		var last = Radio.get("_last_cmds") # sent from the command screen: follow it here too
		if last is Dictionary and last.has(id) and (not work.has(id) or work[id].stage in ["draft", "done"]):
			for c in last[id].cmds:
				if c.t == "CLEARANCE":
					var keep := ac; ac = a; var w := job(); ac = keep
					w.cmd = c.duplicate(); w.stage = "sent"; w.t = Sim.time; w.heard = {}; w.text = ""; w.note = ""
		return
	if not work.has(id): return
	var w: Dictionary = work[id]
	if w.stage != "sent" or not m.get("kind", "") in ["READBACK", "SAY_AGAIN", "UNABLE"]: return
	if m.kind != "READBACK": w.stage = "draft"; w.note = "The pilot did not get that. Read it once more" if m.kind == "SAY_AGAIN" else "The pilot cannot take that clearance"; return
	w.stage = "heard"; w.text = m.text; w.t = Sim.time; w.dur = float(m.get("dur", 4.0))
	w.heard = w.cmd.duplicate(); var e: Dictionary = Radio.pending_error(a) if Radio.has_method("pending_error") else {}
	if e.has("key"): w.heard[e.key] = e.wrong

func accept() -> void:
	var w := job()
	if w.get("stage", "") != "heard": return
	w.stage = "done"; w.note = ""; Bus.ui_sound.emit("confirm"); tick(0.0)

func correct() -> void:
	var w := job()
	if w.get("stage", "") == "done" and ac.has_clearance and handles(ac) and mine():      # noticed later: say it again, right this time
		w.draft = {"sid": w.cmd.get("sid", ac.sid), "alt": w.cmd.get("alt", ac.initial_alt), "cruise": w.cmd.get("cruise", ac.cruise_fl), "squawk": w.cmd.get("squawk", ac.squawk)}
		w.stage = "draft"; w.heard = {}; w.text = ""; w.note = "Change what was wrong, then say it again"; tick(0.0); return
	if w.get("stage", "") != "heard": return
	if Radio.out_of_order(&"DEL") != "": Radio.transmit(&"DEL", ac, [w.cmd]); w.note = "Only static. Say it again when the radio works"; tick(0.0); return
	if Radio.has_method("correct") and Radio.correct(ac): w.stage = "sent"; w.t = Sim.time; w.heard = {}; w.text = ""; w.note = "Correcting"
	elif wrong_keys(w).is_empty(): w.note = "They had it right. Nothing to correct"; Bus.ui_sound.emit("error")
	else: w.stage = "sent"; w.t = Sim.time; w.heard = {}; Radio.transmit(&"DEL", ac, [w.cmd]); w.note = "Reading it again"
	tick(0.0)

static func wrong_keys(w: Dictionary) -> Array:
	return HEARD.map(func(h): return h[0]).filter(func(k): return w.cmd.has(k) and w.heard.has(k) and str(w.cmd[k]) != str(w.heard[k]))

func hand_over() -> void:
	if ac == null or not ac.has_clearance: return
	var dead := Radio.out_of_order(&"DEL") != ""
	if not dead: job().stage = "handed"
	Radio.transmit(&"DEL", ac, [{"t": "CONTACT", "pos": &"GND", "freq": Airport.FREQ[&"GND"]}])
	if dead: job().note = "Nobody heard that. The radio is dead"; tick(0.0); return
	job().note = ""
	var w := waiting().filter(func(a): return a != ac)
	if not w.is_empty(): PanelCommon.pick(w[0])
	tick(0.0)

# ------------------------------------------------------------------ every tenth of a second
func tick(_d: float) -> void:
	_choose(); var w := job()
	if not w.is_empty() and w.stage == "draft": var miss := missing(); _words = PanelCommon.full_freqs(Radio.preview(&"DEL", ac, [command()])) if miss.is_empty() else ""
	again()

func _progress(w: Dictionary) -> float:
	return clampf((Sim.time - float(w.get("t", 0.0))) / maxf(float(w.get("dur", 4.0)), 0.1), 0.0, 1.0)

func look() -> Variant:
	var l := [UiKit.clock_s(), mine(), waiting().size(), Sim.atis.get("letter", "A")]
	if ac == null: return l
	var w := job(); l.append_array([ac.id, ac.stand, ac.request, ac.has_clearance, ac.controller, w.stage, w.note, str(w.draft), str(w.cmd), str(w.heard), int(_progress(w) * 60.0), w.text, _words, str(w.checks), PanelCommon.guide("CLEARANCE"), str(facts()), _rest(), int(waited(ac))]); return l

func _nm() -> int:
	if ac.tags.has("dist"): return roundi(ac.tags.dist)
	return roundi(_airport().get("dist", 0.0))

func _airport() -> Dictionary:
	return load("res://sim/flight_plans.gd").airports().get(ac.destination, {}) if ResourceLoader.exists("res://sim/flight_plans.gd") else {}

func course() -> float:
	if ac.tags.has("course"): return float(ac.tags.course)
	var a := _airport()
	if a.has("bearing"): return a.bearing
	return Units.bearing(Vector3.ZERO, Airport.fix_pos(ac.fix)) if Airport.FIXES.has(ac.fix) else 90.0

## Facts to compare: {key, text, good}. `good` is only shown as long as the game helps.
func facts() -> Array:
	var w := job(); var d: Dictionary = w.draft if w.stage == "draft" else w.cmd
	var sid := str(d.get("sid", w.filed.sid)); var cr := int(d.get("cruise", w.filed.cruise)); var code := str(d.get("squawk", w.filed.squawk)); var c := course(); var east := fposmod(c, 360.0) < 180.0
	var fix := ""
	for k in Airport.DEP_FIXES: if Airport.DEP_FIXES[k].sid == sid: fix = k
	var used := _used(code)
	return [
		{"key": "sid", "text": "The route leaves over %s. %s goes to %s" % [ac.fix, sid, fix if fix != "" else "nowhere"], "good": fix == ac.fix},
		{"key": "cruise", "text": "It flies %s, so an %s height. %s is %s" % ["east" if east else "west", "odd" if east else "even", level_text(cr), FL_NOTE[(cr / 10) % 2]], "good": ((cr / 10) % 2 == 1) == east},
		{"key": "squawk", "text": "Code %s is %s" % [code, "free" if used.is_empty() else "also used by " + used[0].callsign], "good": used.is_empty()},
		{"key": "atis", "text": "Airport information %s is %s" % [Sim.atis.get("letter", "A"), "out of date" if Sim.atis.get("stale", false) else "up to date"], "good": not Sim.atis.get("stale", false)}]

func _gui_input(e: InputEvent) -> void: # without help the boxes are the player's own ticks
	if not (e is InputEventMouseButton and e.pressed): return
	accept_event()
	if e.button_index == MOUSE_BUTTON_WHEEL_UP: step(-1); return
	if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: step(1); return
	if e.button_index != MOUSE_BUTTON_LEFT or ac == null or PanelCommon.guide("CLEARANCE") == 2: return
	if Rect2(0, _check_y, HALF, FACT_H * 4.0).has_point(e.position):
		var k: String = facts()[clampi(int((e.position.y - _check_y) / FACT_H), 0, 3)].key; var c: Dictionary = job().checks; c[k] = not c.get(k, false); Bus.ui_sound.emit("click"); tick(0.0)

# ------------------------------------------------------------------ the page
func paint() -> void:
	var n := waiting().size()
	UiKit.top(self, size.x, "Flight plan", ("Delivery, %s" % Airport.FREQ[&"DEL"] if mine() else "a colleague works here") + (", %d waiting" % n if n > 0 else ", nobody waits"))
	if ac == null:
		UiKit.label(self, Rect2(0, 420, size.x, 44), "All flights have their route", 30, UiKit.DIM, UiKit.CENTER); UiKit.label(self, Rect2(0, 470, size.x, 34), "The next plan comes up here by itself", 22, UiKit.FAINT, UiKit.CENTER); return
	var w := job(); var y := UiKit.TOP_H; var st: String = w.stage; var nm := _nm()
	var word: Dictionary = {"cap": "Asks for its route", "val": UiKit.mmss(waited(ac)), "wait": true} if ac.request == &"CLEARANCE" else {"cap": "Now", "val": "Wants Ground" if ac.request == &"HANDOFF" else ("With " + desk_name(ac.controller) if not handles(ac) else ("Has its route" if ac.has_clearance else "Not called yet"))}
	if PanelCommon.sos(ac): word = {"cap": trouble(ac), "val": "Needs help", "bad": true}
	var rw: String = ac.assigned_runway if Airport.RWY.has(ac.assigned_runway) else (str(Sim.rwy_config.dep[0]) if not Sim.rwy_config.dep.is_empty() else "")
	UiKit.row(self, Rect2(0, y, size.x, HEAD_H), [{"head": true, "w": 230, "val": ac.callsign, "cap": StripLogic.type_name(ac.type)}, {"w": 100, "cap": "Gate", "val": ac.stand}, {"w": 134, "cap": "Late since" if ac.sched_time < Sim.time else "Leaves at", "val": clock_at(ac.sched_time) if ac.sched_time > 0.0 else "any time"},
		{"w": 270, "cap": "Flies to", "val": PanelCommon.city(ac.destination, ac.dest_name)}, {"w": 118, "cap": "Miles", "val": PanelCommon.thousands(nm) if nm > 0 else "local"}, {"w": 106, "cap": "Runway", "val": rw if rw != "" else "none", "bad": rw != "" and PanelCommon.closed_reason(Airport.RWY[rw].pair) != ""}, word], {"fit": 1180.0, "side": "dep"}); y += HEAD_H
	_table(y, w); y += UiKit.BAY_H + HEARD.size() * ROW_H
	_checks(y, w); _rose(Rect2(HALF, y, size.x - HALF, UiKit.BAY_H + FACT_H * 4.0)); y += UiKit.BAY_H + FACT_H * 4.0
	_sentence(y, w, st)

func _table(y: float, w: Dictionary) -> void:
	var said: Dictionary = w.draft if w.stage == "draft" else w.cmd; var k := _progress(w) if w.stage == "heard" else 1.0; var tell: bool = PanelCommon.guide("CLEARANCE") == 2 and w.stage != "draft"
	UiKit.headline(self, y, size.x, "Route", "", ""); for q in [["The plan says", 1], ["You say", 2], ["Your knob" if w.stage == "draft" else "The pilot read back", 3]]: UiKit.label(self, Rect2(COL[q[1]] + 16, y, 280, UiKit.BAY_H), q[0], UiKit.S_HEAD, UiKit.DIM)
	y += UiKit.BAY_H; var plan: Dictionary = {"dest": ac.destination, "sid": w.filed.sid, "alt": null, "cruise": w.filed.cruise, "freq": null, "squawk": w.filed.squawk}
	var hint := {"dest": "", "sid": "Way out: N, E, S or W", "alt": "First height, in thousands", "cruise": "Later height: turn it", "freq": "", "squawk": "Key: New code"}
	for i in HEARD.size():
		var h: Array = HEARD[i]; var r := Rect2(0, y, size.x, ROW_H); var v: Variant = said.get(h[0]) if not h[0] in ["dest", "freq"] else {"dest": ac.destination, "freq": Airport.FREQ[&"APP"]}[h[0]]; var open: bool = v == null or str(v) == ""
		if open and w.stage == "draft": draw_rect(Rect2(COL[2], y, COL[3] - COL[2], ROW_H), UiKit.WAIT_BG)
		UiKit.label(self, Rect2(18, y, COL[1] - 26, ROW_H), h[1], UiKit.S_KEY, UiKit.DIM)
		UiKit.label(self, Rect2(COL[1] + 16, y, COL[2] - COL[1] - 26, ROW_H), _long(h[0], plan[h[0]]) if plan[h[0]] != null and str(plan[h[0]]) != "" else ("no code yet" if h[0] == "squawk" else "5,000, the usual" if h[0] == "alt" else "always the same"), UiKit.S_KEY, UiKit.DIM if plan[h[0]] == null else UiKit.TEXT)
		UiKit.label(self, Rect2(COL[2] + 16, y, COL[3] - COL[2] - 26, ROW_H), _long(h[0], v) if not open else "not chosen", UiKit.S_VALUE, UiKit.WAIT if open else UiKit.ON, UiKit.LEFT, not open)
		var q := Rect2(COL[3] + 16, y, size.x - COL[3] - 30, ROW_H)
		if w.stage == "draft": UiKit.label(self, q, hint[h[0]], UiKit.S_KEY, UiKit.FAINT)
		elif not w.heard.is_empty() and k * (HEARD.size() + 0.5) > i + 0.5: # filled in as the pilot says it
			var o := _long(h[0], w.heard.get(h[0])); var diff: bool = str(w.heard.get(h[0])) != str(w.cmd.get(h[0])) and w.cmd.has(h[0])
			if diff and tell: draw_rect(Rect2(COL[3], y, size.x - COL[3], ROW_H), UiKit.WAIT_BG)
			UiKit.label(self, q, o, UiKit.S_VALUE, UiKit.WAIT if diff and tell else UiKit.TEXT, UiKit.LEFT, true)
			if tell and diff: UiKit.cross(self, Vector2(size.x - 30, y + ROW_H * 0.5), 7.0, UiKit.WAIT, 3.0)
			elif tell: UiKit.tick(self, Vector2(size.x - 30, y + ROW_H * 0.5), 7.0, UiKit.GO, 3.0)
		elif w.stage in ["sent", "heard"]: UiKit.label(self, q, "listening" if w.stage == "heard" else "waiting for the pilot", UiKit.S_KEY, UiKit.FAINT)
		y += ROW_H; UiKit.hline(self, 0, size.x, y)
	for i in [1, 2, 3]: UiKit.vline(self, COL[i], y - HEARD.size() * ROW_H, y)

func _checks(y: float, w: Dictionary) -> void:
	var show := PanelCommon.guide("CLEARANCE") == 2; var l := facts(); var bad := l.filter(func(f): return not f.good).size()
	UiKit.headline(self, y, size.x, "", ""); UiKit.headline(self, y, HALF, "Compare first", "", ("%d not right" % bad if bad > 0 else "all right") if show else "touch what you have checked", UiKit.WAIT if show and bad > 0 else UiKit.DIM); y += UiKit.BAY_H; _check_y = y
	for f in l:
		var c := Vector2(32, y + FACT_H * 0.5); var wrong: bool = show and not f.good; var ticked: bool = f.good if show else w.checks.get(f.key, false)
		if wrong: draw_rect(Rect2(0, y, HALF, FACT_H), UiKit.WAIT_BG); UiKit.label(self, Rect2(c.x - 12, y, 24, FACT_H), "!", 25, UiKit.WAIT, UiKit.CENTER, true)
		else:
			draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), UiKit.LINE2, false, 2.0)
			if ticked: UiKit.tick(self, c, 7.0, UiKit.GO, 3.0)
		UiKit.label(self, Rect2(58, y, HALF - 66.0, FACT_H), f.text, UiKit.S_FACT, UiKit.WAIT if wrong else UiKit.TEXT); y += FACT_H; UiKit.hline(self, 0, HALF, y)

## A compass with the four ways out: where the flight goes and which way leaves in that direction. East of the line fly the odd heights, west of it the even ones.
func _rose(r: Rect2) -> void:
	UiKit.label(self, Rect2(r.position.x + UiKit.SIDE, r.position.y, r.size.x - UiKit.SIDE * 2.0, UiKit.BAY_H), "Where it goes", UiKit.S_HEAD, UiKit.TEXT, UiKit.LEFT, true); UiKit.vline(self, r.position.x, r.position.y, r.end.y)
	var c := Vector2(r.position.x + r.size.x * 0.5, r.position.y + UiKit.BAY_H + (r.size.y - UiKit.BAY_H) * 0.5); var rad := 76.0; var crs := course(); var up := Vector2(0, -1)
	draw_arc(c, rad, 0, TAU, 72, UiKit.LINE2, 2.0, true); draw_line(c - Vector2(0, rad), c + Vector2(0, rad), UiKit.LINE, 2.0)
	for a in range(0, 360, 30): var v := up.rotated(deg_to_rad(a)); draw_line(c + v * rad, c + v * (rad - (10 if a % 90 == 0 else 6)), UiKit.M_MARK, 2.0, true)
	var said := job(); var sid := str((said.draft if said.stage == "draft" else said.cmd).get("sid", ""))
	for k in Airport.DEP_FIXES:
		var p: Vector2 = Airport.FIXES[k]; var v := Vector2(p.x, -p.y).normalized(); var on: bool = Airport.DEP_FIXES[k].sid == sid; var at := c + v * (rad + 4.0); var nw := UiKit.width(Airport.DEP_FIXES[k].sid, 19, on) + 4.0
		if on: draw_line(c, c + v * rad, UiKit.ON, 3.0, true)
		var q := Rect2(at.x - nw * 0.5 + v.x * (nw * 0.5 + 6.0), at.y - 11 + v.y * 9.0, nw, 22); if absf(v.x) < 0.5: q.position.x = c.x + 52.0; q.position.y = at.y - 11 - v.y * 6.0
		UiKit.label(self, q, Airport.DEP_FIXES[k].sid, 19, UiKit.ON if on else UiKit.FAINT, UiKit.LEFT, on)
	PanelCommon.arrow(self, c, c + up.rotated(deg_to_rad(crs)) * (rad - 8.0), UiKit.DEP, 3.0, 11.0); draw_circle(c, 4.0, UiKit.TEXT, true, -1.0, true)
	UiKit.label(self, Rect2(r.position.x + 14, r.end.y - 34, 130, 28), "even heights", 19, UiKit.FAINT); UiKit.label(self, Rect2(r.end.x - 144, r.end.y - 34, 130, 28), "odd heights", 19, UiKit.FAINT, UiKit.RIGHT)
	UiKit.label(self, Rect2(r.position.x + 14, r.position.y + UiKit.BAY_H + 4, 150, 28), "heading %s" % Units.hdg3(crs), 19, UiKit.DEP)

## The whole sentence, and under it what happens next.
func _sentence(y: float, w: Dictionary, st: String) -> void:
	var foot := size.y - 74.0; var title := "You will say"; var txt := _words; var col := UiKit.TEXT
	match st:
		"draft":
			if txt == "": txt = "Still to choose: " + ", ".join(missing()) + "."; col = UiKit.WAIT
		"sent": title = "You are speaking" if Radio.busy(&"DEL") and Radio.speaking(&"DEL").get("from", "") == "ATC" else "Waiting for the pilot"; txt = PanelCommon.full_freqs(Radio.preview(&"DEL", ac, [w.cmd])); col = UiKit.DIM
		"heard", "done", "handed": title = "The pilot said"; txt = PanelCommon.full_freqs(w.text) if w.text != "" else "%s has its route as shown above." % ac.callsign; txt = txt.substr(0, int(txt.length() * (_progress(w) if st == "heard" else 1.0)))
	UiKit.headline(self, y, size.x, title, "", ""); y += UiKit.BAY_H; var fs := UiKit.S_SAY; var lines := UiKit.wrap(txt, size.x - 40.0, fs); var lh := 38.0
	if lines.size() * lh > foot - y - 12.0: fs = 21; lines = UiKit.wrap(txt, size.x - 40.0, fs); lh = 30.0
	var ty := y + 34.0
	for l in lines: if ty < foot - 6.0: UiKit.text(self, Vector2(18, ty), l, fs, col); ty += lh
	# the last line: what the white key does, and a word about it
	var act: bool = mine() and st in ["draft", "heard", "done", "handed"] and (st != "draft" or missing().is_empty()) and (st != "heard" or _progress(w) >= 1.0); draw_rect(Rect2(0, foot, size.x, 74), UiKit.UP); UiKit.hline(self, 0, size.x, foot)
	UiKit.label(self, Rect2(18, foot, 122, 74), "White key", UiKit.S_KEY, UiKit.DIM); UiKit.label(self, Rect2(146, foot, HALF - 160.0, 74), next_step() if mine() else "A colleague does this", UiKit.S_VALUE, UiKit.ON if act else UiKit.FAINT, UiKit.LEFT, act)
	var note: String = w.note
	if note == "":
		match st:
			"draft": note = "The pilot has not called yet" if ac.request == &"" else ""
			"heard": note = "Compare it with what you said" if _progress(w) >= 1.0 else "Listen"
			"done": note = "Ground is on %s" % Airport.FREQ[&"GND"] if ac.has_clearance else "The pilot is writing it down"
			"handed": note = ("%s talks to Ground now" if ac.controller != &"DEL" else "Telling %s to call Ground") % ac.callsign
	if note == "": note = _rest()
	UiKit.label(self, Rect2(HALF, foot, size.x - HALF - 18.0, 74), note, UiKit.S_KEY, UiKit.WAIT if w.note != "" else UiKit.DIM, UiKit.RIGHT)

## Who else waits: "Then RDG3397, 2 more"
func _rest() -> String:
	var l := waiting().filter(func(a): return a != ac); return "" if l.is_empty() else "Then %s%s" % [l[0].callsign, ", %d more" % (l.size() - 1) if l.size() > 1 else ""]

func _long(k: String, v: Variant) -> String:
	if v == null: return "nothing"
	match k:
		"alt": return PanelCommon.thousands(int(v)) + " feet"
		"cruise": return level_text(int(v)) + ("" if int(v) >= 180 else " feet")
		"dest": return PanelCommon.city(str(v), ac.dest_name if str(v) == ac.destination else str(v))
		"sid": return "%s, %s" % [v, {"SALTY2": "north", "EMBER5": "east", "DUNES1": "south", "WESTN3": "west"}.get(str(v), "")] if Airport.DEP_FIXES.values().any(func(q): return q.sid == str(v)) else str(v)
	return str(v)
