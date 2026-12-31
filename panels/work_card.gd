extends PanelCommon
## The card beside the chosen plane on the map glass of a desk (panels/work.gd): what it has said, how long it waits, and at most four keys. The first is the usual answer to what the pilot asked,
## or the order that is being filled in on the radio glass; "More" shows all its parts there. A crew in trouble has its facts here: a full square = known, an empty one = nobody has asked.
## Where the card stands decides work.gd; it says how large it wants to be, beside or below each other (sizes()).

const Answers := preload("res://panels/work_answers.gd")
const Page := preload("res://panels/talk_page.gd")
const Way := preload("res://panels/work_route.gd")
const Style := UiKit.Style
const PAD := 14.0
const KEY := 48.0
var house: Control
var tall := false                        ## the keys below each other: narrow, for a place near an edge
var keys: Array = []                     ## [{id, text, main, do, tell}], and once it is drawn also r
var _ac: Aircraft = null
var _quote := {}                         ## the message that stands on the card
var _words := ""
var _time := ""
var _facts: Array = []
var _hot := ""
var _sig := 0
var parts: Array = []                    ## more to touch than the keys, for the desks that have it (work_card_air.gd): [{id, r, do}]

func build() -> void: rate = 0.25; mouse_exited.connect(func(): _over("")); Bus.radio_message.connect(func(_m): soon())

## The message on the card, {} = none: it does not stand a second time at the foot.
func quoted() -> Dictionary: return _quote if visible else {}

func tick(_d: float) -> void: fill(); again()
func look() -> Variant: return [_ac, _words, _time, _facts, keys.map(func(k): return [k.id, k.text, k.main]), _hot, tall, size, _more()]
## What stands between the words and the keys, and how much room it needs
func _more() -> Variant: return null
func _more_h(_wide: bool) -> float: return 0.0
func _more_w() -> float: return 0.0
func _paint_more(_y: float) -> void: pass

## Writes the card anew. True when it has other words than before, and so perhaps another size.
func fill() -> bool:
	var b := UiKit.composer(); _ac = b.ac if b != null and b.pos == position_id else null; _quote = {}; _words = ""; _time = ""; _facts = []
	if _ac == null: keys = []; _of = 0; return _new()
	var due := {}; for x: Dictionary in b.due(position_id): if x.ac == _ac: due = x
	if due.get("calling", false): _time = UiKit.mmss(Sim.time - due.since)
	var bad := PanelCommon.sos(_ac); if bad: _facts = _known(_ac)
	_quote = _last(_ac) if due.get("calling", false) and not bad else {}; if not _quote.is_empty() and float(_quote.time) < _ac.request_time - 1.0: _quote = {}      # what it said long ago is not what it wants now
	_words = PanelCommon.trouble(_ac) if bad else "\u201c%s\u201d" % short(str(_quote.text), _ac) if not _quote.is_empty() else _state(_ac)
	var now := hash([_ac.id, _ac.phase, _ac.request, b.stack, b._sig, b.help(), int(Sim.time * 0.5)]); if now != _of or b.stack.is_empty() != _bare: _of = now; _bare = b.stack.is_empty(); _keys_of(b)
	_other_keys(b); return _new()
func _other_keys(_b: Node) -> void: pass
var _of := 0
var _bare := true

## The keys: worked out again only when something about the plane or the order has changed.
func _keys_of(b: Node) -> void:
	var was := keys; keys = []; var l: Array = Answers.keys(b); var set_: Dictionary = b.cmd_of(l[0][0]) if not l[0].is_empty() else {}
	for i: int in l[0].size():
		var t: String = l[0][i]
		if i == 0 and not set_.is_empty(): # what is being filled in: the same call as on the radio glass
			var open := []; for c in b.stack: open.append_array(b.open_blanks(c))
			keys.append({"id": "say_" + t, "text": Answers.words(set_, _ac) + (" \u2026" if not open.is_empty() else ""), "main": open.is_empty(), "do": _say_it.bind(b, t), "tell": ""}); continue
		var q := Answers.trial(b, t); if not q.is_empty(): keys.append({"id": "say_" + t, "text": Answers.words(q.c, _ac), "main": i == 0 and l[1], "do": _say_now.bind(b, t), "tell": q.text})
	if Way.others(b).size() > 1: keys = keys.slice(0, 2); keys.insert(1, {"id": "another", "text": "Another way", "main": false, "do": Way.another.bind(b), "tell": ""})
	while keys.size() > 1 and keys.reduce(func(s, k): return s + _kw(k) + 9.0, 0.0) > 790.0: keys.pop_back()      # "More" always has room
	keys.append({"id": "more", "text": "More", "main": false, "do": func(): b.touches += 1; b.close_editor(); house.to_radio(), "tell": ""})
	for k in keys: for o in was: if o.id == k.id and o.has("r"): k.r = o.r      # they lie where they were until the card is drawn again
