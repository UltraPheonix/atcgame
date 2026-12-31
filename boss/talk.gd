class_name BossTalk
extends RefCounted
## Talking to your people. You pick somebody on the Talk screen, ask, tell or thank; they answer in their own way, from what is really going on at their desk. They do not do everything
## at once and without a word: with a good reason they object, and then you decide. And they come to you: when it gets too much, when they still hold planes for you, when they have made a mistake.
##   talk.can("ingrid")              what one can say to her now: [{id, label, group "ask" "tell" "care", on}]
##   talk.speak("ingrid", "space")   says it; the answer comes a moment later
##   talk.waiting                    who waits for an answer of yours: {id: {text, options: [{id, label}], t}}
##   talk.lines("ingrid")            what has been said, newest last: [{t, me, text}]

const PATIENCE := 200.0                  ## s: then they settle it themselves, and remember it
const DESKS := ["TWR", "GND", "DEL", "APP"]
## what holds while it is in force: [what the controllers do, how it reads on the glass]
const ORDERS := {"space": ["APP", "more room between planes"], "close": ["APP", "closer together"], "no_landing": ["APP", "nobody lands"], "no_takeoff": ["TWR", "departures are held"], "no_push": ["GND", "nobody pushes back"], "no_clearance": ["DEL", "no clearances"]}
## how each of them talks when it is quiet, when it is busy, when it is too much, and when they do not want to say it
const MANNER := {
	"walter": {"calm": ["Quiet. My coffee is still hot, that tells you everything.", "Nothing much. I'm watching the birds."], "busy": ["Busy, but it's running.", "Plenty to do. I've seen worse."], "over": ["It's too much. I'm repeating myself, and that's how mistakes happen.", "Honestly? I'm only reacting now, not planning."], "short": ["It's fine.", "I'm managing."]},
	"ingrid": {"calm": ["All quiet. The sequence is clean.", "Easy. Nice gaps, everybody is listening."], "busy": ["Full, but under control.", "Tight. As long as nobody gets creative, it works."], "over": ["No. I'm running out of sky up here.", "Not good. I've started to turn people away from the final."], "short": ["Under control.", "I'm busy. Later."]},
	"samuel": {"calm": ["All good down here! You could land a kite on my taxiways.", "Really quiet. Nice for once."], "busy": ["Lots of moving parts, but they're all moving.", "Busy! I like it. Ask me again in ten minutes."], "over": ["I've got them nose to tail, and I'm not sure who I've talked to.", "It's a mess, to be honest. I'm going in circles."], "short": ["Yeah. Fine.", "It's okay."]},
	"noor": {"calm": ["Everything is written and checked. I'm waiting for work.", "Quiet. I'm sorting tomorrow's flight plans."], "busy": ["A lot of paper, but I'm keeping up.", "It's coming in faster than I'd like, but it's right."], "over": ["I can't check everything twice any more, and that worries me.", "Too many at once. Some of them have been waiting a long time."], "short": ["It's all right.", "I'm fine, thank you."]},
	"elif": {"calm": ["Easy. Give me something harder.", "Nothing going on. I'm ready for more."], "busy": ["Good pace. I like it like this.", "Busy, and it's going well."], "over": ["Okay, this is more than I can do well.", "I'm behind. I hate saying that."], "short": ["I've got it.", "No problem here."]},
	"jonas": {"calm": ["Good, I think! Walter says I'm doing fine.", "Quiet. That's nice, I can look things up."], "busy": ["It's a lot, but I'm keeping my list.", "Um, busy. But I know where everybody is."], "over": ["I'm not sure I can do this alone. Really.", "I've lost the picture a bit. Could somebody sit with me?"], "short": ["It's fine. I think.", "Yes. All good."]},
}
const THANKS := {"walter": ["Thirty years, and it still does me good to hear that.", "Go on. But thanks."], "ingrid": ["Thank you. That helps more than you think.", "Good to know that somebody notices."], "samuel": ["Hey, thanks! That's going on the fridge.", "Means a lot, boss."], "noor": ["That's kind of you. Thank you.", "Thank you. I do try."], "elif": ["Thanks. Does that go in my file?", "I know. But it's nice to hear."], "jonas": ["Really? Thank you!", "That... thanks. I was worried."],
	"olav": ["Thanks. Tell that to the machine.", "Good. I'll be here."], "bea": ["Thanks. It's still ticking, that's what counts.", "You're welcome. Now let me work."], "ops1": ["Thanks. It's cold out here, so that's welcome.", "Any time."], "electric": ["Thanks. Nobody says that to the electrician, normally.", "Cheers. I'll check it once more tomorrow."], "guard": ["Thank you. That's the job.", "Appreciated."], "chief": ["I'll pass it on to the crew.", "Thank you. They earned it."], "ramp": ["I'll tell them. They're soaked, they'll be glad.", "Thanks. We're not done yet, though."], "tug": ["Ha. Thanks.", "You're welcome."], "snow": ["Thanks. Call when it snows.", "Good to hear."], "liaison": ["Thank you. Now drink some water.", "That's sweet. The phone's about to ring again."]}

