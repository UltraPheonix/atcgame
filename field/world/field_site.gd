class_name FieldSite
extends Node3D
## What his company has not opened yet at the big airport, and where its builders are at work (career/firm.gd, BAY in career/data/projects.gd): yellow crosses and dark lamps on a closed runway,
## barriers before closed stands, a digger, a roller, people and lamps where something is being built, half empty car parks. In free play nothing of it is there.

const A := preload("res://airfield/af_kit.gd")
const YELLOW := Color(0.95, 0.72, 0.04); const RED := Color(0.72, 0.05, 0.04); const WHITE := Color(0.88, 0.88, 0.86); const EARTH := Color(0.27, 0.19, 0.12); const STEEL := Color(0.55, 0.57, 0.58)
## Where the builders are: [middle, direction of the work, length]
const WORKS := {"stands_remote": [[Vector3(970, 0, 20), 90.0, 90.0]], "gates_west": [[Vector3(-474, 0, 12), 90.0, 130.0]], "gates_wide": [[Vector3(-204, 0, 8), 90.0, 120.0]], "cargo_apron": [[Vector3(-1178, 0, 8), 90.0, 120.0]],
	"second_runway": [[Vector3(-560, 0, -800), 90.0, 220.0], [Vector3(330, 0, -800), 90.0, 220.0], [Vector3(1120, 0, -800), 90.0, 220.0]]}
## Closed rows of stands: [stands, line in front of them, how far the sides reach]
const ROWS := [[["1", "2", "3", "4", "5", "6"], -24.0, 21.0], [["7", "8", "9", "10", "11", "12", "13"], -24.0, 28.0], [["34", "35", "36", "37", "38"], 4.0, 18.0], [["51", "52", "53", "54"], -26.0, 37.0]]
const PIECE := 2.1                      ## m, one barrier
const FEW_CARS := 0.4                   ## of the cars, before the car park is built
## The digger's day: part of the round, boom, stick, bucket, turn (degrees)
const DIG := [[0.0, -7.0, 20.0, 18.0, 0.0], [0.24, -9.0, -16.0, -46.0, 0.0], [0.38, 15.0, -18.0, -58.0, 0.0], [0.58, 17.0, -6.0, -56.0, 96.0], [0.70, 15.0, 20.0, 42.0, 100.0], [0.88, 8.0, 18.0, 20.0, 4.0], [1.0, -7.0, 20.0, 18.0, 0.0]]

class Spot extends RefCounted:
	var p := Vector3.ZERO; var h := 90.0; var len := 100.0; var digger: FieldVehicle; var roller: FieldVehicle; var vans: Array = []; var people: Array = []; var masts: Array = []; var t := 0.0; var s := 0.0; var way := 1.0
var spots: Array = []
var amber: Array = []                   ## places of the lamps on the barriers
var signs: Array = []                   ## the lit crosses at the ends of a closed runway
var extra: Array = []                   ## what a finished project has left standing there
var _key := "nothing"
var _clock := 0.0

func _init() -> void: name = "Site"
func reset() -> void: _key = "nothing"

static func building() -> Array: return Firm.it.co.s.projects_active.map(func(q: Dictionary) -> String: return str(q.id)) if Firm.live() else []

func advance(dt: float, cam: Camera3D, lights: FieldLights, sky: Dictionary) -> void:
	var live := Firm.live(); var key := "" if not live else "%s/%s/%s/%s" % [Firm.shut_stands(), Firm.shut_pairs(), building(), Firm.it.co.growth.has("workshop")]
	if key != _key: _key = key; _build(live)
	if not live: return
	_clock = fposmod(_clock + dt, 3600.0); var eye := cam.global_position if cam != null else Vector3(0, 81.7, 92); var night: float = sky.night
	if night > 0.12:
		for i in amber.size():
			var p: Vector3 = amber[i]; var on := pow(maxf(sin((_clock * 0.9 + i * 0.37) * TAU), 0.0), 0.5); lights.add(p, Color(1.0, 0.42, 0.04), 0.34, 1.6, lights.dim(eye.distance_to(p)) * on * night * 1.1)
	for p: Vector3 in signs:
		for k: Vector3 in [Vector3.ZERO, Vector3(0, 1.3, 1.3), Vector3(0, -1.3, 1.3), Vector3(0, 1.3, -1.3), Vector3(0, -1.3, -1.3)]: lights.add(p + k, Color(1.0, 0.80, 0.16), 0.5, 1.7, lights.dim(eye.distance_to(p)) * (0.25 + 0.9 * night) * (1.0 if fposmod(_clock, 2.5) < 2.0 else 0.15))
	for s: Spot in spots: _work(s, dt, cam, eye, lights, night)

