extends RefCounted
## Does the investigation find the true cause? Six accidents and near misses are staged in the real simulation, then variations that
## look alike but have another cause.
const S := preload("res://tests/inquiry_stage_test.gd")
const Finding := preload("res://inquiry/finding.gd")
const P := Aircraft.Phase
const TRIES := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6]
var out := []
var name_ := ""
var loud := true

func bad(t: String) -> void:
	out.append("%s: %s" % [name_, t])

func root_of(f: Dictionary) -> Dictionary:
	for c in f.chain: if c.root: return c
	return {}

func check(n: String, s: Dictionary, code: Variant, fault: String, root_word := "", kind := "") -> Dictionary:
	name_ = n
	if s.is_empty(): bad("nothing happened"); return {}
	if loud: print("  == " + n)
	var t0 := Time.get_ticks_usec()
	var f: Dictionary = Finding.make(s.record, s.event)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if loud: S.tell(s)
	if not f.code in (code if code is Array else [code]): bad("the finding is %s, not %s: %s" % [f.code, code, f.headline])
	if f.fault != fault: bad("blames %s, not %s %s" % [f.fault, fault, f.shares])
	if f.yours != (fault == "you") and f.shares.you < 0.3 and fault == "you": bad("the player is not told it was the player")
	if kind != "" and f.kind != kind: bad("was a %s, not a %s" % [f.kind, kind])
	if f.fault != "you" and fault != "you" and "and it was yours" in f.verdict: bad("the verdict blames the player")
	var r := root_of(f)
	if r.is_empty(): bad("no cause marked in the chain")
	elif root_word != "" and not root_word in r.text: bad("the marked cause is \"%s\"" % r.text)
	if f.chain.filter(func(c): return c.root).size() > 1: bad("more than one cause marked")
	if f.headline == "" or f.lesson == "" or f.prevent.is_empty() or f.saw.is_empty(): bad("the page would have holes")
	for i in range(1, f.chain.size()): if f.chain[i].t < f.chain[i - 1].t: bad("chain out of order")
	for c in f.chain: if c.t > f.t + 0.2: bad("chain goes past the accident")
	var sum := 0.0
	for k in f.shares: sum += f.shares[k]
	if absf(sum - 1.0) > 0.01: bad("shares add up to %.2f" % sum)
	if f.cost.money >= 0 or f.cost.reputation >= 0.0: bad("it costs nothing")
	var all: String = f.headline + f.verdict + f.lesson + " ".join(f.chain.map(func(c): return c.text + c.sub)) + " ".join(f.saw.map(func(c): return c.text)) + " ".join(f.prevent.map(func(c): return c.text))
	for w in ["<null>", "nan", "inf", "%s", "%d", "Null", "dead ", "killed", "victim"]: if w in all: bad("bad words: \"%s\"" % w)
	if ms > 400.0: bad("took %.0f ms" % ms)
	return f

func run() -> Array:
	# 1 the six that were asked for
	check("landing onto an occupied runway", S.land_occupied(3.0), "land_occupied", "you", "to land")
	check("the same, a collision", S.land_occupied(3.0, true), "land_occupied", "you", "to land", "crash")
	check("crossing cleared wrongly", S.force(S.cross_wrong, TRIES), "crossing_wrong", "you", "to cross")
	check("takeoff against a landing", S.takeoff_against(2.4), "takeoff_against_landing", "you", "for takeoff")
	check("wake turbulence", S.wake(6.0), "wake", "you", "for takeoff", "crash")
	check("turned into each other", S.turned_together(), "turned_together", "you", "heading 360")
	var f := check("a crew that went by itself", S.force(S.own_way, TRIES), "no_clearance", "crew", "without permission")
	if not f.is_empty() and f.yours: bad("the player is blamed")
	# 2 the same pictures with another cause behind them
	f = check("a colleague turned them", S.turned_together("AI"), "turned_together", "colleague", "Approach told")
	if not f.is_empty() and f.shares.you > 0.05: bad("the player is blamed for a colleague")
	check("engine failure", _engine(), "emergency_engine", "chance", "", "crash")
	check("a misheard heading", _misheard(), "misheard", "crew", "read back")
	check("nobody did anything", _drift(), "nobody_separated", "you", "No instruction", "")
	check("lined up in front of a landing", S.force(_lineup, [0.5, 0.7, 0.9, 1.1]), "lineup_before_landing", "you", "line up")
	check("left on the runway", _forgotten(), "left_on_runway", "you", "No instruction")
	check("descended through", _descend(), "levels_crossed", "you", "descend to 4,000")
	f = check("surface radar was dark", _dark(), "crossing_wrong", "you", "to cross")
	if not f.is_empty() and not f.broken.any(func(b): return b.matters): bad("the dark screen is not in the finding")
	return out

