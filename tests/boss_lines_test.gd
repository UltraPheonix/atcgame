extends RefCounted
## What people say in boss mode (boss/lines.gd, boss/voice.gd, boss/talk.gd): nobody repeats a sentence all evening, an answer fits what happened, and what somebody says changes nothing else of the evening.
##   (nothing)                          two evenings of an hour with a careful boss, and the single checks
##   --lines_min=60 --lines_seeds=2     how long and how many;  --lines_first=0;  --lines_level=normal
##   --lines_read                       prints everything that is said, to read it;  --lines_top the sentences that come most often
const Rig := preload("res://tests/boss_rig_test.gd")
const E := preload("res://tests/boss_evening_test.gd")
var fails := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)

## A careful boss who also talks: picks up the phone, answers whoever asks him, wants to know how it looks, how long it takes and how they are
class Talker extends BossBots:
	var r2 := RandomNumberGenerator.new()
	var asked := {}
	func tick(dt: float) -> void:
		_t -= dt; if _t > 0.0: return
		_t = HAND_S * b.rng.randf_range(0.8, 1.25)
		var l: Array = b.incidents.list.duplicate(); l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return _worth(x) > _worth(y))
		for i: Dictionary in l: if not i.get("asks", []).is_empty(): _answers(i, 0.93); return
		for i: Dictionary in l:
			if i._handed != "" and (b.time - i.t0 < 25.0 or i.tasks.any(func(t: Dictionary) -> bool: return t.state in ["going", "working"]) and i.waits != "you" and not i.large): continue
			var o: String = b.incidents.best_order(i, 0.93); if _useful(i, o): _do(i, o); return
		if not b.phones._wait.is_empty(): b.phones.pick_up(b.phones._wait[0].id); _t += 8.0; return
		if not b.decisions.is_empty(): b.answer(b.decisions[0].id, b.decisions[0].options[r2.randi() % 2 if b.decisions[0].kind == "call" else 0].id); return
		if not b.talk.waiting.is_empty(): var id: String = b.talk.waiting.keys()[0]; var q: Dictionary = b.talk.waiting[id]; b.talk.decide(id, q.options[r2.randi() % q.options.size()].id); return
		for i: Dictionary in l:
			for t: Dictionary in i.tasks: if t.state == "working" and b.staff.p.has(t.who) and not asked.has(i.id): asked[i.id] = true; b.talk.speak(t.who, ["sees", "long"][r2.randi() % 2]); return
		for d: String in ["APP", "TWR", "GND", "DEL"]: if b.time - float(asked.get(d, -9e9)) > 500.0 and b.staff.p.has(b.staff.seat[d]): asked[d] = b.time; b.talk.speak(b.staff.seat[d], "how"); return
		_quiet()

## An evening, and everything that was said in it: {said: [[t, who, text, how]], heard: [[t, who, text]] all channels, kinds, t0, score}
func evening(seed_: int, minutes: float, level := "normal", words := 0) -> Dictionary:
	seed(1); var r := Rig.new(); var b: BossBrain = await r.start({"seed": 100 + seed_, "boss_level": level, "boss_bot": "urgent", "hour": [16.5, 6.2, 19.0, 9.5][seed_ % 4], "weather": ["fair", "rain", "fair", "marginal"][seed_ % 4]})
	b.bot = Talker.new(b, "urgent"); if words != 0 and b.get("lines") != null: b.lines.rng.seed = words
	var o := {"said": [], "heard": []}; b.line.connect(func(who: String, t: String, how: String) -> void: o.said.append([b.time, who, t, how])); b.channels.said.connect(func(id: String, e: Dictionary) -> void: if e.how != "air" and e.how != "tape" and not e.me: o.heard.append([e.t, e.who, e.text, id]))
	r.go(minutes * 60.0); var all: Array = b.incidents.done + b.incidents.list; o.kinds = all.map(func(i: Dictionary) -> String: return i.kind); o.t0 = all.map(func(i: Dictionary) -> float: return snappedf(i.t0, 0.1)); o.score = b.day.mean().total; o.moods = b.staff.p.values().map(func(x: Dictionary) -> int: return int(x.mood + x.bond + x.tired))
	r.stop(); return o

static func long_ones(lines: Array) -> Array:
	var o := []; for l: Array in lines: if l[1] != "boss": for s: String in _split(l[2]): if s.split(" ", false).size() >= 5: o.append(s)
	return o
static func _split(t: String) -> Array:
	var o := []; var s := ""
	for k in t.length(): s += t[k]; if t[k] in ".!?" and (k + 1 >= t.length() or t[k + 1] == " "): o.append(s.strip_edges()); s = ""
	if s.strip_edges() != "": o.append(s.strip_edges())
	return o
## Which part of the long sentences has been said before in this evening
static func again(lines: Array) -> Dictionary:
	var n := {}; var l := long_ones(lines); for s: String in l: n[s] = n.get(s, 0) + 1
	var twice := 0; for s: String in n: twice += n[s] - 1
	var top := n.keys(); top.sort_custom(func(x: String, y: String) -> bool: return n[x] > n[y]); return {"share": twice / maxf(1.0, l.size()), "of": l.size(), "top": top.slice(0, 40).filter(func(s: String) -> bool: return n[s] > 1).map(func(s: String) -> String: return "%dx %s" % [n[s], s])}

func run() -> Array:
	var minutes := float(E.arg("lines_min", "60")); var first := int(E.arg("lines_first", "0")); var level := E.arg("lines_level", "normal"); var shares := []
	for s in range(first, first + int(E.arg("lines_seeds", "2"))):
		var o := await evening(s, minutes, level); var a := again(o.said); var h := again(o.heard); shares.append(a.share)
		print("  %s, evening %d: %d lines of your people, %d long sentences, %.1f %% said before; all channels %d, %.1f %%; %d incidents, score %.1f" % [level, s, o.said.size(), a.of, a.share * 100.0, h.of, h.share * 100.0, o.kinds.size(), o.score])
		if E.arg("lines_top") != "": print("     ", "\n      ".join(PackedStringArray(a.top)), "\n     channels: ", "\n      ".join(PackedStringArray(h.top.slice(0, 25))))
		if E.arg("lines_read") != "": for l: Array in o.said: print("     %5d %-9s %-6s %s" % [l[0], l[1], l[3], l[2]])
		ok(a.share < 0.10, "evening %d: %.0f of 100 long sentences are said a second time" % [s, a.share * 100.0])
	return fails
