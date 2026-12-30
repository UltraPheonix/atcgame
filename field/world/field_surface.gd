class_name FieldSurface
extends Node3D
## Draws what AirportField.surface says about both runways, continuous along their length, with a sharp edge behind a working team.
## Also snow on every other piece of pavement (as an extra pass over the airfield's own meshes) and the ridges the ploughs leave.

const CELLS := 256
const CH := 8                               ## water snow slush ice | fluid rubber cleared tracks
const LANE0 := -14.4                        ## five lanes of 7.2 m, the first one in the north
const LANE_W := 7.2
const LEFT_OVER := {                        ## what a team leaves: water, snow, slush, ice | fluid added, rubber left
	"plough": [0.002, 0.002, 0.002, 0.30, 0.0, 1.0], "sweep": [0.018, 0.018, 0.018, 1.0, 0.0, 1.0], "deice": [1.0, 1.0, 1.0, 0.04, 1.0, 1.0], "rubber": [1.0, 1.0, 1.0, 1.0, 0.0, 0.05]}

class Runway extends RefCounted:
	var pair := ""; var x0 := 0.0; var x1 := 0.0; var z := 0.0; var len := 0.0
	var v := PackedFloat32Array(); var prev := []; var next := []; var at := -1
	var img: Image; var tex: ImageTexture; var mat: ShaderMaterial; var bank_mat: ShaderMaterial; var bank: MeshInstance3D; var node: MeshInstance3D
	var job := {}; var kind := ""; var edges := [-1e6, -1e6, -1e6, -1e6, -1e6]; var cut := 0; var held := {}; var third := -1; var quiet := false; var busy := false

var rwys := {}
var ground := 0.0                           ## mm of snow on the grass
var cover := 0.0                            ## 0..1, also the global shader value snow_cover when project.godot has it
var _w0 := PackedInt32Array(); var _w1 := PackedInt32Array(); var _wt := PackedFloat32Array()
var _passes := []                           ## [mesh, material] with an extra snow pass
var _has_global := false
var _t := 0.0
var _turn := 0
var _started := false
var _acc := 0.0
var wet_spots := {}                         ## pair -> most standing water in mm, for spray and sound

func _init() -> void:
	name = "Surface"; _has_global = ProjectSettings.has_setting("shader_globals/snow_cover")
	for pair in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[pair]; var r := Runway.new(); r.pair = pair; r.x0 = q.x0; r.x1 = q.x1; r.z = q.z; r.len = q.x1 - q.x0; r.v.resize(CELLS * CH)
		r.img = Image.create_empty(CELLS, 2, false, Image.FORMAT_RGBAF); r.tex = ImageTexture.create_from_image(r.img); rwys[pair] = r; var rw := Vector3(r.x0, r.x1, r.z)
		r.mat = FieldKit.shader("runway.gdshader", {"noise": FieldKit.noise(), "prof": r.tex, "rwy": rw, "cells": float(CELLS)}, -10); r.bank_mat = FieldKit.shader("bank.gdshader", {"noise": FieldKit.noise(), "prof": r.tex, "rwy": rw})
		r.node = MeshInstance3D.new(); r.node.mesh = FieldKit.rect(r.x0, r.x1, r.z - 22.5, r.z + 22.5, 0.006, 34); r.node.material_override = r.mat; r.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; r.node.name = "Runway" + pair.replace("/", "_"); add_child(r.node)
		r.bank = MeshInstance3D.new(); r.bank.mesh = _bank_mesh(r); r.bank.material_override = r.bank_mat; r.bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; r.bank.visible = false; r.bank.extra_cull_margin = 2.0; add_child(r.bank)
	for i in CELLS:                          # thirds blend into each other over some 200 m
		var x := (i + 0.5) / CELLS * 3.0 - 0.5; var k := clampi(int(floor(x)), 0, 1); _w0.append(k); _w1.append(k + 1); _wt.append(smoothstep(0.41, 0.59, clampf(x - k, 0.0, 1.0)))

