extends RefCounted
## The equipment room and all switch panels (systems/room/): does every switch have its place, can a person stand in front of it, and does it really do something?
var f := []
func ok(c: bool, t: String) -> void: if not c: f.append(t)

const TALL := 1.78
const WIDE := 0.30
const EYE := 1.68

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	Game.reset_lighting(); var b := Building.new(); for i in 100: b.step(0.1)
	var room := SystemRoom.new().setup(b); tree.root.add_child(room); await tree.process_frame; await tree.process_frame
	_complete(b); _overlap(room); _reach(); _way_in(); _expressions(room); _hands(room, b); _breakers(room, b); _alarms(room, b); _servers(room, b); _lights(room); await _everyday(room, b, tree); await _doors(room, tree)
	# a new shift brings a new building: everything must look at that one
	var n := Building.new(); n.set_breaker("lift", false); room.use_building(n); ok(room.controls.brk_lift.value == "off", "switches still look at the old building"); b.set_breaker("beacon", false); _look(room.controls.brk_beacon); ok(room.controls.brk_beacon.value == "on", "an old building still moves the switches")
	room.queue_free(); await tree.process_frame; Game.reset_lighting()
	return f

# ------------------------------------------------------------------ is everything there
func _complete(b: Building) -> void:
	var all := ""
	for id in SystemPlaces.CONTROLS: all += "%s;%s\n" % [SystemPlaces.CONTROLS[id].set, SystemPlaces.CONTROLS[id].get("hold", "")]
	# server hall, telecom and plant hall have their own table; five breakers and generator 2 sit on power board 2 in the radar room (tower/interior)
	for id in MachinePlaces.CONTROLS: all += "%s;%s\n" % [MachinePlaces.CONTROLS[id].set, MachinePlaces.CONTROLS[id].get("hold", "")]
	var board2 := FileAccess.get_file_as_string("res://tower/interior/interior.gd")
	for c in b.breakers: ok(all.contains("set_breaker(\"%s\"" % c) or (c in ["rack_c", "desk_ramp", "desk_ops", "big_screens", "deck_lights", "desk_boss"] and board2.contains("\"%s\"" % c)), "no breaker for " + c)
	for s in b.server_switch: ok(all.contains("set_server(\"%s\"" % s) and all.contains("restart_server(\"%s\")" % s), "no power button for " + s)
	for p in b.radio_sel: ok(all.contains("set_radio(\"%s\"" % p), "no radio switch for " + p)
	for k in b.knobs: ok(all.contains("set_knob(\"%s\"" % k), "no knob for " + k)
	for s in ["set_main_breaker(", "set_transfer(", "set_gen_mode(", "reset_gen()", "set_ups(", "press_lamp_test()", "acknowledge()", "room.reset_part(\"radio_main\")", "room.reset_part(\"radio_stby\")", "room.reset_part(\"cooling\")", "room.set_crash(", "room.set_fire(", "room.set_all_full(", "room.push(\"washer\")", "room.move_shades(1)", "room.move_shades(0)", "room.move_shades(-1)"]: ok(all.contains(s), "nothing calls " + s)
	# every alarm the simulation can raise has a window
	var has := []; for w in SystemPlaces.ALARM_WINDOWS: has.append_array(SystemPlaces.ALARM_WINDOWS[w].alarms); ok(SystemPlaces.LAMPS.has("alarm_" + w), "no window " + w)
	var re := RegEx.create_from_string("_alarm\\(\"(\\w+)\""); var src := FileAccess.get_file_as_string("res://systems/building.gd"); var n := 0
	for m in re.search_all(src): n += 1; ok(m.get_string(1) in has, "alarm without a window: " + m.get_string(1))
	for x in ["lines", "transformer", "fuel_store", "strings", "chillers", "water", "fibre", "cards", "transmitters", "aerials", "radar_drive", "radar_tx", "smoke", "fire_pump", "doors", "cams", "masts", "cloud"]: ok(x in has, "machine without a window: " + x)
	ok(n >= 12, "found only %d alarms in building.gd" % n); ok("fire" in has and "door" in has, "no window for fire or door"); ok(SystemPlaces.ALARM_WINDOWS.size() == 16, "%d alarm windows" % SystemPlaces.ALARM_WINDOWS.size())
	for id in SystemPlaces.PANELS: if not id in ["room_switch", "music", "tap", "microwave"]: ok(ResourceLoader.exists("res://assets/plant/%s.glb" % id), "no model for " + id)

