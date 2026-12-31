extends "res://panels/command_area.gd"
## The one page of the radio screen: what was heard, whom you talk to, the order as a form, and the sentence that will go out.
## Everything on it that can be chosen is touched here; sending, the usual orders and the number still missing are on the metal below (command.gd, controls()).
## page(): "" nobody chosen, "other" another desk has the plane, "list" which order, "pick" one blank is open, "form" all filled in.

const PICK := preload("res://panels/command_pick.gd")
const LEAD := ["RADAR_CONTACT", "CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "HEADING", "ALTITUDE", "SPEED", "LUAW", "CONTINUE", "DIRECT", "APPROACH", "EXIT", "CONTACT", "GO_AROUND", "CANCEL_TAKEOFF", "CANCEL_APPROACH", "HOLD_POSITION", "CONTINUE_TAXI", "GIVE_WAY"]
const SMALL := ["ASK", "TELL_GEAR", "TRAFFIC", "WIND", "ROGER", "STANDBY", "SAY_AGAIN", "LIGHT"]
const EXPLAIN := ["CLEARANCE", "PUSHBACK", "TAXI", "TAXI_GATE", "CROSS", "LAND", "TAKEOFF", "LUAW", "APPROACH", "CONTACT"]   ## shown even when impossible, with the reason
## What an order does, in a few plain words
const DOES := {"RADAR_CONTACT": "Tells it that you see it", "CLEARANCE": "Gives it the route and height", "PUSHBACK": "Lets it leave its stand", "TAXI": "Sends it to the runway", "TAXI_GATE": "Sends it to its stand", "CROSS": "Lets it cross the runway",
	"LAND": "Lets it land", "TAKEOFF": "Lets it take off now", "LUAW": "It waits on the runway", "CONTINUE": "Keeps coming, may not land yet", "HEADING": "Turns it", "ALTITUDE": "Lets it climb or go down", "SPEED": "Faster or slower", "DIRECT": "Straight to a point",
	"APPROACH": "Flies in along the beam", "EXIT": "Where it leaves the runway", "CONTACT": "Sends it to the next desk", "HOLD_POSITION": "Stops it", "CONTINUE_TAXI": "Lets it go on", "GIVE_WAY": "Another plane goes first", "TRAFFIC": "Tells it who is near",
	"WIND": "Tells it the wind", "ROGER": "I heard you", "STANDBY": "Wait a moment", "ASK": "Trouble, people, fuel, plans", "TELL_GEAR": "Look with the binoculars first", "SAY_AGAIN": "I did not hear you", "LIGHT": "Light signal, no radio", "CANCEL_APPROACH": "Stops the approach", "GO_AROUND": "Goes out at once", "CANCEL_TAKEOFF": "Goes out at once"}
const NAMES := {"CLEARANCE": "Route clearance", "RADAR_CONTACT": "Radar contact", "TAXI_GATE": "Taxi to stand", "LAND": "Cleared to land", "TAKEOFF": "Cleared for take-off", "TRAFFIC": "Traffic near it", "ASK": "Ask the crew", "TELL_GEAR": "Its wheels", "WIND": "Wind", "DIRECT": "Direct to", "APPROACH": "Cleared approach", "EXIT": "Runway exit", "CONTINUE": "Continue"}
const ROWS := {"Minutes after departure": "Minutes", "Traffic on the runway": "On runway", "Departure frequency": "Frequency", "Maintain until established": "Stay at", "Expect approach": "Approach", "Nose will face": "Nose faces", "Traffic on final": "On final", "Expect runway": "Runway", "Traffic's distance": "Its distance",
	"Miles from the airport": "Miles", "Miles from the runway": "Miles", "ATIS information": "Information", "Wake caution, behind": "Wake behind", "Hold short of": "Hold short", "Light signal": "Light", "Holding point": "Hold point", "Give way to": "Give way to", "After takeoff": "Heading"}
const SEE := {"Flight strip": "See: Planes", "Wind display": "See: wind in the top bar", "Weather screen": "See: top bar", "ATIS panel": "See: information in the top bar", "Radar": "See: Air radar", "Surface radar": "See: Ground radar", "Out of the window": "Look out of the window", "Runway panel": "See: runways in the top bar", "Frequency card": "See: card on the desk", "Your decision": "You decide"}
const P := Aircraft.Phase
const TOP := 50.0
const WAVE := 44.0
const LOG_H := 204.0
const FOOT := 46.0
const LINE_H := 34.0
const LINE := 44.0                       ## one line of a list
const LOG_LOW := 150.0                   ## the log never gets lower than this while nobody is chosen

var list: Array = []                     ## who calls or needs something soon, most urgent first
var levels := PackedFloat32Array()       ## how loud the frequency was, the latest at the end
var part := 0                            ## which of the three numbers of the wind the knob turns
var _sig := ""
var _page := 0
var _more := false                       ## the page with the rare and the impossible orders
var _more_for := -1
var picker: RefCounted

var meter := Control.new()               ## the row of bars: it moves twenty times a second while somebody talks, the page under it does not

func _init() -> void:
	super._init(); picker = PICK.new(); picker.on = self; meter.name = "Meter"; meter.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(meter)
	meter.draw.connect(func() -> void: UiKit.wave(meter, wave if wave.has_area() else Rect2(UiKit.SIDE, TOP + 6, size.x - 36, WAVE - 12), levels, 1.0, UiKit.DEP))
var wave := Rect2()                      ## where they stand, if not at the usual place

func page() -> String:
	if panel.ac() == null: return ""
	if not panel.mine(): return "other"
	if brain.editing == "" or brain.cmd_of(brain.editing).is_empty(): return "list"
	return "pick" if not brain.current_slot().is_empty() else "form"

func paint() -> void:
	_head(); var y := TOP; meter.queue_redraw(); y += WAVE; UiKit.hline(self, 0, size.x, y)
	var a: Aircraft = panel.ac()
	if a == null: _nobody(y)
	elif page() == "other": _other(a, y)
	else: _work(a, y)

# ------------------------------------------------------------------ top line
## What the frequency is doing: [word, colour]
func state() -> Array:
	var p: StringName = panel.position_id; var dead := PanelCommon.radio_fault(p)
	if dead != "": return ["Radio dead", UiKit.BAD]
	var m: Dictionary = brain.on_air(p)
	if m.is_empty(): return ["Quiet" if Game.is_player(p) else "Computer works here", UiKit.DIM]
	if str(m.get("kind", "")) == "BLOCKED": return ["Two at once", UiKit.WAIT]
	return ["Receiving", UiKit.DEP] if m.get("from") == "PILOT" else (["Sending", UiKit.WAIT] if m.get("player", false) else ["Computer talks", UiKit.DIM])

func _head() -> void:
	var s := state(); UiKit.top(self, size.x, "Talk", str(Airport.FREQ.get(panel.position_id, "")), 1.0, UiKit.TEXT, Color.TRANSPARENT, s[0], s[1])

## What this desk should do now, in one short sentence: [step, words, colour]
func guide() -> Array:
	var a: Aircraft = panel.ac(); var here := Game.is_player(panel.position_id)
	if brain.hint != "": return [0, brain.hint, UiKit.WAIT]
	if PanelCommon.radio_fault(panel.position_id) != "" and here: return [0, _way_out(), UiKit.BAD]
	if a == null: return [0, "The computer works this desk", UiKit.DIM] if not here else ([1, "Wait for the next call", UiKit.DIM] if list.is_empty() else [1, "Touch a plane to talk to it", UiKit.DIM])
	if not panel.mine(): return [0, whereabouts(a) if a.controller != panel.position_id else "The computer talks to " + a.callsign, UiKit.TEXT]
	if not brain.stack.is_empty():
		if not a.on_ground and PanelCommon.sos(a) and a.emergency == "radio" and brain.stack.any(func(c): return c.t != "LIGHT"): return [2, "It cannot hear you. Use the light", UiKit.BAD]
		var n: int = brain.open_count(); var warn: String = brain.advice() if brain.help() != "expert" else ""
		if n == 0: return [3, warn, UiKit.WAIT] if warn != "" else [3, "Ready. Press Transmit", UiKit.GO]
		return [2, "%s still open" % many(n, "word"), UiKit.WAIT]
	if brain.wants_repeat(): return [3, "The pilot did not hear it", UiKit.WAIT]
	if not brain.reply().is_empty() and brain.reply().wait: return [3, "Sent. Listen for the answer", UiKit.DIM]
	if brain.can_correct(): return [3, "Did the pilot repeat it right?", UiKit.WAIT]
	var l: Dictionary = brain.last
	if not l.is_empty() and l.ac_id == a.id and not l.issues.is_empty() and Time.get_ticks_msec() - int(l.real) < 12000: return [3, "%s %s" % [str(l.issues[0].label), "left out" if l.issues[0].level == "missing" else "wrong"], UiKit.WAIT]
	return [2, "Choose an order", UiKit.DIM]

## The radio of this desk is dead: does the other one still work?
func _way_out() -> String:
	var b: Building = Game.building; var main: bool = str(b.radio_sel.get(panel.position_id, "MAIN")) == "MAIN"; var c := "radio_stby" if main else "radio_main"
	if not b.live(c) or b.faults.has(c) or not main and b.server_for("voice") == "": return "Both radios are dead"
	return "Change to the %s radio" % ("standby" if main else "main")

func _foot() -> void:
	var g := guide(); var y := size.y - FOOT; draw_rect(Rect2(0, y, size.x, FOOT), UiKit.UP if g[2] in [UiKit.DIM, UiKit.TEXT, UiKit.GO] else (UiKit.BAD_BG if g[2] == UiKit.BAD else UiKit.WAIT_BG)); UiKit.hline(self, 0, size.x, y)
	var w := size.x - 36.0
	if brain.can_correct() or brain.wants_repeat():
		chip("fix", Rect2(size.x - 170, y + 5, 160, FOOT - 8), "Say again" if brain.wants_repeat() else "No, correct it", brain.correct); w -= 160.0
	UiKit.label(self, Rect2(UiKit.SIDE, y, w, FOOT), g[1], 22, g[2])

# ------------------------------------------------------------------ what was heard
## The latest words on this frequency, as many as fit, the newest last.
func _log(y: float, h: float) -> void:
	var out := []; var room := h - 16.0; var fs := UiKit.S_HEARD; var lh := fs * 1.33; var w := size.x - 118.0 - UiKit.SIDE
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1):
		var m: Dictionary = Radio.log[i]
		if m.pos != panel.position_id: continue
		var l := UiKit.wrap(str(m.text), w, fs); var need := l.size() * lh + 8.0
		if need > room:
			if out.is_empty(): l = l.slice(0, maxi(1, int((room - 8.0) / lh))); l[-1] = _short(l[-1] + " ...", w, fs); out.append([m, l]) # the newest is always there
			break
		out.append([m, l]); room -= need
		if out.size() > 17: break
	if out.is_empty(): UiKit.label(self, Rect2(UiKit.SIDE, y + 8, size.x - 36, 32), "Nothing said yet", UiKit.S_FACT, UiKit.FAINT); return
	y += 10.0
	for i in range(out.size() - 1, -1, -1):
		var m: Dictionary = out[i][0]; var s := fposmod((float(m.time) - Sim.time) + Sim.hour * 3600.0, 86400.0); var col := UiKit.DIM
		if m.from == "PILOT": var who: Aircraft = Sim.by_id(int(m.ac_id)); col = UiKit.ON if i == 0 else (UiKit.ac_color(who).lerp(UiKit.TEXT, 0.25) if who != null else UiKit.TEXT)
		elif i == 0: col = UiKit.TEXT
		UiKit.text(self, Vector2(UiKit.SIDE, y + fs), "%02d:%02d:%02d" % [int(s / 3600.0), int(s / 60.0) % 60, int(s) % 60], UiKit.S_SMALL, UiKit.FAINT)
		for t in out[i][1]: UiKit.text(self, Vector2(118, y + fs), t, fs, col); y += lh
		y += 8.0

