class_name Liveries
extends RefCounted
## Paint schemes: turns (type, airline, registration) into a ShaderMaterial for aircraft_paint.gdshader. Colours come from sim/data/airlines.json when present.

const DIR := "res://assets/aircraft/"
const PAINT := preload("res://aircraft/aircraft_paint.gdshader")
const FALLBACK := {
	"MBA": ["Meridian Air", "#12305c", "#c8a24a", "#12305c", false], "NTC": ["Northcoast Airlines", "#0f6f78", "#e9f0f0", "#0f6f78", false], "ALB": ["Albatross International", "#b3202c", "#f3efe8", "#b3202c", false],
	"SKL": ["Skylark", "#2f8fd6", "#ffd23f", "#ffd23f", false], "VTX": ["Vertex Cargo", "#2b2f36", "#f07a1c", "#f07a1c", true], "RDG": ["Ridgeline Connect", "#2f5d3a", "#d9e4c9", "#2f5d3a", false],
}
## Design per airline. P = primary, S = secondary, T = tail colour, W = white, or a hex value. title: [start fraction, height on the skin (half heights), size (half heights), colour]
## sweep: [front height, rear height, start, end], sweep2: [power, modulation, amplitude, pinstripe m]. diag: [start fraction, lean, stripe m, count].
const STYLE := {
	"MBA": {"base": "#f4f5f4", "belly": "#f4f5f4", "a": "P", "b": "S", "tail": "P", "eng": "P", "title": [.155, .64, .54, "P"], "sweep": [-.80, 1.25, .30, .93], "sweep2": [2.0, 0, 0, .16], "em1": "#ffffff", "em2": "S", "em": [.0, .0, 1.0]},
	"NTC": {"reg": [.60, .0], "base": "#f6f8f8", "belly": "#f6f8f8", "a": "P", "b": "#49a9ad", "tail": "P", "eng": "P", "title": [.150, -.17, .84, "P"], "sweep": [-1.25, .75, .38, .98], "sweep2": [1.1, 1, .12, 0.0], "em1": "#ffffff", "em2": "#ffd98a", "em": [.02, .02, .98]},
	"ALB": {"reg": [.62, -.36], "base": "#f3efe8", "belly": "#b9b8b4", "a": "P", "b": "#7d1a22", "tail": "P", "eng": "#f3efe8", "title": [.150, .66, .60, "P"], "cheat": [-.10, -.02, -.17, -.13], "diag": [.845, .62, .0, 0], "em1": "#ffffff", "em": [-.02, .02, 1.05]},
	"SKL": {"base": "P", "belly": "P", "a": "P", "b": "#ffffff", "tail": "T", "eng": "T", "title": [.150, .71, .66, "#ffffff"], "diag": [.86, .62, .32, 1], "em1": "P", "em": [0, .02, .92]},
	"VTX": {"base": "#eceeef", "belly": "P", "belly_h": -.55, "a": "P", "b": "P", "tail": "T", "eng": "P", "title": [.215, .12, 1.10, "P"], "diag": [.70, .75, .55, 2], "em1": "P", "em2": "#ffffff", "em": [.02, .0, .95]},
	"RDG": {"reg": [.20, -.32], "base": "#f3f4ec", "belly": "#f3f4ec", "a": "P", "b": "#8fae7d", "tail": "P", "eng": "P", "title": [.170, .63, .54, "P"], "sweep": [-1.15, .62, .42, .95], "sweep2": [1.25, 2, .42, 0.0], "em1": "#cfdcbf", "em2": "#ffffff", "em": [0, .02, 1.0]},
	"HBL": {"base": "#f7f7f5", "belly": "P", "belly_h": -.30, "a": "P", "b": "S", "tail": "T", "eng": "P", "title": [.24, .66, .58, "P"], "cheat": [9, 9, -.30, -.20], "tail_mode": 4, "tail_b": "#f7f7f5", "em1": "#ffffff", "em": [0, .06, .95]},
	"SNT": {"reg": [.58, .0], "base": "#fbf8f2", "belly": "#fbf8f2", "a": "P", "b": "S", "tail": "T", "eng": "S", "title": [.150, .70, .66, "P"], "tail_mode": 2, "diag": [.80, .80, .50, 2], "a2": "#f08a3c", "em": [0, 0, 0]},
	"PCR": {"reg": [.66, .0], "base": "#f6f4f8", "belly": "P", "belly_h": -.42, "a": "S", "b": "S", "tail": "P", "eng": "P", "title": [.140, .62, .47, "P"], "cheat": [-.42, -.35, 9, 9], "diag": [.83, .55, .22, 1], "em1": "#e8dcf2", "em2": "#e3c878", "em": [0, .03, .98]},
	"AUR": {"reg": [.62, -.36], "base": "P", "belly": "#cfcbc2", "a": "S", "b": "T", "tail": "T", "eng": "P", "title": [.150, .64, .52, "T"], "cheat": [-.055, -.015, -.20, -.10], "diag": [.875, .62, .10, 1], "b2": "S", "em1": "S", "em": [0, .02, .98]},
	"NVC": {"base": "#f3f5f7", "belly": "#a9b0b6", "a": "S", "b": "S", "tail": "T", "eng": "#f3f5f7", "title": [.20, .16, 1.0, "S"], "diag": [.74, .62, .60, 2], "em1": "#ffffff", "em": [0, 0, .86], "letters": true},
	"BLW": {"base": "#f8f9f5", "belly": "P", "belly_h": -.52, "a": "P", "b": "T", "tail": "T", "eng": "T", "title": [.150, .68, .64, "P"], "cheat": [9, 9, -.52, -.44], "diag": [.86, .62, .0, 0], "em1": "#2f4a1c", "em": [0, .02, .92]},
}
const GA := [["#f5f5f2", "#1f3f7a", "#b9bfc6"], ["#f5f5f2", "#a3262b", "#2b2f36"], ["#f3efe2", "#24563b", "#c9a657"], ["#f7f7f7", "#22262b", "#d98a2b"], ["#eef1f4", "#2a6f97", "#1b3550"]]
static var _air := {}
static var _tex := {}

