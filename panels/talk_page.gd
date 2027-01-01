extends "res://panels/command_area.gd"
## The radio glass of a desk, to the right of its map (panels/work.gd). The sentence is the screen: what the pilot will hear stands there in large letters, every word that can be changed in a grey
## box, a missing one in orange. From top to bottom, always in the same places: who else waits; the chosen plane and what it said; the sentence; and below it either all orders of the desk or the
## choices for the word that was touched. The sentence goes out with the bar "Say it" on the metal below (panels/command.gd), and nowhere else.
##
## What can be ordered comes from ui/composer.gd (brain) and core/instruction_book.gd, the words for it from talk_words.gd, the lines of the sentence from talk_sentence.gd, the choices from talk_pick.gd.

const Words := preload("res://panels/talk_words.gd")
const Sentence := preload("res://panels/talk_sentence.gd")
const Pick := preload("res://panels/talk_pick.gd")
const Answers := preload("res://panels/work_answers.gd")
const Route := preload("res://panels/work_route.gd")
const Gate := preload("res://panels/work_gate.gd")
const P := Aircraft.Phase

const X := 32.0
const W := 796.0
const WHO := 126.0
const SAY := 264.0
const LOW := {&"TWR": 604.0, &"GND": 604.0, &"APP": 656.0, &"DEL": 656.0}       ## where the lower part begins: fixed for each desk
const END := 1030.0
const KEY_H := 46.0
const GAP := Vector2(8, 6)
const S := 24                                ## letters of everything that is not the plane or the sentence
const QUESTIONS := {"nature": "What is wrong?", "souls": "How many people, how much fuel?", "plan": "What do you want to do?", "help": "What help do you need?"}

var list: Array = []                         ## who calls or needs something soon, most urgent first (brain.due)
var band: Array = []                         ## what stands in the two places at the top
var rows: Array = []                         ## the lines of the sentence as they stand there now, for tests
var said := ""                               ## and the whole sentence
var half := {}                               ## a value that takes two touches (wind, height), after the first one
var _touched := {}
var _alone := ""                             ## an order without any word to change whose box was touched
var _all := -1                               ## the plane in trouble for which "All orders" was touched
var _why := ["", 0]                          ## why the last faint key cannot be used, and until when it stands there
var _from := 0                               ## the first line of a long list
var _open := ""
var _due := true

func _init() -> void:
	super._init()
	part("Band", _paint_band, func(): return band.map(func(q): return [q.st, q.name, q.t, q.get("since", -1.0)]))
	part("Who", _paint_who, func(): var a: Aircraft = panel.ac(); return [_key(), Words.kind_of(a) if a != null else "", _quote(a), brain.wrong().get("wrong"), brain.can_correct(), PanelCommon.sos(a) if a != null else false, Game.is_player(panel.position_id)])
	part("Say", _paint_say, func(): return [_key(), _line(), brain.reply().get("wait", false), Radio.log.size() if panel.ac() == null else 0, Radio._greeted.get(panel.ac().id if panel.ac() != null else -1, &"")])
	part("Low", _paint_low, _low_shows)
	part("Clock", _paint_clock, func(): return [_waits(), int(Sim.time) if not _waits().is_empty() else 0])
func low() -> float: return LOW[panel.position_id]

## All that the call depends on.
func _key() -> Array:
	var a: Aircraft = panel.ac(); return [a.id if a != null else -1, a.controller if a != null else &"", panel.mine(), hash(brain.stack), brain._sig, page(), brain.editing, brain.blank, brain.entry, _alone, brain.help(), Game.is_player(panel.position_id)]
func _low_shows() -> Array:
	var a: Aircraft = panel.ac(); var gate: Array = [Gate.picked, Gate.said(), Gate.state(Gate.picked) if Gate.picked != "" else "", Gate.held(a), Gate.icy(a), Gate.shut(a.stand) if a != null and a.stand != "" else false] if panel.position_id in [&"GND", &"DEL"] else []
	return [_key(), str(half), _from, _why[0], gate, PanelCommon.crew(a) if a != null else [], int(Sim.time * 0.5) if brain.current_slot().get("kind", "") == "traffic" or a == null else 0]

# ------------------------------------------------------------------ what it shows now
## "" nobody chosen, "other" a plane of another desk, "pick" the choices for one word, "ask" the questions to a crew in trouble, "orders" all orders of the desk
func page() -> String:
	var a: Aircraft = panel.ac(); if a == null: return ""
	if not panel.mine(): return "other"
	if not brain.current_slot().is_empty() or _alone != "" and not brain.cmd_of(_alone).is_empty(): return "pick"
	return "ask" if PanelCommon.sos(a) and a.emergency != "radio" and _all != a.id and not PanelCommon.crew(a).is_empty() else "orders"

func update(_force := false) -> void:
	_due = true; if _why[0] != "" and Time.get_ticks_msec() > _why[1]: _why[0] = ""
	look()
func think() -> void:
	var now := "%s|%s|%s" % [panel.ac().id if panel.ac() != null else -1, brain.editing, brain.blank]
	if now != _open: _open = now; half = {}; _touched = {}; _from = 0; _why[0] = ""
	if brain.editing != _alone and brain.blank != "": _alone = ""
	if panel.ac() == null or panel.ac().id != _all: _all = -1
	if _due: _due = false; list = brain.due(panel.position_id) if Game.is_player(panel.position_id) else []; _look_who()

## Who waits is asked four times a second, but the words are looked up again only when somebody new calls, something was said, or a call was begun.
var _whose := 0
func _look_who() -> void:
	var a: Aircraft = panel.ac(); var drafts: Array = brain._drafts.keys().filter(func(id): return not brain._drafts[id].is_empty()); var last: Dictionary = Radio.log[-1] if not Radio.log.is_empty() else {}
	var h := hash([a.id if a != null else -1, Radio.log.size(), last.get("time", 0.0), last.get("text", ""), int(Sim.time / 5.0), drafts, list.map(func(x): return [x.ac.id, x.calling, x.rank >= 60.0, x.tone, x.since, x.ac.phase, x.ac.assigned_runway, x.ac.emergency])])
	if h != _whose: _whose = h; band = _band_now()

