extends "res://panels/command_page.gd"
## Talk as the right part of the long glass of a desk (panels/work.gd). From top to bottom it is one thought: who it is and what it wants, what it said, your answer with its blanks,
## the sentence as it will be spoken, "Say it", and the last three lines of the radio. "Say it" and the radio never move: the finger finds them blind.
## What can be said, the blanks and the pickers are those of command_page.gd. Orange stands here only for "waits for you"; what is still open in an order is white.

const HEAD := 92.0
const WANT := 56.0
const SAY := 76.0                        ## the key, with the air round it
const RADIO := 190.0
const CELL := 66.0
const KEY := 62.0
const M := 18.0

## An order on the metal or the glass takes the place of the one that was opened by itself and that nobody has touched.
func say(t: String) -> void:
	var w := panel.get_parent(); if w is WorkScreen and w.only_opened() and brain.cmd_of(t).is_empty(): brain.clear()
	super.say(t)

var waits := Control.new()               ## how long the chosen plane waits: every second only this is drawn again
var _since := -1.0
var used := [0.0, 0.0]                   ## where the form ends and where the sentence begins, for tests/work_test.gd

func _init() -> void:
	super._init(); counts = false; waits.name = "Waits"; waits.mouse_filter = Control.MOUSE_FILTER_IGNORE; waits.draw.connect(_draw_waits); add_child(waits)
func also() -> String: var a: Aircraft = panel.ac(); return "" if a == null else _state(a)

func page() -> String:
	var p := super.page(); return p if p != "form" else "pick" if not brain.current_slot().is_empty() else "form"

func paint() -> void:
	meter.queue_redraw(); var a: Aircraft = panel.ac(); wave = Rect2(); _since = -1.0; waits.queue_redraw()
	if a == null: _nobody_chosen()
	elif page() == "other": _far(a)
	else: _answer(a)

func _due_of(a: Aircraft) -> Dictionary:
	for x in list: if x.ac == a: return x
	return {}

# ------------------------------------------------------------------ who it is
## The plane: callsign, type, how it is spoken, and at the right how long it waits. Below it what it wants, the one line that has to be seen first.
func _who(a: Aircraft, y: float) -> float:
	var x := _due_of(a); var calls: bool = x.get("calling", false); var bad := PanelCommon.sos(a); draw_rect(Rect2(0, y, size.x, HEAD), UiKit.UP); draw_rect(Rect2(0, y, 6, HEAD + WANT), UiKit.ac_color(a))
	_since = x.since if calls else -1.0; waits.queue_redraw(); var rw := 118.0 if calls else 0.0
	UiKit.label(self, Rect2(M, y + 10, size.x - 36 - rw, 46), a.callsign, 42, UiKit.ON, UiKit.LEFT, true)
	var kind := StripLogic.type_name(a.type); var said := _spoken_name(a); UiKit.label(self, Rect2(M, y + 56, size.x - 36 - rw, 28), kind + (", you say \u201c%s\u201d" % said if said != "" else ""), UiKit.S_KEY, UiKit.DIM)
	y += HEAD; var w := wants(x) if not x.is_empty() else ["Now", _state(a)]; var hot_: bool = calls and not bad
	draw_rect(Rect2(6, y, size.x - 6, WANT), UiKit.BAD_BG if bad else UiKit.WAIT_BG if hot_ else UiKit.BG); UiKit.hline(self, 0, size.x, y + WANT); var cw := UiKit.width(w[0], UiKit.S_KEY)
	UiKit.label(self, Rect2(M, y, minf(cw + 2, size.x * 0.6), WANT), w[0], UiKit.S_KEY, UiKit.DIM if not hot_ and not bad else UiKit.TEXT); UiKit.label(self, Rect2(M + minf(cw, size.x * 0.6) + 14, y, size.x - 36 - minf(cw, size.x * 0.6) - 14, WANT), w[1], 29, UiKit.BAD if bad else UiKit.WAIT if hot_ else UiKit.TEXT, UiKit.LEFT, true)
	return y + WANT