static func _short(s: String, w: float, fs: int) -> String:
	while UiKit.width(s, fs) > w and s.contains(" "): s = s.trim_suffix(" ...").rsplit(" ", true, 1)[0] + " ..."
	return s

# ------------------------------------------------------------------ small parts
## A choice on the glass.
func chip(id: String, r: Rect2, t: String, do: Callable, on := false, off := false, fs := UiKit.S_HEARD) -> void:
	UiKit.key(self, r, t, UiKit.KEY_DEAD if off else UiKit.KEY_ON if on else UiKit.KEY_HOT if hot == id else UiKit.KEY_OFF, 1.0, fs)
	if not off: target(id, r, do)

## One line that can be chosen: a word, and what it means at the right.
func line(id: String, r: Rect2, t: String, note: String, do: Callable, o := {}) -> void:
	var off: bool = o.get("off", false)
	if o.get("on", false) or hot == id and not off: draw_rect(r, UiKit.UP2 if o.get("on", false) else UiKit.UP)
	if o.get("lamp", false): draw_rect(Rect2(r.position, Vector2(6, r.size.y)), UiKit.WAIT)
	var col: Color = UiKit.FAINT if off else o.get("col", UiKit.ON if o.get("lamp", false) or o.get("on", false) else UiKit.TEXT); var x := r.position.x + UiKit.SIDE; var tw := UiKit.width(t, UiKit.S_HEARD); var left: float = maxf(float(o.get("w", 0.0)), tw + 20.0)
	UiKit.label(self, Rect2(x, r.position.y, minf(tw + 2.0, r.size.x - 36), r.size.y), t, UiKit.S_HEARD, col); if note != "": UiKit.label(self, Rect2(x + left, r.position.y, r.end.x - 14 - x - left, r.size.y), note, UiKit.S_SMALL, o.get("note_col", UiKit.FAINT if off else UiKit.DIM), o.get("align", UiKit.LEFT))
	UiKit.hline(self, r.position.x, r.end.x, r.end.y)
	if not off: target(id, r, do)

