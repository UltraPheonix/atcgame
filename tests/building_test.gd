extends RefCounted
## The tower's own systems: does each failure lead to what it should, and can a person put it right?
func run() -> Array:
	var f := []
	var ok := func(c: bool, t: String): if not c: f.append(t)
	var box := [Building.new()]; var b: Building = box[0]      # lambdas copy locals, so the current tower lives in a box
	var go := func(s: float):
		for i in int(s * 10.0): box[0].step(0.1)
	go.call(30.0)
	ok.call(b.alarms.is_empty(), "a healthy tower has alarms: %s" % [b.alarms.keys()])
	for id in PanelRegistry.P: ok.call(b.screen(id).state == "ok", "%s should work, is %s" % [id, b.screen(id)])
	for p in b.radio_sel: ok.call(b.radio(p).ok, "%s cannot talk" % p)
	# ---- mains fails: rooms go dark, computers never blink, generator takes the essential half in about 11 s
	b.fail_mains(); b.step(0.1)
	ok.call(not b.live("cab_lights") and not b.live("lights_s"), "lights stay on without mains")
	ok.call(b.screen("radar_twr").state == "ok" and b.on_battery(), "computers should run on battery")
	ok.call(b.emergency_lights(), "no emergency lights")
	var t := 0.0
	while not b.live("lights_s") and t < 60.0: b.step(0.1); t += 0.1
	ok.call(t > 6.0 and t < 14.0, "runway lights came back after %.1f s" % t)
	ok.call(not b.live("cab_lights"), "the generator should not feed the MAIN board"); ok.call(not b.on_battery(), "still on battery with the generator running")
	go.call(120.0); ok.call(b.fuel < Building.TANK_L, "generator burns nothing")
	b.restore_mains(); go.call(4.0); ok.call(b.live("cab_lights") and not b.on_gen, "does not go back to mains"); go.call(70.0); ok.call(b.gen == Building.Gen.OFF, "generator keeps running")
	ok.call(b.alarms.is_empty(), "alarms left after recovery: %s" % [b.alarms.keys()])
	# ---- the first generator refuses: the second one in the shed takes over, once somebody trusts it to
	b.break_part("gen_start"); b.fail_mains(); go.call(25.0); ok.call(not b.board.ESS and b.gen2 == Building.Gen.OFF, "generator 2 starts although its key is on OFF"); b.set_gen2_mode("RUN"); go.call(12.0); ok.call(b.source() == "gen2", "RUN does not start generator 2")
	b.restore_mains(); go.call(5.0); b.set_gen2_mode("AUTO"); go.call(75.0); b.reset_gen()
	b.break_part("gen_start"); b.fail_mains(); go.call(25.0); ok.call(b.gen == Building.Gen.FAILED and b.on_gen2 and b.live("lights_s") and b.radio(&"TWR").ok, "generator 2 does not take over")
	b.restore_mains(); go.call(75.0); ok.call(b.source() == "mains" and b.gen2 == Building.Gen.OFF, "generator 2 keeps running"); b.fix_part("gen_start"); b.reset_gen(); go.call(1.0)
	# ---- both generators refuse: batteries run down, the screens die, a person can save it
	b.break_part("gen_start"); b.break_part("gen2_start"); b.fail_mains(); go.call(20.0)
	ok.call(b.gen == Building.Gen.FAILED and b.alarms.has("gen_fail"), "a broken generator started"); ok.call(b.screen("radar_app").state == "ok", "battery should carry the radar")
	var mins := b.ups_minutes(); ok.call(mins > 15.0 and mins < 45.0, "battery lasts %.0f min" % mins)
	b.set_server("radar_b", false); b.set_breaker("rack_b", false); ok.call(b.ups_minutes() > 0.0 and b.ups_minutes() > mins - 1.0, "switching rack B off does not stretch the battery")
	go.call(60.0 * 60.0); ok.call(b.screen("radar_app").state == "dark", "screens still lit after an hour on battery"); ok.call(not b.radio(&"TWR").ok, "radio without any power")
	b.fix_part("gen_start"); b.reset_gen(); b.set_gen_mode("RUN"); go.call(15.0); ok.call(b.board.ESS, "a manual start does not bring power back: gen %s" % Building.Gen.keys()[b.gen])
	b.set_breaker("rack_b", true); b.set_server("radar_b", true); go.call(40.0); ok.call(b.screen("radar_app").state == "ok", "radar does not come back: %s" % b.screen("radar_app"))
	# ---- computers
	b = Building.new(); box[0] = b; b.break_part("radar_a"); go.call(1.0)
	ok.call(b.screen("radar_twr").state == "ok" and b.server_for("radar") == "radar_b", "B should take over from A"); b.break_part("radar_b"); go.call(1.0)
	var s := b.screen("radar_twr"); ok.call(s.state == "no_signal" and s.feed == "Radar tracking", "both radar servers down: %s" % s); ok.call(b.screen("asde_twr").state == "ok", "ground radar should not care")
	b.restart_server("radar_b"); go.call(10.0); ok.call(b.screen("radar_twr").state == "no_signal", "a server is back at once"); go.call(16.0); ok.call(b.screen("radar_twr").state == "ok", "restart does not cure a hung server")
	b.set_server("net_a", false); b.set_server("net_b", false); go.call(1.0); ok.call(b.screen("strips_twr").feed == "Network" and b.screen("emergency").state == "ok", "network down is not noticed")
	ok.call(not b.radio(&"TWR").ok, "voice switch without network"); b.set_radio(&"TWR", "STANDBY"); ok.call(b.radio(&"TWR").ok, "standby radio must work without computers")
	b.set_server("net_a", true); go.call(10.0); b.trip("desk_twr"); ok.call(b.screen("asde_twr").state == "dark" and b.screen("asde_gnd").state == "ok" and b.breakers.desk_twr == "tripped", "tripped desk"); b.set_breaker("desk_twr", true); ok.call(b.live("desk_twr"), "breaker does not reset")
	# ---- heat
	b = Building.new(); box[0] = b; b.break_part("cooling"); t = 0.0
	while b.servers.radar_a.state != Building.Srv.HOT and t < 3600.0: b.step(0.5); t += 0.5
	ok.call(t > 180.0 and t < 900.0, "racks shut down %.0f s after cooling fails" % t); ok.call(b.alarms.has("rack_hot"), "no heat alarm")
	b.fix_part("cooling"); t = 0.0
	while not b.running("radar_a") and t < 900.0: b.step(0.5); t += 0.5
	ok.call(t < 300.0, "racks need %.0f s to recover" % t)
	# ---- weather on the glass
	b = Building.new(); box[0] = b; b.damp = 0.98; b.outside_temp = 3.0; go.call(150.0); ok.call(b.fog_glass > 0.6, "windows stay clear on a cold wet night: %.2f" % b.fog_glass); b.set_knob("glass_heat", true); go.call(60.0); ok.call(b.fog_glass < 0.05, "window heating does nothing: %.2f" % b.fog_glass)
	# ---- every circuit matters
	for c in Building.CIRCUITS: ok.call(b._draw(c) >= 0.0 and Building.CIRCUITS[c][1] in ["MAIN", "ESS", "UPS"], "circuit %s" % c)
	var total: float = b.load_kw.MAIN; ok.call(total < Building.MAINS_LIMIT, "mains overloaded in normal use: %.0f kW" % total)
	return f
