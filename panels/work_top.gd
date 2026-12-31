extends PanelCommon
## The top line of the map glass of a desk (panels/work.gd): which desk, the time, the wind, the information letter, and at the right the one warning that matters. A touch unfolds the rest (status_bar.gd).

const Status := preload("res://panels/status_bar.gd")
const Style := UiKit.Style
var house: Control               ## panels/work.gd
var over := false                ## the pointer is on it

func build() -> void: rate = 0.25; own_clock(); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; mouse_entered.connect(_over.bind(true)); mouse_exited.connect(_over.bind(false))
func _over(on: bool) -> void: if over != on: over = on; queue_redraw()

## Everything that is wrong, the worst first: [[words, danger], ...]
func alarm() -> Array:
	var l := Status.warnings(position_id); var t := str(house.field.danger.get("text", ""))
	if t != "" and PanelCommon.emergencies(position_id).is_empty(): l.push_front([t, true])
	return l

func look() -> Variant: return [alarm(), _wind(), Sim.atis.get("letter", ""), Sim.atis.get("stale", false), over, house.status.visible, size]

func _wind() -> String:
	var b: Building = Game.building; if b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == ""): return ""
	var wx := Sim.wx; var w = Sim.get("weather"); var dir: float = snappedf(w.mean_dir if w != null else wx.wind_dir, 10.0); var kt: float = w.mean_kt if w != null else wx.wind_kt; var gust: float = w.mean_gust if w != null else wx.gust_kt
	return "calm" if kt < 2.5 else "%s\u00b0 at %d%s" % [Units.hdg3(dir), roundi(kt), ", gusts %d" % roundi(gust) if gust > kt + 4.0 else ""]

var _x := 0.0
func _word(t: String, fs: int, col: Color, gap: float, bold := false) -> void: var w := UiKit.width(t, fs, bold); UiKit.label(self, Rect2(_x, 0, w + 4.0, size.y), t, fs, col, UiKit.LEFT, bold); _x += w + gap

func paint() -> void:
	var h := size.y; draw_rect(Rect2(Vector2.ZERO, size), UiKit.UP if not over else UiKit.UP2); _x = 24.0; _word(PanelCommon.desk_name(position_id), Style.S_HEADLINE, UiKit.ON, 26.0, true)
	var cw := UiKit.width("00:00:00", Style.S_HEADLINE); clock_face.put(Rect2(_x, 0, cw + 4.0, h), Style.S_HEADLINE, UiKit.TEXT); _x += cw + 60.0
	var w := _wind(); _word("Wind", Style.S_HEADCAP, UiKit.DIM, 14.0); _word(w if w != "" else "no data", Style.S_HEADLINE, UiKit.ON if w != "" else UiKit.BAD, 50.0, true)
	_word("Information", Style.S_HEADCAP, UiKit.DIM, 14.0); _word(str(Sim.atis.get("letter", "A")) + (", old" if Sim.atis.get("stale", false) else ""), Style.S_HEADLINE, UiKit.ON, 60.0, true)
	var l := alarm(); var e := size.x - 24.0; if l.is_empty(): UiKit.label(self, Rect2(_x, 0, e - _x, h), "No warnings", Style.S_HEADCAP, UiKit.FAINT, UiKit.RIGHT); return
	var more := "   and %d more" % (l.size() - 1) if l.size() > 1 else ""; var mw := UiKit.width(more, Style.S_HEADCAP); var t := Status._short(str(l[0][0]), e - _x - mw - 30.0, Style.S_HEADCAP, true)
	UiKit.label(self, Rect2(_x, 0, e - _x - mw, h), t, Style.S_HEADCAP, UiKit.BAD if l[0][1] else UiKit.ARR, UiKit.RIGHT, true); if more != "": UiKit.label(self, Rect2(e - mw, 0, mw + 2, h), more, Style.S_HEADCAP, UiKit.DIM)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: UiKit.click("click"); house.unfold(not house.status.visible)
	if e is InputEventMouse: accept_event()
