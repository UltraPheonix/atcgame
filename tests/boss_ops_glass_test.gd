extends RefCounted
## The page of a serious emergency as a picture: starts one, plays it as well as the bots do for so many seconds, and looks at the screen (boss_glass_test says what is wrong with it).
##   --op=engine_fail   --at=150,420,900 (s after its beginning, one picture each)   --only=incidents,airport   --out=/dir   --skill=1 (0 = nobody says anything)   --weather=rain --hour=17 --seed=7   --log=1 (the second page)
const Rig := preload("res://tests/boss_rig_test.gd")
const Glass := preload("res://tests/boss_glass_test.gd")
func run() -> Array:
	var g := Glass.new(); g.tree = Engine.get_main_loop(); await g.tree.process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); g.a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var a: Dictionary = g.a; if not a.has("only"): a.only = "incidents,airport"
	var rig := Rig.new(); var b: BossBrain = await rig.start({"boss_level": a.get("boss_level", "normal"), "weather": a.get("weather", "rain"), "hour": float(a.get("hour", 17.0)), "seed": int(a.get("seed", 7)), "boss_bot": "trust"}); rig.go(float(a.get("min", 14)) * 60.0); BossMode.brain = b
	var kind: String = a.get("op", "smoke_cabin"); var i := {}; b.director._story = 1e9; b.director._large = 1e9
	for k in 90:
		if kind == "engine_fail": for x: Aircraft in Sim.aircraft: if x.phase == Aircraft.Phase.CLIMB: x.pos.y = 700.0
		if b.incidents.can(kind): i = b.incidents.start(kind); if not i.is_empty(): break
		rig.go(10.0)
	if i.is_empty(): rig.stop(); return ["%s could not start" % kind]
	if kind == "engine_fail": var x := Sim.by_id(i.ref.ac_id); x.tags.left = 330.0; x.tags.total = 330.0; x.tags.from = x.pos
	var t0 := b.time; var next := 12.0; var n := 0; var skill := float(a.get("skill", 1.0))
	for at: String in str(a.get("at", "150,420,900")).split(","):
		while b.time - t0 < float(at) and i.state != "closed":
			rig.step(); if skill <= 0.0 or b.time - t0 < next: continue
			next += 26.0; var op := b.ops.of(i); if op == null: break
			if not i.asks.is_empty() and b.time - i.asks[0].t > 25.0: b.ops.answer(i, i.asks[0].id, b.ops.best(i, i.asks[0]))
			elif i.asks.is_empty(): var o := op.next(skill); if o != "": b.incidents.order(i.id, o, true)
		n += 1; if i.state == "closed": g.fails.append("%s is over after %d s" % [kind, int(b.time - t0)]); break
		var h: BossHand = BossDeskTop.it.hand if is_instance_valid(BossDeskTop.it) and BossDeskTop.it.hand != null else BossPanel._spare
		if h == null: h = BossHand.new(null); BossPanel._spare = h
		h.take("incident", i.id); await g._look("_%s_%d" % [kind, n]); print("  %s after %s s: %d asks, %d facts, phase %s" % [kind, at, i.asks.size(), b.ops.of(i).d.facts.size(), b.ops.of(i).d.phase])
	BossMode.brain = null; rig.stop(); return g.fails
