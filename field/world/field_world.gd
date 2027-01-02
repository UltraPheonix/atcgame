class_name FieldWorld
extends Node3D
## Everything the airport's own systems look and sound like outside: the runway surface, the teams at work, de-icing, birds, sensors, the microburst.
## Only reads Game.field, Sim and the world. Add one of these to the running game (field/airport_systems.gd does) and it finds the rest by itself.
##
##   advance(dt)             move on by dt simulated seconds (tests; in the game _process does it)
##   surface.at(p)           water, snow, slush, ice, fluid, rubber, cleared, tracks in mm or 0..1 at a place on a runway
##   crews.teams             [{kind, team, pair, mode out|run|spot|home, units}], crews.hold_point(pair)
##   life.flocks, ramp.wet   birds as drawn; aircraft id -> 0 orange .. 1 green fluid
##   sound.heard             the last sounds made

const MAX_STEP := 5.0

var lights: FieldLights
var puffs: FieldPuffs
var surface: FieldSurface
var crews: FieldCrews
var ramp: FieldRamp
var life: FieldLife
var props: FieldProps
var burst: FieldBurst
var site: FieldSite                     ## what the company has closed or is building
var sound: FieldSound
var cost_ms := 0.0
var sky := {}
var _f: AirportField
var _sim_t := 0.0
var _clock := 0.0
var _world: Node = null
var _adopted := false
var _wheel := {}

func _ready() -> void:
	name = "FieldWorld"; process_priority = 90                     # after aircraft and airfield have moved
	lights = FieldLights.new(); puffs = FieldPuffs.new(); surface = FieldSurface.new(); crews = FieldCrews.new(lights, puffs); ramp = FieldRamp.new(lights, puffs); life = FieldLife.new(); props = FieldProps.new(); burst = FieldBurst.new(); site = FieldSite.new(); sound = FieldSound.new()
	for n in [surface, props, crews, ramp, life, burst, site, puffs, lights, sound]: add_child(n)
	_sim_t = Sim.time

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec(); var d := Sim.time - _sim_t; _sim_t = Sim.time
	if d < 0.0 or d > MAX_STEP: d = 0.0
	advance(d, delta); cost_ms = lerpf(cost_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.05)

func advance(dt: float, real := -1.0) -> void:
	var f: AirportField = Game.field; visible = f != null
	if f == null: sound.quiet(); return
	if f != _f: _f = f; for n in [surface, crews, ramp, life, sound, site]: n.reset()
	if not _adopted: _adopt()
	_clock += dt if real < 0.0 else (real if dt > 0.0 else 0.0); _read_sky(f)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null; var eye := cam.global_position if cam != null else Vector3(0, 81.7, 92)
	lights.begin(sky.night, sky.vis); FieldVehicle.plume_time(fposmod(_clock, 3600.0))
	surface.advance(f, dt, crews.advance(f, dt, cam, sky)); ramp.advance(f, dt, cam, sky); life.advance(f, dt, crews, lights, sky, cam); props.advance(f, dt, crews, lights, sky, eye); burst.advance(f, dt, sky); site.advance(dt, cam, lights, sky); _wheels(dt, cam)
	surface.paint(f, sky); puffs.advance(dt, Vector3(sky.wind.x, 0, sky.wind.y)); lights.flush(); props.hold_radar(f); sound.advance(f, dt, self, eye)

func _adopt() -> void:
	var af: Node = null
	if Game.main != null and "mods" in Game.main: af = Game.main.mods.get("airfield")
	if af == null: af = get_tree().root.find_child("Pavement", true, false); if af != null: af = af.get_parent()
	if af != null and af.find_child("Pavement", true, false) != null: _adopted = true; surface.adopt(af)

func _find_world() -> Node:
	if _world == null or not is_instance_valid(_world):
		_world = Game.main.mods.get("world") if Game.main != null and "mods" in Game.main else null
		if _world == null and is_inside_tree(): for c in get_tree().root.get_children(): if "haze_color" in c and "state" in c: _world = c
	return _world

static func _col(v: Variant, or_: Color) -> Color: return v if v is Color else (Color(v.x, v.y, v.z) if v is Vector3 else or_)

