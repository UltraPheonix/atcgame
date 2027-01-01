extends BossOpAround
## A storm comes, perhaps. There are ten minutes for six things that all need doing, and the same eight people for all of them. Then it is here, and everything that was not done comes back at the same moment.
##   path   "full" straight over us   "edge" we get the edge of it   "past" it goes by in the north      due   when it is here       d.jobs   what it has done to us: id -> "open" "going" "done" "late"

const PREP := {"tie": 95.0, "carts": 110.0, "bridges": 80.0}            ## s the ramp needs. They do one after the other
## id -> [what is known, who says so, his words, sentence for the order, whom one tells, who goes, where, s of work, his words afterwards, s until it is too late, what happens then, how bad, for what]
const JOBS := {
	"man": ["Somebody was struck on the apron", "ramp", "One of my people's down! He was at the loader when it struck. He isn't moving!", "The ambulance to the man on the apron", "liaison", "", "terminal", 70.0, "He's breathing. We've got him in the car.", 150.0, "The man on the apron had to wait. He's alive, but it doesn't look good.", 5.0, "people"],
	"flip": ["A small plane lies on its back", "ops1", "The wind's just turned a small one over, by the hangar. It's lying on its back like a beetle.", "Look into the plane that turned over", "ops1", "ops1", "hangar", 60.0, "It was empty. Thank God. There's fuel dripping out of it, I've put a drum under it.", 260.0, "Fuel from the small plane has run into the ditch.", 2.0, "safety"],
	"box": ["A container drives over the apron by itself", "ramp", "There's a container rolling over the apron all by itself! It's hit a wing already!", "Catch the container", "tug", "tug", "terminal", 80.0, "I've got it. I've parked the tractor in front of it.", 170.0, "The container's hit a second plane.", 3.0, "machines"],
	"roof": ["A piece of the hangar roof lies on the runway", "TWR", "Something big's just flown across the field. It's lying on the runway. I think it's a piece of the hangar.", "Get that piece of roof off the runway", "ops1", "ops1", "runway", 100.0, "Four metres of tin. I'm sitting on it so it doesn't fly off again.", 300.0, "The piece of roof has flown on, into the approach lights.", 2.5, "safety"],
	"water": ["Water runs into the baggage cellar", "liaison", "There's water in the baggage cellar, up to the ankles, and it's rising. That's where the main cable is.", "Pump the baggage cellar out", "olav", "olav", "level:B", 170.0, "It's going down. I found somebody's sandal in the drain.", 330.0, "The belt motors are under water. No bags tonight.", 2.5, "machines"],
	"glass": ["A window in the hall is broken", "guard", "One of the big windows in the hall's come in. There's glass everywhere, and it's raining on the check-in.", "Clear the people away from the window", "guard", "guard", "terminal", 70.0, "Nobody's near it any more. Two of them have cuts, it's nothing bad.", 200.0, "A woman's cut her arm open on that glass.", 2.0, "people"],
	"lamps": ["Half of the runway lights are out", "electric", "It's struck the lamps. Every second one on the runway's out.", "Repair the lamps at the runway", "electric", "electric", "runway", 170.0, "They're all on again. My ears are ringing.", 420.0, "", 0.5, "safety"],
	"stairs": ["Stairs with people on them fell over", "ramp", "The wind's pushed the stairs away from a plane, with two people on them!", "The ambulance to the people on the stairs", "liaison", "", "terminal", 80.0, "A broken ankle and a bad fright.", 180.0, "They've carried them in on a baggage cart.", 3.0, "people"],
}
## what they say when they do it without being told
const AUTO := {"man": "I've sent the ambulance to him. I didn't want to wait.", "flip": "I'm going over there. Perhaps somebody's sitting in it.", "box": "I'm going after that thing with the tractor.", "roof": "I'm getting that piece of roof off the runway, before it flies on.", "water": "I'm taking the pump down to the cellar.", "glass": "I'm moving them away from the glass.", "lamps": "I'm driving out to the lamps.", "stairs": "I've sent the ambulance to the stairs."}
func mine_too() -> Dictionary:
	var s := {
		"ask_met": ["liaison", "Ask the weather office again. Does it really hit us?"], "window": ["TWR", "What does the sky look like?"],
		"tie": ["ramp", "Tie the small planes down"], "carts": ["ramp", "Everything loose off the apron: carts, containers, cones"], "bridges": ["ramp", "Pull the bridges and the stairs back from the planes"],
		"people_in": ["ramp", "Everybody off the apron, into the building", 0.0, "", ""], "no_fuel": ["ramp", "No fuelling from now on"], "drains": ["snow", "Clean the drains before the rain comes", 0.0, "", "snow"], "gen": ["olav", "Let the generator run already", 0.0, "", "olav"], "more": ["liaison", "Call in everybody who lives nearby"],
		"away": ["APP", "Send the next three to Port Alder now, while there's room"], "wait_out": ["APP", "Those who can wait, wait on the other side of it"], "hold": ["APP", "Nobody lands until I say so"], "tell_all": ["liaison", "Tell the airlines: nothing moves from now on, for half an hour"],
		"round": ["ops1", "Drive along both runways and look", 170.0, "It's gone. I'm driving round to see what it's done.", "ops1"], "planes": ["ramp", "Look at every plane that stood outside", 200.0, "I'm looking at all of them before anybody flies."], "out_again": ["ramp", "You can go out again", 110.0, "The last lightning's ten minutes ago. We're going out."], "sweep": ["snow", "Get the branches and the water off the runways", 190.0, "I've got branches as thick as my arm out here. I'm sweeping.", "snow"],
		"slow": ["APP", "Take them in again, but slowly. Twelve an hour first", 300.0, "I'm letting them in again, one at a time."], "full_again": ["APP", "Back to the normal number", 240.0, "I'm going back up to normal."], "beds": ["liaison", "Camp beds and soup for the ones who don't get away tonight", 380.0, "There are three hundred people who won't get away tonight. I'm getting blankets."],
	}
	for j: String in JOBS: var x: Array = JOBS[j]; s["do_" + j] = [x[4], x[3], (float(x[9]) * 0.55 if j != "man" else 60.0), AUTO[j], x[5]]
	return s
