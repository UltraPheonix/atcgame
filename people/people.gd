class_name People
extends Node3D
## The co-workers: who is in the tower, where they sit, walk and stand, and how a desk changes hands. Module "people" of core/main.gd.
##
##   People.at(&"GND")                              the Coworker at a desk (or on the way to it), null when nobody has it
##   People.get_person("walter")                    by id: walter ingrid samuel noor (controllers), helena (duty officer), olav bea (technicians)
##   People.send(who, place, job, on_arrival)       somebody goes somewhere and does something there. place: "desk:GND" "coffee" "bench" "window" "board" "power" "racks"
##                                                  "level:10" "ops" "break" "workshop" "out", or a Vector3 in tower space. job: "" | "check" | "repair" | "talk" | "bring" | "look"
##   People.say(who, text)                          says it: mouth, voice when there is one, subtitle when the player is near enough to hear it
##   People.release(who)                            back to the usual day
##   person.busy, person.tired (0..1), person.job, person.where()
## Somebody who is sent away stays there until the next order or release(). who: id, desk or Coworker.

const DESK_OWNER := {&"TWR": "walter", &"APP": "ingrid", &"GND": "samuel", &"DEL": "noor", &"RAMP": "helena", &"SYS": "bea"}
const ROLES := {"walter": "controller", "ingrid": "controller", "samuel": "controller", "noor": "controller", "helena": "duty", "bea": "technician", "olav": "technician"}
const HOME := {"walter": &"TWR", "ingrid": &"APP", "samuel": &"GND", "noor": &"DEL", "helena": &"RAMP", "bea": &"SYS", "olav": &""}
const WORKED: Array[StringName] = [&"DEL", &"GND", &"TWR", &"APP"]           ## desks with a frequency: the player can take them
## Each desk against its chair place: keyboard, trackball and mug across, how far away they are, height, front edge (measures of tools/make_tower.py and make_interior.py)
const DESK := {
	&"GND": [-0.18, 0.15, 0.44, -0.80, 0.68, -0.67], &"TWR": [-0.32, 0.01, 0.29, -0.80, 0.68, -0.67], &"DEL": [-0.25, 0.10, 0.38, -0.80, 0.68, -0.67], &"RAMP": [-0.06, 0.30, 0.52, -0.80, 0.68, -0.67],
	&"BOSS": [0.0, 0.245, 0.0, -0.57, 0.727, -0.45],          # only the manager of a company sits there (boss/desk_places.gd: keyboard, trackpad, the edge in front of them). A cup has no room on it
	&"MON_FIELD": [-0.02, 0.32, 0.54, -0.81, 0.74, -0.62], &"APP": [-0.05, 0.34, 0.60, -0.75, 0.72, -0.60], &"FLOW": [0.0, 0.34, 0.62, -0.86, 0.74, -0.66], &"SYS": [0.0, 0.34, 0.62, -0.86, 0.74, -0.66],
}
const OUT := 0.14                            ## m behind its desk place: the chair pushed back far enough to stand up
const SCREENS := {
	&"GND": [["work_gnd", 5.0], ["talk_gnd", 1.6], ["voice_gnd", 0.4]], &"TWR": [["work_twr", 4.6], ["talk_twr", 1.6], ["voice_twr", 0.4]], &"DEL": [["work_del", 3.6], ["talk_del", 1.6], ["voice_del", 0.4], ["atis", 0.5]],
	&"APP": [["work_app", 6.0], ["talk_app", 1.4], ["big_air", 0.8]], &"RAMP": [["ramp_map", 2.0], ["ramp_list", 2.0], ["ramp_cctv", 1.4]], &"SYS": [["sys_power", 2.0], ["sys_net", 2.0], ["sys_log", 1.2]], &"FLOW": [["flow", 2.0], ["flow_field", 1.4], ["flow_wx", 1.4]],
}
const TOUCH := {&"GND": "talk_gnd", &"TWR": "talk_twr", &"DEL": "talk_del", &"RAMP": "ramp_map", &"APP": "work_app", &"SYS": "sys_power", &"FLOW": "flow"}
const MUGS := {"walter": Color(0.16, 0.24, 0.30), "ingrid": Color(0.80, 0.78, 0.72), "samuel": Color(0.62, 0.22, 0.14), "noor": Color(0.85, 0.66, 0.26), "helena": Color(0.88, 0.88, 0.86), "olav": Color(0.10, 0.10, 0.11), "bea": Color(0.30, 0.46, 0.42), "elif": Color(0.36, 0.16, 0.20), "jonas": Color(0.74, 0.78, 0.80), "liaison": Color(0.90, 0.86, 0.78)}
## Small talk, one line each. Nobody jokes while there is an emergency.
const TALK := [["Long day?", "Ask me again at six."], ["Is there still coffee?", "I just made some."], ["The wind is turning, I think.", "It said so this morning."], ["Did you sleep?", "A little."], ["That one climbed nicely.", "Empty, I guess."], ["Busy hour coming up.", "I saw the list."],
	["The heating is loud again.", "Olav knows about it."], ["You take the late break?", "If you do not mind."], ["Quiet on your side?", "For now."], ["Nice light out there.", "It never gets old."]]

## The top room, the stairs and the radar room as one plan: name -> [height, where, how far down one feels]
const CAB := {"cab": [50.0, Rect2(-7, -7, 14, 14)], "stairs": [50.0, Rect2(-1.5, 2.95, 4.4, 1.05), 4.4], "lower": [47.4, Rect2(-4.6, 2.95, 3.2, 1.05), 2.2], "radar": [45.5, Rect2(-7, -7, 14, 14)]}

static var it: People
static var boss: RefCounted = null           ## boss/around/crew.gd on an evening with a boss: then the brain says who is where, and here they only walk, sit and talk

var tower: Node3D
var all := {}                                ## id -> Coworker
var ways: PeopleWays
var mugs := {}                               ## desk -> MeshInstance3D
var borrowed := {}                           ## desk -> person: the player took it over from the chair and gives it back by walking away
var open := false                            ## somebody works in the tower
var spent_us := 0.0                          ## us for all of them in the last second's average frame
var frame_us := 0                            ## us in the last frame
var _root := Node.new()
var _touch := {}                             ## person id -> Interactable
var _solid := {}                             ## person id -> StaticBody3D
var _acc := {}
var _away_t := {}
var _plane := {}                             ## desk -> aircraft id somebody just talked about
var _alarm_t := 0.0
var _frame := 0
var _next_talk := 20.0
var _taking := &""
var _sit_next := {}             ## a chair that has been given up for the player: he sits once its person has stepped clear of it
var _light_t := 0.0
var _voice := {}                             ## person id -> AudioStreamPlayer3D
var _wait_voice := []
var _floors := {}                            ## level -> PeopleWays
var _ask: Array[PeopleWays] = []             ## plans somebody waits for before he sets off, see can_walk()
var _cam := Vector3.ZERO                     ## the player's eyes in tower space
var _cam_f := Vector3.FORWARD
var _room := &"cab"
var _seen := {}

