class_name BossCrew
extends RefCounted
## The people one sees in the tower ARE the staff of the brain (boss/staff.gd). Whoever is sent somewhere gets up, takes the lift or the stairs and is there when the brain says he is;
## he kneels at the pump or stands at the open cabinet for as long as the brain says he works, and comes back. This only reads the brain and moves the figures of people/people.gd:
## with nobody looking there is nothing to see and nothing changes. After loading, everybody is simply where the brain has him.
##   spot(id)      where this person belongs now: {key, lv, what, stand, yaw, look, seat, desk}
##   at(system)    where one stands at a machine: [level, place, look at it, height, "kneel" | "stand"]

const ROLE := {"walter": "controller", "ingrid": "controller", "samuel": "controller", "noor": "controller", "elif": "controller", "jonas": "controller", "bea": "technician", "olav": "technician", "liaison": "liaison", "electric": "technician", "extra_controller": "controller", "extra_technician": "technician", "extra_electrician": "technician", "helena": "duty"}
## machine -> [its panel in the tower, m to the side, height of the hands above the floor, how one works there]
const WORK := {
	"mains": ["transformer", 0.0, 1.15, "stand"], "lines": ["transformer", 0.5, 1.15, "stand"], "transformer": ["transformer", 0.0, 0.62, "kneel"], "gen1": ["generator", 0.0, 0.60, "kneel"], "gen2": ["gen2_panel", 0.0, 1.15, "stand"], "fuel_store": ["fuel", 0.7, 0.55, "kneel"], "batteries": ["strings", 0.0, 0.62, "kneel"],
	"board_main": ["switchboard", 0.0, 1.25, "stand"], "board_ess": ["distribution", 0.0, 1.20, "stand"], "board_ups": ["battery", 0.0, 1.05, "stand"], "chillers": ["chillers", -1.4, 0.62, "kneel"], "water": ["water", 0.6, 0.52, "kneel"], "cooling_unit": ["cooling", 0.0, 1.05, "stand"],
	"computers": ["rack_c", 0.0, 1.20, "stand"], "network": ["patch_field", 0.0, 1.25, "stand"], "radar_computers": ["rack_d", 0.0, 1.15, "stand"], "flight_data": ["rack_e", 0.0, 1.10, "stand"], "recorder": ["rack_b", 0.0, 1.15, "stand"], "clocks": ["patch_field", 0.4, 1.3, "stand"],
	"radio_main": ["tx", 0.0, 1.15, "stand"], "radio_standby": ["radio", 0.0, 1.15, "stand"], "aerials": ["tx", 0.3, 0.60, "kneel"], "phones": ["patch_field", -0.3, 0.60, "kneel"], "fire_alarm": ["fire_panel", 0.0, 1.30, "stand"], "hoses": ["fire_pump", 0.0, 0.55, "kneel"], "cameras": ["weather_cab", 0.0, 1.15, "stand"], "cloud": ["weather_cab", 0.0, 1.0, "stand"],
	"radar_head": ["radar_cab", 0.0, 1.15, "stand"], "links": ["patch_field", 0.0, 0.60, "kneel"], "desks": ["power_panel", 0.0, 0.95, "stand"], "heating": ["window_panel", 0.0, 0.95, "stand"], "lights": ["distribution", 0.0, 1.30, "stand"], "lifts": ["lift", 0.0, 1.2, "stand"],
	"gen1@11": ["sys:generator", 0.0, 0.70, "kneel"], "radio_main@11": ["radio", 0.0, 1.15, "stand"], "recorder@10": ["rack_c", 0.5, 1.15, "stand"]}          # the same trouble on another floor
const FALLBACK := {&"B": "water", &"10": "computers", &"11": "board_main", &"8": "lifts", &"12": "desks"}
## where one sits on a break, best places first
const SOFAS := ["SOFA80", "TUB8", "TABLE80", "WIN8N1", "SOFA82", "TABLE82", "READ80", "WIN8E1", "TABLE81", "READ81"]
const LOW := {"SOFA80": 0.42, "SOFA82": 0.42, "SOFA81": 0.42, "TUB8": 0.40, "READ80": 0.40, "READ81": 0.40, "BENCHB": 0.45}
const OPS := &"MON_FIELD"                ## the chair of Grace in the monitoring centre
const IN_CAB: Array[StringName] = [&"12", &"11"]

