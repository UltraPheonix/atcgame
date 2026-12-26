extends RefCounted
## A real shift worked by the AI controllers: every transmission is checked for leftovers, overlaps, and calls that lead nowhere.
## --minutes=20  --print=60 (lines of transcript)  --play=TWR (that position belongs to a silent player)
func run() -> Array:
	var f := []; var arg := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="): arg[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	if Sim.get("ai") == null and not ResourceLoader.exists("res://sim/ai_controllers.gd"): print("  simulation not built yet, skipped"); return f
	var bad := RegEx.create_from_string("[{}%<>\\d]|\\bnull\\b|,\\s*[,.]|  |-1|\\b[A-Z]{3,}\\b"); var kinds := {}; var by := {}; var unheard := [0]; var open := {}; var over := [0]; var words := [0.0]; var longest := ["", 0.0]
	var on_msg := func(m):
		by[m.pos] = by.get(m.pos, 0) + 1; var k: String = m.from + " " + m.kind + (" repeat" if m.get("repeat", 0) > 0 else ""); kinds[k] = kinds.get(k, 0) + 1; words[0] += m.dur
		if m.dur > longest[1]: longest[0] = m.text; longest[1] = m.dur
		if m.from != "" and m.spoken != "" and bad.search(m.spoken) != null and f.size() < 25: f.append("%s: %s" % [m.kind, m.spoken])
		if (m.text.contains("{") or m.text.contains("%")) and f.size() < 25: f.append("text: " + m.text)
	var na := func(ac, pos): unheard[0] += 1; if unheard[0] < 6: print("  no answer: ", ac.callsign, " called on ", pos, " while with ", ac.controller, " emergency '", ac.emergency, "'")
	var st := func(m): open[m.pos] = open.get(m.pos, 0) + 1; if open[m.pos] > 1: over[0] += 1
	var en := func(m): open[m.pos] = open.get(m.pos, 0) - 1
	Bus.radio_message.connect(on_msg); Radio.no_answer.connect(na); Bus.transmission_started.connect(st); Bus.transmission_ended.connect(en)
	var staff := {}
	for p in Airport.POSITIONS: staff[p] = "PLAYER" if arg.get("play", "").split(",").has(String(p)) else "AI"
	Game.start_shift({"seed": int(arg.get("seed", "7")), "hour": 9.0, "weather": arg.get("wx", "fair"), "traffic": 0.8, "minutes": 600.0, "events": true, "dynamic_weather": true, "staffing": staff})
	Sim.running = false; var mins := float(arg.get("minutes", "20")); var t0 := Time.get_ticks_msec(); var us := 0; var peak := {}
	for i in int(mins * 600.0):
		Sim.step(0.1)
		if i % 50 == 0:
			for p in Radio.channels: peak[p] = maxi(peak.get(p, 0), Radio.queue_len(p))
	for i in 2000: var a := Time.get_ticks_usec(); Radio.step(0.0); us += Time.get_ticks_usec() - a
	var n := int(arg.get("print", "40")); var from := maxi(0, Radio.log.size() / 2 - n / 2)
	for m in Radio.log.slice(from, from + n): print("  %5d %s %s %s" % [m.time, m.pos, ("> " if m.from == "ATC" else "  < "), m.text])
	print("  ", by, " in ", mins, " min, longest queues ", peak, ", talking ", roundi(words[0] / (mins * 60.0 * 4.0) * 100.0), "% of the time, unanswered ", unheard[0]); print("  ", kinds); print("  longest (%.0f s): %s" % [longest[1], longest[0]]); print("  departed ", Sim.get("departed"), " landed ", Sim.get("landed"), "  Radio.step %.0f us, whole run %d ms" % [us / 2000.0, Time.get_ticks_msec() - t0])
	if over[0] > 0: f.append("%d overlapping transmissions" % over[0])
	if by.is_empty(): f.append("nobody said anything")
	Bus.radio_message.disconnect(on_msg); Radio.no_answer.disconnect(na); Bus.transmission_started.disconnect(st); Bus.transmission_ended.disconnect(en); Game.to_menu()
	return f