func say() -> Dictionary: return mine_too()
func scene() -> String: return "terminal"
func has_kin() -> bool: return false
func begin() -> void:
	var here_now: bool = not BossOpWorld.can_storm() and b.w.wx().thunder; var r: float = b.rng.randf(); put("path", "full" if r < 0.62 or here_now else ("edge" if r < 0.86 else "past")); put("in", 100.0 if here_now else span(520.0, 760.0)); put("len", span(330.0, 520.0)); d.jobs = {}; d.prep = []; put("due", b.time + float(val("in"))); i.where = "The whole airport"; phase("signs"); put("said_in", roundi((float(val("in")) + span(-160.0, 200.0)) / 60.0))
	if not here_now: BossOpWorld.storm(float(val("in")), float(val("len")), {"full": 1.0, "edge": 0.5, "past": 0.1}[str(val("path"))])
	tell("met", one(["Weather office. There's a storm coming up behind the hills, and a big one. It could be with you in about %d minutes. Or it goes past in the north." % maxi(3, int(val("said_in"))), "Weather office here. We've got a nasty one on the screen, and it's growing. If it doesn't turn, you'll have it in %d minutes or so." % maxi(3, int(val("said_in")))]), "phone"); fact("storm", "A storm may be here at about %s" % clock(b.time + 60.0 * maxi(3, int(val("said_in")))), "met")
	later(float(val("in")), "hits"); later(float(val("in")) * 0.45, "second_word"); later(span(60.0, 100.0), "ramp_asks"); later(span(140.0, 220.0), "captain_asks"); if rnd(0.5): later(float(val("in")) + span(200.0, 400.0), "press")