var b: BossBrain
var P: People
var want := {}                           ## id -> spot, what the figure is after
var born: Array[String] = []             ## figures made for this evening only
var arrived_at := {}                     ## id -> brain time when the figure reached its place (tests, and the words when somebody arrives)
var _t := 0.0
var _seats := {}                         ## name -> the sofa, armchair or bench
var _door_t := -1.0                      ## s the door of the equipment room still stays open for somebody, -1 = not opened by us
var _spots := {}                         ## machine|n -> [level, place, look, height, how]
var _maps: Array[StringName] = [&"8", &"9", &"B", &"10"]
var _quiet := {}                         ## id -> s nobody has seen him walk away
var _away := {}                          ## desk he holds -> s he has been away from its chair

func _init(brain: BossBrain, people: People) -> void:
	b = brain; P = people; People.boss = self
	for id: String in ROLE: if not P.all.has(id) and b.staff.p.has(id) and PeopleLook.ready_to_use(id): _birth(id)

func _birth(id: String) -> void:
	if P.all.values().any(func(q: Coworker) -> bool: return PeopleLook.figure(q.id) == PeopleLook.figure(id) and q.id != "helena" and q.id != id): return          # the same face twice would be odd: he works unseen
	P.make(id, ROLE[id]); born.append(id)

func release() -> void:
	if People.boss == self: People.boss = null
	if is_instance_valid(P):
		for id: String in born: P.unmake(id)
		if P.open: P.begin()             # the ordinary day again, everybody at his own desk
	b = null; want.clear(); born.clear()

# ================================================================== where somebody belongs
static func floor_of(place: String) -> StringName:
	if place.begins_with("desk:") or place.begins_with("beside:"): return &"11" if place.ends_with(":APP") else &"12"
	if place.begins_with("level:"): var l := place.trim_prefix("level:"); return &"out" if l == "G" else StringName(l)
	return {"boss": &"12", "ops": &"9", "break": &"8", "stairs": &"9", "workshop": &"B"}.get(place, &"out")

## The machine somebody is sent to, "" = none
func machine(x: Dictionary) -> String:
	var t: Dictionary = x.task; if t.is_empty(): return ""
	if t.has("slot"): return str(t.slot.machine)
	var i := b.incidents.get_one(int(t.get("incident", 0))); return str(i.get("system", "")) if not i.is_empty() else ""

func spot(id: String) -> Dictionary:
	var x: Dictionary = b.staff.p[id]; var place: String = x.place; var lv := floor_of(place)
	if Firm.live() and id == Firm.it.chief.id() and Firm.it.chief.who() != "" and x.task.is_empty() and x.state != "away": return {"key": "boss", "lv": &"12", "what": "boss"} if not Firm.it.chief.on else {"key": "desk:BOSS", "lv": &"12", "what": "desk", "desk": &"BOSS"}          # his manager has the table, or stands beside it
	if x.state in ["away", "aside"] or lv == &"out": return {"key": "out", "lv": &"out", "what": "out"}
	if x.desk != "" and place == "desk:" + x.desk: return {"key": place, "lv": lv, "what": "desk", "desk": StringName(x.desk)}
	if not place.begins_with("level:"): x.erase("looks_for")
	if place.begins_with("desk:") or place.begins_with("beside:"): return {"key": "beside:" + place.get_slice(":", 1), "lv": lv, "what": "beside", "desk": StringName(place.get_slice(":", 1))}
	match place:
		"break": return {"key": "break", "lv": lv, "what": "break"}
		"ops" when id == "liaison" and b.lesson.on and x.task.is_empty(): return {"key": "boss", "lv": &"12", "what": "boss"}          # her first ten minutes with a new boss: she stands beside him
		"ops", "stairs": return {"key": "ops", "lv": lv, "what": "ops"}
		"workshop": return {"key": "workshop", "lv": lv, "what": "workshop"}
		"boss": return {"key": "boss", "lv": lv, "what": "boss"}
	if x.get("looks_for", false): return {"key": "find|" + place, "lv": lv, "what": "find"}
	var m := fit(machine(x), lv); if m == "": return {"key": "ops", "lv": lv, "what": "ops"}
	var old: Dictionary = want.get(id, {}); if x.task.is_empty() and old.get("place", "") == place: return old           # finished: he stays there until the brain sends him home
	return {"key": place + "|" + m, "lv": lv, "what": "machine", "machine": m, "place": place}

