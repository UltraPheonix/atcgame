extends CharacterBody3D
## The person in the tower: walks, looks, uses screens and things, picks aircraft with the eyes. Keys are listed in tower/controls.gd.
##
## For the ui:  camera, prompt_text, focused_panel_id ("" = none), cursor_mode, aim_aircraft, binoculars_on, zoom, gun_on, gun_signal, seated
## Commands:    focus_panel(id), unfocus(), go_to_position(pos), set_cursor_mode(b), set_binoculars(b), take_light_gun(), put_light_gun(), sit(chair), stand_up()

const EYE := 1.68
const SIT_EYE := 1.46
const WALK := 1.9
const ROLL := 1.35                 ## m/s in the chair
const ROLL_FAST := 2.3
const FAST := 3.6
const REACH := 2.45                  ## how far away a screen can be touched
const SEE := 5.0                     ## how far away a screen can be walked up to with E
const PICK_DEG := 1.2
const SIGNALS := ["steady_green", "flashing_green", "steady_red", "flashing_red", "flashing_white", "alternating"]
const SIGNAL_NAMES := ["Steady green", "Flashing green", "Steady red", "Flashing red", "Flashing white", "Red and green"]
## From screen to screen with A and D, as they stand around the chair: radio, planes, the large one, the second one, talk. W goes up to the bar above.
const NEIGHBOURS := [["voice_del", "strips_del", "delivery", "departures_del", "command_del", "atis",
	"voice_gnd", "strips_gnd", "asde_gnd", "gates_gnd", "command_gnd",
	"voice_twr", "strips_twr", "asde_twr", "radar_twr", "command_twr", "lighting", "emergency", "runway_config"],
	["voice_app", "strips_app", "radar_app", "order_app", "command_app", "weather_app"],
	["bar_del_l", "bar_del", "bar_del_r"], ["bar_gnd_l", "bar_gnd", "bar_gnd_r"], ["bar_twr_l", "bar_twr", "bar_twr_r"], ["bar_app_l", "bar_app", "bar_app_r"],
	["mon_sys", "mon_net", "mon_list"], ["mon_log", "mon_power", "mon_load"], ["mon_cam2", "mon_cam", "mon_cam3"], ["mon_wx", "mon_airport", "mon_field"]]
const ABOVE := {"voice": "_l", "strips": "_l", "delivery": "", "asde": "", "radar_app": "", "radar_twr": "_r", "gates": "_r", "departures": "_r", "order": "_r", "command": "_r"}

var camera: Camera3D
var aim_aircraft: Aircraft = null
var prompt_text := ""
var focused_panel_id := ""
var cursor_mode := false
var binoculars_on := false
var zoom := 6.0
var zoom_max := 12.0             ## the telescope reaches further than the binoculars
var _zoom_was := 6.0
var bino_readout := false
var gun_on := false
var gun_signal := 0
var shining := false
var seated: TowerChair = null
var rolled := false                ## the chair was moved while sitting in it
var _roll := 0.0                   ## m rolled since the last castor sound
var shake := 0.0                   ## 0..1: the lift is running
var _sat_at := -100.0              ## s: when the player sat down (the key help shows for a few seconds)
var yaw := 0.0                       ## radians, counter-clockwise from north
var pitch := 0.0
var bow := false                     ## leaning over the controls of the desk in front of the chair (see _desk)
var bow_at := 0.0                    ## and where along it the eyes are: -1 its left end, 1 its right end
var auto_move := Vector2.ZERO        ## scripted walking for tests: x right, y forward

var _tower: Node3D
var _panel: PanelScreen              ## screen under the crosshair
var _panel_px := Vector2.ZERO
var _panel_far := false
var _thing: Interactable
var _pressed_panel: PanelScreen
var _overlay: PlayerOverlay
var _gun: LightGun
var _eye := EYE
var _pos0 := Vector3.ZERO            ## physics positions, blended for smooth display
var _pos1 := Vector3.ZERO
var _foot := 0.0                     ## feet height the head follows: knees take the edges off steps
var _bob := 0.0
var _bob_a := 0.0
var _step := 0.0
var _cam_from := Transform3D()
var _cam_t := 1.0
var _cam_dur := 0.45
var _glide: Tween
var _gliding := false
var _fade: Tween
var _bino_k := 0.0
var _zoom_now := 6.0
var _sway := 1.0
var _noise := FastNoiseLite.new()
var _noise_t := 0.0
var _tab_t := 0.0
var _bino_held := false
var _looking := false                ## right button held in cursor mode
var _composer_wants := false
var _mug_t := -1.0
var _phone_t := -1.0
var _zone := &""
var _told := false                   ## the hint about the look at an aircraft has been given
var _peek := false                   ## the key "look at the chosen plane" is held
var _peek_k := 0.0                   ## how far the head has turned to it, 0..1
var _peek_at := Vector3.ZERO
var _peek_lens := 50.0
var _out := 0.0                      ## 1 = in the chair and looking out of the window: the eyes narrow to the runway
var _rest := -1.0                    ## s until a quiet head in the Tower chair turns to where the next one lands; < 0 = not wanted
var _mouse_seen := Vector2(-1, -1)
var lens := 1.0                      ## how much a screen is magnified while leaning in, 1 .. LENS
var _lens_to := 1.0
var _turn_way := 0                   ## a key turns this dial: -1 left, 1 right
var _turn_t := 0.0
var _turning: Hw = null
var _told_zoom := false
var _bow_now := 0.0

func _ready() -> void:
	name = "Player"; Controls.install()
	collision_layer = 2; collision_mask = 1 | 32; floor_snap_length = 0.35; floor_max_angle = deg_to_rad(50.0); floor_constant_speed = true; wall_min_slide_angle = 0.0; safe_margin = 0.004
	var cs := CollisionShape3D.new(); var c := CapsuleShape3D.new(); c.radius = 0.27; c.height = 1.78; cs.shape = c; cs.position.y = 0.89; add_child(cs)
	camera = Camera3D.new(); camera.top_level = true; camera.near = 0.05; camera.far = 90000.0; camera.name = "Camera"; add_child(camera)
	_overlay = PlayerOverlay.new(); _overlay.player = self; add_child(_overlay)
	_tower = Game.tower; _noise.frequency = 1.0; _noise.fractal_octaves = 3
	if _tower: _gun = LightGun.new(); _gun.setup(self, _tower); camera.add_child(_gun)
	spawn()
	Bus.shift_started.connect(func(_c): spawn())
	Bus.game_state_changed.connect(_on_state)
	_on_state(Game.state)

func spawn() -> void:
	_drop_everything()
	if _tower: _place(_tower.spawn_transform())
	else: _place(Transform3D(Basis(), Airport.TOWER_POS + Vector3(0, Airport.CAB_FLOOR_Y + EYE, 0)))
	_cam_t = 1.0

