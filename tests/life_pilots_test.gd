extends RefCounted
## Crews who come back: their data, the mistakes they make (heard, written down and put right with the usual orders), what they remember, and the favours they ask for.
const P := Aircraft.Phase
var fails: Array = []
var s: AirportSystems
var said: Array = []

func ok(c: bool, text: String) -> void: if not c: fails.append(text)
func _on_msg(m: Dictionary) -> void: said.append(m)
func words(cs: String, from := "PILOT") -> String: return "\n".join(PackedStringArray(said.filter(func(m): return m.get("callsign", "") == cs and m.get("from") == from).map(func(m): return str(m.text))))

func shift(desks: Array, more := {}) -> Life:
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "PLAYER" if String(p) in desks else "AI"
	said.clear(); var c := {"seed": 7, "hour": 9.0, "weather": "fair", "traffic": 0.5, "minutes": 40.0, "flow": "WEST", "events": false, "dynamic_weather": false, "staffing": staff, "living": true, "title": "Test"}; c.merge(more, true)
	Game.start_shift(c); Sim.set_process(false); Life.it.director.close(); Life.it.parts.erase(Life.it.director); return Life.it
func go(seconds: float, until := Callable()) -> bool:
	var end: float = Sim.time + seconds
	while Sim.time < end:
		Sim.step(0.1); s.advance(0.1)
		if until.is_valid() and until.call(): return true
	return false
func crew(habit: String) -> Dictionary: return Pilots.all().filter(func(p): return habit in p.habits)[0]

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false); Bus.radio_message.connect(_on_msg); Settings.data["game/readback_errors"] = true
	var only := "data,mistakes,turns,english,memory,favours"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7)
	for part in only.split(","): call(part)
	Bus.radio_message.disconnect(_on_msg); Game.state = Game.State.MENU; Sim.running = false; s.free(); Radio.stop_all(); return fails

func data() -> void:
	var l := Pilots.all(); var ids := {}; var names := {}; ok(l.size() >= 40, "only %d crews" % l.size())
	var known := ["calm", "visual", "sidestep", "speed", "early", "level", "slow", "lost"] + Pilots.MIX.keys()
	for p in l:
		ok(not ids.has(p.id) and not names.has(p.name), "twice: " + p.name); ids[p.id] = 1; names[p.name] = 1
		ok(p.airline == "" or not FlightPlans.airline(p.airline).is_empty(), "%s flies for nobody" % p.name); ok(int(p.voice) >= 0 and int(p.voice) < RadioVoices.SLOTS.size(), "%s has no voice" % p.name)
		for h in p.habits: ok(h in known, "%s: habit %s" % [p.name, h])
	for h in known: ok(l.any(func(p): return h in p.habits), "nobody has the habit " + h)

## Every kind of wrong readback: it differs from the order, is in the written log, and "that is not correct" puts it right.
func mistakes() -> void:
	for x in [["mix_height", [{"t": "ALTITUDE", "ft": 5000.0}]], ["mix_heading", [{"t": "HEADING", "hdg": 240.0, "turn": "L"}]], ["mix_freq", [{"t": "CONTACT", "pos": &"TWR"}]], ["mix_runway", [{"t": "APPROACH", "runway": "27R", "kind": "ILS"}]]]:
		var life := shift(["APP"]); var ac: Aircraft = null; go(4.0)
		for a in Sim.aircraft: if a.is_arrival and a.phase == P.ARRIVAL and a.checked_in: ac = a
		if ac == null: ok(false, "no arrival to talk to"); continue
		life.pilots.flying.erase(ac.id); life.pilots.seat(ac, crew(x[0])); var hit := false; var rate: float = life.pilots.slip_rate(ac, 0.04); ok(rate > 0.1 and rate <= 0.5, "%s: chance %.2f" % [x[0], rate])
		Pilots.always = true
		for i in 6:
			go(40.0, func(): return not Radio.in_conversation(ac) and not Radio.busy(&"APP")); said.clear(); Radio.transmit(&"APP", ac, x[1]); go(30.0, func(): return not Radio.pending_error(ac).is_empty() or words(ac.callsign) != "" and not Radio.in_conversation(ac))
			if ac.controller != &"APP" or not Sim.aircraft.has(ac): break
			if Radio.pending_error(ac).is_empty(): continue
			hit = true; var e: Dictionary = Radio.pending_error(ac); ok(str(e.right) != str(e.wrong), "%s: the same" % x[0]); go(8.0, func(): return words(ac.callsign) != ""); var line := words(ac.callsign); ok(line != "", "%s: nothing in the log" % x[0]); print("  ", x[0], ": ", line)
			Radio.correct(ac); go(20.0, func(): return Radio.pending_error(ac).is_empty()); ok(Radio.pending_error(ac).is_empty(), "%s cannot be put right" % x[0]); ok(life.pilots.caught > 0, "%s: nobody counts it" % x[0]); break
		Pilots.always = false; ok(hit, "%s never happens" % x[0])

