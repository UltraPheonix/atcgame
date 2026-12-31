extends RefCounted
## How long this computer needs for a line, and how much memory the helper takes over 40 of them, the newer voices and Kokoro in turn. Meant to be started by hand
## on a Mac or a Windows computer:
##   godot --headless --path . res://tests/runner.tscn -- --suite=voices_speed
## The table says for each kind of voice: from the order to the finished sound (what a listener would wait if nothing had been made ahead), and per second of speech.
## It judges only what no computer may miss: every line comes, and the helper stays below 900 MB.
const REAL_TIME := true
const LINES := ["Two seven left, cleared to land, Meridian two fourteen.", "Contact Departure on one three three point three three five, Skylark five zero five.", "Say again?", "Climb and maintain one one thousand, turn right heading three three zero, Novus eighty one.",
	"Halden Ground, Meridian two fourteen, gate Bravo two two, ready to taxi with information Echo.", "Roger.", "Taxi to runway two seven left via Alpha, Alpha four, hold short of runway two seven right, Atlantic five fifty five.", "Going around, Skylark fourteen sixty nine."]
const WHO := [9, 18, 30, 2, 36, 24, 33, 21]

func run() -> Array:
	var f := []; var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var found := VoiceHost.find()
	if found.is_empty(): print("  no natural voices here (tools/get_voices.sh, tools/build_voice_host.sh): nothing measured"); return f
	for x in DirAccess.get_files_at(RadioVoices.CACHE) if DirAccess.dir_exists_absolute(RadioVoices.CACHE) else []: DirAccess.remove_absolute(RadioVoices.CACHE + "/" + x)
	var rv := RadioVoices.new(); tree.root.add_child(rv); var t0 := Time.get_ticks_msec(); rv.start(true)
	while not rv.ready_to_speak and Time.get_ticks_msec() - t0 < 60000: await tree.process_frame
	if not rv.ready_to_speak: rv.queue_free(); return ["the helper does not start"]
	print("  %s, %d cores: ready after %d ms, the newer voices are %s" % [OS.get_processor_name(), OS.get_processor_count(), Time.get_ticks_msec() - t0, "there" if RadioVoices.fresh_there else "NOT there"])
	var was := RadioVoices.fresh_on; var times := {"newer": [], "Kokoro": []}; var speech := {"newer": 0.0, "Kokoro": 0.0}; var most := 0; var late := 0
	for i in 40:
		var s: int = WHO[i / 2 % WHO.size()]; RadioVoices.fresh_on = i % 2 == 0; var kind := "newer" if RadioVoices.is_fresh(s) else "Kokoro"
		var t := Time.get_ticks_usec(); var key := rv.prepare(LINES[(i / 2 * 3 + i / 16) % LINES.size()], rv.resolve({"speaker": s, "tempo": 1.0 + 0.002 * (i / 2)}), 0)
		while rv.clip(key).is_empty() and not rv.has_failed(key) and Time.get_ticks_usec() - t < 60000000: await tree.process_frame
		if rv.clip(key).is_empty(): late += 1; continue
		times[kind].append((Time.get_ticks_usec() - t) / 1000000.0); speech[kind] += rv.clip(key).length; rv.host.ask_memory()
		for k in 6: await tree.process_frame
		most = maxi(most, rv.host.memory)
	for kind in times:
		var l: Array = times[kind]; l.sort(); if l.is_empty(): continue
		var sum := 0.0; for x in l: sum += x
		print("  %-6s %2d lines: from the order to the sound %.2f s in the middle, %.2f s at worst; %.2f s for one second of speech" % [kind, l.size(), l[l.size() / 2], l[-1], sum / speech[kind]])
	print("  memory of the helper: %d MB at most, %d MB at the end" % [most, rv.host.memory])
	RadioVoices.fresh_on = was
	if late > 0: f.append("%d lines never came" % late)
	if most > 900: f.append("the helper takes %d MB" % most)
	if most == 0: f.append("the helper does not say how much memory it takes")
	rv.host.stop(); rv.queue_free(); await tree.process_frame; return f