func _draw_waits() -> void:
	if _since < 0.0: return
	UiKit.label(waits, Rect2(size.x - M - 118, 12, 118, 24), "Waits", UiKit.S_HEAD, UiKit.WAIT, UiKit.RIGHT); UiKit.label(waits, Rect2(size.x - M - 118, 38, 118, 44), UiKit.mmss(Sim.time - _since), UiKit.S_BIG, UiKit.WAIT, UiKit.RIGHT, true)

## The last thing this plane said here: two lines, with the time.
func _said(a: Aircraft, y: float, room: float) -> float:
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1):
		var m: Dictionary = Radio.log[i]
		if int(m.get("ac_id", -1)) != a.id or m.get("from", "") != "PILOT" or m.pos != panel.position_id: continue
		var l := UiKit.wrap("\u201c" + str(m.text) + "\u201d", size.x - 36, UiKit.S_KEY); var h := minf(l.size(), 2) * 30.0 + 16.0
		if h > room: return y
		if l.size() > 2: l = l.slice(0, 2); l[1] = _short(l[1] + " ...", size.x - 36, UiKit.S_KEY)
		for k in l.size(): UiKit.label(self, Rect2(M, y + 8 + k * 30, size.x - 36, 30), l[k], UiKit.S_KEY, UiKit.TEXT)
		return y + h
	return y

# ------------------------------------------------------------------ the answer
func _answer(a: Aircraft) -> void:
	var pg := page(); var floor_ := size.y - RADIO - SAY; var y := _who(a, 0.0); var c: Dictionary = brain.cmd_of(brain.editing) if pg != "list" else {}
	var l: Array = brain.slots(c) if not c.is_empty() else []; var rows := l.filter(func(s): return c.has(s.key) or not s.optional or s.key == brain.blank); var open: Dictionary = brain.current_slot() if pg == "pick" else {}
	var ph: float = picker.height(open) + 52.0 if not open.is_empty() else 0.0; var say := _sentence_size(a); var sh: float = say.h + 26.0 if say.h > 0.0 else 0.0; var told := PanelCommon.crew(a)
	var need: float = UiKit.BAY_H + ceilf(rows.size() * 0.5) * CELL + (KEY + 14.0 if not c.is_empty() else 0.0) + ph + sh
	if pg == "list": need = 260.0 + _crew_h(told) + sh
	else: if sh > 0.0 and ph > 0.0 and y + need > floor_ + 2.0: sh = 0.0; need = floor_ - y      # a dial needs the room: the sentence comes back as soon as the word is chosen
	y = _said(a, y, floor_ - y - need); used = [0.0, floor_ - sh]
	if pg == "list": y = _choose(a, y, floor_ - sh, told)
	else: _form(c, rows, open, y, floor_ - sh, ph)
	if sh > 0.0:
		var sy := floor_ - sh; UiKit.hline(self, 0, size.x, sy); UiKit.label(self, Rect2(M, sy + 6, 300, 24), "You will say", UiKit.S_SMALL, UiKit.DIM); _sentence(say, sy + 32.0)
	_say_key(a, floor_); _radio(size.y - RADIO)

## What can be said, as keys: two beside each other, what fits best first and white round the edge.
func _choose(a: Aircraft, y: float, bottom: float, told: Array) -> float:
	if not told.is_empty(): UiKit.headline(self, y, size.x, "The crew"); y += UiKit.BAY_H; _crew(told, y, true); y += _crew_h(told)
	UiKit.headline(self, y, size.x, "Add to it" if not brain.stack.is_empty() else "What do you say?", "", "" if not brain.stack.is_empty() else "touch one"); y += UiKit.BAY_H + 12.0
	var l := _orders(a); var w := (size.x - 36 - 10) * 0.5; var rows := ceili(l.size() * 0.5); var h := clampf((bottom - y) / maxi(rows, 1), 48.0, KEY + 8.0)
	for i in l.size():
		var o: Dictionary = l[i]; if y + (i / 2 + 1) * h > bottom + 6.0: break
		_order_key(o, Rect2(M + (i % 2) * (w + 10), y + (i / 2) * h, w, h - 8.0))
	return y + rows * h

