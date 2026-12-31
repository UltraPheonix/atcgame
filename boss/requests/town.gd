extends RefCounted
## Requests from people who look at the airport from outside: the police who want one plane by itself, and the weather office with a feeling.

# ================================================================== park that one outside
class Outside extends BossRequestKind:
	const FAR := 75.0                        ## m around it without passengers: the next stand on both sides
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); small = false; urgent = true; weight = 0.8; fig = "safety"
	## A stand of these kinds that this plane can have by then, with nobody next to it
	func _spots(v: Dictionary, kinds: Array) -> Array:
		return Airport.stands.keys().filter(func(s: String) -> bool:
			if not Airport.stands[s].kind in kinds or int(Airport.stands[s].size) < int(v.size): return false
			var o: Aircraft = b.w.at_stand(s); if o != null and o.id != v.ac_id: return false
			var c: Dictionary = b.gates.can_use(v.key, s) if s != v.stand else {"ok": true, "late_s": 0.0}; return c.ok and c.late_s <= 0.0 and BossPromise.people_at(b, BossPromise.near(s, FAR), v.callsign).is_empty())
	func find() -> Dictionary:
		var o := []
		for v: Dictionary in b.gates._visits:
			if v.kind != "arrival" or v.ac_id == 0 or v.state != "inbound" or v.people <= 0 or v.t0 < Sim.time + 420.0 or v.t0 > Sim.time + 1620.0: continue
			var a: Aircraft = Sim.by_id(v.ac_id); if a == null or a.emergency != "" or q.open().any(func(r: Dictionary) -> bool: return r.ref.get("cs", "") == v.callsign or r.ref.get("cs2", "") == v.callsign): continue
			if not _spots(v, ["remote", "cargo"]).is_empty(): o.append(v)
		var v: Variant = some(o); if v == null: return {}
		return {"party": "police", "ref": {"cs": v.callsign, "stand": v.stand, "ac_id": v.ac_id}, "by": bt(v.t0) + 420.0, "x": {"money": b.rng.randf() < 0.65, "people": v.people}}
	func about(r: Dictionary) -> String: return "wants %s by itself" % r.ref.cs
	func opening(r: Dictionary) -> Array: return ["Brandt, police. There's someone on %s we'd like to talk to. Park that one outside, away from the others." % r.ref.cs, "It's Brandt. %s. When it's down I want it by itself, no other passengers next to it. And please don't tell the airline why." % r.ref.cs, "Sergeant Brandt. You've got %s coming in. Put it somewhere quiet for me, not at the terminal." % r.ref.cs]
	func asks(_r: Dictionary) -> Array: return [["why", "What is it about?"], ["danger", "Is he dangerous?", true], ["long", "How long do you need?"]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"why": return ("It's about money. He isn't dangerous, he's just quick on his feet." if r.x.money else "He hurt somebody. That's all I'm saying on this line.") if q.warm(r.party) else "I'd tell you if you needed to know."
			"danger": return "He isn't dangerous, except to his bank." if r.x.money else "I don't want him near a full gate. More I can't say on the phone."
		return "Ten minutes. Twenty if he doesn't feel like walking."
	func _terms(r: Dictionary, kinds: Array, l: Array, t: String) -> Dictionary: return {"what": "stand", "cs": r.ref.cs, "key": "", "kinds": kinds, "list": l, "apart": FAR, "due": r.by, "text": t}
	func yes(r: Dictionary) -> Dictionary: return {"note": "%d people go by bus" % r.x.people, "terms": _terms(r, ["remote", "cargo"], [], "%s stands outside, nobody next to it" % r.ref.cs), "say": "Good. Tell me which stand, and we'll be there. You won't notice us."}
	func buts(r: Dictionary) -> Array:
		var v := BossPromise.visit(b, r.ref); if v.is_empty(): return []
		var l := _spots(v, ["gate"]); if l.is_empty(): return []
		return [{"id": "gate", "label": "Yes, but at a gate, with nobody beside it.", "note": "No bus, but the gates next to it stay empty", "need": 40.0, "refuse": "No. Not at the terminal. Too many doors.", "terms": _terms(r, ["gate"], [], "%s at a gate with nobody beside it" % r.ref.cs), "gain": 3.0, "say": "I'd rather have it outside. But if the doors stay shut until we're there, all right."}]
	func hands(_r: Dictionary) -> Array: return ["ramp", "liaison"]
	func act(r: Dictionary, _who: String) -> bool:
		var v := BossPromise.visit(b, r.ref); if v.is_empty(): return false
		var l := _spots(v, r.terms.kinds); if v.stand in l: return true
		return not l.is_empty() and b.gates.move(v.key, l[0], true).ok
	func too_late(r: Dictionary) -> String: return "%s is at %s already, I can see it. We'll walk, then." % [r.ref.cs, stands(r)] if stands(r) != "" else ""
	func nudge(r: Dictionary) -> Array: return ["Brandt again. My screen still has %s at the terminal." % r.ref.cs, "My people are waiting for %s, and it's still down for the terminal." % r.ref.cs]
	func thanks(r: Dictionary) -> Array: return ["We've got him. He even said thank you. %s is all yours again." % r.ref.cs, "%s: that was quiet. Just as I like it." % r.ref.cs]
	func on_kept(r: Dictionary) -> void: if q.cold(r.party): _shut(r, 10)
	func _shut(r: Dictionary, minutes: int) -> int:
		var v := BossPromise.visit(b, r.ref); var s: String = v.get("stand", r.ref.stand); var n := 0
		for d: String in BossPromise.near(s, 80.0): if b.w.at_stand(d) == null and b.w.f != null and b.w.f.stand_ok(d): b.gates.close(d, minutes, "Closed by the police"); n += 1
		return n
	func alone(r: Dictionary) -> String: var n := _shut(r, 25); return "Then we'll do it our way. %s and everything around it is closed until we're done." % r.ref.cs if n > 0 else "We walked through your whole terminal to get to %s. Everybody has filmed it." % r.ref.cs
	func on_no(r: Dictionary) -> void: q.soon(r, maxf(30.0, r.by - 300.0 - b.time), "shut")
	func happens(r: Dictionary, what: String) -> void: if what == "shut" and not BossPromise.visit(b, r.ref).is_empty() and _shut(r, 20) > 0: q._tells(r, "We've closed the stands around %s ourselves. You'll get them back." % r.ref.cs)
	func after_no(_r: Dictionary) -> Array: return ["That wasn't quite a question. We'll manage.", "Then we'll see to it ourselves."]

# ================================================================== just between us
class Hunch extends BossRequestKind:
	const PASSES := 900.0                    ## s after it was meant to come: then Center sends as many as before, as soon as the weather lets them
	const WHAT := {"storm": "thunder", "fog": "fog", "wind": "a lot of wind"}
	func _init(x: BossBrain, all: BossRequests) -> void: super(x, all); fig = "safety"; weight = 0.8; points = 0.4
	func _bad(s: Dictionary) -> String: return "storm" if s.get("thunder", false) else ("fog" if s.vis_sm < 1.5 else ("wind" if maxf(s.gust_kt, s.wind_kt) >= 32.0 else ""))
	func find() -> Dictionary:
		if q.cold("met") or b.runways.rate <= 24: return {}      # whoever does not listen gets the warning when everybody gets it
		var now: Dictionary = b.w.forecast(Sim.time); if _bad(now) != "": return {}
		var from := 14; for m in range(1, from): if _bad(b.w.forecast(Sim.time + m * 60.0)) != "": return {}
		for m in range(from, 46 if q.warm("met") else 36, 2):
			var w := _bad(b.w.forecast(Sim.time + m * 60.0)); if w != "": return {"party": "met", "ref": {"what": w}, "by": b.time + m * 60.0, "x": {"real": true, "what": w, "rate": b.runways.rate}}
		if now.cover < 0.3 or b.rng.randf() > 0.12: return {}
		return {"party": "met", "ref": {"what": "storm"}, "by": b.time + b.rng.randf_range(1080.0, 1680.0), "x": {"real": false, "what": "storm" if now.temp_c > 9.0 else "fog", "rate": b.runways.rate}}
	func about(_r: Dictionary) -> String: return "has a feeling about the sky"
	func thing(_r: Dictionary) -> String: return "the weather"
	func _n(r: Dictionary) -> String: return WHAT[r.x.what]
	func opening(r: Dictionary) -> Array: return ["I don't have a warning out yet. But I don't like what's coming. Could be %s, around %s. If I make it official, Center slows you down at once, right?" % [_n(r), clock(r.by)], "Yusuf, weather office. This is just between us. I think you'll get %s around %s. My computer says no. My knee says yes." % [_n(r), clock(r.by)]]
	func asks(_r: Dictionary) -> Array: return [["who", "Who has it now?", true], ["sure", "How sure are you?"], ["when", "Is that time any good?"]]
	func reply(r: Dictionary, a: String) -> String:
		match a:
			"who": return ({"storm": "Port Alder has it now. They've stopped loading, and it's moving our way.", "fog": "The harbor has it already. You can't see the cranes any more.", "wind": "The lighthouse has it already. They've measured forty."}[r.x.what]) if r.x.real else "Nobody yet. It's sitting over the water and making up its mind."
			"sure": return "Sixty-forty. Don't ask me which one's the sixty."
		return "Give or take ten minutes. It doesn't read my charts."
	func yes(r: Dictionary) -> Dictionary: return {"label": "Make it official.", "note": "Center sends 24 an hour until it has passed", "terms": {"what": "rate", "max": 24, "from": b.time + 180.0, "until": r.by + 300.0, "due": r.by + 300.0, "text": "at most 24 an hour until %s" % clock(r.by + 300.0)}, "say": "It's out. Don't you dare take more than twenty-four before it's over."}
	func buts(r: Dictionary) -> Array: return [{"id": "quiet", "label": "Not yet. I'll slow down myself by %s." % clock(r.by - 480.0), "note": "Until then nobody else knows", "terms": {"what": "rate", "max": 26, "from": r.by - 480.0, "until": r.by + 300.0, "due": r.by - 480.0, "text": "at most 26 an hour from %s" % clock(r.by - 480.0)}, "say": "Okay. I trust you with that. If it goes wrong, I never called."}]
	func hands(_r: Dictionary) -> Array: return ["liaison"]
	func on_yes(r: Dictionary) -> void: if r.but == "" and b.runways.rate > 24: b.runways.lower(24, r.by + PASSES); b.say("center", "We've just seen the warning. Twenty-four an hour from now on.", "phone")
	func act(r: Dictionary, _who: String) -> bool:
		if r.but == "": on_yes(r)
		return b.runways.rate <= r.terms.max or b.runways.fewer(int(r.terms.max), r.by + PASSES - b.time).ok
	func nudge(r: Dictionary) -> Array: return ["Yusuf again. You're still taking %d an hour. I can count, you know." % b.runways.rate, "Weather office. What we spoke about hasn't gone away. Just saying."]
	func thanks(r: Dictionary) -> Array: return ["There's your weather. And you were ready.", "I hate being right about the weather."] if r.x.real else ["Well. The weather never came. Sorry. Sixty-forty, I said.", "The weather turned away over the water. You'll have to forgive my knee."]
	func alone(r: Dictionary) -> String: b.runways.lower(22, r.by + PASSES); return "I've put the warning out. Center cuts you to twenty-two now. I did say please."
	func on_no(r: Dictionary) -> void: if r.x.real: q.soon(r, maxf(60.0, r.by - b.time), "here")
	func happens(r: Dictionary, what: String) -> void: if what == "here" and _bad(b.w.forecast(Sim.time)) != "": q._tells(r, "There it is. That's what I meant earlier.")
	func after_no(_r: Dictionary) -> Array: return ["Then I haven't said anything.", "Fair enough. Have an umbrella ready."]