## Puts the player's eye at a global transform at once.
func _place(t: Transform3D, eye := EYE) -> void:
	_eye = eye; global_position = t.origin - Vector3(0, eye, 0); _pos0 = global_position; _pos1 = global_position; _foot = global_position.y; velocity = Vector3.ZERO
	var f := -t.basis.z; yaw = atan2(-f.x, -f.z); pitch = asin(clampf(f.y, -1.0, 1.0))

func _playing() -> bool:
	return Game.state == Game.State.SHIFT

func _on_state(s: int) -> void:
	if s == Game.State.MENU or s == Game.State.REPORT: _drop_everything()
	elif s == Game.State.SHIFT: camera.make_current()
	if s != Game.State.SHIFT: _let_go(); _set_hover(null); _thing = null; _panel_far = false; prompt_text = ""      # else the wheel in the menu turns the dial behind it
	_mouse()

## A menu or another window has taken the mouse: whatever a finger held down is let go, because nobody will tell us when it really is.
func _let_go() -> void:
	shining = false; _looking = false; _peek = false; _release_panel()
	if _bino_held: set_binoculars(false)

func _drop_everything() -> void:
	unfocus(); set_bow(false); set_binoculars(false); put_light_gun()
	if seated: seated.leave(); seated = null
	if _glide: _glide.kill()
	_gliding = false; _looking = false; cursor_mode = false; _eye = EYE

## True while Escape means "step back" rather than "pause" (the player swallows the key itself).
func wants_escape() -> bool:
	return focused_panel_id != "" or binoculars_on or gun_on or bow      # in the chair it pauses: E is the key that gets him up

# ------------------------------------------------------------------ mouse pointer
func set_cursor_mode(b: bool) -> void:
	if cursor_mode == b: return
	cursor_mode = b; _looking = false
	if b: _bino_held = false
	_mouse(); Bus.player_focus_changed.emit(focused_panel_id)

func _mouse() -> void:
	if DisplayServer.get_name() == "headless": return
	var free := not _playing() or _free_pointer()
	var m := Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != m: Input.mouse_mode = m

func _free_pointer() -> bool:
	return (cursor_mode or bow or focused_panel_id != "") and not _looking

func _pointer() -> Vector2:
	return get_viewport().get_mouse_position() if _free_pointer() else get_viewport().get_visible_rect().size * 0.5

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _let_go()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree(): _mouse()

# ------------------------------------------------------------------ input
func _input(e: InputEvent) -> void:
	# Escape must be caught before the menu sees it
	if _playing() and e is InputEventKey and e.pressed and not e.echo and e.is_action("leave") and wants_escape():
		step_back(); get_viewport().set_input_as_handled()

func step_back() -> void:
	if binoculars_on: set_binoculars(false)
	elif focused_panel_id != "": unfocus()
	elif bow: set_bow(false)
	elif gun_on: put_light_gun()

func _unhandled_input(e: InputEvent) -> void:
	if not _playing(): return
	if not e is InputEventMouseMotion or e.relative.length() > 1.5: _rest = -1.0      # somebody is at work: the head stays where it is
	if _peek_k > 0.02 and not e is InputEventKey: return
	if e is InputEventMouseMotion: _motion(e)
	elif e is InputEventMouseButton: _button(e)
	elif e is InputEventKey: _key(e)

func _motion(e: InputEventMouseMotion) -> void:
	if focused_panel_id != "" and not _looking: _focus_move(e.position); return
	if _free_pointer(): return
	var s := 0.0021 * float(Settings.get_v("control/mouse_sens")) * lerpf(1.0, 1.0 / _zoom_now, _bino_k)
	yaw = wrapf(yaw - e.screen_relative.x * s, -PI, PI)
	pitch = clampf(pitch - e.screen_relative.y * s * (-1.0 if Settings.get_v("control/invert_y") else 1.0), -1.45, 1.45)
	_sway = minf(1.0, _sway + e.screen_relative.length() * 0.004)

func _button(e: InputEventMouseButton) -> void:
	var b := e.button_index
	if focused_panel_id != "" and not _looking: _focus_button(e); return
	match b:
		MOUSE_BUTTON_LEFT:
			if e.pressed: _click(e.double_click)
			else: shining = false; _release_panel()
		MOUSE_BUTTON_RIGHT:
			if bow: set_bow(not e.pressed)
			elif cursor_mode: _looking = e.pressed; _mouse()
			elif e.pressed: _bino_held = true; set_binoculars(true)
			elif _bino_held: _bino_held = false; set_binoculars(false)
		MOUSE_BUTTON_MIDDLE:
			if e.pressed: set_cursor_mode(not cursor_mode)
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not e.pressed: return
			var up := b == MOUSE_BUTTON_WHEEL_UP
			if binoculars_on: zoom = clampf(zoom * (1.14 if up else 1.0 / 1.14), 4.0, zoom_max)
			elif gun_on: gun_signal = posmod(gun_signal + (-1 if up else 1), SIGNALS.size()); Audio.play_ui("click")
			elif _panel and not _panel_far: _panel.pointer_scroll(_panel_px, up)

func _key(e: InputEventKey) -> void:
	if e.echo: return
	if e.is_action("cursor"):
		if e.pressed: _tab_t = Time.get_ticks_msec() / 1000.0; set_cursor_mode(not cursor_mode)
		elif Time.get_ticks_msec() / 1000.0 - _tab_t > 0.35: set_cursor_mode(not cursor_mode)
		get_viewport().set_input_as_handled(); return
	if e.is_action("look_at"): _peek = e.pressed and _can_peek(); return
	if not e.pressed or e.meta_pressed or e.ctrl_pressed: return
	if e.is_action("desk_view") and not _desk().is_empty(): set_bow(not bow); return
	if bow and _bow_key(e): return
	if focused_panel_id != "":
		var strip: ControlStrip = _tower.panels[focused_panel_id].strip
		if _dial() != null and (e.is_action("use") or e.is_action("turn_left")): _turn(1 if e.is_action("use") else -1)      # the pointer rests on a dial of the strip
		elif strip != null and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]: _press_strip(strip)
		elif strip != null and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_6: strip.press_key(e.physical_keycode - KEY_0)      # a number without a key does nothing: he does not leave the chair for it
		elif strip != null and strip.has_method("hand_turn") and (e.is_action("use") or e.is_action("turn_left")) and strip.hand_turn(1 if e.is_action("use") else -1): pass      # a screen of the boss: E and Q walk through its list
		elif e.is_action("walk_back") or e.is_action("use"): unfocus()
		elif e.is_action("walk_left"): _neighbour(-1)
		elif e.is_action("walk_right"): _neighbour(1)
		elif e.is_action("walk_forward"): _up()
		elif e.is_action("zoom_in"): magnify(1.35)
		elif e.is_action("zoom_out"): magnify(1.0 / 1.35)
		else: _goto_key(e)
		return
	if gun_on and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_6: gun_signal = e.physical_keycode - KEY_1; Audio.play_ui("click"); return
	if e.is_action("turn_left") and not binoculars_on and _dial() != null: _turn(-1); return
	if e.is_action("use"): _use()
	elif e.is_action("binoculars"): set_binoculars(not binoculars_on)
	elif e.is_action("bino_readout") and binoculars_on: bino_readout = not bino_readout
	elif e.is_action("put_down"): put_light_gun(); set_binoculars(false)
	else: _goto_key(e)

