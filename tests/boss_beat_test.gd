extends RefCounted
## The beat of the evening with a boss (boss/brain.gd): the look at all machines, every 10 seconds, never shares a tick with the work of the second or of the 5 seconds, and nothing falls behind.
##   --beat_cost=600     how long the ticks take, by what was due in them (s of the evening with the whole simulation; for measuring, not a test)
const Rig := preload("res://tests/boss_rig_test.gd")
var f := []
func ok(c: bool, t: String) -> void: if not c: f.append(t)
func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var cost := 0.0
	for a in OS.get_cmdline_user_args(): if a.begins_with("--beat_cost="): cost = float(a.trim_prefix("--beat_cost="))
	if cost > 0.0: await _cost(cost); return f
	var r := Rig.new(); var b: BossBrain = await r.start({"boss_level": "normal"}); r.go(120.0); _beat(b, r, "on a quiet evening", 0.5, 240); _all(b, r)
	_emergency(b); ok(b.ops.any(), "no emergency began"); _beat(b, r, "in an emergency", 0.5, 240); _beat(b, r, "on a slow computer", 0.7, 240); r.stop(); return f
## The first kind that has a story and can begin now
func _emergency(b: BossBrain) -> void:
	for k: String in BossKinds.K:
		if b.ops.any(): return
		if BossOps.has(k) and b.incidents.real.can(k): b.incidents.start(k)

## One tick after the other, and what was done in each: a clock that has been put back to nought has just struck
func _beat(b: BossBrain, r: RefCounted, what: String, dt: float, n: int) -> void:
	var c := {"second": 0, "five": 0, "ten": 0, "machines": 0}; var both := {}; var late := 0; var due := -1
	for i in n:
		var h: Array = b.systems._hist.mains; var seen := h.duplicate(); if h.size() > 50: h.resize(20); seen = h.duplicate()
		r._planes(dt); b.tick(dt); var did := []
		if b._sec == 0.0: did.append("second")
		if b._five == 0.0: did.append("five")
		if b._ten == 0.0: did.append("ten"); due = i
		if h.size() != seen.size(): did.append("machines"); late = maxi(late, i - due)
		for k: String in did: c[k] += 1
		if did.size() > 1: var t := " + ".join(PackedStringArray(did)); both[t] = both.get(t, 0) + 1
	print("  %s: %s, in one tick %s" % [what, c, both]); var s := n * dt
	for t: String in both: if "machines" in t and ("second" in t or "five" in t): f.append("%s: %s fall into the same tick, %d times" % [what, t, both[t]])
	var often := func(t: float, more := 0) -> int: return int(s / (dt * (ceili(t / dt) + more))) - 1      # a clock strikes in the first tick after its time, as it always did
	ok(c.second >= often.call(1.0), "%s: only %d seconds in %.0f s" % [what, c.second, s]); ok(c.five >= often.call(5.0), "%s: the work of 5 seconds only %d times in %.0f s" % [what, c.five, s])
	ok(c.ten >= often.call(10.0), "%s: the work of 10 seconds only %d times in %.0f s" % [what, c.ten, s]); ok(absi(c.machines - c.ten) <= 1 and late <= 3, "%s: the machines are looked at %d times instead of %d, and up to %d ticks late" % [what, c.machines, c.ten, late])

## Fast time, a second and more at once: all of it in every tick, as before
func _all(b: BossBrain, r: RefCounted) -> void:
	for i in 12: r._planes(1.0); b.tick(1.0)
	b._sec = 0.0; b._five = 0.0; b._ten = 0.0; var n := {"_sec": 0, "_five": 0, "_ten": 0}; for id: String in b.systems._hist: b.systems._hist[id].clear()
	for i in 100:
		r._planes(1.0); b.tick(1.0); ok(b.get("_look") != true, "in fast time the look at the machines waits for the next tick")
		for k: String in n: n[k] += int(float(b.get(k)) == 0.0)
	ok(n == {"_sec": 100, "_five": 20, "_ten": 10}, "in fast time something falls behind: %s" % n); ok(b.systems._hist.mains.size() == 10, "in fast time the machines are looked at %d times instead of 10" % b.systems._hist.mains.size())

func _cost(s: float) -> void:
	var r := Rig.new(); var b: BossBrain = await r.start({"seed": 103, "boss_level": "hard", "boss_bot": "trust", "hour": 16.5}, false); r.go(600.0); var v := {}; var all := []; var longest := []
	while Sim.time < 600.0 + s:
		for k in 5: Sim.step(0.1); r.air.advance(0.1); r.works.step(0.1); r.bld.step(0.1); r.up.step(0.1)
		for id: String in b.systems._hist: if b.systems._hist[id].size() > 50: b.systems._hist[id].resize(20)
		var seen: int = b.systems._hist.mains.size(); var t := Time.get_ticks_usec(); b.tick(0.5); t = Time.get_ticks_usec() - t; var k := ("emergency " if b.ops.any() else "") + ("machines " if b.systems._hist.mains.size() != seen else "") + ("10s " if b._ten == 0.0 else "") + ("5s " if b._five == 0.0 else "") + ("1s" if b._sec == 0.0 else ""); v.get_or_add(k, []).append(t); all.append(t); longest.append([t / 1000.0, k, snappedf(b.time, 0.5)])
	for k: String in v: v[k].sort(); print("   %-26s %4d ticks: smallest %.2f middle %.2f 95 %% %.2f worst %.2f ms" % [k, v[k].size(), v[k][0] / 1000.0, v[k][v[k].size() / 2] / 1000.0, v[k][int(v[k].size() * 0.95)] / 1000.0, v[k][-1] / 1000.0])
	all.sort(); longest.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0]); print("   all: middle %.2f 95 %% %.2f 99 %% %.2f ms; longest %s" % [all[all.size() / 2] / 1000.0, all[int(all.size() * 0.95)] / 1000.0, all[int(all.size() * 0.99)] / 1000.0, longest.slice(0, 8)]); r.stop()
