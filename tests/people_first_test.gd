extends RefCounted
## The first pictures of a shift: nobody who sets off may hold up the picture until the whole building has been felt out for him (people/ways.gd). He waits for it, and it goes on bit by bit.
##   --part=desk,lift,boss     --first_pictures=600
const MOST := 30.0                     ## ms that people.gd may take in one picture. Before: 220 at the Tower desk, 440 at the desk of the boss
var f := []
var tree: SceneTree
var P: People
var main: Node3D

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var only := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): only = a.trim_prefix("--part=")
	Game.free.path = "user://first_airport.json"; main = load("res://core/main.gd").new(); tree.root.add_child(main)
	for i in 10: await tree.process_frame
	P = People.it
	for part in ["desk", "lift", "boss"]:
		if only != "" and not part in only.split(","): continue
		var n := f.size(); await call("_" + part); print("  %-6s %s" % [part, "ok" if f.size() == n else "FAILED"])
	P.set_process(true); Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame; Keep.erase(Game.free.path); return f
func check(ok: bool, what: String) -> void: if not ok: f.append(what)

## ms this program has really worked (the kernel counts in steps of 4): what the other programs take from the computer does not count, where the system can tell
static func worked() -> float:
	var s := FileAccess.open("/proc/self/schedstat", FileAccess.READ); return int(s.get_line().get_slice(" ", 0)) / 1e6 if s != null else Time.get_ticks_usec() / 1000.0

## Lets the first pictures of a shift pass and watches what the people cost in each of them
func _watch(what: String, n := 600) -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--first_pictures="): n = int(a.trim_prefix("--first_pictures="))
	P._floors.clear(); P.ways = PeopleWays.new(P.tower, People.CAB); P.set_process(false); var v := []; var walks := []; var was := {}; var ready_in := -1; var crew_in := -1
	for i in n:
		await tree.process_frame; var t := Time.get_ticks_usec(); var w := worked(); P._process(1.0 / 60.0); v.append([snappedf(minf((Time.get_ticks_usec() - t) / 1000.0, worked() - w + 4.0), 0.1), i])
		if ready_in < 0 and P.ways.ready: ready_in = i
		if crew_in < 0 and People.boss != null and not People.boss.want.is_empty(): crew_in = i
		for p: Coworker in P.all.values():
			var s := str(p._step.get("do", "")); if s == "walk" and was.get(p.id, "") != s: walks.append("%s@%d%s" % [p.id, i, " (not there)" if p.state == Coworker.AWAY else ""])
			was[p.id] = s
	P.set_process(true); v.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0]); print("    %s: the plan was ready in picture %d, the staff of the boss in its places in %d; longest [ms, picture] %s; walks %s" % [what, ready_in, crew_in, v.slice(0, 6), walks.slice(0, 10)])
	check(v[0][0] < MOST, "%s: people.gd takes %.0f ms in picture %d" % [what, v[0][0], v[0][1]]); check(ready_in >= 0, "%s: the plan is never ready" % what); check(not walks.is_empty(), "%s: nobody walked, so nothing was tried" % what)
	if People.boss != null: check(BossOps.STORIES.values().all(func(s: String) -> bool: return ResourceLoader.has_cached(s)), "%s: an emergency that has not been read yet will hold up the picture in which it begins" % what)
	if People.boss != null: check(crew_in >= 0, "%s: the staff never comes" % what)

func _desk() -> void:
	seed(5); Game.free.open({"day": 20000, "hour": 9.0, "weather": "fair", "traffic": 0.9, "events": true, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await _watch("the Tower desk")

## The same for a floor nobody has been to yet: somebody takes the lift to it
func _lift() -> void:
	if Game.state != Game.State.SHIFT: await _desk()
	var there := [false]; P._floors.clear(); People.send("olav", "servers", "look", func() -> void: there[0] = true); P.set_process(false); var worst := 0.0; var n := 0
	while not there[0] and n < 4000: await tree.process_frame; var t := Time.get_ticks_usec(); var w := worked(); P._process(1.0 / 60.0); worst = maxf(worst, minf((Time.get_ticks_usec() - t) / 1000.0, worked() - w + 4.0)); n += 1
	P.set_process(true); print("    to the server hall in %.0f s, the longest picture %.1f ms" % [n / 60.0, worst]); check(there[0] and People.level_of(People.get_person("olav").at) == &"10", "olav does not get to the server hall"); check(worst < MOST, "people.gd takes %.0f ms in one picture while somebody goes to another floor" % worst); People.release("olav")

func _boss() -> void:
	seed(5); BossMode.open({"level": "hard", "day": 20000, "hour": 16.5, "weather": "fair", "traffic": 0.9}); await _watch("the desk of the boss", 900)
