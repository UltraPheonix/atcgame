extends "res://panels/command_page.gd"
## The radio glass of a desk, to the right of its map (panels/work.gd): what was said on top, below it the chosen plane, one row for each part of the order with the choices as words, the sentence
## in full, and one white key that says it. Everything that can be ordered is reached here; the card on the map only has the usual answers.
## A part that is known has its value in white and is changed with a touch. A part that still waits for a choice has its caption in orange. A choice that needs a dial or a long list opens in place of
## the other rows. What can be ordered and what belongs into it comes from ui/composer.gd and core/instruction_book.gd; what a row is called and what stands together is here.

const Answers := preload("res://panels/work_answers.gd")
const Style := UiKit.Style
const PAD := 26.0
const COL := 186.0                       ## from the caption to the choices
const HEADLINE := 60.0
const NAME_H := 66.0
const FOOT_H := 100.0
const LINE_MIN := 46.0
const LINE_MAX := 62.0
## What the parts are called
const CAP := {"runway": "Runway", "at": "At", "after": "Then", "final": "Coming in", "wake": "Careful behind", "heading": "After take-off", "wind": "Wind", "sequence": "Number", "follow": "Follow", "follow_nm": "It is ahead", "approach": "Approach", "traffic": "On the runway", "exit": "Leave at",
	"alt": "Climb to", "reason": "Because", "side": "Turn", "name": "Leave at", "pos": "Send to", "freq": "On", "id": "Traffic", "clock": "Where", "nm": "How far", "dir": "Flies", "to": "Give way to", "what": "Ask", "gear": "Nose wheel", "signal": "Light"}
## Parts that stand in one row, by the first of them: they are one thought.
const WITH := {"runway": ["at"], "sequence": ["follow", "follow_nm"], "clock": ["nm", "dir", "alt"], "pos": ["freq"], "side": ["name"], "to": ["side"], "nm": ["dir"]}
## Choices that are the player's own: they stand there as words, the chosen one among them. Everything else is a fact, and only its value is shown.
const DECIDE := ["after", "heading", "exit", "reason", "short", "side", "name", "what", "signal", "follow", "to", "id", "gear", "turn", "until", "then", "fix", "sid", "face", "wake"]
## The words of a choice, where the label of the book is too long or says too little: "order/part/value"
const WORDS := {"CROSS/after/": "goes on", "CROSS/after/short": "stops before the next one", "CROSS/after/ground": "calls Ground", "TAKEOFF/heading/-1": "as on its route", "TAKEOFF/heading/-2": "straight on", "TAKEOFF/wake/": "nobody", "LAND/traffic/": "nobody", "CONTINUE/traffic/": "nobody", "LAND/traffic/departing": "one takes off",
	"CONTINUE/traffic/departing": "one takes off", "LAND/traffic/landing": "one has landed", "CONTINUE/traffic/landing": "one has landed", "LAND/traffic/crossing": "one crosses", "CONTINUE/traffic/crossing": "one crosses", "ASK/what/nature": "what is wrong", "ASK/what/souls": "people and fuel", "ASK/what/plan": "their plan", "ASK/what/help": "what help"}
const FREE := {"LAND/exit": "where it likes", "GO_AROUND/reason": "say no reason"}      ## a part that may be left out: the word for it
const NOBODY := ["TRAFFIC", "WIND", "ASK", "EXIT", "TELL_GEAR", "ROGER", "STANDBY"]     ## what can go with another order: the row "Also say"
const ALSO := {"TRAFFIC": "traffic", "WIND": "wind", "ASK": "ask the crew", "EXIT": "where to leave", "TELL_GEAR": "its wheels", "ROGER": "roger", "STANDBY": "stand by"}

var waits := Control.new()               ## how long the chosen plane waits: every second only this is drawn again
var _since := -1.0
var _wait_at := Vector2.ZERO
var rows: Array = []                     ## what stands there now, for tests: [{cap, items: [{id, t, on}], open}]
var heard: Array = []                    ## and of the conversation: [{who, ac}]

func _init() -> void:
	super._init(); counts = false; waits.name = "Waits"; waits.mouse_filter = Control.MOUSE_FILTER_IGNORE; waits.draw.connect(_draw_waits); add_child(waits)
func also() -> String: var a: Aircraft = panel.ac(); return "" if a == null else kind_of(a) + str(int(Sim.time * 0.5) if not brain.stack.is_empty() else 0)
func second() -> void: if _since >= 0.0: waits.queue_redraw()
func _draw_waits() -> void:
	if _since >= 0.0: var a: Aircraft = panel.ac(); UiKit.label(waits, Rect2(size.x - PAD - 140, _wait_at.y, 140, 46), UiKit.mmss(Sim.time - _since), Style.S_NAME_TIME, UiKit.BAD if a != null and PanelCommon.sos(a) else UiKit.WAIT, UiKit.RIGHT, true)

