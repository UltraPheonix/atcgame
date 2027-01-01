extends RefCounted
## What can go wrong at the small airport, each of it handled and not handled; whole days in waves; the file.   --log: print what is said
var f := []
var aloud := false
func check(ok: bool, what: String) -> void: if not ok and not what in f: f.append(what)

func run() -> Array:
	aloud = "--log" in OS.get_cmdline_user_args()
	var only := ""; for s in OS.get_cmdline_user_args(): if s.begins_with("--kinds="): only = s.get_slice("=", 1)
	for k: String in (["engine", "mute", "ill", "tyre", "birds"] if only == "" else Array(only.split(","))):
		for s in 3: _one(k, s + 1, true)
		_one(k, 4, false)
	if only == "" or only == "engine": _far_end(); _dark(); _days(); _file()
	return f

func _field(k: String, no: int) -> SmallField:
	var x := SmallField.new().day(no, 7.0, {"waves": [[7.6, 3], [11.0, 3], [15.0, 3]], "large": [8.6], "trouble": [k] if k != "" else []}); if aloud: x.spoke.connect(func(l: Dictionary) -> void: print("%s %-16s %s" % [SmallField.clock(l.t, true), l.who, l.text]))
	return x

func _one(k: String, no: int, helped: bool) -> void:
	if aloud: print("==== ", k, " ", no, " ", helped)
	var x := _field(k, no); var me := SmallPlayer.new(x); me.careful = helped; var end := x.t + 9.5 * 3600.0; var hit: Array = x.plan.filter(func(a: SmallPlane) -> bool: return a.trouble == k); check(k == "birds" or hit.size() == 1, "%s %d: nobody has the trouble" % [k, no]); var longest := 0.0; var bad: Array = []
	x.happened.connect(func(w: String, t: String) -> void: bad.append(w + " " + t))
	while x.t < end and not x.over():
		if x.idle(): x.step(20.0)
		else: me.step(0.1)
		for w in x.waiting(): longest = maxf(longest, x.t - w.at)
	check(x.over(), "%s %d %s: the day never ends at %s: %s, %s, %s, %s, %s" % [k, no, helped, SmallField.clock(x.t), x.waiting(), x.plan.map(func(a: SmallPlane) -> String: return "%s %s" % [a.cs, SmallField.clock(a.due)]), x._offered.keys(), x.truck, x.planes.map(func(a: SmallPlane) -> String: return "%s %s" % [a.cs, a.phase])]); for i in 400: x.step(1.0)
	check(not helped or longest < 700.0, "%s %d: somebody waits %d s" % [k, no, longest])
	var good := x.news.filter(func(n: Dictionary) -> bool: return n.good); var evil := x.news.filter(func(n: Dictionary) -> bool: return not n.good); print("%s %d %s %s: %s | %s | %s" % [k, no, "helped" if helped else "left alone", "%d min" % ((x.rescue.at - float(hit[0].get_meta("ill_at", 0.0))) / 60.0) if k == "ill" else "", x.marks, x.news.map(func(n: Dictionary) -> String: return n.text), bad])
	if helped and k in ["engine", "mute", "ill"]: check(good.size() == 1 and evil.is_empty(), "%s %d: helped, and yet %s" % [k, no, x.news])
	if not helped and k in ["engine", "mute", "ill"]: check(not evil.is_empty(), "%s: nobody helped, and nothing bad comes of it" % k)
	check(x.holder == "" , "%s %d: %s still has the runway in the evening" % [k, no, x.holder]); check(x.truck.hook == "" and x.truck.p.distance_to(SmallField.HOME) < 30.0, "%s %d: the truck is not home: %s" % [k, no, x.truck]); check(x.engine.p.distance_to(SmallField.GARAGE) < 30.0, "%s %d: the fire engine is not home: %s" % [k, no, x.engine])
	for s in me.faults: check(false, s)

