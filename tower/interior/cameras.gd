class_name TowerCameras
extends Node3D
## Security cameras that show the real 3D world. Add one TowerCameras to the main scene; a screen that wants a picture calls TowerCameras.it.view("gates") every time it
## draws and gets a Texture2D. Only cameras somebody looked at within the last second are filmed, one picture at a time, about 8 a second in total.
## How: two small SubViewports take turns filming, and a flat third one (the wall) keeps the latest picture of every camera, with the look of a real camera on it.

const NAMES := ["gates", "terminal", "runway_n", "runway_s", "west_end", "east_end", "roof", "follow", "equipment", "boss0", "boss1", "boss2", "boss3", "boss4", "boss5", "boss6"]
const TITLES := {"gates": "Gates", "terminal": "Terminal", "runway_n": "North runway", "runway_s": "South runway", "west_end": "West end", "east_end": "East end", "roof": "Tower roof", "follow": "Follow", "equipment": "Equipment room"}
const RES := Vector2i(640, 400)
const COLS := 3
const RATE := 8.0              ## pictures a second for one camera
const RATE_MANY := 12.0        ## for all of them together when several are on show
const KEEP := 1.0              ## s without anybody looking before a camera rests
const FAR := 5200.0
const FAR_FOLLOW := 9000.0     ## this one has the long lens
const OWN := 1 << 20           ## a layer beyond the twenty of the editor: nobody but these cameras has it. Their own sun and moon hang there
const LAYERS_ALL := 0xFFFFF & ~PanelScreen.SIGHT | OWN
const LAYERS_OUT := LAYERS_ALL & ~(2 | 8)     ## everything but the inside of the tower (layer 2)
const SHELL := 1 << 11        ## the concrete shell of the tower: an outside wall, but one sees its inner side in the engine room
const LAYERS_IN := 2 | 4 | 8 | SHELL          ## the equipment room has no window: its camera leaves out the airport and the sun. Lamps, reflections and contact shadows of the rooms are on layers 1 and 2
## name: [where it hangs, what it looks at, field of view, turns with traffic]
const SPOTS := {
	"gates": [Vector3(-440, 25, 40), Vector3(-150, 2, 4), 56.0, false], "terminal": [Vector3(330, 34, 268), Vector3(20, 6, 120), 50.0, false],
	"runway_n": [Vector3(120, 20, -690), Vector3(900, 2, -800), 34.0, true], "runway_s": [Vector3(60, 20, -300), Vector3(860, 2, -400), 34.0, true],
	"west_end": [Vector3(-1880, 16, -330), Vector3(-1100, 4, -520), 48.0, true], "east_end": [Vector3(1890, 16, -330), Vector3(1100, 4, -520), 48.0, true],
	"roof": [Airport.TOWER_POS + Vector3(0, 66, -7), Vector3(0, 20, -600), 62.0, false], "follow": [Airport.TOWER_POS + Vector3(0, 62, -13), Vector3(900, 0, -400), 12.0, true], "equipment": [Airport.TOWER_POS + Vector3(3.4, 48.05, 5.0), Airport.TOWER_POS + Vector3(-0.9, 46.4, 5.6), 80.0, false],
}
static var it: TowerCameras = null
## One of them films in this picture: lamps are then lit for more than the player sees (aircraft/aircraft_layer.gd). Everything that is filmed has its turn before the cameras, so this is said one picture ahead.
static var filming := false
## Cameras the boss desk turns itself (boss/panels/cameras.gd): "boss0" .. "boss6" -> {from, at, fov}
var custom := {}

