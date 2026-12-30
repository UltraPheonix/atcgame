class_name PeopleBody
extends RefCounted
## The skeleton of one person. Whoever moves it says where hips, feet, hands and eyes should be; arms and legs find their bends by themselves, so hands stay on
## the desk and feet on the floor whatever the rest of the body does. All places are in the space of the skeleton: feet on y = 0, the person looks along -z.

const ARM := ["clav", "uarm", "uarmt", "farm", "farmt", "hand"]
const LEG := ["thigh", "shin", "foot", "toes"]
## Bends of thumb, index, middle, ring and little finger: first joint, second, third
const FINGERS := {
	"soft": [[0.10, 0.12, 0.15], [0.28, 0.35, 0.20], [0.34, 0.42, 0.25], [0.40, 0.46, 0.28], [0.44, 0.46, 0.28]],
	"flat": [[0.0, 0.05, 0.05], [0.06, 0.12, 0.08], [0.08, 0.14, 0.08], [0.10, 0.16, 0.10], [0.12, 0.18, 0.10]],
	"keys": [[0.05, 0.15, 0.10], [0.42, 0.62, 0.30], [0.46, 0.68, 0.32], [0.46, 0.66, 0.32], [0.40, 0.58, 0.30]],
	"ball": [[0.12, 0.20, 0.10], [0.20, 0.42, 0.22], [0.22, 0.44, 0.22], [0.36, 0.50, 0.25], [0.44, 0.52, 0.25]],
	"grip": [[0.35, 0.45, 0.40], [1.05, 1.15, 0.55], [1.10, 1.20, 0.55], [1.12, 1.20, 0.55], [1.10, 1.15, 0.55]],
	"mug": [[0.20, 0.30, 0.30], [0.72, 0.85, 0.45], [0.78, 0.92, 0.45], [0.86, 0.95, 0.45], [0.92, 0.95, 0.45]],
	"point": [[0.35, 0.55, 0.50], [0.02, 0.06, 0.04], [1.15, 1.35, 0.80], [1.25, 1.40, 0.80], [1.25, 1.35, 0.80]],
	"tap": [[0.20, 0.30, 0.25], [0.12, 0.18, 0.10], [0.62, 0.80, 0.45], [0.80, 0.95, 0.50], [0.85, 0.95, 0.50]],
}

var sk: Skeleton3D
var tall := 1.8
var m := 1.0                                 ## size against somebody of 1.80 m
# what the owner of this body sets
var hip := Vector3.ZERO                      ## where the hips bone is
var pelvis := Vector3.ZERO                   ## turn of the hips: x forward tilt, y left turn, z to the right
var lean := 0.0                              ## the back over the hips, forward
var twist := 0.0                             ## the chest against the hips, to the left
var side := 0.0
var round_ := 0.0                            ## 0 upright .. 1 a tired, round back
var breath := 0.0
var head_yaw := 0.0                          ## where the head points: absolute, to the left
var head_pitch := 0.0                        ## up
var head_roll := 0.0
var eye_yaw := 0.0                           ## eyes against the head
var eye_pitch := 0.0
var foot_at := [Vector3.ZERO, Vector3.ZERO]  ## where the ankle stands over the floor
var foot_yaw := [0.0, 0.0]
var foot_pitch := [0.0, 0.0]                 ## above zero: heel up; below: toes up
var hand_at := [Vector3.ZERO, Vector3.ZERO]  ## the wrists
var hand_f := [Vector3.DOWN, Vector3.DOWN]   ## where the fingers point
var hand_w := [Vector3.RIGHT, Vector3.LEFT]  ## where the palm faces
var elbow := [Vector3(-0.5, -1.0, 0.35), Vector3(0.5, -1.0, 0.35)]
# found by pose()
var chest := Basis.IDENTITY
var shoulder := [Vector3.ZERO, Vector3.ZERO]
var knee := [Vector3.ZERO, Vector3.ZERO]
var hip_joint := [Vector3.ZERO, Vector3.ZERO]
var wrist := [Vector3.ZERO, Vector3.ZERO]
var hand_basis := [Basis.IDENTITY, Basis.IDENTITY]
var head_at := Vector3.ZERO
var head_basis := Basis.IDENTITY
# sizes
var rest := {}                               ## bone name -> rest place
var arm_len := 0.5
var leg_len := 0.88
var hips_y := 0.967
var eye_off := Vector3.ZERO                  ## between the eyes, from the head bone
var mouth_off := Vector3.ZERO
var _i := {}
var _arm := [[], []]; var _leg := [[], []]; var _fing := [[], []]
var _au: Array = [null, null]; var _al: Array = [null, null]; var _h0: Array = [null, null]; var _tu: Array = [null, null]; var _tl: Array = [null, null]
var _axis := [[], []]                        ## finger bend axes
var _curl := [[], []]
var _l1 := 0.25; var _l2 := 0.25; var _t1 := 0.42; var _t2 := 0.46
var _q := {}