## With a dead engine the runway end that is farther away is too far.
func _far_end() -> void:
	var near := 0; var far := 0
	for k in 2:
		for no in 6:
			var x := _field("engine", no + 11); var a: SmallPlane = x.plan.filter(func(q: SmallPlane) -> bool: return q.trouble == "engine")[0]; x.plan = [a] as Array[SmallPlane]; x._truck_at = 9e9; var me := SmallPlayer.new(x)
			for i in 20000:
				if a.trouble == "engine!": break
				if x.idle(): x.step(20.0)
				else: me.step(0.1)
			check(a.trouble == "engine!", "the engine never fails"); for i in (400 if k == 0 else 300): x.step(0.1)
			var o: Dictionary = x.orders(a.cs)[0]; check(o.id == "NOW", "nothing to say to somebody who has to land: %s" % o.id); for q: Variant in o.parts: if q is Dictionary and q.k == "rwy": q.v = x._near_end(a) if k == 0 else ("09" if x._near_end(a) == "27" else "27")
			x.give(a.cs, o); for i in 60: x.step(0.1)
			if k == 1: check(a.has_meta("refused") or a.phase == &"glide", "he says nothing"); x.give(a.cs, o)
			for i in 2400: x.step(0.1)
			if k == 0: near += int(x.marks.landings == 1)
			else: far += int(x.marks.landings == 1)
	check(near == 6, "only %d of 6 reach the nearer end" % near); check(far <= 3, "%d of 6 reach the far end with a dead engine" % far); print("near end: %d of 6, far end: %d of 6" % [near, far])

func _dark() -> void:
	var x := SmallField.new().day(3, 19.0, {"waves": [[19.4, 2]]}); var me := SmallPlayer.new(x); for i in 15000: me.step(0.1)
	check(x.marks.landings + x.marks.takeoffs == 0, "somebody flies in the dark without lamps"); x.lamps = true; for i in 15000: me.step(0.1)
	check(x.marks.landings + x.marks.takeoffs == 2, "nobody flies with the lamps on: %s" % x.marks)

func _days() -> void:
	for no in 3:
		var x := SmallField.new().day(no + 1, 7.0, {"waves": [[7.5, 4], [11.0, 4], [15.0, 4], [18.9, 3]], "large": [8.6, 16.2]}); var me := SmallPlayer.new(x); x.lamps = true; var busy := 0.0; var money := [0]; x.earned.connect(func(m: int, _t: String, _k: String) -> void: money[0] += m)
		while x.t < 24.0 * 3600.0 and not x.over():
			if x.idle(): x.step(20.0)
			else: me.step(0.1); busy += 0.1
		print("DAY %d: %d minutes of work, $%d, %s, over at %s" % [no, busy / 60.0, money[0], x.marks, SmallField.clock(x.t)]); check(x.marks.landings + x.marks.takeoffs >= 14, "a whole day brings only %s" % x.marks); check(busy > 1500.0 and busy < 5600.0, "a day takes %d minutes" % (busy / 60.0)); check(x.moves.size() == x.marks.landings + x.marks.takeoffs, "the books miss somebody")

func _file() -> void:
	var x := _field("ill", 2); var me := SmallPlayer.new(x); for i in 9000: me.step(0.1)
	var q: Dictionary = JSON.parse_string(JSON.stringify(x.pack())); var y := SmallField.new(); y.unpack(q, 5); check(absf(y.t - x.t) < 1.0 and y.marks == x.marks, "the day is not the same after loading"); var left := x.plan.size() + x.planes.filter(func(a: SmallPlane) -> bool: return not (a.arriving and a.phase in [&"roll", &"vacated", &"taxi_in", &"parked", &"stuck"]) and not a.phase in [&"takeoff", &"climb", &"gone"]).size() + x._offered.size(); check(y.plan.size() == left, "%d planes before, %d after" % [left, y.plan.size()])
	me = SmallPlayer.new(y); while y.t < 24.0 * 3600.0 and not y.over():
		if y.idle(): y.step(20.0)
		else: me.step(0.1)
	check(y.over(), "the loaded day never ends")