var b: BossBrain
var waiting := {}                        ## id -> {text, options: [{id, label, do: Callable}], t}
var force := {}                          ## order -> the time it began
var _log := {}                           ## id -> [{t, me, text}]
var _due: Array = []                     ## answers on their way: [t, id, Callable]
var _told := {}                          ## id + matter -> when they last came with it
var spoken := 0                          ## how often the boss has said something
var _hot := {}                           ## desk -> s that it has been too much there
var _check := 4.0
var _thanked := {}

func _init(brain: BossBrain) -> void: b = brain; b.line.connect(_heard)
func release() -> void:
	if b.line.is_connected(_heard): b.line.disconnect(_heard)
	force.clear(); _obey(); _due.clear(); waiting.clear()
func _heard(who: String, text: String, how: String) -> void: if how != "phone" and b.staff.p.has(who): _note(who, false, text)
func _note(id: String, me: bool, text: String) -> void:
	var l: Array = _log.get_or_add(id, []); l.append({"t": b.time, "me": me, "text": text}); if l.size() > 40: l.pop_front()
func lines(id: String) -> Array: return _log.get(id, [])

# ------------------------------------------------------------------ what one can say
func can(id: String) -> Array:
	var x: Dictionary = b.staff.p.get(id, {}); var o := []; if x.is_empty() or x.state == "away": return o
	var d: String = x.desk
	if d != "":
		o.append({"id": "how", "label": "How's it going?", "group": "ask"}); o.append({"id": "need", "label": "What do you need?", "group": "ask"}); if d == "TWR": o.append({"id": "see", "label": "What do you see?", "group": "ask"})
		match d:
			"APP":
				o.append({"id": "space", "label": "More room between them", "group": "tell", "on": force.has("space")}); o.append({"id": "close", "label": "Bring them in closer together", "group": "tell", "on": force.has("close")}); o.append({"id": "no_landing", "label": "Nobody lands for ten minutes", "group": "tell", "on": force.has("no_landing")})
				if force.has("space") or force.has("close") or force.has("no_landing"): o.append({"id": "normal", "label": "Back to normal", "group": "tell"})
			"TWR": o.append({"id": "no_takeoff", "label": "Hold all departures", "group": "tell", "on": true} if force.has("no_takeoff") else {"id": "no_takeoff", "label": "Hold all departures", "group": "tell"}); if force.has("no_takeoff"): o.append({"id": "go_takeoff", "label": "Let them go again", "group": "tell"})
			"GND": o.append({"id": "no_push", "label": "Nobody pushes back for now", "group": "tell", "on": force.has("no_push")}); if force.has("no_push"): o.append({"id": "go_push", "label": "You can push them again", "group": "tell"})
			"DEL": o.append({"id": "no_clearance", "label": "No more clearances for now", "group": "tell", "on": force.has("no_clearance")}); if force.has("no_clearance"): o.append({"id": "go_clearance", "label": "Carry on with the clearances", "group": "tell"})
		if d == "TWR": o.append({"id": "turn", "label": "Turn the runways round", "group": "tell"})
		if b.staff.helper.get(d, "") == "" and not _spare(d).is_empty(): o.append({"id": "helper", "label": "%s sits down with you" % _spare(d).short, "group": "care"})
		if not _spare(d).is_empty(): o.append({"id": "relief", "label": "Break, %s takes over" % _spare(d).short, "group": "care"})
	else:
		if x.state == "way" or not x.task.is_empty(): o.append({"id": "where", "label": "Where are you?", "group": "ask"})
		if not x.task.is_empty(): o.append({"id": "long", "label": "How long will it take?", "group": "ask"}); o.append({"id": "sees", "label": "What does it look like?", "group": "ask"}); o.append({"id": "faster", "label": "Can you do it faster?", "group": "tell"}); o.append({"id": "drop", "label": "Leave it and come back", "group": "tell"})
		else: o.append({"id": "how", "label": "How are you?", "group": "ask"})
		if id == "ramp": o.append({"id": "ramp", "label": "How does the ramp look?", "group": "ask"})
	o.append({"id": "thanks", "label": "Good work today", "group": "care"}); return o
