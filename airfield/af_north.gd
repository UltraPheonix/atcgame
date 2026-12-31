class_name AfNorth
extends RefCounted
## The other side of the runways, along the perimeter road: rescue helicopters, the second fire station, the flying club, the weather and radar site,
## boathouses. All of it lower than 18 m and more than 190 m from the runway, only the dome on its mast is higher. What the controller sees behind the runways.

const A = preload("res://airfield/af_kit.gd")
const B = preload("res://airfield/af_buildings.gd")
const N := Vector3(0, 0, -1); const S := Vector3(0, 0, 1)
const RED := Color(0.60, 0.075, 0.055); const BARN := Color(0.50, 0.10, 0.075); const OCHRE := Color(0.80, 0.56, 0.20); const HELI := Vector3(-800, 0, -1120); const FIRE := Vector3(-215, 0, -1128); const CLUB := Vector3(330, 0, -1125); const DOME := Vector3(620, 0, -1160); const BOATS := Vector3(960, 0, -1168)

var root := Node3D.new()
var sg: AfSigns
var lt: AfLights

static func roads(add: Callable) -> void:
	for q in [[HELI.x + 40.0, -1100.0], [FIRE.x + 34.0, -1094.0], [CLUB.x - 70.0, -1090.0], [DOME.x, -1150.0], [BOATS.x, -1158.0]]: add.call([[q[0], -1238], [q[0], q[1]]], 5.5, "plain")
	add.call([[FIRE.x, -1106], [FIRE.x, -1010], [FIRE.x + 60, -960], [FIRE.x + 60, -820]], 9.0, "plain")      # the engines go straight to the runway

static func paving() -> Array:
	return [{"r": Rect2(HELI.x - 42, HELI.z + 18, 96, 46), "k": "road"}, {"r": Rect2(HELI.x + 28, HELI.z - 34, 34, 52), "k": "road"}, {"r": Rect2(FIRE.x - 36, FIRE.z + 15, 74, 30), "k": "road"}, {"r": Rect2(FIRE.x + 27, FIRE.z - 26, 20, 40), "k": "road"},
		{"r": Rect2(CLUB.x - 86, CLUB.z + 13, 172, 34), "k": "road"}, {"r": Rect2(DOME.x - 16, DOME.z - 14, 34, 26), "k": "road"}, {"r": Rect2(BOATS.x - 34, BOATS.z + 8, 62, 16), "k": "road"}]

static func paint(ln: AfLines) -> void:
	for x in [HELI.x - 18.0, HELI.x + 16.0]:
		var z := HELI.z + 42.0; for i in 32: var a := TAU * i / 32.0; var b := TAU * (i + 1) / 32.0; ln.line(Vector3(x + 9 * cos(a), 0, z + 9 * sin(a)), Vector3(x + 9 * cos(b), 0, z + 9 * sin(b)), 0.5, AfLines.WHITE)
		for s in [-1.6, 1.6]: ln.line(Vector3(x + s, 0, z - 3), Vector3(x + s, 0, z + 3), 0.8, AfLines.WHITE)
		ln.line(Vector3(x - 1.6, 0, z), Vector3(x + 1.6, 0, z), 0.8, AfLines.WHITE)
	for i in 10: ln.line(Vector3(HELI.x + 31.0 + i * 3.0, 0, HELI.z - 33.0), Vector3(HELI.x + 31.0 + i * 3.0, 0, HELI.z - 27.5), 0.12, AfLines.WHITE)
	for i in 6: ln.line(Vector3(FIRE.x + 28.5 + i * 3.0, 0, FIRE.z - 25.0), Vector3(FIRE.x + 28.5 + i * 3.0, 0, FIRE.z - 19.5), 0.12, AfLines.WHITE)

func _init(signs: AfSigns, lights: AfLights) -> void:
	root.name = "North"; sg = signs; lt = lights
	var w := A.new(); _heli(w); _fire(w); root.add_child(w.spread("NorthWest")); var e := A.new(); _club(e); _dome(e); _boats(e); root.add_child(e.spread("NorthEast")); _cars()

