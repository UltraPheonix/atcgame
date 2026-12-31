class_name PeopleLook
extends RefCounted
## Loads one of the regulars: figures and photographs from the Microsoft Rocketbox library (MIT licence, see CREDITS.md), turned into our own joints and
## face shapes by tools/rocketbox. One figure serves near and far: it has only about 7000 triangles.

const WHO := {
	"walter": {"name": "Walter Holm", "short": "Walter", "desk": &"TWR", "tall": 1.80},
	"ingrid": {"name": "Ingrid Dahl", "short": "Ingrid", "desk": &"APP", "tall": 1.74},
	"samuel": {"name": "Samuel Osei", "short": "Samuel", "desk": &"GND", "tall": 1.83},
	"noor": {"name": "Noor Rahman", "short": "Noor", "desk": &"DEL", "tall": 1.70},
	"olav": {"name": "Olav Strand", "short": "Olav", "desk": &"", "tall": 1.80},
	"bea": {"name": "Bea Lindqvist", "short": "Bea", "desk": &"", "tall": 1.72},
	"helena": {"name": "Helena Marsh", "short": "Helena", "desk": &"", "tall": 1.75},
	# only on an evening with a boss (boss/around/crew.gd): the reserve of the desks, Grace, the electrician, and who comes in from home. as: borrows this figure
	"elif": {"name": "Elif Aydin", "short": "Elif", "desk": &"", "tall": 1.71},
	"jonas": {"name": "Jonas Berg", "short": "Jonas", "desk": &"", "tall": 1.84},
	"liaison": {"name": "Grace Tan", "short": "Grace", "desk": &"", "tall": 1.68},
	"electric": {"name": "Pavel Novak", "short": "Pavel", "desk": &"", "tall": 1.79},
	"extra_controller": {"name": "Emil Sand", "short": "Emil", "desk": &"", "tall": 1.81, "as": "emil"},
	"extra_technician": {"name": "Lena Hoff", "short": "Lena", "desk": &"", "tall": 1.75, "as": "helena"},
	"extra_electrician": {"name": "Joana Reis", "short": "Joana", "desk": &"", "tall": 1.75, "as": "helena"},
}
static func figure(id: String) -> String: return WHO.get(id, {}).get("as", id)
## The look of small things people carry (people/props.gd): weave (0 cotton .. 3 twill, -1 smooth, -2 ribbed, -3 card), tiles a metre, roughness, fuzz (below zero: metal)
const KINDS := {"cotton": Vector4(0, 42, 0.80, 0.10), "knit": Vector4(1, 24, 0.95, 0.55), "chunky": Vector4(2, 17, 0.96, 0.7), "twill": Vector4(3, 28, 0.86, 0.12), "canvas": Vector4(0, 26, 0.85, 0.1), "rib": Vector4(-2, 230, 0.95, 0.5), "rib_big": Vector4(-2, 120, 0.96, 0.6),
	"leather": Vector4(-1, 1, 0.42, 0), "rubber": Vector4(-1, 1, 0.8, 0), "smooth": Vector4(-1, 1, 0.62, 0), "horn": Vector4(-1, 1, 0.35, 0), "steel": Vector4(-1, 1, 0.28, -1), "card": Vector4(-3, 1, 0.35, 0), "foam": Vector4(-1, 1, 0.95, 0.4)}

static var _tex := {}

static func tex(p: String) -> Texture:
	if not _tex.has(p): _tex[p] = load("res://assets/people/" + p)
	return _tex[p]

static func ready_to_use(id: String) -> bool: return ResourceLoader.exists("res://assets/people/%s.scn" % figure(id))

## Gives {root, skeleton, near: [face, body, hair], far: the same, mats: {name: ShaderMaterial}}
static func build(who_: String) -> Dictionary:
	var id := figure(who_); var root: Node3D = load("res://assets/people/%s.scn" % id).instantiate(); var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]; var o := {"root": root, "skeleton": sk, "mats": {}, "near": [], "id": id}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 2; mi.extra_cull_margin = 0.4; o[String(mi.name)] = mi; o.near.append(mi)
		if mi.name == "hair": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var part: String = mi.mesh.surface_get_material(i).resource_name
			if not o.mats.has(part): o.mats[part] = _mat(id, part)
			mi.set_surface_override_material(i, o.mats[part])
	o["far"] = o.near; return o

static func _mat(id: String, part: String) -> ShaderMaterial:
	var m := ShaderMaterial.new(); var cut := part in ["hair", "glasses"]; m.shader = load("res://people/photo_hair.gdshader" if cut else "res://people/photo.gdshader"); m.set_shader_parameter("tex_a", tex("%s_%s_a.webp" % [id, part]))
	if cut: m.set_shader_parameter("glass", 1.0 if part == "glasses" else 0.0)
	else: m.set_shader_parameter("tex_n", tex("%s_%s_n.webp" % [id, part])); m.set_shader_parameter("skin", 1.0 if part == "head" else 0.0)
	return m
