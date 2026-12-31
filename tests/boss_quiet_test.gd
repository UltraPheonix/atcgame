extends RefCounted
## The desk of the boss is not a chatter box. Small work is done without a word, a caller says once what he wants, nobody offers to "take care of it", and the voices leave room to think.
## The owner, who played it: "the constant 'I can just take care of them' ... is weird" and "each time someone calls they say what they need twice".
##   --quiet_seed=3   which evening      --quiet_all   write down everything that is said
const Rig := preload("res://tests/boss_rig_test.gd")
const MINUTES := 30.0
const MOST := 3.4                        ## lines a minute, the answers to his own orders too (the test boss gives nearly two a minute)
const ALONE := 1.9                       ## and those that people say without being asked
const BUSY := 9                          ## and in the worst minute
var fails := []
var heard := []
var b: BossBrain

func ok(yes: bool, what: String) -> void: if not yes: fails.append(what)
func arg(n: String, d := "") -> String:
	for a in OS.get_cmdline_user_args(): if a == "--" + n: return "1"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return d
func _line(who: String, text: String, how: String) -> void: heard.append({"t": b.time, "who": who, "text": text, "how": how, "answer": b.incidents._given != given or b.bot != null and b.bot.get("busy") == true}); given = b.incidents._given
var given := 0

func run() -> Array:
	await calls(); await evening(); return fails

## Every kind of call: he lifts the handset and hears it once
func calls() -> void:
	var r := Rig.new(); b = await r.start({"seed": 7, "boss_level": "normal", "hour": 10.0, "weather": "fair"}, true); b.mute = false; b.line.connect(_line); r.go(5.0)
	for n in BossPhones.CALLS.size():
		b.decisions.clear(); b.phones._wait.clear(); var c: Array = BossPhones.CALLS[n]; b.phones._wait.append({"id": 900 + n, "who": c[0], "about": c[1], "text": c[2], "opts": c[3], "t": b.time, "left": 60.0}); heard.clear()
		b.phones.pick_up(900 + n); r.go(3.0); var l := heard.filter(func(h: Dictionary) -> bool: return h.who == c[0]); ok(l.size() == 1, "%s says %d times what he wants: %s" % [c[0], l.size(), l.map(func(h: Dictionary) -> String: return h.text)])
	stuck(r); r.stop()

## A plane with a flat tyre stands where it stands: nobody tells it to go on, and it says so when somebody does
func stuck(r: Rig) -> void:
	var a: Aircraft = null
	for i in 600:
		var l := Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.phase in [Aircraft.Phase.TAXI_IN, Aircraft.Phase.TAXI_OUT] and x.gs > 5.0)
		if not l.is_empty(): a = l[0]; break
		r.go(1.0)
	if a == null: fails.append("no plane taxies in ten minutes"); return
	b.incidents.real._halt(a, true); var said := []; var f := func(m: Dictionary) -> void: if m.get("callsign") == a.callsign: said.append(m.text)
	Bus.radio_message.connect(f); r.go(120.0)
	Bus.radio_message.disconnect(f); ok(not said.any(func(t: String) -> bool: return "taxi" in t.to_lower() and "continue" in t.to_lower()), "a plane with a flat tyre is told to go on: %s" % [said])
	b.incidents.real._halt(a, false); ok(not a.tags.has("stuck"), "it stays stuck")

func evening() -> void:
	heard.clear(); var r := Rig.new(); b = await r.start({"seed": 100 + int(arg("quiet_seed", "3")), "boss_level": "normal", "boss_bot": "urgent", "hour": 16.5, "weather": "fair"}, true); b.mute = false; b.line.connect(_line)
	r.go(MINUTES * 60.0); var per := {}; var same := {}
	for h: Dictionary in heard:
		per[int(h.t / 60.0)] = per.get(int(h.t / 60.0), 0) + 1; same[h.text] = same.get(h.text, 0) + 1; if arg("quiet_all") != "": print("HEARD %s %-9s %-6s %s" % [b.clock(h.t), h.who, h.how, h.text])
		for w: String in ["take care of them", "don't have to ask me", "without a word from you", "let me do these"]: ok(not w in String(h.text).to_lower(), "%s offers again: %s" % [h.who, h.text])
	var alone := heard.filter(func(h: Dictionary) -> bool: return not h.answer).size() / MINUTES; ok(alone <= ALONE, "%.1f lines a minute that nobody asked for, at most %.1f" % [alone, ALONE])
	var all: Array = b.incidents.done + b.incidents.list; print("QUIET %d lines in %d minutes, %.1f a minute, %.1f of them unasked, worst minute %d; %d incidents, %d large, score %.0f" % [heard.size(), int(MINUTES), heard.size() / MINUTES, alone, per.values().max() if not per.is_empty() else 0, all.size(), all.filter(func(i: Dictionary) -> bool: return i.large).size(), b.day.mean().total])
	ok(heard.size() / MINUTES <= MOST, "%.1f lines a minute, at most %.1f" % [heard.size() / MINUTES, MOST]); ok(per.is_empty() or per.values().max() <= BUSY, "%d lines in one minute" % per.values().max())
	for t: String in same: ok(same[t] < 3 or t.split(" ").size() < 5, "said %d times: %s" % [same[t], t])
	ok(heard.size() > 8, "nobody says anything any more (%d lines)" % heard.size()); r.stop()
