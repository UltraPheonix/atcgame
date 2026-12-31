extends RefCounted
## The channels of the boss (boss/channels.gd, chatter.gd, on_air.gd, ear.gd): every line lands where it belongs, listening makes it audible, what the boss says over the frequency the plane does,
## what he whispers the controller does, nobody talks nonsense, and it costs next to nothing.
##   --read [--mins=30 --weather=storm --hour=17 --seed=7 --boss_level=hard]     prints what people say, to be read by somebody;   --only=words,air,whisper,...
const Rig := preload("res://tests/boss_rig_test.gd")
const P := Aircraft.Phase
var fails := []
var rig: Rig
var b: BossBrain
var c: BossChannels

func ok(yes: bool, what: String) -> void:
	if not yes: fails.append(what); print("  FAIL ", what)
func run() -> Array:
	var args := OS.get_cmdline_user_args(); if args.has("--read"): return await _read()
	var only := ""; for q: String in args: if q.begins_with("--only="): only = q.get_slice("=", 1)
	for n: String in ["sorted", "hearing", "air", "whisper", "clash", "everybody", "guard", "tips", "keeping", "nonsense"]: if only == "" or n in only.split(","): print(n); await call("_" + n)
	return fails
func _begin(over := {}, light := false) -> void: rig = Rig.new(); b = await rig.start(over, light); c = b.channels
func _end() -> void: rig.stop(); rig = null; b = null; c = null
func _has(id: String, what: String, me := false) -> bool: return c.lines(id).any(func(e: Dictionary) -> bool: return e.me == me and str(e.text).to_lower().contains(what))

# ------------------------------------------------------------------ every line in its channel
func _sorted() -> void:
	await _begin({}, true); rig.go(5.0)
	for q: Array in [["olav", "tech"], ["bea", "tech"], ["ops1", "field"], ["snow", "field"], ["electric", "field"], ["chief", "fire"], ["fire", "fire"], ["fire2", "fire"], ["ramp", "ramp"], ["tug", "ramp"], ["terminal", "ramp"], ["guard", "security"], ["police", "security"], ["ambulance", "security"], ["hospital", "security"], ["center", "center"], ["airline", "center"], ["press", "center"], ["walter", "desks"], ["ingrid", "desks"], ["liaison", "desks"]]:
		b.say(q[0], "This is a line from %s." % q[0], "radio"); ok(_has(q[1], "a line from %s" % q[0]), "%s is not heard on %s" % [q[0], q[1]])
	for q: Array in [["ops", "field"], ["winter", "field"], ["electric", "field"], ["fire", "fire"], ["fuel", "ramp"], ["terminal", "ramp"], ["met", "center"]]: rig.f.line.emit(q[0], "Word from the %s team." % q[0], false); ok(_has(q[1], "word from the %s" % q[0]), "field line of %s is not on %s" % [q[0], q[1]])
	var n := c.lines("center").size(); b.say("center", "The same thing twice.", "phone"); b.say("center", "The same thing twice.", "radio"); ok(c.lines("center").size() == n + 1, "one sentence on two ways is two lines")
	b.phones.call_in(0); b.phones.pick_up(b.phones.waiting()[0].id); ok(_has("center", "we have a wave coming"), "a telephone call is not on the outside lines")
	b.desk.speak("technicians", "thanks"); ok(_has("tech", "good work down there", true) or _has("all", "good work down there", true), "what the boss says to a team is lost")
	c.take("TWR"); c.listen("fire", false); b.say("chief", "The hall is on fire.", "radio"); ok(c.lamp("fire") == "serious", "nobody sees that something serious was said"); c.take("fire"); ok(c.lamp("fire") != "serious", "the lamp stays red after one has read it")
	Bus.radio_message.emit({"pos": &"GND", "from": "PILOT", "callsign": "TST12", "ac_id": -1, "text": "Mayday, mayday, mayday, TST12, we have smoke.", "dur": 4.0, "player": false}); ok(_has("GND", "we have smoke") and _has("guard", "we have smoke"), "a mayday is not on its frequency and on guard")
	for id: String in BossChannels.LIST: ok(not c.air.ways(id).is_empty(), "%s: no way to speak" % id); for w: Dictionary in c.air.ways(id): var l := c.air.targets(id, w.id); ok(not c.air.says(id, w.id, l[0].key if not l.is_empty() else "").is_empty() or id in BossChannels.AIR or id == "guard", "%s %s: nothing to say" % [id, w.id])
	_end()

