class_name BossChatter
extends RefCounted
## What the people of the airport say to each other on their channels, whether the boss listens or not. Nothing is made up: who waits for fuel, what stands at which gate, how the runway looks, who is worn out,
## all of it is read from the simulation at the moment it is said. A sentence comes back after half an hour at the earliest (AGAIN), and each channel has its quiet minutes.
## Now and then somebody says something that no report has said yet (TIPS): a hose that drips, a pump that sounds wrong. Then it is a matter of minutes. Who has heard it can have it looked at before
## it becomes an incident:   chat.tips   [{id, kind, ch, who, t, until, fix}]      chat.heed(id)   "stop pumping and change that hose"

const P := Aircraft.Phase
const AGAIN := 1800.0
const TYPE := {"A320": "an A320", "A321": "an A321", "B738": "a 737", "E190": "an Embraer", "CRJ9": "a regional jet", "AT76": "a turboprop", "A333": "an A330", "B789": "a 787", "B77W": "a triple seven", "B748": "a 747", "B763": "a 767", "C56X": "a small jet", "C172": "a Cessna"}
const SHARE := {"ramp": 2.8, "field": 2.0, "desks": 2.6, "tech": 1.3, "security": 1.3, "center": 1.6, "fire": 1.1, "guard": 0.8}
## kind of incident: [channel, who says it, what he says (one of them), what the boss can have done, what they answer, minutes it costs]
const TIPS := {
	"fuel_spill": ["ramp", "fuel2", [[["fuel2", "Come on, not again. This hose is dripping at the coupling."], ["ramp", "Badly?"], ["fuel2", "A few drops. I'll finish this one, then I'll look at it."]], [["fuel2", "Does anybody else smell fuel? I think it's my hose."], ["ramp", "It's a fuel truck, of course it smells."]]], "Stop pumping and change that hose", "OK, pump's off. I'm getting the spare one.", 3.0],
	"bags": ["ramp", "bags1", [[["bags1", "Belt three's making that noise again."], ["ramp", "Which noise?"], ["bags1", "The expensive one."]], [["bags3", "The belt keeps stopping for a second, and then it goes on."], ["ramp", "Give it a kick."], ["bags3", "I did. That's why it goes on."]]], "Stop that belt and look at it now", "Belt's off. We'll carry them by hand for a few minutes.", 3.0],
	"tow_broken": ["ramp", "tug", [[["tug", "The pin on this tow bar is bent."], ["ramp", "Will it hold?"], ["tug", "It held yesterday."]]], "Don't pull with that bar. Take the other one", "Fair enough. I'm driving over for the other one.", 4.0],
	"bridge": ["ramp", "gate", [[["gate", "The bridge jerks when I lower it. Is that normal?"], ["ramp", "What kind of jerk?"], ["gate", "The kind where everybody grabs the rail."]]], "Leave that bridge up until somebody has looked at it", "All right, I'll take them down the stairs.", 4.0],
	"debris": ["field", "snow", [[["snow", "I passed something shiny on the runway just now. Couldn't stop for it."], ["ops1", "Where?"], ["snow", "Somewhere in the middle. Might have been a puddle."]], [["snow", "One of my brushes has lost a few wires. I hope that wasn't on the runway."]]], "Drive back and find it", "Turning around. I'll look for it.", 4.0],
	"birds": ["field", "ops1", [[["ops1", "There's a whole flock walking about in the wet grass. They haven't noticed the runway yet."]], [["ops1", "Gulls, a lot of them, coming in from the bay. They're sitting down right beside the runway."], ["electric", "They like you."]]], "Drive them off now", "On it. I'll make some noise.", 3.0],
	"drain": ["field", "electric", [[["electric", "The grate by the runway's half full of leaves."], ["ops1", "Is the water still going down?"], ["electric", "Slowly."]]], "Clear that grate before it backs up", "OK. I've got a rake somewhere.", 5.0],
	"pump_stops": ["tech", "olav", [[["olav", "Pump two sounds like a coffee grinder."], ["bea", "Since when?"], ["olav", "Since I started listening."]], [["bea", "Did you hear the pump down there? It's grinding."], ["olav", "It's been grinding since March."]]], "Look at that pump now, not later", "All right. I'm taking my tools down.", 6.0],
	"breaker_trips": ["tech", "bea", [[["bea", "The board on eleven is warm to the touch."], ["olav", "Warm or hot?"], ["bea", "I took my hand away, if that helps."]]], "Take some load off that board", "Good. I'll move two circuits over.", 5.0],
	"water_filter": ["tech", "bea", [[["bea", "The water in the sight glass is brown again."], ["olav", "Light brown?"], ["bea", "Coffee brown."]]], "Change the filter now", "I'm on it. That's a wet job.", 5.0],
	"lift_stuck": ["tech", "olav", [[["olav", "The elevator stopped between two floors just now. For a second. Then it went on."], ["bea", "Were you in it?"], ["olav", "That's how I know."]]], "Take the elevator out of use and check it", "Hanging the sign on the door. I'll look at the brake.", 5.0],
	"fence_hole": ["security", "guard", [[["guard", "The dog keeps pulling me over to the west fence. I can't see anything from here."]], [["guard", "The wire's loose at one post on the west side. I tied it up with my belt."]]], "Walk along that fence and fix it properly", "OK. I'm taking the wire and the pliers.", 5.0],
	"drone": ["security", "guard", [[["guard", "There's a guy in the parking lot with a big black case. Says he's taking pictures of the sunset."], ["police", "Has he got the case open?"], ["guard", "Not yet."]]], "Go and talk to him", "I'm walking over.", 2.0],
	"bag_alone": ["security", "terminal", [[["terminal", "That blue suitcase by the pillar was there an hour ago."], ["guard", "Is anybody near it?"], ["terminal", "A lady with a book. She says it isn't hers."]]], "Ask everybody around it whose it is", "On my way. I'll ask loudly.", 2.0],
	"fire_engine": ["fire", "engine2", [[["engine2", "Engine 2 needed three tries to start this morning."], ["chief", "And now?"], ["engine2", "Four."]]], "Get a mechanic to that engine now", "He's under it already. Give him ten minutes.", 6.0],
}

var c: BossChannels
var b: BossBrain:
	get: return c.b
var tips: Array = []
var heeded := 0
var rng_real := 0.8                      ## share of the hints that are true
var _next := 12.0
var _tip := 0.0
var _tips := 1
var _used := {}                          ## topic#number -> when it was said last
var _topic := {}                         ## topic + about whom -> when
var _crew := {}                          ## crew -> what it did when we looked last
var _seen := {}                          ## plane -> phase, for those who push and wave
var _rot := 0

func _init(ch: BossChannels) -> void: c = ch; _tip = c.b.rng_next.randf_range(200.0, 330.0)
func release() -> void: tips.clear(); c = null

