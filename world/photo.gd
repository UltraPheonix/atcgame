class_name Photo
extends RefCounted
## Hands the photographed materials (assets/photo, made by tools/make_photo.py) to shaders. SIZE: metres covered by one tile.
const SIZE := {"turf": 1.4, "straw": 2.0, "meadow": 90.0, "verge": 15.0, "apron": 2.5, "stain": 5.0, "tar": 4.04, "tar_dark": 2.0, "tar_old": 3.0, "tar_air": 30.0, "gravel": 2.0, "felt_roof": 19.0, "zinc": 2.4, "cast": 2.71, "bark": 1.0,
	"oak": 1.83, "walnut": 1.0, "loop": 0.6, "render": 2.0, "nappa": 0.3, "saddle": 0.27, "tweed": 0.27, "wool": 0.27, "rubber": 0.75, "brushed": 0.45, "coated": 4.0, "tread": 0.5, "galva": 2.4, "houseleaf": 1.0}

static func a(n: String) -> Texture2D: return load("res://assets/photo/%s_a.webp" % n)
static func n(n_: String) -> Texture2D: return load("res://assets/photo/%s_n.webp" % n_)

## slots: shader name -> material; "ph" gets ph_a (tone, height), ph_n (normal) and ph_s (tiles per metre); a slot ending in "_" has no normal map.
static func lay(m: ShaderMaterial, slots: Dictionary) -> void:
	for s: String in slots:
		var k: String = slots[s]; var flat := s.ends_with("_"); var p := s.trim_suffix("_")
		m.set_shader_parameter(p + "_a", a(k)); m.set_shader_parameter(p + "_s", 1.0 / float(SIZE[k]))
		if not flat: m.set_shader_parameter(p + "_n", n(k))