func lay(s: Dictionary) -> void:
	super(s); d.jobs = Keep.fit({}, s.get("jobs")); d.prep = Keep.fit([], s.get("prep")); var left_: float = float(d.flags.get("due", b.time)) - float(Keep.fit(b.time, s.get("now"))); put("due", b.time + left_)
	for k: String in d.jobs: if d.jobs[k] is Dictionary: d.jobs[k].t = float(d.jobs[k].t) + b.time - float(Keep.fit(b.time, s.get("now")))
	if left_ > 0.0: BossOpWorld.storm(left_, float(val("len", 400.0)), {"full": 1.0, "edge": 0.5, "past": 0.1}[str(val("path", "edge"))])
	elif d.phase == "work": BossOpWorld.storm(20.0, 200.0, 1.0 if str(val("path")) == "full" else 0.5)
func job(id: String) -> String: return str(d.jobs[id].s) if d.jobs.has(id) else ""
func ready(id: String) -> bool: return on("ok_" + id)

func second() -> void:
	if d.phase == "signs" and not d.prep.is_empty():
		var p: Dictionary = d.prep[0]; p.left -= 1.0 * b.staff.speed("ramp") * (1.4 if on("more_here") else 1.0); if p.left <= 0.0: d.prep.pop_front(); put("ok_" + str(p.id)); fact(str(p.id), {"tie": "The small planes are tied down", "carts": "Nothing loose stands on the apron", "bridges": "Bridges and stairs are away from the planes"}[p.id], "ramp", "confirmed"); note("ramp", {"tie": "The small ones are tied down.", "carts": "Everything loose is in the hall.", "bridges": "Bridges and stairs are back."}[p.id] + ("" if d.prep.is_empty() else " Next one."))
	for id: String in d.jobs:
		var j: Dictionary = d.jobs[id]; if j.s == "open" and b.time - float(j.t) > float(JOBS[id][9]) and not j.get("late", false): j.late = true; var x: Array = JOBS[id]; cost(float(x[11]), str(x[10]) if x[10] != "" else str(x[0]), str(x[12])); if x[10] != "": tell(str(x[1]), str(x[10])); fact(id, str(x[10]).trim_suffix("."), str(x[1]), "confirmed"); if x[12] == "people": d.hurt += 1
	if d.phase == "work":
		danger(3 if d.jobs.values().filter(func(j: Dictionary) -> bool: return j.s == "open").size() >= 3 else 2)
		if b.time > float(val("over_at", INF)):
			name_it("What the storm has left"); phase("clear"); danger(1); fact("storm", "The storm has gone by", "met", "confirmed"); tell("met", one(["Weather office. That was it. Behind it it's only rain.", "Weather office. It's over you and out to sea. You can breathe."])); tell("TWR", one(["Look at that. The sun's coming out, as if nothing had happened." if not night() else "I can see the stars again.", "It's quiet. I can hear water running everywhere."]))
			later(span(60.0, 120.0), "stranded"); later(span(90.0, 180.0), "which_first")
	if d.phase == "clear":
		for id: String in d.jobs: if d.jobs[id].s == "open" and d.jobs[id].get("late", false) and b.time - float(d.jobs[id].t) > float(JOBS[id][9]) + 420.0: d.jobs[id].s = "done"
		var open_: int = d.jobs.values().filter(func(j: Dictionary) -> bool: return j.s != "done").size(); if open_ == 0: danger(0)
		if open_ == 0 and on("driven") and on("looked_at") and on("ramp_out") and on("normal"): phase("after"); danger(0)