## Two places: who else waits, or the last thing heard. A call that was begun for another plane has the second one.
func _band_now() -> Array:
	var a: Aircraft = panel.ac(); var pos: StringName = panel.position_id; var waits := []; var kept := {}; var heard := {}; var none := {"st": "none", "name": "Nobody else waits" if a != null else "Nobody waits", "t": "", "ac": null}
	for x in list: if x.ac != a and (x.calling or x.rank >= 60.0): waits.append({"st": "wait", "name": x.ac.callsign, "t": _wants(x), "short": Answers.wish(x), "ac": x.ac, "since": x.since if x.calling else -1.0, "bad": x.tone == "emergency"})
	for id in brain._drafts: var o: Aircraft = Sim.by_id(id); if o != null and o != a and o.controller == pos and not brain._drafts[id].is_empty(): kept = {"st": "kept", "name": o.callsign, "t": "Your call is begun and not said yet", "ac": o}
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 40), -1):
		var m: Dictionary = Radio.log[i]; var o: Aircraft = Sim.by_id(int(m.get("ac_id", -1))); if Sim.time - float(m.time) > 120.0: break
		if heard.is_empty() and m.pos == pos and m.get("from", "") == "PILOT" and o != null and o != a and not waits.any(func(q): return q.ac == o) and kept.get("ac") != o: heard = {"st": "old", "name": o.callsign, "t": Words.short(str(m.text), o), "short": Answers.doing(o).left(1).to_upper() + Answers.doing(o).substr(1), "ac": o}
	if not kept.is_empty(): return [waits[0] if not waits.is_empty() else none, kept]
	if waits.size() > 1: return waits.slice(0, 2)
	if waits.size() == 1: return [heard, waits[0]] if not heard.is_empty() else waits
	return [heard, none] if not heard.is_empty() else [none]
## What it asked for in its own words, or what it needs next
func _wants(x: Dictionary) -> String:
	if x.tone == "emergency": return PanelCommon.trouble(x.ac)
	if x.ac.phase == P.LINED_UP: return "Lined up on %s, waits for take-off" % x.ac.assigned_runway
	var m := Words.last_of(x.ac, panel.position_id) if x.calling and x.tone != "ask" else {}; return Words.short(str(m.text), x.ac) if not m.is_empty() and float(m.time) > x.since - 20.0 else Answers.wish(x)
func _quote(a: Aircraft, n := 2) -> Array:
	if a == null or not panel.mine(): return [[], 26]
	if a.emergency == "radio" and PanelCommon.sos(a): return [["No answer on the radio"], 26]
	var m := Words.last_of(a, panel.position_id); return Words.quote(str(m.text), a, W - 12.0, n) if not m.is_empty() else [[], 26]
## [height, since] of every waiting time on the glass
func _waits() -> Array:
	var out := []; for i in band.size(): if Answers.waited(band[i].get("since", -1.0)) != "": out.append([10.0 + i * 52.0, band[i].since, band[i].get("bad", false)])
	var a: Aircraft = panel.ac(); if a != null and panel.mine() and not PanelCommon.sos(a): for x in list: if x.ac == a and x.calling and Answers.waited(x.since) != "": out.append([WHO, x.since, false])
	return out

# ------------------------------------------------------------------ the top
func _paint_band() -> void:
	for i in band.size():
		var q: Dictionary = band[i]; var r := Rect2(X, 10.0 + i * 52.0, W, KEY_H); var id := "band_%d" % i; var c := {"wait": UiKit.WAIT_BG, "kept": UiKit.UP2}.get(q.st, Color.TRANSPARENT) as Color
		if hot == id: c = _lit(c if c.a > 0.0 else UiKit.UP)
		if c.a > 0.0: UiKit.box(on, r, c, 3)
		var strong: bool = q.st in ["wait", "kept"]; var nw := UiKit.width(q.name, S, strong); UiKit.label(on, Rect2(X + 14, r.position.y, W - 28, KEY_H), q.name, S, UiKit.BAD if q.get("bad", false) else UiKit.ON if strong else UiKit.FAINT, UiKit.LEFT, strong)
		if q.t != "": var x := X + 14.0 + maxf(124.0, nw + 16.0); var w := X + W - 14.0 - x - (150.0 if q.get("since", -1.0) >= 0.0 else 0.0); UiKit.label(on, Rect2(x, r.position.y, w, KEY_H), q.t if UiKit.width(q.t, S) <= w else q.get("short", q.t), S, UiKit.TEXT if strong else UiKit.FAINT)
		if q.get("ac") != null: target(id, r, panel.choose.bind(q.ac))
func _paint_clock() -> void:
	for q in _waits(): UiKit.label(on, Rect2(X, q[0], W - (14.0 if q[0] < WHO else 0.0), KEY_H if q[0] < WHO else 48.0), "waits " + UiKit.mmss(Sim.time - q[1]), S if q[0] < WHO else 26, UiKit.BAD if q[2] else UiKit.WAIT, UiKit.RIGHT, true)

