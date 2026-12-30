class_name PictureLite
extends RefCounted
## Pictures on a machine with little memory and no graphics card. Takes away what costs memory and changes the picture least:
##   shadows   small shadow maps            probes   no reflections of the room
##   screen    no mirrored picture (SSR), no light from neighbouring pixels (SSIL), no smoothed edges: each of them makes the renderer keep one more copy of every program
##   textures  every picture above 512 at half its size (the finer copy is thrown away, the next one is there already)
## --lite takes all of it, --lite=probes,textures only these. Everything else is as in the game: the light levels, colours, haze and the soft shade in corners.

static func apply(tree: SceneTree, what: String) -> void:
	var w: PackedStringArray = ["shadows", "probes", "screen", "textures"] if what in ["1", ""] else what.split(","); var vp := tree.root.get_viewport(); var told := []
	if "shadows" in w: RenderingServer.directional_shadow_atlas_set_size(2048, true); vp.positional_shadow_atlas_size = 1024; vp.positional_shadow_atlas_16_bits = true
	if "probes" in w: for p: ReflectionProbe in tree.root.find_children("*", "ReflectionProbe", true, false): p.visible = false; p.queue_free()
	if "probes" in w and Game.tower != null: Game.tower._probes.clear()
	if "screen" in w:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		if Game.world != null: Game.world.env.ssr_enabled = false; Game.world.env.ssil_enabled = false
	if "textures" in w: told.append("%d textures halved, %d MB less" % _halve(tree.root))
	# the old textures go only when frames are drawn: a few empty ones
	var had := vp.disable_3d; vp.disable_3d = true; RenderingServer.render_loop_enabled = true
	for i in 6: await tree.process_frame
	RenderingServer.render_loop_enabled = false; vp.disable_3d = had; print("LITE ", w, " ", told)

static func _halve(root: Node) -> Array:
	var seen := {}; var mats := {}; var n := 0; var bytes := 0
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		mats[g.material_override] = true; mats[g.material_overlay] = true
		var m: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh != null else null
		if m == null: continue
		for i in m.get_surface_count(): mats[m.surface_get_material(i)] = true; if g is MeshInstance3D: mats[g.get_surface_override_material(i)] = true
	for m: Variant in mats:
		if m is BaseMaterial3D: for k in BaseMaterial3D.TEXTURE_MAX: seen[m.get_texture(k)] = true
		elif m is ShaderMaterial and m.shader != null: for u: Dictionary in m.shader.get_shader_uniform_list(): seen[m.get_shader_parameter(u.name)] = true
	for t: Variant in seen:
		if not t is CompressedTexture2D or maxi(t.get_width(), t.get_height()) <= 512: continue
		var img: Image = t.get_image()
		if img == null or not img.has_mipmaps() or img.get_width() % 8 != 0 or img.get_height() % 8 != 0: continue
		var all := img.get_data(); var from := img.get_mipmap_offset(1); var half := Image.create_from_data(img.get_width() / 2, img.get_height() / 2, true, img.get_format(), all.slice(from))
		RenderingServer.texture_replace(t.get_rid(), RenderingServer.texture_2d_create(half)); n += 1; bytes += from
	return [n, bytes / 1048576]
