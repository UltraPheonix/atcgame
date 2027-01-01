class_name BossUpkeep
extends RefCounted
## Machines that wear out, the work that keeps them going, spare parts, and everything that was only patched. Worn machines are the ones that fail.

const M := {    ## system -> [points an hour, min of work, who, part, what is missing meanwhile]
	"gen1": [1.2, 12, "tech", "oil", "No first generator"], "transformer": [0.8, 14, "tech", "fan", "The generator carries the tower"], "fuel_store": [0.7, 8, "tech", "seal", ""], "batteries": [0.6, 10, "tech", "battery", "Fewer minutes in a power cut"], "lines": [0.7, 9, "tech", "", ""], "board_main": [0.6, 8, "tech", "", ""],
	"chillers": [1.6, 12, "tech", "filter", "Only one chiller"], "water": [1.4, 10, "tech", "seal", "Only one pump"], "cooling_unit": [2.2, 8, "tech", "filter", "It gets a little warmer in the server hall"], "computers": [1.3, 7, "tech", "card", ""], "network": [0.7, 6, "tech", "card", ""], "radar_computers": [0.9, 7, "tech", "card", "Only one radar computer"], "radio_main": [1.1, 9, "tech", "relay", "Only the spare radios"], "aerials": [1.0, 8, "tech", "", ""], "hoses": [0.6, 6, "tech", "seal", ""], "lifts": [1.8, 9, "tech", "", "Everybody takes the stairs"], "doors": [0.8, 4, "tech", "", ""], "cameras": [1.0, 4, "tech", "", ""], "cloud": [1.2, 5, "tech", "", ""], "links": [0.3, 10, "tech", "", ""], "phones": [0.7, 6, "tech", "card", ""],
	"grid": [0.5, 15, "electric", "", "No spare line"], "runway_lights": [1.0, 10, "electric", "lamp", "One runway closed"], "approach_lights": [1.4, 9, "electric", "lamp", ""], "ils_27R": [1.6, 14, "electric", "", "No landing beam for 27R"], "ils_09L": [1.3, 14, "electric", "", "No landing beam for 09L"], "radar_head": [0.8, 14, "electric", "relay", "Only the spare radar"], "wind": [1.0, 7, "electric", "", ""], "visibility": [1.2, 5, "electric", "", ""], "drains": [1.8, 12, "electric", "", ""],
	"fuel_farm": [1.3, 11, "electric", "seal", "Only one fuel pump"], "bridges": [2.0, 8, "electric", "motor", "One gate less"], "ground_power": [1.1, 7, "electric", "", ""], "baggage": [2.0, 8, "ramp", "belt", "Only one belt"], "fire_station": [0.8, 10, "electric", "battery", "Only one fire engine"], "vehicles": [1.2, 8, "ramp", "", ""], "fence": [0.6, 9, "guard", "", ""], "runway_n": [1.1, 9, "airfield", "", "Runway 09L/27R closed"], "runway_s": [1.1, 9, "airfield", "", "Runway 09R/27L closed"], "deice_store": [0.5, 5, "snow", "", ""],
}
const PART := {"oil": ["Oil and filters", 1.0], "fan": ["Fan motors", 3.0], "seal": ["Pump seals", 1.0], "battery": ["Batteries", 4.0], "filter": ["Air filters", 0.5], "card": ["Computer cards", 3.0], "relay": ["Relays", 1.5], "lamp": ["Lamps", 0.5], "motor": ["Wheel motors", 2.5], "belt": ["Belt rollers", 1.5]}

## How one says it: "the first generator", "the radar computers", "27R"
const SAY := {"gen1": "the first generator", "fuel_store": "the generator's fuel pumps", "water": "the cooling pumps", "runway_n": "27R", "runway_s": "27L"}
static func say(m: String) -> String: return SAY.get(m, "the " + BossBrain.low(BossSystems.S[m][0]))
static func many(m: String) -> bool: return say(m).ends_with("s")

var b: BossBrain
var budget := 60.0
var spent := 0.0
var slots: Array = []
var notes: Array = []
var debts: Array = []                    ## [{sys, kind, text, i, t}] patched, not repaired
var cond := {}
var stock := {}
var coming: Array = []                   ## [{part, t}]
var _slot := 1
var window: BossWindow = null            ## while somebody works on a machine it is really gone. cfg "boss_causes": false: it only gets better
var _idle := {}

func _init(brain: BossBrain) -> void:
	b = brain; for m in M: cond[m] = clampf(b.rng.randfn(66.0, 17.0), 14.0, 98.0)
	for p in PART: stock[p] = b.rng.randi_range(0, 3)