func _paint_who() -> void:
	var a: Aircraft = panel.ac(); if a == null: _nobody(); return
	var bad := PanelCommon.sos(a); var right := UiKit.width(PanelCommon.trouble(a), 26, true) if bad else UiKit.width("waits 00:00", 26, true); var w := UiKit.width(a.callsign, 40, true)
	UiKit.label(on, Rect2(X, WHO, w + 4, 48), a.callsign, 40, UiKit.ON, UiKit.LEFT, true); UiKit.label(on, Rect2(X + w + 18, WHO, W - w - 18 - right - 20, 48), Words.kind_of(a), 25, UiKit.DIM)
	if bad: UiKit.label(on, Rect2(X, WHO, W, 48), PanelCommon.trouble(a), 26, UiKit.BAD, UiKit.RIGHT, true)
	var y := WHO + 48.0; var e: Dictionary = brain.wrong(); var again: bool = brain.is_fix() or brain.can_correct() and (not e.is_empty() or brain.help() == "expert"); var l: Array = _quote(a, 1 if again else 2)
	for t in l[0]: UiKit.label(on, Rect2(X, y, W, 36), t, l[1], UiKit.TEXT); y += 36.0
	if not again: return
	y = WHO + 84.0; var r := _key_at("fix", Rect2(X + W - UiKit.width("Correct the readback", S, true) - 28.0, y, 0, KEY_H), "Correct the readback", brain.fix, "in" if brain.is_fix() else "")
	if brain.is_fix() and e.is_empty(): e = Radio.pending_error(a)
	if e.is_empty() or brain.help() == "expert": return
	var x := X; var s: Dictionary = InstructionBook.slots(e.cmd, a, panel.position_id).filter(func(q): return q.key == e.key).pop_front() if e.has("cmd") else {}; if s == null: s = {}
	for q in [["You said", _value(s, e.right), UiKit.ON], ["They answered", _value(s, e.wrong), UiKit.BAD]]:
		if x > X and x + UiKit.width(q[0], 26) + UiKit.width(q[1], 36, true) + 14.0 > r.position.x: UiKit.label(on, Rect2(x, y, r.position.x - x - 12.0, KEY_H), "%s %s" % [q[0], q[1]], 26, q[2]); break
		UiKit.label(on, Rect2(x, y, 300, KEY_H), q[0], 26, UiKit.DIM); x += UiKit.width(q[0], 26) + 8.0; var fs := 36 if q[1].length() < 8 else 26; UiKit.label(on, Rect2(x, y, 400, KEY_H), q[1], fs, q[2], UiKit.LEFT, true); x += UiKit.width(q[1], fs, true) + 32.0
static func _value(s: Dictionary, v: Variant) -> String: return InstructionBook.value_text(s, v).trim_suffix(" kt").trim_suffix(" nm") if not s.is_empty() else str(v)

# ------------------------------------------------------------------ the sentence
## [words, colour] at the right above the sentence: something that is true and speaks against it, never what to do about it
func _line() -> Array:
	if brain.hint != "": return [brain.hint, UiKit.WAIT]
	var a: Aircraft = panel.ac(); var pos: StringName = panel.position_id
	if PanelCommon.radio_fault(pos) != "" and Game.is_player(pos): return ["Your radio is dead. " + Words.way_out(pos), UiKit.BAD]
	if a == null or not panel.mine(): return ["", UiKit.DIM]
	if not a.on_ground and PanelCommon.sos(a) and a.emergency == "radio" and brain.stack.any(func(c): return c.t != "LIGHT"): return ["It cannot hear you, it only sees the light", UiKit.BAD]
	var m: Dictionary = brain.on_air(pos); if str(m.get("kind", "")) == "BLOCKED": return ["Two call at once", UiKit.WAIT]
	if brain.wants_repeat() and brain.stack.any(func(c): return c.has("_again")): return ["It did not hear you", UiKit.WAIT]
	if brain.help() != "expert":
		var t: String = brain.advice(); if t == "": t = Answers.fact(brain)
		if t != "": return [t, UiKit.ARR]
		var l: Dictionary = brain.last; if brain.stack.is_empty() and not l.is_empty() and l.ac_id == a.id and not l.issues.is_empty() and Time.get_ticks_msec() - int(l.real) < 12000: return ["%s %s" % [str(l.issues[0].label), "was left out" if l.issues[0].level == "missing" else "was wrong"], UiKit.WAIT]
	return ["Touch a marked word to change it" if page() == "orders" and not brain.stack.is_empty() and brain.help() != "expert" else "", UiKit.DIM]
func _freq() -> String: return "%s %s" % [PanelCommon.desk_name(panel.position_id), Sentence.full(str(Airport.FREQ.get(panel.position_id, "")))]

