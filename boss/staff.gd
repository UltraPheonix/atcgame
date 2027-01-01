class_name BossStaff
extends RefCounted
## The people of the airport: where they are, what they do, how tired they are, and who sits at which desk. Everybody does one thing at a time.
## Tasks belong to incidents (boss/incidents.gd); a person has one in his hands and the others in his queue.

const WHO := {      ## id -> name, what the others call him, role, home, skill, voice, tiredness at the start
	"walter": ["Walter Holm", "Walter", "controller", "desk:TWR", 0.9, 2, 34.0], "ingrid": ["Ingrid Dahl", "Ingrid", "controller", "desk:APP", 0.86, 6, 22.0], "samuel": ["Samuel Osei", "Samuel", "controller", "desk:GND", 0.74, 11, 18.0], "noor": ["Noor Rahman", "Noor", "controller", "desk:DEL", 0.7, 9, 12.0],
	"elif": ["Elif Aydin", "Elif", "controller", "break", 0.72, 4, 8.0], "jonas": ["Jonas Berg", "Jonas", "controller", "break", 0.58, 0, 5.0],
	"bea": ["Bea Lindqvist", "Bea", "technician", "workshop", 0.86, 13, 15.0], "olav": ["Olav Strand", "Olav", "technician", "workshop", 0.68, 3, 28.0],
	"ops1": ["Marta Reyes", "Ops 1", "airfield", "station", 0.8, 12, 15.0], "electric": ["Pavel Novak", "Electrician", "electrician", "station", 0.76, 7, 20.0], "guard": ["Karim Aziz", "Guard", "security", "gate:west", 0.7, 19, 18.0],
	"chief": ["Rosa Lund", "Fire chief", "fire", "station", 0.9, 16, 10.0], "ramp": ["Tomas Vega", "Ramp chief", "ramp", "terminal", 0.74, 22, 24.0], "tug": ["Una Kelly", "Tow team", "ramp", "terminal", 0.72, 15, 16.0], "snow": ["Gustav Moen", "Snow team", "snow", "station", 0.75, 10, 14.0],
	"liaison": ["Grace Tan", "Grace", "liaison", "ops", 0.82, 1, 12.0],
}
## Which people can do a need of this role, and how well (1 = it is their job)
const CAN := {
	"tech": {"bea": 1.0, "olav": 1.0, "electric": 0.55}, "electric": {"electric": 1.0, "olav": 0.6, "bea": 0.6}, "airfield": {"ops1": 1.0, "guard": 0.55}, "guard": {"guard": 1.0, "ops1": 0.6}, "fire": {"chief": 1.0},
	"ramp": {"ramp": 1.0, "tug": 0.7}, "tug": {"tug": 1.0, "ramp": 0.55}, "snow": {"snow": 1.0, "ops1": 0.5}, "liaison": {"liaison": 1.0, "elif": 0.6, "jonas": 0.5},
}
const RATED := {"walter": {"TWR": 0.92, "GND": 0.8, "APP": 0.55}, "ingrid": {"APP": 0.9, "TWR": 0.6}, "samuel": {"GND": 0.8, "DEL": 0.8, "TWR": 0.5}, "noor": {"DEL": 0.85, "GND": 0.55}, "elif": {"TWR": 0.72, "GND": 0.75, "DEL": 0.7, "APP": 0.6}, "jonas": {"DEL": 0.7, "GND": 0.6}}
const ROLE_WORD := {"tech": "a technician", "electric": "the electrician", "airfield": "the airfield car", "guard": "the guard", "fire": "the fire crew", "ramp": "the ramp crew", "tug": "the tow team", "snow": "the snow team", "liaison": "Grace", "desk": "a controller", "helper": "a controller"}
const CREW_ROLE := {"tech": "technician", "electric": "electrician"}
const SIT_S := 40.0                      ## s beside the other one before a desk changes hands

var b: BossBrain
var p := {}                              ## id -> person
var seat := {}                           ## desk -> person id, "boss" or ""
var helper := {}                         ## desk -> person id
var joined := {}                         ## desk -> the other desk its person also has
var slips: Array = []
var _load := {}

