class_name Coworker
extends Node3D
## One co-worker: walks, sits, types, looks, talks. Feet stand still on the floor while the body moves over them, hands find desk and mug by themselves, and
## everything small (breath, blinks, glances, shifting the weight) runs on this person's own clock, so two people never move in step.
## Places are in the space of the tower. What to do comes as a list of steps (plan); with an empty list people.gd or the desk keeps the person busy.

signal arrived(place: Variant)

enum {AWAY, STAND, SIT}
const WALK := 1.18
const STAIRS := 0.55

var people: Node                             ## people/people.gd
var id := ""
var who := {}
var role := ""                               ## controller | technician | duty
var desk: StringName = &""                   ## the desk this person has now
var job := ""                                ## what the person is doing, in words for others ("Checks the radios")
var tired := 0.15:
	set(v): tired = clampf(v, 0.0, 1.0)
var busy := 0.3                              ## 0..1: how much there is to do
var state := AWAY
var at := Vector3.ZERO                       ## between the feet, or the middle of the chair (tower space)
var yaw := 0.0
var seat := {}                               ## {kind, chair, at, yaw, out, stand, height, desk}
var plan: Array = []                         ## steps still to do, see _begin()
var path := PackedVector3Array()
var props := {}                              ## "mug" | "toolbox" -> node
var body: PeopleBody
var look := {}
var speaking := 0.0                          ## s left of talking
var line := ""
var gaze := Vector3.INF                      ## what is looked at (tower space)
var act := ""                                ## what the hands are at while nothing else is planned
var act_t := 0.0
var speed := 0.0
var cost := 0.0                              ## us of the last full pose

var _rng := RandomNumberGenerator.new()
var _ph := PackedFloat32Array()
var _t := 0.0
var _step := {}                              ## step being done
var _st := 0.0
var _g := 0.0                                ## gait 0..1: the left foot swings first, then the right
var _along := 0.0                            ## m walked along the path
var _len := 0.0
var _feet := [{}, {}]                        ## {p, yaw, pitch, on: s since lifting or -1, from, fyaw, to, tyaw, dur, lift}
var _off := Vector3.ZERO                     ## hips against `at`, while getting up or sitting down
var _sit := 0.0                              ## 0 standing .. 1 sitting
var _tuck := [0.0, 0.0]                      ## how the feet stand under the chair
var _hipy := 0.95
var _lean := 0.0; var _lean_to := 0.0; var _back := 0.0; var _back_to := 0.0
var _twist := 0.0; var _twist_to := 0.0; var _side := 0.0; var _shift := 0.0; var _shift_to := 0.0; var _shift_t := 3.0
var _hy := 0.0; var _hp := 0.0; var _hvy := 0.0; var _hvp := 0.0; var _hr := 0.0
var _ey := 0.0; var _ep := 0.0
var _eyes := []                              ## places to look at in turn: [Vector3 or Callable, weight]
var _gaze_t := 0.0; var _gaze_live := Callable(); var _dart := Vector2.ZERO; var _dart_t := 0.0
var _hand := [{}, {}]                        ## {goal, at, t, dur, p0, f0, w0, p, f, w, curl}
var _tap := [PackedFloat32Array([0, 0, 0, 0, 0]), PackedFloat32Array([0, 0, 0, 0, 0])]; var _tap_t := [0.0, 0.0]
var _blink := -1.0; var _blink_in := 2.0; var _lid := 0.0
var _jaw := 0.0; var _jaw_to := 0.0; var _oo := 0.0; var _oo_to := 0.0; var _ee := 0.0; var _ee_to := 0.0; var _syl := 0.0
var _smile := 0.0; var _smile_to := 0.0
var _shapes := {}                            ## name -> [[mesh, index], ...]
var _val := {}
var _light_at := Vector3(0, -999, 0); var _light_t := 0.0; var _level := Vector3(0.3, 0.3, 0.1)
var _floor_y := 0.0
var _wait := 0.0
var _far := false
var _blob: Decal
var _hold := []                              ## what each hand carries
var _kneel := 0.0                            ## 0 standing .. 1 down on the right knee, at a pump or a low cabinet
var _knelt := false

func setup(p: Node, who_: String, role_: String) -> void:
	people = p; id = who_; name = "Person_" + who_; role = role_; who = PeopleLook.WHO[who_]; _rng.seed = hash(who_) + 77
	for i in 24: _ph.append(_rng.randf() * TAU)
	_t = _rng.randf() * 60.0; _blink_in = _rng.randf_range(1.0, 5.0); _shift_t = _rng.randf_range(2.0, 8.0)
	look = PeopleLook.build(who_); add_child(look.root); body = PeopleBody.new(look.skeleton, who.tall); _hipy = body.hips_y
	for mi: MeshInstance3D in look.near:
		for i in mi.get_blend_shape_count():
			var n := String((mi.mesh as ArrayMesh).get_blend_shape_name(i)); if not _shapes.has(n): _shapes[n] = []
			_shapes[n].append([mi, i])
	for x in 2:
		_feet[x] = {"p": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "on": -1.0}; _hand[x] = {"goal": "hang", "at": Vector3.ZERO, "t": 1.0, "dur": 1.0, "p": Vector3.ZERO, "f": Vector3.DOWN, "w": Vector3.RIGHT * (1.0 if x == 0 else -1.0), "curl": "soft"}
	_blob = Decal.new(); _blob.texture_albedo = PeopleBlob.tex(); _blob.size = Vector3(0.85, 0.30, 0.85); _blob.modulate = Color(0, 0, 0, 0.62); _blob.cull_mask = 1 | 2 | 4; _blob.upper_fade = 0.6; _blob.lower_fade = 0.1; add_child(_blob)
	visible = false

func short() -> String: return who.short
func to_t(p: Vector3) -> Vector3: return people.tower.to_global(p)
func rnd(a: float, b: float) -> float: return _rng.randf_range(a, b)
## A slow, never repeating wander between -1 and 1, different for every person and every use.
func drift(ch: int, f: float) -> float: return sin(_t * f + _ph[ch % 24]) * 0.55 + sin(_t * f * 1.731 + _ph[(ch + 7) % 24] * 2.1) * 0.30 + sin(_t * f * 0.413 + _ph[(ch + 13) % 24] * 3.3) * 0.15
func fwd(y := INF) -> Vector3: var a := yaw if y == INF else y; return Vector3(-sin(a), 0, -cos(a))
func right(y := INF) -> Vector3: var a := yaw if y == INF else y; return Vector3(cos(a), 0, -sin(a))
func eyes() -> Vector3: return at + Basis(Vector3.UP, yaw) * body.eyes()
func hips() -> Vector3: return at + _off + Vector3(0, body.hip.y, 0)
func head_global() -> Vector3: return to_t(eyes())
func _seen_ok() -> bool: return people._seen.get(id, false)
func is_free() -> bool: return plan.is_empty() and _step.is_empty()

# ------------------------------------------------------------------ being put somewhere at once
func place(p: Vector3, y: float) -> void:
	if not seat.is_empty() and seat.get("chair") != null and is_instance_valid(seat.chair) and seat.chair.occupied and (Game.player == null or Game.player.get("seated") != seat.chair): seat.chair.leave(true)
	state = STAND; at = p; yaw = y; _floor_y = p.y; _off = Vector3.ZERO; _sit = 0.0; seat = {}; path = PackedVector3Array(); speed = 0.0; plan.clear(); _step = {}; _knelt = false; _kneel = 0.0; _plant(); _snap()

