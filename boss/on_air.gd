class_name BossOnAir
extends RefCounted
## What the boss can say on a channel, to whom, and what comes of it. Nothing here is only words: what he tells a pilot goes over the real frequency with the real instruction, and the plane does it.
##   air.ways("TWR")                     how one can speak there: [{id "whisper" "step" "all" "hall", label}]
##   air.targets("TWR", "step")          to whom: [{key "ac12" "walter" "fuel2" "police", name, sub, hot}], the most urgent first
##   air.says("TWR", "step", "ac12")     what one can say to him now: [{id, label, sub, on, hot}]
##   air.say("TWR", "step", "ac12", "hold")   says it. {ok, text} and sure = true when he should think again first
## A plane the boss has spoken to is his until he gives it back (mine). The controller of that frequency has mostly heard it, keeps off and has his opinion about it. When he was too busy to hear it,
## he goes on with his own plan, and then two voices give one plane different orders: the crew asks, or stops halfway across a runway.

const P := Aircraft.Phase
const LAST := 150.0                      ## s: then nobody remembers an order that has been carried out
## what an order of the boss stands against: when the controller says one of these to the same plane, two voices fight over it
const AGAINST := {"hold": ["CONTINUE_TAXI", "CROSS", "TAXI", "TAXI_GATE", "LUAW", "TAKEOFF"], "stop": ["TAKEOFF"], "circle": ["HEADING", "APPROACH", "DIRECT", "LAND"], "away": ["HEADING", "APPROACH", "DIRECT", "LAND"], "around": ["LAND"]}
const TOLD := {"hold": "hold where he is", "stop": "stop", "circle": "keep circling", "away": "turn away", "around": "go around"}
## what a controller says when the boss has spoken to one of his planes: [glad, not so glad]
const OPINION := {
	"walter": [["Thanks. I had my hands full.", "Good. That one's yours, I've got the rest."], ["I'd have told him that myself.", "Whose frequency is this, yours or mine?"]],
	"ingrid": [["Fine, take him. That helps.", "Good. One less for me."], ["I had a plan for him. Now I need a new one.", "Next time tell me first, please. Not him."]],
	"samuel": [["Nice one, boss. I was about to lose him.", "Thanks! He's yours."], ["Uh, boss? He was mine.", "OK. I had that, you know."]],
	"noor": [["Thank you. I couldn't get to him.", "That's a real help."], ["I was about to answer him.", "It's better if only one of us talks to them."]],
	"elif": [["Okay. That helps, I admit it.", "Take him. I'll do the others."], ["I had him. Really, I had him.", "Do you want to sit here, or shall I?"]],
	"jonas": [["Oh, thank you. I didn't know what to tell him.", "Good. I'm listening, and I'm staying off him."], ["Did I do something wrong?", "Sorry, I thought that one was mine."]],
}
const TEAM := {"field": "airfield", "ramp": "ramp", "fire": "fire", "tech": "technicians", "all": "all"}

var c: BossChannels
var b: BossBrain:
	get: return c.b
var mine := {}                           ## plane id -> {id, cs, pos, what, by, told, t, saw, asked, warned}: what he has told planes that are not his
var near := {}                           ## person -> [channel, until]: his next answers belong there too, only the boss hears them
var clashes := 0                         ## how often two voices have fought over one plane
var _stood := {}                         ## channel -> when somebody there last said "stand by"

func _init(ch: BossChannels) -> void: c = ch; Bus.radio_message.connect(_other_voice)
func release() -> void:
	if Bus.radio_message.is_connected(_other_voice): Bus.radio_message.disconnect(_other_voice)
	mine.clear(); near.clear(); c = null
func _pick(l: Array) -> String: return str(l[c.rng.randi() % l.size()])
func _seat(pos: String) -> String: var w: String = b.staff.seat.get(pos, ""); return w if b.staff.p.has(w) else ""
func _short(id: String) -> String: return b.staff.p[id].short if b.staff.p.has(id) else ""
static func plane(key: String) -> Aircraft: return Sim.by_id(int(key.trim_prefix("ac"))) if key.begins_with("ac") else null
func _st(a: Aircraft) -> Object: return Sim.state_of(a)
func _yes(t := "") -> Dictionary: return {"ok": true, "text": t}
func _no(t: String) -> Dictionary: return {"ok": false, "text": t}
func _sure(t: String) -> Dictionary: return {"ok": false, "sure": true, "text": t}

# ------------------------------------------------------------------ how, and to whom
func ways(ch: String) -> Array:
	match ch:
		"TWR", "GND", "DEL", "APP":
			var w := _seat(ch); var o := [{"id": "step", "label": "On the frequency"}, {"id": "all", "label": "All pilots"}]; if w != "" and not Game.is_player(StringName(ch)): o.push_front({"id": "whisper", "label": "Only %s" % _short(w)})
			return o
		"guard": return [{"id": "step", "label": "To one plane"}]
		"desks": return [{"id": "whisper", "label": "To one desk"}, {"id": "all", "label": "To all desks"}]
		"center": return [{"id": "step", "label": "Call them"}]
		"atis": return [{"id": "step", "label": "The recording"}]
		"all": return [{"id": "all", "label": "All desks and teams"}, {"id": "hall", "label": "The loudspeakers"}]
	return [{"id": "step", "label": "To one of them"}, {"id": "all", "label": "To all of them"}]
func targets(ch: String, way: String) -> Array:
	var o := []
	if way in ["all", "hall"]: return o
	match ch:
		"TWR", "GND", "DEL", "APP": if way == "whisper": o.append({"key": "", "name": _short(_seat(ch)), "sub": str(b.talk.waiting.get(_seat(ch), {}).get("text", "")).get_slice(". ", 0), "hot": b.talk.waiting.has(_seat(ch))})
		"center":
			for q: Dictionary in b.phones.waiting(): if not o.any(func(x: Dictionary) -> bool: return x.key == q.who): o.append({"key": q.who, "name": q.name, "sub": "Is calling", "hot": true})
			for q: Dictionary in b.decisions: if q.get("via", "") == "phone" and not o.any(func(x: Dictionary) -> bool: return x.key == q.who): o.push_front({"key": q.who, "name": c.called(q.who), "sub": "On the line", "hot": true})
			for q: Dictionary in b.phones.book(): if not o.any(func(x: Dictionary) -> bool: return x.key == q.id): o.append({"key": q.id, "name": q.name, "sub": "", "hot": false})
			return o
		"atis": return [{"key": "", "name": "The recording", "sub": "", "hot": false}]
	if ch in BossChannels.AIR or ch == "guard": return o + planes(ch).map(func(a: Aircraft) -> Dictionary: return {"key": "ac%d" % a.id, "name": a.callsign, "sub": doing(a), "hot": a.emergency != "" or mine.has(a.id)})
	if ch == "desks":
		for d: String in BossTalk.DESKS: if _seat(d) != "" and not o.any(func(x: Dictionary) -> bool: return x.key == _seat(d)): o.append(_man(_seat(d), "%s%s" % [BossChannels.name_of(d), "" if b.staff.load_of(d) < 0.8 else ", very busy"]))
		for id: String in b.staff.p: if BossChannels.ROLE.get(b.staff.p[id].role, "") == "desks" and b.staff.p[id].desk == "" and not b.staff.p[id].state in ["away", "aside"]: o.append(_man(id, _state(id)))
		return o
	for id: String in b.staff.p: if BossChannels.ROLE.get(b.staff.p[id].role, "desks") == ch and not b.staff.p[id].state in ["away", "aside"]: o.append(_man(id, _state(id)))
	if ch == "ramp": for q: Dictionary in b.ramp.crews: if q.state != "coming": o.append({"key": "%s%d" % [q.kind, q.n], "name": c.called("%s%d" % [q.kind, q.n]), "sub": _crew_state(q), "hot": q.state == "down"})
	if ch == "fire" and b.w.f != null: for n in b.w.f.trucks.size(): o.append({"key": "engine%d" % (n + 1), "name": "Engine %d" % (n + 1), "sub": {"station": "At the station", "out": "On the way or there", "back": "Coming back", "refill": "Taking on water"}.get(b.w.f.trucks[n].state, "At the station"), "hot": false})
	return o