func _new() -> bool: var h := hash([_ac, _words, _time.length(), _facts, _more(), keys.map(func(k): return k.text)]); var out := h != _sig; _sig = h; return out

func _say_now(b: Node, t: String) -> void:
	Answers.say(b, t); if b.open_count() > 0: house.to_radio()
func _say_it(b: Node, t: String) -> void:
	b.touches += 1; if b.open_count() == 0: b.transmit(); return
	house.to_radio()
	for q in b.stack: if not b.open_blanks(q).is_empty(): b.open_editor(q.t); return
	b.open_editor(t)

## What is known about a crew in trouble: [caption, value, does anybody know it?]
static func _known(a: Aircraft) -> Array:
	var out := []; for q: Dictionary in PanelCommon.crew(a):
		if q.key == "nature" and q.val != "": continue      # it stands on top already
		var two := PanelCommon.crew_facts(a) if q.key == "souls" else []
		if two.size() == 2: out.append([q.cap, two[0] + " people", true]); out.append(["Fuel", two[1], true])
		else: out.append([q.cap, q.val if q.val != "" else "not asked yet", q.val != ""])
	return out

## The last thing this plane said here
func _last(a: Aircraft) -> Dictionary:
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1): var m: Dictionary = Radio.log[i]; if int(m.get("ac_id", -1)) == a.id and m.get("from", "") == "PILOT" and m.pos == position_id: return m
	return {}
## Without the names both begin with: "Ready to cross, please."
static func short(t: String, a: Aircraft) -> String:
	var said := Phraseology.callsign_text(a)
	for i in 2: for n: String in ["Halden Tower", "Halden Ground", "Halden Approach", "Halden Departure", "Halden Delivery", "Tower", "Ground", "Approach", "Delivery", said, a.callsign, "hello", "good evening", "good morning", "good afternoon"]:
		if t.to_lower().begins_with(n.to_lower() + ","): t = t.substr(n.length() + 1).strip_edges()
	t = t.trim_suffix(", " + said + ".").trim_suffix(", " + said); return t.left(1).to_upper() + t.substr(1)
func _state(a: Aircraft) -> String:
	var t := Answers.doing(a); if a.phase in [Aircraft.Phase.LINED_UP, Aircraft.Phase.TAKEOFF_ROLL]: t += " on " + a.assigned_runway
	if a.phase == Aircraft.Phase.FINAL: t += ", %s, %d miles" % [StripLogic.landing_runway(a), maxi(roundi(PanelCommon.final_nm(a)), 0)]
	elif not a.on_ground: t += ", " + StripLogic.feet(a.alt())
	return t.left(1).to_upper() + t.substr(1)

# ------------------------------------------------------------------ how large, and how it looks
func _kw(k: Dictionary) -> float: return UiKit.width(k.text, Style.S_CARD_TEXT if k.main else Style.S_CARD_KEY, k.main) + 34.0
func _name_w() -> float: return UiKit.width(_ac.callsign, Style.S_CARD, true)
func _time_w() -> float: return UiKit.width("00:00", Style.S_CARD_TIME, true) + 18.0 if _time != "" else 0.0

