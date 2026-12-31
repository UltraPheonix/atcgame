extends PanelCommon
## The top line of the long glass of a desk (panels/work.gd): which desk, time, wind, both runways, the information letter and the one warning that matters. A touch on it unfolds the rest (status_bar.gd).

const Status := preload("res://panels/status_bar.gd")
const Style := UiKit.Style
const DOES := {"landing": "landings", "take-off": "take-offs", "both": "landings and take-offs", "not in use": "not in use"}
var house: Control               ## panels/work.gd
var over := false                ## the pointer is on it

func build() -> void: rate = 0.25; own_clock(); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; mouse_entered.connect(_over.bind(true)); mouse_exited.connect(_over.bind(false))
func _over(on: bool) -> void: if over != on: over = on; queue_redraw()

## Everything that is wrong, the worst first: [[words, danger], ...]
func alarm() -> Array:
	var l := Status.warnings(position_id); var b: Dictionary = house.field.banner if house.field.visible else {}
	if b.get("urgent", false) and not l.any(func(w): return str(w[0]) == str(b.text)) and PanelCommon.emergencies(position_id).is_empty(): l.push_front([b.text, true])
	return l

func look() -> Variant: return [alarm(), _wind(), _runways(), Sim.atis.get("letter", ""), Sim.atis.get("stale", false), over, house.status.visible, size]

func _wind() -> Array:
	var b: Building = Game.building; if b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == ""): return ["No data", 0.0, false]
	var wx := Sim.wx; var w = Sim.get("weather"); var dir: float = snappedf(w.mean_dir if w != null else wx.wind_dir, 10.0); var kt: float = w.mean_kt if w != null else wx.wind_kt; var gust: float = w.mean_gust if w != null else wx.gust_kt
	return ["calm", dir, false] if kt < 2.5 else ["%s° at %d%s" % [Units.hdg3(dir), roundi(kt), ", gusts %d" % roundi(gust) if gust > kt + 4.0 else ""], dir, true]

## Both runways: [name, what it is for, state, colour, who]
func _runways() -> Array:
	var out := []
	for b in StripLogic.bays(&"TWR"):
		if not b.has("pair"): continue
		var r := Status.runway(b.pair); out.append([str(r[0]).get_slice(", ", 0), str(r[0]).get_slice(", ", 1), r[1], r[2], r[3]])
	return out

var _x := 0.0
## A word on the line; the next one follows `gap` behind it.
func _word(t: String, gap: float, val := true, col := UiKit.TEXT, fs := 0) -> void:
	if fs == 0: fs = Style.S_TITLE_VAL if val else Style.S_TITLE_CAP
	var w := UiKit.width(t, fs, val); UiKit.label(self, Rect2(_x, 0, w + 4.0, size.y), t, fs, col, UiKit.LEFT, val); _x += w + gap
func _bar() -> void: UiKit.vline(self, _x - 2.0, 14, size.y - 14, UiKit.LINE2); _x += 18.0

func paint() -> void:
	var h := size.y; var fs := Style.S_TITLE_CAP; Style.title_ground(self, Rect2(0, 0, size.x, h), over); _x = UiKit.SIDE; _word(PanelCommon.desk_name(position_id), 22.0, true, UiKit.ON, Style.S_TITLE_NAME)
	var cw := UiKit.width("00:00:00", Style.S_TITLE_NAME); clock_face.put(Rect2(_x, 0, cw + 4.0, h), Style.S_TITLE_NAME, UiKit.TEXT); _x += cw + 22.0
	var w := _wind(); _bar(); _word("Wind", 12.0, false, UiKit.DIM); if w[2]: UiKit.tri(self, Vector2(_x + 9, h * 0.5), 9.0, float(w[1]) + 180.0, UiKit.TEXT); _x += 28.0
	_word(w[0], 22.0, true, UiKit.TEXT if w[0] != "No data" else UiKit.BAD)
	for r in _runways():
		_bar(); _word(str(r[0]).trim_prefix("Runway "), 10.0, true, UiKit.ON); _word(DOES.get(r[1], r[1]), 12.0, false, UiKit.DIM); _word(str(r[2]).to_lower() if r[2] != "Clear" else "free", 10.0, true, UiKit.GO if r[2] == "Clear" else r[3])
		var who := Status._short(str(r[4]), 230.0, fs) if not str(r[4]).begins_with("last take-off") else ""; if who != "": _word(who, 10.0, false, UiKit.DIM)
		_x += 12.0
	_bar(); _word("Information", 10.0, false, UiKit.DIM); _word(str(Sim.atis.get("letter", "A")) + (", old" if Sim.atis.get("stale", false) else ""), 22.0)
	var l := alarm(); var e := size.x - 58.0; UiKit.tri(self, Vector2(size.x - 28, h * 0.5), 8.0, 0.0 if house.status.visible else 180.0, UiKit.ON if over else UiKit.DIM)
	if l.is_empty(): UiKit.label(self, Rect2(_x, 0, e - _x, h), "No warnings", fs, UiKit.FAINT, UiKit.RIGHT); return
	var more := ", and %d more" % (l.size() - 1) if l.size() > 1 else ""; Style.warning(self, e, h, Status._short(str(l[0][0]), e - _x - 40.0 - UiKit.width(more, fs), Style.S_TITLE_VAL, true), more, l[0][1])

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: UiKit.click("click"); house.unfold(not house.status.visible)
	if e is InputEventMouse: accept_event()