func _man(id: String, sub: String) -> Dictionary: return {"key": id, "name": _short(id), "sub": "Waits for your answer" if b.talk.waiting.has(id) else sub, "hot": b.talk.waiting.has(id)}
func _state(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; if x.state == "way": return "On the way"
	if x.state == "work" or not x.task.is_empty(): return "At work, %s" % b.w.place_name(x.place).to_lower()
	return {"break": "On a break"}.get(x.state, "Free")
func _crew_state(q: Dictionary) -> String: return {"free": "Free", "way": "Going to %s" % c.chat._gate_of(q.ac), "work": "Working at %s" % c.chat._gate_of(q.ac), "down": "Broken down"}.get(q.state, "")
## The planes one can reach on this channel. Who is in trouble or waits comes first
func planes(ch: String) -> Array:
	var l := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase != P.CRASHED and a.phase != P.ARRIVED and (String(a.controller) == ch if ch != "guard" else (not a.on_ground or a.gs > 1.0 or a.emergency != "")))
	var v := func(a: Aircraft) -> float: return (1000.0 if a.emergency != "" else 0.0) + (500.0 if mine.has(a.id) else 0.0) + (200.0 if a.phase == P.TAKEOFF_ROLL else 0.0) + (150.0 if a.phase == P.FINAL else 0.0) + (minf(120.0, Sim.time - a.request_time) if a.request != &"" else 0.0) + (20.0 if a.gs > 2.0 else 0.0)
	var w := {}; for a: Aircraft in l: w[a.id] = v.call(a)
	l.sort_custom(func(x: Aircraft, y: Aircraft) -> bool: return w[x.id] > w[y.id]); return l
func doing(a: Aircraft) -> String:
	if a.emergency != "": return "In trouble"
	if mine.has(a.id) and mine[a.id].what in ["hold", "circle", "away"]: return {"hold": "Holds for you", "circle": "Circles for you", "away": "Turned away by you"}[mine[a.id].what]
	match a.phase:
		P.PARKED: return "At %s%s" % [BossChatter.place(a.stand), ", wants to leave" if a.request != &"" else ""]
		P.PUSHBACK: return "Pushing back"
		P.TAXI_OUT, P.TAXI_IN: return "Holds" if a.gs < 0.5 else "Taxiing"
		P.VACATING: return "Leaves the runway"
		P.HOLD_SHORT: return "Waits at the runway"
		P.LINED_UP: return "On the runway"
		P.TAKEOFF_ROLL: return "Taking off"
		P.LANDING_ROLL: return "Just landed"
		P.FINAL: return "%d miles out" % maxi(1, Phraseology.distance_out(a, a.approach_runway)) if a.approach_runway != "" else "On final"
		P.GO_AROUND: return "Going around"
	return "%d ft, %s" % [int(snappedf(a.alt(), 100.0)), "climbing out" if not a.is_arrival else "inbound"]

# ------------------------------------------------------------------ what one can say
func says(ch: String, way: String, key: String) -> Array:
	var o := []
	for t: Dictionary in c.chat.open(ch): if way != "whisper" or ch == "desks": o.append({"id": "tip%d" % t.id, "label": t.fix, "sub": "To %s, about what you've just heard" % c.called(t.who), "hot": true})
	if ch in BossChannels.AIR:
		match way:
			"whisper": o += _whispers(ch, plane(key))
			"step": o += _orders(ch, plane(key))
			"all": o += _to_pilots(ch)
		return o
	match ch:
		"guard": return o + _orders(ch, plane(key))
		"atis": return [{"id": "new", "label": "Record a new one now", "sub": "Delivery speaks it in a minute"}]
		"center": return o + _calls(key)
		"all": return o + _everybody(way)
		"desks": return o + (_all_desks() if way == "all" else _person(key))
	return o + (_all_of(ch) if way == "all" else (_person(key) if b.staff.p.has(key) else ([] if key == "" else _crew(ch, key))))
## Words for a pilot, as his situation allows
func _orders(ch: String, a: Aircraft) -> Array:
	if a == null: return []
	var o := []; var m: Dictionary = mine.get(a.id, {}); var st: Object = _st(a); var hot := a.emergency != ""; var up := not a.on_ground
	if up and a.is_arrival and a.approach_runway != "" and a.phase != P.GO_AROUND: o.append({"id": "around", "label": "Go around"})
	if up and a.is_arrival and m.get("what", "") != "circle": o.append({"id": "circle", "label": "Keep circling where you are"}); o.append({"id": "away", "label": "Turn away from the airport"})
	if a.phase == P.TAKEOFF_ROLL: o.append({"id": "stop", "label": "Stop! Stop!", "hot": true})
	elif a.on_ground and (a.cleared_takeoff or a.luaw): o.append({"id": "stop", "label": "Cancel your take-off"})
	if a.on_ground and not a.phase in [P.PARKED, P.LANDING_ROLL, P.TAKEOFF_ROLL]: o.append({"id": "go", "label": "Carry on"} if st != null and st.hold_cmd else {"id": "hold", "label": "Hold position"})
	if ch == "TWR" and a.phase == P.FINAL and a.approach_runway != "" and not a.cleared_land: o.append({"id": "land", "label": "Cleared to land"})
	if hot or up: o.append({"id": "souls", "label": "How many people, how much fuel?"}); o.append({"id": "nature", "label": "What's wrong?" if hot else "Is everything all right?"})
	if hot: o.append({"id": "plan", "label": "What do you want to do?"}); o.append({"id": "help", "label": "What do you need on the ground?"})
	if hot and up: o.append({"id": "yours", "label": "The runway is yours, take your time"})
	if not hot: o.append({"id": "standby", "label": "Stand by"}); if a.request != &"" and Sim.time - a.request_time > 60.0: o.append({"id": "sorry", "label": "Thank you for waiting"})
	if not hot: o.append({"id": "welcome", "label": "Welcome to Halden" if a.is_arrival else "Have a good flight"})
	if not m.is_empty() and m.what in ["hold", "circle", "away"]: var w := _seat(String(a.controller)); o.append({"id": "back", "label": "Listen to %s again" % (_short(w) if w != "" else "the controller"), "hot": true})
	return o