func put_in(s: Dictionary) -> void:
	_knelt = false; _kneel = 0.0; seat = s; state = SIT; at = s.at; yaw = s.yaw; _floor_y = s.at.y; _off = Vector3.ZERO; _sit = 1.0; path = PackedVector3Array(); speed = 0.0; plan.clear(); _step = {}
	if s.get("chair") != null: s.chair.take(); s.chair.ride(to_t(at), yaw, 10.0)
	if s.get("desk", &"") != &"": desk = s.desk
	_plant(); _snap()

func leave_building() -> void:
	if not seat.is_empty() and seat.get("chair") != null and is_instance_valid(seat.chair) and seat.chair.occupied: seat.chair.leave(true)
	seat = {}; state = AWAY; plan.clear(); _step = {}; path = PackedVector3Array(); visible = false; speaking = 0.0; _knelt = false; _kneel = 0.0

func _plant() -> void:
	for x in 2: var h := _home(x); _feet[x] = {"p": h, "yaw": yaw, "pitch": 0.0, "on": -1.0}

func _snap() -> void:
	visible = true; _light_t = 0.0; _hipy = _hips_want(); act = ""; act_t = 0.0
	for x in 2: _hand[x].t = 1.0; _hand[x].goal = "lap" if state == SIT else "hang"; _hand[x].dur = 1.0; _hand[x].erase("p0")
	_hy = 0.0; _hp = 0.0; gaze = Vector3.INF; _eyes = []; update(0.016, true, true)

# ------------------------------------------------------------------ feet
func _home(x: int) -> Vector3:
	var sx := -1.0 if x == 0 else 1.0; var m := body.m
	if not seat.is_empty(): return at + right() * sx * 0.115 * m + fwd() * ((0.36 + _tuck[x]) * m)
	if _knelt: return at + right() * (sx * 0.105 * m) + fwd() * ((0.33 if x == 0 else -0.37) * m)
	return at + right() * (sx * 0.088 * m) + fwd() * (sx * _tuck[0] * 0.25)

func _ground(p: Vector3) -> Vector3:
	var t: Vector3 = people.tread(p)
	if t.x < 1e8: return t
	return Vector3(p.x, people.floor_y(p, _floor_y), p.z)

func _lift_foot(x: int, to: Vector3, ty: float, dur: float, lift: float) -> void:
	var f: Dictionary = _feet[x]; f.on = 0.0; f.from = f.p; f.fyaw = f.yaw; f.fpitch = f.pitch; f.to = to; f.tyaw = ty; f.dur = dur; f.lift = lift

func _swing(x: int, k: float, to: Vector3, ty: float, stride: float) -> void:
	var f: Dictionary = _feet[x]; _swung[x] = k; f.to = to; var s := k * k * (3.0 - 2.0 * k); s = lerpf(k, s, 0.75); var p: Vector3 = (f.from as Vector3).lerp(to, s); var up: float = maxf(to.y - f.from.y, 0.0)
	p.y = lerpf(f.from.y, to.y, smoothstep(0.0, 0.75 if up > 0.05 else 1.0, k)) + sin(PI * pow(k, 0.8)) * (f.lift + up * 0.35); f.p = p; f.yaw = lerp_angle(f.fyaw, ty, s)
	f.pitch = lerpf(f.fpitch, 0.0, smoothstep(0.0, 0.45, k)) + sin(PI * clampf(k * 1.5, 0.0, 1.0)) * 0.35 * stride - smoothstep(0.55, 0.95, k) * 0.30 * stride

func _gait(d: float) -> void:
	var v := speed; var on_stairs: bool = people.tread(at).x < 1e8; var c := (0.52 if on_stairs else 0.66 * body.m + 0.50 * v); var stride := clampf(v / WALK, 0.0, 1.0); _g += v / maxf(c, 0.3) * d
	for x in 2:
		var ph := fposmod(_g - 0.5 * x, 1.0); var f: Dictionary = _feet[x]
		if ph < 0.40 and speed > 0.03:
			if f.on < 0.0: _lift_foot(x, f.p, f.yaw, 1.0, 0.035 + 0.02 * stride); f.on = 0.0
			var left := (0.40 - ph) * c; var ahead := _point(_along + left + (0.13 if on_stairs else 0.235 * c)); var p: Vector3 = ahead[0]; var ty: float = ahead[1]; p += right(ty) * ((-1.0 if x == 0 else 1.0) * 0.075 * body.m); _swing(x, clampf(ph / 0.40, 0.0, 1.0), _ground(p), ty, stride * (0.4 if on_stairs else 1.0))
		else:
			if f.on >= 0.0: f.on = -1.0; if visible and people.near(self) < 9.0: people.footstep(self)
			# rolling off: the heel comes up while the body goes on, and the toes come down after landing
			var s := clampf((ph - 0.40) / 0.60, 0.0, 1.0); f.pitch = lerpf(f.pitch, 0.0, 1.0 - exp(-d * 22.0)) if s < 0.45 else smoothstep(0.62, 1.0, s) * 0.62 * stride * (0.5 if on_stairs else 1.0)

## Standing or sitting: a foot that is too far from its place takes a step there, one at a time.
func _settle(d: float) -> void:
	var thr := 0.13 if state == SIT or _sit > 0.0 else 0.055; var worst := -1; var far := 1.0
	for x in 2:
		var f: Dictionary = _feet[x]
		if f.on >= 0.0:
			f.on += d; var h := _ground(_home(x) + _lead); f.to = f.to.lerp(h, 0.25); _swing(x, clampf(f.on / f.dur, 0.0, 1.0), f.to, f.tyaw, 0.12)
			if f.on >= f.dur: f.on = -1.0; f.p = f.to; f.pitch = 0.0
			return
		f.pitch = move_toward(f.pitch, 0.0, d * 3.0); var e: float = Vector2(f.p.x - _home(x).x - _lead.x, f.p.z - _home(x).z - _lead.z).length() / thr + absf(angle_difference(f.yaw, yaw)) / 0.42
		if e > far: far = e; worst = x
	if worst >= 0: _lift_foot(worst, _ground(_home(worst) + _lead), yaw + rnd(-0.05, 0.05), 0.24 if _lead != Vector3.ZERO else 0.30 if far > 2.0 else 0.38, 0.03 if _sit > 0.5 else 0.045)

# ------------------------------------------------------------------ the way
func go(p: PackedVector3Array) -> void:
	path = p; _along = 0.0; _len = 0.0; _wait = 0.0
	for i in path.size() - 1: _len += path[i].distance_to(path[i + 1])
	# the foot that is further behind starts
	var a: float = (_feet[0].p - at).dot(fwd()); var b: float = (_feet[1].p - at).dot(fwd()); _g = 0.0 if a <= b else 0.5

## Point and heading some metres along the path, corners taken round.
func _point(s: float) -> Array:
	var p := _raw(s); var a := _raw(maxf(s - 0.28, 0.0)); var b := _raw(minf(s + 0.28, _len)); var dir := b - a
	return [(p * 2.0 + a + b) * 0.25 if s < _len - 0.05 else p, atan2(-dir.x, -dir.z) if Vector2(dir.x, dir.z).length() > 0.02 else yaw]