var target := ""               ## who the "follow" camera watches, for the caption
var filmed := {}               ## name -> how many pictures so far (tests)
var cost := 0                  ## pictures in the last second
var _want := {}                ## name -> last time anybody looked, s
var _done := {}                ## name -> last time it was filmed, s
var _tex := {}                 ## name -> AtlasTexture on the wall
var _vps: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _wall: SubViewport
var _tiles: Array[TextureRect] = []
var _env: Environment
var _pending := []             ## [viewport index, name]: filmed in the last frame, still to be put on the wall
var _aim := {}                 ## name -> smoothed point it looks at
var _fov := {}
var _next := 0
var _t := 0.0
var _sec := 0.0; var _n := 0

func _ready() -> void:
	it = self; name = "TowerCameras"; process_priority = 50
	_env = Environment.new()
	for i in 2:
		var v := SubViewport.new(); v.size = RES; v.own_world_3d = false; v.render_target_update_mode = SubViewport.UPDATE_DISABLED; v.msaa_3d = Viewport.MSAA_DISABLED; v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		v.positional_shadow_atlas_size = 0; v.mesh_lod_threshold = 3.0; v.gui_disable_input = true; v.handle_input_locally = false; v.use_occlusion_culling = false
		var c := Camera3D.new(); c.far = FAR; c.near = 0.15; c.cull_mask = LAYERS_OUT; c.environment = _env; v.add_child(c); add_child(v); c.current = true
		_vps.append(v); _cams.append(c)
	_wall = SubViewport.new(); _wall.disable_3d = true; _wall.size = RES * Vector2i(COLS, ceili(NAMES.size() / float(COLS))); _wall.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER; _wall.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_wall.gui_disable_input = true; add_child(_wall)
	var sh := Shader.new(); sh.code = LOOK
	for i in 2:
		var r := TextureRect.new(); r.size = Vector2(RES); r.stretch_mode = TextureRect.STRETCH_SCALE; r.visible = false; var m := ShaderMaterial.new(); m.shader = sh; r.material = m; r.texture = _vps[i].get_texture(); _wall.add_child(r); _tiles.append(r)
	for i in NAMES.size():
		var a := AtlasTexture.new(); a.atlas = _wall.get_texture(); a.region = Rect2(Vector2(i % COLS, i / COLS) * Vector2(RES), Vector2(RES)); a.filter_clip = true; _tex[NAMES[i]] = a

func _exit_tree() -> void:
	if it == self: it = null; filming = false

# ================================================================== for the screens
## The newest picture of a camera. Calling it is what keeps the camera filming. Null for an unknown name.
func view(cam: String) -> Texture2D:
	if not _tex.has(cam) or not SPOTS.has(cam) and not custom.has(cam): return null
	_want[cam] = _t; return _tex[cam]

## Where a camera hangs and looks at the moment: {from, at, fov}, {} for an unknown one
func where(cam: String) -> Dictionary:
	if custom.has(cam): return custom[cam]
	if not SPOTS.has(cam): return {}
	return {"from": SPOTS[cam][0], "at": _aim.get(cam, SPOTS[cam][1]), "fov": _fov.get(cam, SPOTS[cam][2])}

## False until the first picture is there.
func ready_to_show(cam: String) -> bool: return filmed.get(cam, 0) > 1

## Is the recorder that carries the pictures running? True when this building has no such computer.
static func signal_ok() -> bool:
	var b: Object = Game.building
	if b == null: return true
	for s in b.SERVERS: if String(s).begins_with("camera"): return b.server_for("camera") != ""
	return true

static func title(cam: String) -> String:
	if cam == "follow" and it != null and it.target != "": return "Following " + it.target
	return TITLES.get(cam, cam)

# ================================================================== filming
func _process(d: float) -> void:
	_t += d; _sec += d
	if _peeking: _peek(false)
	if _sec >= 1.0: cost = _n; _n = 0; _sec = 0.0
	if not _pending.is_empty(): _hang(_pending); _pending = []
	elif _wall.render_target_update_mode != SubViewport.UPDATE_DISABLED and _tiles.any(func(r): return r.visible):
		for r in _tiles: r.visible = false
	var told := filming; filming = false; var q := _first()
	if told and not q.is_empty():
		if q[0] == "equipment": _seen_there = _equipment()
		_film(q[0], minf(q[1], 0.6)); q = _first()
	filming = not q.is_empty() and q[1] + d >= q[2]

