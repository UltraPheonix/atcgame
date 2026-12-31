class_name TowerMaterials
extends RefCounted
## All surface materials of the tower, by the names used in tools/make_tower.py.
## TEX: what the maps from tools/make_tower_surf.py are: shader, repeats per metre along u and v at true scale, and how they behave:
##   used    how much smears, scratches and dust show      untile  1 hides the repetition
##   polish  edges rubbed smooth                            fuzz    light caught by the pile of cloth
## T: texture, tint (sRGB), scale (1 = true size, 2 = twice as fine; 0 = unique UVs), roughness multiplier, metallic, normal strength, extras (see TEX; "gloss": roughness of prints).
## Colours stay between charcoal (about 0.15) and fresh paint (about 0.94): nothing in a room is blacker or whiter than that.

const TEX := {
	"desk": {"shader": "surf_in", "per": Vector2(2, 2), "used": 0.8, "untile": 1.0, "polish": 0.8},
	"powder": {"shader": "surf_in", "per": Vector2(10, 10), "used": 0.7, "untile": 1.0, "polish": 0.8},
	"abs": {"shader": "surf_in", "per": Vector2(12.5, 12.5), "used": 0.7, "untile": 1.0, "polish": 1.0},
	"gum": {"shader": "surf_in", "per": Vector2(10, 10), "used": 0.5, "untile": 1.0, "polish": 0.5},
	"tiles": {"shader": "surf_in", "per": Vector2(0.83333, 0.83333), "used": 0.2},
	"paper": {"shader": "surf_in", "per": Vector2(5, 5), "used": 0.15},
	"hairline": {"shader": "surf_metal", "per": Vector2(4, 4), "used": 0.8, "polish": 0.35},
	"weave": {"shader": "surf_cloth", "per": Vector2(15.625, 15.625), "used": 0.35, "fuzz": 1.0},
	"felt": {"shader": "surf_cloth", "per": Vector2(6.6667, 6.6667), "used": 0.2, "fuzz": 1.0},
	"timber": {"shader": "surf_wood", "per": Vector2(0.5, 2), "used": 0.7, "polish": 0.7},
	"coat": {"shader": "surf_in", "per": Vector2(8, 8), "used": 0.4},
	"concrete": {"shader": "surf_in", "per": Vector2(0.25, 0.25), "used": 0.7},
	"grain": {"shader": "surf_in", "per": Vector2(5, 5)},
	# photographs (world/photo.gd says how many metres one tile covers)
	"loop": {"shader": "surf_carpet", "used": 0.3, "fuzz": 0.4}, "oak": {"shader": "surf_wood", "used": 0.7, "polish": 0.7}, "walnut": {"shader": "surf_wood", "used": 0.7, "polish": 0.7},
	"render": {"shader": "surf_in", "used": 0.35, "untile": 1.0}, "coated": {"shader": "surf_in", "used": 1.0, "untile": 1.0},
	"nappa": {"shader": "surf_in", "used": 0.8, "untile": 1.0, "polish": 0.6}, "saddle": {"shader": "surf_in", "used": 0.8, "untile": 1.0, "polish": 0.6},
	"tweed": {"shader": "surf_cloth", "used": 0.35, "fuzz": 1.0}, "wool": {"shader": "surf_cloth", "used": 0.2, "fuzz": 1.0},
	"tread": {"shader": "surf_in", "used": 0.6}, "galva": {"shader": "surf_in", "used": 0.6, "untile": 1.0}, "houseleaf": {"shader": "surf_in", "per": Vector2.ONE},
}
const T := {
	# floors, walls, ceilings
	"carpet": ["loop", Color(0.425, 0.43, 0.44), 1.0, 1.0, 0.0, 1.0],
	"rug": ["tweed", Color(0.50, 0.255, 0.18), 0.6, 1.05, 0.0, 1.0], "rug_dark": ["tweed", Color(0.235, 0.225, 0.235), 0.6, 1.05, 0.0, 1.0], "rug_light": ["tweed", Color(0.90, 0.80, 0.63), 0.6, 1.05, 0.0, 1.0],
	"plaster": ["render", Color(0.79, 0.755, 0.69), 1.0, 1.0, 0.0, 1.0],
	"plaster_dark": ["render", Color(0.70, 0.69, 0.66), 1.0, 1.0, 0.0, 1.0],
	"wall_blue": ["render", Color(0.455, 0.545, 0.56), 1.0, 0.95, 0.0, 1.0],
	"soffit": ["render", Color(0.76, 0.73, 0.675), 1.0, 1.05, 0.0, 0.8],
	"ceiling": ["tiles", Color(0.70, 0.70, 0.69), 1.0, 1.0, 0.0, 1.0], "ceiling_dark": ["tiles", Color(0.70, 0.70, 0.69), 1.0, 1.0, 0.0, 1.0],
	"felt_night": ["felt", Color(0.235, 0.255, 0.30), 1.0, 1.0, 0.0, 1.0], "felt_band": ["felt", Color(0.375, 0.36, 0.34), 1.0, 1.0, 0.0, 1.0], "felt_petrol": ["felt", Color(0.165, 0.305, 0.34), 1.0, 1.0, 0.0, 1.0],
	"carpet_walk": ["loop", Color(0.575, 0.53, 0.47), 1.0, 1.0, 0.0, 1.0], "carpet_lid": ["loop", Color(0.50, 0.47, 0.43), 1.0, 1.0, 0.0, 1.0],
	"engraved": ["atlas_cab", Color(0.96, 0.96, 0.96), 0.0, 1.0, 0.25, 0.0, {"gloss": 0.42}], "engraved_floor": ["atlas_cab", Color(0.96, 0.96, 0.96), 0.0, 1.0, 0.6, 0.0, {"gloss": 0.40}], "print_cab": ["atlas_cab", Color(0.94, 0.94, 0.93), 0.0, 1.0, 0.0, 0.0, {"gloss": 0.7}],
	"locker_blue": ["powder", Color(0.30, 0.42, 0.455), 1.0, 0.95, 0.0, 0.8], "fabric_petrol": ["tweed", Color(0.17, 0.335, 0.375), 1.0, 1.0, 0.0, 1.0],
	# the floors below (floors/)
	"epoxy": ["coated", Color(0.55, 0.575, 0.565), 1.0, 1.0, 0.0, 1.0], "lino": ["desk", Color(0.62, 0.605, 0.565), 0.7, 0.9, 0.0, 1.0], "raised": ["desk", Color(0.52, 0.525, 0.52), 1.0, 0.85, 0.0, 0.8],
	"glazed": ["coat", Color(0.20, 0.33, 0.30), 0.75, 0.24, 0.0, 0.12, {"used": 0.5, "polish": 0.5}], "glazed2": ["coat", Color(0.90, 0.885, 0.83), 0.75, 0.24, 0.0, 0.12, {"used": 0.5, "polish": 0.5}],
	"vent": ["powder", Color(0.17, 0.172, 0.18), 1.0, 1.1, 0.0, 1.0], "ceil_night": ["render", Color(0.255, 0.25, 0.245), 1.0, 1.0, 0.0, 0.8],
	# the lantern: ceiling in two steps, console ring, platform (LIGHT: edge_glow, spot_warm and task_glow shine with the evening light, see tower.gd)
	"oak_slat": ["oak", Color(0.93, 0.87, 0.80), 1.0, 1.0, 0.0, 1.0], "charcoal": ["desk", Color(0.235, 0.24, 0.245), 1.0, 1.0, 0.0, 1.0],
	"carpet_blue": ["loop", Color(0.205, 0.335, 0.375), 1.0, 1.0, 0.0, 1.0], "carpet_worn": ["loop", Color(0.50, 0.495, 0.485), 1.0, 1.0, 0.0, 0.8], "brass_ring": ["hairline", Color(0.86, 0.72, 0.47), 1.6, 0.80, 1.0, 1.0],
	# joinery and desks
	"laminate": ["desk", Color(0.365, 0.372, 0.372), 1.0, 1.0, 0.0, 1.0],
	"cabinet": ["powder", Color(0.76, 0.735, 0.68), 1.0, 0.95, 0.0, 0.8],
	"cabinet_green": ["powder", Color(0.315, 0.405, 0.36), 1.0, 0.90, 0.0, 0.8],
	"oak": ["oak", Color(0.945, 0.925, 0.96), 1.0, 1.0, 0.0, 1.0],
	"oak_mid": ["oak", Color(0.87, 0.825, 0.83), 1.0, 0.95, 0.0, 1.0],
	"oak_dark": ["walnut", Color(0.86, 0.82, 0.79), 1.0, 0.90, 0.0, 1.0],
	"walnut": ["walnut", Color(0.75, 0.685, 0.63), 1.35, 0.72, 0.0, 0.8],      # the wood of the curved desks (BossDeskTop.LOOK), for what stands beside them
	"bark": ["timber", Color(0.60, 0.60, 0.60), 3.0, 1.6, 0.0, 2.0, {"polish": 0.0, "used": 0.0}],
	# cloth and leather
	"leather": ["nappa", Color(0.215, 0.21, 0.21), 1.0, 1.0, 0.0, 1.0],
	"leather_green": ["nappa", Color(0.135, 0.235, 0.185), 1.0, 0.95, 0.0, 0.8],
	"leather_tan": ["saddle", Color(0.60, 0.37, 0.225), 1.0, 0.95, 0.0, 1.0],
	"velvet": ["felt", Color(0.20, 0.345, 0.375), 2.0, 0.9, 0.0, 0.5, {"fuzz": 3.0}],
	"wool": ["wool", Color(0.88, 0.54, 0.34), 1.0, 1.0, 0.0, 1.0, {"fuzz": 1.4}],
	"linen": ["weave", Color(0.97, 0.91, 0.80), 1.3, 1.0, 0.0, 0.8, {"fuzz": 0.4}],
	"hivis": ["weave", Color(0.94, 0.87, 0.20), 2.2, 0.9, 0.0, 0.5, {"fuzz": 0.2}],
	"fabric_blue": ["tweed", Color(0.34, 0.44, 0.515), 1.0, 1.0, 0.0, 1.0],
	"fabric_warm": ["tweed", Color(0.88, 0.54, 0.285), 1.0, 1.0, 0.0, 1.0],
	"fabric_dark": ["tweed", Color(0.325, 0.318, 0.305), 1.0, 1.0, 0.0, 1.0],
	"book_green": ["weave", Color(0.33, 0.49, 0.40), 3.0, 0.75, 0.0, 0.4, {"fuzz": 0.0}],
	# metal
	"metal_dark": ["powder", Color(0.255, 0.252, 0.248), 1.0, 1.0, 0.0, 1.1],
	"metal_light": ["hairline", Color(0.835, 0.84, 0.845), 1.0, 1.0, 1.0, 1.0],
	"alu": ["hairline", Color(0.815, 0.82, 0.825), 1.0, 1.15, 1.0, 1.0],
	"steel": ["hairline", Color(0.785, 0.785, 0.78), 1.6, 0.85, 1.0, 1.0],
	"brass": ["hairline", Color(0.90, 0.79, 0.565), 1.6, 0.85, 1.0, 1.0],
	"chrome": ["coat", Color(0.87, 0.88, 0.89), 0.75, 0.16, 1.0, 0.03, {"used": 0.25}],
	"gun_body": ["powder", Color(0.345, 0.365, 0.335), 1.0, 0.95, 0.0, 1.0],
	# plastic, rubber, paint
	"rubber": ["gum", Color(0.185, 0.185, 0.19), 1.0, 1.0, 0.0, 1.0],
	"plastic_black": ["abs", Color(0.178, 0.182, 0.19), 1.0, 1.0, 0.0, 1.8],
	"plastic_grey": ["abs", Color(0.625, 0.63, 0.62), 1.0, 1.0, 0.0, 1.8],
	"plastic_white": ["abs", Color(0.955, 0.95, 0.925), 1.2, 0.8, 0.0, 1.3],
	"red": ["abs", Color(0.76, 0.115, 0.095), 1.2, 0.75, 0.0, 0.5],
	"marker_blue": ["abs", Color(0.16, 0.315, 0.54), 1.2, 0.8, 0.0, 0.6],
	"strip_blue": ["abs", Color(0.32, 0.52, 0.74), 1.2, 0.8, 0.0, 0.5], "strip_amber": ["abs", Color(0.90, 0.70, 0.27), 1.2, 0.8, 0.0, 0.5],
	"terracotta": ["render", Color(0.70, 0.405, 0.285), 2.0, 1.0, 0.0, 1.0],
	"glass_green": ["coat", Color(0.035, 0.20, 0.115), 0.125, 0.12, 0.0, 0.0],
	"enamel_green": ["coat", Color(0.105, 0.205, 0.17), 0.5, 0.25, 0.0, 0.06],
	"cork": ["grain", Color(0.80, 0.60, 0.42), 0.8, 1.0, 0.0, 0.6], "soil": ["grain", Color(0.27, 0.205, 0.16), 1.0, 1.1, 0.0, 2.0],
	"croissant": ["timber", Color(1.0, 0.80, 0.52), 6.0, 0.8, 0.0, 0.6, {"polish": 0.0, "used": 0.0}],
	"coffee": ["coat", Color(0.17, 0.105, 0.07), 0.5, 0.25, 0.0, 0.0], "ball_blue": ["coat", Color(0.12, 0.30, 0.62), 0.5, 0.18, 0.0, 0.0],
	"apple": ["coat", Color(0.72, 0.16, 0.10), 1.0, 0.55, 0.0, 0.2], "apple2": ["coat", Color(0.55, 0.66, 0.20), 1.0, 0.55, 0.0, 0.2],
	"smoke_glass": ["coat", Color(0.06, 0.065, 0.07), 0.125, 0.14, 0.0, 0.0], "lens": ["coat", Color(0.06, 0.05, 0.10), 0.125, 0.08, 0.0, 0.0],
	"leaf": ["houseleaf", Color(0.92, 0.95, 0.80), 0.0, 1.0, 0.0, 1.0], "leaf2": ["houseleaf", Color(0.70, 0.86, 0.66), 0.0, 0.85, 0.0, 1.0],
	# print
	"print": ["atlas", Color(0.94, 0.94, 0.93), 0.0, 1.0, 0.0, 0.0, {"gloss": 0.82}], "print2": ["atlas2", Color(0.94, 0.94, 0.93), 0.0, 1.0, 0.0, 0.0, {"gloss": 0.7}],
	"mug_print": ["atlas", Color(0.96, 0.96, 0.96), 0.0, 1.0, 0.0, 0.0, {"gloss": 0.3}], "print_gloss": ["atlas", Color(0.94, 0.94, 0.94), 0.0, 1.0, 0.0, 0.0, {"gloss": 0.16}],
	"print_glow": ["atlas", Color(0.5, 0.5, 0.5), 0.0, 1.0, 0.0, 0.0, {"gloss": 0.5}],
	"print_white": ["paper", Color(0.95, 0.945, 0.925), 1.0, 1.0, 0.0, 1.0],
	"led_dark": ["abs", Color(0.12, 0.44, 0.26), 1.2, 0.8, 0.0, 0.5],
	# little lights: emission is set by tower.gd
	"downlight": ["coat", Color(0.80, 0.80, 0.80), 0.125, 1.0, 0.0, 0.0], "lamp_glow": ["coat", Color(0.7, 0.7, 0.7), 0.125, 1.0, 0.0, 0.0],
	"edge_glow": ["coat", Color(0.78, 0.76, 0.72), 0.125, 1.0, 0.0, 0.0], "spot_warm": ["coat", Color(0.78, 0.76, 0.72), 0.125, 1.0, 0.0, 0.0], "task_glow": ["coat", Color(0.78, 0.76, 0.72), 0.125, 1.0, 0.0, 0.0],
	"led_green": ["coat", Color(0.05, 0.10, 0.06), 0.125, 1.0, 0.0, 0.0], "led_blink": ["coat", Color(0.05, 0.10, 0.06), 0.125, 1.0, 0.0, 0.0], "led_red": ["coat", Color(0.16, 0.03, 0.03), 0.125, 1.0, 0.0, 0.0],
	"led_amber": ["coat", Color(0.14, 0.09, 0.02), 0.125, 1.0, 0.0, 0.0], "screen_small": ["coat", Color(0.03, 0.05, 0.06), 0.125, 0.4, 0.0, 0.0], "glowstrip": ["coat", Color(0.62, 0.68, 0.55), 0.125, 1.0, 0.0, 0.0], "gun_lens": ["coat", Color(0.25, 0.27, 0.27), 0.125, 0.15, 0.0, 0.0],
	# outside
	"concrete": ["concrete", Color(0.86, 0.85, 0.83), 1, 1.0, 0.0, 1.0],
	"clad": ["galva", Color(0.83, 0.84, 0.835), 1.0, 0.85, 0.15, 0.6],
	"clad_dark": ["galva", Color(0.25, 0.27, 0.29), 1.0, 0.85, 0.3, 0.6],
	"roof": ["concrete", Color(0.66, 0.66, 0.66), 2, 1.0, 0.0, 0.5],
	"plate": ["tread", Color(0.60, 0.61, 0.62), 1, 1.0, 0.45, 1.0],
	"steel_ext": ["galva", Color(0.66, 0.68, 0.69), 1.0, 0.85, 0.55, 0.6],
	"solar": ["coat", Color(0.035, 0.055, 0.12), 0.125, 0.18, 0.35, 0.0],
	"slit": ["coat", Color(0.10, 0.12, 0.14), 0.125, 0.2, 0.2, 0.0],
	"obstruction": ["coat", Color(0.55, 0.05, 0.04), 0.125, 0.3, 0.0, 0.0], "beacon_white": ["coat", Color(0.7, 0.7, 0.68), 0.125, 0.2, 0.0, 0.0], "beacon_green": ["coat", Color(0.10, 0.45, 0.25), 0.125, 0.2, 0.0, 0.0],
}
## Surfaces with the same pictures that differ only in what stands behind the picture's name in T. tools/make_merge.py joins them in the models of the rooms: one mesh, one draw call;
## which of them a corner belongs to stands in the alpha of its vertex colour. Lights (GLOWS), carpets (their alpha says how worn they are) and scanned things stay alone.
const FAMILY := {
	"abs": ["plastic_black", "plastic_grey", "plastic_white", "red", "marker_blue", "strip_blue", "strip_amber"],
	"powder": ["metal_dark", "cabinet", "cabinet_green", "locker_blue", "gun_body", "vent"],
	"hairline": ["metal_light", "alu", "steel", "brass", "brass_ring"],
	"coat": ["chrome", "enamel_green", "coffee", "ball_blue", "apple", "apple2", "smoke_glass", "lens", "glazed", "glazed2"],
	"render": ["plaster", "plaster_dark", "wall_blue", "soffit", "ceil_night", "terracotta"],
	"desk": ["laminate", "charcoal", "lino", "raised"],
	"tweed": ["rug", "rug_dark", "rug_light", "fabric_petrol", "fabric_blue", "fabric_warm", "fabric_dark"],
	"felt": ["felt_night", "felt_band", "felt_petrol", "velvet"],
	"oak": ["oak", "oak_mid", "oak_slat"],
	"walnut": ["walnut", "oak_dark"],
	"timber": ["bark", "croissant"],
	"weave": ["linen", "hivis", "book_green"],
	"grain": ["cork", "soil"],
	"nappa": ["leather", "leather_green"],
	"houseleaf": ["leaf", "leaf2"],
	"atlas": ["print", "print_gloss"],
	"atlas_cab": ["engraved", "engraved_floor", "print_cab"],
	"tiles": ["ceiling", "ceiling_dark"],
}
const GLOWS := {
	"led_green": Vector3(0.10, 1.5, 0.35), "led_red": Vector3(1.6, 0.08, 0.05), "led_amber": Vector3(1.6, 0.75, 0.08), "screen_small": Vector3(0.12, 0.42, 0.52), "print_glow": Vector3(0.9, 0.9, 0.9), "glowstrip": Vector3(0.02, 0.035, 0.015), "star": Vector3(0.9, 1.0, 1.25), "glass_green": Vector3(0.0, 0.03, 0.012),
}
const LEAVES := ["ph_anthurium_botany_01", "ph_calathea_orbifolia_01", "ph_fern_02", "ph_potted_plant_02_leaves"]      ## cut out of their picture
var inner := {}      ## name -> ShaderMaterial lit by baked interior light
var outer := {}
var glass := []      ## window glass
var clear := {}
var alias := {}      ## name -> other name in T: the floors have a laminate of their own
var special := {}    ## surfaces with a shader of their own (tower/interior/)
var _out := preload("res://tower/surf_out.gdshader")
var _clear := preload("res://tower/clear.gdshader")
var _flat: ImageTexture
var _use := preload("res://assets/tower/use.png")
var core := Vector2(Airport.TOWER_POS.x, Airport.TOWER_POS.z)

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
	if n.begins_with("ph_"):       # a scanned thing: its two pictures lie in assets/cab
		var s := ShaderMaterial.new(); s.shader = load("res://tower/surf_leaf.gdshader" if n in LEAVES else "res://tower/surf_thing.gdshader"); var file := "res://assets/cab/" + n.substr(3)
		s.set_shader_parameter("tex_a", load(file + "_a.webp")); s.set_shader_parameter("tex_n", load(file + "_n.webp")); s.set_shader_parameter("use_map", _use); s.set_shader_parameter("core", core); s.set_shader_parameter("used", 0.25); cache[n] = s
		return s
	if outside and AfTowerOut.TOWER.has(n): cache[n] = AfTowerOut.surface(AfTowerOut.TOWER[n]); return cache[n]     # joints, stains, uneven sheets: airfield/tower_out.gdshader
	if n.begins_with("fam_"): cache[n] = _family(n.trim_prefix("fam_")); return cache[n]
	if not T.has(n): push_warning("tower: no material " + n)
	var d: Array = T.get(n, T["plastic_grey"]); var kind: Dictionary = TEX.get(d[0], {"shader": "surf_in", "per": Vector2.ONE}); var x: Dictionary = d[6] if d.size() > 6 else {}
	var m := ShaderMaterial.new(); m.shader = _out if outside else load("res://tower/%s.gdshader" % kind.shader)
	dress(m, d[0], d[5] == 0.0)
	var per: Vector2 = kind.per if kind.has("per") else Vector2.ONE / float(Photo.SIZE[d[0]])
	m.set_shader_parameter("tint", d[1]); m.set_shader_parameter("uv_scale", per * (d[2] if d[2] > 0.0 else 1.0))
	m.set_shader_parameter("rough", x.get("gloss", d[3])); m.set_shader_parameter("metal", d[4]); m.set_shader_parameter("bump", d[5])
	if not outside: for k in ["used", "untile", "polish", "fuzz"]: m.set_shader_parameter(k, x.get(k, kind.get(k, 0.0)))
	if GLOWS.has(n): m.set_shader_parameter("glow", GLOWS[n])
	if n == "print_glow": m.set_shader_parameter("glow_tex", 1.0)
	if not outside: m.set_shader_parameter("core", core)
	cache[n] = m
	return m