func _init(brain: BossBrain) -> void:
	b = brain
	for id in WHO:
		var w: Array = WHO[id]
		p[id] = {"id": id, "name": w[0], "short": w[1], "role": w[2], "home": w[3], "place": w[3], "from": w[3], "state": "free", "doing": "", "left_s": 0.0, "way_s": 0.0, "tired": w[6] + b.rng.randf_range(-4.0, 8.0), "mood": 72.0, "bond": 50.0, "skill": w[4], "voice": w[5], "task": {}, "queue": [], "since": 0.0, "skills": RATED.get(id, {}), "ill": false, "then": Callable(), "note": "", "talked": -900.0, "desk": "", "break_s": 0.0, "car": 0, "extra": false}
	for d in ["DEL", "GND", "TWR", "APP"]: helper[d] = ""; joined[d] = ""
	for id in ["walter", "ingrid", "samuel", "noor"]: _sit(id, String(p[id].home).trim_prefix("desk:"))

# ------------------------------------------------------------------ questions
func name_of(id: String) -> String: return p[id].short if p.has(id) else {"boss": "You", "center": "Bay Center", "firm": "The firm", "tanker": "The tanker", "ambulance": "The ambulance", "police": "The police"}.get(id, id.capitalize())
## Inside a sentence: "the tow team", "Olav"
func the(id: String) -> String: return "the " + String(p[id].short).to_lower() if p.has(id) and id in ["electric", "guard", "chief", "ramp", "tug", "snow"] else name_of(id)
func The(id: String) -> String: return BossBrain.up(the(id))
func busy(id: String) -> bool: return not p[id].task.is_empty() or p[id].state in ["away", "aside"] or p[id].desk != "" or p[id].then.is_valid()
func list() -> Array: return p.keys().map(func(id): return person(id))
func person(id: String) -> Dictionary:
	if not p.has(id): return {}
	var x: Dictionary = p[id]; var i: int = x.task.get("incident", 0); var l := load_of(x.desk) if x.desk != "" else (0.7 if not x.task.is_empty() else 0.05)
	return {"id": id, "name": x.name, "short": x.short, "role": x.role, "place": x.place, "place_name": b.place_name(x.place), "pos": pos_of(id), "state": x.state, "desk": x.desk, "doing": x.doing if x.doing != "" else ("on a break" if x.state == "break" else ("" if x.desk == "" else "at the desk")), "left_s": left(id),
		"incident": i, "queue": x.queue.map(func(t): return t.incident), "load": l, "load_word": "quiet" if l < 0.3 else ("steady" if l < 0.6 else ("busy" if l < 0.85 else "too much")), "tired": x.tired, "tired_word": "rested" if x.tired < 30.0 else ("fine" if x.tired < 55.0 else ("tired" if x.tired < 75.0 else "needs a break")),
		"mood": x.mood, "bond": x.bond, "since_min": (b.time - x.since) / 60.0, "skill": x.skill, "skills": x.skills, "rated": x.skills.keys(), "voice": x.voice, "tone": clampf((x.tired - 40.0) / 80.0 + (0.5 if x.task.get("danger", false) else 0.0), 0.0, 1.0), "rights": b.trust.count(id), "note": x.note}
## Where he really is, for maps and cameras
func pos_of(id: String) -> Vector3:
	var x: Dictionary = p[id]; var v := b.w.car(x.car); if not v.is_empty(): return v.pos
	var to := b.place_pos(x.place); if x.state != "way" or x.way_s <= 0.0: return to
	return b.place_pos(x.from).lerp(to, clampf(1.0 - x.left_s / x.way_s, 0.0, 1.0))
func left(id: String) -> float:
	var x: Dictionary = p[id]
	if not x.task.is_empty(): return b.incidents.task_left(x.task)
	return x.left_s if x.state == "way" else (x.break_s if x.state == "break" else 0.0)

