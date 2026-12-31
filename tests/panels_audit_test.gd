extends RefCounted
## Every screen of the tower in the real, running game, in several situations: finds text that overlaps, is cut off, leaves the
## screen or is too small to read, and saves a picture of each screen (when there is a display).
##   --out=/dir   --states=calm,busy,picked,storm,fault,night   --only=asde_twr,strips_twr   --strict (small text is a failure too)
const STATES := {
	"calm": {"hour": 9.0, "weather": "fair", "traffic": 0.5}, "busy": {"hour": 17.0, "weather": "fair", "traffic": 1.0}, "picked": {"hour": 17.0, "weather": "fair", "traffic": 0.9},
	"storm": {"hour": 16.0, "weather": "storm", "traffic": 0.8}, "fault": {"hour": 13.0, "weather": "rain", "traffic": 0.7}, "night": {"hour": 22.5, "weather": "rain", "traffic": 0.6}}
const SMALL_MM := 2.6                    ## a capital smaller than this cannot be read from the chair
var tree: SceneTree; var lines := {}; var fails := []; var out := ""; var a := {}; var told := {}

func _heard(ci: CanvasItem, p: Vector2, w: float, fs: int, s: String, full: String) -> void:
	var f := Engine.get_process_frames(); var k := ci.get_instance_id()
	if not lines.has(k) or lines[k].frame != f: lines[k] = {"frame": f, "ci": ci, "l": []}
	var l: Array = lines[k].l; if l.size() > 1 and s == l[0][1] and fs == l[0][3] and (l[0][0] as Rect2).position.distance_to(Vector2(p.x, p.y - fs * 0.74)) < 60.0: l.clear()     # drawn a second time in the same frame: only the last picture counts
	lines[k].l.append([Rect2(p.x, p.y - fs * 0.74, w, fs * 0.78), s, full, fs])

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = a.get("out", ""); UiKit.spy = _heard
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,tower,systems,field,interior,startup,player")}
	RenderingServer.render_loop_enabled = false; tree.root.add_child(main); for i in 6: await tree.process_frame
	for st in a.get("states", ",".join(STATES.keys())).split(","): await _state(st)
	UiKit.spy = Callable(); RenderingServer.render_loop_enabled = true; main.queue_free(); await tree.process_frame
	return fails

