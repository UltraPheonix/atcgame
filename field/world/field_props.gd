class_name FieldProps
extends Node3D
## Things that stand on the field: visibility sensors, wind masts, two garages for the teams, the substation with its power lines, the hydrant.
## Also stops the surveillance radar's aerial while it has failed.

const A = preload("res://airfield/af_kit.gd")
const RVR := {"09R/27L": [Vector3(-1040, 0, -512), Vector3(0, 0, -512), Vector3(1040, 0, -512)], "09L/27R": [Vector3(-700, 0, -688), Vector3(100, 0, -688), Vector3(900, 0, -688)]}     ## west, middle, east
const WIND := {"09R": Vector3(-1250, 0, -516), "27L": Vector3(1250, 0, -516), "09L": Vector3(-1080, 0, -684), "27R": Vector3(1300, 0, -684)}
const SUBSTATION := Vector3(1430, 0, 95)
const HYDRANT := Vector3(-806, 0, 38)
const ORANGE := Color(0.80, 0.27, 0.06); const WHITE := Color(0.84, 0.84, 0.82); const STEEL := Color(0.62, 0.64, 0.65); const CONC := Color(0.62, 0.61, 0.58); const GREY := Color(0.52, 0.55, 0.56); const DARK := Color(0.16, 0.17, 0.18); const CERAMIC := Color(0.36, 0.20, 0.13)

var doors := {}                         ## yard is south -> [MeshInstance3D per bay]
var _cups: MultiMeshInstance3D
var _vanes: MultiMeshInstance3D
var _turn := {}
var _dir := {}
var _dish: Node3D
var _dish_at := NAN
var lamps: Array = []                   ## [position, colour, power, period (0 steady), what] for the lights
var _gate := 0.0
var _field := A.new()                   ## what never moves, in two pieces: on the field, and the substation far in the east
var _east := A.new()

func _init() -> void:
	name = "Props"; _sensors(); _wind_masts(); _garage(true); _garage(false); _substation()
	add_child(_field.spread("Field")); add_child(_east.spread("Substation")); add_child(A.shades()); _field = null; _east = null
	for e in WIND: _turn[e] = 0.0; _dir[e] = 270.0

func _sensors() -> void:
	var k := _field
	for pair in RVR: for p in RVR[pair]:
		k.box(p - Vector3(0, 0.05, 0), Vector3(1.8, 0.2, 1.8), CONC); k.cyl(p + Vector3(0, 0.1, 0), 0.07, 0.06, 2.35, 8, ORANGE, A.PAINT); k.box(p + Vector3(0, 0.75, 0.16), Vector3(0.42, 0.55, 0.2), WHITE, A.PAINT)
		k.beam(p + Vector3(-0.95, 2.45, 0), p + Vector3(0.95, 2.45, 0), 0.09, WHITE, A.PAINT)                  # two heads that look past each other
		for s in [-1.0, 1.0]: k.beam(p + Vector3(s * 0.95, 2.45, 0), p + Vector3(s * 1.05, 2.36, -0.42), 0.08, WHITE, A.PAINT); k.box(p + Vector3(s * 1.08, 2.18, -0.52), Vector3(0.20, 0.24, 0.34), DARK, A.PAINT)
		k.beam(p + Vector3(0.9, 0, 0.9), p + Vector3(0.9, 1.1, 0.9), 0.05, ORANGE, A.PAINT); k.box(p + Vector3(0, 2.52, 0), Vector3(0.10, 0.14, 0.10), Color(0.5, 0.02, 0.02), A.PAINT); lamps.append([p + Vector3(0, 2.62, 0), Color(1, .05, .03), 0.5, 0.0, "rvr_" + pair])

