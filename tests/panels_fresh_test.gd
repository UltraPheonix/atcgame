extends "res://tests/frame_cost_test.gd"
## A page of glass is drawn again only when what it shows has changed (PanelCommon.look). This looks whether look() forgets anything: with the clock standing still every page is asked whether
## something is new, then drawn again by force: the words must be the same. Every page with a look() on all desks, in free play and in boss mode, while planes come and go and somebody plays with the desks.
##   --fresh=40   how many looks in each
var words := {}                          ## canvas -> [picture, texts]
var pages := []
var bad := {}

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop(); await tree.process_frame; seed(5); Game.free.path = "user://cost_airport.json"
	main = load("res://core/main.gd").new(); tree.root.add_child(main); await wait(10)
	UiKit.spy = func(ci: CanvasItem, _p: Vector2, _w: float, _s: int, _t: String, full: String) -> void:
		var f := Engine.get_process_frames(); if not words.has(ci) or words[ci][0] != f: words[ci] = [f, []]
		words[ci][1].append(full)
	Game.free.open({"day": 20000, "hour": 9.0, "weather": "fair", "traffic": 0.9, "events": true, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await wait(5); Sim.cfg.seed = 21; warp(600.0); await look_at("free play")
	Game.to_menu(); await wait(5); BossMode.open({"level": "hard", "day": 20000, "hour": 16.5, "weather": "storm", "traffic": 0.9}); await wait(5); warp(600.0); await look_at("boss")
	UiKit.spy = Callable(); PanelScreen.stand_in = {}; Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame
	for k in bad: fails.append("%s: shows old words %d times, for example %s" % [k, bad[k][0], bad[k][1]])
	return fails

func _find(n: Node) -> void:
	if n is PanelCommon and n._screen != null and n.look() != null: pages.append(n); PanelScreen.stand_in[n._screen] = true
	for c in n.get_children(): _find(c)
func _text(p: PanelCommon) -> Array:
	var l := [_once(words.get(p, [0, []])[1])]
	if "board" in p and p.board != null: l.append(_once(words.get(p.board, [0, []])[1]))
	for c in p.get_children(): if c is UiKit.Layer: l.append(_once(words.get(c, [0, []])[1]))      # rows that are drawn on their own (panels/voice.gd)
	return l
## A page that is drawn twice within one frame has written all its words twice: that is the same page
static func _once(l: Array) -> Array: var h := l.size() / 2; return l.slice(0, h) if h > 0 and l.size() % 2 == 0 and l.slice(0, h) == l.slice(h) else l
func look_at(what: String) -> void:
	pages.clear(); PanelScreen.stand_in = {self: true}; _find(main); await wait(5); var asked := 0; var again := 0; var rng := RandomNumberGenerator.new(); rng.seed = 3
	for n in int(arg("fresh", "40")):
		warp(rng.randf_range(0.5, 14.0)); await wait(20); _play(rng, n); await wait(3)
		Engine.time_scale = 0.0; await wait(1); var before := {}; for p in pages: before[p] = words.get(p, [0])[0]
		for p in pages: p.tick(0.0)
		await wait(2); var was := {}; var saw := {}; for p in pages: was[p] = _text(p).duplicate(true); saw[p] = str(p.look()); asked += 1; again += int(words.get(p, [0])[0] != before[p])
		for p in pages:
			p.queue_redraw(); if "board" in p and p.board != null: p.board.queue_redraw()
		await wait(2)
		for p in pages:
			var now := _text(p); if now == was[p] or str(p.look()) != saw[p]: continue      # somebody has begun to speak in between: it knows that it has something new
			var k := "%s, %s (%s)" % [what, p.get_script().resource_path.get_file(), p._screen.id]; var d := ""
			for i in now.size(): for j in maxi(now[i].size(), was[p][i].size()):
				var x: String = was[p][i][j] if j < was[p][i].size() else "nothing"; var y: String = now[i][j] if j < now[i].size() else "nothing"
				if x != y and d == "" and not _tick(x, y): d = "\"%s\" instead of \"%s\"" % [x, y]
			if d == "": continue
			if not bad.has(k): bad[k] = [0, d]
			bad[k][0] += 1
		Engine.time_scale = 1.0
	print("%s: %d pages, asked %d times, drawn again %d times because something was new" % [what, pages.size(), asked, again])

## Two clocks one second apart: the second went over between the two looks, the next turn puts it right
func _tick(x: String, y: String) -> bool:
	if x.length() != 8 or y.length() != 8 or x.count(":") != 2 or y.count(":") != 2: return false
	var s := func(t: String) -> int: var q := t.split(":"); return int(q[0]) * 3600 + int(q[1]) * 60 + int(q[2])
	return absi(s.call(x) - s.call(y)) <= 1

## What a player does between two looks: another plane, a blocked runway, other settings of a page, an order.
func _play(rng: RandomNumberGenerator, n: int) -> void:
	if not Sim.aircraft.is_empty() and n % 2 == 0: Game.select(Sim.aircraft[rng.randi() % Sim.aircraft.size()])
	if n % 7 == 3: PanelCommon.set_marker("09L/27R", n % 14 == 3)
	for p in pages:
		if not p.has_method("controls") or rng.randf() > 0.15: continue
		for c: Dictionary in p.controls():
			if rng.randf() > 0.3: continue
			match str(c.kind):
				"list": c.write.call(1)
				"turn": c.write.call(c.values[rng.randi() % c.values.size()])
