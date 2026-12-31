class_name PanelScreen
extends Node3D
## A touchscreen in the world. Its face looks along local +Z, centred on the origin. The content is a Control in a SubViewport.
## The player (tower/player.gd) raycasts layer 3 and forwards the pointer here.
## Behind it sits a Machine (core/machine.gd): it can be switched on and off, hang, update or lose its feed, and an old one is slow.

var id := ""
var res := Vector2i(1024, 768)
var size_m := Vector2(0.4, 0.3)
var title := ""
var viewport: SubViewport
var content: Control
var machine: Machine
var hz_idle := 8.0               ## how often the picture is redrawn while nobody uses it (an old machine: 3)
var hz_max := 0.0                ## 0 = every frame while in use
var _late: Array = []            ## touches still on their way through a slow machine: [when, call]
var _clock := 0.0
var _warm := 1.0
var focused := false:
	set(v):
		focused = v
		_t = 0.0; set_process(true)
var strip: ControlStrip          ## the metal strip with real controls under it, or null
var bright := 0.72:              ## the brightness knob, 0..1
	set(v): bright = clampf(v, 0.0, 1.0); if _mat: _mat.set_shader_parameter("brightness", lerpf(0.30, 1.70, bright))
var hovered := false
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _t := 0.0
var _last_px := Vector2.ZERO
var _inside := false
var on_screen: VisibleOnScreenNotifier3D
var _new := true                 ## something on it has been drawn since the last picture
var _same := 0.0                 ## s the picture has stayed the same
var _movers := []                 ## parts that move without being drawn again (the sweep and the weather of a radar): a picture at every turn
const SIGHT := 1 << 19           ## the layer on which a screen asks whether it is in sight. The eyes of people see it, the security cameras (tower/interior/cameras.gd) do not: a screen that only they film need not be drawn for them
static var stand_in := {}        ## a run without a picture has no view: tests write here which screens are in sight (screen -> true)

func setup(panel_id: String) -> PanelScreen:
	var d: Dictionary = PanelRegistry.P[panel_id]
	id = panel_id; name = "Panel_" + panel_id; res = d.res; size_m = d.size; title = d.title
	viewport = SubViewport.new()
	viewport.size = res
	viewport.disable_3d = true
	_keep_picture(false)             # nothing is taken from the graphics card before it is shown
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.msaa_2d = edges(); Bus.settings_changed.connect(_smooth)
	add_child(viewport)
	content = make_content(panel_id)
	viewport.add_child(content); _watch(content); _t = fposmod(float(hash(panel_id) % 997) * 0.618, 1.0) / hz_idle      # not all of them in the first picture
	machine = Machine.new().setup(title, d.ctx, Vector2(res)); machine.screen = self; machine.state_changed.connect(func(_s: int) -> void: set_process(true)); viewport.add_child(machine)
	_mesh = MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = size_m; _mesh.mesh = q
	_mat = ShaderMaterial.new(); _mat.shader = preload("res://core/screen.gdshader")
	_mat.set_shader_parameter("tex", viewport.get_texture())
	_mat.set_shader_parameter("res", Vector2(res)); _mat.set_shader_parameter("seed", float(hash(panel_id) % 997))
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _mesh.layers = 2      # inside of the tower: no cloud shadows, no lightning, and not in the pictures of the cameras out of doors
	add_child(_mesh)
	var body := StaticBody3D.new(); body.collision_layer = 4; body.collision_mask = 0 # layer 3 = "panel"
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(size_m.x, size_m.y, 0.01); cs.shape = bx
	body.add_child(cs); body.set_meta("panel", self); add_child(body)
	on_screen = VisibleOnScreenNotifier3D.new(); on_screen.layers = SIGHT
	on_screen.aabb = AABB(Vector3(-size_m.x / 2, -size_m.y / 2, -0.02), Vector3(size_m.x, size_m.y, 0.04))
	on_screen.screen_entered.connect(func() -> void: _came = Engine.get_process_frames(); _far_t = 0.0; set_process(true)); add_child(on_screen); bright = bright
	strip = ControlStrip.for_panel(self, PanelRegistry.P[panel_id].get("strip", {})); if strip: add_child(strip)
	return self