# ------------------------------------------------------------------ variations
static func _engine() -> Dictionary:
	var r := S.fresh(); var a := S.on_final("MBA9", "A320", "27R", 4.0); var s := {"d": false}
	return S.watch(r, func(t):
		if t > 3.0 and not s.d: s.d = true; a.emergency = "engine"; Bus.emergency_started.emit(a, "engine"); S.cmd(a, {"t": "LAND", "runway": "27R"})
		if t > 40.0 and a.phase == P.FINAL: Sim.crash(a, null))

## The right heading would have been harmless; the crew flies another one, and nobody corrects the readback.
static func _misheard() -> Dictionary:
	var r := S.fresh(); var a := S.vect("SNT520", "A320", 14.0, 5.0, 4000.0, 90.0); var b := S.vect("SKL2913", "B738", 13.3, -1.0, 4000.0, 90.0); var done := [0]
	return S.watch(r, func(t):
		if t > 20.0 and done[0] == 0: done[0] = 1; S.cmd(a, {"t": "HEADING", "hdg": 180, "turn": "R"})
		if t > 32.0 and done[0] == 1:
			done[0] = 2
			var right := {"t": "HEADING", "hdg": 60, "turn": "L"}; var wrong := {"t": "HEADING", "hdg": 360, "turn": "L"}; var i := {"key": "hdg", "right": 60, "wrong": 360, "cmd": right, "wrong_cmd": wrong}
			Radio.readback_error.emit(b, i); S.cmd(b, wrong); Radio.readback_missed.emit(b, i))

static func _drift() -> Dictionary:
	var r := S.fresh(); S.vect("CON1", "A320", 14.0, 6.0, 4000.0, 180.0); S.vect("CON2", "B738", 14.0, -5.0, 4000.0, 360.0)
	return S.watch(r, func(_t): pass)

static func _lineup(out_: float) -> Dictionary:
	var r := S.fresh({"weather": "fog"}); var b := S.holding("MBA31", "A320"); var a := S.on_final("SKL9", "B738", "27L", 4.0, {"emergency": "medical"}); var done := [false, false]
	return S.watch(r, func(t):
		if t > 2.0 and not done[0]: done[0] = true; S.cmd(a, {"t": "LAND", "runway": "27L"})
		if not done[1] and -Airport.rwy_local("27L", a.pos).x < out_ * 1852.0: done[1] = true; S.cmd(b, {"t": "LUAW", "runway": "27L"}))

## Lining it up was fine with nobody near. Then it was forgotten, and the landing clearance had been given long before.
static func _forgotten() -> Dictionary:
	var r := S.fresh({"weather": "fog"}); var b := S.holding("NTC5", "A320"); var a := S.on_final("AUR3", "B738", "27L", 11.0, {"emergency": "medical"}); var done := [false, false]
	return S.watch(r, func(t):
		if t > 1.0 and not done[0]: done[0] = true; S.cmd(b, {"t": "LUAW", "runway": "27L"})
		if t > 20.0 and not done[1]: done[1] = true; S.cmd(b, {"t": "TAKEOFF", "runway": "27L", "heading": -1}); S.cmd(a, {"t": "LAND", "runway": "27L"})
		if b.phase == P.TAKEOFF_ROLL: b.cleared_takeoff = false; Sim.set_phase(b, P.LINED_UP); Sim.state_of(b).v = 0.0; Sim.state_of(b).hold_cmd = true)

static func _descend() -> Dictionary:
	var r := S.fresh(); var a := S.vect("DES1", "A320", 14.0, 8.0, 6000.0, 180.0); S.vect("DES2", "B738", 14.0, -4.0, 4000.0, 360.0); var done := [false]
	return S.watch(r, func(t): if t > 4.0 and not done[0]: done[0] = true; S.cmd(a, {"t": "ALTITUDE", "ft": 4000.0}))

class DarkTower extends RefCounted:
	func screen(id: String) -> Dictionary: return {"state": "dark" if id == "asde_twr" else "ok", "feed": ""}
	func radio(_p: StringName) -> Dictionary: return {"ok": true, "why": ""}
	func airfield_light(_k: String) -> bool: return true

func _dark() -> Dictionary:
	return S.force(func(x):
		var r: RefCounted = S.fresh(); r._equipment_from = DarkTower.new()
		return _cross(r, x), TRIES)

static func _cross(r: RefCounted, out_: float) -> Dictionary:
	var b := S.at_crossing("HBL4", "E190"); var a := S.on_final("MBA7", "A321", "27L", 4.0); var done := [false, false]
	return S.watch(r, func(t):
		if t > 2.0 and not done[0]: done[0] = true; S.cmd(a, {"t": "LAND", "runway": "27L"})
		if not done[1] and -Airport.rwy_local("27L", a.pos).x < out_ * 1852.0 and b.request == &"CROSS": done[1] = true; S.cmd(b, {"t": "CROSS", "runway": "09R/27L"}))
