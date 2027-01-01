class_name AircraftOverflights
extends Node3D
## Scenery: airliners passing far overhead with contrails. They are not part of the simulation and cannot be selected.

const SPEED := 235.0 # m/s
const HEIGHT := 9800.0
const SPAN := 52000.0
var items := []
var next := 2.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	for i in 2: if rng.randf() < 0.6: _launch(rng.randf_range(0.2, 0.8))

## The white line behind it, 26 km long, backwards from the aircraft
static func trail() -> MeshInstance3D:
	var t := MeshInstance3D.new(); var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var l := 26000.0
	for tilt in [Vector3(1, 0, 0), Vector3(0, 1, 0)]: AircraftPuffs._quad(st, tilt * -28 + Vector3(0, 0, 90), tilt * 28 + Vector3(0, 0, 90), tilt * 210 + Vector3(0, -30, l), tilt * -210 + Vector3(0, -30, l), Color(1, 1, 1))
	t.mesh = st.commit(); var m := ShaderMaterial.new(); m.shader = preload("res://aircraft/contrail.gdshader"); t.material_override = m; t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; return t

func _launch(progress: float) -> void:
	var h := rng.randf() * TAU; var dir := Vector3(sin(h), 0, -cos(h)); var side := Vector3(dir.z, 0, -dir.x) * rng.randf_range(-16000, 16000); var n := Node3D.new(); add_child(n)
	var t := trail(); var m: ShaderMaterial = t.material_override; n.add_child(t)
	var v := AircraftVisual.new(); v.setup(["B77W", "A333", "B789"][rng.randi() % 3], "", "", rng.randf()); v.set_lod(2); v.gear(0.0, 0.0); v.flush(); n.add_child(v); m.set_shader_parameter("seed", rng.randf() * 100.0)
	n.basis = Basis(Vector3.UP, -h); items.append({"n": n, "m": m, "dir": dir, "from": side - dir * SPAN, "s": progress * SPAN * 2.0, "y": HEIGHT + rng.randf_range(-900, 1500)})

func _process(dt: float) -> void:
	var wx := Sim.wx; var clear := clampf(1.25 - wx.cover * 1.5, 0.0, 1.0) * clampf((wx.vis_sm - 4.0) / 5.0, 0.0, 1.0); visible = clear > 0.02
	var k := float(Sim.time_scale) if Sim.running else (0.0 if Game.state == Game.State.PAUSED else 1.0); next -= dt * k
	if next <= 0.0: next = rng.randf_range(70, 240); if items.size() < 3 and visible: _launch(0.0)
	for i in range(items.size() - 1, -1, -1):
		var o: Dictionary = items[i]; o.s += SPEED * dt * k
		if o.s > SPAN * 2.0 + 26000.0: o.n.queue_free(); items.remove_at(i); continue
		o.n.position = o.from + o.dir * o.s + Vector3(0, o.y, 0); o.m.set_shader_parameter("amount", clear * clampf(o.s / 9000.0, 0.0, 1.0))