# ------------------------------------------------------------------ work
func _work(s: Spot, dt: float, cam: Camera3D, eye: Vector3, lights: FieldLights, night: float) -> void:
	s.t = fposmod(s.t + dt / 17.0, 1.0); s.s += s.way * dt * 1.5
	if absf(s.s) > s.len * 0.36: s.way = -signf(s.s)
	var d := Units.dir(s.h); var q := s.digger; q.px = FieldKit.pixels(cam, q.pos, 9.0); q.detail(q.px > 12.0)
	if q.px > 12.0: _arm(q, s.t)
	s.roller.px = FieldKit.pixels(cam, s.roller.pos, 4.6); s.roller.detail(s.roller.px > 14.0); s.roller.place(s.p + d * s.s + Vector3(-d.z, 0, d.x) * 7.0, s.h, dt)
	for v: FieldVehicle in [s.digger, s.roller] + s.vans: v.px = FieldKit.pixels(cam, v.pos, 6.0); v.shine(lights, eye, 1.0 if v.kind in ["digger", "roller"] else 0.0, night, _clock)
	for i in s.people.size():
		var w: FieldVehicle = s.people[i]; var near := FieldKit.pixels(cam, w.pos, 1.8) > 9.0; w.detail(near)
		if near: var a := sin(_clock * (1.3 + i * 0.21) + i * 2.0); w.put("arm_L", w.rest("arm_L") * Transform3D(Basis(Vector3.RIGHT, 0.5 + 0.35 * a), Vector3.ZERO)); w.put("arm_R", w.rest("arm_R") * Transform3D(Basis(Vector3.RIGHT, 0.5 - 0.35 * a), Vector3.ZERO))
	if night > 0.2:
		for p: Vector3 in s.masts:
			var k := lights.dim(eye.distance_to(p)); for x in [-0.5, 0.5]: lights.add(p + Vector3(x, 0, 0), Color(1.0, 0.95, 0.84), 0.8, 2.4, k * night * 1.6)
			var to := (s.p - p) * Vector3(1, 0, 1); lights.pool(Vector3(p.x, 0, p.z) - to.normalized() * 3.0, to.normalized(), 46.0, 40.0, Color(1.0, 0.94, 0.82), k * night * 0.55)

func _arm(q: FieldVehicle, t: float) -> void:
	var i := 0; while t > DIG[i + 1][0]: i += 1
	var k := smoothstep(0.0, 1.0, (t - DIG[i][0]) / (DIG[i + 1][0] - DIG[i][0])); var a := []; for n in range(1, 5): a.append(deg_to_rad(lerpf(DIG[i][n], DIG[i + 1][n], k)))
	var h := q.rest("house"); var body := h * Transform3D(Basis(Vector3.UP, a[3]), Vector3.ZERO) * h.affine_inverse(); var x := Vector3.RIGHT
	var b := body * q.rest("boom") * Transform3D(Basis(x, a[0]), Vector3.ZERO); var s := b * q.rest("boom").affine_inverse() * q.rest("stick") * Transform3D(Basis(x, a[1]), Vector3.ZERO)
	q.put("house", body * h); q.put("boom", b); q.put("stick", s); q.put("bucket", s * q.rest("stick").affine_inverse() * q.rest("bucket") * Transform3D(Basis(x, a[2]), Vector3.ZERO))

# ------------------------------------------------------------------ what stands there
func _build(live: bool) -> void:
	for c in get_children(): c.queue_free()
	spots.clear(); amber.clear(); signs.clear(); extra.clear(); var af: Node = Game.main.mods.get("airfield") if Game.main != null and "mods" in Game.main else null
	if af != null and af.get("landside") != null: af.landside.share(FEW_CARS if live and not Firm.it.co.growth.has("car_park") else 1.0)
	if not live: return
	var rows := []; var shut := Firm.shut_stands(); var k := A.new(); var last: Variant = null
	for r: Array in ROWS:
		if not r[0][0] in shut: continue
		var a: Dictionary = Airport.stands[r[0][0]]; var b: Dictionary = Airport.stands[r[0][-1]]; var x0: float = minf(a.x, b.x) - r[2]; var x1: float = maxf(a.x, b.x) + r[2]; _row(rows, Vector3(x0, 0, r[1]), Vector3(x1, 0, r[1]))
		for e: Array in [[x0, last], [x1, null]]:      # its sides, but nothing between two closed rows that lie next to each other
			if e[1] != null and absf(x0 - float(e[1])) < 12.0: _row(rows, Vector3(float(e[1]) + PIECE, 0, r[1]), Vector3(x0 - PIECE, 0, r[1])); rows = rows.filter(func(t: Transform3D) -> bool: return not (absf(t.origin.x - float(e[1])) < 0.1 and t.origin.z > r[1] + 1.0)); continue
			_row(rows, Vector3(e[0], 0, r[1] + PIECE), Vector3(e[0], 0, a.z - 12.0))
		last = x1
	for p: String in Firm.shut_pairs():
		for id: String in Airport.nodes:
			var n: Dictionary = Airport.nodes[id]; if n.kind != "hold" or n.pair != p or n.p.z < Airport.PAIRS[p].z: continue
			var to := Vector3.BACK; for o: String in Airport.adj[id]: if absf(Airport.nodes[o].p.z - Airport.PAIRS[p].z) < absf(n.p.z - Airport.PAIRS[p].z): to = (Airport.nodes[o].p - n.p).normalized()
			var side := Vector3(-to.z, 0, to.x) * 12.0; _row(rows, n.p + to * 9.0 - side, n.p + to * 9.0 + side)
		_crosses(af, Airport.PAIRS[p])
		for x: float in [Airport.PAIRS[p].x0 + 30.0, Airport.PAIRS[p].x1 - 30.0]: _lit(k, Vector3(x, 0, Airport.PAIRS[p].z))
	if not rows.is_empty(): _barriers(rows)
	for id: String in building():
		for w: Array in WORKS.get(id, []): _spot(k, w)
	if Firm.it.co.growth.has("workshop"):
		for i in 3: _van(Vector3(FieldCrews.SOUTH_YARD.x + 27.0 + i * 3.4, 0, 62.0), 0.0, extra)
	if k.tris() > 0: var n := k.node("SiteThings"); add_child(n)