func _raw(s: float) -> Vector3:
	var l := clampf(s, 0.0, _len)
	for i in path.size() - 1:
		var q := path[i].distance_to(path[i + 1])
		if l <= q or i == path.size() - 2: return path[i].lerp(path[i + 1], clampf(l / maxf(q, 1e-5), 0.0, 1.0))
		l -= q
	return path[path.size() - 1] if path.size() > 0 else at

func _walk(d: float) -> bool:
	var left := _len - _along; var top := (STAIRS if people.tread(at).x < 1e8 or people.tread(_raw(_along + 0.4)).x < 1e8 else WALK) * (1.0 - 0.22 * tired) * (1.12 if busy > 0.7 else 1.0) * lerpf(1.0, body.m, 0.7)
	var ahead := _point(_along + 0.35); var turn := absf(angle_difference(yaw, ahead[1])); top *= clampf(1.25 - turn * 0.75, 0.0 if turn > 1.3 else 0.35, 1.0); var want := minf(top, sqrt(maxf(2.0 * 1.0 * left, 0.0)))
	if people.in_the_way(self, _raw(_along + 0.55)):
		want = 0.0; _wait += d; var p: Node3D = Game.player
		if p != null and people.near(self) < 1.6: watch(people.tower.to_local(p.camera.global_position), 1.0)
		if _wait > 1.6: _wait = 0.0; people.around(self)
	else: _wait = 0.0
	speed = move_toward(speed, want, d * (1.5 if want > speed else 2.2)); _along += speed * d; var q: Vector3 = _point(_along)[0]; var y: float = people.floor_y(q, _floor_y); _floor_y = lerpf(_floor_y, y, 1.0 - exp(-d * 10.0)); at = Vector3(q.x, _floor_y, q.z)
	yaw = rotate_toward(yaw, ahead[1], d * 3.4)
	if speed > 0.02: _gait(d)
	else: _settle(d)
	if left < 0.02 or left < 0.06 and speed < 0.05: speed = 0.0; path = PackedVector3Array(); for f in _feet: if f.on >= 0.0: f.dur = 0.35; f.on = 0.15; f.to = f.p; f.tyaw = yaw; f.fyaw = f.yaw; f.from = f.p; f.fpitch = f.pitch
	return path.is_empty()

# ------------------------------------------------------------------ steps of a plan
## Steps: {do: "walk", to} {do: "turn", yaw or to} {do: "shift", to, yaw} {do: "sit", seat} {do: "roll", to, yaw, secs} {do: "rise"} {do: "act", act, secs, at} {do: "say", text} {do: "take"/"put", prop} {do: "call", fn} {do: "wait", secs or until} {do: "gone", secs, at, yaw}
func then(steps: Array) -> void: plan.append_array(steps)
func stop() -> void:
	plan.clear()
	if not _step.is_empty() and _step.do in ["walk", "act", "wait", "turn"]: _step = {}; path = PackedVector3Array(); speed = 0.0

func _begin() -> void:
	if plan[0].do == "walk" and not people.can_walk(at): speed = 0.0; return      # the floor is still being felt out: he stands or sits for a moment longer
	_step = plan.pop_front(); _st = 0.0
	match _step.do:
		"walk":
			var to: Vector3 = _step.to.call() if _step.to is Callable else _step.to; var w: PackedVector3Array = people.way(self, to)
			if w.size() < 2: speed = 0.0; path = PackedVector3Array(); _step.none = true
			else: go(w)
			hands_free()
		"rise": seat_hands("push"); _step.y = yaw
		"sit": seat = _step.seat; _step.from = at; _step.y0 = yaw; if seat.get("chair") != null and not seat.chair.occupied: seat.chair.take()
		"roll": _step.from = at; _step.y0 = yaw; hand(0, "lap", 0.4); hand(1, "lap", 0.5)
		"shift": _step.from = at; _step.y0 = yaw
		"pull": var c: TowerChair = _step.seat.chair; c.take(); _step.c0 = people.tower.to_local(c.global_position); _step.cy = c.global_rotation.y; var v: Vector3 = _step.seat.out - at; _step.yaw = atan2(-v.x, -v.z)
		"act": act = _step.act; act_t = _step.get("secs", 4.0); _enter_act(_step.get("at", Vector3.INF))
		"say": say(_step.text)
		"kneel": _knelt = true; _shift_to = 0.0; _step.from = _kneel; hand(0, "knee", 0.7); if _holding(1) == "": hand(1, "hang", 0.6)
		"getup": _step.from = _kneel; hand(0, "knee", 0.4); if _holding(1) == "": hand(1, "hang", 0.6)
		"down", "pick": hand(1, "set", 0.75, _step.at)
		"take": _carry(_step.prop, _step.get("hand", 1), true)
		"put": _carry(_step.prop, _step.get("hand", 1), false)
		"call": _step.fn.call()
		"turn": if _step.has("to"): var v: Vector3 = _step.to - at; _step.yaw = atan2(-v.x, -v.z)
		"gone": visible = false; state = AWAY

