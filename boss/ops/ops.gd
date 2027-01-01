class_name BossOps
extends RefCounted
## The large emergencies of boss mode. An incident whose kind has a story (boss/kinds.gd "op") is not a bar that fills up: it is played by one of the files beside this one, over ten to twenty-five minutes.
##
##   ops.of(i)                 the BossOp that plays this incident, null = an ordinary one
##   ops.answer(i, "gate", "guard")    the boss answers a question that somebody has asked about it
##   ops.units                 what the airport and the city can send: three engines, two ambulances, the police, two buses. Shared by all emergencies, so who is here is missing there
##   ops.learned               what people have learned in a debrief. It holds for the next time
##
## i.asks holds the open questions of an incident, also of an ordinary one: [{id, who, text, opts [[id, words]], t, wait, other}]. `other` is what they do when nobody answers.
## Everything an emergency knows is plain data (op.d), so an evening can be saved in the middle of it.

const STORIES := {"plane_fire": "res://boss/ops/plane_fire.gd", "gear": "res://boss/ops/gear.gd", "off_runway": "res://boss/ops/off_runway.gd", "medical": "res://boss/ops/medical.gd", "tower_fire": "res://boss/ops/tower_fire.gd", "spill": "res://boss/ops/spill.gd", "bag": "res://boss/ops/bag.gd", "inside": "res://boss/ops/inside.gd", "dark": "res://boss/ops/dark.gd", "storm": "res://boss/ops/storm.gd"}
## who speaks and is nobody of ours
const NAMES := {"fire": "The fire chief", "fire2": "Second engine", "center": "Bay Center", "airline": "The airline", "press": "Halden Bay News", "hospital": "City hospital", "police": "The police", "ambulance": "The ambulance", "town": "The city's fire crew", "captain": "The captain", "doctor": "The doctor", "alder": "Port Alder", "squad": "The bomb squad", "met": "The weather office", "crew": "The crew", "driver": "The driver", "experts": "The investigators", "waterworks": "The waterworks", "caller": "A caller", "woman": "A woman in the hall", "townpower": "The electricity company", "stranger": "The man outside"}
## id -> [name, where it stands, "ours" or s from the city]
const UNIT := {"eng1": ["Engine 1", "station", 0.0], "eng2": ["Engine 2", "station", 0.0], "eng3": ["Engine 3", "station", 0.0], "amb1": ["Airport ambulance", "station", 0.0], "amb2": ["City ambulance", "out", 430.0], "bus1": ["Bus 1", "terminal", 0.0], "bus2": ["Bus 2", "terminal", 0.0], "police": ["The police", "out", 400.0], "town": ["The city's fire crew", "out", 540.0], "squad": ["The bomb squad", "out", 800.0]}
const MEET := "gate:west"                ## where the city's cars come in, and wait for somebody who leads them
const ALDER := 4                         ## planes Port Alder takes before it is full

var b: BossBrain
var live := {}                           ## incident id -> BossOp
var units := {}                          ## id -> {state "home" "way" "gate" "there" "back", place, from, t0, t, op, what}
var learned := {}
var alder := ALDER                       ## how many Port Alder still takes
var last := -9e9                          ## when the last one began
var told := 0                            ## how many emergencies there have been
var scene: BossOpScene = null           ## what one sees of it outside; only in the running game
var _ways := {}
var _alder_t := 0.0
var _sec := 0.0

func _init(brain: BossBrain) -> void:
	b = brain; for u: String in UNIT: units[u] = {"state": "home", "place": UNIT[u][1], "from": UNIT[u][1], "t0": 0.0, "t": 0.0, "op": 0, "what": ""}
func release() -> void:
	for o: BossOp in live.values(): o.b = null; o.i = {}
	live.clear()