# ------------------------------------------------------------------ saying it
func _span(s: float) -> String: return BossBrain.span(s)
static func _n(n: int, what := "") -> String: return BossTalk._n(n, what)
static func _up(t: String) -> String: return BossBrain.up(t)
func _seat(d: String) -> String: var w: String = b.staff.seat.get(d, ""); return w if b.staff.p.has(w) else ""
func _short(id: String) -> String: return b.staff.p[id].short if b.staff.p.has(id) else ""
func _free(id: String) -> bool: var x: Dictionary = b.staff.p[id]; return x.state == "free" and x.task.is_empty() and x.desk == ""
func _here(id: String) -> bool: return b.staff.p.has(id) and not b.staff.p[id].state in ["away", "aside"]
## Has nobody talked about this for so long? Then somebody may
func _due(topic: String, wait: float) -> bool: return b.time - float(_topic.get(topic, -9e9)) > wait
## One of these conversations, the one that has been away the longest. all: [[[who, what], ...], ...]
func _say(id: String, topic: String, all: Array, o := {}) -> bool:
	if topic in BossLines.LIGHT and b.lines.grave(): return false                            # nobody makes conversation while people are in danger
	var best := -1; var t := b.time - AGAIN; var k0 := c.rng.randi() % maxi(1, all.size())
	for n in all.size(): var k := (k0 + n) % all.size(); var at: float = _used.get("%s#%d" % [topic, k], -9e9); if at < t: t = at; best = k
	if best < 0: return false
	_used["%s#%d" % [topic, best]] = b.time; _topic[topic] = b.time; var first := true
	for l: Array in all[best]:
		if l[0] == "" or b.staff.p.has(l[0]) and not _here(l[0]): break                  # nobody there who could say it
		c.say(id, l[0], l[1], o.merged({"talk": true, "gap": 0.4 if first else c.rng.randf_range(0.5, 1.9)})); first = false
	return not first

# ------------------------------------------------------------------ time
func tick(dt: float) -> void:
	for t: Dictionary in tips.duplicate(): if b.time > t.until: tips.erase(t); b.touch("channels")
	if c.b.lesson.calm(): return
	_crews(); _ramp_moves()
	_tip -= dt; if _tip <= 0.0: _tip = b.rng_next.randf_range(210.0, 400.0); if not tip(): _tip = 40.0
	_next -= dt; if _next > 0.0: return
	_next = c.rng.randf_range(11.0, 24.0); var pool := []; var sum := 0.0
	for id: String in SHARE:
		if not c.quiet(id) or b.time - c.ch[id].last_t < 14.0 or not b.reports({"ramp": "ramp", "field": "airfield", "fire": "fire", "security": "security", "center": "liaison"}.get(id, "controllers"), ""): continue
		var v: float = SHARE[id] * clampf((b.time - c.ch[id].last_t) / 90.0, 0.3, 2.5); pool.append([id, v]); sum += v
	for n in 3:
		var r := c.rng.randf() * sum
		for q: Array in pool.duplicate():
			r -= q[1]; if r > 0.0: continue
			if _about(q[0]): return
			pool.erase(q); sum -= q[1]; break
	_next = 4.0
## Goes through what there is to talk about on this channel, each time from another place
func _about(id: String) -> bool:
	var l: Array = {"ramp": [_late_one, _gate_agent, _tow, _coming_in, _ramp_air, _one_pump, _bus, _ramp_idle], "field": [_waits_there, _water, _birds, _lamps, _wind, _patrol, _snow, _at_work.bind("ops1", "field"), _at_work.bind("electric", "field"), _electric], "fire": [_out_there, _troubled, _refill, _short_one, _drill, _fog_drive],
		"tech": [_at_work.bind("bea", "tech"), _at_work.bind("olav", "tech"), _diesel, _worn, _heat, _stairs, _workshop], "security": [_waiting_people, _ambulance, _gate, _police, _lost], "center": [_next_in, _circling, _agreed, _shortcut, _office, _neighbour, _airline],
		"desks": [_crossing, _gap, _too_many, _no_gate, _one_door, _tired, _needs_all, _quiet_desks, _busy_desks], "guard": [_not_heard, _wrong_button]}[id]
	_rot += 1; for n in l.size(): if (l[(_rot + n) % l.size()] as Callable).call(): return true
	return false

# ------------------------------------------------------------------ the ramp
func _t(id: int) -> Dictionary: return b.ramp.turns.get(id, {})
func _gate_of(id: int) -> String: return place(b.ramp._stand(id))
## "gate 8", "stand 31": a number alone says nothing over a radio
static func place(stand: String) -> String: return "" if stand == "" else ("gate " if str(Airport.stands.get(stand, {}).get("kind", "")) == "gate" else "stand ") + stand
func _crews() -> void:
	for q: Dictionary in b.ramp.crews:
		var was: Array = _crew.get(q.id, []); if not was.is_empty() and was[0] == q.state and was[1] == q.ac: continue
		_crew[q.id] = [q.state, q.ac]; if was.is_empty() or not c.quiet("ramp") or b.time - c.ch.ramp.last_t < 9.0 or c.rng.randf() < 0.35: continue
		_crew_says(q, was)
func _crew_says(q: Dictionary, was: Array) -> void:
	var me := "%s%d" % [q.kind, q.n]; var name_ := c.called(me); var g := _gate_of(q.ac if q.ac != 0 else int(was[1])); if g == "" and q.state != "down": return
	match q.state:
		"way":
			var a: Aircraft = Sim.by_id(q.ac); var due: float = a.sched_time - Sim.time if a != null else 900.0
			var o := [[["ramp", "%s, take %s next." % [name_, g]], [me, "Rolling."]], [[me, "%s. Who's next?" % name_], ["ramp", "%s." % _up(g)], [me, "Of course. The far end."]], [["ramp", "%s, over to %s, please." % [name_, g]], [me, "On my way. Is there somebody to wave me in?"], ["ramp", "There's a light on the wall. Use that."]], [[me, "I've got %s on my list. Is that still right?" % g], ["ramp", "Still right."]], [["ramp", "%s, when you can, %s." % [name_, g]], [me, "I can."]]]
			if due < 720.0: o.append([["ramp", "%s, %s, and they want to leave in %s." % [name_, g, _span(due)]], [me, "They always do."]])
			_say("ramp", "go", o)
		"work":
			_say("ramp", "start" + q.kind, {"fuel": [[[me, "Hose is on at %s." % g]], [[me, "Hooked up at %s. Somebody left a belt loader right where I need to stand." % g]], [[me, "Pumping at %s. Don't walk over the hose, please." % g]], [[me, "%s, connected and grounded at %s." % [name_, g]], ["ramp", "Thanks."]]],
				"bags": [[[me, "Belt's up at %s. That's a full hold." % g]], [[me, "One of the bags at %s is buzzing." % g], ["ramp", "Toothbrush."], [me, "It's always a toothbrush."]], [[me, "Starting on %s. Two hundred bags and three of us." % g]], [[me, "We're at %s. First cart's coming off." % g]]],
				"clean": [[[me, "We're in at %s. It looks like somebody had a birthday in here." % g]], [[me, "Cleaners on board at %s. Give us a few minutes." % g]], [[me, "Starting at the back on %s." % g]]]}[q.kind])
		"free": if was[0] == "work":
			_say("ramp", "done" + q.kind, {"fuel": [[[me, "%s is full. Hose is off." % _up(g)], ["ramp", "Good. Get out from under the wing."]], [[me, "Done at %s. Papers are with the captain." % g]], [[me, "Cap's on at %s. I'm pulling out." % g]], [[me, "%s's had enough. Disconnecting." % _up(g)]]],
				"bags": [[[me, "Hold's closed at %s." % g]], [[me, "%s is loaded. My back says hello." % _up(g)]], [[me, "That's the last cart for %s." % g], ["ramp", "Sure?"], [me, "I counted twice."]]],
				"clean": [[[me, "%s is clean. You can let them on." % _up(g)]], [[me, "We're out of %s. Found two phones and a shoe." % g], ["ramp", "One shoe?"], [me, "One shoe."]], [[me, "%s is done." % _up(g)]]]}[q.kind])
		"down": _say("ramp", "down", [[[me, "It's not going anywhere like this. I need the workshop."], ["ramp", "I'll call them. Don't leave it on the road."]], [[me, "I'm standing here with the hazards on."], ["ramp", "At least you're visible."]], [[me, "Can somebody pick me up? This one stays where it is."]]])