func _ready() -> void:
	it = self; name = "People"; tower = Game.tower; add_child(_root)
	if tower == null: set_process(false); return
	Bus.shift_started.connect(func(_c): begin()); Bus.staffing_changed.connect(_staffing); Bus.transmission_started.connect(_on_air); Bus.emergency_started.connect(func(ac, _k): _alarm(ac)); Bus.crash.connect(func(a, _b, _p): _alarm(a))
	Bus.game_state_changed.connect(func(s): if s == Game.State.MENU: clear())
	ways = PeopleWays.new(tower, CAB)

func _exit_tree() -> void: if it == self: it = null

# ------------------------------------------------------------------ public
static func at(desk: StringName) -> Coworker:
	if it == null: return null
	for p: Coworker in it.all.values(): if p.desk == desk and p.state != Coworker.AWAY: return p
	return null
static func get_person(id: String) -> Coworker: return it.all.get(id) if it != null else null
static func find(who: Variant) -> Coworker: return who if who is Coworker else (get_person(str(who)) if it != null and it.all.has(str(who)) else at(StringName(str(who))))

static func say(who: Variant, text: String) -> void:
	var p := find(who); if p != null and p.state != Coworker.AWAY: p.say(text)

static func send(who: Variant, place: Variant, job := "", on_arrival := Callable()) -> bool:
	var p := find(who); return it._send(p, place, job, on_arrival) if p != null else false

static func release(who: Variant) -> void:
	var p := find(who); if p != null: it._release(p)

## Where the player stands to talk to somebody at an occupied desk, instead of inside that person (used by tower/player.gd).
static func beside(desk: StringName, t: Transform3D) -> Transform3D:
	var p := at(desk); if p == null or p.seat.is_empty(): return t
	var b := Basis(Vector3.UP, p.yaw); var o: Vector3 = it.tower.to_global(p.seat.at + b * Vector3(0.62 if desk != &"TWR" else -0.62, 0, 0.62)); var to := Transform3D(t.basis, Vector3(o.x, t.origin.y, o.z)); return to
## Somebody sits down in this chair: whoever is in it gets up at once (used by tower/player.gd).
static func make_room(chair: Node3D) -> void:
	if it == null: return
	for p: Coworker in it.all.values():
		if p.seat.get("chair") == chair and p.state != Coworker.AWAY:
			var s: Dictionary = p.seat; var d: StringName = p.desk; it._body(p, false); chair.leave(true); p.place(it._side(s, p), p.yaw); p.desk = d; it.borrowed[d] = p; p.then([{"do": "turn", "to": s.at}])
			if boss != null: p.desk = &""; it.borrowed.erase(d); boss.redo(p.id)
			else: it._stand_by(p)

# ------------------------------------------------------------------ the shift
func begin() -> void:
	clear()
	if tower == null: return
	if all.is_empty(): for id: String in ROLES: if PeopleLook.ready_to_use(id): make(id, ROLES[id])
	open = Startup.it == null or not Startup.it.quiet()
	if open: _all_here()
	elif not Startup.it.opened.is_connected(_opened): Startup.it.opened.connect(_opened)      # asked here and not in _ready: the consoles come to life after the people

func clear() -> void:
	open = false; _todo.clear(); _ask.clear(); _wait_voice.clear(); borrowed.clear(); _away_t.clear(); _taking = &""; _sit_next = {}; _next_talk = randf_range(15.0, 40.0)
	for p: Coworker in all.values(): p.desk = &""; p.job = ""; p.cross = 0.0; p.grin = 0.0; for k: String in p.props.keys(): p._carry(k, 1, false)
	for p: Coworker in all.values(): p.set_meta("order", {}); p.set_meta("chat", 0); _body(p, false); p.leave_building(); p.tired = randf_range(0.05, 0.3)
	for m: Node in mugs.values(): m.queue_free()
	mugs.clear()

## One more than the seven of every day, and gone again when the evening with the boss is over
func unmake(id: String) -> void:
	var p: Coworker = all.get(id); if p == null: return
	p.leave_building(); all.erase(id); for w: Array in _wait_voice.duplicate(): if w[0] == p: _wait_voice.erase(w)
	for d: Dictionary in [_touch, _solid, _acc, _voice, _seen]: d.erase(id)
	for d in mugs.keys(): if DESK_OWNER.get(d, "") == id: mugs[d].queue_free(); mugs.erase(d)
	_todo.clear(); p.queue_free()
func make(id: String, role: String) -> void:
	var p := Coworker.new(); _root.add_child(p); p.who = {}; p.setup(self, id, role); p.who = p.who.duplicate(); p.who["mug"] = MUGS.get(id, Color(0.72, 0.70, 0.66)); all[id] = p; _acc[id] = randf() * 0.03; p.set_meta("order", {})
	var i := Interactable.new(""); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(0.46, 1.25, 0.42); c.shape = b; c.position.y = 0.75; i.add_child(c); p.add_child(i); i.used.connect(func(_pl): _used(p)); i.enabled = false; i.collision_layer = 0; _touch[id] = i
	var s := StaticBody3D.new(); s.collision_layer = 0; s.collision_mask = 0; var cs := CollisionShape3D.new(); var cy := CylinderShape3D.new(); cy.radius = 0.21; cy.height = 1.5; cs.shape = cy; cs.position.y = 0.85; s.add_child(cs); p.add_child(s); _solid[id] = s

func _all_here() -> void:
	for id: String in all:
		if not HOME.has(id): continue                                     # the ones of the evening with a boss: boss/around/crew.gd
		var p: Coworker = all[id]; var h: StringName = HOME[id]
		if h != &"" and _wanted(h) and tower.chairs.has(h): p.put_in(seat_of(h, p)); _mug(h, p); _body(p, true)
		else: var q := _idle_place(p, true); p.place(q[0], q[1]); p.desk = &""; _body(p, true)

func _opened() -> void:
	if open or Game.state != Game.State.SHIFT: return
	open = true; var wait := 3.0
	for id: String in all:         # they come up one after the other, as people do in the morning
		var p: Coworker = all[id]; wait += randf_range(5.0, 11.0); p.then([{"do": "gone", "secs": wait, "fn": _arrive.bind(&"11")}]); p._begin(); _go_home(p, false)

## Is it a desk the computer works?
func _wanted(d: StringName) -> bool: return not Game.is_player(d) if WORKED.has(d) else true

func _staffing() -> void:
	if not open or boss != null: return
	for d in WORKED:
		var p: Coworker = all.get(DESK_OWNER[d]); if p == null: continue
		if d == _taking: continue
		if _wanted(d):
			borrowed.erase(d)
			if p.desk != d and p.get_meta("order", {}).is_empty(): _go_home(p)
		elif p.desk == d and not borrowed.has(d): _give_up(p)

# ------------------------------------------------------------------ desks
func _desk_at(d: StringName) -> Transform3D: return tower.chairs[d]._desk