func when(what: String, arg: Variant) -> void:
	match what:
		"second_word": if d.phase == "signs": _met(rnd(0.5))
		"ramp_asks": if d.phase == "signs" and d.prep.is_empty() and not PREP.keys().any(ready): ask("first", "ramp", one(["I've got eight people. Tie the small ones down, get the loose stuff in, or pull the bridges back? I can't do all of it at once.", "I can see it coming. What do we do first? I won't get everything done."]), [["tie", "The small planes first"], ["carts", "Everything loose first"], ["bridges", "Bridges and stairs first"]], 70.0, "bridges")
		"captain_asks": if d.phase == "signs": var a := _leaver(); var cs: String = a.callsign if a != null else "Halden Air 21"; ask("go_now", "TWR", "%s asks if he can still get out before it. He'd need six minutes to be in the air." % cs, [["yes", "Yes, but now"], ["no", "No. He stays at the gate"], ["his", "Tell him what we know. He decides"]], 60.0, "his", "desk")
		"hits": _hits()
		"strike": _strike(str(arg))
		"hit_plane": var a := _comer(); var cs: String = a.callsign if a != null else "Bay Air 402"; put("hit_cs", cs); tell("APP", "%s has been struck by lightning. Everything still works, he says, but he wants to get down." % cs); fact("hit", "%s was struck by lightning" % cs, "APP"); ask("hit", "APP", "He'd land right through the middle of it. Or he waits twenty minutes with a plane that has been hit. What do I say?", [["land", "Let him land"], ["wait", "He stays outside until it has gone"], ["alder", "Port Alder, if they've still got room"]], 45.0, "wait", "desk")
		"flicker":
			if ready("gen") or rnd(0.4): tell("bea", "The lights flickered. The generator took over before I could say anything." if ready("gen") else "The lights flickered, and came back."); fact("mains", "The electricity from outside comes and goes", "bea")
			else: b.incidents.later("power_cut", 3.0, [i.id])
		"job_done": var id := str(arg); if d.jobs.has(id): d.jobs[id].s = "done"; fact(id, "Dealt with: " + BossBrain.low(str(JOBS[id][0])), str(JOBS[id][5]) if JOBS[id][5] != "" else "ambulance", "confirmed"); tell(str(JOBS[id][5]) if JOBS[id][5] != "" else "ambulance", str(JOBS[id][8]))
		"stranded": tell("ramp", one(["There are about four hundred people in the hall, and nothing's left for hours. They're sitting on the floor.", "Every bench is full. A school class, two weddings and a football team."])); fact("hall", "About four hundred people wait in the hall", "ramp", "confirmed")
		"which_first": ask("order", "airline", "Once you open again: my plane to Oslo has eighty people who'll miss their last connection. The one to Palma has a tired crew who may only fly for another hour. Which one goes first?", [["conn", "Oslo first"], ["crew", "Palma first, before the crew has to stop"], ["queue", "Whoever's ready first"]], 90.0, "queue", "phone")
		"more_here": put("more_here"); tell("ramp", "Six of my people have come in from home. One in his pyjamas.")
		"drained": put("ok_drains"); fact("drains", "The drains are clear", "snow", "confirmed"); tell("snow", "The drains are clear. There was half a tree in one of them.")
		"gen_runs": put("ok_gen"); fact("gen", "The generator runs already", "olav", "confirmed"); tell("olav", "It's running. Let the town switch itself off if it wants to.")
		"driven": put("driven"); var n: int = b.rng.randi_range(2, 5); fact("rwys", "%s things lie on the runways, and water" % Num(n), "ops1", "confirmed"); tell("ops1", one(["Branches, a road sign and somebody's umbrella. The south one's worse. There's a small lake at the end of it.", "The north one's got %s holes from the lightning, as big as a plate. The south one's only wet." % num(n)])); put("dirty")
		"looked": put("looked_at"); var hit: bool = not ready("carts"); fact("planes", "Two planes have dents" if hit else "No plane is damaged", "ramp", "confirmed"); tell("ramp", "Two of them have dents. They're not going anywhere tonight." if hit else "Not a scratch on any of them. I've looked twice."); if hit: cost(1.5, "Two planes were damaged by loose things", "machines")
		"swept": put("dirty", false); fact("rwys", "Both runways are clear", "snow", "confirmed"); tell("snow", "Both runways are clear. I've got firewood for the winter.")
		"tyre": cost(2.0, "A plane rolled over a branch"); tell("TWR", one(["The first one's just rolled over a branch. He thinks it's his tyre.", "There was still a branch lying there. The first one's found it, with his nose wheel."])); b.incidents.later("flat_tyre", 30.0, [i.id])
		_: super(what, arg)