func _wind_masts() -> void:
	var k := _field
	for e in WIND:
		var p: Vector3 = WIND[e]; k.box(p - Vector3(0, 0.05, 0), Vector3(1.4, 0.25, 1.4), CONC); k.box(p + Vector3(0.6, 0, 0), Vector3(0.5, 1.2, 0.3), WHITE, A.PAINT)
		for i in 5: k.cyl(p + Vector3(0, 0.2 + i * 1.96, 0), 0.085 - i * 0.008, 0.077 - i * 0.008, 1.96, 8, ORANGE if i % 2 == 0 else WHITE, A.PAINT)
		k.beam(p + Vector3(-0.9, 9.95, 0), p + Vector3(0.9, 9.95, 0), 0.06, STEEL)
		for a in 3: var d := Vector3(cos(a * TAU / 3.0), 0, sin(a * TAU / 3.0)); k.beam(p + Vector3(0, 6.8, 0), p + d * 3.4, 0.022, STEEL)
		lamps.append([p + Vector3(0, 10.25, 0), Color(1, .05, .03), 0.8, 0.0, "wind_" + e])
	var c := A.new()
	c.cyl(Vector3.ZERO, 0.03, 0.03, 0.18, 8, DARK, A.PAINT)
	for a in 3: var d := Vector3(cos(a * TAU / 3.0), 0, sin(a * TAU / 3.0)); c.beam(Vector3(0, 0.16, 0), d * 0.30 + Vector3(0, 0.16, 0), 0.022, DARK, A.PAINT); c.box(d * 0.36 + Vector3(0, 0.08, 0), Vector3(0.15, 0.15, 0.15), DARK, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	var v := A.new(); v.cyl(Vector3.ZERO, 0.03, 0.03, 0.2, 8, DARK, A.PAINT); v.beam(Vector3(0, 0.2, 0.45), Vector3(0, 0.2, -0.55), 0.03, DARK, A.PAINT); v.box(Vector3(0, 0.02, 0.52), Vector3(0.02, 0.36, 0.34), ORANGE, A.PAINT)
	_cups = FieldKit.multi(c.mesh(), WIND.size()); _vanes = FieldKit.multi(v.mesh(), WIND.size())
	for m in [_cups, _vanes]: m.material_override = A.material(); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(m)      # a hand across, ten metres up

## Six bays with roller doors, light inside, a workshop at the end, a yard of concrete that meets the taxiway or the apron.
func _garage(south: bool) -> void:
	var k := _field; var y := FieldCrews.yard(south); var w := FieldCrews.BAY * 6.0; var x0 := y.x - w * 0.5; var x1 := y.x + w * 0.5; var z0 := y.z; var z1 := y.z + 16.0; var h := 6.4 if south else 5.6; var band := Color(0.03, 0.24, 0.40)
	k.wall(Vector2(x0, z0), Vector2(x0, z1), 0.0, h, GREY, A.CORRUGATED); k.wall(Vector2(x1, z1), Vector2(x1, z0), 0.0, h, GREY, A.CORRUGATED); k.wall(Vector2(x0, z1), Vector2(x1, z1), 0.0, h, GREY, A.CORRUGATED)
	k.wall(Vector2(x1, z0), Vector2(x0, z0), 4.6, h, band, A.CORRUGATED); k.box(Vector3(y.x, 5.35 if south else 4.95, z0 - 0.12), Vector3(9.0, 0.62 if south else 0.42, 0.10), WHITE, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, false, 0.35)
	k.quad(Vector3(x0 - 0.5, h + 0.02, z0 - 0.7), Vector3(x0 - 0.5, h + 1.1, z1 + 0.4), Vector3(x1 + 0.5, h + 1.1, z1 + 0.4), Vector3(x1 + 0.5, h + 0.02, z0 - 0.7), Color(0.68, 0.70, 0.71), A.SEAM); k.quad(Vector3(x1 + 0.5, h + 0.02, z0 - 0.7), Vector3(x1 + 0.5, h + 1.1, z1 + 0.4), Vector3(x0 - 0.5, h + 1.1, z1 + 0.4), Vector3(x0 - 0.5, h + 0.02, z0 - 0.7), Color(0.68, 0.70, 0.71), A.SEAM)
	for s in [x0, x1]: k.tri(Vector3(s, h, z0), Vector3(s, h + 1.1, z1), Vector3(s, h, z1), GREY); k.tri(Vector3(s, h, z0), Vector3(s, h, z1), Vector3(s, h + 1.1, z1), GREY)
	for i in 7: k.box(Vector3(x0 + i * FieldCrews.BAY, 0, z0), Vector3(0.5, 4.7, 0.5), WHITE, A.PAINT)
	k.flat(Rect2(x0, z0, w, 16.0), 0.02, Color(0.42, 0.42, 0.40), A.PLAIN, 0.0, 0.25); k.wall(Vector2(x0 + 0.1, z1 - 0.1), Vector2(x1 - 0.1, z1 - 0.1), 0.0, h, Color(0.66, 0.64, 0.58), A.CORRUGATED, 0.0, 0.40)
	for i in 6: k.box(Vector3(x0 + (i + 0.5) * FieldCrews.BAY, 5.2, z0 + 6.0), Vector3(0.3, 0.1, 6.0), Color(1, 0.95, 0.85), A.GLOW, 0.0, Color(0, 0, 0, 0), -1, true, 1.0)
	var yd := Rect2(x0 - 4.0, z0 - (0.0 if south else 27.0), w + 8.0, 0.1 if south else 27.0)
	if not south: k.flat(yd, -0.028, Color(0.50, 0.49, 0.46), A.PANEL, 7.5); k.cyl(Vector3(x1 + 4.0, 0, z0 + 8.0), 2.6, 2.6, 7.0, 20, WHITE, A.PAINT); k.cyl(Vector3(x1 + 4.0, 7.0, z0 + 8.0), 2.6, 0.3, 1.1, 20, WHITE, A.PAINT)       # brine tank
	else: k.cyl(Vector3(x1 + 2.6, 0, z0 + 11.0), 1.7, 1.7, 5.0, 18, WHITE, A.PAINT); k.cyl(Vector3(x1 + 2.6, 5.0, z0 + 11.0), 1.7, 0.2, 0.7, 18, WHITE, A.PAINT)
	k.box(Vector3(x0 - 1.8, 0, z0 + 6.0), Vector3(2.6, 1.6, 6.0), Color(0.10, 0.25, 0.42), A.PAINT)
	for q in [x0 + 2.0, x1 - 2.0]: lamps.append([Vector3(q, h - 0.5, z0 - 0.5), Color(1.0, .78, .50), 0.8, 0.0, "yard"])
	var d := A.new(); d.wall(Vector2(FieldCrews.BAY * 0.5 - 0.2, 0), Vector2(-FieldCrews.BAY * 0.5 + 0.2, 0), 0.0, 4.6, Color(0.80, 0.80, 0.77), A.CORRUGATED); d.wall(Vector2(FieldCrews.BAY * 0.5 - 0.5, -0.03), Vector2(-FieldCrews.BAY * 0.5 + 0.5, -0.03), 2.2, 2.9, Color(0.3, 0.34, 0.36), A.WINDOWS, 1.0)
	var mesh := d.mesh(); doors[south] = []
	for i in 6: var m := MeshInstance3D.new(); m.mesh = mesh; m.material_override = A.material(); m.position = Vector3(x0 + (i + 0.5) * FieldCrews.BAY, 0, z0 - 0.05); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(m); doors[south].append(m)

func _lattice(k: AfKit, p: Vector3, h: float, w0: float, w1: float, col: Color, step := 0.0) -> void:
	var n := maxi(3, int(h / (w0 * 0.95))) if step == 0.0 else int(h / step); var c := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]; var at := func(i: int, q: int) -> Vector3: var f := float(i) / n; var w := lerpf(w0, w1, pow(f, 0.8)) * 0.5; return p + Vector3(c[q].x * w, h * f, c[q].y * w)
	for i in n: for q in 4: k.beam(at.call(i, q), at.call(i + 1, q), 0.10, col); k.beam(at.call(i, q), at.call(i + 1, (q + 1) % 4), 0.05, col)