func load_of(d: String) -> float: return _load.get(d, 0.3)
func desks() -> Array:
	var o := []
	for d in ["DEL", "GND", "TWR", "APP"]:
		var who: String = seat.get(d, ""); var l := load_of(d); var x: Dictionary = p.get(who, {}); var sk: float = x.get("skills", {}).get(d, 0.4); var q := b.w.desk_queue(d)
		o.append({"pos": d, "name": String(Airport.POSITION_NAMES[StringName(d)]), "who": who, "helper": helper[d], "joined": joined[d], "load": l, "planes": q.planes, "waiting": q.waiting, "longest_wait_s": q.wait, "reaction_s": lerpf(9.0, 2.0, sk) * (1.0 + x.get("tired", 0.0) / 120.0) * (1.0 + maxf(0.0, l - 0.7) * 2.0), "error": error(d),
			"slips": slips.filter(func(s): return s.pos == d).size(), "boss": who == "boss", "state": "watch" if who == "center" else "bad" if who == "" or l > 0.92 or x.get("ill", false) else ("watch" if l > 0.75 or x.get("tired", 0.0) > 70.0 else "good")})
	return o
## How likely a mistake at this desk is, for one busy minute
func error(d: String) -> float:
	var who: String = seat.get(d, ""); if who in ["boss", "center"]: return 0.0
	if who == "": return 0.5
	var x: Dictionary = p[who]; var e := 0.012 * (1.4 - float(x.skills.get(d, 0.35))) * (1.0 + pow(x.tired / 60.0, 3.0)) * (0.4 + 2.2 * pow(load_of(d), 3.0)) * (6.0 if x.ill else 1.0) / pow(heart(who), 2.0)
	return e * b.talk.strain(d) * (0.45 if float(x.get("careful", 0.0)) > b.time else 1.0) * (0.5 if helper[d] != "" else 1.0) * (1.8 if joined[d] != "" else 1.0)
func reserves(d: String) -> Array: return BossClerk.once("reserves" + d, _reserves.bind(d))
func _reserves(d: String) -> Array:
	var o := []
	for id in p:
		var x: Dictionary = p[id]; if x.role != "controller" or x.desk == d or x.state in ["away", "aside"]: continue
		var sk: float = x.skills.get(d, 0.0); if sk <= 0.0: continue
		var c := person(id); c.fit = clampf(sk - x.tired / 250.0 - (0.35 if x.desk != "" else 0.0) - (0.3 if x.ill else 0.0), 0.0, 1.0)
		c.why = "sits at %s" % x.desk if x.desk != "" else ("rested" if x.tired < 30.0 else ("on a break" if x.state == "break" else "free")); o.append(c)
	o.sort_custom(func(l, r): return l.fit > r.fit); return o
func who_can(incident_id: int) -> Array: return b.incidents.who_can(incident_id)

## How somebody works who is led like this: 1 on an ordinary evening, down to 0.7 for people who are fed up, up to 1.2 for people who are trusted and in good spirits
func heart(id: String) -> float: var x: Dictionary = p[id]; return lerpf(0.52, 1.30, clampf((x.mood * 0.55 + x.bond * 0.45) / 100.0, 0.0, 1.0))
func speed(id: String) -> float: var x: Dictionary = p[id]; return heart(id) * lerpf(0.75, 1.2, x.skill) * (1.0 - 0.35 * clampf(x.tired / 100.0, 0.0, 1.0)) * (0.7 if b.fx_on("slow_tech") and x.role == "technician" else 1.0)
## s from where he is now to a place
func eta(id: String, place: String) -> float: return b.w.travel(p[id].place if p[id].state != "way" else p[id].from, place, p[id].role) if p.has(id) else 0.0

# ------------------------------------------------------------------ moving
func go(id: String, place: String, then := Callable(), doing := "") -> float:
	var x: Dictionary = p[id]; var from: String = x.place; var s := eta(id, place)
	for d: String in helper: if helper[d] == id and place != "beside:" + d: helper[d] = ""      # whoever walks away helps nobody
	if place == from and x.state != "way": s = 2.0
	x.from = from; x.place = place; x.state = "way"; x.way_s = s; x.left_s = s; x.then = then; x.doing = doing
	b.w.send_car(x, place, s); b.moved.emit(id, from, place, s); b.touch("staff"); return s
func _arrive(id: String) -> void:
	var x: Dictionary = p[id]; x.state = "free"; x.from = x.place; var c: Callable = x.then; x.then = Callable()
	if c.is_valid(): c.call(); return
	var d := String(x.home).trim_prefix("desk:"); if x.place == x.home and seat.get(d, "-") in ["", "center"] and x.desk == "": _sit(id, d); b.w.desk_empty(d, false); b.incidents.desk_changed(d, id); b.touch("staff")      # back from the break, and the chair is empty
