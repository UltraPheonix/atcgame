extends "res://tests/startup_test.gd"
## A whole hour at the Tower desk, played: whatever the hint system would say next is said by "the player" after a moment of thought, wrong
## readbacks are corrected, the airport's questions are answered. Nobody may stand for ever, no question and no warning may come again and
## again, every crew comes back, and every trouble ends. The other hours (play_rain, play_power, play_dark) are played with the same eyes.
## args: --play_minutes=60 --play_seed=21 --play_watch=1 --play_why=MBA246,VTX937 (or all): why Approach told them what it did, and where they were
const P := Aircraft.Phase
const Shift := preload("res://tests/field_link_shift_test.gd")
var minutes := 60.0
var watch := false
var told := {}                           ## toast text -> times it came
var radio := []                          ## [{t, cs, from, text, pos}]
var asks := {}                           ## question of the airport -> times
var calls := {}                          ## "callsign kind" -> times
var warnings := []                       ## [{t, kind, text, acs}]
var around := []
var still := {}                          ## aircraft id -> [where, since]
var longest := {"stand": 0.0, "who": "", "air": 0.0}
var born := {}
var _think := 0.0
var _dead := {}                          ## position -> s without a radio
var _answer := {}                        ## question id -> when the player answers it
var waited := 0.0
var _state := {}                         ## job id -> state (--play_watch)
var _out := {}                           ## job id -> since when a crew is out for it

func arg(n: String, d: String) -> String: return Shift.arg(n, d)

func open(cfg: Dictionary) -> void:
	tree = Engine.get_main_loop(); await tree.process_frame
	minutes = float(arg("play_minutes", "60")); watch = arg("play_watch", "") == "1"
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft", "player", "floors", "people", "guide"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Game.player = null; s = main.mods.systems; fi = main.mods.field
	for i in 5: await tree.process_frame
	bo = s.boards; s.set_process(false); fi.set_process(false); Game.tower.set_process(false)
	Bus.toast.connect(func(x, _k):
		toasts.append(x); told[x] = told.get(x, 0) + 1
		if watch: print("%6d   toast: %s" % [int(Sim.time), x]))
	Bus.radio_message.connect(func(m):
		radio.append({"t": Sim.time, "cs": m.get("callsign", ""), "from": m.get("from", ""), "text": str(m.get("text", ""))})
		if watch: print("%6d %s %s: %s" % [int(Sim.time), m.get("from", ""), m.get("callsign", ""), m.get("text", "")]))
	Bus.request_raised.connect(func(ac): var k := "%s %s" % [ac.callsign, ac.request]; calls[k] = calls.get(k, 0) + 1)
	Bus.alert_raised.connect(func(al):
		warnings.append({"t": Sim.time, "kind": al.get("kind", ""), "text": al.get("text", "")})
		if watch: print("%6d   ALERT %s: %s" % [int(Sim.time), al.get("kind", ""), al.get("text", "")]))
	Bus.phase_changed.connect(func(a, _o, p):
		if p == P.GO_AROUND: around.append("%d %s: %s" % [int(Sim.time), a.callsign, Sim.state_of(a).ga_reason])
		if p == P.CRASHED: f.append("%s crashed at %d s" % [a.callsign, int(Sim.time)]))
	fi.asked.connect(func(q):
		asks[q.text] = asks.get(q.text, 0) + 1
		if watch: print("%6d   QUESTION %s (%s)" % [int(Sim.time), q.text, q.note]))
	var c := {"seed": int(arg("play_seed", "21")), "minutes": 0.0, "events": true, "dynamic_weather": true, "traffic": 0.7}; c.merge(cfg, true)
	Game.start_shift(c); Sim.running = false; u = s.startup

func close() -> Array:
	s.set_process(true); fi.set_process(true); Game.tower.set_process(true); var main: Node = Game.main; Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame; return f