## How a person sits at a desk: near enough that the hands lie on the keyboard with bent elbows.
func seat_of(d: StringName, p: Coworker) -> Dictionary:
	var t := _desk_at(d); var k: Array = DESK[d]; var m := p.body.m; var x: float = (k[0] + k[1]) * 0.5 - 0.03; var z: float = maxf(k[3] + 0.155 * m + 0.285 * m, k[5] + 0.235); var yaw := atan2(t.basis.z.x, t.basis.z.z); var h: float = k[4]
	return {"kind": "chair", "chair": tower.chairs[d], "desk": d, "yaw": yaw, "height": 0.50, "at": t * Vector3(x, 0, z), "out": t * Vector3(x, 0, OUT), "stand": t * Vector3(x, 0, OUT - 0.34 * m), "keys": t * Vector3(k[0], h + 0.024, k[3]), "ball": t * Vector3(k[1], h + 0.03, k[3] + 0.01), "edge": t * Vector3(x, h, k[5]), "mug": t * Vector3(k[2], h + 0.004, k[3] + 0.04)}

func bench(i: int) -> Dictionary:
	var a := deg_to_rad(225.0); var dir := Vector3(sin(a), 0, -cos(a)); var rt := Vector3(cos(a), 0, sin(a)); var o: Vector3 = rt * float([-1.15, -0.45][i]); return {"kind": "bench", "yaw": atan2(dir.x, dir.z), "height": 0.41, "at": o + dir * 6.62 + Vector3(0, 50.0, 0), "stand": o + dir * 6.07 + Vector3(0, 50.0, 0), "n": i}

func _side(s: Dictionary, p: Coworker, sx := 0.0) -> Vector3:
	var b := Basis(Vector3.UP, s.yaw)
	if sx == 0.0:
		var pl := _cam; var l: Vector3 = s.out + b * Vector3(-0.68, 0, -0.18); var r: Vector3 = s.out + b * Vector3(0.68, 0, -0.18); sx = -1.0 if l.distance_to(pl) > r.distance_to(pl) else 1.0
		var goes: float = boss.side_of(p.id) if boss != null else 0.0; if goes != 0.0: sx = goes          # up on the side where he will stand, not round behind you
		if ways.ready and not ways.room(s.out + b * Vector3(sx * 0.68, 0, -0.18)): sx = -sx
	return s.out + b * Vector3(sx * 0.68, 0, -0.18)

## The steps from the chair to a place beside it.
func _get_up(p: Coworker) -> Array:
	var s: Dictionary = p.seat
	if s.is_empty(): return ([{"do": "pick", "at": p.props.toolbox.get_meta("spot")}] if p.props.has("toolbox") and p.props.toolbox.get_meta("hand", 1) == -1 else []) + [{"do": "getup"}] if p._knelt else []
	if p._holding(1) == "mug" and s.get("kind", "") != "chair": p._carry("mug", 1, false)
	if s.get("chair") == null or s.get("kind", "") == "sofa": return [{"do": "rise"}]
	if p._holding(1) == "mug": p._carry("mug", 1, false); put_mug(p)
	var side := _side(s, p); return [{"do": "roll", "to": s.out, "yaw": s.yaw, "secs": 1.35}, {"do": "rise"}, {"do": "shift", "to": side, "yaw": s.yaw + (0.9 if side.distance_to(s.out + Basis(Vector3.UP, s.yaw) * Vector3(0.68, 0, -0.18)) < 0.1 else -0.9) * -1.0}]

func _sit_down(d: StringName, p: Coworker) -> Array:
	var s := seat_of(d, p); var side: Vector3 = _side(s, p); return [{"do": "walk", "to": side}, {"do": "pull", "seat": s}, {"do": "shift", "to": s.stand, "yaw": s.yaw}, {"do": "sit", "seat": s}, {"do": "roll", "to": s.at, "yaw": s.yaw, "secs": 1.3, "after": func(): _mug(d, p); p.act = ""}]

func _go_home(p: Coworker, now := true) -> void:
	var h: StringName = HOME[p.id]
	if h == &"" or not _wanted(h): return
	if now: p.stop(); if not p.seat.is_empty(): p.then(_get_up(p))
	p.desk = h; p.job = ""; p.then(_sit_down(h, p))

func _give_up(p: Coworker) -> void:
	p.stop(); p.then(_get_up(p)); p.desk = &""; _stand_by(p)

## Off duty for the moment: somewhere near, not in the way.
func _stand_by(p: Coworker) -> void:
	var q := _idle_place(p); p.job = "Has a break"; p.then([{"do": "walk", "to": q[0]}, {"do": "turn", "yaw": q[1]}, {"do": "act", "act": "stand", "secs": p.rnd(12.0, 30.0), "at": q[2]}])

func _mug(d: StringName, p: Coworker) -> void:
	if mugs.has(d) or DESK[d][2] == 0.0: return
	var m := PeopleProps.mug(p.who.mug); m.set_instance_shader_parameter("level", light_at(p.at)); m.set_instance_shader_parameter("window", window_at(p.at)); m.set_instance_shader_parameter("lamp", Vector3(0, -1, 0)); _root.add_child(m); mugs[d] = m; _set_mug(d, p)
func _set_mug(d: StringName, p: Coworker) -> void: m_place(mugs[d], p.seat.get("mug", seat_of(d, p).mug), p.yaw)
func m_place(m: MeshInstance3D, q: Vector3, yaw: float) -> void: var b := Basis(Vector3.UP, yaw + 0.9); m.global_transform = tower.global_transform * Transform3D(b, q + b * Vector3(0.066, 0.048, 0)); m.visible = true; _tint = -1
## Ends what the hands are at (tests).
func act_free(p: Coworker) -> void: p.stop(); p.act = "scan"; p.act_t = 6.0; p._enter_act()
func take_mug(p: Coworker) -> void: if mugs.has(p.desk): mugs[p.desk].visible = false
func put_mug(p: Coworker) -> void: if mugs.has(p.desk): _set_mug(p.desk, p)

# ------------------------------------------------------------------ taking a desk over, and giving it back
func _words(p: Coworker) -> String:
	if boss != null: return boss.words(p)
	if p.state == Coworker.SIT and WORKED.has(p.desk) and p.is_free() and Game.state == Game.State.SHIFT: return "Take over from %s" % p.short()
	return "Talk to %s" % p.short()

func _used(p: Coworker) -> void:
	if boss != null: boss.used(p)
	elif p.state == Coworker.SIT and WORKED.has(p.desk) and p.is_free() and not Game.is_player(p.desk): take_over(p.desk)
	elif p.speaking <= 0.0: p.watch(_cam, 5.0); p.say(_answer(p))

## The player asks for this desk: a short handover, the person gets up and steps aside, the player sits down.
func take_over(d: StringName) -> void:
	var p := at(d); if p == null or _taking != &"": return
	_taking = d; p.stop(); p._step = {}; p.act = ""; p.watch(_cam, 6.0); p.say(handover(d)); var s: Dictionary = p.seat; p.hand(0, "rest", 0.4); p.hand(1, "talk", 0.5)
	p.then([{"do": "wait", "secs": minf(p.speaking * 0.45, 2.6)}]); p.then(_get_up(p)); p.then([{"do": "call", "fn": func(): _hand_over(d, p, s)}])