## Words into the ear of the one who works that frequency. No pilot hears them
func _whispers(ch: String, a: Aircraft) -> Array:
	var w := _seat(ch); if w == "": return []
	var o := _answers(w)
	if a == null: return o + b.talk.can(w).map(func(q: Dictionary) -> Dictionary: return {"id": "say:" + q.id, "label": q.label, "on": q.get("on", false)})
	var m: Dictionary = mine.get(a.id, {}); var st: Object = _st(a)
	if not m.is_empty() and m.what in ["hold", "circle", "away"]: o.append({"id": "w:back", "label": "%s is yours again" % a.callsign, "hot": true})
	else: o.append({"id": "w:me", "label": "I'm talking to him myself"})
	if not a.on_ground and a.is_arrival:
		if a.approach_runway != "" and a.phase != P.GO_AROUND: o.append({"id": "w:around", "label": "Send him around"})
		if m.get("what", "") != "circle": o.append({"id": "w:circle", "label": "Let him circle for a while"})
	if a.on_ground and (a.cleared_takeoff or a.luaw) and a.phase != P.TAKEOFF_ROLL: o.append({"id": "w:stop", "label": "Take his take-off back"})
	if a.on_ground and not a.phase in [P.PARKED, P.LANDING_ROLL, P.TAKEOFF_ROLL]: o.append({"id": "w:go", "label": "Let him roll again"} if st != null and st.hold_cmd else {"id": "w:hold", "label": "Stop him there"})
	if a.request != &"": o.append({"id": "w:first", "label": "Him first, please"}); o.append({"id": "w:wait", "label": "Let him wait a bit"})
	if not a.on_ground or a.emergency != "": o.append({"id": "w:souls", "label": "Ask him about people and fuel"})
	o.append({"id": "w:how", "label": "What's he waiting for?" if a.request != &"" else "What's his plan?"}); return o
func _answers(id: String) -> Array: return b.talk.waiting[id].options.map(func(q: Dictionary) -> Dictionary: return {"id": "answer:" + q.id, "label": q.label, "sub": "", "hot": true}) if b.talk.waiting.has(id) else []
func _person(id: String) -> Array:
	if not b.staff.p.has(id): return []
	var o := _answers(id) + b.talk.can(id).map(func(q: Dictionary) -> Dictionary: return {"id": "say:" + q.id, "label": q.label, "on": q.get("on", false)})
	if BossChannels.ROLE.get(b.staff.p[id].role, "desks") != "desks": o.append({"id": "news", "label": "Anything I should know?"})
	return o
func _crew(ch: String, key: String) -> Array:
	var o := [{"id": "where", "label": "Where are you?"}, {"id": "news", "label": "Anything I should know?"}]
	var q := _ramp_crew(key); if not q.is_empty() and q.state in ["work", "way"]: o.insert(1, {"id": "long", "label": "How long will it take?"})
	if ch == "ramp": var t := _latest(); if not t.is_empty(): o.append({"id": "next", "label": "%s goes first" % t.cs, "sub": "It's late, and it waits for you all"})
	o.append({"id": "thanks", "label": "Good work"}); return o
func _to_pilots(ch: String) -> Array:
	var o := []; var held := mine.values().any(func(m: Dictionary) -> bool: return m.what in ["hold", "circle"] and m.pos == ch and m.get("all", false))
	if ch in ["GND", "TWR"]: o.append({"id": "hold", "label": "Everybody hold position"})
	if ch == "APP": o.append({"id": "circle", "label": "Everybody keep circling"})
	if held: o.append({"id": "go", "label": "Carry on, everybody", "hot": true})
	o.append({"id": "quiet", "label": "Stop transmitting, emergency"}); o.append({"id": "delay", "label": "Expect delays, we call you"}); return o
func _all_desks() -> Array:
	var f: Dictionary = b.talk.force; var held := f.has("no_takeoff") or f.has("no_push"); var o := [{"id": "free", "label": "Carry on, everybody", "hot": true} if held else {"id": "hold", "label": "Everybody hold", "sub": "No take-offs, no pushes, no clearances"}]
	var one := _one(); if one != "": o.append({"id": "both", "label": "Both runways again"})
	elif Sim.closed_runways.is_empty(): o.append({"id": "one", "label": "Only runway %s from now on" % BossWorld.rw(b.w.pair_of(b.w.landing()))})
	o.append({"id": "slow", "label": "Give them more space"}); o.append({"id": "round", "label": "A short report from everybody"}); o.append({"id": "quiet", "label": "Quiet in here, please"}); o.append({"id": "thanks", "label": "That was good work, everybody"}); return o
func _one() -> String:
	if b.w.air == null: return ""
	for p: String in Airport.PAIRS: if b.w.air._away.get(p, {}).has("boss_one"): return b.w.air.other_pair(p)
	return ""
func _all_of(ch: String) -> Array:
	var o := [{"id": "roll", "label": "Who's where?"}]; if ch == "field" and b.w.f != null and b.w.f.jobs.any(func(j: Dictionary) -> bool: return AirportField.JOBS[j.kind][3] and j.state == "working"): o.append({"id": "off", "label": "Everybody off the runways, now", "hot": true})
	if ch == "security": return o + [{"id": "look", "label": "Walk around once and look at everything"}, {"id": "nice", "label": "Thank you. Keep your eyes open"}]
	for q: Dictionary in b.desk.channels(): if q.id == TEAM.get(ch, ""): for s: Dictionary in q.says: o.append({"id": "team:" + s.id, "label": s.label})
	if ch == "field": for q: Dictionary in b.desk.channels(): if q.id == "snow": o.append({"id": "snow:" + q.says[0].id, "label": "Snow team: fill up and wait"})
	return o
func _calls(who: String) -> Array:
	var o := []; var d := _question(who); if not d.is_empty(): return d.options.map(func(q: Dictionary) -> Dictionary: return {"id": "say:" + q.id, "label": q.label, "sub": str(q.note), "dead": not q.get("ok", true)})
	for q: Dictionary in b.phones.waiting(): if q.who == who: o.append({"id": "pick%d" % q.id, "label": "Answer the call", "sub": BossBrain.up(q.about), "hot": true})
	for q: Dictionary in b.phones.book(): if q.id == who: for s: Dictionary in q.can: o.append({"id": "ring:" + s.id, "label": s.label, "dead": not s.ok})
	return o
func _everybody(way: String) -> Array:
	if way == "hall": return [{"id": "h:back", "label": "Everybody back to your places"}, {"id": "h:stairs", "label": "Please keep the stairs free"}, {"id": "h:doctor", "label": "Is there a doctor in the building?"}, {"id": "h:calm", "label": "There's nothing to worry about"}, {"id": "h:thanks", "label": "Good work tonight, everybody"}]
	return _all_desks().slice(0, 3) + b.desk.channels()[0].says.map(func(s: Dictionary) -> Dictionary: return {"id": "team:" + s.id, "label": s.label}) + [{"id": "roll", "label": "Who's where? Everybody, please"}]

# ------------------------------------------------------------------ saying it
func say(ch: String, way: String, key: String, id: String, sure := false) -> Dictionary:
	c.shut(); if ch != c.front: c.take(ch)
	if id.begins_with("tip"): return _tip(ch, int(id.trim_prefix("tip")))
	if ch == "guard" or ch in BossChannels.AIR and way == "step":
		var a := plane(key); if a == null: return _no("Who do you mean?")
		return _step(ch, a, id, sure)
	if ch in BossChannels.AIR: return _pilots(ch, id, sure) if way == "all" else _whisper(ch, plane(key), id)
	match ch:
		"atis": c.mine("atis", "A new recording, please.", "low"); Sim.atis.stale = true; if Sim.ai != null: Sim.ai._atis_due = Sim.time + c.rng.randf_range(18.0, 40.0)
		"center": return _phone(key, id, sure)
		"all": if way == "hall": return _hall(id)
	if ch == "atis": return _yes()
	if way == "all": return _desks_all(ch, id) if ch == "desks" or ch == "all" and not id.begins_with("team:") and id != "roll" else _team_all(ch, id)
	if b.staff.p.has(key): return _to(ch, key, id)
	return _to_crew(ch, key, id)