## A gabled shed with its ridge along z (gable towards the airport) or along x.
func _shed(k: AfKit, p: Vector3, s: Vector3, rise: float, wall: Color, pat: int, roof: Color, along_x := false, trim := Color(0.86, 0.86, 0.84)) -> void:
	var was := k.xf; k.xf = was * Transform3D(Basis(Vector3.UP, PI * 0.5 if along_x else 0.0), p); var hx := (s.z if along_x else s.x) * 0.5; var hz := (s.x if along_x else s.z) * 0.5; var h := s.y; var o := 0.6
	k.box(Vector3.ZERO, Vector3(hx * 2, h, hz * 2), wall, pat, 3.2)
	for f in [-1.0, 1.0]:
		k.quad(Vector3(f * (hx + o), h - o * rise / hx, hz * f + o * f), Vector3(f * (hx + o), h - o * rise / hx, -hz * f - o * f), Vector3(0, h + rise, -hz * f - o * f), Vector3(0, h + rise, hz * f + o * f), roof, A.SEAM)
		if f > 0.0: k.tri(Vector3(-hx, h, hz), Vector3(0, h + rise, hz), Vector3(hx, h, hz), wall, pat if pat != A.WINDOWS else A.PAINT)
		else: k.tri(Vector3(hx, h, -hz), Vector3(0, h + rise, -hz), Vector3(-hx, h, -hz), wall, pat if pat != A.WINDOWS else A.PAINT)
		for z in [-hz - o, hz + o]: k.beam(Vector3(f * (hx + o), h - o * rise / hx - 0.06, z), Vector3(0, h + rise - 0.06, z), 0.26, trim, A.PAINT)
	k.xf = was

func _lamp(p: Vector3, warm := true) -> void: lt.lamp(p, AfLights.WARM if warm else AfLights.WHITE, 0.9, AfLights.LANDSIDE)

func _heli(k: AfKit) -> void:
	var c := HELI; var z1 := c.z + 15.0; var wall := Color(0.80, 0.81, 0.80)
	_shed(k, c, Vector3(45, 10.6, 30), 3.4, wall, A.CORRUGATED, Color(0.42, 0.44, 0.46), true)
	k.wall(Vector2(c.x - 22.55, z1 + 0.06), Vector2(c.x + 22.55, z1 + 0.06), 8.6, 10.4, B.ORANGE, A.PAINT); sg.text("RESCUE HELICOPTERS", Vector3(c.x - 3, 9.5, z1 + 0.10), S, 1.25, Color(0.97, 0.97, 0.95), 0.85)
	for i in 3: # three bays, the middle one open and lit
		var a := c.x - 20.5 + i * 13.0
		if i != 1: k.wall(Vector2(a, z1 + 0.05), Vector2(a + 12.0, z1 + 0.05), 0.0, 7.8, Color(0.88, 0.88, 0.86), A.DOOR, 3.0); k.wall(Vector2(a + 1, z1 + 0.09), Vector2(a + 11, z1 + 0.09), 4.2, 5.4, Color(0.3, 0.34, 0.36), A.WINDOWS, 2.8)
		else: k.wall(Vector2(a, z1 + 0.05), Vector2(a + 12.0, z1 + 0.05), 0.0, 7.8, Color(0.36, 0.33, 0.28), A.PLAIN, 0.0, 0.9)
	k.box(Vector3(c.x + 30.5, 0, c.z + 2), Vector3(16, 7.0, 22), Color(0.36, 0.38, 0.40), A.WINDOWS, 3.5, B.MEMB, A.ROOF); k.box(Vector3(c.x + 30.5, 7.0, c.z + 8), Vector3(9, 3.2, 8), Color(0.42, 0.50, 0.53), A.CURTAIN, 3.2, B.MEMB, A.ROOF); k.box(Vector3(c.x + 30.5, 10.2, c.z + 8), Vector3(10, 0.4, 9), B.WHITE, A.PAINT, 0.0, B.MEMB, A.ROOF, true)
	k.beam(Vector3(c.x + 34, 10.6, c.z + 5), Vector3(c.x + 34, 17.4, c.z + 5), 0.14, B.STEEL); for y in [13.0, 15.0]: k.beam(Vector3(c.x + 33.2, y, c.z + 5), Vector3(c.x + 34.8, y, c.z + 5), 0.05, B.STEEL)
	for q in [Vector3(c.x - 40, 0, c.z + 4), Vector3(c.x - 40, 0, c.z - 3)]: k.xf = Transform3D(Basis(Vector3.BACK, PI * 0.5), q + Vector3(3.5, 1.9, 0)); k.cyl(Vector3.ZERO, 1.35, 1.35, 7.0, 16, B.WHITE, A.PAINT); k.xf = Transform3D.IDENTITY; k.box(q, Vector3(4.6, 0.6, 2.2), B.CONC, A.PANEL)
	for i in 4: k.box(Vector3(c.x - 30.0 - i * 2.7, 0, c.z - 12.0), Vector3(2.44, 2.6, 6.06), [B.ORANGE, Color(0.1, 0.25, 0.5), B.STEEL, Color(0.24, 0.36, 0.22)][i], A.CORRUGATED)
	var red := HeliView.make(Color("d8322a"), Color("f4f4f0")); _take(k, red, Transform3D(Basis(Vector3.UP, 2.6), Vector3(c.x - 18, 0, c.z + 42))); red.free()
	var yel := HeliView.make(Color("e0a81c"), Color("1c2a3a")); _take(k, yel, Transform3D(Basis(Vector3.UP, 3.3), Vector3(c.x - 1.5, 0, z1 + 4.5))); yel.free()
	for x in [-21.0, -7.0, 7.0, 21.0]: _lamp(Vector3(c.x + x, 8.3, z1 + 0.6), false)
	_lamp(Vector3(c.x + 30.5, 5.0, c.z + 13.6)); lt.lamp(Vector3(c.x + 34, 17.6, c.z + 5), AfLights.RED, 0.8, AfLights.OBSTRUCTION); _sock(k, Vector3(c.x + 62, 0, c.z + 44))