## Does the step; true when it is finished.
func _do(d: float) -> bool:
	_st += d
	match _step.do:
		"walk": return _step.get("none", false) or _walk(d)
		"turn":
			yaw = rotate_toward(yaw, _step.yaw, d * 2.4); _settle(d); return absf(angle_difference(yaw, _step.yaw)) < 0.03
		"shift":
			var dur: float = _step.get("secs", maxf(0.5, at.distance_to(_step.to) / 0.55)) if _st <= d else _step.secs; _step.secs = dur; var k := smoothstep(0.0, 1.0, _st / dur); at = (_step.from as Vector3).lerp(_step.to, k); _floor_y = at.y; yaw = lerp_angle(_step.y0, _step.yaw, k); _settle(d); return _st >= dur
		"pull":                                                       # turns the empty chair round and draws it back by its backrest
			var s: Dictionary = _step.seat; var k := smoothstep(0.25, 1.0, _st / 1.25); var c: Vector3 = (_step.c0 as Vector3).lerp(s.out, k); c.y = _floor_y; var cy := lerp_angle(_step.cy, s.yaw, k); yaw = rotate_toward(yaw, _step.yaw, d * 2.5); _settle(d)
			if s.chair.occupied: s.chair.ride(to_t(c), cy, 1.0)
			var grip := c + Basis(Vector3.UP, cy) * Vector3(0, 1.02, 0.27); var x := 1 if (grip - at).dot(right()) > 0.0 else 0
			if _hand[x].goal == "chair": _hand[x].at = grip
			else: hand(x, "chair", 0.35, grip)
			return _st >= 1.3
		"roll":
			var k := smoothstep(0.0, 1.0, _st / _step.secs); _lead = ((_step.to as Vector3) - _step.from) * Vector3(1, 0, 1) * minf(0.42, 1.0 - k); at = (_step.from as Vector3).lerp(_step.to, k); yaw = lerp_angle(_step.y0, _step.yaw, k); _settle(d); _ride(d); _lead = Vector3.ZERO; if k >= 1.0 and _step.has("mark"): seat[_step.mark] = true
			return _st >= _step.secs
		"sit":
			var s: Dictionary = seat; var k := clampf(_st / _step.get("secs", 1.5 + 0.35 * tired), 0.0, 1.0); var c: Vector3 = s.get("out", s.at) if s.get("chair") != null else s.at; yaw = lerp_angle(_step.y0, s.yaw, smoothstep(0.0, 0.4, k)); var from: Vector3 = _step.from
			at = c; at.y = from.y; _off = (from - c) * Vector3(1, 0, 1) * (1.0 - smoothstep(0.05, 0.85, k)); _sit = smoothstep(0.10, 1.0, k); state = SIT if k >= 1.0 else STAND; _ride(d)
			if k < 0.5: for x in 2: if _hand[x].goal != "push": hand(x, "push", 0.5)
			if k >= 1.0: _off = Vector3.ZERO; at.y = s.at.y; if s.get("desk", &"") != &"": desk = s.desk
			return k >= 1.0
		"rise":
			var s: Dictionary = seat; var k := clampf(_st / _step.get("secs", 1.35 + 0.5 * tired), 0.0, 1.0); var to: Vector3 = s.stand if s.has("stand") else at + fwd() * 0.34 * body.m; _off = (to - at) * Vector3(1, 0, 1) * smoothstep(0.12, 0.95, k); _sit = 1.0 - smoothstep(0.05, 0.95, k)
			if k >= 1.0:
				at = Vector3(to.x, at.y, to.z); _floor_y = at.y; _off = Vector3.ZERO; _sit = 0.0; state = STAND
				if s.get("chair") != null and s.chair.occupied and Game.player != null and Game.player.get("seated") != s.chair: s.chair.leave(true)
				seat = {}; hands_free()
			return k >= 1.0
		"act":
			_act(d); _settle(d); return act_t <= 0.0
		"kneel":                                                      # a foot forward, a foot back, and slowly down
			var secs := 1.55 + 0.6 * tired; _settle(d); _kneel = lerpf(_step.from, 1.0, smoothstep(0.22, 1.0, _st / secs)); return _st >= secs
		"getup":
			var secs := 1.35 + 0.7 * tired; _kneel = lerpf(_step.from, 0.0, smoothstep(0.0, 0.85, _st / secs))
			if _st >= secs * 0.8: _knelt = false; _settle(d)
			if _st >= secs + 0.5: hands_free(); return true
			return false
		"down", "pick":                                               # the toolbox stands on the floor while one works, and is taken along again
			_settle(d); if _st < 0.75: return false
			if props.has("toolbox"): props.toolbox.set_meta("hand", -1 if _step.do == "down" else 1); props.toolbox.set_meta("spot", _step.at); _hand[1].curl = "soft" if _step.do == "down" else "grip"
			return true
		"wait":
			_settle(d); _idle_hands(d)
			if _step.has("until"): return _step.until.call() or _st > _step.get("secs", 60.0)
			return _st >= _step.secs
		"say": _settle(d); return speaking <= 0.3 or _step.get("go", false)
		"gone":
			if _st < _step.secs: return false
			if _step.has("fn"): _step.fn.call(self)
			else: place_kept(_step.at, _step.yaw)
			return true
	return true

func place_kept(p: Vector3, y: float) -> void: var keep := plan.duplicate(); place(p, y); plan = keep

func _ride(d: float) -> void:
	if seat.get("chair") == null: return
	var c: TowerChair = seat.chair
	if Game.player != null and Game.player.get("seated") == c: return
	c.ride(to_t(at), yaw, maxf(d, 0.3))

# ------------------------------------------------------------------ hands
func hand(x: int, goal: String, dur := 0.6, p := Vector3.INF, curl := "") -> void:
	var h: Dictionary = _hand[x]
	if h.goal == goal and (p == Vector3.INF or h.at == p): return
	h.p0 = h.p; h.f0 = h.f; h.w0 = h.w; h.t = 0.0; h.dur = dur; h.goal = goal; h.at = p
	h.curl = curl if curl != "" else ("mug" if _holding(x) == "mug" else "grip" if _holding(x) == "toolbox" else {"keys": "keys", "ball": "ball", "touch": "tap", "point": "point", "rest": "flat", "lap": "flat", "push": "flat", "knee": "flat", "fix": "grip", "cross": "flat"}.get(goal, "soft"))

func _holding(x: int) -> String:
	for k: String in props: if props[k].get_meta("hand", -1) == x: return k
	return ""

func hands_free() -> void:
	for x in 2:
		var h := _holding(x); hand(x, "hang" if h != "mug" else "chest", 0.7)

func seat_hands(goal: String) -> void: for x in 2: if _holding(x) == "": hand(x, goal, 0.45)

func _carry(prop: String, x: int, on: bool) -> void:
	if on and not props.has(prop):
		var n: MeshInstance3D = PeopleProps.mug(who.get("mug", Color(0.75, 0.74, 0.70))) if prop == "mug" else PeopleProps.toolbox(Color(0.55, 0.10, 0.07)); n.set_meta("hand", x); add_child(n); props[prop] = n; _light_t = 0.0; _hand[x].curl = "mug" if prop == "mug" else "grip"
	elif not on and props.has(prop): props[prop].queue_free(); props.erase(prop); _hand[x].curl = "soft"

func _basis_desk() -> Basis: return Basis(Vector3.UP, (float(seat.yaw) if seat.has("yaw") else yaw) - yaw)