func condition(id: String) -> float: return cond.get(id, 80.0)
## How worn the whole airport is, 0..1. An airport that is looked after has fewer troubles
func mean_risk() -> float:
	var s := 0.0; for m in cond: s += risk(m)
	return clampf(s / cond.size() * 1.6, 0.0, 1.0)
## 0..1: how likely it fails soon
func risk(id: String) -> float: return smoothstep(58.0, 8.0, condition(id)) if cond.has(id) else 0.3
func note_of(id: String) -> String:
	for d in debts: if d.sys == id: return "It was only patched last time"
	for n in notes: if n.get("sys", "") == id: return "Its service was put off"
	return ""
func wear(id: String, n: float) -> void: if cond.has(id): cond[id] = maxf(3.0, cond[id] - n)
func owe(id: String, kind: String, text: String, i: Dictionary) -> void:
	if id == "ils": id = i.system if M.has(i.system) else "ils_27R"
	debts.append({"sys": id, "kind": kind, "text": text, "i": i, "t": b.time}); if cond.has(id): cond[id] = minf(cond[id], 24.0)
	b.touch("upkeep")
func debt(id: String) -> Dictionary:
	for d in debts: if d.sys == id: return d
	return {}
func machine(id: String) -> Dictionary:
	if not M.has(id): return {}
	var m: Array = M[id]; var c: float = cond[id]; var d := debt(id); var s: Dictionary = {}; for q in slots: if q.machine == id and q.state in ["planned", "walking", "working"]: s = q
	var late := 0; for n in notes: if n.get("sys", "") == id: late += 1
	return {"id": id, "name": BossSystems.S[id][0], "place": BossSystems.S[id][3], "place_name": b.place_name(BossSystems.S[id][3]), "condition": c, "trend": -m[0], "state": "working" if s.get("state", "") == "working" else ("broken" if not d.is_empty() else ("good" if c > 60.0 else ("worn" if c > 40.0 else ("due" if c > 22.0 else "failing")))), "word": d.text if not d.is_empty() else ("Fine" if c > 60.0 else ("A bit tired" if c > 40.0 else ("Wants its service" if c > 22.0 else "Will not last long"))), "due_t": b.time + maxf(0.0, c - 25.0) / m[0] * 3600.0, "risk": risk(id), "needs_min": m[1], "crew": m[2], "part": m[3], "part_state": "none needed" if m[3] == "" else ("in stock" if stock[m[3]] > 0 else ("ordered" if coming.any(func(x): return x.part == m[3]) else "missing")), "part_t": _part_t(m[3]), "closes": m[4] if m[4].begins_with("Runway") else "", "cost": m[4], "weather_ok": BossSystems.S[id][1] == "tower" or not b.w.wx().thunder, "slot": s.get("id", 0), "late_days": late, "used": ""}
func _part_t(p: String) -> float:
	for x in coming: if x.part == p: return x.t
	return 0.0
## only_due: whoever is not worn and was not patched cannot be due; nothing is worked out for those.
func list(only_due := false) -> Array:
	var ids: Array = M.keys(); if only_due: ids = ids.filter(func(id: String) -> bool: return cond[id] <= 40.0 or not debt(id).is_empty())
	var l := ids.map(machine); l.sort_custom(func(x, y): return (x.condition - (40.0 if x.state == "broken" else 0.0)) < (y.condition - (40.0 if y.state == "broken" else 0.0))); return l.filter(func(x): return x.state in ["due", "failing", "broken"]) if only_due else l
func parts() -> Array: return PART.keys().map(func(p): return {"id": p, "name": PART[p][0], "stock": stock[p], "coming": coming.filter(func(x): return x.part == p).size(), "eta_t": _part_t(p), "price": PART[p][1], "express_price": PART[p][1] * 2.5})
func check(id: String, t0: float, who := "") -> Dictionary:
	var m := machine(id); if m.is_empty(): return {"ok": false, "text": "That needs no service.", "clash": "", "landings_hit": 0, "t1": t0}
	var t1: float = t0 + m.needs_min * 60.0; var hit := b.w.tr.pending.filter(func(p): return p.slot > Sim.time + t0 - b.time and p.slot < Sim.time + t1 - b.time).size() if b.w.tr != null and (m.closes != "" or id.begins_with("ils") or id == "radar_head") else 0; var c := ""; var t := "Fine."
	if m.part_state == "missing": c = "part"; t = "We don't have the part. Order it first."
	elif m.part_state == "ordered" and m.part_t > t0: c = "part"; t = "The part comes at %s." % b.clock(m.part_t)
	elif not m.weather_ok: c = "weather"; t = "Not outside in a thunderstorm."
	elif slots.any(func(s): return s.state == "planned" and s.who == who and who != "" and s.t0 < t1 and t0 < s.t1): c = "person"; t = "%s has other work then." % b.staff.The(who)
	elif hit > 3: c = "traffic"; t = "%d planes want to land in that time." % hit
	return {"ok": c == "" or c == "traffic", "text": t, "clash": c, "landings_hit": hit, "t1": t1}

