extends RefCounted
## The page of a serious emergency as a picture: starts one, plays it as well as the bots do for so many seconds, and looks at the screen (boss_glass_test says what is wrong with it).
##   --op=engine_fail   --at=150,420,900 (s after its beginning, one picture each)   --only=incidents,airport   --out=/dir   --skill=1 (0 = nobody says anything)   --weather=rain --hour=17 --seed=7   --log=1 (the second page)
const Rig := preload("res://tests/boss_rig_test.gd")
const Glass := preload("res://tests/boss_glass_test.gd")
func run() -> Array:
	var g := Glass.new(); g.tree = Engine.get_main_loop(); await g.tree.process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); g.a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var a: Dictionary = g.a; if not a.has("only"): a.only = "incidents,airport"
	var kind: String = a.get("op", "smoke_cabin"); var left: Array = Array(str(a.get("at", "150,420,900")).split(",")); var ends := []
	for more in 4:      # one can be over sooner than the last picture, when it goes well: then the next evening has the pictures that are missing
		if not left.is_empty(): ends.append(await _play(g, a, kind, left, int(a.get("seed", 7)) + more))
	if not left.is_empty(): g.fails.append("%s: no picture after %s s in four evenings: %s" % [kind, ", ".join(left), ends])
	for e: String in ends: if e.begins_with("bad"): g.fails.append("%s ends badly, and he did everything right: %s" % [kind, e])
	return g.fails
func _play(g: Glass, a: Dictionary, kind: String, left: Array, seed_: int) -> String:
	var rig := Rig.new(); var b: BossBrain = await rig.start({"boss_level": a.get("boss_level", "normal"), "weather": a.get("weather", "rain"), "hour": float(a.get("hour", 17.0)), "seed": seed_, "boss_bot": "trust"}); rig.go(float(a.get("min", 14)) * 60.0); BossMode.brain = b
	var i := {}; b.director._story = 1e9; b.director._large = 1e9
	for k in 90:
		if kind == "engine_fail": for x: Aircraft in Sim.aircraft: if x.phase == Aircraft.Phase.CLIMB: x.pos.y = 700.0
		if b.incidents.can(kind): i = b.incidents.start(kind); if not i.is_empty(): break
		rig.go(10.0)
	if i.is_empty(): BossMode.brain = null; rig.stop(); return "could not start"
	if kind == "engine_fail": var x := Sim.by_id(i.ref.ac_id); x.tags.left = 330.0; x.tags.total = 330.0; x.tags.from = x.pos
	var t0 := b.time; var next := 12.0; var skill := float(a.get("skill", 1.0)); var o_ := b.ops.of(i)
	while not left.is_empty():
		var at: String = left[0]
		while b.time - t0 < float(at) and i.state != "closed":
			rig.step(); if skill <= 0.0 or b.time - t0 < next: continue
			next += 26.0; var op := b.ops.of(i); if op == null: break
			if not i.asks.is_empty() and b.time - i.asks[0].t > 25.0: b.ops.answer(i, i.asks[0].id, b.ops.best(i, i.asks[0]))
			elif i.asks.is_empty(): var o := op.next(skill); if o != "": b.incidents.order(i.id, o, true)
		if i.state == "closed": break
		var h: BossHand = BossDeskTop.it.hand if is_instance_valid(BossDeskTop.it) and BossDeskTop.it.hand != null else BossPanel._spare
		if h == null: h = BossHand.new(null); BossPanel._spare = h
		h.take("incident", i.id); await g._look("_%s_%s" % [kind, at]); print("  %s after %s s: %d asks, %d facts, phase %s" % [kind, at, i.asks.size(), o_.d.facts.size(), o_.d.phase]); left.pop_front()
	var end := "goes on" if i.state != "closed" else "%s after %d s: %s" % [str(i.ending), int(b.time - t0), i.outcome]
	print("  evening %d: %s" % [seed_, end]); BossMode.brain = null; rig.stop(); return end
