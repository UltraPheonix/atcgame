extends RefCounted
## Switches and lamps (systems/hardware): every kind can be made, bound, used, polled and tripped, says what it is, and always comes to rest in a real position.
func run() -> Array:
	var f := []
	var ok := func(c: bool, t: String): if not c: f.append(t)
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var stage := Node3D.new(); tree.root.add_child(stage)
	var finish := func(h: Hw): for i in 400: if h.is_processing(): h._process(0.02)
	var rest := func(h: Hw) -> bool: return h._a.t >= 1.0 and h._b.t >= 1.0 and is_equal_approx(h._a.v, h._a.to) and not h.pressed

	# ---- every kind: make, words, use, movement that ends where it should
	for k in Hw.KINDS:
		var h := Hw.make(k, {"label": "Test one"}); stage.add_child(h); h.set_process(false)
		ok.call(h.size.x > 0.01 and h.size.y > 0.01 and h.collision_layer == 8 and h.get_meta("interactable") == h, "%s: size or collision" % k)
		ok.call(h.prompt == h.describe() and h.prompt.begins_with("Test one") and h.prompt.length() < 90, "%s says: %s" % [k, h.prompt])
		var seen := []; h.moved.connect(func(v): seen.append(v))
		var start: Variant = h.value; h.use(null)
		if k != "toggle_guard": finish.call(h)
		else: ok.call(Hw.same(h.value, start) and seen.is_empty(), "the guarded switch moved with its cover shut"); h.use(null); finish.call(h)
		ok.call(seen.size() == 1, "%s: moved was sent %d times" % [k, seen.size()]); ok.call(rest.call(h), "%s does not come to rest" % k)
		if k != "button": ok.call(not Hw.same(h.value, start), "%s did not change" % k)
		ok.call(h.prompt == h.describe(), "%s: the prompt is old" % k)
		# hurried hands: used again and again in the middle of its movement
		for i in 37: h.use(null); h._process(0.013)
		finish.call(h); ok.call(rest.call(h), "%s got stuck: %.2f of %.2f" % [k, h._a.v, h._a.to]); ok.call(not h.is_processing(), "%s never sleeps" % k)
		var at: float = h._a.v; h._aim_parts(false); ok.call(absf(at - h._a.v) < 0.001, "%s rests at %.3f instead of %.3f" % [k, at, h._a.v])
		h.enabled = false; start = h.value; h.use(null); ok.call(Hw.same(h.value, start), "%s works while disabled" % k); h.enabled = true
		h.blocked = "Locked for repair"; h.use(null); h.scroll(true); ok.call(Hw.same(h.value, start) and h.prompt == "Test one: Locked for repair" or k.begins_with("breaker") and h.prompt == "Test one breaker: Locked for repair", "%s ignores its lock: %s" % [k, h.prompt]); h.blocked = ""

	# ---- every hand movement has its own click
	for k in Hw.KINDS + ["cover"]: for w in ["on", "off"]: ok.call(HwHub.stream(k, w) != null, "no sound %s_%s" % [k, w])
	var click := Hw.make("rocker", {"label": "Fan"}); stage.add_child(click); HwHub.heard.clear(); click.use(null); click.use(null); ok.call(HwHub.heard == ["rocker_on", "rocker_off"], "heard %s" % [HwHub.heard]); click.set_value(true); ok.call(HwHub.heard.size() == 2, "a switch the simulation moves clicks as if by hand")

	# ---- breaker: off before on, trips by itself, speaks bools and words
	var b := Building.new(); var br := Hw.make("breaker", {"label": "Cab lights", "poles": 1}); stage.add_child(br)
	br.bind(func(): return b.breakers.cab_lights, func(v): b.set_breaker("cab_lights", v == "on"))
	ok.call(br.value == "on" and br.prompt == "Cab lights breaker is ON. Switch it off", "breaker: " + br.prompt); b.trip("cab_lights"); br.poll()
	ok.call(br.value == "tripped" and br._a.to == 0.0 and br._b.to == 1.0 and br.prompt == "Cab lights breaker has TRIPPED. Push it to off first", "tripped: " + br.prompt); finish.call(br)
	br.use(null); ok.call(br.value == "off" and b.breakers.cab_lights == "off" and br.prompt == "Cab lights breaker is OFF. Switch it on", "a tripped breaker must go off first: " + br.prompt); br.use(null); ok.call(br.value == "on" and b.live("cab_lights"), "breaker does not come back"); finish.call(br)
	var mb := Hw.make("breaker_big", {"label": "Main breaker"}); stage.add_child(mb); mb.bind(func(): return b.main_breaker, func(v): b.set_main_breaker(v)); mb.use(null)
	ok.call(typeof(b.main_breaker) == TYPE_BOOL and not b.main_breaker and not b.board.MAIN and mb.prompt == "Main breaker is OFF. Switch it on", "main breaker: " + mb.prompt)
	mb._process(0.10); var early: float = mb._a.v; finish.call(mb); ok.call(early > 0.3 and mb._a.v == -1.0, "the big lever should take its time (%.2f after 0.1 s)" % early); mb.use(null); ok.call(b.main_breaker, "main breaker stays off")

	# ---- the 5 Hz look at the simulation, without anybody calling poll()
	for i in 4: await tree.process_frame
	finish.call(br); b.trip("cab_lights"); var t := 0.0
	while br.value != "tripped" and t < 1.0: await tree.process_frame; t += tree.root.get_process_delta_time()
	ok.call(br.value == "tripped" and t < 0.5, "a tripped breaker did not drop by itself (%.2f s)" % t)

	# ---- positions, meanings, number types
	var ts := Hw.make("rotary", {"label": "Transfer switch", "positions": ["Auto", "Mains", "Generator"], "values": ["AUTO", "MAINS", "GEN"]}); stage.add_child(ts); ts.bind(func(): return b.transfer, func(v): b.set_transfer(v))
	ok.call(ts.prompt == "Transfer switch is at Auto. Turn to Mains", ts.prompt); ts.use(null); ok.call(b.transfer == "MAINS", "transfer is " + b.transfer); ts.scroll(true); ts.scroll(true); ok.call(b.transfer == "GEN", "scroll should stop at the end: " + b.transfer); ts.use(null); ok.call(b.transfer == "AUTO", "use should start again"); ts.scroll(false); ok.call(b.transfer == "AUTO", "scrolling below the first position")
	finish.call(ts); b.transfer = "GEN"; ts.poll(); ok.call(ts.value == "GEN" and is_equal_approx(ts._a.to, 1.0), "selector does not follow the simulation")
	var wp := Hw.make("rotary", {"label": "Wipers", "positions": ["Off", "Slow", "Fast"], "values": [0, 1, 2]}); stage.add_child(wp); wp.bind(func(): return b.knobs.wipers, func(v): b.set_knob("wipers", v)); wp.use(null); wp.use(null); ok.call(b.knobs.wipers == 2 and typeof(b.knobs.wipers) == TYPE_INT, "wipers: %s" % b.knobs.wipers)
	var kb := Hw.make("knob", {"label": "Cab temperature", "min": 16.0, "max": 28.0, "step": 0.5, "unit": " °C"}); stage.add_child(kb); kb.bind(func(): return b.knobs.cab_temp, func(v): b.set_knob("cab_temp", v))
	ok.call(kb.prompt == "Cab temperature is at 21.0 °C. Scroll to turn it", kb.prompt); kb.scroll(true); ok.call(is_equal_approx(b.knobs.cab_temp, 21.5), "knob: %s" % b.knobs.cab_temp); kb.use_at(Vector2(-0.01, 0)); kb.use_at(Vector2(-0.01, 0)); ok.call(is_equal_approx(b.knobs.cab_temp, 20.5), "left half should turn it down")
	for i in 60: kb.drag(0.05)
	ok.call(is_equal_approx(b.knobs.cab_temp, 28.0), "drag to the end: %s" % b.knobs.cab_temp); kb.release()
	var sh := Hw.make("rocker", {"label": "Sun shades", "positions": ["Down", "Stop", "Up"]}); stage.add_child(sh); sh.set_value("Stop", false); sh.use_at(Vector2(0, 0.02)); ok.call(sh.value == "Up", "top of the rocker: %s" % sh.value); sh.use_at(Vector2(0, -0.02)); ok.call(sh.value == "Down", "bottom of the rocker: %s" % sh.value)

	# ---- buttons: click, hold, lamp that follows; guarded switch closes by itself; stop button; glass
	var hits := {"click": 0, "hold": 0}; var pw := Hw.make("button", {"label": "Radar tracking A", "hold": 0.8, "hold_action": "restart it"}); stage.add_child(pw); pw.bind(func(): return b.server_switch.radar_a, func(v): hits.click += 1; b.set_server("radar_a", v)); pw.long_press.connect(func(): hits.hold += 1)
	ok.call(pw.prompt == "Radar tracking A is ON. Press to switch it off, hold to restart it", pw.prompt); pw.use(null); ok.call(hits.click == 0, "a button with hold must wait for the release"); finish.call(pw); ok.call(hits.click == 1 and not b.server_switch.radar_a and not pw.lit(), "short press")
	pw._press(null); pw._auto = 0.0; for i in 60: pw._process(0.02)
	pw.release(); ok.call(hits.hold == 1 and hits.click == 1, "long press: %s" % hits); finish.call(pw)
	var ack := Hw.make("button", {"label": "Acknowledge", "action": "silence the alarm"}); stage.add_child(ack); ack.bind(Callable(), func(_v): b.acknowledge()); ack.use(null); ok.call(b.silenced and ack.prompt == "Acknowledge. Press to silence the alarm", ack.prompt)
	var gd := Hw.make("toggle_guard", {"label": "Tower radio", "positions": ["Main", "Standby"], "values": ["MAIN", "STANDBY"], "cover_s": 2.0}); stage.add_child(gd); gd.bind(func(): return b.radio_sel[&"TWR"], func(v): b.set_radio(&"TWR", v))
	ok.call(gd.prompt == "Tower radio is at Main. Lift the cover first", gd.prompt); gd.use(null); ok.call(gd.cover_open and b.radio_sel[&"TWR"] == "MAIN" and gd.prompt == "Tower radio is at Main. Switch to Standby", gd.prompt); gd.use(null); ok.call(b.radio_sel[&"TWR"] == "STANDBY", "guarded switch"); finish.call(gd); ok.call(not gd.cover_open and rest.call(gd), "the cover stays open")
	var mu := Hw.make("mushroom", {"label": "Generator stop", "action": "stop the engine"}); stage.add_child(mu); ok.call(mu.prompt == "Generator stop. Push to stop the engine", mu.prompt); mu.use(null); finish.call(mu); ok.call(mu.value == true and mu.prompt == "Generator stop is PUSHED IN. Twist it to release", mu.prompt); mu.use(null); finish.call(mu); ok.call(mu.value == false and rest.call(mu), "stop button does not release")
	var cp := Hw.make("call_point"); stage.add_child(cp); ok.call(cp.prompt == "Fire alarm point. Break the glass to sound the fire alarm", cp.prompt); cp.use(null); ok.call(cp.prompt == "Fire alarm point is SET OFF. Fit a new glass", cp.prompt)
	var sy := Hw.make("toggle", {"label": "Beacon", "say": {true: "The beacon turns. Stop it", false: "The beacon is dark. Start it"}}); ok.call(sy.prompt == "The beacon is dark. Start it", sy.prompt); sy.free()

	# ---- what every kind says in every state
	for q in [["breaker", {}, {"on": "Pump breaker is ON. Switch it off", "off": "Pump breaker is OFF. Switch it on", "tripped": "Pump breaker has TRIPPED. Push it to off first"}],
		["breaker_big", {}, {"on": "Pump breaker is ON. Switch it off", "off": "Pump breaker is OFF. Switch it on", "tripped": "Pump breaker has TRIPPED. Push it to off first"}],
		["toggle", {}, {false: "Pump is OFF. Switch it on", true: "Pump is ON. Switch it off"}], ["rocker", {}, {false: "Pump is OFF. Switch it on", true: "Pump is ON. Switch it off"}],
		["toggle", {"positions": ["Off", "Auto", "On"]}, {"Off": "Pump is at Off. Switch to Auto", "Auto": "Pump is at Auto. Switch to On", "On": "Pump is at On. Switch to Off"}],
		["toggle_guard", {}, {false: "Pump is OFF. Lift the cover first", true: "Pump is ON. Lift the cover first"}], ["button", {}, {}],
		["button_latch", {}, {false: "Pump is OFF. Press to switch it on", true: "Pump is ON. Press to switch it off"}],
		["mushroom", {}, {false: "Pump. Push to stop at once", true: "Pump is PUSHED IN. Twist it to release"}], ["call_point", {}, {false: "Pump. Break the glass to sound the fire alarm", true: "Pump is SET OFF. Fit a new glass"}],
		["rotary", {"positions": ["Off", "Slow", "Fast"], "values": [0, 1, 2]}, {0: "Pump is at Off. Turn to Slow", 1: "Pump is at Slow. Turn to Fast", 2: "Pump is at Fast. Turn to Off"}],
		["key", {"positions": ["Off", "Auto", "Run"], "values": ["OFF", "AUTO", "RUN"]}, {"OFF": "Pump is at Off. Turn the key to Auto", "AUTO": "Pump is at Auto. Turn the key to Run", "RUN": "Pump is at Run. Turn the key to Off"}],
		["lever", {"positions": ["Shut", "Half", "Open"]}, {"Shut": "Pump is at Shut. Move it to Half", "Half": "Pump is at Half. Move it to Open", "Open": "Pump is at Open. Move it to Shut"}],
		["knob", {"min": 0, "max": 10, "step": 1}, {3.0: "Pump is at 3. Scroll to turn it", 10.0: "Pump is at 10. Scroll to turn it"}]]:
		var o: Dictionary = q[1].duplicate(); o.label = "Pump"; var h := Hw.make(q[0], o); stage.add_child(h)
		for v in q[2]:
			for quick in [false, true]: h.set_value(v, quick)
			finish.call(h); ok.call(h.prompt == q[2][v], "%s at %s says: %s" % [q[0], v, h.prompt]); ok.call(Hw.same(h.value, v), "%s does not take %s" % [q[0], v])
			var drawn: int = h.find_children("*", "MeshInstance3D", true, false).size(); ok.call(drawn <= 2, "%s needs %d draw calls" % [q[0], drawn])

	# ---- plates, notes, one mesh for all lettering; the caps know where their middle is (the bulb sits there)
	var panel := Node3D.new(); stage.add_child(panel); var sg := HwKit.sign("Authorised persons only", {"wrap": 0.1}); panel.add_child(sg); panel.add_child(HwKit.note("Oil changed 3 May"))
	for i in 3: var h := Hw.make("toggle", {"label": "Lamp %d" % i}); h.position.x = i * 0.1; panel.add_child(h)
	var one := HwKit.merge_prints(panel); ok.call(one != null and sg.get_meta("size").x > 0.05, "sign or merged lettering is missing"); var shown := 0
	for m in panel.find_children("*", "MeshInstance3D", true, false): if m.visible and m.material_override == HwKit.printing(): shown += 1
	ok.call(shown == 1, "lettering still needs %d draw calls" % shown)
	var cap := Hw.make("button", {"label": "A"}); stage.add_child(cap); var cm: Mesh = cap.look.body.mesh; var cols: PackedColorArray = cm.surface_get_arrays(0)[Mesh.ARRAY_COLOR]; var u2: PackedVector2Array = cm.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]; var lo := 1.0; var hi := 0.0
	for i in cols.size(): if int(u2[i].x * 32.0) == 9: lo = minf(lo, cols[i].a); hi = maxf(hi, cols[i].a)
	ok.call(lo < 0.02 and hi > 0.98, "the cap lost its middle: %.2f to %.2f" % [lo, hi])

	# ---- lamps
	for k in HwLamp.KINDS:
		var l := HwLamp.make(k, {"label": "Mains", "tell": func(): return "Mains power is here"}); stage.add_child(l)
		for v in ([0.0, 0.4, 1.0, 7.0, -3.0] if k in ["gauge", "bar", "seven"] else [true, false, 0.5, "red", "amber blink", "green busy", "off"]): l.set_value(v); for i in 5: l._process(0.05)
		ok.call(l.describe() == "Mains power is here" and l.size.x > 0.0, "%s: %s" % [k, l.describe()])
	var dark := HwLamp.make("pilot", {"label": "Fault", "color": "red"}); stage.add_child(dark); dark.bind(func(): return false); ok.call(dark.describe() == "Fault is off", dark.describe()); HwLamp.test_all = true; t = 0.0
	while dark._now < 1.0 and t < 1.0: await tree.process_frame; t += tree.root.get_process_delta_time()
	ok.call(dark._now >= 1.0, "the lamp test does not reach a dark lamp"); HwLamp.test_all = false; t = 0.0
	while dark._now > 0.0 and t < 1.0: await tree.process_frame; t += tree.root.get_process_delta_time()
	ok.call(dark._now <= 0.0 and dark.describe() == "Fault is off", "the lamp test does not end")
	var g := HwLamp.make("gauge", {"min": 0.0, "max": 500.0, "label": "Volts"}); stage.add_child(g); g.set_value(400.0); var top := 0.0
	for i in 200: g._process(0.02); top = maxf(top, g._now)
	ok.call(absf(g._now - 0.8) < 0.004 and top < 0.95, "needle settles at %.3f after %.3f" % [g._now, top])
	stage.queue_free(); await tree.process_frame; await tree.process_frame
	ok.call(HwHub._items.is_empty(), "%d things stay behind in the hub" % HwHub._items.size())
	return f
