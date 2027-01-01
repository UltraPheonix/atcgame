class_name BossOpAround
extends BossOp
## What happens around every large emergency, whatever it is: a newspaper, relatives, a plane that is too big for the engines we have left, one that runs low on fuel while it waits, somebody at a desk who has had enough.
## A story starts each with later(s, "press"), later(s, "big"), later(s, "thirsty"), later(s, "shaken", "APP"), later(s, "relatives"). Which of them come is a matter of chance and of what was done.

## What people outside have seen of it, what may be said, and what they write when nobody talks to them
func press_seen() -> String: return "fire engines at the airport"
func press_true() -> String: return "We have an emergency. Everybody is working on it. More in an hour"
## The last word to a newspaper, never the same
func more_later() -> String: return str(one(["More in an hour", "I'll call you when I know more", "That's all I know at the moment"]))
func press_guess() -> Array: return ["a crash"]

func common(what: String, arg: Variant) -> bool:
	if super(what, arg): return true
	match what:
		"press": ask("press", "press", one(["Halden Bay News. We've got a film here of %s. What happened?" % press_seen(), "This is the paper. People are sending us pictures of %s. Can you tell us anything?" % press_seen(), "Halden Bay News here. Our readers see %s. Is it bad?" % press_seen()]),
			[["true", press_true()], ["fine", "Nobody is hurt. It's nothing serious"], ["none", "No time now. Call again later"]], 55.0, "none", "phone")
		"paper_wrong": put("press_wrong"); like("press", -14.0); cost(3.0, "The newspaper was told that it was nothing", "people"); tell("liaison", one(["It's on the news that nobody was hurt. The hospital has %s of ours. Now they want to know who said that." % num(d.hurt), "The paper has just called the hospital. They don't believe us any more."]) if d.hurt > 0 else one(["The paper's found somebody who was there. He doesn't call it nothing serious.", "They've got pictures now, and under them it says: 'Nothing serious', says the airport."]))
		"paper_guess": like("press", -5.0); cost(1.2, "The newspaper had to guess", "people"); var g: String = str(one(press_guess())); tell("liaison", one(["The news has it now. They write about %s." % g, "My sister just called. The radio says it was %s." % g, "It's online already, and they call it %s." % g])); if not used("kin") and has_kin(): later(40.0, "relatives")
		"relatives": if not used("kin") and not on("kin_there") and has_kin(): put("kin_there"); tell("ramp" if busy("ramp") == "" else "liaison", one(["There are about thirty people at the information desk. They're waiting for that flight, and nobody tells them anything.", "The families are at the counter. One of them says he's heard there was a fire.", "Somebody should talk to the people who are waiting here. They look at us as if we were hiding something."]), "phone")
		"kin":
			var known := on("names") or on("counted"); put("kin_told")
			if known: win(1.2, "The relatives heard it from us first", "people")
			tell("liaison", one(["I've told them everybody's off the plane, and read out the list. Some of them cried. It was right to go down.", "They know now, every one of them. A man hugged me. I don't know who he was.", "I read out the names, one after the other. Nobody said a word until the last one."]) if known and on("counted") else one(["I've told them what we know. It isn't much, but they're sitting down now.", "They asked me for names, and I haven't got any yet. They're in the quiet room."]))
		"big": _big()
		"thirsty": _thirsty()
		"drop": b.ops.alder = maxi(0, b.ops.alder - 1); b.ops._alder_t = b.time + 540.0
		"shaken": _shaken(str(arg))
		"slip": b.incidents.later("close_call", 5.0, [i.id], {"desk": str(arg), "person": b.staff.seat.get(str(arg), "")})
		"call:hospital": put("beds", 2 + b.rng.randi() % 4); tell("hospital", one(["City hospital. We can take %s bad ones and a dozen others. Tell us who's coming.", "We've got room for %s who need a bed, and we're calling people in. Please don't send everybody to us at once."]) % num(int(val("beds"))))
		"call:names": put("names"); tell("liaison", names_text()); names_known()
		_: return false
	return true
func has_kin() -> bool: return false
func names_text() -> String: return "I've got the list."
func names_known() -> void: pass

# ------------------------------------------------------------------ too few engines at home
func _big() -> void:
	if b.w.f == null or b.w.f.fire_category() >= 7 or on("asked:big"): return
	var a := _big_one(); var c: int = b.w.f.fire_category(); put("big_cs", "" if a == null else a.callsign)
	var name_: String = "%s, %s," % [a.callsign, an(str(AircraftTypes.get_type(a.type).name))] if a != null else str(one(["A 747 with freight", "A big Airbus", "A 777"]))
	ask("big", "APP", "%s wants to land in ten minutes. With our engines out there we're down to category %d, and it needs %d. What do I say?" % [name_, c, need_cat(a)], [["wait", "It waits until an engine is full again"], ["alder", "Port Alder has engines. Send it there"], ["tell", "Tell the captain what we have. He decides"]], 80.0, "wait")
static func an(t: String) -> String: return ("an " if t[0] in "AEIO" else "a ") + t
func need_cat(a: Aircraft) -> int: return AirportField.category_needed(AircraftTypes.get_type(a.type).len) if a != null else 9
func _big_one() -> Aircraft:
	for a: Aircraft in Sim.aircraft: if not a.on_ground and a.phase == P.ARRIVAL and a.emergency == "" and AirportField.category_needed(AircraftTypes.get_type(a.type).len) > b.w.f.fire_category() + 1: return a
	return null
