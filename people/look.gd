class_name PeopleLook
extends RefCounted
## Loads one of the regulars (assets/people/<id>.glb, made by tools/make_people.py) and gives them their skin, hair, eyes and clothes.

const WHO := {
	"walter": {"name": "Walter Holm", "short": "Walter", "desk": &"TWR", "tall": 1.798, "iris": Color(0.36, 0.47, 0.56), "iris_in": Color(0.55, 0.50, 0.38), "hair": Color(0.50, 0.485, 0.46), "hair2": Color(0.72, 0.70, 0.67), "shine": 0.7,
		"wear": {"top": ["knit", Color(0.30, 0.335, 0.30)], "rib": ["rib", Color(0.285, 0.32, 0.285)], "shirt": ["cotton", Color(0.66, 0.74, 0.83)], "trousers": ["twill", Color(0.29, 0.30, 0.32)], "shoe": ["leather", Color(0.24, 0.15, 0.10)], "sole": ["rubber", Color(0.10, 0.085, 0.075)], "button": ["horn", Color(0.25, 0.19, 0.14)], "glassframe": ["steel", Color(0.35, 0.33, 0.31)]}},
	"ingrid": {"name": "Ingrid Dahl", "short": "Ingrid", "desk": &"APP", "tall": 1.72, "iris": Color(0.34, 0.45, 0.40), "iris_in": Color(0.52, 0.46, 0.26), "hair": Color(0.40, 0.285, 0.18), "hair2": Color(0.62, 0.48, 0.32), "shine": 1.1,
		"wear": {"top": ["knit", Color(0.17, 0.22, 0.31)], "rib": ["rib", Color(0.16, 0.205, 0.29)], "shirt": ["cotton", Color(0.84, 0.84, 0.82)], "trousers": ["twill", Color(0.115, 0.115, 0.13)], "shoe": ["leather", Color(0.055, 0.05, 0.05)], "sole": ["rubber", Color(0.045, 0.045, 0.045)]}},
	"samuel": {"name": "Samuel Osei", "short": "Samuel", "desk": &"GND", "tall": 1.84, "iris": Color(0.20, 0.115, 0.07), "iris_in": Color(0.28, 0.17, 0.09), "hair": Color(0.055, 0.045, 0.04), "hair2": Color(0.10, 0.08, 0.07), "shine": 0.3, "dark": 1.0,
		"wear": {"top": ["cotton", Color(0.86, 0.865, 0.86)], "trousers": ["twill", Color(0.155, 0.175, 0.235)], "belt": ["leather", Color(0.13, 0.08, 0.055)], "shoe": ["leather", Color(0.17, 0.10, 0.065)], "sole": ["rubber", Color(0.06, 0.05, 0.045)], "button": ["horn", Color(0.82, 0.82, 0.80)], "ribbon": ["smooth", Color(0.06, 0.20, 0.40)], "strap": ["leather", Color(0.10, 0.07, 0.05)]}},
	"noor": {"name": "Noor Rahman", "short": "Noor", "desk": &"DEL", "tall": 1.66, "iris": Color(0.25, 0.15, 0.09), "iris_in": Color(0.36, 0.22, 0.11), "hair": Color(0.055, 0.04, 0.036), "hair2": Color(0.13, 0.085, 0.065), "shine": 1.5,
		"wear": {"top": ["chunky", Color(0.68, 0.61, 0.50)], "rib": ["rib_big", Color(0.66, 0.59, 0.485)], "trousers": ["twill", Color(0.17, 0.225, 0.32)], "shoe": ["canvas", Color(0.74, 0.735, 0.71)], "sole": ["rubber", Color(0.78, 0.775, 0.75)], "ribbon": ["smooth", Color(0.45, 0.10, 0.12)]}},
	"tomas": {"name": "Tomas Reyes", "short": "Tomas", "desk": &"", "tall": 1.74, "iris": Color(0.24, 0.15, 0.08), "iris_in": Color(0.34, 0.21, 0.10), "hair": Color(0.115, 0.10, 0.092), "hair2": Color(0.30, 0.28, 0.265), "shine": 0.35, "dark": 0.3,
		"wear": {"top": ["cotton", Color(0.13, 0.19, 0.31)], "rib": ["rib", Color(0.12, 0.17, 0.28)], "trousers": ["canvas", Color(0.205, 0.215, 0.235)], "shoe": ["leather", Color(0.16, 0.115, 0.08)], "sole": ["rubber", Color(0.055, 0.05, 0.05)], "vest": ["canvas", Color(0.95, 0.36, 0.07)]}},
	"june": {"name": "June Park", "short": "June", "desk": &"", "tall": 1.60, "iris": Color(0.20, 0.12, 0.07), "iris_in": Color(0.30, 0.18, 0.09), "hair": Color(0.045, 0.035, 0.033), "hair2": Color(0.12, 0.08, 0.06), "shine": 1.5,
		"wear": {"top": ["knit", Color(0.20, 0.30, 0.275)], "rib": ["rib", Color(0.185, 0.28, 0.255)], "trousers": ["canvas", Color(0.24, 0.235, 0.225)], "shoe": ["leather", Color(0.30, 0.215, 0.135)], "sole": ["rubber", Color(0.09, 0.08, 0.07)], "vest": ["canvas", Color(0.80, 0.90, 0.14)]}},
	"helena": {"name": "Helena Marsh", "short": "Helena", "desk": &"", "tall": 1.74, "iris": Color(0.33, 0.43, 0.50), "iris_in": Color(0.50, 0.50, 0.40), "hair": Color(0.56, 0.55, 0.54), "hair2": Color(0.80, 0.79, 0.775), "shine": 1.0,
		"wear": {"top": ["twill", Color(0.105, 0.125, 0.185)], "shirt": ["cotton", Color(0.88, 0.88, 0.865)], "trousers": ["twill", Color(0.10, 0.115, 0.165)], "shoe": ["leather", Color(0.05, 0.045, 0.045)], "sole": ["rubber", Color(0.04, 0.04, 0.04)], "button": ["horn", Color(0.10, 0.09, 0.09)], "ribbon": ["smooth", Color(0.10, 0.30, 0.34)]}},
}
const SLOTS := ["top", "rib", "shirt", "trousers", "shoe", "sole", "belt", "metal", "plastic", "foam", "ribbon", "card", "button", "strap", "glassframe", "sock", "vest", "band"]
## weave (0 cotton, 1 fine knit, 2 thick knit, 3 twill, -1 smooth, -2 ribbed, -3 card), tiles a metre, roughness, wool fuzz (below zero: metal)
const KINDS := {"cotton": Vector4(0, 42, 0.80, 0.10), "knit": Vector4(1, 24, 0.95, 0.55), "chunky": Vector4(2, 17, 0.96, 0.7), "twill": Vector4(3, 28, 0.86, 0.12), "canvas": Vector4(0, 26, 0.85, 0.1), "rib": Vector4(-2, 230, 0.95, 0.5), "rib_big": Vector4(-2, 120, 0.96, 0.6),
	"leather": Vector4(-1, 1, 0.42, 0), "rubber": Vector4(-1, 1, 0.8, 0), "smooth": Vector4(-1, 1, 0.62, 0), "horn": Vector4(-1, 1, 0.35, 0), "steel": Vector4(-1, 1, 0.28, -1), "card": Vector4(-3, 1, 0.35, 0), "foam": Vector4(-1, 1, 0.95, 0.4)}
