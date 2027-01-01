extends RefCounted
## Every instruction at every desk is built by touch alone on the radio glass (PanelScreen.pointer_button), sent, and has to reach
## the simulation exactly as written, at every help level. That every word has a way to it and nothing is cut: the suite "talk".
## --help=trainee,controller,expert   --only=LAND,TAXI   --seconds=300 (at most, for each level)   --seed=11
var fails: Array = []
var tree: SceneTree
var brain: Node
var screens := {}                        ## position -> PanelScreen
var done_cmds: Array = []                ## [aircraft, command] carried out
var refused: Array = []
var taps := 0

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
	for p in list: await open_desk(p)
	await wait(3)
	Bus.command_executed.connect(_executed); Bus.command_rejected.connect(_rejected)
func open_desk(p: StringName) -> void: var s := PanelScreen.new().setup("talk_" + String(p).to_lower()); tree.root.add_child(s); screens[p] = s; s.content._screen = null; await wait(1)

func close_desks() -> void:
	Bus.command_executed.disconnect(_executed); Bus.command_rejected.disconnect(_rejected)
	Game.select(null); for p in screens: screens[p].queue_free()
	screens.clear(); brain.queue_free(); await wait(2)

func _executed(a, c) -> void: done_cmds.append([a, c])
func _rejected(a, c, why) -> void: refused.append([a, c, why])
func wait(n := 1) -> void: for i in n: await tree.process_frame

func glass(p: StringName) -> Control: return screens[p].content.page
func has(p: StringName, id: String) -> bool: return not glass(p).find(id).is_empty()

## Presses the middle of a key on the glass and lets go.
func tap(p: StringName, id: String) -> bool:
	var t: Dictionary = glass(p).find(id); if t.is_empty(): return false
	var px: Vector2 = t.r.get_center(); var s: PanelScreen = screens[p]; taps += 1
	s.pointer_button(px, MOUSE_BUTTON_LEFT, true); s.pointer_button(px, MOUSE_BUTTON_LEFT, false); await wait(2)
	return true

## Presses a key of the metal strip under the glass.
func press(p: StringName, id: String) -> bool:
	for d in screens[p].content.controls():
		for q in d.get("keys", [d]): if q.get("id", "") == id and q.has("press") and (not q.has("ready") or q.ready.call()) and (not q.has("dim") or not q.dim.call()): taps += 1; q.press.call(); await wait(2); return true
	return false

## Chooses an order: one of the four short words on the metal, or its key on the glass.
func say(p: StringName, t: String) -> bool:
	var g := glass(p); if t in g.Words.METAL: return await press(p, {"ROGER": "roger", "STANDBY": "stand_by", "SAY_AGAIN": "say_again", "LIGHT": "light"}[t])
	if not has(p, "say_" + t): await tap(p, "all_orders")
	return await tap(p, "say_" + t)

## Opens one part of an order: its word in the sentence, or its key under "Also say".
func open(p: StringName, t: String, k: String) -> bool:
	if brain.editing == t and k in glass(p).Pick.keys_of(t, brain.blank): return true
	if await tap(p, "word_%s_%s" % [t, k]) or await tap(p, "also_" + k): return true
	if has(p, "say_%s/%s" % [t, k]): return await tap(p, "say_%s/%s" % [t, k])
	for w in glass(p).targets.filter(func(q): return q.id.begins_with("word_" + t)).map(func(q): return q.id): await tap(p, w); if k in glass(p).Pick.keys_of(t, brain.blank) or await tap(p, "also_" + k): return true
	return false

## Chooses a value the way a finger would. The part is open, or stands on the same page.
func enter(p: StringName, t: String, k: String, v: Variant) -> bool:
	var s: Dictionary = brain.slot(brain.cmd_of(t), k); if s.is_empty(): return false
	match str(s.kind):
		"wind":
			if int(v.kt) < 3: return await tap(p, "opt_calm")
			var g := int(v.get("gust", 0)); var from := snappedi(int(v.dir), 10); if not await tap(p, "opt_dir_%d" % (from if from > 0 else 360)): return false
			if not await tap(p, "opt_kt_%d" % int(v.kt)): return false
			if g > 0: if brain.blank != "wind": await tap(p, "word_%s_wind" % t); await tap(p, "opt_gust_%d" % snappedi(g, 5))
			return true
		"route": return await tap(p, "way_0")
		"altitude" when s.options.is_empty(): return await tap(p, "opt_th_%d" % (int(v) / 1000)) and await tap(p, "opt_hu_%d" % (int(v) % 1000 / 100))
		"altimeter", "code":
			if await tap(p, "opt_%s" % str(v)): return true
			for ch in ("%04d" % int(v) if s.kind == "altimeter" else str(v)): if not await tap(p, "pad_" + ch): return false
			return true
		"miles": if int(v) > 20: v = clampi(snappedi(int(v), 5), 20, 40)      # far away the list has only every fifth mile, and that counts as right
	for i in 9: # a long list has more than one page
		if await tap(p, "opt_%s" % str(v)) or await tap(p, "opt_%s_%s_%s" % [t, k, str(v)]): return true
		if not await tap(p, "more"): return false
	return false

