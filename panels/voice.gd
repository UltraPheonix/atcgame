extends PanelCommon
## The radio of a desk, beside the planes: which desks you hear, what is going on there, the emergency radio, and what was said last. The metal under it: which desk,
## listen, call the colleague, say it again, how loud, which radio set, headset or loudspeaker. Everything works on the same radio as the rest of the tower.

const ORDER: Array[StringName] = [&"DEL", &"GND", &"TWR", &"APP", &"GUARD"]
const ROW := 84.0
static var guard_on := true

var picked: StringName = &""             ## the row the knob stands on
var says := ""
var _says_t := 0.0
var _hot: StringName = &""
var _notes: Array = []                   ## what colleagues answered on the telephone: {time, pos, text}
var _rows := []                          ## [[Rect2, desk], ...]
var _lines := []                         ## [[Rect2, aircraft id], ...]
var _repeat := {}                        ## message that is played again
var _repeat_t := 0.0
var _speaker: RadioSpeaker
var _key := ""
var _glass := {}                         ## desk -> the layer of its row, and "log": the seconds until the next landing run in one row, the other five and the log stand still
var _log_t := 0.0
var _log_of := 0

func build() -> void:
	rate = 0.2; picked = position_id; own_clock(); for n in [&"DEL", &"GND", &"TWR", &"APP", "guard", &"GUARD", "last", "log"]: _glass[n] = UiKit.Layer.on(self)      # one over the other: the frame of a chosen row ends under the next headline
	mouse_exited.connect(func(): _hot = &""; tick(0.0)); Bus.radio_message.connect(func(_m): soon()); Bus.staffing_changed.connect(func(): tick(0.0))
	if Radio.get("voices") != null and DisplayServer.get_name() != "headless": _speaker = RadioSpeaker.new(); _speaker.voices = Radio.voices; add_child(_speaker)

func fresh() -> void: _notes.clear(); _repeat = {}; says = ""; picked = position_id

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	return [
		{"kind": "list", "id": "pick", "text": "Turn: which desk", "say": "next desk, press: call the colleague there", "write": step, "press": func(): hotline(picked)},
		{"kind": "switch", "id": "listen", "text": "Listen", "read": func(): return hears(picked), "write": func(v): listen(picked, v)},
		{"kind": "knob", "id": "volume", "text": "Volume", "min": 0.0, "max": 10.0, "step": 0.5, "read": func(): return volume(picked), "write": func(v): PanelCommon.radio_box("volume", _heard_on(), v); tick(0.0)},
		{"kind": "keys", "cols": 1, "keys": [
			{"id": "call", "text": "Call desk", "say": "telephone the colleague at the chosen desk", "press": func(): hotline(picked)},
			{"id": "again", "text": "Say again", "say": "hear the last pilot again", "press": replay, "lamp": func(): return "on" if not _repeat.is_empty() else ""}]},
		{"kind": "turn", "id": "set", "text": "Radio", "names": ["Main", "Standby"], "values": ["MAIN", "STANDBY"], "read": func(): return "MAIN" if Game.building == null else Game.building.radio_sel.get(position_id, "MAIN"), "write": func(v): if Game.building != null: Game.building.set_radio(position_id, v); tick(0.0)},
		{"kind": "switch", "id": "sound", "text": "Sound", "names": ["Ears", "Room"], "say": "headset or loudspeaker", "read": func(): return Radio.channels.has(position_id) and Radio.channels[position_id].loud, "write": func(v): PanelCommon.radio_box("speaker", position_id, v); tick(0.0)}]

func tell(t: String, good := true) -> void: says = t; _says_t = 6.0; UiKit.click("confirm" if good else "error"); tick(0.0)
func step(by: int) -> void: picked = ORDER[posmod(ORDER.find(picked) + by, ORDER.size())]; tick(0.0)
func hears(p: StringName) -> bool: return guard_on if p == &"GUARD" else Radio.is_audible(p)
func _heard_on() -> StringName: return position_id if picked == &"GUARD" else picked
func volume(p: StringName) -> float: var q: StringName = position_id if p == &"GUARD" else p; return Radio.channels[q].volume if Radio.channels.has(q) else 7.0