func _paint_say() -> void:
	var end := low(); on.draw_rect(Rect2(0, SAY, size.x, end - SAY), UiKit.UP); rows = []; said = ""; var a: Aircraft = panel.ac(); var line := _line(); var show: bool = brain.stack.any(func(c): return c.t == "LIGHT"); var r: Dictionary = brain.reply(); var sent: bool = brain.stack.is_empty() and r.get("wait", false) and str(r.get("atc", "")) != "" and panel.mine()
	var cap := "Heard on " + _freq() if a == null else "" if not panel.mine() else "You will show with the signal lamp" if show else "You showed with the signal lamp" if sent and r.get("light", false) else ("You said on " if sent else "You will say on ") + _freq(); var cw := UiKit.width(cap, S)
	if line[0] == "" or UiKit.width(line[0], S) <= W - cw - 30.0: UiKit.label(on, Rect2(X, SAY + 14, W, 36), cap, S, UiKit.DIM)
	elif line[1] == UiKit.DIM: UiKit.label(on, Rect2(X, SAY + 14, W, 36), cap, S, UiKit.DIM); line = ["", UiKit.DIM]
	else: cw = -30.0
	UiKit.label(on, Rect2(X + cw + 30.0, SAY + 14, W - cw - 30.0, 36), line[0], S, line[1], UiKit.RIGHT if cw > 0.0 else UiKit.LEFT)
	if a == null: _heard(SAY + 50.0, end - 10.0); return
	if not panel.mine(): _far(a); return
	var y0: float = SAY + 50.0; var groups: Array = [[{"s": Words.tidy(str(r.atc)), "t": "", "k": "", "st": ""}]] if sent else Sentence.pieces(brain); var q := Sentence.lay(groups, W, end - 10.0 - y0); var fs: int = q.fs; var lh: float = q.lh; rows = q.rows
	for i in q.rows.size():
		var y: float = y0 + i * lh
		for w: Dictionary in q.rows[i]:
			said += w.s + " "; var b := Rect2(X + w.x, y + 1.0, w.w, clampf(lh - 8.0, 33.0, 68.0)); if not w.box: UiKit.label(on, Rect2(b.position, Vector2(b.size.x + 2.0, b.size.y)), w.s, fs, UiKit.DIM if sent else UiKit.TEXT); continue
			var id := "word_%s_%s" % [w.t, w.k]; var here: bool = brain.editing == w.t and brain.blank == w.k and w.k != "" or _alone == w.t and w.k == "*"; var miss: bool = w.st == "open" and not here
			if miss: UiKit.box(on, b, UiKit.WAIT_BG if hot != id or w.k == "" else _lit(UiKit.WAIT_BG), 3, UiKit.WAIT, 2)
			else: UiKit.box(on, b, UiKit.ON if here and w.st != "open" else UiKit.WAIT if here else _lit(UiKit.UP3) if hot == id else UiKit.UP3, 3)
			UiKit.label(on, Rect2(b.position.x + Sentence.PAD, b.position.y, b.size.x - Sentence.PAD * 2.0 + 2.0, b.size.y), w.s, fs, UiKit.WAIT if miss else UiKit.ON_INK if here else UiKit.ON, UiKit.LEFT, true)
			if w.k != "": target(id if on.targets.all(func(t): return t.id != id) else id + "_%d" % on.targets.size(), b, _word.bind(w.t, w.k))
func _word(t: String, k: String) -> void:
	_why[0] = ""; if k == "*": _alone = t; brain.close_editor(); queue_redraw(); return
	_alone = ""; brain.open_blank(t, k)

## The last things said on this frequency, the newest at the bottom. A touch chooses the plane.
func _heard(y0: float, y1: float) -> void:
	var out := []; var room := y1 - y0
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 80), -1):
		var m: Dictionary = Radio.log[i]; if m.pos != panel.position_id: continue
		var l := Array(UiKit.wrap(Words.tidy(str(m.text)), W - 150.0, S))
		if l.size() * 32.0 + 10.0 > room: break
		room -= l.size() * 32.0 + 10.0; out.push_front([m, l])
	if out.is_empty(): UiKit.label(on, Rect2(X, y0, W, 40), "Nothing was said yet", S, UiKit.FAINT); return
	var y := y0
	for i in out.size():
		var m: Dictionary = out[i][0]; var a: Aircraft = Sim.by_id(int(m.get("ac_id", -1))); var pilot: bool = m.get("from", "") == "PILOT"; var id := "heard_%d" % i; var r := Rect2(X - 14, y, W + 28, out[i][1].size() * 32.0 + 6.0)
		if hot == id: UiKit.box(on, r, UiKit.UP2, 3)
		UiKit.label(on, Rect2(X, y + 3, 140, 32), "You" if m.get("player", false) else a.callsign if pilot and a != null else "Pilot" if pilot else "Computer", S, UiKit.ON if pilot else UiKit.DIM, UiKit.LEFT, pilot)
		for t in out[i][1]: UiKit.label(on, Rect2(X + 150, y + 3, W - 150, 32), t, S, UiKit.TEXT if pilot else UiKit.DIM); y += 32.0
		y += 10.0; if a != null: target(id, r, panel.choose.bind(a))

# ------------------------------------------------------------------ the lower part
func _paint_low() -> void:
	var a: Aircraft = panel.ac()
	match page():
		"": _nobody_low()
		"other": _far_low(a)
		"pick": _picks()
		"ask": _questions(a)
		_: _orders(a)

static func _lit(c: Color) -> Color: return c.lerp(UiKit.ON, 0.14)
## A key of the glass. st: "" can be chosen, "in" in this call, "on" the value of now, "no" not possible. note stands behind the words. A width of 0 is as wide as its words.
func _key_at(id: String, r: Rect2, t: String, do: Callable, st := "", left := true, note := "") -> Rect2:
	var bold := st in ["in", "on"]; if r.size.x <= 0.0: r.size.x = UiKit.width(t, S, true) + 28.0
	var bg: Color = {"in": UiKit.UP3, "on": UiKit.ON, "no": Color.TRANSPARENT}.get(st, UiKit.UP2); if hot == id and st != "on": bg = _lit(bg) if st != "no" else UiKit.UP
	if bg.a > 0.0: UiKit.box(on, r, bg, 3)
	var col: Color = {"in": UiKit.ON, "on": UiKit.ON_INK, "no": UiKit.FAINT}.get(st, UiKit.TEXT); var pad := 14.0 if left else 4.0; var nw := UiKit.width(note, S) + 16.0 if note != "" else 0.0
	UiKit.label(on, Rect2(r.position.x + pad, r.position.y, r.size.x - pad * 2.0 - nw, r.size.y), t, S, col, UiKit.LEFT if left else UiKit.CENTER, bold)
	if note != "": UiKit.label(on, Rect2(r.position.x + pad, r.position.y, r.size.x - pad * 2.0, r.size.y), note, S, UiKit.ON_INK if st == "on" else UiKit.DIM if st != "no" else UiKit.FAINT, UiKit.RIGHT)
	if do.is_valid(): target(id, r, do)
	return r