static func airlines() -> Dictionary:
	if _air.is_empty():
		for k in FALLBACK: var f: Array = FALLBACK[k]; _air[k] = {"name": f[0], "primary": f[1], "secondary": f[2], "tail": f[3], "cargo": f[4]}
		if ResourceLoader.exists("res://sim/data/airlines.json"):
			var j = load("res://sim/data/airlines.json")
			if j is JSON and j.data is Array:
				for a in j.data:
					if a is Dictionary and a.has("code"): _air[a.code] = a
	return _air

static func tex(path: String) -> Texture2D:
	if not _tex.has(path): _tex[path] = load(DIR + path) if ResourceLoader.exists(DIR + path) else null
	return _tex[path]

## Words from the glyph sheet, for registrations and airlines without a baked wordmark.
static func text_texture(s: String) -> ImageTexture:
	var key := "txt:" + s
	if _tex.has(key): return _tex[key]
	var sheet: Texture2D = tex("glyphs.png")
	if sheet == null: return null
	if not _tex.has("sheet"):
		var im := sheet.get_image()
		if im.is_compressed(): im.decompress()
		im.convert(Image.FORMAT_L8); _tex["sheet"] = im
	var src: Image = _tex["sheet"]; var w := 24
	for c in s: w += AircraftGlyphs.G.get(c, AircraftGlyphs.G[" "])[2]
	var out := Image.create(w, AircraftGlyphs.H, false, Image.FORMAT_L8); var x := 12
	for c in s:
		var g: Array = AircraftGlyphs.G.get(c, AircraftGlyphs.G[" "]); out.blit_rect(src, Rect2i(g[0], g[1], g[2], AircraftGlyphs.H), Vector2i(x, 0)); x += g[2]
	var t := ImageTexture.create_from_image(out)
	_tex[key] = t
	return t

static func col(v: String, a: Dictionary) -> Color:
	match v:
		"P": return Color(a.get("primary", "#24406a"))
		"S": return Color(a.get("secondary", "#c0c8d0"))
		"T": return Color(a.get("tail", "#24406a"))
		"W": return Color(0.96, 0.96, 0.95)
	return Color(v)

## Tail colour of an airline, for menus and tags.
static func tail_color(code: String) -> Color:
	return col("T", airlines().get(code, {}))

