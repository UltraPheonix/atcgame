class_name FirmChief
extends Node
## The work of the boss table while he is somewhere else. Two cases:
##   he has a manager        that person sits at the boss table whenever he does not, sees to everything, and rings him only for what costs more than the limit
##   he has none             it comes to him: the telephone at his desk rings, one thing at a time, with a few quick answers. What he leaves alone gets worse, as it always did
## The telephone is the one that stands on every desk of the tower (tower/station_desk.gd), or one of those on the lower floors (boss/around). It speaks through BossAround, and the answers stand
## beside it in the room (boss/around/words.gd): number keys, or look and use.

const WAIT_S := 75.0                     ## s a question of the manager stays open. Then he does what he thinks is right, or leaves it
const LATER_S := 110.0                   ## s of quiet after "Later"
const RING_S := 3.4

## The hands of the manager: the same that prove the balance of boss mode (boss/bots.gd), with his skill, his speed and his limit
class Hands extends BossBots:
	var c: FirmChief
	func _init(brain: BossBrain, chief: FirmChief) -> void: super(brain, "urgent"); c = chief
	func may(i: Dictionary, o: String) -> bool: return c.may(i, o)
	func may_spend(k: float, _what: String) -> bool: return c.dollars(k) <= c.limit()

var f: Firm
var hands: Hands
var on := false                          ## the manager has the table now
var ask := {}                            ## what he wants to know from the owner: {key, i, o, cost, text, t}
var ringing := false
var _said := {}                          ## key -> "yes" "no" or the brain time until which it is left alone
var _later := {}
var _t := 0.0
var _ring := 0.0
var _near := 0.0
var _boss: BossBrain
var _phones := {}                        ## desk -> Interactable on its telephone
var _toast := -99.0

func setup(firm: Firm) -> void: f = firm; name = "Chief"
func release() -> void:
	for d: String in _phones: if is_instance_valid(_phones[d]): _phones[d].queue_free()
	_phones.clear(); hands = null; _boss = null; f = null; set_process_unhandled_key_input(false)

func who() -> String: return str(f.co.s.manager.who)
func limit() -> int: return int(f.co.s.manager.limit)
func info() -> Dictionary: return Manager.of(f.co)
## The id this person has among the people of the brain
func id() -> String: return str(info().get("look", "liaison"))
func dollars(k: float) -> int: return f.dollars(k)

# ================================================================== every frame
func tick(d: float) -> void:
	var b := BossMode.brain; if b == null or f == null: return
	if _boss != b: _boss = b; hands = null; ask = {}; _said.clear(); _later.clear(); on = false; _near = 0.0; _staff()
	_t -= d; if _t <= 0.0: _t = 0.5; _sets(); _half(b)
	_near = 0.0 if not Firm.at_table() else _near + d
	var mine := Firm.at_table() and _near > 1.2; var has := who() != ""
	if on and (mine or not has): _hand_back(b)
	elif not on and has and not Firm.at_table(): _takes(b)
	if on and hands != null: hands.skill = float(info().skill); hands.hand = float(info().hand); hands.tick(d * Sim.time_scale)

func _takes(b: BossBrain) -> void:
	on = true; hands = Hands.new(b, self); _staff(); b.say(id(), ["I have the table.", "Go ahead, I'm here.", "I'll look after it."][int(b.time) % 3], "desk")
func _hand_back(b: BossBrain) -> void:
	on = false; ask = {}; hands = null; if who() == "": return
	var l: Array = b.incidents.open().filter(func(i: Dictionary) -> bool: return not i.quiet); var t := "Nothing is open. It's all yours."
	if not l.is_empty(): t = "%s is open: %s. I'm on it with %s." % ["One thing" if l.size() == 1 else "%d things are" % l.size(), b.incidents.called(l[0]), b.staff.name_of(l[0].owner)] if str(l[0].owner) != "" else "%s open: %s. Nobody has it yet." % ["One thing is" if l.size() == 1 else "%d things are" % l.size(), b.incidents.called(l[0])]
	b.say(id(), t.replace("things are is open", "things are open"), "desk")

