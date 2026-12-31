extends "res://panels/command_page.gd"
## The answer to a plane, on the long glass of a desk (panels/work.gd). It can stand anywhere and in any size, also over the map beside the plane; need() says how high it wants to be.
## From top to bottom it is one thought, and `shows` names the pieces this one has: "who" it is and what it wants, what it "said", your "answer" with its blanks, and "say": the sentence as it
## will be spoken with "Say it". Several of these can share one talk (panels/command.gd), for instance the answer beside the plane and the sentence at the foot of the glass.
## What can be said, the blanks and the pickers are those of command_page.gd; what it looks like stands in ui/style.gd. Orange is only for "waits for you"; what is still open in an order is white.

const Style := UiKit.Style
const M := UiKit.SIDE
const HEAD := Style.HEAD_H
const WANT := Style.WANT_H
const SAY := Style.MAIN_H
const CELL := Style.FILL_H
const KEY := Style.PICK_H
const BAR_KEY := 300.0                   ## where only the sentence stands: the key at its right

var shows := ["who", "said", "answer", "say"]
var waits := Control.new()               ## how long the chosen plane waits: every second only this is drawn again
var _since := -1.0
var used := [0.0, 0.0]                   ## where the form ends and where the sentence begins, for tests/work_test.gd

func _init() -> void:
	super._init(); counts = false; meter.visible = false; waits.name = "Waits"; waits.mouse_filter = Control.MOUSE_FILTER_IGNORE; waits.draw.connect(_draw_waits); add_child(waits)
func also() -> String: var a: Aircraft = panel.ac(); return "" if a == null else _state(a)
func has(piece: String) -> bool: return piece in shows

## An order on the metal or the glass takes the place of the one that was opened by itself and that nobody has touched.
func say(t: String) -> void:
	if panel.house != null and panel.house.only_opened() and brain.cmd_of(t).is_empty(): brain.clear()
	super.say(t)

func page() -> String:
	var p := super.page(); return p if p != "form" else "pick" if not brain.current_slot().is_empty() else "form"

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG); super()
func paint() -> void:
	var a: Aircraft = panel.ac(); _since = -1.0; waits.queue_redraw()
	if a != null and page() != "other": _answer(a)
	elif not has("who"): UiKit.label(self, Rect2(M, 0, size.x - 36, size.y), guide()[1], UiKit.S_HEARD, UiKit.DIM)
	elif a == null: _nobody_chosen()
	else: _far(a)
	UiKit.hline(self, 0, size.x, size.y)

func _due_of(a: Aircraft) -> Dictionary:
	for x in list: if x.ac == a: return x
	return {}

# ------------------------------------------------------------------ how much room it wants
## How high this part wants to be at its width: nothing squeezed, nothing empty.
func need() -> float:
	if brain == null: return 108.0
	var a: Aircraft = panel.ac()
	if a == null: return HEAD + WANT + 138.0 if _first() != null else 156.0 if PanelCommon.radio_fault(panel.position_id) != "" else 108.0
	if page() == "other": return HEAD + WANT + UiKit.FIELD_H * (2.0 if SHORT_POS.has(a.controller) else 1.0) + _crew_h(PanelCommon.crew(a)) + 86.0
	var m := _measure(a); return (HEAD + WANT if has("who") else 0.0) + (_said_h(a) if has("said") else 0.0) + (m.full if has("answer") else 0.0) + (m.sh + SAY if has("say") else 0.0)

## What there is to show for this plane, and how high it is. body: the least the answer can do with, full: what it wants, sh: the sentence.
func _measure(a: Aircraft) -> Dictionary:
	var pg := page(); var c: Dictionary = brain.cmd_of(brain.editing) if pg != "list" else {}; var l: Array = brain.slots(c) if not c.is_empty() else []
	var rows := l.filter(func(s): return c.has(s.key) or not s.optional or s.key == brain.blank); var open: Dictionary = brain.current_slot() if pg == "pick" else {}
	var ph: float = picker.height(open) + 52.0 if not open.is_empty() else 0.0; var say := _sentence_size(a) if has("say") else {"h": 0.0}; var sh: float = say.h + 26.0 if say.h > 0.0 else 0.0; var told := PanelCommon.crew(a)
	var body: float = UiKit.BAY_H + ceilf(rows.size() * 0.5) * CELL + (KEY + 14.0 if not c.is_empty() else 0.0) + ph if pg != "list" else 260.0 + _crew_h(told)
	var full := body if pg != "list" else UiKit.BAY_H * (1.0 if told.is_empty() else 2.0) + _crew_h(told) + 12.0 + ceilf(_orders(a).size() / float(_across())) * (KEY + 8.0)
	return {"pg": pg, "c": c, "rows": rows, "open": open, "ph": ph, "say": say, "sh": sh, "told": told, "body": body, "full": full}