## An order from the metal or from the list: it takes the place of what stood there by itself and of an order that is about something else.
func say(t: String) -> void:
	if brain.cmd_of(t).is_empty() and WorkScreen.untouched(brain.stack): brain.clear()
	super.say(t)

func paint() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG); _since = -1.0; rows = []; heard = []; _bar(); var a: Aircraft = panel.ac()
	if a == null: _nobody_there()
	elif page() == "other": _far(a)
	else: _order_of(a)
	waits.visible = _since >= 0.0; waits.queue_redraw(); meter.queue_redraw()

func _bar() -> void:
	draw_rect(Rect2(0, 0, size.x, HEADLINE), UiKit.UP); var s := state(); UiKit.label(self, Rect2(PAD, 0, 120, HEADLINE), "Radio", Style.S_HEADLINE, UiKit.ON, UiKit.LEFT, true); UiKit.label(self, Rect2(PAD + 104, 0, 160, HEADLINE), str(Airport.FREQ.get(panel.position_id, "")), Style.S_HEADLINE, UiKit.TEXT)
	UiKit.label(self, Rect2(size.x - 330, 0, 330 - PAD, HEADLINE), {"Two at once": "Two call at once"}.get(s[0], s[0]), Style.S_HEADCAP, UiKit.FAINT if s[1] == UiKit.DIM else s[1], UiKit.RIGHT); wave = Rect2(PAD + 270, 14, 220, 32)

# ------------------------------------------------------------------ what was said
## The latest words on this frequency from top to bottom, as many as fit. A touch on one chooses the plane it came from or went to.
func _conversation(y0: float, y1: float) -> void:
	var out := []; var room := y1 - y0; var w := size.x - PAD * 2.0 - 150.0; var fs := Style.S_HEAR; var last := {}
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1):
		var m: Dictionary = Radio.log[i]; if m.pos != panel.position_id: continue
		var l := UiKit.wrap(str(m.text), w, fs); if l.size() > 3: l = l.slice(0, 3); l[2] = _short(l[2] + " ...", w, fs)
		var need := l.size() * Style.HEAR_LINE + 13.0; if need > room and not out.is_empty(): break
		out.push_front([m, l]); room -= need; if room < 40.0: break
	if out.is_empty(): UiKit.label(self, Rect2(PAD, y0, size.x - PAD * 2.0, 40), "Nothing was said yet", fs, UiKit.FAINT); return
	for q in out: if q[0].get("from", "") == "PILOT": last[int(q[0].get("ac_id", -1))] = q[0]
	var y := y0
	for i in out.size():
		var m: Dictionary = out[i][0]; var a: Aircraft = Sim.by_id(int(m.get("ac_id", -1))); var pilot: bool = m.get("from", "") == "PILOT"; var h: float = out[i][1].size() * Style.HEAR_LINE + 13.0; var r := Rect2(0, y - 4, size.x, h); var id := "heard_%d" % i
		var waits_: bool = pilot and a != null and a.request != &"" and a.controller == panel.position_id and is_same(last.get(a.id), m); var c: Color = UiKit.DIM if not pilot or a == null else UiKit.BAD if PanelCommon.sos(a) else UiKit.WAIT if waits_ else UiKit.ac_color(a)
		if hot == id and a != null: draw_rect(r, UiKit.UP)
		UiKit.text(self, Vector2(PAD, y + 24), "You" if m.get("player", false) else (a.callsign if pilot and a != null else "Computer" if not pilot else "Pilot"), Style.S_WHO, c, true)
		for t in out[i][1]: UiKit.text(self, Vector2(PAD + 150, y + 24), t, fs, UiKit.ON if waits_ or i == out.size() - 1 else UiKit.DIM); y += Style.HEAR_LINE
		y += 13.0; heard.append({"who": a, "id": id}); if a != null: target(id, r, panel.choose.bind(a))

# ------------------------------------------------------------------ the chosen plane and the order
## "Citation Excel, at M"
static func kind_of(a: Aircraft) -> String:
	var t := StripLogic.type_name(a.type); var w := Answers.doing(a)
	match a.phase:
		P.LINED_UP: w = "on runway " + a.assigned_runway
		P.TAKEOFF_ROLL: w = "takes off on " + a.assigned_runway
		P.FINAL: w = "%s out" % many(maxi(roundi(PanelCommon.final_nm(a)), 0), "mile")
		P.VACATING, P.HOLD_SHORT, P.TAXI_OUT: if a.request == &"CROSS" and Phraseology.hold_point(a) != "": w = "short of %s at %s" % [StripLogic.cross_runway(a), Phraseology.hold_point(a)]
		P.CLIMB, P.ARRIVAL, P.GO_AROUND: w += ", " + feet(snappedf(a.alt(), 100.0))
	return t + ", " + w

