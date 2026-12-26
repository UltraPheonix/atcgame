class_name FieldLights
extends Node3D
## Lamps of the airfield teams: glow in the air and pools on the ground, one draw each. begin() - add...() - flush() every frame.

const MAX_G := 96
const MAX_P := 40
var glare: MultiMeshInstance3D
var pools: MultiMeshInstance3D
var _g := PackedFloat32Array()
var _p := PackedFloat32Array()
var gn := 0
var pn := 0
var vis_m := 30000.0
var night := 0.0

func _init() -> void:
	name = "TeamLights"; glare = _make(MAX_G, QuadMesh.new(), "res://aircraft/glare.gdshader"); glare.sorting_offset = 50.0; _g.resize(MAX_G * 20)
	var pm := PlaneMesh.new(); pm.size = Vector2.ONE; pools = _make(MAX_P, pm, "res://aircraft/pool.gdshader"); _p.resize(MAX_P * 20)

func _make(n: int, mesh: Mesh, path: String) -> MultiMeshInstance3D:
	var mi := FieldKit.multi(mesh, n, true, true); mi.multimesh.visible_instance_count = 0; mi.multimesh.custom_aabb = AABB(Vector3(-4000, -10, -4000), Vector3(8000, 500, 8000)); var m := ShaderMaterial.new(); m.shader = load(path); m.render_priority = 21
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi); return mi

func begin(night_: float, vis: float) -> void: gn = 0; pn = 0; night = night_; vis_m = vis
func dim(dist: float) -> float: return exp(-1.7 * dist / vis_m * lerpf(1.35, 1.0, night))

func add(p: Vector3, col: Color, size: float, min_px: float, power: float, streak := 0.0) -> void:
	if gn >= MAX_G or power < 0.004: return
	var a := gn * 20; _g[a] = 1.0; _g[a + 5] = 1.0; _g[a + 10] = 1.0; _g[a + 3] = p.x; _g[a + 7] = p.y; _g[a + 11] = p.z; _g[a + 12] = col.r; _g[a + 13] = col.g; _g[a + 14] = col.b; _g[a + 15] = 1.0; _g[a + 16] = size; _g[a + 17] = min_px; _g[a + 18] = power; _g[a + 19] = streak; gn += 1

func pool(p: Vector3, dir: Vector3, length: float, width: float, col: Color, power: float) -> void:
	if pn >= MAX_P or power < 0.002: return
	var i := pn * 20; var r := Vector3(-dir.z, 0, dir.x) * width; var z := dir * length; var c := p + dir * length * 0.5
	_p[i] = r.x; _p[i + 1] = 0.0; _p[i + 2] = z.x; _p[i + 3] = c.x; _p[i + 4] = 0.0; _p[i + 5] = 1.0; _p[i + 6] = 0.0; _p[i + 7] = 0.05; _p[i + 8] = r.z; _p[i + 9] = 0.0; _p[i + 10] = z.z; _p[i + 11] = c.z
	_p[i + 12] = col.r; _p[i + 13] = col.g; _p[i + 14] = col.b; _p[i + 15] = 1.0; _p[i + 16] = power; pn += 1

func flush() -> void:
	glare.multimesh.visible_instance_count = gn; pools.multimesh.visible_instance_count = pn; glare.visible = gn > 0; pools.visible = pn > 0
	if gn > 0: glare.multimesh.buffer = _g
	if pn > 0: pools.multimesh.buffer = _p
