class_name BossAround
extends Node3D
## Boss mode away from the desk: the building answers to the brain. This node lives as long as the brain does (boss_mode.gd), only reads it, and says and shows in the rooms what is so anyway:
##   crew    boss/around/crew.gd     the people one sees are the staff of the brain
##   words   boss/around/words.gd    talking to somebody who stands in front of one, and at a telephone
##   rooms   boss/around/rooms.gd    lamps and heat; boss/around/board.gd what the big screens tell
##   vans    boss/around/vans.gd     technicians and the electrician on the road
## and here: who is heard where (mouth, loudspeaker in the ceiling, hand radio, telephone), what one sees for oneself, and who calls the boss back.
## A line of the brain is heard once: from the mouth when the person stands near, from the desk when the boss is in the top room, else quietly from the hand radio he carries.

const REACH := 3.2                       ## m: further away one does not talk
const RING := 3.6                        ## s from ring to ring
const NEAR_LAMP := 2.7                   ## m from a machine to see what is wrong with it

static var it: BossAround = null

var b: BossBrain
var crew: BossCrew
var words := BossWords.new()
var rooms: BossRooms
var vans: BossVans
var talking := ""                        ## whom he talks to face to face
var phone_at := Vector3.INF               ## the telephone he has at his ear away from the desk
var phone_q := {}                        ## what it is about: {who, text, options, do}
var away_s := 0.0                        ## s since he left the top room
var cost_us := 0.0
var heard := []                          ## what he has heard and from where, newest last: [who, text, "mouth" "radio" "phone" "ceiling"] (tests)
var _ear := AudioStreamPlayer.new()      ## the handset
var _hand: RadioSpeaker                   ## the hand radio, made when it is needed for the first time
var _ceiling := AudioStreamPlayer3D.new()
var _queue: Array = []
var _slow := 0.0
var _ring := 0.0
var _wait := 0.0
var _look := {}                          ## incident -> s looked at
var _told := {}
var _callback := 25.0
var _chair := &""                        ## he wants this chair, somebody gets up from it
var _chair_t := 0.0
var _greeted := {}

static func begin(brain: BossBrain) -> void:
	end(); if not is_instance_valid(BossMode.it) or not is_instance_valid(Game.tower): return
	it = BossAround.new(); it.b = brain; it.name = "Around"; BossMode.it.add_child(it)
static func end() -> void:
	if is_instance_valid(it): it._stop(); it.queue_free()
	it = null

func _ready() -> void:
	add_child(words); _ear.bus = &"Phone" if AudioServer.get_bus_index(&"Phone") >= 0 else &"Master"; add_child(_ear)
	_ceiling.bus = &"RadioSpk" if AudioServer.get_bus_index(&"RadioSpk") >= 0 else &"Master"; _ceiling.unit_size = 5.0; _ceiling.max_distance = 40.0; add_child(_ceiling)
	b.line.connect(_line); b.hung_up.connect(_hung_up); rooms = BossRooms.new(self); add_child(rooms); vans = BossVans.new(b); add_child(vans)
func _stop() -> void:
	if b != null and b.line.is_connected(_line): b.line.disconnect(_line); b.hung_up.disconnect(_hung_up)
	if crew != null: crew.release()
	if rooms != null: rooms.release(); vans.release()
	crew = null; b = null; set_process(false)

# ================================================================== where the boss is
func eye() -> Vector3: return Game.tower.to_local(get_viewport().get_camera_3d().global_position) if get_viewport().get_camera_3d() != null else Vector3(0, 52, 0)
func level() -> StringName: return People.level_of(eye() - Vector3(0, 0.8, 0))
## Is he out of hearing of his desk?
func is_away() -> bool: return level() != &"12"

# ================================================================== every frame
func _process(d: float) -> void:
	if b == null or Game.state != Game.State.SHIFT: return
	var t0 := Time.get_ticks_usec()
	if crew == null and is_instance_valid(People.it) and People.it.tower != null: crew = BossCrew.new(b, People.it)
	away_s = away_s + d if is_away() else 0.0; _speak(); _phones(d); _talk(d); _sit_down(d); _slow -= d
	if _slow <= 0.0: _slow = 0.25; _see(0.25); _call_back(0.25); _greet()
	cost_us = lerpf(cost_us, Time.get_ticks_usec() - t0, 0.02)

# ================================================================== who is heard where
static func _body(who: String) -> Coworker:
	var p := People.get_person(who); return p if p != null and p.state != Coworker.AWAY else null