# ------------------------------------------------------------------ geometry
static func _box(at: Transform3D, size: Vector3, mid := Vector3.ZERO) -> Array: return [at * mid, at.basis.orthonormalized(), size * 0.5]
## Do two turned boxes touch (separating axes)?
static func _touch(a: Array, b: Array) -> bool:
	var d: Vector3 = b[0] - a[0]; var axes := []
	for i in 3: axes.append(a[1][i]); axes.append(b[1][i])
	for i in 3: for j in 3: var c: Vector3 = (a[1][i] as Vector3).cross(b[1][j]); if c.length() > 0.01: axes.append(c.normalized())
	for x: Vector3 in axes:
		var r := 0.0
		for i in 3: r += absf(x.dot(a[1][i])) * a[2][i] + absf(x.dot(b[1][i])) * b[2][i]
		if absf(x.dot(d)) >= r: return false
	return true

func _overlap(room: SystemRoom) -> void:
	var boxes := {}
	for id in room.controls: var h: Hw = room.controls[id]; boxes[id] = _box(SystemPlaces.xf(SystemPlaces.CONTROLS[id].at), Vector3(h.size.x, h.size.y, 0.03), Vector3(0, 0, 0.016))
	for id in room.lamps: var l: HwLamp = room.lamps[id]; boxes[id + " (lamp)"] = _box(SystemPlaces.xf(SystemPlaces.LAMPS[id].at), Vector3(l.size.x, l.size.y, 0.02), Vector3(0, 0, 0.011))
	for id in room.things: if SystemPlaces.THINGS[id].kind != "logbook": var s: Array = SystemPlaces.THINGS[id].size; boxes[id + " (touch)"] = _box(SystemPlaces.xf(SystemPlaces.THINGS[id].at), Vector3(s[0], s[1], s[2]))
	var names := boxes.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Array = boxes[names[i]]; var c: Array = boxes[names[j]]
			if (a[0] as Vector3).distance_to(c[0]) < 0.7 and _touch(a, c): f.append("%s and %s overlap" % [names[i], names[j]])
		for p in TowerLayout.PANELS:
			if not PanelRegistry.P.has(p): continue
			var z: Vector2 = PanelRegistry.P[p].size; if _touch(boxes[names[i]], _box(SystemPlaces.xf(TowerLayout.PANELS[p]), Vector3(z.x, z.y, 0.02))): f.append("%s lies on the screen %s" % [names[i], p])

## The solid boxes after the openings of CUTS have been made in the tower: [size, transform, panel]
static func solids() -> Array:
	var out := SystemPlaces.BOXES.map(func(q: Array) -> Array: return [Vector3(q[0][0], q[0][1], q[0][2]), SystemPlaces.xf(q[1]), q[2]])
	for q in TowerLayout.BOXES:
		var s := Vector3(q[1][0], q[1][1], q[1][2]); var t := SystemPlaces.xf(q[2])
		if q[0] == "glass" or (s.x > 7.3 and absf(t.origin.z - 2.87) < 0.05 and t.origin.y < 48.0) or (s.x > 12.0 and absf(t.origin.z - 4.1) < 0.05 and t.origin.y < 48.0): continue
		out.append([s, t, ""])
	for q in SystemPlaces.TOWER_BOXES: out.append([Vector3(q[0][0], q[0][1], q[0][2]), Transform3D(Basis.IDENTITY, Vector3(q[1][0], q[1][1], q[1][2])), ""])
	return out