func _met(right: bool) -> void:
	var p := str(val("path")); var said_: String = p if right or p == "full" else "full"; put("met_said", said_); var at := clock(float(val("due")))
	fact("storm", {"full": "The storm comes straight at us, here at %s" % at, "edge": "We get the edge of it at about %s" % at, "past": "It will probably go past in the north"}[said_], "met", "confirmed" if right and since_phase() > 300.0 else "reported"); tell("met", {"full": one(["Weather office. It hasn't turned. It'll be over you at %s.", "Weather office. It's as wide as the whole bay now, and it's coming straight at you. %s, I'd say.", "Weather office again. There's no way round it: you'll have it at %s."]) % at if not on("met_full") else one(["Weather office. Nothing's changed. %s.", "Weather office. I'd love to tell you something else. %s, not a minute later."]) % at, "edge": "Weather office. It's leaning north. You'll get the edge of it, at about %s." % at, "past": "Weather office. I think it's going to miss you. I think."}[said_]); put("met_full", said_ == "full")
func _leaver() -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.phase in [P.PARKED, P.PUSHBACK] and a.on_ground and a.emergency == "": return a
	return null
func _comer() -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.phase == P.ARRIVAL and not a.on_ground and a.emergency == "": return a
	return null
func _hits() -> void:
	var p := str(val("path")); mark("hit")
	if p == "past": name_it("The storm that went past"); phase("clear"); put("missed"); danger(0); fact("storm", "It went past in the north", "met", "confirmed"); tell("TWR", one(["That's it? A few drops and a bit of wind.", "It's going past. Look at it, over there, behind the hills. Beautiful."])); put("driven"); put("looked_at"); d.used.round = b.time; d.used.planes = b.time
	if p == "past": if ready("bridges") or on("people_in"): cost(0.6, "Everything stood still for a storm that went past", "on_time")
	if p == "past": return
	name_it("The storm is here"); phase("work"); put("over_at", b.time + float(val("len"))); danger(2); fact("storm", "The storm is here", "TWR", "confirmed"); tell("TWR", one(["Here it is. I can't see the end of the runway any more. I can't see the runway.", "It's like somebody throwing buckets at the window. Everything's shaking."]), "desk")
	var l := []; if not on("people_in"): l.append("man")
	if not ready("tie"): l.append("flip")
	if not ready("carts"): l.append("box")
	if not ready("bridges"): l.append("stairs")
	if not ready("drains"): l.append("water")
	var luck := b.mixed(["roof", "glass", "lamps"]); l = b.mixed(l); if p == "edge": l = l.slice(0, 2); luck = luck.slice(0, 1)
	else: l = l.slice(0, 4); luck = luck.slice(0, 2)
	var t := 15.0; for id: String in l + luck: later(t, "strike", id); t += span(18.0, 60.0)
	later(span(30.0, 90.0), "hit_plane"); if rnd(0.6): later(span(20.0, 120.0), "flicker")
	if not on("held") and p == "full" and rnd(0.5): b.incidents.later("long_landing", span(30.0, 120.0), [i.id])
	if rnd(0.6): later(span(200.0, 420.0), "shaken", "APP")
func _strike(id: String) -> void: d.jobs[id] = {"s": "open", "t": b.time}; var x: Array = JOBS[id]; fact(id, str(x[0]), str(x[1])); tell(str(x[1]), str(x[2]), "radio")
func came(u: String) -> void:
	if not u in ["amb1", "amb2"]: return
	for id: String in ["man", "stairs"]: if job(id) in ["open", "going"] and not d.jobs[id].get("with", false): d.jobs[id].with = true; d.jobs[id].s = "going"; later(float(JOBS[id][7]), "job_done", id); return
