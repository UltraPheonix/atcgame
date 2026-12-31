extends RefCounted
## Every instruction at every desk is built by touch alone on the command screens (PanelScreen.pointer_button), sent, and has to reach
## the simulation exactly as written. Also: nothing on the screen is cut, outside or under another key, at any help level.
## --help=trainee,controller,expert   --only=LAND,TAXI   --seconds=300 (at most, for each level)
var fails: Array = []
var tree: SceneTree
var brain: Node
var screens := {}                        ## position -> PanelScreen
var done_cmds: Array = []                ## [aircraft, command] carried out
var refused: Array = []
var taps := 0
const Area := preload("res://panels/command_area.gd")

func ok(cond: bool, what: String) -> bool:
	if not cond and not fails.has(what) and fails.size() < 40: fails.append(what)
	return cond

func arg(name: String, def: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % name): return a.get_slice("=", 1)
	return def

# ------------------------------------------------------------------ a finger
func open_desks(list: Array) -> void:
	tree = Engine.get_main_loop(); await tree.process_frame
	brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); await tree.process_frame
	for p in list:
		var id := "command_" + String(p).to_lower(); var s := PanelScreen.new().setup(id); tree.root.add_child(s); screens[p] = s; s.content._screen = null
	await wait(3)
	Bus.command_executed.connect(_executed); Bus.command_rejected.connect(_rejected)

func close_desks() -> void:
	Bus.command_executed.disconnect(_executed); Bus.command_rejected.disconnect(_rejected)
	Game.select(null); for p in screens: screens[p].queue_free()
	screens.clear(); brain.queue_free(); await wait(2)

func _executed(a, c) -> void: done_cmds.append([a, c])
func _rejected(a, c, why) -> void: refused.append([a, c, why])
func wait(n := 1) -> void: for i in n: await tree.process_frame

func area(p: StringName, n: String) -> Control: return screens[p].content.get(n)
func has(p: StringName, n: String, id: String) -> bool: return not area(p, n).find(id).is_empty()

## Presses the middle of a key (or a point given as a share of it) and lets go.
func tap(p: StringName, n: String, id: String, at := Vector2(0.5, 0.5)) -> bool:
	var a := area(p, n); var t: Dictionary = a.find(id)
	if t.is_empty() and id.begins_with("say_"):
		for back in ["more", "rest"]: if t.is_empty() and not a.find(back).is_empty(): await tap(p, n, back); await wait(3); t = a.find(id)
	if t.is_empty() and id == "transmit": return await press(p, id)
	if t.is_empty(): return false
	var px: Vector2 = a.position + t.r.position + t.r.size * at; var s: PanelScreen = screens[p]
	taps += 1
	s.pointer_button(px, MOUSE_BUTTON_LEFT, true); s.pointer_button(px, MOUSE_BUTTON_LEFT, false)
	await wait(2)
	return true

## Presses a key of the metal strip under the screen.
func press(p: StringName, id: String) -> bool:
	for d in screens[p].content.controls():
		for q in d.get("keys", [d]): if q.get("id", "") == id and q.has("press"): taps += 1; q.press.call(); await wait(2); return true
	return false

## Fills the open blank with a value, the way a finger would.
func enter(p: StringName, v: Variant) -> bool:
	var s: Dictionary = brain.current_slot(); var w := area(p, "work")
	if s.is_empty(): return false
	match str(s.kind):
		"heading":
			if has(p, "work", "opt_%d" % int(v)): return await tap(p, "work", "opt_%d" % int(v))
			return await tap(p, "work", "dial", Vector2(0.5, 0.5) + Vector2.UP.rotated(deg_to_rad(float(v))) * 0.4)
		"wind":
			if int(v.kt) < 3: return await tap(p, "work", "calm")
			await tap(p, "work", "dial", Vector2(0.5, 0.5) + Vector2.UP.rotated(deg_to_rad(float(v.dir))) * 0.4)
			for q in [["kt", 40.0], ["gust", 50.0]]:
				if int(v[q[0]]) == 0: continue
				var r: Rect2 = w.find(q[0] + "_scale").r; await tap(p, "work", q[0] + "_scale", Vector2((14.0 + (r.size.x - 28.0) * float(v[q[0]]) / q[1]) / r.size.x, 0.5))
			return await tap(p, "work", "done")
		"route": return await tap(p, "work", "way_0")
		"altimeter", "code", "altitude":
			if has(p, "work", "opt_%s" % str(v)): return await tap(p, "work", "opt_%s" % str(v))
			if s.kind == "altitude" and not s.options.is_empty(): return false
			var d := "%03d" % (int(v) / 100) if s.kind == "altitude" else ("%04d" % int(v) if s.kind == "altimeter" else str(v))
			for ch in d: if not await tap(p, "work", "pad_" + ch): return false
			return true
	if s.kind == "miles" and int(v) > 20: v = clampi(snappedi(int(v), 5), 20, 40)      # far away the list has only every fifth mile, and that counts as right
	for i in 9: # some lists have more than one page
		if has(p, "work", "opt_%s" % str(v)): return await tap(p, "work", "opt_%s" % str(v))
		if not await tap(p, "work", "page"): return false
	return false

