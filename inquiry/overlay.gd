extends Control
## Drawn over the replay: soft dark edges, a tag on both aircraft and what is being said.
const Plan := preload("res://inquiry/plan.gd")
var stage
var room := Rect2()                ## the part of the screen that is free for the picture
var said := {}                     ## {who, text, left, ours}
var tags := true
var shade := 0.0                   ## 0..1 the end of the replay darkens
var note := ""

func _process(d: float) -> void:
	if not said.is_empty(): said.left -= d
	if said.get("left", 1.0) < -1.2: said = {}
	queue_redraw()

func say(who: String, text: String, dur: float, ours: bool) -> void:
	said = {"who": who, "text": text, "left": dur, "ours": ours}

func _draw() -> void:
	var dark := Color(0.008, 0.014, 0.021)
	_grad(Rect2(0, 0, size.x, 170), Color(dark, 0.78), Color(dark, 0.0)); _grad(Rect2(0, size.y - 330, size.x, 330), Color(dark, 0.0), Color(dark, 0.86))
	if shade > 0.0: draw_rect(Rect2(Vector2.ZERO, size), Color(dark, shade))
	if stage == null or not stage.is_open: return
	if room.size.x < 300.0 or room.size.y < 200.0: return
	if tags and shade < 0.5: _tags()
	if not said.is_empty(): _subtitle()
	if note != "": UiKit.label(self, Rect2(room.position.x, room.position.y + room.size.y * 0.40, room.size.x, 40), note, 21, Color(UiKit.TEXT, clampf(shade * 2.0, 0.0, 1.0)), UiKit.CENTER)

func _grad(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))

func _tags() -> void:
	var cam: Camera3D = stage.camera; var at := []
	for id in [stage.a, stage.b]:
		if id < 0: continue
		var tr = stage.track(id); var p: Vector3 = tr.pos(stage.t) + Vector3.UP * float(tr.perf().height) * 0.6
		if cam.is_position_behind(p): continue
		var s := cam.unproject_position(p)
		if room.grow(-20).has_point(s): at.append([s, id, tr])
	at.sort_custom(func(x, y): return x[0].x < y[0].x)
	for i in at.size():
		var q: Array = at[i]; var tr = q[2]; var left := at.size() > 1 and i == 0; var col: Color = Plan.COL_A if q[1] == stage.a else Plan.COL_B
		var fly: bool = not tr.on_ground(stage.t); var kt := roundi(tr.val(stage.t, 9)); var l2 := "%s, %s" % [tr.type, ("%d feet, %d knots" % [int(snappedf(maxf(tr.alt(stage.t), 0.0), 10.0 if tr.alt(stage.t) < 1000.0 else 100.0)), kt]) if fly else ("%d knots" % kt if kt > 2 else "standing still")]
		var w := maxf(UiKit.width(tr.callsign, 18, true), UiKit.width(l2, 15)) + 22.0; var o: Vector2 = q[0] + Vector2(-w - 34.0 if left else 34.0, -74.0)
		o.x = clampf(o.x, room.position.x + 8.0, room.end.x - w - 8.0); o.y = clampf(o.y, room.position.y + 120.0, room.end.y - 60.0)
		if i == 1 and Rect2(o, Vector2(w, 50)).intersects(at[0][3].grow(6)): o.y = at[0][3].position.y - 60.0 if q[0].y < at[0][0].y else at[0][3].end.y + 8.0
		var r := Rect2(o, Vector2(w, 50)); at[i].append(r)
		var foot := Vector2(r.end.x if left else r.position.x, r.get_center().y)
		draw_line(foot, q[0], Color(col, 0.75), 1.5, true); draw_circle(q[0], 3.0, col, true, -1.0, true)
		UiKit.box(self, r, Color(UiKit.BG, 0.72), 5); draw_rect(Rect2(r.end.x - 3 if left else r.position.x, r.position.y + 4, 3, 42), col)
		UiKit.text(self, r.position + Vector2(11, 21), tr.callsign, 18, UiKit.TEXT, true); UiKit.text(self, r.position + Vector2(11, 41), l2, 15, Color("b5c7d0"))

func _subtitle() -> void:
	var lines := UiKit.wrap(said.text, minf(room.size.x - 120.0, 860.0), 21); var a := clampf((said.left + 1.2) / 0.5, 0.0, 1.0); var w := UiKit.width(said.who, 16, true)
	for l in lines: w = maxf(w, UiKit.width(l, 21))
	var h := 34.0 + lines.size() * 29.0; var r := Rect2(room.get_center().x - w * 0.5 - 20.0, room.end.y - h - 14.0, w + 40.0, h)
	UiKit.box(self, r, Color(UiKit.BG, 0.74 * a), 7)
	UiKit.text(self, r.position + Vector2(20, 24), said.who, 16, Color(UiKit.ACCENT if said.ours else Color("b9cad3"), a), true)
	for i in lines.size(): UiKit.text(self, r.position + Vector2(20, 52 + i * 29), lines[i], 21, Color(UiKit.TEXT, a))