# ------------------------------------------------------------------ the places themselves
func _panel(m: String) -> Transform3D:
	if m == "lift": return Transform3D(Basis(Vector3.UP, PI), Vector3(-5.15, 32.6, 4.05))
	var a: Array = MachinePlaces.PANELS[m].at if MachinePlaces.PANELS.has(m) else SystemPlaces.PANELS[m.trim_prefix("sys:")].at; return Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))

## Where one works at this machine on this floor, "" = nowhere: the brain knows the floor, WORK the places
func fit(m: String, lv: StringName) -> String:
	for k: String in ["%s@%s" % [m, lv], m]: if WORK.has(k) and People.level_of(_panel(WORK[k][0]).origin + Vector3(0, 0.3, 0)) == lv: return k
	return FALLBACK.get(lv, "")
func at_incident(i: Dictionary) -> Array: var m := fit(str(i.get("system", "")), floor_of(i.place)); return at(m) if m != "" else []
## Where one stands at a machine: felt out once in the real room, near enough to touch it, n = the second and third one beside him
func at(m: String, n := 0) -> Array:
	var key := "%s|%d" % [m, n]; if _spots.has(key): return _spots[key]
	var w: Array = WORK[m]; var t := _panel(w[0]); var z := Vector3(t.basis.z.x, 0, t.basis.z.z).normalized(); var x := Vector3(z.z, 0, -z.x); var lv := People.level_of(t.origin + Vector3(0, 0.3, 0)); var y: float = TowerFloors.FLOOR[lv]; var side: float = w[1] + [0.0, 0.85, -0.85][mini(n, 2)]
	var o := Vector3(t.origin.x, y, t.origin.z) + x * side; var ways := P.ways if lv in IN_CAB else P._map(lv); var sp := P.get_world_3d().direct_space_state; var how: String = w[3]
	# the front of the machine, felt with the hand from the room
	var from := P.tower.to_global(o + z * 1.9 + Vector3(0, w[2], 0)); var to := P.tower.to_global(o - z * 0.1 + Vector3(0, w[2], 0)); var q := PhysicsRayQueryParameters3D.create(from, to, 1, P.ways._skip); var hit := sp.intersect_ray(q)
	var face: Vector3 = P.tower.to_local(hit.position) if not hit.is_empty() else o + z * 0.35 + Vector3(0, w[2], 0); var near := 0.62 if how == "kneel" else 0.52; var stand := Vector3(face.x, y, face.z) + z * near
	if not ways.room(stand): var s := ways.stand(stand, 1.6); if s != Vector3.INF: stand = s
	var r := [lv, stand, Vector3(face.x, y + w[2], face.z), w[2], how]; if ways.ready: _spots[key] = r
	return r

## Fills in where to stand or sit. taken: nobody else sits there
func _place(id: String, w: Dictionary) -> void:
	var p: Coworker = P.all[id]
	match w.what:
		"desk": w.seat = P.seat_of(w.desk, p); w.stand = P._side(w.seat, p); w.yaw = w.seat.yaw
		"beside":
			var n := 0
			for o: String in want: if o != id and want[o].get("key", "") == w.key: n += 1
			var q := _beside(w.desk, n); w.stand = q[0]; w.yaw = q[1]; w.look = q[2]
		"machine":
			var n := 0
			for o: String in want: if o != id and want[o].get("machine", "") == w.machine and want[o].get("what", "") == "machine" and want[o].get("n", 0) == n: n += 1
			w.n = n; var q := at(w.machine, n); w.stand = q[1]; w.look = q[2]; w.how = q[4]; w.yaw = atan2(w.stand.x - w.look.x, w.stand.z - w.look.z)
		"break":
			w.seat = _free_seat(id); if w.seat.is_empty(): _stand_in(w, Vector3(3.9, 32.6, 0.2), Vector3(4.2, 33.7, 0.98))
			else: w.stand = w.seat.stand; w.yaw = w.seat.yaw
		"workshop":
			if ROLE[id] == "technician" and not _sits(&"BENCHB") and p.tired > 0.45: w.seat = _sofa(&"BENCHB"); w.stand = w.seat.stand; w.yaw = w.seat.yaw
			else: var k: int = born.size() if id == "olav" else (1 if id == "electric" else (2 if id.begins_with("extra") else 0)); _stand_in(w, Vector3(5.5 + 0.95 * (k % 2), -36.0, 5.95), Vector3(5.5 + 0.95 * (k % 2), -35.0, 6.6))
		"ops":
			var c: TowerChair = P.tower.chairs.get(OPS)
			if c != null and id == "liaison" and not (Game.player != null and Game.player.get("seated") == c): w.seat = P.seat_of(OPS, p); w.stand = P._side(w.seat, p, 1.0); w.yaw = w.seat.yaw
			else: _stand_in(w, Vector3(2.3, 36.9, 0.6), Vector3(0.0, 38.4, -5.0))
		"boss": _stand_in(w, Vector3(1.05, 50.54, -1.2), Vector3(-0.11, 51.9, -2.2))
		"find": var f := P._cam - Vector3(0, 1.65, 0); f.y = TowerFloors.FLOOR[w.lv] if w.lv != &"12" else f.y; w.stand = _near_boss(w.lv); w.look = P._cam; w.yaw = atan2(w.stand.x - f.x, w.stand.z - f.z)

