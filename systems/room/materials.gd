class_name SystemMaterials
extends RefCounted
## All surfaces of the equipment room and the switch panels. Nearly everything is one material: the row of T is written into the second texture
## coordinate by tools/make_plant.py, which reads the order of the names from here. Run it again after adding or moving a row.
##
##   SystemMaterials.new().get_mat("body")      "body" | "print" | "leds" | "mimic" | "ribbon" | "lamp" | "emerg" | "sky" | "led_green" | "glass" | "acrylic" | "torch_glass" | "fridge"
##   .light(sky, room, lamp)                    light for the room when no tower drives it (the tower's own set_in() reaches every material in `inner`)

const LAYERS := ["coat", "brushed", "oak", "fabric", "concrete", "tile", "perf", "block", "soffit", "rib", "foil", "foam"]      ## order in assets/plant/layers_*.png
## name: [layer, colour (sRGB), repeats per metre, roughness x, metallic, bump, chips to bare metal, polished edges, smudges]
const T := {
	"block": ["block", Color(0.80, 0.79, 0.74), 0.625, 1.0, 0.0, 1.0, 0.0, 0.0, 0.6], "block_low": ["block", Color(0.40, 0.50, 0.50), 0.625, 0.72, 0.0, 1.0, 0.0, 0.0, 1.0], "skirt": ["coat", Color(0.16, 0.18, 0.19), 4.0, 0.9, 0.0, 0.7, 0.0, 0.6, 1.0],
	"tile": ["tile", Color(0.86, 0.87, 0.87), 0.8333, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0], "tile_perf": ["perf", Color(0.62, 0.63, 0.64), 6.6667, 1.0, 0.4, 1.0, 0.0, 0.8, 0.8], "mat": ["rib", Color(0.34, 0.35, 0.36), 16.667, 1.0, 0.0, 1.0, 0.0, 0.0, 0.6],
	"soffit": ["soffit", Color(0.78, 0.77, 0.73), 0.41667, 1.0, 0.0, 1.0, 0.0, 0.0, 0.3], "foam": ["foam", Color(0.46, 0.47, 0.50), 5.0, 1.0, 0.0, 1.0, 0.0, 0.0, 0.0], "concrete": ["concrete", Color(0.62, 0.61, 0.59), 0.5, 0.9, 0.0, 1.0, 0.0, 0.0, 1.0],
	"paint_grey": ["coat", Color(0.735, 0.745, 0.725), 9.0, 0.95, 0.0, 0.8, 0.9, 0.0, 1.0], "paint_white": ["coat", Color(0.86, 0.86, 0.83), 9.0, 0.85, 0.0, 0.7, 0.7, 0.0, 1.0], "paint_dark": ["coat", Color(0.215, 0.225, 0.235), 9.0, 0.95, 0.1, 0.9, 1.0, 0.0, 1.0],
	"paint_black": ["coat", Color(0.115, 0.118, 0.125), 9.0, 0.9, 0.15, 0.9, 0.9, 0.3, 1.0], "paint_blue": ["coat", Color(0.19, 0.29, 0.38), 8.0, 0.8, 0.0, 0.7, 1.0, 0.0, 1.0], "paint_green": ["coat", Color(0.15, 0.36, 0.30), 8.0, 0.65, 0.0, 0.7, 1.0, 0.0, 1.0],
	"panel": ["coat", Color(0.155, 0.162, 0.17), 10.0, 0.95, 0.2, 0.8, 0.45, 0.6, 1.0], "server_black": ["coat", Color(0.13, 0.133, 0.14), 11.0, 0.85, 0.2, 0.7, 0.3, 0.7, 0.8], "server_grey": ["coat", Color(0.60, 0.61, 0.60), 11.0, 0.85, 0.1, 0.7, 0.7, 0.0, 0.8],
	"red": ["coat", Color(0.70, 0.075, 0.06), 9.0, 0.7, 0.0, 0.6, 0.6, 0.0, 0.8], "yellow": ["coat", Color(0.90, 0.68, 0.10), 9.0, 0.8, 0.0, 0.6, 0.6, 0.0, 0.8], "green": ["coat", Color(0.11, 0.36, 0.24), 9.0, 0.7, 0.0, 0.5, 0.0, 0.5, 0.6], "marker_blue": ["coat", Color(0.13, 0.29, 0.50), 9.0, 0.65, 0.0, 0.5, 0.0, 0.5, 0.6],
	"plastic_black": ["coat", Color(0.115, 0.118, 0.125), 11.0, 0.85, 0.0, 0.8, 0.0, 0.8, 0.9], "plastic_grey": ["coat", Color(0.55, 0.555, 0.55), 11.0, 0.95, 0.0, 0.8, 0.0, 0.4, 0.8], "plastic_white": ["coat", Color(0.88, 0.875, 0.84), 9.0, 0.7, 0.0, 0.5, 0.0, 0.3, 0.7], "white_gloss": ["coat", Color(0.90, 0.895, 0.87), 7.0, 0.35, 0.0, 0.3, 0.0, 0.0, 0.7], "ivory": ["coat", Color(0.88, 0.865, 0.80), 9.0, 0.7, 0.0, 0.4, 0.0, 0.2, 0.5],
	"rubber": ["coat", Color(0.13, 0.13, 0.135), 8.0, 1.5, 0.0, 1.0, 0.0, 0.3, 0.6], "slot": ["coat", Color(0.035, 0.036, 0.04), 4.0, 1.4, 0.0, 0.3, 0.0, 0.0, 0.0], "lcd": ["coat", Color(0.42, 0.47, 0.40), 4.0, 0.3, 0.0, 0.0, 0.0, 0.0, 0.6], "perf_dark": ["perf", Color(0.24, 0.245, 0.255), 16.0, 0.8, 0.3, 1.0, 0.0, 0.5, 0.6],
	"metal_light": ["brushed", Color(0.72, 0.725, 0.73), 5.0, 1.0, 0.9, 1.0, 0.0, 0.7, 0.9], "metal_dark": ["coat", Color(0.19, 0.20, 0.215), 8.0, 0.9, 0.35, 0.9, 0.7, 0.4, 1.0], "alu": ["brushed", Color(0.72, 0.725, 0.73), 5.0, 1.1, 0.85, 1.0, 0.0, 0.6, 0.9], "steel": ["brushed", Color(0.66, 0.665, 0.67), 8.0, 0.85, 1.0, 0.6, 0.0, 0.7, 0.9], "zinc": ["coat", Color(0.62, 0.635, 0.645), 5.0, 1.0, 0.75, 1.0, 0.0, 0.5, 1.3],
	"brushed": ["brushed", Color(0.78, 0.785, 0.79), 8.0, 0.75, 1.0, 0.8, 0.0, 0.5, 0.8], "chrome": ["coat", Color(0.86, 0.87, 0.88), 6.0, 0.18, 1.0, 0.1, 0.0, 0.0, 0.5], "brass": ["coat", Color(0.76, 0.60, 0.32), 9.0, 0.7, 1.0, 0.6, 0.0, 0.8, 1.0], "copper": ["coat", Color(0.78, 0.47, 0.33), 9.0, 0.7, 1.0, 0.6, 0.0, 0.7, 1.2], "rust": ["concrete", Color(0.44, 0.27, 0.19), 6.0, 1.1, 0.2, 1.4, 0.0, 0.0, 1.0], "foil": ["foil", Color(0.80, 0.805, 0.81), 2.857, 1.0, 0.85, 1.0, 0.0, 0.0, 0.8],
	"filter": ["fabric", Color(0.42, 0.44, 0.44), 20.0, 1.2, 0.0, 1.0, 0.0, 0.0, 1.2], "oak": ["oak", Color(0.80, 0.72, 0.62), 1.0, 0.95, 0.0, 1.0, 0.0, 0.3, 1.0], "cardboard": ["concrete", Color(0.72, 0.56, 0.38), 3.0, 1.1, 0.0, 0.3, 0.0, 0.0, 0.6], "tape": ["coat", Color(0.80, 0.70, 0.50), 6.0, 0.6, 0.0, 0.3, 0.0, 0.0, 0.6], "paper": ["coat", Color(0.92, 0.905, 0.85), 6.0, 1.6, 0.0, 0.3, 0.0, 0.0, 0.5],
	"book_red": ["fabric", Color(0.46, 0.13, 0.12), 14.0, 0.9, 0.0, 0.6, 0.0, 0.3, 0.6], "book_green": ["fabric", Color(0.20, 0.40, 0.27), 14.0, 0.9, 0.0, 0.6, 0.0, 0.3, 0.6], "hivis": ["fabric", Color(0.80, 0.95, 0.12), 14.0, 1.0, 0.0, 0.8, 0.0, 0.0, 0.8], "reflective": ["brushed", Color(0.72, 0.74, 0.76), 8.0, 0.7, 0.6, 0.6, 0.0, 0.0, 0.5], "tool_shadow": ["coat", Color(0.24, 0.27, 0.30), 6.0, 1.1, 0.0, 0.4, 0.0, 0.0, 0.8], "coffee": ["coat", Color(0.13, 0.07, 0.04), 4.0, 0.2, 0.0, 0.0, 0.0, 0.0, 0.0],
	"cable_black": ["coat", Color(0.105, 0.107, 0.112), 10.0, 1.1, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_grey": ["coat", Color(0.52, 0.525, 0.52), 10.0, 1.1, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_white": ["coat", Color(0.82, 0.815, 0.78), 10.0, 1.0, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_blue": ["coat", Color(0.12, 0.27, 0.52), 10.0, 1.0, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_yellow": ["coat", Color(0.88, 0.70, 0.12), 10.0, 1.0, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_orange": ["coat", Color(0.80, 0.33, 0.08), 10.0, 1.0, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_green": ["coat", Color(0.20, 0.44, 0.16), 10.0, 1.0, 0.0, 0.5, 0.0, 0.0, 0.8], "cable_red": ["coat", Color(0.62, 0.09, 0.08), 10.0, 1.0, 0.0, 0.5, 0.0, 0.0, 0.8],
}
const PRINTS := {"print": 0.05, "print_gloss": 0.95, "engrave": 0.55, "exit": 0.7}         ## how glossy
const ROWS := 80
const MIMIC := [Color(1.0, 0.50, 0.06), Color(0.10, 0.95, 0.35), Color(0.16, 0.50, 1.0)]
var inner := {}                       ## name -> ShaderMaterial that takes sky_l, room_l, room_l2, lamp_l, flash
var glow := {}                        ## name -> StandardMaterial3D that shines
var _other := {}

func _make(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://systems/room/%s.gdshader" % shader); return m

func get_mat(n: String) -> Material:
	if inner.has(n): return inner[n]
	if glow.has(n): return glow[n]
	if _other.has(n): return _other[n]
	match n:
		"body":
			var m := _make("plant"); var a := []; var b := []; var c := []
			for k in T:
				var d: Array = T[k]; var l: Color = d[1].srgb_to_linear(); a.append(Vector4(l.r, l.g, l.b, d[3])); b.append(Vector4(d[4], d[5], d[2], LAYERS.find(d[0]))); c.append(Vector4(d[6], d[7], d[8], 0))
			while a.size() < ROWS: a.append(Vector4(1, 0, 1, 1)); b.append(Vector4(0, 0, 1, 0)); c.append(Vector4.ZERO)
			m.set_shader_parameter("look", a); m.set_shader_parameter("form", b); m.set_shader_parameter("use", c); m.set_shader_parameter("wear_map", load("res://assets/plant/wear.png"))
			m.set_shader_parameter("tex_a", load("res://assets/plant/layers_a.png")); m.set_shader_parameter("tex_n", load("res://assets/plant/layers_n.png")); inner[n] = m; return m
		"print":
			var m := _make("print"); m.set_shader_parameter("atlas", load("res://assets/plant/atlas.png")); m.set_shader_parameter("wear_map", load("res://assets/plant/wear.png")); inner[n] = m; return m
		"mimic":
			var m := _make("mimic"); var c := []
			for i in 16: var l: Color = MIMIC[{4: 1, 5: 1, 6: 1, 7: 2, 8: 2, 9: 2, 11: 1, 12: 2, 14: 1}.get(i, 0)].srgb_to_linear(); c.append(Vector3(l.r, l.g, l.b))
			m.set_shader_parameter("colour", c); inner[n] = m; return m
		"ribbon": inner[n] = _make("ribbon"); return inner[n]
		"leds", "fridge": _other[n] = _make(n); return _other[n]
		"glass", "acrylic", "torch_glass":
			var g := StandardMaterial3D.new(); g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; g.albedo_color = {"glass": Color(0.10, 0.13, 0.13, 0.16), "acrylic": Color(0.80, 0.86, 0.88, 0.20), "torch_glass": Color(0.85, 0.87, 0.85, 0.25)}[n]; g.roughness = 0.04; g.metallic_specular = 0.6; g.cull_mode = BaseMaterial3D.CULL_DISABLED
			_other[n] = g; return g
		"lamp", "emerg", "sky", "led_green":
			var g := StandardMaterial3D.new(); g.albedo_color = {"lamp": Color(0.85, 0.85, 0.83), "emerg": Color(0.75, 0.78, 0.80), "sky": Color(0, 0, 0), "led_green": Color(0.05, 0.12, 0.06)}[n]; g.roughness = 0.4; g.emission_enabled = true; g.emission_energy_multiplier = 0.0
			g.emission = {"lamp": Color(1.0, 0.965, 0.90), "emerg": Color(0.93, 0.97, 1.0), "sky": Color(0.8, 0.9, 1.0), "led_green": Color(0.10, 1.0, 0.30)}[n]; glow[n] = g; return g
	push_warning("plant: no material " + n); return get_mat("body")

func light(sky: Vector3, room := Vector3.ZERO, lamp := Vector3.ZERO) -> void:
	for m in inner.values(): m.set_shader_parameter("sky_l", sky); m.set_shader_parameter("room_l", room); m.set_shader_parameter("room_l2", room); m.set_shader_parameter("lamp_l", lamp)

## How bright a lamp looks, 0..1 and more.
func shine(n: String, k: float) -> void: (get_mat(n) as StandardMaterial3D).emission_energy_multiplier = k