# ------------------------------------------------------------------ listening
func _hearing() -> void:
	await _begin({}, true); rig.go(3.0); var e := c.ear
	ok(Radio.is_audible(&"TWR") and not Radio.is_audible(&"GND"), "at the beginning one hears Tower alone"); c.listen("GND", true); ok(Radio.is_audible(&"GND"), "Ground is not audible"); c.listen("ramp", true); c.listen("TWR", false); ok(not Radio.is_audible(&"TWR"), "Tower is still audible"); c.listen("TWR", true)
	c.take("TWR"); var l := e.levels(); ok(l.size() == 3 and l.TWR.db > l.GND.db + 5.0 and l.TWR.side == 0 and l.GND.side * l.ramp.side == -1, "the one in front is not in front: %s" % l)
	c.ch.ramp.q.clear(); c.ch.ramp.cur = {}; c.say("ramp", "ramp", "Somebody is hurt at A5.", {"lvl": 2}); rig.go(1.0); l = e.levels(); ok(l.ramp.db > l.TWR.db + 4.0 and l.ramp.side == 0, "the important one does not come forward: %s" % l)
	rig.go(6.0); c.say("TWR", "walter", "One two three, four five six."); rig.go(1.0); l = e.levels(); ok(l.GND.db < l.TWR.db - 14.0, "the others do not step back while the front one speaks: %s" % l)
	c.open("TWR"); l = e.levels(); ok(l.GND.db < -15.0, "my own button does not silence the others: %s" % l); c.shut()
	c.set_volume("ramp", 2.0); ok(e.levels().ramp.db < -20.0 and c.volume("ramp") == 2.0, "the volume does nothing"); c.set_volume("GND", 4.0); ok(Radio.channels[&"GND"].volume == 4.0, "the volume of a frequency is not the one of the radio")
	c.away = true; c.hear(); ok(not Radio.is_audible(&"TWR"), "one hears the desk from another floor"); c.set_.c = c; c.set_.show_radio(); c.away = false; ok(c.hears("TWR") and not c.hears("GND"), "the hand radio plays more than its own channel"); c.set_.next_channel(); ok(c.front == "GND" and c.set_.up, "the hand radio does not change channels"); ok(not c.set_.partners().is_empty() and not c.set_.says.is_empty(), "nothing to say on the hand radio"); c.set_.put_away(); ok(c.hears("TWR") and not c.far, "after the hand radio the desk is silent")
	Radio.set_monitor(&"APP", true); c.tick(0.5); ok(c.ch.APP.on, "a switch on a voice panel does not count here"); Radio.set_monitor(&"APP", false); c.tick(0.5); ok(not c.ch.APP.on, "switching off on a voice panel does not count here")
	# with real loudspeakers: what is said on the ramp comes out of a speaker, on the bus of its side
	var env := OS.get_environment("HALDEN_VOICES"); OS.set_environment("HALDEN_VOICES", "off"); DirAccess.make_dir_recursive_absolute(RadioVoices.CACHE); RadioVoices.clear_cache(); Radio.start_voices(true); var rv: RadioVoices = Radio.voices; var tree: SceneTree = Engine.get_main_loop()
	for i in 200: if not rv.ready_to_speak: await tree.process_frame
	OS.set_environment("HALDEN_VOICES", env)
	ok(AudioServer.get_bus_index(&"RadioL") > 0 and AudioServer.get_bus_index(&"RadioR") > 0, "no buses for the sides")
	if rv != null and rv.enabled and rv.ready_to_speak:
		c.take("TWR"); c.set_volume("ramp", 7.0); rig.go(8.0); c.ch.ramp.q.clear(); c.ch.ramp.cur = {}; c.say("ramp", "ramp", "Fuel one, go to A5, please."); var t0 := Time.get_ticks_msec(); var heard := false; var past := 0.0
		while Time.get_ticks_msec() - t0 < 20000 and not heard:
			await tree.process_frame; var now := (Time.get_ticks_msec() - t0) / 1000.0
			while past < now: rig.go(1.0); past += 1.0                 # as fast as the clock on the wall
			heard = e.lanes.has("ramp") and e.lanes.ramp.is_speaking()
		ok(heard, "nothing comes out of the loudspeaker of the ramp"); if heard: e._slow = 0.0; e._process(0.2); ok(e.lanes.ramp.out in [&"RadioL", &"RadioR"], "the ramp does not stand beside the front: %s" % e.lanes.ramp.out)
	else: print("  (this computer cannot speak: the loudspeaker itself is not tested)")
	var w := Radio.monitored(&"GND"); _end(); ok(w and not Radio.monitored(&"GND"), "the radio keeps listening after the boss has gone")
	if rv != null: Radio.stop_all(); Radio.voices = null; rv.queue_free(); for p in Radio.channels: if Radio.channels[p].speaker != null: Radio.channels[p].speaker.queue_free(); Radio.channels[p].speaker = null