## The camera that has waited longest: [name, for how long, how long it has to], [] when nobody looks at one
func _first() -> Array:
	var live := []
	for c in _want: if _t - _want[c] < KEEP and not (state(c) == "frozen" and ready_to_show(c)) and (c != "equipment" or _due()): live.append(c)
	if live.is_empty() or not signal_ok(): return []
	var best := ""; var age := -1.0
	for c in live:
		if ready_to_show(c) and _want[c] < _done[c]: continue      # nobody has taken the last picture yet: a screen far away asks less often than one films
		var a: float = _t - _done.get(c, -1e3)
		if a > age: age = a; best = c
	if best == "": return []
	return [best, age, 1.0 / RATE if live.size() == 1 else live.size() / RATE_MANY]

## What one could notice in the picture of the equipment room: power, light, computers, smoke, the door, and who walks about in there
var _seen_there := ""
## The dearest picture of all, a room full of machines: only when something has changed there
func _due() -> bool:
	if not ready_to_show("equipment"): return true
	var age: float = _t - _done.get("equipment", -1e3); return age > 60.0 or age > 4.0 and _equipment() != _seen_there
func _equipment() -> String:
	var b: Building = Game.building; if b == null: return ""
	var sys: Node = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null; var room: Variant = sys.get("room") if is_instance_valid(sys) else null; var o := [b.mains, b.main_breaker, b.gen_volts > 180.0, b.alarms.size()]
	for s in b.SERVERS: o.append(b.servers[s].state)
	if is_instance_valid(room): o.append_array([room.door_open(), roundi(room._light.x * 3.0), roundi(room._light.y * 3.0)])      # the tubes, which have a switch and a breaker of their own, and the emergency lamps
	if People.it != null: for p: Coworker in People.it.all.values(): if p.at.distance_to(SPOTS.equipment[1] - Airport.TOWER_POS) < 6.0: o.append(Vector3i(p.at * 2.0))
	return str(o)

