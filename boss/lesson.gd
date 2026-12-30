class_name BossLesson
extends RefCounted
## The first ten minutes at the desk of the boss. Grace sits beside you, real things happen, and each of them needs one more part of the desk than the one before.
## She says a thing once, the control she means pulses, and she goes on as soon as it is done, whatever way it was done. After a while she goes on anyway: nothing here can get stuck.
##   text   what she has said last, shown on the bar over the desk      help   [group, control] of the console that pulses, [] = none

const STEPS := [
	{"id": "hello", "say": "Good evening. This is your desk now. I sit beside you until you know it. Look at the glass first, then at the metal.", "wait": 9.0, "most": 9.0},
	{"id": "first", "say": "There is the first one, in the middle, with its number. Under the glass are six large keys, and each is something you can order. The amber one is what I would do.", "help": ["incidents", "order1"], "again": "Whatever you press, somebody goes. Nobody goes when you press nothing.", "most": 75.0},
	{"id": "look", "say": "See? A name and a time. Now it is his, not yours. On the left you see where all of them are and how tired they look.", "wait": 11.0, "most": 11.0},
	{"id": "second", "say": "Two at once. That is normal here. Turn the big knob to the one that gets worse first.", "help": ["incidents", "pick"], "again": "The one with the shortest time stands on top. Turn the big knob, then press a number.", "most": 80.0},
	{"id": "phone", "say": "That is for you. Lift the phone with the light, or touch the line on the Phone glass. You answer with the same six keys.", "help": ["incidents", "order1"], "again": "Let it ring and they think their part. Lift it, then press 1 or 2.", "most": 70.0},
	{"id": "tired", "say": "Walter has been at Tower since noon and he is worn out. Pick him under People and press Break. Somebody fresh takes his chair.", "help": ["people", "break"], "again": "Tired people read numbers twice. Turn Pick to Walter, then Break.", "most": 80.0},
	{"id": "gate", "say": "Two planes want the same gate. The orange one on the Gates glass. Pick the plane, pick a stand, confirm.", "help": ["gates", "confirm"], "again": "The knobs on the left: a plane, then a stand. The white key does it.", "most": 80.0},
	{"id": "trust", "say": "You cannot do it all yourself. Pick Bea and press Trust: then she mends her machines without asking you first.", "help": ["people", "trust"], "again": "You can take it back at any time. Pick Bea, press Trust.", "most": 80.0},
	{"id": "take", "say": "One more key: Take over. It puts you in the chair of whoever you have picked, and when you get up again you are back here. Not now. When you need it.", "wait": 13.0, "most": 13.0},
	{"id": "end", "say": "That was all I can teach you. The others call in now, and it gets loud. You will be fine. I am on the phone.", "wait": 8.0, "most": 8.0},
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
func skip() -> void: if on: _finish("Good. Then I leave you to it.")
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
		"trust": return not b.trust.given().any(func(r: Dictionary) -> bool: return r.who == "bea")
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
		"trust": return not b.trust.given().is_empty()
	return true