func _stand_in(w: Dictionary, s: Vector3, look: Vector3) -> void:
	var ways := P.ways if w.lv in IN_CAB else P._map(w.lv); var q := ways.stand(s, 1.5) if ways.ready or not w.lv in IN_CAB else s; w.stand = q if q != Vector3.INF else s; w.look = look; w.yaw = atan2(w.stand.x - look.x, w.stand.z - look.z)

## On which side of the chair somebody is going to stand beside it: -1 left, 1 right, 0 nowhere
func side_of(id: String) -> float:
	var w: Dictionary = want.get(id, {}); return signf((P._desk_at(w.desk).affine_inverse() * (w.stand as Vector3)).x) if w.get("what", "") == "beside" and w.has("stand") else 0.0
func _beside(d: StringName, n: int) -> Array:
	var t := P._desk_at(d); var sx := (0.95 if d == &"TWR" else -0.95) * (-1.0 if n == 1 else 1.0); var o := t * Vector3(sx * (1.0 if n < 2 else 0.35), 0, 0.55 if n < 2 else 1.25)
	if P.ways.ready: var q := P.ways.stand(o, 0.9); if q != Vector3.INF: o = q
	return P._look_at(o, t * Vector3(0, 1.2, -0.35))

func _near_boss(lv: StringName) -> Vector3:
	var c := P._cam - Vector3(0, 1.65, 0); var f := Vector3(P._cam_f.x, 0, P._cam_f.z).normalized(); var ways := P.ways if lv in IN_CAB else P._map(lv); var q := ways.stand(c + f * 1.35, 1.2, [[c, 0.85]]); return q if q != Vector3.INF else c + f * 1.4

func _chair(n: StringName) -> TowerChair:
	if _seats.is_empty(): for c: Node in P.tower.floors.find_children("Seat_*", "", true, false) if P.tower.floors != null else []: if c is FixedSeat: _seats[c.pos_id] = c
	return _seats.get(n, P.tower.chairs.get(n))
func _sits(n: StringName) -> bool: var c := _chair(n); return c == null or c.occupied or want.values().any(func(w: Dictionary) -> bool: return w.get("seat", {}).get("chair") == c)
func _sofa(n: StringName) -> Dictionary:
	var c := _chair(n); var t: Transform3D = c._desk; var z := Vector3(t.basis.z.x, 0, t.basis.z.z).normalized(); var y: float = TowerFloors.FLOOR[People.level_of(t.origin + Vector3(0, 0.3, 0))]; var a := Vector3(t.origin.x, y, t.origin.z)
	return {"kind": "sofa", "chair": c, "name": n, "yaw": atan2(z.x, z.z), "height": LOW.get(String(n), 0.46), "at": a, "stand": a - z * 0.52, "out": a, "words": ""}
func _free_seat(id: String) -> Dictionary:
	var n := absi(hash(id)) % 4
	for i in SOFAS.size(): var s := StringName(SOFAS[(i + n) % SOFAS.size()] if i < 4 else SOFAS[i]); if not _sits(s): return _sofa(s)
	return {}

# ================================================================== every frame
func tick(d: float) -> void:
	if b == null or not P.open: return
	if not _maps.is_empty(): _feel(); return                         # the floors are felt out first, a little every frame
	_t -= d; if _t > 0.0: return
	_t = 0.12
	if P.all.has("helena") and not b.staff.p.has("helena") and P.all.helena.state != Coworker.AWAY and not born.has("helena"): P._body(P.all.helena, false); P.all.helena.leave_building()          # the duty officer is you, tonight
	_doors()
	for id: String in ROLE:
		if not P.all.has(id):
			if b.staff.p.has(id) and PeopleLook.ready_to_use(id): _birth(id)
			if not P.all.has(id): continue
		if not b.staff.p.has(id): continue
		var p: Coworker = P.all[id]; var x: Dictionary = b.staff.p[id]; p.tired = clampf((float(x.tired) - 12.0) / 80.0, 0.0, 1.0); p.cross = clampf((52.0 - float(x.mood)) / 40.0, 0.0, 0.8); p.grin = 0.22 if x.mood > 84.0 and x.bond > 55.0 else 0.0
		var w := spot(id); var first := not want.has(id)
		if first or w.key != want[id].key: _place(id, w); want[id] = w; arrived_at.erase(id); _order(id, w, first)
		_go_on(id, p, x, want[id])