func _tip(ch: String, n: int) -> Dictionary:
	for t: Dictionary in c.chat.open(ch): if t.id == n: c.mine(ch, t.fix + ", please."); c.chat.heed(n); return _yes()
	return _no("Too late for that.")
## Text of the boss with a dot
static func _dot(t: String) -> String: return t if t == "" or t[-1] in "?!." else t + "."
func _label(l: Array, id: String) -> String:
	for q: Dictionary in l: if q.id == id: return _dot(q.label)
	return ""

# -------------------------------- on the frequency
func _cmds(a: Aircraft, id: String) -> Array:
	var up3 := {"t": "ALTITUDE", "ft": maxf(3000.0, snappedf(a.alt(), 1000.0)), "way": ""}
	match id:
		"around": return [{"t": "GO_AROUND"}]
		"circle": return [{"t": "HEADING", "hdg": fposmod(a.heading - 90.0, 360.0), "turn": "L", "orbit": true}, up3]
		"away":
			var out := fposmod(rad_to_deg(atan2(a.pos.x, -a.pos.z)), 360.0); var d := wrapf(out - a.heading, -180.0, 180.0); return [{"t": "HEADING", "hdg": roundf(out / 10.0) * 10.0, "turn": "L" if d < 0.0 else "R"}, up3]
		"hold": return [{"t": "HOLD_POSITION"}]
		"go": return [{"t": "CONTINUE_TAXI"}]
		"stop": return [{"t": "CANCEL_TAKEOFF"}]
		"land": return [{"t": "LAND", "runway": a.approach_runway}]
		"souls", "nature", "plan", "help": return [{"t": "ASK", "what": id}]
		"standby": return [{"t": "STANDBY"}]
	return [{"t": "ROGER", "say": {"yours": "the runway is yours, take all the time you need", "sorry": "thank you for waiting, it won't be long now", "welcome": "welcome to Halden" if a.is_arrival else "have a good flight", "back": "you are back with the controller, thank you"}.get(id, "roger")}]
func _step(ch: String, a: Aircraft, id: String, sure: bool) -> Dictionary:
	var pos := StringName(ch) if ch != "guard" else a.controller
	if not _orders(ch, a).any(func(q: Dictionary) -> bool: return q.id == id): return _no("That doesn't fit any more.")
	if not sure and id in ["circle", "away", "around"] and a.emergency != "": return _sure("They're in trouble and need the runway. Really?")
	if not sure and id == "land" and Phraseology._runway_occupied(a.approach_runway, a): return _sure("There's still somebody on that runway. Clear him to land?")
	var cmds := _cmds(a, id)
	if ch == "guard": _on_guard(a, cmds, id)
	else:
		var dead := Radio.out_of_order(pos); if dead != "": return _no("%s. Try the guard frequency." % BossBrain.up(dead))
		if Game.is_player(pos): Radio.transmit(pos, a, cmds); return _yes()      # it is his own frequency now
		if c.kind(ch) == "air" and Radio.speaking(pos) and id in ["stop", "around"] and Radio.channels[pos].left > 2.0: Radio.channels[pos].left = 0.3      # he presses the button over somebody who talks: it cannot wait
		Radio.transmit(pos, a, cmds, {"boss": true})
	b.talk.spoken += 1; _after(a, id, 1.0 if ch != "guard" else 0.6); return _yes()
## 121.5: every plane hears it, also one that is on another frequency, or that can hear but not speak any more
func _on_guard(a: Aircraft, cmds: Array, id: String) -> void:
	var line := Phraseology.controller(a.controller if Airport.FREQ.has(a.controller) else &"APP", a, cmds, {"first": false}); var t: String = str(line.text); var cut := t.find(", "); if cut > 0: t = "%s, Halden Tower on guard, %s" % [t.left(cut), t.substr(cut + 2)]
	c.mine("guard", t, "", a.id); var mute := a.emergency == "radio"
	b.later_do(BossChannels.seconds(t) + c.rng.randf_range(1.0, 2.4), func() -> void:
		if c == null or Sim.by_id(a.id) == null: return
		var why := ""; for m: Dictionary in line.cmds: var r: Dictionary = Sim.execute(a, m); if not r.ok: why = r.reason
		if mute: c.say("guard", _seat("TWR") if _seat("TWR") != "" else "liaison", _pick(["He can't answer, but he's rocking his wings. He's heard you.", "No voice, but his landing lights just went on and off. He's got it."]) if not a.on_ground else "He's flashing his lights. He's heard you.", {"ac": a.id}); return
		var back: Dictionary = Phraseology.readback(a, line.cmds, {"seed": int(b.time)}); c.say("guard", a.callsign, "Unable, %s, %s." % [BossBrain.low(why), a.callsign] if why != "" else back.text, {"ac": a.id}))

# -------------------------------- what his controller makes of it
func _after(a: Aircraft, id: String, loud: float, all := false) -> void:
	var pos := String(a.controller); var w := _seat(pos); var old: Dictionary = mine.get(a.id, {})
	if id in ["back", "go"]:
		if id == "go" and Sim.ai != null: Sim.ai._busy[a.id] = Sim.time + 8.0
		give_back(a); return
	if not id in TOLD: 
		if Sim.ai != null: Sim.ai._busy[a.id] = maxf(Sim.ai._busy.get(a.id, 0.0), Sim.time + 14.0)      # they are talking: nobody cuts in
		if not old.is_empty(): old.t = b.time
		return
	var m := {"id": a.id, "cs": a.callsign, "pos": pos, "what": id, "by": w, "told": true, "t": b.time, "asked": false, "warned": false, "all": all, "hdg": a.heading}; mine[a.id] = m
	if Sim.ai != null: Sim.ai._busy[a.id] = Sim.time + 16.0
	if w == "" or all: return
	var l := b.staff.load_of(pos); var x: Dictionary = b.staff.p[w]; m.told = c.rng.randf() < clampf((0.97 - 0.55 * maxf(0.0, l - 0.35) - x.tired / 300.0 + (0.2 if b.staff.helper.get(pos, "") != "" else 0.0)) * loud, 0.25, 0.97) or old.get("told", false)
	if not m.told or not old.is_empty() and b.time - old.t < 90.0: return
	var glad := l > 0.72 or a.emergency != "" or Sim.alerts.values().any(func(q: Dictionary) -> bool: return a.callsign in q.get("ac", [])); x.bond = clampf(x.bond + (0.8 if glad else -1.2), 0.0, 100.0); x.mood = clampf(x.mood + (1.0 if glad else -1.5), 0.0, 100.0); _hush(w, pos)
	b.later_do(c.rng.randf_range(4.0, 7.5), func() -> void: if c != null and _seat(pos) == w: b.say(w, _pick(OPINION.get(w, OPINION.elif)[0 if glad else 1]), "radio"))
## What this person says next belongs into this channel too, and nobody but the boss hears it
func _hush(id: String, ch: String, s := 45.0) -> void: near[id] = [ch, b.time + s]
func give_back(a: Aircraft) -> void:
	mine.erase(a.id); if Sim.ai != null and Sim.ai._busy.get(a.id, 0.0) > Sim.time + 6.0: Sim.ai._busy[a.id] = Sim.time + 6.0