## Where a hand wants to be now: [wrist, fingers towards, palm towards], in the space of the skeleton.
func _goal(x: int, h: Dictionary) -> Array:
	var b := body; var m := b.m; var sx := -1.0 if x == 0 else 1.0; var sh: Vector3 = b.shoulder[x]; var c := b.chest; var flat := Basis(Vector3.UP, atan2(c.z.x, c.z.z)); var inv := Basis(Vector3.UP, -yaw); b.elbow[x] = Vector3(sx * 0.5, -1.0, 0.35)
	match h.goal:
		"keys", "ball", "rest":
			var dk := _basis_desk(); var p: Vector3
			if h.goal == "rest": p = inv * (((seat.edge as Vector3) if seat.has("edge") else at + fwd() * 0.6 + Vector3(0, 0.7, 0)) - at) + dk * Vector3(sx * 0.17 * m + drift(3 + x, 0.21) * 0.02, 0.036, -0.10); return [p, dk * Vector3(-sx * 0.45, -0.06, -1.0), Vector3(-sx * 0.25, -1.0, 0)]
			p = inv * ((h.at as Vector3) - at); var f := dk * Vector3(-sx * 0.16, -0.24, -1.0).normalized()
			if h.goal == "keys": p += dk * Vector3(sx * 0.075 + drift(5 + x, 0.9) * 0.018, 0.018, 0.0)
			else: p += dk * Vector3(drift(5 + x, 1.3) * 0.006, 0.035, 0.01); f = dk * Vector3(-sx * 0.10, -0.20, -1.0).normalized()
			return [p - f * 0.138 * m + Vector3(0, 0.012, 0), f, Vector3(-sx * 0.10, -1.0, 0.1)]
		"lap":
			var hj: Vector3 = b.hip_joint[x]; var kn: Vector3 = b.knee[x]; var dir := (kn - hj).normalized(); return [hj.lerp(kn, 0.58) + Vector3(-sx * 0.012, 0.088 * m, 0), (dir + Vector3(-sx * 0.35, -0.10, 0)).normalized(), Vector3(-sx * 0.1, -1.0, -0.1)]
		"push":
			var hj: Vector3 = b.hip_joint[x]; var kn: Vector3 = b.knee[x]; return [hj.lerp(kn, 0.72) + Vector3(sx * 0.03, 0.095 * m, 0), Vector3(-sx * 0.5, -0.3, -0.8).normalized(), Vector3(0, -1.0, -0.1)]
		"touch":
			var to: Vector3 = inv * ((h.at as Vector3) - at); var f := (to - sh); f = (f.normalized() + flat * Vector3(-sx * 0.10, 0.10, 0)).normalized(); var tap := maxf(sin(_t * 5.2 + _ph[9]) - 0.55, 0.0) * 0.05; return [to - f * (0.185 * m + 0.035 - tap), f, Vector3(-sx * 0.2, -1.0, 0.2)]
		"mic":
			var hb := b.head_basis; b.elbow[x] = Vector3(sx * 0.7, -1.0, 0.0); return [b.head_at + hb * (b.eye_off * Vector3(0, 0.35, 0) + Vector3(sx * 0.150, -0.075, 0.005) * m), hb * Vector3(-sx * 0.28, 0.93, -0.12), hb * Vector3(-sx * 1.0, -0.10, -0.10)]
		"chin":
			b.elbow[x] = Vector3(sx * 0.3, -1.0, -0.1); return [b.head_at + b.head_basis * (b.eye_off + Vector3(sx * 0.050, -0.185, 0.0) * m), b.head_basis * Vector3(-sx * 0.35, 0.80, -0.20), b.head_basis * Vector3(-sx * 0.55, 0.15, 1.0)]
		"chest": return [sh + flat * Vector3(-sx * 0.055 + drift(11, 0.4) * 0.01, -0.285 + drift(12, 0.35) * 0.012, -0.275) * m, flat * Vector3(-sx * 0.72, 0.10, -0.68), flat * Vector3(-sx * 0.65, -0.05, 0.70)]
		"mouth": b.elbow[x] = Vector3(sx * 0.75, -0.8, 0.0); var mo := b.mouth(); return [mo + b.head_basis * Vector3(sx * 0.135, -0.080, -0.085) * m, b.head_basis * Vector3(-sx * 0.75, 0.42, -0.40), b.head_basis * Vector3(-sx * 0.40, -0.05, 0.90)]
		"fix":                                                       # turns something with a tool: the wrist goes round a little and back
			var to: Vector3 = inv * ((h.at as Vector3) - at) + Vector3(sx * 0.085, 0, 0); var turn := maxf(sin(_t * 1.9 + _ph[9] + x * 1.1), -0.3) * 0.036; to += Vector3(turn * 0.6, turn, 0.0); var f := to - sh; f = (f.normalized() + flat * Vector3(-sx * 0.25, 0.10, 0)).normalized(); b.elbow[x] = Vector3(sx * 0.6, -1.0, 0.25)
			return [to - f * 0.115 * m, f, Vector3(-sx * 0.75, -0.55 + turn * 4.0, 0.3)]
		"knee":                                                       # on the front knee, to get down and up again
			var kn: Vector3 = b.knee[0]; return [kn + Vector3(sx * 0.02 + 0.03 * x, 0.085 * m, 0.045), Vector3(-sx * 0.25, -0.35, -1.0), Vector3(-sx * 0.1, -1.0, -0.1)]
		"cross":                                                      # arms crossed
			b.elbow[x] = Vector3(sx * 0.9, -0.75, -0.15); return [sh + flat * Vector3(-sx * (0.255 if x == 0 else 0.235), -0.245 if x == 0 else -0.290, -0.215 if x == 0 else -0.175) * m, flat * Vector3(-sx * 1.0, 0.16 if x == 0 else -0.05, 0.10 if x == 0 else 0.22), flat * Vector3(-sx * 0.12, -0.15 if x == 0 else -0.1, 1.0)]
		"set": var to: Vector3 = inv * ((h.at as Vector3) - at); return [to + Vector3(sx * 0.09, 0.05, 0.10) * m, _basis_desk() * Vector3(-sx * 0.55, -0.05, -0.80), _basis_desk() * Vector3(-sx * 0.75, -0.05, 0.55)]
		"point":
			b.elbow[x] = Vector3(sx * 0.5, -1.0, 0.1); var dir := ((inv * ((h.at as Vector3) - at)) - sh).normalized(); return [sh + dir * b.arm_len * 0.93, (dir + Vector3(0, 0.04, 0)).normalized(), Vector3(-sx * 0.55, -0.8, 0)]
		"stretch": b.elbow[x] = Vector3(sx * 1.0, 0.25, -0.1); return [b.head_at + c * Vector3(sx * 0.075, 0.135 + drift(8, 1.1) * 0.01, 0.135) * m, c * Vector3(-sx * 0.85, 0.35, 0.15), c * Vector3(-sx * 0.25, 0.2, -1.0)]
		"up": b.elbow[x] = Vector3(sx * 1.0, 0.0, 0.2); return [b.head_at + c * Vector3(sx * 0.10, 0.36, -0.03) * m, c * Vector3(-sx * 0.6, 0.75, 0), c * Vector3(0, 0.5, -1.0)]
		"talk":
			var e := clampf(speaking * 2.0, 0.0, 1.0); var a := drift(14 + x, 2.6) * 0.055 * e; var u := maxf(drift(16 + x, 1.7), -0.2) * 0.075 * e
			if state == SIT: return [sh + flat * Vector3(-sx * 0.02 + a, -0.27 + u, -0.29) * m, flat * Vector3(-sx * 0.35, 0.10 + u, -1.0), flat * Vector3(-sx * 0.75, 0.35 * e - 0.25, 0.2)]
			return [sh + flat * Vector3(-sx * 0.01 + a, -0.30 + u, -0.255) * m, flat * Vector3(-sx * 0.42, 0.05 + u, -0.9), flat * Vector3(-sx * 0.80, 0.4 * e - 0.2, 0.25)]
		"clasp": var hp := b.hip; b.elbow[x] = Vector3(sx * 0.8, -1.0, 0.25); return [hp + Vector3(sx * 0.055, -0.005 + 0.012 * x, -0.205) * m, Vector3(-sx * 0.75, -0.62, -0.05), Vector3(-sx * 0.1, 0.0, 1.0)]
		"behind": var hp := b.hip; b.elbow[x] = Vector3(sx * 0.9, -0.6, 0.6); return [hp + Vector3(sx * 0.050, 0.03 + 0.02 * x, 0.165) * m, Vector3(-sx * 0.78, -0.55, 0.05), Vector3(0, 0.1, 1.0 if x == 0 else 0.8)]
		"chair": var to: Vector3 = inv * ((h.at as Vector3) - at); return [to + Vector3(0, 0.03, 0.06), Vector3(-sx * 0.1, -0.35, -1.0), Vector3(0, -1.0, 0.2)]
	# hanging: swings against the legs, heavier with something in it
	var load_ := _holding(x) == "toolbox"; var s := clampf(speed / WALK, 0.0, 1.2); var swing := (sin(TAU * (_g - 0.20) + (0.0 if x == 0 else PI)) * 0.42 * s - 0.04 * s) * (0.35 if load_ else 1.0) + drift(3 + x, 0.4) * 0.015; var bend := 0.10 + 0.22 * s + maxf(swing, 0.0) * 0.45; var reach := b.arm_len * (0.992 if load_ else 0.985 - 0.035 * s)
	var dv := Basis(Vector3.RIGHT, swing + bend * 0.45) * Vector3(sx * (0.20 if load_ else 0.115), -1.0, 0.0).normalized(); var ff := Basis(Vector3.RIGHT, swing + bend) * Vector3(0.0 if load_ else -sx * 0.10, -1.0, 0.0); b.elbow[x] = Vector3(sx * 0.35, -0.2, 1.0)
	return [sh + flat * dv * reach, flat * ff, flat * Vector3(-sx * 1.0, 0.0, 0.22 if not load_ else 0.0)]