## What a good controller says: right values for everything that has one, the simulation's advice for the rest.
func plan(d: Dictionary, a: Aircraft, pos: StringName) -> Dictionary:
	var c: Dictionary = d.cmd.duplicate(true)
	if d.t == "CROSS": c.erase("runway")
	if d.t == "SPEED" and float(c.get("kt", -1)) < 0.0: c.kt = 210
	for i in 3: var t := InstructionBook.truth(c, a, pos); for k in t: c[k] = t[k]
	return InstructionBook.complete(c, a, pos)

## Builds one instruction by touch and leaves nothing open. Returns what stands in the sentence, {} when something could not be touched.
func build(p: StringName, d: Dictionary, a: Aircraft) -> Dictionary:
	if brain.cmd_of(d.t).is_empty() and not ok(await say(p, d.t), "%s %s: no key to touch (%s)" % [p, d.t, brain.help()]): return {}
	var want := plan(d, a, p); var done := []
	for guard in 24:
		look("%s %s %s" % [p, d.t, brain.blank]); var c: Dictionary = brain.cmd_of(d.t); if c.is_empty(): break
		var l: Array = brain.slots(c).filter(func(s): return not s.key in done and (not s.optional or want.has(s.key)) and (not c.has(s.key) or want.has(s.key) and str(c[s.key]) != str(want[s.key]) and s.kind != "route")); if l.is_empty(): break
		var s: Dictionary = l[0]; var v: Variant = want.get(s.key); if s.key == "follow_nm" and v == null: v = 5
		if v == null and not s.options.is_empty(): v = s.options[0].value
		done.append(s.key); if v == null and s.optional: continue
		if not ok(v != null, "%s %s: no value for %s" % [p, d.t, s.key]): return {}
		if not ok(await open(p, d.t, s.key), "%s %s: no way to %s (%s)" % [p, d.t, s.key, brain.help()]): return {}
		if not ok(await enter(p, d.t, s.key, v), "%s %s: could not enter %s for %s (%s, %s), there are %s" % [p, d.t, v, s.key, s.kind, brain.help(), s.options.map(func(o): return o.value)]): return {}
		c = brain.cmd_of(d.t); ok(c.has(s.key), "%s %s: %s did not take %s (%s)" % [p, d.t, s.key, v, brain.help()])
		if d.t in ["TAXI", "TAXI_GATE"]: want = plan(d, a, p); done.erase("route")
	return brain.cmd_of(d.t)

## Mistakes of the glass that is showing: a key outside, too small or on another one.
func look(where: String) -> void:
	for p in screens: if screens[p].content.awake(): for x in glass(p).flaws(): ok(false, "%s, %s: %s" % [brain.help(), where, x])

# ------------------------------------------------------------------ the test
func shift(cfg := {}) -> void:
	var c := {"seed": 11, "hour": 9.0, "weather": "fair", "traffic": 1.0, "events": false, "dynamic_weather": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}
	c.merge(cfg, true); Game.start_shift(c); Sim.running = false

func run() -> Array:
	var was: String = Settings.data["game/help"]; var errs: bool = Settings.data["game/readback_errors"]; Settings.data["game/readback_errors"] = false
	shift(); await open_desks([&"DEL", &"GND", &"TWR", &"APP"])
	var only := arg("only", ""); var table := {}
	for h in arg("help", "trainee,controller,expert").split(","):
		Settings.data["game/help"] = h; Bus.settings_changed.emit(); await _level(h, only, table)
	Settings.data["game/help"] = was; Settings.data["game/readback_errors"] = errs
	for k in table: print("  %-20s %s" % [k, table[k]])
	await close_desks()
	return fails

const EXPECT := {&"DEL": ["CLEARANCE", "CONTACT"], &"GND": ["PUSHBACK", "TAXI", "TAXI_GATE", "GIVE_WAY", "HOLD_POSITION", "CONTINUE_TAXI", "CONTACT"], &"TWR": ["CROSS", "LUAW", "TAKEOFF", "CANCEL_TAKEOFF", "CONTINUE", "LAND", "GO_AROUND", "EXIT", "CONTACT", "TRAFFIC", "WIND", "ROGER", "SAY_AGAIN"],
	&"APP": ["RADAR_CONTACT", "HEADING", "ALTITUDE", "SPEED", "DIRECT", "APPROACH", "CANCEL_APPROACH", "CONTACT", "TRAFFIC"]}