func _bushing(k: AfKit, p: Vector3, h: float) -> void:
	for i in 5: k.cyl(p + Vector3(0, h * i / 5.0, 0), 0.17, 0.10, h / 5.0, 8, CERAMIC, A.PAINT)
	k.cyl(p + Vector3(0, h, 0), 0.05, 0.05, 0.25, 6, STEEL, A.PAINT)

func _transformer(k: AfKit, p: Vector3) -> void:
	k.box(p - Vector3(0, 0.05, 0), Vector3(7.4, 0.35, 5.4), CONC); k.box(p + Vector3(0, 0.3, 0), Vector3(4.2, 2.9, 2.3), Color(0.40, 0.44, 0.42), A.PAINT); k.box(p + Vector3(0, 3.2, 0), Vector3(4.4, 0.18, 2.5), Color(0.36, 0.40, 0.38), A.PAINT)
	for s in [-1.0, 1.0]:
		for i in 9: k.box(p + Vector3(-1.7 + i * 0.42, 0.6, s * 1.75), Vector3(0.07, 2.2, 0.85), Color(0.44, 0.48, 0.46), A.PAINT)            # cooling fins
	k.cyl(p + Vector3(1.7, 3.9, 0), 0.01, 0.01, 0.01, 6, STEEL); k.beam(p + Vector3(-1.5, 4.25, 1.0), p + Vector3(1.5, 4.25, 1.0), 0.75, Color(0.40, 0.44, 0.42), A.PAINT)
	for i in 3: _bushing(k, p + Vector3(-1.3 + i * 1.3, 3.35, -0.55), 1.55)
	for s in [-1.0, 1.0]: k.box(p + Vector3(s * 4.6, 0, 0), Vector3(0.3, 5.2, 6.2), CONC, A.PANEL)          # fire walls