func _state(st: String) -> void:
	var cfg: Dictionary = STATES[st].duplicate(); cfg.merge({"seed": 21, "events": false, "dynamic_weather": false, "minutes": 60.0, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	Game.start_shift(cfg); Sim.running = false
	for i in (600 if st == "calm" else 7200): Sim.step(0.1); Radio._process(0.1); if i % 400 == 0: await tree.process_frame
	Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit()
	for i in 700: Sim.step(0.1); Radio._process(0.1)
	var tr = null; for m in tree.root.find_children("*", "TowerSystems", true, false): tr = m.trouble
	if st == "storm": Sim.events.trigger("engine"); for i in 300: Sim.step(0.1); Radio._process(0.1)
	if st == "fault":
		Sim.events.trigger("debris")
		if tr: for k in ["power_cut", "server_hang", "radio_down"]: print("  trouble ", k, " ", tr.trigger(k))
		for i in 400: Sim.step(0.1); Radio._process(0.1); if i % 20 == 0: await tree.process_frame
	if st == "picked":
		for x: Aircraft in Sim.aircraft: if x.request != &"" and Game.is_player(x.controller): Game.select(x); break
	else: Game.select(null)
	var t := Game.tower; var ids: Array = a.only.split(",") if a.has("only") else t.panels.keys(); var pics := []
	for id in ids: # some screens rest while nobody looks at them; here all of them work, with every part (the map, the list, the card)
		for n: Node in [t.panels[id].content] + t.panels[id].content.find_children("*", "Control", true, false): if "_screen" in n: n._screen = null
	for i in 200: await tree.process_frame            # the labels of the radar glide to their places first
	for id in ids:
		var p: PanelScreen = t.panels[id]
		_redraw(p.content)
	for i in 40: await tree.process_frame      # names on the maps look for a new place every 0.4 s
	for id in ids: _check(st, id, t.panels[id])
	if out != "" and DisplayServer.get_name() != "headless":
		for id in ids: (t.panels[id] as PanelScreen).viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		RenderingServer.render_loop_enabled = true; for i in 4: await tree.process_frame
		await RenderingServer.frame_post_draw
		for id in ids: (t.panels[id] as PanelScreen).viewport.get_texture().get_image().save_png("%s/%s_%s.png" % [out, st, id])
		RenderingServer.render_loop_enabled = false
	print("state ", st, ": ", Sim.aircraft.size(), " aircraft, ", ids.size(), " screens")

func _redraw(n: Node) -> void:
	if n is CanvasItem: n.queue_redraw()
	for c in n.get_children(): _redraw(c)

func _all(n: Node, l: Array) -> void:
	if n is CanvasItem and not n.visible: return
	if n is CanvasItem: l.append(n)
	for c in n.get_children(): _all(c, l)

func _check(st: String, id: String, p: PanelScreen) -> void:
	var items := []; _all(p.content, items); var got := []; var full := Rect2(Vector2.ZERO, p.res); var mm := p.size_m.y / p.res.y * 1000.0; var small := {}
	var card: Control = p.content.answer if p.content.has_method("card_rect") and p.content.card_rect().has_area() else null; var under: Rect2 = p.content.card_rect() if card != null else Rect2()
	for ci: CanvasItem in items:
		var xf := ci.get_global_transform(); var clip := full; var scrolls := false; var q: Node = ci
		while q is CanvasItem:
			if q is Control and (q.clip_contents or q is ScrollContainer): clip = clip.intersection(q.get_global_rect()); scrolls = scrolls or q is ScrollContainer or q != ci
			q = q.get_parent()
		if lines.has(ci.get_instance_id()):
			for l in lines[ci.get_instance_id()].l: if card == null or ci == card or card.is_ancestor_of(ci) or not under.has_point((xf * (l[0] as Rect2)).get_center()): got.append([xf * (l[0] as Rect2), l[1], l[2], l[3] * xf.get_scale().y, clip, scrolls])
		elif (ci is Label or ci is Button) and ci.text != "":
			var f: Font = ci.get_theme_font("font"); var fs: int = ci.get_theme_font_size("font_size"); var w := f.get_string_size(ci.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x; var r: Rect2 = ci.get_global_rect()
			var trimmed: bool = (ci is Button or ci.autowrap_mode == TextServer.AUTOWRAP_OFF) and w > r.size.x + 2.0
			got.append([Rect2(r.get_center().x - minf(w, r.size.x) / 2, r.get_center().y - fs * 0.4, minf(w, r.size.x), fs * 0.78), ci.text, ci.text + ("…" if trimmed else ""), fs * xf.get_scale().y, clip, scrolls])
	for i in got.size():
		var g: Array = got[i]; var r: Rect2 = g[0]
		if g[1] != g[2]: _tell(st, id, "cut", '"%s" was "%s"' % [g[1], g[2]])
		if r.size.x <= 0.0 or r.size.y <= 0.0 or g[4].size.x <= 0.0 or g[4].size.y <= 0.0: continue
		if not (g[4] as Rect2).grow(2.0).encloses(r) and (g[4] as Rect2).intersects(r) and not g[5]: _tell(st, id, "outside", '"%s" at %s' % [g[1], r])
		if g[3] * 0.72 * mm < SMALL_MM and g[1].strip_edges().length() > 1: small[int(g[3])] = small.get(int(g[3]), 0) + 1; if small[int(g[3])] == 1: small["e%d" % int(g[3])] = g[1]
		for j in i:
			var h: Array = got[j]
			if h[1] == g[1] and (h[0] as Rect2).position.distance_to(r.position) < 30.0: continue       # the same words drawn twice: a shadow, or a label that moved on with its plane
			var c := _core(r).intersection(_core(h[0])).intersection(g[4]).intersection(h[4])
			if c.size.x > 2.0 and c.size.y > 2.0 and r.size.x > 6.0 and h[0].size.x > 6.0 and g[1].strip_edges() != "" and h[1].strip_edges() != "": _tell(st, id, "overlap", '"%s" and "%s" at %s' % [h[1], g[1], Vector2i(r.position)])
	for k in small: if k is int: _tell(st, id, "small", "%d px = %.1f mm capitals, %d times, like \"%s\"" % [k, k * 0.72 * mm, small[k], small["e%d" % k]])

## The middle of a line of text: small touches at the edges are not an overlap.
func _core(r: Rect2) -> Rect2:
	var m := Vector2(minf(1.5, r.size.x * 0.4), r.size.y * 0.12); return Rect2(r.position + m, r.size - m * 2.0)

func _tell(st: String, id: String, kind: String, what: String) -> void:
	var key := id + kind + what.get_slice(" at ", 0); if told.has(key): return
	told[key] = true; var line := "%s [%s] %s: %s" % [id, st, kind, what]
	if kind == "small" and not a.has("strict"): print("  note ", line)
	else: fails.append(line)
