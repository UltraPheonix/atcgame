class_name SmallStrips
extends OldKit
## The board with the paper strips between the two computers: one strip for every plane, in the order of what comes next. Written by hand, like everything here.

var st: SmallStation
var _wait := 0.0
func _process(d: float) -> void:
	_wait -= d; if _wait < 0.0: _wait = 1.0; queue_redraw()
func _paint() -> void:
	box(0, 0, W, H, Color("3a3b39")); var s := st if st != null else SmallStation.it; if s == null: return
	var f := s.field; var l: Array = f.planes.duplicate(); l.sort_custom(func(a: SmallPlane, b: SmallPlane) -> bool: return a.due < b.due); l.append_array(f.next_ones(6)); var y := 6
	for i in 8:
		if i >= l.size(): box(8, y, W - 16, 54, Color("323331")); y += 59; continue
		var a: SmallPlane = l[i]; var here := a in f.planes; var pap := Color("f1e6bd") if a.arriving else Color("c9dcea"); if not here: pap = pap.darkened(0.12)
		box(8, y, W - 16, 54, pap); box(8, y, 12, 54, Color("b8862b") if a.arriving else Color("2f6f9c")); var ink := Color("24252b"); var pen := Color("27408f")
		text(30, y + 4, a.cs, "sans24b", ink); text(30, y + 34, a.name + (", by instruments" if a.ifr else ""), "sans12", ink); box(186, y + 4, 1, 46, Color("8c8a7c")); text(198, y + 5, ("from " if a.arriving else "to ") + a.place, "sans12", ink); text(198, y + 28, SmallField.clock(a.due), "sans18b", ink); text(262, y + 32, a.squawk if a.ifr else "", "mono15b", ink); box(330, y + 4, 1, 46, Color("8c8a7c"))
		if here: text(342, y + 4, "Rwy " + a.rwy, "sans12", ink); text(342, y + 26, a.told if a.told != "" else str(a.said.what), "sans14b", pen); text(614, y + 5, "stand " + a.stand if a.stand != "" else "", "sans12b", pen, "r")
		if here and a.cleared: poly([Vector2(588, y + 36), Vector2(596, y + 44), Vector2(612, y + 24)], RED, 3)
		y += 59