static func name_of(d: Dictionary) -> String: return NAMES.get(d.t, str(d.label))

# ------------------------------------------------------------------ nobody chosen
## Keeps the list of callers; places never change under a pointing finger.
func update(force := false) -> void:
	if brain == null: return
	var fresh: Array = brain.due(panel.position_id)
	if not force and hot != "" and not list.is_empty():
		var old := []; var by_id := {}
		for x in fresh: by_id[x.ac] = x
		for x in list: if by_id.has(x.ac): old.append(by_id[x.ac]); by_id.erase(x.ac)
		for x in fresh: if by_id.has(x.ac): old.append(x)
		fresh = old
	var s := "%s|%s|%d" % [Game.selected.id if Game.selected else -1, Game.is_player(panel.position_id), Radio.log.size()]
	for x in fresh: s += "|%d%s%d" % [x.ac.id, x.text, int(Sim.time - x.since) if x.calling and counts else -1]
	s += also()
	list = fresh
	if s == _sig and not force: return
	_sig = s; panel.show_now()

var counts := true                       ## the waiting times are drawn with the page: once a second
func second() -> void: queue_redraw()    ## another second has begun
func also() -> String: return ""         ## what else has to be true for the page to stay as it is

func _nobody(y: float) -> void:
	var calling := list.filter(func(x): return x.calling).size(); var here := Game.is_player(panel.position_id); var bottom := size.y - FOOT; var rh := UiKit.STRIP_H
	var rest := Sim.aircraft.filter(func(a): return a.controller == panel.position_id and not a.phase in [P.CRASHED, P.ARRIVED] and (a.phase != P.PARKED or a.request != &"") and not list.any(func(x): return x.ac == a))
	rest.sort_custom(func(a, b): return _order(a) < _order(b) if _order(a) != _order(b) else a.id < b.id)
	# what there is room for: the log, who needs you, who else is here, and what the other desks do. The log takes what is left over
	var least := UiKit.BAY_H + LINE * mini(rest.size(), 2) if not rest.is_empty() else 0.0; var room := bottom - y - LOG_LOW - UiKit.BAY_H
	var full := _elsewhere_h(true); var few := _elsewhere_h(false); var n := mini(list.size(), int((room - least - few) / rh)); var left := room - n * rh - least; var whole := left >= full; left -= full if whole else few
	var more := clampi(rest.size() - 2, 0, int(maxf(left, 0.0) / LINE)); left -= more * LINE; var logh := LOG_LOW + minf(maxf(left, 0.0), 700.0); _log(y, logh); y += logh
	UiKit.headline(self, y, size.x, "Needs you" if here else "On this frequency", ("" if not list.is_empty() else "nobody") if n == list.size() else "%d more below" % (list.size() - n), "%d calling" % calling if calling > 0 else "", UiKit.WAIT); y += UiKit.BAY_H
	for i in n:
		var x: Dictionary = list[i]; var a: Aircraft = x.ac; var id := "call_%d" % a.id; var r := Rect2(0, y, size.x, rh); var bad: bool = x.tone == "emergency"
		UiKit.row(self, r, [{"head": true, "w": 196.0, "val": a.callsign, "cap": _type_name(a)}, {"w": 300.0, "cap": wants(x)[0], "val": wants(x)[1], "bad": bad}, {"cap": "Waits" if x.calling else "", "val": UiKit.mmss(Sim.time - x.since) if x.calling else "", "wait": x.calling and not bad}], {"side": UiKit.ac_color(a), "hot": hot == id})
		target(id, r, panel.choose.bind(a)); y += rh
	if not rest.is_empty():
		UiKit.headline(self, y, size.x, "Also here", "nothing to do for them now"); y += UiKit.BAY_H; var per := mini(rest.size(), 2) + more
		for i in per:
			var a: Aircraft = rest[i]; var last := i == per - 1 and rest.size() > per
			if last: line("more_planes", Rect2(0, y, size.x, LINE), "%d more" % (rest.size() - i), "See the screen Planes", Callable(), {"w": 150.0}); y += LINE; break
			line("ac_%d" % a.id, Rect2(0, y, size.x, LINE), a.callsign, _state(a), panel.choose.bind(a), {"w": 150.0, "col": UiKit.TEXT, "note_col": UiKit.BAD if _shut(a) else UiKit.DIM}); draw_rect(Rect2(0, y, 6, LINE), UiKit.ac_color(a)); y += LINE
	_elsewhere(bottom, whole); _foot()

