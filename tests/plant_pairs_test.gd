extends "res://tests/plant_test.gd"
## Two troubles at once and nobody who helps: however they meet, both end, the alarms go out and every machine is well again.
const PAIRS := [["power_cut_gen_fails", "cooling_fails"], ["power_cut_gen_fails", "radio_down"], ["power_cut_gen_fails", "server_hang"], ["power_cut_gen_fails", "fuel_pump"], ["power_cut_gen_fails", "battery_string"], ["power_cut_gen_fails", "pump_stops"], ["power_cut_gen_fails", "hall_smoke"],
	["power_cut_gen_fails", "aerial_wet"], ["power_cut_gen_fails", "radar_motor"], ["power_cut", "line_fails"], ["power_cut", "transformer_hot"], ["line_fails", "transformer_hot"], ["brownout", "line_fails"], ["cooling_fails", "water_leak"], ["pump_stops", "chiller_trips"], ["water_air", "water_filter"],
	["radio_down", "tx_stuck"], ["radio_down", "fibre_cut"], ["radar_down", "fibre_cut"], ["radar_down", "hall_smoke"], ["card_fails", "server_hang"], ["hose_pressure", "hall_smoke"], ["breaker_trips", "cooling_fails"], ["mast_stuck", "fibre_cut"]]

func run() -> Array:
	await begin()
	for q in PAIRS:
		fresh(); s.trouble.trigger(q[0]); go(5.0); s.trouble.trigger(q[1]); var t := 0.0; var n := " and ".join(q)
		while t < 1500.0 and not s.trouble.running.is_empty(): go(10.0); t += 10.0
		check(s.trouble.running.is_empty(), "%s: still there after 25 minutes: %s" % [n, s.trouble.running.map(func(x): return x.kind)]); t = 0.0
		while t < 400.0 and not (b.alarms.is_empty() and w.status().all(func(l): return l.state == "ok" or l.todo.begins_with("Nothing"))): go(10.0); t += 10.0
		check(b.alarms.is_empty(), "%s: alarms that stay: %s" % [n, b.alarms.keys()])
		for l in w.status(): check(l.state == "ok" or l.todo.begins_with("Nothing"), "%s: %s, \"%s %s\"" % [n, l.name, l.text, l.todo])
		check(points <= 0 or "power_cut" in q, "%s: %d points for watching" % [n, points])
	await finish(); return f