## The controller says something to a plane that the boss has told something else
func _other_voice(m: Dictionary) -> void:
	if m.from != "ATC" or m.get("boss", false) or not mine.has(m.ac_id): return
	var o: Dictionary = mine[m.ac_id]; if o.told and b.staff.seat.get(o.pos, "") == o.by and Sim.ai != null and Sim.ai._busy.get(m.ac_id, 0.0) > Sim.time: return
	var it: Dictionary = Radio.channels[m.pos].item; if not (it.get("cmds", []) as Array).any(func(q: Dictionary) -> bool: return q.t in AGAINST[o.what]): return
	if o.what == "around" and b.time - o.t > 50.0: return
	var a: Aircraft = Sim.by_id(m.ac_id); mine.erase(m.ac_id); if a == null: return
	clashes += 1; var w := _seat(String(m.pos)); var say_: String = TOLD[o.what]; var crossing: bool = (it.cmds as Array).any(func(q: Dictionary) -> bool: return q.t in ["CROSS", "LUAW", "TAKEOFF"])
	b.day.hit("safety", 2.0, "Two voices gave %s different orders" % a.callsign); b.happened("radio", "%s was told two different things at once" % a.callsign, "", "warn")
	if crossing and c.rng.randf() < 0.5:      # he rolls, he hesitates, and he stops where nobody should stop
		b.later_do(c.rng.randf_range(9.0, 14.0), func() -> void: if c != null and Sim.by_id(a.id) != null and a.on_ground and a.phase != P.TAKEOFF_ROLL: Sim.execute(a, {"t": "HOLD_POSITION"}); Radio.pilot_call(a, &"POSITION", {"text": "we have stopped, one of you says go and one says %s, who is right?" % say_}))
	else: b.later_do(3.0, func() -> void: if c != null and Sim.by_id(a.id) != null: Radio.pilot_call(a, &"POSITION", {"text": "confirm, a minute ago we were told to %s?" % say_}))
	if w != "": _hush(w, String(m.pos)); b.later_do(8.0, func() -> void: if c != null: b.say(w, _pick(["Was that you on my frequency? I didn't hear it. One of us, please.", "Wait. You told %s something else? Then tell me too." % a.callsign, "We've just told %s two different things. That's how people get hurt." % a.callsign]), "radio"))
func tick(_dt: float) -> void:
	for id: String in near.keys(): if b.time > near[id][1]: near.erase(id)
	for id: int in mine.keys():
		var m: Dictionary = mine[id]; var a: Aircraft = Sim.by_id(id); var age: float = b.time - m.t
		if a == null or a.phase == P.CRASHED or String(a.controller) != m.pos and m.what != "circle" or (m.what in ["hold", "stop"]) != a.on_ground: mine.erase(id); continue
		if m.what in ["around", "stop"]: if age > LAST: mine.erase(id); continue
		if m.what == "circle": _circle(a, m)
		if not m.told: if age > 170.0: mine.erase(id); continue
		if m.told and Sim.ai != null and m.what in ["hold", "circle", "away"]: Sim.ai._busy[id] = maxf(Sim.ai._busy.get(id, 0.0), Sim.time + 5.0)
		if m.told and not m.asked and m.what in ["hold", "circle", "away"] and age > (110.0 if not m.all else 240.0) and m.by != "" and b.staff.seat.get(m.pos, "") == m.by and not b.talk.waiting.has(m.by): _asks_back(a, m)
		elif m.asked and not b.talk.waiting.has(m.by) and b.time - m.asked_t > 4.0: m.asked = false; if m.get("free", false): give_back(a)
func _asks_back(a: Aircraft, m: Dictionary) -> void:
	m.asked = true; m.asked_t = b.time; m.free = true; _hush(m.by, m.pos, 230.0); var id := a.id
	b.talk.ask(m.by, "plane%d" % id, _pick({"hold": ["%s's still standing there because of you. Can he go?", "What about %s? I've got a line building up behind him."], "circle": ["%s's still going around in circles. Can I have him back?", "How long do you want to keep %s up there?"], "away": ["%s is flying away from us. Can I turn him back in?"]}[m.what]) % a.callsign, [
		["yes", "Yes, he's yours again", func() -> void: if Sim.by_id(id) != null: b.say(m.by, _pick(["Good. I've got him.", "Thanks. Back in line with him."]), "radio"); give_back(a)],
		["no", "Not yet, keep him there", func() -> void: m.t = b.time; m.free = false; b.say(m.by, _pick(["OK. Tell me when.", "Fine. But don't forget him."]), "radio")]])
## Left turns at the same place, a quarter of a circle at a time
func _circle(a: Aircraft, m: Dictionary) -> void:
	if absf(wrapf(a.asg_heading - a.heading, -180.0, 180.0)) < 25.0: Sim.execute(a, {"t": "HEADING", "hdg": fposmod(a.heading - 100.0, 360.0), "turn": "L"})
	if a.fuel_min > 0.0 and a.fuel_min < 24.0 and not m.warned: m.warned = true; Radio.pilot_call(a, &"POSITION", {"text": "we have fuel for %d more minutes, then we need to come in" % maxi(1, int(a.fuel_min) - 6)})

# -------------------------------- to all pilots of a frequency
func _pilots(ch: String, id: String, sure: bool) -> Dictionary:
	var pos := StringName(ch); var dead := Radio.out_of_order(pos); if dead != "": return _no("%s. Nobody hears you there." % BossBrain.up(dead))
	if id == "circle" and not sure: return _sure("Then nobody comes in until you say so. Really?")
	var text: String = {"hold": "all aircraft, hold your position, I say again, hold your position", "circle": "all aircraft inbound, hold over your present position until further advised", "go": "all aircraft, continue as cleared, thank you", "quiet": "all stations, stop transmitting, emergency in progress", "delay": "all aircraft, expect delays, we will call you, please stand by"}.get(id, ""); if text == "": return _no("That doesn't fit any more.")
	b.talk.spoken += 1
	Radio.broadcast(pos, text, func(l: Array) -> void:
		if c == null: return
		var did := []
		for a: Aircraft in l:
			match id:
				"hold": if a.on_ground and (a.phase in [P.PUSHBACK, P.TAXI_OUT, P.TAXI_IN, P.VACATING, P.HOLD_SHORT] or a.phase == P.LINED_UP) and Airport.pair_of(a.pos, 20.0) == "" or a.phase == P.LINED_UP: if Sim.execute(a, {"t": "HOLD_POSITION"}).ok: _after(a, "hold", 1.0, true); did.append(a)
				"circle": if not a.on_ground and a.is_arrival and a.phase != P.FINAL and a.emergency == "" and a.alt() > 1400.0: for q: Dictionary in _cmds(a, "circle"): Sim.execute(a, q)
				"go": if mine.has(a.id): if a.on_ground: Sim.execute(a, {"t": "CONTINUE_TAXI"}); give_back(a); did.append(a)
			if id == "circle" and not a.on_ground and a.is_arrival and a.phase != P.FINAL and a.emergency == "" and a.alt() > 1400.0: _after(a, "circle", 1.0, true); did.append(a)
		for a: Aircraft in did.slice(0, 2): Radio.pilot_call(a, &"POSITION", {"text": {"hold": _pick(["holding position", "stopping here"]), "circle": _pick(["holding right here, left turns", "we'll stay up here then"]), "go": "rolling again" if a.on_ground else "thank you, we're ready"}[id]}), true)
	if id == "quiet": Radio.hush_until[pos] = Radio.now + 60.0
	if id == "delay": Radio.hush_until[pos] = Radio.now + 80.0
	var w := _seat(ch); if w != "" and id in ["hold", "circle", "quiet"]: _hush(w, ch); b.later_do(c.rng.randf_range(6.0, 9.0), func() -> void: if c != null: b.say(w, _pick({"hold": ["They've all stopped. What's going on?", "Everybody's holding. Now tell me why."], "circle": ["All right, they stay up. Center will ask me why.", "OK. That's a lot of planes going round. Not too long, please."], "quiet": ["Thanks. Now I can hear myself think.", "Good. It's quiet."]}[id]), "radio"))
	return _yes()

