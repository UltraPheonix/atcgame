class_name FirmStaff
extends RefCounted
## Who works in the tower of your company: the people you have hired are the ones one sees there. The six controllers of boss/staff.gd are the job market of the big airport; whoever is not hired is at home.
## The roster (co.s.roster) says who belongs to which desk, the brain says who sits there this minute: somebody may be on a break, and the boss may have sent another one. An empty desk is worked by
## Bay Center from far away: slower, and dearer than somebody of your own.

const SIX := ["noor", "jonas", "samuel", "elif", "walter", "ingrid"]
const ABOUT := {"walter": "Thirty years in towers. Nothing surprises Walter any more.", "ingrid": "The calmest voice on the radar. Thinks ten minutes ahead.", "samuel": "Knows every corner of every taxiway.", "noor": "Finds the mistake in a flight plan before the crew does.",
	"elif": "Can work every desk, and likes to learn.", "jonas": "New, eager, and a little nervous when it gets loud."}
const MAKE := {"walter": {"level": 2, "speed": 66.0, "accuracy": 90.0, "nerves": 92.0, "traits": ["veteran"]}, "ingrid": {"level": 2, "speed": 74.0, "accuracy": 86.0, "nerves": 88.0, "traits": ["calm"]}, "samuel": {"level": 1, "speed": 70.0, "accuracy": 74.0, "nerves": 66.0, "traits": []},
	"noor": {"level": 1, "speed": 64.0, "accuracy": 84.0, "nerves": 60.0, "traits": []}, "elif": {"level": 1, "speed": 76.0, "accuracy": 70.0, "nerves": 70.0, "traits": []}, "jonas": {"level": 0, "speed": 60.0, "accuracy": 58.0, "nerves": 44.0, "traits": []}}
const REGION_LATE := 8.0                 ## s more between two instructions when Bay Center works a desk from far away

var f: Firm
var _roster := {}
func _init(firm: Firm) -> void: f = firm
func release() -> void:
	if Sim.ai != null: Sim.ai.late.clear()
	f = null

# ------------------------------------------------------------------ the job market (career/people.gd asks)
static func make(co: Node, who: String) -> Dictionary:
	var m: Dictionary = MAKE[who]; var r: Dictionary = BossStaff.RATED[who]; var p := {"id": co.new_id(), "name": BossStaff.WHO[who][0], "who": who, "traits": [], "level": m.level, "skills": {}, "ratings": [], "speed": m.speed, "accuracy": m.accuracy, "nerves": m.nerves, "tired": 0.0, "morale": 72.0, "raise": 1.0, "shifts": 0, "hired_day": 0, "training": {}, "day_off": false, "notice_day": 0, "wish": {}, "refused": 0, "unpaid": 0}
	for t: String in m.traits: if co.people.N.TRAITS.has(t): p.traits.append(t)
	for d: String in Places.DESKS:
		p.skills[d] = float(r.get(d, 0.22)) * 100.0
		if r.has(d): p.ratings.append(d)
	return p
## Who is looking for work here today. Somebody who has left does not come back for a while.
static func pool(co: Node) -> Array:
	var o := []
	for w: String in SIX:
		if co.s.staff.any(func(p: Dictionary) -> bool: return str(p.get("who", "")) == w) or int(co.s.cooldown.get("who_" + w, 0)) > co.s.day: continue
		var had: Array = co.s.pool.filter(func(p: Dictionary) -> bool: return str(p.get("who", "")) == w); o.append(had[0] if not had.is_empty() else make(co, w))
	return o
static func gone(co: Node, p: Dictionary) -> void: if str(p.get("who", "")) != "": co.s.cooldown["who_" + str(p.who)] = co.s.day + 10

## The best way to spread those who have no desk yet over the empty ones. Tower counts most, Delivery least; who is tired counts less
const WEIGHT := {"TWR": 1.25, "APP": 1.05, "GND": 1.0, "DEL": 0.55}
static func fill(co: Node, used: Dictionary) -> void:
	var desks: Array = Places.DESKS.filter(func(d: String) -> bool: return int(co.s.roster.get(d, 0)) == 0); var l: Array = co.s.staff.filter(func(p: Dictionary) -> bool: return not used.has(int(p.id)) and co.people.available(p) and p.tired < 84.0)
	var r := _spread(co, desks, l, 0); for d: String in r[1]: co.s.roster[d] = int(r[1][d])
static func _spread(co: Node, desks: Array, l: Array, n: int) -> Array:
	if n >= desks.size(): return [0.0, {}]
	var d: String = desks[n]; var best := _spread(co, desks, l, n + 1)          # nobody here
	for p: Dictionary in l:
		if not co.people.rated(p, d): continue
		var r := _spread(co, desks, l.filter(func(q: Dictionary) -> bool: return q != p), n + 1); var v: float = r[0] + WEIGHT[d] * (0.35 + float(p.skills[d]) / 100.0) * (1.0 - float(p.tired) / 260.0)
		if v > best[0]: best = [v, (r[1] as Dictionary).merged({d: p.id})]
	return best