func _head_of(a: Aircraft, y: float) -> void:
	var due := {}; for x in list: if x.ac == a: due = x
	draw_rect(Rect2(0, y, size.x, size.y - y), UiKit.UP); var bad := PanelCommon.sos(a); if due.get("calling", false): _since = due.since; _wait_at = Vector2(0, y + 8)
	var w := UiKit.width(a.callsign, Style.S_NAME, true); UiKit.label(self, Rect2(PAD, y + 6, w + 4, 50), a.callsign, Style.S_NAME, UiKit.BAD if bad else UiKit.ON, UiKit.LEFT, true); UiKit.label(self, Rect2(PAD + w + 20, y + 10, size.x - PAD * 2 - w - 20 - (130 if _since >= 0.0 else 0), 46), kind_of(a), Style.S_LIST, UiKit.DIM)

func _order_of(a: Aircraft) -> void:
	var form: bool = brain.editing != "" and not brain.cmd_of(brain.editing).is_empty(); var open: Dictionary = brain.current_slot() if form else {}; var l: Array; var dial := 0.0
	if form and _big(open): dial = picker.height(open) + 44.0; l = [_choice_row(), _slot_row(brain.cmd_of(brain.editing), [open.key], true)]
	else: l = _form() if form else _all_orders(a)
	var say := _sentence_size(a); var fact := _fact(); var sh: float = say.h + (34.0 if fact[0] != "" and not brain.stack.is_empty() else 0.0); var n := 0; for r in l: r.lines = _lay(r); n += r.lines.size()
	var floor_ := size.y - FOOT_H - sh - 12.0; var most := floor_ - HEADLINE - 24.0 - NAME_H - dial - 96.0; var rh := clampf(most / maxi(n, 1), 34.0, LINE_MAX); var y := floor_ - dial - n * rh - NAME_H
	var top := clampf(y, HEADLINE + 110.0, 330.0); _conversation(HEADLINE + 16.0, top - 6.0); _head_of(a, top); y = top + NAME_H; rh = clampf((floor_ - dial - y) / maxi(n, 1), 34.0, LINE_MAX)
	for r in l:
		_row(r, y, rh); y += r.lines.size() * rh
	if dial > 0.0:
		var why: String = InstructionBook.why(brain.cmd_of(open_of()), open.key) if brain.help() == "trainee" else ""; UiKit.hline(self, PAD, size.x - PAD, y); UiKit.label(self, Rect2(PAD, y + 2, size.x - PAD * 2 - 150, 38), why if why != "" else "Touch it on the map, or choose here" if WorkScreen.on_map(open) else str(LOOK.get(open.where, "Choose one")), Style.S_NOTE, UiKit.DIM)
		if brain.cmd_of(brain.editing).has(open.key): _small("back", Rect2(size.x - PAD - 140, y + 2, 140, 40), "all parts", brain.overview)
		picker.draw(open, Rect2(PAD, y + 42, size.x - PAD * 2.0, dial - 50.0))
	_say_box(say, fact, size.y - FOOT_H - sh); _keys_below()
func open_of() -> String: return brain.editing
const LOOK := {"Your decision": "Choose one", "Wind display": "The wind stands on top of the map", "Weather screen": "It stands on top of the map", "ATIS panel": "The letter stands on top of the map", "Radar": "See the planes that come in, on the map", "Surface radar": "See the map", "Flight strip": "See the left edge of the map", "Runway panel": "See the map"}

# ------------------------------------------------------------------ rows
## One thing in a row. on: chosen, known: a value that is simply true, open: still to be chosen, off: not possible
static func it(id: String, t: String, do := Callable(), o := {}) -> Dictionary: var q := {"id": id, "t": t, "do": do}; q.merge(o); return q
func _w(q: Dictionary) -> float: return UiKit.width(q.t, Style.S_KNOWN, true) + 26.0 if q.get("known", false) else Style.word_w(q.t, q.get("on", false))

## The things of a row in lines. A row that must stay in one line (one) drops what does not fit before its last thing.
func _lay(r: Dictionary) -> Array:
	var w: float = size.x - PAD * 2.0 - COL - (UiKit.width(r.note, Style.S_NOTE) + 12.0 if r.get("note", "") != "" else 0.0); var out := [[]]; var x := 0.0; var l: Array = r.items
	if r.get("one", true):
		var sum: float = l.reduce(func(s, q): return s + _w(q) + 4.0, 0.0); l = l.duplicate()
		while sum > w and l.size() > 1:
			var k := l.size() - 1; while k > 0 and (l[k].get("on", false) or l[k].get("stay", false) or l[k].get("known", false)): k -= 1
			if l[k].get("on", false) or l[k].get("stay", false): break
			sum -= _w(l[k]) + 4.0; l.remove_at(k)
	for q in l:
		var qw := _w(q); if x > 0.0 and x + qw > w and not r.get("one", true): out.append([]); x = 0.0
		q.x = x; q.w = qw; out[-1].append(q); x += qw + 4.0
	return out