## Return: the control under the pointer, otherwise the main one of the strip (the white key, or the knob that walks through the list).
func _press_strip(strip: ControlStrip) -> void:
	if _thing is Hw: (_thing as Hw).push()
	elif strip.main_id != "": strip.control(strip.main_id).push()
	elif strip.has_method("enter"): strip.enter()

func _goto_key(e: InputEventKey) -> void:
	for a in Controls.GOTO:
		if e.is_action(a): go_to_position(Controls.GOTO[a]); get_viewport().set_input_as_handled()

func _use() -> void:
	if seated and not _gliding and (_desk().is_empty() or _thing == null): stand_up(); return     # in the chair this key means "get up"; screens and things take a click. Only at a desk full of controls it works the one in front of the eyes
	if _dial() != null: _turn(1); return
	if _thing: _thing.use(self); return
	if _panel: focus_panel(_panel.id); return
	if gun_on: put_light_gun()

## The dial or knob in front of the player, if there is one.
func _dial() -> Hw:
	return _thing if _thing is Hw and _thing.dial() else null

## Q turns left, E turns right, one step at a time; a knob runs on while the key is down.
func _turn(way: int) -> void:
	_turning = _dial(); _turn_way = way; _turn_t = 0.0
	if _turning.turn(way): _turning.used.emit(self)

func _keep_turning(d: float) -> void:
	if _turn_way == 0: return
	if _turning != _dial() or not is_instance_valid(_turning) or not Input.is_action_pressed("use" if _turn_way > 0 else "turn_left"): _turn_way = 0; _turning = null; return
	var before := _turn_t; _turn_t += d
	if _turning.kind != "knob": return
	for i in maxi(0, floori((_turn_t - HwHub.WAIT) * HwHub.RUN)) - maxi(0, floori((before - HwHub.WAIT) * HwHub.RUN)): _turning.turn(_turn_way)

func _click(double: bool) -> void:
	if gun_on: shining = true; return
	if _panel:
		if _panel_far: focus_panel(_panel.id); return
		var over := _panel.viewport.gui_get_hovered_control()
		if double and not (over is BaseButton): _release_panel(); focus_panel(_panel.id); return
		_pressed_panel = _panel; _panel.pointer_button(_panel_px, MOUSE_BUTTON_LEFT, true, double)
	elif _thing: _thing.use(self)
	elif aim_aircraft: Audio.play_ui("click"); Game.select(aim_aircraft)

func _release_panel() -> void:
	if _pressed_panel and is_instance_valid(_pressed_panel): _pressed_panel.pointer_button(_panel_px, MOUSE_BUTTON_LEFT, false)
	_pressed_panel = null

# ------------------------------------------------------------------ a desk full of controls
## The desk in front of the chair, if it has a console one can lean over: what stands under "desk" in Tower.extra_seats of this seat, {} = none.
## {eye: Vector3 in the tower, turn: degrees north of which the desk lies, pitch, fov, side: degrees to its ends, slide: m the head moves with them, strip: ControlStrip whose keys are 1 to 6}
func _desk() -> Dictionary:
	if seated == null or _tower == null: return {}
	return _tower.extra_seats.get(String(seated.pos_id), {}).get("desk", {})

func set_bow(b: bool) -> void:
	if b == bow or b and (_desk().is_empty() or _gliding): return
	if b: unfocus(); set_binoculars(false); put_light_gun(); bow_at = clampf(wrapf(deg_to_rad(float(_desk().get("turn", 0.0))) - yaw, -PI, PI) / deg_to_rad(float(_desk().side)), -1.0, 1.0); _bow_now = bow_at
	bow = b; _looking = false; velocity = Vector3.ZERO; _cam_start(0.34); _mouse(); Bus.player_focus_changed.emit(focused_panel_id)

## Leaning over: E and Q turn or press what is under the pointer, 1 to 6 are the big keys, S goes back. True when the key was meant for the desk.
func _bow_key(e: InputEventKey) -> bool:
	var strip: Object = _desk().get("strip")
	if e.is_action("use"):
		if _dial() != null: _turn(1)
		elif _thing: _thing.use(self)
	elif e.is_action("turn_left"):
		if _dial() != null: _turn(-1)
	elif e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_6:
		if strip != null: strip.press_key(e.physical_keycode - KEY_0)
	elif e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if _thing is Hw: (_thing as Hw).push()
	elif e.is_action("walk_back"): set_bow(false)
	else: return e.is_action("walk_left") or e.is_action("walk_right") or e.is_action("walk_forward")
	return true

## A and D, or the pointer at the edge of the picture, move the eyes along the desk.
func _bow_transform(d: float) -> Transform3D:
	var k := _desk(); var way := Input.get_axis("walk_left", "walk_right") if _playing() else 0.0; var r := get_viewport().get_visible_rect().size
	if _playing() and DisplayServer.get_name() != "headless" and get_window().has_focus() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): var x := clampf(_pointer().x / r.x, 0.0, 1.0); way += maxf(0.0, (x - 0.88) / 0.12) - maxf(0.0, (0.12 - x) / 0.12)
	bow_at = clampf(bow_at + clampf(way, -1.0, 1.0) * d * 1.5, -1.0, 1.0); _bow_now = lerpf(_bow_now, bow_at, 1.0 - exp(-d * 12.0))
	var b := Basis(Vector3.UP, deg_to_rad(float(k.get("turn", 0.0)) - float(k.side) * _bow_now)); return _tower.global_transform * Transform3D(b * Basis(Vector3.RIGHT, -deg_to_rad(float(k.pitch))), (k.eye as Vector3) + Basis(Vector3.UP, deg_to_rad(float(k.get("turn", 0.0)))) * Vector3(float(k.get("slide", 0.0)) * _bow_now, 0, 0))

# ------------------------------------------------------------------ screens up close
func focus_panel(id: String) -> void:
	if _tower == null or not _tower.panels.has(id) or id == focused_panel_id: return
	if focused_panel_id != "": _tower.panels[focused_panel_id].focused = false; _tower.panels[focused_panel_id].set_hover(false)
	set_binoculars(false); put_light_gun(); set_bow(false); _set_hover(null)
	var p: PanelScreen = _tower.panels[id]
	var up := p.global_position.y - global_position.y
	if up < -0.3 or up > 4.0: # on another floor: go there first
		if seated: seated.leave(); seated = null
		var home: StringName = _tower.panel_seat[id] if _tower.panel_seat.has(id) else (p.content.get_meta("position", &"APP") if p.global_position.y < Airport.CAB_WORLD_Y else &"TWR")
		_place(_tower.seat_transform(home)); _cam_t = 1.0
	lens = 1.0; _lens_to = 1.0
	if not _told_zoom and Settings.get_v("game/hints"): _told_zoom = true; Bus.toast.emit(Controls.here("Too small to read? Pinch, or press %s and %s, to zoom in on any screen" % [Controls.sign_on(KEY_EQUAL), Controls.sign_on(KEY_MINUS)]), "info")
	did("lean"); focused_panel_id = id; p.focused = true; prompt_text = ""; aim_aircraft = null; Game.hovered = null
	_cam_start(0.45); _mouse(); _set_active(_position_of(id)); _mouse_seen = Vector2(-1, -1)
	Bus.player_focus_changed.emit(id)

