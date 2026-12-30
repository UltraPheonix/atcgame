class_name AfBuildings
extends RefCounted
## Hangars, cargo sheds, fire station, fuel farm, general aviation, navigation aids, light masts and approach light structures.

const A = preload("res://airfield/af_kit.gd")
const WHITE := Color(0.84, 0.84, 0.82); const GREY := Color(0.58, 0.60, 0.61); const DARK := Color(0.22, 0.235, 0.25); const CONC := Color(0.62, 0.61, 0.58)
const MEMB := Color(0.60, 0.60, 0.58); const STEEL := Color(0.66, 0.67, 0.68); const ORANGE := Color(0.80, 0.27, 0.06); const N := Vector3(0, 0, -1); const S := Vector3(0, 0, 1)
## Apron light masts: [x, z, heading the lamps face, height]
const MASTS := [[-558.0, 60.0, 0.0], [-474.0, 60.0, 0.0], [-390.0, 60.0, 0.0], [-276.0, 60.0, 0.0], [-204.0, 60.0, 0.0], [-132.0, 60.0, 0.0], [-46.0, 60.0, 0.0], [46.0, 60.0, 0.0], [132.0, 60.0, 0.0], [204.0, 60.0, 0.0], [276.0, 60.0, 0.0], [360.0, 60.0, 0.0], [444.0, 60.0, 0.0], [528.0, 60.0, 0.0], [612.0, 60.0, 0.0],
	[772.0, 61.0, 0.0], [880.0, 61.0, 0.0], [988.0, 61.0, 0.0], [1066.0, 61.0, 0.0], [1204.0, 30.0, 40.0], [1348.0, 30.0, 320.0], [-1327.0, 66.0, 20.0], [-1252.0, 72.0, 0.0], [-1177.0, 72.0, 0.0], [-1102.0, 72.0, 0.0], [-1030.0, 66.0, 340.0], [-974.0, 64.0, 40.0], [-672.0, 66.0, 330.0], [708.0, 62.0, 0.0]]

var root := Node3D.new()
var sg: AfSigns
var lt: AfLights
var dish: Node3D                       ## rotating radar antenna
var floods: Array[SpotLight3D] = []
var haze_mat := ShaderMaterial.new()
var beacon_pos := Vector3(706, 33.4, 176)

func _init(signs: AfSigns, lights: AfLights) -> void:
	root.name = "Buildings"; sg = signs; lt = lights
	var w := A.new(); _hangar(w, -942.0, 80.0, "MERIDIAN TECHNICAL", Color(0.10, 0.20, 0.36), 0.42); _hangar(w, -716.0, 80.0, "NORTHCOAST", Color(0.06, 0.32, 0.34), 0.0)
	_fire_station(w); root.add_child(w.node("Maintenance"))
	var c := A.new(); _cargo(c); root.add_child(c.node("Cargo"))
	var e := A.new(); _ga(e); _fuel(e); _beacon_mast(e); root.add_child(e.node("EastSide"))
	var f := A.new(); _nav(f); _als(f); root.add_child(f.node("NavAids"))
	var m := A.new(); _masts(m); root.add_child(m.node("Masts")); _flood_haze()
	_radar()

func _obst(p: Vector3) -> void: lt.lamp(p, AfLights.RED, 0.8, AfLights.OBSTRUCTION)