func _row(r: Dictionary, y: float, rh: float) -> void:
	Style.caption(self, Rect2(PAD, y, size.x - PAD * 2.0, rh), r.cap, r.get("open", false)); var h := minf(46.0, rh - 4.0); var shown := []
	for i in r.lines.size():
		for q in r.lines[i]:
			var b := Rect2(PAD + COL + q.x, y + i * rh + (rh - h) * 0.5, q.w, h); var off: bool = q.get("off", false); shown.append(q)
			if q.get("known", false): UiKit.label(self, Rect2(b.position, Vector2(b.size.x, h)), q.t, Style.S_KNOWN, UiKit.ON if hot != q.id else UiKit.WAIT_BG.lerp(UiKit.ON, 0.9), UiKit.LEFT, true)
			else: Style.word(self, b, q.t, q.get("on", false), hot == q.id and not off, r.get("open", false) or q.get("open", false), off)
			if q.get("known", false) and hot == q.id: UiKit.hline(self, b.position.x, b.end.x - 26.0, b.end.y - 6.0, UiKit.DIM)
			if q.do.is_valid() and not off: target(q.id, b, q.do)
	if r.get("note", "") != "": UiKit.label(self, Rect2(PAD, y, size.x - PAD * 2.0, rh), r.note, Style.S_NOTE, r.get("note_col", UiKit.DIM), UiKit.RIGHT)
	rows.append({"cap": r.cap, "items": shown, "open": r.get("open", false)})
func _small(id: String, r: Rect2, t: String, do: Callable) -> void: Style.word(self, r, t, false, hot == id); target(id, r, do)

## What the call is about, and what else could be said instead. "..." shows everything, also what is not possible now and why.
func _choice_row() -> Dictionary:
	var m := Answers.main_of(brain.stack); var l := [it("cmd_" + m, _name(m), brain.open_editor.bind(m), {"on": true})]
	for t: String in Answers.ALSO.get(m, []) + LEAD: if t != m and not t in ["CONTACT", "EXIT", "GO_AROUND", "CANCEL_TAKEOFF"] and Answers.can(brain, t) and brain.cmd_of(t).is_empty() and l.all(func(q): return q.id != "say_" + t): l.append(it("say_" + t, _name(t), _instead.bind(t)))
	l.append(it("more", "\u2026", brain.close_editor, {"stay": true})); return {"cap": "Order", "items": l}
const NAMED := {"HOLD_POSITION": "Hold position", "CONTINUE_TAXI": "Go on", "GIVE_WAY": "Give way", "LUAW": "Line up", "GO_AROUND": "Go around", "CANCEL_TAKEOFF": "Stop, no take-off", "CONTINUE": "Keep coming", "CONTACT": "Send on", "SAY_AGAIN": "Say again", "STANDBY": "Stand by", "ROGER": "Roger", "LIGHT": "Light signal", "PUSHBACK": "Push back", "TAXI": "Taxi", "TRAFFIC": "Traffic", "EXIT": "Where to leave"}
func _name(t: String) -> String: var c: Dictionary = brain.cmd_of(t); return "Cross " + StripLogic.cross_runway(panel.ac()) if t == "CROSS" and c.is_empty() else Answers.words({"t": "CROSS", "runway": c.get("runway", "")}, panel.ac()) if t == "CROSS" else str(NAMED.get(t, NAMES.get(t, t.capitalize())))
## Another order instead of this one; what goes with it (traffic, wind, the next desk) stays.
func _instead(t: String) -> void:
	var m := Answers.main_of(brain.stack); brain.stack = brain.stack.filter(func(c): return c.t != m); brain.editing = ""; brain.pick(t)

## All parts of the order that lies open, then what goes with it.
func _form() -> Array:
	var m := Answers.main_of(brain.stack); var c: Dictionary = brain.cmd_of(m); var out := [_choice_row()]; out.append_array(_slot_rows(c))
	for q in brain.stack: if q.t != m and q.t != "CONTACT": out.append_array(_with(q))
	if not (m in ["CONTACT", "TAKEOFF", "LUAW"] and brain.cmd_of("CONTACT").is_empty() or m == "CONTACT") and not c.has("after") and (Answers.can(brain, "CONTACT") or not brain.cmd_of("CONTACT").is_empty()):
		var on: Dictionary = brain.cmd_of("CONTACT"); var to: Dictionary = brain.desc("CONTACT").get("cmd", {}); var p := StringName(str((on if on.has("pos") else to).get("pos", "")))
		out.append({"cap": "Then", "items": [it("then_stay", "stays with you", brain.remove.bind("CONTACT"), {"on": on.is_empty()}), it("then_go", "%s %s" % [PanelCommon.desk_name(p), str(on.get("freq", Airport.FREQ.get(p, "")))], _go_on, {"on": not on.is_empty()})] + ([it("row_CONTACT_pos", "\u2026", brain.open_blank.bind("CONTACT", "pos"))] if not on.is_empty() else [])})
	var l := []; for t in NOBODY: if Answers.can(brain, t) and brain.cmd_of(t).is_empty() and t != m and not (t == "EXIT" and brain.slots(c).any(func(s): return s.key == "exit") or t == "WIND" and brain.slots(c).any(func(s): return s.key == "wind")): l.append(it("say_" + t, ALSO[t], _add_to.bind(t, m)))
	if not l.is_empty(): out.append({"cap": "Also say", "items": l})
	return out