func _fire(k: AfKit) -> void:
	var c := FIRE; var z1 := c.z + 12.0
	k.box(c, Vector3(40, 7.4, 24), Color(0.60, 0.30, 0.22), A.PANEL, 0.0, B.MEMB, A.ROOF); k.box(c + Vector3(0, 7.4, 0), Vector3(40.7, 0.7, 24.7), B.WHITE, A.PAINT, 0.0, B.MEMB, A.ROOF)
	for i in 5:
		var a := c.x - 18.6 + i * 7.3; k.wall(Vector2(a, z1 + 0.05), Vector2(a + 5.6, z1 + 0.05), 0.0, 5.4, RED, A.DOOR, 5.0); k.wall(Vector2(a + 0.4, z1 + 0.09), Vector2(a + 5.2, z1 + 0.09), 2.4, 3.4, Color(0.25, 0.3, 0.32), A.GLOW, 0.0, 0.3)
		k.wall(Vector2(a - 0.3, z1 + 0.04), Vector2(a + 5.9, z1 + 0.04), 5.4, 5.9, B.WHITE, A.PAINT); _lamp(Vector3(a + 2.8, 6.3, z1 + 0.7), false)
	k.box(Vector3(c.x + 27, 0, c.z), Vector3(14, 10.0, 20), B.WHITE, A.WINDOWS, 3.3, B.MEMB, A.ROOF); k.box(Vector3(c.x + 28, 10.0, c.z + 4), Vector3(7.6, 3.6, 7.6), Color(0.42, 0.50, 0.53), A.CURTAIN, 3.4, B.MEMB, A.ROOF); k.box(Vector3(c.x + 28, 13.6, c.z + 4), Vector3(8.8, 0.45, 8.8), B.WHITE, A.PAINT, 0.0, B.MEMB, A.ROOF, true)
	k.box(Vector3(c.x - 27, 0, c.z - 4), Vector3(5, 15.0, 5), Color(0.60, 0.30, 0.22), A.PANEL, 0.0, B.MEMB, A.ROOF); for y in [4.0, 7.6, 11.2]: k.wall(Vector2(c.x - 28.2, c.z - 1.45), Vector2(c.x - 25.8, c.z - 1.45), y, y + 1.8, B.DARK, A.LOUVER)      # the tower where the hoses dry
	k.wall(Vector2(c.x - 12, z1 + 0.10), Vector2(c.x + 12, z1 + 0.10), 6.1, 7.3, RED, A.PAINT); sg.text("FIRE STATION NORTH", Vector3(c.x, 6.7, z1 + 0.14), S, 0.85, Color.WHITE, 0.8)
	lt.lamp(Vector3(c.x - 27, 15.4, c.z - 4), AfLights.RED, 0.8, AfLights.OBSTRUCTION)
	# where they practise: a dummy of a plane, black from soot
	var d := Vector3(c.x - 92, 0, c.z + 20); k.disc(0.03, 0.1, 6, B.DARK); k.xf = Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis(), d + Vector3(0, 2.6, -11)); k.cyl(Vector3.ZERO, 1.7, 1.7, 22, 14, Color(0.17, 0.13, 0.11), A.PAINT); k.xf = Transform3D.IDENTITY
	k.box(d + Vector3(0, 2.0, 0), Vector3(20, 0.35, 3.4), Color(0.19, 0.14, 0.12), A.PAINT); k.box(d + Vector3(0, 4.0, -9.6), Vector3(0.3, 4.2, 2.6), Color(0.17, 0.13, 0.11), A.PAINT); for x in [-5.5, 5.5]: k.box(d + Vector3(x, 0, 1.0), Vector3(1.5, 2.0, 3.6), Color(0.22, 0.15, 0.12), A.PAINT)