func _across() -> int: return 2 if size.x >= 420.0 else 1

# ------------------------------------------------------------------ who it is
## The plane: callsign, type, how it is spoken, and at the right how long it waits. Below it what it wants, the one line that has to be seen first.
func _who(a: Aircraft, y: float) -> float:
	var x := _due_of(a); var calls: bool = x.get("calling", false); var bad := PanelCommon.sos(a); _since = x.since if calls else -1.0; waits.queue_redraw(); var said := _spoken_name(a)
	Style.head(self, Rect2(0, y, size.x, HEAD), a.callsign, StripLogic.type_name(a.type) + (", you say \u201c%s\u201d" % said if said != "" else ""), UiKit.ac_color(a), Style.SINCE_W if calls else 0.0)
	var w := wants(x) if not x.is_empty() else ["Now", _state(a)]; Style.want(self, Rect2(0, y + HEAD, size.x, WANT), w[0], w[1], UiKit.ac_color(a), calls and not bad, bad); return y + HEAD + WANT

func _draw_waits() -> void: if _since >= 0.0: Style.since(waits, Rect2(0, 0, size.x, HEAD), UiKit.mmss(Sim.time - _since))

## The last thing this plane said here: two lines.
func _last_words(a: Aircraft) -> PackedStringArray:
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1):
		var m: Dictionary = Radio.log[i]
		if int(m.get("ac_id", -1)) != a.id or m.get("from", "") != "PILOT" or m.pos != panel.position_id: continue
		var l := UiKit.wrap("\u201c" + str(m.text) + "\u201d", size.x - 36, UiKit.S_KEY); if l.size() > 2: l = l.slice(0, 2); l[1] = _short(l[1] + " ...", size.x - 36, UiKit.S_KEY)
		return l
	return PackedStringArray()
func _said_h(a: Aircraft) -> float: var n := _last_words(a).size(); return n * 30.0 + 16.0 if n > 0 else 0.0
func _said(a: Aircraft, y: float, room: float) -> float:
	var l := _last_words(a); var h := l.size() * 30.0 + 16.0; if l.is_empty() or h > room: return y
	for k in l.size(): UiKit.label(self, Rect2(M, y + 8 + k * 30, size.x - 36, 30), l[k], UiKit.S_KEY, UiKit.TEXT)
	return y + h

# ------------------------------------------------------------------ the answer
func _answer(a: Aircraft) -> void:
	var y := _who(a, 0.0) if has("who") else 0.0; if not has("answer"): _bar(a); return
	var m := _measure(a); var sh: float = m.sh; var floor_ := size.y - (SAY if has("say") else 0.0); var need_: float = m.body + sh
	if m.pg != "list" and sh > 0.0 and m.ph > 0.0 and y + need_ > floor_ + 2.0: sh = 0.0; need_ = floor_ - y      # a dial needs the room: the sentence comes back as soon as the word is chosen
	if has("said"): y = _said(a, y, floor_ - y - need_)
	used = [0.0, floor_ - sh]
	if m.pg == "list": y = _choose(a, y, floor_ - sh, m.told)
	else: _form(m.c, m.rows, m.open, y, floor_ - sh, m.ph)
	if sh > 0.0: UiKit.hline(self, 0, size.x, floor_ - sh); UiKit.label(self, Rect2(M, floor_ - sh + 6, 300, 24), "You will say", UiKit.S_SMALL, UiKit.DIM); _sentence(m.say, floor_ - sh + 32.0)
	if has("say"): UiKit.hline(self, 0, size.x, floor_); _say_key(a, Rect2(M, floor_ + 9, size.x - 36, SAY - 18))

## Only the sentence and its key: beside each other on a low part, else one below the other.
func _bar(a: Aircraft) -> void:
	if size.y > SAY * 1.6: var say := _sentence_size(a); _sentence(say, 32.0); _say_key(a, Rect2(M, size.y - SAY + 9, size.x - 36, SAY - 18)); return
	if brain.stack.is_empty(): _say_key(a, Rect2(M, 9, size.x - 36, size.y - 18)); return
	var s := _sentence_size(a, size.x - BAR_KEY - M * 3.0); s.extra = []; _sentence(s, maxf(0.0, (size.y - s.lines.size() * LINE_H) * 0.5 - 2.0)); _say_key(a, Rect2(size.x - M - BAR_KEY, 9, BAR_KEY, size.y - 18))