func _spare(d: String) -> Dictionary:
	for c: Dictionary in b.staff.reserves(d): if c.desk == "" and c.state in ["free", "break"] and not b.staff.busy(c.id): return c
	return {}

## The boss says something
func speak(id: String, what: String) -> void:
	spoken += 1
	for o: Dictionary in can(id): if o.id == what: _note(id, true, o.label if o.label.ends_with("?") else o.label + ".")
	_answer(id, _reply.bind(id, what), b.rng.randf_range(1.2, 3.0) * (1.5 if _over(id) else 1.0)); b.touch("staff")
## The boss answers somebody who waits for it
func decide(id: String, option: String) -> void:
	var w: Dictionary = waiting.get(id, {}); if w.is_empty(): return
	for o: Dictionary in w.options: if o.id == option: waiting.erase(id); _note(id, true, o.label if o.label[-1] in "?!." else o.label + "."); _answer(id, o.do, b.rng.randf_range(0.8, 1.8)); b.touch("staff"); return
func _answer(id: String, f: Callable, s: float) -> void: _due.append([b.time + s, id, f])
func _says(id: String, t: String) -> void: if t != "": b.say(id, t, "radio")
## Somebody comes to the boss and wants to know something. options: [[id, label, Callable], ...]
func ask(id: String, matter: String, text: String, options: Array) -> void:
	if waiting.has(id) or not b.door.desk(matter): return
	_told[id + matter] = b.time; waiting[id] = {"text": text, "options": options.map(func(o: Array) -> Dictionary: return {"id": o[0], "label": o[1], "do": o[2]}), "t": b.time, "matter": matter}; _says(id, text); b.touch("staff")
func _since(id: String, matter: String) -> float: return b.time - float(_told.get(id + matter, -9e9))