func _hand_over(d: StringName, p: Coworker, s: Dictionary) -> void:
	_taking = &""; borrowed[d] = p; _away_t[d] = 0.0; Game.set_staffing(d, "PLAYER"); Game.set_active_position(d); var pl: Node3D = Game.player
	if pl != null and pl.seated == null: _sit_next = {"chair": s.chair, "at": s.at, "t": 0.0}
	p.desk = &""; p.watch(_cam, 3.0); p.then([{"do": "wait", "secs": 0.3}]); _stand_by(p)

## Has everybody stepped clear of this chair? Before that nobody sits down in it: his jacket would fill the whole view.
func clear_of(at_: Vector3, far := 0.85) -> bool:
	for p: Coworker in all.values(): if p.state != Coworker.AWAY and absf(p.at.y - at_.y) < 1.2 and Vector2(p.at.x - at_.x, p.at.z - at_.z).length() < far: return false
	return true
func _sit_when_clear(d: float) -> void:
	if _sit_next.is_empty(): return
	_sit_next.t += d; var pl: Node3D = Game.player; var c: TowerChair = _sit_next.chair
	if pl == null or pl.seated != null or not is_instance_valid(c) or c.occupied or _sit_next.t > 9.0: _sit_next = {}; return
	if not clear_of(_sit_next.at) and _sit_next.t < 5.0: return
	if _cam.distance_to(_sit_next.at + Vector3(0, 1.6, 0)) < 2.8: pl.sit(c)
	_sit_next = {}

## A colleague's few words before the chair changes hands: danger first, then who waits, then how much there is.
static func handover(d: StringName) -> String:
	var o: PackedStringArray = []; var l := PanelCommon.briefing(d)
	for t in l: if t.contains("emergency") or t.contains("is closed"): o.append(t)
	for t in l: if o.size() < 2 and (t.contains("waited longest") or t.contains("on final")): o.append(t)
	if o.size() < 2 and not l.is_empty(): for t in l: if t.contains("on the frequency"): o.insert(0, t); break
	o = o.slice(0, 2); o.append(["Your desk.", "It is yours.", "You have it."][randi() % 3]); return " ".join(o)

func _give_back(d: StringName) -> void:
	var p: Coworker = borrowed[d]; borrowed.erase(d); var n := PanelCommon.handled(d).size(); var c := PanelCommon.callers(d).size()
	Game.set_staffing(d, "AI"); p.say("I have it again. %s" % ("%d planes, %s." % [n, "nobody is waiting" if c == 0 else "%d waiting" % c] if n > 0 else "Nobody on the frequency."))
	if Game.active_position == d: for q in [&"TWR", &"GND", &"DEL", &"APP"]: if Game.is_player(q): Game.set_active_position(q); break

func _answer(p: Coworker) -> String:
	if p.get_meta("order", {}).get("job", "") != "" and p.job != "": return p.job + "."
	if WORKED.has(p.desk): var l := PanelCommon.briefing(p.desk); return "It is %s. %s" % [PanelCommon.load_word(PanelCommon.workload(p.desk)), l[0] if not l.is_empty() else ""]
	if p.tired > 0.65: return "I need a break soon."
	match p.role:
		"technician": return ["All machines run. I will tell you when one does not.", "I make my round. Nothing to worry about.", "I heard a fan earlier. It is fine now."][randi() % 3]
		"duty": var late := Sim.aircraft.filter(func(a): return a.request != &"" and Sim.time - a.request_time > 90.0).size(); return "%d planes wait longer than they should." % late if late > 1 else "The day goes to plan so far."
	return ["I stretch my legs. Call me when you need me.", "You have my desk. Take your time.", "Nice view from here, is it not?"][randi() % 3]

# ------------------------------------------------------------------ orders
func _release(p: Coworker) -> void:
	p.set_meta("order", {}); p.job = ""
	if p.props.has("toolbox"): p.then([{"do": "put", "prop": "toolbox"}])
	if HOME[p.id] != &"" and _wanted(HOME[p.id]): _go_home(p)
	else: p.stop()

func _send(p: Coworker, place: Variant, job: String, cb: Callable) -> bool:
	if not open: return false
	p.stop(); var s := []
	if not p.seat.is_empty(): s.append_array(_get_up(p))
	var d := p.desk; p.desk = &""; p.set_meta("order", {"place": place, "job": job, "left": d}); p.job = {"check": "Checks something", "repair": "Repairs something", "talk": "Talks to somebody", "bring": "Brings something", "look": "Has a look"}.get(job, "Is on the way")
	if job in ["check", "repair"] and not p.props.has("toolbox") and p.role == "technician": s.append({"do": "take", "prop": "toolbox", "hand": 1})
	p.then(s); var lv: StringName = _level_of(place); var here := level_of(p.at) if p.state != Coworker.AWAY else &"out"
	if lv != here: _travel(p, lv)
	var done := func(): if cb.is_valid(): cb.call(p) if cb.get_argument_count() > 0 else cb.call()
	if lv == &"out": p.then([{"do": "call", "fn": done}]); return true
	var spot := _place(p, place, lv); p.then([{"do": "walk", "to": spot[0]}, {"do": "turn", "yaw": spot[1]}, {"do": "call", "fn": done}])
	match job:
		"check", "look", "bring": p.then([{"do": "act", "act": "stand", "secs": 9.0, "at": spot[2]}])
		"repair": p.then([{"do": "put", "prop": "toolbox"}, {"do": "act", "act": "work", "secs": 1e6, "at": spot[2]}])
		"talk": p.then([{"do": "act", "act": "talk", "secs": 8.0}])
	return true

static func _level_of(place: Variant) -> StringName:
	if place is Vector3: return level_of(place)
	var s := String(place)
	if s.begins_with("level:"): return StringName(s.substr(6))
	return {"ops": &"9", "break": &"8", "workshop": &"B", "plant": &"B", "servers": &"10", "out": &"out", "station": &"out", "terminal": &"out", "gate": &"out", "power": &"11", "racks": &"11", "desk:APP": &"11", "desk:SYS": &"11", "desk:FLOW": &"11"}.get(s, &"out" if s.begins_with("gate:") or s.begins_with("stand:") else &"12")

static func level_of(p: Vector3) -> StringName:
	return &"12" if p.y > 49.3 else (&"11" if p.y > 45.0 else (&"10" if p.y > 40.5 else (&"9" if p.y > 36.0 else (&"8" if p.y > 31.0 else (&"7" if p.y > 26.7 else &"B")))))