func listen(p: StringName, on: bool) -> void:
	if p == &"GUARD": guard_on = on; tell("You hear the emergency radio" if on else "The emergency radio is off", on)
	elif Game.is_player(p): tell("Your own desk is always on", false) if not on else tell("You always hear %s" % desk_name(p))
	else: Radio.set_monitor(p, on); tell("You hear %s now" % desk_name(p) if on else "%s is off" % desk_name(p))

## Asks a colleague how it is going. The answer appears below, like a voice on the telephone.
func hotline(p: StringName) -> void:
	if p == &"GUARD": tell("The emergency radio is for listening", false); return
	if Game.is_player(p): tell("That is your own desk", false); return
	var said := PanelCommon.briefing(p); var t := " ".join(Array(said.slice(0, 3)).filter(func(x): return not x.begins_with("Last said")))
	_notes.append({"time": Sim.time, "pos": p, "text": t}); UiKit.click("phone"); tell("%s answers" % desk_name(p))

func last_message() -> Dictionary:
	for i in range(Radio.log.size() - 1, -1, -1): if Radio.log[i].pos == position_id and Radio.log[i].from == "PILOT": return Radio.log[i]
	return {}

func replay(m := {}) -> void:
	if m.is_empty(): m = last_message()
	if m.is_empty(): tell("No pilot has said anything yet", false); return
	_repeat = m; _repeat_t = 0.0; _key = ""; tell("Again: %s" % m.get("callsign", ""))
	if _speaker != null and Radio.voices.ready_to_speak and Radio.voices.enabled and not str(m.get("spoken", "")).is_empty(): _key = RadioSpoken.again(m)

## Distress on a frequency nobody at this desk hears comes in over the emergency radio.
func guard_call() -> Dictionary:
	for i in range(Radio.log.size() - 1, -1, -1):
		var m: Dictionary = Radio.log[i]
		if Sim.time - m.time > 90.0: break
		if m.from == "PILOT" and _distress(m): return m
	return {}
static var _cries := {}                  ## text -> is it a cry for help: the log asks for some two hundred of them every time
static func _distress(m: Dictionary) -> bool:
	var s := str(m.text); if _cries.has(s): return _cries[s]
	if _cries.size() > 600: _cries.clear()
	var t := s.to_lower(); _cries[s] = t.contains("mayday") or t.contains("pan-pan"); return _cries[s]

# ------------------------------------------------------------------ what is true now
func tick(d: float) -> void:
	_says_t -= d; if _says_t <= 0.0: says = ""
	if not _repeat.is_empty():
		_repeat_t += maxf(d, 0.05)
		if _key != "" and _speaker != null:
			var c: Dictionary = Radio.voices.clip(_key)
			if not c.is_empty(): _speaker.open(_key, float(RadioCast.of_message(_repeat).get("pitch", 1.0)), c.length + 0.5, false, true, RadioCast.scene(Sim.by_id(int(_repeat.get("ac_id", -1))), _repeat.get("from", "") != "PILOT")); _key = ""; _repeat_t = 0.0
			elif Radio.voices.has_failed(_key): _key = ""
		if _repeat_t > maxf(3.0, float(_repeat.get("dur", 3.0))): _repeat = {}
	_log_t -= d; if not _out_of_sight(): _look_at_rows()
	again()

