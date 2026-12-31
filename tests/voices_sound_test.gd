extends RefCounted
## The audible side of the radio with made-up clips: the pause, a speaker nobody closes, a voice program that hangs, a siren after the shift.
var f := []

func _clip(sec: float) -> Dictionary:
	var n := int(22050 * sec); var b := PackedByteArray(); b.resize(n * 2)
	for i in n: b.encode_s16(i * 2, int(9000.0 * sin(i * 0.12)))
	return {"stream": RadioVoices.to_stream({"rate": 22050, "data": b}), "length": sec, "gain_db": 0.0}

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var rv := RadioVoices.new(); tree.root.add_child(rv); var sp := RadioSpeaker.new(); sp.voices = rv; sp.by_itself = false; tree.root.add_child(sp)
	# paused while the line is still being prepared: it is spoken after the pause, and not during it
	rv._state["k"] = "work"; sp.open("k", 1.0, 2.0, false); await tree.create_timer(0.2).timeout; sp.set_paused(true); await tree.create_timer(2.6).timeout
	rv._clips["k"] = _clip(3.0); rv._state["k"] = "ready"; await tree.create_timer(0.3).timeout
	if sp.is_speaking(): f.append("a line begins while the game is paused")
	sp.set_paused(false); await tree.create_timer(0.4).timeout
	if not sp.is_speaking(): f.append("a line that was being prepared when the game was paused is never spoken")
	sp.hush()
	# paused in the last words
	sp.open("k", 1.0, 2.0, false); await tree.create_timer(1.5).timeout; sp.close(); sp.set_paused(true); await tree.create_timer(1.6).timeout; sp.set_paused(false); await tree.create_timer(0.1).timeout
	if not sp.is_speaking(): f.append("a pause cuts off the last words")
	sp.hush()
	# a speaker of its own (the replay button of the recorder) ends by itself; the ones of the radio wait for the radio
	sp.open("k", 1.0, 0.6, false); await tree.create_timer(1.6).timeout
	if not sp._noise.playing: f.append("a frequency closes although the radio has not said so")
	sp.hush(); sp.by_itself = true; sp.open("k", 1.0, 0.6, false); await tree.create_timer(1.6).timeout
	if not sp.is_speaking(): f.append("a replay is cut off at the end of its slot")      # three seconds of words in a slot of 0.6
	await tree.create_timer(3.0).timeout
	if sp._noise.playing: f.append("the hiss of a replay never ends")
	sp.queue_free()
	# the whole airport information fits
	var long := "Halden Tower information bravo. ".repeat(50).strip_edges()
	if RadioVoices.clean(long) != long: f.append("a text of %d characters is cut to %d" % [long.length(), RadioVoices.clean(long).length()])
	# a voice program that hangs: what waits too long is dropped, new lines are still tried
	rv.engine = RadioVoices.Synth.ESPEAK; rv._exe = "/bin/false"; rv.voices = [{"name": "x", "base": "x", "loc": "en_US", "quality": 0}]; rv.ready_to_speak = true
	for i in RadioVoices.MAX_JOBS: rv._jobs.append({"pid": OS.create_process("/bin/sleep", ["8"]), "key": "stuck%d" % i, "part": "user://none", "out": "user://none", "t": 0.0})
	var who := rv.resolve(RadioVoices.profile(0))
	for i in 30: rv.prepare("old line %d" % i, who, 1)
	for q in rv._queue: q.at -= RadioVoices.TOO_LATE + 1
	var fresh := rv.prepare("a new line", who, 1); await tree.create_timer(0.2).timeout
	if rv._queue.size() != 1 or rv._queue[0].key != fresh: f.append("%d lines wait behind a voice program that hangs" % rv._queue.size())
	rv.queue_free()
	# the siren belongs to the shift
	var was := [Audio.live, Game.state, Sim.vehicles]
	Audio.live = true; Game.state = Game.State.SHIFT; Sim.vehicles = [{"id": 1, "kind": "fire", "pos": Audio.listener + Vector3(50, 0, 0), "heading": 0.0, "speed": 20.0, "ac_id": -1, "lights": true}]
	await tree.create_timer(0.6).timeout
	if Audio._siren == null or not Audio._siren.playing: f.append("no siren beside a fire engine")
	else:
		for s in [Game.State.PAUSED, Game.State.REPORT, Game.State.MENU]:
			Game.set_state(s); await tree.create_timer(1.5).timeout
			if Audio._siren.playing and not Audio._siren.stream_paused: f.append("the siren goes on in state " + Game.State.keys()[s])
			Game.set_state(Game.State.SHIFT); await tree.create_timer(0.6).timeout
	Audio.live = was[0]; Sim.vehicles = was[2]; Game.set_state(was[1])
	return f