## [where to stand, which way to look, what to look at]
func _place(p: Coworker, place: Variant, lv: StringName) -> Array:
	var y: float = TowerFloors.FLOOR.get(lv, 50.0)
	if place is Vector3: return [place, p.yaw, (place as Vector3) + p.fwd() + Vector3(0, 1.2, 0)]
	var s := String(place)
	if s.begins_with("desk:") and tower.chairs.has(StringName(s.substr(5))): return _behind(StringName(s.substr(5)))
	match s:
		"coffee": return _look_at(Vector3(4.62, y, 3.78), Vector3(5.25, 51.0, 4.37))
		"board": return _look_at(Vector3(0.1, y, 1.95), Vector3(0.17, 51.4, 2.74))
		"window": var a := randf_range(1.2, 2.2); return _look_at(Vector3(sin(a) * 6.3, y, -cos(a) * 6.3), Vector3(sin(a) * 60.0, 45.0, -cos(a) * 60.0))
		"power": return _look_at(Vector3(5.6, y, 1.0), Vector3(6.84, 46.9, 1.08))
		"racks": return _look_at(Vector3(5.6, y, -0.6), Vector3(6.55, 46.7, -0.6))
	var c := Vector3(p.rnd(-2.5, 2.5), y, p.rnd(-1.0, 2.0)); return _look_at(c, c + Vector3(p.rnd(-1, 1), 1.1, -1.2))

static func _look_at(a: Vector3, b: Vector3) -> Array: return [a, atan2(a.x - b.x, a.z - b.z), b]
func _behind(d: StringName) -> Array:
	var t := _desk_at(d); var o := t * Vector3(-0.95, 0, 0.55) if d != &"TWR" else t * Vector3(0.95, 0, 0.55); return _look_at(o, t * Vector3(0, 1.2, -0.35))

func _idle_place(p: Coworker, first := false) -> Array:
	var l: Array = ["window", "window", "coffee", "board"] if p.role != "technician" else ["power", "racks", "power", "coffee", "window"]
	if first and p.role == "technician": l = ["racks"]
	for i in 6:
		var n: String = l[p._rng.randi() % l.size()]; var q := _place(p, n, _level_of(n)); var ok := true
		for o: Coworker in all.values(): if o != p and o.state != Coworker.AWAY and o.at.distance_to(q[0]) < 1.1: ok = false
		if ok: return q
	return _place(p, "window", &"12")

# ------------------------------------------------------------------ between the floors
## To another level: through the radar room into the lift, gone for as long as the journey takes, out of the lift again. Without electricity: the stairs.
func _travel(p: Coworker, lv: StringName) -> void:
	var from := level_of(p.at) if p.state != Coworker.AWAY else &"out"; var stairs: bool = tower.floors == null or tower.floors.lift == null or not TowerLift.live() or TowerLift.fire()
	if from in [&"12", &"11"] and lv in [&"12", &"11"]: return            # one flight of stairs, walked for real
	if from != &"out":
		var y: float = TowerFloors.FLOOR[&"11" if from == &"12" else from]; var door := Vector3(-3.6, y, 3.35) if stairs else Vector3(-5.15, y, 3.45); p.then([{"do": "walk", "to": door}])
		if not stairs:
			var l: TowerLift = tower.floors.lift; var here: StringName = &"11" if from == &"12" else from
			p.then([{"do": "turn", "yaw": PI}, {"do": "call", "fn": func(): l.call_to(here)}, {"do": "wait", "secs": 25.0, "until": func(): return l.at == here and l.state == "open"}, {"do": "call", "fn": func(): if not (l.at == here and l.state == "open"): p.set_meta("no_lift", true)},
				{"do": "shift", "to": Vector3(-5.15, y, 4.95), "yaw": PI, "secs": 1.9}, {"do": "turn", "yaw": 0.0}, {"do": "wait", "secs": 14.0, "until": func(): return l.at != here or l.state in ["shut", "moving"]}])
	if lv != &"out": _want(lv)                                         # known by the time he gets there
	var secs := 14.0 + 0.7 * absf(TowerFloors.FLOOR.get(from, -40.0) - TowerFloors.FLOOR.get(lv, -40.0)) if stairs else 7.0 + 0.12 * absf(TowerFloors.FLOOR.get(from, -40.0) - TowerFloors.FLOOR.get(lv, -40.0))
	if lv == &"out": p.then([{"do": "gone", "secs": 0.2, "fn": func(q: Coworker): q.visible = false; q.state = Coworker.AWAY}]); return
	p.then([{"do": "gone", "secs": secs, "fn": _arrive.bind(&"11" if lv == &"12" else lv)}])

## Appears at the lift of a level: out of the cabin when it is there, else round the corner from the stairs.
func _arrive(p: Coworker, lv: StringName) -> void:
	if lv == &"12": lv = &"11"                                        # the lift ends one floor below the top room, the rest are stairs
	var y: float = TowerFloors.FLOOR[lv]; var l: Variant = tower.floors.lift if tower.floors != null else null
	_want(lv)
	if l != null and TowerLift.live() and level_of(_cam) == lv:
		p.place_kept(Vector3(-5.15, y, 4.95), 0.0); l.call_to(lv); p.plan = [{"do": "wait", "secs": 20.0, "until": func(): return l.at == lv and l.state == "open"}, {"do": "shift", "to": Vector3(-5.15, y, 3.35), "yaw": 0.0, "secs": 1.9}] + p.plan
	else: p.place_kept(Vector3(-3.3, y, 3.35) if l != null else Vector3(-3.6, y, 3.35), PI * 0.5 if lv == &"11" else 0.0)
	_body(p, true)

func _plan_of(lv: StringName) -> PeopleWays: return ways if lv in [&"12", &"11"] else floor_map(lv)
## Somebody will walk there soon: this floor is felt out next, some of it in every picture
func _want(lv: StringName) -> void: var w := _plan_of(lv); if not w.ready and not w in _ask: _ask.append(w)
## May he set off, or is his floor still being felt out? All of it at once would hold up the picture for a fifth of a second, and nobody has asked for this walk: so he waits
func can_walk(p: Vector3) -> bool: var lv := level_of(p); _want(lv); return _plan_of(lv).ready
## The whole plan now, whatever it costs: for whoever cannot wait
func _map(lv: StringName) -> PeopleWays:
	var m := floor_map(lv); if not m.ready: m.work(1e9)
	return m
## The same, still to be felt out (work() does it bit by bit)
func floor_map(lv: StringName) -> PeopleWays:
	if not _floors.has(lv): _floors[lv] = PeopleWays.new(tower, {"floor": [float(TowerFloors.FLOOR[lv]), Rect2(-9, -8, 18, 16) if lv == &"B" else Rect2(-7, -7, 14, 14)]})
	return _floors[lv]

# ------------------------------------------------------------------ what a person asks for
func way(p: Coworker, to: Vector3) -> PackedVector3Array:
	var w := ways if level_of(p.at) in [&"12", &"11"] else _map(level_of(p.at)); if w == ways: w.work(1e9)
	var avoid := w.chairs()
	for o: Coworker in all.values(): if o != p and o.state == Coworker.STAND and o.path.is_empty(): avoid.append([o.at, 0.5])
	var r := w.way(p.at, to, avoid)
	return r if not r.is_empty() else w.way(p.at, to)

