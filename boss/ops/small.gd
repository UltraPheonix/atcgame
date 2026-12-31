class_name BossOpSmall
## What the frame of the serious emergencies gives to all the other incidents: who says so and has anybody seen it, and now and then a question of whoever works on it.
## Nobody has to answer. Then they do it their way.

## kind or team -> [what he asks, [[id, answer, s more work (or, below 3, times what is left), chance that it comes back, how much it hurts and whom], ...], what he does by himself, what he says to it]
const ASKS := {
	"water_leak": [["I can put a clamp round the pipe, or I shut the water off and change the piece. Then the cooling stands still for a while.", [["clamp", "A clamp is enough for tonight", 0.45, 0.4], ["change", "Change the piece", 260.0, 0.0]], "clamp"]],
	"breaker_trips": [["I don't know why it tripped. Do I push it in again, or look for the reason first?", [["push", "Push it in", 0.3, 0.45], ["look", "Find the reason first", 200.0, 0.0]], "look"]],
	"gen_stops": [["It wants a new filter. I've got an old one here that would do for a few hours.", [["old", "Take the old one", 0.5, 0.35], ["new", "Get the new one", 180.0, 0.0]], "old"]],
	"server_hang": [["If I restart it now, they lose the flight strips for two minutes. Or I wait until it's quieter.", [["now", "Now", 0.4, 0.0, "on_time", 1.0], ["wait", "Wait until it's quiet", 240.0, 0.0]], "wait"]],
	"debris": [["It's a strip of metal, as long as my arm. It must come from a plane. Do I look for the plane it came from?", [["find", "Yes. Ask the last five crews", 130.0, 0.0], ["leave", "Just pick it up", 0.7, 0.25, "tyre_burst"]], "leave"]],
	"birds": [["They sit in the grass and laugh at me. Shall I drive on the runway with the siren? Nobody can land for a minute.", [["drive", "Drive on it", 0.4, 0.0, "on_time", 0.6], ["wait", "Stay beside it", 120.0, 0.0]], "wait"]],
	"fence_hole": [["The hole is new, and it was cut. Somebody may be inside. Do I mend it or look around first?", [["mend", "Mend it", 0.8, 0.25, "stranger"], ["look", "Look around first", 170.0, 0.0]], "mend"]],
	"crowd": [["They want to talk to somebody who decides. Shall I say you're coming?", [["come", "Say that I'll speak to them later", 0.6, 0.0, "people", 0.8], ["no", "Tell them how it is: we don't know yet", 90.0, 0.0]], "no"]],
	"bag_alone": [["There's a name on it, but I can't read all of it. Do I open it, or do we wait for the dog?", [["open", "Open it", 0.4, 0.0, "safety", 1.5], ["dog", "Wait for the dog", 210.0, 0.0]], "dog"]],
	"ill_person": [["His wife wants to come along in the ambulance. There's one seat.", [["yes", "Take her along", 25.0, 0.0], ["no", "She follows in a taxi", 0.9, 0.0, "people", 0.8]], "yes"]],
	"lift_stuck": [["I can wind them down by hand. It takes a while, but it's sure. Or I try to start it again.", [["wind", "Wind them down", 150.0, 0.0], ["start", "Try to start it", 0.4, 0.3]], "wind"]],
	"flat_tyre": [["I can change it right here, but then the taxiway is shut. Or we tow it slowly, and ruin the wheel.", [["here", "Change it there", 120.0, 0.0], ["tow", "Tow it", 0.6, 0.0, "machines", 1.0]], "here"]],
	"tow_broken": [["The other bar fits if I file a bit off it.", [["file", "File it", 0.5, 0.3], ["wait", "No. Wait for the right one", 180.0, 0.0]], "file"]],
	"bags": [["Two suitcases burst open in there. Do I pack them again as well as I can?", [["pack", "Pack them, and write a note", 80.0, 0.0], ["push", "Push them aside, the belt must run", 0.6, 0.0, "people", 1.0]], "push"]],
	"technicians": [
		["I can do this quickly, and it holds for tonight. Properly takes longer.", [["quick", "Quickly, for tonight", 0.45, 0.35], ["right", "Do it properly", 240.0, 0.0]], "quick"],
		["While I'm here: the part next to it looks bad too. Shall I change both?", [["both", "Yes, both", 210.0, 0.0], ["one", "Only the broken one", 0.95, 0.25]], "one"]],
	"airfield": [["I've got this. Shall I look at the rest of it too, now that I'm out here?", [["all", "Yes, look at everything", 160.0, 0.0], ["back", "No, come back", 0.9, 0.12]], "back"]],
	"ramp": [["The crew wants to know how long. What do I say?", [["true", "Say the truth: we don't know", 0.95, 0.0], ["soon", "Say ten minutes", 0.95, 0.0, "people", 0.6]], "soon"]],
	"security": [["There are people standing around and filming. Do I send them away?", [["away", "Send them away", 60.0, 0.0], ["let", "Leave them", 0.95, 0.0, "people", 0.5]], "let"]],
}
const SAYS := {"boss": ["All right.", "Good, I'll do that.", "If you say so.", "Understood."], "team": ["Nobody answers, so I do it my way.", "I've decided it myself now."]}