func _init(s: Skeleton3D, height: float) -> void:
	sk = s; tall = height; m = height / 1.8
	for i in s.get_bone_count(): _i[s.get_bone_name(i)] = i; rest[s.get_bone_name(i)] = s.get_bone_global_rest(i).origin
	hips_y = rest.hips.y; _l1 = rest.uarmL.distance_to(rest.farmL); _l2 = rest.farmL.distance_to(rest.handL); arm_len = _l1 + _l2; _t1 = rest.thighL.distance_to(rest.shinL); _t2 = rest.shinL.distance_to(rest.footL); leg_len = _t1 + _t2
	eye_off = (rest.eyeL + rest.eyeR) * 0.5 - rest.head; mouth_off = eye_off + Vector3(0, -0.070 * m, -0.012 * m)
	for x in 2:
		var n: String = "LR"[x]; var u: Vector3 = (rest["farm" + n] - rest["uarm" + n]).normalized(); var l: Vector3 = (rest["hand" + n] - rest["farm" + n]).normalized(); var b := u.cross(l).normalized()
		_au[x] = Basis(u, b, u.cross(b)).transposed(); _al[x] = Basis(l, b, l.cross(b)).transposed()
		var f: Vector3 = (rest["f31" + n] - rest["hand" + n]).normalized(); var sd: Vector3 = rest["f21" + n] - rest["f51" + n]; sd = (sd - f * sd.dot(f)).normalized(); _h0[x] = Basis(f, sd, f.cross(sd)).transposed()
		var tu: Vector3 = (rest["shin" + n] - rest["thigh" + n]).normalized(); var tl: Vector3 = (rest["foot" + n] - rest["shin" + n]).normalized(); var kx := Vector3(-1, 0, 0); var ku := (kx - tu * kx.dot(tu)).normalized(); var kl := (kx - tl * kx.dot(tl)).normalized()
		_tu[x] = Basis(tu, ku, tu.cross(ku)).transposed(); _tl[x] = Basis(tl, kl, tl.cross(kl)).transposed()
		for a in ARM: _arm[x].append(_i[a + n])
		for a in LEG: _leg[x].append(_i[a + n])
		var palm: Vector3 = f.cross(sd) if x == 0 else sd.cross(f)
		for g in 5:
			var ids := []; for j in 3: ids.append(_i["f%d%d%s" % [g + 1, j + 1, n]])
			_fing[x].append(ids); _curl[x].append([-9.0, -9.0, -9.0]); var d: Vector3 = (rest["f%d3%s" % [g + 1, n]] - rest["f%d1%s" % [g + 1, n]]).normalized()
			_axis[x].append((d.cross(palm).normalized()) if g > 0 else d.cross((palm * 0.55 - sd * 0.85).normalized()).normalized())
	hip = rest.hips; foot_at = [Vector3(-0.1 * m, 0, 0), Vector3(0.1 * m, 0, 0)]

func _bone(i: int, parent: Basis, g: Basis) -> void: sk.set_bone_pose_rotation(i, (parent.transposed() * g).get_rotation_quaternion())

static func _frame(a: Vector3, b: Vector3) -> Basis: return Basis(a, b, a.cross(b))