func _go_on() -> void: if brain.cmd_of("CONTACT").is_empty(): _add_to("CONTACT", Answers.main_of(brain.stack))
## Something that goes with the order: it opens only when a word in it is missing, else the order stays in view.
func _add_to(t: String, m: String) -> void:
	brain.pick(t); var c: Dictionary = brain.cmd_of(t); if not c.is_empty() and brain.open_blanks(c).is_empty() and not brain.cmd_of(m).is_empty(): brain.editing = m; brain.blank = ""; brain.editing_changed.emit(true)

func _with(c: Dictionary) -> Array:
	if brain.slots(c).is_empty(): return [{"cap": "Also say", "items": [it("cmd_" + c.t, str(ALSO.get(c.t, _name(c.t))), brain.remove.bind(c.t), {"on": true}), it("off_" + c.t, "leave out", brain.remove.bind(c.t))]}]
	var l := _slot_rows(c); if not l.is_empty(): l[0].items.append(it("off_" + c.t, "leave out", brain.remove.bind(c.t), {"stay": true}))
	return l

func _slot_rows(c: Dictionary) -> Array:
	var all: Array = brain.slots(c).map(func(s): return s.key); var done := {}; var out := []
	for k: String in all:
		if done.has(k): continue
		var l := [k]; for o: String in WITH.get(k, []): if o in all and not (k == "to" and c.t != "GIVE_WAY"): l.append(o)
		for o in l: done[o] = true
		out.append(_slot_row(c, l))
	return out

## One row for one part of an order, or for a few that belong together. bare: only its value, the choices stand below it (a dial or a list).
func _slot_row(c: Dictionary, keys_: Array, bare := false) -> Dictionary:
	var l := []; var first: Dictionary = brain.slot(c, keys_[0]); var r := {"cap": CAP.get(first.key, ROWS.get(first.label, first.label)), "open": false}; if c.t == "TRAFFIC" and first.key == "id": r.cap = "Traffic"
	if c.t == "RADAR_CONTACT": r.cap = {"nm": "You see it", "info": "Information", "altimeter": "Altimeter"}.get(first.key, r.cap)
	for k: String in keys_:
		var s: Dictionary = brain.slot(c, k); var has := c.has(k); var here: bool = brain.editing == c.t and brain.blank == k; var id := "row_%s_%s" % [c.t, k]; var free: bool = s.optional and not has
		if not has and not s.optional: r.open = true
		if bare: l.append(it(id, _shown(c, s) if has else "?", Callable(), {"known": true})); continue
		var words: bool = (k in DECIDE or here) and not _big(s) and not s.options.is_empty()
		if not words: l.append(it(id, _shown(c, s) if has else "choose", brain.open_blank.bind(c.t, k), {"known": has, "open": not has})); continue
		if s.optional: l.append(it("free_%s_%s" % [c.t, k], FREE.get("%s/%s" % [c.t, k], "nothing"), _leave_out.bind(c.t, k), {"on": free}))
		for o: Dictionary in _options(c, s): l.append(it("opt_%s_%s_%s" % [c.t, k, str(o.value)], _word_of(c, s, o), _put.bind(c.t, k, o.value), {"on": has and PICK.same(o.value, c[k])}))
		if s.kind in ["heading", "traffic"] or s.options.size() > 4: l.append(it(id, "\u2026", _open_all.bind(c.t, k), {"stay": true}))
	r.items = l; return r