static func _free(p: Vector3, all: Array) -> bool:
	var me := _box(Transform3D(Basis.IDENTITY, p), Vector3(WIDE * 1.8, TALL - 0.12, WIDE * 1.8), Vector3(0, TALL * 0.5 + 0.06, 0))
	for q in all:
		if not _touch(me, _box(q[1], q[0])): continue
		var t: Transform3D = q[1]; if t.basis.y.y < 0.99: return false
		var l := t.affine_inverse() * p; var h: Vector3 = q[0] * 0.5; if Vector2(maxf(absf(l.x) - h.x, 0.0), maxf(absf(l.z) - h.z, 0.0)).length() < WIDE * 0.93: return false      # he is round
	return true

## Does something solid stand between the eye and the switch?
static func _sees(eye: Vector3, at: Vector3, panel: String, all: Array) -> bool:
	for q in all:
		if q[2] == panel: continue
		var t: Transform3D = q[1]; var h: Vector3 = q[0] * 0.5; var a := t.affine_inverse() * eye; var e := t.affine_inverse() * at
		if AABB(-h, h * 2.0).intersects_segment(a, a.lerp(e, 0.97)): return false
	return true

func _reach() -> void:
	var all := solids(); var tall := {}
	for id in SystemPlaces.CONTROLS:
		var d: Dictionary = SystemPlaces.CONTROLS[id]; var t := SystemPlaces.xf(d.at); var y: float = t.origin.y - d.floor
		ok(y >= 0.4 and y <= 2.1, "%s is %.2f m above the floor" % [id, y]); _stand(id, t, d, all, 1.35)
	for id in SystemPlaces.THINGS: var d: Dictionary = SystemPlaces.THINGS[id]; var t := SystemPlaces.xf(d.at); ok(t.origin.y - d.floor >= 0.4 and t.origin.y - d.floor <= 2.1, "%s is %.2f m above the floor" % [id, t.origin.y - d.floor]); _stand(id, t, d, all, 1.35, d.kind == "logbook")
	for id in SystemPlaces.LAMPS: var d: Dictionary = SystemPlaces.LAMPS[id]; if not id.begins_with("smoke"): _stand(id, SystemPlaces.xf(d.at), d, all, 1.6)

func _stand(id: String, t: Transform3D, d: Dictionary, all: Array, far: float, flat := false) -> void:
	var n := t.basis.z if not flat else t.basis.z; n.y = 0.0
	if n.length() < 0.2: n = t.basis.y * Vector3(1, 0, 1) * -1.0
	n = n.normalized(); var side := Vector3(n.z, 0, -n.x); var why := "nowhere to stand"
	for k in [0.55, 0.45, 0.65, 0.75, 0.38, 0.9, 1.05, 1.2, far]:
		for s in [0.0, 0.12, -0.12, 0.25, -0.25, 0.4, -0.4]:
			var p: Vector3 = Vector3(t.origin.x, d.floor, t.origin.z) + n * k + side * s
			if not _free(p, all): continue
			why = "something is in the way"
			if _sees(p + Vector3(0, EYE, 0), t.origin + t.basis.z * 0.02, d.panel, all): return
	f.append("%s: %s" % [id, why])

## From the radar room through the new door to every machine without bumping into anything.
func _way_in() -> void:
	var all := solids(); var way := [Vector3(4.45, 45.5, 2.2), Vector3(4.45, 45.5, 3.5), Vector3(3.5, 45.5, 4.75), Vector3(2.4, 45.5, 5.25), Vector3(1.2, 45.5, 5.25), Vector3(0.0, 45.5, 5.25), Vector3(-1.2, 45.5, 5.2)]
	for i in way.size() - 1:
		for k in 21: var p: Vector3 = way[i].lerp(way[i + 1], k / 20.0); if not _free(p, all): f.append("the way in is blocked at %.2f, %.2f" % [p.x, p.z]); break
	for c in SystemPlaces.CUTS: ok(c[1].size() == 3 and c[2].size() == 3, "bad cut")

