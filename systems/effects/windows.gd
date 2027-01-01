class_name SysWindows
extends Node3D
## The cab windows: fog on the inside when the heating is off on a damp night, and wipers on the three panes that face the runways.
## The wipers clear the drops of tower/'s rain glass: its shader gets one extra factor at run time and is otherwise untouched.

const Y0 := 0.75                         ## window from here to
const Y1 := 3.85                         ## here above the cab floor, leaning out 15 degrees
const D0 := 7.28
const LEAN := 15.0
const FRONT := [7, 0, 1]                 ## panes with wipers
const PIVOT_X := [-1.36, 1.36]           ## two arms a pane
const PIVOT_S := 0.10                    ## height of the spindle above the lower edge, along the glass
const REACH := [0.75, 2.25]              ## the blade, m from the spindle
const PARK := 1.53                       ## rad: resting along the sill, out of the view
const SWING := 0.86                      ## rad each side of straight up
const STROKE := [1.55, 1.55, 0.95]       ## s for one sweep, by knob position
const REST := [0.0, 2.4, 0.0]            ## s parked between double strokes
const MASK := """
uniform float wp_t = 99.0; uniform float wp_stroke = 1.0; uniform float wp_cycle = 2.0; uniform vec4 wp_geo = vec4(1.36, 0.1, 0.75, 2.25); uniform float wp_swing = 0.86; uniform float wp_rain = 0.0; uniform float wp_on = 1.0;
// time since the blade last passed here decides how much water is back on the glass
float wp_mask(vec2 p, vec2 size) {
	float m = 1.0;
	for (int i = 0; i < 2; i++) {
		vec2 d = vec2(p.x - size.x * 0.5 - (i == 0 ? -wp_geo.x : wp_geo.x), size.y - wp_geo.y - p.y); float r = length(d); float a = atan(d.x, d.y);
		float in_r = smoothstep(wp_geo.z - 0.015, wp_geo.z + 0.015, r) * smoothstep(wp_geo.w + 0.015, wp_geo.w - 0.015, r) * smoothstep(wp_swing + 0.02, wp_swing - 0.01, abs(a));
		float s = acos(clamp(-a / wp_swing, -1.0, 1.0)) / 3.14159265 * wp_stroke; float back = 2.0 * wp_stroke - s; float t = min(wp_t, 98.0);
		float ago = t - s; if (t >= back) ago = t - back; else if (t < s) ago = wp_t + wp_cycle - back;
		float w = 1.0 - smoothstep(0.05, mix(9.0, 2.6, wp_rain), ago); float streak = 0.12 * step(0.86, fract(sin(floor(r * 210.0) * 91.7) * 4375.85));
		m = min(m, 1.0 - in_r * max(w - streak * w, 0.0) * wp_on);
	}
	return m;
}
"""

var sys: TowerSystems
var _rest := 1.0                         ## 1 = the arms lie along the sill
var fog := 0.0                           ## shown now, 0..1
var speed := 0                           ## 0 off, 1 slow, 2 fast: what the motors do, not where the knob stands
var phase := 0.0                         ## s since the last double stroke began
var parked := true
var passes := 0                          ## strokes since the shift began
var _fog: Array[MeshInstance3D] = []
var _arms: Array[Node3D] = []            ## six arms, all driven alike
var _rain_mats: Array = []
var _drip := 0.0
var _heat := 0.0
var _mask_on := false
var _on := 1.0
var _run := 1                            ## the speed this stroke was started with

func setup(s: TowerSystems) -> void: sys = s; name = "Windows"

func _ready() -> void:
	var sh: Shader = preload("res://systems/effects/fog_glass.gdshader")
	for i in 8:
		var m := ShaderMaterial.new(); m.shader = sh; m.render_priority = 4; m.set_shader_parameter("seed", float(i) * 2.3 + 0.7); m.set_shader_parameter("size_m", Vector2(6.4, (Y1 - Y0) / cos(deg_to_rad(LEAN))))
		var mi := MeshInstance3D.new(); mi.mesh = _pane(i); mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.layers = 4; mi.basis = Basis(Vector3.UP, -i * PI / 4.0); mi.visible = false; add_child(mi); _fog.append(mi)
	if Game.tower != null: _make_arms(); _patch_rain()

