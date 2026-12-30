extends RefCounted
## The materials inside the tower: every map is there, no colour is blacker than charcoal or whiter than fresh paint, the maps fit into graphics memory,
## and the models went through tools/make_grain.py (run it again after building them or taking them from another branch).
const DARK := ["glass_green", "smoke_glass", "lens", "coffee", "leaf", "leaf2", "soil", "ball_blue"]      ## glass, liquids, leaves: allowed to be deep
const MODELS := ["tower/tower", "floors/l8", "floors/l9", "floors/l10", "floors/lb", "floors/land11", "floors/lift", "floors/move"]
const LIMIT_MB := 250.0

func run() -> Array:
	var bad := []; var m := TowerMaterials.new(); var mean := {}; var bytes := 0.0
	for n: String in TowerMaterials.T:
		var d: Array = TowerMaterials.T[n]; var tex: String = d[0]; if tex.begins_with("atlas"): continue
		if not mean.has(tex):
			for e in ["_a", "_n"]: if not ResourceLoader.exists("res://assets/tower/%s%s.png" % [tex, e]): bad.append("no picture %s%s for %s" % [tex, e, n])
			mean[tex] = _mean("res://assets/tower/%s_a.png" % tex)
		if TowerMaterials.GLOWS.has(n) or n.begins_with("led") or n in ["downlight", "lamp_glow", "gun_lens", "solar", "slit", "obstruction"]: continue
		var c: Color = d[1].srgb_to_linear(); var a: Color = mean[tex]; var l := 0.2126 * c.r * a.r + 0.7152 * c.g * a.g + 0.0722 * c.b * a.b
		if l > 0.86: bad.append("%s is whiter than paint: %.3f" % [n, l])
		if l < 0.014 and not n in DARK: bad.append("%s is blacker than coal: %.3f" % [n, l])
		if d[4] > 0.9 and l < 0.35: bad.append("%s is too dark for bare metal: %.3f" % [n, l])
	for n: String in TowerMaterials.T:
		var q: ShaderMaterial = m.get_mat(n, false); if q.shader == null: bad.append("no shader for " + n)
	for f in DirAccess.get_files_at("res://assets/tower"):
		if not f.ends_with(".png.import"): continue
		var t: Texture2D = load("res://assets/tower/" + f.trim_suffix(".import")); var per := 4.0 if f == "use.png.import" else 1.0; bytes += t.get_width() * t.get_height() * per * 4.0 / 3.0
	print("SURFACES %.0f MB of graphics memory in assets/tower" % (bytes / 1048576.0))
	if bytes / 1048576.0 > LIMIT_MB: bad.append("the pictures in assets/tower need %.0f MB of graphics memory" % (bytes / 1048576.0))
	for k in MODELS:
		var f := FileAccess.open("res://assets/%s.glb" % k, FileAccess.READ); if f == null: continue
		f.seek(12); var n := f.get_32(); f.get_32(); var j: Variant = JSON.parse_string(f.get_buffer(n).get_string_from_utf8())
		if not (j is Dictionary and j.asset.get("extras", {}).get("grain", 0) == 1): bad.append("%s.glb: grain not set, run python3 tools/make_grain.py" % k)
	return bad

func _mean(path: String) -> Color:
	var t: Texture2D = load(path); if t == null: return Color(1, 1, 1)
	var im := t.get_image(); if im.is_compressed(): im.decompress()
	im.clear_mipmaps(); im.resize(64, 64, Image.INTERPOLATE_TRILINEAR); var s := Vector3.ZERO
	for y in 64: for x in 64: var c := im.get_pixel(x, y).srgb_to_linear(); s += Vector3(c.r, c.g, c.b)
	s /= 4096.0; return Color(s.x, s.y, s.z)
