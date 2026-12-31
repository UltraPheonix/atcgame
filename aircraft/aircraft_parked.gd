class_name AircraftParked
extends Node3D
## Draws the planes that stay for days (sim/long_stay.gd): one mesh each (a coarser one for the shadow of a near one), red covers in the engines.
## One that goes, or a new one, changes only while nobody looks at the place; see _seen().

const A = preload("res://airfield/af_kit.gd")
const LATEST := 240.0                 ## seconds after which one that has to go goes, seen or not

class Item:
	var q: Dictionary
	var near: MeshInstance3D
	var shade: MeshInstance3D
	var mat: ShaderMaterial
	var lod := -1
	var gone := 0.0

var layer: Node3D
var items: Array[Item] = []
var covers: MultiMeshInstance3D
var _t := 0.0
var _covers_n := -1

func _ready() -> void:
	var k := A.new(); var red := Color(0.62, 0.045, 0.03) # a cloth plug with a white band and a strap, radius 1, opening towards -Z
	k.xf = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO); k.cyl(Vector3(0, -0.12, 0), 0.94, 0.94, 0.13, 20, red, A.PLAIN, 0.0, false); k.cyl(Vector3(0, 0.01, 0), 0.94, 0.62, 0.07, 20, red, A.PLAIN, 0.0, false); k.cyl(Vector3(0, 0.08, 0), 0.62, 0.05, 0.03, 20, red, A.PLAIN); k.xf = Transform3D.IDENTITY
	k.box(Vector3(0, -0.16, -0.125), Vector3(1.24, 0.32, 0.02), Color(0.86, 0.85, 0.82)); k.box(Vector3(0, -1.55, -0.06), Vector3(0.10, 0.62, 0.02), red)
	var xf := []; xf.resize(96); xf.fill(Transform3D(Basis(), Vector3(0, -60, 0))); covers = k.multi("EngineCovers", xf, [], 900.0, false); covers.custom_aabb = AABB(Vector3(-1500, -1, -80), Vector3(3000, 20, 260)); add_child(covers)

func update(sdt: float, cam: Camera3D) -> void:
	_t -= sdt if sdt > 0.0 else 0.02
	if _t > 0.0: return
	_t = 0.4; var have := {}; var changed := false
	for i in range(items.size() - 1, -1, -1):
		var it := items[i]
		if LongStay.list.has(it.q): have[it.q.id] = true; continue
		it.gone += 0.4; var here: Dictionary = LongStay.on(it.q.stand); var due: bool = it.gone > LATEST or not here.is_empty() or Sim.aircraft.is_empty() or _wanted(it.q.stand)
		if due or not _seen(cam, it.q.pos, it.q.type): it.near.queue_free(); it.shade.queue_free(); items.remove_at(i); changed = true
	for q in LongStay.list:
		if have.has(q.id): continue
		if Sim.time > 5.0 and _seen(cam, q.pos, q.type) and not Sim.time - q.get("since", 0.0) > 900.0: continue
		if items.any(func(o: Item) -> bool: return o.q.stand == q.stand and q.stand != ""): continue
		_add(q); changed = true
	var cp: Vector3 = cam.global_position if cam != null else Airport.TOWER_POS + Vector3(0, 52, 0); var n: float = layer.night
	for it in items:
		var L: float = AircraftData.D[it.q.type].L; var px: float = L * layer.view_h * 0.5 / layer.fov_tan / maxf(cp.distance_to(it.q.pos), 1.0); var lod := 0 if px > 260.0 else (1 if px > 46.0 else 2)
		if lod != it.lod: it.lod = lod; it.near.mesh = AircraftVisual.rig_of(it.q.type).mesh[lod]
		var cast: bool = layer.shades(it.q.pos, L); it.near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast and lod > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		it.near.visible = px > 1.0 and cp.distance_to(it.q.pos) < layer.vis_m * 1.6; it.shade.visible = lod == 0 and it.near.visible and cast
		it.mat.set_shader_parameter("cabin", 0.55 * n if it.q.crew in ["clean", "load"] else 0.0); it.mat.set_shader_parameter("logo", n if it.q.bridge else 0.0)
	if changed: _place_covers()

## Somebody taxis in to this very stand.
func _wanted(stand: String) -> bool:
	return Sim.aircraft.any(func(a: Aircraft) -> bool: return a.stand == stand and stand != "" and a.on_ground and a.is_arrival)

func _seen(cam: Camera3D, p: Vector3, type: String) -> bool:
	if cam == null: return false
	var r: float = AircraftData.D[type].L * 0.5
	for o in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 4, r), Vector3(0, 4, -r)]: if cam.is_position_in_frustum(p + o): return true
	return false

func _add(q: Dictionary) -> void:
	var it := Item.new(); it.q = q; it.mat = Liveries.material(q.type, q.airline, q.reg, q.seed); it.mat.set_shader_parameter("dirt", 0.45 + 0.55 * fposmod(q.seed * 5.1, 1.0)); it.mat.set_shader_parameter("rigged", true); it.mat.set_shader_parameter("pose", AircraftVisual.parked_pose(q.type))
	var d: Dictionary = AircraftData.D[q.type]; var off := Vector3(0, 0, d.mlg - AircraftTypes.get_type(q.type).nose); var xf := Transform3D(Basis(Vector3.UP, Units.yaw(q.heading)), q.pos) * Transform3D(Basis(), off)
	it.near = MeshInstance3D.new(); it.near.name = "Stay_%s_%s" % [q.type, q.reg]; it.near.material_override = it.mat; it.near.transform = xf; it.near.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; it.near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(it.near)
	it.shade = MeshInstance3D.new(); it.shade.mesh = AircraftVisual.rig_of(q.type).mesh[1]; it.shade.material_override = it.mat; it.shade.transform = xf; it.shade.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; it.shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; add_child(it.shade)
	items.append(it)

func _place_covers() -> void:
	var n := 0
	for it in items:
		var d: Dictionary = AircraftData.D[it.q.type]
		if not it.q.covers or d.has("prop"): continue
		for e in d.eng:
			if n >= covers.multimesh.instance_count: break
			var r: float = e[3]; covers.multimesh.set_instance_transform(n, it.near.transform * Transform3D(Basis().scaled(Vector3(r, r, r)), Vector3(e[0], e[1], e[2] - d.mlg + 0.10 * r))); n += 1
	covers.multimesh.visible_instance_count = n