## A pane just inside the glass; the south one leaves room for the door.
func _pane(i: int) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var t := tan(PI / 8.0); var d0 := D0 - 0.016; var d1 := d0 + (Y1 - Y0) * tan(deg_to_rad(LEAN)); var wide := d1 * t * 2.0
	for q in ([[-1.0, 1.0, Y0]] if i != 4 else [[-1.0, -0.575, Y0], [0.575, 1.0, Y0], [-0.575, 0.575, 2.18]]):
		var c := []
		for k in [[q[2], 0], [q[2], 1], [Y1, 1], [Y1, 0]]:
			var d := lerpf(d0, d1, (k[0] - Y0) / (Y1 - Y0)); var x: float = q[k[1]]; if absf(x) == 1.0: x *= d * t
			c.append([Vector3(x, Airport.CAB_FLOOR_Y + k[0], -d), Vector2(x / wide + 0.5, (Y1 - k[0]) / (Y1 - Y0))])
		for k in [0, 1, 2, 0, 2, 3]: st.set_normal(Vector3.BACK); st.set_uv(c[k][1]); st.add_vertex(c[k][0])
	return st.commit()

## The plane of the outside of pane i: x to the right seen from inside, y up along the glass, z towards the room. Origin in the middle of the lower edge.
static func glass_frame(i: int, off := 0.0) -> Transform3D:
	var f := Basis(Vector3.UP, -i * PI / 4.0) * Basis(Vector3.RIGHT, -deg_to_rad(LEAN)); var o := Basis(Vector3.UP, -i * PI / 4.0) * Vector3(0, Airport.CAB_FLOOR_Y + Y0, -D0)
	return Transform3D(f, o - f.z * off)

func _make_arms() -> void:
	if not ResourceLoader.exists("res://systems/effects/wiper.glb"): return
	var root: Node = load("res://systems/effects/wiper.glb").instantiate(); var mats: TowerMaterials = Game.tower.mats; var parts := []
	for mi in root.find_children("*", "MeshInstance3D", true, false): var bits := String(mi.name).split("__"); parts.append([mi.mesh, bits[0], bits[1]])
	root.free()
	var all := []
	for i in FRONT:
		for x in PIVOT_X:
			var base := Node3D.new(); base.transform = glass_frame(i, 0.012) * Transform3D(Basis(), Vector3(x, PIVOT_S, 0)); add_child(base); var arm := Node3D.new(); base.add_child(arm); _arms.append(arm)
			for q in parts:
				var mi := MeshInstance3D.new(); mi.mesh = q[0]; mi.name = q[2]; mi.material_override = TowerShade.grey() if q[2] == "shade" else mats.get_mat(q[2], true); mi.visibility_range_end = 120.0; mi.layers = 1
				(arm if q[1] == "arm" else base).add_child(mi)
			TowerShade.brought(arm.get_children()); TowerShade.brought(base.find_children("*", "MeshInstance3D", false, false)); TowerShade.join(arm, [], "wiper_arm"); all.append(arm)
	TowerShade.join(self, all)      # the six feet never move: one shadow
	_pose()

func _patch_rain() -> void:
	var done := {}
	for i in FRONT:
		if i >= Game.tower._rain.size(): return
		var m: ShaderMaterial = Game.tower._rain[i].material_override
		if not done.has(m.shader):
			var code := m.shader.code; var at := code.find("void fragment()"); var end := code.rfind("}")
			if at < 0 or not code.contains("size_m") or code.find("void light()") > at: push_warning("wipers: the rain shader has changed, drops will not be wiped"); return
			var s := Shader.new(); s.code = code.substr(0, at) + MASK + code.substr(at, end - at) + "\tALPHA *= wp_mask(UV * size_m, size_m);\n" + code.substr(end); done[m.shader] = s
		m.shader = done[m.shader]; m.set_shader_parameter("wp_geo", Vector4(PIVOT_X[1], PIVOT_S, REACH[0], REACH[1])); m.set_shader_parameter("wp_swing", SWING); _rain_mats.append(m)