func _film(cam: String, dt: float) -> void:
	var i := _next; _next = 1 - _next; var c := _cams[i]; var s: Array = SPOTS[cam] if SPOTS.has(cam) else [custom[cam].from, custom[cam].at, custom[cam].fov, false]
	var from: Vector3 = s[0]; var at: Vector3 = s[1]; var fov: float = s[2]
	if s[3]:
		var w := _watch(cam)
		if not w.is_empty(): at = w.at; fov = w.fov
	elif cam == "roof": at = from + Vector3(sin(_t * 0.045) * 900.0, -58.0, -600.0)       # turns slowly from side to side
	elif cam == "gates": at += Vector3(sin(_t * 0.06) * 70.0, 0, 0)
	if not _aim.has(cam) or dt > 0.5: _aim[cam] = at; _fov[cam] = fov
	var k := 1.0 - exp(-dt * 2.6); _aim[cam] = _aim[cam].lerp(at, k); _fov[cam] = lerpf(_fov[cam], fov, k)
	c.cull_mask = LAYERS_IN if cam == "equipment" else LAYERS_OUT; c.far = 60.0 if cam == "equipment" else (FAR_FOLLOW if cam == "follow" else FAR)
	c.global_position = from; c.look_at_from_position(from, _aim[cam] if _aim[cam].distance_to(from) > 0.5 else at, Vector3.UP); c.fov = clampf(_fov[cam], 1.2, 80.0)
	if cam == "equipment": _peek(true)
	_copy_env(); _light()
	if cam == "equipment" and People.it != null: for p: Coworker in People.it.all.values(): if p._blob != null: p._blob.layers |= 2
	_vps[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	_pending = [i, cam]; _done[cam] = _t; _n += 1; filmed[cam] = filmed.get(cam, 0) + 1

## What the machines behind the tower say about a camera: "ok", "dirty" (its window) or "frozen" (the picture stands still until somebody restarts it).
static func state(cam: String) -> String:
	var m: Node = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null
	var w: Variant = m.get("works") if m != null else null
	return w.doors.camera(cam) if w != null else "ok"

## The equipment room is only drawn while the player is in it (systems/room/room.gd), and not at all while the player is on a lower floor
## (floors/floors.gd): for this one picture it is there.
var _peeking := false
var _lent: Array[Node3D] = []            ## what was hidden and has to be hidden again
func _peek(on: bool) -> void:
	if on == _peeking: return
	var sys: Node = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null
	if not is_instance_valid(sys) or not is_instance_valid(sys.get("room")): _peeking = false; _lent.clear(); return
	_peeking = on; if Game.tower != null and Game.tower.has_method("lend"): Game.tower.lend(on)
	if on: for n in [sys.room, sys.get("boards")]: if n is Node3D and not n.visible: n.visible = true; _lent.append(n)
	if not on:
		var below: bool = Game.tower != null and (Game.tower.floors if "floors" in Game.tower else null) != null and not Game.tower._rooms_shown      # else the player came up meanwhile: it stays
		for n in _lent: if is_instance_valid(n) and below: n.visible = false
		_lent.clear()
	sys.room.film(on); if People.it != null: People.it.film(&"11" if on else &"")      # and whoever is in there

## Puts the picture just filmed on its place on the wall.
func _hang(p: Array) -> void:
	var i: int = p[0]; var k := NAMES.find(p[1]); var m: ShaderMaterial = _tiles[i].material; var day: float = _daylight()
	for j in 2: _tiles[j].visible = j == i
	_tiles[i].position = Vector2(k % COLS, k / COLS) * Vector2(RES)
	m.set_shader_parameter("seed", fposmod(_t * 7.31, 10.0)); m.set_shader_parameter("dark", 0.25 if p[1] == "equipment" else 1.0 - day); m.set_shader_parameter("gain", 1.0 if p[1] == "equipment" else lerpf(1.9, 1.0, day))
	m.set_shader_parameter("rain", 0.0 if p[1] == "equipment" else (Sim.wx.precip_rate if Sim.wx.precip != "none" else 0.0)); m.set_shader_parameter("snow", 1.0 if Sim.wx.precip == "snow" else 0.0); m.set_shader_parameter("dirt", 1.0 if state(p[1]) == "dirty" else 0.0)
	_wall.render_target_update_mode = SubViewport.UPDATE_ONCE

static func _daylight() -> float:
	return smoothstep(-6.0, 3.0, Almanac.sun_alt(Sim.day_no, Sim.hour))

## The same sun and moon as the player's, with a shadow made for a small picture from a mast. The player's has four steps, the first of them the fourteen metres around his head: from a mast nothing is that
## near. Two steps do here, and everything that throws a shadow is drawn half as often. Each light shines only where it is meant to: the world's is on a layer the cameras leave out, the double on one that only they have.
var _suns: Array[DirectionalLight3D] = []
const NEAR := 250.0            ## metres of the first step
const AS_IT_IS := ["visible", "light_color", "light_energy", "light_indirect_energy", "light_specular", "light_angular_distance", "light_cull_mask", "sky_mode", "shadow_enabled", "shadow_opacity", "shadow_blur", "shadow_bias", "shadow_normal_bias", "directional_shadow_max_distance", "directional_shadow_fade_start", "directional_shadow_pancake_size", "directional_shadow_blend_splits"]
func _light() -> void:
	if Game.world == null: return
	var there := [Game.world.sun, Game.world.moon]
	for i in there.size():
		if _suns.size() == i: var n := DirectionalLight3D.new(); n.layers = OWN; n.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; add_child(n); _suns.append(n)
		var l: DirectionalLight3D = there[i]; var o := _suns[i]; l.layers = PanelScreen.SIGHT; o.global_basis = l.global_basis; for k: String in AS_IT_IS: o.set(k, l.get(k))
		o.directional_shadow_split_1 = NEAR / o.directional_shadow_max_distance

## The same sky, fog and tone as the player sees, without the costly extras.
func _copy_env() -> void:
	var w := get_world_3d(); var e: Environment = w.environment if w else null
	if e == null: return
	for k in ["background_mode", "background_color", "background_energy_multiplier", "background_intensity", "sky", "sky_rotation", "ambient_light_source", "ambient_light_color", "ambient_light_energy", "ambient_light_sky_contribution", "reflected_light_source", "tonemap_mode", "tonemap_exposure", "tonemap_white",
			"fog_enabled", "fog_mode", "fog_density", "fog_light_color", "fog_light_energy", "fog_sun_scatter", "fog_aerial_perspective", "fog_sky_affect", "fog_height", "fog_height_density", "fog_depth_begin", "fog_depth_end", "fog_depth_curve", "adjustment_enabled", "adjustment_saturation", "adjustment_contrast"]: _env.set(k, e.get(k))
	for k in ["ssao_enabled", "ssil_enabled", "ssr_enabled", "sdfgi_enabled", "volumetric_fog_enabled", "glow_enabled"]: _env.set(k, false)

## Whom a camera that turns should look at now: {at, fov}, or {} for its resting view.
func _watch(cam: String) -> Dictionary:
	var from: Vector3 = SPOTS[cam][0]; var ac: Aircraft = null
	if cam == "follow":
		ac = Game.selected if is_instance_valid(Game.selected) and Sim.aircraft.has(Game.selected) and in_sight(Game.selected) else _interesting()
		target = ac.callsign if ac else ""
	else:
		var pair: String = {"runway_n": "09L/27R", "runway_s": "09R/27L"}.get(cam, ""); var bd := 3200.0
		for a in Sim.aircraft:
			if a.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]: continue
			if pair != "":
				if absf(a.pos.z - Airport.PAIRS[pair].z) > 70.0 or a.pos.y > 130.0: continue
			elif absf(a.pos.z + 600.0) > 420.0 or signf(a.pos.x - from.x) == signf(from.x): continue
			var d: float = a.pos.distance_to(from) * (0.5 if a.gs > 40.0 else 1.0)
			if d < bd: bd = d; ac = a
	if ac == null: return {}
	var dist := maxf(ac.pos.distance_to(from), 20.0); var l: float = maxf(ac.perf().len, ac.perf().span)
	var f := rad_to_deg(2.0 * atan(l * (0.95 if cam == "follow" else 1.7) / dist))
	return {"at": ac.pos + Vector3(0, 2.5, 0), "fov": clampf(f, 1.4 if cam == "follow" else 5.0, 55.0)}