func unfocus() -> void:
	if focused_panel_id == "": return
	var p: PanelScreen = _tower.panels[focused_panel_id]
	_release_panel(); p.focused = false; p.set_hover(false); focused_panel_id = ""; lens = 1.0; _lens_to = 1.0
	_cam_start(0.38); _mouse(); Bus.player_focus_changed.emit("")

func _neighbour(d: int) -> void:
	for row in NEIGHBOURS:
		var i: int = row.find(focused_panel_id)
		if i < 0: continue
		i += d
		while i >= 0 and i < row.size() and not _tower.panels.has(row[i]): i += d          # not every desk has every screen
		if i >= 0 and i < row.size(): focus_panel(row[i])
		return

## The part of the status bar that stands above this screen.
func _up() -> void:
	var to := above(focused_panel_id)
	if to != "" and _tower.panels.has(to): focus_panel(to)

static func above(id: String) -> String:
	var k: Variant = ABOVE.get(id, ABOVE.get(id.get_slice("_", 0))); var pos := String(_position_of(id)).to_lower()
	return "bar_" + pos + str(k) if k != null and pos != "" else ""

static func _position_of(id: String) -> StringName:
	return PanelRegistry.P[id].ctx.get("position", &"")

func _set_active(pos: StringName) -> void:
	if pos != &"" and Game.is_player(pos): Game.set_active_position(pos)

## Where a screen point falls on a panel, in panel pixels; INF when it misses.
func _panel_point(p: PanelScreen, at: Vector2) -> Vector2:
	var o := camera.project_ray_origin(at); var d := camera.project_ray_normal(at); var n := p.global_transform.basis.z
	var k := d.dot(n); if k > -0.0001: return Vector2.INF
	var px := p.world_to_px(o + d * ((p.global_position - o).dot(n) / k))
	return px if Rect2(Vector2.ZERO, Vector2(p.res)).grow(1.0).has_point(px) else Vector2.INF

func _focus_move(at: Vector2) -> void:
	_mouse_seen = at
	if _cam_t < 0.9: return
	if lens > 1.001: _camera(0.0)          # the view follows the pointer: first look, then point
	var p: PanelScreen = _tower.panels[focused_panel_id]; var px := _panel_point(p, at)
	if px == Vector2.INF and _pressed_panel != p: p.set_hover(false); return
	if px == Vector2.INF: return
	_panel_px = px; p.set_hover(true); p.pointer_move(px, 1 if _pressed_panel == p else 0)

## What stands in the way of the pointer while leaning in: a real control or the metal of a strip.
func _strip_hit(at: Vector2) -> Object:
	var o := camera.project_ray_origin(at); var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + camera.project_ray_normal(at) * 3.0, 4 | 8, [get_rid()]))
	return null if hit.is_empty() else hit.collider

func _focus_button(e: InputEventMouseButton) -> void:
	var p: PanelScreen = _tower.panels[focused_panel_id]; var px := _panel_point(p, e.position)
	if e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed: unfocus()
		return
	if e.pressed and px == Vector2.INF and _cam_t >= 0.9:
		var c := _strip_hit(e.position)
		if c is Hw:
			if e.button_index == MOUSE_BUTTON_LEFT: _thing = c; c.use(self)
			return
		if c != null and c.has_meta("strip"):          # the metal itself: of this screen nothing happens, of its neighbour the eyes go there
			if e.button_index == MOUSE_BUTTON_LEFT and c.get_meta("panel_frame", p) != p: focus_panel(c.get_meta("panel_frame").id)
			return
	if not e.pressed: _panel_px = px if px != Vector2.INF else _panel_px; _release_panel(); return
	if px == Vector2.INF:
		if e.button_index != MOUSE_BUTTON_LEFT: return
		for id in _tower.panels: # the neighbour screen, if one was clicked
			var q: PanelScreen = _tower.panels[id]
			if q != p and q.global_position.distance_to(camera.global_position) < 3.0 and _panel_point(q, e.position) != Vector2.INF: focus_panel(id); return
		unfocus(); return
	_panel_px = px
	match e.button_index:
		MOUSE_BUTTON_LEFT: _pressed_panel = p; p.pointer_button(px, MOUSE_BUTTON_LEFT, true, e.double_click)
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if takes_wheel(p): p.pointer_scroll(px, e.button_index == MOUSE_BUTTON_WHEEL_UP)
			elif p.strip != null and p.strip.has_method("wheel") and p.strip.wheel(px, 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1): pass
			else: magnify(1.16 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.16)
		MOUSE_BUTTON_MIDDLE: p.pointer_button(px, MOUSE_BUTTON_MIDDLE, true); p.pointer_button(px, MOUSE_BUTTON_MIDDLE, false)

const LENS := 3.5
const MAPS := ["panels/radar.gd", "panels/surface.gd"]                                 ## these zoom by themselves
const LISTS := ["panels/strips.gd", "panels/voice.gd", "systems/console_screen.gd"]     ## these scroll

static func has_own_zoom(p: PanelScreen) -> bool:
	if p.content is WorkScreen: return p.content.zooms_here()      # the long glass: only over its map
	return MAPS.any(func(m: String) -> bool: return String(PanelRegistry.P[p.id].script).ends_with(m))

## Does the wheel already do something where the pointer is: a list, a map, a knob?
static func takes_wheel(p: PanelScreen) -> bool:
	if has_own_zoom(p) or p.content is WorkScreen and p.content.scrolls_here() or LISTS.any(func(m: String) -> bool: return String(PanelRegistry.P[p.id].script).ends_with(m)): return true
	var c: Node = p.viewport.gui_get_hovered_control()
	while c is Control:
		if c is ScrollContainer or c.has_method("turn_to") or c.has_method("scroll_by"): return true
		c = c.get_parent()
	return false

## Brings a screen closer while leaning in. The point under the pointer stays where it is; moving the pointer looks round the screen.
func magnify(k: float) -> void:
	if focused_panel_id != "": _lens_to = clampf(_lens_to * k, 1.0, LENS)

## Two fingers apart or together on the trackpad.
func pinch(k: float) -> void:
	if binoculars_on: zoom = clampf(zoom * k, 4.0, zoom_max)
	elif focused_panel_id != "" and not has_own_zoom(_tower.panels[focused_panel_id]): magnify(k)

func _set_hover(p: PanelScreen) -> void:
	if _panel and _panel != p and is_instance_valid(_panel): _panel.set_hover(false)
	_panel = p

