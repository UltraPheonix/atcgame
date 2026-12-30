extends BossPanel
## Cameras: one large picture and three small ones, filmed live. With Follow on, picture 1 is where incident 1 is, 2 where 2 is, and so on; a number without an incident, or with
## Follow off, is a camera that hangs where it always hangs. The stick turns the large one.

const FIXED := [["runway_n", "North runway"], ["runway_s", "South runway"], ["gates", "Gates"], ["terminal", "Terminal"], ["west_end", "West end"], ["east_end", "East end"]]
const BIG := 780.0

func _ready() -> void: super(); rate = 0.12
func _incident(n: int) -> Dictionary:
	if b != null and hand.camera.follow: for i: Dictionary in b.incidents.open(): if i.n == n: return i
	return {}
func turn(way: int) -> bool: hand._picture(posmod(int(hand.camera.picture) - 1 + way, 6) + 1); return true
func key(n: int) -> bool:
	if n < 1 or n > 6: return false
	hand._picture(n); queue_redraw(); return true
func wheel(at: Vector2, way: int) -> bool:
	if at.x > BIG: return false
	hand._put(hand.camera, "zoom", clampf(hand.camera.zoom + way * 0.5, 1.0, 8.0), "camera"); return true
func paint() -> void:
	var on: int = hand.camera.picture; var h := size.y - TOP; _picture(on, Rect2(0, TOP, BIG, h), true); var k := 0; var small := []
	for n in range(1, 7): if n != on and not _incident(n).is_empty(): small.append(n)
	for n in range(1, 7): if n != on and not small.has(n): small.append(n)
	small = small.slice(0, 3); small.sort()
	for n: int in small: _picture(n, Rect2(BIG + 4, TOP + k * (h / 3.0) + (2 if k > 0 else 0), size.x - BIG - 4, h / 3.0 - (2 if k > 0 else 0)), false); k += 1
	top("Cameras", ""); top_tabs([[true, "Follow the incidents"], [false, "Stay where they hang"]], hand.camera.follow, func(v: bool) -> void: hand._put(hand.camera, "follow", v, "camera"))
func _picture(n: int, r: Rect2, big: bool) -> void:
	var i := _incident(n); var c := TowerCameras.it; var t: String = FIXED[n - 1][1]; var tex: Texture2D = null; var blind := ""; var id: String = FIXED[n - 1][0]; var turned: bool = big and (absf(hand.camera.pan) > 0.5 or absf(hand.camera.tilt) > 0.5 or hand.camera.zoom > 1.05)
	if not i.is_empty():
		t = _title(i); var s := spot(i); if s.is_empty(): blind = "No camera %s." % _room(i.place)
		elif s.has("name"): id = s.name
		elif c != null: id = "boss%d" % n; c.custom[id] = s
	if blind == "" and c != null:
		if turned and id != "equipment": var s: Dictionary = c.where(id); if not s.is_empty(): var y := deg_to_rad(-hand.camera.pan); var d: Vector3 = (s.at - s.from); d = d.rotated(Vector3.UP, y); var side := d.cross(Vector3.UP).normalized(); d = d.rotated(side, deg_to_rad(hand.camera.tilt)); c.custom["boss0"] = {"from": s.from, "at": s.from + d, "fov": clampf(s.fov / float(hand.camera.zoom), 1.5, 80.0)}; id = "boss0"
		if TowerCameras.signal_ok(): tex = c.view(id)
		else: blind = "The recorder is down. No pictures."
	if tex != null and c.ready_to_show(id):
		var ts := tex.get_size(); var k := maxf(r.size.x / ts.x, r.size.y / ts.y); var src := r.size / k; draw_texture_rect_region(tex, r, Rect2((ts - src) * 0.5, src))
	else:
		draw_rect(r, UiKit.UP); var lines := UiKit.wrap(blind if blind != "" else "Camera %d warms up" % n, r.size.x - 40, 28 if big else 22); for k in lines.size(): put(r.position.x + 20, r.position.y + r.size.y * 0.36 + k * 36.0, r.size.x - 40, 36, lines[k], 28 if big else 22, UiKit.DIM, false, UiKit.CENTER)
		if blind != "" and big and not i.is_empty() and str(i.told.get("text", "")) != "": var y := r.position.y + r.size.y * 0.36 + lines.size() * 36.0 + 10.0; for q in UiKit.wrap("%s: “%s”" % [name_of(i.told.who), i.told.text], r.size.x - 60, 26).slice(0, 3): put(r.position.x + 30, y, r.size.x - 60, 34, q, 26, UiKit.TEXT, false, UiKit.CENTER); y += 34.0
	var bh := 44.0 if big else 32.0; var q := Rect2(r.position.x, r.end.y - bh, r.size.x, bh); draw_rect(q, UiKit.fade(UiKit.BG, 0.72))
	if not i.is_empty(): square(Vector2(q.position.x + bh * 0.5 + 6, q.get_center().y), i, maxf(26.0, bh - 10.0))
	else: put(q.position.x + 6, q.position.y, bh, bh, str(n), int(bh * 0.6), UiKit.DIM, true, UiKit.CENTER)
	fit(q.position.x + bh + 14, q.position.y, q.size.x - bh - 20, bh, t, 28 if big else 21, UiKit.ON, big)
	if hand.camera.picture != n and touch(r, func() -> void: hand.take("camera", n)): draw_rect(r.grow(-1), UiKit.TEXT, false, 2.0)
func _title(i: Dictionary) -> String: return i.where if i.where != "" else i.title
func _room(place: String) -> String: return {"level:B": "in the plant hall", "level:G": "on the ground floor", "level:8": "on level 8"}.get(place, "there")
## From where an incident can be seen: {} not at all, {name} one of the fixed cameras, {from, at, fov}
func spot(i: Dictionary) -> Dictionary:
	if i.place in ["level:10", "level:11"]: return {"name": "equipment"}
	if BossWorld.level(i.place) != 99: return {}
	var a: Aircraft = Sim.by_id(int(i.ref.get("ac_id", 0))) if int(i.ref.get("ac_id", 0)) != 0 else null; var at: Vector3 = a.pos if a != null and (i._k.src == "plane" or a.on_ground) else (i.pos if i.pos != Vector3.ZERO else b.place_pos(i.place))
	if i.place == "out" and a == null: return {}
	if a != null and not a.on_ground: return {"from": TowerCameras.SPOTS.follow[0], "at": at, "fov": clampf(rad_to_deg(atan2(float(AircraftTypes.get_type(a.type).len) * 2.4, at.distance_to(TowerCameras.SPOTS.follow[0]))), 1.6, 30.0)}
	var best := Vector3.ZERO; var d := INF
	for k: String in ["gates", "terminal", "runway_n", "runway_s", "west_end", "east_end", "roof"]: var p: Vector3 = TowerCameras.SPOTS[k][0]; var e := p.distance_to(at) * (0.6 if k == "roof" else 1.0) + (400.0 if p.distance_to(at) < 60.0 else 0.0); if e < d: d = e; best = p
	return {"from": best, "at": at + Vector3(0, 2, 0), "fov": clampf(rad_to_deg(2.0 * atan2(55.0, best.distance_to(at))), 3.0, 55.0)}
