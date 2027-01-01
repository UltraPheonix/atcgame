extends RefCounted
## The small airport with somebody in the tower who always gives the usual answer, and with nobody at all.   --log: print what is said; --hours=2 --seed=3
var f := []
func check(ok: bool, what: String) -> void: if not ok and not what in f: f.append(what)

func run() -> Array:
	var a := {"hours": "4", "seeds": "1,2,3"}
	for s in OS.get_cmdline_user_args(): if s.begins_with("--"): a[s.substr(2).get_slice("=", 0)] = s.get_slice("=", 1)
	for s: String in a.seeds.split(","): _shift(int(s), float(a.hours), a.has("log"))
	_nobody(); _deaf(); return f

func _shift(no: int, hours: float, aloud: bool) -> void:
	var x := SmallField.new().open(no); var money := [0]; var told := {}; var longest := 0.0; var trouble := []
	x.earned.connect(func(m: int, _t: String, _k: String) -> void: money[0] += m); x.happened.connect(func(w: String, t: String) -> void: trouble.append(SmallField.clock(x.t) + " " + w + ": " + t))
	if aloud: x.spoke.connect(func(l: Dictionary) -> void: print("%s %-10s %s" % [SmallField.clock(l.t, true), l.who, l.text]))
	var wait := 0.0
	for i in int(hours * 36000.0):
		x.step(0.1); wait -= 0.1
		for w in x.waiting(): longest = maxf(longest, x.t - w.at); check(x.t - w.at < 400.0, "%s waits for ever: %s" % [w.id, w.what])
		for p in x.planes: check(is_finite(p.p.x) and p.alt >= 0.0 and p.alt < 3000.0, "%s is nowhere" % p.cs); check(not (p.alt < 1.0 and p.v > 60.0 and p.phase in [&"taxi_in", &"taxi_out"]), "%s races on the ground" % p.cs)
		var q := x.waiting()
		if q.is_empty() or wait > 0.0: continue
		var o := x.orders(q[0].id); check(not o.is_empty(), "%s (%s) wants something and there is no answer" % [q[0].id, q[0].what]); if o.is_empty(): continue
		var p := x.find(q[0].id); var pick: Dictionary = o[0]
		if p != null and p.phase in [&"downwind", &"base", &"final", &"holding"] and x.holder != "" and x.holder != p.cs: wait = 1.0; continue         # somebody has the runway
		if p != null and p.phase == &"holding" and x.planes.any(func(n: SmallPlane) -> bool: return n.phase in [&"base", &"final"]): wait = 1.0; continue
		if p != null and p.phase == &"holding" and p.ifr and p.released < x.t:
			var l := o.filter(func(y: Dictionary) -> bool: return y.id == "RELEASE"); check(l.size() == 1, "no way to ask for the release of " + p.cs)
			if not p.has_meta("asked"): p.set_meta("asked", 1); x.give(p.cs, l[0])
			wait = 20.0; continue
		for y: Dictionary in o: var s := SmallField.sentence(y); check(s.ends_with(".") and not s.contains("  ") and not s.contains(", ,") and not s.contains(",."), "badly built: " + s); told[y.id] = s
		x.give(q[0].id, pick); wait = 4.0
	print("SHIFT %d: %s, $%d, longest wait %d s, %d planes around, runway %s; %s" % [no, x.marks, money[0], longest, x.planes.size(), x.holder, trouble]); if aloud: for k in told: print("  ", k, ": ", told[k])
	check(x.marks.landings > 8 and x.marks.takeoffs > 8, "seed %d: hardly anybody flies: %s" % [no, x.marks]); check(money[0] > 800, "nothing is earned")

## Nobody answers: they go around or wait, and nobody lands or takes off on his own.
func _nobody() -> void:
	var x := SmallField.new().open(5)
	for i in 36000: x.step(0.1)
	check(x.marks.landings == 0 and x.marks.takeoffs == 0, "somebody lands without a clearance"); check(x.waiting().size() >= 3, "nobody waits although nobody answers")

## A pilot whose radio has failed hears nothing, and sees the light gun.
func _deaf() -> void:
	var x := SmallField.new().open(1); var p := x._make("N7RB", "C172", true, x.t); x.plan.clear(); x.planes = [p]; x._truck_at = 1e9; p.p = Vector2(0, -1900); p.alt = 300.0; p.rwy = "27"; x._to_circuit(p); p.deaf = true
	for i in 300: x.step(0.1)
	x.give("N7RB", x.orders("N7RB")[0]); for i in 200: x.step(0.1)
	check(p.want == "silent", "he does not answer and nobody notices: '%s'" % p.want); while p.phase != &"downwind": x.step(0.1)
	x.light("N7RB", "green"); check(p.cleared, "the light gun does nothing")
	for i in 6000: x.step(0.1)
	check(x.marks.landings == 1, "he does not land at the green light")
