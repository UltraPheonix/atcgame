extends RefCounted
## Where the parts of the long glass of a desk stand (panels/work.gd): the planes, the map and Talk beside each other, one line across the top.
## Another arrangement is another file like this one, named in core/panel_registry.gd: "ctx": {"position": ..., "layout": "res://panels/work_layout_map.gd"}. What the parts show and how they work is not
## touched by it, and what they look like stands in ui/style.gd.
##
## The parts: top (one line: time, wind, runways, the warning), planes (the list), waiting (only those who wait, apart from the list), order (the answer), say (the sentence and its key apart from the
## answer), desks (what the others do), radio (what was said), modes (Field | Air). The map and the list keep the size they are given at the beginning, the others may change with every place().

const TOP := 56.0
const PLANES := 470.0
const TALK := 640.0
const LOG := 190.0
const STATUS_H := 256.0
var w: Control                   ## the long glass: size, need("order") how high a part wants to be, chosen() the plane that is answered here or null, spot(), beside()

## Which parts there are, with what each of them is told before it starts.
func parts() -> Dictionary: return {"top": {}, "planes": {}, "order": {"shows": ["who", "said", "answer", "say"]}, "desks": {}, "radio": {}, "modes": {}}
func map() -> Rect2: return Rect2(PLANES, TOP, w.size.x - PLANES - TALK, w.size.y - TOP)
## The final from the side, inside the map; no area = across its foot.
func final() -> Rect2: return Rect2()

## The place of every part now. One that is not named is not shown.
func place() -> Dictionary:
	var h := w.size.y; var x := w.size.x - TALK + 2.0; var tw := TALK - 2.0; var m := map()
	var out := {"top": Rect2(0, 0, w.size.x, TOP), "planes": Rect2(0, TOP, PLANES - 2.0, h - TOP), "modes": Rect2(m.position + Vector2(10, 10), Vector2(190, 46)), "status": Rect2(m.position, Vector2(m.size.x, STATUS_H))}
	if w.chosen() != null: out.order = Rect2(x, TOP, tw, h - TOP - LOG); out.radio = Rect2(x, h - LOG, tw, LOG); return out
	var n: float = w.need("order"); var d: float = w.need("desks"); out.order = Rect2(x, TOP, tw, n); out.desks = Rect2(x, TOP + n, tw, d); out.radio = Rect2(x, TOP + n + d, tw, h - TOP - n - d); return out

## The hairlines between them, each as a thin rectangle.
func lines() -> Array: return [Rect2(PLANES - 2.0, TOP, 2.0, w.size.y - TOP), Rect2(w.size.x - TALK, TOP, 2.0, w.size.y - TOP)]
## The parts that lie over the map: they get a frame, and labels and words of the map keep out of them.
func over() -> Array: return []
## Which of these belongs to the chosen plane: a line leads from it to him.
func tied() -> String: return ""
## True when something moves with a plane: then place() is asked ten times a second.
func moves() -> bool: return false