func _label(y: float, t: String, right := "", col := UiKit.FAINT, x := X, w := W) -> void: UiKit.label(on, Rect2(x, y - 3.0, w, 36), t, S, UiKit.DIM); if right != "": UiKit.label(on, Rect2(x + UiKit.width(t, S) + 20.0, y - 3.0, w - UiKit.width(t, S) - 20.0, 36), right, S, col, UiKit.RIGHT)
func _third(i: int, y: float) -> Rect2: return Rect2(X + (i % 3) * 268.0, y + (i / 3) * (KEY_H + GAP.y), 260.0, KEY_H)

## Where an order stands never changes, so the hand learns the places. Bold = in this call, faint = not possible now.
func orders_of() -> Array:
	var g: Array = Words.PLACES[panel.position_id].duplicate(true); for d in brain.descs: if d.enabled and not d.t in g[0] and not d.t in g[1] and not d.t in Words.METAL: g[1].append(d.t)
	return g
func _orders(a: Aircraft) -> void:
	var y := low() + 18.0; var g := orders_of(); var free: bool = brain.stack.is_empty(); var plan: bool = panel.position_id == &"DEL"; var note: Array = [_why[0], UiKit.TEXT] if _why[0] != "" else ["The flight plan" if plan else "Faint: not possible now, touch to see why" if free else "Bold: in this call. Faint: not possible now", UiKit.FAINT]
	for i in 2:
		if i == 1: y += 14.0
		var cap: String = (["Choose what to say", "Or one of these"] if free else ["Or say instead", "Add to this call"])[i]
		if i == 0 and plan and _why[0] == "": _label(y, cap, "", UiKit.FAINT, X, 290.0); UiKit.label(on, Rect2(X + 300.0, y - 3.0, 400, 36), "The flight plan", S, UiKit.DIM)
		else: _label(y, cap, note[0] if i == 0 else "", note[1])
		y += 36.0; for k in g[i].size(): var id: String = g[i][k]; _key_at("say_" + id, _third(k, y) if not plan else Rect2(X, y + k * 52.0, 260.0, KEY_H), _name(id), say.bind(id), state_of(id))
		y += (ceilf(g[i].size() / 3.0) if not plan else float(g[i].size())) * (KEY_H + GAP.y) - GAP.y
	if plan: _plan(a, low() + 54.0)
	if panel.position_id in [&"GND", &"DEL"]: _gate(a, y + 14.0)

func _name(id: String) -> String: return Words.name_of(brain.desc(id), id, "" if id != "CONTACT" else str(brain.cmd_of("CONTACT").get("pos", brain.desc("CONTACT").get("cmd", {}).get("pos", _next_desk()))))
func _next_desk() -> String: return str({&"DEL": &"GND", &"GND": &"TWR", &"TWR": &"APP" if panel.ac() == null or not panel.ac().is_arrival else &"GND", &"APP": &"CTR" if panel.ac() == null or not panel.ac().is_arrival else &"TWR"}[panel.position_id])
func state_of(id: String) -> String:
	var t := id.get_slice("/", 0); var c: Dictionary = brain.cmd_of(t) if not brain.is_fix() else {}
	var k := id.get_slice("/", 1) if "/" in id else ""; if k == "" and not c.is_empty() or k != "" and c.has(k) and str(c[k]) != str(Words.NOTHING.get(id)): return "in"
	return "" if no(id) == "" else "no"
## Why an order cannot be given now, "" = it can
func no(id: String) -> String:
	var t := id.get_slice("/", 0); var d: Dictionary = brain.desc(t); var a: Aircraft = panel.ac()
	if d.is_empty(): return Words.why_not(t, a)
	if not d.enabled: var w := str(d.get("reason", "")).trim_suffix("."); return Words.lower(w) if w != "" else Words.why_not(t, a)
	if "/" in id and brain.cmd_of(t).is_empty() and not brain.stack.is_empty() and brain.stack.any(func(c): return c.t in Words.PLACES[panel.position_id][0]): return "it goes with \u201c%s\u201d" % Words.NAMES[t]
	return ""

## An order was touched, here or on the metal. One that is in the call already opens its first word.
func say(id: String) -> void:
	if not panel.mine(): return
	var t := id.get_slice("/", 0); var w := no(id) if brain.cmd_of(t).is_empty() or brain.is_fix() else ""; _alone = ""
	if w != "": _why = ["%s: %s" % [_name(id), w], Time.get_ticks_msec() + 6000]; UiKit.click("error"); queue_redraw(); return
	_why[0] = ""; if brain.is_fix(): brain.put_back()
	if "/" in id:
		if brain.cmd_of(t).is_empty(): _room_for(t); brain.pick(t)
		if not brain.cmd_of(t).is_empty(): brain.open_blank(t, id.get_slice("/", 1))
	elif not brain.cmd_of(t).is_empty():
		if t in Words.METAL: brain.remove(t)
		else: _open_first(t)
	else: _room_for(t); brain.pick(t)
	queue_redraw()
## What takes the place of what: the first group of a desk is one choice, except at Approach, and three things are always said by themselves.
func _room_for(t: String) -> void:
	var first: Array = Words.PLACES[panel.position_id][0]
	if t in Words.ALONE or brain.stack.any(func(c): return c.t in Words.ALONE) or t in first and WorkScreen.untouched(brain.stack): brain.clear()
	elif t in first and panel.position_id != &"APP": brain.stack = brain.stack.filter(func(c): return not c.t in first)
func _open_first(t: String) -> void:
	var c: Dictionary = brain.cmd_of(t); var k: String = brain._next(c, ""); var l: Array = brain.slots(c); if k == "": k = str(brain.MAIN.get(t, "runway" if l.any(func(s): return s.key == "runway") else ""))
	if k == "": for w in InstructionBook.tokens(brain._public(c), brain.ac, brain.pos): if k == "" and w.key != "" and w.state in ["set", "open"]: k = w.key
	if k == "" and not l.is_empty(): k = l[0].key
	if k == "": _alone = t; brain.close_editor()
	else: brain.open_blank(t, k)