## Can the camera on the roof see it: not too far for its lens and the haze, and below the clouds?
static func in_sight(a: Aircraft) -> bool:
	return a.pos.distance_to(SPOTS.follow[0]) < minf(FAR_FOLLOW * 0.85, Sim.wx.vis_sm * 1609.0 * 0.7) and a.pos.y < Sim.wx.ceiling_ft * 0.3048

## The most watchable flight when nobody is selected: emergencies, then whoever is about to land or take off.
static func _interesting() -> Aircraft:
	var best: Aircraft = null; var bs := -INF
	for a in Sim.aircraft:
		if not in_sight(a): continue
		var s: float = {Aircraft.Phase.TAKEOFF_ROLL: 90.0, Aircraft.Phase.LANDING_ROLL: 88.0, Aircraft.Phase.FINAL: 80.0, Aircraft.Phase.GO_AROUND: 95.0, Aircraft.Phase.LINED_UP: 60.0, Aircraft.Phase.CLIMB: 50.0, Aircraft.Phase.VACATING: 45.0, Aircraft.Phase.TAXI_OUT: 30.0, Aircraft.Phase.TAXI_IN: 28.0}.get(a.phase, 0.0)
		if a.emergency != "": s += 100.0
		s -= Vector2(a.pos.x, a.pos.z).length() / 400.0
		if s > bs: bs = s; best = a
	return best

