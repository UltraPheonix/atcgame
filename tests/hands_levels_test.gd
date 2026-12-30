extends RefCounted
## The hand-worked things of the machine rooms (systems/machines/) over two shifts, and what their labels promise.
var f := []
var s: TowerSystems
var m: MachineRooms
func ok(c: bool, t: String) -> void: if not c: f.append(t)
func go(seconds: float) -> void: for i in int(ceil(seconds / 0.5)): Sim.time += 0.5; s._sim_t = Sim.time; s.advance(0.5)
func fresh() -> void: Game.start_shift({"seed": 3, "hour": 14.0, "events": false, "dynamic_weather": false, "empty": true}); Sim.running = false; s.trouble.enabled = false; m._follow(); go(2.0)

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for k in ["hud", "composer", "menu", "world", "airfield", "aircraft", "floors"]: if main.mods.has(k): main.mods[k].queue_free(); main.mods.erase(k)
	Game.world = null; s = main.mods["systems"]
	for i in 4: await tree.process_frame
	m = MachineRooms.new().setup(Game.building, Game.tower); Game.tower.add_child(m); await tree.process_frame; main.process_mode = Node.PROCESS_MODE_DISABLED; fresh()
	# a button that only answers to a long press must not ask for a short one
	for id in m.controls:
		var h: Hw = m.controls[id]
		if h.kind == "button" and MachinePlaces.CONTROLS[id].set == "false": ok(not "Press the button" in h.prompt and "old to" in h.prompt, "%s says \"%s\", but a short press does nothing" % [id, h.prompt])
	# the gas button of yesterday
	m.controls.gas_release.use_at(); ok(s.works.fire.gas == "out", "Gas now does nothing: " + s.works.fire.gas); go(130.0); m.controls.gas_release.use_at(); go(1.0); m.controls.gas_release.use_at(); fresh()
	ok(s.works.fire.gas == "ready", "a new shift begins with gas " + s.works.fire.gas); ok(m.controls.gas_release.value == false, "the gas button is still pushed in when the next shift begins")
	if m.controls.gas_release.value: m.controls.gas_release.use_at(); ok(s.works.fire.gas == "ready", "pulling the gas button of yesterday out again fills the server hall with gas")
	# something in the hand goes back by itself with the shift
	m.touch("spare_card"); ok(s.works.hand == "card", "no card in the hand"); m._carried(0.1); fresh(); m._carried(0.1); ok(s.works.hand == "" and (s.room == null or s.room.state.carry == ""), "the hand is still full in the next shift"); m.touch("spare_card"); ok(s.works.hand == "card", "no card can be taken in the second shift")
	# the pointer key while leaning in to a screen, where the pointer is free anyway: afterwards the view must follow the mouse again
	var p: Node3D = Game.player; var e := InputEventKey.new(); e.keycode = KEY_TAB; e.physical_keycode = KEY_TAB; e.pressed = true; p.focus_panel("radar_app"); p._key(e); p._follow_composer(); p.unfocus(); p._follow_composer(); ok(not p._free_pointer(), "Tab pressed in front of a screen: after leaning back the view no longer follows the mouse"); p.set_cursor_mode(false)
	# three call points, one alarm: every one of them says that putting the glass back stops the bells
	fresh(); var c: Dictionary = s.room.controls; c.fire_cab.use_at(); go(1.0); ok(s.room.bells(), "the call point rings no bells"); ok("back" in s.room.fire_words(), "no word about how it ends: " + s.room.fire_words())
	c.fire_radar.use_at(); go(1.0); ok(not s.room.bells(), "the call point downstairs says \"Put the glass back to stop the bells\", does it, and the bells ring on"); if s.room.state.fire != "": s.room.set_fire(s.room.state.fire, false)
	c.fire_cab._grace = 0.0; c.fire_cab.poll()                              # the hub does this all the time, and it stands still in here
	for i in 2: c.fire_cab.use_at(); go(1.0); ok(s.room.bells(), "round %d: no bells" % i); c.fire_cab.use_at(); go(1.0); ok(not s.room.bells(), "round %d: the bells do not stop" % i)
	fresh(); _both_ways("machine rooms", m.controls); fresh(); _both_ways("tower", s.room.controls); fresh(); _both_ways("start-up console", s.boards.controls)
	main.process_mode = Node.PROCESS_MODE_INHERIT; Game.to_menu(); await tree.process_frame; m.queue_free(); main.queue_free(); await tree.process_frame
	return f

## Every switch goes there and back again, by hand, and stays where it was put: a dial from one end to the other and back, a toggle on and off.
const REFUSES := ["air_bottle", "radar_tx", "beam_on_09L", "open", "isolator"]     # these say why: bottle full, radar tripped, two beams, open is open, main breaker closed
func _both_ways(where: String, all: Dictionary) -> void:
	var odd := []
	for id in all:
		if not all[id] is Hw or id in REFUSES: continue
		var h: Hw = all[id]; if not h._read.is_valid(): continue
		var first: Variant = h.value; var seen := {}
		if h.dial():
			for way in [1, -1, 1]:
				var stuck := 0; var n := 0
				while stuck < 2 and n < 80:
					var before: Variant = h.value; h.turn(way); h._grace = 0.0; h.poll(); n += 1; seen[str(h.value)] = true; stuck = stuck + 1 if str(h.value) == str(before) else 0
				if n >= 80 and h.kind != "knob": odd.append("%s never comes to an end" % id)
			if h.kind == "rotary" and seen.size() < h.opts.get("values", h.opts.get("positions", [])).size(): odd.append("%s only reaches %s of %s" % [id, seen.keys(), h.opts.get("values", h.opts.get("positions", []))])
			elif seen.size() < 2: odd.append("%s does not turn (%s)" % [id, first])
			continue
		var vals := [str(first)]
		for i in 4: h.use_at(); h.release(); h._grace = 0.0; h.poll(); go(1.0); h.poll(); vals.append(str(h.value))
		if vals[0] == vals[1] and vals[1] == vals[2]: odd.append("%s (%s) stays %s" % [id, h.kind, vals])
		elif vals[1] == vals[2] and vals[2] == vals[3]: odd.append("%s (%s) goes one way only %s" % [id, h.kind, vals])
	ok(odd.is_empty(), "%s, %d controls: %s" % [where, all.size(), odd])
