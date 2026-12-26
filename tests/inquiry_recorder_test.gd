extends RefCounted
## The recorder: does a replayed moment match what happened, does it stay small, and what does it cost.
const Kit := preload("res://tests/flight_kit_test.gd")
const Recorder := preload("res://inquiry/recorder.gd")
const P := Aircraft.Phase
var out := []

func bad(t: String) -> void:
	if out.size() < 20: out.append(t)

func run() -> Array:
	_truth(); _load()
	return out

## Follows one landing and compares the tape with the real thing at times between its samples.
func _truth() -> void:
	Kit.fresh(); var r := Recorder.new(); r.attach()
	var f := Airport.final_point("27R", 3.0)
	var a := Kit.arrival("TRU1", "A320", "KELPP", "3", {"phase": P.FINAL, "approach_runway": "27R", "pos": Vector3(f.x, Airport.glide_y(3.0 * 1852.0), f.z), "controller": &"TWR", "checked_in": true})
	Sim.execute(a, {"t": "LAND", "runway": "27R"})
	var truth := []; var worst := 0.0; var wh := 0.0; var wp := 0.0
	for i in 2400:
		Sim.step(0.05); r.tick()
		truth.append([Sim.time, a.pos, a.heading, a.pitch, a.phase])
	var tr = r.rec.tracks[a.id]
	for x in truth:
		if x[0] < tr.first_t() + 0.3 or x[0] > tr.last_t() - 0.3: continue
		var e: float = tr.pos(x[0]).distance_to(x[1])
		if e > worst: worst = e
		wh = maxf(wh, absf(Units.turn(tr.val(x[0], 4), x[2]))); wp = maxf(wp, absf(tr.val(x[0], 6) - x[3]))
	print("    replay error: %.2f m, heading %.2f, pitch %.2f; %d samples in %d s, %d bytes" % [worst, wh, wp, tr.size(), int(Sim.time), r.bytes()])
	if worst > 0.8: bad("replay is off by %.2f m" % worst)
	if wh > 1.5 or wp > 0.8: bad("replay attitude off: heading %.2f pitch %.2f" % [wh, wp])
	if tr.orders.size() != 1 or tr.orders[0].cmd.t != "LAND" or tr.orders[0].by != "you": bad("instruction not recorded: %s" % [tr.orders])
	if r.rec.of("phase").is_empty(): bad("no phase changes on the tape")
	r.detach()

## A busy hour with every module: memory must stop growing and a frame must stay cheap.
func _load() -> void:
	seed(5)
	var c := {"seed": 11, "hour": 8.0, "weather": "fair", "traffic": 1.0, "minutes": 100000.0, "flow": "WEST", "events": true, "dynamic_weather": true, "modules": true}
	Game.config = Game.DEFAULT_CONFIG.duplicate(true); Game.config.merge(c, true); Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	var r := Recorder.new(); r.attach()
	Sim.reset(c); Sim.set_process(false); Sim._radio_steps = Radio.has_method("step")
	var us := 0; var n := 0; var peak := 0; var sizes := []; var most := 0; var slow := []
	for i in 9600: # 16 minutes; one tick here carries what about eleven real frames share
		Sim.step(0.1)
		var t0 := Time.get_ticks_usec(); r.tick(); var d := Time.get_ticks_usec() - t0
		if i > 2000: us += d; n += 1; slow.append(d)
		most = maxi(most, Sim.aircraft.size())
		if i % 1200 == 1199: sizes.append(r.bytes()); peak = maxi(peak, r.bytes())
	slow.sort(); us = 0; n = int(slow.size() * 0.98) # the rest is the machine doing something else
	for i in n: us += slow[i]
	print("    recorder: %.1f us per tick of 0.1 s, 98 percent under %d us, worst %d us, up to %d aircraft; memory %s kB; clips %d" % [us / float(n), slow[n - 1], slow[-1], most, ", ".join(sizes.map(func(b): return str(b / 1024))), r.clips.size()])
	if us / float(n) > 200.0: bad("the recorder costs %.0f us a tick" % (us / float(n)))
	if peak > 12 * 1024 * 1024: bad("the tape grew to %d kB" % (peak / 1024))
	if sizes[-1] > sizes[4] * 1.6: bad("the tape keeps growing: %s" % [sizes])
	if r.rec.of("radio").is_empty() and Radio.has_method("step"): bad("no radio calls on the tape")
	for t in r.rec.tracks.values(): if t.at(Sim.time - Recorder.WINDOW - 45.0) > 70: bad("%s still has %d samples older than the window" % [t.callsign, t.at(Sim.time - Recorder.WINDOW - 45.0)])
	r.detach()
