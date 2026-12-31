extends RefCounted
## The large emergencies of boss mode (boss/ops/): every one played well, slowly and not at all, with several seeds, once saved and loaded in the middle. Each has to come to an end, without errors, and no two evenings may tell the same story.
##   --ops_kinds=engine_fail,gear_stuck   --ops_ways=well,slow,none   --ops_seeds=3   --ops_story (print them)   --ops_real (the whole simulation instead of the light one)   --ops_first=1
const Rig := preload("res://tests/boss_rig_test.gd")
const SCENES := ["engine_fail", "smoke_cabin", "gear_stuck", "skid", "two_sick", "tower_fire", "big_spill", "lone_bag", "intruder", "blackout", "deaf", "big_storm"]
const MOST := {"well": 2400.0, "slow": 2700.0, "none": 3000.0}

func _arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return d
func _quiet(b: BossBrain) -> void: b.director._next = 1e9; b.director._large = 1e9; b.director._story = 1e9; b.phones._next = 1e9; b.lv = b.lv.duplicate(); b.lv.chain = 0.0

func play(kind: String, way: String, n: int, light: bool, story: bool, kept: bool) -> Dictionary:
	var rig := Rig.new(); var cfg := {"seed": 40 + n * 7 + kind.length(), "hour": [16.5, 20.5, 9.0, 23.0][n % 4], "weather": ["fair", "rain", "fair", "storm"][(n + kind.length()) % 4]}; await rig.start(cfg, light)
	var b := rig.b; _quiet(b); rig.go(240.0 if light else 420.0); var t0 := b.time; var i := {}
	for k in 60:
		if light and kind == "engine_fail": for a: Aircraft in Sim.aircraft: if a.phase == Aircraft.Phase.CLIMB: a.pos.y = 700.0
		if b.incidents.can(kind): i = b.incidents.start(kind, _ref(kind))
		if not i.is_empty(): break
		rig.go(10.0)
	if i.is_empty(): rig.stop(); return {"fail": "%s could not start" % kind}
	if light and kind == "engine_fail": var a := Sim.by_id(i.ref.ac_id); a.tags.left = 330.0; a.tags.total = 330.0; a.tags.from = a.pos
	t0 = b.time; var next := 12.0; var done := false; var fail := ""; var id: int = i.id; var orders := 0; var stuck := 0.0; var last := ""
	while b.time - t0 < MOST[way]:
		rig.step(); if i.state == "closed": done = true; break
		var op := b.ops.of(i); if op == null: fail = "has no story"; break
		var s: String = str(op.d.phase) + str(op.d.used.size()) + str(op.d.facts.size()) + str(i.story.size()); if s != last: last = s; stuck = b.time
		if b.time - stuck > 700.0: fail = "%s %s %d: nothing happens any more, phase %s, still there %s, due %s, flags %s, can %s" % [kind, way, n, op.d.phase, op.d.people, op.d.due.map(func(x: Dictionary) -> String: return x.what), op.d.flags, op.said.keys().filter(func(o: String) -> bool: return op.can(o) == "")]; break
		if kept and b.time - t0 > 380.0:
			kept = false; var json := JSON.stringify(BossMemory.of(b)); var data: Variant = JSON.parse_string(json); var facts: int = op.d.facts.size(); var lines: int = i.story.size(); var time := Sim.time; rig.stop(); await rig.start(cfg, light); rig.go(30.0); b = rig.b; _quiet(b); BossMemory.into(b, data); _quiet(b)
			var l: Array = b.incidents.list.filter(func(o: Dictionary) -> bool: return o.kind == kind); if l.is_empty(): fail = "%s %s: gone after loading" % [kind, way]; break
			i = l[0]; if b.ops.of(i) == null or b.ops.of(i).d.facts.size() != facts or i.story.size() < lines: fail = "%s %s: has forgotten something after loading: %d facts, %d lines" % [kind, way, b.ops.of(i).d.facts.size() if b.ops.of(i) != null else -1, i.story.size()]; break
			t0 = b.time - 380.0; stuck = b.time; if story: b.incidents._tell(i, "", "----- saved and loaded -----"); time = time
		if way == "none" or b.time - t0 < next: continue
		next += 13.0 if way == "well" else 85.0; var skill := 1.0 if way == "well" else 0.75
		if not i.asks.is_empty(): var q: Dictionary = i.asks[0]; var o: String = op.best(q.id); b.ops.answer(i, q.id, o if o != "" and (b.rng.randf() < skill) else q.opts[b.rng.randi() % q.opts.size()][0]); orders += 1; continue
		var o := op.next(skill); if o != "": b.incidents.order(i.id, o, true); orders += 1
	var min_ := (b.time - t0) / 60.0; if not done and fail == "": fail = "%s %s %d: not over after %d minutes, phase %s, flags %s" % [kind, way, n, int(min_), b.ops.of(i).d.phase if b.ops.of(i) != null else "", b.ops.of(i).d.flags if b.ops.of(i) != null else {}]
	if story:
		print("\n=== %s, %s, seed %d   %s, %s   ends after %.1f minutes, %d orders, %s ===" % [kind, way, n, Sim.wx.precip if Sim.wx.precip != "" else "dry", b.clock(b.time), min_, orders, i.ending])
		for l: Dictionary in i.story: print("  %s  %-12s %s" % [l.clock, _who(b, l.who, i), l.text])
		var l := b.day.entries.filter(func(q: Dictionary) -> bool: return q.incident == i.id or q.t >= t0 and q.points > 0.0).map(func(q: Dictionary) -> String: return "%s %+.1f %s" % [q.figure, q.points, q.text]); print("  points  ", "; ".join(PackedStringArray(l)), "   learned ", b.ops.learned.keys())
	var text := "|".join(PackedStringArray(i.story.map(func(l: Dictionary) -> String: return l.text))); var out := {"fail": fail, "min": min_, "orders": orders, "ending": i.ending, "text": text, "fig": b.day.fig.duplicate(), "id": id}; rig.stop(); return out
func _who(b: BossBrain, w: String, i: Dictionary) -> String: return "" if w == "" else ("YOU" if w == "boss" else (i.ref.callsign if w == "captain" else (b.staff.name_of(w) if b.staff.p.has(w) else BossOps.name_of(w))))
func _ref(_kind: String) -> Dictionary: return {}

func run() -> Array:
	var fails := []; var kinds := _arg("ops_kinds", ",".join(PackedStringArray(SCENES))).split(","); var ways := _arg("ops_ways", "well,slow,none").split(","); var seeds := int(_arg("ops_seeds", "3")); var first := int(_arg("ops_first", "0")); var story := "--ops_story" in OS.get_cmdline_user_args(); var light := not "--ops_real" in OS.get_cmdline_user_args(); var keep := not "--ops_nokeep" in OS.get_cmdline_user_args()
	for kind: String in kinds:
		var texts := []; var row := []
		for way: String in ways:
			var m := []; var e := []
			for n in range(first, first + seeds):
				var r := await play(kind, way, n, light, story, keep and n % 3 == 1); if r.fail != "": fails.append(r.fail)
				if not r.has("text"): continue
				m.append(r.min); e.append("%s %.0f min, %d orders" % [r.ending, r.min, r.orders]); if texts.has(r.text): fails.append("%s: the same evening twice" % kind)
				texts.append(r.text)
			row.append("%s: %s" % [way, "; ".join(PackedStringArray(e))])
		print("%-14s %s" % [kind, "   ".join(PackedStringArray(row))])
	return fails