func answered(q: String, o: String, by: String) -> void:
	match q:
		"first":
			for id: String in [o] + PREP.keys().filter(func(x: String) -> bool: return x != o and by == "team"): _prep(id)
			note("ramp", "All right, that first." if by != "team" else one(["I'm starting with the bridges. Then I'll see.", "Then I decide it myself. Bridges first."]))
		"go_now":
			match o:
				"yes":
					if float(val("due")) - b.time > 240.0 or str(val("path")) == "past": win(0.6, "One got away before the storm", "on_time"); note("TWR", "He's rolling.")
					else: cost(1.5, "A plane took off into the storm"); later(120.0, "rough")
				"no": cost(0.3, "One plane stayed at the gate", "on_time"); note("TWR", "He stays. He's cross.")
				_: note("TWR", "He's looking at his own radar. He says he'll stay." if rnd(0.6) else "He says he'll go, and he's rolling already.")
		"hit":
			match o:
				"land":
					if rnd(0.45): b.incidents.later("long_landing", 40.0, [i.id])
					else: tell("APP", "%s is down. The captain says he'll never eat before a flight again." % val("hit_cs")); fact("hit", "%s has landed" % val("hit_cs"), "APP", "confirmed")
				"wait": cost(0.4, "A plane that had been struck had to wait", "people"); fact("hit", "%s waits outside the storm" % val("hit_cs"), "APP", "confirmed")
				_:
					if alder(1, "we have been struck by lightning", str(val("hit_cs", ""))): note("APP", "Port Alder takes him."); fact("hit", "%s flies to Port Alder" % val("hit_cs"), "APP", "confirmed")
					else: tell("alder", "Port Alder. We're full. Everybody had the same idea."); cost(0.6, "Port Alder was full", "on_time")
		"order":
			match o:
				"conn": note("airline", "Oslo it is. Then Palma's off, and I need forty hotel rooms."); cost(0.6, "A flight was cancelled for its crew", "on_time")
				"crew": note("airline", "Good. Then the ones for Oslo sleep here."); cost(0.6, "Eighty people missed their connection", "people")
				_: note("airline", "That's no answer, but all right."); cost(0.8, "Nobody decided which plane goes first", "on_time")
		_: super(q, o, by)
func _prep(id: String) -> void: if not ready(id) and not d.prep.any(func(p: Dictionary) -> bool: return p.id == id): d.used[id] = b.time; d.prep.append({"id": id, "left": float(PREP[id])})
func _ambulance(id: String) -> String:
	for u: String in ["amb1", "amb2"]: if b.ops.at_home(u) or mine(u) and b.ops.units[u].state == "there" and not d.jobs.values().any(func(j: Dictionary) -> bool: return j.s == "going" and j.get("with", false)):
		if mine(u) and there(u): d.jobs[id].s = "going"; came(u); return "They're right next door."
		if u == "amb2": call_city(["amb2"]); d.jobs[id].s = "going"; return "Ours is taken. I've called the city. Seven minutes."
		d.jobs[id].s = "going"; return "They're driving. %s." % BossBrain.up(BossBrain.span(unit(u, "terminal")))
	d.used.erase("do_" + id); return "Both ambulances are out."

func look(id: String) -> String:
	var early: bool = d.phase == "signs"; var up: bool = d.phase == "work"; var past: bool = d.phase == "clear"
	if id.begins_with("do_"): return "" if job(id.trim_prefix("do_")) == "open" else "-"
	match id:
		"ask_met": return "" if early and not calling(id) and since_phase() > 40.0 else "-"
		"window": return "" if early else "-"
		"tie", "carts", "bridges": return "" if early and not open_ask("first") else "-"
		"people_in": return "" if (early or up) and not on("people_in") else "-"
		"no_fuel": return "" if early or up else "-"
		"drains", "gen": return "" if early else "-"
		"more", "tell_all": return "" if early else "-"
		"away": return "" if early and b.ops.alder >= 3 else ("Port Alder is full" if early else "-")
		"wait_out": return "" if early or up else "-"
		"hold": return "" if (early or up) and not on("held") else "-"
		"stop_dep": return "" if (early or up) and not on("no_dep") else "-"
		"go", "slow": return "" if past and on("held") and (id == "slow" or not on("slowed")) else ("" if id == "slow" and past and not on("slowed") and not on("held") and not on("missed") else "-")
		"full_again": return "" if past and (on("slowed") or on("gone_on") or on("missed")) and not on("normal") else "-"
		"round": return "" if past and not on("driven") and not d.people.has("ops1") else "-"
		"planes": return "" if past and not on("looked_at") and on("ramp_out") and not waits_for("looked") else "-"
		"out_again": return "" if past and not on("ramp_out") else "-"
		"sweep": return "" if past and on("dirty") and not d.people.has("snow") else "-"
		"beds": return "" if past and knows("hall") and not on("beds_out") else "-"
	return super(id)