## Does he stand so near that one hears him without any loudspeaker? (boss/desk_top.gd asks as well)
static func by_mouth(who: String) -> bool:
	if it == null or it.crew == null: return false
	var p := _body(who); return p != null and People.level_of(p.at) == People.it._room and People.it.near(p) < 7.5

## Does this line come from his mouth and from no loudspeaker? Grace stands beside a new boss for the first ten minutes, whatever way she is said to speak
static func takes(who: String, how: String) -> bool: return (how == "radio" or how == "phone" and who == "liaison" and it != null and it.b != null and it.b.lesson.busy()) and by_mouth(who)

func _line(who: String, text: String, how: String) -> void:
	if text == "" or b == null or b.mute: return
	if who == "boss":
		if how == "radio": _announce(text)
		return
	if (how != "phone" or takes(who, how)) and by_mouth(who): People.say(who, text); _note(who, text, "mouth"); return
	if how == "phone" and phone_at != Vector3.INF: _at_ear(who, text, "phone"); return
	if how == "radio" and is_away() and b.staff.p.has(who): _at_ear(who, text, "radio")
func _note(who: String, text: String, from: String) -> void: heard.append([who, text, from]); if heard.size() > 30: heard.pop_front()

## The hand radio, or the handset of a telephone on another floor
func _at_ear(who: String, text: String, how: String) -> void:
	_note(who, text, how); var n: String = b.staff.p[who].name.get_slice(" ", 0) if b.staff.p.has(who) else BossPhones.WHO.get(who, [who.capitalize()])[0]; subtitle(n + (", radio" if how == "radio" else ", telephone"), text)
	var v: Object = Radio.voices; if v == null or not v.has_method("prepare"): return
	var key := BossEar.key_for(who, text, &"red" if how == "radio" else &"phone"); if key != "": _queue.append([key, how, BossEar.pitch_of(who)]); if _queue.size() > 4: _queue.pop_front()
func subtitle(who: String, text: String) -> void:
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null and "mods" in Game.main else null
	if hud != null and "lines" in hud: hud.lines.append({"msg": {"from": "ROOM", "callsign": who, "text": text}, "t": 3.5 + text.length() * 0.06})

func _speak() -> void:
	if _queue.is_empty() or _ear.playing or _ceiling.playing or _hand != null and _hand.is_on_air(): return
	var v: Object = Radio.voices; var q: Array = _queue[0]; if v == null or v.has_failed(q[0]): _queue.pop_front(); return
	var c: Dictionary = v.clip(q[0]); if c.is_empty() or c.get("stream") == null: return
	_queue.pop_front()
	if q[1] == "radio":
		if _hand == null: _hand = RadioSpeaker.new(); _hand.voices = v; _hand.level_db = -5.0; add_child(_hand)
		_hand.open(q[0], q[2], float(c.length) + 1.0, false, false, {"behind": "", "far": 0.05, "set": BossEar.SET.tech[4]}); return
	var pl: Node = _ceiling if q[1] == "ceiling" else _ear; pl.stream = c.stream; pl.volume_db = float(c.get("gain_db", 0.0)) + {"phone": -5.0, "ceiling": -2.0}[q[1]]; pl.pitch_scale = q[2]
	if q[1] == "ceiling": _ceiling.global_position = _above()
	pl.play()
func _above() -> Vector3: var c := get_viewport().get_camera_3d(); return c.global_position + Vector3(1.2, 1.3, -1.6) if c != null else Vector3.ZERO

## The boss speaks to everybody: a gong and his voice out of the ceiling of every room, and people look up from their work
func _announce(text: String) -> void:
	_note("boss", text, "ceiling"); Audio.play_at("air_gong", _above(), -9.0); subtitle("Loudspeaker", text); var v: Object = Radio.voices
	if v != null and v.has_method("prepare"): var key := BossEar.key_for("boss", text, &"hall"); if key != "": _queue.append([key, "ceiling", 1.0])
	if crew != null: crew.listen()

# ================================================================== telephones that stand elsewhere
## Calls ring at the desk, and where he is as well when a telephone stands there
func _phones(d: float) -> void:
	if Firm.live(): Firm.it.chief.ring(d, self); return
	if phone_at != Vector3.INF: return
	var w: Array = b.phones.waiting(); if w.is_empty() or not is_away(): _ring = 0.0; return
	var p := nearest_phone(); _ring -= d
	if p != Vector3.INF:
		if _ring <= 0.0: _ring = RING; Audio.play_at("phone_ring", p, -7.0, 1.05)
	elif _ring <= 0.0: _ring = 90.0; b.say("liaison", "%s is on the telephone for you. There is one on the floors with desks." % w[0].name, "radio")
