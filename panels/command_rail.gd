extends "res://panels/command_area.gd"
## Who calls this desk, or needs something soon, most urgent first. While nobody is selected it is the main thing on the screen: the most
## urgent caller on one big card, in plain words, and up to three more below. While an aircraft is selected it is one slim row of four.
## When there are more, the last place is a key that turns the page.
## The order never changes under the player's finger.

const COLS := 4
const TONES := {"call": UiKit.WARN, "ask": UiKit.ACCENT, "due": UiKit.LINE2, "emergency": UiKit.ALERT}
const BIG_H := 292.0
const ROW_H := 92.0
var list: Array = []
var big := true                          ## set by command.gd
var _sig := ""
var _page := 0

func update(force := false) -> void:
	if brain == null: return
	var fresh: Array = brain.due(panel.position_id)
	if not force and hot != "" and not list.is_empty(): # keep places while somebody is pointing: only leavers go, newcomers join at the end
		var old := []; var by_id := {}
		for x in fresh: by_id[x.ac] = x
		for x in list: if by_id.has(x.ac): old.append(by_id[x.ac]); by_id.erase(x.ac)
		for x in fresh: if by_id.has(x.ac): old.append(x)
		fresh = old
	var s := "%s|%s|%s" % [Game.selected.id if Game.selected else -1, Game.is_player(panel.position_id), big]
	for x in fresh: s += "|%d%s%d" % [x.ac.id, x.text, int(Sim.time - x.since) if x.calling else -1]
	if s == _sig and not force: return
	_sig = s; list = fresh; queue_redraw()

## What this aircraft needs, the way one would tell a friend.
static func wants(x: Dictionary) -> String:
	var a: Aircraft = x.ac; var rw := a.approach_runway if a.approach_runway != "" else a.assigned_runway; var s := ""; var to: String = str(x.text).get_slice("and to ", 1) if str(x.text).contains("and to ") else ""
	if x.tone == "ask": s = "Asks: " + str(x.text).trim_prefix("Asks: ")
	elif to != "": s = ("Finished here. Send it to " if a.emergency == "" else "Send it to ") + to
	elif a.request == &"":
		if a.phase == Aircraft.Phase.LINED_UP: s = "Stands on runway %s, waits for takeoff" % a.assigned_runway
		elif a.phase == Aircraft.Phase.FINAL: s = "Lands on %s in %s, not cleared yet" % [rw, miles(a)]
		else: s = str(x.text) if a.emergency == "" else "Look after it"
	else:
		match String(a.request):
			"CLEARANCE": s = "Wants its route to " + (a.dest_name if a.dest_name != "" else a.destination)
			"PUSH": s = "Wants to leave stand " + a.stand
			"TAXI": s = "Wants to taxi to runway " + a.assigned_runway if a.assigned_runway != "" else "Wants to taxi"
			"TAKEOFF": s = "Ready to take off on " + a.assigned_runway if a.assigned_runway != "" else "Ready to take off"
			"CROSS": s = "Wants to cross runway " + StripLogic.cross_runway(a)
			"LANDING": s = "Wants to land on %s, %s out" % [rw, miles(a)]
			"TAXI_IN": s = "Has landed, wants to taxi to stand " + a.stand if a.stand != "" else "Has landed, wants a stand"
			"CHECKIN": s = "Says hello. Answer and guide it" if a.is_arrival else "Has just taken off and says hello"
			"STUCK": s = "Cannot move. Find it a way"
			"VECTOR": s = "Wants a heading to fly"
			_: s = UiKit.request_text(a)
	return ("%s! %s" % [trouble(a), s]) if a.emergency != "" else s

static func trouble(a: Aircraft) -> String: return str(StripLogic.EMERG.get(a.emergency, "Emergency"))

func _look(x: Dictionary) -> Array:
	var wait: float = Sim.time - x.since if x.calling else 0.0; var tone: Color = TONES.get(x.tone, UiKit.WARN); var face := Color("12232f")
	if x.calling and x.tone == "call": face = Color("2a2410") if wait < 60.0 else Color("3a2c0e")
	if x.tone == "call" and wait > 120.0: tone = UiKit.ALERT; face = Color("3a1a14")
	if x.tone == "ask": face = Color("0f2f3c")
	if x.tone == "emergency": face = Color("6a1f18") if UiKit.blink(1.2) else Color("431712")
	var id := "call_%d" % x.ac.id
	if hot == id: face = face.lightened(0.07)
	if _pulse.has(id): face = face.lightened(0.18)
	return [face, tone, wait, id]

func paint() -> void:
	if big: _big()
	else: _row()

func _row() -> void:
	var cw := (size.x - (COLS - 1) * 8.0) / COLS; var ch := size.y
	if list.is_empty(): surface(Rect2(Vector2.ZERO, size), Color(SURF, 0.4), Color(UiKit.LINE, 0.5)); txt(Rect2(Vector2.ZERO, size), "Nobody else is calling" if panel.mine() else "Nobody is calling here", 26, UiKit.DIM, UiKit.CENTER); return
	var part := _paged(list, COLS)
	for i in part.size():
		var x: Dictionary = part[i]; var a: Aircraft = x.ac; var r := Rect2(i * (cw + 8.0), 0, cw, ch); var l := _look(x); var sel := a == Game.selected
		UiKit.box(self, r, l[0], 8, UiKit.ACCENT if sel else Color(l[1], 0.9 if x.calling else 0.6), 3 if sel else 1)
		UiKit.box(self, Rect2(r.position + Vector2(9, 13), Vector2(5, ch - 26)), UiKit.ac_color(a), 2)
		var tw := 58.0 if x.calling else 0.0
		txt(Rect2(r.position.x + 22, r.position.y + 8, cw - 32 - tw, 38), a.callsign, 29, UiKit.TEXT, UiKit.LEFT, true)
		if x.calling: txt(Rect2(r.end.x - tw - 10, r.position.y + 9, tw, 36), UiKit.mmss(l[2]), 24, l[1].lightened(0.15), UiKit.RIGHT)
		txt(Rect2(r.position.x + 22, r.position.y + ch - 42, cw - 26, 32), _short(x), 24, _ink(x)); target(l[3], r, panel.choose.bind(a))
	if part.size() < list.size(): _more(Rect2((COLS - 1) * (cw + 8.0), 0, cw, ch), list.size() - part.size())