## Two incoming lines, two transformers, busbars on ceramic posts, a brick switch house, a fence, and pylons that walk away over the fields.
func _substation() -> void:
	var k := _east; var o := SUBSTATION; k.flat(Rect2(o.x - 27, o.z - 19, 54, 38), -0.03, Color(0.50, 0.49, 0.45), A.PLAIN)
	for i in 2: _transformer(k, o + Vector3(-9.0 + i * 14.0, 0, -5.0))
	k.box(o + Vector3(-19, 0, 8), Vector3(11, 3.6, 9), Color(0.50, 0.33, 0.26), A.PANEL, 0.0, Color(0.55, 0.55, 0.52), A.ROOF); k.box(o + Vector3(-19, 0.1, 3.45), Vector3(1.2, 2.2, 0.08), Color(0.10, 0.25, 0.42), A.PAINT)
	for z in [6.0, 13.0]:                                                   # portals with busbars
		for x in [-9.0, 6.0, 21.0]: _lattice(k, o + Vector3(x, 0, z), 8.6, 0.9, 0.5, STEEL)
		k.beam(o + Vector3(-9, 8.5, z), o + Vector3(21, 8.5, z), 0.42, STEEL)
		for i in 6: var x := -6.5 + i * 2.4 + (3.2 if i > 2 else 0.0); _hang(k, o + Vector3(x, 8.3, z)); k.beam(o + Vector3(x, 6.9, 6.0), o + Vector3(x, 6.9, 13.0), 0.05, DARK)
	for i in 6: var x := -10.3 + (i % 3) * 1.3 + (14.0 if i > 2 else 0.0); _bushing(k, o + Vector3(x, 0.2 + 2.3, 2.0), 1.4); k.beam(o + Vector3(x, 0, 2.0), o + Vector3(x, 2.5, 2.0), 0.12, STEEL); k.beam(o + Vector3(x, 4.1, 2.0), o + Vector3(x, 5.1, -5.5), 0.04, DARK); k.beam(o + Vector3(x, 4.1, 2.0), o + Vector3(-6.5 + i * 2.4 + (3.2 if i > 2 else 0.0), 6.9, 6.0), 0.04, DARK)
	var c := [Vector2(-27, -19), Vector2(27, -19), Vector2(27, 19), Vector2(-27, 19)]
	for i in 4:
		var a: Vector2 = c[i]; var b: Vector2 = c[(i + 1) % 4]; var n := int(a.distance_to(b) / 3.0)
		for j in n + 1: var q := a.lerp(b, float(j) / n); k.beam(o + Vector3(q.x, 0, q.y), o + Vector3(q.x, 2.5, q.y), 0.06, STEEL)
		for y in [0.3, 0.9, 1.5, 2.1, 2.45]: k.beam(o + Vector3(a.x, y, a.y), o + Vector3(b.x, y, b.y), 0.02, STEEL)
	var w := k; var way := [[Vector3(1424, 8.6, 110), Vector3(1500, 0, 262), Vector3(1665, 0, 520), Vector3(1880, 0, 800), Vector3(2130, 0, 1080)], [Vector3(1446, 8.6, 110), Vector3(1640, 0, 214), Vector3(1960, 0, 300), Vector3(2300, 0, 345)]]
	for l in way:
		var tops := [l[0]]; var d := Vector3.RIGHT
		for i in range(1, l.size()):
			d = (l[i] - l[i - 1]).normalized(); d.y = 0.0; var r := Vector3(-d.z, 0, d.x); _lattice(w, l[i], 25.0, 4.2, 0.9, STEEL, 3.1)
			for y in [17.0, 20.5]: w.beam(l[i] + Vector3(0, y, 0) - r * 4.4, l[i] + Vector3(0, y, 0) + r * 4.4, 0.28, STEEL); for s in [-1.0, 1.0]: _hang(w, l[i] + Vector3(0, y, 0) + r * 4.2 * s)
			tops.append(l[i] + Vector3(0, 15.7, 0))
		for i in tops.size() - 1:
			var a: Vector3 = tops[i]; var b: Vector3 = tops[i + 1]; var r := Vector3(-(b - a).z, 0, (b - a).x).normalized(); var sag := a.distance_to(b) * 0.022
			for s in [-1.0, 1.0]: for h: float in ([0.0, 3.5] if i > 0 else [0.0]): _wire(w, a, b, r * float(s), 4.2 * minf(1.0, i + 0.5), h, sag)