func tick() -> void:
	Sim.step(0.1); fi.advance(0.1); var n := int(Sim.time * 10.0 + 0.5)
	if n % 5 == 0: s._sim_t = Sim.time; s.advance(0.5)
	if n % 10 == 0: s.frame(1.0); _look()
	if why != "": _reasons()

var why := arg("play_why", "")
var _why_t := -1.0
func _reasons() -> void:
	var l: Dictionary = Sim.ai.last.get(&"APP", {}); if l.is_empty() or l.time == _why_t: return
	_why_t = l.time; var a: Aircraft = l.ac; var x: Dictionary = Sim.ai.approach.info.get(a.id, {}); if why != "all" and not a.callsign in why.split(","): return
	print("%6d  WHY %s %s | %s | %s" % [int(l.time), a.callsign, "+".join(l.cmds.map(func(c): return "%s%s" % [str(c.t).left(4), str(int(c.get("hdg", c.get("kt", c.get("ft", 0))))) if c.t in ["HEADING", "SPEED", "ALTITUDE"] else ""])), l.why, "d%.1f n%.1f %d ft, to go %.1f, lands in %d, slot in %d, %d behind %s, line %s" % [x.d, x.n, int(a.alt()), x.togo, int(x.t), int(x.slot), Sim.ai.approach.seq.find(a.id) + 1, x.lead.callsign if x.has("lead") else "-", Sim.ai.approach.seq.size()] if not x.is_empty() else ""])

func play(secs: float, hook := Callable()) -> void:
	var end := Sim.time + secs
	while Sim.time < end and not Sim.crashed:
		tick(); _hand(0.1)
		if hook.is_valid(): hook.call()

## The player: says what the hint would say, 2 to 5 seconds after there is something to say.
func _hand(dt: float) -> void:
	for q in fi.questions: # somebody who reads the line under the question first
		if not _answer.has(q.id): _answer[q.id] = Sim.time + 7.0
		if Sim.time < _answer[q.id]: continue
		var wait: bool = q.note.contains("in use now"); var j: Array = fi.f.jobs.filter(func(x): return x.state == "asks")
		if not j.is_empty() and fi.teams.free_for(j[0]) < fi.teams.need(j[0]) + 30.0: wait = true
		if not wait: _answer[q.id] = INF; fi.answer(q.id, true); break
	_think -= dt
	if _think > 0.0: return
	_think = 0.5
	for pos in Airport.POSITIONS:
		if not Game.is_player(pos): continue
		if Radio.out_of_order(pos) != "": # the red cover: the standby radio
			_dead[pos] = _dead.get(pos, 0.0) + 0.5
			if _dead[pos] > 8.0 and s.b.radio_sel[pos] == "MAIN": s.b.set_radio(pos, "STANDBY"); _dead[pos] = 0.0
			continue
		if Radio.busy(pos) or Radio.queue_len(pos) > 0: continue
		for a in Sim.aircraft:
			if a.controller != pos: continue
			if not Radio.pending_error(a).is_empty(): Radio.correct(a); _think = 2.0; return
			if Radio.needs_repeat(a): Radio.repeat_last(a); _think = 2.0; return
		var act: Dictionary = Sim.ai.suggest(pos)
		if act.is_empty(): continue
		Radio.transmit(pos, act.ac, act.cmds); _think = 3.0; return