## Writes the whole body (not fingers and face) into the skeleton.
func pose() -> void:
	var p := Basis(Vector3.UP, pelvis.y) * Basis(Vector3.RIGHT, -pelvis.x) * Basis(Vector3.BACK, -pelvis.z)
	sk.set_bone_pose_position(_i.hips, hip); _bone(_i.hips, Basis.IDENTITY, p)
	var lo := lean * 0.5 + round_ * 0.10; var hi := lean * 0.5 + round_ * 0.16 - breath * 0.012
	var g1 := p * Basis(Vector3.UP, twist * 0.25) * Basis(Vector3.RIGHT, -lo * 0.5) * Basis(Vector3.BACK, -side * 0.3)
	var g2 := g1 * Basis(Vector3.UP, twist * 0.35) * Basis(Vector3.RIGHT, -lo * 0.5) * Basis(Vector3.BACK, -side * 0.35)
	var g3 := g2 * Basis(Vector3.UP, twist * 0.40) * Basis(Vector3.RIGHT, -hi) * Basis(Vector3.BACK, -side * 0.35)
	_bone(_i.spine1, p, g1); _bone(_i.spine2, g1, g2); _bone(_i.spine3, g2, g3); chest = g3
	var r := rest; var s1: Vector3 = hip + p * (r.spine1 - r.hips); var s2: Vector3 = s1 + g1 * (r.spine2 - r.spine1); var s3: Vector3 = s2 + g2 * (r.spine3 - r.spine2)
	# neck and head share the way between the chest and where the person looks
	var qc := (g3 * Basis(Vector3.RIGHT, -0.10 - round_ * 0.22)).get_rotation_quaternion(); var hb := Basis(Vector3.UP, head_yaw) * Basis(Vector3.RIGHT, head_pitch) * Basis(Vector3.BACK, -head_roll); var qh := hb.get_rotation_quaternion()
	if qc.dot(qh) < 0.0: qh = -qh
	var n1 := Basis(qc.slerp(qh, 0.26)); var n2 := Basis(qc.slerp(qh, 0.56)); _bone(_i.neck1, g3, n1); _bone(_i.neck2, n1, n2); _bone(_i.head, n2, hb)
	head_at = s3 + g3 * (r.neck1 - r.spine3) + n1 * (r.neck2 - r.neck1) + n2 * (r.head - r.neck2); head_basis = hb
	var eq := (Basis(Vector3.UP, eye_yaw) * Basis(Vector3.RIGHT, eye_pitch)).get_rotation_quaternion(); sk.set_bone_pose_rotation(_i.eyeL, eq); sk.set_bone_pose_rotation(_i.eyeR, eq)
	for x in 2: _reach(x, s3, g3); _stand(x, p)

func _reach(x: int, s3: Vector3, g3: Basis) -> void:
	var n: String = "LR"[x]; var sx := -1.0 if x == 0 else 1.0; var ids: Array = _arm[x]; var c0: Vector3 = s3 + g3 * (rest["clav" + n] - rest.spine3); var up: Vector3 = g3.transposed() * (hand_at[x] - c0)
	var gc := g3 * Basis(Vector3.BACK, sx * clampf((up.y + 0.02) * 0.9, -0.03, 0.42)) * Basis(Vector3.UP, sx * clampf(-up.z * 0.35 - 0.05, 0.0, 0.22)) * Basis(Vector3.BACK, sx * breath * 0.012); _bone(ids[0], g3, gc)
	var s: Vector3 = c0 + gc * (rest["uarm" + n] - rest["clav" + n]); shoulder[x] = s; var to: Vector3 = hand_at[x] - s; var d := clampf(to.length(), absf(_l1 - _l2) + 0.03, arm_len * 0.997); var u := to.normalized()
	var ca := clampf((_l1 * _l1 + d * d - _l2 * _l2) / (2.0 * _l1 * d), -1.0, 1.0); var pole: Vector3 = g3 * (elbow[x] as Vector3); pole = pole - u * pole.dot(u); pole = pole.normalized() if pole.length() > 0.01 else g3.z
	var e: Vector3 = s + u * _l1 * ca + pole * _l1 * sqrt(1.0 - ca * ca); var w: Vector3 = s + u * d; wrist[x] = w
	var a := (e - s).normalized(); var b := (w - e).normalized(); var h := pole.cross(u).normalized(); var gu: Basis = _frame(a, h) * _au[x]; var gf: Basis = _frame(b, h) * _al[x]
	# the shoulder turns in less than the elbow, the wrist more than the elbow: skin does not wring
	var a0: Vector3 = gc * (_au[x] as Basis).transposed().x; var sw := Basis(Quaternion(a0, a)) * gc; var qs := sw.get_rotation_quaternion(); var qu := gu.get_rotation_quaternion()
	if qs.dot(qu) < 0.0: qu = -qu
	var g0 := Basis(qs.slerp(qu, 0.45)); _bone(ids[1], gc, g0); _bone(ids[2], g0, gu)
	var f: Vector3 = (hand_f[x] as Vector3).normalized(); var pw: Vector3 = hand_w[x]; var sd := (pw.cross(f) if x == 0 else f.cross(pw)).normalized(); var gh: Basis = Basis(f, sd, f.cross(sd)) * _h0[x]; hand_basis[x] = gh
	var ax: Vector3 = (_al[x] as Basis).transposed().x; var rel := (gf.transposed() * gh).get_rotation_quaternion(); var tw := Quaternion(ax.x * 0.0, 0, 0, 1.0); var dot := rel.x * ax.x + rel.y * ax.y + rel.z * ax.z; tw = Quaternion(ax.x * dot, ax.y * dot, ax.z * dot, rel.w)
	tw = tw.normalized() if tw.length_squared() > 1e-6 else Quaternion.IDENTITY
	if tw.w < 0.0: tw = -tw
	var g4 := gf * Basis(Quaternion.IDENTITY.slerp(tw, 0.12)); var g5 := gf * Basis(Quaternion.IDENTITY.slerp(tw, 0.62)); _bone(ids[3], gu, g4); _bone(ids[4], g4, g5); _bone(ids[5], g5, gh)