func around(p: Coworker) -> void:
	if p.path.is_empty() or Game.player == null: return
	var w := ways if level_of(p.at) in [&"12", &"11"] else _map(level_of(p.at)); var r := w.way(p.at, p.path[p.path.size() - 1], w.chairs() + [[tower.to_local(Game.player.global_position), 0.75]])
	if not r.is_empty(): p.go(r)

func in_the_way(p: Coworker, q: Vector3) -> bool:
	if Game.player != null: var f := tower.to_local(Game.player.global_position); if absf(f.y - q.y) < 0.9 and Vector2(f.x - q.x, f.z - q.z).length() < 0.52 and p._step.get("do", "") == "walk": return true
	for o: Coworker in all.values(): if o != p and o.state == Coworker.STAND and not o.path.is_empty() and o.id < p.id and absf(o.at.y - q.y) < 0.6 and Vector2(o.at.x - q.x, o.at.z - q.z).length() < 0.5: return true
	return false

func floor_y(p: Vector3, last: float) -> float:
	var o := tower.to_global(Vector3(p.x, last + 0.55, p.z)); var q := PhysicsRayQueryParameters3D.create(o, o - Vector3(0, 1.4, 0), 1); q.exclude = ways._skip; var h := get_world_3d().direct_space_state.intersect_ray(q)
	return last if h.is_empty() else tower.to_local(h.position).y

## The steps between cab and radar room as one sees them (their collider is a smooth ramp): middle of the tread, INF beside the stairs.
func tread(p: Vector3) -> Vector3:
	if p.z < 2.86 or p.z > 4.1 or p.x > 2.9 or p.x < -4.08 or p.y > 49.99 or p.y < 45.3: return Vector3(INF, 0, 0)
	var x := p.x; if x < -1.55 and p.y > 48.6: return Vector3(INF, 0, 0)
	if x > 0.04: var i := floorf((2.9 - x) / 0.26); return Vector3(2.9 - (i + 0.5) * 0.26, 50.0 - 0.18 * (i + 1.0), p.z)
	if x > -0.96: return Vector3(x, 47.84, p.z)
	var j := floorf((-0.96 - x) / 0.26); return Vector3(-0.96 - (j + 0.5) * 0.26, 50.0 - 0.18 * (j + 13.0), p.z)

func near(p: Coworker) -> float: return p.at.distance_to(_cam - Vector3(0, 1.5, 0))
func footstep(p: Coworker) -> void: tower.sound("footstep_metal" if level_of(p.at) == &"B" else "footstep_carpet", tower.to_global(p.at), -9.0)

func screens(p: Coworker, typing := false) -> Array:
	var o := []
	for s: Array in SCREENS.get(p.desk, []): if tower.panels.has(s[0]): o.append([tower.to_local(tower.panels[s[0]].global_position), s[1]])
	if typing and p.seat.has("keys"): o.append([p.seat.keys, 1.6])
	if level_of(p.at) == &"12" and WORKED.has(p.desk): o.append([plane_for.bind(p), 1.8])
	return o if not o.is_empty() else [[p.eyes() + p.fwd() * 3.0, 1.0]]

func touch_place(p: Coworker) -> Vector3:
	var s: Node3D = tower.panels.get(TOUCH.get(p.desk, "")); if s == null: return p.eyes() + p.fwd() * 0.8 - Vector3(0, 0.3, 0)
	return tower.to_local(s.global_transform * Vector3(randf_range(-0.05, 0.05), -0.09, 0.0))

## The aircraft this desk has just spoken with, or its nearest one; in a room without windows the big picture.
func plane_for(p: Coworker) -> Vector3:
	if level_of(p.at) != &"12": return tower.to_local(tower.panels[TOUCH.get(p.desk, "big_air")].global_position) if tower.panels.has(TOUCH.get(p.desk, "big_air")) else p.eyes() + p.fwd() * 3.0
	var best: Aircraft = null; var bd := 9000.0
	for a: Aircraft in Sim.aircraft:
		if a.id == _plane.get(p.desk, -1): best = a; break
		if p.desk != &"" and WORKED.has(p.desk) and a.controller != p.desk: continue
		var d := a.pos.distance_to(tower.global_position); if d < bd: bd = d; best = a
	return tower.to_local(best.pos + Vector3(0, 3, 0)) if best != null else p.eyes() + Vector3(sin(p.id.hash() % 7), -0.06, -3.0) * 20.0

func light_at(q: Vector3) -> Vector3: return tower.light_at(q)
## Towards the windows; the closer they are, the more the light comes from one side.
func window_at(q: Vector3) -> Vector3:
	if q.y < 45.0 and not level_of(q) in [&"9", &"8", &"7"]: return Vector3.ZERO
	var v := Vector3(q.x, 0, q.z - 1.0); return (v / maxf(v.length(), 0.01) + Vector3(0, 0.15, 0)).normalized() * clampf(v.length() / 6.0, 0.15, 0.85)
func lamp_at(p: Coworker) -> Vector3: return p.fwd() * 0.8 + Vector3(0, -0.5, 0)

# ------------------------------------------------------------------ hearing them
func heard(p: Coworker, text: String, secs: float) -> void:
	if near(p) > 9.0 or level_of(p.at) != level_of(_cam): return
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null and "mods" in Game.main else null
	if hud != null and "lines" in hud: hud.lines.append({"msg": {"from": "ROOM", "callsign": p.short(), "text": text}, "t": secs + 2.5})
	if Radio.get("voices") == null or not Radio.voices.has_method("prepare") or not Radio.voices.ready_to_speak: return
	var how := RadioTalker.manner(RadioCast.staff(p.id), &"room"); how.tempo *= 1.0 - 0.12 * p.tired; var l := RadioSpoken.line(VoiceText.say(text), how)      # the voice he has on the radio as well
	var key: String = Radio.voices.prepare(l.text, Radio.voices.resolve(l.who), 0)
	if key != "": _wait_voice.append([p, key, 2.5, float(l.who.pitch)])

func _voices(d: float) -> void:
	for w: Array in _wait_voice.duplicate():
		w[2] -= d; var c: Dictionary = Radio.voices.clip(w[1]); var p: Coworker = w[0]
		if c.is_empty() and w[2] > 0.0: continue
		_wait_voice.erase(w); if c.is_empty(): continue
		if not _voice.has(p.id): var a := AudioStreamPlayer3D.new(); a.unit_size = 2.6; a.max_distance = 16.0; a.bus = &"Room" if AudioServer.get_bus_index(&"Room") >= 0 else &"Master"; a.position.y = 1.4; p.add_child(a); _voice[p.id] = a
		var pl: AudioStreamPlayer3D = _voice[p.id]; pl.stream = c.stream; pl.volume_db = float(c.get("gain_db", 0.0)) + RadioTalker.WAYS[&"room"][1]; pl.pitch_scale = w[3]; pl.play(); p.speaking = float(c.get("length", p.speaking)) / float(w[3])