## The sliding doors of the floor he is on open for whoever walks up to them
func _doors() -> void:
	var th: Variant = P.tower.floors.things if P.tower.floors != null else null; if th == null: return
	for k: String in th.doors:
		var d: Dictionary = th.doors[k]; if d.level != P._room or d.open and d.idle < 4.0: continue
		var o: Vector3 = d.home.origin; for p: Coworker in P.all.values(): if p.state != Coworker.AWAY and absf(p.at.y - o.y) < 1.0 and Vector2(p.at.x - o.x, p.at.z - o.z).length() < 1.7 and not p.path.is_empty():
			if d.open: d.idle = 0.0
			else: th.push_door(k)
			break

	_room_door()
## The door of the equipment room on level 11, a part of the room with its own hinge
func _room_door() -> void:
	var r := TowerLift._room(); if r == null or not r.parts.has("door"): return
	var d: RoomPart = r.parts.door; var o := P.tower.to_local(d.global_position) + Vector3(0.46, 0, 0); var near := false; for p: Coworker in P.all.values(): near = near or p.state != Coworker.AWAY and absf(p.at.y - o.y) < 1.0 and Vector2(p.at.x - o.x, p.at.z - o.z).length() < 1.5 and not p.path.is_empty()
	if near and not d.opened and _boss_near(&"11"): d.open(true); _door_t = 2.5
	elif near: _door_t = 2.5 if _door_t >= 0.0 else -1.0
	elif _door_t >= 0.0:
		_door_t -= 0.12; if _door_t < 0.0 and d.opened and Vector2(P._cam.x - o.x, P._cam.z - o.z).length() > 1.2: d.open(false)

func _feel() -> void:
	if not P.ways.ready: P._want(&"12"); return                       # the staff take their places when all floors are known: somebody waits for this, too
	if P.floor_map(_maps[0]).work(2.0): _maps.pop_front()

func _left(x: Dictionary) -> float: return float(x.left_s) / maxf(Sim.time_scale, 0.1) if x.state == "way" and x.way_s > 0.0 else 0.0
func _same(a: StringName, c: StringName) -> bool: return a == c or a in IN_CAB and c in IN_CAB
func _boss_near(lv: StringName) -> bool: return _same(P._room, lv)

## A new place: he goes there. first: the evening begins or was loaded, everybody is there already
func _order(id: String, w: Dictionary, first: bool) -> void:
	var p: Coworker = P.all[id]; var here := People.level_of(p.at) if p.state != Coworker.AWAY else &"out"; _quiet[id] = 0.0; p.set_meta("order", {"boss": true}); p.job = ""
	if first: _put(id, p, w); return
	if p.state == Coworker.AWAY or p.at.z > 4.3 and here != &"12": p.leave_building(); p.desk = &""; return          # on his way already, somewhere between the floors
	p.stop(); if p.speaking > 0.0 and p.state == Coworker.SIT: p.then([{"do": "wait", "secs": minf(p.speaking * 0.45, 2.6)}])          # he finishes his sentence, then he gets up
	var up := P._get_up(p); p.desk = &""; p._smile_to = 0.0
	if _same(here, w.lv): p.then(up); _walk_in(p, w); return
	if not _boss_near(here): P._body(p, false); p.leave_building(); return
	p.then(up); var y: float = TowerFloors.FLOOR[&"11" if here == &"12" else here]; var l: Variant = P.tower.floors.lift if P.tower.floors != null else null; var stairs: bool = l == null or not TowerLift.live() or TowerLift.fire(); var lv: StringName = &"11" if here == &"12" else here
	if w.what == "machine" and p.role == "technician" and not p.props.has("toolbox"): p.then([{"do": "take", "prop": "toolbox", "hand": 1}])
	p.then([{"do": "walk", "to": Vector3(-3.6, y, 3.35) if stairs else Vector3(-5.15, y, 3.45)}])
	if not stairs: p.then([{"do": "turn", "yaw": PI}, {"do": "call", "fn": func() -> void: l.call_to(lv)}, {"do": "wait", "secs": 25.0, "until": func() -> bool: return l.at == lv and l.state == "open"}, {"do": "shift", "to": Vector3(-5.15, y, 4.95), "yaw": PI, "secs": 1.9}, {"do": "turn", "yaw": 0.0}, {"do": "wait", "secs": 14.0, "until": func() -> bool: return l.at != lv or l.state in ["shut", "moving"]}])
	p.then([{"do": "call", "fn": func() -> void: P._body(p, false); p.leave_building()}])