## The cells of one row: who, what happens there, how loud, and whether you hear it.
func _cells(p: StringName) -> Array:
	var on := hears(p)
	if p == &"GUARD":
		var g := guard_call(); var hot := not g.is_empty() and guard_on
		return [{"head": true, "w": 200.0, "val": "Guard", "cap": "121.500"}, {"w": 372.0, "cap": "For emergencies", "val": "%s, with %s" % [g.callsign, desk_name(g.pos)] if hot else ("All quiet" if on else "Nobody hears it"), "bad": hot}, {"w": 110.0, "cap": "Volume", "val": _loud(p), "col": UiKit.TEXT if on else UiKit.FAINT}, {"cap": "You hear", "val": "Yes" if on else "No", "col": UiKit.GO if on else UiKit.FAINT}]
	var m := Radio.speaking(p); var dead := PanelCommon.radio_fault(p) != ""; var who := "You work here" if Game.is_player(p) else "A colleague works here"
	var now := {"w": 372.0, "cap": who, "val": PanelCommon.desk_news(p, false)}
	if dead: now.cap = "Radio"; now.val = "Dead: use standby" if Game.building.radio_sel.get(p, "MAIN") == "MAIN" else "Dead"; now.bad = true
	elif not m.is_empty(): now.cap = "Speaks now"; now.val = str(m.get("callsign", "")) if m.get("from", "") == "PILOT" else desk_name(p); now.col = UiKit.DEP
	return [{"head": true, "w": 200.0, "val": desk_name(p), "cap": str(Airport.FREQ[p])}, now, {"w": 110.0, "cap": "Volume", "val": _loud(p), "col": UiKit.TEXT if on else UiKit.FAINT}, {"cap": "You hear", "val": "Always" if Game.is_player(p) else ("Yes" if on else "No"), "col": UiKit.GO if on else UiKit.FAINT}]
func _spare() -> bool: return Game.building != null and Game.building.radio_sel.get(position_id, "MAIN") != "MAIN"
func _in_room() -> bool: return Radio.channels.has(position_id) and Radio.channels[position_id].loud
static func _num(v: float) -> String: return "%d" % int(v) if is_equal_approx(v, roundf(v)) else "%.1f" % v
func _loud(p: StringName) -> String: return _num(volume(p))

## What was said on everything you hear, newest at the end: [{time, pos, text, pilot, id, note}]
func said(most: int) -> Array:
	var l := []; var ears := {}
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 200), -1):
		var m: Dictionary = Radio.log[i]; if not ears.has(m.pos): ears[m.pos] = hears(m.pos)      # asked once for each desk and not for each word
		if not ears[m.pos] and not (guard_on and _distress(m)): continue
		l.append({"time": m.time, "pos": m.pos, "text": str(m.text), "pilot": m.from == "PILOT", "id": int(m.get("ac_id", -1)), "note": false, "m": m}); if l.size() >= most: break
	for n in _notes.slice(-4): l.append({"time": n.time, "pos": n.pos, "text": n.text, "pilot": false, "id": -1, "note": true})
	l.sort_custom(func(a, b): return a.time < b.time); return l.slice(-most)

func find() -> Variant: return [says, _spare(), _in_room(), PanelCommon.radio_fault(position_id), [&"DEL", &"GND", &"TWR", &"APP"].filter(hears).size()]
func look() -> Variant: return found()

# ------------------------------------------------------------------ the page
func paint() -> void:
	var q: Array = found(); var note: String = q[0]; var dead: String = q[3]; var y := UiKit.TOP_H
	UiKit.top(self, size.x, "All radios", note if note != "" else (dead if dead != "" else "You hear %d of 4 desks" % q[4]), 1.0, UiKit.WAIT if note != "" else (UiKit.BAD if dead != "" else UiKit.DIM))
	UiKit.headline(self, y, size.x, "The four desks", "", "%s radio, %s" % ["standby" if q[1] else "main", "loudspeaker" if q[2] else "headset"])
	_glass.guard.put(_headline, [y + UiKit.BAY_H + ROW * 4.0, size.x, "Emergency radio", ""]); _glass.last.put(_headline, [y + UiKit.BAY_H * 2.0 + ROW * 5.0, size.x, "Said last", "on every desk you hear"]); _log_t = 0.0; _look_at_rows()
