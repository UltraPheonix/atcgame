extends RefCounted
## What hands do in the tower besides the proper work: a menu that opens while a button is held, another window in front, a second shift, a thing used twice,
## electricity that goes away, a door that shuts on somebody. Real events and real physics; nothing is called that a player cannot do.
var f := []
var tree: SceneTree
var main: Node3D
var p: Node3D
var t: Node3D
var s: Node3D
var room: Node3D
var toasts := []

func check(ok: bool, what: String) -> void: if not ok: f.append(what)
func frames(n: int) -> void: for i in n: await tree.process_frame
func ticks(n: int) -> void: for i in n: await tree.physics_frame
func secs(x: float) -> void: await tree.create_timer(x).timeout

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e); Input.flush_buffered_events()
func button(b: MouseButton, down: bool, at := Vector2(-1, -1)) -> void:
	var v := p.get_viewport(); var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = at if at.x >= 0.0 else v.get_visible_rect().size * 0.5; e.global_position = e.position; e.factor = 1.0; v.push_input(e, true)
func motion(by: Vector2) -> void:
	var v := p.get_viewport(); var e := InputEventMouseMotion.new(); e.position = v.get_visible_rect().size * 0.5; e.global_position = e.position; e.relative = by; e.screen_relative = by; v.push_input(e, true)
func wheel(up: bool) -> void: for d in [true, false]: button(MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, d)

func hw(id: String) -> Hw: return s.boards.controls[id] if s.boards.controls.has(id) else room.controls[id]

## Stands in front of a thing and looks at it, for as many frames as the game needs to notice.
func face(n: Node3D) -> bool:
	var at := n.global_position
	for c in n.get_children(): if c is CollisionShape3D: at = c.global_position
	var cap := CapsuleShape3D.new(); cap.radius = 0.28; cap.height = 1.75
	var l: Vector3 = t.to_local(at); var fl := 45.5 if l.y < 49.3 else 50.0
	for r in [0.7, 0.55, 0.85, 1.0, 1.2, 1.5]:
		for k in 24:
			var a := TAU * k / 24.0; var g: Vector3 = t.to_global(Vector3(l.x + cos(a) * r, fl, l.z + sin(a) * r))
			var q := PhysicsShapeQueryParameters3D.new(); q.shape = cap; q.transform = Transform3D(Basis.IDENTITY, g + Vector3(0, 0.95, 0)); q.collision_mask = 1 | 32; q.exclude = [p.get_rid()]
			if not t.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(): continue
			p._place(Transform3D(Basis.IDENTITY, g + Vector3(0, 1.68, 0)).looking_at(at, Vector3.UP)); await frames(3)
			if p._thing == n: return true
	return false

