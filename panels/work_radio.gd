extends PanelCommon
## On the radio: what was said last on the frequency of a desk, the newest at the foot and brightest, as much as there is room for. A part of the long glass (panels/work.gd), any size.

const Page := preload("res://panels/command_page.gd")
const Style := UiKit.Style
const FEW := 240.0               ## lower than this it is only the last few messages
var talk: Control                ## panels/command.gd: what the frequency is doing, and how loud it is
var meter := Control.new()       ## the row of bars while somebody talks: it moves twenty times a second, the words do not
var _wave := Rect2()
var _beat := 0.0

func build() -> void:
	rate = 0.12; meter.name = "Meter"; meter.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(meter); meter.draw.connect(func(): if _wave.has_area(): UiKit.wave(meter, _wave, talk.page.levels, 1.0, UiKit.DEP))
	Bus.radio_message.connect(func(_m): soon())

func _state() -> Array: return talk.page.state() if talk != null and talk.page != null and talk.brain != null else ["", UiKit.DIM]
func look() -> Variant: return [Radio.log.size(), Radio.log[-1].time if not Radio.log.is_empty() else 0.0, _state(), size]

func _process(d: float) -> void:
	super(d); _beat += d
	if _beat < 0.05 or not meter.visible or not visible_now(): return
	_beat = 0.0; var l: PackedFloat32Array = talk.page.levels if talk.page != null else PackedFloat32Array(); if l.size() > 0 and l[-1] > 0.0: meter.queue_redraw()

func paint() -> void:
	var s := _state(); var talking: bool = s[0] in ["Receiving", "Sending"]; UiKit.headline(self, 0, size.x, "On the radio", str(Airport.FREQ.get(position_id, "")), s[0] if not talking else "", s[1])
	meter.visible = talking; _wave = Rect2(maxf(size.x - UiKit.SIDE - 270.0, 250.0), 6, minf(270.0, size.x - UiKit.SIDE - 250.0), UiKit.BAY_H - 12) if talking else Rect2(); meter.queue_redraw()
	var most := 3 if size.y < FEW else 14; var w := size.x - 36.0; var room := size.y - UiKit.BAY_H - 12.0; var out := []; var fs := UiKit.S_FACT
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 160), -1):
		var m: Dictionary = Radio.log[i]
		if m.pos != position_id: continue
		var l := UiKit.wrap(str(m.text), w - 18.0, fs); var left := int(room / Style.TALK_LINE)
		if left <= 0 or out.size() >= most: break
		if l.size() > left:
			if not out.is_empty(): break
			l = l.slice(0, left); l[-1] = Page._short(l[-1] + " ...", w - 18.0, fs)
		out.push_front([m, l]); room -= l.size() * Style.TALK_LINE + 5.0
	var y := UiKit.BAY_H + 6.0
	if out.is_empty(): UiKit.label(self, Rect2(UiKit.SIDE, y, w, 32), "Nothing said yet", fs, UiKit.FAINT); return
	for i in out.size():
		var m: Dictionary = out[i][0]; var who: Aircraft = Sim.by_id(int(m.get("ac_id", -1))) if m.from == "PILOT" else null
		y = Style.said(self, UiKit.SIDE, y, out[i][1], UiKit.LINE2 if m.from != "PILOT" else UiKit.ac_color(who) if who != null else UiKit.DIM, i == out.size() - 1)