func _ramp_moves() -> void:
	for a: Aircraft in Sim.aircraft:
		var was: int = _seen.get(a.id, -1); if was == a.phase: continue
		_seen[a.id] = a.phase; if was < 0 or not c.quiet("ramp") or b.time - c.ch.ramp.last_t < 12.0 or not _here("tug"): continue
		if a.phase == P.PUSHBACK and _due("push", 80.0): _say("ramp", "push", [[["tug", "Pushing %s now. Wing walkers, eyes open." % a.callsign]], [["tug", "Brakes are off on %s. Here we go." % a.callsign]], [["tug", "%s is moving. Stay behind the red line." % a.callsign]], [["tug", "Pushing from %s." % place(a.stand)], ["ramp", "Finally, one that leaves."]]])
		elif was == P.PUSHBACK and _due("push", 80.0): _say("ramp", "off", [[["tug", "Bar's off %s. He waved." % a.callsign]], [["tug", "%s is on his own now." % a.callsign]], [["tug", "I'm clear of %s. Where next?" % a.callsign], ["ramp", "Stay there a minute."]]])
	if _seen.size() > 300: _seen.clear()
func _late_one() -> bool:
	if not _due("late", 100.0): return false
	var worst := {}; for t: Dictionary in b.ramp.turns.values(): if t.late > 45.0 and (worst.is_empty() or t.late > worst.late) and _due("late" + t.cs, 420.0): worst = t
	if worst.is_empty(): return false
	var k := b.ramp.missing(worst); var g := _gate_of(worst.id); if g == "" or k == "": return false
	_topic["late" + worst.cs] = b.time; var other := ""; var left := 0.0; var og := ""
	for q: Dictionary in b.ramp.crews: if q.kind == k and q.state == "work" and q.ac != worst.id: var j: Dictionary = _t(q.ac).get("jobs", {}).get(k, {}); if not j.is_empty(): other = "%s%d" % [q.kind, q.n]; left = j.left; og = _gate_of(q.ac)
	var what: String = {"fuel": "fuel", "bags": "bags", "clean": "cleaners", "board": "last passengers"}[k]; var o := [[["gate", "The captain at %s wants to know where his %s are." % [g, what] if k != "fuel" else "The captain at %s wants to know where his fuel is." % g], ["ramp", "Tell him he's next."], ["gate", "I told him that already."]], [["ramp", "%s should be gone by now. What's missing?" % worst.cs], ["gate", "The %s." % what]]]
	if other != "": o.append([["ramp", "Who's going to %s? They're still waiting for %s." % [g, what]], [other, "I'm at %s. %s, then I'm yours." % [og, _up(_span(left))]]]); o.append([["ramp", "%s is going to lose its slot if nobody shows up at %s." % [worst.cs, g]], [other, "I can't be in two places."], ["ramp", "Try."]])
	elif k in ["fuel", "bags"]: o.append([["ramp", "%s has been waiting for %s, and I've got nobody left to send." % [_up(g), what]]])
	return _say("ramp", "late", o)
func _gate_agent() -> bool:
	if not _due("agent", 170.0): return false
	for t: Dictionary in b.ramp.turns.values():
		var g := _gate_of(t.id); if g == "": continue
		if t.jobs.clean.state == "work": return _say("ramp", "agent", [[["gate", "Can I start boarding at %s?" % g], [t.jobs.clean.crew, "Not yet. We've still got the back rows."]], [["gate", "They're all standing at the door at %s already." % g], [t.jobs.clean.crew, "They can go on standing. Three minutes."]]])
		if t.jobs.board.state == "work": return _say("ramp", "agentb", [[["gate", "Boarding at %s. One family's missing, I'm calling them again." % g]], [["gate", "%s is boarding. It's going faster than usual." % _up(g)], ["ramp", "Don't jinx it."]], [["gate", "Somebody at %s wants to bring a surfboard into the cabin." % g], ["ramp", "No."], ["gate", "That's what I said."]]])
	return false
func _tow() -> bool:
	if not _due("tow", 260.0) or not _free("tug"): return false
	var l := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.PARKED and a.request == &"PUSH"); if l.is_empty(): return false
	var a: Aircraft = l[0]; return _say("ramp", "tow", [[["tug", "I'm on the bar at %s, waiting for the word from Ground." % place(a.stand)], ["ramp", "How long?"], ["tug", "%s so far." % _up(_span(Sim.time - a.request_time))]], [["tug", "%s is closed up and ready. We're just standing here now." % a.callsign]]])
func _coming_in() -> bool:
	if not _due("in", 150.0): return false
	for a: Aircraft in Sim.aircraft:
		if a.phase != P.TAXI_IN or a.stand == "" or not _due("in" + a.callsign, 900.0): continue
		_topic["in" + a.callsign] = b.time; var o := b.w.at_stand(a.stand)
		if o != null and o != a: return _say("ramp", "intaken", [[["ramp", "%s is rolling to %s, and %s is still standing on it." % [a.callsign, place(a.stand), o.callsign]], ["tug", "Not my fault."], ["ramp", "I didn't say it was."]], [["tug", "I've got one on %s and another one looking at me from the taxiway." % place(a.stand)], ["ramp", "Hold him off. Smile."]]])
		return _say("ramp", "in", [[["ramp", "%s is coming in to %s. Chocks?" % [a.callsign, place(a.stand)]], ["tug", "In my hand."]], [["tug", "I can see the one for %s. Lights are on, we're ready." % place(a.stand)]], [["ramp", "Somebody to %s, %s is almost there." % [place(a.stand), a.callsign]], ["bags4", "Already here."]]])
	return false
func _ramp_air() -> bool:
	var x := b.w.wx(); if not _due("air", 420.0): return false
	if x.gust_kt > 26.0: return _say("ramp", "air", [[["ramp", "Brakes on, everybody. The wind just moved an empty container."], ["bags2", "That was mine. I'm getting it."]], [["bags1", "I can't hear a word out here."], ["ramp", "I said, tie it down!"]], [["ramp", "Nobody opens a cargo door into the wind. It'll take your arm off."]]])
	if x.precip == "rain": return _say("ramp", "airr", [[["ramp", "Watch the painted lines. They're like soap when it's wet."]], [["bags3", "Has anybody seen the big tarp? These suitcases are swimming."], ["bags1", "On the second cart."]], [["fuel1", "My gloves are soaked through. Any dry ones left?"], ["ramp", "In the hut, top shelf."]]])
	if x.precip == "snow" or x.temp_c < 1.0: return _say("ramp", "airc", [[["ramp", "Salt on the stairs at every gate, please. I don't want anybody on their back."]], [["bags2", "The belt loader's frozen up. Give me two minutes with the hot air."]], [["tug", "The bar slips on this. I'm pushing at walking pace."]]])
	if x.vis_sm < 1.5: return _say("ramp", "airf", [[["tug", "I can't see the tail from here. I need somebody on the wing."], ["ramp", "I'm sending you one with a light."]]])
	if x.temp_c > 25.0: return _say("ramp", "airh", [[["ramp", "Water's in the hut. Drink it, don't wash the car with it."]]])
	return false