## The last metres to a place on this floor
func _walk_in(p: Coworker, w: Dictionary) -> void:
	match w.what:
		"desk":
			var c: TowerChair = w.seat.chair; p.then([{"do": "walk", "to": func() -> Vector3: return _beside(w.desk, 0)[0]}, {"do": "wait", "secs": 9.0, "until": func() -> bool: return not c.occupied}]); p.then(P._sit_down(w.desk, p))
		"ops" when w.has("seat"): p.then(P._sit_down(OPS, p))
		"break", "workshop" when w.has("seat") and not w.seat.is_empty(): p.then([{"do": "walk", "to": w.stand}, {"do": "turn", "yaw": w.yaw}, {"do": "sit", "seat": w.seat}])
		"find": p.then([{"do": "walk", "to": func() -> Vector3: return _near_boss(w.lv)}, {"do": "turn", "to": P._cam}])
		_: p.then([{"do": "walk", "to": w.stand}, {"do": "turn", "yaw": w.yaw}])
	p.then([{"do": "call", "fn": func() -> void: _there(p.id)}])

func _there(id: String) -> void:
	arrived_at[id] = b.time; if want[id].what == "find" and BossAround.it != null and People.level_of(P.all[id].at) == P._room: BossAround.it.found(id)

## Straight to where he belongs: nobody was looking, or the evening has just been loaded
func _put(id: String, p: Coworker, w: Dictionary) -> void:
	P._body(p, false); if p.state != Coworker.AWAY: p.leave_building()
	p.desk = &""; if w.what == "out": return
	var x: Dictionary = b.staff.p[id]; if _left(x) > 1.0 and floor_of(str(x.from)) != &"out" or x.state == "way" and x.way_s > 0.0 and _left(x) > 1.0: return          # still on the way: he comes when it is time
	if w.get("seat", {}).get("chair") != null and not w.seat.chair.occupied:
		p.put_in(w.seat); if w.what == "desk": P._mug(w.desk, p)
	else: p.place(w.stand, w.yaw)
	if w.what == "machine" and p.role == "technician" and not p.props.has("toolbox"): p._carry("toolbox", 1, true)
	P._body(p, true); _there(id)
	if x.state == "work" and w.what == "machine" and w.how == "kneel": p._knelt = true; p._kneel = 1.0; p._plant(); _box_down(p); p._snap()
func _box_down(p: Coworker) -> void: if p.props.has("toolbox"): p.props.toolbox.set_meta("hand", -1); p.props.toolbox.set_meta("spot", _box_at(p))
func _box_at(p: Coworker) -> Vector3: return p.at + p.right() * 0.46 + p.fwd() * 0.12 + Vector3(0, 0.276, 0)

## Brings those who are between the floors to their place at the right time, and lets those go who are out of sight
func _go_on(id: String, p: Coworker, x: Dictionary, w: Dictionary) -> void:
	if p.state == Coworker.AWAY:
		if w.lv == &"out" or w.what == "desk" and p.plan.size() > 0: return
		var left := _left(x)
		if not _boss_near(w.lv):
			if left <= 0.0: _place(id, w); _put(id, p, w)
			return
		if left > lead(p, w): return
		_enter(p, w, left); return
	var here := People.level_of(p.at); if _same(here, w.lv): return
	_quiet[id] = 0.0 if P._seen.get(id, false) or not p.seat.is_empty() else float(_quiet.get(id, 0.0)) + 0.12
	if _quiet[id] > 0.8: P._body(p, false); p.leave_building()