func _van(p: Vector3, h: float, into: Array) -> FieldVehicle: var v := FieldVehicle.new().setup("van"); add_child(v); v.place(p, h, 0.0); into.append(v); return v

## A row of red and white barriers, filled with water, one after the other
func _row(out: Array, a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(a.distance_to(b) / PIECE)); var d := (b - a).normalized()
	for i in n + 1:
		var p := a + d * i * PIECE; out.append(Transform3D(Basis(Vector3.UP, atan2(-d.z, d.x)), p))
		if i % 12 == 6: amber.append(p + Vector3(0, 1.25, 0))

func _barriers(rows: Array) -> void:
	for c in 2:
		var k := A.new(); var col: Color = [RED, WHITE][c]; var L := PIECE - 0.06
		var prof := [[0.30, 0.0], [0.30, 0.18], [0.16, 0.42], [0.11, 1.0]]
		for s: float in [-1.0, 1.0]:
			for i in 3: var a: Array = prof[i]; var b: Array = prof[i + 1]; k.quad(Vector3(-s * L * 0.5, a[1], s * a[0]), Vector3(-s * L * 0.5, b[1], s * b[0]), Vector3(s * L * 0.5, b[1], s * b[0]), Vector3(s * L * 0.5, a[1], s * a[0]), col, A.PAINT)
			k.box(Vector3(s * L * 0.5 - s * 0.02, 0.0, 0), Vector3(0.05, 0.98, 0.22), col, A.PAINT)
		k.box(Vector3(0, 0.99, 0), Vector3(L, 0.03, 0.24), col, A.PAINT); k.box(Vector3(0, 0.62, 0), Vector3(0.5, 0.10, 0.32), [WHITE, RED][c], A.PAINT)
		var m := k.multi("Barriers%d" % c, range(rows.size()).filter(func(i: int) -> bool: return i % 2 == c).map(func(i: int) -> Transform3D: return rows[i]), [], 2600.0, Settings.quality() >= 1); m.material_override = A.material(); add_child(m)

## Painted on the runway: both arms 36 m long, every 300 m, with a dark edge so that they stand out on light concrete
func _crosses(af: Node, q: Dictionary) -> void:
	var mat := _paint(af); if mat == null: return
	var ln := AfLines.new(); var n := int((q.x1 - q.x0 - 160.0) / 300.0)
	for i in n + 1:
		var c := Vector3(lerpf(q.x0 + 80.0, q.x1 - 80.0, float(i) / n), 0, q.z)
		for w: Array in [[6.4, 38.0, Color(0.03, 0.03, 0.03)], [4.8, 36.0, YELLOW]]:
			for s: float in [-1.0, 1.0]: ln.bar(c, Vector3(s, 0, 1).normalized(), w[1], w[0], w[2])
	add_child(ln.build(mat, "Crosses"))
func _paint(af: Node) -> Material:
	if af == null: return null
	for n: MeshInstance3D in af.find_children("*", "MeshInstance3D", true, false):
		if n.mesh == null or n.mesh.get_surface_count() == 0: continue
		var m := n.mesh.surface_get_material(0)
		if m is ShaderMaterial and m.shader != null and m.shader.resource_path.ends_with("airfield/lines.gdshader"): var o: ShaderMaterial = m.duplicate(); o.render_priority = m.render_priority + 1; return o
	return null