var _again := {}                         ## machine or person -> [how often he has asked for it in vain, when]. Nobody says the same sentence twice: after that it only stands on the screen
func _tries(what: String) -> int:
	var a: Array = _again.get(what, [0, -9e9]); if b.time - a[1] > 1500.0: a = [0, 0.0]
	_again[what] = [a[0] + 1, b.time]; return a[0]

# ------------------------------------------------------------------ orders
func plan(id: String, t0: float, who := "", sure := false) -> Dictionary:
	if machine(id).get("part_state", "") == "missing": return order_part(M[id][3], true) if sure else b.ask_sure("We don't have the part for that. Shall I order it?", "olav")
	var c := check(id, t0, who)
	if c.clash == "part":
		return b.no("%s: the part comes at %s." % [BossSystems.S[id][0], b.clock(machine(id).part_t)], "olav" if _tries(id) == 0 else "")      # asked again, the button says it and nobody else
	if c.clash == "person": return b.no("%s has other work then." % b.staff.The(who) if who != "olav" else "I've got other work then.", "olav" if _tries(who) == 0 else "")
	if c.clash == "weather":
		var n := _tries("weather"); return b.no([c.text, "Still thunder out there. Nobody climbs about in that.", "%s has to wait until the storm is over." % BossSystems.S[id][0]][mini(n, 2)], "olav" if n < 2 else "")
	if not c.ok: return b.no(c.text, "olav")
	if c.clash == "traffic" and not sure: return b.ask_sure(c.text + " Are you sure?", "olav")
	for s in slots: if s.machine == id and s.state == "planned": s.state = "off"
	var x := {"id": _slot, "machine": id, "name": BossSystems.S[id][0], "who": who, "t0": t0, "t1": c.t1, "state": "planned", "closes": M[id][4], "cost": 0.0, "late": false, "now": t0 <= b.time + 30.0}; _slot += 1; slots.append(x); b.touch("upkeep")
	return b.yes("%s, at %s." % [x.name, b.clock(t0)] if t0 > b.time + 30.0 else ["I'll do it now.", "OK, starting now.", "Right away."][int(b.time) % 3], who if who != "" else "olav")
func now(id: String, who := "", sure := false) -> Dictionary: return plan(id, b.time, who, sure)
func move(slot: int, t0: float, sure := false) -> Dictionary:
	for s in slots:
		if s.id != slot or s.state != "planned": continue
		var c := check(s.machine, t0, s.who); if not c.ok and not sure: return b.no(c.text)
		s.t0 = t0; s.t1 = c.t1; b.touch("upkeep"); return b.yes("Okay, at %s then." % b.clock(t0), "olav")
	return b.no("They're on it already.")
func cancel(slot: int, _sure := false) -> Dictionary:
	for s in slots: if s.id == slot and s.state == "planned": s.state = "off"; b.touch("upkeep"); return b.yes("Okay. We leave it for now.", "olav")
	return b.no("They're on it already.")
func put_off(id: String, reason := "", _sure := false) -> Dictionary: notes.append({"t": b.time, "sys": id, "text": "%s put off%s" % [BossSystems.S[id][0], (": " + reason) if reason != "" else ""]}); return b.yes("Okay. I'll write down that it was put off.", "olav")
func order_part(p: String, express := false, _sure := false) -> Dictionary:
	if not PART.has(p): return b.no("I don't know that part.")
	var price: float = PART[p][1] * (2.5 if express else 1.0); b.day.spend(price, PART[p][0]); coming.append({"part": p, "t": b.time + (b.rng.randf_range(1200.0, 1800.0) if express else b.rng.randf_range(9000.0, 16000.0))}); return b.yes("%s: ordered. Here at %s." % [PART[p][0], b.clock(coming[-1].t)], "olav")
func test_generator(_sure := false) -> Dictionary:
	var d := b.w.bld; if d == null or d.faults.has("gen_start"): return b.no("It won't start.", "olav")
	d.set_gen_mode("RUN"); b.later_do(90.0, func(): d.set_gen_mode("AUTO")); cond.gen1 = maxf(cond.gen1, 45.0); return b.yes("It's running. I'll let it go for a minute and a half.", "olav")

