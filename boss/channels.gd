class_name BossChannels
extends RefCounted
## The voice system of the tower as the boss has it: every channel on which people of this airport talk, what has been said there, and which of them he listens to.
## Every line anybody says is sorted into its channel, also when nobody listens. What the people say to each other there comes from boss/chatter.gd, what the boss says from boss/on_air.gd,
## how it sounds from boss/ear.gd.
##   channels.lines("TWR")             [{t, who, name, text, me, ac, how, lvl}], newest last. how: "air" pilots and controllers, "set" hand radio, "wire", "room", "low" only one person hears it
##   channels.listen("ramp", true)     any number at once;   channels.volume / set_volume (0..10);   channels.take("ramp") puts one in front: the others get quieter and move to the sides
##   channels.lamp("ramp")             "" quiet, "talk" somebody speaks, "wants" somebody waits for an answer of yours, "serious" something was said that you should read
##   channels.say("ramp", "ramp", "Who's got A5?")     somebody says something there, after the one who speaks now;   channels.mine("ramp", "…") the boss does
##   signal said(id, entry)            a line begins

signal said(id: String, e: Dictionary)

## id: [name, kind, what one reads under the name]. kind: "air" a frequency with pilots, "set" hand radios and cars, "wire" telephone lines, "room" the loudspeakers between the desks, "tape" the recorded weather
const LIST := {
	"TWR": ["Tower", "air", ""], "GND": ["Ground", "air", ""], "DEL": ["Delivery", "air", ""], "APP": ["Approach", "air", ""], "guard": ["Guard", "air", "121.5, for emergencies"], "desks": ["Control room", "room", "The desks among themselves"],
	"field": ["Airfield", "set", "Ops, sweepers, birds, electrician"], "ramp": ["Ramp", "set", "Fuel, bags, cleaners, tugs"], "fire": ["Fire crews", "set", "The station and its engines"], "tech": ["Technicians", "set", "The machines of the building"],
	"security": ["Security", "set", "Guards, police, ambulance"], "center": ["Outside lines", "wire", "Bay Center, neighbours, the town"], "atis": ["Weather", "tape", "The recording pilots listen to"], "all": ["Everybody", "room", "All desks, all teams, the hall"]}
const AIR := ["TWR", "GND", "DEL", "APP"]
const ROLE := {"controller": "desks", "liaison": "desks", "technician": "tech", "airfield": "field", "electrician": "field", "snow": "field", "security": "security", "fire": "fire", "ramp": "ramp"}
## Everybody who is not on the list of people
const OTHERS := {"fire": "fire", "fire2": "fire", "town_fire": "fire", "tanker": "fire", "ambulance": "security", "police": "security", "hospital": "security", "fence": "security", "terminal": "ramp", "fuel": "ramp", "buses": "ramp", "ops": "field", "winter": "field", "met": "center", "center": "center", "alder": "center", "airline": "center", "press": "center", "firm": "center", "town": "center"}
const NAMES := {"guest": "Some pilot", "ops": "Ops 1", "winter": "Snow team", "electric": "Electrician", "fire": "Fire chief", "fire2": "Engine 2", "met": "Weather office", "center": "Bay Center", "alder": "Port Alder", "airline": "Airlines", "press": "Halden Bay News", "firm": "Electricity company", "town": "Town hall", "terminal": "Terminal desk", "police": "Police", "hospital": "City hospital", "ambulance": "Ambulance", "town_fire": "Town fire brigade", "tanker": "Water tanker", "fence": "Fence firm", "buses": "Bus company", "fuel": "Fuel farm", "tape": "Recording", "gate": "Gate agent"}
const CREWS := {"fuel": "Fuel", "bags": "Bags", "clean": "Cleaners", "engine": "Engine", "bus": "Bus"}
const KEEP := 60                         ## lines of a channel that stay
const PACE := 2.7                        ## words a second
## Words nobody says for nothing
const SERIOUS := ["mayday", "pan-pan", "pan pan", "on fire", "smoke", "burning", "is hurt", "injured", "collapsed", "not breathing", "unconscious", "can't stop", "stop, stop", "abort", "minimum fuel", "bird strike", "crash", "leaking", "running out of", "off the runway", "engine failure", "lost an engine", "emergency", "evacuat"]
const NO_ALARM := ["no emergency", "stop transmitting", "practice", "drill", "emergency lights", "smoke break"]

