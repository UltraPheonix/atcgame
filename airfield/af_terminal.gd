class_name AfTerminal
extends RefCounted
## The passenger terminal: a 1.26 km concourse under one undulating metal roof, a tall landside hall behind the control tower,
## and lower service wings. The tower rises through a 14 x 14 m well at (0, 95).

const A = preload("res://airfield/af_kit.gd")
const WHITE := Color(0.86, 0.86, 0.84); const ROOFC := Color(0.60, 0.625, 0.635); const GLASS := Color(0.42, 0.50, 0.53); const STONE := Color(0.72, 0.68, 0.61)
const DARK := Color(0.20, 0.215, 0.235); const MEMB := Color(0.62, 0.62, 0.60); const WOOD := Color(0.62, 0.45, 0.29)
const ZC := 104.0                    ## back of the concourse
const HALL := 214.0                  ## half length of the landside hall
const WELL := Rect2(-7, 88, 14, 14)

var root := Node3D.new()
var sg: AfSigns
var T: Dictionary = Airport.TERMINAL

static func roof_y(x: float, z: float) -> float:
	var t := clampf((z - 58.5) / (ZC - 58.5), 0.0, 1.0)
	return 11.9 + 3.9 * sin(PI * pow(t, 0.86)) + (0.35 + 1.25 * sin(PI * t)) * cos(TAU * (x - 5.0) / 90.0) + 0.9 * t

static func hall_y(x: float, z: float) -> float:
	var t := clampf((z - ZC) / 58.0, 0.0, 1.0)
	return 13.6 + 5.6 * pow(t, 1.25) + 0.9 * sin(PI * t) * cos(TAU * x / 71.33) - 2.2 * pow(absf(x) / HALL, 3.0) * t

func _init(signs: AfSigns) -> void:
	root.name = "Terminal"; sg = signs
	var x0: float = T.x0; var x1: float = T.x1; var z0: float = T.z0
	# three separate meshes so that the camera can cull what it does not see
	for seg in [["West", x0, -211.0], ["Centre", -211.0, 215.0], ["East", 215.0, x1]]:
		var k := A.new(); _concourse(k, seg[1], seg[2], z0)
		if seg[0] == "Centre": _hall(k)
		else: _wing(k, seg[1], seg[2], seg[0] == "West")
		root.add_child(k.spread(seg[0]))