## Two shapes, the wide one first: everything in two rows, or one thing below the other.
func sizes() -> Array:
	if _ac == null: return [Vector2(400, 116), Vector2(418, 216)]
	var kw := 0.0; for k in keys: kw += _kw(k) + 9.0
	var words := UiKit.wrap(_words, 560.0, Style.S_CARD_TEXT); var ww := 0.0; for l in words: ww = maxf(ww, UiKit.width(l, Style.S_CARD_TEXT))
	var w := maxf(maxf(kw + PAD * 2.0 - 9.0, _more_w()), _name_w() + 24.0 + ww + _time_w() + PAD * 2.0 + 10.0); var h := 58.0 + (words.size() - 1) * 28.0 + _facts.size() * 34.0 + _more_h(true) + KEY + PAD
	return [Vector2(clampf(w, 420.0, 900.0), h), Vector2(418.0, 56.0 + UiKit.wrap(_words, 386.0, Style.S_CARD_TEXT).size() * 28.0 + 8.0 + _facts.size() * 34.0 + _more_h(false) + _tall_rows() * (KEY + 9.0) + PAD - 9.0)]
func _tall_rows() -> int:
	var n := 1; var x := 0.0
	for i in range(1, keys.size()):
		var w := _kw(keys[i]); if x == 0.0 or x + w > 391.0: n += 1; x = 0.0
		x += w + 9.0
	return n

func paint() -> void:
	if _ac == null: return
	var r := Rect2(Vector2.ZERO, size); Style.card(self, r.grow(-1.5)); var x := PAD + 4.0; var bad := PanelCommon.sos(_ac); var nw := _name_w()
	UiKit.label(self, Rect2(x, 10, nw + 4, 40), _ac.callsign, Style.S_CARD, UiKit.BAD if bad else UiKit.ON, UiKit.LEFT, true)
	if _time != "": UiKit.label(self, Rect2(size.x - 130, 10, 114, 40), _time, Style.S_CARD_TIME, UiKit.BAD if bad else UiKit.WAIT, UiKit.RIGHT, true)
	var lines := UiKit.wrap(_words, 386.0 if tall else 560.0, Style.S_CARD_TEXT); var y := 10.0
	if tall: y = 52.0
	for l in lines: UiKit.label(self, Rect2(x, y, size.x - 32, 28) if tall else Rect2(x + nw + 24.0, y, size.x - 40 - nw, 40), l, Style.S_CARD_TEXT, UiKit.TEXT); y += 28.0
	y = y + 8.0 if tall else y + 20.0
	for q: Array in _facts:
		UiKit.label(self, Rect2(x, y, 120, 34), q[0], Style.S_CARD_TEXT, UiKit.DIM); UiKit.label(self, Rect2(x + 128, y, size.x - 190, 34), q[1], Style.S_CARD_TEXT, UiKit.ON if q[2] else UiKit.DIM)
		if q[2]: draw_rect(Rect2(size.x - 34, y + 10, 14, 14), UiKit.GO)
		else: draw_rect(Rect2(size.x - 33, y + 11, 12, 12), UiKit.ARR, false, 2.0)
		y += 34.0
	_paint_more(y); _place_keys(y + _more_h(not tall))
	for k: Dictionary in keys: Style.button(self, k.r, k.text, k.main, _hot == k.id, Style.S_CARD_TEXT if k.main else Style.S_CARD_KEY)

## The keys fill their rows from edge to edge: the wide card has one row, the tall one the first key above the others.
func _place_keys(y: float) -> void:
	var lines := [[]]; var x := 0.0; var most := size.x - PAD * 2.0
	for i in keys.size():
		var w := _kw(keys[i]); if i > 0 and (tall and i == 1 or x + w > most + 1.0): lines.append([]); x = 0.0
		lines[-1].append(keys[i]); x += w + 9.0
	for l: Array in lines:
		var sum := 0.0; for k in l: sum += _kw(k)
		var more: float = (most - sum - 9.0 * (l.size() - 1)) / l.size(); x = PAD
		for k in l: var w := _kw(k) + more; k.r = Rect2(x, y, w, KEY); x += w + 9.0
		y += KEY + 9.0

func _over(id: String) -> void:
	if _hot == id: return
	_hot = id; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW; var t := ""; for k in keys: if k.id == id: t = k.tell
	if house != null: house.foot.tell(t)
	again()
func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse: return
	var hit := {}; for k: Dictionary in keys + parts: if k.has("r") and k.r.grow(3 if k.has("text") else 0).has_point(e.position): hit = k
	_over(str(hit.get("id", "")))
	if not hit.is_empty() and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: UiKit.click("click"); hit.do.call()
	accept_event()
func key(id: String) -> Dictionary:
	for k in keys: if k.id == id: return k
	return {}
