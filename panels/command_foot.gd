extends "res://panels/command_area.gd"
## The bottom of the screen: how the last call went and what the pilot answered, with one key to correct it, and the Transmit key.

const KEYS_H := 88.0
var _rows := 2                           ## lines the pilot's answer needs

func paint() -> void:
	if panel.ac() == null: return
	if not panel.mine(): _talk(Rect2(Vector2.ZERO, size)); return
	var h := size.y - KEYS_H if size.y > 120.0 else 0.0
	if h > 0.0: _talk(Rect2(0, 0, size.x, h - 10.0))
	_keys(Rect2(0, h, size.x, size.y - h))

## The height this part needs. Long answers get more lines while nothing is being written; the work above needs the room otherwise.
func height() -> float:
	var talk := 92.0 + (maxi(_rows, 2) - 2) * 34.0 if panel.mine() and brain.stack.is_empty() else 92.0
	return talk if not panel.mine() else (KEYS_H + 10.0 + talk if tall() else 98.0)

## Is there something to read above the keys? Without an instruction in the making the pilot's words already stand in the big field.
## A desk that has just sent a plane away still shows how that went.
func tall() -> bool:
	if panel.ac() == null: return false
	if not panel.mine(): return not brain.last.is_empty() and brain.last.pos == panel.position_id and brain.last.ac_id == panel.ac().id and Time.get_ticks_msec() - int(brain.last.real) < 12000
	if not brain.stack.is_empty() or brain.hint != "" or brain.can_correct() or brain.wants_repeat(): return true
	var q: Dictionary = brain.reply(); var l: Dictionary = brain.last
	return not q.is_empty() and q.wait or not l.is_empty() and l.ac_id == panel.ac().id and Time.get_ticks_msec() - int(l.real) < 12000

func _talk(r: Rect2) -> void:
	var a: Aircraft = panel.ac(); var q: Dictionary = brain.reply(); var on: bool = panel.mine(); var fix: bool = on and brain.can_correct(); var again: bool = on and brain.wants_repeat()
	surface(r, WELL, Color(UiKit.LINE, 0.8)); var w := r.size.x - 32.0
	if on and brain.hint != "": UiKit.box(self, r, Color("33290f"), 8, UiKit.WARN, 1); _two(Rect2(r.position + Vector2(20, 8), Vector2(w - 8, r.size.y - 16)), brain.hint, Color("ffe2a8")); return
	if fix or again: key("fix", Rect2(r.end.x - 190, r.position.y + 10, 178, r.size.y - 18), "Repeat" if again else "Correct", brain.correct, {"kind": "hint" if again else "", "fs": 27}); w -= 196.0
	if q.is_empty(): txt(Rect2(r.position + Vector2(20, 0), Vector2(w, r.size.y)), "The pilot's answer appears here", 26, UiKit.DIM); return
	var l: Dictionary = brain.last; var mine: bool = not l.is_empty() and l.ac_id == a.id and Time.get_ticks_msec() - int(l.real) < 45000 and int(l.total) > 0 and not l.answer
	var side := 0.0
	if mine: side = 240.0; _result(Rect2(r.position.x + 20 + w - side, r.position.y, side - 14, r.size.y), l)
	var t := Rect2(r.position + Vector2(20, 8), Vector2(w - side - 14, r.size.y - 16))
	if str(q.text) != "": _two(t, str(q.text), Color("ffe9c4"))
	elif q.wait: _two(t, ("You: " if brain.on_air(brain.pos).get("ac_id", -1) == a.id else "Waiting for the answer. You: ") + str(q.atc), UiKit.DIM)
	else: _two(t, "No answer", UiKit.WARN)

func _two(r: Rect2, s: String, col: Color) -> void:
	var fs := 28; var room := maxi(2, int((r.size.y + 6.0) / (24 * 1.36)))
	while fs > 24 and UiKit.wrap(s, r.size.x, fs).size() > 2: fs -= 1
	var l := UiKit.wrap(s, r.size.x, fs); _rows = mini(l.size(), 5)
	if l.size() > room:
		var last := l[room - 1] + " .."
		while UiKit.width(last, fs) > r.size.x and last.contains(" "): last = last.trim_suffix(" ..").rsplit(" ", true, 1)[0] + " .."
		l = l.slice(0, room - 1); l.append(last)
	var lh := fs * 1.36; var y := r.position.y + (r.size.y - l.size() * lh) * 0.5
	for x in l: txt(Rect2(r.position.x, y, r.size.x, lh), x, fs, col); y += lh