func _tell(param: String, v: Variant) -> void:
	for m in _rain_mats: m.set_shader_parameter(param, v)

func reset() -> void:
	_on = 1.0; _tell("wp_on", 1.0)
	fog = 0.0; _drip = 0.0; phase = 0.0; parked = true; speed = 0; passes = 0; _heat = 0.0; _show_fog(); _pose(); _wipe()

func has_power() -> bool: return sys.b.board.MAIN

## Simulated time: how wet the inside is, and the drip.
func step(dt: float) -> void:
	fog = sys.b.fog_glass; _drip = _drip + dt if fog > 0.35 else maxf(0.0, _drip - dt * 6.0)
	_heat = move_toward(_heat, 1.0 if sys.b.live("glass_heat") and sys.b.knobs.glass_heat else 0.0, dt / 18.0)

func tick(delta: float) -> void:
	_show_fog()
	speed = clampi(int(sys.b.knobs.wipers), 0, 2) if has_power() else 0
	if parked and _rest < 1.0: _pose()
	if parked and speed == 0:
		if _mask_on and Game.state == Game.State.SHIFT: phase += delta; _wipe(); _mask_on = phase < 40.0
		return
	if Game.state != Game.State.SHIFT: return
	if not has_power():                                           # without electricity they stop where they are and the glass gets wet again
		if _on > 0.0: _on = maxf(0.0, _on - delta / 5.0); _tell("wp_on", _on)
		return
	if _on < 1.0: _on = 1.0; _tell("wp_on", 1.0)
	var st: float = STROKE[_run]; var was := phase; phase += delta
	if parked: parked = false; phase = 0.0; was = -1.0; _run = speed; st = STROKE[_run]
	for edge in [0.0, st]:
		if was < edge and phase >= edge: passes += 1; sys.sounds.event("wiper", "front")
	if phase >= 2.0 * st:
		if speed == 0: parked = true
		elif phase >= 2.0 * st + REST[_run]: phase = 0.0; _run = speed; passes += 1; sys.sounds.event("wiper", "front")
	_mask_on = true; _pose(); _wipe()

## -1 left .. 1 right
func swing() -> float:
	var st: float = STROKE[_run]; return -cos(minf(phase / st, 2.0) * PI)

func _pose() -> void:
	_rest = move_toward(_rest, 1.0 if parked else 0.0, get_process_delta_time() / 0.9)
	var a := lerpf(-swing() * SWING, PARK, smoothstep(0.0, 1.0, _rest)) if not parked else lerpf(SWING, PARK, smoothstep(0.0, 1.0, _rest))
	for n in _arms: n.rotation.z = a

func _wipe() -> void:
	var st: float = STROKE[_run]
	for m in _rain_mats:
		m.set_shader_parameter("wp_t", phase if _mask_on else 99.0); m.set_shader_parameter("wp_stroke", st); m.set_shader_parameter("wp_cycle", (2.0 * st + REST[_run]) if passes > 2 else 200.0); m.set_shader_parameter("wp_rain", Sim.wx.precip_rate if Sim.wx != null else 0.0)

func _show_fog() -> void:
	var on := fog > 0.01
	if _fog.is_empty() or (not on and not _fog[0].visible): return
	var veil := Vector3(0.02, 0.024, 0.03)
	if on and Game.tower != null:
		var m: ShaderMaterial = Game.tower.mats.inner.values()[0]; var sky: Variant = m.get_shader_parameter("sky_l"); var room: Variant = m.get_shader_parameter("room_l"); var lamp: Variant = m.get_shader_parameter("lamp_l")
		if sky != null: veil = sky * 0.75 + room * 0.5 + lamp * 0.05
	for i in _fog.size():
		_fog[i].visible = on
		if on: var m: ShaderMaterial = _fog[i].material_override; m.set_shader_parameter("fog", fog); m.set_shader_parameter("heat", _heat if fog < 0.98 else 0.0); m.set_shader_parameter("drip", _drip); m.set_shader_parameter("veil", veil)