func _on_air(msg: Dictionary) -> void:
	if not open: return
	var d: StringName = msg.get("pos", &""); if msg.has("ac_id"): _plane[d] = msg.ac_id
	var p := at(d); if p == null or p.state != Coworker.SIT: return
	var secs: float = msg.get("dur", 3.0)
	if msg.get("from") == "ATC" and not msg.get("player", false):
		p.speaking = secs; p.line = str(msg.get("text", ""))
		if p.is_free():
			p.act = "radio"; p.act_t = secs + p.rnd(0.3, 1.2); p._lean_to = p.rnd(0.06, 0.14); p._back_to = 0.0
			if p.rnd(0, 1) < 0.5: p.hand(0, "mic", 0.45)
			if p.rnd(0, 1) < 0.6 and p._holding(1) == "": p.hand(1, "rest", 0.6)
			p.eyes_on([[plane_for.bind(p), 3.0]] + screens(p).slice(0, 2))
	elif p.is_free() and p.act != "drink":
		p.act = "listen"; p.act_t = secs + p.rnd(0.2, 1.0); p._lean_to = 0.02; p.follow(plane_for.bind(p), secs * 0.7); if p.rnd(0, 1) < 0.3: p.hand(0, "mic", 0.5)

func _alarm(ac: Variant) -> void:
	_alarm_t = 45.0; if ac is Aircraft: for d in WORKED: _plane[d] = ac.id
	for p: Coworker in all.values():
		if p.state == Coworker.AWAY or level_of(p.at) != &"12": continue
		if p.is_free() and p._holding(1) == "": p.act = "listen"; p.act_t = p.rnd(5.0, 11.0); p._lean_to = 0.12 if p.state == Coworker.SIT else 0.0
		p.follow(plane_for.bind(p), p.rnd(4.0, 9.0))

# ------------------------------------------------------------------ keeping them busy
func _think(p: Coworker) -> void:
	if not p.is_free() or p.act != "" or p.speaking > 0.0: return
	if boss != null and boss.think(p): return
	if p.state == Coworker.AWAY: return                               # not in the house: no coffee for him, and no way to it
	if p.state == Coworker.SIT and p.desk != &"":
		p.busy = PanelCommon.workload(p.desk) if WORKED.has(p.desk) else 0.25; var calm := 1.0 - p.busy; var w := {"type": 2.5, "scan": 3.2, "window": 1.6 if level_of(p.at) == &"12" else 0.4, "touch": 1.2 + p.busy, "lounge": 1.6 * calm + p.tired, "stretch": 0.10 * calm + 0.35 * p.tired, "drink": 0.45 * calm if _alarm_t <= 0.0 and mugs.has(p.desk) else 0.0}
		var s := 0.0; for k: String in w: s += w[k]
		var r := p.rnd(0.0, s); var a := "scan"
		for k: String in w: r -= w[k]; if r <= 0.0: a = k; break
		p.act = a; p.act_t = {"type": p.rnd(4, 11), "scan": p.rnd(5, 13), "window": p.rnd(3, 8), "touch": p.rnd(2, 4), "lounge": p.rnd(6, 14), "stretch": p.rnd(4.2, 5.5), "drink": p.rnd(10, 16)}[a]; p._enter_act(); return
	if not (p.get_meta("order", {}) as Dictionary).is_empty(): p.act = "stand"; p.act_t = p.rnd(6, 14); p._enter_act(p.gaze); return
	# nobody needs this person: coffee, the view, a word with somebody
	var r := p.rnd(0, 1)
	if p.role == "technician" and r < 0.45:
		var q := _idle_place(p); p.job = "Makes the round"; var st := [{"do": "walk", "to": q[0]}, {"do": "turn", "yaw": q[1]}, {"do": "act", "act": "work" if q[0].y < 49.0 else "stand", "secs": p.rnd(8, 18), "at": q[2]}]
		if not p.props.has("toolbox") and p.rnd(0, 1) < 0.5: st.push_front({"do": "take", "prop": "toolbox", "hand": 1})
		p.then(st)
	elif r < 0.62 or _alarm_t > 0.0: _stand_by(p)
	elif r < 0.78 and _bench_free() >= 0 and not p.props.has("toolbox"):
		var b := bench(_bench_free()); p.job = "Has a break"; p.then([{"do": "walk", "to": b.stand}, {"do": "turn", "yaw": b.yaw}, {"do": "sit", "seat": b}, {"do": "act", "act": "lounge", "secs": p.rnd(20, 50)}, {"do": "rise"}])
	else: _visit(p)

func _bench_free() -> int:
	for i in 2:
		var ok := true
		for o: Coworker in all.values(): if o.seat.get("kind", "") == "bench" and o.seat.n == i: ok = false
		for o: Coworker in all.values(): for s: Dictionary in o.plan: if s.do == "sit" and s.seat.get("kind", "") == "bench" and s.seat.n == i: ok = false
		if ok: return i
	return -1

## Goes over to a colleague for a word.
func _visit(p: Coworker) -> void:
	var l := all.values().filter(func(o: Coworker): return o != p and o.state == Coworker.SIT and o.desk != &"" and level_of(o.at) == level_of(p.at) and o.busy < 0.7)
	if l.is_empty(): _stand_by(p); return
	var o: Coworker = l[p._rng.randi() % l.size()]; var q := _behind(o.desk); p.job = "Talks to %s" % o.short(); p.then([{"do": "walk", "to": q[0]}, {"do": "turn", "yaw": q[1]}, {"do": "call", "fn": func(): _chat(p, o)}, {"do": "wait", "secs": 11.0, "until": func(): return p.get_meta("chat", 0) <= 0}])

func _chat(a: Coworker, b: Coworker) -> void:
	if b.state != Coworker.SIT or b.speaking > 0.0 or _alarm_t > 0.0: return
	var t: Array = TALK[randi() % TALK.size()]; a.set_meta("chat", 1); a.follow(func(): return b.eyes(), 9.0); a.hand(0, "talk", 0.6); a.say(t[0])
	_after(func(): return a.speaking <= 0.0, 0.3, func():
		if b.is_free() and b.act != "radio": b.act = "listen"; b.act_t = 3.5; b.follow(func(): return a.eyes(), 3.0); b._smile_to = 0.35
		if b.speaking <= 0.0: b.say(t[1])
		_after(func(): return b.speaking <= 0.0, 0.6, func(): a._smile_to = 0.3)
		_after(func(): return b.speaking <= 0.0, 2.2, func(): a.set_meta("chat", 0); a._smile_to = 0.0))

## Something for later: when `ready_` says so, and then some seconds more.
var _todo: Array = []
func _after(ready_: Callable, secs: float, fn: Callable) -> void: _todo.append([ready_, secs, fn])
func _later(d: float) -> void:
	for w: Array in _todo.duplicate():
		if not w[0].call(): continue
		w[1] -= d
		if w[1] <= 0.0: _todo.erase(w); w[2].call()