const LOOK := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform float seed; uniform float dark = 0.0; uniform float gain = 1.0; uniform float rain = 0.0; uniform float snow = 0.0; uniform float dirt = 0.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void fragment() {
	vec2 c = UV - 0.5; float r2 = dot(c, c); vec2 uv = 0.5 + c * (0.955 + 0.16 * r2);      // a wide, slightly round lens
	vec2 px = 1.0 / vec2(640.0, 400.0);
	if (rain > 0.02) {                                                                      // drops on the housing bend the picture
		vec2 g = UV * vec2(22.0, 13.0); vec2 id = floor(g); float n = h(id + 3.1); vec2 q = fract(g) - vec2(0.3 + 0.4 * h(id), 0.3 + 0.4 * h(id + 9.0));
		float drop = smoothstep(0.17, 0.05, length(q)) * step(1.0 - rain * 0.22, n); uv += q * drop * 0.10;
	}
	vec3 col; col.r = texture(TEXTURE, uv + c * r2 * 0.010).r; col.g = texture(TEXTURE, uv).g; col.b = texture(TEXTURE, uv - c * r2 * 0.010).b;
	vec3 soft = (texture(TEXTURE, uv + px * vec2(1.4, 0.0)).rgb + texture(TEXTURE, uv - px * vec2(1.4, 0.0)).rgb + texture(TEXTURE, uv + px * vec2(0.0, 1.4)).rgb + texture(TEXTURE, uv - px * vec2(0.0, 1.4)).rgb) * 0.25;
	col = clamp(col + (col - soft) * 0.55, 0.0, 1.0);                                       // the hard edges a cheap camera draws
	col = 1.0 - pow(1.0 - col, vec3(gain));
	float l = dot(col, vec3(0.299, 0.587, 0.114)); col = mix(col, vec3(l) * vec3(0.96, 1.02, 1.0), 0.22 + 0.45 * dark);
	col += (h(floor(UV * vec2(640.0, 400.0)) + seed * 37.0) - 0.5) * (0.035 + 0.085 * dark);
	if (rain > 0.02) { // thin streaks, or flakes, each column at its own height
		float x = UV.x * mix(260.0, 150.0, snow) + UV.y * mix(16.0, 0.0, snow); vec2 s = vec2(x, UV.y * mix(9.0, 90.0, snow) - seed * 9.0 + h(vec2(floor(x), 1.7)) * 7.0); vec2 q = 1.0 - abs(fract(s) * 2.0 - 1.0);
		col += smoothstep(0.985 - rain * 0.03, 1.0, h(floor(s))) * smoothstep(0.0, 0.8, q.x) * q.y * 0.20;
	}
	if (dirt > 0.0) { float m = 0.0; float a = 0.5; vec2 k = UV * vec2(7.0, 4.4); for (int i = 0; i < 4; i++) { vec2 b = floor(k); vec2 f = fract(k); f = f * f * (3.0 - 2.0 * f); m += a * mix(mix(h(b), h(b + vec2(1.0, 0.0)), f.x), mix(h(b + vec2(0.0, 1.0)), h(b + 1.0), f.x), f.y); a *= 0.5; k *= 2.1; }
		col = mix(col, vec3(0.30, 0.27, 0.22) * (0.35 + 0.65 * (1.0 - dark)), smoothstep(0.42, 0.62, m) * 0.88); }
	col *= 1.0 - 1.15 * r2; col *= 0.985 + 0.015 * sin(UV.y * 400.0 * 3.14159);
	COLOR = vec4(col, 1.0);
}
"""