# -------------------------------- into the ear of a controller
func _whisper(ch: String, a: Aircraft, id: String) -> Dictionary:
	var w := _seat(ch); if w == "": return _no("Nobody sits there.")
	if id.begins_with("answer:") or id.begins_with("say:"): return _to(ch, w, id)
	if a == null: return _no("Who do you mean?")
	var t := _label(_whispers(ch, a), id); if t == "": return _no("That doesn't fit any more.")
	c.mine(ch, "%s: %s" % [a.callsign, BossBrain.low(t)] if not t.contains(a.callsign) else t, "low", a.id); b.talk.spoken += 1; _hush(w, ch); var l := b.staff.load_of(ch); var s := c.rng.randf_range(1.4, 3.0)
	if l > 0.7 or Radio.speaking(StringName(ch)):
		if b.time - _stood.get(ch, -99.0) > 25.0: _stood[ch] = b.time; b.later_do(1.0, func() -> void: if c != null: b.say(w, _pick(["Stand by.", "One second.", "Stand by, I'm talking."]), "radio"))
		s += c.rng.randf_range(3.0, 7.0)
	if Sim.ai != null and not id in ["w:first", "w:how"]: Sim.ai._busy[a.id] = maxf(Sim.ai._busy.get(a.id, 0.0), Sim.time + s + 6.0)
	b.later_do(s, func() -> void: if c != null and Sim.by_id(a.id) != null and _seat(ch) == w: _he_does(ch, w, a, id.trim_prefix("w:")))
	return _yes()
## The controller has listened, and does it in his own words
func _he_does(ch: String, w: String, a: Aircraft, id: String) -> void:
	var pos := StringName(ch); var cs := a.callsign; if a.controller != pos: b.say(w, "%s isn't on my frequency any more." % cs, "radio"); return
	var sent := func(what: String, words: Array) -> void: b.say(w, _pick(words), "radio"); Radio.transmit(pos, a, _cmds(a, what)); if what in ["hold", "circle", "around", "stop"]: _after(a, what, 1.0, true); mine[a.id].by = w
	match id:
		"around", "circle":
			if a.emergency != "": b.talk._object(w, "%s's in trouble. He has to land, not fly another round." % cs, func() -> void: sent.call(id, ["If you say so."])); return
			if id == "circle" and a.fuel_min > 0.0 and a.fuel_min < 25.0: b.talk._object(w, "%s has fuel for %d minutes. That's not one I'd send in circles." % [cs, int(a.fuel_min)], func() -> void: sent.call(id, ["On your word, then."])); return
			sent.call(id, ["OK, he's going around.", "Up he goes."] if id == "around" else ["He can circle for a bit.", "OK, he's staying up."])
		"hold": sent.call(id, ["Stopping him.", "OK, he stays there."])
		"stop": sent.call(id, ["Taking it back.", "OK, he isn't going."])
		"go": b.say(w, _pick(["Good, off he goes.", "OK, he's rolling."]), "radio"); Radio.transmit(pos, a, _cmds(a, "go")); give_back(a)
		"souls": b.say(w, "I'll ask him.", "radio"); Radio.transmit(pos, a, _cmds(a, "souls"))
		"me":
			b.say(w, _pick(["He's yours. I'm staying off him.", "OK, you've got him."]), "radio")
			if mine.has(a.id): mine[a.id].told = true
			else: Sim.ai._busy[a.id] = Sim.time + 100.0
		"back": b.say(w, _pick(["Good. I've got him.", "Thanks. He's back in line."]), "radio"); give_back(a)
		"first":
			var ahead := planes(ch).filter(func(o: Aircraft) -> bool: return o != a and o.request == a.request and o.request_time < a.request_time); a.request_time -= 900.0
			b.say(w, _pick(["OK, %s first. %s won't like it.", "%s goes first. Sorry, %s."]) % [cs, ahead[0].callsign] if not ahead.is_empty() else "He's next anyway.", "radio")
		"wait": Sim.ai._busy[a.id] = Sim.time + 180.0; b.say(w, _pick(["He can wait three minutes.", "OK. I'll come back to him in a bit."]), "radio")
		"how": b.say(w, _why(ch, a), "radio")
## Why a plane is standing there, as the one who works with it would say it
func _why(ch: String, a: Aircraft) -> String:
	var m: Dictionary = mine.get(a.id, {}); if not m.is_empty() and m.what in ["hold", "circle", "away"]: return "He's waiting for you."
	if a.emergency != "": return "He wants to land. I'm keeping the way free for him."
	var fin := Sim.aircraft.filter(func(o: Aircraft) -> bool: return o.phase == P.FINAL); var f: Dictionary = b.talk.force
	match a.request:
		&"PUSH": return "You said nobody pushes." if f.has("no_push") else "He wants to push. There's somebody in the way behind him."
		&"CLEARANCE": return "You said no clearances." if f.has("no_clearance") else "For his clearance. He's in the pile."
		&"TAXI", &"TAXI_IN": return "I'm looking for a way for him that isn't blocked."
		&"CROSS": return "To cross. %s on final first." % BossBrain.up(BossTalk._n(fin.size())) if not fin.is_empty() else "To cross. He's next."
		&"TAKEOFF": return "You said nobody leaves." if f.has("no_takeoff") else ("A gap. %s lands before him." % fin[0].callsign if not fin.is_empty() else "He's next to go.")
	if a.phase == P.FINAL: return "He lands on %s. Nothing in front of him." % a.approach_runway if not Phraseology._runway_occupied(a.approach_runway, a) else "He lands on %s, as soon as it's empty." % a.approach_runway
	if not a.on_ground: return "I'm bringing him in behind the others." if a.is_arrival else "He's on his way out. Center gets him in a minute."
	return "To the runway, like the others." if not a.is_arrival else "To his gate, %s." % a.stand if a.stand != "" else "He's rolling. No problems."