# ------------------------------------------------------------------ the other desks
const OTHERS := [&"DEL", &"GND", &"TWR", &"APP"]
func _afar() -> Array: return PanelCommon.emergencies(panel.position_id).filter(func(a): return a.controller != panel.position_id)
func _elsewhere_h(whole: bool) -> float: var bad := _afar().size(); return (UiKit.BAY_H + LINE * (3 + bad)) if whole else (UiKit.BAY_H + LINE * bad if bad > 0 else 0.0)
## At the foot of the page: what the three other desks do. A plane in trouble over there stands here in red, always.
func _elsewhere(bottom: float, whole := true) -> void:
	var h := _elsewhere_h(whole); if h <= 0.0: return
	var y := bottom - h; var bad := _afar(); UiKit.headline(self, y, size.x, "Other desks", "", "emergency" if not bad.is_empty() else "", UiKit.BAD); y += UiKit.BAY_H
	for a: Aircraft in bad:
		draw_rect(Rect2(0, y, size.x, LINE), UiKit.BAD_BG); line("sos_%d" % a.id, Rect2(0, y, size.x, LINE), a.callsign, "%s, with %s" % [PanelCommon.trouble(a), PanelCommon.desk_name(a.controller)], panel.choose.bind(a), {"w": 150.0, "col": UiKit.BAD, "note_col": UiKit.BAD}); draw_rect(Rect2(0, y, 6, LINE), UiKit.BAD); y += LINE
	if not whole: return
	for p: StringName in OTHERS:
		if p == panel.position_id: continue
		var r := Rect2(0, y, size.x, LINE); UiKit.label(self, Rect2(UiKit.SIDE, y, 140, LINE), PanelCommon.desk_name(p), UiKit.S_HEARD, UiKit.TEXT); UiKit.label(self, Rect2(168, y, 90, LINE), str(Airport.FREQ[p]), UiKit.S_SMALL, UiKit.DIM)
		var dead: bool = PanelCommon.radio_fault(p) != ""; UiKit.label(self, Rect2(270, y, size.x - 288, LINE), "Its radio is dead" if dead else PanelCommon.desk_news(p), UiKit.S_SMALL, UiKit.BAD if dead else UiKit.DIM, UiKit.RIGHT); UiKit.hline(self, 0, size.x, r.end.y); y += LINE

## What a caller wants, as a caption and a word: ["Wants to cross", "Runway 27L"]
static func wants(x: Dictionary) -> Array:
	var a: Aircraft = x.ac; var rw := a.approach_runway if a.approach_runway != "" else a.assigned_runway; var t := str(x.text)
	if PanelCommon.sos(a): return ["Emergency", PanelCommon.trouble(a)]
	if x.tone == "ask": return ["Asks", t.trim_prefix("Asks: ").left(1).to_upper() + t.trim_prefix("Asks: ").substr(1)]
	if t.begins_with("Hand to "): return ["Finished here, send it to", t.trim_prefix("Hand to ")]
	if a.request == &"":
		if a.phase == P.LINED_UP: return ["On runway %s" % a.assigned_runway, "Waits for take-off"]
		if a.phase == P.FINAL: return ["Lands on %s, not cleared" % rw, miles(a) + " out"]
		return ["Needs", t]
	match String(a.request):
		"CLEARANCE": return ["Wants its route to", PanelCommon.city(a.destination, a.dest_name if a.dest_name != "" else a.destination)]
		"PUSH": return ["Wants to push back", "Gate " + a.stand]
		"TAXI" when Sim.commands != null and Sim.commands.lost_runway(a): return ["Runway %s is closed" % a.assigned_runway, "Give it a new way"]
		"TAXI": return ["Wants to taxi to", "Runway " + a.assigned_runway if a.assigned_runway != "" else "The runway"]
		"TAKEOFF": return ["Ready to take off", "Runway " + a.assigned_runway if a.assigned_runway != "" else "Ready"]
		"CROSS": return ["Wants to cross", "Runway " + StripLogic.cross_runway(a)]
		"LANDING": return ["Wants to land on %s" % rw, miles(a) + " out"]
		"TAXI_IN": return ["Has landed, wants to go to", "Gate " + a.stand if a.stand != "" else "A gate"]
		"CHECKIN": return ["Says hello", "Coming in" if a.is_arrival else "Just took off"]
		"STUCK": return ["Cannot move", "Find it a way"]
		"VECTOR": return ["Wants", "A heading to fly"]
	return ["Calls", UiKit.request_text(a)]