# ------------------------------------------------------------------ time
func tick(dt: float) -> void:
	if window != null: window.settle()
	for m in cond: cond[m] = maxf(3.0, cond[m] - M[m][0] * dt / 3600.0 * 3.0)
	for x in coming.duplicate(): if b.time > x.t: coming.erase(x); stock[x.part] += 1; b.happened("part", "%s have arrived" % PART[x.part][0], "workshop", "good")
	for s in slots: if s.state == "planned" and b.time >= s.t0: _begin(s)
	for w in ["bea", "olav", "electric"]:  # nobody has asked for anything for a while: he mends what was only patched
		var x: Dictionary = b.staff.p[w]; _idle[w] = _idle.get(w, 0.0) + dt if x.task.is_empty() and x.state == "free" and x.queue.is_empty() else 0.0
		if _idle[w] > 200.0: for d in debts: if (M.get(d.sys, ["", 0, "tech"])[2] == "electric") == (w == "electric") and not slots.any(func(s): return s.machine == d.sys and s.state in ["planned", "walking", "working"]): 
			_idle[w] = 0.0; if plan(d.sys, b.time, w, true).ok and slots.any(func(s): return s.machine == d.sys and s.state == "planned"): slots[-1].now = false; break      # its part is only ordered: the next one meanwhile
func _begin(s: Dictionary) -> void:
	var role: String = M[s.machine][2]; var who: String = s.who if s.who != "" else b.incidents.best_free(role, BossSystems.S[s.machine][3], true)
	if s.who != "" and b.time - s.t0 > 150.0 and not b.staff.p[s.who].task.is_empty(): var other: String = b.incidents.best_free(role, BossSystems.S[s.machine][3], true); if other != "": who = other      # he is still held up somewhere else: whoever can does it
	if who == "" or not b.staff.p[who].task.is_empty() or b.staff.p[who].desk != "" or b.staff.p[who].state in ["away", "break"]: s.late = true; return
	s.who = who; s.state = "walking"; var t := {"id": -s.id, "slot": s, "incident": 0, "need": -1, "way": "", "who": who, "text": "servicing: %s" % String(s.name).to_lower(), "state": "waits", "left_s": 0.0, "work": M[s.machine][1] * 22.0, "left": M[s.machine][1] * 22.0, "job": 0, "alone": false, "danger": false, "slow": 1.0}; resume(t)
func resume(t: Dictionary) -> void:
	var x: Dictionary = b.staff.p[t.who]; x.task = t; t.state = "going"; b.staff.go(t.who, BossSystems.S[t.slot.machine][3], func(): if _opens(t): t.state = "working"; t.slot.state = "working"; x.state = "work"; x.doing = t.text, t.text)
## He stands in front of it: may it go now? If not he puts it off, and that stands on the plan
func _opens(t: Dictionary) -> bool:
	if window == null: return true
	var no := window.blocked(t.slot.machine); if no == "": window.take_for(t.slot.machine, t.slot.id, t.who, t.left, t.get("longer", false)); return true
	_tells(t, "%s: later. %s." % [t.slot.name, no]); b.incidents.drop_task(t); return false
## Aloud only when it was ordered just now. What stands on the plan goes on without a word
func _tells(t: Dictionary, text: String) -> void:
	if t.slot.get("now", false): b.say(t.who, text, "radio")
	else: b.write(t.who, text)
func leave(s: Dictionary) -> void: if window != null: window.give_back(s.id)
func work(dt: float) -> void:
	for id in b.staff.p:
		var t: Dictionary = b.staff.p[id].task; if not t.has("slot") or t.state != "working": continue
		t.left -= dt * b.staff.speed(id); if window != null: var o := window.more(t.slot.id, t.left); if not o.is_empty(): t.longer = true; t.left += o.s; t.work += o.s; t.slot.t1 += o.s; _tells(t, "%s %s longer. %s" % [BossBrain.up(say(t.slot.machine)), "take" if many(t.slot.machine) else "takes", o.text])
		if t.left > 0.0: continue
		var s: Dictionary = t.slot; leave(s); b.incidents._free(t); s.state = "done"; s.t1 = b.time; cond[s.machine] = clampf(90.0 + b.rng.randf_range(-6.0, 6.0), 0.0, 100.0); var pt: String = M[s.machine][3]; if pt != "": stock[pt] = maxi(0, stock[pt] - 1)
		for d in debts.duplicate(): if d.sys == s.machine: debts.erase(d); _mend(d)
		notes = notes.filter(func(n): return n.get("sys", "") != s.machine); b.day.good("machines", 1.5, "%s: the service is done" % s.name); b.happened("service", "%s: the service is done" % s.name, BossSystems.S[s.machine][3], "good"); b.touch("upkeep")
func _mend(d: Dictionary) -> void:
	var i: Dictionary = d.i; b.incidents.real.mend(i, 0); if i._k.src == "works": b.w.works.repair(i._x); b.w.works.finish(i._x)