func _one_pump() -> bool: return b.w.f != null and not b.w.f.fuel_stop and b.w.f.fuel_flow() < 0.75 and _due("pump", 500.0) and _say("ramp", "pump", [[["fuel1", "Is it me, or is this going slower than usual?"], ["ramp", "It isn't you. There's no pressure in the line."]], [["fuel3", "I'm getting half of what I should here. This'll take forever."], ["ramp", "The farm knows. Keep going."]]])
func _bus() -> bool:
	if not _due("bus", 400.0): return false
	for a: Aircraft in Sim.aircraft: if Airport.stands.get(a.stand, {}).get("kind", "") == "remote" and a.phase == P.PARKED: return _say("ramp", "bus", [[["bus1", "Bus 1, doors closed at the terminal, going out to %s." % place(a.stand)]], [["bus2", "Bus 2 is at %s. Nobody's opened the door of the plane yet." % place(a.stand)], ["ramp", "Knock."]], [["bus1", "I've got a bus full of people here and they're all asking me when it leaves."], ["ramp", "Tell them you only drive the bus."]]])
	return false
func _ramp_idle() -> bool:
	if b.ramp.stopped() != "": return _due("stopped", 400.0) and _say("ramp", "stopped", [[["bags1", "How long are we going to sit in here?"], ["ramp", "Until it stops flashing. Then a bit longer."]], [["fuel2", "I left my lunch in the truck."], ["ramp", "Then it's a wet lunch."]]])
	if not _due("idle", 330.0) or b.ramp.crews.any(func(q: Dictionary) -> bool: return q.state in ["work", "way"]): return false
	return _say("ramp", "idle", [[["bags2", "Anybody got a deck of cards?"], ["ramp", "I heard that."]], [["fuel3", "Nobody needs me. Should I be worried?"], ["ramp", "Enjoy it."]], [["ramp", "Since it's quiet, somebody could sweep the hut."], ["bags1", "It isn't that quiet."]], [["tug", "I'm greasing the hitch while there's time."], ["ramp", "That's what I like to hear."]]])

# ------------------------------------------------------------------ the airfield
func _rw() -> String: var pr: String = Airport.PAIRS.keys()[c.rng.randi() % Airport.PAIRS.size()]; return pr
func _waits_there() -> bool:
	if b.w.f == null or not _due("asks", 120.0): return false
	for j: Dictionary in b.w.f.asking():
		var who: String = {"ops": "ops1", "winter": "snow", "electric": "electric"}[j.team]; var other := "snow" if who == "ops1" else "ops1"; var fin := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.FINAL).size()
		return _say("field", "asks", [[[who, "I'm still sitting at the edge of %s. Did they forget me?" % BossWorld.rw(j.pair)], [other, "They've got %s on final. Take a nap." % _n(fin) if fin > 0 else "Ask them again. Nicely."]], [[who, "Engine's running, brushes are down, and nobody lets me on." if who == "snow" else "Engine's running, lights are on, and nobody lets me onto the runway."]], [[other, "Are you on it yet?"], [who, "I'm next to it. That's not the same."]]])
	return false
func _water() -> bool:
	if b.w.f == null or not _due("water", 360.0) or not _here("ops1"): return false
	for pr: String in Airport.PAIRS:
		var s: Array = b.w.f.surface[pr]; var r := BossWorld.rw(pr); var side := ["west", "middle", "east"]
		for n in 3:
			var at: String = "at the %s end of %s" % [side[n], r] if n != 1 else "in the middle of %s" % r
			if s[n].ice > 0.1: return _say("field", "ice", [[["ops1", "It's glazing over %s. I could write my name in it." % at], ["snow", "I'm getting the fluid warm."]], [["ops1", "Brake test %s. That was a long one." % at]]], {"lvl": 1})
			if s[n].water > 1.3: return _say("field", "water", [[["ops1", "There's water standing %s." % at], ["snow", "Do you want the sweeper?"], ["ops1", "Not yet. I'll look again in ten minutes."]], [["ops1", "I'm getting spray over the hood %s. The drains can't keep up." % at]]])
			if s[n].rubber > 0.42 and n != 1: return _say("field", "rubber", [[["ops1", "It's black with rubber %s. You don't want to brake there in the rain." % at], ["snow", "It's on my list for the night."]]])
	return _say("field", "dry", [[["ops1", "I've been down both runways. Dry from end to end."]], [["ops1", "Surface looks good. One screw, and I've got it in my pocket."]]]) if b.w.wx().precip == "none" else false
func _birds() -> bool: return b.w.f != null and b.w.f.bird_level > 0.32 and _due("birds", 480.0) and _say("field", "birds", [[["ops1", "A few gulls on the grass by %s. They're standing there looking at me." % BossWorld.rw(_rw())], ["electric", "Look back."]], [["ops1", "There's a hawk over the grass. Good. He does my job for free."]], [["ops1", "The birds move when I come and sit down again when I leave."], ["snow", "Like my kids."]]])
func _lamps() -> bool:
	if b.w.f == null or not _due("lamps", 900.0): return false
	for pr: String in Airport.PAIRS: if b.w.f.lamps.get(pr, 1.0) < 0.978: var n := roundi((1.0 - b.w.f.lamps[pr]) * 100.0); return _say("field", "lamps", [[["electric", "I count %s out of a hundred on %s. I'll change them when it's quieter." % [_n(n, "dark lamp"), BossWorld.rw(pr)]]], [["ops1", "There's a gap in the edge lights on %s." % BossWorld.rw(pr)], ["electric", "I know. I'm waiting for a hole in the traffic."]]])
	return false
func _wind() -> bool: var x := b.w.wx(); return x.gust_kt > 24.0 and _due("wind", 600.0) and _say("field", "wind", [[["ops1", "The windsock's standing straight out. I had to hold on to the car door with both hands."]], [["snow", "A sheet of plastic just went over the fence. The other way, thank God."], ["ops1", "I'll check where it came from."]]])
func _patrol() -> bool:
	if not _free("ops1") or not _due("patrol", 260.0): return false
	var x := b.w.wx(); var dark := Sim.hour < 6.0 or Sim.hour > 20.0; var o := [[["ops1", "Ops 1, driving the south side. Everything's where it should be."]], [["ops1", "One hare, no birds, no holes."], ["electric", "How's the hare?"], ["ops1", "Fast."]], [["ops1", "The stop bars at Foxtrot are all red and all working."]], [["ops1", "Ops 1, I'm going around the east end once more, then I'll get some gas."]]]
	if dark: o.append([["ops1", "It's so dark out here that I'm counting the edge lights to stay awake."]])
	if x.vis_sm < 2.0: o.append([["ops1", "I'm driving along the edge lights. I can't see the tower anymore."], ["electric", "It's still there. I can hear the generator."] if b.w.bld != null and b.w.bld.on_gen else ["snow", "It's still there."]])
	return _say("field", "patrol", o)
func _snow() -> bool:
	if not _free("snow") or not _due("snow", 420.0): return false
	var x := b.w.wx(); if x.precip == "snow": return _say("field", "snowing", [[["snow", "It's sticking on the taxiways already."], ["ops1", "And the runways?"], ["snow", "Ten minutes behind."]], [["snow", "All three plows are warm. Just say when."]]])
	return _say("field", "snow", [[["snow", "The sweeper's washed and full of fuel."], ["ops1", "And you?"], ["snow", "Neither."]], [["snow", "I'm changing the brushes on the big one. If you need me, shout."]], [["snow", "How's it look out there?"], ["ops1", "Nothing for you. Sorry."], ["snow", "I'll cope."]]])
func _electric() -> bool:
	if not _free("electric") or b.w.f == null or not _due("electric", 500.0): return false
	return _say("field", "electric", [[["electric", "I'm at the substation. The %s line's carrying everything, and it's holding." % b.w.f.grid]], [["electric", "I'm testing the spare regulator. If a light blinks, that's me."], ["ops1", "Thanks for saying it first, for once."]], [["electric", "Somebody left the lights on in the old shed again."]]])
