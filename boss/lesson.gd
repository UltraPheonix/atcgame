class_name BossLesson
extends RefCounted
## The first ten minutes at the desk of the boss. Grace sits beside you, real things happen, and each of them needs one more part of the desk than the one before.
## She says a thing once, a frame pulses round the place she means, and she goes on as soon as it is done, whatever way it was done. After a while she goes on anyway: nothing here can get stuck.
##   text   what she has said last, shown on the bar over the desk      help   [screen, place on it] that has the frame (BossPanel.point_at), [] = none

const STEPS := [
	{"id": "hello", "say": "Good evening. This is your desk now. I'll sit with you until you know your way around. The screens tell you what's going on. The switches in front of you are only for the big machines.", "wait": 10.0, "most": 10.0},
	{"id": "first", "say": "There's your first one, on the screen in the middle. Read what we know, then pick somebody on the right side and send them.", "help": ["incidents", "send"], "again": "Nobody goes until you send them. Pick a name on the right.", "most": 75.0},
	{"id": "look", "say": "See? Somebody's on the way. The People screen on the left shows where everybody is, and who's getting tired.", "wait": 11.0, "most": 11.0},
	{"id": "second", "say": "And there's another one. Two at once is normal here. Click it on the left side of the screen and decide what to do about it.", "help": ["incidents", "list"], "again": "It's on the list under “Needs you”. Click it, then send somebody or try something else.", "most": 80.0},
	{"id": "phone", "say": "That one's for you. Pick up the phone that's ringing, or press Answer on the Talk screen.", "help": ["phone", "Answer"], "again": "They'll hang up if you let it ring. Press Answer, then tell them what you want to do.", "most": 70.0},
	{"id": "tired", "say": "Walter's been on Tower since noon, and he's worn out. Go to Talk, pick him, and tell him to take a break.", "help": ["phone", "Take a break"], "again": "Tired people make mistakes. Click Walter's name on the Talk screen, then the button with the break.", "most": 80.0},
	{"id": "gate", "say": "Two planes want the same gate. It's the orange one on the Gates screen. Click it, click a free gate, and send it there.", "help": ["gates", "move"], "again": "Click the plane, then the number of a free gate, then the orange button at the bottom of the screen.", "most": 80.0},
	{"id": "talk", "say": "You can talk to anybody, any time. Pick Ingrid on the Talk screen and ask her how it's going. She sees things that your screens don't show you.", "help": ["phone", "How's it going"], "again": "Click Ingrid's name on the Talk screen, then ask her something.", "most": 80.0},
	{"id": "take", "say": "One last thing. Take over, on the People screen, puts you in somebody else's chair. Stand up, and you're back here. Not now. When you need it.", "wait": 12.0, "most": 12.0},
	{"id": "end", "say": "That's all I can teach you. The others call in now, and it gets loud. You'll be fine. I'm around if you need me.", "wait": 8.0, "most": 8.0},
]

var b: BossBrain
var on := false
var at := -1                             ## index in STEPS, -1 = before the first
var text := ""
var help: Array = []
var done: Array = []                     ## ids of the steps that the boss did himself
var from := 0                            ## where it goes on after a pause of a day
var _t := 0.0
var _again := false
var _mark := {}

func _init(brain: BossBrain) -> void: b = brain; on = bool(b.cfg.get("boss_first", false))
func busy() -> bool: return on and at < STEPS.size()
## Grace keeps new trouble away while she explains: only what belongs to the lesson happens
func calm() -> bool: return on and at < 6
func skip() -> void: if on: _finish("All right. Then I'll leave you to it.")
func _finish(t: String) -> void:
	on = false; at = STEPS.size(); help = []; text = ""; b.all_hands(); if t != "": b.say("liaison", t, "phone")
	if BossMode.brain == b: Settings.set_v("boss/taught", true)
	b.touch("lesson")

func tick(dt: float) -> void:
	if not on: return
	if at < 0: _t += dt; if _t > 2.5: _go(from)
	if at < 0: return
	_t += dt; var s: Dictionary = STEPS[at]; var ok := false
	if s.has("wait"): ok = _t >= float(s.wait)
	else:
		ok = _ok(s.id); if ok: done.append(s.id)
		if not ok and not _again and _t > float(s.most) * 0.5: _again = true; text = s.again; b.say("liaison", text, "phone")
	if ok or _t >= float(s.most): _go(at + 1)
func _go(n: int) -> void:
	at = n; _t = 0.0; _again = false; help = []
	while at < STEPS.size() and not _begin(STEPS[at].id): at += 1
	if at >= STEPS.size(): _finish(""); return
	text = STEPS[at].say; help = STEPS[at].get("help", []); b.say("liaison", text, "phone"); b.touch("lesson")
## Makes the thing happen that the step is about. false = it does not fit today, the next one then
func _begin(id: String) -> bool:
	_mark = {"orders": b.incidents._given, "ids": b.incidents.list.map(func(i: Dictionary) -> int: return i.id)}
	match id:
		"first": return _start(["pump_stops", "transformer_hot", "chiller_trips", "water_filter"])
		"second": return _start(["radio_down", "breaker_trips", "aerial_wet", "bridge", "bags", "drain", "debris"])
		"phone":
			var c := b.phones.call_in(5); if c.is_empty(): return false
			c.patience = 90.0; _mark.call = c.id; return true
		"tired":
			var w: String = b.staff.seat.get("TWR", ""); if not b.staff.p.has(w) or w != "walter" or b.staff.reserves("TWR").filter(func(c: Dictionary) -> bool: return c.desk == "").is_empty(): return false
			b.staff.p[w].tired = maxf(b.staff.p[w].tired, 76.0); return true
		"gate": var l := b.gates.clashes(70); _mark.clash = l.size(); _mark.moves = b.gates.moves; return not l.is_empty()
		"talk": _mark.spoke = b.talk.spoken
	return true
func _start(kinds: Array) -> bool:
	for k: String in kinds:
		if not BossKinds.K.has(k) or not b.incidents.can(k): continue
		var i := b.incidents.start(k); if not i.is_empty(): _mark.id = i.id; b.director._recent[k] = b.time; return true
	return false
func _ok(id: String) -> bool:
	match id:
		"first": return b.incidents._given > _mark.orders
		"second": var i := b.incidents.get_one(_mark.get("id", 0)); return i.is_empty() or i._orders > 0 or i.owner != "" or i.state == "closed" or i._handed != ""
		"phone": return b.phones.log.any(func(c: Dictionary) -> bool: return c.t >= b.time - _t and c.how == "answered") and b.decisions.is_empty()
		"tired": return b.staff.seat.get("TWR", "") != "walter" or b.staff.p.values().any(func(x: Dictionary) -> bool: return x.place == "beside:TWR")
		"gate": return b.gates.moves > _mark.moves or b.gates.clashes(70).size() < _mark.clash
		"talk": return b.talk.spoken > _mark.spoke
	return true