var b: BossBrain
var ch := {}                             ## id -> {on, vol, log, cur, q, alert, fresh}
var front := "TWR"                       ## the chosen one
var mic := ""                            ## the channel the microphone of the boss is open on, "" = shut
var aim := "all"                         ## where the next line of the boss belongs that comes through the brain
var way := {}                            ## channel -> how he speaks there: "whisper" "step" "all" "hall"
var who := {}                            ## channel -> whom he speaks to there
var page := {}                           ## channel -> the first name shown when there are many
var away := false                        ## he is not at his desk and has no radio in the hand: he hears nothing
var far := false                         ## he is away, but the radio in his hand plays the channel in front
var rng := RandomNumberGenerator.new()   ## its own: what people chat about changes nothing else of the evening
var chat: BossChatter
var air: BossOnAir
var ear: BossEar
var set_: BossHandRadio                  ## the radio he takes along
var _was := {}                           ## the switches of the radio as we found them
var _set := {}                           ## and as we have left them: when somebody turns one on a voice panel, it counts here too
var _letter := ""

func _init(brain: BossBrain) -> void:
	b = brain; rng.seed = hash("channels") + int(b.cfg.get("seed", 1)); for id: String in LIST: ch[id] = {"on": id == "TWR", "vol": 7.0, "log": [], "cur": {}, "q": [], "alert": -1.0, "fresh": 0, "last_t": -99.0}
	for p: String in AIR: _was[p] = Radio.monitored(StringName(p))
	chat = BossChatter.new(self); air = BossOnAir.new(self); b.line.connect(_line); b.written.connect(_written); Bus.radio_message.connect(_air); if b.w.f != null: b.w.f.line.connect(_field)
	ear = BossEar.new(); ear.c = self; ear.name = "BossEar"; Radio.add_child(ear); set_ = BossHandRadio.new(); set_.c = self; ear.add_child(set_); hear()
func release() -> void:
	if b == null: return
	if is_instance_valid(set_): set_.put_away(); set_.c = null
	if b.line.is_connected(_line): b.line.disconnect(_line); b.written.disconnect(_written)
	if Bus.radio_message.is_connected(_air): Bus.radio_message.disconnect(_air)
	if b.w.f != null and b.w.f.line.is_connected(_field): b.w.f.line.disconnect(_field)
	for p: String in AIR: Radio.set_monitor(StringName(p), _was[p])
	Radio.mix.clear(); if is_instance_valid(ear): ear.c = null; ear.queue_free()
	air.release(); air = null; chat.release(); chat = null; ear = null; b = null

# ------------------------------------------------------------------ questions
static func kind(id: String) -> String: return LIST[id][1]
static func name_of(id: String) -> String: return LIST[id][0]
static func under(id: String) -> String: return str(Airport.FREQ.get(StringName(id), LIST[id][2])) if id in AIR else LIST[id][2]
func lines(id: String) -> Array: return ch[id].log
func last(id: String) -> Dictionary: return ch[id].log[-1] if not ch[id].log.is_empty() else {}
func hears(id: String) -> bool:
	if away: return false
	return (id == front if far else ch[id].on) or id in AIR and Game.is_player(StringName(id))
func volume(id: String) -> float: return Radio.channels[StringName(id)].volume if id in AIR else ch[id].vol
## Who speaks there now, "" = nobody
func speaks(id: String) -> String:
	if mic == id: return "You"
	var c: Dictionary = ch[id].cur; return c.name if not c.is_empty() and b.time < c.until else ""
func lamp(id: String) -> String:
	if ch[id].alert >= 0.0: return "serious"
	if _wanted(id): return "wants"
	return "talk" if speaks(id) != "" else ""
## Channels on which something serious has been said that nobody has read
func alerts() -> Array: return ch.keys().filter(func(id: String) -> bool: return ch[id].alert >= 0.0)
func _wanted(id: String) -> bool:
	for who: String in b.talk.waiting: if of(who) == id: return true
	return id == "center" and not b.phones.waiting().is_empty()
## The channel of a person, a crew or a voice from outside
func of(who: String) -> String:
	if b.staff.p.has(who): return ROLE.get(b.staff.p[who].role, "desks")
	if OTHERS.has(who): return OTHERS[who]
	if BossRequests.caller(who) != "": return "center"
	var k := who.rstrip("0123456789"); if k != who and CREWS.has(k): return "fire" if k == "engine" else "ramp"
	return "desks"
func called(who: String) -> String:
	if who == "boss": return "You"
	if who == "electric" and not b.staff.p.has(who): return "Electrician"
	if b.staff.p.has(who): return b.staff.p[who].short
	if NAMES.has(who): return NAMES[who]
	if BossRequests.caller(who) != "": return BossRequests.caller(who)
	var k := who.rstrip("0123456789"); return "%s %s" % [CREWS[k], who.trim_prefix(k)] if k != who and CREWS.has(k) else who
static func weight(t: String) -> int:
	var l := t.to_lower(); for w: String in NO_ALARM: if l.contains(w): return 0
	for w: String in SERIOUS: if l.contains(w): return 2
	return 0