func _order_key(o: Dictionary, r: Rect2) -> void:
	var off: bool = o.get("off", false); var on: bool = o.get("on", false) or o.get("lamp", false); UiKit.box(self, r, UiKit.UP if off else UiKit.UP3 if hot == o.id or on else UiKit.UP2, 3, UiKit.LINE if off else UiKit.ON if on else UiKit.LINE2, 2)
	var col: Color = UiKit.FAINT if off else o.get("col", UiKit.ON if on else UiKit.TEXT); var note := str(o.get("note", "")); var two := note != "" and r.size.y > 50.0
	UiKit.label(self, Rect2(r.position.x + 12, r.position.y + (5 if two else 0), r.size.x - 20, 28 if two else r.size.y), one_end(o.name), UiKit.S_HEARD, col, UiKit.LEFT, on)
	if two: UiKit.label(self, Rect2(r.position.x + 12, r.position.y + 31, r.size.x - 20, 20), note, UiKit.S_SMALL, UiKit.FAINT if off else UiKit.BAD if o.has("note_col") else UiKit.DIM)
	if not off: target(o.id, r, o.do)

## The order that is being filled in: its name, the way to another one, its blanks two beside each other, and the open one below them.
func _form(c: Dictionary, rows: Array, open: Dictionary, y: float, bottom: float, ph: float) -> void:
	UiKit.headline(self, y, size.x, "Your answer", "", "" if brain.open_count() > 0 else "complete", UiKit.GO); y += UiKit.BAY_H + 8.0
	var d: Dictionary = brain.desc(c.t); var x := M; var fs := UiKit.S_HEARD
	for q in brain.stack:
		var on: bool = q.t == brain.editing; var t: String = one_end(name_of(d)) if on and not d.is_empty() else brain.chip_text(q); var w := UiKit.width(t, fs, on) + 32.0; var r := Rect2(x, y, w, 48)
		if on: UiKit.box(self, r, UiKit.UP3, 3, UiKit.ON, 2); UiKit.label(self, r, t, fs, UiKit.ON, UiKit.CENTER, true)
		else: chip("cmd_" + q.t, r, t, brain.open_editor.bind(q.t))
		x += w + 8.0
	var e := size.x - M
	for q in [["clear", "Something else", brain.clear], ["more", "Add more", brain.close_editor]]:
		var w := UiKit.width(q[1], UiKit.S_KEY) + 28.0; if e - w < x: break
		chip(q[0], Rect2(e - w, y, w, 48), q[1], q[2], false, false, UiKit.S_KEY); e -= w + 8.0
	y += 48.0 + 12.0; UiKit.hline(self, 0, size.x, y); var cw := size.x * 0.5; var k := 1.0; var n := ceili(rows.size() * 0.5)
	if y + n * CELL + ph > bottom: k = maxf(0.76, (bottom - y - ph) / (n * CELL))
	for i in rows.size():
		var s: Dictionary = rows[i]; var here: bool = s.key == brain.blank; var has: bool = c.has(s.key); var last := i == rows.size() - 1 and i % 2 == 0
		var r := Rect2((i % 2) * cw, y + (i / 2) * CELL * k, size.x if last else cw, CELL * k); var id := "row_" + str(s.key)
		if here or hot == id: draw_rect(r, UiKit.UP3 if here else UiKit.UP)
		elif not has: draw_rect(r, UiKit.UP2)
		UiKit.label(self, Rect2(r.position.x + M, r.position.y + 6 * k, r.size.x - 30, 24 * k), cap_of(s), int(UiKit.S_SMALL * maxf(k, 0.9)), UiKit.DIM if not here else UiKit.TEXT)
		UiKit.label(self, Rect2(r.position.x + M, r.position.y + 29 * k, r.size.x - 30, 32 * k), _value(s, c, here) if has or here else "?", int(26 * k), UiKit.ON if has or here else UiKit.TEXT, UiKit.LEFT, true)
		if not has and not here: UiKit.label(self, Rect2(r.position.x + M + 26, r.position.y + 29 * k, r.size.x - 60, 32 * k), "touch to fill in", UiKit.S_SMALL, UiKit.DIM)
		UiKit.hline(self, r.position.x, r.end.x, r.end.y); if i % 2 == 0 and not last: UiKit.vline(self, r.end.x, r.position.y, r.end.y)
		if here: draw_rect(r.grow(-2), UiKit.ON, false, 2.5)
		target(id, r, brain.open_blank.bind(c.t, s.key))
	y += n * CELL * k
	used[0] = y; if open.is_empty(): return
	draw_rect(Rect2(0, y, size.x, ph), UiKit.UP); draw_rect(Rect2(0, y, 5, ph), UiKit.ON); UiKit.hline(self, 0, size.x, y + ph)      # it hangs on the blank it belongs to
	var why: String = InstructionBook.why(c, open.key) if brain.help() == "trainee" else ""; UiKit.label(self, Rect2(M, y + 6, size.x - 36, 32), why if why != "" else TOUCH if WorkScreen.on_map(open) else str(LOOK.get(open.where, SEE.get(open.where, open.where))), UiKit.S_SMALL, UiKit.TEXT)
	picker.draw(open, Rect2(M, y + 42, size.x - 36, ph - 52.0)); used[0] = y + ph