## Somebody at his work, and one of the others asks
func _at_work(id: String, chan: String) -> bool:
	if not b.staff.p.has(id): return false
	var x: Dictionary = b.staff.p[id]; if x.task.is_empty() or not _due("work" + id, 200.0): return false
	var other: String = {"bea": "olav", "olav": "bea", "ops1": "electric", "electric": "ops1"}[id]; var at := b.w.spot(x.place); var left := _span(b.staff.left(id))
	if x.state == "way": return _say(chan, "way", [[[id, "I'm on my way over. It'll be %s before I'm %s." % [left, at]]], [[other, "Where are you headed?"], [id, "To a place that's broken. Where else?"]], [[id, "Moving. I've got the big toolbox with me, just in case."]]]) if not chan == "tech" else _say(chan, "wayt", [[[id, "I'm walking. Did I leave the lamp with you?"], [other, "It's on the bench."], [id, "Then I'm working in the dark."]], [[other, "Do you need a hand?"], [id, "I'll tell you when I see it."]]])
	if x.state != "work": return false
	return _say(chan, "work", [[[other, "How's it looking?"], [id, "%s, if nothing else falls off." % _up(left)]], [[id, "I'm %s. It's worse than it sounded." % at], [other, "It always is."]], [[other, "Do you need me there?"], [id, "Not yet. Keep the radio on."]], [[id, "OK, I've got it open."], [other, "And?"], [id, "Give me a minute."]], [[id, "Whoever worked on this before me owes me a beer."]], [[other, "Still at it?"], [id, "Still at it. %s, I'd say." % _up(left)]]])

# ------------------------------------------------------------------ the fire station
func _out_there() -> bool:
	if b.w.f == null or not b.w.f.trucks.any(func(t: Dictionary) -> bool: return t.state == "out") or not _due("out", 70.0): return false
	var i: Dictionary = {}; for q: Dictionary in b.incidents.list: if q.team == "fire" and q.tasks.any(func(t: Dictionary) -> bool: return t.who == "chief"): i = q
	if i.is_empty(): return _say("fire", "standing", [[["engine1", "We're in position. Lights are on."], ["chief", "Stay there until I say so."]], [["engine2", "Nothing to see from here so far."], ["chief", "Good. Keep looking."]]])
	if b.staff.p.chief.state == "way": return _say("fire", "rolling", [[["chief", "Two, stay behind me. We go in from the side the wind comes from."], ["engine2", "Behind you."]], [["engine1", "What do we know?"], ["chief", "Not enough. Masks ready."]]])
	return _say("fire", "scene", [[["chief", "Two, take the left side."], ["engine2", "Left side, going."]], [["engine1", "Water's on."], ["chief", "Slowly. Watch the hose behind you."]], [["chief", "Everybody still there? Count off."], ["engine1", "One, three people."], ["engine2", "Two, three people."]], [["chief", "Nobody goes in alone."], ["engine2", "Understood."]]])
func _troubled() -> bool:
	if not _due("troubled", 200.0): return false
	for a: Aircraft in Sim.aircraft: if a.emergency != "" and not a.on_ground: return _say("fire", "troubled", [[["chief", "%s is coming in with a problem. Boots on, everybody." % a.callsign], ["engine1", "They're on."]], [["engine2", "Which end will he stop at?"], ["chief", "Wherever he can. We follow him."]]], {"ac": a.id})
	return false
func _refill() -> bool:
	if b.w.f == null or not _due("refill", 300.0): return false
	for n in b.w.f.trucks.size(): if b.w.f.trucks[n].state == "refill": return _say("fire", "refill", [[["engine%d" % (n + 1), "Engine %d is at the hydrant. We'll be full in %s." % [n + 1, _span(b.w.f.trucks[n].t)]], ["chief", "Until then we're one short."]]])
	return false
func _short_one() -> bool: return b.w.f != null and b.w.f.trucks_ready() < 3 and not b.w.f.trucks.any(func(t: Dictionary) -> bool: return t.state == "out") and _due("short", 700.0) and _say("fire", "short", [[["chief", "With %s ready we can't cover the big ones. If one of those comes in, I want to know before he lands." % _n(b.w.f.trucks_ready(), "engine")]]])
func _drill() -> bool:
	if not _due("drill", 260.0) or not _free("chief"): return false
	return _say("fire", "drill", [[["engine1", "Pump check's done. Twelve thousand liters, foam's full."], ["chief", "Write it down."]], [["engine3", "Radio check from Engine 3."], ["chief", "Loud and clear. So is your music."]], [["chief", "Who put the soup on and walked away?"], ["engine2", "That would be me."]], [["chief", "Drill. How fast can you be at the west end of %s?" % BossWorld.rw(_rw())], ["engine1", "Two minutes ten."], ["chief", "Try it in two."]], [["engine2", "The left hose reel is stiff. We're greasing it."]], [["chief", "New shift list is on the wall. No, I don't take complaints."]]])
func _fog_drive() -> bool: return b.w.wx().vis_sm < 1.0 and _due("fogdrive", 800.0) and _say("fire", "fogdrive", [[["engine1", "We can't see the runway from the hall door."], ["chief", "Then we drive by the map. Slowly."]]])

# ------------------------------------------------------------------ the technicians
func _diesel() -> bool:
	var d := b.w.bld; if d == null or not d.on_gen or not _due("diesel", 300.0): return false
	var p := int(100.0 * d.fuel / Building.TANK_L); return _say("tech", "diesel", [[["bea", "How much is left in the day tank?"], ["olav", "%d percent." % p], ["bea", "And how fast is it going?"], ["olav", "Faster than I like."] if p < 60 else ["olav", "Slowly."]], [["olav", "The generator's running warm, but it's running."], ["bea", "Stay near it."]]])
func _worn() -> bool:
	if not _due("worn", 520.0): return false
	var l: Array = b.upkeep.list(true); if l.is_empty(): return false
	var m: Dictionary = l[c.rng.randi() % mini(3, l.size())]; if m.part_state in ["missing", "ordered"]: return _say("tech", "part", [[["olav", "%s. I'd do it, but we're out of the part." % m.name], ["bea", "Did anybody order it?"], ["olav", "Yes, it's coming." if m.part_state == "ordered" else "Not that I know of."]]])
	return _say("tech", "worn", [[["olav", "%s is overdue again." % m.name], ["bea", "You said that last week."], ["olav", "It was overdue last week."]], [["bea", "When did we last look at this one? %s." % m.name], ["olav", "Before you started here."]], [["olav", "If something goes tonight, it's going to be this: %s." % BossBrain.low(m.name)], ["bea", "Then write it on the board."]]])
func _heat() -> bool: var d := b.w.bld; return d != null and d.rack_temp > 26.5 and _due("heat", 260.0) and _say("tech", "heat", [[["bea", "It's %d degrees in the server hall." % int(d.rack_temp)], ["olav", "That's too warm."], ["bea", "I know that's too warm."]], [["olav", "I've opened both doors up there. The hall's at %d." % int(d.rack_temp)]]], {"lvl": 1})
func _stairs() -> bool: return b.fx_on("lift") and _due("stairs", 420.0) and _say("tech", "stairs", [[["olav", "Twelve floors. On foot. With a toolbox."], ["bea", "Think of your heart."], ["olav", "I am."]], [["bea", "Leave the heavy stuff down there. I'm not carrying it up."]]])
func _workshop() -> bool:
	if not _free("bea") or not _free("olav") or not _due("bench", 240.0): return false
	return _say("tech", "bench", [[["olav", "Bea, have you got the small multimeter?"], ["bea", "It's in your left pocket."], ["olav", "So it is."]], [["bea", "Have you eaten anything today?"], ["olav", "A cookie, around four."]], [["bea", "Who labeled this drawer “stuff”?"], ["olav", "What's in it?"], ["bea", "Stuff."]], [["olav", "The new belts don't fit."], ["bea", "Did you measure them?"], ["olav", "I'm measuring them now."]], [["olav", "It's quiet. I don't trust it."], ["bea", "Don't say that out loud."]], [["bea", "I'm soldering. Nobody slam the door for a minute."]]])

