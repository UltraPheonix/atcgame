extends "res://panels/command_area.gd"
## Who calls this desk, or needs something soon, most urgent first. Two rows of four. The order never changes under the player's finger.

const COLS := 4
const TONES := {"call": UiKit.WARN, "ask": UiKit.ACCENT, "due": UiKit.LINE2, "emergency": UiKit.ALERT}
var list: Array = []
var _sig := ""

func update(force := false) -> void:
	if brain == null: return
	var fresh: Array = brain.due(panel.position_id)
	if not force and hot != "" and not list.is_empty(): # keep places while somebody is pointing: only leavers go, newcomers join at the end
		var old := []; var by_id := {}
		for x in fresh: by_id[x.ac] = x
		for x in list: if by_id.has(x.ac): old.append(by_id[x.ac]); by_id.erase(x.ac)
		for x in fresh: if by_id.has(x.ac): old.append(x)
		fresh = old
	var s := "%s|%s" % [Game.selected.id if Game.selected else -1, Game.is_player(panel.position_id)]
	for x in fresh: s += "|%d%s%d" % [x.ac.id, x.text, int(Sim.time - x.since) if x.calling else -1]
	if s == _sig and not force: return
	_sig = s; list = fresh; queue_redraw()

func paint() -> void:
	var cw := (size.x - (COLS - 1) * 8.0) / COLS; var ch := (size.y - 8.0) * 0.5; var room := COLS * 2
	if list.is_empty():
		surface(Rect2(Vector2.ZERO, size), Color(SURF, 0.5), Color(UiKit.LINE, 0.6))
		var here := Game.is_player(panel.position_id)
		txt(Rect2(0, size.y * 0.5 - 34, size.x, 34), "Nobody is calling" if here else "The computer works this desk", 26, SOFT, UiKit.CENTER)
		txt(Rect2(0, size.y * 0.5 + 4, size.x, 28), "%d on frequency" % Sim.aircraft.filter(func(a): return a.controller == panel.position_id).size() if here else "Take it over at the position board", 20, UiKit.DIM, UiKit.CENTER)
		return
	var more := list.size() > room; var n := mini(list.size(), room - (1 if more else 0))
	for i in n:
		var x: Dictionary = list[i]; var a: Aircraft = x.ac; var r := Rect2((i % COLS) * (cw + 8.0), (i / COLS) * (ch + 8.0), cw, ch)
		var id := "call_%d" % a.id; var sel := a == Game.selected; var wait: float = Sim.time - x.since if x.calling else 0.0
		var tone: Color = TONES.get(x.tone, UiKit.WARN); var face := Color("10202c")
		if x.calling and x.tone == "call": face = Color("2a2410") if wait < 60.0 else Color("3a2c0e")
		if x.tone == "call" and wait > 120.0: tone = UiKit.ALERT; face = Color("3a1a14")
		if x.tone == "ask": face = Color("0f2f3c")
		if x.tone == "emergency": face = Color("6a1f18") if UiKit.blink(1.2) else Color("431712")
		if hot == id: face = face.lightened(0.07)
		if _pulse.has(id): face = face.lightened(0.18)
		UiKit.box(self, r, face, 8, UiKit.ACCENT if sel else Color(tone, 0.9 if x.calling else 0.6), 3 if sel else 1)
		UiKit.box(self, Rect2(r.position + Vector2(9, 13), Vector2(5, ch - 26)), UiKit.ac_color(a), 2)
		var tw := 62.0 if x.calling else 0.0
		txt(Rect2(r.position.x + 24, r.position.y + 10, cw - 36 - tw, 34), a.callsign, 27, UiKit.TEXT, UiKit.LEFT, true)
		if x.calling: txt(Rect2(r.end.x - tw - 12, r.position.y + 11, tw, 32), UiKit.mmss(wait), 22, tone.lightened(0.15), UiKit.RIGHT, false, true)
		txt(Rect2(r.position.x + 24, r.position.y + ch - 41, cw - 36, 30), x.text, 21, Color("ffe3b0") if x.tone == "call" else (Color("c8eefb") if x.tone == "ask" else (Color("ffd9d3") if x.tone == "emergency" else SOFT)))
		target(id, r, panel.choose.bind(a))
	if more:
		var r := Rect2((COLS - 1) * (cw + 8.0), ch + 8.0, cw, ch); surface(r, Color("10202c"))
		txt(r, "%d more" % (list.size() - n), 24, UiKit.WARN, UiKit.CENTER)

func lively() -> bool: return list.any(func(x): return x.tone == "emergency") and panel.awake()
