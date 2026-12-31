extends RefCounted
## The twelve screens of the boss desk as flat pictures, with a running brain behind them and planes that are only clocks (boss_rig_test, light). Checks every one of them for text that
## is cut off, overlaps or leaves the glass, and that none of them is still without a picture of its own.
## --pages=all: every page of every screen, with every incident, person, plane and machine chosen once, in three moments of the evening and one with a large emergency (--moments=1 for one)
##   --only=incidents,people --out=/dir --min=25 --boss_level=normal --boss_bot=trust --pick=1 --page=trust --weather=storm --hour=17 --off (nobody on duty)
const Rig := preload("res://tests/boss_rig_test.gd")
const ALL := ["incidents", "people", "gates", "systems", "phone", "bar_l", "bar", "bar_r", "sky", "camera", "airport", "next"]
var a := {}; var lines := {}; var fails := []; var tree: SceneTree
func _heard(ci: CanvasItem, p: Vector2, w: float, fs: int, s: String, full: String) -> void:
	var k := ci.get_instance_id(); if not lines.has(k): lines[k] = []
	lines[k].append([Rect2(p.x, p.y - fs * 0.74, w, fs * 0.78), s, full, fs])
func _lose(p: Control, full: String, left: String) -> void: var t := "%s loses words: “%s” is only “%s”" % [str((p.get_script() as Script).resource_path).get_file().get_basename(), full, left]; if not fails.has(t): fails.append(t)
func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var rig := Rig.new(); var c := {"boss_level": a.get("boss_level", "normal"), "weather": a.get("weather", "fair"), "hour": float(a.get("hour", 16.5)), "seed": int(a.get("seed", 7))}; if a.has("boss_bot"): c.boss_bot = a.boss_bot
	var br := await rig.start(c); rig.go(float(a.get("min", 25)) * 60.0); if not a.has("off"): BossMode.brain = br
	if a.has("call"):      # --call=gate,wait,fuel: an airline is on the telephone; --rings: he has not answered yet; --fit=2: the third gate that fits is chosen; --give: and given
		br.decisions.clear(); br.phones._wait.clear(); br.phones._next = 1e9; BossMode.brain = null; var c_ := {}
		for k in 60:
			c_ = br.phones.air.ring(a.call); if not c_.is_empty(): break
			rig.go(30.0); br.decisions.clear()
		BossMode.brain = br
		if c_.is_empty(): fails.append("nobody rings: " + a.call)
		elif not a.has("rings"): br.phones.pick_up(c_.id)
	if a.has("speak"):      # --speak=ingrid:how,...: he has talked to them
		for t: String in a.speak.split(","): br.talk.speak(t.get_slice(":", 0), t.get_slice(":", 1)); rig.go(20.0)
	if a.get("pages", "") == "all": await _every(br, rig)
	elif a.has("pages"): await _pages(br)
	else: await _look(a.get("tag", ""))
	BossMode.brain = null; rig.stop(); return fails
## The pages of the menu that belong to boss mode, on an empty background: --pages=title,boss,pause,home
func _pages(br: BossBrain) -> void:
	BossMode.brain = null; var m: Node = load("res://ui/main_menu.gd").new(); tree.root.add_child(m); for i in 3: await tree.process_frame
	for n: String in ("title,boss,pause,home" if a.pages == "1" else a.pages).split(","):
		if n in ["pause", "home"]: BossMode.brain = br; Game.free.file = BossMode.PATH; Sim.cfg = br.cfg.merged({"endless": true, "day": Almanac.start_day("autumn")}, true); Game.config = Sim.cfg; Game.state = Game.State.PAUSED
		m.show_page(n); for i in 3: await tree.process_frame
		UiKit.spy = _heard; lines.clear(); for x: Node in m.page.find_children("*", "Control", true, false): x.queue_redraw()
		for i in 30: await tree.process_frame
		UiKit.spy = Callable(); var l := []; for k: int in lines: l.append_array(lines[k])
		print("  %s: %d words and lines" % [n, l.size()])
		for q: Array in l: if q[1] != q[2]: fails.append("%s: “%s” is cut to “%s”" % [n, q[2], q[1]])
		if a.has("out"): await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/page_%s.png" % [a.out, n])
	m.queue_free(); Game.free.file = ""