# ------------------------------------------------------------------ security
func _waiting_people() -> bool:
	if not _due("people", 260.0): return false
	var worst: Aircraft = null; for a: Aircraft in Sim.aircraft: if a.phase == P.PARKED and not a.is_arrival and _t(a.id).get("late", 0.0) > 240.0 and (worst == null or _t(a.id).late > _t(worst.id).late): worst = a
	if worst == null: return false
	return _say("security", "people", [[["terminal", "The people for %s are asking again. What do I tell them?" % worst.callsign], ["guard", "That it's late. They've seen that much."]], [["terminal", "It's getting loud at %s." % place(worst.stand)], ["guard", "Loud, or shouting?"], ["terminal", "Loud."], ["guard", "Call me when it's shouting."]], [["terminal", "I'm giving out water at %s. That helps more than talking." % place(worst.stand)]]])
func _ambulance() -> bool:
	if not _due("amb", 90.0): return false
	for i: Dictionary in b.incidents.list: for v: Dictionary in i.services: if v.id == "ambulance" and v.state == "coming": return _say("security", "amb", [[["ambulance", "Ambulance, we're at the west gate in %s. Which way from there?" % _span(v.left_s)], ["guard", "Follow my car. I'll have the barrier up."]], [["guard", "The barrier's open for the ambulance."], ["ambulance", "We can see you."]]])
	return false
func _gate() -> bool:
	if not _free("guard") or not _due("gate", 240.0): return false
	var o := [[["guard", "West gate. Two trucks in, one out."]], [["guard", "All quiet at the gate. The dog's asleep, so one of us has to stay awake."]], [["guard", "Somebody's asking for the long-term parking. At the fire station gate."], ["terminal", "Again?"]], [["guard", "I found a badge by the fence. One Peter Lang. Does anybody miss him?"], ["terminal", "He's standing right here."]]]
	if b.w.wx().precip != "none": o.append([["guard", "I've walked the whole west fence. Nothing but wet shoes."]])
	return _say("security", "gate", o)
func _police() -> bool: return _due("police", 1000.0) and _free("guard") and _say("security", "police", [[["police", "We've got a car on the perimeter road tonight. Anything for us?"], ["guard", "Nothing that needs you."]], [["police", "Somebody's parked on the shoulder by the approach lights."], ["guard", "Plane spotters. They're there every day."]]])
func _lost() -> bool: return _due("lost", 800.0) and Sim.hour > 6.0 and Sim.hour < 23.0 and _say("security", "lost", [[["terminal", "I've got a small boy here who says he's the pilot."], ["guard", "Which flight?"], ["terminal", "His mother's coming."]], [["terminal", "Somebody forgot a cello at the check-in."], ["guard", "How do you forget a cello?"]], [["terminal", "A man wants to know if he can swim to the other terminal."], ["guard", "There's no water there."], ["terminal", "I told him."]]])

# ------------------------------------------------------------------ the outside lines
func _next_in() -> bool:
	var app := _seat("APP"); if app == "" or b.w.tr == null or b.w.tr.pending.is_empty() or not _due("next", 230.0): return false
	var q: Dictionary = b.w.tr.pending[0]; var s: float = q.spawn - Sim.time; var typ: String = TYPE.get(str(q.get("opts", {}).get("type", "")), ""); if s > 600.0 or s < 20.0 or typ == "": return false
	return _say("center", "next", [[["center", "Next one for you is %s, in about %s. He'll come over %s." % [typ, _span(s), q.fix]], [app, "I'll take him."]], [["center", "I'm sending you %s over %s. He's early." % [typ, q.fix]], [app, "Everybody's early today."]], [["center", "%s for the next one, please." % str(q.fix)], [app, "%s, fine." % str(q.fix)]]])
func _circling() -> bool:
	if b.w.held <= 0 or not _due("held", 170.0): return false
	var app := _seat("APP"); var who := app if app != "" else "liaison"; var every := 60.0 / maxf(4.0, b.runways.effective())
	if b.w.held == 1: return _say("center", "held1", [[["center", "I've got one of yours going around in circles. When do you want him?"], [who, "In %s." % _span(every * 60.0)]], [[who, "How does it look on your side?"], ["center", "One in the hold. He's patient so far."]]])
	return _say("center", "held", [[["center", "I've got %s of yours going around in circles. When do you want them?" % _n(b.w.held)], [who, "One every %s." % _span(every * 60.0).replace("half a minute", "minute").replace("one minute", "minute")]], [["center", "They're starting to ask about their fuel out here."], [who, "How many are you holding?"], ["center", "%s." % _up(_n(b.w.held))]], [[who, "How does it look on your side?"], ["center", "Like a parking lot. %s in the hold." % _up(_n(b.w.held))]]], {"lvl": 1})
func _agreed() -> bool: return b.w.held <= 0 and _due("rate", 900.0) and _say("center", "rate", [[["center", "Are you still good for %d an hour?" % b.runways.rate], ["liaison", "For now, yes."]], [["center", "We've got you down for %d landings an hour. Tell us early if that changes." % b.runways.rate], ["liaison", "You'll be the first to know."]]])
func _shortcut() -> bool:
	var app := _seat("APP"); if app == "" or not _due("cut", 300.0): return false
	for a: Aircraft in Sim.aircraft: if a.phase == P.CLIMB and a.controller == &"CTR" and _due("cut" + a.callsign, 2000.0): _topic["cut" + a.callsign] = b.time; return _say("center", "cut", [[["center", "%s's with me. He wants a shortcut." % a.callsign], [app, "Don't they all."]], [["center", "Got %s. Thanks for the climb." % a.callsign], [app, "You're welcome."]], [["center", "Is %s in a hurry? He's asking for more speed already." % a.callsign], [app, "He sat at his gate for a while."]]])
	return false
func _office() -> bool:
	if not _due("met", 700.0): return false
	var f: Array = b.day.forecast(2.0); for x: Dictionary in f: if x.words != f[0].words: return _say("center", "met", [[["met", "Weather office. We think it changes around %s: %s." % [x.clock, x.words.to_lower()]], ["liaison", "How sure are you?"], ["met", "It's weather."]], [["met", "%s from about %s. I'd plan for it." % [x.words, x.clock]], ["liaison", "I'll pass it on."]]])
	return _say("center", "metsame", [[["met", "Weather office. Nothing new for the next two hours."], ["liaison", "That's the best kind."]]])
func _neighbour() -> bool:
	if not _due("alder", 1100.0): return false
	var x := b.w.wx(); return _say("center", "alder", [[["alder", "Port Alder here. How is it on your side?"], ["liaison", "%s. And over there?" % ("We can't see our own runway" if x.vis_sm < 1.0 else ("Wet" if x.precip != "none" else ("Windy" if x.gust_kt > 24.0 else "Fine")))], ["alder", "Same thing, an hour behind you."]], [["alder", "Port Alder. If you need to send us two or three tonight, we've got the room."], ["liaison", "Good to know."]]])