# ------------------------------------------------------------------ every frame
func _process(d: float) -> void:
	if tower == null or ways == null: return
	if open and not _ask.is_empty():
		if _ask[0].work(3.0): _ask.pop_front()
	elif open and not ways.ready: ways.work(1.2)
	if not open or Game.state == Game.State.PAUSED: return
	if boss != null: boss.tick(d)
	var t0 := Time.get_ticks_usec(); d = minf(d, 0.1); _frame += 1; var cam := get_viewport().get_camera_3d(); _alarm_t = maxf(_alarm_t - d, 0.0)
	if cam != null: _cam = tower.to_local(cam.global_position); _cam_f = -cam.global_basis.z
	_room = level_of(_cam); _light_t -= d
	if _light_t <= 0.0: _light_t = 0.5; _copy_light()
	if not _wait_voice.is_empty(): _voices(d)
	if not _todo.is_empty(): _later(d)
	_sit_when_clear(d); _watch_desks(d); var zoomed: bool = Game.player != null and String(Game.player.get("focused_panel_id")) != ""
	for p: Coworker in all.values():
		_think(p); var id := p.id; _acc[id] += d
		if p.state == Coworker.AWAY and p.plan.is_empty() and p._step.is_empty(): continue
		var far := near(p); var seen := _in_sight(p, cam, far); _seen[id] = seen; var walking := p.speed > 0.05 or p.state == Coworker.STAND and not p.seat.is_empty()
		var every := (0.0 if far < 3.2 or walking and far < 7.0 else 0.030 if far < 9.0 else 0.062) if seen else (0.10 if walking or not p._step.is_empty() else 0.25)
		if _acc[id] + 0.004 < every: continue
		if seen: p.detail(far > 3.0, far > 4.6)
		var dt: float = _acc[id]; _acc[id] = 0.0
		if seen: p.update(dt, true, far < 6.0)
		else: while dt > 0.001: p.update(minf(dt, 0.1), false, false); dt -= 0.1
		var h := _cam.distance_to(p.eyes()); var shown := seen and h > (1.25 if zoomed else 0.36)          # never in front of the player's own eyes, or of a screen he looks at closely
		if p in _extra: shown = true; seen = true
		p.look.root.visible = shown; p._blob.visible = seen
		for q: Node3D in p.props.values(): q.visible = shown
	if _frame % 20 == 0: _things()
	frame_us = Time.get_ticks_usec() - t0; spent_us = lerpf(spent_us, frame_us, 0.02)

## A security camera films a room on a floor where the player is not: whoever is in there stands in its picture, and is hidden again afterwards (&"").
var _extra: Array[Coworker] = []
func film(lv: StringName) -> void:
	for p in _extra: if is_instance_valid(p) and not _seen.get(p.id, false): _show(p, false)
	_extra.clear(); if lv == &"": return
	for p: Coworker in all.values():
		if p.state == Coworker.AWAY or level_of(p.at) != lv or _seen.get(p.id, false): continue
		_extra.append(p); p.detail(true, true); p.update(0.0, true, false); _show(p, true)
func _show(p: Coworker, on: bool) -> void:
	p.look.root.visible = on; p._blob.visible = on
	for q: Node3D in p.props.values(): q.visible = on

func _in_sight(p: Coworker, cam: Camera3D, far: float) -> bool:
	if cam == null or p.state == Coworker.AWAY: return false
	var l := level_of(p.at)
	if l != _room and not (l in [&"11", &"12"] and _room in [&"11", &"12"] and (tread(p.at).x < 1e8 or tread(_cam - Vector3(0, 1.65, 0)).x < 1e8 or p.at.y > 45.6 and p.at.y < 49.9)): return false
	if far < 1.4: return true
	var g := tower.to_global(p.at); return cam.is_position_in_frustum(g + Vector3(0, 1.5, 0)) or cam.is_position_in_frustum(g + Vector3(0, 0.8, 0)) or cam.is_position_in_frustum(g + Vector3(0, 0.1, 0)) or _cam_f.angle_to(g + Vector3(0, 1, 0) - cam.global_position) < deg_to_rad(cam.fov) * 0.5

## Prompts, and bodies to bump into: never one that holds the player.
func _things() -> void:
	for p: Coworker in all.values():
		var i: Interactable = _touch[p.id]; var on: bool = p.state != Coworker.AWAY and _seen.get(p.id, false) and p.speaking <= 0.0 and _taking == &"" and near(p) < 4.0; i.enabled = on; i.collision_layer = 8 if on else 0
		if on: i.prompt = _words(p)
		_body(p, true)

func _body(p: Coworker, on: bool) -> void:
	var s: StaticBody3D = _solid[p.id]; var clear := true
	if on and Game.player != null: var f := tower.to_local(Game.player.global_position); clear = Vector2(f.x - p.at.x, f.z - p.at.z).length() > (0.50 if s.collision_layer == 0 else 0.30) or absf(f.y - p.at.y) > 1.5
	s.collision_layer = 32 if on and clear and p.state != Coworker.AWAY and p.path.is_empty() and p.is_free() else 0
	# somebody stands where the player wants to go: a step aside
	if on and not clear and p.is_free() and p.state == Coworker.STAND and ways.ready:
		var f := tower.to_local(Game.player.global_position); var away := (p.at - f) * Vector3(1, 0, 1); away = away.normalized() if away.length() > 0.05 else p.right(); var q := ways.stand(p.at + away * 0.75, 0.6)
		if q != Vector3.INF: p.stop(); p.act = ""; p.then([{"do": "shift", "to": q, "yaw": p.yaw, "secs": 0.9}])

## The player gets up from a borrowed desk and goes away: its person takes it back.
func _watch_desks(d: float) -> void:
	var pl: Node3D = Game.player; if pl == null: return
	if boss != null: boss.watch_desks(d); return
	for k: StringName in borrowed.keys():
		if not tower.chairs.has(k): borrowed.erase(k); continue               # his desk was already taken over from the desk of the boss
		var c: TowerChair = tower.chairs[k]; var off: bool = pl.seated != c and Vector2(_cam.x - _desk_at(k).origin.x, _cam.z - _desk_at(k).origin.z).length() > 2.3 or level_of(_cam) != level_of(_desk_at(k).origin); _away_t[k] = _away_t.get(k, 0.0) + d if off else 0.0
		if _away_t[k] > 2.5:
			if Game.is_player(k): _give_back(k)
			else: var p: Coworker = borrowed[k]; borrowed.erase(k); _go_home(p)

var _tint := 0
func _copy_light() -> void:
	var m: ShaderMaterial = null
	for x: Variant in tower.mats.inner.values(): m = x; break
	if m == null: return
	var v := {}; for n in ["sky_l", "room_l", "room_l2", "lamp_l", "flash"]: v[n] = m.get_shader_parameter(n)
	var h := v.hash(); if h == _tint: return
	_tint = h; var to := []
	for p: Coworker in all.values(): to.append_array(p.look.mats.values()); for q: MeshInstance3D in p.props.values(): to.append(q.material_override)
	for q: MeshInstance3D in mugs.values(): to.append(q.material_override)
	for q: ShaderMaterial in to: for n: String in v: if v[n] != null: q.set_shader_parameter(n, v[n])