## The choices that stand in the row: a few likely ones first, the chosen one always among them.
func _options(c: Dictionary, s: Dictionary) -> Array:
	var a: Aircraft = panel.ac(); var l: Array = s.options.duplicate()
	if c.t == "TAKEOFF" and s.key == "heading":
		var h := int(Airport.RWY[a.assigned_runway].hdg) if Airport.RWY.has(a.assigned_runway) else 270; for d: int in [-30, 30]: l.append({"value": posmod(h + d, 360), "label": "%s %s\u00b0" % ["left" if d < 0 else "right", Units.hdg3(h + d)]})
	elif s.kind == "traffic": l.sort_custom(func(p, q): return _dist(p, a) < _dist(q, a))
	if s.key == "short": l = l.filter(func(o): return PICK.same(o.value, c.get("short")) or str(o.value) == Answers.one(str(Airport.RWY[o.value].pair)) if Airport.RWY.has(str(o.value)) else true)      # one name for each runway: the end in use
	if s.options.size() > 8: l = l.slice(0, 8)
	if c.has(s.key) and not l.any(func(o): return PICK.same(o.value, c[s.key])): l.insert(1 if l.size() > 1 else 0, {"value": c[s.key], "label": _shown(c, s)})
	return l
static func _dist(o: Dictionary, a: Aircraft) -> float: var q := Phraseology.find_aircraft(o.value) if str(o.value) != "" else null; return Units.dist_h(q.pos, a.pos) if q != null else -1.0
static func _word_of(c: Dictionary, s: Dictionary, o: Dictionary) -> String:
	var t: String = WORDS.get("%s/%s/%s" % [c.t, s.key, str(o.value)], ""); if t != "": return t
	t = str(o.label); return t if t.length() < 3 or t.to_upper() == t or s.kind in ["runway", "traffic"] or s.key in ["pos", "sid", "fix"] else t.left(1).to_lower() + t.substr(1)

## A value in words: "2 o'clock", "3 miles", "at M"
func _shown(c: Dictionary, s: Dictionary) -> String:
	var v: Variant = c[s.key]; var t := InstructionBook.value_text(s, v).replace(" nm", " miles").replace(" gusts", ", gusts")
	match str(s.key):
		"at": return "at " + t
		"clock": return t + " o'clock"
		"sequence": return t if int(v) != 1 else "the first to land"
		"nm": return "1 mile" if int(v) == 1 else "%d miles" % int(v)
		"follow_nm": return "1 mile out" if int(v) == 1 else "%d miles out" % int(v)
		"heading": return t + "\u00b0" if int(v) >= 0 else t
		"approach", "freq": return t
		"traffic": return WORDS.get("%s/traffic/%s" % [c.t, str(v)], t)
		"final": return "nobody" if int(v) == 0 else "%d miles out" % int(v) if int(v) > 1 else "1 mile out"
	return t

func _put(t: String, k: String, v: Variant) -> void: brain.editing = t; brain.set_value(k, v)
func _open_all(t: String, k: String) -> void: _wide = "%s/%s" % [t, k]; brain.open_blank(t, k)
var _wide := ""                          ## a part whose long list was asked for
func _leave_out(t: String, k: String) -> void:
	var c: Dictionary = brain.cmd_of(t); if c.has(k): c.erase(k); c._by.erase(k)
	brain.editing = t; brain.blank = ""; brain.editing_changed.emit(true); brain.changed()

## Does this part need room of its own: a dial, digits, or a long list?
func _big(s: Dictionary) -> bool:
	if s.is_empty(): return false
	if s.kind in ["wind", "altimeter", "code", "route", "letter", "miles", "clock"] or s.kind == "altitude" and s.options.is_empty(): return true
	var asked: bool = _wide == "%s/%s" % [brain.editing, s.key] and brain.blank == s.key
	return asked and (s.kind in ["heading", "traffic"] or s.options.size() > 4) or s.key == "dir" or s.kind == "altitude" and s.options.size() > 8 or not s.key in DECIDE and s.options.size() > 8

# ------------------------------------------------------------------ everything that can be said
func _all_orders(a: Aircraft) -> Array:
	var out := []; var by_t := {}; for d in brain.descs: by_t[d.t] = d
	for q in PanelCommon.crew(a): out.append({"cap": q.cap, "items": [it("crew_" + str(q.key), q.val if q.val != "" else str(ASK.get(q.key, "Ask")), _ask.bind(q.key), {"known": q.val != "", "open": q.val == ""})]})
	var lead := LEAD.filter(func(t): return by_t.has(t) and by_t[t].enabled); var rest := by_t.keys().filter(func(t): return not t in LEAD and by_t[t].enabled); var no := EXPLAIN.filter(func(t): return by_t.has(t) and not by_t[t].enabled); var u := Answers.usual(brain)
	lead.sort_custom(func(x, y): return LEAD.find(x) - (100 if x == u else 0) < LEAD.find(y) - (100 if y == u else 0))
	for q in [["Order", lead], ["Or say", rest]]:
		if not q[1].is_empty(): out.append({"cap": q[0], "one": false, "items": q[1].map(func(t): return it("say_" + t, _name(t), say.bind(t), {"on": not brain.cmd_of(t).is_empty(), "open": true}))})
	if out.size() < 6: for t in no.slice(0, 3): out.append({"cap": "Not now" if t == no[0] else "", "items": [it("no_" + t, _name(t), Callable(), {"off": true})], "note": str(by_t[t].reason), "note_col": UiKit.FAINT})
	return out