func _hands(d: float, fine: bool) -> void:
	for x in 2:
		var h: Dictionary = _hand[x]; var g := _goal(x, h); h.t = minf(h.t + d / maxf(h.dur, 0.05), 1.0)
		if h.t >= 1.0 or not h.has("p0"): h.p = g[0]; h.f = (g[1] as Vector3).normalized(); h.w = g[2]
		else:
			var k: float = h.t * h.t * h.t * (h.t * (h.t * 6.0 - 15.0) + 10.0); var arc := sin(PI * k); h.p = (h.p0 as Vector3).lerp(g[0], k) + Vector3(0, 0.035, -0.02) * arc * minf(1.0, h.p0.distance_to(g[0]) * 3.0); h.f = _turn(h.f0, g[1], k); h.w = _turn(h.w0, g[2], k)
		body.hand_at[x] = h.p; body.hand_f[x] = h.f; body.hand_w[x] = h.w
		if fine:
			var c: Array = PeopleBody.FINGERS[h.curl]; var tap: PackedFloat32Array = _tap[x]
			if h.goal == "keys" and act == "type":
				_tap_t[x] -= d
				if _tap_t[x] <= 0.0: _tap_t[x] = rnd(0.09, 0.26) if _rng.randf() < 0.86 else rnd(0.4, 1.1); tap[_rng.randi_range(1, 4) if _rng.randf() < 0.85 else 0] = rnd(0.16, 0.30)
			for g_ in 5: tap[g_] = move_toward(tap[g_], 0.0, d * 2.2)
			body.fingers(x, c, 1.0 - exp(-d * 12.0), tap)

static func _turn(a: Vector3, b: Vector3, k: float) -> Vector3: var q := a.normalized(); var r := b.normalized(); return q.slerp(r, k) if absf(q.dot(r)) < 0.999 else r

# ------------------------------------------------------------------ looking and talking
## Look at one place for a while (tower space).
func watch(p: Vector3, secs := 2.0) -> void: gaze = p; _gaze_live = Callable(); _gaze_t = secs; _dart_t = 0.0
func follow(f: Callable, secs := 4.0) -> void: _gaze_live = f; _gaze_t = secs; gaze = f.call()
func eyes_on(list: Array) -> void: _eyes = list; _gaze_t = 0.0

func say(text: String) -> void:
	line = text; speaking = clampf(0.55 + text.length() * 0.062, 1.0, 14.0); people.heard(self, text, speaking); _syl = 0.0

func _look(d: float) -> void:
	_gaze_t -= d
	if _gaze_t <= 0.0:
		_gaze_live = Callable()
		if _eyes.is_empty(): gaze = eyes() + fwd(yaw + drift(18, 0.13) * 0.7) * 4.0 + Vector3(0, drift(19, 0.11) * 0.5 - 0.5, 0); _gaze_t = rnd(1.2, 4.5)
		else:
			var s := 0.0; for e in _eyes: s += float(e[1])
			var r := _rng.randf() * s; for e in _eyes:
				r -= float(e[1])
				if r <= 0.0:
					if e[0] is Callable: _gaze_live = e[0]; gaze = _gaze_live.call()
					else: gaze = (e[0] as Vector3) + Vector3(rnd(-0.06, 0.06), rnd(-0.03, 0.03), rnd(-0.06, 0.06))
					break
			_gaze_t = rnd(0.6, 2.6) if busy > 0.5 else rnd(1.0, 4.2)
	if _gaze_live.is_valid(): gaze = _gaze_live.call()
	_dart_t -= d
	if _dart_t <= 0.0: _dart_t = rnd(0.25, 1.4); _dart = Vector2(rnd(-0.03, 0.03), rnd(-0.018, 0.018))
	var v := Basis(Vector3.UP, -yaw) * (gaze - at) - body.eyes() if gaze != Vector3.INF else Vector3(0, 0, -1); var ty := atan2(-v.x, -v.z); var tp := atan2(v.y, Vector2(v.x, v.z).length()); var cy := atan2(body.chest.z.x, body.chest.z.z)
	# the eyes jump, the head comes after and leaves small angles to the eyes; for far turns the chest helps
	var off := wrapf(ty - cy, -PI, PI); off = clampf(off, -1.35, 1.35); var hw := cy + signf(off) * maxf(absf(off) - 0.16, 0.0) * 0.92; var hpw := clampf(tp * 0.72, -0.65, 0.45) - 0.05 * tired + (drift(20, 2.3) * 0.035 if speaking > 0.0 else 0.0); _twist_to = clampf((absf(off) - 0.7) * 0.8, 0.0, 0.5) * signf(off)
	var w := 7.5 - 2.5 * tired; _hvy += (w * w * wrapf(hw - _hy, -PI, PI) - 2.0 * w * _hvy) * d; _hvp += (w * w * (hpw - _hp) - 2.0 * w * _hvp) * d; _hy += _hvy * d; _hp += _hvp * d
	_ey = lerpf(_ey, clampf(wrapf(ty - _hy, -PI, PI) + _dart.x, -0.62, 0.62), 1.0 - exp(-d * 45.0)); _ep = lerpf(_ep, clampf(tp - _hp + _dart.y, -0.45, 0.38), 1.0 - exp(-d * 45.0)); _hr = lerpf(_hr, drift(21, 0.33) * 0.045 + _hvy * 0.02, 1.0 - exp(-d * 4.0))

func _face(d: float) -> void:
	_blink_in -= d
	if _blink_in <= 0.0: _blink = 0.0; _blink_in = rnd(0.15, 0.4) if _rng.randf() < 0.10 else rnd(1.6, 6.5) * (1.0 - 0.35 * tired)
	var b := 0.0
	if _blink >= 0.0:
		_blink += d; b = smoothstep(0.0, 0.075, _blink) * (1.0 - smoothstep(0.11, 0.26 + 0.14 * tired, _blink))
		if _blink > 0.45: _blink = -1.0
	_lid = lerpf(_lid, 0.05 + 0.24 * tired + clampf(-_ep * 0.55, 0.0, 0.28), 1.0 - exp(-d * 8.0)); var lid := clampf(maxf(b, _lid), 0.0, 1.0); _shape("blinkL", lid); _shape("blinkR", lid)
	if speaking > 0.0:
		speaking -= d; _syl -= d
		if _syl <= 0.0:
			var rest_ := _rng.randf() < 0.13; _syl = rnd(0.16, 0.42) if rest_ else rnd(0.10, 0.23); _jaw_to = 0.0 if rest_ else rnd(0.14, 0.52); _oo_to = rnd(0.35, 0.8) if not rest_ and _rng.randf() < 0.28 else 0.0; _ee_to = rnd(0.25, 0.6) if not rest_ and _oo_to == 0.0 and _rng.randf() < 0.4 else 0.0
		if speaking <= 0.0: line = ""
	else: _jaw_to = 0.0; _oo_to = 0.0; _ee_to = 0.0
	var k := 1.0 - exp(-d * 20.0); _jaw = lerpf(_jaw, _jaw_to, k); _oo = lerpf(_oo, _oo_to, k); _ee = lerpf(_ee, _ee_to, k); _smile = lerpf(_smile, _smile_to + grin + 0.06, 1.0 - exp(-d * 3.0))
	_shape("jaw", _jaw); _shape("oo", _oo); _shape("ee", _ee); _shape("smile", _smile); _shape("squint", 0.10 * tired + 0.25 * _smile)