func _concourse(k: AfKit, x0: float, x1: float, z0: float) -> void:
	var parts := [[x0, x1]] if x0 > 0.0 or x1 < 0.0 else [[x0, WELL.position.x], [WELL.end.x, x1]]
	for p in parts: _roof(k, p[0], p[1], 58.5, ZC)
	if parts.size() == 2:
		_roof(k, WELL.position.x, WELL.end.x, 58.5, WELL.position.y); _roof(k, WELL.position.x, WELL.end.x, WELL.end.y, ZC)
		_well(k)
	# facade in 6 m bays: stone base with doors, glass above, up to the soffit
	var n := int(round((x1 - x0) / 6.0)); var w := (x1 - x0) / n
	for i in n:
		var a := x1 - i * w; var b := a - w
		var ya := roof_y(a, z0) - 0.75; var yb := roof_y(b, z0) - 0.75; var ym := minf(ya, yb)
		var h := int(absf(b) / 6.0) % 7
		k.wall(Vector2(a, z0), Vector2(b, z0), 0.0, 4.2, STONE if h != 3 else DARK, A.PANEL if h != 3 else A.DOOR, 6.0)
		if h == 3 or h == 5: # baggage and service openings, lit inside
			k.quad(Vector3(a - 0.8, 3.5, z0 - 0.03), Vector3(b + 0.8, 3.5, z0 - 0.03), Vector3(b + 0.8, 0.05, z0 - 0.03), Vector3(a - 0.8, 0.05, z0 - 0.03), Color(0.30, 0.27, 0.22), A.PLAIN, 0.0, 0.55)
		k.wall(Vector2(a, z0), Vector2(b, z0), 4.2, ym, GLASS, A.CURTAIN, 4.9, 1.0)
		k.quad(Vector3(a, ya, z0), Vector3(b, yb, z0), Vector3(b, ym, z0), Vector3(a, ym, z0), WHITE, A.PAINT)
		# slim mast every second bay carrying the overhang
		if i % 2 == 0: k.beam(Vector3(a, 4.2, z0 - 0.25), Vector3(a, roof_y(a, 59.4) - 0.6, 59.6), 0.28, WHITE, A.PAINT)
	# horizontal sunshade and the ledge over the base
	k.box(Vector3((x0 + x1) * 0.5, 4.05, z0 - 0.45), Vector3(x1 - x0, 0.28, 0.9), WHITE, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	k.box(Vector3((x0 + x1) * 0.5, 8.95, z0 - 0.35), Vector3(x1 - x0, 0.10, 0.7), Color(0.55, 0.56, 0.57), A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)

func _roof(k: AfKit, x0: float, x1: float, z0: float, z1: float) -> void:
	var nx := maxi(2, int(ceil((x1 - x0) / 4.5))); var nz := maxi(2, int(ceil((z1 - z0) / 3.8)))
	k.sheet(x0, x1, z0, z1, nx, nz, roof_y, ROOFC, A.SEAM)
	if z0 < 60.0: # soffit and edge beam on the airside
		k.sheet(x0, x1, z0, minf(z1, 62.0), nx, 1, func(x, z): return roof_y(x, z) - 0.7, WOOD, A.PLAIN, 0.0, true, 0.35)
		for i in nx:
			var a := lerpf(x1, x0, float(i) / nx); var b := lerpf(x1, x0, float(i + 1) / nx)
			k.quad(Vector3(a, roof_y(a, z0) + 0.10, z0), Vector3(b, roof_y(b, z0) + 0.10, z0), Vector3(b, roof_y(b, z0) - 0.7, z0), Vector3(a, roof_y(a, z0) - 0.7, z0), WHITE, A.PAINT)
	_ribs(k, x0, x1, z0, z1, roof_y)
	# lens-shaped skylights on the wave crests
	if z1 - z0 < 40.0: return
	var c := ceilf((x0 - 5.0 + 12.0) / 90.0) * 90.0 + 5.0
	while c < x1 - 12.0:
		if absf(c) > 22.0:
			for i in 12:
				var u0 := -1.0 + i / 6.0; var u1 := -1.0 + (i + 1) / 6.0
				var w0 := 5.2 * (1.0 - u0 * u0); var w1 := 5.2 * (1.0 - u1 * u1); var za := 81.0 + u0 * 17.0; var zb := 81.0 + u1 * 17.0
				var y := func(x: float, z: float, u: float) -> float: return roof_y(x, z) + 0.18 + 0.75 * (1.0 - u * u) * (1.0 - pow(clampf(absf(x - c) / 5.3, 0.0, 1.0), 2.0))
				for s in [-1.0, 1.0]:
					var p := [Vector3(c, 0, za), Vector3(c + s * w0, 0, za), Vector3(c + s * w1, 0, zb), Vector3(c, 0, zb)]
					for q in 4: p[q].y = y.call(p[q].x, p[q].z, u0 if q < 2 else u1)
					if s > 0.0: k.quad(p[0], p[1], p[2], p[3], WHITE, A.SKYLIGHT, 0.0, 1.0, Vector2(0, za))
					else: k.quad(p[1], p[0], p[3], p[2], WHITE, A.SKYLIGHT, 0.0, 1.0, Vector2(0, za))
		c += 90.0

## Raised battens every nine metres give the big roof scale.
func _ribs(k: AfKit, x0: float, x1: float, z0: float, z1: float, f: Callable) -> void:
	var x := ceilf((x0 + 0.5) / 9.0) * 9.0
	var n := maxi(2, int(ceil((z1 - z0) / 5.0)))
	while x < x1 - 0.3:
		for i in n:
			var a := lerpf(z0, z1, float(i) / n); var b := lerpf(z0, z1, float(i + 1) / n); var ya: float = f.call(x, a) + 0.24; var yb: float = f.call(x, b) + 0.24
			var c := ROOFC.lightened(0.18)
			k.quad(Vector3(x - 0.16, ya, a), Vector3(x + 0.16, ya, a), Vector3(x + 0.16, yb, b), Vector3(x - 0.16, yb, b), c, A.PAINT)
			k.quad(Vector3(x - 0.16, ya, a), Vector3(x - 0.16, yb, b), Vector3(x - 0.16, yb - 0.3, b), Vector3(x - 0.16, ya - 0.3, a), c, A.PAINT)
			k.quad(Vector3(x + 0.16, yb, b), Vector3(x + 0.16, ya, a), Vector3(x + 0.16, ya - 0.3, a), Vector3(x + 0.16, yb - 0.3, b), c, A.PAINT)
		x += 9.0

func _well(k: AfKit) -> void:
	var r := WELL; var xa := r.position.x; var xb := r.end.x; var za := r.position.y; var zb := r.end.y
	# inner faces of the shaft opening and a raised kerb flashing around it
	for e in [[Vector2(xa, za), Vector2(xb, za)], [Vector2(xb, za), Vector2(xb, zb)], [Vector2(xb, zb), Vector2(xa, zb)], [Vector2(xa, zb), Vector2(xa, za)]]:
		var a: Vector2 = e[0]; var b: Vector2 = e[1]
		var n := 5
		for i in n:
			var p := a.lerp(b, float(i) / n); var q := a.lerp(b, float(i + 1) / n)
			var yp := roof_y(p.x, p.y) + 0.55; var yq := roof_y(q.x, q.y) + 0.55
			k.quad(Vector3(p.x, yp, p.y), Vector3(q.x, yq, q.y), Vector3(q.x, 0, q.y), Vector3(p.x, 0, p.y), STONE, A.PANEL)
			var o := (Vector2(0, 95) - (p + q) * 0.5).normalized() * -0.45; var ox := Vector3(o.x if absf(o.x) > absf(o.y) else 0.0, 0, o.y if absf(o.y) >= absf(o.x) else 0.0).normalized() * 0.45
			k.quad(Vector3(q.x, yq, q.y), Vector3(p.x, yp, p.y), Vector3(p.x, yp, p.y) + ox, Vector3(q.x, yq, q.y) + ox, WHITE, A.PAINT)
			k.quad(Vector3(q.x, yq, q.y) + ox, Vector3(p.x, yp, p.y) + ox, Vector3(p.x, yp - 0.9, p.y) + ox, Vector3(q.x, yq - 0.9, q.y) + ox, WHITE, A.PAINT)

func _hall(k: AfKit) -> void:
	var z1: float = T.z1; var edge := 162.0
	k.sheet(-HALL, HALL, ZC - 1.5, edge, 72, 14, hall_y, ROOFC.lerp(Color.WHITE, 0.15), A.SEAM)
	_ribs(k, -HALL, HALL, ZC - 1.5, edge, hall_y)
	k.sheet(-HALL, HALL, z1 - 6.0, edge, 72, 3, func(x, z): return hall_y(x, z) - 0.9, WOOD, A.PLAIN, 0.0, true, 0.45)
	var n := 72; var w := HALL * 2.0 / n
	for i in n:
		var a := -HALL + i * w; var b := a + w
		var ya := hall_y(a, z1) - 0.9; var yb := hall_y(b, z1) - 0.9
		k.wall(Vector2(a, z1), Vector2(b, z1), 0.0, 4.2, GLASS, A.CURTAIN, 4.2, 1.0)
		k.quad(Vector3(a, ya, z1), Vector3(b, yb, z1), Vector3(b, 4.2, z1), Vector3(a, 4.2, z1), GLASS, A.CURTAIN, 7.0, 1.0)
		for e in [[ZC - 1.5, 1.0], [edge, -1.0]]: # fascias
			var p := Vector3(a, hall_y(a, e[0]) + 0.1, e[0]); var q := Vector3(b, hall_y(b, e[0]) + 0.1, e[0]); var dn := Vector3(0, -1.0 if e[0] > 120.0 else -3.2, 0)
			if e[1] < 0.0: k.quad(p, q, q + dn, p + dn, WHITE, A.PAINT)
			else: k.quad(q, p, p + dn, q + dn, DARK, A.LOUVER)
		if i % 6 == 3: # branching columns under the canopy
			var f := Vector3(a, 0, 158.0); k.cyl(f, 0.42, 0.34, 7.5, 10, WHITE, A.PAINT, 0.0, false)
			for s in [[-5.5, -5.0], [5.5, -5.0], [-5.5, 2.8], [5.5, 2.8]]:
				var top := Vector3(a + s[0], 0, 158.0 + s[1]); top.y = hall_y(top.x, top.z) - 0.9; k.beam(f + Vector3(0, 7.2, 0), top, 0.30, WHITE, A.PAINT)
	for s in [-1.0, 1.0]: # glazed gables
		for j in 12:
			var za := lerpf(ZC, z1, j / 12.0); var zb := lerpf(ZC, z1, (j + 1) / 12.0); var x: float = s * (HALL - 2.0)
			var p := Vector3(x, hall_y(x, za) - 0.3, za); var q := Vector3(x, hall_y(x, zb) - 0.3, zb)
			if s < 0.0: k.quad(p, q, Vector3(x, 0, zb), Vector3(x, 0, za), GLASS, A.CURTAIN, 4.9, 1.0)
			else: k.quad(q, p, Vector3(x, 0, za), Vector3(x, 0, zb), GLASS, A.CURTAIN, 4.9, 1.0)
	# long rooflights following the hall
	for x in range(-192, 193, 48):
		for s in [-1.0, 1.0]:
			var a := x + (0.0 if s > 0.0 else -3.4)
			k.sheet(a, a + 3.4, 112.0, 146.0, 2, 9, func(q, z): return hall_y(q, z) + 0.35 - 0.10 * absf(q - x), WHITE, A.SKYLIGHT, 0.0, false, 1.0)
	# entrance names over the doors
	sg.text("HALDEN BAY INTERNATIONAL", Vector3(0, hall_y(0, edge) + 1.45, edge + 0.05), Vector3(0, 0, 1), 2.1, Color(0.95, 0.95, 0.93), 1.0)
	k.box(Vector3(0, hall_y(0, edge) - 0.1, edge - 0.25), Vector3(34.0, 0.35, 0.3), DARK, A.PAINT)
	for q in [["DEPARTURES", -95.0], ["ARRIVALS", 95.0]]:
		k.box(Vector3(q[1], 5.6, 157.4), Vector3(16, 1.7, 0.3), Color(0.05, 0.11, 0.20), A.PAINT); sg.text(q[0], Vector3(q[1], 6.45, 157.56), Vector3(0, 0, 1), 0.95, Color.WHITE, 1.0)

func _wing(k: AfKit, x0: float, x1: float, west: bool) -> void:
	# low block behind the concourse: baggage hall and offices, with plant on its roof
	var a := x0 if west else HALL - 1.0; var b := -HALL + 1.0 if west else x1
	var za := ZC - 0.5; var zb := 136.0; var h := 8.4
	k.wall(Vector2(a, zb), Vector2(b, zb), 0.0, h + 0.9, STONE, A.WINDOWS, 4.2); k.wall(Vector2(a, za), Vector2(a, zb), 0.0, h + 0.9, STONE, A.PANEL); k.wall(Vector2(b, zb), Vector2(b, za), 0.0, h + 0.9, STONE, A.PANEL)
	k.flat(Rect2(a, za, b - a, zb - za), h, MEMB, A.ROOF)
	k.wall(Vector2(b, zb - 0.4), Vector2(a, zb - 0.4), h, h + 0.9, STONE, A.PLAIN); k.flat(Rect2(a, zb - 0.4, b - a, 0.4), h + 0.9, WHITE, A.PAINT)
	# clerestory between the wave roof and the service block
	for i in int((b - a) / 9.0):
		var p := a + (i + 1) * 9.0; var q := a + i * 9.0
		k.quad(Vector3(q, roof_y(q, ZC) - 0.05, ZC), Vector3(p, roof_y(p, ZC) - 0.05, ZC), Vector3(p, h, ZC), Vector3(q, h, ZC), DARK, A.LOUVER)
	var rng := RandomNumberGenerator.new(); rng.seed = 21 if west else 22
	var x := a + 14.0
	while x < b - 16.0:
		var t := rng.randi() % 5
		if t == 0:
			for i in 6: # solar rows, tilted south
				for j in 2:
					var s0 := Vector3(x + j * 13.0, h + 0.35, 110.0 + i * 3.6); k.quad(s0 + Vector3(0, 0.75, 0), s0 + Vector3(12, 0.75, 0), s0 + Vector3(12, 0, 1.9), s0 + Vector3(0, 0, 1.9), Color.WHITE, A.SOLAR)
			x += 32.0
		elif t == 1:
			for i in 3: # chillers with fans
				k.box(Vector3(x + 3, h, 111.0 + i * 7.0), Vector3(8.0, 2.4, 3.6), Color(0.74, 0.75, 0.75), A.LOUVER, 0.0, Color(0.5, 0.5, 0.5), A.PAINT)
				for j in 3: k.cyl(Vector3(x + 0.5 + j * 2.5, h + 2.4, 111.0 + i * 7.0), 0.95, 0.95, 0.25, 12, Color(0.13, 0.13, 0.14))
			x += 14.0
		elif t == 2:
			k.box(Vector3(x + 6, h, 118), Vector3(13, 3.6, 8), Color(0.66, 0.67, 0.68), A.CORRUGATED, 0.0, MEMB, A.ROOF)
			k.beam(Vector3(x + 12.5, h + 1.2, 118), Vector3(x + 21, h + 1.2, 118), 1.2, Color(0.72, 0.73, 0.73), A.CHROME); k.beam(Vector3(x + 21, h + 1.8, 118), Vector3(x + 21, h, 118), 1.2, Color(0.72, 0.73, 0.73), A.CHROME)
			x += 25.0
		elif t == 3:
			for i in 5: k.box(Vector3(x + rng.randf_range(0, 14), h, rng.randf_range(107, 133)), Vector3(1.6, 1.1, 1.6), Color(0.70, 0.70, 0.69), A.PAINT)
			x += 17.0
		else:
			k.sheet(x, x + 16.0, 112.0, 126.0, 2, 1, func(q, _z): return h + 1.3 - 0.15 * absf(q - x - 8.0), WHITE, A.SKYLIGHT, 0.0, false, 0.8)
			k.box(Vector3(x + 8, h - 0.1, 119), Vector3(16, 0.35, 14), WHITE, A.PAINT); x += 21.0
	# loading docks on the landside
	x = a + 20.0
	while x < b - 14.0:
		k.box(Vector3(x, 3.6, zb + 1.2), Vector3(13, 0.25, 2.4), DARK, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
		for j in 3: k.wall(Vector2(x - 5.6 + j * 4.0, zb + 0.03), Vector2(x - 2.4 + j * 4.0, zb + 0.03), 0.9, 3.5, Color(0.80, 0.80, 0.78), A.DOOR, 3.2)
		x += 62.0
	# end wall of the concourse
	var xe: float = x0 if west else x1
	for j in 12:
		var z0 := lerpf(62.0, ZC, j / 12.0); var z1 := lerpf(62.0, ZC, (j + 1) / 12.0)
		var p := Vector3(xe, roof_y(xe, z0) - 0.05, z0); var q := Vector3(xe, roof_y(xe, z1) - 0.05, z1)
		if west: k.quad(p, q, Vector3(xe, 4.2, z1), Vector3(xe, 4.2, z0), GLASS, A.CURTAIN, 4.9, 1.0); k.wall(Vector2(xe, z0), Vector2(xe, z1), 0.0, 4.2, STONE, A.PANEL)
		else: k.quad(q, p, Vector3(xe, 4.2, z0), Vector3(xe, 4.2, z1), GLASS, A.CURTAIN, 4.9, 1.0); k.wall(Vector2(xe, z1), Vector2(xe, z0), 0.0, 4.2, STONE, A.PANEL)