# ------------------------------------------------------------------ the choices for one word
func put(t: String, k: String, v: Variant) -> void:
	if brain.cmd_of(t).is_empty(): return
	brain.editing = t; brain.blank = k; brain.set_value(k, v); queue_redraw()
## One half of a value that takes two touches. What stood there before stays until the other half is chosen, too.
func put_half(k: String, what: String, v: int) -> void:
	var c: Dictionary = brain.cmd_of(brain.editing); var wind := k == "wind"; if c.is_empty(): return
	if half.is_empty() and c.has(k): half = c[k].duplicate() if wind else {"th": int(c[k]) / 1000, "hu": int(c[k]) % 1000 / 100}
	half[what] = v; _touched[what] = true; var done: bool = _touched.has("dir") and _touched.has("kt") or _touched.has("th") and _touched.has("hu")
	if wind and half.has("dir") and half.has("kt"): if int(half.get("gust", 0)) <= int(half.kt) + 4: half.gust = 0
	if wind and int(half.get("dir", 0)) > 0 and int(half.get("kt", 0)) > 0: brain.set_value(k, {"dir": int(half.dir), "kt": int(half.kt), "gust": int(half.get("gust", 0))}, done)
	elif not wind and half.has("th") and half.has("hu"): brain.set_value(k, int(half.th) * 1000 + int(half.hu) * 100, done)
	queue_redraw()
func new_code() -> void: Pick.new_code(brain); queue_redraw()
## The page stays open while the way is put together letter by letter.
func letter(n: String) -> void: Route.letter(brain, n); _stay()
func undo_letter() -> void: Route.undo(brain); _stay()
func _stay() -> void: var c := Route.order(brain); if not c.is_empty(): brain.open_blank(c.t, "route")

func take_out() -> void:
	var t: String = _alone if _alone != "" else brain.editing; var c: Dictionary = brain.cmd_of(t); var k: String = brain.blank if _alone == "" else ""; var id := "%s/%s" % [t, k]; _alone = ""
	if brain.is_fix(): brain.put_back()
	elif Words.NOTHING.has(id): brain.set_value(k, Words.NOTHING[id])
	elif k != "" and brain.slot(c, k).get("optional", false) and c.has(k): c.erase(k); c._by.erase(k); brain.close_editor(); brain.changed()
	elif brain.stack.size() == 1: brain.erase()
	else: brain.remove(t)
	queue_redraw()
func _out_name() -> String:
	var t: String = _alone if _alone != "" else brain.editing; var k: String = brain.blank if _alone == "" else ""; var id := "%s/%s" % [t, k]; var own: bool = Words.NOTHING.has(id) or k != "" and brain.slot(brain.cmd_of(t), k).get("optional", false) and brain.cmd_of(t).has(k)
	return "Take out " + (Words.OUT.get(id, Words.also(t, k).left(1).to_lower() + Words.also(t, k).substr(1)) if own else Words.OUT.get(t, "it"))
func all_orders() -> void:
	_alone = ""; if panel.ac() != null: _all = panel.ac().id
	brain.close_editor(); queue_redraw()

func _picks() -> void:
	var t: String = _alone if _alone != "" and brain.current_slot().is_empty() else brain.editing; var c: Dictionary = brain.cmd_of(t); var s: Dictionary = brain.current_slot(); var y := low() + 18.0
	var gone: bool = not s.is_empty() and not c.has(s.key) and not s.optional; var x := X + W; var r := _key_at("all_orders", Rect2(x - UiKit.width("All orders", S) - 28.0, y, UiKit.width("All orders", S) + 28.0, KEY_H), "All orders", all_orders); x = r.position.x - 8.0
	var o := _out_name(); r = _key_at("take_out", Rect2(x - UiKit.width(o, S) - 28.0, y, UiKit.width(o, S) + 28.0, KEY_H), o, take_out); x = r.position.x
	var head: String = Words.name_of(brain.desc(t), t) if s.is_empty() else Words.title(t, s.key) + (" to %s" % c.entry if s.key == "route" and str(c.get("entry", "")) != "" else " to stand %s" % c.stand if s.key == "route" and str(c.get("stand", "")) != "" else ""); if gone: var m := Words.missing(t, s.key); head = "Still missing: " + m if UiKit.width("Still missing: " + m, 25, true) <= x - X - 24.0 else m.left(1).to_upper() + m.substr(1)
	UiKit.label(on, Rect2(X, y, x - X - 24.0, KEY_H), head, 25, UiKit.WAIT if gone else UiKit.ON, UiKit.LEFT, true); y += KEY_H + 12.0; if s.is_empty(): return
	var l := Pick.of(self, c, s); var more := _also(c, s)
	if not more.is_empty(): l.append({"label": "Also say", "cols": 3, "left": true, "keys": more}); if _height(l, 35.0) > END - y: l.pop_back()      # no room: it stands beside another word of the order
	var why: String = InstructionBook.why(brain._public(c), s.key) if brain.help() == "trainee" else ""; var end := _blocks(l, y, END)
	if why != "" and end + 44.0 <= END and UiKit.width(why, S) <= W: UiKit.label(on, Rect2(X, END - 38.0, W, 36), why, S, UiKit.FAINT)
## What can still be said with this order and is not said yet
func _also(c: Dictionary, s: Dictionary) -> Array:
	var out := []; if c.has("_fix"): return out
	var here := Pick.keys_of(c.t, s.key); for w in InstructionBook.tokens(brain._public(c), brain.ac, brain.pos): if w.key != "" and w.state in ["quiet", "extra"] and not w.key in here and not "%s/%s" % [c.t, w.key] in Words.PLACES[&"TWR"][1] and not out.any(func(q): return q.k == w.key): out.append({"id": "also_" + w.key, "k": w.key, "t": Words.also(c.t, w.key), "do": brain.open_blank.bind(c.t, w.key)})
	return out