func _shape(n: String, v: float) -> void:
	if absf(_val.get(n, -1.0) - v) < 0.008: return
	_val[n] = v
	for s: Array in _shapes.get(n, []): if (s[0] as Node3D).visible: s[0].set_blend_shape_value(s[1], v)

# ------------------------------------------------------------------ what the hands are at when nothing is planned
func _enter_act(p := Vector3.INF) -> void:
	_lean_to = 0.0; _back_to = 0.0; _smile_to = 0.0; var s := seat
	match act:
		"type": hand(0, "keys", rnd(0.45, 0.75), s.keys); hand(1, "keys", rnd(0.45, 0.75), s.keys); _lean_to = 0.03; eyes_on(people.screens(self, true))
		"scan": hand(0, "rest", 0.8); hand(1, "ball", 0.6, s.ball); eyes_on(people.screens(self))
		"window":
			hand(0, "rest", 0.8)
			if _rng.randf() < 0.5: hand(1, "rest", 0.8)
			follow(people.plane_for.bind(self), 2.5); eyes_on([[people.plane_for.bind(self), 3.0]]); _back_to = 0.03
		"touch": var q: Vector3 = people.touch_place(self); hand(1, "touch", 0.6, q); eyes_on([[q, 1.0]]); _lean_to = 0.16
		"lounge": hand(0, "lap", 0.9); hand(1, "lap" if _rng.randf() < 0.6 else "chin", 1.0); _back_to = 0.10; eyes_on(people.screens(self) + [[people.plane_for.bind(self), 1.5]])
		"stretch": hand(0, "up", 0.9); hand(1, "up", 1.0); _back_to = 0.16; eyes_on([[eyes() + fwd() * 2.0 + Vector3(0, 1.2, 0), 1.0]])
		"drink": if _holding(1) == "" and s.has("mug"): hand(1, "set", 0.6, s.mug)
		"talk": hand(0, "talk", 0.6); if _holding(1) == "": hand(1, "talk", 0.7)
		"point": if p != Vector3.INF: hand(1, "point", 0.55, p); watch(p, act_t)
		"work": hand(0, "talk", 0.6); hand(1, "touch", 0.6, p); if p != Vector3.INF: eyes_on([[p, 1.0]]); _lean_to = 0.18
		"look": _idle(p)
		"stand": _idle(p)
		"fix": _fix_at = p; _shift_hand = rnd(4.0, 9.0); hand(0, "fix", 0.7, p); hand(1, "fix", 0.8, p); eyes_on([[p, 1.0]]); watch(p, 3.0)

func _idle(p: Vector3) -> void:
	if p != Vector3.INF: watch(p, rnd(2.0, 5.0)); eyes_on([[p, 2.0], [eyes() + fwd() * 6.0 + right() * rnd(-4, 4), 1.0]])
	_idle_hands(0.0, true)

func _idle_hands(d: float, now := false) -> void:
	_shift_hand -= d
	if _shift_hand > 0.0 and not now: return
	_shift_hand = rnd(7.0, 20.0); if state != STAND: return
	var g: String = ["hang", "clasp", "behind", "hang"][_rng.randi() % 4]
	if cross > 0.0 and _rng.randf() < cross and _holding(0) == "" and _holding(1) == "": g = "cross"
	for x in 2: if _holding(x) == "": hand(x, g if _holding(1 - x) == "" else "hang", rnd(0.8, 1.2))
var _shift_hand := 5.0
var _fix_at := Vector3.INF
var grin := 0.0                              ## a trace of a smile that stays (somebody who is proud)
var cross := 0.0                             ## 0..1: how often the arms are crossed while standing about (somebody who is fed up)

func _act(d: float) -> void:
	act_t -= d
	match act:
		"stretch":
			if act_t < 1.6 and _hand[0].goal == "up": hand(0, "stretch", 0.7); hand(1, "stretch", 0.8)
			if act_t < 0.6: _back_to = 0.0
		"drink":                                                     # take it, blow a little, drink twice, put it back
			var mug: Vector3 = seat.get("mug", Vector3.INF)
			if _holding(1) == "":
				if _hand[1].t >= 1.0: people.take_mug(self); _carry("mug", 1, true); hand(1, "chest", 0.8)
			elif act_t > 2.2: 
				var c := fposmod(_t * 0.23 + _ph[4], 1.0); var up := c > 0.45 and c < 0.80; hand(1, "mouth" if up else "chest", 0.85)
			elif mug != Vector3.INF:
				hand(1, "set", 0.9, mug)
				if _hand[1].t >= 1.0 and act_t < 1.0: _carry("mug", 1, false); people.put_mug(self); act_t = 0.0
		"stand", "look": _idle_hands(d)
		"fix":                                                       # another screw, a look at it, the other hand
			_shift_hand -= d
			if _shift_hand <= 0.0 and _fix_at != Vector3.INF:
				_shift_hand = rnd(3.5, 9.0); var q := _fix_at + right() * rnd(-0.16, 0.16) + Vector3(0, rnd(-0.12, 0.12), 0); var one := _rng.randf()
				if one < 0.45: hand(0, "fix", 0.7, q); hand(1, "fix", 0.8, q)
				elif one < 0.75: hand(1, "fix", 0.7, q); hand(0, "knee" if _kneel > 0.5 else "hang", 0.8)
				else: hand(0, "touch", 0.6, q + right() * -0.10); hand(1, "chin" if _kneel < 0.5 else "fix", 0.9, Vector3.INF if _kneel < 0.5 else q)
				eyes_on([[q, 3.0], [q + right() * rnd(-0.5, 0.5) + Vector3(0, 0.3, 0), 1.0]])

# ------------------------------------------------------------------ every frame
func _hips_want() -> float: return lerpf(lerpf(body.hips_y - 0.014 * body.m, _seat_y(), _sit), 0.50 * body.m, _kneel)
func _seat_y() -> float: return (float(seat.height) if seat.has("height") else 0.50) + 0.088 * body.m

## d: seconds since the last call. fine: somebody is near enough to see fingers and face.
func update(d: float, seen: bool, fine: bool) -> void:
	_t += d
	if state == AWAY and (_step.is_empty() or _step.do != "gone") and plan.is_empty(): return
	if _step.is_empty() and not plan.is_empty(): _begin()
	if not _step.is_empty():
		if _do(d):
			var s := _step; _step = {}
			if s.has("after"): s.after.call()
			if plan.is_empty(): arrived.emit(s)
	elif state != AWAY:
		if act != "": _act(d); if act_t <= 0.0: act = ""
		_settle(d)
	if state == AWAY: return
	global_transform = people.tower.global_transform * Transform3D(Basis(Vector3.UP, yaw), at)
	if not seen:
		speaking = maxf(speaking - d, 0.0); return
	var t0 := Time.get_ticks_usec(); _look(d); _pose(d); _hands(d, fine); body.pose()
	if fine: _face(d)
	elif speaking > 0.0 or _val.get("jaw", 0.0) > 0.01: _face(d)
	for k: String in props:
		var x: int = props[k].get_meta("hand")
		if x < 0: props[k].global_transform = people.tower.global_transform * Transform3D(Basis(Vector3.UP, yaw + 0.35), (props[k].get_meta("spot") as Vector3)); continue
		props[k].transform = _in_hand(k, x, body.fist(x))
	_light(d); cost = lerpf(cost, Time.get_ticks_usec() - t0, 0.1)

