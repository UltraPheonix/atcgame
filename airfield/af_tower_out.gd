class_name AfTowerOut
extends RefCounted
## The operations building at the foot of the tower and the parts that hang on the tower outside. Models: tools/make_tower_out.py; surfaces: airfield/tower_out.gdshader.

## name -> [kind (see the shader), paint, roughness, metal, light at night, share of it by day]
const KINDS := {
	"brick": [1, Color(0.42, 0.215, 0.155), 0.85, 0.0], "conc": [2, Color(0.80, 0.79, 0.76), 0.8, 0.0], "conc_in": [2, Color(0.62, 0.60, 0.57), 0.8, 0.0], "band": [2, Color(0.88, 0.86, 0.81), 0.8, 0.0],
	"cassette": [3, Color(0.86, 0.865, 0.85), 0.36, 0.25], "cassette_dark": [3, Color(0.23, 0.245, 0.26), 0.42, 0.35], "glass": [4, Color.WHITE, 0.05, 0.0], "hall": [9, Color.WHITE, 0.05, 0.0], "stone": [2, Color(0.60, 0.575, 0.53), 0.7, 0.0],
	"gravel": [5, Color(0.72, 0.70, 0.66), 0.95, 0.0], "membrane": [10, Color(0.30, 0.31, 0.32), 0.85, 0.0], "soffit": [8, Color(0.80, 0.79, 0.76), 0.5, 0.1], "louvre": [7, Color(0.36, 0.37, 0.38), 0.5, 0.4], "roller": [7, Color(0.62, 0.64, 0.65), 0.45, 0.4],
	"frame": [8, Color(0.13, 0.125, 0.12), 0.40, 0.4], "bronze": [8, Color(0.36, 0.25, 0.155), 0.34, 0.75], "alu": [8, Color(0.74, 0.75, 0.75), 0.38, 0.7], "steel": [0, Color(0.62, 0.64, 0.65), 0.50, 0.6], "ladder": [0, Color(0.62, 0.64, 0.65), 0.50, 0.6], "steel_dark": [0, Color(0.20, 0.21, 0.22), 0.5, 0.4],
	"galva": [0, Color(0.70, 0.72, 0.72), 0.46, 0.7], "unit": [0, Color(0.74, 0.735, 0.70), 0.5, 0.1], "white": [0, Color(0.88, 0.88, 0.86), 0.42, 0.0], "drumskin": [0, Color(0.80, 0.80, 0.78), 0.6, 0.0], "rubber": [10, Color(0.05, 0.05, 0.055), 0.8, 0.0],
	"post": [10, Color(0.86, 0.62, 0.04), 0.45, 0.0], "post_w": [10, Color(0.05, 0.05, 0.05), 0.5, 0.0], "soil": [10, Color(0.16, 0.115, 0.08), 0.95, 0.0], "leaf": [10, Color(0.16, 0.26, 0.09), 0.85, 0.0], "wood": [10, Color(0.46, 0.29, 0.16), 0.6, 0.0],
	"solar": [8, Color(0.05, 0.075, 0.17), 0.12, 0.35], "sky": [8, Color(0.62, 0.68, 0.70), 0.12, 0.1, Color(1.0, 0.86, 0.62) * 0.35, 0.0],
	"letters": [6, Color(0.90, 0.90, 0.88), 0.35, 0.0, Color(1.0, 0.95, 0.86) * 2.6, 0.02], "sign_white": [6, Color(0.92, 0.92, 0.90), 0.4, 0.0, Color(0.5, 0.5, 0.48), 0.0], "sign_dark": [6, Color(0.10, 0.11, 0.12), 0.4, 0.0],
	"lamp": [6, Color(0.92, 0.90, 0.85), 0.3, 0.0, Color(1.0, 0.86, 0.66) * 4.5, 0.05], "ring_lamp": [6, Color(0.88, 0.89, 0.88), 0.3, 0.0, Color(0.85, 0.93, 1.0) * 2.4, 0.0], "red_lamp": [6, Color(0.50, 0.03, 0.02), 0.25, 0.0, Color(1.0, 0.07, 0.03) * 5.0, 0.08]}
## Throw no shadow anybody could see: flat on something else, glass, light, or a finger thick
const NO_SHADE := ["letters", "sign_white", "sign_dark", "lamp", "ring_lamp", "red_lamp", "glass", "hall", "gravel", "membrane", "soffit", "solar", "sky", "soil", "post_w", "drumskin", "rubber", "ladder"]
## The tower's own outside surfaces that get this dress too (tower/tower_materials.gd asks)
const TOWER := {"concrete": "conc", "clad": "cassette", "clad_dark": "cassette_dark"}

static var _made := {}
var root := Node3D.new()

static func surface(n: String) -> ShaderMaterial:
	if _made.has(n): return _made[n]
	var d: Array = KINDS.get(n, KINDS.steel); var m := ShaderMaterial.new(); m.shader = load("res://airfield/tower_out.gdshader")
	m.set_shader_parameter("kind", d[0]); m.set_shader_parameter("paint", d[1]); m.set_shader_parameter("rough", d[2]); m.set_shader_parameter("metal", d[3])
	if d.size() > 4: var g: Color = d[4]; m.set_shader_parameter("glow", Vector3(g.r, g.g, g.b)); m.set_shader_parameter("by_day", d[5])
	if d[0] == 2: m.set_shader_parameter("cast_a", load("res://assets/photo/cast_a.webp")); m.set_shader_parameter("cast_n", load("res://assets/photo/cast_n.webp"))
	if d[0] == 5: m.set_shader_parameter("stones_a", load("res://assets/photo/gravel_a.webp"))
	_made[n] = m; return m

func _init() -> void:
	root.name = "TowerOut"
	for file in ["base", "skin"]:
		var s: Node3D = (load("res://assets/tower_out/%s.glb" % file) as PackedScene).instantiate(); root.add_child(s); s.position = Vector3(Airport.TOWER_POS.x, 0, Airport.TOWER_POS.z)
		for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name).get_slice("__", 1); mi.material_override = surface(n); mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if n in ["letters", "ring_lamp", "red_lamp"]: mi.visibility_range_end = 9000.0
			elif n in ["post", "post_w", "soil", "leaf", "wood", "rubber", "sign_white", "lamp", "ladder"]: mi.visibility_range_end = 700.0
			elif n in ["steel", "steel_dark", "galva", "unit", "sky", "frame"]: mi.visibility_range_end = 2600.0
		var shade := MeshInstance3D.new(); shade.name = "Shade_" + file; shade.mesh = load("res://assets/tower_out/shade_%s.res" % file); shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; shade.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; s.add_child(shade)