static func _order(a: Aircraft) -> int: return {P.FINAL: 0, P.LINED_UP: 1, P.HOLD_SHORT: 2, P.TAXI_OUT: 4}.get(a.phase, 3)
## On final to a runway that is closed.
static func _shut(a: Aircraft) -> bool: return a.phase == P.FINAL and Airport.RWY.has(a.approach_runway) and PanelCommon.closed_reason(Airport.RWY[a.approach_runway].pair) != ""

static func _state(a: Aircraft) -> String:
	match a.phase:
		P.FINAL:
			var d := PanelCommon.final_nm(a)
			if _shut(a): return "%.1f miles out, %s closed" % [maxf(d, 0.0), a.approach_runway]
			return ("Over the runway" if d < 0.1 else "%.1f miles out" % d) + (", cleared to land" if a.cleared_land else "")
		P.ARRIVAL, P.CLIMB, P.GO_AROUND: return "%s, heading %s" % [feet(a.alt()), Units.hdg3(a.heading)]
		P.PARKED: return "Gate %s" % a.stand
		P.TAXI_IN, P.VACATING: return "To gate %s" % a.stand if a.stand != "" else "Off the runway"
		P.TAXI_OUT: return "To runway %s" % a.assigned_runway
		P.HOLD_SHORT: return "Holding at %s" % Phraseology.hold_point(a)
	return str(a.phase_name())

static func _type_name(a: Aircraft) -> String:
	var n: String = AircraftTypes.get_type(a.type).name
	return n.trim_prefix("Boeing ").trim_prefix("Airbus ") if UiKit.width(n, UiKit.S_SMALL) > 176.0 else n

# ------------------------------------------------------------------ another desk has it
func _other(a: Aircraft, y: float) -> void:
	var name_: String = SHORT_POS.get(a.controller, ""); var logh := clampf(size.y - FOOT - y - _elsewhere_h(true) - UiKit.BAY_H - UiKit.FIELD_H * 3.0 - 80.0, LOG_LOW, 460.0); _log(y, logh); y += logh
	UiKit.headline(self, y, size.x, a.callsign, Phraseology.callsign_text(a)); y += UiKit.BAY_H
	UiKit.field(self, y, size.x, "Listens to", "The computer" if a.controller == panel.position_id else (name_ if name_ != "" else "Nobody"), {"capw": 176.0}); y += UiKit.FIELD_H
	if SHORT_POS.has(a.controller): UiKit.field(self, y, size.x, "On", str(Airport.FREQ[a.controller]), {"capw": 176.0}); y += UiKit.FIELD_H
	var why := "Computer works this desk" if a.controller == panel.position_id else ("You, at that desk" if Game.is_player(a.controller) else ("Far away" if a.controller == &"CTR" else ("The computer" if name_ != "" else "")))
	if why != "" and a.controller != panel.position_id: UiKit.field(self, y, size.x, "Worked by", why, {"capw": 176.0}); y += UiKit.FIELD_H
	var told := PanelCommon.crew(a); if not told.is_empty() and y + _crew_h(told) < size.y - FOOT - _elsewhere_h(true) - 66.0: _crew(told, y, false); y += _crew_h(told)
	line("back", Rect2(0, y + 14, size.x, 52), "Back to your planes" if Game.is_player(panel.position_id) else "Close", "%d calling" % list.filter(func(x): return x.calling).size(), func(): Game.select(null)); _elsewhere(size.y - FOOT); _foot()