func _sit(id: String, d: String) -> void:
	var old: String = seat.get(d, ""); if old != "" and old != id and p.has(old): p[old].desk = ""
	seat[d] = id; if id != "boss" and p.has(id): var x: Dictionary = p[id]; x.desk = d; x.place = "desk:" + d; x.state = "work"; x.doing = ""; x.since = b.time

# ------------------------------------------------------------------ orders for the desks
func assign(id: String, d: String, sure := false, rest_old := false) -> Dictionary:
	if not p.has(id) or not seat.has(d): return b.no("Who, and where?")
	var x: Dictionary = p[id]
	if x.role != "controller" or not x.skills.has(d): return b.no("I've never worked that desk.")
	if seat[d] == id: return b.no("I'm sitting there already.")
	if x.state in ["away", "aside"]: return b.no("%s has gone home." % x.short)
	if x.desk != "" and joined[x.desk] == "" and not sure: return b.ask_sure("Then nobody's at %s. Are you sure?" % Airport.POSITION_NAMES[StringName(x.desk)])
	var old: String = seat[d]; var was: String = x.desk
	if was != "": seat[was] = ""; x.desk = ""; b.w.desk_empty(was, true)
	var s := go(id, "beside:" + d, func(): _beside(id, d, old, rest_old), "taking over %s" % d)
	b.touch("staff"); return b.yes(b.lines.by(id, "sit", {"name": String(Airport.POSITION_NAMES[StringName(d)]), "t": b.span(s + (SIT_S if old != "" else 8.0))}), id)
func _beside(id: String, d: String, old: String, rest_old: bool) -> void:
	var x: Dictionary = p[id]; x.state = "way"; x.left_s = SIT_S if old != "" and p.has(old) else 8.0; x.way_s = 0.0; x.doing = "listening at %s" % d
	x.then = func():
		var now: String = seat.get(d, ""); if now != id and p.has(now): old = now            # somebody has sat down there meanwhile
		var o: String = joined[d]; if o != "": joined[d] = ""; joined[o] = ""
		if o != "" and seat[o] == old: seat[o] = id; joined[d] = o; joined[o] = d              # he had two desks, and I take both
		_sit(id, d); b.w.desk_empty(d, false); helper[d] = "" if helper[d] == id else helper[d]
		var t := b.w.desk_words(d); b.handed_over.emit(d, old if old != "" else id, t, false); b.say(old if p.has(old) else id, t, "desk")
		if p.has(old): p[old].desk = ""; _leave(old, 12.0 if rest_old or p[old].ill else 0.0)
		b.incidents.desk_changed(d, id); b.touch("staff")
func _leave(id: String, minutes: float) -> void:
	if minutes > 0.0: rest(id, minutes)
	else: go(id, "break")
func relieve(d: String, by: String, sure := false) -> Dictionary: return assign(by, d, sure, true)
func rest(id: String, minutes := 8.0, sure := false) -> Dictionary:
	var x: Dictionary = p.get(id, {}); if x.is_empty(): return b.no("Who?")
	if x.desk != "" and not sure:
		var r := reserves(x.desk).filter(func(c): return c.desk == "")
		if r.is_empty(): return b.ask_sure("There's nobody else for %s. Are you sure?" % Airport.POSITION_NAMES[StringName(x.desk)])
		return relieve(x.desk, r[0].id)
	if not x.task.is_empty() and not sure: return b.ask_sure("Then nobody finishes this. Are you sure?")
	if not x.task.is_empty(): b.incidents.drop_task(x.task)
	if x.desk != "": var d: String = x.desk; seat[d] = ""; x.desk = ""; b.w.desk_empty(d, true)
	go(id, "break", func(): x.state = "break"; x.break_s = minutes * 60.0); x.mood = minf(100.0, x.mood + 4.0); return b.yes(b.voice.of(id, "rest", "Thank you."), id)