## Lays the blocks of talk_pick.gd one below the other. When they are too high for the place the lines get a little lower, and the longest list gets pages.
func _blocks(l: Array, y0: float, y1: float) -> float:
	var kh := KEY_H; for h: float in [46.0, 42.0, 38.0, 35.0]: kh = h; if _height(l, h) <= y1 - y0: break
	if _height(l, kh) > y1 - y0: kh = KEY_H if l.any(func(b): return b.get("more", false)) else kh
	var y := y0; var over := _height(l, kh) - (y1 - y0)
	for i in l.size():
		var b: Dictionary = l[i]; if i > 0: y += 12.0 if _has_label(b) else 6.0
		if b.has("beside"):
			var x := X; var h := 0.0; var rest: float = W - b.beside.reduce(func(n, q): return n + q.w + 24.0, -24.0)
			for q in b.beside: var w: float = q.w if q.w > 0.0 else rest; h = maxf(h, _block(q, x, y, w, kh, 99)); x += w + 24.0
			y += h; continue
		var n := 99; if over > 0.0 and b.get("more", false): n = maxi(1, ceili(b.keys.size() / float(b.cols)) - ceili(over / (kh + 6.0)))
		y += _block(b, X, y, W, kh, n)
	return y
func _has_label(b: Dictionary) -> bool: return b.get("label", "") != "" and not b.has("inline") or b.has("beside")
func _height(l: Array, kh: float) -> float:
	var y := 0.0
	for i in l.size():
		var b: Dictionary = l[i]; if i > 0: y += 12.0 if _has_label(b) else 6.0
		var h := 0.0; for q in b.get("beside", [b]): h = maxf(h, (36.0 if q.label != "" and not q.has("inline") else 0.0) + ceilf(q.keys.size() / float(q.cols)) * (kh + 6.0) - 6.0)
		y += h
	return y
## n: as many lines fit. A longer list ends with the key "More".
func _block(b: Dictionary, x: float, y: float, w: float, kh: float, n: int) -> float:
	var y0 := y; var cols: int = b.cols; var kw := (w - GAP.x * (cols - 1)) / cols; var keys: Array = b.keys; var at := 1 if b.has("inline") else 0
	if at == 1: UiKit.label(on, Rect2(x, y, kw, kh), b.label, S, UiKit.DIM)
	elif b.label != "": _label(y, b.label, "", UiKit.FAINT, x, w); y += 36.0
	if ceili(keys.size() / float(cols)) > n:
		var each := n * cols - 1; var on_ := keys.filter(func(q): return q.get("on", false)); if _from * each >= keys.size(): _from = 0
		if _from == 0 and not on_.is_empty() and keys.find(on_[0]) >= each: keys = on_ + keys.filter(func(q): return not q.get("on", false))      # what stands in the sentence is on the first page
		keys = keys.slice(_from * each, (_from + 1) * each) + [{"id": "more", "t": "More", "do": func(): _from += 1; queue_redraw()}]
	for i in keys.size():
		var q: Dictionary = keys[i]; var j := i + at; _key_at(q.id, Rect2(x + (j % cols) * (kw + GAP.x), y + (j / cols) * (kh + 6.0), kw, kh), q.t, q.do if not q.get("off", false) else Callable(), "on" if q.get("on", false) else "no" if q.get("off", false) else "", b.get("left", false), q.get("note", ""))
	return y - y0 + ceilf(keys.size() / float(cols)) * (kh + 6.0) - 6.0

# ------------------------------------------------------------------ a crew in trouble
func _questions(a: Aircraft) -> void:
	var y := low() + 18.0; var c: Dictionary = brain.cmd_of("ASK"); var x := X + W; var r := _key_at("all_orders", Rect2(x - UiKit.width("All orders", S) - 28.0, y, UiKit.width("All orders", S) + 28.0, KEY_H), "All orders", all_orders)
	UiKit.label(on, Rect2(X, y, r.position.x - X - 20.0, KEY_H), "Ask the crew" if brain.stack.is_empty() else "Add a question to this call", 25, UiKit.ON, UiKit.LEFT, true); y += KEY_H + 12.0
	UiKit.label(on, Rect2(X + 472, y - 4, W - 472, 36), "The crew told you", S, UiKit.DIM); y += 38.0
	for q in PanelCommon.crew(a):
		_key_at("ask_" + str(q.key), Rect2(X, y, 444, KEY_H), QUESTIONS[q.key], ask.bind(str(q.key)), "in" if str(c.get("what", "")) == str(q.key) else ""); y += _told(q.val, y) + 8.0
## What the crew has answered, at the right of the question
func _told(val: String, y: float) -> float:
	var l := Words.whole(val if val != "" else "Not known yet", W - 472.0, S, 4); var top := y + maxf(0.0, (KEY_H - l.size() * 30.0) * 0.5)
	for i in l.size(): UiKit.label(on, Rect2(X + 472, top + i * 30.0, W - 472, 30), l[i], S, UiKit.ON if val != "" else UiKit.DIM)
	return maxf(KEY_H, l.size() * 30.0)
func ask(k: String) -> void:
	if str(brain.cmd_of("ASK").get("what", "")) == k: brain.remove("ASK"); queue_redraw(); return
	if brain.cmd_of("ASK").is_empty(): _room_for("ASK"); if brain.is_fix(): brain.clear()
	if brain.cmd_of("ASK").is_empty(): brain.pick("ASK")
	if not brain.cmd_of("ASK").is_empty(): brain.editing = "ASK"; brain.set_value("what", k); brain.close_editor()
	queue_redraw()