## What can be said, as keys: two beside each other, what fits best first and white round the edge.
func _choose(a: Aircraft, y: float, bottom: float, told: Array) -> float:
	if not told.is_empty(): UiKit.headline(self, y, size.x, "The crew"); y += UiKit.BAY_H; _crew(told, y, true); y += _crew_h(told)
	UiKit.headline(self, y, size.x, "Add to it" if not brain.stack.is_empty() else "What do you say?", "", "" if not brain.stack.is_empty() else "touch one"); y += UiKit.BAY_H + 12.0
	var l := _orders(a); var n := _across(); var w := (size.x - 36 - 10 * (n - 1)) / n; var rows := ceili(l.size() / float(n)); var h := clampf((bottom - y) / maxi(rows, 1), 48.0, KEY + 8.0)
	for i in l.size():
		var o: Dictionary = l[i]; if y + (i / n + 1) * h > bottom + 6.0: break
		var r := Rect2(M + (i % n) * (w + 10), y + (i / n) * h, w, h - 8.0); var q := {"off": o.get("off", false), "on": o.get("on", false) or o.get("lamp", false), "hot": hot == o.id, "bad_note": o.has("note_col")}; if o.has("col"): q.col = o.col
		Style.choice(self, r, one_end(o.name), str(o.get("note", "")), q); if not q.off: target(o.id, r, o.do)
	return y + rows * h

## The order that is being filled in: its name, the way to another one, its blanks two beside each other, and the open one below them.
func _form(c: Dictionary, rows: Array, open: Dictionary, y: float, bottom: float, ph: float) -> void:
	UiKit.headline(self, y, size.x, "Your answer", "", "" if brain.open_count() > 0 else "complete", UiKit.GO); y += UiKit.BAY_H + 8.0
	var d: Dictionary = brain.desc(c.t); var x := M; var fs := UiKit.S_HEARD
	for q in brain.stack:
		var on: bool = q.t == brain.editing; var t: String = one_end(name_of(d)) if on and not d.is_empty() else brain.chip_text(q); var w := UiKit.width(t, fs, on) + 32.0; var r := Rect2(x, y, w, 48)
		if on: Style.open_order(self, r, t)
		else: chip("cmd_" + q.t, r, t, brain.open_editor.bind(q.t))
		x += w + 8.0
	var e := size.x - M
	for q in [["clear", "Something else", brain.clear], ["more", "Add more", brain.close_editor]]:
		var w := UiKit.width(q[1], UiKit.S_KEY) + 28.0; if e - w < x: break
		chip(q[0], Rect2(e - w, y, w, 48), q[1], q[2], false, false, UiKit.S_KEY); e -= w + 8.0
	y += 48.0 + 12.0; UiKit.hline(self, 0, size.x, y); var cw := size.x * 0.5; var k := 1.0; var n := ceili(rows.size() * 0.5)
	if y + n * CELL + ph > bottom: k = maxf(0.76, (bottom - y - ph) / (n * CELL))
	for i in rows.size():
		var s: Dictionary = rows[i]; var here: bool = s.key == brain.blank; var last := i == rows.size() - 1 and i % 2 == 0; var r := Rect2((i % 2) * cw, y + (i / 2) * CELL * k, size.x if last else cw, CELL * k); var id := "row_" + str(s.key)
		Style.fill(self, r, cap_of(s), _value(s, c, here), {"has": c.has(s.key), "here": here, "hot": hot == id, "k": k, "hint": "touch to fill in"}); if i % 2 == 0 and not last: UiKit.vline(self, r.end.x, r.position.y, r.end.y)
		if here: Style.fill_frame(self, r)
		target(id, r, brain.open_blank.bind(c.t, s.key))
	y += n * CELL * k
	used[0] = y; if open.is_empty(): return
	Style.fill_ground(self, Rect2(0, y, size.x, ph))      # it hangs on the blank it belongs to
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
const LOOK := {"Your decision": "Choose one", "Wind display": "See: wind on top of this screen", "Weather screen": "See: top of this screen", "ATIS panel": "See: information on top of this screen", "Radar": "See: the planes coming in, on the map", "Surface radar": "See: the map", "Flight strip": "See: the list of planes", "Runway panel": "See: runways on top of this screen"}

## Words of the sentence: what is open is white and underlined, not orange.
func _item(it: Dictionary, y: float) -> void:
	if it.st != "open": super._item(it, y); return
	var at := Vector2(it.x, y + UiKit.S_SAY); var r := Rect2(at.x - 3, y + 1, it.w + 6, 33); Style.open_word(self, r, at, it.text, brain.editing == it.t and brain.blank == it.k)
	if it.get("post", "") != "": UiKit.text(self, at + Vector2(it.w, 0), it.post, UiKit.S_SAY, UiKit.TEXT)
	target("word_%s_%s" % [it.t, it.k], r, brain.open_blank.bind(it.t, it.k))