func _club(k: AfKit) -> void:
	var c := CLUB; var cols := [Color(0.72, 0.73, 0.70), BARN, Color(0.36, 0.44, 0.46), Color(0.74, 0.70, 0.58), Color(0.46, 0.50, 0.44), Color(0.70, 0.72, 0.73)]
	for i in 6:
		var x := c.x - 72.0 + i * 23.5 + (6.0 if i > 2 else 0.0); var h := 5.2 + 0.5 * (i % 3); _shed(k, Vector3(x, 0, c.z), Vector3(19, h, 22), 2.4, cols[i], A.CORRUGATED, [Color(0.42, 0.44, 0.45), Color(0.30, 0.31, 0.32), Color(0.50, 0.30, 0.24)][i % 3])
		var z := c.z + 11.05; if i == 3: k.wall(Vector2(x - 8, z), Vector2(x + 8, z), 0.0, 4.6, Color(0.34, 0.30, 0.25), A.PLAIN, 0.0, 0.8)
		else: k.wall(Vector2(x - 8, z), Vector2(x + 8, z), 0.0, 4.6, Color(0.86, 0.86, 0.84), A.DOOR, 4.0)
		_lamp(Vector3(x, 5.4, z + 0.5), i % 2 == 0)
	_shed(k, Vector3(c.x - 96, 0, c.z + 2), Vector3(12, 5.6, 16), 3.0, OCHRE, A.WINDOWS, Color(0.16, 0.16, 0.17)); k.box(Vector3(c.x - 96, 0, c.z + 13), Vector3(12, 0.4, 6), Color(0.44, 0.32, 0.21), A.PLAIN); sg.text("HALDEN FLYING CLUB", Vector3(c.x - 96, 5.05, c.z + 10.1), S, 0.62, Color(0.96, 0.95, 0.90), 0.7)
	for x in [-5.9, 0.0, 5.9]: k.beam(Vector3(c.x - 96 + x, 0.4, c.z + 15.8), Vector3(c.x - 96 + x, 3.1, c.z + 15.8), 0.14, B.WHITE, A.PAINT)
	k.box(Vector3(c.x - 96, 3.1, c.z + 13.1), Vector3(12.6, 0.16, 6.2), Color(0.16, 0.16, 0.17), A.PAINT); _lamp(Vector3(c.x - 96, 2.9, c.z + 13))
	for q in [[-60, 28, 20.0], [-38, 30, -15.0], [-12, 27, 8.0], [22, 30, 30.0], [52, 28, -22.0]]: _glider(k, Vector3(c.x + q[0], 0, c.z + q[1]), q[2])
	_sock(k, Vector3(c.x + 92, 0, c.z + 34))