# ------------------------------------------------------------------ what they answer
func _pick(l: Array) -> String: return str(l[b.rng_say.randi() % l.size()])
func _over(id: String) -> bool: var d: String = b.staff.p[id].desk; return d != "" and b.staff.load_of(d) > 0.8
## Does he tell you how it really is? People who like you do.
func _open(id: String) -> bool: var x: Dictionary = b.staff.p[id]; return x.bond * 0.7 + x.mood * 0.3 > 38.0
static func _n(n: int, what := "") -> String: return ("%s %s" % [["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][n] if n < 10 else str(n), what + ("s" if n != 1 and what != "" else "")]).strip_edges()
func _how(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var d: String = x.desk
	if d == "": return _pick(["Tired, but I'm around.", "I could use a rest."] if x.tired > 60.0 else ["Good. Send me somewhere.", "All right. Waiting for work.", "Fine, thanks."])
	var l: float = b.staff.load_of(d); var m: Dictionary = MANNER.get(id, MANNER.elif); if x.ill: return "I don't feel well. I'm not sure I should be sitting here."
	if l > 0.5 and not _open(id): return _pick(m.short)
	var q: Dictionary = b.w.desk_queue(d); var s := _pick(m.calm if l < 0.36 else (m.busy if l < 0.8 else m.over))
	if l >= 0.36 and q.planes > 1: s += " " + BossBrain.up(_n(q.planes, "plane")) + (", %s for an answer." % (_n(q.waiting) + (" waits" if q.waiting == 1 else " wait")) if q.waiting > 0 else ".")
	for k: String in force: if ORDERS[k][0] == d and b.time - force[k] > 60.0: s += " " + {"no_takeoff": "And I'm still holding everybody at the runway.", "no_push": "And nobody is moving off the gates, as you wanted.", "no_clearance": "And I've stopped the clearances, as you wanted.", "space": "The extra room helps.", "close": "They're close together. I don't want to do this for long.", "no_landing": "They're all circling, burning fuel."}[k]; break
	if x.tired > 64.0: s += _pick([" And I've been sitting here for hours.", " My eyes are getting tired, though."])
	return s
func _need(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var d: String = x.desk; if d == "": return "Nothing. Just tell me where to go."
	if x.tired > 66.0: return _pick(["Ten minutes away from this screen.", "Somebody to take over for a bit. I need air."])
	if b.staff.load_of(d) > 0.8: return "Fewer planes, or somebody next to me who listens in." if b.staff.helper.get(d, "") == "" else "Fewer planes. Two of us aren't enough."
	if not Sim.closed_runways.is_empty() and d in ["TWR", "APP", "GND"]: return "That runway back. Everything goes through one door now."
	if d == "APP" and b.w.f != null and not b.w.f.ils_ok(b.w.landing()): return "The landing beam. I have to talk every single one of them down."
	if d == "GND":
		for a: Aircraft in Sim.aircraft: if a.tags.has("boss_wait") and a.stand != "" and b.w.at_stand(a.stand) != null: return "A free gate. %s has landed and somebody is still standing on %s." % [a.callsign, a.stand]
	return _pick(["Nothing right now. Just tell me early when something closes.", "Nothing. If it stays like this, I'm happy.", "I'm good. Thanks for asking."])
func _see() -> String:
	var o := []; var hold := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == Aircraft.Phase.HOLD_SHORT).size(); var x := b.w.wx()
	if x.vis_sm < 1.5: return "Nothing. I can hear them, but I can't see them. That's fog for you."
	for i: Dictionary in b.incidents.open():
		if o.size() >= 2 or BossWorld.level(i.place) != 99 or i.place == "out": continue
		o.append(["there's something going on %s" % b.w.spot(i.place), "I can see lights %s" % b.w.spot(i.place)][b.rng_say.randi() % 2] if i.owner == "" else "somebody is working %s" % b.w.spot(i.place))
	if hold > 1: o.append("%s are lined up at the runway" % _n(hold))
	if x.precip == "snow": o.append("the snow is starting to stick")
	elif x.precip != "none" and x.precip_rate > 4.0: o.append("the rain is coming down hard")
	if o.is_empty(): return _pick(["A nice evening. Everybody is where they should be.", "Nothing unusual. Two rabbits by the fence.", "All clear, right out to the hills."])
	return BossBrain.up(", and ".join(PackedStringArray(o.slice(0, 2)))) + "."
func _reply(id: String, what: String) -> void:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty(): return
	var d: String = x.desk
	match what:
		"how": _says(id, _how(id)); x.bond = minf(100.0, x.bond + (0.6 if b.time - float(_told.get(id + "asked", -9e9)) > 300.0 else 0.0)); _told[id + "asked"] = b.time
		"need": _says(id, _need(id))
		"see": _says(id, _see())
		"thanks": _thank(id)
		"helper": var c := _spare(d); if not c.is_empty(): b.staff.help(d, c.id); _says(id, _pick(["Good. Two pairs of ears.", "Thanks, that helps.", "I won't say no to that."])); x.bond = minf(100.0, x.bond + 2.0)
		"relief":
			var c := _spare(d); if c.is_empty(): _says(id, _pick(["Who's taking over? Everybody's busy.", "I'd love to, but there's nobody to take over."])); return
			if x.tired < 25.0 and b.staff.load_of(d) < 0.85: _object(id, _pick(["I only just sat down. Do you really want me out?", "Now? I'm wide awake."]), func() -> void: b.staff.relieve(d, c.id, true))
			else: b.staff.relieve(d, c.id, true); x.bond = minf(100.0, x.bond + 1.5)
		"space", "close", "no_landing", "normal", "no_takeoff", "go_takeoff", "no_push", "go_push", "no_clearance", "go_clearance", "turn": _told_to(id, what)
		"where": _says(id, _where(id))
		"long": _says(id, _long(id))
		"sees": _says(id, _sees(id))
		"ramp": _says(id, _ramp())
		"faster":
			var t: Dictionary = x.task; if t.is_empty(): _says(id, "I'm done already."); return
			if t.get("pushed", false): _says(id, _pick(["I'm going as fast as I can. Every call makes it slower.", "I heard you the first time."])); x.mood = maxf(0.0, x.mood - 3.0); return
			if x.tired > 60.0 or x.bond < 35.0: _object(id, "I can, but then I don't check it twice. Is that what you want?", _push.bind(id)); return
			_push(id)
		"drop":
			if x.task.is_empty(): _says(id, "I'm not on anything."); return
			_object(id, _pick(["Then it stays as it is, half done. Sure?", "I'm in the middle of it. Are you sure?"]), func() -> void: b.staff.call_off(id))
func _push(id: String) -> void:
	var x: Dictionary = b.staff.p[id]; if x.task.is_empty(): return
	x.task.pushed = true; x.task.left *= 0.72; x.tired = minf(100.0, x.tired + 7.0); x.mood = maxf(0.0, x.mood - 2.0); _says(id, _pick(["I'll try. No promises.", "All right. Then leave me alone for a minute.", "OK. Cutting corners."]))
func _thank(id: String) -> void:
	var x: Dictionary = b.staff.p[id]; var gone: float = b.time - float(_thanked.get(id, -9e9)); _thanked[id] = b.time
	if gone < 900.0: _says(id, _pick(["You said that already.", "OK, now I'm getting suspicious.", "Thanks. Again."])); return
	if x.mood < 25.0: _says(id, _pick(["Doesn't feel like it, but thanks.", "Nice of you. It was still a bad evening."]))
	else: _says(id, _pick(THANKS.get(id, ["Thanks.", "Good to hear."])))
	x.mood = minf(100.0, x.mood + 8.0); x.bond = minf(100.0, x.bond + 4.0); x.talked = b.time
func _where(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var at := b.w.spot(x.place); var s := b.span(x.left_s)
	return ["Still on my way. I'll be %s in %s." % [at, s], "Not there yet. %s, then I'm %s." % [BossBrain.up(s), at]][b.rng_say.randi() % 2] if x.state == "way" else BossBrain.up(at) + "."
func _long(id: String) -> String:
	var s: float = b.staff.left(id); if s <= 20.0: return "Nearly done."
	var t := BossBrain.up(b.span(s * b.rng_say.randf_range(0.8, 1.25))); return _pick([t + ", if nothing else breaks.", t + ", more or less.", t + ". Maybe less."])
func _sees(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var i: Dictionary = b.incidents.get_one(int(x.task.get("incident", 0))); if x.state == "way": return "Ask me when I'm there."
	if i.is_empty(): return "Like every other time. It'll be fine."
	return str(i._k.say[mini(int(i.stage), 3)])
func _ramp() -> String:
	var bad := []; for k: String in BossRamp.KINDS: var q: Dictionary = b.ramp.crew_state(k); if q.waiting > 0: bad.append([q.waiting, k])
	var stop := b.ramp.stopped(); if stop != "": return "Empty. Nobody goes out there while it's flashing."
	if bad.is_empty(): return _pick(["Good. Everybody who needs a truck has one.", "Running like a watch, touch wood."])
	bad.sort_custom(func(l: Array, r: Array) -> bool: return l[0] > r[0]); var t: Dictionary = b.ramp._queue(bad[0][1])[0]
	return {"fuel": "I'm short of fuel trucks. %s waiting, %s is next.", "bags": "Not enough hands for the bags. %s waiting, %s is next.", "clean": "The cleaners can't keep up. %s waiting, %s is next."}[bad[0][1]] % [BossBrain.up(_n(bad[0][0], "plane")), t.cs]
## With a reason against it. The boss can insist; that costs a little of their liking
func _object(id: String, text: String, f: Callable, other := []) -> void:
	var o := [["do", "Do it anyway", func() -> void: _insist(id); f.call()]]; if not other.is_empty(): o.append(other)
	o.append(["leave", "You're right, leave it", func() -> void: _says(id, _pick(["Good.", "Thanks.", "OK, carrying on."])); b.staff.p[id].bond = minf(100.0, b.staff.p[id].bond + 1.5)]); ask(id, "object", text, o)
func _insist(id: String) -> void: var x: Dictionary = b.staff.p[id]; x.bond = maxf(0.0, x.bond - 3.0); x.mood = maxf(0.0, x.mood - 4.0)

# ------------------------------------------------------------------ instructions to the desks
func _told_to(id: String, what: String) -> void:
	var wx := b.w.wx(); var fuel := _least_fuel()
	match what:
		"space":
			if force.has("space"): _says(id, "They already have it. Any more and Center gets angry."); return
			_on("space"); _says(id, _pick(["Good idea. Seven miles instead of five. It'll take a few minutes until you see it.", "All right, I'm stretching them out."]))
		"close":
			if force.has("close"): _says(id, "Closer than this isn't allowed."); return
			var why := "In this visibility? If one of them needs longer on the runway, the next one has to go around." if wx.vis_sm < 3.0 else ("The runway is wet, they need longer to get off it. I'd rather not." if wx.precip != "none" else ("I'm at my limit as it is. Closer means faster, and I can't talk any faster." if b.staff.load_of("APP") > 0.72 else ""))
			var f := func() -> void: _on("close"); _says(id, _pick(["OK. Tight, then.", "Right. I hope they're awake up there."]))
			if why != "": _object(id, why, f, ["short", "Only for ten minutes", func() -> void: _on("close"); b.later_do(600.0, func() -> void: if force.has("close"): _off("close"); _says(id, "That's ten minutes. I'm giving them their room back.")); _says(id, "Ten minutes. I can do that.")])
			else: f.call()
		"no_landing":
			var f := func() -> void: _on("no_landing"); b.w.stop_until = Sim.time + 600.0; b.phones.trust.center = maxf(0.0, b.phones.trust.center - 4.0); _says(id, "I'm sending them round. Ten minutes, not longer.")
			if fuel < 38.0: _object(id, "One of them has fuel for %d minutes. If we send him round now, he'll call an emergency." % int(fuel), f)
			else: f.call()
		"normal":
			for k: String in ["space", "close", "no_landing"]: _off(k)
			b.w.stop_until = minf(b.w.stop_until, Sim.time); _says(id, "Back to normal.")
		"no_takeoff": _on(what); _says(id, _pick(["Holding them. Tell me when.", "All departures on hold. They won't love it."]))
		"no_push": _on(what); _says(id, _pick(["Everybody stays put. The gates will fill up, though.", "OK, nobody moves. What about the ones that need those gates?"]))
		"no_clearance": _on(what); _says(id, _pick(["I'll tell them to wait.", "All right. I'm collecting them."]))
		"go_takeoff", "go_push", "go_clearance": _off("no_" + what.trim_prefix("go_")); _says(id, _pick(["Good. Here we go.", "Finally. They're on their way.", "OK, I'm working through them."]))
		"turn":
			var to: String = "EAST" if Sim.rwy_config.flow == "WEST" else "WEST"; var c := AIControllers.config_for(to); var t := b.runways.tail(c.arr[0])
			if b.runways.turning > 0.0: _says(id, "We're in the middle of turning. One thing at a time."); return
			if t > 5.0: _object(id, "That gives them %d knots from behind. They'll need a lot of runway. Why do you want that?" % int(t), func() -> void: b.runways.turn(to, true))
			elif b.runways.tail(b.w.landing()) < 4.0: _object(id, "The wind is fine as it is, and turning costs us four minutes. Do you still want it?", func() -> void: b.runways.turn(to, true))
			else: b.runways.turn(to, true)
func _least_fuel() -> float:
	var l := 999.0; for a: Aircraft in Sim.aircraft: if a.phase == Aircraft.Phase.ARRIVAL and a.fuel_min > 0.0: l = minf(l, a.fuel_min)
	return l
func _on(k: String) -> void:
	if k == "space": force.erase("close")
	if k == "close": force.erase("space")
	force[k] = b.time; _obey()
func _off(k: String) -> void: force.erase(k); _obey()
func _obey() -> void:
	if Sim.ai == null: return
	Sim.ai.asked = {}; if force.has("space"): Sim.ai.asked.space = 1.6
	if force.has("close"): Sim.ai.asked.space = -0.7
	for k: String in ["no_takeoff", "no_push", "no_clearance"]: if force.has(k): Sim.ai.asked[k] = true
## What it does to the number of landings, and to the nerves
func rate_cap() -> float: return 24.0 if force.has("space") else 99.0
func rate_more() -> float: return 4.0 if force.has("close") else 0.0
func strain(d: String) -> float: return 1.7 if force.has("close") and d in ["APP", "TWR"] else (0.7 if force.has("space") and d in ["APP", "TWR"] else 1.0)
## "more room between planes": what holds at this desk now
func rule(d: String) -> String:
	for k: String in force: if ORDERS[k][0] == d: return ORDERS[k][1]
	return ""

# ------------------------------------------------------------------ they come to you
func tick(dt: float) -> void:
	for q: Array in _due.duplicate(): if b.time >= q[0]: _due.erase(q); if b.staff.p.has(q[1]): (q[2] as Callable).call()
	for id: String in waiting.keys():
		if b.time - waiting[id].t < PATIENCE: continue
		var m: String = waiting[id].matter; waiting.erase(id); b.staff.p[id].mood = maxf(0.0, b.staff.p[id].mood - 4.0); b.staff.p[id].bond = maxf(0.0, b.staff.p[id].bond - 2.0); b.touch("staff")
		_says(id, {"held": "I haven't heard anything, so I'm letting them go.", "object": "Never mind. I'm leaving it as it is."}.get(m, _pick(["Never mind. I'll manage.", "Forget it, it's sorted."]))); if m == "held": for k: String in ["no_takeoff", "no_push", "no_clearance"]: if ORDERS[k][0] == b.staff.p[id].desk: _off(k)
	if force.has("no_landing") and Sim.time > b.w.stop_until: _off("no_landing"); var a: String = b.staff.seat.get("APP", ""); if b.staff.p.has(a): _says(a, "Ten minutes are over. They're coming in again.")
	_check -= dt; if _check > 0.0: return
	_check = 4.0; for d: String in DESKS: if _desk(d): return
func _desk(d: String) -> bool:
	var id: String = b.staff.seat.get(d, ""); if not b.staff.p.has(id) or not b.reports("controllers", "") or waiting.has(id): return false
	var x: Dictionary = b.staff.p[id]; var l: float = b.staff.load_of(d); _hot[d] = float(_hot.get(d, 0.0)) + 4.0 if l > 0.86 else 0.0; var spare := _spare(d); var q: Dictionary = b.w.desk_queue(d)
	# they still hold planes because of you
	for k: String in ["no_takeoff", "no_push", "no_clearance"]:
		if force.has(k) and ORDERS[k][0] == d and b.time - maxf(force[k], float(_told.get(id + "held", 0.0))) > 260.0 and q.waiting > 0:
			ask(id, "held", {"no_takeoff": "I've still got %s waiting for take-off. Can I let them go?", "no_push": "%s want to leave their gates. Can I start pushing again?", "no_clearance": "%s have been asking for their clearance. Shall I carry on?"}[k] % (_n(q.waiting) if k == "no_takeoff" else BossBrain.up(_n(q.waiting))), [["go", "Yes, let them go", func() -> void: _off(k); _says(id, "Good.")], ["stay", "Not yet", func() -> void: _says(id, "OK. I'll ask again.")]]); return true
	if _hot[d] > 60.0 and _since(id, "over") > 700.0:
		_hot[d] = 0.0; var o := []; if not spare.is_empty() and b.staff.helper.get(d, "") == "": o.append(["help", "%s is coming over" % spare.short, func() -> void: b.staff.help(d, spare.id); x.bond = minf(100.0, x.bond + 2.0)])
		if d in ["APP", "TWR"]: o.append(["slow", "Slow them down", func() -> void: _on("space"); _says(id, "Thank you. That helps in a few minutes.")])
		if d == "GND": o.append(["stop", "Stop the pushbacks", func() -> void: _on("no_push"); _says(id, "Good. Let me sort out the ones that are rolling.")])
		o.append(["on", "Hang on a bit longer", func() -> void: x.mood = maxf(0.0, x.mood - 5.0); _says(id, _pick(["If you say so.", "I'll try. Don't blame me."]))])
		ask(id, "over", BossBrain.up(_pick({"APP": ["I've got %s up here and more coming. I can't keep this up.", "%s on my frequency. Something has to give."], "TWR": ["%s want something from me at the same time. This is getting tight.", "It's too much, %s and one pair of eyes."], "GND": ["I've got %s moving and nowhere to put them.", "%s on the taxiways. I'm losing track."], "DEL": ["%s waiting for clearances. I can't type any faster.", "I'm buried here. That's %s."]}[d]).replace("%s", _n(q.planes, "plane"))), o); return true
	if x.tired > 70.0 and _since(id, "tired") > 900.0:
		var o := []; if not spare.is_empty(): o.append(["go", "Go, %s takes over" % spare.short, func() -> void: b.staff.relieve(d, spare.id, true); x.bond = minf(100.0, x.bond + 2.0)])
		o.append(["later", "Can you do another twenty minutes?", func() -> void: x.mood = maxf(0.0, x.mood - 3.0); _says(id, _pick(["Twenty. Not twenty-five.", "If I have to."]))]); ask(id, "tired", _pick(["I've read the same line three times now. I need a break.", "Can somebody take over for ten minutes? I'm getting slow.", "I'm tired. Better you hear it from me than from a pilot."]), o); return true
	var turn: float = b.runways.turn_time()
	if d == "TWR" and turn > 0.0 and turn < b.time + 900.0 and b.runways.turning <= 0.0 and _since(id, "wind") > 1500.0:
		var to: String = "EAST" if Sim.rwy_config.flow == "WEST" else "WEST"; ask(id, "wind", "The wind's coming round. In about %s they'll have it from behind. When do you want to turn the runways?" % b.span(turn - b.time), [["now", "Now", func() -> void: b.runways.turn(to, true)], ["then", "When it gets there", func() -> void: b.later_do(maxf(30.0, turn - b.time), func() -> void: if Sim.rwy_config.flow != to: b.runways.turn(to, true)); _says(id, "OK. I'll do it when it's time.")], ["no", "I'll tell you", func() -> void: _says(id, "Fine. Don't forget it.")]]); return true
	if d == "GND" and _since(id, "gates") > 1100.0:
		var n := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.tags.has("boss_wait") and a.stand != "" and b.w.at_stand(a.stand) != null and a.on_ground).size()
		if n >= 2: ask(id, "gates", "%s have landed and have no gate. %s is sending them faster than I can park them." % [BossBrain.up(_n(n, "plane")), b.staff.name_of(b.staff.seat.get("APP", ""))], [["slow", "I'll slow the landings", func() -> void: _on("space"); _says(id, "Thanks. I'll park them on the taxiway until then.")], ["gates", "I'll find you gates", func() -> void: _says(id, "Good. Any will do.")]]); return true
	if _since(id, "slip") > 600.0:
		for s: Dictionary in b.staff.slips.slice(-2): if s.who == id and b.time - s.t < 40.0 and s.t > 0.0 and x.bond > 30.0:
			ask(id, "slip", (_pick(["That was my mistake just now%s. I caught it, but it was close.", "I gave the wrong instruction%s. He read it back, and I noticed. Sorry."])) % (" with %s" % s.callsign if s.callsign != "" else ""), [["ok", "It happens. Carry on", func() -> void: x.bond = minf(100.0, x.bond + 3.0); x.mood = minf(100.0, x.mood + 4.0); _says(id, _pick(["Thanks.", "Thank you. I'm back on it."]))], ["bad", "That must not happen again", func() -> void: x.mood = maxf(0.0, x.mood - 8.0); x.bond = maxf(0.0, x.bond - 2.0); x.careful = b.time + 900.0; _says(id, "Understood.")]]); return true
	return false