## "cross runway ___" and not "cross runway runway ___": the word before the blank has said it already.
func _flow(items: Array, fs: int, w: float) -> Array:
	for i in range(1, items.size()):
		var it: Dictionary = items[i]; if it.s != "" or it.k == "": continue
		var s: Dictionary = brain.slot(brain.cmd_of(it.t), it.k); if str(items[i - 1].s).to_lower().ends_with(str(ROWS.get(s.get("label", ""), s.get("label", "?"))).to_lower()): it.s = "____"
	return super._flow(items, fs, w)

# ------------------------------------------------------------------ the key
## "Say it": white when everything is filled in. Before that it says what is missing and leads there.
func _say_key(_a: Aircraft, r: Rect2) -> void:
	var g := guide(); var on := hot == "say_it"
	if brain.stack.is_empty():
		if brain.can_correct() or brain.wants_repeat():
			var w := 190.0; UiKit.label(self, Rect2(r.position.x, r.position.y - 9, r.size.x - 12 - w, r.size.y + 18), "The pilot did not hear it" if brain.wants_repeat() else "Did the pilot repeat it right?", UiKit.S_KEY, UiKit.TEXT)
			chip("fix", Rect2(r.end.x - w, r.position.y + 2, w, r.size.y - 4), "Say it again" if brain.wants_repeat() else "No, correct it", brain.correct); return
		UiKit.label(self, r, g[1] if g[1] != "Choose an order" else "Touch what you want to say", UiKit.S_HEARD, UiKit.BAD if g[2] == UiKit.BAD else UiKit.TEXT if brain.hint != "" else UiKit.DIM); return
	var open: Array = []; for c in brain.stack: for s in brain.open_blanks(c): open.append([c.t, s.key, OPEN.get(cap_of(s), cap_of(s).to_lower())])
	if brain.hint != "": Style.main_key(self, r, brain.hint, Style.MAIN_SAYS); target("say_it", r, panel.transmit); return
	if not open.is_empty(): Style.main_key(self, r, "Say it", Style.MAIN_NOT_YET, "First fill in: " + ", ".join(open.map(func(o): return o[2])), on); target("say_it", r, brain.open_blank.bind(open[0][0], open[0][1])); return
	Style.main_key(self, r, "Say it", Style.MAIN_READY, g[1] if g[2] in [UiKit.WAIT, UiKit.BAD] else "", on); target("say_it", r, panel.transmit)

# ------------------------------------------------------------------ nobody chosen, or a plane of another desk
## Who waits most urgently, if the player works here
func _first() -> Aircraft:
	if Game.is_player(panel.position_id): for x in list: if x.calling: return x.ac
	return null

func _nobody_chosen() -> void:
	var here := Game.is_player(panel.position_id); var a := _first()
	if a != null:
		var n := list.filter(func(x): return x.calling).size(); var y := _who(a, 0.0); var r := Rect2(M, y + 14, size.x - 36, 62); Style.main_key(self, r, "Answer " + a.callsign, Style.MAIN_READY, "", hot == "answer", Style.S_WANT); target("answer", r, panel.choose.bind(a))
		UiKit.label(self, Rect2(M, r.end.y + 14.0, size.x - 36, 34), (("1 more waits. " if n == 2 else "%d more wait. " % (n - 1)) if n > 1 else "") + "Touch any plane to talk to it", UiKit.S_KEY, UiKit.DIM); return
	UiKit.label(self, Rect2(M, 14, size.x - 36, 44), "Nobody waits for you" if here else "The computer works this desk", Style.S_MAIN, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(M, 58, size.x - 36, 32), "Touch any plane to talk to it" if here else "Take it over on the position board", UiKit.S_KEY, UiKit.DIM)
	if PanelCommon.radio_fault(panel.position_id) != "": UiKit.label(self, Rect2(M, 108, size.x - 36, 36), "Your radio is dead. " + _way_out(), UiKit.S_KEY, UiKit.BAD)

func _far(a: Aircraft) -> void:
	var y := _who(a, 0.0); var name_: String = SHORT_POS.get(a.controller, "")
	UiKit.field(self, y, size.x, "Listens to", "The computer" if a.controller == panel.position_id else (name_ if name_ != "" else "Nobody"), {"capw": 150.0}); y += UiKit.FIELD_H
	if SHORT_POS.has(a.controller): UiKit.field(self, y, size.x, "On", str(Airport.FREQ[a.controller]), {"capw": 150.0}); y += UiKit.FIELD_H
	var told := PanelCommon.crew(a); if not told.is_empty(): _crew(told, y, false); y += _crew_h(told)
	var n := list.filter(func(x): return x.calling).size(); chip("back", Rect2(M, y + 14, size.x - 36, 56), "Back to your planes" + (", %d wait" % n if n > 0 else ""), func(): Game.select(null))