# ------------------------------------------------------------------ the table's expressions
func _expressions(room: SystemRoom) -> void:
	for id in SystemPlaces.CONTROLS:
		var d: Dictionary = SystemPlaces.CONTROLS[id]
		for k in ["get", "lit", "say"]:
			if d.get(k, "") == "": continue
			var c := room.expression(d[k]); ok(c.is_valid(), "%s.%s does not parse: %s" % [id, k, d[k]]); if c.is_valid(): ok(c.call(null) != null, "%s.%s gives nothing: %s" % [id, k, d[k]])
		ok(room.controls[id].describe().length() > 6, "%s says nothing about itself" % id); ok(room.controls[id].prompt.length() < 130, "%s talks too much: %s" % [id, room.controls[id].prompt])
	for id in SystemPlaces.LAMPS:
		var d: Dictionary = SystemPlaces.LAMPS[id]
		for k in ["get", "tell"]:
			if d.get(k, "") == "": continue
			var c := room.expression(d[k]); ok(c.is_valid(), "%s.%s does not parse: %s" % [id, k, d[k]]); if c.is_valid(): ok(c.call(null) != null, "%s.%s gives nothing: %s" % [id, k, d[k]])

## Every switch with a value is moved by hand; the simulation must follow, and moving it back must restore it.
func _hands(room: SystemRoom, _b: Building) -> void:
	for id in SystemPlaces.CONTROLS:
		var d: Dictionary = SystemPlaces.CONTROLS[id]; var h: Hw = room.controls[id]
		if d.get == "" or d.kind in ["button", "button_latch"] and id.begins_with("srv_"): continue
		var read := room.expression(d.get); var was: Variant = read.call(null)
		if h.kind == "toggle_guard": h.use(null)
		if h.kind == "knob": h.scroll(true)
		else: _press(h)
		var now: Variant = read.call(null); ok(not Hw.same(now, was), "%s moves but nothing changes (%s)" % [id, was])
		for i in 8:
			if Hw.same(read.call(null), was): break
			if h.kind == "knob": h.scroll(false)
			elif h.kind in ["rotary", "key"]: h.scroll(false)
			else: _press(h)
		ok(Hw.same(read.call(null), was), "%s does not go back to %s, is %s" % [id, was, read.call(null)]); h.poll()

## A short press; the test does not wait for the finger and the spring.
static func _press(h: Hw) -> void: h.use(null); h.release(); h._grace = 0.0
static func _look(h: Hw) -> void: h._grace = 0.0; h.poll()

func _breakers(room: SystemRoom, b: Building) -> void:
	var h: Hw = room.controls.brk_lights_n; b.trip("lights_n"); _look(h); ok(h.value == "tripped", "a tripped breaker does not show it"); h.use(null); ok(b.breakers.lights_n == "off", "a tripped breaker must go off first: " + b.breakers.lights_n); h.use(null); ok(b.breakers.lights_n == "on", "breaker does not go on again")
	b.fail_mains(); for i in 5: b.step(0.1)
	room.controls.gen_key.poll(); ok(room.pick(true, 1, 2) == 1, "pick"); room.lamps.on_mains.poll(); room.lamps.mains_volts.poll()
	for i in 400: b.step(0.1)
	ok(room.gen_word() == "green", "generator lamp: " + room.gen_word()); ok(room.supply_hz() > 48.0, "no hertz on the generator"); b.restore_mains(); for i in 1200: b.step(0.1)