# ------------------------------------------------------------------ Ground and Delivery: the gate and the plan
func gate_keys(a: Aircraft) -> Array:
	if a == null or not Airport.stands.has(a.stand) or a.phase in [P.TAXI_OUT, P.HOLD_SHORT, P.PUSHBACK, P.CLIMB, P.LINED_UP, P.TAKEOFF_ROLL]: return []
	var l := []; if Gate.can_hold(a): l.append({"id": "gate_hold", "t": "Let it go" if Gate.held(a) else "Hold it 5 minutes", "do": Gate.hold.bind(a), "on": Gate.held(a)})
	if Gate.can_move(a): l.append({"id": "gate_other", "t": "Another gate", "do": Gate.other.bind(a)})
	if Gate.icy(a): l.append({"id": "gate_ice", "t": "Send the ice truck", "do": Gate.ice.bind(a)})
	l.append({"id": "gate_close", "t": "Open the gate" if Gate.shut(a.stand) else "Close the gate", "do": Gate.close.bind(a.stand), "on": Gate.shut(a.stand)}); return l
func _gate(a: Aircraft, y: float) -> void:
	var l := gate_keys(a); if l.is_empty(): return
	_label(y, "Gate %s, without the radio" % a.stand, Gate.said(), UiKit.TEXT); for i in l.size(): _key_at(l[i].id, _third(i, y + 36.0), l[i].t, l[i].do, "in" if l[i].get("on", false) else "")
## What the plan says, to compare the clearance with. A plan can carry mistakes; to see them is up to the player.
func _plan(a: Aircraft, y: float) -> void:
	var c: Dictionary = brain.cmd_of("CLEARANCE"); for q in [["dest", "Flies to"], ["sid", "Leaves"], ["cruise", "Flies"], ["squawk", "Code " + str(c.get("squawk", a.squawk))]]:
		var f := Pick.fact(brain, q[0], c); if f[0] == "": continue
		UiKit.label(on, Rect2(X + 300, y, W - 300, 38), q[1], S, UiKit.DIM); var x := X + 300.0 + UiKit.width(q[1], S) + 12.0; UiKit.label(on, Rect2(x, y, X + W - x, 38), f[0], S, UiKit.ARR if f[1] else UiKit.TEXT); y += 40.0

# ------------------------------------------------------------------ nobody chosen, or a plane of another desk
func _nobody() -> void:
	var here := Game.is_player(panel.position_id); UiKit.label(on, Rect2(X, WHO, W, 48), "Touch a plane to talk to it" if here else "The computer works this desk", 40, UiKit.ON, UiKit.LEFT, true)
	UiKit.label(on, Rect2(X, WHO + 48, W, 36), "On the map, or at its left edge" if here else "Take it over on the position board", 26, UiKit.TEXT)
func _nobody_low() -> void:
	var y := low() + 18.0; var pos: StringName = panel.position_id; var bad := Sim.aircraft.filter(func(a): return PanelCommon.sos(a) and a.controller != pos and a.phase != P.CRASHED)
	if pos in [&"GND", &"DEL"] and Gate.picked != "" and Game.is_player(pos):
		_label(y, "Gate %s: %s" % [Gate.picked, Gate.state(Gate.picked)], Gate.said(), UiKit.TEXT); _key_at("gate_close", Rect2(X, y + 36.0, 260, KEY_H), "Open the gate" if Gate.shut(Gate.picked) else "Close the gate", Gate.close.bind(Gate.picked)); y += 100.0
	if not bad.is_empty():
		_label(y, "In trouble at another desk"); y += 36.0
		for a: Aircraft in bad.slice(0, 3): _key_at("sos_%d" % a.id, Rect2(X, y, W, KEY_H), "%s: %s" % [a.callsign, PanelCommon.trouble(a)], panel.choose.bind(a), "", true, "with " + PanelCommon.desk_name(a.controller)); y += 52.0
		y += 14.0
	_label(y, "The other desks"); y += 36.0
	for p: StringName in [&"DEL", &"GND", &"TWR", &"APP"]: if p != pos:
		var off: bool = PanelCommon.radio_fault(p) != ""; UiKit.label(on, Rect2(X, y, 150, 40), PanelCommon.desk_name(p), S, UiKit.DIM); UiKit.label(on, Rect2(X + 150, y, W - 270, 40), "Its radio is dead" if off else PanelCommon.desk_news(p), S, UiKit.BAD if off else UiKit.TEXT); UiKit.label(on, Rect2(X, y, W, 40), Sentence.full(str(Airport.FREQ[p])), S, UiKit.FAINT, UiKit.RIGHT); y += 40.0
func _far(a: Aircraft) -> void:
	var n: String = Words.SHORT_POS.get(a.controller, ""); var mine_: bool = a.controller == panel.position_id
	UiKit.label(on, Rect2(X, SAY + 50, W, 76), "The computer talks to it" if mine_ else "It talks to nobody now" if n == "" else "It talks to " + n, 48, UiKit.TEXT)
	if n != "" and not mine_: UiKit.label(on, Rect2(X, SAY + 126, W, 54), "on %s, not on yours" % Sentence.full(str(Airport.FREQ[a.controller])), 32, UiKit.DIM)
func _far_low(a: Aircraft) -> void:
	var y := low() + 18.0; _key_at("back", Rect2(X, y, 0, KEY_H), "Back to your planes" if Game.is_player(panel.position_id) else "Close", func(): Game.select(null)); y += 66.0
	var told := PanelCommon.crew(a); if told.is_empty(): return
	_label(y, "The crew told %s" % PanelCommon.desk_name(a.controller)); y += 40.0
	for q in told: UiKit.label(on, Rect2(X, y, 444, KEY_H), QUESTIONS[q.key], S, UiKit.DIM); y += _told(q.val, y)

static func whereabouts(a: Aircraft) -> String: return "%s is on %s, %s" % [a.callsign, Words.SHORT_POS[a.controller], Airport.FREQ[a.controller]] if Words.SHORT_POS.has(a.controller) else "%s talks to nobody right now" % a.callsign