## The manager is one of the people in the tower, with a name on every list, and never sent anywhere
func _staff() -> void:
	var b := BossMode.brain; if b == null: return
	for w: String in Manager.WHO:
		var x: Dictionary = Manager.WHO[w]; if x.look == "liaison": continue
		if w == who() and not b.staff.p.has(x.look):
			var q: Dictionary = b.staff.p.liaison.duplicate(true); q.merge({"id": x.look, "name": x.name, "short": x.short, "role": "manager", "home": "boss", "place": "boss", "from": "boss", "voice": x.voice, "skill": x.skill, "task": {}, "queue": [], "skills": {}, "then": Callable(), "state": "free", "desk": "", "tired": 10.0}, true); b.staff.p[x.look] = q
		elif w != who() and b.staff.p.has(x.look) and b.staff.p[x.look].role == "manager": b.staff.p[x.look].state = "away"; b.staff.p[x.look].place = "out"; b.staff.p[x.look].home = "out"
		elif w == who() and b.staff.p[x.look].state == "away": b.staff.p[x.look].merge({"state": "free", "place": "boss", "home": "boss"}, true)
	b.touch("staff")

# ================================================================== money and the limit
func cost(i: Dictionary, o: String) -> int:
	var b := BossMode.brain; var k := 0.0
	for w: Dictionary in i._ways: if w.id == o: k = float(w.get("cost", 0.0))
	if o.begins_with("call:"): k += float(BossIncidents.SERVICE.get(o.trim_prefix("call:"), ["", 0.0, 0.0])[2])
	return dollars(k) if b != null else 0
func may(i: Dictionary, o: String) -> bool:
	var c := cost(i, o); if c <= limit(): return true
	var key := "%d %s" % [i.id, o]; var s: Variant = _said.get(key); if s is String: return s == "yes"
	var b := BossMode.brain
	if ask.is_empty() and float(_later.get(key, -1.0)) < b.time: ask = {"key": key, "i": int(i.id), "o": o, "cost": c, "t": b.time, "title": BossBrain.up(b.incidents.called(i)), "text": "%s. %s: that costs %s. Do we do it?" % [BossBrain.up(b.incidents.called(i)), b.incidents.order_label(i, o), f.co.Ledger.money(c)]}; _toast = -99.0
	return false
## Twice a second: questions that are old, or have answered themselves
func _half(b: BossBrain) -> void:
	if not ask.is_empty():
		var i := b.incidents.get_one(ask.i)
		if i.is_empty() or i.state == "closed" or not on: ask = {}
		elif b.time - float(ask.t) > WAIT_S and (BossAround.it == null or BossAround.it.phone_at == Vector3.INF):
			var go: bool = i.large or i.level == "danger"; _said[ask.key] = "yes" if go else "no"; b.say(id(), "I couldn't reach you, so I did it: %s." % b.incidents.order_label(i, ask.o) if go else "You didn't answer, so I try it without.", "radio"); ask = {}

# ================================================================== the telephone
## What he would be told now, {} = nothing waits: {who, name, text, options, do, key}
func matter() -> Dictionary:
	var b := BossMode.brain; if b == null or f == null or Firm.at_table(): return {}
	if on:
		if ask.is_empty(): return {}
		var a := ask; return {"key": "ask", "who": id(), "name": info().short, "text": a.text, "options": [{"id": "yes", "label": "Do it"}, {"id": "no", "label": "Not for that money"}, {"id": "up", "label": "Raise the limit to %s" % f.co.Ledger.money(_next_limit(a.cost))}],
			"do": func(o: String) -> void: _said[a.key] = "no" if o == "no" else "yes"; ask = {}; if o == "up": Manager.limit(f.co, _next_limit(a.cost))}
	var w: Array = b.phones.waiting().filter(func(c: Dictionary) -> bool: return c.line != "desk" and float(_later.get("call%d" % c.id, -1.0)) < b.time)
	if not w.is_empty(): return {"key": "call%d" % w[0].id, "who": str(w[0].who), "name": str(w[0].name), "call": int(w[0].id)}
	for q: String in b.talk.waiting:
		var x: Dictionary = b.talk.waiting[q]; var k := "talk" + q; if b.time - float(x.t) < 6.0 or float(_later.get(k, -1.0)) > b.time: continue
		return {"key": k, "who": q, "name": b.staff.name_of(q), "text": str(x.text), "options": x.options, "do": func(o: String) -> void: b.talk.decide(q, o)}
	for x: Dictionary in b.decisions:
		var k := "dec%d" % x.id; if b.time - x.t < 6.0 or float(_later.get(k, -1.0)) > b.time or x.get("via", "") == "phone": continue
		return {"key": k, "who": "liaison", "name": "Grace", "text": "%s. %s" % [x.title, x.text], "options": x.options, "do": func(o: String) -> void: b.answer(x.id, o)}
	var l: Array = b.incidents.for_boss().filter(func(i: Dictionary) -> bool: return i.waits == "you" and b.time - float(i.t0) > 12.0 and float(_later.get("inc%d" % i.id, -1.0)) < b.time and i._needs.any(func(n: Dictionary) -> bool: return not n.done and n.task == 0))
	l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return _heavy(x) > _heavy(y))
	for i: Dictionary in l: var o := quick(i); if not o.is_empty(): return {"key": "inc%d" % i.id, "who": "liaison", "name": "Grace", "text": _tell(b, i), "options": o, "do": func(a: String) -> void: if a != "": b.incidents.order(i.id, a, true)}
	return {}