func _hangar(k: AfKit, x: float, w: float, title: String, band: Color, open: float) -> void:
	var z0 := 76.0; var z1 := 154.0; var hw := w * 0.5; var ey := 17.5; var rise := 6.5
	var arc := func(px: float, _z: float) -> float: return ey + rise * (1.0 - pow((px - x) / hw, 2.0))
	k.sheet(x - hw - 0.6, x + hw + 0.6, z0 - 1.2, z1 + 0.6, 18, 12, arc, Color(0.68, 0.70, 0.71), A.SEAM)
	for i in 5: k.sheet(x - hw * 0.72, x + hw * 0.72, z0 + 12.0 + i * 13.0, z0 + 14.4 + i * 13.0, 10, 1, func(a, b): return arc.call(a, b) + 0.12, WHITE, A.SKYLIGHT, 0.0, false, 0.7)
	for s in [-1.0, 1.0]: # side walls with a glazed strip
		var p := Vector2(x + s * hw, z0 if s < 0.0 else z1); var q := Vector2(x + s * hw, z1 if s < 0.0 else z0)
		k.wall(p, q, 0.0, 3.0, CONC, A.PANEL); k.wall(p, q, 3.0, 12.2, GREY, A.CORRUGATED); k.wall(p, q, 12.2, 14.6, Color(0.45, 0.5, 0.52), A.WINDOWS, 2.6); k.wall(p, q, 14.6, ey + 0.3, GREY, A.CORRUGATED)
	var n := 18
	for f in [[z0, -1.0], [z1, 1.0]]: # arched gables above the door head
		for i in n:
			var a := x - hw + w * i / n; var b := a + w / n; var y0 := 15.0 if f[1] < 0.0 else 0.0
			var p := Vector3(a, arc.call(a, 0.0) - 0.05, f[0]); var q := Vector3(b, arc.call(b, 0.0) - 0.05, f[0])
			if f[1] < 0.0: k.quad(q, p, Vector3(a, y0, f[0]), Vector3(b, y0, f[0]), band, A.CORRUGATED)
			else: k.quad(p, q, Vector3(b, y0, f[0]), Vector3(a, y0, f[0]), GREY, A.CORRUGATED)
	# sliding doors in leaves; the open part shows a lit bay
	var leaves := 10; var lw := w / leaves; var gap := int(round(leaves * open))
	for i in leaves:
		var a := x - hw + i * lw
		if i >= leaves - gap: continue
		k.wall(Vector2(a + lw - 0.05, z0 + (0.5 if i % 2 == 0 else 0.0)), Vector2(a + 0.05, z0 + (0.5 if i % 2 == 0 else 0.0)), 0.05, 15.0, WHITE, A.DOOR, 2.2)
		k.wall(Vector2(a + lw - 0.7, z0 - 0.03 + (0.5 if i % 2 == 0 else 0.0)), Vector2(a + 0.7, z0 - 0.03 + (0.5 if i % 2 == 0 else 0.0)), 9.6, 12.0, Color(0.3, 0.34, 0.36), A.WINDOWS, 2.4)
	if gap > 0:
		k.box(Vector3(x - hw + (leaves - gap) * lw - 0.3, 0, z0 + 0.3), Vector3(0.5, 15.0, 1.2), DARK, A.PAINT)
		var bx0 := x - hw + 1.0; var bx1 := x + hw - 0.6; var lit := Color(0.74, 0.70, 0.62)
		k.wall(Vector2(bx0, z1 - 1.0), Vector2(bx1, z1 - 1.0), 0.0, 17.0, lit, A.CORRUGATED); k.wall(Vector2(bx0, z1 - 1.0), Vector2(bx1, z1 - 1.0), 0.0, 6.0, lit, A.PLAIN, 0.0, 0.5)
		k.wall(Vector2(bx1, z0), Vector2(bx1, z1), 0.0, 17.0, lit, A.PLAIN, 0.0, 0.42); k.flat(Rect2(bx0, z0 + 0.6, bx1 - bx0, z1 - z0 - 1.0), 0.02, Color(0.55, 0.55, 0.52), A.PLAIN, 0.0, 0.5)
		for i in 5:
			for j in 5: k.quad(Vector3(bx0 + 6 + i * 15.0, 16.4, z0 + 12 + j * 14.0), Vector3(bx0 + 6 + i * 15.0, 16.4, z0 + 8 + j * 14.0), Vector3(bx0 + 10 + i * 15.0, 16.4, z0 + 8 + j * 14.0), Vector3(bx0 + 10 + i * 15.0, 16.4, z0 + 12 + j * 14.0), Color(1, 0.96, 0.88), A.GLOW, 0.0, 1.0)
		for i in 4: k.box(Vector3(x + 8 + i * 7.0, 0, z1 - 9.0 - (i % 2) * 5.0), Vector3(3.5, 2.6 + i % 3, 3.0), [ORANGE, STEEL, Color(0.1, 0.25, 0.5), Color(0.75, 0.65, 0.12)][i], A.PAINT)
	k.box(Vector3(x, 14.9, z0 - 0.35), Vector3(w + 0.8, 0.7, 0.9), DARK, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	sg.text(title, Vector3(x, 18.3, z0 - 0.02), N, 2.7, Color(0.97, 0.97, 0.95), 0.75)
	# workshops along the landside
	k.box(Vector3(x, 0, z1 + 8.0), Vector3(w * 0.86, 7.4, 16.0), CONC, A.WINDOWS, 3.7, MEMB, A.ROOF)
	for i in 5: k.box(Vector3(x - w * 0.34 + i * w * 0.17, 7.4, z1 + 9.0), Vector3(3.4, 1.7, 2.6), STEEL, A.LOUVER)
	_obst(Vector3(x, ey + rise + 0.5, z0)); _obst(Vector3(x, ey + rise + 0.5, z1))

func _fire_station(k: AfKit) -> void:
	var x := -825.0; var z0 := 61.0; var z1 := 86.0; var red := Color(0.62, 0.075, 0.055)
	k.box(Vector3(x - 8.0, 0, (z0 + z1) * 0.5), Vector3(46.0, 7.6, z1 - z0), Color(0.66, 0.40, 0.30), A.PANEL, 0.0, MEMB, A.ROOF)
	k.box(Vector3(x - 8.0, 7.6, (z0 + z1) * 0.5), Vector3(46.6, 0.7, z1 - z0 + 0.6), WHITE, A.PAINT, 0.0, MEMB, A.ROOF)
	for i in 6:
		var a := x - 27.5 + i * 7.3
		k.wall(Vector2(a + 5.6, z0 - 0.05), Vector2(a, z0 - 0.05), 0.0, 5.6, red, A.DOOR, 5.0); k.wall(Vector2(a + 5.2, z0 - 0.09), Vector2(a + 0.4, z0 - 0.09), 2.4, 3.5, Color(0.25, 0.3, 0.32), A.GLOW, 0.0, 0.18)
		k.wall(Vector2(a + 6.0, z0 - 0.04), Vector2(a - 0.4, z0 - 0.04), 5.6, 6.1, WHITE, A.PAINT)
		sg.text(str(i + 1), Vector3(a + 2.8, 6.75, z0 - 0.04), N, 0.8, WHITE, 0.5)
	k.box(Vector3(x + 23.0, 0, 74.0), Vector3(16.0, 10.8, 22.0), WHITE, A.WINDOWS, 3.6, MEMB, A.ROOF)
	k.box(Vector3(x + 26.0, 10.8, 72.0), Vector3(8.5, 4.6, 8.5), Color(0.42, 0.50, 0.53), A.CURTAIN, 3.4, MEMB, A.ROOF) # watch room
	k.box(Vector3(x + 26.0, 15.4, 72.0), Vector3(9.8, 0.5, 9.8), WHITE, A.PAINT, 0.0, MEMB, A.ROOF, true)
	k.beam(Vector3(x + 26, 15.9, 72), Vector3(x + 26, 24.0, 72), 0.16, STEEL); _obst(Vector3(x + 26, 24.2, 72))
	k.box(Vector3(x - 8.0, 8.3, z0 + 0.4), Vector3(24.0, 1.9, 0.3), red, A.PAINT); sg.text("AIRPORT FIRE RESCUE", Vector3(x - 8.0, 9.25, z0 + 0.24), N, 1.15, WHITE, 0.7)

func _cargo(k: AfKit) -> void:
	for q in [[-1259.0, 142.0, "VERTEX CARGO", Color(0.86, 0.42, 0.06)], [-1103.0, 146.0, "HALDEN AIR CARGO", Color(0.12, 0.30, 0.46)]]:
		var x: float = q[0]; var w: float = q[1]; var z0 := 84.0; var z1 := 130.0; var h := 12.5
		k.box(Vector3(x, 0, (z0 + z1) * 0.5), Vector3(w, h, z1 - z0), Color(0.76, 0.77, 0.77), A.CORRUGATED, 0.0, MEMB, A.ROOF)
		k.wall(Vector2(x + w * 0.5 + 0.05, z0 - 0.06), Vector2(x - w * 0.5 - 0.05, z0 - 0.06), h - 3.6, h + 0.6, q[3], A.PAINT); k.wall(Vector2(x - w * 0.5 - 0.05, z1 + 0.06), Vector2(x + w * 0.5 + 0.05, z1 + 0.06), h - 1.6, h + 0.6, q[3], A.PAINT)
		sg.text(q[2], Vector3(x, h - 1.5, z0 - 0.08), N, 2.0, Color.WHITE, 0.8)
		k.box(Vector3(x, 6.2, z0 - 4.0), Vector3(w * 0.92, 0.4, 8.0), Color(0.72, 0.73, 0.73), A.PAINT, 0.0, MEMB, A.ROOF, true)
		for i in 9: # airside doors under the canopy
			var a := x - w * 0.44 + i * w * 0.1; k.wall(Vector2(a + 6.0, z0 - 0.05), Vector2(a, z0 - 0.05), 0.0, 5.2, Color(0.88, 0.88, 0.86) if i % 4 != 1 else Color(0.34, 0.30, 0.24), A.DOOR if i % 4 != 1 else A.PLAIN, 6.0, 0.0 if i % 4 != 1 else 0.55)
		for i in 6: k.cyl(Vector3(x - w * 0.44 + i * w * 0.176, 0, z0 - 7.6), 0.18, 0.18, 6.2, 6, WHITE, A.PAINT, 0.0, false)
		for i in 15: # truck docks
			var a := x - w * 0.46 + i * w * 0.063; k.wall(Vector2(a, z1 + 0.05), Vector2(a + 3.2, z1 + 0.05), 1.2, 4.6, DARK if i % 3 == 0 else Color(0.84, 0.84, 0.82), A.DOOR, 3.2)
		for i in 7: k.box(Vector3(x - w * 0.42 + i * w * 0.14, h, 96.0 + (i % 3) * 11.0), Vector3(3.4, 1.7, 2.6), STEEL, A.LOUVER)
		for i in 10: k.sheet(x - w * 0.45 + i * w * 0.09, x - w * 0.45 + i * w * 0.09 + 1.6, 90, 124, 1, 1, func(_a, _b): return h + 0.25, WHITE, A.SKYLIGHT, 0.0, false, 0.6)
		k.box(Vector3(x + w * 0.38, h, 122.0), Vector3(18, 3.6, 12), WHITE, A.WINDOWS, 3.6, MEMB, A.ROOF)
		_obst(Vector3(x - w * 0.5 + 1, h + 1.0, z0)); _obst(Vector3(x + w * 0.5 - 1, h + 1.0, z0))

func _ga(k: AfKit) -> void:
	# FBO: a small glass lounge, then three hangars
	k.box(Vector3(1221, 0, 54), Vector3(30, 5.0, 16), Color(0.42, 0.50, 0.53), A.CURTAIN, 5.0, MEMB, A.ROOF)
	k.sheet(1202.5, 1239.5, 42.0, 65.0, 8, 4, func(x, z): return 5.0 + 1.5 * (65.0 - z) / 23.0 + 0.02 * absf(x - 1221), Color(0.66, 0.68, 0.68), A.SEAM); k.sheet(1202.5, 1239.5, 42.0, 65.0, 2, 2, func(x, z): return 4.7 + 1.5 * (65.0 - z) / 23.0 + 0.02 * absf(x - 1221), Color(0.62, 0.45, 0.29), A.PLAIN, 0.0, true, 0.3)
	for x in [1205.0, 1221.0, 1237.0]: k.beam(Vector3(x, 0, 43.0), Vector3(x, 6.0, 43.0), 0.3, WHITE, A.PAINT)
	sg.text("BAYSIDE AVIATION", Vector3(1221, 5.5, 41.95), N, 0.85, Color(0.95, 0.95, 0.93), 0.9)
	k.quad(Vector3(1239.6, 6.35, 42.0), Vector3(1202.4, 6.35, 42.0), Vector3(1202.4, 4.75, 42.0), Vector3(1239.6, 4.75, 42.0), Color(0.08, 0.14, 0.20), A.PAINT)
	for i in 3:
		var x := 1262.0 + i * 32.0; var ridge := func(px: float, _z: float) -> float: return 7.0 + 2.6 * (1.0 - absf(px - x) / 14.4)
		k.box(Vector3(x, 0, 60), Vector3(28, 7.0, 30), Color(0.74, 0.73, 0.68), A.CORRUGATED); k.sheet(x - 14.4, x, 44.4, 75.6, 1, 4, ridge, Color(0.40, 0.46, 0.44), A.SEAM); k.sheet(x, x + 14.4, 44.4, 75.6, 1, 4, ridge, Color(0.40, 0.46, 0.44), A.SEAM)
		k.tri(Vector3(x + 14, 7.0, 44.9), Vector3(x, 9.55, 44.9), Vector3(x - 14, 7.0, 44.9), Color(0.74, 0.73, 0.68), A.CORRUGATED); k.tri(Vector3(x - 14, 7.0, 75.1), Vector3(x, 9.55, 75.1), Vector3(x + 14, 7.0, 75.1), Color(0.74, 0.73, 0.68), A.CORRUGATED)
		k.wall(Vector2(x + 11.5, 44.94), Vector2(x - 11.5, 44.94), 0.0, 6.0, Color(0.86, 0.86, 0.84), A.DOOR, 3.8); sg.text("ABC"[i], Vector3(x + 12.8, 5.0, 44.9), N, 1.2, DARK, 0.0)

func _fuel(k: AfKit) -> void:
	var c := Vector3(1010, 0, 158)
	k.flat(Rect2(c.x - 48, c.z - 38, 96, 72), -0.02, Color(0.50, 0.49, 0.46), A.PLAIN)
	for e in [[Vector3(c.x, 0, c.z - 38), Vector3(96, 1.3, 0.5)], [Vector3(c.x, 0, c.z + 34), Vector3(96, 1.3, 0.5)], [Vector3(c.x - 48, 0, c.z - 2), Vector3(0.5, 1.3, 72)], [Vector3(c.x + 48, 0, c.z - 2), Vector3(0.5, 1.3, 72)], [Vector3(c.x, 0, c.z - 2), Vector3(0.5, 1.3, 72)]]: k.box(e[0], e[1], CONC, A.PANEL)
	for i in 4:
		var p := c + Vector3(-25 + (i % 2) * 50, 0, -20 + (i / 2) * 36)
		k.cyl(p, 11.5, 11.5, 12.0, 32, WHITE, A.PANEL, 0.0, false); k.cyl(p + Vector3(0, 12.0, 0), 11.5, 0.4, 1.3, 32, WHITE, A.PAINT)
		for j in 14: # spiral stair
			var a := j * 0.13 + 0.4; k.box(p + Vector3(cos(a) * 12.0, 0.4 + j * 0.85, sin(a) * 12.0), Vector3(1.1, 0.12, 1.1), STEEL)
		for j in 24: k.beam(p + Vector3(cos(TAU * j / 24) * 11.3, 12.0, sin(TAU * j / 24) * 11.3), p + Vector3(cos(TAU * j / 24) * 11.3, 13.1, sin(TAU * j / 24) * 11.3), 0.06, STEEL)
		sg.text("JET A", p + Vector3(0, 7.6, -11.6), N, 1.6, Color(0.1, 0.16, 0.26), 0.0); _obst(p + Vector3(0, 13.8, 0))
	k.box(Vector3(c.x + 62, 0, c.z - 10), Vector3(14, 4.2, 9), CONC, A.PANEL, 0.0, MEMB, A.ROOF)
	for i in 3: k.beam(Vector3(c.x + 20, 0.8 + i * 0.1, c.z - 8 + i), Vector3(c.x + 58, 0.8 + i * 0.1, c.z - 8 + i), 0.35, WHITE, A.PAINT)
	k.box(Vector3(c.x - 60, 5.2, c.z), Vector3(12, 0.7, 26), WHITE, A.PAINT, 0.0, MEMB, A.ROOF, true) # tanker loading canopy
	for z in [-10.0, 10.0]: k.beam(Vector3(c.x - 60, 0, c.z + z), Vector3(c.x - 60, 5.2, c.z + z), 0.45, DARK, A.PAINT)

func _lattice(k: AfKit, p: Vector3, h: float, w0: float, w1: float, col: Color, col2: Color) -> void:
	var n := maxi(3, int(h / 3.4))
	for i in n:
		var t0 := float(i) / n; var t1 := float(i + 1) / n; var a := lerpf(w0, w1, t0) * 0.5; var b := lerpf(w0, w1, t1) * 0.5; var y0 := h * t0; var y1 := h * t1; var cc := col if i % 2 == 0 else col2
		for q in [[-1, -1, 1, -1], [1, -1, 1, 1], [1, 1, -1, 1], [-1, 1, -1, -1]]:
			k.beam(p + Vector3(q[0] * a, y0, q[1] * a), p + Vector3(q[0] * b, y1, q[1] * b), 0.16, cc, A.PAINT)
			k.beam(p + Vector3(q[0] * a, y0, q[1] * a), p + Vector3(q[2] * b, y1, q[3] * b), 0.08, cc, A.PAINT)
			k.beam(p + Vector3(q[0] * b, y1, q[1] * b), p + Vector3(q[2] * b, y1, q[3] * b), 0.08, cc, A.PAINT)

func _beacon_mast(k: AfKit) -> void:
	var p := Vector3(beacon_pos.x, 0, beacon_pos.z)
	_lattice(k, p, 30.0, 4.4, 1.8, STEEL, STEEL); k.box(p + Vector3(0, 30.0, 0), Vector3(3.6, 0.2, 3.6), STEEL, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	for s in [[-1.7, -1.7, 1.7, -1.7], [1.7, -1.7, 1.7, 1.7], [1.7, 1.7, -1.7, 1.7], [-1.7, 1.7, -1.7, -1.7]]:
		k.beam(p + Vector3(s[0], 31.2, s[1]), p + Vector3(s[2], 31.2, s[3]), 0.06, STEEL); k.beam(p + Vector3(s[0], 30.2, s[1]), p + Vector3(s[0], 31.2, s[1]), 0.06, STEEL)
	lt.lamp(beacon_pos, AfLights.FLASH, 16.0, AfLights.BEACON, 0.0, 0.0, -1, 0.0, 6.0); _obst(p + Vector3(1.6, 31.6, 1.6))
	k.cyl(p + Vector3(0, 30.2, 0), 0.5, 0.4, 2.3, 10, DARK, A.PAINT); k.box(p + Vector3(5, 0, 3), Vector3(4, 2.8, 3), CONC, A.PANEL, 0.0, MEMB, A.ROOF)

func _shelter(k: AfKit, p: Vector3) -> void:
	k.box(p - Vector3(0, 0.05, 0), Vector3(6.4, 0.2, 5.0), CONC); k.box(p + Vector3(0, 0.15, 0), Vector3(4.6, 2.7, 3.0), WHITE, A.PAINT, 0.0, Color(0.75, 0.75, 0.73), A.PAINT); k.box(p + Vector3(2.6, 0.6, 0), Vector3(0.7, 1.0, 0.9), GREY, A.LOUVER)

func _nav(k: AfKit) -> void:
	for id in Airport.RWY:
		var rw: Dictionary = Airport.RWY[id]; var d := Units.dir(rw.hdg).round(); var r := AfLayout.right(d)
		# localizer: a row of log-periodic antennas beyond the far end
		var c: Vector3 = rw.end + d * 305.0
		for i in 14:
			var o := (i - 6.5) * 2.55; var p := c + r * o
			k.beam(p, p + Vector3(0, 1.9, 0), 0.10, ORANGE, A.PAINT); k.beam(p + Vector3(0, 1.85, 0) + d * 0.3, p + Vector3(0, 1.85, 0) - d * 2.4, 0.09, WHITE, A.PAINT)
			for j in 5: var hw := 0.95 - j * 0.14; var e := p + Vector3(0, 1.85, 0) + d * (0.15 - j * 0.55); k.beam(e - r * hw, e + r * hw, 0.05, ORANGE if i % 2 == 0 else WHITE, A.PAINT)
		k.beam(c - r * 17.5 + Vector3(0, 0.35, 0), c + r * 17.5 + Vector3(0, 0.35, 0), 0.22, ORANGE, A.PAINT)
		_shelter(k, c + r * 32.0 + d * 6.0); _obst(c - r * 17.5 + Vector3(0, 2.3, 0)); _obst(c + r * 17.5 + Vector3(0, 2.3, 0))
		# glideslope mast abeam the aiming point, on the side away from the taxiways
		var south := false
		var side := Vector3(0, 0, 1.0 if south else -1.0)
		var g: Vector3 = rw.thr + d * (Airport.AIM_DIST - 25.0) + side * (92.0 if rw.pair == "09R/27L" else 120.0)
		_lattice(k, g, 14.0, 1.0, 0.7, ORANGE, WHITE)
		for y in [4.4, 8.8, 13.2]: k.box(g + Vector3(0, y, 0) - d * 0.75, Vector3(0.5, 0.5, 3.4), WHITE, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
		_shelter(k, g + side * 5.0 + d * 2.0); _obst(g + Vector3(0, 14.6, 0))
		# PAPI housings
		for i in 4:
			var p: Vector3 = rw.thr + d * Airport.AIM_DIST - r * (37.5 + i * 9.0); k.box(p - Vector3(0, 0.03, 0), Vector3(2.0, 0.08, 2.2), CONC)
			k.box(p + Vector3(0, 0.45, 0), Vector3(1.2, 0.42, 1.5), Color(0.52, 0.19, 0.06), A.PAINT, 0.0, Color(0.44, 0.17, 0.06), A.PAINT); k.box(p + Vector3(0, 0.53, 0) - d * 0.72, Vector3(0.96, 0.22, 0.12), DARK, A.GLASS); for s in [-0.4, 0.4]: k.beam(p + Vector3(0, 0, s), p + Vector3(0, 0.5, s), 0.07, STEEL)
	# weather station and midfield RVR posts
	var w := Vector3(160, 0, -505); _lattice(k, w, 10.0, 0.6, 0.4, ORANGE, WHITE); k.beam(w + Vector3(-1, 10.1, 0), w + Vector3(1, 10.1, 0), 0.06, STEEL); k.box(w + Vector3(4, 0, 0), Vector3(1.2, 1.5, 0.8), WHITE, A.PAINT); k.cyl(w + Vector3(7, 0, 1), 0.25, 0.25, 1.6, 8, STEEL); _obst(w + Vector3(0, 10.6, 0))
	# surveillance radar station
	var q := Vector3(-1560, 0, 168); _lattice(k, q, 18.0, 7.0, 6.0, STEEL, STEEL); k.box(q + Vector3(0, 18, 0), Vector3(8, 0.35, 8), STEEL, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	k.cyl(q + Vector3(0, 18.3, 0), 1.3, 1.0, 2.2, 14, WHITE, A.PAINT); k.box(q + Vector3(13, 0, 0), Vector3(12, 4, 9), CONC, A.PANEL, 0.0, MEMB, A.ROOF); _obst(q + Vector3(3.8, 19.6, 3.8))

## The real light behind the lamps: one shadowless spot per mast.
func _flood(p: Vector3, hdg: float) -> void:
	var s := SpotLight3D.new(); s.position = p; s.rotation_degrees = Vector3(-33.0, -hdg, 0)
	s.spot_range = 135.0; s.spot_angle = 57.0; s.spot_attenuation = 0.9; s.spot_angle_attenuation = 0.8; s.light_color = Color(1.0, 0.92, 0.82)
	s.light_energy = 0.0; s.visible = false; s.light_specular = 0.6; s.light_bake_mode = Light3D.BAKE_DISABLED
	s.distance_fade_enabled = true; s.distance_fade_begin = 1500.0; s.distance_fade_length = 400.0
	# a lamp that fades with the distance as light does: 1 at the aircraft, half of that between two stands, a seventh on the taxi lane; the cone ends in front of the terminal
	s.rotation_degrees.x = -29.0; s.spot_range = 200.0; s.spot_angle = 56.0; s.spot_attenuation = 1.3; s.spot_angle_attenuation = 1.8
	s.light_color = Color(0.93, 0.96, 1.0) if floods.size() % 3 == 1 else Color(1.0, 0.89, 0.74)      # every third mast has its new lamps already
	s.shadow_bias = 0.06; s.shadow_normal_bias = 1.6; s.shadow_blur = 1.4
	floods.append(s); root.add_child(s)

## Light hanging in wet air under the masts; the shader folds it away on clear nights.
func _flood_haze() -> void:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; var qm := QuadMesh.new(); qm.size = Vector2.ONE; mm.mesh = qm; mm.instance_count = floods.size()
	for i in floods.size(): var f := -floods[i].basis.z; mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, floods[i].position)); mm.set_instance_custom_data(i, Color(f.x, floods[i].position.y, f.z))
	mm.custom_aabb = AABB(Vector3(-1700, -5, -200), Vector3(3400, 80, 700)); haze_mat.shader = load("res://airfield/flood_haze.gdshader"); haze_mat.render_priority = 6; haze_mat.set_shader_parameter("noise", load("res://assets/airfield/noise.png"))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = haze_mat; mi.name = "FloodHaze"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; root.add_child(mi)

## level 0..1; quality thins the lights out (every other mast on low).
func set_floods(level: float, quality: int) -> void:
	haze_mat.set_shader_parameter("level", level)
	for i in floods.size():
		var on := level > 0.01 and (quality > 0 or i % 2 == 0)
		floods[i].visible = on; floods[i].light_energy = level * (44.0 if quality > 0 else 70.0)
		floods[i].shadow_enabled = quality >= 3 and absf(floods[i].position.x) < 300.0
		floods[i].light_energy = level * (163.0 if quality > 0 else 254.0)
	_flood_q = quality if level > 0.01 else 0; _flood_eye = Vector3.INF; shade_floods()

const SHADED := 6                       ## masts with shadows: eight fit into the picture's shadow store, two are left for others
var _flood_q := 0
var _flood_eye := Vector3.INF

## The masts nearest to the eye throw shadows, so that aircraft and trucks stand on the ground at night. Called every frame, works only when the eye has moved.
func shade_floods() -> void:
	if not root.is_inside_tree(): return
	var c := root.get_viewport().get_camera_3d(); var eye := c.global_position if c != null else Airport.TOWER_POS
	if _flood_eye != Vector3.INF and _flood_eye.distance_to(eye) < 15.0: return
	_flood_eye = eye; var by: Array = floods.duplicate(); by.sort_custom(func(a: SpotLight3D, b: SpotLight3D) -> bool: return a.position.distance_squared_to(eye) < b.position.distance_squared_to(eye))
	for i in by.size(): by[i].shadow_enabled = _flood_q >= 2 and i < SHADED

func _radar() -> void:
	var k := A.new(); var org := Color(0.82, 0.30, 0.08); var nx := 12; var ny := 6
	for i in nx: # curved reflector mesh
		for j in ny:
			var p := []
			for q in [[0, 1], [1, 1], [1, 0], [0, 0]]:
				var a: float = float(i + q[0]) / nx * 2.0 - 1.0; var b: float = float(j + q[1]) / ny * 2.0 - 1.0
				p.append(Vector3(a * 2.8 * sqrt(1.0 - b * b * 0.35), 2.0 + b * 1.45 * sqrt(1.0 - a * a * 0.35), 0.75 * a * a + 0.35 * b * b))
			k.quad(p[0], p[1], p[2], p[3], org, A.LOUVER); k.quad(p[1], p[0], p[3], p[2], org, A.LOUVER)
	k.beam(Vector3(0, 0.3, 0.3), Vector3(0, 0.6, -2.4), 0.16, org, A.PAINT); k.box(Vector3(0, 0.5, -2.5), Vector3(0.5, 0.7, 0.5), WHITE, A.PAINT); k.box(Vector3(0, 3.7, 0.3), Vector3(5.6, 0.28, 0.4), WHITE, A.PAINT)
	k.box(Vector3(0, -0.2, 0.3), Vector3(1.6, 0.9, 1.4), STEEL, A.PAINT)
	dish = k.node("RadarAntenna"); dish.position = Vector3(-1560, 20.7, 168); root.add_child(dish)

func _als(k: AfKit) -> void:
	for q in lt.als_posts:
		var p: Vector3 = q[0]; var w: float = q[1]; var y := p.y - 0.12
		var ground := 0.0
		if p.x > 2340.0: ground = -9.0
		elif p.x < -2340.0: ground = -2.0
		if w > 1.0: k.beam(Vector3(p.x, y, p.z - w * 0.5), Vector3(p.x, y, p.z + w * 0.5), 0.10, STEEL, A.PAINT)
		var n := 1 if w < 1.0 else (2 if w < 6.0 else 4)
		for i in n:
			var z := p.z if n == 1 else lerpf(p.z - w * 0.4, p.z + w * 0.4, float(i) / (n - 1)); k.beam(Vector3(p.x, ground, z), Vector3(p.x, y, z), 0.09 if ground > -1.0 else 0.35, ORANGE if ground > -1.0 else CONC, A.PAINT)
	# service pier beyond the shoreline
	for e in [[-800.0, 2520.0], [-400.0, 2445.0]]:
		var x0 := 2352.0; var x1: float = e[1]
		k.box(Vector3((x0 + x1) * 0.5, 0.35, e[0] + 3.4), Vector3(x1 - x0, 0.35, 1.8), Color(0.45, 0.42, 0.38), A.PLAIN, 0.0, Color(0, 0, 0, 0), -1, true)
		var x := x0 + 4.0
		while x < x1:
			for s in [2.7, 4.1]: k.cyl(Vector3(x, -9.0, e[0] + s), 0.28, 0.28, 9.4, 7, CONC, 0, 0.0, false)
			k.beam(Vector3(x, 0.15, e[0] - 2.6), Vector3(x, 0.15, e[0] + 4.4), 0.25, CONC); x += 15.24
		for y in [0.95, 1.4]: k.beam(Vector3(x0, y, e[0] + 4.25), Vector3(x1, y, e[0] + 4.25), 0.05, STEEL)

func _masts(k: AfKit) -> void:
	for m in MASTS:
		var p := Vector3(m[0], 0, m[1]); var h := 27.0 if m[1] > 50.0 else 20.0; var f := Units.dir(m[2]); var r := AfLayout.right(f)
		k.cyl(p, 0.42, 0.20, h, 10, Color(0.66, 0.67, 0.67), A.PAINT, 0.0, false); k.box(p, Vector3(1.3, 0.9, 1.3), CONC)
		k.beam(p + Vector3(0, h, 0) - r * 2.0, p + Vector3(0, h, 0) + r * 2.0, 0.20, STEEL, A.PAINT)
		for i in 4:
			var q := p + Vector3(0, h - 0.1, 0) + r * (i - 1.5) * 1.1 + f * 0.35
			k.xf = Transform3D(Basis(r, Vector3.UP, -f).rotated(r, deg_to_rad(-34.0)), q); k.box(Vector3(0, -0.12, 0), Vector3(0.72, 0.16, 0.6), Color(0.3, 0.3, 0.31), A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); k.xf = Transform3D.IDENTITY
			lt.lamp(q + Vector3(0, -0.22, 0), AfLights.FLOOD, 1.7, AfLights.APRON, m[2], 1.0)
		_flood(p + Vector3(0, h - 0.4, 0) + f * 0.6, m[2])
