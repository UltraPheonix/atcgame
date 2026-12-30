extends "res://tests/hands_walk_test.gd"
## The catwalk door and the things one takes along: torch, signal lamp, coffee, crash phone. Each one twice, and everything goes back to its place.
func _init() -> void: parts = ["catwalk", "in_hand"]

func _catwalk() -> void:
	await fresh(); var d: Interactable = t._door_touch if "_door_touch" in t else null
	p._place(Transform3D(Basis(Vector3.UP, PI), t.to_global(Vector3(0.0, 51.68, 6.4)))); await frames(4); check(p._thing != null and p._thing.has_meta("door"), "the door is not under the crosshair"); key(KEY_E, true); key(KEY_E, false); await secs(0.9)
	check(t.door_open, "E does not open the catwalk door"); p.yaw = PI; p.auto_move = Vector2(0, 1); await ticks(28); p.auto_move = Vector2.ZERO; var z: float = t.to_local(p.global_position).z; print("    in the door at z %.2f" % z); await secs(7.0); check(t.door_open, "the door shuts on somebody who stands in it (z %.2f)" % z)
	p.auto_move = Vector2(0, 1); await ticks(40); p.auto_move = Vector2.ZERO; check(t.zone_of(p.global_position + Vector3.UP) == &"outside", "not outside: %s" % t.to_local(p.global_position))
	for i in 3: p.yaw = PI * 0.5; p.auto_move = Vector2(0, 1); await ticks(60)
	p.auto_move = Vector2.ZERO; await secs(7.0); check(not t.door_open and not t._door_shape.disabled, "the catwalk door does not shut by itself")
	p._place(Transform3D(Basis.IDENTITY, t.to_global(Vector3(0.0, 51.68, 8.05)))); await frames(4); check(p._thing != null and p._thing.has_meta("door"), "from outside the door cannot be reached"); key(KEY_E, true); key(KEY_E, false); await secs(0.9); p.yaw = 0.0; p.auto_move = Vector2(0, 1); await ticks(80); p.auto_move = Vector2.ZERO
	check(t.zone_of(p.global_position + Vector3.UP) == &"cab", "locked out on the catwalk: %s" % t.to_local(p.global_position)); if d != null: pass

func _in_hand() -> void:
	await fresh(); var torch: RoomPart = room.parts.torch
	for n in 2:
		check(await face(torch), "the torch cannot be seen"); key(KEY_E, true); key(KEY_E, false); await frames(3); check(torch.taken and torch.beam.visible, "round %d: the torch is not taken" % n)
		p.go_to_position(&"TWR"); await secs(1.4); p.sit(t.chairs[&"TWR"]); await secs(1.0); p.stand_up(); await secs(0.8); check(torch.taken, "sitting down takes the torch away")
		check(await face(torch), "the empty hook cannot be seen"); check("Hang" in torch.prompt, "the hook says \"%s\"" % torch.prompt); key(KEY_E, true); key(KEY_E, false); await frames(3); check(not torch.taken and not torch.beam.visible, "round %d: the torch does not go back" % n)
	p.go_to_position(&"TWR"); await secs(1.4)
	for n in 2:
		p.take_light_gun(); await secs(0.5); check(p.gun_on, "no signal lamp"); button(MOUSE_BUTTON_LEFT, true); check(p.shining, "the lamp does not shine"); Game.set_paused(true); button(MOUSE_BUTTON_LEFT, false); Game.set_paused(false); await frames(2); check(not p.shining, "the lamp shines on after a pause")
		key(KEY_Q, true); key(KEY_Q, false); await secs(0.7); check(not p.gun_on and t.light_gun.transform.is_equal_approx(t.light_gun.get_meta("home")), "Q does not put the signal lamp back")
	for n in 2:
		p.drink_coffee(); p.crash_phone(); await secs(1.6); check(t.parts.mug.visible, "no mug in round %d" % n); await secs(7.2); check(not t.parts.mug.visible and p._mug_t < 0.0 and p._phone_t < 0.0, "mug or phone stay in the hand"); check(t.parts.handset.transform.is_equal_approx(t.parts.handset.get_meta("home")), "the crash phone is not on its hook")