# ------------------------------------------------------------------ on the frequency
func _find(f: Callable, most := 900.0) -> Aircraft:
	var o: Array = [null]; rig.until(func() -> bool:
		for a: Aircraft in Sim.aircraft: if a.controller != &"" and f.call(a): o[0] = a; return true
		return false, most); return o[0]
func _back(ch: String, a: Aircraft, t: float) -> bool: return c.lines(ch).any(func(e: Dictionary) -> bool: return e.t >= t and e.ac == a.id and not e.me and e.name == a.callsign)
func _air() -> void:
	await _begin({"traffic": 0.9}); var a := _find(func(x: Aircraft) -> bool: return x.phase in [P.TAXI_OUT, P.TAXI_IN] and x.gs > 8.0 and x.controller == &"GND" and x.emergency == ""); ok(a != null, "nobody taxis")
	if a != null:
		var t := b.time; var r := c.air.say("GND", "step", "ac%d" % a.id, "hold"); ok(r.ok, "hold: " + r.text); rig.go(14.0)
		ok(a.gs < 1.0, "%s goes on rolling at %.0f after I told him to hold" % [a.callsign, a.gs]); ok(_has("GND", "hold position", true), "my own words are not on Ground"); ok(_has("GND", "tower supervisor", true), "I do not say who I am"); ok(_back("GND", a, t), "%s does not answer me" % a.callsign); ok(c.air.mine.has(a.id), "nobody remembers that he is mine")
		if c.air.mine.has(a.id): c.air.mine[a.id].told = true
		rig.go(40.0); ok(a.gs < 1.0, "%s was sent on by the controller although he knows" % a.callsign); c.air.say("GND", "step", "ac%d" % a.id, "go"); rig.go(25.0); ok(a.gs > 1.0 or a.phase != P.TAXI_OUT or c.air._why("GND", a) != "", "%s does not roll again" % a.callsign); ok(not c.air.mine.has(a.id), "he is still mine")
	a = _find(func(x: Aircraft) -> bool: return x.phase == P.FINAL and x.alt() > 1300.0 and x.controller == &"TWR" and x.emergency == ""); ok(a != null, "nobody is on final")
	if a != null: var t := b.time; c.air.say("TWR", "step", "ac%d" % a.id, "around"); rig.go(12.0); ok(a.phase == P.GO_AROUND, "%s does not go around" % a.callsign); ok(_back("TWR", a, t), "%s goes around without a word" % a.callsign)
	a = _find(func(x: Aircraft) -> bool: return x.phase == P.ARRIVAL and x.alt() > 4000.0 and x.controller == &"APP" and x.emergency == ""); ok(a != null, "nobody is on approach")
	if a != null:
		var t := b.time; c.air.say("APP", "step", "ac%d" % a.id, "souls"); rig.go(16.0); ok(c.lines("APP").any(func(e: Dictionary) -> bool: return e.t >= t and e.ac == a.id and str(e.text).contains("people on board")), "%s does not say how many are on board" % a.callsign)
		c.air.say("APP", "step", "ac%d" % a.id, "circle"); rig.go(6.0); if c.air.mine.has(a.id): c.air.mine[a.id].told = true
		var turned := 0.0; var h := a.heading; var at := a.pos; for n in 140: rig.go(1.0); turned += wrapf(a.heading - h, -180.0, 180.0); h = a.heading
		ok(turned < -300.0, "%s has turned %.0f degrees in two minutes" % [a.callsign, turned]); ok(Units.dist_nm(a.pos, at) < 6.0, "%s circles %.1f miles away" % [a.callsign, Units.dist_nm(a.pos, at)]); c.air.say("APP", "step", "ac%d" % a.id, "back"); rig.go(5.0); ok(not c.air.mine.has(a.id), "he is not given back")
		var w: String = b.staff.seat.APP; ok(b.staff.p.has(w), "nobody works at Approach")
	ok(c.lines("APP").all(func(e: Dictionary) -> bool: return e.text != ""), "empty lines"); _end()

