extends RefCounted
## The logbook that stays between shifts, and events that cause each other.
const P := Aircraft.Phase
var fails: Array = []
var s: AirportSystems
func ok(c: bool, text: String) -> void: if not c: fails.append(text)

func rep(pct: float, more := {}) -> Dictionary: return {"minutes": 30.0, "percent": pct, "handled": 40, "landed": 12, "departed": 11, "points": 900, "best_streak": 14, "safety": 100.0, "service": pct, "accuracy": 95.0, "average_wait": 42.0, "counts": {"losses": 0, "incursions": 0}}.merged(more, true)

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; book(); await page(tree)
	s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false)
	chain(); shut(); Game.state = Game.State.MENU; Sim.running = false; s.free(); Radio.stop_all(); return fails

func book() -> void:
	var keep: Variant = Logbook.read(Logbook.FILE, {}); Logbook.write(Logbook.FILE, {}); DirAccess.remove_absolute(Logbook.FILE)
	var r := Logbook.add(rep(80.0, {"minutes": 2.0}), ["TWR"]); ok(int(Logbook.book().shifts) == 0, "two minutes count as a shift")
	for i in 3: r = Logbook.add(rep(80.0), ["TWR"])
	var b := Logbook.book(); ok(int(b.shifts) == 3 and absf(b.hours - 1.5) < 0.01 and int(b.movements) == 69, "wrong sums: %s" % [b]); ok(Logbook.checks(["TWR", "GND"]) == ["TWR"], "no check shift after three good ones"); ok(r.hint != "", "no hint after three shifts"); print("  ", r)
	r = Logbook.add(rep(60.0), ["TWR"]); ok(int(Logbook.desk(Logbook.book(), "TWR").rating) == 0 and r.news.any(func(t): return "not passed" in t), "a weak check shift passes")
	for i in 3: r = Logbook.add(rep(85.0), ["TWR"])
	ok(Logbook.checks(["TWR"]).size() == 1, "no second chance"); r = Logbook.add(rep(85.0, {"points": 1500}), ["TWR"]); ok(int(Logbook.desk(Logbook.book(), "TWR").rating) == 1, "the check shift does not count"); ok(r.news.any(func(t): return "Personal best" in t), "no personal best"); print("  ", r.news, r.rows)
	r = Logbook.add(rep(85.0, {"counts": {"losses": 1}}), ["GND"]); ok(Logbook.desk(Logbook.book(), "GND").shifts == 1, "every desk has its own page")
	Logbook.write("user://life/broken.json", {"a": 1}); var f := FileAccess.open("user://life/broken.json", FileAccess.WRITE); f.store_string("{\"a\": "); f.close(); ok(Logbook.read("user://life/broken.json", {"b": 2}) == {"b": 2}, "a broken file stops the game")
	if not keep.is_empty(): Logbook.write(Logbook.FILE, keep)

func sample() -> Dictionary:
	var r := rep(82.0, {"grade": "B+", "summary": "A good shift. Everybody got home.", "goals": [], "delays": {}, "config": {"hour": 9.0}}); r["logbook"] = {"rows": [["Shifts and hours", "14, 7 h 05 min"], ["Landings and takeoffs", "322"], ["Tower", "Rated, check shift next"]], "news": ["Personal best: 1500 points in one shift."], "hint": "In your last 5 shifts pilots waited 42 seconds on average. Answer first, even with \"stand by\", then sort it out."}; return r

## The last page has room for it.
func page(tree: SceneTree) -> void:
	var r := sample()
	var box := SubViewport.new(); box.size = Vector2i(1600, 900); tree.root.add_child(box); var d: Control = load("res://ui/debrief.gd").new().setup(r, null, {"title": "Free shift"}); box.add_child(d); await tree.process_frame; await tree.process_frame
	var low := 0.0; for b in d.blocks: if not b.has_meta("foot"): low = maxf(low, b.position.y + b.size.y)
	print("  last page ends at ", low, " of 816"); ok(low <= 812.0, "the page runs into the buttons: %.0f" % low); box.queue_free()

func shift() -> Life:
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "PLAYER" if p == &"TWR" else "AI"
	Game.start_shift({"seed": 5, "hour": 9.0, "weather": "fair", "traffic": 0.6, "minutes": 60.0, "flow": "WEST", "events": true, "dynamic_weather": false, "staffing": staff, "living": true, "title": "Test"}); Sim.set_process(false); Sim.events._next = INF; var l := Life.it; l.director.close(); l.parts.erase(l.director); return l
func go(seconds: float, until := Callable(), work := true) -> bool:
	var end: float = Sim.time + seconds; var next := Sim.time
	while Sim.time < end and not Sim.crashed:
		Sim.step(0.1); s.advance(0.1)
		if until.is_valid() and until.call(): return true
		if Sim.time < next or not work: continue
		next = Sim.time + 1.0; if Radio.busy(&"TWR") or Radio.queue_len(&"TWR") > 0: continue
		var act: Dictionary = Sim.ai.think(&"TWR"); if not act.is_empty(): Sim.ai._send(&"TWR", act)
	return false

func chain() -> void:
	for clever in [false, true]:
		var l := shift(); go(60.0); var c := l.chains; var a: Aircraft = Sim.aircraft.filter(func(x): return x.is_arrival)[0]; var pair: String = AirportField.SIDE[Sim.rwy_config.arr[0]]
		c.drop(a, pair, "bird"); ok(c.steps == ["bird", "parts"], "no first link")
		if clever: s.f.debris.erase(pair); go(3.0); ok(c.cut == 1 and c.parts.is_empty(), "a quick inspection changes nothing"); print("  clever: ", c.report())
		else:
			var hit := go(900.0, func(): return c.parts.is_empty()); print("  careless: ", c.report(), " ", Sim.events.current.get("text", "")); ok(hit, "the parts lie there for ever")
			if c.steps.size() > 2: ok(Sim.closed_runways.has(pair), "a burst tyre leaves the runway open"); ok("inspection" in c.hint, "no hint")
			ok(go(1500.0, func(): return Sim.closed_runways.is_empty()), "the runway never opens again")

## The runway for the arrivals stays shut and nobody gives them the other one: one of them runs short of fuel. Then the first story ends too.
func shut() -> void:
	var l := shift(); go(100.0); ok(Sim.events.trigger("debris", {"pair": "09L/27R", "shut": true}), "no debris"); Sim.events.current.reopen = Sim.time + 9000.0; var first: Dictionary = Sim.events.current
	var low := go(500.0, func(): first.erase("done"); return "fuel" in l.chains.steps, false); print("  shut: ", l.chains.report(), " ", Sim.events.current.get("text", "")); ok(low, "nobody runs short of fuel"); if not low: return
	ok(Sim.closed_runways.has("09L/27R") and not Sim.events._side.is_empty(), "the closure is forgotten"); first["done"] = true; first.reopen = Sim.time; ok(go(400.0, func(): return Sim.closed_runways.is_empty()), "the runway never opens again"); ok(Sim.events._side.is_empty() and Sim.events.current.get("kind", "") == "fuel", "the two stories got mixed up: %s" % [Sim.events.current.get("kind", "-")])