func _read_sky(f: AirportField) -> void:
	var w := _find_world(); var s: Dictionary = w.state if w != null else {}; var haze := _col(s.get("haze"), Color(.55, .6, .66)); var up := _col(s.get("amb"), Color(.35, .45, .6)); var deck := _col(s.get("deck"), haze); var wv := Sim.wx.wind_vec()
	sky = {"night": float(w.night) if w != null else 0.0, "vis": float(s.get("vis_m", 30000.0)), "wet": float(s.get("wetness", Sim.wx.wetness)), "wind": s.get("wind", Vector2(wv.x, wv.z)), "low": Vector3(haze.r, haze.g, haze.b), "high": Vector3(up.r, up.g, up.b).lerp(Vector3(deck.r, deck.g, deck.b), clampf(float(s.get("stratus", 0.0)), 0.0, 1.0)),
		"cloud": Vector3(haze.r, haze.g, haze.b).lerp(Vector3(deck.r, deck.g, deck.b), 0.5), "sun": Vector3(0, 0, 0), "sun_dir": w.sun_dir if w != null else Vector3.UP, "base": float(s.get("base", 900.0)), "t": _clock, "rain": f.rain}
	var sc := _col(s.get("sun_col"), Color.BLACK); sky.sun = Vector3(sc.r, sc.g, sc.b).limit_length(3.0)

## Standing water and loose snow behind landing wheels, more than the light spray the aircraft layer already makes.
func _wheels(dt: float, cam: Camera3D) -> void:
	for ac in Sim.aircraft:
		if not ac.on_ground or ac.gs < 18.0: _wheel.erase(ac.id); continue
		var s := surface.at(ac.pos)
		if s.is_empty(): continue
		surface.rolled(ac.pos, dt * 0.10); var water: float = clampf((s[0] - 1.2) / 2.5, 0.0, 1.0) + s[2] * 0.12; var snow: float = clampf(s[1] / 6.0, 0.0, 1.0); var am: float = clampf(maxf(water, snow), 0.0, 1.0) * clampf((ac.gs - 18.0) / 70.0, 0.0, 1.0)
		if am < 0.04 or FieldKit.pixels(cam, ac.pos, 30.0) < 6.0: continue
		var a: float = _wheel.get(ac.id, 0.0) + dt * 34.0 * am; var d := Units.dir(ac.heading); var r := Vector3(-d.z, 0, d.x); var v: float = ac.gs * Units.MS_PER_KT; var tr: float = ac.perf().get("track", 7.6)
		while a >= 1.0:
			a -= 1.0; var side := -1.0 if randf() < 0.5 else 1.0; var p: Vector3 = ac.pos + r * side * tr * 0.5 - d * randf_range(1.0, 5.0) + Vector3(0, 0.7, 0); p.y = 0.7
			if snow > water: puffs.spawn(p, d * v * 0.35 + r * side * randf_range(1, 6) + Vector3(0, randf_range(1.0, 5.0), 0), randf_range(1.8, 3.6), 1.6, randf_range(8.0, 14.0), Color(.88, .91, .95, .34), FieldPuffs.SNOW)
			else: puffs.spawn(p, d * v * 0.45 + r * side * randf_range(2, 9) + Vector3(0, randf_range(3.0, 8.5), 0), randf_range(1.0, 2.0), 0.9, randf_range(5.0, 9.0), Color(.84, .87, .90, .42), FieldPuffs.DROPS)
		_wheel[ac.id] = a

## For the lead's performance page: what this part of the picture is made of right now.
func census() -> Dictionary:
	var tris := 0; var draws := 0; var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not n.visible: continue
		var m: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D else null)
		if m != null:
			var k := 1
			if n is MultiMeshInstance3D: k = n.multimesh.instance_count if n.multimesh.visible_instance_count < 0 else n.multimesh.visible_instance_count
			for i in m.get_surface_count(): draws += 1; var a: int = m.surface_get_array_index_len(i) if m is ArrayMesh else 6; tris += k * a / 3
		stack.append_array(n.get_children())
	return {"triangles": tris, "draws": draws, "ms": cost_ms}