func _ask(k: String) -> void: say("ASK"); brain.editing = "ASK"; brain.set_value("what", k)

# ------------------------------------------------------------------ the sentence and the keys
func _sentence_size(a: Aircraft) -> Dictionary:
	if brain.stack.is_empty(): return {"h": 78.0, "lines": []}
	var words := _items(a).filter(func(q): return not q.st in ["quiet", "extra"]); var fs := Style.S_FULL; var lines := _flow(words, fs, size.x - PAD * 2.0 - 16.0); if lines.size() > 5: fs = UiKit.S_SAY; lines = _flow(words, fs, size.x - PAD * 2.0 - 16.0)
	return {"h": 48.0 + lines.size() * Style.SAY_LINE, "lines": lines, "fs": fs}

## [words, colour]: something that is true and speaks against the order, never what to do about it.
func _fact() -> Array:
	if brain.hint != "": return [brain.hint, UiKit.WAIT]
	if PanelCommon.radio_fault(panel.position_id) != "" and Game.is_player(panel.position_id): return ["Your radio is dead. " + _way_out(), UiKit.BAD]
	var a: Aircraft = panel.ac(); if a != null and not a.on_ground and PanelCommon.sos(a) and a.emergency == "radio" and brain.stack.any(func(c): return c.t != "LIGHT"): return ["It cannot hear you, it only sees the light", UiKit.BAD]
	if brain.help() == "expert": return ["", UiKit.ARR]
	var t: String = brain.advice(); return [t if t != "" else Answers.fact(brain), UiKit.ARR]

var _fs := Style.S_FULL
func _say_box(s: Dictionary, fact: Array, y: float) -> void:
	var r := Rect2(14, y, size.x - 28, size.y - FOOT_H - y - 4.0); UiKit.box(self, r, UiKit.BG); var x := PAD + 8.0
	if brain.stack.is_empty():
		var g := guide(); var q: Dictionary = brain.reply(); var sent: bool = str(q.get("atc", "")) != "" and g[0] == 3
		UiKit.label(self, Rect2(x, y + 4, r.size.x - 40, 36), fact[0] if fact[0] != "" else {"Choose an order": "Choose what to say"}.get(g[1], g[1]), Style.S_ROW, fact[1] if fact[0] != "" else UiKit.TEXT if sent else UiKit.DIM)
		if sent: UiKit.label(self, Rect2(x, y + 38, r.size.x - 30, 34), _short(str(q.atc), r.size.x - 40, UiKit.S_SAY), UiKit.S_SAY, UiKit.DIM)
		return
	UiKit.label(self, Rect2(x, y + 4, 300, 34), "You will say", Style.S_ROW, UiKit.DIM); var ly := y + 40.0; _fs = s.fs
	for l in s.lines:
		for q in l: q.x += PAD + 8.0 - UiKit.SIDE; _item(q, ly)
		ly += Style.SAY_LINE
	if fact[0] != "": UiKit.label(self, Rect2(x, ly, r.size.x - 30, 34), fact[0], Style.S_ROW, fact[1])

## At the first call a desk also says its own name, as in brain.preview(): what stands here is what the pilot hears.
func _items(a: Aircraft) -> Array:
	var out := super._items(a); var head := "%s, %s," % [Phraseology.callsign_text(a), Phraseology.facility(panel.position_id, a)]; if str(brain.preview()).begins_with(head): out[0].s = head
	return out
## A word of the sentence. One that is still open is orange and opens its row.
func _item(q: Dictionary, y: float) -> void:
	var at := Vector2(q.x, y + _fs); var open: bool = q.st == "open"; UiKit.text(self, at, q.text, _fs, UiKit.WAIT if open else UiKit.ON)
	if q.get("post", "") != "": UiKit.text(self, at + Vector2(q.w, 0), q.post, _fs, UiKit.ON)
	if q.k == "": return
	var id := "word_%s_%s" % [q.t, q.k]; if hot == id or open: draw_rect(Rect2(q.x, at.y + 5, q.w, 2), UiKit.WAIT if open else UiKit.DIM)
	target(id, Rect2(q.x - 4, y, q.w + 8, Style.SAY_LINE), brain.open_blank.bind(q.t, q.k))
## "cross runway ___" and not "cross runway runway ___": the word before the blank has said it already.
func _flow(items: Array, fs: int, w: float) -> Array:
	for i in range(1, items.size()):
		var q: Dictionary = items[i]; if q.s != "" or q.k == "": continue
		var s: Dictionary = brain.slot(brain.cmd_of(q.t), q.k); if str(items[i - 1].s).to_lower().ends_with(str(ROWS.get(s.get("label", ""), s.get("label", "?"))).to_lower()): q.s = "____"
	return super._flow(items, fs, w)

