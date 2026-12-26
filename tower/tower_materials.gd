class_name TowerMaterials
extends RefCounted
## All surface materials of the tower, by the names used in tools/make_tower.py.
## Columns: texture, tint (sRGB), repeats per metre (0 = unique UVs), roughness multiplier, metallic, normal strength, extras.

const T := {
	"carpet": ["carpet2", Color(0.45, 0.425, 0.405), 0.75, 1.0, 0.0, 0.8],
	"cabinet_green": ["laminate", Color(0.285, 0.375, 0.33), 2.0, 0.95, 0.0, 1.0],
	"soffit": ["coat", Color(0.70, 0.665, 0.60), 3.0, 1.5, 0.0, 0.5],
	"felt_night": ["fabric", Color(0.085, 0.10, 0.135), 5.0, 1.2, 0.0, 0.8],
	"oak_dark": ["oak", Color(0.42, 0.335, 0.275), 1.0, 0.85, 0.0, 1.0],
	"oak_mid": ["oak", Color(0.71, 0.655, 0.60), 1.0, 0.95, 0.0, 1.0],
	"leather_green": ["coat", Color(0.10, 0.20, 0.155), 7.0, 0.9, 0.0, 1.6],
	"leather_tan": ["coat", Color(0.52, 0.30, 0.165), 6.0, 0.85, 0.0, 1.8],
	"velvet": ["fabric", Color(0.13, 0.245, 0.27), 12.5, 1.1, 0.0, 0.5],
	"wool": ["fabric", Color(0.74, 0.42, 0.24), 5.0, 1.2, 0.0, 1.4],
	"terracotta": ["coat", Color(0.66, 0.36, 0.24), 5.0, 1.4, 0.0, 0.8],
	"glass_green": ["coat", Color(0.035, 0.20, 0.115), 1.0, 0.12, 0.0, 0.0],
	"enamel_green": ["coat", Color(0.075, 0.17, 0.14), 4.0, 0.25, 0.0, 0.0],
	"croissant": ["oak", Color(0.86, 0.56, 0.26), 9.0, 0.8, 0.0, 0.6],
	"star": ["coat", Color(0.5, 0.5, 0.5), 1.0, 1.0, 0.0, 0.0],
	"print2": ["atlas2", Color(0.96, 0.96, 0.95), 0.0, 1.0, 0.0, 0.0, 0.7],
	"ceiling": ["ceiling", Color(0.62, 0.62, 0.61), 0.8333, 1.0, 0.0, 0.8],
	"ceiling_dark": ["ceiling", Color(0.62, 0.62, 0.61), 0.8333, 1.0, 0.0, 0.8],
	"plaster": ["coat", Color(0.75, 0.71, 0.64), 3.0, 1.45, 0.0, 0.7],
	"plaster_dark": ["coat", Color(0.66, 0.65, 0.62), 3.0, 1.45, 0.0, 0.7],
	"wall_blue": ["coat", Color(0.42, 0.52, 0.54), 3.0, 1.35, 0.0, 0.7],
	"laminate": ["laminate", Color(0.29, 0.28, 0.272), 2.0, 0.95, 0.0, 1.0],
	"cabinet": ["laminate", Color(0.70, 0.67, 0.61), 2.0, 1.0, 0.0, 1.0],
	"oak": ["oak", Color(0.80, 0.765, 0.725), 1.0, 0.95, 0.0, 1.0],
	"metal_dark": ["coat", Color(0.18, 0.175, 0.17), 6.0, 0.95, 0.25, 0.8],
	"metal_light": ["brushed", Color(0.74, 0.745, 0.75), 4.0, 0.95, 0.9, 1.0],
	"alu": ["brushed", Color(0.72, 0.725, 0.73), 4.0, 1.1, 0.85, 1.0],
	"steel": ["brushed", Color(0.66, 0.665, 0.67), 6.0, 0.85, 1.0, 0.6],
	"brass": ["brushed", Color(0.83, 0.65, 0.38), 6.0, 0.95, 0.95, 0.7],
	"linen": ["fabric", Color(0.93, 0.86, 0.74), 10.0, 1.1, 0.0, 0.8],
	"hivis": ["fabric", Color(0.86, 0.78, 0.12), 10.0, 1.0, 0.0, 0.8],
	"rug": ["fabric", Color(0.41, 0.205, 0.145), 6.0, 1.2, 0.0, 1.2], "rug_dark": ["fabric", Color(0.17, 0.16, 0.17), 6.0, 1.2, 0.0, 1.2], "rug_light": ["fabric", Color(0.80, 0.70, 0.54), 6.0, 1.2, 0.0, 1.2],
	"chrome": ["brushed", Color(0.86, 0.87, 0.88), 6.0, 0.22, 1.0, 0.1],
	"rubber": ["coat", Color(0.13, 0.13, 0.135), 8.0, 1.5, 0.0, 1.0],
	"plastic_black": ["coat", Color(0.115, 0.12, 0.13), 10.0, 0.85, 0.0, 0.8],
	"plastic_grey": ["coat", Color(0.56, 0.565, 0.56), 10.0, 0.95, 0.0, 0.8],
	"plastic_white": ["coat", Color(0.90, 0.895, 0.87), 8.0, 0.6, 0.0, 0.4],
	"red": ["coat", Color(0.74, 0.085, 0.07), 8.0, 0.6, 0.0, 0.5],
	"marker_blue": ["coat", Color(0.13, 0.28, 0.50), 8.0, 0.6, 0.0, 0.4],
	"book_green": ["fabric", Color(0.27, 0.42, 0.33), 14.0, 0.9, 0.0, 0.5],
	"strip_blue": ["coat", Color(0.28, 0.48, 0.70), 8.0, 0.7, 0.0, 0.3],
	"strip_amber": ["coat", Color(0.86, 0.66, 0.22), 8.0, 0.7, 0.0, 0.3],
	"leather": ["coat", Color(0.165, 0.16, 0.16), 5.0, 1.0, 0.0, 2.2],
	"fabric_blue": ["fabric", Color(0.62, 0.74, 0.88), 12.5, 1.0, 0.0, 0.8],
	"fabric_warm": ["fabric", Color(0.78, 0.46, 0.22), 12.5, 1.0, 0.0, 0.9],
	"fabric_dark": ["fabric", Color(0.27, 0.262, 0.25), 6.25, 1.0, 0.0, 0.8],
	"cork": ["grain", Color(0.80, 0.60, 0.42), 4.0, 1.0, 0.0, 0.6],
	"soil": ["grain", Color(0.23, 0.165, 0.12), 5.0, 1.1, 0.0, 2.0],
	"bark": ["oak", Color(0.42, 0.36, 0.30), 8.0, 1.6, 0.0, 1.0],
	"leaf": ["leaf", Color(0.88, 0.95, 0.80), 0.0, 1.0, 0.0, 0.7],
	"leaf2": ["leaf", Color(0.66, 0.86, 0.62), 0.0, 0.85, 0.0, 0.8],
	"coffee": ["coat", Color(0.13, 0.07, 0.04), 4.0, 0.25, 0.0, 0.0],
	"ball_blue": ["coat", Color(0.12, 0.30, 0.62), 4.0, 0.18, 0.0, 0.0],
	"apple": ["coat", Color(0.72, 0.16, 0.10), 8.0, 0.55, 0.0, 0.2],
	"apple2": ["coat", Color(0.55, 0.66, 0.20), 8.0, 0.55, 0.0, 0.2],
	"smoke_glass": ["coat", Color(0.06, 0.065, 0.07), 1.0, 0.14, 0.0, 0.0],
	"lens": ["coat", Color(0.06, 0.05, 0.10), 1.0, 0.08, 0.3, 0.0],
	"gun_body": ["coat", Color(0.30, 0.32, 0.29), 10.0, 0.95, 0.3, 1.0],
	"print": ["atlas", Color(0.96, 0.96, 0.95), 0.0, 1.0, 0.0, 0.0, 0.85],
	"mug_print": ["atlas", Color(1, 1, 1), 0.0, 1.0, 0.0, 0.0, 0.3],
	"print_gloss": ["atlas", Color(0.96, 0.96, 0.96), 0.0, 1.0, 0.0, 0.0, 0.16],
	"print_glow": ["atlas", Color(0.5, 0.5, 0.5), 0.0, 1.0, 0.0, 0.0, 0.5],
	"print_white": ["coat", Color(0.93, 0.925, 0.90), 6.0, 1.6, 0.0, 0.2],
	"led_dark": ["coat", Color(0.10, 0.42, 0.24), 6.0, 0.7, 0.0, 0.3],
	# little lights: emission is set by tower.gd
	"downlight": ["coat", Color(0.80, 0.80, 0.80), 1.0, 1.0, 0.0, 0.0], "lamp_glow": ["coat", Color(0.7, 0.7, 0.7), 1.0, 1.0, 0.0, 0.0],
	"led_green": ["coat", Color(0.05, 0.10, 0.06), 1.0, 1.0, 0.0, 0.0], "led_blink": ["coat", Color(0.05, 0.10, 0.06), 1.0, 1.0, 0.0, 0.0], "led_red": ["coat", Color(0.16, 0.03, 0.03), 1.0, 1.0, 0.0, 0.0],
	"led_amber": ["coat", Color(0.14, 0.09, 0.02), 1.0, 1.0, 0.0, 0.0], "screen_small": ["coat", Color(0.03, 0.05, 0.06), 1.0, 0.4, 0.0, 0.0], "glowstrip": ["coat", Color(0.62, 0.68, 0.55), 1.0, 1.0, 0.0, 0.0], "gun_lens": ["coat", Color(0.25, 0.27, 0.27), 1.0, 0.15, 0.0, 0.0],
	# outside
	"concrete": ["concrete", Color(0.86, 0.85, 0.83), 0.25, 1.0, 0.0, 1.0],
	"clad": ["coat", Color(0.83, 0.84, 0.835), 1.0, 0.85, 0.15, 0.4],
	"clad_dark": ["coat", Color(0.25, 0.27, 0.29), 1.5, 0.85, 0.3, 0.5],
	"roof": ["concrete", Color(0.66, 0.66, 0.66), 0.5, 1.0, 0.0, 0.5],
	"plate": ["plate", Color(0.60, 0.61, 0.62), 2.5, 1.0, 0.45, 1.0],
	"steel_ext": ["coat", Color(0.66, 0.68, 0.69), 6.0, 0.85, 0.55, 0.6],
	"solar": ["coat", Color(0.035, 0.055, 0.12), 1.0, 0.18, 0.35, 0.0],
	"slit": ["coat", Color(0.10, 0.12, 0.14), 1.0, 0.2, 0.2, 0.0],
	"obstruction": ["coat", Color(0.55, 0.05, 0.04), 1.0, 0.3, 0.0, 0.0], "beacon_white": ["coat", Color(0.7, 0.7, 0.68), 1.0, 0.2, 0.0, 0.0], "beacon_green": ["coat", Color(0.10, 0.45, 0.25), 1.0, 0.2, 0.0, 0.0],
}
const GLOWS := {
	"led_green": Vector3(0.10, 1.5, 0.35), "led_red": Vector3(1.6, 0.08, 0.05), "led_amber": Vector3(1.6, 0.75, 0.08), "screen_small": Vector3(0.12, 0.42, 0.52), "print_glow": Vector3(0.9, 0.9, 0.9), "glowstrip": Vector3(0.02, 0.035, 0.015), "star": Vector3(0.9, 1.0, 1.25), "glass_green": Vector3(0.0, 0.03, 0.012),
}
var inner := {}      ## name -> ShaderMaterial lit by baked interior light
var outer := {}
var glass := []      ## window glass
var clear := {}
var special := {}    ## surfaces with a shader of their own (tower/interior/)
var _in := preload("res://tower/surf_in.gdshader")
var _out := preload("res://tower/surf_out.gdshader")
var _clear := preload("res://tower/clear.gdshader")
var _flat: ImageTexture