## Is this screen in the picture? Nothing has to be drawn for one that is not.
## One across the room, too small to be read, says yes only now and then: its page thinks and draws about once in FAR_EVERY seconds.
func seen() -> bool: return stand_in.has(self) if not stand_in.is_empty() else in_sight() and (not _far or _turn)
func in_sight() -> bool: return on_screen.is_on_screen() and not (_came >= lent_at and Engine.get_process_frames() - lent_at < LENT)
const FAR_EVERY := 0.7
const LENT := 5                          ## pictures: a room is shown for a security camera (tower/tower.gd lend), its screens are not woken for that
static var lent_at := -1000
var _came := -1                          ## the picture in which it came into sight
var _far := false
var _turn := false
var _far_t := 0.0
## From here one cannot read it: less than about eight degrees high
func _distance(delta: float) -> void:
	_turn = false; _far_t -= delta
	if _far_t > 0.0: return
	_turn = true; _far_t = FAR_EVERY; var cam := get_viewport().get_camera_3d() if stand_in.is_empty() else null
	_far = cam != null and not focused and not hovered and size_m.y / maxf(cam.global_position.distance_to(global_position), 0.1) * (60.0 / clampf(cam.fov, 5.0, 60.0)) < 0.14
## Out of sight for certain. Without a window nothing is ever in sight: there the pages are still drawn when somebody asks for it.
func hidden() -> bool: return not (in_sight() if stand_in.is_empty() else stand_in.has(self)) and (not stand_in.is_empty() or DisplayServer.get_name() != "headless")

## Builds the panel's Control on its own (also used for flat screenshots).
static func make_content(panel_id: String) -> Control:
	var d: Dictionary = PanelRegistry.P[panel_id]
	var c: Control
	if ResourceLoader.exists(d.script):
		c = load(d.script).new()
	else:
		c = Control.new(); c.draw.connect(func(): UiKit.glass(c, c.size); UiKit.top(c, c.size.x, d.title, "Not connected yet"))
	c.set_meta("panel_id", panel_id)
	c.size = Vector2(d.res); c.custom_minimum_size = Vector2(d.res)
	if c.has_method("setup"): c.setup(d.ctx)
	return c

## Turns this screen into a particular piece of equipment. spec keys (all optional): kind "lcd" | "old" | "tube", age 0..1, speed 0.2..1,
## lag s, touch bool, system, version, feed, brightness, smudge, hz_idle, hz_max
func set_spec(spec: Dictionary) -> void:
	for k in ["speed", "lag", "touch", "system", "version", "feed"]:
		if spec.has(k): machine.set(k, spec[k])
	for k in ["hz_idle", "hz_max"]:
		if spec.has(k): set(k, spec[k])
	if spec.has("kind"): _mat.set_shader_parameter("kind", ["lcd", "old", "tube"].find(spec.kind))
	for k in ["age", "brightness", "smudge"]:
		if spec.has(k): _mat.set_shader_parameter(k, spec[k])

## 0 = clean picture .. 1 = barely readable (loose cable, lightning, a dying radar feed)
func set_fault(f: float) -> void:
	_mat.set_shader_parameter("fault", clampf(f, 0.0, 1.0))

## Asleep as long as nobody can see it and nothing is on its way: most of the screens of the tower stand in other rooms or behind the back.
func _process(delta: float) -> void:
	_clock += delta; _distance(delta)
	if viewport.size != res and is_visible_in_tree() and not hidden() and _may_come_back(): _keep_picture(true)
	while not _late.is_empty() and _late[0][0] <= _clock: _late.pop_front()[1].call()
	var on := 0.0 if machine.dark() else 1.0
	if _warm != on: _warm = move_toward(_warm, on, delta * (1.1 if on > 0.0 else 7.0)); _mat.set_shader_parameter("power", _warm * _warm)
	_t -= delta
	if _t > 0.0: return
	if hidden() or not stand_in.is_empty() and not seen():
		if _late.is_empty() and _warm == on and Engine.get_process_frames() - lent_at >= LENT: set_process(false)
	elif machine.state != Machine.S.FROZEN:
		var live := focused or hovered or machine.busy()
		var every := 1.0 / hz_idle; _same += every; _t = (1.0 / hz_max if hz_max > 0.0 else 0.0) if live else every
		if live or _new or _moving() or _same > STILL: _new = false; _same = 0.0; viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

const STILL := 0.6                       ## s after which it gets a new picture in any case
## Is told when a part of the page is drawn, also of the parts that come later
func _watch(n: Node) -> void:
	if n.child_entered_tree.is_connected(_watch): return
	if n is CanvasItem: n.draw.connect(_drawn); if n.material is ShaderMaterial or n is TextureRect and n.texture is ViewportTexture: _movers.append(n)
	n.child_entered_tree.connect(_watch); for c in n.get_children(true): _watch(c)
func _drawn() -> void: _new = true
func _moving() -> bool: return _movers.any(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_visible_in_tree())

## A slow machine reacts late.
func _soon(f: Callable) -> void:
	if machine.lag <= 0.0: f.call()
	else: _late.append([_clock + machine.lag, f]); set_process(true)