func fresh(cfg := {}) -> void:
	var c := {"seed": 3, "events": false, "traffic": 0.2, "dynamic_weather": false}; c.merge(cfg, true); Game.start_shift(c); s.trouble.enabled = false; await frames(4); toasts.clear()

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	main = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Bus.toast.connect(func(x, _k): toasts.append(x))
	await frames(6); p = Game.player; t = Game.tower; s = main.mods.systems; room = s.room
	for part in ["pause", "focus", "click", "again", "washer", "words", "power_gone", "glass", "door", "seat"]:
		var was := f.size(); await call("_" + part); print("  %-12s %s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was)])
	Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame
	return f

# ------------------------------------------------------------------ the menu opens in the middle of something
func _pause() -> void:
	await fresh(); var h := hw("squelch"); check(await face(h), "cannot stand before the squelch knob"); var v: Variant = h.value
	Game.set_paused(true); await frames(3); for i in 4: wheel(true)
	check(Hw.same(h.value, v), "the wheel turns a dial behind the pause menu: %s -> %s" % [v, h.value])
	button(MOUSE_BUTTON_LEFT, true); await frames(2); motion(Vector2(120, 0)); button(MOUSE_BUTTON_LEFT, false); check(Hw.same(h.value, v), "the mouse turns a knob behind the pause menu"); Game.set_paused(false); await frames(3)
	# E held on a dial
	v = h.value; key(KEY_E, true); await frames(2); check(not Hw.same(h.value, v), "E does not turn the knob"); Game.set_paused(true); await frames(3); v = h.value; key(KEY_E, false); await secs(0.8); Game.set_paused(false); await secs(0.8); check(Hw.same(h.value, v), "the knob runs on by itself after a pause"); h.set_value(4)
	# binoculars held with the right button
	button(MOUSE_BUTTON_RIGHT, true); await frames(2); check(not p.binoculars_on, "binoculars downstairs"); button(MOUSE_BUTTON_RIGHT, false)
	p.go_to_position(&"TWR"); await secs(1.4); button(MOUSE_BUTTON_RIGHT, true); await frames(2); check(p.binoculars_on, "no binoculars"); Game.set_paused(true); await frames(2); button(MOUSE_BUTTON_RIGHT, false); Game.set_paused(false); await frames(2)
	check(not p.binoculars_on, "after a pause the binoculars stay up although nobody holds the button"); p.set_binoculars(false)
	key(KEY_B, true); key(KEY_B, false); Game.set_paused(true); await frames(2); Game.set_paused(false); await frames(2); check(p.binoculars_on, "a pause takes the binoculars away that B had raised"); p.set_binoculars(false)
	# looking round with the free pointer
	p.set_cursor_mode(true); button(MOUSE_BUTTON_RIGHT, true); check(p._looking, "right button does not look round"); Game.set_paused(true); await frames(2); button(MOUSE_BUTTON_RIGHT, false); Game.set_paused(false); await frames(2)
	check(not p._looking, "after a pause the view still follows the mouse although nobody holds the button"); p._looking = false; p.set_cursor_mode(false)
	# a screen under the finger
	var pn: PanelScreen = t.panels.strips_twr; p.focus_panel("strips_twr"); await secs(0.6); button(MOUSE_BUTTON_LEFT, true); check(p._pressed_panel == pn, "the screen is not pressed"); Game.set_paused(true); await frames(2); button(MOUSE_BUTTON_LEFT, false); Game.set_paused(false); await frames(2)
	check(p._pressed_panel == null, "after a pause the screen is still pressed"); p._release_panel(); p.unfocus(); await secs(0.5)
	# walking
	var at := p.global_position; key(KEY_S, true); await ticks(20); check(p.global_position.distance_to(at) > 0.1, "S does not walk"); Game.set_paused(true); await ticks(4); at = p.global_position; await ticks(20); check(p.global_position.distance_to(at) < 0.02, "walks in the pause"); key(KEY_S, false); Game.set_paused(false); await ticks(20); check(p.global_position.distance_to(at) < 0.1, "walks on after the pause")

# ------------------------------------------------------------------ another window comes to the front
func _focus() -> void:
	await fresh(); p.go_to_position(&"TWR"); await secs(1.4)
	button(MOUSE_BUTTON_RIGHT, true); await frames(2); check(p.binoculars_on, "no binoculars"); main.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); await frames(2); check(not p.binoculars_on, "binoculars stay up when another window takes the right button"); p.set_binoculars(false); main.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var h: Hw = room.controls.srv_radar_b; var on: bool = s.b.server_switch.radar_b; HwHub._held = h; h.pressed = true; h._long = false; h._down_t = 0.2; h._auto = 0.0; HwHub._me.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); check(s.b.server_switch.radar_b == on and not h.pressed, "another window in front switches a computer off whose button was held")
	on = s.b.server_switch.radar_b; HwHub._held = h; h.pressed = true; h._long = false; h._down_t = 0.2; h._auto = 0.0; Game.set_paused(true); await frames(2); button(MOUSE_BUTTON_LEFT, false); await frames(1); Game.set_paused(false); await frames(2); check(s.b.server_switch.radar_b == on and not h.pressed and HwHub._held == null, "the pause menu switches a computer off whose button was held")

# ------------------------------------------------------------------ a finger is never quite still
func _click() -> void:
	await fresh(); var h := hw("squelch"); check(await face(h), "cannot stand before the squelch knob"); var v := float(h.value)
	button(MOUSE_BUTTON_LEFT, true); await frames(1); motion(Vector2(1, 0)); motion(Vector2(0, 1)); button(MOUSE_BUTTON_LEFT, false); await frames(1)
	check(absf(float(h.value) - v) > 0.01, "a click on a knob does nothing when the mouse moved by a hair")
	v = float(h.value); button(MOUSE_BUTTON_LEFT, true); await frames(1); motion(Vector2(-1, 0)); await secs(1.0); button(MOUSE_BUTTON_LEFT, false); await frames(1); check(absf(float(h.value) - v) >= h._step * 1.5, "a held knob does not run on when the mouse moved by a hair")
	h.set_value(4.0); v = float(h.value); button(MOUSE_BUTTON_LEFT, true); await frames(1); for i in 12: motion(Vector2(10, 0))
	button(MOUSE_BUTTON_LEFT, false); await frames(1); check(float(h.value) > v + h._step, "a knob cannot be turned by moving the mouse"); u_set(h, 4.0)
func u_set(h: Hw, v: Variant) -> void: h.set_value(v); if h._write.is_valid(): h._write.call(v)

# ------------------------------------------------------------------ the second shift
func _again() -> void:
	await fresh(); for id in ["tap", "microwave", "music"]: room.things[id].use(p)
	room.push("washer"); room.set_kettle(true); await frames(4); check(room.fx._water.visible and room.fx.wave > 0.0, "tap or microwave do not work")
	room.parts.torch.use(p); await fresh()
	check(not room.fx._water.visible, "second shift: water runs from a shut tap"); check(room.fx.wave <= 0.0, "second shift: the microwave still turns"); check(not room.fx._spray.any(func(q): return q.emitting), "second shift: the washer sprays for ever")
	check(not room.parts.torch.taken, "second shift: the torch is still in the hand")
	for id in ["tap", "microwave", "music"]: check(not room.state[id], "%s is on" % id)