func _airline() -> bool:
	if not _due("board", 560.0): return false
	for t: Dictionary in b.ramp.turns.values(): if t.late > 240.0: return _say("center", "board", [[["airline", "Where's %s? The board still says on time." % t.cs], ["liaison", "The board's an optimist. %s late." % _up(_span(t.late))]], [["airline", "What do we tell the people on %s?" % t.cs], ["liaison", "The truth. They're waiting for %s." % {"fuel": "fuel", "bags": "their bags", "clean": "the cleaners", "board": "the last passengers", "": "the tower"}[b.ramp.missing(t)]]]])
	return false

# ------------------------------------------------------------------ the desks among themselves
func _two(p: String, q: String) -> Array: var x := _seat(p); var y := _seat(q); return [x, y] if x != "" and y != "" and x != y else []
func _crossing() -> bool:
	var w := _two("GND", "TWR"); if w.is_empty() or not _due("cross", 110.0): return false
	var fin := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.FINAL).size()
	for a: Aircraft in Sim.aircraft:
		if a.request != &"CROSS": continue
		var s := Sim.time - a.request_time; if s < 40.0: continue
		if s > 110.0: return _say("desks", "crossl", [[[w[0], "%s has been waiting to cross for %s, %s." % [a.callsign, _span(s), _short(w[1])]], [w[1], "I've got %s on final. He'll have to wait." % _n(fin) if fin > 0 else "I know. I'm looking for a gap."], [w[0], "That's what you said last time."]], [[w[0], "I need %s across. He's blocking everything behind him." % a.callsign], [w[1], "And I need the runway."], [w[0], "So who decides?"], [w[1], "Whoever has the runway. Me."]]], {"ac": a.id, "lvl": 1})
		return _say("desks", "cross", [[[w[0], "Can %s cross behind the next one?" % a.callsign], [w[1], "Behind the next one, yes. Not before."]], [[w[0], "%s's at the line and wants to get to the other side." % a.callsign], [w[1], "I see him. Give me a minute."]]], {"ac": a.id})
	return false
func _gap() -> bool:
	var w := _two("TWR", "APP"); if w.is_empty() or not _due("gap", 200.0): return false
	var hold := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.HOLD_SHORT); var fin := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.FINAL)
	if hold.size() >= 2 and not fin.is_empty(): return _say("desks", "gap", [[[w[0], "I've got %s waiting to leave. Can you give me a gap?" % _n(hold.size())], [w[1], "After %s. I'll make it six miles." % fin[-1].callsign], [w[0], "That'll do."]], [[w[0], "They're stacking up at the runway down here."], [w[1], "They're stacking up in the air up here."]], [[w[1], "Is that gap big enough for you?"], [w[0], "If he's awake, yes."]]])
	if fin.size() >= 2: return _say("desks", "final", [[[w[1], "%s behind each other for you, %s first." % [_up(_n(fin.size())), fin[0].callsign]], [w[0], "I've got them."]], [[w[1], "Watch %s, he's a bit quick." % fin[-1].callsign], [w[0], "I see him."]]])
	return false
func _too_many() -> bool:
	var w := _two("GND", "DEL"); if w.is_empty() or not _due("rolling", 300.0): return false
	var n := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase in [P.PUSHBACK, P.TAXI_OUT]).size(); if n < 4: return false
	return _say("desks", "rolling", [[[w[0], "%s, go easy on the clearances. I've got %s rolling already." % [_short(w[1]), _n(n)]], [w[1], "OK. The next one can wait three minutes."]], [[w[1], "I've got two more ready to go."], [w[0], "Keep them. It's full down here."]]])
func _no_gate() -> bool:
	var g := _seat("GND"); if g == "" or not _due("nogate", 260.0): return false
	for a: Aircraft in Sim.aircraft: if a.tags.has("boss_wait") and a.stand != "" and a.on_ground and b.w.at_stand(a.stand) != null: return _say("desks", "nogate", [[[g, "%s has nowhere to go. %s is still taken." % [a.callsign, _up(place(a.stand))]], ["liaison", "I'll call the ramp and ask how long."]], [[g, "I'm parking %s on the taxiway until %s is free." % [a.callsign, place(a.stand)]], ["liaison", "He'll love that."]]], {"ac": a.id})
	return false
func _one_door() -> bool:
	var w := _two("APP", "TWR"); if w.is_empty() or Sim.closed_runways.size() != 1 or not _due("door", 500.0): return false
	var shut: String = Sim.closed_runways.keys()[0]; var still: String = Airport.PAIRS.keys().filter(func(p: String) -> bool: return p != shut)[0]
	return _say("desks", "door", [[[w[0], "So it's only %s for now?" % BossWorld.rw(still)], [w[1], "Only %s. In and out through one door." % BossWorld.rw(still)]], [[w[1], "Anything new about %s?" % BossWorld.rw(shut)], ["liaison", "Not yet. I'll shout."]]])
func _tired() -> bool:
	if not _due("tired", 700.0): return false
	for d: String in ["TWR", "APP", "GND", "DEL"]:
		var id := _seat(d); if id == "" or b.staff.p[id].tired < 62.0: continue
		var o := _seat({"TWR": "GND", "APP": "TWR", "GND": "DEL", "DEL": "GND"}[d]); if o == "" or o == id: continue
		return _say("desks", "tired", [[[o, "You look tired, %s." % _short(id)], [id, "I sound tired too."]], [[o, "When did you last get up from that chair?"], [id, "What time is it?"]], [[id, "Did I already clear that one, or did I dream it?"], [o, "You did. I heard you."]]], {"lvl": 1})
	return false
func _needs_all() -> bool:
	var w := _two("APP", "TWR"); if w.is_empty() or not _due("needs", 180.0): return false
	for a: Aircraft in Sim.aircraft: if a.emergency != "" and not a.on_ground: return _say("desks", "needs", [[[w[0], "%s gets whatever he wants. Keep the others away from him." % a.callsign], [w[1], "The runway's his."]], [[w[1], "How far out is %s?" % a.callsign], [w[0], "%s miles." % _up(_n(maxi(1, int(Units.dist_nm(a.pos, Airport.TOWER_POS)))))]]], {"ac": a.id})
	return false
func _quiet_desks() -> bool:
	if not _due("calm", 230.0) or not b.incidents.list.all(func(i: Dictionary) -> bool: return i.level != "danger"): return false
	var s := ["TWR", "GND", "DEL", "APP"].map(_seat).filter(func(id: String) -> bool: return id != "" and b.staff.load_of(b.staff.p[id].desk) < 0.55); if s.size() < 2 or s[0] == s[1]: return false
	var p: String = s[c.rng.randi() % s.size()]; var q: String = s[(s.find(p) + 1) % s.size()]; if p == q: return false
	return _say("desks", "calm", [[[p, "Who's ordering dinner?"], [q, "You are. I did it last time."]], [[p, "Is that your phone humming?"], [q, "It's the ice machine downstairs."]], [[p, "Look at that light over the bay."], [q, "Nice. Now look at your screen."]], [[p, "Has anybody got a pen that works?"], [q, "Third drawer. Bring it back."]], [[q, "What are you doing on Sunday?"], [p, "Sleeping."]], [[p, "I can smell coffee. Who made coffee?"], [q, "Whoever asks has to pour."]], [[q, "It's quiet."], [p, "Don't."]]])
func _busy_desks() -> bool:
	if not _due("full", 260.0): return false
	for d: String in ["TWR", "APP", "GND", "DEL"]:
		var id := _seat(d); if id == "" or b.staff.load_of(d) < 0.78: continue
		return _say("desks", "full", [[[id, "Can somebody else take that phone? I've got my hands full."], ["liaison", "Got it."]], [[id, "Quiet for a second, please. I can't hear them."]], [[id, "Say that again? They're all talking to me at once."], ["liaison", "Later. It can wait."]]], {"lvl": 1})
	return false