## One sentence about what it is and one about how it stands, the way somebody says it on the telephone
func _tell(b: BossBrain, i: Dictionary) -> String:
	var n := b.incidents.called(i).trim_suffix("."); var sure: bool = i.get("sure", true); var s := str(i.status).replace("Waits for you", "").replace("Held for now", "It holds for now").strip_edges().trim_suffix("."); var place := b.place_name(i.place)
	var t := BossBrain.up(n) + "." if sure else "Somebody told me: %s" % BossBrain.up(n.trim_prefix("“").trim_suffix("”").trim_suffix(".")) + "."
	if sure and place != "" and not place.to_lower() in n.to_lower(): t += " %s." % BossBrain.up(place)
	return t + (" %s." % BossBrain.up(s.trim_suffix(".")) if s != "" and not s.trim_prefix("“").left(12) in n else "") + " What do we do?"
func _heavy(i: Dictionary) -> float: return (4.0 if i.large else 0.0) + {"danger": 2.0, "warn": 1.0}.get(i.level, 0.0) + float(i.stage) * 0.5
func _next_limit(c: int) -> int:
	for v: int in Manager.LIMITS: if v >= c: return v
	return int(ceilf(c / 1000.0)) * 1000
## Three things one can say about it on the telephone without seeing the screens: what a sensible person would do, and two others
func quick(i: Dictionary) -> Array:
	var b := BossMode.brain; var all: Array = b.incidents.orders(i.id).filter(func(x: Dictionary) -> bool: return x.ok); var o := []; var best := b.incidents.best_order(i, 1.0)
	if best != "": for x: Dictionary in all: if x.id == best: o.append(x)
	for g: String in ["send", "switch", "call", "close", "hand", "tell"]: for x: Dictionary in all: if o.size() < 3 and x.group == g and not o.has(x): o.append(x); break
	o = o.map(func(x: Dictionary) -> Dictionary: var c := cost(i, x.id); return {"id": x.id, "label": str(x.label) + (", %s" % f.co.Ledger.money(c) if c > 0 else "")})
	o.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return str(x.label) < str(y.label)); return o        # the best one does not always stand first

func _unhandled_key_input(e: InputEvent) -> void:
	if f == null or not e.is_pressed() or e.is_echo() or not e.is_action("phone") or Game.state != Game.State.SHIFT or BossAround.it == null: return
	if Firm.at_table(): return
	var p := place(); if p == Vector3.INF: return
	get_viewport().set_input_as_handled(); BossAround.it.phone(p)
## The telephone he can reach: the one on the desk he sits at, else one on a lower floor near him
func place() -> Vector3:
	var p: Node = Game.player
	if is_instance_valid(p) and p.seated != null and is_instance_valid(p.seated) and _phones.has(String(p.seated.pos_id)): return _phones[String(p.seated.pos_id)].global_position
	var q: Vector3 = BossAround.it.nearest_phone() if BossAround.it != null and BossAround.it.is_away() else Vector3.INF
	return q if q != Vector3.INF and get_viewport().get_camera_3d() != null and get_viewport().get_camera_3d().global_position.distance_to(q) < 2.4 else Vector3.INF