func _level(h: String, only: String, table: Dictionary) -> void:
	shift({"seed": int(arg("seed", "11")) + h.length()}); await wait(2)
	var seen := {}; var t0 := Time.get_ticks_msec(); var limit := float(arg("seconds", "300")) * 1000.0; var bad := {}
	while Sim.time < 3000.0 and Time.get_ticks_msec() - t0 < limit:
		for i in 60: Sim.step(0.1)
		var gone := _missing(seen, only); if gone.is_empty(): break
		# the colleagues are quicker than a finger: at a desk where something was not tried yet they wait every other minute, so that the planes come with it to us
		for p in EXPECT: Sim.ai.holds[p] = Sim.time > 300.0 and fmod(Sim.time, 120.0) < 60.0 and gone.any(func(q: String) -> bool: return q.begins_with(p))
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
				var next: String = {"HOLD_POSITION": "CONTINUE_TAXI", "TAKEOFF": "CANCEL_TAKEOFF"}.get(d.t, "")      # it stands now, or begins to roll: at once, before a colleague lets it go or it is in the air
				if next != "" and seen.has(k) and "%s %s" % [pos, next] in _missing(seen, only):
					var go := Sim.available_commands(a, pos).filter(func(q: Dictionary) -> bool: return q.t == next and q.enabled)
					if not go.is_empty() and await _one(pos, a, go[0], table): seen["%s %s" % [pos, next]] = true
				break
	for p in EXPECT: Sim.ai.holds.erase(p)
	print("  %s: %d of the %d instructions used at %.0f min, still missing %s" % [h, seen.size(), EXPECT.values().reduce(func(n, l): return n + l.size(), 0), Sim.time / 60.0, _missing(seen, only)]); if not bad.is_empty(): print("    tried and refused: ", bad)
	ok(_missing(seen, only).size() <= (1 if only == "" else 0), "%s: never got to try %s" % [h, _missing(seen, only)])

func _missing(seen: Dictionary, only: String) -> Array:
	var out := []
	for p in EXPECT: for t in EXPECT[p]: if not seen.has("%s %s" % [p, t]) and (only == "" or t in only.split(",")): out.append("%s %s" % [p, t])
	return out

func _one(pos: StringName, a: Aircraft, d: Dictionary, table: Dictionary) -> bool:
	Game.staffing[pos] = "PLAYER"; Bus.staffing_changed.emit(); done_cmds.clear(); refused.clear()
	Game.select(null); Game.select(a); await wait(3); look("%s list" % pos)
	var t0 := taps; var c: Dictionary; var good := false; var tag := "%s %s (%s)" % [pos, d.t, brain.help()]
	c = await build(pos, d, a)
	if c.is_empty(): _give_back(pos); return false
	c = brain._public(c); ok(brain.ready_to_send(), tag + ": still open: %s" % [brain.open_blanks(brain.cmd_of(d.t)).map(func(s): return s.key)])
	var words: String = brain.preview(); ok(not words.contains("[["), tag + ": blank in the words: " + words); glass(pos).update(true); await wait(2)
	if pos == brain.pos: ok(_plain(_dial(glass(pos).said)) == _plain(_dial(words.replace("takeoff", "take-off"))), "%s: the glass says \"%s\", the radio \"%s\"" % [tag, glass(pos).said, words])
	if not ok(await press(pos, "say_it"), tag + ": the bar does not send"): _give_back(pos); return false
	var n := taps - t0
	var mine := func(q: Array) -> bool: return q[0] == a and q[1].t == d.t and c.keys().all(func(k: Variant) -> bool: return k == "via" or q[1].has(k))      # a colleague's order that was on the air when we took the desk is not ours: it lacks what only we have said
	for i in 900:
		Sim.step(0.1)
		if done_cmds.any(mine): good = true; break
		if d.t == "SAY_AGAIN" and Radio.log[-1].from == "PILOT" and Radio.log[-1].ac_id == a.id: return _said(pos, d, table, n) # nothing to fly: the crew repeats itself
		if refused.any(func(q): return q[0] == a and q[1].t == d.t): break
	if good:
		var got: Dictionary = done_cmds.filter(mine)[0][1]
		for k in c: if k != "via": ok(got.has(k) and str(got[k]) == str(InstructionBook.to_sim(c)[k]) or str(got.get(k)) == str(c[k]), "%s: %s was written as %s and carried out as %s" % [tag, k, c[k], got.get(k)])
		var key := "%s %s" % [pos, d.t]; table[key] = str(table.get(key, "")) + "%s %d touches  " % [brain.help(), n]
	else: ok(refused.is_empty() == false and not str(refused[0][2]).begins_with("No answer"), tag + ": sent, and nothing happened: %s %s" % [c, refused.map(func(q): return q[2])])
	await wait(2); look(tag + " sent"); _give_back(pos)
	return good

func _said(pos: StringName, d: Dictionary, table: Dictionary, n: int) -> bool:
	table["%s %s" % [pos, d.t]] = str(table.get("%s %s" % [pos, d.t], "")) + "%s %d touches  " % [brain.help(), n]; _give_back(pos); return true

## The glass shows a frequency as the dial does, 121.700; spoken it is 121.7.
static func _dial(t: String) -> String: return RegEx.create_from_string("(\\d{3}\\.\\d+?)0+\\b").sub(t, "$1", true)
static func _plain(s: String) -> String: return s.to_lower().replace(",", "").replace(".", "").replace("  ", " ").replace(" ", "").strip_edges()
func _give_back(pos: StringName) -> void:
	brain.clear(); Game.staffing[pos] = "AI"; Bus.staffing_changed.emit()