## Quiet praise, or the first thing that was wrong.
func _result(r: Rect2, l: Dictionary) -> void:
	var good: bool = l.issues.is_empty(); var fresh := clampf(1.0 - (Time.get_ticks_msec() - int(l.real)) / 900.0, 0.0, 1.0)
	draw_line(Vector2(r.position.x, r.position.y + 16), Vector2(r.position.x, r.end.y - 16), UiKit.LINE, 1.0)
	var col := UiKit.GOOD if good else (UiKit.ALERT if l.issues[0].level == "danger" else UiKit.WARN)
	txt(Rect2(r.position.x + 16, r.position.y + 10, r.size.x - 18, 38), ("%+d" % int(l.points) if int(l.points) != 0 else "Sent") + ("  quick" if l.quick and good else ""), 28, col.lerp(Color.WHITE, fresh * 0.6), UiKit.LEFT, true)
	var word := ("%d in a row" % l.streak if int(l.streak) > 1 else "Clean call") if good else "%s %s" % [str(l.issues[0].label), {"danger": "wrong", "wrong": "wrong", "missing": "left out"}[l.issues[0].level]]
	txt(Rect2(r.position.x + 16, r.position.y + 50, r.size.x - 18, 32), word, 24, SOFT if good else col)

func _keys(r: Rect2) -> void:
	var n: int = brain.open_count(); var x := r.position.x; var a: Aircraft = panel.ac()
	if brain.stack.is_empty():
		var more := _others(); key("close", Rect2(x, r.position.y, 190, r.size.y), "Close", func(): Game.select(null), {"kind": "plain", "fs": 28})
		if not more.is_empty(): key("next_caller", Rect2(x + 200, r.position.y, r.size.x - 200, r.size.y), "Next: %s" % more[0].ac.callsign, panel.choose.bind(more[0].ac), {"fs": 32, "cap": "F" if brain.next_caller() == more[0].ac else "", "note": more[0].text})
		else: key("transmit", Rect2(x + 200, r.position.y, r.size.x - 200, r.size.y), "Transmit", Callable(), {"off": "Choose what to say", "fs": 30})
		return
	var list: bool = brain.editing == ""
	key("clear", Rect2(x, r.position.y, 140, r.size.y), "Clear", brain.clear, {"kind": "plain", "fs": 28}); x += 150.0
	key("more", Rect2(x, r.position.y, 190, r.size.y), "Add more" if not list else "Back", brain.close_editor if not list else func(): brain.open_editor(brain.stack[-1].t), {"fs": 28}); x += 200.0
	var warn: String = brain.advice() if brain.help() != "expert" else ""; var dead := PanelCommon.radio_fault(brain.pos)
	var o := {"fs": 42, "cap": "", "kind": "go" if n == 0 else "", "note": many(n, "blank") + " open" if n > 0 else ""}
	if warn != "" and n == 0: o.note = warn; o.note_col = Color("ffd58a")
	if not a.on_ground and a.emergency == "radio" and brain.stack.any(func(c): return c.t != "LIGHT"): o.note = "It cannot hear you"; o.note_col = UiKit.ALERT
	if dead != "": o.kind = ""; o.note = dead.replace("Stby", "Standby"); o.note_col = UiKit.ALERT
	if o.note != "": o.fs = 36                # two lines need the room
	key("transmit", Rect2(x, r.position.y, r.end.x - x, r.size.y), "Transmit", brain.transmit, o)

func _others() -> Array: return panel.rail.list.filter(func(q): return q.ac != Game.selected and q.calling)

func lively() -> bool:
	return brain != null and not brain.last.is_empty() and Time.get_ticks_msec() - int(brain.last.get("real", 0)) < 1000