func nearest_phone() -> Vector3:
	var fl: Variant = Game.tower.floors; var lv := level(); if fl == null or not fl.FILES.has(lv): return Vector3.INF
	var best := Vector3.INF; var e := eye()
	for n: String in FloorLayout.F[fl.FILES[lv]].SPOTS:
		if n.begins_with("phone_"): var q: Vector3 = fl.spot(lv, n).origin; if best == Vector3.INF or q.distance_to(e) < Game.tower.to_local(best).distance_to(e): best = Game.tower.to_global(q)
	return best
## He lifts a telephone on one of the lower floors (floors/things.gd). Somebody waits on the line, or Grace answers: she knows who wants something from him
func phone(at_: Vector3) -> void:
	if phone_at != Vector3.INF: hang_up(); return
	talking = ""; phone_at = at_; Audio.play_at("click", at_); if Firm.live(): Firm.it.chief.pick_up(self); return
	var w: Array = b.phones.waiting()
	if not w.is_empty():
		var id: int = w[0].id; b.phones.pick_up(id); var de: Dictionary = {}; for x: Dictionary in b.decisions: if int(x.get("call", 0)) == id: de = x
		if de.is_empty(): _done_soon(); return
		phone_q = {"who": str(w[0].who), "options": de.options, "do": func(o: String) -> void: b.answer(de.id, o); b.phones.hang_up(id)}; _offer_phone(); return
	_matter()
## The next thing that waits for him, told by Grace: a question of somebody, a decision, or the worst that is open
func _matter() -> void:
	for id: String in b.talk.waiting:
		var q: Dictionary = b.talk.waiting[id]; b.say("liaison", "%s asks: %s" % [b.staff.The(id), q.text], "phone"); phone_q = {"who": id, "options": q.options, "do": func(o: String) -> void: b.talk.decide(id, o)}; _offer_phone(); return
	for x: Dictionary in b.decisions:
		b.say("liaison", "%s. %s" % [x.title, x.text], "phone"); phone_q = {"who": "liaison", "options": x.options, "do": func(o: String) -> void: b.answer(x.id, o)}; _offer_phone(); return
	var l: Array = b.incidents.open().filter(func(i: Dictionary) -> bool: return i.waits == "you")
	b.say("liaison", "Nobody waits for you. All quiet up here." if l.is_empty() else "%s. %s. You decide that better from your desk." % [b.incidents.called(l[0]), l[0].status], "phone"); _done_soon()
func _done_soon() -> void: phone_q = {}; _wait = 4.5
func _offer_phone() -> void: _wait = 1.4
func hang_up() -> void:
	if phone_at != Vector3.INF: Audio.play_at("click", phone_at)
	phone_at = Vector3.INF; phone_q = {}; words.away()
func _hung_up(_id: int, _how: String) -> void: _ring = 0.0

# ================================================================== face to face
func words_for(p: Coworker) -> String:
	if talking == p.id: return "That is all, %s" % p.short()
	return "%s wants to ask you something" % p.short() if b.talk.waiting.has(p.id) else "Talk to %s" % p.short()
func talk_to(id: String) -> void:
	if talking == id: _end_talk(); return
	hang_up(); talking = id; var p := _body(id); if p == null: talking = ""; return
	_turn_to(p); var q: Dictionary = b.talk.waiting.get(id, {}); p.say(str(q.text) if not q.is_empty() else hello(id)); _wait = minf(p.speaking * 0.6, 2.2)
func _end_talk() -> void:
	var p := _body(talking); talking = ""; words.away(); if p != null: p._gaze_t = minf(p._gaze_t, 0.6)
func _turn_to(p: Coworker) -> void:
	p.follow(func() -> Vector3: return People.it._cam, 40.0)
	if p.state == Coworker.STAND and p.is_free() and not p._knelt and p.act != "fix": p.act = "stand"; p.act_t = 30.0; p.then([{"do": "turn", "to": People.it._cam}])