# ------------------------------------------------------------------ into the ear of a controller
func _whisper() -> void:
	await _begin({"traffic": 0.9}); var a := _find(func(x: Aircraft) -> bool: return x.phase in [P.TAXI_OUT, P.TAXI_IN] and x.gs > 8.0 and x.controller == &"GND" and x.emergency == "")
	if a != null:
		var t := b.time; ok(c.air.say("GND", "whisper", "ac%d" % a.id, "w:hold").ok, "whisper"); rig.go(30.0); ok(a.gs < 1.0, "the controller does not stop %s" % a.callsign); ok(c.lines("GND").any(func(e: Dictionary) -> bool: return e.t >= t and e.me and e.how == "low"), "my whisper is not marked"); ok(c.lines("GND").any(func(e: Dictionary) -> bool: return e.t >= t and not e.me and e.how == "low"), "his answer is not in the channel")
		ok(c.lines("GND").any(func(e: Dictionary) -> bool: return e.t >= t and e.how == "air" and e.name == b.staff.p[b.staff.seat.GND].short and str(e.text).contains("hold")), "the controller has not said it on the frequency"); ok(not c.lines("GND").any(func(e: Dictionary) -> bool: return e.t >= t and e.me and e.how == "air"), "my whisper went out on the frequency")
		c.air.say("GND", "whisper", "ac%d" % a.id, "w:back"); rig.go(12.0); ok(not c.air.mine.has(a.id), "he does not take him back")
	c.air.say("TWR", "whisper", "", "say:no_takeoff"); rig.go(12.0); ok(Sim.ai.asked.get("no_takeoff", false), "Tower still lets them go"); ok(c.lines("TWR").any(func(e: Dictionary) -> bool: return e.how == "low" and not e.me), "Tower does not answer in the channel"); c.air.say("TWR", "whisper", "", "say:go_takeoff"); rig.go(12.0); ok(not Sim.ai.asked.get("no_takeoff", false), "Tower still holds them")
	c.air.say("desks", "whisper", str(b.staff.seat.APP), "say:how"); rig.go(9.0); ok(c.last("desks").get("who", "") == b.staff.seat.APP or _has("desks", ""), "Approach does not answer at the desk"); _end()

# ------------------------------------------------------------------ two voices, one plane
func _clash() -> void:
	await _begin({"traffic": 0.9}); var a := _find(func(x: Aircraft) -> bool: return x.phase == P.TAXI_OUT and x.gs > 8.0 and x.controller == &"GND" and x.emergency == "")
	if a == null: ok(false, "nobody taxis out"); _end(); return
	c.air.say("GND", "step", "ac%d" % a.id, "hold"); c.air.mine[a.id].told = false; var s: float = b.day.fig.safety; var t := rig.until(func() -> bool: return c.air.clashes > 0, 90.0); ok(t > 5.0, "the controller who has heard nothing keeps off all the same (%.0f)" % t); rig.go(25.0); ok(b.day.fig.safety < s, "two voices for one plane cost nothing")
	ok(c.lines("GND").any(func(e: Dictionary) -> bool: return e.ac == a.id and (str(e.text).contains("we were told to") or str(e.text).contains("who is right"))), "%s does not ask which of us is right" % a.callsign); _end()