static func cap_of(s: Dictionary) -> String: return CAP.get(s.key, ROWS.get(s.label, s.label))
func _keys_below() -> void:
	var y := size.y - FOOT_H; var a := Rect2(14, y, 560, 82); var b := Rect2(586, y, size.x - 600, 82); var open := []; for c in brain.stack: for s in brain.open_blanks(c): open.append([c.t, s])
	if brain.stack.is_empty():
		if brain.wants_repeat(): _key("fix", a, "Say it again", brain.correct, true)
		elif brain.can_correct(): _key("fix", a, "No, correct it", brain.correct, false)
		else: Style.button(self, a, "Say it", false, false, Style.S_MAIN, true)
		_key("close", b, "Close", func(): Game.select(null), false, Style.S_SECOND); return
	if open.is_empty(): _key("say_it", a, "Say it", panel.transmit, true)
	else: _key("say_it", a, "Choose: " + cap_of(open[0][1]).to_lower(), brain.open_blank.bind(open[0][0], open[0][1].key), false)
	_key("clear", b, "Clear", brain.clear, false, Style.S_SECOND)
func _key(id: String, r: Rect2, t: String, do: Callable, main: bool, fs := Style.S_MAIN) -> void: Style.button(self, r, t, main, hot == id, fs); target(id, r, do)

# ------------------------------------------------------------------ nobody chosen, or a plane of another desk
func _nobody_there() -> void:
	var bad := _afar(); var here := Game.is_player(panel.position_id); var y := size.y - 74.0 - 3 * 56.0 - bad.size() * 56.0 - 130.0; _conversation(HEADLINE + 16.0, y - 10.0); draw_rect(Rect2(0, y, size.x, size.y - y), UiKit.UP); var dead := PanelCommon.radio_fault(panel.position_id) != ""
	UiKit.label(self, Rect2(PAD, y + 14, size.x - PAD * 2, 50), "Touch a plane to talk to it" if here else "The computer works this desk", Style.S_NAME_TIME, UiKit.ON, UiKit.LEFT, true)
	UiKit.label(self, Rect2(PAD, y + 62, size.x - PAD * 2, 40), "Your radio is dead. " + _way_out() if dead and here else brain.hint if brain.hint != "" else "On the map, at the left edge, or in what was said above" if here else "Take it over on the position board", Style.S_ROW, UiKit.BAD if dead and here else UiKit.WAIT if brain.hint != "" else UiKit.DIM); y += 130.0
	for a: Aircraft in bad: _desk_row("sos_%d" % a.id, y, a.callsign, "%s, with %s" % [PanelCommon.trouble(a), PanelCommon.desk_name(a.controller)], "", UiKit.BAD, panel.choose.bind(a)); y += 56.0
	for p: StringName in OTHERS: if p != panel.position_id: var off: bool = PanelCommon.radio_fault(p) != ""; _desk_row("", y, PanelCommon.desk_name(p), "Its radio is dead" if off else PanelCommon.desk_news(p), str(Airport.FREQ[p]), UiKit.BAD if off else UiKit.TEXT); y += 56.0
func _desk_row(id: String, y: float, name_: String, what: String, freq: String, col: Color, do := Callable()) -> void:
	var r := Rect2(PAD, y, size.x - PAD * 2, 56); if id != "" and hot == id: draw_rect(r, UiKit.UP3)
	Style.caption(self, r, name_); UiKit.label(self, Rect2(PAD + COL, y, r.size.x - COL - 110, 56), what, Style.S_ROW, col); UiKit.label(self, r, freq, Style.S_NOTE, UiKit.DIM, UiKit.RIGHT); if id != "": target(id, r, do)

func _far(a: Aircraft) -> void:
	var told := PanelCommon.crew(a); var y := size.y - FOOT_H - 90.0 - told.size() * 56.0 - NAME_H; _conversation(HEADLINE + 16.0, y - 10.0); _head_of(a, y); y += NAME_H; var name_: String = SHORT_POS.get(a.controller, "")
	UiKit.label(self, Rect2(PAD, y, size.x - PAD * 2, 50), "The computer talks to it" if a.controller == panel.position_id else "Talks to %s, %s" % [name_, Airport.FREQ[a.controller]] if name_ != "" else "Talks to nobody right now", Style.S_KNOWN, UiKit.TEXT); y += 66.0
	for q in told: _desk_row("", y, q.cap, q.val if q.val != "" else "Not known yet", "", UiKit.TEXT if q.val != "" else UiKit.DIM); y += 56.0
	_key("back", Rect2(14, size.y - FOOT_H, size.x - 28, 82), "Back to your planes" if Game.is_player(panel.position_id) else "Close", func(): Game.select(null), false, Style.S_SECOND)