# ------------------------------------------------------------------ the order
func _work(a: Aircraft, y0: float) -> void:
	var pg := page(); var c: Dictionary = brain.cmd_of(brain.editing) if pg != "list" else {}; var l: Array = brain.slots(c) if not c.is_empty() else []
	var rows := l.filter(func(s): return c.has(s.key) or not s.optional or s.key == brain.blank); var say := _sentence_size(a); var orders := _orders(a) if pg == "list" else []
	var open: Dictionary = brain.current_slot() if pg == "pick" else {}; var inline := _inline(open); var ph: float = 0.0 if open.is_empty() or inline else picker.height(open) + 34.0
	var room := size.y - FOOT - y0 - UiKit.BAY_H; var k := 1.0; var low := 74.0
	var told := PanelCommon.crew(a); var short: String = PanelCommon.crew_line(a) if pg != "list" else ""; var th := _crew_h(told) if pg == "list" else (LINE if short != "" else 0.0); room -= th
	var need := func(kk: float) -> float: return UiKit.FIELD_H * kk * (rows.size() + 1) + ph + say.h + orders.size() * 44.0
	while k > 0.72 and need.call(k) > room - low: k -= 0.02
	var lh := 44.0; if orders.size() > 0: lh = clampf((room - low - UiKit.FIELD_H * k - say.h) / orders.size(), 36.0, 44.0)
	var used: float = UiKit.FIELD_H * k * (rows.size() + 1) + ph + say.h + orders.size() * lh; var few := _elsewhere_h(false); var whole := room - used - _elsewhere_h(true) >= LOG_LOW - 20.0
	if not whole and room - used - few < 40.0: few = 0.0 # no room at all: the bar above the screens still shows it
	var logh := clampf(room - used - (_elsewhere_h(true) if whole else few), low, 460.0); _log(y0, logh)
	var y := y0 + logh; var t := PanelCommon.waited(a)
	UiKit.headline(self, y, size.x, a.callsign, _spoken_name(a), ("%s %s" % [{"TAKEOFF": "ready", "LANDING": "on final", "CLEARANCE": "waits", "CHECKIN": "says hello"}.get(String(a.request), "waits"), UiKit.mmss(t)]) if a.request != &"" else ("Emergency" if PanelCommon.sos(a) else _place(a)), UiKit.BAD if PanelCommon.sos(a) else UiKit.DIM); y += UiKit.BAY_H
	if pg == "list": _crew(told, y, true)
	elif short != "": UiKit.label(self, Rect2(UiKit.SIDE, y, 158, LINE), "On board", UiKit.S_SMALL, UiKit.DIM); UiKit.label(self, Rect2(176 + 16, y, size.x - 210, LINE), short, UiKit.S_HEARD, UiKit.TEXT); UiKit.hline(self, 0, size.x, y + LINE)
	y += th
	# which order
	var others: Array = brain.stack.filter(func(q): return q.t != brain.editing); var names := others.map(func(q): return brain.chip_text(q)); var ids := others.map(func(q): return "cmd_" + q.t); var dos: Array = others.map(func(q): return brain.open_editor.bind(q.t))
	if not brain.stack.is_empty():
		if pg != "list": names.append("Add"); ids.append("more"); dos.append(brain.close_editor)
		names.append("Clear"); ids.append("clear"); dos.append(brain.clear)
	var d: Dictionary = brain.desc(c.t) if not c.is_empty() else {}
	_field(y, k, "Order", "choose" if c.is_empty() else (name_of(d) if not d.is_empty() else brain.chip_text(c)), c.is_empty(), names, ids, dos); y += UiKit.FIELD_H * k
	for o in orders: line(o.id, Rect2(0, y, size.x, lh), o.name, o.note, o.do, o); y += lh
	# its blanks
	for s in rows:
		var here: bool = s.key == brain.blank; var has: bool = c.has(s.key); var cap: String = ROWS.get(s.label, s.label); var val := _value(s, c, here); var chn := []; var chi := []; var chd := []; var on := -1
		if here and inline:
			for i in s.options.size(): var o: Dictionary = s.options[i]; chn.append(str(o.label)); chi.append("opt_%s" % str(o.value)); chd.append(brain.set_value.bind(s.key, o.value)); if has and PICK.same(o.value, c[s.key]): on = i
		var fh: float = UiKit.FIELD_H * k; target("row_" + s.key, Rect2(0, y, size.x, fh), brain.open_blank.bind(c.t, s.key)); if hot == "row_" + s.key and has: draw_rect(Rect2(0, y, size.x, fh), UiKit.UP)
		_field(y, k, cap, val, not has, chn, chi, chd, on, here); y += fh
	if ph > 0.0:
		var why: String = InstructionBook.why(c, open.key) if brain.help() == "trainee" else ""; UiKit.label(self, Rect2(UiKit.SIDE, y, size.x - 36, 34), why if why != "" else str(SEE.get(open.where, open.where)), UiKit.S_SMALL, UiKit.DIM)
		picker.draw(open, Rect2(UiKit.SIDE - 6, y + 34, size.x - 24, ph - 40.0)); y += ph; UiKit.hline(self, 0, size.x, y)
	_sentence(say, y + 12.0)
	if whole or few > 0.0: _elsewhere(size.y - FOOT, whole)
	_foot()

const ASK := {"nature": "Ask what is wrong", "souls": "Ask how many people, how much fuel", "plan": "Ask what they want to do", "help": "Ask what help they need"}
## What a crew in trouble has told, one line for each question. A line that is still empty asks for it with one touch; which one is worth asking is the player's business.
func _crew(l: Array, y: float, mine: bool) -> void:
	for q in l:
		var t := UiKit.wrap(q.val, size.x - 210.0, UiKit.S_HEARD); var h := LINE if t.size() < 2 else 66.0; var id := "crew_" + str(q.key); var r := Rect2(0, y, size.x, h)
		if hot == id: draw_rect(r, UiKit.UP)
		UiKit.label(self, Rect2(UiKit.SIDE, y, 158, h), q.cap, UiKit.S_SMALL, UiKit.DIM)
		if t.is_empty(): UiKit.label(self, Rect2(192, y, size.x - 210, h), str(ASK.get(q.key, "Ask")) if mine else "Not known yet", UiKit.S_HEARD, UiKit.DIM)
		for i in mini(t.size(), 2): UiKit.label(self, Rect2(192, y + (0.0 if t.size() < 2 else 4.0 + i * 29.0), size.x - 206, h if t.size() < 2 else 29.0), t[i], UiKit.S_HEARD, UiKit.TEXT)
		if mine: target(id, r, func(): brain.pick("ASK"); brain.set_value("what", q.key))
		y += h; UiKit.hline(self, 0, size.x, y)
func _crew_h(l: Array) -> float: return l.reduce(func(h, q): return h + (LINE if UiKit.wrap(q.val, size.x - 210.0, UiKit.S_HEARD).size() < 2 else 66.0), 0.0)

func _field(y: float, k: float, cap: String, val: String, wait: bool, names := [], ids := [], dos := [], picked := -1, here := false) -> void:
	var r := UiKit.field(self, y, size.x, cap, val, {"capw": 176.0 / k, "wait": wait, "choices": names, "picked": picked, "hot": ids.find(hot)}, k)
	if here: draw_rect(Rect2(0, y, 6 * k, UiKit.FIELD_H * k), UiKit.WAIT if wait else UiKit.ON)
	for i in r.size(): target(ids[i], r[i].grow_individual(0, maxf(0.0, 35.0 - r[i].size.y) * 0.5, 0, maxf(0.0, 35.0 - r[i].size.y) * 0.5), dos[i])      # low rows: the finger gets a little more than the eye

## A few short choices stand in the row itself; everything else gets its own place below the rows.
func _inline(s: Dictionary) -> bool:
	if s.is_empty() or not s.kind in ["choice", "altitude", "speed", "runway"] or s.options.is_empty() or s.options.size() > 4: return false
	var w := 0.0; for o in s.options: w += UiKit.width(str(o.label), UiKit.S_HEARD) + 34.0
	return w < 300.0 and not s.options.any(func(o): return str(o.get("note", "")) != "" and brain.help() == "trainee" and s.kind != "runway")