func recall(id: String, _sure := false) -> Dictionary:
	if not p.has(id) or p[id].state != "break": return b.no("%s isn't on a break." % name_of(id))
	p[id].state = "free"; p[id].break_s = 0.0; p[id].mood -= 3.0; return b.yes(b.lines.by(id, "back"), id)
func help(d: String, id: String, sure := false) -> Dictionary:
	if not p.has(id) or not p[id].skills.has(d): return b.no("%s can't help there." % name_of(id))
	if p[id].desk != "" and not sure: return b.ask_sure("Then nobody's at %s. Are you sure?" % Airport.POSITION_NAMES[StringName(p[id].desk)])
	if p[id].desk != "": var o: String = p[id].desk; seat[o] = ""; p[id].desk = ""; b.w.desk_empty(o, true)
	var s := go(id, "beside:" + d, func(): helper[d] = id; p[id].since = b.time; p[id].state = "work"; p[id].doing = "helps %s" % name_of(seat[d]); b.incidents.desk_changed(d, id); b.touch("staff"), "goes to help %s" % name_of(seat[d]))
	return b.yes(b.lines.by(id, "beside", {"name": name_of(seat[d]), "t": b.span(s)}), id)
func unhelp(d: String, _sure := false) -> Dictionary:
	var id: String = helper[d]; if id == "": return b.no("Nobody's helping there.")
	helper[d] = ""; p[id].state = "free"; p[id].doing = ""; go(id, "break"); return b.yes(b.lines.by(id, "unhelp"), id)
func join(d: String, with: String, _sure := false) -> Dictionary:
	var id: String = seat.get(with, ""); if not p.has(id) or joined[with] != "": return b.no("That won't work right now.")
	var old: String = seat[d]; seat[d] = id; joined[with] = d; joined[d] = with; p[id].since = b.time; b.w.desk_empty(d, false)
	if p.has(old) and old != id: p[old].desk = ""; _leave(old, 30.0 if p[old].ill else 0.0)
	b.incidents.desk_changed(d, id); b.touch("staff"); return b.yes(b.lines.by(id, "both"), id)
func split(d: String, _sure := false) -> Dictionary:
	var o: String = joined.get(d, ""); if o == "": return b.no("Nobody's sharing that desk.")
	var r := reserves(d).filter(func(c): return c.desk == ""); if r.is_empty(): return b.no("There's nobody free to take it.")
	var keep: String = o if p[seat[d]].desk == o else d; var give := d if keep == o else o; joined[d] = ""; joined[o] = ""; seat[give] = ""
	return assign(r[0].id, give)
func teach(id: String, d: String, _sure := false) -> Dictionary:
	if not p.has(id) or p[id].desk != "": return b.no("Not now.")
	go(id, "beside:" + d, func(): p[id].state = "work"; p[id].doing = "learning %s" % d); return b.yes(b.lines.by(id, "learn"), id)
func talk(id: String, _sure := false) -> Dictionary:
	var x: Dictionary = p.get(id, {}); if x.is_empty(): return b.no("Who?")
	if b.time - x.talked < 600.0: return b.yes(b.lines.by(id, "thanked"), id)
	x.talked = b.time; x.mood = minf(100.0, x.mood + 10.0); x.bond = minf(100.0, x.bond + 5.0); x.tired = maxf(0.0, x.tired - 3.0); return b.yes(b.voice.of(id, "kind", "Thank you for asking."), id)
func extra(role: String, _sure := false) -> Dictionary:
	var like: String = {"technician": "olav", "controller": "jonas", "airfield": "ops1", "security": "guard", "ramp": "ramp", "electrician": "electric"}.get(role, ""); var id := "extra_" + role
	if like == "" or p.has(id): return b.no("Nobody else is picking up.")
	var x: Dictionary = p[like].duplicate(true); x.merge({"id": id, "name": {"technician": "Lena Hoff", "controller": "Emil Sand", "airfield": "Ivan Ruiz", "security": "Dina Marsh", "ramp": "Oskar Pohl", "electrician": "Joana Reis"}[role], "voice": {"technician": 5, "controller": 21, "airfield": 8, "security": 18, "ramp": 17, "electrician": 20}[role], "tired": 30.0, "skill": 0.62, "task": {}, "queue": [], "desk": "", "place": "out", "from": "out", "state": "away", "ill": false, "extra": true, "car": 0, "then": Callable()}, true); x.short = x.name.get_slice(" ", 0)
	p[id] = x; b.day.spend(4.0, "%s came in from home" % x.short); go(id, x.home, Callable(), "driving in"); x.left_s = b.rng.randf_range(900.0, 1200.0); x.way_s = x.left_s
	return b.yes(b.lines.by(id, "from_home"), id)