func _alarms(room: SystemRoom, b: Building) -> void:
	b.acknowledge(); ok(room.window("mains") == "off", "mains window is lit without a reason"); b.fail_mains(); b.step(0.1); ok(room.window("mains") == "red blink", "mains window: " + room.window("mains")); ok(room.window_words("mains").length() > 20, "mains window explains nothing"); ok(room.unacknowledged(), "nothing to acknowledge")
	room.controls.acknowledge.use(null); ok(room.window("mains") == "red", "acknowledged window: " + room.window("mains")); ok(not room.unacknowledged(), "still something to acknowledge")
	b.restore_mains(); for i in 900: b.step(0.1)
	ok(room.window("mains") == "off", "mains window stays on"); room.smoke("smoke_cab", true); room._tick_slow(); ok(room.window("fire") == "red blink" and room.bells(), "smoke does not ring: " + room.window("fire")); room.smoke("smoke_cab", false); room._tick_slow(); ok(room.window("fire") == "off", "fire window stays on")
	room.controls.fire_radar.use(null); room._tick_slow(); ok(room.state.fire == "fire_radar" and room.window("fire") != "off", "call point does nothing"); room.controls.fire_radar.use(null); room._tick_slow(); ok(room.state.fire == "", "call point does not reset")
	b.set_breaker("alarms", false); ok(room.window("mains") == "off" and room.window_words("mains").contains("no electricity"), "alarm panel works without electricity"); b.set_breaker("alarms", true); b.press_lamp_test(); room._tick_slow(); ok(HwLamp.test_all, "lamp test"); for i in 40: b.step(0.1)
	room._tick_slow(); ok(not HwLamp.test_all, "lamp test never ends")

func _servers(room: SystemRoom, b: Building) -> void:
	ok(room.server_light("wx") == "green", "weather server: " + room.server_light("wx")); _press(room.controls.srv_wx); ok(not b.server_switch.wx, "power button of the weather server does nothing"); b.step(0.1); ok(room.server_light("wx") == "off", "dark server shines"); _press(room.controls.srv_wx); b.step(0.1); ok(room.server_light("wx") == "amber blink", "starting server: " + room.server_light("wx"))
	for i in 200: b.step(0.1)
	b.break_part("wx"); b.step(0.1); ok(room.server_light("wx") == "red", "broken server: " + room.server_light("wx")); room.controls.srv_wx.long_press.emit(); for i in 200: b.step(0.1)
	ok(b.running("wx"), "holding the button does not restart it")
	# a dead one needs a spare from the bench
	b.break_part("radar_b"); b.faults["radar_b_dead"] = true; b.restart_server("radar_b"); for i in 400: b.step(0.1)
	ok(not b.running("radar_b"), "a dead module cannot be restarted"); ok(room.server_words("radar_b").contains("spare"), "words for a dead server: " + room.server_words("radar_b")); ok(not room.swap_module("radar_b"), "swapped without a spare"); room.parts.spare2.use(null); ok(room.state.carry == "spare2", "the spare stays on the bench"); room.parts.spare1.use(null); ok(room.state.carry == "spare2", "two spares in one hand")
	room.things.bay_radar_b.use(null); ok(room.state.carry == "" and room.parts.spare2.spent, "the spare is still in the hand"); for i in 400: b.step(0.1)
	ok(b.running("radar_b"), "the new module does not run"); ok(room.module_words("radar_b") != "", "no words for a module")

func _lights(room: SystemRoom) -> void:
	Game.reset_lighting(); ok(room.light("auto") == true, "lights are not automatic"); room.controls.edge_n.poll(); room.controls.edge_n.set_value(5); room.set_light("rwy", 5, "09L/27R"); ok(not Game.lighting.auto and Game.lighting.rwy["09L/27R"] == 5, "a knob does not take over")
	room.set_light("als", 1, "09R/27L"); room.set_all_full(true); ok(Game.lighting.rwy["09R/27L"] == 5 and Game.lighting.als["09R/27L"] == 5 and room.all_full, "all lights full"); room.set_all_full(false); ok(Game.lighting.als["09R/27L"] == 1 and Game.lighting.rwy["09L/27R"] == 5, "lights do not go back"); room.controls.lights_auto.use(null); ok(Game.lighting.auto, "automatic button"); Game.reset_lighting()

