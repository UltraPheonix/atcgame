extends PanelCommon
## What the three other desks do, one line each, and in red a plane in trouble over there. A part of the long glass (panels/work.gd).

const DESKS := [&"DEL", &"GND", &"TWR", &"APP"]
const LINE := 44.0
var house: Control               ## panels/work.gd: it has to make room when a plane in trouble joins or leaves

static func afar(pos: StringName) -> Array: return PanelCommon.emergencies(pos).filter(func(a): return a.controller != pos)
func need() -> float: return UiKit.BAY_H + LINE * (3 + afar(position_id).size())

func build() -> void: rate = 0.5
func look() -> Variant:
	var l := []; for p: StringName in DESKS: if p != position_id: l.append([PanelCommon.radio_fault(p) != "", PanelCommon.desk_news(p)])
	return [l, afar(position_id).map(func(a: Aircraft): return [a.id, PanelCommon.trouble(a), a.controller]), size]
func tick(_d: float) -> void:
	if house != null and absf(need() - size.y) > 1.0: house.arrange_soon()
	again()

func paint() -> void:
	var bad := afar(position_id); var y := 0.0; UiKit.headline(self, y, size.x, "Other desks", "", "emergency" if not bad.is_empty() else "", UiKit.BAD); y += UiKit.BAY_H
	for a: Aircraft in bad:
		draw_rect(Rect2(0, y, size.x, LINE), UiKit.BAD_BG); var x := UiKit.SIDE + maxf(150.0, UiKit.width(a.callsign, UiKit.S_HEARD) + 20.0); UiKit.label(self, Rect2(UiKit.SIDE, y, x - UiKit.SIDE - 8.0, LINE), a.callsign, UiKit.S_HEARD, UiKit.BAD)
		UiKit.label(self, Rect2(x, y, size.x - 14.0 - x, LINE), "%s, with %s" % [PanelCommon.trouble(a), PanelCommon.desk_name(a.controller)], UiKit.S_SMALL, UiKit.BAD); UiKit.hline(self, 0, size.x, y + LINE); draw_rect(Rect2(0, y, UiKit.Style.EDGE, LINE), UiKit.BAD); y += LINE
	for p: StringName in DESKS:
		if p == position_id: continue
		UiKit.label(self, Rect2(UiKit.SIDE, y, 140, LINE), PanelCommon.desk_name(p), UiKit.S_HEARD, UiKit.TEXT); UiKit.label(self, Rect2(168, y, 90, LINE), str(Airport.FREQ[p]), UiKit.S_SMALL, UiKit.DIM)
		var dead: bool = PanelCommon.radio_fault(p) != ""; UiKit.label(self, Rect2(270, y, size.x - 288, LINE), "Its radio is dead" if dead else PanelCommon.desk_news(p), UiKit.S_SMALL, UiKit.BAD if dead else UiKit.DIM, UiKit.RIGHT); y += LINE; UiKit.hline(self, 0, size.x, y)

## A touch on the plane in trouble chooses it.
func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse: return
	var bad := afar(position_id); var i := int((e.position.y - UiKit.BAY_H) / LINE) if e.position.y > UiKit.BAY_H else -1; var on := i >= 0 and i < bad.size(); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW
	if on and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: UiKit.click("click"); PanelCommon.pick(bad[i])
	accept_event()