# -------------------------------- to a person, a crew, a team
func _to(ch: String, id: String, what: String) -> Dictionary:
	var t := ""
	if what.begins_with("answer:"):
		var o := what.trim_prefix("answer:"); for q: Dictionary in b.talk.waiting.get(id, {}).get("options", []): if q.id == o: t = _dot(q.label)
		if t == "": return _no("That's settled already.")
		c.mine(ch, t, "low" if ch in BossChannels.AIR or ch == "desks" else ""); if ch in BossChannels.AIR: _hush(id, ch)
		b.talk.decide(id, o); return _yes()
	if what == "news": c.mine(ch, "%s, anything I should know?" % _short(id)); b.talk.spoken += 1; b.later_do(c.rng.randf_range(1.5, 3.2), func() -> void: if c != null: _news(ch, id)); return _yes()
	what = what.trim_prefix("say:"); for q: Dictionary in b.talk.can(id): if q.id == what: t = _dot(q.label)
	if t == "": return _no("That doesn't fit any more.")
	c.mine(ch, t if ch in BossChannels.AIR else "%s, %s" % [_short(id), BossBrain.low(t)], "low" if ch in BossChannels.AIR or ch == "desks" else ""); if ch in BossChannels.AIR: _hush(id, ch)
	if b.talk._over(id) and b.time - _stood.get(id, -99.0) > 40.0: _stood[id] = b.time; b.later_do(0.9, func() -> void: if c != null: b.say(id, "Stand by.", "radio"))
	b.talk.speak(id, what); return _yes()
func _ramp_crew(key: String) -> Dictionary:
	for q: Dictionary in b.ramp.crews: if "%s%d" % [q.kind, q.n] == key: return q
	return {}
func _latest() -> Dictionary:
	var w := {}; for t: Dictionary in b.ramp.turns.values(): if t.late > 30.0 and not t.first and b.ramp.missing(t) != "" and (w.is_empty() or t.late > w.late): w = t
	return w
func _to_crew(ch: String, key: String, id: String) -> Dictionary:
	var q := _ramp_crew(key); var name_ := c.called(key); var t := _label(_crew(ch, key), id); if t == "": return _no("That doesn't fit any more.")
	c.mine(ch, "%s, %s" % [name_, BossBrain.low(t)]); b.talk.spoken += 1; if id == "next": var l := _latest(); if not l.is_empty(): b.ramp.first("ac%d" % l.id)
	if id == "next": return _yes()
	b.later_do(c.rng.randf_range(1.4, 3.6), _crew_answers.bind(ch, key, id, q)); return _yes()
func _crew_answers(ch: String, key: String, id: String, q: Dictionary) -> void:
	if c == null: return
	match id:
		"news": _news(ch, key)
		"thanks": c.say(ch, key, _pick(["Thanks, boss.", "Tell that to my back.", "First time today somebody says that.", "We'll put it on the wall."]))
		"where": c.say(ch, key, _crew_where(ch, key, q))
		"long": var j: Dictionary = b.ramp.turns.get(q.ac, {}).get("jobs", {}).get(q.kind, {}); c.say(ch, key, "%s, I'd say." % BossBrain.up(BossBrain.span(j.left)) if q.state == "work" and not j.is_empty() else ("I haven't even started. I'm still driving." if q.state == "way" else "I'm done already."))
func _crew_where(ch: String, key: String, q: Dictionary) -> String:
	if ch == "fire": var n := int(key.trim_prefix("engine")) - 1; return {"out": "Out on the field, lights on.", "back": "Coming back to the station.", "refill": "At the hydrant, taking on water."}.get(b.w.f.trucks[n].state if b.w.f != null and n < b.w.f.trucks.size() else "", _pick(["At the station. Engine's warm.", "In the hall. Ready when you are."]))
	if q.is_empty(): return "At the terminal."
	var g := c.chat._gate_of(q.ac); return {"work": "At %s, in the middle of it." % g, "way": "On the road, going to %s." % g, "down": "Standing still. It won't start."}.get(q.state, "In the hut. Send me somewhere." if b.ramp.stopped() == "" else "Inside, like everybody. It's flashing out there.")
## "Anything I should know?": then he remembers what he only wanted to look at later
func _news(ch: String, id: String) -> void:
	for t: Dictionary in c.chat.tips: if t.ch == ch and t.said: c.say(ch, t.who, _pick(["What I said before. It hasn't got better.", "Only that one thing. I'd have it looked at."])); return
	for s: Dictionary in b.incidents._soon:
		if not BossChatter.TIPS.has(s.kind) or BossChatter.TIPS[s.kind][0] != ch or not s.from.is_empty() or c.chat.tips.any(func(t: Dictionary) -> bool: return t.kind == s.kind): continue
		var d: Array = BossChatter.TIPS[s.kind]; c.chat.tips.append({"id": c.chat._tips, "kind": s.kind, "ch": ch, "who": id, "t": b.time, "until": float(s.t), "fix": d[3], "said": true, "real": true, "stand": ""}); c.chat._tips += 1; c.say(ch, id, "Now that you ask. " + d[2][0][0][1], {"lvl": 2}); return
	var x := b.w.wx(); var o := ["No. If something comes up, you'll hear it from me.", "Nothing you'd want to hear about.", "Not from here."]
	match ch:
		"ramp": var w: String = b.talk._ramp(); o = [w, w]; var l := _latest(); if not l.is_empty(): o.append("%s is running late. It's still waiting for %s." % [l.cs, {"fuel": "fuel", "bags": "its bags", "clean": "the cleaners", "board": "people"}.get(b.ramp.missing(l), "somebody")])
		"field": if b.w.f != null: var p: String = b.w.pair_of(b.w.landing()); o = ["The runway's %s where they touch down. Otherwise nothing." % b.w.f.surface_text(p, 0), "%s look fine so far." % ("The lights" if b.w.f.lamps.get(p, 1.0) > 0.97 else "Most of the lights")]; if b.w.f.bird_level > 0.3: o.append("More birds than I'd like. Nothing dramatic.")
		"tech": var l2: Array = b.upkeep.list(true); if not l2.is_empty(): o = ["%s should have been serviced a while ago. It's holding." % l2[0].name, "It all runs. %s is the one I'm listening to." % l2[0].name]
		"fire": if b.w.f != null: o = ["%s ready, everybody's here." % BossBrain.up(BossTalk._n(b.w.f.trucks_ready(), "engine")), "All fine. Soup's on."]
		"security": o = ["All quiet. %s" % ("The rain keeps them inside." if x.precip != "none" else "A few people at the fence with cameras."), "Nothing. Doors are shut, gates are shut."]
	c.say(ch, id, _pick(o))
func _team_all(ch: String, id: String) -> Dictionary:
	b.talk.spoken += 1; var t := _label(_all_of(ch) if ch != "all" else _everybody("all"), id)
	if id.begins_with("team:") or id.begins_with("snow:"): c.aim = ch; var r: Dictionary = b.desk.speak("snow" if id.begins_with("snow:") else TEAM.get(ch, "all"), id.get_slice(":", 1)); c.aim = "all"; return _yes() if r.ok else r
	if t == "": return _no("That doesn't fit any more.")
	c.mine(ch, t)
	match id:
		"roll": _roll(ch)
		"off":
			for who: String in ["ops1", "electric", "snow"]: if b.staff.p.has(who) and str(b.staff.p[who].place).begins_with("runway") and not b.staff.p[who].task.is_empty(): b.staff.call_off(who)
			for j: Dictionary in b.w.f.jobs.duplicate(): if AirportField.JOBS[j.kind][3] and j.state == "working": b.w.f.recall(j.id)
		"look":
			var x: Dictionary = b.staff.p.guard; if x.task.is_empty() and x.state == "free": x.state = "work"; x.doing = "walking around the airport"; b.later_do(240.0, func() -> void: if c != null and x.task.is_empty() and x.state == "work": x.state = "free"; x.doing = ""; x.since = b.time; _news("security", "guard"))
			b.later_do(2.0, func() -> void: if c != null: c.say("security", "guard", "OK, once around. I'll call you when I'm through." if x.doing == "walking around the airport" else "When I'm done here."))
		"nice": b.staff.p.guard.mood = minf(100.0, b.staff.p.guard.mood + 3.0); b.later_do(1.8, func() -> void: if c != null: c.say("security", "guard", "Always do."))
	return _yes()
