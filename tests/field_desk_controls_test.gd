extends RefCounted
## Every switch, button, lamp and needle of the airfield desk does what it says to AirportField and shows the truth back.
var bad := []; var tree: SceneTree; var f: AirportField; var d: AirfieldDesk
const N := "09L/27R"; const S := "09R/27L"
func ok(v: bool, what: String) -> void: if not v: bad.append(what)
func eq(a: Variant, b: Variant, what: String) -> void: if a != b: bad.append("%s: got %s, wanted %s" % [what, a, b])
func go(s: float) -> void: for i in int(s): f.step(1.0)
func frames(n: int) -> void: for i in n: d._process(0.05)
func polls() -> void:
	for c in d.controls.values():
		if c is Hw: c._grace = 0.0
		if c.has_method("poll"): c.poll()

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	f = AirportField.new(3, Airport.stands.keys()); Game.field = f; f.wind_dir = 250.0; f.wind_kt = 14.0; f.active = {"arr": ["27R"], "dep": ["27L"]}; go(120)
	Sim.aircraft = []; PanelCommon.blocked.clear(); var root := Node3D.new(); tree.root.add_child(root); d = AirfieldDesk.new(); root.add_child(d); await tree.process_frame; await tree.process_frame
	eq(d.screens.size(), 2, "two screens"); eq(d.phone.keys.size(), 6, "six line buttons")
	_place(); _beams(); _lamps(); _low_vis(); _power(); _fuel(); _wind(); _drum(); await _phone()
	Game.field = null; frames(3); d._words(null); d.phone._process(0.3)                    # no airfield: nothing falls over
	for c in d.controls.values(): if c.has_method("poll"): c.poll()
	for i in 200: d._process(0.008)
	print("  desk script: %.3f ms a frame here" % d.cost_ms); ok(d.cost_ms < 1.0, "cheap enough")
	root.free(); PanelCommon.blocked.clear(); return bad

## Nothing on the panels overlaps, everything is inside the plate, and the desk stands where nobody walks
func _place() -> void:
	var rects := {}
	for k in d.controls:
		var c: Node3D = d.controls[k]
		if not (c is Hw or c is HwLamp): continue
		var p: Vector3 = (AirfieldDesk.on_slope("panel").affine_inverse() * c.transform).origin; var s: Vector2 = c.size; rects[k] = Rect2(Vector2(p.x, p.y) - s * 0.5, s)
		if c is HwLamp and c.kind == "led": rects[k] = Rect2(p.x - 0.006, p.y - 0.006, 0.05, 0.012)
	for e in d.needles: var p2: Vector3 = (AirfieldDesk.on_slope("panel").affine_inverse() * d.controls["read_" + e].transform).origin; rects["dial_" + e] = Rect2(Vector2(p2.x, p2.y) - Vector2.ONE * 0.058, Vector2.ONE * 0.116)
	var q: Array = rects.keys()
	for i in q.size():
		ok(Rect2(-0.4775, -0.285, 0.955, 0.57).encloses(rects[q[i]]), "%s is on the plate: %s" % [q[i], rects[q[i]]])
		for j in i: ok(not rects[q[i]].grow(-0.0015).intersects(rects[q[j]]), "%s and %s do not touch: %s %s" % [q[i], q[j], rects[q[i]], rects[q[j]]])
	var seat := Airport.TOWER_POS + Vector3(5.1, 51.0, -0.82); ok(d.to_local(seat).z > 0.5, "its user stands in front of it"); ok(d.position.y + 0.96 < Airport.CAB_WORLD_Y + 1.0, "it is low enough to see over")