func world_to_px(p: Vector3) -> Vector2:
	var l := to_local(p)
	return Vector2((l.x / size_m.x + 0.5) * res.x, (0.5 - l.y / size_m.y) * res.y)

func set_hover(v: bool) -> void:
	if hovered == v: return
	hovered = v; set_process(true); _mat.set_shader_parameter("hover", 1.0 if v else 0.0)
	if not v: machine.pointer_left()
	if not v and _inside:
		_inside = false
		viewport.notify_mouse_exited()

func pointer_move(px: Vector2, buttons := 0) -> void:
	machine.pointer(px)
	if machine.busy(): return
	_soon(_send_move.bind(px, buttons))

func _send_move(px: Vector2, buttons := 0) -> void:
	if not _inside: _inside = true; viewport.notify_mouse_entered()
	var e := InputEventMouseMotion.new()
	e.position = px; e.global_position = px; e.relative = px - _last_px; e.button_mask = buttons
	_last_px = px
	viewport.push_input(e, true)

func pointer_button(px: Vector2, button: int, pressed: bool, double := false) -> void:
	if button == MOUSE_BUTTON_LEFT and pressed:
		var was := machine.busy(); machine.pointer(px, true)
		if was: return
	if machine.busy(): return
	_soon(_send_button.bind(px, button, pressed, double))

func _send_button(px: Vector2, button: int, pressed: bool, double := false) -> void:
	_send_move(px, (1 << (button - 1)) if pressed else 0)
	var e := InputEventMouseButton.new()
	e.position = px; e.global_position = px; e.button_index = button; e.pressed = pressed; e.double_click = double
	e.button_mask = (1 << (button - 1)) if pressed else 0
	viewport.push_input(e, true)

func pointer_scroll(px: Vector2, up: bool) -> void:
	var b := MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	pointer_button(px, b, true); pointer_button(px, b, false)

## Global camera transform that frames the screen, and the metal strip under it, for a vertical fov and aspect ratio.
func focus_transform(fov_deg: float, aspect: float, fill := 0.9) -> Transform3D:
	var up := size_m.y * 0.5; var down := up; var side := size_m.x * 0.5
	if strip != null and strip.framed:
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5)]: var q := strip.transform * Vector3(c.x * strip.width, c.y * strip.high, 0); down = maxf(down, -q.y); side = maxf(side, absf(q.x))
	var hh := (up + down) * 0.5 / fill; var hw := side / fill; var k := tan(deg_to_rad(fov_deg) * 0.5)
	var d := maxf(hh / k, hw / (k * aspect)); var t := global_transform.orthonormalized()
	return Transform3D(t.basis, t.origin + t.basis.y * (up - down) * 0.5 + t.basis.z * d)

## A screen in a room that is not shown gives its picture back: with smooth edges one takes 4 to 45 MB on the graphics card, all 98 of the tower 1.5 GB. The content does not notice, it keeps its size.
func _notification(what: int) -> void:
	if (what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_POST_ENTER_TREE) and viewport != null:
		if not is_visible_in_tree(): _keep_picture(false)
		else: set_process(true)          # it takes its picture back as soon as somebody can see it (_process), never for a security camera that films its room
## Taking a picture back means drawing the whole page once: a room full of them does it a few at a time, or the game stands still for a moment
const BACK := 4                          ## screens in one picture of the game
static var _back := [-1, 0]
static func _may_come_back() -> bool:
	var f := Engine.get_process_frames(); if _back[0] != f: _back = [f, 0]
	_back[1] += 1; return _back[1] <= BACK
func _keep_picture(on: bool) -> void:
	if (viewport.size == res) == on: return
	if on: viewport.size = res; viewport.size_2d_override_stretch = false; viewport.size_2d_override = Vector2i.ZERO; _t = 0.0; set_process(true); viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	else: viewport.size_2d_override = res; viewport.size_2d_override_stretch = true; viewport.size = Vector2i(2, 2); viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_inside_tree() and global_position.distance_to(TowerCameras.SPOTS.equipment[1]) < 6.0 else SubViewport.UPDATE_DISABLED      # the camera of the equipment room still sees which of them glow
## Smooth edges of lines on the screens: the lower two levels take two samples a point instead of four, 430 MB less for the 73 screens of the cab and the radar room
static func edges() -> Viewport.MSAA: return Viewport.MSAA_4X if Settings.quality() >= 2 else Viewport.MSAA_2X
func _smooth() -> void: if viewport.msaa_2d != edges(): viewport.msaa_2d = edges(); if viewport.size == res: viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
