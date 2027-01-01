class_name SmallRadioLcd
extends OldKit
## The little green display of the radio set: the frequency, who is speaking, how loud. 160 x 40 points.

var st: SmallStation
const LCD := Color("a7b27a"); const SEG := Color("1d2412"); const GHOST := Color("98a36d")
func setup(_ctx := {}) -> void: pass
func _draw() -> void: hits.clear(); out_of_place.clear(); draw_set_transform(Vector2.ZERO, 0.0, size / Vector2(160, 40)); _paint()
func _paint() -> void:
	var s := st if st != null else SmallStation.it; box(0, 0, 160, 40, LCD); if s == null: return
	var f := s.field; var busy := f.air_free > f.t and not f.log.is_empty(); var who: String = f.log[-1].who if busy else ""
	_digits(6, 5, "118.300"); text(112, 3, "AM", "sans10", SEG); text(112, 15, "TX" if who == "You" else "RX" if busy else "", "sans12b", SEG)
	for i in 8: box(8 + i * 9, 30, 7, 6, SEG if busy and i < 3 + int(absf(sin(f.t * 7.0)) * 5.0) else GHOST)
	box(134, 6, 18, 9, LCD, SEG); box(136, 8, 14.0 * s.charge, 5, SEG); text(154, 22, "%d%%" % int(s.charge * 100), "sans10", SEG, "r")
const ON := {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg"}
func _digits(x: float, y: float, s: String) -> void:
	for q in s:
		if q == ".": box(x, y + 19, 2, 2, SEG); x += 4; continue
		for k: Array in [["a", 1, 0, 9, 2], ["b", 9, 1, 2, 9], ["c", 9, 11, 2, 9], ["d", 1, 19, 9, 2], ["e", 0, 11, 2, 9], ["f", 0, 1, 2, 9], ["g", 1, 10, 9, 2]]: box(x + k[1], y + k[2], k[3], k[4], SEG if k[0] in ON[q] else GHOST)
		x += 14