# ------------------------------------------------------------------ getting about
## Walks (same floor) or cuts (other floor) to a working position.
func go_to_position(pos: StringName) -> void:
	if _tower == null: return
	unfocus(); set_bow(false); set_binoculars(false)
	if seated and not _gliding and seated.pos_id == pos and seated.near_desk(): # he sits there already
		_set_active(pos)
		if rolled: var c := seated; seated = null; sit(c)      # a little away from the desk: the chair slides back
		return
	if gun_on and pos == &"APP": put_light_gun()
	if seated: seated.leave(); seated = null
	var t: Transform3D = People.beside(pos, _tower.seat_transform(pos))
	_set_active(pos); _travel(t, EYE)

func sit(chair: TowerChair) -> void:
	if seated: return
	People.make_room(chair)
	var at_desk := chair.near_desk(); seated = chair; rolled = false; _sat_at = Time.get_ticks_msec() * 0.001; chair.take()
	var t: Transform3D
	if at_desk: t = _tower.seat_transform(chair.pos_id, true); _set_active(chair.pos_id)
	else: t = Transform3D(chair.global_transform.basis.orthonormalized(), chair.global_position + Vector3(0, SIT_EYE, 0))
	# every desk has its own eye height and one stands on a step: the feet belong on the real floor, and not in the desk, or nothing rolls
	var low := _floor_under(t.origin, chair); var back := Basis(Vector3.UP, atan2(t.basis.z.x, t.basis.z.z)) * Vector3(0, 0, 0.02)
	for i in 10:
		if _room_at(Vector3(t.origin.x, low, t.origin.z)): break
		t.origin += back
	_travel(t, clampf(t.origin.y - low, 1.0, 1.7)); _rest = 4.0 if at_desk and chair.pos_id == &"TWR" else -1.0
	if at_desk and not _told and not _tower.closed_room(_tower.zone_of(t.origin)) and hint_for("look"): _told = true; did("look"); Bus.toast.emit(Controls.here("Hold Option to look at the plane you have chosen"), "info")      # V writes an order at some desks, Option always works

func _floor_under(at: Vector3, chair: TowerChair) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at - Vector3(0, 2.2, 0), 1 | 32, [get_rid(), chair.get_rid()]))
	return chair.global_position.y if hit.is_empty() else (hit.position as Vector3).y

## Is there room for a person with the feet here?
func _room_at(feet: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = (get_child(0) as CollisionShape3D).shape; q.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0, 0.92, 0)); q.collision_mask = collision_mask; q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func stand_up() -> void:
	if seated == null: return
	set_bow(false); var c := seated; var away := rolled or not c.near_desk(); seated = null; c.leave(away)
	var t := Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), global_position + Vector3(0, EYE, 0))
	if not away: t.origin = _tower.seat_transform(c.pos_id).origin
	else: t.origin += _step_out()
	rolled = false; _travel(t, EYE)

## Where to put the feet when getting up in the middle of the room: the first free side, backwards last.
func _step_out() -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	for v: Vector3 in [Vector3(0.62, 0, 0), Vector3(-0.62, 0, 0), Vector3(0, 0, 0.66), Vector3(0, 0, -0.62)]:
		if not test_move(global_transform.translated(Vector3(0, 0.03, 0)), b * v): return b * v
	return Vector3.ZERO

func _travel(t: Transform3D, eye: float) -> void:
	if _glide: _glide.kill()
	var to := t.origin - Vector3(0, eye, 0); var from := global_position
	if absf(to.y - from.y) > 0.5 or _blocked(from, to):
		_gliding = true; _fade_through(func(): _place(t, eye); _cam_t = 1.0; _gliding = false); return
	var f := -t.basis.z; var y0 := yaw; var p0 := pitch; var y1 := y0 + wrapf(atan2(-f.x, -f.z) - y0, -PI, PI); var p1 := asin(clampf(f.y, -1.0, 1.0)); var e0 := _eye
	_gliding = true; velocity = Vector3.ZERO
	_glide = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_glide.tween_method(func(k: float):
		var s := smoothstep(0.0, 1.0, k); global_position = from.lerp(to, s); yaw = wrapf(lerpf(y0, y1, s), -PI, PI); pitch = lerpf(p0, p1, s); _eye = lerpf(e0, eye, s), 0.0, 1.0, clampf(from.distance_to(to) / 4.5, 0.45, 1.3))
	_glide.tween_callback(func(): _gliding = false)

## Straight line through the stair well or a wall?
func _blocked(a: Vector3, b: Vector3) -> bool:
	if _tower.zone_of(a + Vector3.UP) == &"outside": return true
	var p := _tower.to_local(a); var q := _tower.to_local(b); var r := Rect2(-1.9, 2.5, 5.0, 1.9)
	for i in 21:
		var m := p.lerp(q, i / 20.0)
		if p.y > Airport.CAB_FLOOR_Y - 1.0 and r.has_point(Vector2(m.x, m.z)): return true
	return false

func _fade_through(mid: Callable, out := 0.16, dark := 0.06, back := 0.28, done := Callable()) -> void:
	if _fade: _fade.kill()
	_fade = create_tween(); _fade.tween_property(_overlay, "black", 1.0, out); _fade.tween_callback(mid); _fade.tween_interval(dark)
	if done.is_valid(): _fade.tween_callback(done)
	_fade.tween_property(_overlay, "black", 0.0, back)

func _physics_process(d: float) -> void:
	_pos0 = _pos1
	if _playing() or auto_move != Vector2.ZERO:
		var mv := auto_move
		if mv == Vector2.ZERO and focused_panel_id == "" and not bow: mv = Input.get_vector("walk_left", "walk_right", "walk_back", "walk_forward")
		if seated and not _gliding and focused_panel_id == "": _ride(mv, d)
		if not _gliding and not seated and focused_panel_id == "": _walk(mv, d)
	_pos1 = global_position
	if _pos0.distance_to(_pos1) > 1.0: _pos0 = _pos1

## Sitting: the feet push the chair about. Castors start slowly and run on a little; a step, the stairs or the door stop them.
func _ride(mv: Vector2, d: float) -> void:
	if mv == Vector2.ZERO and velocity.length() < 0.02: velocity = Vector3.ZERO; return
	var want := (Basis(Vector3.UP, yaw) * Vector3(mv.x, 0, -mv.y * (1.0 if mv.y < 0.0 else 0.9))).limit_length(1.0) * (ROLL_FAST if Input.is_action_pressed("walk_fast") else ROLL)
	var h := Vector3(velocity.x, 0, velocity.z).move_toward(want, d * (4.2 if mv != Vector2.ZERO else 1.9))
	if seated.has_meta("fixed"): velocity = Vector3.ZERO; return      # a sofa has no castors
	var from := global_position; velocity = Vector3(h.x, 0, h.z); move_and_slide()
	var zone: StringName = _tower.zone_of(global_position + Vector3.UP); var drop := not test_move(global_transform, Vector3(0, -0.06, 0))
	if zone != _tower.zone_of(from + Vector3.UP) or zone == &"outside" or drop or absf(global_position.y - from.y) > 0.03: global_position = from; velocity = Vector3.ZERO; return
	global_position.y = from.y; var moved := global_position.distance_to(from)
	if moved > 0.0005: rolled = true
	if rolled: seated.ride(global_position - Vector3(0, 0, 0), yaw, d)
	_roll += moved
	if _roll > 0.55: _roll = 0.0; if Audio.has_method("play_at"): Audio.play_at("chair", global_position, -16.0)