func _beams() -> void:
	eq(d.controls.beam_north.value, "27R", "the selector shows the end with the beam"); eq(d.controls.tx1_north.describe() != "", true, "a lamp can say what it is")
	d.controls.beam_north.use_at(Vector2(-0.03, 0.0)); d.controls.beam_north.set_value("09L"); AirfieldDesk.set_beam(N, "09L"); go(2); eq(AirfieldDesk.beam_of(N), "09L", "turned to the west end"); ok(not f.ils["27R"].on, "never both ends at once"); ok(not f.ils_auto, "turning it by hand stops the automatic")
	eq(AirfieldDesk.tx_lamp(N, 1), "green blink", "the beam is being checked first"); go(140); eq(AirfieldDesk.tx_lamp(N, 1), "green", "then it is on the air"); eq(AirfieldDesk.tx_lamp(N, 2), 0.22, "the other one waits")
	polls(); d.controls.auto.use(null); eq(f.ils_auto, true, "back to automatic"); go(140); eq(AirfieldDesk.beam_of(N), "27R", "the beam follows the runway in use"); polls(); eq(d.controls.beam_north.value, "27R", "and the selector turns by itself")
	d.controls.beam_north.use(null); eq(AirfieldDesk.beam_of(N) != "27R", true, "the real knob moves the beam"); polls(); eq(d.controls.beam_north.value, AirfieldDesk.beam_of(N), "and shows it"); f.ils_auto = true; go(140)
	f.break_part("loc_27R_1"); go(1); eq(AirfieldDesk.tx_lamp(N, 1), "red", "a broken transmitter is red"); ok(AirfieldDesk._tx_words(N, 1).contains("out of order"), "and says so")
	d.controls.change_north.use(null); eq(f.ils["27R"].tx, 2, "change over takes the other one"); go(60); eq(AirfieldDesk.tx_lamp(N, 2), "green", "which is on the air after its check"); ok(f.ils_ok("27R"), "crews have a beam again")
	f.fix_part("loc_27R_1"); d.controls.change_south.use(null); go(60)

func _lamps() -> void:
	eq(AirfieldDesk.occupied_lamp(N), "off", "empty runway, dark lamp"); d.press_occupied(N); eq(AirfieldDesk.occupied_lamp(N), "amber", "a reminder by hand"); ok(PanelCommon.blocked.has(N), "the other screens know it")
	d.controls.occupied_north.use(null); eq(AirfieldDesk.occupied_lamp(N), "off", "pressed again: gone"); f.order_job("inspect", N); go(120); ok(not f.asking().is_empty(), "Ops 1 waits"); f.permit(f.asking()[0].id); go(3)
	eq(AirfieldDesk.occupied_lamp(N), "red", "it lights by itself for a team"); d._words(f); ok(d.controls.occupied_north.prompt.contains("Ops 1"), "and says who"); f.recall(f.jobs[0].id); go(90); eq(AirfieldDesk.occupied_lamp(N), "off", "and goes out again")
	d.controls.occupied_south.use(null); eq(AirfieldDesk.occupied_lamp(S), "amber", "the south one too"); d.controls.occupied_south.use(null)

func _low_vis() -> void:
	f.rvr_ft = 700.0; f.vis_sm = 0.2; go(40); ok(not AirfieldDesk.ready_for_fog(), "not ready yet"); d.controls.low_vis.use(null); eq(f.low_vis, false, "the first press only lifts the guard"); d.controls.low_vis.use(null); eq(f.low_vis, true, "then it switches")
	go(150); for x in ["beam", "spare", "sensors", "bars", "lights"]: eq(AirfieldDesk.fog_lamp(x), "green", "lamp " + x)
	ok(AirfieldDesk.ready_for_fog(), "ready for fog"); f.break_part("gp_27R_%d" % (3 - f.ils["27R"].tx)); go(1); eq(AirfieldDesk.fog_lamp("spare"), "amber blink", "the spare transmitter is missing"); ok(not AirfieldDesk.ready_for_fog(), "so it is not ready"); f.fix_part("gp_27R_%d" % (3 - f.ils["27R"].tx))
	d.controls.low_vis.set_value(true); d.controls.low_vis.use(null); if f.low_vis: d.controls.low_vis.use(null)
	eq(f.low_vis, false, "and off"); f.rvr_ft = 6000.0; f.vis_sm = 10.0; go(60)

func _power() -> void:
	eq(d.controls.line.value, f.grid, "the line selector shows the line"); ok(AirfieldDesk.volts("north") > 10.0 and AirfieldDesk.volts("south") > 10.0, "both lines carry voltage"); f.grid_auto = false; f.break_part("feed_north"); go(1); eq(AirfieldDesk.volts("north"), 0.0, "a dead line reads nothing")
	d.controls.line.use(null); eq(f.grid, "south", "turned to the other line"); go(20); ok(f.has_power(), "there is electricity"); f.fix_part("feed_north"); d.controls.line.use(null); eq(f.grid, "north", "and back"); go(20)

func _fuel() -> void:
	d.controls.stop.use(null); eq(f.fuel_stop, false, "the cover is in the way"); d.controls.lid.use(null); ok(d.cover_open, "it lifts"); d.controls.stop.use(null); eq(f.fuel_stop, true, "pressed: every pump stops"); eq(f.fuel_flow(), 0.0, "no fuel flows")
	d.controls.stop.use(null); eq(f.fuel_stop, false, "pulled out again"); d.controls.lid_edge.use(null); ok(not d.cover_open and not d.controls.stop.enabled, "and covered"); frames(20)