## The cross of lamps on a trailer, which turns everybody away who comes in to land
func _lit(k: AfKit, p: Vector3) -> void:
	k.box(p + Vector3(0, 0.45, 0), Vector3(1.5, 0.7, 2.6), YELLOW, A.PAINT); k.cyl(p + Vector3(0, 1.1, 0), 0.09, 0.09, 1.8, 8, STEEL, A.PAINT)
	for s: float in [-1.0, 1.0]: k.beam(p + Vector3(0, 2.0, -2.0 * s), p + Vector3(0, 6.0, 2.0 * s), 0.34, YELLOW, A.PAINT); k.beam(p + Vector3(0, 0.1, -1.6 * s), p + Vector3(0, 0.1, -1.0 * s), 0.5, Color(0.05, 0.05, 0.05), A.PAINT)
	signs.append(p + Vector3(0, 4.0, 0))

func _spot(k: AfKit, w: Array) -> void:
	var s := Spot.new(); s.p = w[0]; s.h = w[1]; s.len = w[2]; var d := Units.dir(s.h); var r := Vector3(-d.z, 0, d.x); var rng := RandomNumberGenerator.new(); rng.seed = int(s.p.x) + 7; s.t = rng.randf(); s.s = rng.randf_range(-0.3, 0.3) * s.len
	# new asphalt behind the roller, open ground before the digger, earth and gravel beside it
	k.flat(Rect2(s.p.x - s.len * 0.42, s.p.z + 3.0, s.len * 0.84, 8.5), 0.035, Color(0.055, 0.055, 0.058), A.PLAIN); var hole := s.p - d * s.len * 0.18 - r * 4.0
	k.flat(Rect2(hole.x - 9.0, hole.z - 3.2, 18.0, 6.4), 0.03, EARTH.darkened(0.25), A.PLAIN)
	for i in 5: var c := hole + d * rng.randf_range(-16, 14) - r * rng.randf_range(6.5, 9.5); k.cyl(c, rng.randf_range(2.2, 3.6), 0.25, rng.randf_range(1.2, 2.3), 9, EARTH if i < 3 else Color(0.48, 0.46, 0.42), A.PLAIN)
	s.digger = FieldVehicle.new().setup("digger", Color(0.90, 0.56, 0.02), Color(0.10, 0.10, 0.11)); add_child(s.digger); s.digger.place(hole + d * 8.5, fposmod(s.h + 180.0, 360.0), 0.0)
	s.roller = FieldVehicle.new().setup("roller", Color(0.90, 0.56, 0.02), Color(0.10, 0.10, 0.11)); add_child(s.roller); s.roller.place(s.p + d * s.s + r * 7.0, s.h, 0.0)
	var yard := s.p + d * s.len * 0.36 - r * 6.0
	for i in 2: _van(yard + d * (9.0 + i * 3.2), s.h + 90.0, s.vans)
	for i in 2:      # where they drink their coffee, and where the tools are
		var c := yard - d * (i * 7.4); var col: Color = [Color(0.10, 0.26, 0.46), Color(0.74, 0.74, 0.70)][i]; k.box(c, Vector3(6.1, 2.65, 2.5), col, A.CORRUGATED, 0.0, col.lightened(0.2), A.PLAIN)
		if i == 1: k.box(c + Vector3(-1.2, 1.1, 1.27), Vector3(1.5, 0.95, 0.04), Color(0.9, 0.82, 0.6), A.GLOW, 0.0, Color(0, 0, 0, 0), -1, true, 0.5); k.box(c + Vector3(1.6, 0.05, 1.27), Vector3(0.95, 2.05, 0.05), Color(0.28, 0.30, 0.32), A.PAINT)
	for i in 5:
		var at: Vector3 = [hole + d * 2.0 + r * 5.5, hole - d * 6.0 + r * 5.0, s.p + r * 13.5, s.p + d * 12.0 + r * 1.5, yard + r * 3.5][i] + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-0.6, 0.6)); var v := FieldVehicle.new().setup("person"); add_child(v); v.place(at, Units.hdg_of(hole - at) + rng.randf_range(-35, 35), 0.0); s.people.append(v)
	for e: float in [-1.0, 1.0]:
		var m := s.p + d * s.len * 0.30 * e + r * 15.0; k.box(m + Vector3(0, 0.3, 0), Vector3(1.3, 0.9, 1.9), YELLOW, A.PAINT); k.cyl(m + Vector3(0, 1.2, 0), 0.07, 0.05, 6.6, 8, STEEL, A.PAINT); k.box(m + Vector3(0, 7.6, 0), Vector3(1.5, 0.35, 0.2), Color(0.2, 0.2, 0.2), A.PAINT); s.masts.append(m + Vector3(0, 7.8, 0))
	spots.append(s)