## The part of a list that fits; when it does not fit as a whole, one place is kept for the key to the next page.
func _paged(l: Array, room: int) -> Array:
	if l.size() <= room: _page = 0; return l
	_page = posmod(_page, ceili(l.size() / float(room - 1))); return l.slice(_page * (room - 1), (_page + 1) * (room - 1))

func _more(r: Rect2, n: int) -> void:
	key("more_calls", r, "%d more" % n, func(): _page += 1; queue_redraw(), {"fs": 28, "bold": false}); UiKit.tri(self, Vector2(r.end.x - 24, r.get_center().y - 2), 8.0, 90.0, SOFT)

## One line of a narrow card.
static func _short(x: Dictionary) -> String:
	var s := str(x.text); var bare := s.trim_prefix("Asks: ")
	return trouble(x.ac) if x.tone == "emergency" else (bare.left(1).to_upper() + bare.substr(1) if x.tone == "ask" and s.length() > 14 else s)

static func _ink(x: Dictionary) -> Color:
	return {"call": Color("ffe3b0"), "ask": Color("c8eefb"), "emergency": Color("ffd9d3")}.get(x.tone, SOFT)

func _big() -> void:
	var here := Game.is_player(panel.position_id)
	if list.is_empty() or not here:
		surface(Rect2(0, 0, size.x, BIG_H), Color(SURF, 0.6), Color(UiKit.LINE, 0.6)); UiKit.tick(self, Vector2(size.x * 0.5, 74), 22.0, UiKit.GOOD if here else UiKit.FAINT, 6.0)
		txt(Rect2(0, 116, size.x, 60), "Nobody needs you right now" if here else "The computer works this desk", 44, UiKit.TEXT, UiKit.CENTER, true)
		txt(Rect2(0, 182, size.x, 40), "The next call appears here" if here else "To take it over, use the position board", 28, SOFT, UiKit.CENTER); _rows(list); return
	var x: Dictionary = list[0]; var a: Aircraft = x.ac; var l := _look(x); var r := Rect2(0, 0, size.x, BIG_H)
	UiKit.box(self, r, l[0], 12, l[1], 3 if x.calling else 2); UiKit.box(self, Rect2(16, 24, 8, BIG_H - 48), UiKit.ac_color(a), 4)
	txt(Rect2(44, 18, 620, 72), Phraseology.callsign_text(a), 60, UiKit.TEXT, UiKit.LEFT, true); txt(Rect2(size.x - 300, 22, 276, 34), a.callsign, 28, SOFT, UiKit.RIGHT)
	if x.calling: txt(Rect2(size.x - 300, 58, 276, 40), "waits " + UiKit.mmss(l[2]), 30, l[1].lightened(0.15), UiKit.RIGHT, true)
	txt(Rect2(44, 100, size.x - 72, 52), wants(x), 38, _ink(x))
	var k := Rect2(44, 170, size.x - 68, 98); var on: bool = hot == l[3]
	UiKit.box(self, Rect2(k.position + Vector2(0, 5), k.size), GO.darkened(0.55), 10); UiKit.box(self, k, GO_HI if on else GO, 10, Color("4db4d3"), 2); txt(k, "Answer" if x.calling else "Talk to it", 44, Color("f4fcff"), UiKit.CENTER, true)
	target(l[3], r, panel.choose.bind(a)); _rows(list.slice(1))

func _rows(l: Array) -> void:
	var part := _paged(l, int((size.y - BIG_H) / (ROW_H + 10.0))); var y := BIG_H + 10.0
	for q: Dictionary in part:
		var b: Aircraft = q.ac; var m := _look(q); var s := Rect2(0, y, size.x, ROW_H)
		UiKit.box(self, s, m[0], 8, Color(m[1], 0.8), 1); UiKit.box(self, Rect2(16, y + 16, 6, ROW_H - 32), UiKit.ac_color(b), 3)
		txt(Rect2(44, y, 200, ROW_H), b.callsign, 36, UiKit.TEXT, UiKit.LEFT, true); txt(Rect2(254, y, size.x - 254 - 110, ROW_H), wants(q), 28, _ink(q))
		if q.calling: txt(Rect2(size.x - 104, y, 84, ROW_H), UiKit.mmss(m[2]), 30, m[1].lightened(0.15), UiKit.RIGHT)
		target(m[3], s, panel.choose.bind(b)); y += ROW_H + 10.0
	if part.size() < l.size(): _more(Rect2(0, BIG_H + 10.0 + (ROW_H + 10.0) * (int((size.y - BIG_H) / (ROW_H + 10.0)) - 1), size.x, ROW_H), l.size() - part.size())

func lively() -> bool: return list.any(func(x): return x.tone == "emergency") and panel.awake()