func _walk(mv: Vector2, d: float) -> void:
	var sp := (FAST if Input.is_action_pressed("walk_fast") else WALK) * (0.45 if binoculars_on else 1.0)
	var want := (Basis(Vector3.UP, yaw) * Vector3(mv.x, 0, -mv.y)).limit_length(1.0) * sp
	var h := Vector3(velocity.x, 0, velocity.z).move_toward(want, d * (14.0 if want.length() > 0.1 else 18.0))
	velocity = Vector3(h.x, velocity.y - 9.8 * d if not is_on_floor() else -0.2, h.z)
	var before := global_position; move_and_slide()
	for i in get_slide_collision_count():
		var c := get_slide_collision(i).get_collider()
		if c and c.has_meta("chair"): c.push(-get_slide_collision(i).get_normal() * maxf(h.length(), 0.6) * 0.9)
	if _tower and _lost(): _place(_tower.spawn_transform()) # should never happen
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_bob_a = move_toward(_bob_a, clampf(moved / maxf(d, 0.001) / WALK, 0.0, 1.3), d * 5.0); _bob += moved * 4.1
	_step += moved
	if _step > 0.78:
		_step = 0.0; var hard := _zone in [&"level10", &"basement", &"lift"]; var n := "footstep_metal" if _zone in [&"outside", &"roof"] else "footstep_carpet"
		if Audio.has_method("play_at"): Audio.play_at(n, global_position, -5.0 if hard else -8.0, 1.45 if hard else 1.0)

## Out of the building at a height where there is nothing to stand on.
func _lost() -> bool:
	var l := _tower.to_local(global_position); var r := maxf(absf(l.x), absf(l.z))
	return l.y < -37.5 or (l.y > -31.0 and l.y < 32.0) or (l.y < 45.0 and l.y > 0.0 and r > 7.5)

## Another floor by lift: everything the eyes and feet remember moves along.
func shift(by: Vector3) -> void:
	global_position += by; _pos0 += by; _pos1 += by; _foot += by.y; _cam_from.origin += by; camera.global_position += by

## The stairs: dark for as long as it takes to walk. at: where the eyes are afterwards, half_way is called in the dark.
func take_stairs(at: Transform3D, seconds: float, half_way := Callable()) -> void:
	if _gliding or not _playing(): return
	unfocus(); set_binoculars(false); put_light_gun()
	if seated: seated.leave(); seated = null
	_gliding = true; velocity = Vector3.ZERO
	_fade_through(func() -> void:
		_place(at); _cam_t = 1.0
		if half_way.is_valid(): half_way.call(), 0.35, seconds, 0.45, func() -> void: _gliding = false)

# ------------------------------------------------------------------ every frame
func _process(d: float) -> void:
	if not _playing(): shining = false
	_follow_composer(); _zone_sound(); _look_closer(d); _gaze(d); _camera(d); _hands(d)
	if _playing(): _aim(); _keep_turning(d)
	_overlay.update(d)

func _follow_composer() -> void:
	var c: Node = Game.main.mods.get("composer") if Game.main and "mods" in Game.main else null
	var w: bool = c != null and c.has_method("wants_mouse") and c.wants_mouse()
	if w != _composer_wants:          # on lines of their own, or the elif belongs to the inner if
		_composer_wants = w
		if _playing() and focused_panel_id == "": set_cursor_mode(w)
	elif w == false and focused_panel_id != "" and cursor_mode: cursor_mode = false

func _zone_sound() -> void:
	if _tower == null: return
	var z: StringName = _tower.zone_of(camera.global_position)
	if z != _zone: _zone = z
	if Audio.has_method("set_inside"):
		var m: float = {&"outside": 0.0, &"roof": 0.0, &"cab": 0.7, &"level8": 0.85, &"level9": 0.9}.get(z, 1.0)
		if z == &"cab" and _tower.door_open: m = lerpf(0.25, 0.6, clampf(_tower.to_local(camera.global_position).distance_to(Vector3(0, 51.5, 7.2)) / 7.0, 0.0, 1.0))
		var cur: float = Audio.get("inside") if Audio.get("inside") != null else -1.0
		if absf(cur - m) > 0.01: Audio.set_inside(move_toward(cur, m, get_process_delta_time() * 1.6))

func _cam_start(dur: float) -> void:
	_cam_from = camera.global_transform; _cam_t = 0.0; _cam_dur = dur

func _eye_transform() -> Transform3D:
	var p := _pos0.lerp(_pos1, Engine.get_physics_interpolation_fraction()) if not _gliding else global_position
	_foot = clampf(lerpf(_foot, p.y, 1.0 - exp(-get_process_delta_time() * 22.0)), p.y - 0.25, p.y + 0.25); p.y = _foot
	var b := Basis.from_euler(Vector3(pitch, yaw, 0)); var o := p + Vector3(0, _eye, 0)
	if Settings.get_v("control/head_bob") and _bob_a > 0.01:
		var a := _bob_a * (0.35 if binoculars_on else 1.0)
		o += Vector3(0, -absf(sin(_bob)) * 0.022 * a + 0.008 * a, 0) + b.x * cos(_bob) * 0.011 * a
	if shake > 0.0: var q := Time.get_ticks_msec() * 0.001; o += Vector3(sin(q * 61.0) * 0.4, sin(q * 83.0) + sin(q * 37.0) * 0.6, cos(q * 53.0) * 0.4) * 0.0011 * shake
	return Transform3D(b, o)