## "Cross runway 27L": the end that is in use is enough.
static func one_end(t: String) -> String:
	for p: String in Airport.PAIRS: t = t.replace(p, StripLogic.active_end(p))
	return t
const TOUCH := "Touch it on the map, or choose here"
## Captions that say more here than in a row of the old form
const NAMED := {"Then": "After that", "On final": "Who is coming in", "Wake behind": "Careful behind", "Exit": "Leaves at"}
const OPEN := {"After that": "what it does next"}      # in "First fill in: ..."
static func cap_of(s: Dictionary) -> String: var t := str(ROWS.get(s.label, s.label)); return NAMED.get(t, t)
const LOOK := {"Your decision": "Choose one", "Wind display": "See: wind on top of this screen", "Weather screen": "See: top of this screen", "ATIS panel": "See: information on top of this screen", "Radar": "See: the planes coming in, on the map", "Surface radar": "See: the map", "Flight strip": "See: the list at the left", "Runway panel": "See: runways on top of this screen"}

## Words of the sentence: what is open is white and underlined, not orange.
func _item(it: Dictionary, y: float) -> void:
	if it.st != "open": super._item(it, y); return
	var fs := UiKit.S_SAY; var at := Vector2(it.x, y + fs); var r := Rect2(at.x - 3, y + 1, it.w + 6, 33); var id := "word_%s_%s" % [it.t, it.k]; var here: bool = brain.editing == it.t and brain.blank == it.k
	draw_rect(r, UiKit.UP3); draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), UiKit.ON if here else UiKit.DIM); UiKit.text(self, at, it.text, fs, UiKit.ON)
	if it.get("post", "") != "": UiKit.text(self, at + Vector2(it.w, 0), it.post, fs, UiKit.TEXT)
	target(id, r, brain.open_blank.bind(it.t, it.k))

## "cross runway ___" and not "cross runway runway ___": the word before the blank has said it already.
func _flow(items: Array, fs: int, w: float) -> Array:
	for i in range(1, items.size()):
		var it: Dictionary = items[i]; if it.s != "" or it.k == "": continue
		var s: Dictionary = brain.slot(brain.cmd_of(it.t), it.k); if str(items[i - 1].s).to_lower().ends_with(str(ROWS.get(s.get("label", ""), s.get("label", "?"))).to_lower()): it.s = "____"
	return super._flow(items, fs, w)