## The Channels page: --front=GND the channel in front, --way=whisper how he speaks there, --listen=TWR,ramp what else he hears
func _channel(c: BossChannels, k: String, v: String) -> void:
	if k == "front": c.take(v)
	elif k == "way": c.way[c.front] = v
	elif k == "listen": for id in v.split(","): c.listen(id, true)
func _look(tag: String) -> void:
	var boxes := _boxes()
	for x: Array in boxes:
		var p: Control = x[2]; if not p is BossPanel: continue
		if a.has("pick"): var l: Array = p.b.incidents.open(); if not l.is_empty(): p.hand.take("incident", l[mini(int(a.pick), l.size() - 1)].id)
		for k in ["incidents_page", "incidents_show", "log_show", "people_page", "gates_page", "systems_page", "talk_page"]: if a.has(k): p.hand.set(k, a[k])
		if a.has("airport_show"): p.hand.airport.show = a.airport_show
		if a.has("person"): p.hand.person = a.person
		for k in ["front", "way", "listen"]: if a.has(k): _channel(p.b.channels, k, a[k])
	for i in 40: await tree.process_frame
	if a.has("fit"):
		var g: Array = boxes.filter(func(x: Array) -> bool: return x[0] == "gates"); var on: Dictionary = g[0][2].b.phones.air.on_line(); var l: Array = g[0][2].b.phones.air.fits(on.ref); g[0][2].hand.take("stand", l[mini(int(a.fit), l.size() - 1)])
		if a.has("give"): g[0][2]._call = on; g[0][2]._give(on.q)
		for i in 40: await tree.process_frame
	await _check(boxes, tag); for x in boxes: x[1].queue_free()
func _boxes() -> Array:
	var boxes := []
	for n: String in (a.only.split(",") if a.has("only") else ALL):
		var id := "boss_" + n; var d: Dictionary = PanelRegistry.P[id]
		if not ResourceLoader.exists(d.script): fails.append("%s has no picture yet" % id); continue
		var v := SubViewport.new(); v.size = Vector2i(int(d.res.x * float(a.get("wide", 1.0))), d.res.y); v.disable_3d = true; v.msaa_2d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(v); var p := PanelScreen.make_content(id); v.add_child(p); if a.has("wide"): p.set_deferred("size", Vector2(v.size))
		boxes.append([n, v, p])
	return boxes
func _check(boxes: Array, tag: String) -> void:
	UiKit.spy = _heard; BossPanel.lost = _lose; lines.clear(); for x in boxes: x[2].queue_redraw()
	await tree.process_frame; await tree.process_frame; UiKit.spy = Callable(); BossPanel.lost = Callable()
	for x in boxes:
		var l: Array = lines.get(x[2].get_instance_id(), []); var glass := Rect2(Vector2.ZERO, x[1].size).grow(1.0); var bad := []; var seen := {}
		if l.is_empty(): bad.append("%s: nothing is written on it" % x[0])
		for q: Array in l: seen["%s %s" % [q[0], q[1]]] = q      # some are drawn twice while we listen
		l = seen.values()
		for q: Array in l:
			if not glass.encloses(q[0]): bad.append("%s: “%s” leaves the glass at %s" % [x[0], q[1], q[0].position])
			if q[1] != q[2]: bad.append("%s: “%s” is cut to “%s”" % [x[0], q[2], q[1]])
			if q[3] < 19: bad.append("%s: “%s” is only %d high" % [x[0], q[1], q[3]])
		for i in l.size(): for j in range(i + 1, l.size()): if l[i][0].grow(-2.0).intersects(l[j][0].grow(-2.0)) and l[i][1] != l[j][1]: bad.append("%s: “%s” over “%s”" % [x[0], l[j][1], l[i][1]])
		if x[2] is BossPanel and x[2].now_line.size.x > 0.0:      # the line of the present time goes through no word
			for q: Array in l: if x[2].now_line.intersects(q[0]) and not x[2].now_cut.any(func(c: Rect2) -> bool: return c.intersects(q[0])): bad.append("%s: the present time runs through “%s”" % [x[0], q[1]])
		if x[0] == "airport" and x[2] is BossPanel:      # no name on a runway, none on another
			var rs: Dictionary = x[2]._labels.rects; for k: Variant in rs: for q: Rect2 in x[2].runs: if q.intersects(rs[k]): bad.append("airport: the name of %s lies on a runway" % k)
			var ks := rs.keys(); for n in ks.size(): for m in range(n + 1, ks.size()): if (rs[ks[n]] as Rect2).intersects(rs[ks[m]]): bad.append("airport: %s lies on %s" % [ks[n], ks[m]])
		for t: String in bad: if not fails.has(t): fails.append(t)
		if a.has("out"): await RenderingServer.frame_post_draw; x[1].get_texture().get_image().save_png("%s/%s%s.png" % [a.out, x[0], tag])