func alone_ok(id: String) -> bool: return super(id) and not (id in ["slow", "go", "dep"] and (not on("driven") or d.phase == "work"))
func _ripe(id: String) -> bool: return super(id) if id != "full_again" else since("gave:slow") < 0.0 or since("gave:slow") > 150.0
func doubt(id: String) -> String:
	match id:
		"people_in": if d.phase == "signs" and float(val("due")) - b.time > 360.0: return "It's still a good way off. If we go in now, six planes stand there half loaded. Now already?"
		"out_again": if since_phase() < 60.0: return "The last lightning was a minute ago. My people don't want to go out yet. Really?"
		"slow", "go": if not on("driven"): return "Nobody's looked at the runways yet. Do I let them land?"
	return super(id)
func done(id: String, by: String) -> String:
	if id.begins_with("do_"):
		var j := id.trim_prefix("do_"); var x: Array = JOBS[j]; if x[5] == "": return _ambulance(j)
		d.jobs[j].s = "going"; put("busy_" + str(x[5])); var s := go(str(x[5]), "runway:" + b.w.pair_of(b.w.landing()) if x[6] == "runway" else str(x[6]), BossBrain.low(str(x[3])), "did:" + j, float(x[7])); return "I'm going. %s." % BossBrain.up(BossBrain.span(s + float(x[7])))
	match id:
		"ask_met": phone("met", span(30.0, 60.0)); return "I'm calling them again."
		"window": var p := str(val("path")); return one(["Black, from here to there. And it's coming this way.", "There's a wall of cloud behind the hills. Every now and then it lights up from inside."]) if p == "full" or rnd(0.4) else "It's black in the north. Here it's only grey."
		"tie", "carts", "bridges": var n: int = d.prep.size(); _prep(id); return "We're starting." if n == 0 else ("After that one. %s things are waiting already." % Num(n) if n > 1 else "After the one we're doing.")
		"people_in":
			put("people_in"); if d.phase == "signs": d.prep.clear(); cost(0.5 + maxf(0.0, float(val("due")) - b.time) / 600.0, "Nobody worked on the apron", "on_time")
			never_job("man"); return one(["Everybody's in. I've counted them.", "We're in. Whatever's still out there stays out there."])
		"no_fuel": put("no_fuel"); return one(["The trucks are going home.", "The hoses are off. Nobody stands out there with a tank full of kerosene."])
		"drains": go("snow", "field", "cleans the drains", "drained", span(130.0, 190.0)); return "All eleven of them. I'm going."
		"gen": go("olav", "level:B", "starts the generator", "gen_runs", span(40.0, 70.0)); return "I'll go and wake it up."
		"more": later(span(260.0, 420.0), "more_here"); cost(0.4, "People were called in from home", "people"); return "I'm calling them. Some of them won't thank you."
		"away":
			if alder(3, "there is a storm coming"): cost(0.9, "Three planes went to Port Alder", "on_time"); put("sent"); return "Three of them are turning. Port Alder has one place left now."
			return "Port Alder says no."
		"wait_out": put("waited"); b.w.stop_until = maxf(b.w.stop_until, Sim.time + maxf(60.0, float(val("due")) - b.time) + 300.0); return "I'm parking them over the sea, behind it."
		"tell_all": put("told_air"); like("airlines", 3.0); return "They're not happy, but they know now. They can tell their people."
		"round": go("ops1", "runway:" + b.w.pair_of(b.w.landing()), "drives along the runways", "driven", span(80.0, 120.0)); return "I'm going to have a look."
		"planes": later(span(120.0, 180.0), "looked"); return "All of them, from nose to tail."
		"out_again": put("ramp_out"); return one(["Boots on, everybody.", "They're going out. Two of them have found an umbrella."])
		"sweep": go("snow", "runway:" + b.w.pair_of(b.w.landing()), "clears the runways", "swept", span(130.0, 180.0)); return one(["I'm bringing the big broom.", "Broom, chainsaw, bucket. I'm on my way."])
		"slow":
			put("slowed"); put("gone_on"); b.runways.hold(12); if on("held"): done_base("go")
			if on("dirty") and rnd(0.4) or not on("driven") and rnd(0.6): later(span(60.0, 140.0), "tyre")
			return "Twelve an hour. The first one's turning in."
		"go":
			put("gone_on"); if on("dirty") and rnd(0.4) or not on("driven") and rnd(0.6): later(span(60.0, 140.0), "tyre")
			return super(id, by)
		"full_again": put("normal"); b.runways.again(); return one(["Back to normal. It'll take an hour until the last one's where he should be.", "Everything's moving again. I've got nineteen of them who all want to be first."])
		"beds": put("beds_out"); win(1.2, "Beds and soup for those who had to stay", "people"); return "Two hundred beds from the town's sports hall, and the baker's making soup."
	return super(id, by)