func _value(s: Dictionary, c: Dictionary, here: bool) -> String:
	if here and brain.entry != "": return brain.entry + "_"
	if not c.has(s.key): return "choose" if not s.kind in ["heading", "altitude", "wind", "altimeter", "code", "speed", "miles"] else "turn the knob" if here and s.kind != "code" else "missing"
	if s.kind == "wind" and here and c[s.key] is Dictionary: var v: Dictionary = c[s.key]; return ("calm" if int(v.kt) < 3 and int(v.dir) == 0 else "%03d at %d, gusts %d" % [int(v.dir), int(v.kt), int(v.gust)] if int(v.gust) > 0 else "%03d at %d" % [int(v.dir), int(v.kt)])
	return InstructionBook.value_text(s, c[s.key]).replace(" nm", " miles").replace(" gusts", ", gusts")

static func _spoken_name(a: Aircraft) -> String: return Phraseology.callsign_text(a)

static func _place(a: Aircraft) -> String:
	match a.phase:
		P.FINAL: return "%.1f miles out" % maxf(0.0, PanelCommon.final_nm(a))
		P.ARRIVAL, P.CLIMB, P.GO_AROUND: return feet(a.alt())
		P.PARKED: return "gate " + a.stand
		P.HOLD_SHORT: return "at " + Phraseology.hold_point(a)
	return str(a.phase_name()).to_lower()

## The orders that make sense now, one line each: {id, name, note, do, lamp, off}
func _orders(a: Aircraft) -> Array:
	var lead := []; var rest := []; var by_t := {}; var lvl: String = brain.help(); var out := []
	if a.id != _more_for: _more_for = a.id; _more = false
	for d in brain.descs: by_t[d.t] = d
	for t in LEAD: if by_t.has(t) and by_t[t].enabled: lead.append(by_t[t])
	for t in SMALL: if by_t.has(t) and by_t[t].enabled: rest.append(by_t[t])
	for t in by_t: if not t in LEAD and not t in SMALL and by_t[t].enabled: rest.append(by_t[t])
	for t in EXPLAIN: if by_t.has(t) and not by_t[t].enabled: rest.append(by_t[t])
	lead.sort_custom(func(x, y): return _rank(x) < _rank(y))
	if lead.is_empty(): lead = rest; rest = []
	elif not _more: # a word with the crew is always on the first page, for every plane: nothing there tells who is in trouble
		for t in ["TELL_GEAR", "ASK"]: if by_t.has(t) and by_t[t].enabled: lead.append(by_t[t]); rest.erase(by_t[t])
	elif _more: lead = rest
	for d in lead:
		var warn: String = brain.warning(d); var o := {"id": "say_" + d.t, "name": name_of(d), "note": str(DOES.get(d.t, "")) if lvl == "trainee" else "", "do": say.bind(d.t), "w": 236.0, "on": not brain.cmd_of(d.t).is_empty(), "lamp": d.get("primary", false) and d.enabled and PanelCommon.guide(d.t) == 2 and brain.cmd_of(d.t).is_empty()}
		if not d.enabled: o.off = true; o.note = str(d.reason)
		elif d.t in ["GO_AROUND", "CANCEL_TAKEOFF"]: o.col = UiKit.BAD; o.note = "Goes out at once"
		elif warn != "" and lvl != "expert": o.note = warn; o.note_col = UiKit.WAIT
		out.append(o)
	if not rest.is_empty(): out.append({"id": "rest", "name": "Back" if _more else "More orders", "note": "", "do": func(): _more = not _more; queue_redraw(), "col": UiKit.DIM})
	return out

## What fits stands on top only as long as the game helps; after that every order keeps its place.
static func _rank(d: Dictionary) -> int: return LEAD.find(d.t) - (100 if d.get("primary", false) and PanelCommon.guide(d.t) == 2 else 0)

## Orders of an emergency go out with one touch: their words are right already.
func say(t: String) -> void:
	if t in ["GO_AROUND", "CANCEL_TAKEOFF"]: brain.stack = []; brain.pick(t); brain.transmit(); return
	_more = false; brain.pick(t)

# ------------------------------------------------------------------ the sentence
func _sentence_size(a: Aircraft) -> Dictionary:
	if brain.stack.is_empty(): return {"h": 0.0, "lines": [], "extra": []}
	var items := _items(a); var words := items.filter(func(it): return not it.st in ["quiet", "extra"]); var lines := _flow(words, UiKit.S_SAY, size.x - 40.0); var extra := items.filter(func(it): return it.st == "extra"); var quiet := items.filter(func(it): return it.st == "quiet")
	return {"h": 24.0 + lines.size() * LINE_H + (44.0 if not extra.is_empty() else 0.0), "lines": lines, "extra": extra, "quiet": quiet}

func _sentence(s: Dictionary, y: float) -> void:
	for l in s.lines:
		for it in l: _item(it, y)
		y += LINE_H
	if s.extra.is_empty(): return
	var x := UiKit.SIDE; UiKit.label(self, Rect2(x, y + 4, 110, 34), "If you like", UiKit.S_SMALL, UiKit.FAINT); x += 110.0
	for it in s.extra:
		var sl: Dictionary = brain.slot(brain.cmd_of(it.t), it.k); var t := str(ROWS.get(sl.get("label", it.k), sl.get("label", it.k))); var w := UiKit.width(t, UiKit.S_SMALL) + 24.0
		if x + w > size.x - 10.0: break
		chip("word_%s_%s" % [it.t, it.k], Rect2(x, y + 4, w, 36), t, brain.open_blank.bind(it.t, it.k), false, false, UiKit.S_SMALL); x += w + 6.0