# ------------------------------------------------------------------ to all
func _everybody() -> void:
	await _begin({"traffic": 0.9}); c.air.say("desks", "all", "", "hold"); rig.go(14.0); ok(Sim.ai.asked.get("no_takeoff", false) and Sim.ai.asked.get("no_push", false) and Sim.ai.asked.get("no_clearance", false), "not every desk holds: %s" % Sim.ai.asked)
	var said := {}; for e: Dictionary in c.lines("desks"): if not e.me: said[e.who] = true
	ok(said.size() >= 3, "only %d answer when everybody is told to hold" % said.size()); c.air.say("desks", "all", "", "free"); ok(Sim.ai.asked.is_empty(), "they still hold: %s" % Sim.ai.asked); rig.go(8.0)
	c.air.say("desks", "all", "", "one"); rig.go(5.0); ok(c.air._one() != "", "both runways are still used"); c.air.say("desks", "all", "", "both"); ok(c.air._one() == "", "one runway stays for ever"); rig.go(9.0)
	_find(func(x: Aircraft) -> bool: return x.phase in [P.TAXI_OUT, P.TAXI_IN] and x.gs > 8.0 and x.controller == &"GND"); var l := Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.controller == &"GND" and x.phase in [P.TAXI_OUT, P.TAXI_IN] and Airport.pair_of(x.pos, 20.0) == ""); c.air.say("GND", "all", "", "hold"); rig.go(25.0)
	for x: Aircraft in l: ok(x.gs < 1.0 or x.controller != &"GND", "%s rolls on while everybody holds" % x.callsign)
	c.air.say("GND", "all", "", "go"); rig.go(6.0); ok(not c.air.mine.values().any(func(m: Dictionary) -> bool: return m.pos == "GND"), "nobody is released")
	for q: Array in [["ramp", "roll"], ["fire", "roll"], ["tech", "roll"], ["all", "roll"]]: var n := c.lines(q[0]).size(); c.air.say(q[0], "all", "", q[1]); rig.go(30.0); ok(c.lines(q[0]).size() >= n + 2, "nobody says where he is on %s" % q[0])
	c.air.say("all", "hall", "", "h:thanks"); ok(_has("all", "good work tonight", true), "the loudspeaker is not in the book"); var q := c.air.targets("ramp", "step").filter(func(x: Dictionary) -> bool: return str(x.key).begins_with("fuel")); c.air.say("ramp", "step", q[0].key, "where"); rig.go(6.0); ok(c.lines("ramp").any(func(e: Dictionary) -> bool: return e.who == q[0].key), "%s does not say where it is" % q[0].name); _end()

# ------------------------------------------------------------------ 121.5
func _guard() -> void:
	await _begin({"traffic": 0.9}); var a := _find(func(x: Aircraft) -> bool: return x.phase == P.ARRIVAL and x.alt() > 4000.0 and x.controller == &"APP" and x.emergency == ""); if a == null: ok(false, "nobody in the air"); _end(); return
	c.air.say("guard", "step", "ac%d" % a.id, "circle"); rig.go(14.0); ok(_has("guard", "on guard", true) and _back("guard", a, 0.0), "no answer on guard: %s" % [c.lines("guard").map(func(e: Dictionary) -> String: return "%s %s: %s" % [e.ac, e.name, e.text])]); ok(c.air.mine.has(a.id), "he does nothing about it")
	a.emergency = "radio"; c.air.say("guard", "step", "ac%d" % a.id, "back"); rig.go(16.0); ok(_has("guard", "wings") or _has("guard", "lights"), "one with a dead transmitter gives no sign"); a.emergency = ""; _end()

# ------------------------------------------------------------------ what nobody has reported
func _tips() -> void:
	await _begin({}, true); rig.go(30.0); b.incidents._soon.clear(); b.director._next = 9999.0
	for k: String in ["bags", "pump_stops"]:
		if not b.incidents.can(k): print("  (%s cannot happen now)" % k); continue
		c.chat.rng_real = 1.0; c.chat._tip = 9999.0; var ch: String = BossChatter.TIPS[k][0]; c.ch[ch].q.clear(); c.chat.begin(k); rig.go(9.0); var l := c.chat.open(ch); ok(l.size() == 1, "%s: nothing is said about it" % k); ok(b.incidents._soon.any(func(s: Dictionary) -> bool: return s.kind == k), "%s: only words" % k); if l.is_empty(): continue
		if k == "bags": c.air.say(ch, "step", "ramp", "tip%d" % l[0].id); rig.go(400.0); ok(not b.incidents.list.any(func(i: Dictionary) -> bool: return i.kind == k) and not b.incidents.done.any(func(i: Dictionary) -> bool: return i.kind == k), "it happens although somebody has looked at it"); ok(_has(ch, "belt's off"), "nobody answers")
		else: var t := rig.until(func() -> bool: return b.incidents.list.any(func(i: Dictionary) -> bool: return i.kind == k), 400.0); ok(t > 40.0, "%s: nothing comes of it (%.0f)" % [k, t]); ok(c.chat.open(ch).is_empty(), "%s can still be heeded" % k)
	_end()