func _everyday(room: SystemRoom, b: Building, tree: SceneTree) -> void:
	for i in 30: room._process(0.1)
	room.controls.kettle.use(null); ok(room.state.kettle, "kettle switch"); for i in 500: room.fx._process(0.1)
	ok(not room.state.kettle and room.fx.warm > 0.9, "the kettle never boils: %.2f" % room.fx.warm); b.set_breaker("sockets", false); room.put("music", true); ok(not room.state.music, "radio plays without electricity"); room.put("kettle", true); room.fx.warm = 0.0; for i in 100: room.fx._process(0.1)
	ok(room.fx.warm == 0.0, "the kettle boils without electricity"); room.put("kettle", false); b.set_breaker("sockets", true); room.things.microwave.use(null); ok(room.state.microwave, "microwave"); for i in 310: room.fx._process(0.1)
	ok(not room.state.microwave and "ping" in room.fx.made, "microwave does not stop"); room.things.tap.use(null); ok(room.state.tap, "tap"); room.things.tap.use(null)
	room.state.lift_floor = 3; room.controls.lift_call.use(null); ok(room.state.lift_called, "lift button"); for i in 110: room._things_move(0.1)
	ok(room.state.lift_floor == SystemRoom.LIFT_TOP and not room.state.lift_called, "lift is on floor %d" % room.state.lift_floor); room.controls.washer.use(null); ok(int(b.knobs.wipers) == 1 and room.state.washer, "washer"); for i in 90: room._things_move(0.1)
	ok(int(b.knobs.wipers) == 0 and not room.state.washer, "washer never ends"); room.controls.shades_down.use(null); ok(room.state.shades_way == -1, "shades"); for i in 30: room._things_move(0.1)
	room.controls.shades_stop.use(null); ok(room.state.shades_way == 0 and room._shade > 0.2 and room._shade < 0.5, "shades stop at %.2f" % room._shade); room.controls.crash_alarm.use(null); ok(room.state.crash and room.crash_words().contains("ON"), "crash alarm"); room.fx._process(0.1); ok(room.fx.sounding("klaxon"), "crash alarm is silent"); room.controls.crash_alarm.use(null); ok(not room.state.crash, "crash alarm cannot be switched off")
	b.note("Test entry in the book"); room.log_book.refresh(); ok(room.log_book.entries()[-1][1] == "Test entry in the book", "logbook"); room.log_book.turn(); await tree.process_frame
	room._on_talk({"from": "ATC", "pos": &"TWR"}, true); ok(room.on_air("TWR") and room.tx_power("tx_main") > 20.0 and room.tx_power("tx_stby") == 0.0, "nobody on the air"); b.set_radio(&"TWR", "STANDBY"); ok(room.tx_power("tx_main") == 0.0 and room.tx_power("tx_stby") > 20.0, "wrong transmitter"); room._on_talk({"from": "ATC", "pos": &"TWR"}, false); b.set_radio(&"TWR", "MAIN"); ok(room.tx_power("tx_main") == 0.0, "needle stays up")

func _doors(room: SystemRoom, tree: SceneTree) -> void:
	for id in ["door", "board_door", "rack_a_door", "rack_b_door", "console", "fridge_door", "crash_cover"]:
		var p: RoomPart = room.parts[id]; var was := p.transform; p.use(null); ok(p.opened, id + " does not open"); for i in 20: p._process(0.1)
		ok(p.open_k == 1.0 and not p.transform.is_equal_approx(was), id + " does not move")
		if id == "door": ok(p.collision_layer & 1 == 0, "an open door is solid")
		if id == "console": ok(room.parts.console_screen.opened, "the screen of the console stays shut"); ok(room.console != null and room.console.size_m.x > 0.28, "no console screen")
		p.use(null); for i in 20: p._process(0.1)
		ok(p.open_k == 0.0 and p.transform.is_equal_approx(was), id + " does not shut")
	ok(room.parts.door.collision_layer & 1 == 1, "a shut door is not solid"); var t: RoomPart = room.parts.torch; t.use(null); ok(t.taken and t.beam.visible, "torch"); await tree.process_frame; t.use(null); ok(not t.taken and not t.beam.visible, "torch back on its hook")