func _items(a: Aircraft) -> Array:
	var out := [{"s": Phraseology.callsign_text(a) + ",", "k": "", "t": "", "st": "head", "sp": false}]; var s: Array = brain.sentence()
	for i in s.size():
		var c: Dictionary = s[i]; var tail := []; var fresh := true
		for w in c.words:
			if w.state in ["quiet", "extra"] or (w.state == "open" and w.text == "" and not _spoken(c.words, w)): tail.append(w); continue
			if w.state == "":
				var parts: PackedStringArray = w.text.split(" ", false)
				for j in parts.size(): _word(out, parts[j], c.t, j > 0 or w.text.begins_with(" ") or fresh)
				if not parts.is_empty(): fresh = false
			else: out.append({"s": w.text, "k": w.key, "t": c.t, "st": w.state, "sp": true}); fresh = false
		_word(out, "," if i < s.size() - 1 else ".", c.t, false)
		for w in tail: out.append({"s": w.text, "k": w.key, "t": c.t, "st": w.state, "sp": true})
	return out

## Blanks that belong into the running text come from the phrase itself; those behind the last word go to the end.
func _spoken(words: Array, w: Dictionary) -> bool:
	var i := words.find(w); return i < words.size() - 1 and words.slice(i).any(func(x): return x.state == "" or x.state == "set") or i > 0 and words[i - 1].state == "" and str(words[i - 1].text).ends_with(" ")

func _word(out: Array, s: String, t: String, sp: bool) -> void:
	if s in [",", "."] and not out.is_empty(): # punctuation clings to what stands before it
		if out[-1].st in ["", "head"]:
			if not str(out[-1].s).right(1) in [",", "."]: out[-1].s += s
		else: out[-1].post = s
		return
	out.append({"s": s, "k": "", "t": t, "st": "", "sp": sp})

func _flow(items: Array, fs: int, w: float) -> Array:
	var lines := [[]]; var x := 0.0; var gap := UiKit.width(" ", fs)
	for i in items.size():
		var it: Dictionary = items[i]; it.text = it.s if it.s != "" else "%s ___" % str(ROWS.get(brain.slot(brain.cmd_of(it.t), it.k).get("label", it.k), brain.slot(brain.cmd_of(it.t), it.k).get("label", it.k))).to_lower()
		if i == 0: it.text = "\u201c" + it.text
		if i == items.size() - 1: it.post = str(it.get("post", "")) + "\u201d"
		it.w = UiKit.width(it.text, fs); var post := UiKit.width(it.get("post", ""), fs)
		if x > 0.0 and x + (gap if it.sp else 0.0) + it.w + post > w: lines.append([]); x = 0.0
		if x > 0.0 and it.sp: x += gap
		it.x = x + UiKit.SIDE; x += it.w + post; lines[-1].append(it)
	return lines

func _item(it: Dictionary, y: float) -> void:
	var fs := UiKit.S_SAY; var at := Vector2(it.x, y + fs)
	if it.k == "":
		UiKit.text(self, at, it.text, fs, UiKit.TEXT)
		if it.get("post", "") != "": UiKit.text(self, at + Vector2(it.w, 0), it.post, fs, UiKit.TEXT)
	else:
		var id := "word_%s_%s" % [it.t, it.k]; var r := UiKit.blank(self, at, it.text, UiKit.KEY_WAIT if it.st == "open" else (UiKit.KEY_ON if hot == id or brain.editing == it.t and brain.blank == it.k else UiKit.KEY_OFF), fs)
		if it.get("post", "") != "": UiKit.text(self, at + Vector2(it.w, 0), it.post, fs, UiKit.TEXT)
		target(id, r, brain.open_blank.bind(it.t, it.k))

# ------------------------------------------------------------------ the knob that fills in what is missing
## One click of the knob: the open blank, or the main number of the order, goes one step on.
func turn(d: int) -> void:
	if not panel.mine() or brain.stack.is_empty(): return
	if brain.editing == "": brain.open_editor(brain.stack[-1].t, false)
	if brain.blank == "":
		var all: Array = brain.slots(brain.cmd_of(brain.editing)); if all.is_empty(): return
		var m: String = brain.MAIN.get(brain.editing, all[0].key); brain.open_blank(brain.editing, m if not brain.slot(brain.cmd_of(brain.editing), m).is_empty() else all[0].key)
	var s: Dictionary = brain.current_slot(); if s.is_empty(): return
	var v: Variant = picker.step(s, brain.cmd_of(brain.editing).get(s.key), d)
	if v != null: brain.set_value(s.key, v, false); UiKit.click()

## The knob is pushed in: this is right, on to the next blank.
func accept() -> void:
	var s: Dictionary = brain.current_slot(); if s.is_empty() or not panel.mine(): return
	var v: Variant = brain.cmd_of(brain.editing).get(s.key)
	if s.kind == "wind" and v is Dictionary and part < 2 and int(v.kt) + int(v.dir) > 0: part += 1; UiKit.click(); queue_redraw(); return
	if v != null: part = 0; brain.set_value(s.key, v); UiKit.click()

## How loud this frequency is right now, for the row of bars.
func listen() -> void:
	var c: Variant = Radio.channels.get(panel.position_id); var db := -80.0
	if c != null and c.speaker != null:
		for q in c.speaker.get_children(): if q is AudioStreamPlayer and q.playing and q.stream != null: var b := AudioServer.get_bus_index(q.bus); if b >= 0 and not c.cur.is_empty(): db = maxf(db, maxf(AudioServer.get_bus_peak_volume_left_db(b, 0), AudioServer.get_bus_peak_volume_right_db(b, 0)))
	var was := levels.size(); levels.append(clampf((db + 46.0) / 40.0, 0.0, 1.0)); if was >= 120: levels.remove_at(0)

func lively() -> bool: return false