## One after another says where he is and what he does
func _roll(ch: String) -> void:
	var l := targets(ch, "step") if ch != "all" else ["TWR", "GND", "DEL", "APP"].filter(func(d: String) -> bool: return _seat(d) != "").map(func(d: String) -> Dictionary: return {"key": _seat(d)}) + [{"key": "olav"}, {"key": "ops1"}, {"key": "chief"}, {"key": "ramp"}, {"key": "guard"}]
	var n := 0
	for q: Dictionary in l.slice(0, 9):
		var id: String = q.key; if b.staff.p.has(id) and b.staff.p[id].state in ["away", "aside"]: continue
		n += 1; c.say(ch, id, _here(ch, id), {"gap": 1.6 if n == 1 else c.rng.randf_range(0.4, 1.0)})
func _here(ch: String, id: String) -> String:
	if not b.staff.p.has(id): return _crew_where(ch, id, _ramp_crew(id))
	var x: Dictionary = b.staff.p[id]; if x.desk != "": var q: Dictionary = b.w.desk_queue(x.desk); return "%s, %s." % [BossChannels.name_of(x.desk), "%s, all under control" % BossTalk._n(q.planes, "plane") if b.staff.load_of(x.desk) < 0.75 else "%s, and it's too many" % BossTalk._n(q.planes, "plane")]
	if x.state == "way": return "On my way, %s." % BossBrain.span(x.left_s)
	if x.state == "break": return "On my break. Do you need me?"
	if x.state == "work" or not x.task.is_empty(): return "%s, still working. %s more." % [BossBrain.up(b.w.spot(x.place)), BossBrain.up(BossBrain.span(b.staff.left(id)))]
	return "%s, nothing to do right now." % BossBrain.up(b.w.spot(x.place))
func _desks_all(ch: String, id: String) -> Dictionary:
	b.talk.spoken += 1; var t := _label(_all_desks(), id); if t == "": return _no("That doesn't fit any more.")
	c.mine(ch, "Everybody hold. No take-offs, no pushes, no clearances." if id == "hold" else t); var ans := func(d: String, words: String, gap := 0.7) -> void: if _seat(d) != "": c.say(ch, _seat(d), words, {"gap": gap})
	match id:
		"hold":
			for k: String in ["no_takeoff", "no_push", "no_clearance"]: b.talk._on(k)
			ans.call("TWR", "Tower, nobody leaves.", 1.6); ans.call("GND", "Ground, nobody pushes."); ans.call("DEL", "Delivery, I'll tell them to wait."); ans.call("APP", "And mine? I can't stop them in the air.")
		"free":
			for k: String in ["no_takeoff", "no_push", "no_clearance"]: b.talk._off(k)
			ans.call("TWR", "Tower, here we go.", 1.6); ans.call("GND", "Ground, moving again."); ans.call("DEL", "Good. I've got a pile here.")
		"one": var p: String = b.w.pair_of(b.w.landing()); b.w.air.avoid_runway(b.w.air.other_pair(p), "boss_one"); ans.call("TWR", "Tower, only %s. In and out." % BossWorld.rw(p), 1.6); ans.call("APP", "Then I need more room between them."); ans.call("GND", "Ground, I'm sending everybody over there.")
		"both":
			var p2 := _one(); if p2 != "": b.w.air.free_runway(b.w.air.other_pair(p2), "boss_one")
			ans.call("TWR", "Tower, both of them. Thank God.", 1.6); ans.call("APP", "Good, back to two.")
		"slow": b.runways.set_rate(maxi(16, b.runways.rate - 6)); ans.call("APP", "Gladly. It'll take a few minutes until you see it.", 1.6)
		"round": for d: String in BossTalk.DESKS: if _seat(d) != "": ans.call(d, b.talk._how(_seat(d)), 1.2 if d != "TWR" else 1.8)
		"quiet":
			ans.call("TWR", "Finally.", 1.4); for d: String in BossTalk.DESKS: if _seat(d) != "": b.staff.p[_seat(d)].mood = minf(100.0, b.staff.p[_seat(d)].mood + 1.0)
			c.chat._topic["calm"] = b.time + 600.0
		"thanks":
			for d: String in BossTalk.DESKS: if _seat(d) != "": b.staff.p[_seat(d)].mood = minf(100.0, b.staff.p[_seat(d)].mood + 3.0)
			ans.call(["TWR", "GND", "APP", "DEL"][c.rng.randi() % 4], _pick(["Thanks, boss.", "It's not over yet. But thanks.", "Nice to hear."]), 1.4)
	return _yes()
## He is on the line and wants to hear yes or no
func _question(who: String) -> Dictionary:
	for q: Dictionary in b.decisions: if q.get("via", "") == "phone" and q.who == who: return q
	return {}
func _phone(who: String, id: String, sure: bool) -> Dictionary:
	if id.begins_with("say:"):
		var d := _question(who); if d.is_empty(): return _no("He has hung up.")
		var said := _label(_calls(who), id); var r := b.answer(d.id, id.trim_prefix("say:")); if r.ok: c.mine("center", said)
		return r
	if id.begins_with("pick"): return b.phones.pick_up(int(id.trim_prefix("pick")))
	var t := _label(_calls(who), id); if t == "": return _no("Nobody answers.")
	c.mine("center", t); return b.phones.ring(who, id.trim_prefix("ring:"), sure)
## The loudspeakers in the hall and on the floors
func _hall(id: String) -> Dictionary:
	var t := _label(_everybody("hall"), id); if t == "": return _no("That doesn't fit any more.")
	c.mine("all", t, "hall"); b.talk.spoken += 1; if not c.away or c.far: RadioTalker.say("boss", t, &"hall")
	match id:
		"h:back":
			var l := b.staff.p.keys().filter(func(x: String) -> bool: return b.staff.p[x].state == "break"); for x: String in l: b.staff.p[x].state = "free"; b.staff.p[x].break_s = 0.0; b.staff.p[x].mood -= 3.0
			b.later_do(4.0, func() -> void: if c != null: c.say("all", "liaison", "%s back. Not happy, but back." % BossBrain.up(BossTalk._n(l.size()) + (" is" if l.size() == 1 else " are")) if not l.is_empty() else "They're all at their places already."))
		"h:doctor":
			var i: Dictionary = {}; for q: Dictionary in b.incidents.list: if q.hurt.size() > 0 if q.get("hurt") is Array else int(q.get("hurt", 0)) > 0: i = q
			b.later_do(c.rng.randf_range(20.0, 40.0), func() -> void: if c != null: c.say("security", "terminal", _pick(["A doctor from the waiting room is here. She's on her way with the guard.", "I've got a nurse from the delayed flight. She has her bag with her."]) if not i.is_empty() else "Three doctors put their hands up. What's it about?"))
			if not i.is_empty(): b.day.good("people", 1.0, "A doctor from the waiting room helped")
		"h:thanks":
			for x: String in b.staff.p: b.staff.p[x].mood = minf(100.0, b.staff.p[x].mood + (2.0 if not _said.has(id) else 0.0))
			_said[id] = true
	return _yes()
var _said := {}