# ------------------------------------------------------------------ 121.5
func _not_heard() -> bool:
	if not _due("lost", 200.0): return false
	for a: Aircraft in Sim.aircraft:
		if a.request == &"" or Sim.time - a.request_time < 200.0 or a.emergency == "radio" or not String(a.controller) in BossChannels.AIR or not _due("lost" + a.callsign, 900.0): continue
		_topic["lost" + a.callsign] = b.time; var d := String(a.controller); return _say("guard", "lost", [[[a.callsign, "%s, this is %s on guard. We've been calling you on %s for %s." % [Airport.RADIO_NAMES.get(a.controller, "Halden"), a.callsign, Airport.FREQ[a.controller], _span(Sim.time - a.request_time)]], [_seat(d), "%s, we hear you. You're not forgotten, stand by on %s." % [a.callsign, Airport.FREQ[a.controller]]]], [[a.callsign, "Anybody on guard, %s. Is %s still alive?" % [a.callsign, BossChannels.name_of(d)]], [_seat(d), "%s, very much. Two minutes." % a.callsign]]], {"ac": a.id, "lvl": 1})
	return false
func _wrong_button() -> bool: return _due("wrong", 760.0) and _say("guard", "wrong", [[["guest", "Ladies and gentlemen, from the flight deck, a very warm welcome on board..."], ["guest", "You're on guard."], ["guest", "Oh. Sorry."]], [["guest", "Company, any news about our gate?"], ["guest", "Wrong button, my friend. This is one twenty-one five."]], [["guest", "Radio check on guard."], ["guest", "Not on this one, please."]]])

# ------------------------------------------------------------------ what nobody has reported yet
## Somebody says in passing that something is not right. One time in five it was nothing. True when there was something to say
func tip() -> bool:
	if tips.size() >= 2 or b.incidents.list.size() >= int(b.lv.many) + 2: return false
	var l := TIPS.keys().filter(func(k: String) -> bool: return BossKinds.K.has(k) and b.incidents.can(k) and b.reports(BossKinds.K[k].team, BossKinds.K[k].sys) and _due("tip" + k, 2600.0) and not tips.any(func(t: Dictionary) -> bool: return t.ch == TIPS[k][0]) and not b.incidents._soon.any(func(s: Dictionary) -> bool: return s.kind == k) and _fits(k))
	if l.is_empty(): return false
	return begin(l[b.rng_next.randi() % l.size()])
func _fits(k: String) -> bool:
	var x := b.w.wx(); match k:
		"drain": return x.precip == "rain"
		"drone", "bag_alone": return Sim.hour > 7.0 and Sim.hour < 22.0 and x.precip == "none" or k == "bag_alone" and Sim.hour > 6.0 and Sim.hour < 23.0
		"fuel_spill": return b.ramp.crews.any(func(q: Dictionary) -> bool: return q.kind == "fuel" and q.state == "work")
		"lift_stuck": return b.fx_none("lift")
	return true
func begin(k: String) -> bool:
	var d: Array = TIPS[k]; var all: Array = d[2]; var said: Array = all[c.rng.randi() % all.size()]; var ref := {}; var who: String = d[1]
	if k == "fuel_spill":           # the truck that is pumping now, at the plane where it stands
		for q: Dictionary in b.ramp.crews: if q.kind == "fuel" and q.state == "work": var a: Aircraft = Sim.by_id(q.ac); if a != null: who = "fuel%d" % q.n; ref = {"stand": a.stand, "callsign": a.callsign, "ac_id": a.id}
	_topic["tip" + k] = b.time; var s := b.rng_next.randf_range(110.0, 220.0); var real := b.rng_next.randf() < rng_real; if real: b.incidents.later(k, s, [], ref); b.director._next += 40.0            # it is one of the things that would have happened anyway
	var t := {"id": _tips, "kind": k, "ch": d[0], "who": who, "t": b.time, "until": b.time + s, "fix": d[3], "said": false, "real": real, "stand": str(ref.get("stand", ""))}; _tips += 1; tips.append(t)
	for n in said.size():
		var l: Array = said[n]; var o := {"gap": 0.4 if n == 0 else c.rng.randf_range(0.6, 1.8), "lvl": 2 if n == 0 else 0}
		if n == 0: o.then = func() -> void: t.said = true
		c.say(d[0], who if l[0] == d[1] else l[0], l[1], o)
	return true
## What has been said, and can still be looked at
func open(id: String) -> Array: return tips.filter(func(t: Dictionary) -> bool: return t.said and t.ch == id)
## The boss has heard it and has it looked at. It costs a few minutes, and nothing happens
func heed(id: int) -> void:
	for t: Dictionary in tips.duplicate():
		if t.id != id: continue
		tips.erase(t); heeded += 1; b.incidents._soon = b.incidents._soon.filter(func(s: Dictionary) -> bool: return s.kind != t.kind or not s.from.is_empty()); var d: Array = TIPS[t.kind]; _cost(t, float(d[5]) * 60.0)
		b.later_do(c.rng.randf_range(1.2, 2.4), func() -> void: c.say(d[0], t.who, d[4]))
		b.later_do(float(d[5]) * 60.0, func() -> void: if c != null: c.say(d[0], t.who, _found(t)))
		b.day.good("safety", 1.2, "Heard early: %s" % BossBrain.low(str(BossKinds.K[t.kind].t))); b.touch("channels"); return
func _found(t: Dictionary) -> String: return (["That would have gone wrong tonight. Good that you said something.", "It was on its last legs. Fixed now.", "You were right. It's sorted."] if t.real else ["I've looked at it. It was nothing. Better this way.", "False alarm, but now we know."])[c.rng.randi() % (3 if t.real else 2)]
func _cost(t: Dictionary, s: float) -> void:
	var id: String = t.who; if BossKinds.K[t.kind].team == "technicians" or b.staff.p.has(id):
		if b.staff.p.has(id) and _free(id) and id != "liaison": var x: Dictionary = b.staff.p[id]; x.state = "work"; x.doing = "looking at something you asked about"; b.later_do(s, func() -> void: if x.task.is_empty() and x.state == "work": x.state = "free"; x.doing = ""; x.since = b.time)
	match t.kind:
		"fuel_spill", "bags": for q: Dictionary in b.ramp.turns.values(): var j: Dictionary = q.jobs["fuel" if t.kind == "fuel_spill" else "bags"]; if j.state == "work": j.left += s * 0.6; if t.kind == "fuel_spill": break
		"birds": b.runways.birds(b.w.pair_of(b.w.landing()))
		"debris": b.runways.inspect(b.w.pair_of(b.w.landing()))
func keep() -> Array: return tips.filter(func(t: Dictionary) -> bool: return t.said).map(func(t: Dictionary) -> Dictionary: return t.merged({"left": t.until - b.time}))
func lay(l: Variant) -> void:
	tips.clear(); for t: Variant in Keep.fit([], l): if t is Dictionary and TIPS.has(t.get("kind")) and float(t.get("left", 0.0)) > 0.0: tips.append({"id": _tips, "kind": str(t.kind), "ch": TIPS[t.kind][0], "who": str(t.get("who", TIPS[t.kind][1])), "t": b.time, "until": b.time + float(t.left), "fix": TIPS[t.kind][3], "said": true, "real": bool(t.get("real", true)), "stand": str(t.get("stand", ""))}); _tips += 1; if t.get("real", true): b.incidents.later(t.kind, float(t.left))