## What a good controller says: right values for everything that has one, the simulation's advice for the rest.
func plan(d: Dictionary, a: Aircraft, pos: StringName) -> Dictionary:
	var c: Dictionary = d.cmd.duplicate(true)
	if d.t == "CROSS": c.erase("runway")
	if d.t == "SPEED" and float(c.get("kt", -1)) < 0.0: c.kt = 210
	for i in 3: var t := InstructionBook.truth(c, a, pos); for k in t: c[k] = t[k]
	return InstructionBook.complete(c, a, pos)

## Builds one instruction by touch. Returns what stands on the screen, {} when something could not be touched.
func build(p: StringName, d: Dictionary, a: Aircraft) -> Dictionary:
	if not ok(await tap(p, "work", "say_" + d.t), "%s %s: no key to touch (%s)" % [p, d.t, brain.help()]): return {}
	var want := plan(d, a, p); var guard := 0
	while guard < 24:
		guard += 1; look("%s %s %s" % [p, d.t, brain.blank])
		var s: Dictionary = brain.current_slot()
		if s.is_empty(): break
		var v: Variant = want.get(s.key)
		if s.key == "follow_nm" and v == null: v = 5
		if v == null and not s.options.is_empty(): v = s.options[0].value
		if not ok(v != null, "%s %s: no value for %s" % [p, d.t, s.key]): return {}
		var c: Dictionary = brain.cmd_of(d.t)
		if not ok(await enter(p, v), "%s %s: could not enter %s for %s (%s, %s)" % [p, d.t, v, s.key, s.kind, brain.help()]): return {}
		want = plan(d, a, p) if d.t in ["TAXI", "TAXI_GATE"] else want
		ok(c.has(s.key), "%s %s: %s did not take %s (%s)" % [p, d.t, s.key, v, brain.help()])
		if brain.cmd_of(d.t).is_empty(): break
	return brain.cmd_of(d.t)

## Collects drawing mistakes of the page that is showing.
func look(where: String) -> void:
	for x in Area.audit: ok(false, "%s, %s: %s" % [brain.help(), where, x])
	Area.audit.clear()

# ------------------------------------------------------------------ the test
func shift(cfg := {}) -> void:
	var c := {"seed": 11, "hour": 9.0, "weather": "fair", "traffic": 1.0, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}
	c.merge(cfg, true); Game.start_shift(c); Sim.running = false

func run() -> Array:
	var was: String = Settings.data["game/help"]; var errs: bool = Settings.data["game/readback_errors"]; Settings.data["game/readback_errors"] = false
	Area.auditing = true; Area.audit.clear()
	shift(); await open_desks([&"DEL", &"GND", &"TWR", &"APP"])
	var only := arg("only", ""); var table := {}
	for h in arg("help", "trainee,controller,expert").split(","):
		Settings.data["game/help"] = h; Bus.settings_changed.emit(); await _level(h, only, table)
	Area.auditing = false; Settings.data["game/help"] = was; Settings.data["game/readback_errors"] = errs
	for k in table: print("  %-20s %s" % [k, table[k]])
	await close_desks()
	return fails

const EXPECT := {&"DEL": ["CLEARANCE", "CONTACT"], &"GND": ["PUSHBACK", "TAXI", "TAXI_GATE", "GIVE_WAY", "HOLD_POSITION", "CONTINUE_TAXI", "CONTACT"], &"TWR": ["CROSS", "LUAW", "TAKEOFF", "CANCEL_TAKEOFF", "CONTINUE", "LAND", "GO_AROUND", "EXIT", "CONTACT", "TRAFFIC", "WIND", "ROGER", "SAY_AGAIN"],
	&"APP": ["RADAR_CONTACT", "HEADING", "ALTITUDE", "SPEED", "DIRECT", "APPROACH", "CANCEL_APPROACH", "CONTACT", "TRAFFIC"]}