## One material for all surfaces of a family: tint, size of the picture and shine come from lists, see surf.gdshaderinc FAMILY.
func _family(f: String) -> ShaderMaterial:
	var tint: Array[Color] = []; var a: Array[Vector4] = []; var b: Array[Vector4] = []; var kind: Dictionary = TEX.get(f, {"shader": "surf_in", "per": Vector2.ONE}); var m := ShaderMaterial.new(); m.shader = load("res://tower/%s_f.gdshader" % kind.shader)
	dress(m, f); var per: Vector2 = kind.per if kind.has("per") else Vector2.ONE / float(Photo.SIZE[f])
	for i in 16:
		var n: String = FAMILY[f][mini(i, FAMILY[f].size() - 1)]; var d: Array = T[alias.get(n, n)]; var x: Dictionary = d[6] if d.size() > 6 else {}; var u: Vector2 = per * (d[2] if d[2] > 0.0 else 1.0)
		if d[0] != f: push_error("tower: %s is no %s" % [n, f])
		tint.append(d[1]); a.append(Vector4(u.x, u.y, x.get("gloss", d[3]), d[4])); b.append(Vector4(d[5], x.get("used", kind.get("used", 0.0)), x.get("fuzz", kind.get("fuzz", 0.0)), x.get("polish", kind.get("polish", 0.0))))
	m.set_shader_parameter("pal_tint", tint); m.set_shader_parameter("pal_a", a); m.set_shader_parameter("pal_b", b); m.set_shader_parameter("untile", kind.get("untile", 0.0)); m.set_shader_parameter("core", core)
	m.set_shader_parameter("rimmed", {"desk": 0, "oak": 0}.get(f, -1)); return m