# ------------------------------------------------------------------ the key
## "Say it": white when everything is filled in. Before that it says what is missing and leads there.
func _say_key(a: Aircraft, y: float) -> void:
	UiKit.hline(self, 0, size.x, y); var r := Rect2(M, y + 9, size.x - 36, SAY - 18); var g := guide()
	if brain.stack.is_empty():
		if brain.can_correct() or brain.wants_repeat():
			var w := 190.0; UiKit.label(self, Rect2(M, y, size.x - 48 - w, SAY), "The pilot did not hear it" if brain.wants_repeat() else "Did the pilot repeat it right?", UiKit.S_KEY, UiKit.TEXT)
			chip("fix", Rect2(size.x - M - w, y + 11, w, SAY - 22), "Say it again" if brain.wants_repeat() else "No, correct it", brain.correct); return
		UiKit.label(self, r, g[1] if g[1] != "Choose an order" else "Touch what you want to say", UiKit.S_HEARD, UiKit.BAD if g[2] == UiKit.BAD else UiKit.TEXT if brain.hint != "" else UiKit.DIM); return
	var open: Array = []; for c in brain.stack: for s in brain.open_blanks(c): open.append([c.t, s.key, OPEN.get(cap_of(s), cap_of(s).to_lower())])
	if brain.hint != "": UiKit.box(self, r, UiKit.UP2, 3, UiKit.LINE2, 2); UiKit.label(self, r, brain.hint, UiKit.S_HEARD, UiKit.TEXT, UiKit.CENTER); target("say_it", r, panel.transmit); return
	if not open.is_empty():
		UiKit.box(self, r, UiKit.UP if hot != "say_it" else UiKit.UP2, 3, UiKit.LINE2, 2); UiKit.label(self, Rect2(r.position.x + 22, r.position.y, 110, r.size.y), "Say it", 31, UiKit.FAINT, UiKit.LEFT, true)
		UiKit.label(self, Rect2(r.position.x + 146, r.position.y, r.size.x - 164, r.size.y), "First fill in: " + ", ".join(open.map(func(o): return o[2])), UiKit.S_KEY, UiKit.TEXT, UiKit.RIGHT)
		target("say_it", r, brain.open_blank.bind(open[0][0], open[0][1])); return
	var warn: String = g[1] if g[2] in [UiKit.WAIT, UiKit.BAD] else ""; UiKit.box(self, r, UiKit.ON if hot != "say_it" else UiKit.TEXT, 3)
	if warn == "": UiKit.label(self, r, "Say it", 31, UiKit.ON_INK, UiKit.CENTER, true)
	else: UiKit.label(self, Rect2(r.position.x + 22, r.position.y, 110, r.size.y), "Say it", 31, UiKit.ON_INK, UiKit.LEFT, true); UiKit.label(self, Rect2(r.position.x + 146, r.position.y, r.size.x - 164, r.size.y), warn, UiKit.S_KEY, UiKit.ON_INK, UiKit.RIGHT)
	target("say_it", r, panel.transmit)