func _level(h: String, only: String, table: Dictionary) -> void:
	shift({"seed": 11 + h.length()}); await wait(2)
	var seen := {}; var t0 := Time.get_ticks_msec(); var limit := float(arg("seconds", "300")) * 1000.0; var bad := {}
	while Sim.time < 3000.0 and Time.get_ticks_msec() - t0 < limit:
		for i in 60: Sim.step(0.1)
		if _missing(seen, only).is_empty(): break
		for a: Aircraft in Sim.aircraft.duplicate():
			var pos := a.controller
			if not EXPECT.has(pos) or a.phase == Aircraft.Phase.CRASHED or not Sim.aircraft.has(a) or a.controller != pos or Radio.in_conversation(a): continue
			if not Radio.pending_question(a).is_empty(): continue      # the crew asked something back: its screen opens with the answer, not with the list
			for d in Sim.available_commands(a, pos):
				var k := "%s %s" % [pos, d.t]
				if seen.has(k) or not d.enabled or not d.t in EXPECT[pos] or (only != "" and not d.t in only.split(",")) or bad.get(k, 0) > 3: continue
				if d.t == "CONTACT" and not d.primary or d.t in ["CANCEL_APPROACH", "GO_AROUND", "CANCEL_TAKEOFF"] and Sim.time < 420.0: continue
				if await _one(pos, a, d, table): seen[k] = true
				else: bad[k] = bad.get(k, 0) + 1
				if d.t == "HOLD_POSITION" and seen.has(k) and not seen.has("%s CONTINUE_TAXI" % pos) and "CONTINUE_TAXI" in EXPECT[pos] and (only == "" or "CONTINUE_TAXI" in only.split(",")):      # it stands now: before a colleague lets it go
					var go := Sim.available_commands(a, pos).filter(func(q: Dictionary) -> bool: return q.t == "CONTINUE_TAXI" and q.enabled)
					if not go.is_empty() and await _one(pos, a, go[0], table): seen["%s CONTINUE_TAXI" % pos] = true
				break
	print("  %s: %d of the %d instructions used at %.0f min, still missing %s" % [h, seen.size(), EXPECT.values().reduce(func(n, l): return n + l.size(), 0), Sim.time / 60.0, _missing(seen, only)])
	ok(_missing(seen, only).size() <= (1 if only == "" else 0), "%s: never got to try %s" % [h, _missing(seen, only)])

func _missing(seen: Dictionary, only: String) -> Array:
	var out := []
	for p in EXPECT: for t in EXPECT[p]: if not seen.has("%s %s" % [p, t]) and (only == "" or t in only.split(",")): out.append("%s %s" % [p, t])
	return out

func _one(pos: StringName, a: Aircraft, d: Dictionary, table: Dictionary) -> bool:
	Game.staffing[pos] = "PLAYER"; Bus.staffing_changed.emit(); done_cmds.clear(); refused.clear()
	Game.select(null); Game.select(a); await wait(3); look("%s list" % pos)
	var t0 := taps; var c: Dictionary; var good := false; var tag := "%s %s (%s)" % [pos, d.t, brain.help()]
	if d.t in InstructionBook.URGENT and d.t != "HOLD_POSITION":
		ok(await tap(pos, "work", "say_" + d.t), tag + ": no key"); c = {"t": d.t}
	else:
		c = await build(pos, d, a)
		if c.is_empty(): _give_back(pos); return false
		look(tag + " form"); c = brain._public(c)
		ok(brain.ready_to_send(), tag + ": still open: %s" % [brain.open_blanks(brain.cmd_of(d.t)).map(func(s): return s.key)])
		var words: String = brain.preview(); ok(not words.contains("[["), tag + ": blank in the words: " + words)
		var shown := ""
		for it in area(pos, "talk")._items(a): if not it.st in ["quiet", "extra"]: shown += (" " if it.sp else "") + str(it.s) + str(it.get("post", ""))
		if pos == brain.pos: ok(_plain(words).contains(_plain(shown.get_slice(", ", 1))), "%s: the screen says \"%s\", the radio \"%s\"" % [tag, shown, words])
		if not ok(await tap(pos, "foot", "transmit"), tag + ": no Transmit key"): _give_back(pos); return false
	var n := taps - t0
	for i in 900:
		Sim.step(0.1)
		if done_cmds.any(func(q): return q[0] == a and q[1].t == d.t): good = true; break
		if d.t == "SAY_AGAIN" and Radio.log[-1].from == "PILOT" and Radio.log[-1].ac_id == a.id: return _said(pos, d, table, n) # nothing to fly: the crew repeats itself
		if refused.any(func(q): return q[0] == a and q[1].t == d.t): break
	if good:
		var got: Dictionary = done_cmds.filter(func(q): return q[0] == a and q[1].t == d.t)[0][1]
		for k in c: if k != "via": ok(got.has(k) and str(got[k]) == str(InstructionBook.to_sim(c)[k]) or str(got.get(k)) == str(c[k]), "%s: %s was written as %s and carried out as %s" % [tag, k, c[k], got.get(k)])
		var key := "%s %s" % [pos, d.t]; table[key] = str(table.get(key, "")) + "%s %d touches  " % [brain.help(), n]
	else: ok(refused.is_empty() == false and not str(refused[0][2]).begins_with("No answer"), tag + ": sent, and nothing happened: %s %s" % [c, refused.map(func(q): return q[2])])
	await wait(2); look(tag + " sent"); _give_back(pos)
	return good

func _said(pos: StringName, d: Dictionary, table: Dictionary, n: int) -> bool:
	table["%s %s" % [pos, d.t]] = str(table.get("%s %s" % [pos, d.t], "")) + "%s %d touches  " % [brain.help(), n]; _give_back(pos); return true

static func _plain(s: String) -> String: return s.to_lower().replace(",", "").replace(".", "").replace("  ", " ").strip_edges()
func _give_back(pos: StringName) -> void:
	brain.clear(); Game.staffing[pos] = "AI"; Bus.staffing_changed.emit()