static func seconds(t: String) -> float: return 0.7 + t.split(" ", false).size() / PACE

# ------------------------------------------------------------------ switches
func listen(id: String, on: bool) -> void: ch[id].on = on; hear(); b.touch("channels")
func set_volume(id: String, v: float) -> void:
	v = clampf(v, 0.0, 10.0); ch[id].vol = v; if id in AIR: Radio.set_volume(StringName(id), v)
	b.touch("channels")
## This one in front. What was said there is read now.
func take(id: String) -> void:
	if not LIST.has(id): return
	if id != front: shut()
	front = id; ch[id].alert = -1.0; ch[id].fresh = 0; hear(); b.touch("channels")
func step(way: int) -> void: var l := LIST.keys(); take(l[posmod(l.find(front) + way, l.size())])
## How he speaks there, and to whom: what he has chosen, or what makes sense now
func way_of(id: String) -> String:
	var l := air.ways(id).map(func(q: Dictionary) -> String: return q.id); return way[id] if way.get(id, "") in l else l[0]
func key_of(id: String) -> String:
	var l := air.targets(id, way_of(id)); for q: Dictionary in l: if q.key == who.get(id, ""): return q.key
	return l[0].key if not l.is_empty() else ""
## The microphone: while it is open the others on this channel wait, and everything else gets quieter
func open(id := "") -> void: mic = id if id != "" else front; _mic_t = b.time; b.touch("channels")
func shut() -> void: mic = ""
var _mic_t := 0.0
var _story := {}                         ## incident|sentence -> when it was written down
## Tells the radio which frequencies are heard
func hear() -> void:
	for p: String in AIR:
		var pos := StringName(p); if _set.has(p) and Radio.monitored(pos) != _set[p] and not away and not far: ch[p].on = Radio.monitored(pos)
		_set[p] = hears(p) and not Game.is_player(pos) or Game.is_player(pos) and Radio.monitored(pos); Radio.set_monitor(pos, _set[p])

# ------------------------------------------------------------------ lines
## Somebody speaks on this channel as soon as the one before him has finished. o: ac (plane it is about), lvl, how, gap (s before it), then (Callable when it is said)
func say(id: String, who: String, text: String, o := {}) -> void: ch[id].q.append([who, text, o]); if ear != null: ear.coming(id, who, text, o.get("lvl", 0))
func quiet(id: String) -> bool: return ch[id].q.is_empty() and (ch[id].cur.is_empty() or b.time >= ch[id].cur.until)
## A line of the boss. how: "low" = only the one he speaks to hears it
func mine(id: String, text: String, how := "", ac := 0) -> void: _put(id, "boss", text, {"me": true, "ac": ac, "how": how if how != "" else {"air": "air", "wire": "wire", "room": "room"}.get(kind(id), "set"), "voice": how != "hall"})
func _put(id: String, who: String, text: String, o := {}) -> void:
	var c: Dictionary = ch[id]; text = text.strip_edges(); if text == "": return
	for k in range(c.log.size() - 1, maxi(-1, c.log.size() - 4), -1): if c.log[k].text == text and o.get("written", false): return
		elif c.log[k].text == text and c.log[k].who == who and b.time - c.log[k].t < (12.0 if o.get("me", false) or id in AIR or id == "guard" else 60.0): return      # the same sentence on two ways is one sentence
	var e := {"t": b.time, "who": who, "name": o.get("name", called(who)), "text": text, "me": o.get("me", false), "ac": o.get("ac", 0), "how": o.get("how", {"air": "air", "wire": "wire", "room": "room", "tape": "tape"}.get(kind(id), "set")), "lvl": maxi(int(o.get("lvl", 0)), weight(text) if not o.get("me", false) else 0), "until": b.time + float(o.get("dur", seconds(text)))}
	if o.get("voice", false) and ear != null: var s := ear.length(id, text); if s > 0.0: e.until = b.time + (s + 0.5) * maxf(1.0, Sim.time_scale)
	if not o.get("voice", false) and c.q.any(func(n: Array) -> bool: return n[0] == who and n[2].get("talk", false)): c.q = c.q.filter(func(n: Array) -> bool: return not n[2].get("talk", false))      # he had to say something else: the small talk ends there
	c.log.append(e); if c.log.size() > KEEP: c.log.pop_front()
	if o.get("written", false): b.touch("channels"); return                    # read, not heard: nobody has to wait for it, and it is no news
	c.cur = e; c.last_t = b.time
	if id != front: c.fresh += 1
	if e.lvl >= 2 and not (id == front or hears(id)): c.alert = b.time
	if o.get("voice", false) and ear != null: ear.play(id, e)
	said.emit(id, e); b.touch("channels")