var _lead := {}
## s from the door of the lift to the place, for somebody whom one may meet on the way
func lead(p: Coworker, w: Dictionary) -> float:
	var k: String = p.id + str(w.key); if _lead.has(k): return _lead[k]
	var y: float = TowerFloors.FLOOR[&"11" if w.lv == &"12" else w.lv]; var ways := P.ways if w.lv in IN_CAB else P._map(w.lv); var l := ways.way(Vector3(-5.15, y, 3.35), w.stand); var s := 3.6
	for i in l.size() - 1: s += l[i].distance_to(l[i + 1]) / (Coworker.STAIRS if P.tread((l[i] + l[i + 1]) * 0.5).x < 1e8 else Coworker.WALK) / (1.0 - 0.22 * p.tired)
	if _lead.size() > 40: _lead.clear()
	_lead[k] = s; return s

func _enter(p: Coworker, w: Dictionary, left: float) -> void:
	if w.what == "machine" and p.role == "technician" and not p.props.has("toolbox"): p._carry("toolbox", 1, true)
	p.plan.clear(); p._step = {}; var late := lead(p, w) - left; var low: bool = w.lv == &"12" and P._cam.y > 50.6
	if low and late > 2.0:                                           # one sees only the top of the stairs from up here: he is as far up as he must be
		var ways := P.ways.way(Vector3(-5.15, 45.5, 3.35), w.stand); var q := Vector3(-3.3, 45.5, 3.35)
		for i in ways.size(): if ways[i].y < 47.9 and late > 0.0: q = ways[i]; late -= 2.2
		p.place(q, PI * 0.5); P._body(p, true)
	else: P._arrive(p, w.lv)
	_walk_in(p, w)

# ================================================================== what somebody does where he is (people.gd asks when he has nothing to do)
func think(p: Coworker) -> bool:
	var w: Dictionary = want.get(p.id, {}); if w.is_empty() or b == null: return false
	var x: Dictionary = b.staff.p.get(p.id, {}); if x.is_empty(): return false
	if w.what == "desk" and p.state == Coworker.SIT and p.desk != &"": return false              # keys, screens, a look at the planes: people.gd
	if w.what == "ops" and p.state == Coworker.SIT: return false
	match w.what:
		"machine": _at_machine(p, x, w)
		"beside":
			var o := People.at(w.desk); p.eyes_on([[w.look, 3.0], [P.plane_for.bind(p), 1.2 if w.lv == &"12" else 0.2]] + ([[o.eyes(), 1.0]] if o != null else []))
			p.act = "stand"; p.act_t = p.rnd(6.0, 13.0); p._idle_hands(0.0, true)
			if x.state == "work" and p.rnd(0, 1) < 0.35: p.hand(1, "point", 0.6, w.look + Vector3(p.rnd(-0.3, 0.3), 0, 0)); p.act_t = 2.6
		"break": _resting(p, x, w)
		"workshop": _pottering(p, w)
		_: p.act = "stand"; p.act_t = p.rnd(6.0, 14.0); p._enter_act(w.get("look", Vector3.INF))
	return true

func _at_machine(p: Coworker, x: Dictionary, w: Dictionary) -> void:
	var on: bool = x.state == "work"; var box: bool = p.props.has("toolbox") and p.props.toolbox.get_meta("hand", 1) == 1
	if on and w.how == "kneel" and not p._knelt:
		p.then([{"do": "kneel"}]); if box: p.then([{"do": "down", "at": _box_at(p)}])
	elif on and box:                                                 # the box goes on the floor first
		p.then([{"do": "kneel"}, {"do": "down", "at": _box_at(p)}, {"do": "getup"}])
	elif not on and p.props.has("toolbox") and not box:
		if not p._knelt: p.then([{"do": "kneel"}])
		p.then([{"do": "pick", "at": p.props.toolbox.get_meta("spot")}, {"do": "getup"}])
	elif not on and p._knelt: p.then([{"do": "getup"}])
	elif on: p.act = "fix"; p.act_t = p.rnd(9.0, 18.0); p._enter_act(w.look)
	else: p.act = "stand"; p.act_t = p.rnd(3.0, 6.0); p._enter_act(w.look)