static func _headline(ci: CanvasItem, y: float, w: float, strong: String, word: String) -> void: UiKit.headline(ci, y, w, strong, word)
## The rows and the log, each on its own layer: what has not changed is not drawn again
func _look_at_rows() -> void:
	_rows.clear(); var y := UiKit.TOP_H + UiKit.BAY_H
	for p in ORDER:
		if p == &"GUARD": y += UiKit.BAY_H
		var r := Rect2(0, y, size.x, ROW); _glass[p].put(UiKit.row, [r, _cells(p), {"side": UiKit.DEP if p == position_id else "", "on": p == picked, "hot": p == _hot}, 1.0]); _rows.append([r, p]); y += ROW
	var of := hash([Radio.log.size(), Radio.log[-1].time if not Radio.log.is_empty() else 0.0, _notes.size(), Game.selected, _repeat.get("time", -1.0), ORDER.map(hears), size])      # something new: at once. Otherwise once a second, a plane may have another colour
	if of == _log_of and _log_t > 0.0: return
	_log_of = of; _log_t = 1.0; y += UiKit.BAY_H; _log(y + 10.0, size.y - y - 16.0)

func _log(y: float, room: float) -> void:
	var fs := UiKit.S_HEARD; var lh := fs * 1.33; var out := []; var w := size.x - 236.0; var l := said(16); l.reverse(); _lines.clear()
	for m in l:
		var t := UiKit.wrap(PanelCommon.full_freqs(m.text), w, fs); var need := t.size() * lh + 8.0
		if need > room: break
		out.append([m, t]); room -= need
	var rows := []
	for i in range(out.size() - 1, -1, -1):
		var m: Dictionary = out[i][0]; var who: Aircraft = Sim.by_id(m.id) if m.id >= 0 else null; var col := UiKit.DIM; var h: float = out[i][1].size() * lh + 8.0
		if m.note: col = UiKit.GO
		elif m.pilot: col = UiKit.ON if i == 0 else (UiKit.ac_color(who).lerp(UiKit.TEXT, 0.25) if who != null else UiKit.TEXT)
		elif i == 0: col = UiKit.TEXT
		rows.append([Rect2(0, y - 3.0, size.x, h), who != null and who == Game.selected or not _repeat.is_empty() and m.get("m") == _repeat, PanelCommon.clock_at(m.time), "Phone" if m.note else desk_name(m.pos), m.pos == position_id and not m.note, out[i][1], col]); _lines.append([rows[-1][0], m.id]); y += h
	_glass.log.put(_draw_log, [y, rows])
static func _draw_log(ci: CanvasItem, y0: float, rows: Array) -> void:
	if rows.is_empty(): UiKit.label(ci, Rect2(UiKit.SIDE, y0, 500, 32), "Nothing said yet", UiKit.S_FACT, UiKit.FAINT); return
	var fs := UiKit.S_HEARD; var lh := fs * 1.33
	for q: Array in rows:
		var r: Rect2 = q[0]; var y := r.position.y + 3.0; if q[1]: ci.draw_rect(Rect2(r.position, r.size - Vector2(0, 1)), UiKit.UP2)
		UiKit.text(ci, Vector2(UiKit.SIDE, y + fs), q[2], UiKit.S_SMALL, UiKit.FAINT); UiKit.text(ci, Vector2(88, y + fs), q[3], UiKit.S_SMALL, UiKit.DIM if q[4] else UiKit.FAINT)
		for t in q[5]: UiKit.text(ci, Vector2(184, y + fs), t, fs, q[6]); y += lh

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouse): return
	var hit: StringName = &""; for r in _rows: if r[0].has_point(e.position): hit = r[1]
	if hit != _hot: _hot = hit; tick(0.0)
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT): return
	if hit != &"":
		if hit == picked and e.position.x > 682.0 and not Game.is_player(hit): listen(hit, not hears(hit)) # touching "You hear" again
		else: picked = hit; UiKit.click(); if hit != &"GUARD" and Game.is_player(hit): Game.set_active_position(hit)
		tick(0.0); return
	for r in _lines: if r[0].has_point(e.position) and r[1] >= 0: var a: Aircraft = Sim.by_id(r[1]); if a != null: PanelCommon.pick(a); UiKit.click()