## The stories are read before anybody needs them: one read in the moment it begins holds up the very picture in which the alarm comes, for 20 to 70 ms. In a thread, one after the other, and not
## while the desk is being opened: then the picture is busy with other scripts, and both would wait for each other
static var _held := {}
static var _reading := ""
## Once per picture (boss/boss_mode.gd), until all of them are there
static func read_ahead() -> void:
	if _held.size() >= STORIES.size(): return
	if _reading != "":
		if ResourceLoader.load_threaded_get_status(STORIES[_reading]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		_story(_reading); _reading = ""; return
	for k: String in STORIES: if not _held.has(k): _reading = k; ResourceLoader.load_threaded_request(STORIES[k]); return
static func _story(k: String) -> GDScript:
	if not _held.has(k):
		var s: GDScript = ResourceLoader.load_threaded_get(STORIES[k]) if k == _reading else null
		_held[k] = s if s != null else load(STORIES[k])
	return _held[k]

func of(i: Dictionary) -> BossOp: return live.get(i.get("id", 0))
func any() -> bool: return not live.is_empty()
static func name_of(id: String) -> String: return NAMES.get(id, UNIT[id][0] if UNIT.has(id) else id.capitalize())
static func has(kind: String) -> bool: return BossKinds.K.has(kind) and BossKinds.K[kind].has("op")

## An incident has begun: does it have a story? kept: what a file says about it
func attach(i: Dictionary, kept := {}) -> BossOp:
	i.asks = []; if not i._k.has("op"): return null
	var o: BossOp = _story(i._k.op).new(); o.b = b; o.i = i; live[i.id] = o; i.op = true; i.sure = true
	last = b.time
	if kept.is_empty(): told += 1; b.director.went(i.kind); o.start()
	else: o.lay(kept)
	return o
## May something else turn into a serious one now? Not two at a time, and not right after one
func may(kind: String) -> bool: return live.is_empty() and b.time - last > 2100.0 and b.incidents.real.can(kind) and b.level != "easy"
## The red or the yellow button on the desk, while a story runs: "" nobody here needs engines
func alarm(level: int) -> String:
	for o: BossOp in live.values(): for id: String in (["full", "engines", "more", "standby", "engine", "one"] if level == 2 else ["standby", "engine", "one"]): if o.said.has(id) and str(o.said[id][0]) == "chief" and o.can(id) == "": var a: Dictionary = o.order(id, true); return str(a.get("text", "")) if str(a.get("text", "")) != "" else "We're rolling."
	return ""
func drop(i: Dictionary) -> void:
	var o: BossOp = of(i); if o == null: BossOpSmall.gone(b, i); return
	o.leave(); live.erase(i.id); o.b = null

func tick(dt: float) -> void:
	for o: BossOp in live.values(): o.tick(dt)
	_sec += dt; if _sec < 1.0: return
	_sec = 0.0; _asks(); if scene == null and b.with_cars and b.with_radio and any(): scene = BossOpScene.open(b)
	for u: String in units: _move(u)
	if alder < ALDER and b.time > _alder_t: alder += 1; _alder_t = b.time + 540.0

# ------------------------------------------------------------------ cars
func at_home(u: String) -> bool: return (units[u].state == "home" or units[u].state == "back" and units[u].t - b.time < 90.0) and (not u.begins_with("eng") or _truck(u) in ["station", "", "refill"] and _full(u))
func _truck(u: String) -> String: var f := b.w.f; return "" if f == null else str(f.trucks[int(u.right(1)) - 1].state)
func _full(u: String) -> bool: var f := b.w.f; return f == null or f.trucks[int(u.right(1)) - 1].water > 8000.0 and f.trucks[int(u.right(1)) - 1].state != "fault"
func engines() -> int: return ["eng1", "eng2", "eng3"].filter(at_home).size()
## s it takes from where it is to a place
func eta(u: String, place: String) -> float:
	if float(UNIT[u][2]) > 0.0 and units[u].state == "home": return float(UNIT[u][2])
	return (b.w.travel(units[u].place, place, "fire" if u.begins_with("eng") or u.begins_with("amb") else "") + (14.0 if u.begins_with("eng") else 25.0))
func send(u: String, place: String, op: int, what := "", s := -1.0) -> float:
	var x: Dictionary = units[u]; var t := s if s >= 0.0 else eta(u, place); x.from = x.place; x.place = place; x.state = "way"; x.t0 = b.time; x.t = b.time + t; x.op = op; x.what = what
	if u.begins_with("eng") and b.w.f != null: var tr: Dictionary = b.w.f.trucks[int(u.right(1)) - 1]; if tr.state != "fault": tr.state = "out"; b.w.f.changed.emit("fire")
	b.touch("staff"); return t
func home(u: String, used := 0.0) -> void:
	var x: Dictionary = units[u]; if x.state in ["home", "back"]: return
	x.t0 = b.time; x.from = x.place; x.t = b.time + (b.w.travel(x.place, UNIT[u][1], "") if float(UNIT[u][2]) <= 0.0 else 300.0); x.place = UNIT[u][1]; x.state = "back"; x.op = 0; x.what = ""
	if u.begins_with("eng") and b.w.f != null: var tr: Dictionary = b.w.f.trucks[int(u.right(1)) - 1]; if tr.state == "out": tr.water = maxf(0.0, tr.water - used); tr.foam = maxf(0.0, tr.foam - used * 0.06); tr.state = "refill"; tr.t = 60.0 + (12000.0 - tr.water) / 45.0; b.w.f.changed.emit("fire")
	b.touch("staff")
## It leaves with somebody: gone for so many seconds, wherever it drives to
func away(u: String, s: float) -> void: home(u); units[u].state = "back"; units[u].t0 = b.time; units[u].t = b.time + s
func _move(u: String) -> void:
	var x: Dictionary = units[u]; if b.time < x.t or not x.state in ["way", "back"]: return
	if x.state == "back": x.state = "home"; return
	x.state = "there"; var o: BossOp = live.get(x.op)
	if o == null: home(u)
	else: o.arrived(u)
## Where it is now, for the map
func spot(o: BossOp) -> Vector3: return o.i.pos if o.i.pos != Vector3.ZERO else b.place_pos(o.scene())
func goal(u: String) -> Vector3: var x: Dictionary = units[u]; var o: BossOp = live.get(x.op); return spot(o) if o != null and x.place == o.scene() else b.place_pos(x.place)
func at(u: String) -> Vector3:
	var x: Dictionary = units[u]; if not x.state in ["way", "back"] or x.t <= x.t0: return goal(u)
	var w := way(u); return w.pos(w.len * gone(u))
## How much of its way it has done, 0 to 1
func gone(u: String) -> float: var x: Dictionary = units[u]; return clampf((b.time - x.t0) / maxf(1.0, x.t - x.t0), 0.0, 1.0)
## The road it takes: out of the yard, along the taxiways, to the place
func way(u: String) -> FieldKit.Way:
	var x: Dictionary = units[u]; var q := goal(u); var k := "%d %s %s %s" % [int(x.t0), x.from, x.place, q.snapped(Vector3.ONE * 30.0)]; if _ways.has(u) and _ways[u][0] == k: return _ways[u][1]
	var p: Vector3 = b.place_pos(x.from) if x.from != "" else q; var pts := PackedVector3Array([Vector3(p.x, 0, p.z)]); q.y = 0.0
	if x.from == "out": pts.append(Vector3(-1080, 0, 10))
	elif x.place == "out": pts.append(Vector3(-980, 0, -40)); pts.append(Vector3(-1080, 0, 10))
	elif p.distance_to(q) > 160.0:
		if p.z > -40.0: pts.append(Vector3(p.x, 0, -40.0)); pts.append(Vector3(p.x, 0, -70.0))
		var l: Array = Airport.route(Airport.nearest_node(pts[-1], ["taxi", "apron"]), Airport.nearest_node(q, ["taxi", "apron"])); for n: String in l: pts.append(Airport.nodes[n].p)
	pts.append(q); _ways[u] = [k, FieldKit.Way.new(pts)]; return _ways[u][1]

# ------------------------------------------------------------------ questions
func question(i: Dictionary, id: String) -> Dictionary:
	for q: Dictionary in i.get("asks", []): if q.id == id: return q
	return {}
## Somebody wants to know something. Staff also ask on the Talk screen; whoever answers first, on either of the two, has answered
func ask(i: Dictionary, id: String, who: String, text: String, opts: Array, wait: float, other: String, how := "radio") -> void:
	if not question(i, id).is_empty(): return
	i.asks.append({"id": id, "who": who, "text": text, "opts": opts, "t": b.time, "wait": wait, "other": other}); b.incidents._tell(i, who, text); _mirror(i, i.asks[-1], how); b.touch("incidents")
func _mirror(i: Dictionary, q: Dictionary, how := "") -> void:
	var m := "op%d:%s" % [i.id, q.id]
	if b.staff.p.has(q.who) and not b.talk.waiting.has(q.who): b.talk.ask(q.who, m, q.text, q.opts.map(func(o: Array) -> Array: return [o[0], o[1], answer.bind(i, q.id, o[0])])) if how != "" else null
	elif how != "": b.say(q.who, q.text, how)
func answer(i: Dictionary, id: String, option: String, by := "boss") -> Dictionary:
	var q := question(i, id); if q.is_empty(): return b.no("That's settled.")
	i.asks.erase(q); if b.talk.waiting.has(q.who) and b.talk.waiting[q.who].matter == "op%d:%s" % [i.id, id]: b.talk.waiting.erase(q.who)
	if by == "boss":
		b.incidents._given += 1; i._orders += 1
		for o: Array in q.opts: if o[0] == option: b.incidents._tell(i, "boss", o[1] + ("" if str(o[1])[-1] in "?!." else "."))
	var op: BossOp = of(i); if op != null: op.answer(id, option, by)
	else: b.incidents.answered(i, id, option, by)
	b.touch("incidents"); return b.yes("")
## What a good boss would say to it
func best(i: Dictionary, q: Dictionary) -> String: var o: BossOp = of(i); var s := o.best(q.id) if o != null else ""; return s if q.opts.any(func(x: Array) -> bool: return x[0] == s) else str(q.other)
func _asks() -> void:
	for i: Dictionary in b.incidents.list.duplicate(): for q: Dictionary in i.get("asks", []).duplicate(): if b.time - q.t > q.wait and i.state != "closed" and i.asks.has(q): answer(i, q.id, q.other, "team")

# ------------------------------------------------------------------ on paper
func save() -> Dictionary: return {"now": b.time, "units": units.duplicate(true), "learned": learned.duplicate(), "alder": alder, "told": told, "ago": b.time - last}
func lay(s: Dictionary) -> void:
	learned = Keep.fit({}, s.get("learned")); alder = clampi(Keep.fit(ALDER, s.get("alder")), 0, ALDER); told = Keep.fit(0, s.get("told")); last = b.time - float(Keep.fit(9e9, s.get("ago"))); _alder_t = b.time + 540.0
	var l: Dictionary = Keep.fit({}, s.get("units")); for u: String in units: if l.get(u) is Dictionary: units[u] = Keep.fit(units[u], l[u]); units[u].t0 += b.time - float(Keep.fit(b.time, s.get("now"))); units[u].t += b.time - float(Keep.fit(b.time, s.get("now")))
## After all of them are back: a car whose emergency is over drives home
func settle() -> void: for u: String in units: if not units[u].state in ["home", "back"] and not live.has(units[u].op): home(u)