func _wire(k: AfKit, a: Vector3, b: Vector3, side: Vector3, w0: float, h: float, sag: float) -> void:
	var prev := a + side * w0 + Vector3(0, h, 0)
	for j in range(1, 9): var f := j / 8.0; var q := a.lerp(b, f) + side * lerpf(w0, 4.2, f) + Vector3(0, h - sag * 4.0 * f * (1.0 - f), 0); k.beam(prev, q, 0.045, DARK); prev = q

func _hang(k: AfKit, p: Vector3) -> void:
	for i in 4: k.cyl(p - Vector3(0, 0.35 + i * 0.3, 0), 0.13, 0.05, 0.14, 7, Color(0.42, 0.52, 0.50), A.PAINT)

# ------------------------------------------------------------------ every frame
func advance(f: AirportField, dt: float, crews: FieldCrews, lights: FieldLights, sky: Dictionary, eye: Vector3) -> void:
	var i := 0
	for e in WIND:
		var v := f.true_wind(Vector2(WIND[e].x, WIND[e].z)); var kt := v.length()
		if not f.faults.has("wind_" + e): _turn[e] = fposmod(_turn[e] + minf(kt * 0.55, 14.0) * dt, TAU); _dir[e] += Units.turn(_dir[e], fposmod(Units.hdg_of(Vector3(-v.x, 0, -v.y)) + 5.0 * sin(sky.t * 1.7 + i), 360.0)) * (1.0 - exp(-dt * 2.5))
		_cups.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _turn[e]), WIND[e] + Vector3(-0.85, 9.98, 0))); _vanes.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, Units.yaw(_dir[e])), WIND[e] + Vector3(0.85, 9.98, 0))); i += 1
	# doors: open while something is about to leave or come home
	for south in doors:
		for b in 6:
			var open := false
			for t in crews.teams:
				if t.south != south: continue
				for u in t.units:
					if u.bay != b or t.team == "ops" and south: continue
					if u.v.pos.distance_to(FieldCrews.bay_pos(south, b)) < 46.0 and not u.done or t.mode == "out" and t.job.state == "driving" and u.s < 40.0: open = true
			var m: MeshInstance3D = doors[south][b]; var y := move_toward(m.scale.y, 0.08 if open else 1.0, dt * 0.45)
			if absf(y - m.scale.y) > 0.0001: m.scale.y = y; m.position.y = 4.6 * (1.0 - y); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if y > 0.999 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON      # behind a closed door nobody sees where the sun falls
	var power := f.has_power(); var night: float = sky.night
	for l in lamps:
		var on: float = 1.0 if power else 0.0
		if String(l[4]).begins_with("wind_") and f.faults.has(l[4]): on = 0.0
		if l[4] == "yard": on *= clampf(night * 1.5, 0.0, 1.0)
		else: on *= lerpf(0.25, 1.0, night)
		if on > 0.01: lights.add(l[0], l[1], 0.35, 1.5, l[2] * on * lights.dim(eye.distance_to(l[0])))
		if l[4] == "yard" and on > 0.05: lights.pool(l[0] * Vector3(1, 0, 1) + Vector3(0, 0, 3), Vector3(0, 0, -1), 26.0, 26.0, Color(1.0, .74, .44), on * 0.20 * lights.dim(eye.distance_to(l[0])))
	# the supply in use has a white lamp over its transformer, a dead one is red
	for q in [["north", -9.0], ["south", 5.0]]:
		var dead := f.faults.has("feed_" + q[0]); var p := SUBSTATION + Vector3(q[1], 5.35, -7.5)
		lights.add(p, Color(1, .06, .03) if dead else Color(.9, .95, 1.0), 0.4, 1.4, lights.dim(eye.distance_to(p)) * lerpf(0.4, 1.0, night) * ((1.0 if fposmod(sky.t, 1.2) < 0.6 else 0.05) if dead else (0.8 if f.grid == q[0] else 0.12)))

## The aerial is turned by airfield/airfield.gd every frame; while it has failed it is put back. Call late in the frame.
func hold_radar(f: AirportField) -> void:
	if _dish == null or not is_instance_valid(_dish):
		var af: Variant = Game.main.mods.get("airfield") if Game.main != null and "mods" in Game.main else null
		if af == null: af = get_tree().root.find_child("Airfield", true, false) if is_inside_tree() else null
		if af != null and "buildings" in af and af.buildings != null: _dish = af.buildings.dish
	if _dish == null: return
	var bad := f.faults.has("radar") or not f.has_power()
	if bad and is_nan(_dish_at): _dish_at = _dish.rotation.y
	elif not bad: _dish_at = NAN
	if bad: _dish.rotation.y = _dish_at