func _camera(d: float) -> void:
	var t := _eye_transform(); var fov := _lens()
	if focused_panel_id != "":
		var r := get_viewport().get_visible_rect().size; fov = 46.0
		t = _tower.panels[focused_panel_id].focus_transform(fov, r.x / maxf(r.y, 1.0), 0.93)
		lens = lerpf(lens, _lens_to, 1.0 - exp(-d * 14.0)) if absf(lens - _lens_to) > 0.002 else _lens_to
		if lens > 1.001:
			var at := _mouse_seen if _mouse_seen.x >= 0.0 else r * 0.5; var h := 2.0 * tan(deg_to_rad(fov) * 0.5) * t.origin.distance_to(_tower.panels[focused_panel_id].global_position); var off := (at / r - Vector2(0.5, 0.5)).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)) * Vector2(h * r.x / maxf(r.y, 1.0), h) * (1.0 - 1.0 / lens)
			t.origin += t.basis.x * off.x - t.basis.y * off.y; fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) / lens))
	elif bow and not _desk().is_empty(): t = _bow_transform(d); fov = float(_desk().fov)
	if _bino_k > 0.001:
		_noise_t += d; var amp := deg_to_rad(0.34) * lerpf(0.16, 1.0, _sway) * _bino_k * (0.7 if seated else 1.0)
		t.basis = t.basis * Basis.from_euler(Vector3(_noise.get_noise_1d(_noise_t * 0.9), _noise.get_noise_1d(_noise_t * 0.8 + 90.0), _noise.get_noise_1d(_noise_t * 0.5 + 40.0) * 0.6) * amp)
		fov = lerpf(fov, rad_to_deg(2.0 * atan(tan(deg_to_rad(28.0)) / _zoom_now)), smoothstep(0.55, 1.0, _bino_k))
	if _cam_t < 1.0:
		_cam_t = minf(1.0, _cam_t + d / _cam_dur); var k := _cam_t * _cam_t * (3.0 - 2.0 * _cam_t)
		t = _cam_from.interpolate_with(t, k); fov = lerpf(camera.fov, fov, k)
		if _cam_t >= 1.0 and focused_panel_id != "" and _mouse_seen.x >= 0.0: _focus_move.call_deferred(_mouse_seen)
	if _peek_k > 0.0:
		var e := _eye_transform(); var k := smoothstep(0.0, 1.0, _peek_k); e.basis = Basis.looking_at(_peek_at - e.origin)
		t = t.interpolate_with(e, k); fov = lerpf(fov, _peek_lens, k)
	camera.global_transform = t; camera.fov = fov

## The angle of view, upright, in degrees. The setting holds for standing and for the screens; out of the window it is a sixth narrower,
## as eyes do when they look for something: the runway and the aircraft on it come closer.
func _lens() -> float:
	var f := float(Settings.get_v("gfx/fov")); return lerpf(f, f * 0.835, smoothstep(0.0, 1.0, _out))

func _can_peek() -> bool: return not binoculars_on and (_tower == null or not _tower.closed_room(_zone)) and _looked_for() != null
## The chosen aircraft, or the next one to land.
func _looked_for() -> Aircraft:
	if Game.selected != null and Sim.aircraft.has(Game.selected): return Game.selected
	var best: Aircraft = null; var near := INF
	for a: Aircraft in Sim.aircraft:
		if a.phase != Aircraft.Phase.FINAL or not Airport.RWY.has(a.approach_runway): continue
		var m: float = a.pos.distance_to(Airport.RWY[a.approach_runway].thr)
		if m < near: near = m; best = a
	return best

func _gaze(d: float) -> void:
	_out = move_toward(_out, 1.0 if seated != null and not _gliding and focused_panel_id == "" and pitch > (-0.27 if _out > 0.5 else -0.21) else 0.0, d / 0.4)
	var a := _looked_for() if _peek and _playing() else null; _peek_k = move_toward(_peek_k, 1.0 if a != null else 0.0, d / 0.6)
	if a != null:
		var p := a.pos + Vector3(0, 3, 0); _peek_at = p if _peek_k < 0.05 or _peek_at.distance_to(p) > 1500.0 else _peek_at.lerp(p, 1.0 - exp(-d * 9.0))
		_peek_lens = clampf(rad_to_deg(2.0 * atan(110.0 / maxf(camera.global_position.distance_to(p), 1.0))), 26.0, 50.0)
	# nobody touches anything: the head turns to where the next one lands, once each time somebody sits down
	if _rest < 0.0 or seated == null or not _playing(): return
	if focused_panel_id != "" or cursor_mode or binoculars_on or _gliding or _peek or auto_move != Vector2.ZERO: _rest = -1.0 if not _gliding else _rest; return
	_rest -= d
	if _rest > 0.0: return
	var want := (-1.0 if Airport.RWY[Startup.landing()].thr.x > 0.0 else 1.0) * deg_to_rad(38.0)
	yaw = lerp_angle(yaw, want, 1.0 - exp(-d * 1.6)); pitch = lerpf(pitch, -0.10, 1.0 - exp(-d * 1.6)); _rest = 0.0 if absf(wrapf(yaw - want, -PI, PI)) > 0.01 else -1.0

func set_binoculars(b: bool) -> void:
	if b and (focused_panel_id != "" or gun_on or cursor_mode and _composer_wants or _tower != null and _tower.closed_room(_zone)): return
	if b == binoculars_on: return
	if b and cursor_mode: set_cursor_mode(false)       # one looks through them with the head, not with the pointer
	binoculars_on = b; _sway = 1.0
	if b: _zoom_now = zoom
	else:
		_bino_held = false
		if zoom_max > 12.0: zoom_max = 12.0; zoom = _zoom_was          # it was the telescope: the binoculars magnify as before
	if _tower: _tower.binoculars.visible = not b

## The brass telescope: slower to aim, but it reads a registration two miles away.
func use_telescope() -> void:
	set_binoculars(true)
	if binoculars_on: _zoom_was = zoom; zoom_max = 30.0; zoom = 20.0; _zoom_now = zoom

func _look_closer(d: float) -> void:
	_bino_k = move_toward(_bino_k, 1.0 if binoculars_on else 0.0, d * 4.0)
	_zoom_now = lerpf(_zoom_now, zoom, 1.0 - exp(-d * 9.0)); _sway = move_toward(_sway, 0.0 if _bob_a < 0.1 else 1.0, d * (0.38 if _bob_a < 0.1 else 3.0))

# ------------------------------------------------------------------ what am I looking at?
func _aim() -> void:
	var ac: Aircraft = null; var panel: PanelScreen = null; var thing: Interactable = null; var far := false; var solid := false
	var at := _pointer(); var ui := false
	if _free_pointer(): var hc := get_viewport().gui_get_hovered_control(); ui = hc != null and hc.mouse_filter != Control.MOUSE_FILTER_IGNORE
	if focused_panel_id == "" and not ui and not _gliding:
		var o := camera.project_ray_origin(at); var dir := camera.project_ray_normal(at)
		if not binoculars_on:
			var q := PhysicsRayQueryParameters3D.create(o, o + dir * 12.0, 1 | 4 | 8, [get_rid()]); var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				var dist: float = o.distance_to(hit.position); var col: Object = hit.collider; solid = true
				if col.has_meta("panel") and dist < SEE: panel = col.get_meta("panel"); _panel_px = panel.world_to_px(hit.position); far = dist > REACH
				elif col.has_meta("panel_frame") and dist < SEE: panel = col.get_meta("panel_frame"); far = true
				elif col.has_meta("interactable") and dist < 2.6: thing = col.get_meta("interactable"); if not thing.enabled: thing = null
		if not solid and not (_tower != null and _tower.closed_room(_zone)): ac = _find_aircraft(o, dir)
	elif focused_panel_id != "" and not ui and _cam_t >= 0.9 and not _looking and _panel_point(_tower.panels[focused_panel_id], at) == Vector2.INF:
		var c := _strip_hit(at); if c is Hw and c.enabled: thing = c
	if gun_on: panel = null; thing = null
	_set_hover(panel); _panel_far = far; _thing = thing
	if panel and not far: panel.set_hover(true); panel.pointer_move(_panel_px, 1 if _pressed_panel == panel else 0)
	elif panel: panel.set_hover(false)
	aim_aircraft = ac; if Game.hovered != ac: Game.hovered = ac
	prompt_text = _prompt()