## A small plane tied down, seen from a kilometre away: body, high wing, tail.
func _glider(k: AfKit, p: Vector3, hdg: float) -> void:
	k.xf = Transform3D(Basis(Vector3.UP, deg_to_rad(hdg)), p); var w := Color(0.88, 0.88, 0.86); var r: Color = [Color(0.65, 0.10, 0.08), Color(0.08, 0.22, 0.48), Color(0.10, 0.36, 0.24)][absi(int(p.x)) % 3]
	k.box(Vector3(0, 0.75, 0.2), Vector3(1.05, 1.15, 3.2), w, A.CARPAINT); k.box(Vector3(0, 1.0, 3.2), Vector3(0.5, 0.55, 4.2), r, A.CARPAINT); k.box(Vector3(0, 1.95, -0.1), Vector3(10.6, 0.14, 1.45), w, A.CARPAINT); k.box(Vector3(0, 1.35, 5.1), Vector3(3.2, 0.08, 0.9), w, A.CARPAINT); k.box(Vector3(0, 1.35, 5.2), Vector3(0.1, 1.3, 1.0), r, A.CARPAINT)
	for x in [-1.1, 1.1]: k.box(Vector3(x, 0, 0.7), Vector3(0.18, 0.5, 0.45), B.DARK); k.xf = Transform3D.IDENTITY

func _dome(k: AfKit) -> void:
	var c := DOME; var h := 25.0
	for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		var a := Vector3(c.x + q[0] * 3.6, 0, c.z + q[1] * 3.6); var b := Vector3(c.x + q[0] * 2.6, h, c.z + q[1] * 2.6); k.beam(a, b, 0.42, B.WHITE, A.PAINT); k.box(a, Vector3(1.3, 0.5, 1.3), B.CONC, A.PANEL); var o := Vector3(c.x - q[1] * 3.6, 0, c.z + q[0] * 3.6)
		for i in 5: var y0 := h * i / 5.0; var y1 := h * (i + 1) / 5.0; k.beam(a.lerp(b, i / 5.0), (o as Vector3).lerp(Vector3(c.x - q[1] * 2.6, h, c.z + q[0] * 2.6), (i + 1) / 5.0), 0.16, B.WHITE, A.PAINT); k.beam(a.lerp(b, (i + 1) / 5.0), (o as Vector3).lerp(Vector3(c.x - q[1] * 2.6, h, c.z + q[0] * 2.6), (i + 1) / 5.0), 0.16, B.WHITE, A.PAINT)
	k.box(Vector3(c.x, h, c.z), Vector3(9.6, 0.5, 9.6), B.STEEL, A.PAINT, 0.0, B.STEEL, A.ROOF, true); k.xf = Transform3D(Basis(), c)
	var R := 5.0; var rows := 10; var cy := h + 3.9 # a ball of panels
	var ball := func(a: float, t: float) -> Vector3: return Vector3(R * cos(t) * cos(a), cy + R * sin(t), R * cos(t) * sin(a))
	for i in rows:
		var t0 := lerpf(-0.88, PI * 0.5, float(i) / rows); var t1 := lerpf(-0.88, PI * 0.5, float(i + 1) / rows)
		for j in 20: var a0 := TAU * j / 20.0; var a1 := TAU * (j + 1) / 20.0; k.quad(ball.call(a0, t0), ball.call(a1, t0), ball.call(a1, t1), ball.call(a0, t1), Color(0.90, 0.90, 0.88).darkened(0.05 * ((i + j) % 2)), A.PAINT)
	k.xf = Transform3D.IDENTITY; k.box(c + Vector3(11, 0, 4), Vector3(8, 3.2, 12), B.WHITE, A.CORRUGATED, 0.0, B.MEMB, A.ROOF); k.box(c + Vector3(11, 3.2, 1), Vector3(2.4, 1.2, 2.4), B.STEEL, A.LOUVER); lt.lamp(c + Vector3(0, cy + R + 0.3, 0), AfLights.RED, 1.0, AfLights.OBSTRUCTION); _lamp(c + Vector3(7.6, 2.8, 4))
	for x in [-9.0, -6.5]: k.beam(c + Vector3(x, 0, 8), c + Vector3(x, 9.0, 8), 0.12, B.STEEL)

