extends RefCounted
## A plane in trouble is seen at once at every desk, whoever talks to it: on the map and on the radio screen, in red and with the reason.
var tree: SceneTree; var fails := []; var said := []; var n_ok := 0
const SCREENS := {&"DEL": ["work_del", "talk_del"], &"GND": ["work_gnd", "talk_gnd"], &"TWR": ["work_twr", "talk_twr"], &"APP": ["work_app", "talk_app"]}

func _again(n: Node) -> void:
	if n is CanvasItem: n.queue_redraw()
	for c in n.get_children(): _again(c)
func _spy(_ci: Variant, _at: Variant, _w: Variant, _fs: Variant, s: Variant, _full: Variant) -> void: said.append(str(s))
func _staff(who: String) -> void: Game.staffing = {&"DEL": who, &"GND": who, &"TWR": who, &"APP": who}; Bus.staffing_changed.emit()
func _step(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)

## Is the plane red anywhere? The words of its trouble must be there when it has called for help, and nowhere before.
func _red(open: Dictionary, a: Aircraft, kind: String, must: bool) -> void:
	if PanelCommon.sos(a) != must: fails.append("%s: %s" % [kind, "nobody sees that it has called" if must else "an emergency before the crew has said so"])
	for i in 90: await tree.process_frame
	for p: StringName in SCREENS:
		Game.set_active_position(p)
		for id: String in SCREENS[p]:
			if id.begins_with("talk"): continue      # the words of the crew stand in its log
			said.clear(); _again(open[id][1])
			for i in 2: await tree.process_frame
			var words := PanelCommon.trouble(a).to_lower() if must else str(StripLogic.EMERG.get(kind, kind)).to_lower(); var hit := said.any(func(t): return t.to_lower().contains(words) or t.to_lower().contains("emergency"))
			if hit != must: fails.append("%s: %s %s" % [id, kind, "is missing after the call for help" if must else "is shown before the crew has said so: %s" % [said.filter(func(t): return t.to_lower().contains(words) or t.to_lower().contains("emergency"))]])
			else: n_ok += 1

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); UiKit.spy = _spy
	Game.building = Building.new()
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	_step(1500.0); Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit(); _step(60.0); Game.select(null)
	var open := {}
	for p: StringName in SCREENS:
		for id: String in SCREENS[p]:
			var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); open[id] = [v, c]
	for with: StringName in [&"DEL", &"GND", &"TWR", &"APP"]:
		var a: Aircraft = null
		for x in Sim.aircraft: if a == null and x.controller == with and not x.phase in [Aircraft.Phase.CRASHED, Aircraft.Phase.ARRIVED]: a = x
		if a == null: fails.append("nobody talks to %s" % with); continue
		a.emergency = "engine"; var words := PanelCommon.trouble(a).to_lower()
		for i in 90: await tree.process_frame # a second and a half: at once
		for p: StringName in SCREENS:
			Game.set_active_position(p)
			for id: String in SCREENS[p]:
				if id.begins_with("asde") and not a.on_ground and a.pos.y > 400.0 and false: continue
				said.clear(); _again(open[id][1])
				for i in 2: await tree.process_frame
				var hit := said.any(func(t): return t.contains(a.callsign)); var why := said.any(func(t): return t.to_lower().contains(words)); var both: String = " | ".join(said.filter(func(t): return t.contains(a.callsign)))
				if hit and why: n_ok += 1
				else: fails.append("%s with %s in trouble at %s: %s" % [id, a.callsign, with, "the plane is there, the reason is not (%s)" % both if hit else "nothing"])
		a.emergency = ""
		for i in 40: await tree.process_frame
	# the real thing: a crew that says "stand by" looks like everybody else, on every screen; once it has declared, it stands everywhere; what it tells stays readable
	for kind: String in ["engine", "gear", "medical", "fuel", "radio"]:
		Sim.alerts.clear(); var w := 0; while not Sim.events.trigger(kind, {"fire": true}) and w < 120: _staff("AI"); w += 1; _step(5.0)
		_staff("PLAYER")
		if Sim.events.current.is_empty(): fails.append("no plane for " + kind); continue
		var a: Aircraft = Sim.events.current.ac; var c: Dictionary = Sim.events.current; _step(6.0); await _red(open, a, kind, false)
		if kind == "fuel": a.fuel_min = 13.5
		var n := 0; while float(c.declared) < 0.0 and n < 60: n += 1; _step(5.0)
		if float(c.declared) < 0.0: fails.append("%s never calls for help" % kind); Sim.events.current = {}; a.emergency = ""; continue
		await _red(open, a, kind, true)
		if kind != "radio":
			var desk: StringName = a.controller; Game.select(a); Game.set_active_position(desk); await tree.process_frame; brain.erase(); brain.pick("ASK"); brain.set_value("what", "souls"); var asked: Array = brain.stack.map(func(q): return [q.t, q.get("what", "")])
			if asked != [["ASK", "souls"]]: fails.append("%s: the question is %s" % [kind, asked])
			brain.clear(); if PanelCommon.crew_facts(a).size() > 0: fails.append("%s: people and fuel are known before anybody asked" % kind)
			var facts := []
			for q in 3:      # it may be handed to the next desk right now: then one asks again there
				Radio.transmit(a.controller, a, [{"t": "ASK", "what": "souls"}]); _step(30.0); facts = PanelCommon.crew_facts(a)
				if facts.size() == 2: break
			if facts.size() != 2 or int(facts[0]) < 1: fails.append("%s: the crew was asked, the desk knows %s" % [kind, facts])
			desk = a.controller; Game.set_active_position(desk)      # with a new desk it is that one that knows it
			for id: String in ["talk_%s" % String(desk).to_lower(), "work_%s" % String(desk).to_lower()]:
				for i in 20: await tree.process_frame      # the card looks five times a second
				said.clear(); _again(open[id][1])
				for i in 3: await tree.process_frame
				if not said.any(func(t): return t.contains(str(facts[0]) if not facts.is_empty() else "?")): fails.append("%s: %s people on board are not on %s" % [kind, facts, id])
			print(kind, ": ", PanelCommon.crew(a).map(func(q): return "%s: %s" % [q.cap, q.val])); Game.select(null)
		Sim.events.current = {}; a.emergency = ""; Sim.alerts.clear(); a.on_fire = false; a.tags.erase("situation"); a.squawk = "2222"; _step(20.0)
	for id in open: open[id][0].queue_free()
	UiKit.spy = Callable(); brain.queue_free(); Game.select(null); await tree.process_frame; print("seen: ", n_ok); return fails