# ------------------------------------------------------------------ saved
func _keeping() -> void:
	await _begin({}, true); rig.go(60.0); c.listen("ramp", true); c.set_volume("ramp", 4.0); c.set_volume("GND", 3.0); c.take("fire"); c.mine("fire", "Remember this.")
	var d: Dictionary = JSON.parse_string(JSON.stringify(BossMemory.of(b))); _end(); await _begin({}, true); BossMemory.into(b, d, 0.0); c = b.channels
	ok(c.front == "fire" and c.ch.ramp.on and c.volume("ramp") == 4.0 and Radio.channels[&"GND"].volume == 3.0, "the switches are forgotten"); ok(_has("fire", "remember this", true), "what was said is forgotten"); c.lay({"front": 5, "of": {"TWR": 3, "ramp": {"on": "x", "log": [1, []]}}, "tips": "no"}); ok(c.front == "TWR", "a broken file breaks it"); _end(); Radio.channels[&"GND"].volume = 7.0

# ------------------------------------------------------------------ nobody talks nonsense
func _nonsense() -> void:
	for over: Dictionary in [{"boss_bot": "trust"}, {"boss_bot": "trust", "weather": "storm", "seed": 3, "boss_level": "hard"}]:
		await _begin(over); var l := []; c.said.connect(func(id: String, e: Dictionary) -> void: if not id in BossChannels.AIR and id != "atis" and b.time > 5.0: l.append([id, e.who, e.text, e.t]))
		rig.go(1800.0); var last := {}; var n := {}
		for q: Array in l:
			var t: String = q[2]; ok(not "%" in t.replace(" percent", "") and not "  " in t and not "<" in t and not "null" in t.to_lower() and not ", ," in t and not ".." in t.replace("...", ""), "%s: broken words “%s”" % [q[0], t]); ok(t[-1] in "?!.\"”", "%s: “%s” ends in the middle" % [q[0], t]); ok(t[0] == t[0].to_upper(), "%s: “%s” begins small" % [q[0], t]); ok(t.length() < 190 or q[0] == "guard" and t.to_lower().begins_with("pan-pan") or t.to_lower().begins_with("mayday"), "%s: far too long “%s”" % [q[0], t])
			ok(last.get(q[0], "") != t or t.split(" ").size() < 3, "%s: said twice in a row “%s”" % [q[0], t]); last[q[0]] = t; n[q[0]] = n.get(q[0], 0) + 1
		var talk := l.size(); print("  %d lines in half an hour: %s, brain %.2f ms" % [talk, n, b.cost_ms]); ok(talk > 110 and talk < 460, "%d lines in half an hour" % talk); for id: String in ["ramp", "field", "desks", "tech", "center"]: ok(n.get(id, 0) >= 6, "%s is silent (%d)" % [id, n.get(id, 0)])
		var t0 := Time.get_ticks_usec(); for k in 400: c.tick(0.0)
		var ms := (Time.get_ticks_usec() - t0) / 400000.0; print("  one step of the channels %.3f ms, twice a second" % ms); ok(ms < 1.5, "a step costs %.2f ms" % ms); _end()

func _read() -> Array:
	var over := {"boss_bot": "trust"}; var mins := 30
	for q: String in OS.get_cmdline_user_args():
		for k: String in ["seed", "weather", "hour", "traffic", "boss_level"]: if q.begins_with("--%s=" % k): var v := q.get_slice("=", 1); over[k] = float(v) if k in ["hour", "traffic"] else (int(v) if k == "seed" else v)
		if q.begins_with("--mins="): mins = int(q.get_slice("=", 1))
	await _begin(over); var n := {}
	c.said.connect(func(id: String, e: Dictionary) -> void:
		n[id] = n.get(id, 0) + 1; if id in BossChannels.AIR: return
		print("%s %-8s %s%-16s %s" % [b.clock(e.t), id, "!" if e.lvl >= 2 else " ", e.name, e.text]))
	rig.go(mins * 60.0); print(n, " tips heeded ", c.chat.heeded, " clashes ", c.air.clashes, " cost ms ", b.cost_ms); _end(); return []