# ------------------------------------------------------------------ the radio
## The last three lines of this frequency, the newest at the foot and brightest.
func _radio(y: float, most := 3) -> void:
	var s := state(); var talk: bool = s[0] in ["Receiving", "Sending"]; UiKit.headline(self, y, size.x, "On the radio", str(Airport.FREQ.get(panel.position_id, "")), s[0] if not talk else "", s[1])
	meter.visible = talk; if talk: wave = Rect2(size.x - M - 270, y + 6, 270, UiKit.BAY_H - 12)
	var fs := UiKit.S_FACT; var lh := 27.0; var w := size.x - 36.0; var room := size.y - y - UiKit.BAY_H - 12.0; var out := []; y += UiKit.BAY_H + 6.0
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1):
		var m: Dictionary = Radio.log[i]
		if m.pos != panel.position_id: continue
		var l := UiKit.wrap(str(m.text), w - 18.0, fs); var left := int(room / lh)
		if left <= 0 or out.size() >= most: break
		if l.size() > left:
			if not out.is_empty(): break
			l = l.slice(0, left); l[-1] = _short(l[-1] + " ...", w - 18.0, fs)
		out.push_front([m, l]); room -= l.size() * lh + 5.0
	if out.is_empty(): UiKit.label(self, Rect2(M, y, w, 32), "Nothing said yet", fs, UiKit.FAINT); return
	for i in out.size():
		var m: Dictionary = out[i][0]; var new := i == out.size() - 1; var who: Aircraft = Sim.by_id(int(m.get("ac_id", -1))) if m.from == "PILOT" else null
		draw_rect(Rect2(M, y + 4, 4, out[i][1].size() * lh - 4), UiKit.LINE2 if m.from != "PILOT" else UiKit.ac_color(who) if who != null else UiKit.DIM)
		for t in out[i][1]: UiKit.text(self, Vector2(M + 16, y + 21), t, fs, UiKit.TEXT if new else UiKit.DIM); y += lh
		y += 5.0

# ------------------------------------------------------------------ nobody chosen, or a plane of another desk
func _nobody_chosen() -> void:
	var here := Game.is_player(panel.position_id); var calling := list.filter(func(x): return x.calling); var y := 0.0; var bad := _afar()
	if not calling.is_empty() and here:
		var x: Dictionary = calling[0]; var a: Aircraft = x.ac; y = _who(a, 0.0); var r := Rect2(M, y + 14, size.x - 36, 62); UiKit.box(self, r, UiKit.ON if hot != "answer" else UiKit.TEXT, 3); UiKit.label(self, r, "Answer " + a.callsign, 29, UiKit.ON_INK, UiKit.CENTER, true); target("answer", r, panel.choose.bind(a)); y = r.end.y + 14.0
		UiKit.label(self, Rect2(M, y, size.x - 36, 34), (("1 more waits. " if calling.size() == 2 else "%d more wait. " % (calling.size() - 1)) if calling.size() > 1 else "") + "Touch any plane to talk to it", UiKit.S_KEY, UiKit.DIM); y += 48.0
	else:
		UiKit.label(self, Rect2(M, 14, size.x - 36, 44), "Nobody waits for you" if here else "The computer works this desk", 31, UiKit.TEXT, UiKit.LEFT, true)
		UiKit.label(self, Rect2(M, 58, size.x - 36, 32), "Touch any plane to talk to it" if here else "Take it over on the position board", UiKit.S_KEY, UiKit.DIM); y = 108.0
		if PanelCommon.radio_fault(panel.position_id) != "": UiKit.label(self, Rect2(M, y, size.x - 36, 36), "Your radio is dead. " + _way_out(), UiKit.S_KEY, UiKit.BAD); y += 48.0
	var h := _elsewhere_h(true); _elsewhere(y + h, true); _radio(y + h, 14)

func _far(a: Aircraft) -> void:
	var y := _who(a, 0.0); var name_: String = SHORT_POS.get(a.controller, "")
	UiKit.field(self, y, size.x, "Listens to", "The computer" if a.controller == panel.position_id else (name_ if name_ != "" else "Nobody"), {"capw": 150.0}); y += UiKit.FIELD_H
	if SHORT_POS.has(a.controller): UiKit.field(self, y, size.x, "On", str(Airport.FREQ[a.controller]), {"capw": 150.0}); y += UiKit.FIELD_H
	var told := PanelCommon.crew(a); if not told.is_empty(): _crew(told, y, false); y += _crew_h(told)
	var n := list.filter(func(x): return x.calling).size(); chip("back", Rect2(M, y + 14, size.x - 36, 56), "Back to your planes" + (", %d wait" % n if n > 0 else ""), func(): Game.select(null)); y += 86.0
	var h := _elsewhere_h(true); _elsewhere(y + h, true); _radio(y + h, 14)
