extends PanelCommon
## The foot of the map glass of a desk (panels/work.gd): what you will say, and the last call on this frequency.

const Style := UiKit.Style
const SPLIT := 1290.0
var house: Control
var _tell := ""                          ## a key under the pointer: what it would say

func build() -> void: rate = 0.2; Bus.radio_message.connect(func(_m): soon()); Bus.transmission_started.connect(func(_m): soon())
func tell(t: String) -> void: if _tell != t: _tell = t; again()

## [caption, words, colour]
func _say() -> Array:
	var b := UiKit.composer(); if b == null: return ["", "", UiKit.DIM]
	if b.hint != "": return ["", b.hint, UiKit.WAIT]
	if _tell != "": return ["You say", _tell, UiKit.ON]
	if b.ac == null: return ["", "Touch a plane to talk to it" if Game.is_player(position_id) else "The computer works this desk", UiKit.DIM]
	if b.pos != position_id: return ["", "The computer talks to " + b.ac.callsign if b.ac.controller == position_id and not Game.is_player(position_id) else b.ac.callsign + " talks to " + PanelCommon.desk_name(b.ac.controller), UiKit.DIM]
	if not b.stack.is_empty(): var n: int = b.open_count(); return ["You say", b.preview(), UiKit.ON] if n == 0 else ["", "%d word%s still open, choose on the radio screen" % [n, "" if n == 1 else "s"], UiKit.WAIT]
	var r: Dictionary = b.reply(); if r.get("wait", false) and str(r.get("atc", "")) != "": return ["You said", str(r.atc), UiKit.TEXT]
	return ["", "Choose what to say to " + b.ac.callsign, UiKit.DIM]

## The last call that does not stand on the card already: [words, colour]
func _heard() -> Array:
	var skip: Dictionary = house.answer.quoted() if house != null else {}
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 60), -1):
		var m: Dictionary = Radio.log[i]; if m.pos != position_id or is_same(m, skip) or m.get("from", "") != "PILOT": continue
		var a := Sim.by_id(int(m.get("ac_id", -1))); return [str(m.text), UiKit.DIM if a == null else UiKit.BAD if PanelCommon.sos(a) else UiKit.WAIT if a.request != &"" and a.controller == position_id else UiKit.ac_color(a)]
	return []

func look() -> Variant: return [_say(), _heard(), size]
func paint() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.UP); var s := _say(); var x := 28.0; var h := size.y
	if s[0] != "": UiKit.label(self, Rect2(x, 0, 130, h), s[0], Style.S_LIST, UiKit.DIM); x += UiKit.width(s[0], Style.S_LIST) + 24.0
	var w := SPLIT - 24.0 - x; var fs := Style.S_SPEAK
	for q: int in [Style.S_SPEAK, Style.S_SPEAK_LONG, Style.S_CARD_TEXT]: if UiKit.width(s[1], fs, true) > w: fs = q
	if UiKit.width(s[1], fs, true) <= w: UiKit.label(self, Rect2(x, 0, w, h), s[1], fs, s[2], UiKit.LEFT, s[0] != "")
	else: _two(s[1], Rect2(x, 0, w, h), Style.S_CARD_TEXT, s[2])
	var l := _heard(); if l.is_empty(): return
	UiKit.vline(self, SPLIT, 14, h - 14, UiKit.LINE2); var r := Rect2(SPLIT + 44.0, 0, size.x - SPLIT - 68.0, h); draw_rect(Rect2(SPLIT + 26.0, 20, 4, h - 38.0), l[1])
	if UiKit.width(l[0], Style.S_HEAR) <= r.size.x: UiKit.label(self, r, l[0], Style.S_HEAR, UiKit.TEXT)
	else: _two(l[0], r, Style.S_NOTE, UiKit.TEXT)
func _two(t: String, r: Rect2, fs: int, col: Color) -> void:
	var l := UiKit.wrap(t, r.size.x, fs); if l.size() > 2: l = l.slice(0, 2); l[1] = preload("res://panels/command_page.gd")._short(l[1] + " ...", r.size.x, fs)
	for i in l.size(): UiKit.label(self, Rect2(r.position.x, 6.0 + i * (r.size.y - 12.0) / l.size(), r.size.x, (r.size.y - 12.0) / l.size()), l[i], fs, col)