## The first words: how somebody says yes who is rested, busy, tired or cross
func hello(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var l: Array = ["Boss.", "Yes?", "What can I do?"]
	if x.mood < 45.0: l = ["What is it?", "Yes. What now?"]
	elif x.tired > 72.0: l = ["Hm? Yes.", "Sorry. I am listening."]
	elif x.desk != "" and b.staff.load_of(x.desk) > 0.75: l = ["Quickly, please.", "One second. Go on."]
	elif not x.task.is_empty(): l = ["Come and look at this.", "You came down yourself."]
	elif x.state == "break": l = ["Sit down for a minute.", "Is it quiet up there?"]
	return l[(int(b.time) + absi(hash(id))) % l.size()]
## What he can say to this person here: a question that waits first, else the same as on the Talk screen, and what only goes face to face
func options(id: String) -> Array:
	var q: Dictionary = b.talk.waiting.get(id, {}); if not q.is_empty(): return q.options.map(func(o: Dictionary) -> Dictionary: return {"id": o.id, "label": o.label, "wait": true})
	var o: Array = b.talk.can(id).filter(func(c: Dictionary) -> bool: return c.id != "where" and not c.get("on", false)); var x: Dictionary = b.staff.p[id]
	if x.desk != "" and not x.desk in b.holding: o.insert(mini(2, o.size()), {"id": "_sit", "label": "Let me sit here for a while"})
	if str(x.place).begins_with("beside:") and str(x.place).get_slice(":", 1) in b.holding: o.push_front({"id": "_back", "label": "It is your desk again"})
	return o
func _pick(o: Dictionary) -> void:
	var id := talking; if id == "": return
	if o.id == "_sit": _end_talk(); ask_chair(StringName(b.staff.p[id].desk)); return
	if o.id == "_back": b.give_back(str(b.staff.p[id].place).get_slice(":", 1)); _end_talk(); return
	_turn_to(_body(id)); if o.get("wait", false): b.talk.decide(id, o.id)
	else: b.talk.speak(id, o.id)
	_wait = 5.5

func _talk(d: float) -> void:
	_wait -= d
	if phone_at != Vector3.INF:
		var c := get_viewport().get_camera_3d(); if c == null or c.global_position.distance_to(phone_at) > 2.6: hang_up(); return
		if words.on() or _wait > 0.0: return
		if phone_q.is_empty(): hang_up(); return
		var q := phone_q; words.offer(q.options, func() -> Vector3: return phone_at + Vector3(0, 0.55, 0) if phone_at != Vector3.INF else Vector3.ZERO, func(o: Dictionary) -> void: phone_q = {}; _wait = 4.0; q.do.call(o.id)); return
	if talking == "": return
	var p := _body(talking); if p == null or People.level_of(p.at) != People.it._room or People.it.near(p) > REACH or Game.player != null and Game.player.seated != null: _end_talk(); return
	if words.on() and words.unsaid() and b.talk.waiting.has(talking) and not words.options.any(func(o: Dictionary) -> bool: return o.get("wait", false)): words.away(); _wait = 0.0      # a question of theirs goes before the small talk
	if words.on() or _wait > 0.0 and p.speaking <= 0.0 and _wait > 1.0 or p.speaking > 0.0: return
	if _wait > 0.0: return
	if p._gaze_t < 2.0: _turn_to(p)
	words.offer(options(talking), func() -> Vector3: return p.head_global() if is_instance_valid(p) else Vector3.ZERO, _pick)

## Whoever walks past says something short, once in a while
func _greet() -> void:
	if crew == null or talking != "" or phone_at != Vector3.INF: return
	for id: String in crew.want:
		var p := _body(id); if p == null or p.speaking > 0.0 or not People.it._seen.get(id, false) or People.it.near(p) > 2.6 or b.time - float(_greeted.get(id, -9e9)) < 420.0 or b.time < 40.0: continue
		if p.state == Coworker.SIT and p.desk != &"" or People.it._cam_f.dot((p.eyes() - People.it._cam).normalized()) < 0.8: continue
		_greeted[id] = b.time; p.follow(func() -> Vector3: return People.it._cam, 2.6); var x: Dictionary = b.staff.p[id]
		if x.mood > 60.0: p._smile_to = 0.4; b.later_do(4.0, func() -> void: if is_instance_valid(p): p._smile_to = 0.0)
		if p.path.is_empty() and x.task.is_empty(): p.say(["Boss.", "Good to see you down here.", "Everything all right?"][absi(hash(id) + int(b.time)) % 3] if x.mood > 45.0 else "Hm."); return

# ================================================================== a chair of a station, at the real desk
func ask_chair(d: StringName) -> void:
	if String(d) in b.holding or _chair != &"": return
	_chair = d; _chair_t = 0.0; b.take(String(d))                        # what is going on there is said by its person (brain.take), then he gets up (crew.gd)
func _sit_down(d: float) -> void:
	if _chair == &"": return
	_chair_t += d; var pl: Node3D = Game.player; var c: TowerChair = Game.tower.chairs.get(_chair); if pl == null or c == null or not String(_chair) in b.holding: _chair = &""; return
	if _chair_t > 1.0 and not c.occupied and pl.seated == null and (_chair_t > 9.0 or People.it.clear_of(People.it._desk_at(_chair).origin)):
		if People.it._cam.distance_to(People.it._desk_at(_chair).origin + Vector3(0, 1.6, 0)) < 3.0: pl.sit(c); Game.set_active_position(_chair)
		_chair = &""
	elif _chair_t > 14.0: _chair = &""

# ================================================================== seen for oneself
## He stands at the machine, or has it in the binoculars, and looks: now it is known what is really wrong. A report can be wrong, the machine is not
func _see(d: float) -> void:
	var cam := get_viewport().get_camera_3d(); if cam == null or crew == null: return
	var here := level(); var f := -cam.global_basis.z; var bino: bool = Game.player != null and Game.player.get("binoculars_on") == true
	for i: Dictionary in b.incidents.list.duplicate():
		if i._x.get("boss_saw", false): continue
		var on := false; var lv := BossCrew.floor_of(i.place)
		var q: Array = crew.at_incident(i) if lv == here and str(i.get("system", "")) != "" else []
		if not q.is_empty(): var v: Vector3 = Game.tower.to_global(q[2]) - cam.global_position; on = q[0] == here and v.length() < NEAR_LAMP and v.normalized().dot(f) > 0.84
		elif bino and lv == &"out" and i.place != "out": var v := b.place_pos(i.place) + Vector3(0, 3, 0) - cam.global_position; on = v.normalized().dot(f) > 0.9993 and v.length() < b.w.wx().vis_sm * 1609.0
		if not on: _look.erase(i.id); continue
		_look[i.id] = float(_look.get(i.id, 0.0)) + d
		if _look[i.id] > 1.4: saw(i)
func saw(i: Dictionary) -> void:
	i._x["boss_saw"] = true; var inc := b.incidents; _look.erase(i.id)
	if i.bogus:
		var l: Array = BossIncidents.NOTHING.get(i.kind, ["There is nothing here."]); var s: String = l[0]; subtitle("You", s); inc._tell(i, "boss", s); i.sure = true; i.leaves = []; for n: Dictionary in i._needs: n.done = true
		inc._close(i, "")
	else:
		var s: String = i._k.say[mini(i.stage, 3)]; var was: bool = i.get("sure", true); subtitle("You", s); inc._tell(i, "boss", s); i.sure = true; inc._refresh(i)
		if not was: b.say(b.tower(), "Understood. We believe your eyes more than the telephone.", "radio")
	b.touch("incidents")

# ================================================================== somebody wants him back
## The most important thing that waits for him: [key, words, large]
func important() -> Array:
	for id: String in b.talk.waiting: if b.time - b.talk.waiting[id].t > 15.0: return ["ask" + id + str(b.talk.waiting[id].matter), "%s wants an answer from you" % b.staff.The(id), false]
	for i: Dictionary in b.incidents.open(): if i.waits == "you" and i.level == "danger" and b.time - float(i.t0) > 20.0: return ["inc%d" % i.id, b.incidents.called(i), true]
	for x: Dictionary in b.decisions: if b.time - x.t > 15.0 and x.get("via", "") != "phone": return ["dec%d" % x.id, x.title, false]
	return []
func _call_back(d: float) -> void:
	if Firm.live(): return                                                                # the telephone finds him (career/firm_chief.gd)
	_callback -= d; if away_s < 40.0 or _callback > 0.0 or talking != "" or phone_at != Vector3.INF: return      # not into his ear while he talks to somebody
	var m := important(); if m.is_empty() or b.time - float(_told.get(m[0], -9e9)) < 260.0: return
	_told[m[0]] = b.time; _callback = 45.0; var who := b.tower()
	if m[2] and crew != null and crew.fetch(): return                                  # one of the reserve comes and finds him
	b.say(who, "%s%s." % [["Can you come back up? ", "We need you up here. ", "Are you near a telephone? "][int(b.time) % 3], m[1]], "radio")
## The one who came to find him says it to his face, and stays for the answer
func found(id: String) -> void:
	var m := important(); var p := _body(id); if p == null: return
	b.say(id, "There you are. %s. %s asks if you can come up." % [m[1], b.staff.name_of(b.tower())] if not m.is_empty() else "There you are. It has settled itself, never mind.", "desk")