## He is there and works. Once in a while he has a question, and only one
static func maybe(b: BossBrain, i: Dictionary, t: Dictionary) -> void:
	if i.has("asked") or i.large or i.bogus or i._handed != "" or int(t.need) != 0 or t.left < 60.0 or b.level == "easy" and b.incidents.open().size() > 3 or b.rng.randf() > 0.3: return
	var l: Array = ASKS.get(i.kind, ASKS.get(i.team, [])); if l.is_empty(): return
	if l == ASKS.technicians and not ["hange", "new ", "Mend", "Free"].any(func(w: String) -> bool: return w in str(i._needs[0].text)): l = l.slice(0, 1)      # a second part next to it only where one is taken out
	i.asked = l[b.rng.randi() % l.size()]; b.later_do(b.rng.randf_range(12.0, 40.0), _ask.bind(b, i, t))
static func _ask(b: BossBrain, i: Dictionary, t: Dictionary) -> void:
	if i.state == "closed" or t.state != "working" or t.left < 20.0: return
	var q: Array = i.asked; b.ops.ask(i, "how", t.who, q[0], q[1].map(func(o: Array) -> Array: return [o[0], o[1]]), 100.0, q[2])
static func answered(b: BossBrain, i: Dictionary, id: String, by: String) -> void:
	if id == "late": return
	var o := []; for x: Array in i.get("asked", [[], []])[1]: if x[0] == id: o = x
	if o.is_empty(): return
	var t := {}; for x: Dictionary in i.tasks: if x.state == "working" and x.need == 0: t = x
	if t.is_empty(): return
	b.incidents._tell(i, t.who, SAYS["boss" if by == "boss" else "team"][b.rng.randi() % (4 if by == "boss" else 2)]); var was: float = t.left
	t.left = maxf(15.0, t.left * o[2] if o[2] < 3.0 else t.left + o[2]); t.work = t.work + t.left - was; i._needs[0].left = t.left; if t.job != 0: i._needs[0].work = maxf(20.0, t.work)
	if float(o[3]) > 0.0 and b.rng.randf() < float(o[3]): b.incidents.later(o[4] if o.size() > 4 and BossKinds.K.has(str(o[4])) else i.kind, b.rng.randf_range(1500.0, 3000.0), [i.id])
	if o.size() > 5: b.day.hit(o[4], o[5], i.title, i.id)
static func gone(b: BossBrain, i: Dictionary) -> void:
	for q: Dictionary in i.get("asks", []): if b.talk.waiting.has(q.who) and str(b.talk.waiting[q.who].matter).begins_with("op%d:" % i.id): b.talk.waiting.erase(q.who)
	i.asks = []

## Who says so: "Olav has seen it" or "Tina says so. Nobody has looked yet"
static func source(b: BossBrain, i: Dictionary) -> String:
	for t: Dictionary in i.tasks: if t.state == "working" and b.staff.p.has(t.who): return "%s is there and has seen it" % b.staff.The(t.who)
	var w: String = i.told.get("who", ""); var n: String = b.staff.The(w) if b.staff.p.has(w) else ""
	if i.sure: return "Somebody has seen it" if n == "" else "%s has seen it" % n
	return "Only a report. Nobody has looked yet" if n == "" else "%s says so. Nobody has looked yet" % n