func _washer() -> void:
	await fresh(); s.b.set_knob("wipers", 1); room.push("washer"); await secs(8.2); check(int(s.b.knobs.wipers) == 1, "the washer switches off the wipers that somebody had set to slow")
	s.b.set_knob("wipers", 0); room.push("washer"); await secs(8.2); check(int(s.b.knobs.wipers) == 0, "the wipers do not stop after the washer")

func _words() -> void:
	await fresh()
	for id in ["tap", "microwave", "music"]:
		var w: Array = SystemPlaces.THINGS[id].words; var th: Interactable = room.things[id]; await secs(0.25); check(th.prompt == w[0], "%s says \"%s\" while it is off" % [id, th.prompt]); th.use(p); await secs(0.25); check(th.prompt == w[1], "%s says \"%s\" while it is on" % [id, th.prompt]); th.use(p); await secs(0.25); check(th.prompt == w[0], "%s says \"%s\" after it was switched off" % [id, th.prompt])
	var d: Interactable = null
	for n in t.parts.door.get_children(): if n is Interactable: d = n
	t.open_door(true); await secs(0.6); check(not d.prompt.begins_with("Open"), "the open catwalk door says \"%s\"" % d.prompt); t.open_door(false); await secs(0.3); check(d.prompt.begins_with("Open"), "the shut catwalk door says \"%s\"" % d.prompt)

func _power_gone() -> void:
	await fresh(); room.things.microwave.use(p); room.things.music.use(p); s.b.set_breaker("sockets", false); await secs(0.4)
	check(not room.state.microwave and room.things.microwave.prompt == SystemPlaces.THINGS.microwave.words[0], "microwave without electricity: %s, \"%s\"" % [room.state.microwave, room.things.microwave.prompt])
	toasts.clear(); room.things.microwave.use(p); room.things.music.use(p); check(not room.state.microwave, "the microwave starts without electricity"); print("    radio without electricity: state %s, %s" % [room.state.music, toasts]); s.b.set_breaker("sockets", true)

# ------------------------------------------------------------------ glasses
func _glass() -> void:
	await fresh(); p.go_to_position(&"TWR"); await secs(1.4)
	p.set_cursor_mode(true); key(KEY_B, true); key(KEY_B, false); await frames(1); check(p.binoculars_on, "B does nothing while the pointer is free"); p.set_binoculars(false); p.set_cursor_mode(true); p.use_telescope(); check(p.binoculars_on, "the telescope does nothing while the pointer is free"); p.set_binoculars(false); p.set_cursor_mode(false)
	var z: float = p.zoom; p.use_telescope(); check(p.binoculars_on and p.zoom > 12.0, "no telescope"); p.set_binoculars(false); print("    zoom %s, after the telescope %s" % [z, p.zoom]); p.set_binoculars(true); check(p.zoom <= p.zoom_max, "the binoculars reach too far"); check(is_equal_approx(p.zoom, z), "after the telescope the binoculars magnify %.0f times instead of %.0f" % [p.zoom, z]); p.set_binoculars(false)

# ------------------------------------------------------------------ doors
func _door() -> void:
	await fresh(); var d: RoomPart = room.parts.door; var at: Vector3 = room.to_global(Vector3(4.45, 45.5 + 1.68, 2.87))
	d.open(true); await secs(1.0); p._place(Transform3D(Basis(Vector3.UP, PI), at)); await ticks(5); d.open(false); await secs(1.2)
	var was := p.global_position; key(KEY_W, true); await ticks(60); key(KEY_W, false); await ticks(10); var m1 := p.global_position.distance_to(was); was = p.global_position; key(KEY_S, true); await ticks(90); key(KEY_S, false); await ticks(10); var m2 := p.global_position.distance_to(was)
	print("    in the shut door: %.2f m forward, %.2f m back, layer %d" % [m1, m2, d.collision_layer]); check(m1 > 0.3 or m2 > 0.3, "stuck in the door of the equipment room"); d.open(true); await secs(0.8)

func _seat() -> void:
	await fresh(); p.go_to_position(&"TWR"); await secs(1.4); var c: TowerChair = t.chairs[&"TWR"]; p.sit(c); await secs(1.2); check(p.seated == c, "not sitting")
	key(KEY_4, true); key(KEY_4, false); await frames(2); key(KEY_3, true); key(KEY_3, false); await secs(2.0); check(p.seated == null and t.to_local(p.global_position).y > 49.5, "4 and then 3 at once ends at %s" % t.to_local(p.global_position)); check(p._overlay.black < 0.01, "the picture stays dark")
	p.focus_panel("radar_app"); await secs(0.6); check(p.focused_panel_id == "radar_app", "no focus"); p.unfocus(); await secs(0.5)