## A hint is for somebody who does not know it yet: what one has done a few times is not explained any more. No menu lists what has been learnt.
const LEARNT := {"lean": 4, "look": 2}
static func hint_for(what: String) -> bool: return Settings.get_v("game/hints") and int(Settings.get_v("game/learnt").get(what, 0)) < LEARNT[what]
static func did(what: String) -> void:
	var d: Dictionary = Settings.get_v("game/learnt").duplicate(); if int(d.get(what, 0)) < LEARNT[what]: d[what] = int(d.get(what, 0)) + 1; Settings.set_v("game/learnt", d)

func _prompt() -> String:
	var k := Controls.label("use")
	if focused_panel_id != "" and not (_thing is Hw) and not binoculars_on and _tower.panels[focused_panel_id].strip != null and _tower.panels[focused_panel_id].strip.has_method("hand_words"): return _tower.panels[focused_panel_id].strip.hand_words(Controls.label("turn_left"), k)
	if focused_panel_id != "" and not (_thing is Hw) or binoculars_on: return ""
	var click := seated != null and _desk().is_empty()           # at a desk full of controls the hands reach the keys too
	if focused_panel_id != "" and _dial() == null: return "Click   %s" % _thing.prompt
	if gun_on: return ""
	if _dial() != null:
		var s := _dial().sides(); var l: String = "" if s[0] == "" else "%s ‹ %s" % ["Click left" if click else Controls.label("turn_left"), s[0]]; var r: String = "" if s[1] == "" else "%s › %s" % [s[1], "Click right" if click else k]
		return ("%s        %s        %s" % [l, _thing.prompt, r]).strip_edges()
	if seated:
		if _thing: return "Click   %s" % _thing.prompt
		if _panel and hint_for("lean"): return ("Click   %s" if _panel_far else "Double-click   Lean in: %s") % _panel.title
		return "" if bow else ("" if _desk().is_empty() else "%s   Look down at the desk      " % Controls.label("desk_view")) + "W A S D   Roll the chair      %s   Get up" % k if Time.get_ticks_msec() * 0.001 - _sat_at < 8.0 else ""
	if _thing: return "%s   %s" % [k, _thing.prompt]
	if _panel and hint_for("lean"): return "%s   %s" % [k, _panel.title]
	return ""

## The aircraft nearest to the line of sight: a direct hit on its body first, then a generous angle around it.
func _find_aircraft(o: Vector3, dir: Vector3) -> Aircraft:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + dir * 25000.0, 16))
	if not hit.is_empty() and hit.collider.has_meta("aircraft"): return hit.collider.get_meta("aircraft")
	var best: Aircraft = null; var bs := 1.0; var lim := PICK_DEG / (lerpf(1.0, _zoom_now, _bino_k)); var see: float = (Sim.wx.vis_sm * 1609.0 if Sim.wx else 16000.0) * 1.3
	for ac in Sim.aircraft:
		if ac.phase == Aircraft.Phase.ARRIVED: continue
		var p: Dictionary = ac.perf(); var v := ac.pos + Vector3(0, p.height * 0.4, 0) - o; var dist := v.length()
		if dist > see or dist < 1.0: continue
		var a := rad_to_deg(dir.angle_to(v)); var size := rad_to_deg(atan(p.len * 0.45 / dist))
		var score := a / maxf(lim, size)
		if score < bs: bs = score; best = ac
	return best

# ------------------------------------------------------------------ things in the hand
func take_light_gun() -> void:
	if gun_on or _gun == null: return
	set_binoculars(false); gun_on = true; _gun.take(); Bus.toast.emit("Signal lamp: hold the left button to shine, wheel or 1-6 to choose, %s to put it back" % Controls.label("put_down"), "info")

func put_light_gun() -> void:
	if not gun_on: return
	gun_on = false; shining = false; _gun.put_back()

func drink_coffee() -> void:
	if _mug_t >= 0.0 or _tower == null: return
	_mug_t = 0.0; var m: Node3D = _tower.parts.mug; m.reparent(camera, false); m.visible = false
	_tower.sound("coffee", camera.global_position - Vector3(0, 0.5, 0))

func crash_phone() -> void:
	if _phone_t >= 0.0 or _tower == null: return
	_phone_t = 0.0; Audio.play_ui("click")
	var em: Aircraft = null
	for ac in Sim.aircraft: if ac.emergency != "" and ac.emergency != "radio": em = ac
	Bus.toast.emit("Rescue and Fire: " + (Sim.alert_rescue(em) if em else "line check loud and clear, standing by."), "good" if em else "info")

func _hands(d: float) -> void:
	if _tower == null: return
	if _mug_t >= 0.0:
		_mug_t += d; var m: Node3D = _tower.parts.mug; var t := _mug_t; m.visible = t > 1.4
		var up := smoothstep(1.4, 2.0, t) * (1.0 - smoothstep(7.6, 8.2, t)); var sip := smoothstep(2.6, 3.1, t) * (1.0 - smoothstep(3.9, 4.4, t)) + smoothstep(5.4, 5.9, t) * (1.0 - smoothstep(6.6, 7.1, t))
		m.position = Vector3(0.19, -0.40, -0.42).lerp(Vector3(0.17, -0.215, -0.40), up).lerp(Vector3(0.035, -0.150, -0.235), sip) + Vector3(0, -absf(sin(_bob)) * 0.006 * _bob_a, 0); m.rotation = Vector3(0.0, -0.5, 0.0).lerp(Vector3(0.85, -0.2, 0.0), sip)
		for mi in m.find_children("*", "MeshInstance3D", true, false): mi.set_instance_shader_parameter("level", Vector3(0.5, 0.3, 0.2))
		if t > 8.3: _mug_t = -1.0; m.visible = false; Bus.toast.emit("Good coffee. The next hour looks easier already.", "good")
	if _phone_t >= 0.0:
		_phone_t += d; var h: Node3D = _tower.parts.handset; var home: Transform3D = _tower.global_transform * (h.get_meta("home") as Transform3D); var k := smoothstep(0.0, 0.5, _phone_t) * (1.0 - smoothstep(3.2, 3.8, _phone_t))
		var ear := camera.global_transform * Transform3D(Basis.from_euler(Vector3(0.2, 1.25, 1.35)), Vector3(-0.17, -0.10, -0.24)); h.global_transform = home.interpolate_with(ear, k)
		if _phone_t > 3.9: _phone_t = -1.0; h.transform = h.get_meta("home")
	# standing at a console plugs the player in there
	if _playing() and Engine.get_process_frames() % 20 == 0 and focused_panel_id == "":
		for p in Airport.POSITIONS:
			if Game.is_player(p) and _tower.seat_transform(p).origin.distance_to(camera.global_position) < 1.0: Game.set_active_position(p)