func _wind() -> void:
	for e in d.needles: f.wind[e].dir = 100.0; f.wind[e].gust = 0.0; f.wind[e].kt = 23.0
	frames(120); for e in d.needles: ok(absf(wrapf(d._at[e] - 100.0, -180, 180)) < 2.0, "needle %s: %s" % [e, d._at[e]])
	eq(AirfieldDesk._knots("27L"), "23", "the number under it"); f.break_part("wind_27L"); go(5); d._words(f); ok(d.controls.read_27L.prompt.contains("stuck"), "a stuck sensor says so, and which one to use: " + d.controls.read_27L.prompt); f.fix_part("wind_27L")
	var up := (d.needles["27R"] as Node3D).basis * Vector3.UP; d._at["27R"] = 0.0; d._speed["27R"] = 0.0; f.wind["27R"].dir = 0.0; d._process(0.001); var north := (d.needles["27R"] as Node3D).basis * Vector3.UP; ok(north.angle_to(AirfieldDesk.on_slope("panel").basis * Vector3.UP) < 0.05, "360 points up"); ok(up.angle_to(north) > 1.0, "and moves")
	d._at["27R"] = 90.0; f.wind["27R"].dir = 90.0; d._process(0.001); ok(((d.needles["27R"] as Node3D).basis * Vector3.UP).angle_to(AirfieldDesk.on_slope("panel").basis * Vector3.RIGHT) < 0.05, "east points right")

func _drum() -> void:
	eq(f.fire_category(), 9, "three engines: 9"); frames(80); ok(absf(wrapf(d._drum_a, -PI, PI)) < 0.02, "the drum shows 9"); f.break_part("truck_1"); go(2); eq(f.fire_category(), 7, "two engines: 7"); frames(120); ok(absf(wrapf(d._drum_a - PI / 2.0, -PI, PI)) < 0.02, "the drum shows 7: %s" % d._drum_a)
	f.call_fire(2); go(2); eq(f.fire_category(), 0, "all out: 0"); frames(120); ok(absf(wrapf(d._drum_a - PI * 1.5, -PI, PI)) < 0.02, "the drum shows 0: %s" % d._drum_a); f.fire_return(0.0); f.fix_part("truck_1"); go(900)

func _phone() -> void:
	var h := Hotline.main(); h.calls.clear(); d.phone.zoom = false; d.phone._process(0.2); for l in AirportCommon.LINES: d.phone._touch[l].use(null); eq(h.on, l, "button %s calls %s" % [l, l]); d.phone._touch[l].use(null); ok(not h.up, "pressed again: hung up")
	f.order_job("inspect", S); go(120); d.phone._process(0.2); eq(h.state("ops"), "ring", "Ops rings"); eq(str(d.phone.keys.ops.value), "amber blink", "its button blinks"); ok(d.phone._hook.prompt.contains("Ops"), "the handset says who: " + d.phone._hook.prompt)
	d.phone._hook.use(null); ok(h.up and h.said.contains("request to enter"), "lifting it answers: " + h.said); d.phone._process(0.2); eq(str(d.phone.keys.ops.value), "white", "the line is lit while you talk")
	h.answer(0); go(3); ok(not f.on_runway(S).is_empty(), "yes lets them on"); d.phone._hook.use(null); ok(not h.up, "hung up")
	var cam := Camera3D.new(); d.add_child(cam); cam.position = Vector3(0, 1.6, 0.8); cam.make_current(); await tree.process_frame; h.lift("met"); for i in 30: d.phone._hand(h, 0.05)
	eq(d.phone.lifted, 1.0, "the handset is at the ear"); ok(d.phone.handset.global_position.distance_to(cam.global_position) < 0.35, "close to the head"); h.hang_up(); for i in 30: d.phone._hand(h, 0.05)
	ok(d.phone.handset.transform.is_equal_approx(d.phone.home), "and back in its cradle"); eq(DeskPhone.spoken("Runway 27R, codes 3/3/3"), "Runway two seven right, codes 3/3/3", "numbers are spoken")
	h.lift("ops"); cam.position = Vector3(0, 1.6, 6.0); d.phone._process(0.2); ok(not h.up, "walking away hangs up"); cam.free()