const COMMON := {"metal": ["steel", Color(0.62, 0.62, 0.61)], "plastic": ["smooth", Color(0.045, 0.047, 0.05)], "foam": ["foam", Color(0.035, 0.035, 0.037)], "card": ["card", Color.WHITE], "strap": ["leather", Color(0.1, 0.08, 0.07)], "sock": ["knit", Color(0.1, 0.1, 0.11)], "button": ["horn", Color(0.5, 0.45, 0.4)], "belt": ["leather", Color(0.1, 0.07, 0.05)], "ribbon": ["smooth", Color(0.1, 0.2, 0.4)], "glassframe": ["steel", Color(0.3, 0.3, 0.3)], "vest": ["canvas", Color(0.96, 0.42, 0.08)], "band": ["smooth", Color(0.74, 0.75, 0.76)]}

static var _tex := {}

static func tex(p: String) -> Texture:
	if not _tex.has(p): _tex[p] = load("res://assets/people/" + p)
	return _tex[p]

static func ready_to_use(id: String) -> bool:
	return ResourceLoader.exists("res://assets/people/%s.glb" % id)

## Gives {root, skeleton, near: [face, eyes, body, hair], far: [...], mats: {name: ShaderMaterial}}
static func build(id: String) -> Dictionary:
	var d: Dictionary = WHO[id]; var root: Node3D = load("res://assets/people/%s.glb" % id).instantiate(); var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]; var mats := {}
	for far in [0.0, 1.0]:
		var s := "" if far == 0.0 else "far_"
		var m := _mat("skin"); m.set_shader_parameter("tex_a", tex(id + "_skin.png")); m.set_shader_parameter("tex_n", tex(id + "_relief.png")); m.set_shader_parameter("tex_p", tex("pores.png")); m.set_shader_parameter("dark", d.get("dark", 0.0)); m.set_shader_parameter("far", far); mats[s + "skin"] = m
		var c := _mat("cloth"); c.set_shader_parameter("weave", tex("cloth.png")); c.set_shader_parameter("far", far); var cols := PackedVector3Array(); var kinds: Array[Vector4] = []
		for n in SLOTS:
			var w: Array = d.wear.get(n, COMMON.get(n, d.wear.top)); var l: Color = (w[1] as Color).srgb_to_linear(); cols.append(Vector3(l.r, l.g, l.b)); kinds.append(KINDS[w[0]])
		c.set_shader_parameter("colors", cols); c.set_shader_parameter("kinds", kinds); mats[s + "cloth"] = c
	var h := _mat("hair"); h.set_shader_parameter("tex", tex("hair.png")); h.set_shader_parameter("lash", tex("lash.png")); h.set_shader_parameter("color", d.hair); h.set_shader_parameter("color2", d.hair2); h.set_shader_parameter("shine", d.shine); mats["hair"] = h
	var f := h.duplicate(); f.set_shader_parameter("color", (d.hair as Color).darkened(0.25)); f.set_shader_parameter("shine", 0.3); mats["fuzz"] = f
	var e := _mat("eye"); e.set_shader_parameter("iris", d.iris); e.set_shader_parameter("iris_in", d.iris_in); mats["eyes"] = e
	mats["mouth"] = _mat("mouth"); mats["lens"] = _mat("lens")
	var o := {"root": root, "skeleton": sk, "mats": mats, "near": [], "far": [], "id": id}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var far := String(mi.name).begins_with("far"); mi.layers = 2; mi.extra_cull_margin = 0.4
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i); var n := src.resource_name if src else ""
			mi.set_surface_override_material(i, mats.get(("far_" if far and mats.has("far_" + n) else "") + n, mats["cloth"]))
		o[String(mi.name)] = mi; o["far" if far else "near"].append(mi)
	return o

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://people/%s.gdshader" % n); return m