## A break is a break: a mug, the sofa, the television, a word with the other one, a look out of the window
func _resting(p: Coworker, x: Dictionary, w: Dictionary) -> void:
	if p.state == Coworker.SIT:
		if not p.props.has("mug") and p.rnd(0, 1) < 0.5 and p._holding(1) == "": p._carry("mug", 1, true)
		var r := p.rnd(0, 1); var mate: Coworker = null
		for o: Coworker in P.all.values(): if o != p and o.state == Coworker.SIT and o.seat.get("kind", "") == "sofa" and P.level_of(o.at) == P.level_of(p.at): mate = o
		if p.props.has("mug") and r < 0.4: p.act = "drink"; p.act_t = p.rnd(8.0, 14.0)
		else: p.act = "lounge"; p.act_t = p.rnd(9.0, 20.0)
		p._enter_act(); if p.props.has("mug"): p.hand(1, "chest", 0.9)
		p.eyes_on([[p.eyes() + p.fwd() * 3.0 + Vector3(0, -0.4, 0), 2.0], [p.eyes() + p.fwd() * 3.0 + p.right() * 1.4, 1.0]] + ([[mate.eyes(), 2.4]] if mate != null else []))
		if mate != null and P.near(p) < 9.0 and p.rnd(0, 1) < 0.10 and p.speaking <= 0.0 and mate.speaking <= 0.0: P._chat(p, mate)
	elif w.get("seat", {}).is_empty() or p.rnd(0, 1) < 0.25: p.act = "stand"; p.act_t = p.rnd(7.0, 15.0); p._enter_act(w.get("look", Vector3.INF))
	elif not w.seat.chair.occupied: p.then([{"do": "walk", "to": w.stand}, {"do": "turn", "yaw": w.yaw}, {"do": "sit", "seat": w.seat}])
	else: w.seat = _free_seat(p.id); p.act = "stand"; p.act_t = 5.0

func _pottering(p: Coworker, w: Dictionary) -> void:
	if p.state == Coworker.SIT: p.act = "lounge"; p.act_t = p.rnd(9.0, 20.0); p._enter_act(); return
	p.act = "fix"; p.act_t = p.rnd(9.0, 20.0); p._enter_act(w.look + Vector3(0, -0.05, 0))

# ================================================================== talking, taking a chair, the loudspeaker (people.gd asks)
func words(p: Coworker) -> String:
	if p.desk == &"BOSS": return "Take over from %s" % p.short()
	return BossAround.it.words_for(p) if BossAround.it != null else "Talk to %s" % p.short()
func used(p: Coworker) -> void:
	if p.desk == &"BOSS" and Game.player != null: Game.player.sit(P.tower.chairs[&"BOSS"]); return
	if BossAround.it != null: BossAround.it.talk_to(p.id)
## Somebody was moved without an order of the brain: he is sent once more
func redo(id: String) -> void: if want.has(id): want[id].key = ""
func listen() -> void:
	for p: Coworker in P.all.values():
		if p.state == Coworker.AWAY or not p.is_free() or p._knelt: continue
		p.act = "listen"; p.act_t = p.rnd(3.0, 5.5); var up := p.eyes() + p.fwd() * 1.4 + Vector3(p.rnd(-0.4, 0.4), 1.1, 0); p.follow(func() -> Vector3: return up, p.rnd(2.0, 4.0))

## He has sat down at a station by himself and goes away from it: its person takes it back
func watch_desks(d: float) -> void:
	for s: String in b.holding.duplicate():
		if not b.staff.seat.has(s) or BossTakeover.stay.has(s) or BossTakeover.place.get("station", "") == s or BossAround.it != null and BossAround.it._chair == StringName(s): _away.erase(s); continue
		var o: Vector3 = P._desk_at(StringName(s)).origin; var off: bool = Game.player.seated != P.tower.chairs[StringName(s)] and (Vector2(P._cam.x - o.x, P._cam.z - o.z).length() > 2.3 or absf(P._cam.y - o.y) > 3.0)
		_away[s] = float(_away.get(s, 0.0)) + d if off else 0.0; if _away[s] < 2.5: continue
		_away.erase(s); b.give_back(s); if Game.active_position == StringName(s): for q: StringName in [&"TWR", &"GND", &"DEL", &"APP"]: if Game.is_player(q): Game.set_active_position(q); break

## One of the reserve goes and looks for the boss. False when nobody is free for it
func fetch() -> bool:
	var lv := P._room; if lv in [&"12", &"out"]: return false
	for id: String in ["elif", "jonas", "extra_controller"]:
		var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or not P.all.has(id) or x.state != "free" or x.desk != "" or not x.task.is_empty() or not x.queue.is_empty() or x.then.is_valid(): continue
		if floor_of(x.place) == lv and lv == &"8": BossAround.it.found(id); return true
		x.looks_for = true; b.staff.go(id, "level:" + String(lv), func() -> void: x.since = b.time + 40.0, "looks for you"); return true
	return false
