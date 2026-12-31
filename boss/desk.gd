class_name BossDesk
extends RefCounted
## The real things on the desk top: phones, microphone, covers, key, lights. The same functions as everywhere, wired to buttons one can press.

const NAMES := {"phone_1": ["Telephone, line 1", "phone"], "phone_2": ["Telephone, line 2", "phone"], "red_line": ["Red telephone to Center", "phone"], "mic": ["Hand microphone", "mic"], "crash_alarm": ["Fire engines", "cover"], "close_n": ["Close runway 09L/27R", "cover"], "close_s": ["Close runway 09R/27L", "cover"], "lights": ["Runway lights", "knob"], "gen_start": ["Generator", "key"], "evacuate": ["Everybody out of the tower", "cover"], "call_lamp": ["Somebody wants you", "lamp"]}
const SAYS := {
	"all": [["storm", "There's a storm coming. Tie everything down", "ramp_storm"], ["thanks", "Well done, everybody", ""], ["calm", "One thing at a time. We've got this", ""]],
	"technicians": [["cool", "Check the cooling first", "cooling"], ["thanks", "Good work down there", ""]], "airfield": [["look", "Keep your eyes on the runways", "runway"], ["thanks", "Good work out there", ""]], "fire": [["ready", "Stand ready", "ready"], ["down", "Stand down, thank you", "down"]],
	"ramp": [["inside", "Everybody off the apron", "ramp_storm"], ["go", "You can go back out on the apron", ""]], "snow": [["ready", "Fill up and wait by the runway", ""], ["thanks", "Thank you, snow team", ""]], "tower": [["slow", "Give them more space for a while", "slow"], ["thanks", "That was good work, everybody", ""]],
}
var b: BossBrain
var alarm_level := 0
var evacuated := false
var _open := {}
var _spoke := {}

func _init(brain: BossBrain) -> void: b = brain
func items() -> Array:
	var w := b.phones.waiting(); var red := w.filter(func(c): return c.line == "red"); var out := w.filter(func(c): return c.line != "red")
	return NAMES.keys().map(func(id):
		var v: Variant = false
		match id:
			"phone_1": v = out.size() > 0
			"phone_2": v = out.size() > 1
			"red_line": v = red.size() > 0
			"crash_alarm": v = alarm_level
			"close_n": v = Sim.closed_runways.has("09L/27R")
			"close_s": v = Sim.closed_runways.has("09R/27L")
			"lights": v = int(Game.lighting.rwy["09L/27R"])
			"gen_start": v = b.w.bld.gen_mode if b.w.bld != null else "AUTO"
			"evacuate": v = evacuated
			"call_lamp": v = b.incidents.list.any(func(i): return i.waits == "you" and i.level == "danger")
		return {"id": id, "name": NAMES[id][0], "kind": NAMES[id][1], "value": v, "ok": true, "why": "", "covered": NAMES[id][1] == "cover" and not _open.get(id, false), "note": ""})
func lift(id: String, on: bool) -> void: _open[id] = on; b.touch("desk")
func use(id: String, value: Variant = true, sure := false) -> Dictionary:
	if NAMES.get(id, ["", ""])[1] == "cover" and not _open.get(id, false): return b.no("Lift the cover first.")
	b.touch("desk")
	match id:
		"close_n", "close_s": var p := "09L/27R" if id == "close_n" else "09R/27L"; return b.runways.close(p, 0, "Closed by the boss", sure) if value else b.runways.open(p, sure)
		"lights": for p in Game.lighting.rwy: Game.set_lighting("rwy", int(value), p)
		"gen_start": if b.w.bld != null: b.w.bld.set_gen_mode(String(value))
		"crash_alarm": return alarm(int(value))
		"evacuate":
			if value and not sure: return b.ask_sure("Then everybody leaves the tower, and nobody talks to the planes. Are you sure?")
			evacuated = bool(value); for d in ["DEL", "GND", "TWR", "APP"]: b.w.desk_empty(d, evacuated)
			if evacuated: b.day.hit("on_time", 6.0, "The tower was cleared"); b.w.stop_until = maxf(b.w.stop_until, Sim.time + 600.0)
			for i in b.incidents.list: if i.kind == "hall_smoke": i._safe = evacuated
		"phone_1", "phone_2", "red_line": var w := b.phones.waiting().filter(func(c): return (c.line == "red") == (id == "red_line")); var k := 1 if id == "phone_2" else 0; return b.phones.pick_up(w[k].id) if w.size() > k else b.no("Only the dial tone.")
	return b.yes("Done.")
func alarm(level: int) -> Dictionary:
	alarm_level = clampi(level, 0, 2); var x: Dictionary = b.staff.p.chief
	if level == 0: if b.w.f != null: b.w.f.fire_return(0.0)
	if level == 0: return b.yes("Standing down.", "chief")
	var said_ := b.ops.alarm(level); if said_ != "": return b.yes(said_, "chief")
	if b.w.f != null: b.w.f.call_fire(3 if level == 2 else 2)
	for i in b.incidents.list: if i.team == "fire" and i._needs.any(func(n): return n.role == "fire" and not n.done and n.task == 0) and x.task.is_empty(): b.incidents.order(i.id, "send:chief"); return b.yes("All engines are rolling." if level == 2 else "We stand ready.", "chief")
	if level == 2 and not b.incidents.list.any(func(i): return i.team == "fire"): b.day.hit("safety", 1.0, "The fire engines went out for nothing")
	return b.yes("All engines are rolling. Where to?" if level == 2 else "We stand ready.", "chief")
func channels() -> Array: return SAYS.keys().map(func(c): return {"id": c, "name": {"all": "Everybody", "technicians": "Technicians", "airfield": "Airfield", "fire": "Fire and rescue", "ramp": "Ramp", "snow": "Snow team", "tower": "Controllers"}[c], "says": SAYS[c].map(func(s): return {"id": s[0], "label": s[1], "note": ""})})
func speak(channel: String, say: String) -> Dictionary:
	for s in SAYS.get(channel, []):
		if s[0] != say: continue
		if b.time - _spoke.get(channel + say, -999.0) < 300.0: return b.yes("Yes, we heard you.", "liaison")
		_spoke[channel + say] = b.time; b.say("boss", s[1] + ".", "radio")
		match s[2]:
			"ramp_storm": for i in b.incidents.list: if i.kind == "ramp_storm" and not i._used.has("tell:indoors"): return b.incidents.order(i.id, "tell:indoors")
			"ready": return alarm(1)
			"down": return alarm(0)
			"slow": b.runways.set_rate(maxi(16, b.runways.rate - 6))
			"": for id in b.staff.p: if channel == "all" or BossStaff.CAN.get({"technicians": "tech", "airfield": "airfield", "fire": "fire", "ramp": "ramp", "snow": "snow"}.get(channel, ""), {}).has(id): b.staff.p[id].mood = minf(100.0, b.staff.p[id].mood + 3.0)
		return b.yes("Understood.", {"technicians": "olav", "airfield": "ops1", "fire": "chief", "ramp": "ramp", "snow": "snow", "tower": b.tower()}.get(channel, "liaison"))
	return b.no("Say that again?")