## Once a second: who stands, who flies for ever, which crew is out.
func _look() -> void:
	for j in fi.f.jobs: if not _out.has(j.id): _out[j.id] = Sim.time
	if watch: for j in fi.f.jobs: if _state.get(j.id, "") != j.state: _state[j.id] = j.state; print("%6d   CREW %d %s %s %s %s, %d%% done" % [int(Sim.time), j.id, j.name, j.kind, j.pair, j.state, int(j.done * 100.0)])
	for a in Sim.aircraft:
		if not born.has(a.id): born[a.id] = Sim.time
		if a.phase in [P.PARKED, P.ARRIVED, P.CRASHED]: still.erase(a.id); continue
		if a.on_ground:
			born[a.id] = Sim.time          # whoever comes back starts to count when it leaves the ground
			var o: Array = still.get(a.id, [])
			if o.is_empty() or a.pos.distance_to(o[0]) > 25.0: still[a.id] = [a.pos, Sim.time]
			elif Sim.time - o[1] > longest.stand: longest.stand = Sim.time - o[1]; longest.who = "%s %s on %s, request %s, at %d s" % [a.callsign, P.keys()[a.phase], a.controller, a.request, int(Sim.time)]
		else:
			still.erase(a.id)
			if a.is_arrival and Sim.time - born[a.id] > longest.air: longest.air = Sim.time - born[a.id]; longest.flyer = a.callsign

func judge(name_: String, o := {}) -> void:
	print("  %s: %d min, %d departed, %d landed, longest stand %d s (%s), longest arrival %d s, %d alerts, %d crews out, %d close calls" % [name_, int(Sim.time / 60.0), Sim.departed, Sim.landed, int(longest.stand), longest.who, int(longest.air), warnings.size(), fi.f.jobs.size(), fi.teams.close_calls])
	print("    go-arounds ", around); print("    losses ", Sim.separation.losses.map(func(l): return l.text)); print("    airport ", fi.trouble.history.map(func(h): return "%s %s %ds" % [h.kind, h.how, int(h.seconds)]), " now ", fi.trouble.running.map(func(x): return x.kind), "; tower ", s.trouble.history.map(func(h): return "%s %s %ds" % [h.kind, h.how, int(h.seconds)]), " now ", s.trouble.running.map(func(x): return x.kind), "; events ", Sim.events.history.map(func(h): return h.kind))
	var many := told.keys().filter(func(k): return told[k] > 2); print("    messages that came more than twice: ", many.map(func(k): return "%dx %s" % [told[k], k])); print("    questions: ", asks)
	var same := {}
	for m in radio: if m.from == "PILOT": var k: String = m.cs + ": " + m.text; same[k] = same.get(k, 0) + 1
	print("    said more than twice: ", same.keys().filter(func(k): return same[k] > 2).map(func(k): return "%dx %s" % [same[k], k]))
	var kinds := {}; for w in warnings: var k: String = str(w.kind) + " " + str(w.text); kinds[k] = kinds.get(k, 0) + 1
	print("    alerts: ", kinds)
	check(not Sim.crashed, name_ + ": a crash")
	check(longest.stand < o.get("stand", 900.0), "%s: %s has stood for %d s" % [name_, longest.who, int(longest.stand)])
	check(longest.air < o.get("air", 3000.0), "%s: %s has flown for %d s without landing" % [name_, longest.get("flyer", ""), int(longest.air)])
	check(Sim.landed >= o.get("landed", 8) and Sim.departed >= o.get("departed", 8), "%s: only %d landings and %d departures" % [name_, Sim.landed, Sim.departed])
	for k in asks: check(asks[k] <= 4, "%s: asked %d times: %s" % [name_, asks[k], k])
	for k in told: check(told[k] <= 5, "%s: told %d times: %s" % [name_, told[k], k])
	for j in fi.f.jobs: check(Sim.time - float(_out.get(j.id, Sim.time)) < 1500.0, "%s: a crew never comes back: %s" % [name_, j])
	for x in s.trouble.running: check(x.t < 1200.0, "%s: %s does not end" % [name_, x.kind])
	check(fi.teams.close_calls == 0, name_ + ": a plane came close to a team")

func run() -> Array:
	await open({"weather": arg("play_wx", "fair"), "hour": 8.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}})
	var t0 := Time.get_ticks_msec(); play(minutes * 60.0); print("  %.0f s real" % ((Time.get_ticks_msec() - t0) / 1000.0)); judge("tower"); return await close()