## Every frame from BossAround: does it ring where he is?
func ring(d: float, a: BossAround) -> void:
	if a.phone_at != Vector3.INF or Firm.at_table(): ringing = false; return
	var m := matter(); if m.is_empty(): ringing = false; _ring = 0.0; return
	var p: Node = Game.player; var desk := String(p.seated.pos_id) if is_instance_valid(p) and p.seated != null and is_instance_valid(p.seated) else ""; var at: Vector3 = _phones[desk].global_position if _phones.has(desk) else (a.nearest_phone() if a.is_away() else Vector3.INF)
	if at == Vector3.INF and not a.is_away() and not _phones.is_empty(): at = _closest()
	_ring -= d; ringing = at != Vector3.INF; var b := BossMode.brain
	if _ring <= 0.0:
		_ring = RING_S; if at != Vector3.INF: Audio.play_at("phone_ring", at, -8.0, 1.05)
		if b.time - _toast > 60.0 * maxf(1.0, Sim.time_scale):
			_toast = b.time
			if at != Vector3.INF: Bus.toast.emit("%s is on the telephone for you. %s" % [m.name, "%s picks it up." % Controls.label("phone") if _phones.has(desk) else "Pick it up at any desk."], "info")
			else: b.say(id() if on else "liaison", "%s is on the telephone for you. There is one on the floors with desks." % m.name, "radio")
func _closest() -> Vector3:
	var c := get_viewport().get_camera_3d(); var o := Vector3.INF; if c == null: return o
	for d: String in _phones: var q: Vector3 = _phones[d].global_position; if absf(q.y - c.global_position.y) < 2.5 and (o == Vector3.INF or q.distance_to(c.global_position) < o.distance_to(c.global_position)): o = q
	return o

## He lifts the receiver (boss/around/around.gd, phone)
func pick_up(a: BossAround) -> void:
	var b := BossMode.brain; var m := matter(); ringing = false
	if m.is_empty(): b.say(id() if on else "liaison", _quiet_word(b), "phone"); a._done_soon(); return
	var key: String = m.key; var later := func() -> void: _later[key] = b.time + LATER_S
	if m.has("call"):
		b.phones.pick_up(m.call); var de: Dictionary = {}; for x: Dictionary in b.decisions: if int(x.get("call", 0)) == m.call: de = x
		if de.is_empty(): a._done_soon(); return
		a.phone_q = {"who": m.who, "options": de.options, "do": func(o: String) -> void: b.answer(de.id, o); b.phones.hang_up(m.call)}; a._offer_phone(); return
	b.say(m.who, m.text, "phone"); var o: Array = m.options.duplicate(); if key != "ask": o.append({"id": "_later", "label": "Later. I'm busy"})
	a.phone_q = {"who": m.who, "options": o, "do": func(x: String) -> void:
		if x == "_later": later.call()
		else: later.call(); m.do.call(x)}
	a._offer_phone()
func _quiet_word(b: BossBrain) -> String:
	var n := b.incidents.for_boss().size()
	if n == 0: return "Nobody needs you. All quiet."
	return "%s open, and somebody is on %s. You can stay where you are." % ["One thing is" if n == 1 else "%d things are" % n, "it" if n == 1 else "each"] if on or not b.incidents.for_boss().any(func(i: Dictionary) -> bool: return i.waits == "you") else "%s open. Come to the table when you can, you see more there." % ["One thing is" if n == 1 else "%d things are" % n]

## The telephones of the four desks can be lifted
func _sets() -> void:
	if _phones.size() == 4 or not is_instance_valid(Game.tower): return
	for s: Node in get_tree().get_nodes_in_group("station_desk"):
		if not s is StationDesk or not s.id in Places.DESKS or _phones.has(s.id): continue
		var box := AABB(); for m: Node in s.get_children(): if m is MeshInstance3D and String(m.name).begins_with("phone_"): var q: AABB = m.transform * m.get_aabb(); box = q if box.size == Vector3.ZERO else box.merge(q)
		if box.size == Vector3.ZERO: continue
		var i := Interactable.new("Pick up the telephone"); var c := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = box.size + Vector3(0.01, 0.02, 0.01); c.shape = sh; i.add_child(c); i.position = box.get_center(); s.add_child(i); _phones[s.id] = i
		i.used.connect(func(_p: Variant) -> void: if BossAround.it != null: BossAround.it.phone(i.global_position))
