extends RefCounted
## Look-ahead of the radio: the sentence being composed and the answer to it are made early, wrong ones are dropped, right ones are played.
## No sound program is needed: the queue is looked at before anything is rendered.
var f := []

func texts(rv: RadioVoices) -> Array: return rv._queue.map(func(q): return q.text)

func run() -> Array:
	const Ph := preload("res://tests/radio_phraseology_test.gd")
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var old := [Radio.voices, Game.state, Game.staffing.duplicate(), Game.active_position, Settings.get_v("audio/controller_voice"), Settings.get_v("audio/voices")]
	var rv := RadioVoices.new(); rv.voices = [{"name": "x", "base": "x", "loc": "en_US", "quality": 0}]; rv.ready_to_speak = true; Radio.voices = rv      # not in the tree: nothing is started
	Sim.running = false; Sim.aircraft.clear(); Sim.time_scale = 1.0; Radio.stop_all(); Game.state = Game.State.SHIFT; Game.staffing = {&"DEL": "AI", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "AI"}; Game.active_position = &"TWR"
	Settings.data["audio/controller_voice"] = true; Settings.data["audio/voices"] = true
	var a := Ph.craft({"id": 1, "controller": &"TWR", "voice": 2, "phase": Aircraft.Phase.HOLD_SHORT}); a.pos = Airport.nodes["H_A1"].p; Sim.aircraft.append(a)
	var luaw := [{"t": "LUAW", "runway": "27L"}]; var go := [{"t": "TAKEOFF", "runway": "27L", "heading": 250}]
	Radio.preview(&"TWR", a, luaw); Radio._foresee(Radio._preview); var one := texts(rv)
	if one.size() != 2: f.append("made ahead: %s" % [one])
	elif not one[0].contains("line up") or not one[1].contains("line up") or one[0] == one[1]: f.append("not the sentence and its answer: %s" % [one])
	if rv._queue.any(func(q): return q.prio < RadioVoices.AHEAD): f.append("a guess is as urgent as a line on the air")
	Radio.preview(&"TWR", a, go); Radio._foresee(Radio._preview); var two := texts(rv)
	if two.size() != 2 or two.any(func(t): return one.has(t)): f.append("the old guess is still there: %s" % [two])
	if rv.dropped != 2: f.append("dropped %d" % rv.dropped)
	# pressing the button makes exactly the same clips urgent, no new ones
	Radio.transmit(&"TWR", a, go); var three := texts(rv)
	if three != two: f.append("after the button other lines are made: %s, not %s" % [three, two])
	if rv._queue.map(func(q): return q.prio) != [0, 1]: f.append("order after the button %s" % [rv._queue.map(func(q): return q.prio)])
	# a radio that is out answers nothing, a muted player says nothing
	a.emergency = "radio"; Settings.data["audio/controller_voice"] = false; rv.drop_waiting(); Radio.preview(&"TWR", a, luaw); Radio._foresee(Radio._preview)
	if not texts(rv).is_empty(): f.append("made for nobody: %s" % [texts(rv)])
	Radio.stop_all(); Radio.voices = old[0]; rv.free(); Sim.aircraft.clear(); Game.state = old[1]; Game.staffing = old[2]; Game.active_position = old[3]; Settings.data["audio/controller_voice"] = old[4]; Settings.data["audio/voices"] = old[5]
	return f