func _init() -> void:
	var im := Image.create(4, 4, false, Image.FORMAT_RGB8); im.fill(Color(0.5, 0.5, 1.0)); _flat = ImageTexture.create_from_image(im)

func get_mat(n: String, outside: bool) -> Material:
	if n in ["clear_glass", "water"]:
		if not clear.has(n):
			var c := ShaderMaterial.new(); c.shader = _clear
			c.set_shader_parameter("tint", Color(0.55, 0.68, 0.66, 0.07) if n == "clear_glass" else Color(0.45, 0.65, 0.85, 0.32)); clear[n] = c
		return clear[n]
	if n in ["sky_ceiling", "case_glass"]:
		if not special.has(n): var q := ShaderMaterial.new(); q.shader = load("res://tower/interior/%s.gdshader" % n); special[n] = q
		return special[n]
	var cache := outer if outside else inner
	if cache.has(n): return cache[n]
	if not T.has(n): push_warning("tower: no material " + n)
	var d: Array = T.get(n, T["plastic_grey"])
	var m := ShaderMaterial.new(); m.shader = _out if outside else _in
	m.set_shader_parameter("tex_a", load("res://assets/tower/%s.png" % d[0] if d[0].begins_with("atlas") else "res://assets/tower/%s_a.png" % d[0]))
	m.set_shader_parameter("tex_n", _flat if d[0].begins_with("atlas") or d[5] == 0.0 else load("res://assets/tower/%s_n.png" % d[0]))
	m.set_shader_parameter("tint", d[1]); m.set_shader_parameter("uv_scale", Vector2.ONE * (d[2] if d[2] > 0.0 else 1.0))
	m.set_shader_parameter("rough", d[6] if d.size() > 6 else d[3]); m.set_shader_parameter("metal", d[4]); m.set_shader_parameter("bump", d[5])
	if GLOWS.has(n): m.set_shader_parameter("glow", GLOWS[n])
	if n == "print_glow": m.set_shader_parameter("glow_tex", 1.0)
	cache[n] = m
	return m

func set_in(param: String, v: Variant) -> void:
	for k in inner: inner[k].set_shader_parameter(param, v)

func set_glow(n: String, v: Vector3) -> void:
	for c in [inner, outer]:
		if c.has(n): c[n].set_shader_parameter("glow", v)