## Puts the maps of a texture family on a material.
func dress(m: ShaderMaterial, tex: String, smooth := false) -> void:
	m.set_shader_parameter("tex_a", load(map(tex, "a"))); m.set_shader_parameter("tex_n", _flat if smooth or tex.begins_with("atlas") else load(map(tex, "n"))); m.set_shader_parameter("use_map", _use)
	if TEX.get(tex, {}).get("shader", "") == "surf_wood": m.set_shader_parameter("end_a", load("res://assets/tower/timber_end_a.png")); m.set_shader_parameter("end_n", load("res://assets/tower/timber_end_n.png"))

## Where the colour (a) and normal (n) picture of a family lies: photographs in assets/photo, computed ones in assets/tower.
static func map(tex: String, which: String) -> String:
	if Photo.SIZE.has(tex): return "res://assets/photo/%s_%s.webp" % [tex, which]
	return "res://assets/tower/%s.png" % (tex if tex.begins_with("atlas") else tex + "_" + which)

## The desks of the cab are worn where people lean on them, the carpet where they put their feet. where: [x, z, reach, strength] in tower space.
func wear(where: Array, front: float) -> void:
	while where.size() < 4: where.append(Vector4.ZERO)
	for n in ["laminate", "oak", "fam_desk", "fam_oak"]: get_mat(n, false).set_shader_parameter("rim", Vector4(front - (0.016 if n.ends_with("oak") else 0.004), 0.17, 50.6, 1.0)); get_mat(n, false).set_shader_parameter("seat", where.map(func(s: Vector4) -> Vector4: return Vector4(s.x, s.y, s.z, s.w)))
	var feet := where.map(func(s: Vector4) -> Vector4: var v := Vector2(s.x, s.y); v *= maxf(v.length() - 0.55, 0.0) / maxf(v.length(), 0.01); return Vector4(v.x, v.y, s.z * 1.25, s.w * 0.8))
	get_mat("carpet", false).set_shader_parameter("seat", feet)

## Window glass knows where its frame is: cleaning leaves its smears there.
func glaze(m: ShaderMaterial, mesh: Mesh) -> void:
	var b := mesh.get_aabb(); m.set_shader_parameter("use_map", _use); m.set_shader_parameter("pane", Vector2(b.position.y, b.end.y)); glass.append(m)

func set_in(param: String, v: Variant) -> void:
	for k in inner: inner[k].set_shader_parameter(param, v)

## A piece of furniture with materials of its own stands in the same light as the room: what bounces about reaches it too. `from` is any surface of the room.
func lit_like(from: ShaderMaterial) -> void:
	if from == null: return
	for k in ["fill", "sun_in", "sun_to"]:
		var v: Variant = from.get_shader_parameter(k)
		if v != null: set_in(k, v if k != "fill" else v + _or_dark(from.get_shader_parameter("lamp_l")) * 0.05)      # a desk has its own lamps; the room's lamps reach it this way

static func _or_dark(v: Variant) -> Vector3: return v if v is Vector3 else Vector3.ZERO

func set_glow(n: String, v: Vector3) -> void:
	for c in [inner, outer]:
		if c.has(n): c[n].set_shader_parameter("glow", v)