func never_job(id: String) -> void: d.due = d.due.filter(func(x: Dictionary) -> bool: return not (x.what == "strike" and str(x.arg) == id))
func common(what: String, arg: Variant) -> bool:
	if what.begins_with("did:"): when("job_done", what.trim_prefix("did:")); return true
	if what == "call:met": _met(rnd(0.8)); return true
	if what == "rough": tell("TWR", "He's up, but he's shouting. He says that was the worst minute of his life."); return true
	return super(what, arg)
func leave() -> void:
	if on("slowed"): b.runways.again()
	super()
func sees() -> String: return "Rain sideways. I can see about as far as the fence." if d.phase == "work" and out_there() + d.people.size() > 0 else ""
func wise() -> Array:
	var l := []; for j: String in ["man", "stairs", "box", "glass", "roof", "water", "flip", "lamps"]: l.append("do_" + j)
	if d.phase == "signs": l = ["carts", "ask_met", "gen", "drains", "tie", "bridges", "tell_all", "more"] + (["away"] if str(val("met_said", "")) == "full" else []) + ["window"] + (["no_fuel", "people_in", "hold", "stop_dep"] if float(val("due")) - b.time < 130.0 and str(val("met_said", "full")) != "past" else [])
	elif d.phase == "work": l += ["people_in", "hold", "stop_dep"]
	return l + ["round", "out_again", "sweep", "planes", "beds", "slow", "dep", "full_again", "hands", "debrief", "over"]
func best(q: String) -> String: return {"first": "carts", "go_now": "yes" if float(val("due")) - b.time > 260.0 else "no", "hit": "alder" if b.ops.alder > 0 else "wait", "order": "crew"}.get(q, super(q))
func press_seen() -> String: return "a plane that was struck by lightning"
func press_true() -> String: return one(["The storm has hit us hard. Nothing flies until we've looked at it all", "It was right over us. We're looking at the planes and the runways now"]) + ". " + more_later()
func press_guess() -> Array: return ["a destroyed airport", "planes thrown about by the wind"]
func ending() -> String:
	if on("missed"): return "The storm went past in the north." + (" Everything had been tied down for nothing, and nobody minded." if ready("tie") or ready("carts") else "")
	var late: int = d.jobs.values().filter(func(j: Dictionary) -> bool: return j.get("late", false)).size(); return "The storm was over us for %s. %s" % [BossBrain.span(float(val("len"))), "Everything it broke was dealt with in time." if late == 0 else "%s came too late." % ("One thing" if late == 1 else "%s things" % Num(late))]
func lessons() -> Array:
	var l := super()
	if d.jobs.has("man"): l.append(["ramp_in", "ramp", "I should have had my people inside when you could still see the hills. That's my rule from now on."])
	if d.jobs.has("water"): l.append(["drains", "snow", "Nobody cleaned the drains in autumn. That's on my list now, in red."])
	if not d.prep.is_empty(): l.append(["ramp_time", "ramp", "I need seven minutes for the whole apron. If anybody tells me ten minutes before, it's enough."])
	return l