func turns() -> void:
	var n := 0; var back := 0
	for seed in [7, 8, 9]:
		var life := shift(["GND"], {"seed": seed}); var got := {}
		var ai: AIControllers = Sim.ai; var next := 0.0
		for i in 9000:
			Sim.step(0.1); s.advance(0.1)
			if Sim.time > next and not Radio.busy(&"GND"): next = Sim.time + 1.0; var act := ai.think(&"GND"); if not act.is_empty(): ai._send(&"GND", act)
			for a in Sim.aircraft:
				if a.phase == P.TAXI_OUT and a.controller == &"GND" and not a.tags.has("was_lost") and n < 4 and a.taxi_nodes.size() > 5 and got.is_empty() and life.pilots.misturn(a): n += 1; got = {"ac": a, "t": Sim.time}; print("  wrong turn: ", a.callsign, " to ", Sim.state_of(a).goal)
			if got.has("asked") and got.ac.request == &"TAXI" and Sim.time - got.asked > 60.0:
				var g: Aircraft = got.ac; print("    the AI waits: ", ai._taxi_out(g, ai._on_field()), " available ", ai.available(g), " refused ", ai.refused(g, "TAXI", 10.0), " busy ", Radio.busy(&"GND"), " queue ", Radio.queue_len(&"GND"), " next would be ", ai.think(&"GND"))
				print("      ", words(g.callsign)); Radio.transmit(&"GND", g, [{"t": "TAXI", "runway": g.assigned_runway}]); ok(go(40.0, func(): return g.request == &""), "it cannot be sent on by radio"); print("      ", words(g.callsign).split("\n")[-1]); got.asked = INF
			if not got.is_empty() and got.ac.request == &"TAXI" and not got.has("asked"): got["asked"] = Sim.time; ok(Pilots.where(got.ac).begins_with("taxiway "), "it does not know where it stands")
			if got.has("asked") and got.ac.request == &"" and got.ac.taxi_nodes.size() > 2: back += 1; go(6.0); print("  ", words(got.ac.callsign).split("\n")[-1]); break
		if n >= 3: break
	ok(n > 0, "nobody can take a wrong turn"); ok(back == n, "%d wrong turns, %d found the way again" % [n, back])

func english() -> void:
	var life := shift(["TWR"]); var weak: Dictionary = Pilots.all().filter(func(p): return float(p.english) < 0.6)[0]; var ac: Aircraft = Sim.aircraft[0]; life.pilots.flying.erase(ac.id); life.pilots.seat(ac, weak)
	ok(life.pilots.ask_again_rate(ac, 0.01, 3) > 0.4 and life.pilots.ask_again_rate(ac, 0.01, 1) < 0.05, "short orders do not help weak English")

func memory() -> void:
	var life := shift(["TWR"]); life.pilots.memory = {}; var ac: Aircraft = Sim.aircraft[0]; life.pilots.flying.erase(ac.id); life.pilots.seat(ac, crew("visual")); life.pilots._heard[ac.id] = true; life.pilots.impression(ac, 1, "favour"); var id: String = crew("visual").id
	life = shift(["TWR"]); var m := life.pilots.past(id); ok(int(m.met) == 1 and int(m.good) == 1 and m.last == "favour", "forgotten: %s" % [m]); ok("last time" in life.pilots._hello(null, crew("visual")), "no word about last time")

func life_kinds(desk: String) -> Array: return {"APP": ["visual", "speed"], "TWR": ["sidestep", "wind", "not_ready"], "GND": ["stop"], "DEL": ["level", "early"]}[desk]

## Every favour can be asked for; yes gives the real order, no is said on the radio.
func favours() -> void:
	var seen := {}; var yes := {}; var plans := {"APP": {"weather": "fair"}, "TWR": {"weather": "rain"}, "GND": {}, "DEL": {}}
	for desk in plans:
		var kinds: Array = life_kinds(desk)
		for round in 5:                          # what is asked for is a matter of chance: go on until everything has come up
			if round > 1 and kinds.all(func(k: String) -> bool: return seen.has(k)): break
			var life := shift([desk], plans[desk].merged({"seed": 20 + round, "traffic": 0.7})); var next := 0.0; var ai: AIControllers = Sim.ai; var try := 30.0
			for i in 15000:
				Sim.step(0.1); s.advance(0.1)
				if Sim.time > next and not Radio.busy(StringName(desk)) and Radio.queue_len(StringName(desk)) == 0:
					next = Sim.time + 2.0; var act := ai.think(StringName(desk)); if not act.is_empty(): ai._send(StringName(desk), act)
				if Sim.time > try: try = Sim.time + 12.0; life.wishes._last.erase("x"); for k in life.wishes._last: life.wishes._last[k] -= 60.0
				if fmod(Sim.time, 5.0) < 0.05: life.wishes.offer(StringName(desk))
				for a in Sim.aircraft: if a.tags.has("wish") and not seen.has(a.tags.wish): seen[a.tags.wish] = a.callsign
				for q in s.questions.duplicate():
					var o: Array = life.wishes.open.filter(func(w): return w.q == q.id); if o.is_empty() or Sim.time - o[0].t < 6.0: continue
					var k: String = o[0].kind; var say_yes: bool = not yes.has(k); var cs: String = o[0].ac.callsign; said.clear(); s.answer(q.id, say_yes); go(40.0, func(): return words(cs, "ATC") != "")
					ok(words(cs, "ATC") != "", "%s: no answer on the radio" % k)
					if say_yes: yes[k] = true; print("  ", k, ": ", q.text, " / ", q.note, " / ", words(cs, "ATC").split("\n")[0])
	print("  favours seen: ", seen.keys())
	for k in ["visual", "speed", "sidestep", "wind", "not_ready", "stop", "level", "early"]: ok(seen.has(k), "nobody ever asks for " + k)