# ------------------------------------------------------------------ the brain follows the roster
func person(who: String) -> Dictionary:
	for p: Dictionary in f.co.s.staff: if str(p.get("who", "")) == who: return p
	return {}
## Who works this desk now: an id of boss/staff.gd, "boss" (he himself) or "center"
func who(d: String) -> String:
	var b := BossMode.brain
	if b == null: var q := int(f.co.s.roster.get(d, 0)); var p: Dictionary = f.co.people.find(q); return str(p.get("who", "center")) if not p.is_empty() else "center"
	var s: String = b.staff.seat.get(d, ""); return s if s == "boss" or b.staff.p.has(s) else "center"

## first: a visit begins, and everybody is where he belongs already
func sync(first := false) -> void:
	var b := BossMode.brain; if b == null or f == null: return
	var st := b.staff
	for w: String in SIX:
		var p := person(w); var x: Dictionary = st.p[w]
		if p.is_empty() or not f.co.people.available(p):
			if x.state != "away" or x.place != "out":
				if not x.task.is_empty(): b.incidents.drop_task(x.task)
				if x.desk != "": var d: String = x.desk; st.seat[d] = ""; x.desk = ""; b.w.desk_empty(d, true)
				for d: String in st.helper: if st.helper[d] == w: st.helper[d] = ""
				x.state = "away"; x.place = "out"; x.from = "out"; x.home = "break"; x.then = Callable(); x.left_s = 0.0; x.queue = []
			continue
		x.skills = {}; for d: String in p.ratings: x.skills[d] = clampf(float(p.skills[d]) / 100.0, 0.0, 1.0)
		if first: x.mood = clampf(p.morale + 6.0, 20.0, 96.0); x.tired = maxf(float(x.tired) if Sim.hour > 7.0 else 0.0, clampf(p.tired * 0.5, 0.0, 60.0))
		if x.state == "away": x.state = "free"; x.place = "break"; x.from = "break"; x.since = b.time
	for d: String in Places.DESKS:
		var p: Dictionary = f.co.people.find(int(f.co.s.roster.get(d, 0))); var w: String = str(p.get("who", "")) if not p.is_empty() and f.co.people.available(p) else ""
		for q: String in SIX: if st.p[q].home == "desk:" + d and q != w: st.p[q].home = "break"
		if w != "": st.p[w].home = "desk:" + d
		if d in b.holding: continue
		if w != "" and st.seat.get(d, "") != w and (first or _roster.get(d, "-") != w):
			if first:
				var o: String = st.p[w].desk; if o != "" and o != d: st.seat[o] = ""; b.w.desk_empty(o, true)
				st._sit(w, d); b.w.desk_empty(d, false)
			else: st.assign(w, d, true)
		elif w == "" and (first or _roster.get(d, "-") != "") and st.p.has(st.seat.get(d, "")) and st.seat[d] in SIX: var old: String = st.seat[d]; st.seat[d] = ""; st.p[old].desk = ""; st.go(old, "break")
		if not st.p.has(st.seat.get(d, "")) and st.seat.get(d, "") != "boss": b.w.desk_empty(d, true)
		_roster[d] = w
	pace(); b.touch("staff")

## How long each desk takes between two instructions: a good controller hardly waits, Bay Center has other things to do as well
func pace() -> void:
	if Sim.ai == null: return
	for d: String in Places.DESKS:
		var w := who(d); var p := person(w); Sim.ai.late[StringName(d)] = REGION_LATE if w == "center" else (0.0 if w == "boss" or p.is_empty() else float(f.co.people.ai_params(p, d).delay_s) * 0.6)

# ------------------------------------------------------------------ what they get for it
## One plane: everybody who has worked it is paid for it. Delivery only sees those that leave.
func worked(_ac: Aircraft, landing: bool) -> void:
	var t: Dictionary = f.today()
	for d: String in Places.DESKS:
		if d == "DEL" and landing: continue
		var w := who(d); if w == "boss": continue
		if w == "center": t.region = float(t.region) + 1.0; continue
		var p := person(w); if not p.is_empty(): t.by[str(p.id)] = float(t.by.get(str(p.id), 0.0)) + 1.0
## What the day did to them is theirs to keep: the company asks for it in the evening
func evening() -> void:
	var b := BossMode.brain; if b == null: return
	for w: String in SIX: var p := person(w); if not p.is_empty() and b.staff.p[w].state != "away": p.morale = clampf(lerpf(p.morale, float(b.staff.p[w].mood), 0.35), 0.0, 100.0)