## Every page, one after the other. Which word is lost where, is told once
func _every(br: BossBrain, rig: Object) -> void:
	var moments: Array = [0.0, 20.0, 45.0].slice(0, int(a.get("moments", 3))); a.erase("out"); var h: BossHand = null; var n := 0
	for m: Variant in moments + ["big"]:
		if m is float: if m > 0.0: BossMode.brain = null; rig.go((m - (20.0 if m > 20.0 else 0.0)) * 60.0); BossMode.brain = br
		else:
			for k: String in ["tower_fire", "big_spill", "skid", "lone_bag"]: if br.incidents.can(k): br.incidents.start(k); break
			BossMode.brain = null; rig.go(240.0); BossMode.brain = br
		var boxes := _boxes(); var by := {}; for x: Array in boxes: by[x[0]] = x; if x[2] is BossPanel: h = x[2].hand
		for i in 4: await tree.process_frame
		await _check(boxes, ""); n += 1
		var plan := [["incidents,camera,airport,next", br.incidents.open().map(func(i: Dictionary) -> Callable: return func() -> void: h.incidents_page = "open"; h.take("incident", i.id))],
			["incidents", ["mine", "quiet", "aside"].map(func(v: String) -> Callable: return func() -> void: h.incidents_show = v) + [func() -> void: h.incidents_show = "all"; h.incidents_page = "over"] + ["all", "one", "orders", "calls", "machines", "runways", "ramp", "people"].map(func(v: String) -> Callable: return func() -> void: h.incidents_page = "log"; h.log_show = v)],
			["incidents", br.decisions.map(func(d: Dictionary) -> Callable: return func() -> void: h.incidents_page = "open"; h.take("question", d.id))],
			["people", ["now", "shifts", "trust"].map(func(v: String) -> Callable: return func() -> void: h.people_page = v)], ["people,phone", br.staff.p.keys().map(func(id: String) -> Callable: return func() -> void: h.people_page = "now"; h.talk_page = "talk"; h.person = id)],
			["phone", ["channels", "calls", "agreed", "all"].map(func(v: String) -> Callable: return func() -> void: h.talk_page = v)], ["phone", br.desk.channels().map(func(c: Dictionary) -> Callable: return func() -> void: h.talk_page = "all"; h.channel = c.id)], ["phone", BossChannels.LIST.keys().map(func(c: String) -> Callable: return func() -> void: h.talk_page = "channels"; br.channels.take(str(c)))],
			["airport", ["teams", "all", "lights", "surface"].map(func(v: String) -> Callable: return func() -> void: h.airport.show = v)], ["next", [3, 6, 12].map(func(v: int) -> Callable: return func() -> void: h.hours = v)], ["sky", [60, 30].map(func(v: int) -> Callable: return func() -> void: h.sky.range = v)], ["camera", [1, 2, 3, 4, 5, 6].map(func(v: int) -> Callable: return func() -> void: h.take("camera", v))]]
		for g: String in ["terminal", "cargo", "remote"]:
			h.gates_page = g; h.plane = ""; h.stand = ""; var ks: Array = h.planes(); plan.append(["gates", ks.map(func(k: String) -> Callable: return func() -> void: h.gates_page = g; h.take("plane", k))]); plan.append(["gates", ks.slice(0, 6).map(func(k: String) -> Callable: return func() -> void: h.gates_page = g; h.take("plane", k); var st := h.stands(); h.stand = st[-1] if not st.is_empty() else "")])
		for g: String in BossHand.GROUPS: h.systems_page = g; h._kept.clear(); plan.append(["systems", h.systems().map(func(s: String) -> Callable: return func() -> void: h.systems_page = g; h.take("system", s))])
		h.hours = 12; plan.append(["next", h.bars().map(func(q: Variant) -> Callable: return func() -> void: h.take("bar", q))])
		for q: Array in plan:
			var some: Array = Array(q[0].split(",")).filter(func(k: String) -> bool: return by.has(k)).map(func(k: String) -> Array: return by[k]); if some.is_empty(): continue
			for f: Callable in q[1]: f.call(); h._kept.clear(); await _check(some, ""); n += 1
		if m is String and by.has("airport"):      # why a runway is closed: every reason there is fits under its number
			var was: Dictionary = Sim.closed_runways.duplicate(); h.airport.show = "teams"
			for t: String in BossKinds.K.values().filter(func(d: Dictionary) -> bool: return d.get("place", "") == "runway").map(func(d: Dictionary) -> String: return d.t): Sim.closed_runways["09L/27R"] = t; await _check([by.airport], ""); n += 1
			Sim.closed_runways.assign(was)
		if m is String: n += await _meaning(br, by, h, rig)
		for x in boxes: x[1].queue_free()
		await tree.process_frame; h.forget(); h.incidents_page = "open"; h.incidents_show = "all"; h.log_show = "all"
	print("  %d pages looked at" % n)