static func material(type: String, airline: String, reg := "", seed_ := 0.0) -> ShaderMaterial:
	var d: Dictionary = AircraftData.D[type]; var m := ShaderMaterial.new(); m.shader = PAINT
	var L: float = d.L; var R: float = d.R
	var a: Dictionary = airlines().get(airline, {}); var cargo: bool = a.get("cargo", false) or (type in ["B748", "B763"])
	m.set_shader_parameter("dims", Vector4(L, d.C, R, d.W)); m.set_shader_parameter("ck_rect", Vector4(d.ck[0], d.ck[1], d.ck[2], d.ck[3])); m.set_shader_parameter("ck_tex", tex("cockpit_%s.png" % type))
	m.set_shader_parameter("fair", Vector4(d.fair[0], d.fair[1], d.fair[2], d.fair[3])); m.set_shader_parameter("seed", seed_); m.set_shader_parameter("dirt", 0.25 + 0.6 * fposmod(seed_ * 7.31, 1.0))
	# windows and doors
	var rows := []
	if not cargo:
		for r in d.win.rows: rows.append(Vector4(r[0], r[1], d.win.h, d.win.pitch))
	if type == "B748": rows.append(Vector4(d.udeck[0], d.udeck[0] + d.win.pitch * 5.0, d.udeck[2], d.win.pitch))
	m.set_shader_parameter("n_win", rows.size())
	while rows.size() < 4: rows.append(Vector4.ZERO)
	m.set_shader_parameter("win_rows", rows); m.set_shader_parameter("win_size", Vector2(d.win.w, d.win.hh))
	var ds := []; var dk := PackedFloat32Array()
	for q in d.doors:
		if cargo and q[4] == 3: continue
		if cargo and ds.size() >= 2: continue
		ds.append(Vector4(q[0], q[1], q[2], q[3])); dk.append(float(q[4]) if q[4] >= 2 else 0.0)
	if type == "AT76" and cargo: pass
	for q in d.cargo: ds.append(Vector4(q[0], q[1], q[2], q[3])); dk.append(5.0 if q.size() > 4 else 4.0)
	m.set_shader_parameter("n_doors", ds.size())
	while ds.size() < 12: ds.append(Vector4.ZERO); dk.append(0.0)
	m.set_shader_parameter("doors", ds); m.set_shader_parameter("door_kind", dk)
	var f: Array = d.fin; m.set_shader_parameter("fin", Vector4(f[0], f[1], f[3], f[4] + f[5]))
	if airline == "" or type == "C172" or type == "C56X": _private(m, type, d, reg, seed_); return m
	var st: Dictionary = STYLE.get(airline, {})
	if st.is_empty(): # unknown airline: a clean scheme from its colours
		st = {"base": "#f5f6f6", "belly": "#f5f6f6", "a": "P", "b": "S", "tail": "T", "eng": ["P", "#f5f6f6", "T"][absi(hash(airline)) % 3], "title": [.155, .60, .50, "P"], "diag": [.85, .62, .25, absi(hash(airline)) % 2], "em": [0, 0, 0]}
		if absi(hash(airline)) % 2 == 0: st["sweep"] = [-.85, 1.1, .40, .95]; st["sweep2"] = [1.8, 0, 0, .12]
	var small := R < 1.5
	m.set_shader_parameter("c_base", col(st.base, a)); m.set_shader_parameter("c_belly", col(st.belly, a)); m.set_shader_parameter("belly_h", st.get("belly_h", 9.0 if st.belly == st.base else -.62) if st.belly != st.base else -9.0)
	m.set_shader_parameter("c_a", col(st.get("a2", st.a), a)); m.set_shader_parameter("c_b", col(st.get("tail_b", st.get("b2", st.b)), a)); m.set_shader_parameter("c_tail", col(st.tail, a)); m.set_shader_parameter("c_eng", col(st.eng, a)); m.set_shader_parameter("c_title", col(st.title[3], a))
	m.set_shader_parameter("c_em1", col(st.get("em1", "W"), a)); m.set_shader_parameter("c_em2", col(st.get("em2", "W"), a)); m.set_shader_parameter("tail_mode", float(st.get("tail_mode", 0)))
	for k in ["sweep", "sweep2", "cheat", "diag"]:
		if st.has(k): var v: Array = st[k]; m.set_shader_parameter(k, Vector4(v[0], v[1], v[2], v[3]))
	# wordmark
	var tt: Texture2D = tex("title_%s.png" % airline)
	if tt == null: tt = text_texture(String(a.get("name", airline)).split(" ")[0])
	if tt:
		var hgt: float = st.title[2] * R * (1.12 if small else 1.0); var x0: float = st.title[0] * L; var sc: float = st.title[1] * R
		# keep clear of doors and, for words level with the windows, of the wing root
		var limit := L * .36
		if type in ["E190", "CRJ9"]: x0 = maxf(x0, 5.6)
		if type == "AT76": x0 = 14.3; limit = 5.4 # behind the wing, clear of the propellers
		elif type == "B748": x0 = 10.7; limit = 10.9; sc = .04 * R
		elif type == "B763": x0 = 14.7; sc = .40 * R; limit = 19.0
		elif sc < .45 * R: limit = d.wing_root[2] - .9 - x0
		var wid := hgt * tt.get_width() / tt.get_height()
		if wid > limit: hgt *= limit / wid; wid = limit
		m.set_shader_parameter("title_tex", tt); m.set_shader_parameter("title_rect", Vector4(x0, sc, wid, hgt))
	# fin emblem
	var em: Array = st.get("em", [0, 0, 0]); var et: Texture2D = tex("emblem_%s.png" % airline); var fh: float = f[3] - f[0]
	if et and em[2] > 0.0:
		var ttail := type in ["CRJ9", "AT76"]; var v := .55 + float(em[1]) if not ttail else .52 + float(em[1])
		var xm: float = lerpf(f[1] + f[2] * .53, f[4] + f[5] * .53, v); var ch: float = lerpf(f[2], f[5], v)
		m.set_shader_parameter("emblem_tex", et); m.set_shader_parameter("emblem_rect", Vector4(xm + float(em[0]) * ch, f[0] + fh * v, minf(ch * .92, fh * .55) * float(em[2]), 1.0 if st.get("letters", false) else 0.0))
	# registration: ahead of the last door unless the design needs it elsewhere ([left edge as a fraction, height])
	var rh := clampf(R * .17, .28, .48)
	if st.has("reg") and not cargo: _registration(m, d, reg, L * st.reg[0], st.reg[1] * R, rh)
	else:
		var rx := L * .87
		if not cargo and not type in ["AT76", "CRJ9"]:
			for q in d.doors:
				if q[4] < 2: rx = q[0] - q[2] * .5 - .55
		_registration(m, d, reg, rx, .02 * R, rh, true)
	return m