func _bank_mesh(r: Runway) -> ArrayMesh:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var c := PackedColorArray(); var nr := PackedVector3Array(); var ix := PackedInt32Array(); var n := int(r.len / 5.0); var m := 5
	for s in [-1.0, 1.0]:
		var b := v.size()
		for i in n + 1:
			for j in m + 1: v.append(Vector3(r.x0 + r.len * i / n, 0.0, r.z + s * (25.9 + 5.0 * j / m))); uv.append(Vector2(float(i) / n, float(j) / m)); c.append(Color(1.0 if s > 0.0 else 0.0, 0, 0)); nr.append(Vector3.UP)
		for i in n:
			for j in m:
				var a := b + i * (m + 1) + j
				if s > 0.0: ix.append_array([a, a + m + 1, a + 1, a + 1, a + m + 1, a + m + 2])
				else: ix.append_array([a, a + 1, a + m + 1, a + 1, a + m + 2, a + m + 1])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_NORMAL] = nr; arr[Mesh.ARRAY_INDEX] = ix
	var out := ArrayMesh.new(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return out

## The airfield's own pavement gets a second pass while there is snow. Works without touching its files; costs nothing on a green day.
func adopt(root: Node) -> int:
	var i := 0; var along := []; var across := []
	for n in Airport.PARALLELS: var q: Array = Airport.PARALLELS[n]; along.append(Vector4(q[0], q[1], q[2], 0))
	while along.size() < 5: along.append(Vector4(0, 1e6, 1e6, 0))
	for n in Airport.CONNECTORS: across.append(Vector4(Airport.CONNECTORS[n], -220.0, -70.0, 0))
	for n in Airport.CROSSINGS: across.append(Vector4(Airport.CROSSINGS[n], -600.0, -220.0, 0))
	across.append(Vector4(1e6, 0, 0, 0))
	for m in root.find_children("*", "MeshInstance3D", true, false):
		if m.get_parent().name != "Pavement" or String(m.name).begins_with("rwy") or m.material_overlay != null: continue
		var src: ShaderMaterial = m.mesh.surface_get_material(0) if m.mesh.get_surface_count() > 0 else null
		var mat := FieldKit.shader("ground_snow.gdshader", {"noise": FieldKit.noise(), "kind": src.get_shader_parameter("kind") if src != null else 1, "along": along, "across": across}, -10); _passes.append([m, mat]); i += 1
	return i

# ------------------------------------------------------------------ time
func reset() -> void:
	_started = false
	for r in rwys.values(): r.at = -1; r.prev = []; r.job = {}; r.kind = ""; r.third = -1; r.quiet = false; r.busy = false; r.held = {}

func _thirds(f: AirportField, pair: String) -> Array:
	return range(3).map(func(k): var s: Dictionary = f.surface[pair][k]; return PackedFloat32Array([s.water, s.snow, s.slush, s.ice, s.chem, s.rubber, 0.0, 0.0]))

func _first(f: AirportField) -> void:
	_started = true; ground = Sim.wx.snow_mm if Sim.wx.snow_mm >= 0.0 else 40.0 if f.snow > 0.02 or f.temp_c < -1.0 else 0.0      # endless play keeps account of it (sim/climate.gd)
	for r: Runway in rwys.values():
		r.prev = _thirds(f, r.pair); r.next = r.prev
		for i in CELLS:
			for c in CH: r.v[i * CH + c] = lerpf(r.prev[_w0[i]][c], r.prev[_w1[i]][c], _wt[i])
			if ground > 1.0: r.v[i * CH + 6] = 5.0            # it was ploughed before the shift, too
		_upload(r)

## teams: pair -> {kind, edges [5 x]} from the crews. dt in simulated seconds.
func advance(f: AirportField, dt: float, teams: Dictionary) -> void:
	if not _started: _first(f)
	_t += dt; ground = clampf(ground + f.snow * 0.0085 * dt - (maxf(f.temp_c, 0.0) * 0.0016 + f.rain * maxf(f.temp_c, 0.0) * 0.002) * dt, 0.0, 60.0)
	if Sim.wx.snow_mm >= 0.0: ground = move_toward(ground, Sim.wx.snow_mm, dt * 0.3)
	for r: Runway in rwys.values(): _work(r, f, teams.get(r.pair, {})); _cells(r, f, dt)

func _work(r: Runway, f: AirportField, team: Dictionary) -> void:
	var on: bool = team.has("kind") and LEFT_OVER.has(team.kind)
	if on and not r.busy: r.busy = true; r.kind = team.kind; r.cut = 0; r.third = -1; r.held = {}
	if not on and r.busy:                          # finished or called off: what is cut stays cut
		_cut(r, CELLS if r.edges.min() > r.x1 - 30.0 else _cell(r, r.edges.max())); r.busy = false; r.held = {}; r.prev = _thirds(f, r.pair); r.next = r.prev; r.at = -1; r.edges = [-1e6, -1e6, -1e6, -1e6, -1e6]; _upload(r)
	if not r.busy: return
	r.edges = team.edges; var k := AirportField.third_of((r.edges.max() - r.x0) / r.len) if r.edges.max() > r.x0 else 0
	if k != r.third:                               # freeze what the field says about the third being worked, the shader does it from here
		if r.third >= 0: r.held.erase(r.third); r.prev = _thirds(f, r.pair)
		r.third = k; r.held[k] = _thirds(f, r.pair)[k]
	var c := _cell(r, r.edges.min()) - 1
	if c > r.cut: _cut(r, c)

func _cell(r: Runway, x: float) -> int: return clampi(int((x - r.x0) / r.len * CELLS), 0, CELLS)

func _cut(r: Runway, to: int) -> void:
	var a: Array = LEFT_OVER[r.kind]
	for i in range(r.cut, to):
		var o := i * CH; r.v[o + 6] = minf(40.0, r.v[o + 6] + (r.v[o + 1] + r.v[o + 2]) * (1.0 - a[1]))
		for c in 4: r.v[o + c] *= a[c]
		r.v[o + 4] = minf(1.0, r.v[o + 4] + a[4]); r.v[o + 5] *= a[5]; r.v[o + 7] *= 0.1 if a[1] < 0.5 else 1.0
	if to > r.cut: r.cut = to; _upload(r)

## The cells follow every change the field makes, a slice each frame, and drift slowly back to its exact value.
func _cells(r: Runway, f: AirportField, dt: float) -> void:
	_acc += dt
	if r.at < 0:
		var now := _thirds(f, r.pair)
		for k in r.held: now[k] = r.held[k]
		var diff := 0.0
		for k in 3: for c in 6: diff += absf(now[k][c] - r.prev[k][c])
		if diff < 0.004 and r.quiet: return
		r.next = now; r.at = 0; r.quiet = diff < 0.004; r.set_meta("t", 0.0)
	r.set_meta("t", float(r.get_meta("t", 0.0)) + dt)
	var end := mini(r.at + 32, CELLS)
	for i in range(r.at, end):
		var o := i * CH; var k0 := _w0[i]; var k1 := _w1[i]; var w := _wt[i]; var p0: PackedFloat32Array = r.prev[k0]; var p1: PackedFloat32Array = r.prev[k1]; var n0: PackedFloat32Array = r.next[k0]; var n1: PackedFloat32Array = r.next[k1]
		for c in 6:
			var was := lerpf(p0[c], p1[c], w); var now := lerpf(n0[c], n1[c], w); var v := r.v[o + c]
			v = v * now / was if now < was and was > 1e-5 else v + (now - was)
			r.v[o + c] = v if r.busy else v + (now - v) * 0.004
	r.at = end
	if end >= CELLS:
		var t: float = r.get_meta("t", 0.0); var melt := maxf(0.0, f.temp_c) * 0.00025 * t; var fall := f.snow * 0.0070 * t
		for i in CELLS: r.v[i * CH + 6] = maxf(0.0, r.v[i * CH + 6] - melt * 4.0); r.v[i * CH + 7] = maxf(0.0, r.v[i * CH + 7] - fall * 0.45 - t * 0.0002)
		r.prev = r.next; r.at = -1; _upload(r)

func _upload(r: Runway) -> void:
	var a := PackedFloat32Array(); a.resize(CELLS * 8); var most := 0.0; var bank := 0.0; var any := 0.0
	for i in CELLS:
		var o := i * CH
		for c in 4: a[i * 4 + c] = r.v[o + c]; a[(CELLS + i) * 4 + c] = r.v[o + 4 + c]
		most = maxf(most, r.v[o]); bank = maxf(bank, r.v[o + 6]); any = maxf(any, r.v[o] + r.v[o + 1] + r.v[o + 2] + r.v[o + 3] + r.v[o + 4])
	r.img.set_data(CELLS, 2, false, Image.FORMAT_RGBAF, a.to_byte_array()); r.tex.update(r.img); r.bank.visible = bank > 0.4; wet_spots[r.pair] = most

## State at a place on a runway: [water, snow, slush, ice, fluid, rubber, cleared, tracks]; [] elsewhere.
func at(p: Vector3) -> Array:
	for r: Runway in rwys.values():
		if absf(p.z - r.z) < 26.0 and p.x > r.x0 and p.x < r.x1:
			var o := clampi(int((p.x - r.x0) / r.len * CELLS), 0, CELLS - 1) * CH; return Array(r.v.slice(o, o + CH))
	return []

## Wheels roll here: they press tracks into snow and slush.
func rolled(p: Vector3, amount: float) -> void:
	for r: Runway in rwys.values():
		if absf(p.z - r.z) < 20.0 and p.x > r.x0 and p.x < r.x1: var o := clampi(int((p.x - r.x0) / r.len * CELLS), 0, CELLS - 1) * CH + 7; r.v[o] = minf(1.0, r.v[o] + amount); r.quiet = false

# ------------------------------------------------------------------ what the shaders need every frame
func paint(f: AirportField, sky: Dictionary) -> void:
	cover = clampf(ground / 7.0, 0.0, 1.0); cover = cover * cover * (3.0 - 2.0 * cover); var loose := clampf(cover * smoothstep(0.5, -2.0, f.temp_c) * (0.55 + f.snow), 0.0, 1.0); var q := Settings.quality()
	if _has_global: RenderingServer.global_shader_parameter_set("snow_cover", cover)
	for r: Runway in rwys.values():
		var busy: bool = r.busy; var l: Array = LEFT_OVER.get(r.kind, LEFT_OVER.sweep); var m := r.mat
		m.set_shader_parameter("work", Vector2({"plough": 1.0, "sweep": 1.0, "deice": 2.0, "rubber": 3.0}.get(r.kind, 0.0) if busy else 0.0, r.x0 + r.len * r.cut / CELLS))
		if busy: m.set_shader_parameter("edge", PackedFloat32Array(r.edges)); m.set_shader_parameter("after_a", Vector4(l[0], l[1], l[2], l[3])); m.set_shader_parameter("after_b", Vector2(l[4], l[5]))
		m.set_shader_parameter("rain", f.rain); m.set_shader_parameter("t", fposmod(_t, 7200.0)); m.set_shader_parameter("dry_snow", loose); m.set_shader_parameter("sky_low", sky.low); m.set_shader_parameter("sky_high", sky.high); m.set_shader_parameter("lamps", clampf(sky.night * 1.4, 0.0, 1.0) * f.light(r.pair) * (1.0 - 0.8 * sky.wet)); m.set_shader_parameter("quality", q)
		var pre := 0.0
		if busy and r.kind in ["plough", "sweep"]: pre = r.v[mini(r.cut + 2, CELLS - 1) * CH + 1] * 1.0 + r.v[mini(r.cut + 2, CELLS - 1) * CH + 6]
		r.bank_mat.set_shader_parameter("done", Vector2(r.edges.min() if busy else -1e6, pre)); r.bank.visible = r.bank.visible or pre > 0.4
	var on := cover > 0.015
	for p in _passes:
		if (p[0].material_overlay != null) != on: p[0].material_overlay = p[1] if on else null
		if on: p[1].set_shader_parameter("cover", cover); p[1].set_shader_parameter("t", fposmod(_t, 7200.0)); p[1].set_shader_parameter("dry_snow", loose)