## People who can do a need of this role, "extra" ones included
func able(role: String) -> Dictionary:
	var d: Dictionary = CAN.get(role, {}).duplicate()
	for id in p: if p[id].extra: for k in d.keys(): if WHO.has(k) and WHO[k][2] == p[id].role and d[k] == 1.0: d[id] = 0.95
	return d

# ------------------------------------------------------------------ orders for the others
func send(id: String, incident_id: int, sure := false) -> Dictionary: return b.incidents.order(incident_id, "send:" + id, sure)
func call_off(id: String, _sure := false) -> Dictionary:
	var x: Dictionary = p.get(id, {}); if x.is_empty() or x.task.is_empty(): return b.no("%s isn't on anything." % name_of(id))
	b.incidents.drop_task(x.task); return b.yes(b.lines.by(id, "off"), id)

# ------------------------------------------------------------------ time
func tick(dt: float) -> void:
	for id in p:
		var x: Dictionary = p[id]
		if x.state == "way":
			x.left_s -= dt; if x.left_s <= 0.0: _arrive(id)
		elif x.state == "break":
			x.tired = maxf(0.0, x.tired - dt * 5.0 / 60.0); x.break_s -= dt
			if x.break_s <= 0.0: x.state = "free"
		elif x.state == "free" and x.task.is_empty():
			x.tired = maxf(0.0, x.tired - dt * 1.2 / 60.0); x.doing = ""
			if x.ill and x.desk == "" and x.tired < 30.0: x.ill = false; b.touch("staff")            # rested, and well again
			if not x.queue.is_empty(): b.incidents.start_task(x.queue.pop_front())
			elif x.place != x.home and x.desk == "" and b.time - x.since > 25.0: go(id, x.home, Callable(), "on the way back")
		elif x.state == "work":
			var l := load_of(x.desk) if x.desk != "" else 0.6
			x.tired = minf(100.0, x.tired + dt * (0.25 + 0.75 * l) / 60.0 * (1.35 if x.ill else 1.0)); x.mood = clampf(x.mood - dt * (0.12 if l > 0.85 else 0.0) / 60.0, 0.0, 100.0)
	for d in seat:
		var q := b.w.desk_load(d); if helper[d] != "": q *= 0.62
		if joined[d] != "": q = minf(1.2, q + b.w.desk_load(joined[d]) * 0.8)
		_load[d] = lerpf(_load.get(d, 0.35), q, 1.0 - exp(-dt / 45.0))

## A minute at the desks: mistakes, and somebody who should get up
func minute() -> void:
	for d: String in helper: if helper[d] != "" and b.time - p[helper[d]].since > 300.0 and load_of(d) < 0.35: unhelp(d)            # quiet again: nobody has to sit there twice
	for d: String in joined:                                                                                                       # and two desks are two people again
		if joined[d] != "" and p.has(seat[d]) and b.time - p[seat[d]].since > 900.0 and reserves(d).any(func(c: Dictionary) -> bool: return c.desk == "" and c.state == "free" and not p[c.id].ill): split(d); break
	for d in seat:
		var who: String = seat[d]; if who in ["boss", "center", ""]: continue
		if b.rng.randf() < error(d) * 4.0:
			var x: Dictionary = p[who]; var cs := b.w.any_callsign(d); slips.append({"t": b.time, "pos": d, "who": who, "text": "A wrong word at %s" % d, "callsign": cs}); b.day.hit("safety", 0.8, "%s said something wrong at %s" % [x.short, Airport.POSITION_NAMES[StringName(d)]])
			b.happened("slip", "%s corrected himself." % x.short if who in ["walter", "samuel", "jonas", "extra_controller"] else "%s corrected herself." % x.short, "desk:" + d, "warn")