## Red wooden boathouses with white trim, the rescue boat on its trailer.
func _boats(k: AfKit) -> void:
	var c := BOATS
	for i in 4: _shed(k, Vector3(c.x - 24 + i * 12.5, 0, c.z), Vector3(9, 3.8, 14), 3.4, [BARN, OCHRE, BARN, Color(0.84, 0.83, 0.79)][i], A.CORRUGATED, [Color(0.22, 0.22, 0.23), Color(0.40, 0.17, 0.12)][i % 2]); k.wall(Vector2(c.x - 26.6 + i * 12.5, c.z + 7.05), Vector2(c.x - 21.4 + i * 12.5, c.z + 7.05), 0.0, 3.4, B.WHITE if i != 3 else BARN, A.DOOR, 2.6); _lamp(Vector3(c.x - 24 + i * 12.5, 4.2, c.z + 7.6))
	var b := c + Vector3(24, 0, 15); k.box(b + Vector3(0, 0.9, 0), Vector3(2.7, 1.3, 9.0), B.ORANGE, A.CARPAINT); k.box(b + Vector3(0, 2.2, -0.6), Vector3(2.0, 1.7, 2.8), B.WHITE, A.CARPAINT); k.box(b, Vector3(2.0, 0.6, 5.0), B.DARK, A.PAINT)
	for i in 3: k.box(c + Vector3(-31 + i * 0.4, 0, 10 + i * 2.2), Vector3(3.4, 0.9, 1.6), Color(0.52, 0.40, 0.27), A.PLAIN)

func _sock(k: AfKit, p: Vector3) -> void:
	k.beam(p, p + Vector3(0, 8.5, 0), 0.16, B.WHITE, A.PAINT); k.beam(p + Vector3(0.2, 8.3, 0), p + Vector3(3.6, 7.6, 0.4), 0.75, B.ORANGE, A.PAINT)

func _cars() -> void:
	var land := AfLandside; var xf := []; var cl := []; var rng := RandomNumberGenerator.new(); rng.seed = 12
	for q in [[HELI.x + 32.5, HELI.z - 30.2, 9, 0.8], [FIRE.x + 30.0, FIRE.z - 22.2, 5, 0.9]]:
		for i in int(q[2]): if rng.randf() < q[3]: xf.append(Transform3D(Basis(Vector3.UP, PI if rng.randf() < 0.3 else 0.0), Vector3(q[0] + i * 3.0, 0, q[1]))); cl.append([Color(0.82, 0.82, 0.80, 0), Color(0.12, 0.13, 0.14, 0), Color(0.45, 0.06, 0.05, 0), Color(0.12, 0.20, 0.34, 0), Color(0.50, 0.52, 0.53, 0)][rng.randi() % 5])
	for i in 12: xf.append(Transform3D(Basis(Vector3.UP, rng.randf_range(1.2, 1.9)), Vector3(CLUB.x - 112 + (i % 2) * 5.6, 0, CLUB.z - 12 + (i / 2) * 3.1))); cl.append(Color.from_hsv(rng.randf(), rng.randf_range(0.0, 0.5), rng.randf_range(0.15, 0.8), 0.0))
	root.add_child(land.car_far().multi("NorthCars", xf, cl, 4000.0, false))

## A model of single bodies becomes part of one mesh.
func _take(k: AfKit, n: Node3D, at: Transform3D) -> void:
	for c in n.get_children():
		if not c is Node3D: continue
		var t: Transform3D = at * (c as Node3D).transform
		if c is MeshInstance3D and c.mesh != null and c.name != "beacon" and c != n.get("beacon"):
			var a: Array = (c.mesh as Mesh).surface_get_arrays(0); var m: StandardMaterial3D = c.material_override; var base := k.v.size(); var col := m.albedo_color; col.a = 0.0; var nb := t.basis.inverse().transposed(); var pat := float(A.GLASS if m.roughness < 0.2 else A.CARPAINT)
			for v in a[Mesh.ARRAY_VERTEX]: k.v.append(t * v); k.c.append(col); k.uv.append(Vector2(v.x, 1.0)); k.uv2.append(Vector2(pat, 0.0))
			for v in a[Mesh.ARRAY_NORMAL]: k.n.append((nb * v).normalized())
			for i in a[Mesh.ARRAY_INDEX]: k.ix.append(base + i)
		_take(k, c, t)