func _says(x: Array) -> Array: return lines.get(x[2].get_instance_id(), []).map(func(q: Array) -> String: return q[1])
## Moments that seldom come together: many bars in one lane, incidents that no camera sees, machines without electricity. The word and its colour say what is so
func _meaning(br: BossBrain, by: Dictionary, h: BossHand, rig: Object) -> int:
	var n := 0; var was: Dictionary = Sim.closed_runways.duplicate(); var why := ["Ops 1 is on it", "The electrician is on it", "The snow team is on it", "Water stands on the runway", "A plane stopped beyond the end of the runway", "closed by the tower"]
	if by.has("next"):
		var r := RandomNumberGenerator.new(); r.seed = 5; h._kept.clear()
		for k in 18:
			for id: String in br.staff.p: br.staff.p[id].tired = r.randf_range(15.0, 72.0)
			Sim.closed_runways.clear(); for p: String in Airport.PAIRS: if r.randf() < 0.7: Sim.closed_runways[p] = why[r.randi() % why.size()]; br.runways.until[p] = br.time + r.randf_range(-600.0, 5000.0)
			h.hours = [3, 6, 12][k % 3]; await _check([by.next], ""); n += 1
			for t: String in _says(by.next): if "ops 1" in t or "Electrician is" in t or "Snow team is" in t: fails.append("next: nobody writes it like that: “%s”" % t)
		Sim.closed_runways.assign(was)
	if by.has("camera"):
		var l: Array = br.incidents.open(); var at: Array = l.map(func(i: Dictionary) -> String: return i.place); for i: Dictionary in l: i.place = "level:B"
		h.camera.follow = true; for k in range(1, 7): h.take("camera", k); await _check([by.camera], ""); n += 1; var t: Array = _says(by.camera); ok(not "No camera" in " ".join(PackedStringArray(t)) and by.camera[2].FIXED.filter(func(f: Array) -> bool: return t.any(func(s: String) -> bool: return s.begins_with(f[1]))).size() >= 4, "camera: with number %d there is an empty picture: %s" % [k, t])
		for k in l.size(): l[k].place = at[k]
	if by.has("people"):      # one of a thing is no plural
		var q0: Dictionary = br.w._q; h.people_page = "shifts"; h._kept.clear(); br.w._q = {"TWR": {"planes": 1, "waiting": 1, "wait": 10.0, "cs": []}}; await _check([by.people], ""); n += 1; _one("people", _says(by.people)); br.w._q = q0
		var r_: String = BossTrust.RIGHTS.keys()[0]; var u0: int = br.trust.used.get(r_, 0); br.trust.used[r_] = 1; h.people_page = "trust"; h.person = BossTrust.RIGHTS[r_][0]; h._kept.clear(); await _check([by.people], ""); n += 1; _one("people", _says(by.people)); br.trust.used[r_] = u0
	if by.has("next"): var sl: Array = br.upkeep.slots.duplicate(); br.upkeep.slots = [{"id": 1, "machine": "lifts", "name": "Lift", "t0": br.time + 600.0, "t1": br.time + 1200.0, "who": "olav", "state": "planned", "closes": "", "late": false}]; await _check([by.next], ""); n += 1; _one("next", _says(by.next)); br.upkeep.slots = sl
	if by.has("airport"):
		var ac: Aircraft = Sim.aircraft[0]; var keep := [ac.phase, ac.on_ground, ac.approach_runway, ac.pos, ac.assigned_runway]; ac.phase = Aircraft.Phase.ARRIVAL; ac.on_ground = false; ac.approach_runway = Sim.rwy_config.arr[0]; ac.assigned_runway = ac.approach_runway; ac.pos = Vector3(0, 100, 0)
		var shut: Dictionary = Sim.closed_runways.duplicate(); Sim.closed_runways.clear(); var others: Array = Sim.aircraft.duplicate(); Sim.aircraft.assign([ac])
		for d: float in [0.3, 1.0, 1.4, 4.0]:
			var x: float = Airport.rwy_local(ac.approach_runway, ac.pos).x; ac.pos += _along(ac, -d * Units.M_PER_NM - x); await _check([by.airport], ""); n += 1; _one("airport", _says(by.airport)); var t: Array = _says(by.airport).filter(func(s: String) -> bool: return s.begins_with("Next one"))
			ok(t.size() == 1 and not "0 miles" in t[0] and ("4 miles" in t[0]) == (d == 4.0), "airport: a plane is %.1f miles out, and it says %s" % [d, t])
		Sim.aircraft.assign(others); Sim.closed_runways.assign(shut); ac.phase = keep[0]; ac.on_ground = keep[1]; ac.approach_runway = keep[2]; ac.pos = keep[3]; ac.assigned_runway = keep[4]
	for id: String in BossSystems.S: ok(br.systems.without(id).length() > 20, "systems: nobody says what is missing without %s" % id)
	if by.has("systems") and br.w.bld != null and br.w.works != null:
		var d: Building = br.w.bld; d.set_breaker("rack_c", false); d.rack_temp = 43.0; for s: Dictionary in br.w.works.power.strings: s.health = 1.0; s.on = true
		br.w.works.power.strings[1].on = false; rig.works.step(1.0); br.systems._at = -9.0; h._kept.clear(); h.systems_page = "all"; await _check([by.systems], ""); n += 1; var t: Array = _says(by.systems)
		ok("2 of 3" in t and "43 °C" in t and ("3 of 4 work" in t or d.on_battery()), "systems: a rack and a battery string are off, and the picture says %s" % [t.slice(0, 40)])
		ok(br.systems.one("computers").state == "watch" and br.systems.one("cooling_unit").state == "bad" and br.systems.one("batteries").state in ["watch", "bad"], "systems: the colours: %s" % [["computers", "cooling_unit", "batteries"].map(func(s: String) -> String: return br.systems.one(s).state)])
	return n
func _one(k: String, l: Array) -> void: var r := RegEx.create_from_string("(^|[^0-9.])1 (planes|jobs|times|miles)"); for t: String in l: ok(r.search(t) == null, "%s: “%s”" % [k, t])
## So far along the approach
func _along(ac: Aircraft, m: float) -> Vector3: var o := Airport.rwy_local(ac.approach_runway, ac.pos); var e := Airport.rwy_local(ac.approach_runway, ac.pos + Vector3(1, 0, 0)); var z := Airport.rwy_local(ac.approach_runway, ac.pos + Vector3(0, 0, 1)); return Vector3(e.x - o.x, 0, z.x - o.x) * m
func ok(c: bool, t: String) -> void: if not c and not fails.has(t): fails.append(t)
