extends RefCounted
## The simulation is the same with the same seed. Plays half an hour with full traffic (all desks by colleagues, one crew in trouble after the other), writes down every five seconds where every
## plane and every car is and everything that was said and reported, and does it twice: both must be equal to the last digit. For comparing two versions of the game:
##   --same_out=FILE      writes the diary: run it in both trees and compare the two files    --same_min=30    --same_seed=21    --same=sim,boss
const Rig := preload("res://tests/boss_rig_test.gd")
var a := {}
var diary := PackedStringArray()
var on := false
func note(t: String) -> void: if on: diary.append("%.1f %s" % [Sim.time, t])
func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var fails := []; var minutes := float(a.get("same_min", "30")); var all := PackedStringArray()
	Bus.radio_message.connect(func(m: Dictionary) -> void: note("radio %s %s: %s" % [m.get("from", ""), m.get("callsign", ""), m.get("text", "")])); Bus.alert_raised.connect(func(x: Dictionary) -> void: note("alert %s %s" % [x.level, x.text])); Bus.toast.connect(func(t: String, k: String) -> void: note("toast %s %s" % [k, t]))
	Bus.phase_changed.connect(func(ac: Aircraft, o: int, n: int) -> void: note("%s phase %d to %d" % [ac.callsign, o, n])); Bus.command_executed.connect(func(ac: Aircraft, c: Dictionary) -> void: note("%s does %s" % [ac.callsign, c.get("t", "")])); Bus.runway_config_changed.connect(func(c: Dictionary) -> void: note("runways %s" % c))
	for what in a.get("same", "sim,boss").split(","):
		var two := []
		for round_ in (1 if a.has("same_out") else 2):
			diary = PackedStringArray(); on = true; seed(7)
			if what == "sim": _play(minutes)
			else: await _boss(minutes)
			on = false; two.append(diary); print("  %s, %.0f minutes: %d lines, sum %s" % [what, minutes, diary.size(), "\n".join(diary).md5_text()])
		all.append("=== " + what); all.append_array(two[0])
		if two.size() == 2 and two[0] != two[1]:
			for i in mini(two[0].size(), two[1].size()): if two[0][i] != two[1][i]: fails.append("%s is not the same twice, line %d: \"%s\" and \"%s\"" % [what, i, two[0][i], two[1][i]]); break
	if a.has("same_out"): var f := FileAccess.open(a.same_out, FileAccess.WRITE); f.store_string("\n".join(all)); f.close()
	return fails
func _where() -> void:
	for ac in Sim.aircraft: diary.append("%s %s %s %.6f %.6f %.5f %.5f %.4f %s %s %s" % [ac.id, ac.callsign, ac.pos, ac.pos.x, ac.pos.z, ac.heading, ac.ias, ac.gs, ac.phase, ac.controller, ac.request])
	for v in Sim.vehicles: diary.append("car %s %s %s" % [v.get("id", ""), v.get("kind", ""), v.get("pos", "")])
	diary.append("score %s landed %d departed %d alerts %d wind %.4f %.4f" % [Sim.score.get("points", 0), Sim.landed, Sim.departed, Sim.alerts.size(), Sim.wx.wind_dir, Sim.wx.wind_kt])
func _play(minutes: float) -> void:
	Game.start_shift({"seed": int(a.get("same_seed", "21")), "hour": 16.0, "weather": "rain", "traffic": 0.9, "minutes": 0.0, "events": true, "dynamic_weather": true, "living": true, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); var kinds := ["medical", "bird", "engine", "low_fuel", "gear"]
	for i in int(minutes * 600.0):
		Sim.step(0.1); Radio._process(0.1)
		if i % 50 == 49: _where()
		if i % 3600 == 1800 and Sim.events != null: note("trouble: %s" % Sim.events.trigger(kinds[i / 3600 % kinds.size()]))
	Game.to_menu()
func _boss(minutes: float) -> void:
	var r := Rig.new(); var b: BossBrain = await r.start({"seed": 103, "boss_level": "hard", "boss_bot": "trust", "hour": 16.5, "weather": "fair"}, false); var k := 0.0
	while k < minutes * 60.0: r.go(5.0); k += 5.0; _where(); diary.append("open %s" % str(b.incidents.list.map(func(i: Dictionary) -> String: return "%s %s" % [i.kind, i.state])))
	r.stop()