static func _registration(m: ShaderMaterial, d: Dictionary, reg: String, x: float, s: float, h: float, right := false) -> void:
	if reg == "": return
	var t := text_texture(reg)
	if t == null: return
	h *= 1.35
	if right: x -= h * t.get_width() / t.get_height()
	m.set_shader_parameter("reg_tex", t); m.set_shader_parameter("reg_rect", Vector4(x, s, h * t.get_width() / t.get_height(), h))

static func _private(m: ShaderMaterial, type: String, d: Dictionary, reg: String, seed_: float) -> void:
	var g: Array = GA[int(seed_ * 97.0) % GA.size()]; var R: float = d.R; var L: float = d.L
	m.set_shader_parameter("c_base", Color(g[0])); m.set_shader_parameter("c_belly", Color(g[0])); m.set_shader_parameter("belly_h", -9.0); m.set_shader_parameter("c_a", Color(g[1])); m.set_shader_parameter("c_b", Color(g[2])); m.set_shader_parameter("c_tail", Color(g[1])); m.set_shader_parameter("c_eng", Color(g[0]))
	if type == "C172":
		m.set_shader_parameter("sweep", Vector4(-.60, -.28, .02, .95)); m.set_shader_parameter("sweep2", Vector4(1.0, 0, 0, .05)); m.set_shader_parameter("tail_mode", 5.0); m.set_shader_parameter("nose_x", 0.0)
		_registration(m, d, reg, 4.70, .10, .26)
	else:
		m.set_shader_parameter("sweep", Vector4(-.62, .95, .10, .98)); m.set_shader_parameter("sweep2", Vector4(2.2, 0, 0, .05)); m.set_shader_parameter("tail_mode", 5.0)
		_registration(m, d, reg, 12.75, .42, .24)