## The ankle over a foot that stands at q, turned, heel or toes lifted.
func ankle(x: int, q: Vector3, yaw: float, pitch: float) -> Vector3:
	var n: String = "LR"[x]; var h: float = rest["foot" + n].y; var ry := Basis(Vector3.UP, yaw); var c: Vector3 = (rest["toes" + n] - rest["foot" + n]) if pitch > 0.0 else Vector3(0, -h, 0.045 * m)
	return q + Vector3(0, h, 0) + ry * (c - Basis(Vector3.RIGHT, -pitch) * c)

func _stand(x: int, p: Basis) -> void:
	var n: String = "LR"[x]; var ids: Array = _leg[x]; var s: Vector3 = hip + p * (rest["thigh" + n] - rest.hips); hip_joint[x] = s; var w := ankle(x, foot_at[x], foot_yaw[x], foot_pitch[x]); var to := w - s; var d := clampf(to.length(), absf(_t1 - _t2) + 0.05, leg_len * 0.9985); var u := to.normalized()
	var ca := clampf((_t1 * _t1 + d * d - _t2 * _t2) / (2.0 * _t1 * d), -1.0, 1.0); var sx := -1.0 if x == 0 else 1.0; var pole := Basis(Vector3.UP, lerp_angle(pelvis.y, foot_yaw[x], 0.6)) * Vector3(sx * 0.10, 0.15, -1.0); pole = (pole - u * pole.dot(u)).normalized()
	var e: Vector3 = s + u * _t1 * ca + pole * _t1 * sqrt(1.0 - ca * ca); w = s + u * d; knee[x] = e; var h := pole.cross(u).normalized()
	var gt: Basis = _frame((e - s).normalized(), h) * _tu[x]; var gs: Basis = _frame((w - e).normalized(), h) * _tl[x]; var ry := Basis(Vector3.UP, foot_yaw[x]); var gf := ry * Basis(Vector3.RIGHT, -float(foot_pitch[x]))
	_bone(ids[0], p, gt); _bone(ids[1], gt, gs); _bone(ids[2], gs, gf); _bone(ids[3], gf, ry if foot_pitch[x] > 0.0 else gf)

## The highest the hips can be so that this foot still reaches the floor.
func hip_limit(x: int, at: Vector3) -> float:
	var n: String = "LR"[x]; var w := ankle(x, foot_at[x], foot_yaw[x], foot_pitch[x]); var o: Vector3 = Basis(Vector3.UP, pelvis.y) * (rest["thigh" + n] - rest.hips); var dx := Vector2(w.x - at.x - o.x, w.z - at.z - o.z).length(); var r := leg_len * 0.993
	return w.y + sqrt(maxf(r * r - dx * dx, 0.09)) - o.y

## Bends the fingers; only joints that changed are written.
func fingers(x: int, want: Array, k := 1.0, extra := PackedFloat32Array()) -> void:
	for g in 5:
		var add := extra[g] if extra.size() == 5 else 0.0; var cur: Array = _curl[x][g]
		for j in 3:
			var v: float = lerpf(maxf(cur[j], -0.2), want[g][j] + (add if j == 0 else add * 0.35), k) if cur[j] > -5.0 else want[g][j]
			if absf(v - cur[j]) < 0.012: continue
			cur[j] = v; sk.set_bone_pose_rotation(_fing[x][g][j], Quaternion(_axis[x][g], v))

func eyes() -> Vector3: return head_at + head_basis * eye_off
func mouth() -> Vector3: return head_at + head_basis * mouth_off
## Where a thing held in the hand is: the middle of the closed fist.
func fist(x: int) -> Transform3D:
	var n: String = "LR"[x]; var f: Vector3 = (_h0[x] as Basis).transposed().x; return Transform3D(hand_basis[x], wrist[x] + hand_basis[x] * ((rest["f31" + n] - rest["hand" + n]) * 0.86 + f * 0.0))