func _written(who: String, text: String, how: String) -> void: if who != "boss": _put(of(who), who, text, {"how": "wire", "written": true} if how == "phone" else {"written": true})
func _line(who: String, text: String, how: String) -> void:
	if who == "boss": mine(aim, text); aim = "all"; return
	if air != null and air.near.has(who) and how != "phone": _put(air.near[who][0], who, text, {"how": "low"}); return
	var o := {"how": "wire"} if how == "phone" else {}
	for i: Dictionary in b.incidents.list:
		if not i._k.say.has(text): continue
		var k := "%d|%s" % [i.id, text]; if b.time - _story.get(k, -9e9) < 900.0: return      # each sentence of a story is written down once, whoever repeats it
		_story[k] = b.time; if i._k.src == "plane" and i.ref.callsign != "": o.name = i.ref.callsign      # the words of the crew, passed on by whoever told him
	_put(of(who), who, text, o)
func _field(who: String, text: String, urgent: bool) -> void:
	who = {"ops": "ops1", "winter": "snow", "fire": "chief"}.get(who, who); _put(of(who), who, text, {"lvl": 2 if urgent else 0})
func _air(m: Dictionary) -> void:
	var id := String(m.pos); if not ch.has(id) or m.text == "": return
	var pilot: bool = m.from == "PILOT"; var me: bool = m.get("boss", false) or m.player; var who: String = m.callsign if pilot else ("boss" if me else str(b.staff.seat.get(id, "")))
	var e := {"ac": maxi(0, int(m.ac_id)), "me": me, "how": "air", "dur": m.dur, "name": (m.callsign if m.callsign != "" else "Two at once") if pilot else ("You" if me else (called(who) if b.staff.p.has(who) else name_of(id)))}; _put(id, who, m.text, e)
	if pilot and weight(m.text) == 2 and (str(m.text).to_lower().contains("mayday") or str(m.text).to_lower().contains("pan-pan")): _put("guard", who, m.text, e.merged({"name": "%s on %s" % [m.callsign, name_of(id)]}, true))      # the emergency receiver hears distress on every frequency

# ------------------------------------------------------------------ time
func tick(dt: float) -> void:
	for id: String in ch:
		var c: Dictionary = ch[id]; if c.q.is_empty() or mic == id: continue
		var n: Array = c.q[0]; if not c.cur.is_empty() and b.time < c.cur.until + float(n[2].get("gap", 0.6)): continue
		if ear != null and ear.late(id, n[1]) and b.time - float(n[2].get_or_add("due", b.time)) < 3.0: continue
		c.q.pop_front(); n[2].voice = true; _put(id, n[0], n[1], n[2]); if n[2].has("then"): (n[2].then as Callable).call()
	for id: String in ch: if ch[id].alert >= 0.0 and b.time - ch[id].alert > 420.0: ch[id].alert = -1.0
	if mic != "" and b.time - _mic_t > 20.0: shut()
	if mic in AIR: var r: Radio.Channel = Radio.channels[StringName(mic)]; r.gap = maxf(r.gap, 1.2)      # nobody gets through while he keeps the button down
	air.tick(dt); chat.tick(dt); _tape(); hear()
func _tape() -> void:
	var a: Dictionary = Sim.atis; var l := str(a.get("letter", "")); if l == "" or l == _letter: return
	_letter = l; _put("atis", "tape", str(a.get("text", "Information %s" % l)), {"dur": 0.5})

# ------------------------------------------------------------------ what stays when he goes home
func keep() -> Dictionary:
	var d := {"front": front, "of": {}, "tips": chat.keep()}
	for id: String in ch: d.of[id] = {"on": ch[id].on, "vol": volume(id), "log": ch[id].log.slice(-12).map(func(e: Dictionary) -> Array: return [e.t, e.who, e.name, e.text, e.me, e.how, e.lvl])}
	return d
func lay(d: Variant) -> void:
	if not d is Dictionary: return
	var o: Dictionary = Keep.fit({}, d.get("of"))
	for id: String in ch:
		if not o.get(id) is Dictionary: continue
		ch[id].on = Keep.fit(ch[id].on, o[id].get("on")); set_volume(id, Keep.fit(7.0, o[id].get("vol"))); ch[id].log.clear()
		for e: Variant in Keep.fit([], o[id].get("log")): if e is Array and e.size() == 7: ch[id].log.append({"t": float(e[0]), "who": str(e[1]), "name": str(e[2]), "text": str(e[3]), "me": bool(e[4]), "how": str(e[5]), "lvl": int(e[6]), "ac": 0, "until": 0.0})
	front = Keep.fit("TWR", d.get("front")); if not LIST.has(front): front = "TWR"
	chat.lay(d.get("tips")); hear()
