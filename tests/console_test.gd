extends RefCounted
## The service console: understands what people type, does it, warns before harm, and suggests the cure for each trouble.
func run() -> Array:
	var f := []; var ok := func(c: bool, t: String): if not c: f.append(t)
	var b := Building.new(); var a := AirportField.new(1); var c := TowerConsole.new(b, a)
	var box := [b]; var go := func(s: float): for i in int(s * 10.0): box[0].step(0.1)
	var say := func(t: String) -> String: return "\n".join(c.run(t).map(func(l): return "%s|%s" % [l.kind, l.text]))
	for h in ["help", "status", "power", "breakers", "radio", "airport", "ping", "log", "server radar b", "server ground radar", "server recorder"]:
		var r: Array = c.run(h); ok.call(r.size() >= 1 and not r.any(func(l): return l.kind == "bad"), "%s: %s" % [h, r]); for l in r: ok.call(l.text.length() <= 100 and not "%" + "s" in l.text, "%s is too long: %s" % [h, l.text])
	for w in [["radar b", "radar_b"], ["RADAR_B", "radar_b"], ["radar tracking b", "radar_b"], ["ground radar", "surface"], ["radar", "radar_a"], ["weather server", "wx"], ["net a", "net_a"], ["banana", ""]]: ok.call(c.find_server(w[0]) == w[1], "%s means %s" % [w[0], c.find_server(w[0])])
	ok.call(say.call("banana").begins_with("bad"), "nonsense is accepted"); ok.call(say.call("restart banana").begins_with("bad"), "restarts a banana")
	# a hung computer: the console suggests the cure and it works
	b.break_part("radar_b"); go.call(1.0); ok.call(c.suggest()[0] == "restart radar b", "suggests %s" % [c.suggest()]); c.run(c.suggest()[0]); go.call(26.0); ok.call(b.running("radar_b"), "restart does not help")
	# the standby copies first, then takes over without losing the picture
	ok.call("copying" in say.call("switch radar"), "switched to a standby without a copy: %s" % b.info.radar_b); go.call(45.0); ok.call(say.call("switch radar").begins_with("ok") and b.server_for("radar") == "radar_b", "switch: %s" % b.server_for("radar"))
	ok.call(b.screen("radar_twr").state == "ok", "picture lost"); b.set_server("radar_b", false); go.call(0.5); ok.call(b.server_for("radar") == "radar_a", "nobody takes over")
	# harm needs a second try
	ok.call(say.call("stop radar a").begins_with("warn") and b.running("radar_a"), "stopped the last radar without asking"); c.run("stop radar a"); ok.call(not b.running("radar_a"), "the second try does nothing")
	# updates
	b = Building.new(); box[0] = b; c = TowerConsole.new(b); b.info.flight_a.newest = 14; b.info.flight_b.newest = 14
	ok.call(b.hang_risk("flight_a") > 0.2, "old software is harmless"); var steps := []
	for i in 12:
		var s: Array = Array(c.suggest()).filter(func(x): return x.begins_with("update") or x.begins_with("switch"))
		if s.is_empty(): 
			if b.info.flight_a.release == 14 and b.info.flight_b.release == 14: break
		else: steps.append(s[0]); c.run(s[0])
		for k in 700: b.step(0.1); ok.call(b.screen("strips_twr").state == "ok", "an update by the book lost the picture") if k % 50 == 0 else null
	ok.call(b.info.flight_a.release == 14 and b.info.flight_b.release == 14, "following the suggestions does not finish the updates: %s" % [steps]); ok.call(steps.size() <= 5, "too many steps: %s" % [steps])
	# breakers and radio
	b.trip("lift"); ok.call(c.suggest()[0] == "breaker lift on", "tripped lift: %s" % [c.suggest()]); c.run("breaker lift on"); ok.call(b.live("lift"), "lift stays off"); c.run("breaker cab lights off"); ok.call(not b.live("cab_lights"), "cab lights stay on")
	b.break_part("radio_main"); ok.call(c.suggest().has("radio tower standby"), "radio: %s" % [c.suggest()]); c.run("radio tower standby"); ok.call(b.radio(&"TWR").ok, "tower is still silent")
	b.info.voice_a.newest = 20; ok.call(not Array(c.suggest()).any(func(x): return x.begins_with("switch voice")), "suggests an update while the radio is down")
	b.fail_mains(); go.call(20.0); var load_line: String = c.run("power")[2].text; ok.call("of 80 kW" in load_line and not " 0.0 of" in load_line, "generator load: %s" % load_line)
	ok.call(b.journal.size() > 5 and b.recording(), "journal %d" % b.journal.size()); ok.call(c.complete("rest") == "restart" and c.complete("restart ra") == "restart radar a", "completion: %s / %s" % [c.complete("rest"), c.complete("restart ra")])
	return f