## Port Alder takes four, then it is full too
func alder(n := 1, why := "we can't wait here any longer", cs := "") -> bool:
	if b.ops.alder < n: return false
	b.w.divert(n, why, cs); for k in n: common("drop", null)
	return true
func _thirsty() -> void:
	if not on("held") or since("held") < 240.0: return
	var mins: int = b.rng.randi_range(12, 19); var o := [["alder", "Let it go to Port Alder"], ["wait", "Five more minutes"]]; if Sim.closed_runways.size() < 2: o.insert(1, ["in", "Bring that one in, on the other runway"])
	ask("thirsty", "APP", one(["%d of them are going round out there. One has fuel for %d more minutes, then it has to go somewhere." % [maxi(2, Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.ARRIVAL and not a.on_ground).size()), mins], "One of the ones that are waiting has just told me that it needs a decision. %d minutes, no more." % mins]), o, 70.0, "alder")

# ------------------------------------------------------------------ somebody has had enough
func _shaken(dk: String) -> void:
	var s := desk(dk); if s == "" or on("relieved"): return
	var c: Array = b.staff.reserves(dk).filter(func(x: Dictionary) -> bool: return x.desk == "" and x.id != s); var n: String = b.staff.name_of(s); if c.is_empty(): return
	put("shaken", dk); put("fresh", c[0].id); var w: String = "walter" if s != "walter" and b.staff.p.walter.state != "away" else "liaison"
	ask("relief", w, one(["%s talked to them the whole way. Now %s just sits there and says nothing." % [n, "she" if s in ["ingrid", "noor", "elif"] else "he"], "%s says everything's fine. The hands say something else." % n, "Somebody should get %s out of that chair for a while. That was a lot." % n]), [["yes", "%s takes the desk" % b.staff.name_of(c[0].id)], ["no", "Not now. I need everybody where they are"]], 90.0, "no", "desk")

func best(q: String) -> String:
	match q:
		"gate": return "guard" if busy("guard") == "" else ("ops1" if busy("ops1") == "" else "cut")
		"press": return "true"
		"big": return "alder" if b.ops.alder > 0 else "wait"
		"thirsty": return "in" if Sim.closed_runways.size() < 2 else "alder"
		"relief": return "yes"
	return ""
func answered(q: String, o: String, by: String) -> void:
	match q:
		"press":
			match o:
				"true": like("press", 6.0); win(0.8, "The newspaper heard it from us", "people")
				"fine":
					put("said_fine")
					if d.hurt > 0 or not on("counted") and rnd(0.35): later(span(150.0, 330.0), "paper_wrong")
					else: like("press", 2.0)
				_: later(span(160.0, 340.0), "paper_guess")
		"big":
			match o:
				"wait": cost(0.8, "A big plane had to wait for our engines", "on_time"); if rnd(0.35): later(span(120.0, 260.0), "big_gone")
				"alder":
					if alder(1, "there are not enough fire engines for us", str(val("big_cs", ""))): cost(0.6, "A big plane went to Port Alder", "on_time"); like("airlines", -2.0)
					else: tell("alder", "Port Alder. We're full, we can't take another one."); cost(1.0, "A big plane had to wait for our engines", "on_time")
				_: later(span(28.0, 58.0), "big_no" if rnd(0.3) else "big_yes")
		"thirsty":
			match o:
				"alder":
					if alder(): cost(0.7, "A plane was sent to Port Alder", "on_time")
					else: tell("alder", "Port Alder here. Everything's full. We've got them standing on the taxiways."); b.incidents.later("low_fuel", span(60.0, 140.0), [i.id])
				"in": b.w.stop_until = minf(b.w.stop_until, Sim.time); later(100.0, "stop_again")
				_:
					if rnd(0.5): b.incidents.later("low_fuel", span(150.0, 300.0), [i.id])
					else: later(span(200.0, 280.0), "thirsty_ok")
		"relief":
			put("relieved"); var dk := str(val("shaken", "")); var s := desk(dk) if dk != "" else ""
			if o == "yes":
				if s != "": b.staff.relieve(dk, str(val("fresh", "")), true); b.staff.p[s].bond = minf(100.0, b.staff.p[s].bond + 3.0)
			elif dk != "" and by != "team" and rnd(0.4) or by == "team" and rnd(0.25): later(span(200.0, 480.0), "slip", dk)
		_: answered_base(q, o)
func when(what: String, _arg: Variant) -> void:
	match what:
		"big_gone": tell("APP", "The big one got tired of waiting. It's on its way to Port Alder."); alder(1, "there are not enough fire engines for us", str(val("big_cs", "")))
		"big_no": tell("APP", "He's asked his company, and they say no. He goes to Port Alder."); alder(1, "there are not enough fire engines for us", str(val("big_cs", ""))); cost(0.5, "A big plane went to Port Alder", "on_time")
		"big_yes": tell("APP", one(["The captain says that's enough for him. He's coming in.", "He's asked twice, and then he said yes. He lands."])); win(0.4, "The big one landed", "on_time")
		"stop_again": if on("held"): b.w.stop_until = Sim.time + 900.0; tell("APP", "That one's down. The others still wait.")
		"thirsty_ok": tell("APP", "It's down to ten minutes now. I'm taking it in, whatever you say."); b.w.stop_until = minf(b.w.stop_until, Sim.time); later(100.0, "stop_again")