func _in_hand(k: String, x: int, f: Transform3D) -> Transform3D:
	var fd: Vector3 = body.hand_f[x]; var pw: Vector3 = body.hand_w[x]
	if k == "toolbox": return Transform3D(Basis(Vector3.UP, atan2(body.chest.z.x, body.chest.z.z)), f.origin + pw.normalized() * 0.03 + Vector3(0, -0.004, 0))
	var tilt := 0.0
	if _hand[x].goal == "mouth": tilt = smoothstep(0.75, 1.0, _hand[x].t) * (0.55 + 0.12 * sin(_t * 1.3))
	var away := (fd * 1.0 + pw * 0.35); away.y = 0.0; away = away.normalized(); var b := Basis(-away, Vector3.UP, (-away).cross(Vector3.UP))      # the cup is on the far side of the fingers
	var to_me := -body.head_basis.z; to_me.y = 0.0; return Transform3D(Basis(to_me.cross(Vector3.UP).normalized(), -tilt) * b, f.origin + pw.normalized() * 0.022)

func _pose(d: float) -> void:
	var b := body; var inv := Basis(Vector3.UP, -yaw); var m := b.m; var k := 1.0 - exp(-d * 5.0); var s := clampf(speed / WALK, 0.0, 1.1); var g := TAU * _g
	# leaning towards what the hands want when the arm alone does not reach
	var need := 0.0
	for x in 2: if _hand[x].goal in ["touch", "set", "keys", "ball", "fix"]: need = maxf(need, ((_goal(x, _hand[x])[0] as Vector3) - b.shoulder[x]).length() - b.arm_len * 0.95)
	_reach = clampf(_reach + need * minf(d * 6.0, 0.5) if need > 0.0 else _reach + maxf(need, -0.1) * minf(d * 1.5, 0.3), 0.0, 0.62) if _sit > 0.5 or need > 0.0 else move_toward(_reach, 0.0, d)
	_lean = lerpf(_lean, _lean_to, k); _back = lerpf(_back, _back_to, k * 0.6); _twist = lerpf(_twist, _twist_to, k * 0.8)
	_shift_t -= d
	if _shift_t <= 0.0:
		_shift_t = rnd(5.0, 14.0); _shift_to = rnd(-1.0, 1.0) if absf(_shift_to) < 0.3 or _rng.randf() < 0.3 else -signf(_shift_to) * rnd(0.4, 1.0)
		if _sit > 0.9 and _rng.randf() < 0.6: _tuck[_rng.randi() % 2] = rnd(-0.16, 0.14)
	_shift = lerpf(_shift, _shift_to if s < 0.05 else 0.0, 1.0 - exp(-d * 1.4)); b.breath = sin(_t * TAU * (0.23 + 0.06 * busy) + _ph[0]); b.round_ = lerpf(0.12, 0.85, tired) * (1.0 - 0.3 * s)
	var bend := sin(PI * clampf(_sit, 0.0, 1.0)); var seated := _sit; var moving: bool = _step.get("do", "") in ["sit", "rise"]
	b.pelvis.x = lerpf(0.02 + 0.03 * s, -0.08 - 0.16 * tired - _back, seated) + (bend * 0.42 if moving else 0.0); b.lean = lerpf(0.01 + 0.05 * s + _lean + _reach, 0.15 + _lean + _reach - _back * 0.6 + drift(9, 0.17) * 0.025, seated) + (bend * 0.36 if moving else 0.0)
	b.pelvis.x += 0.03 * _kneel; b.lean += 0.10 * _kneel + 0.30 * sin(PI * clampf(_kneel, 0.0, 1.0)) * 0.6
	b.pelvis.y = sin(g + 0.4) * 0.075 * s; b.twist = _twist - sin(g + 0.4) * 0.15 * s + drift(10, 0.15) * 0.03; b.pelvis.z = _shift * 0.035 * (1.0 - seated) + cos(g) * 0.035 * s; b.side = -_shift * 0.045 * (1.0 - 0.4 * seated) - cos(g) * 0.03 * s
	for x in 2: b.foot_at[x] = inv * ((_feet[x].p as Vector3) - at); b.foot_yaw[x] = wrapf(_feet[x].yaw - yaw, -PI, PI) + (-1.0 if x == 1 else 1.0) * 0.06; b.foot_pitch[x] = _feet[x].pitch + (1.12 * _kneel if x == 1 else 0.0)
	var hz := lerpf(0.0, 0.015, seated); var h := inv * _off + Vector3(_shift * 0.028 * m * (1.0 - seated) - sin(g) * 0.018 * s, 0, (b.rest.hips.z as float) * (1.0 - 0.25 * (1.0 - seated)) + hz)
	var y := _hips_want() - 0.022 * s * m - absf(_shift) * 0.006 * (1.0 - seated) - 0.010 * tired * (1.0 - seated)
	if seated < 0.98 and _kneel < 0.05:
		for x in 2:                                                  # a foot in the air counts by where it will come down, more and more
			var f: Dictionary = _feet[x]; var l := b.hip_limit(x, h)
			if f.on >= 0.0 and f.has("to"): var keep: Vector3 = b.foot_at[x]; b.foot_at[x] = inv * ((f.to as Vector3) - at); l = minf(l, lerpf(y, b.hip_limit(x, h), smoothstep(0.15, 0.9, _swung[x]))); b.foot_at[x] = keep
			y = minf(y, l)
	_hipy = lerpf(_hipy, y, 1.0 - exp(-d * (45.0 if y < _hipy else 12.0))) if not moving else y; h.y = _hipy + cos(g * 2.0 + 0.6) * -0.010 * s; b.hip = h
	b.head_yaw = _hy; b.head_pitch = _hp; b.head_roll = _hr; b.eye_yaw = _ey; b.eye_pitch = _ep; _shape("sit", seated)
var _reach := 0.0
var _lead := Vector3.ZERO                 ## how far ahead a foot is put while the chair rolls
var _swung := [0.0, 0.0]

func _light(d: float) -> void:
	_light_t -= d; if _light_t > 0.0: return
	var moved := at.distance_to(_light_at) > 0.35; _light_t = 0.25 if moved else 0.8
	if moved: _light_at = at; _level = people.light_at(at)
	var w: Vector3 = people.window_at(at); var l: Vector3 = people.lamp_at(self)
	for mi: MeshInstance3D in (look.far if _far else look.near) + props.values():
		mi.set_instance_shader_parameter("level", _level); mi.set_instance_shader_parameter("window", w); mi.set_instance_shader_parameter("lamp", l)
		if not String(mi.name).contains("hair") and not String(mi.name).contains("eyes"): mi.set_instance_shader_parameter("sit", _sit)

## Near or far copies of the figure.
func detail(far: bool, face_far: bool) -> void:
	if _far == far and look.get("ff", -1) == int(face_far): return
	_far = far; look["ff"] = int(face_far); _val.clear(); _light_t = 0.0
