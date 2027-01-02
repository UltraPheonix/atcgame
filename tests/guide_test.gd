extends RefCounted
## The guidebook tells the truth: every page has text that fits, every station, machine, alarm and trouble has a page, every label it names is printed
## somewhere in the game, every number comes from the code, and "What is wrong now?" finds the right page.
const Book := preload("res://guide/book.gd")
const View := preload("res://guide/guide_view.gd")
const Pics := preload("res://guide/pictures.gd")
const Binder := preload("res://guide/binder.gd")
## labels that the game puts together from parts: label -> a piece of code that must exist
const BUILT := {"Beams follow the wind": "Beams follow", "And the beam": "And the beam ", "What is wrong now?": ""}
const NO_PAGE := ["SPARE", "SPARE2", "SPARE3"]
var f: Array[String] = []
var tree: SceneTree
func ok(c: bool, t: String) -> void:
	if not c: f.append(t)

func code() -> String:
	var out := ""; var dirs := ["res://"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for n in DirAccess.get_directories_at(d): if not n.begins_with(".") and not (d == "res://" and n in ["guide", "tests", "build", "assets"]): dirs.append(d.path_join(n))
		for n in DirAccess.get_files_at(d): if n.ends_with(".gd") or (n.ends_with(".py") and d.ends_with("tools")): out += FileAccess.get_file_as_string(d.path_join(n)) + "\n"
	return out

func texts(id: String) -> Array:
	var out := []
	for b in Book.page(id).blocks: for k in ["a", "b", "t", "more"]: if b.get(k, "") != "": out.append(b[k])
	return out

func key(v: Control, c: int, ch := "") -> bool:
	var e := InputEventKey.new(); e.keycode = c as Key; e.pressed = true; if ch != "": e.unicode = ch.unicode_at(0)
	return v.key(e)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var src := code(); words(src); numbers(src); coverage(src); troubles(); places()
	await layout(); await binder()
	return f

func words(src: String) -> void:
	var n := 0; var seen := {}; var re := RegEx.create_from_string("\\*([^*]+)\\*"); var lit := {}
	for m in RegEx.create_from_string("\"((?:[^\"\\\\\\n]|\\\\.)*)\"").search_all(src): lit[m.get_string(1).replace("|", " ")] = true
	for id in Book.order():
		var words_here := 0
		for t in texts(id):
			words_here += str(t).split(" ", false).size(); ok(str(t).count("*") % 2 == 0, "%s: a star is missing in '%s'" % [id, t]); ok("[[" not in t and "?gen" not in t, "%s: number without a source in '%s'" % [id, t])
			for m in RegEx.create_from_string("\\?[a-z]+_[a-z]+").search_all(t): f.append("%s: unknown number %s" % [id, m.get_string()])
			for m in re.search_all(t): seen[m.get_string(1)] = seen.get(m.get_string(1), id)
		if not id.begins_with("c_") and id != "now": ok(words_here >= (15 if id.begins_with("s_") else 25), "%s has only %d words" % [id, words_here])
		n += words_here
	var soon := []                  # labels that only the notes of the machine rooms name: one line, because their boards are built in one go
	for l in seen:
		if seen[l].begins_with("t_") and Book.kind_of(seen[l]).has("part") and not lit.has(l): soon.append(l); continue
		ok(lit.has(l) or (BUILT.has(l) and (BUILT[l] == "" or BUILT[l] in src)), "%s: the label '%s' is nowhere in the game" % [seen[l], l])
	ok(soon.is_empty(), "systems/machines/book.gd names switches that no board carries yet: " + ", ".join(soon))
	ok(Book.order().size() > 60 and n > 5000, "the book is thin: %d pages, %d words" % [Book.order().size(), n]); print("guidebook: %d pages, %d words, %d labels" % [Book.order().size(), n, seen.size()])

func numbers(src: String) -> void:
	for k in Book.facts(): ok(str(Book.facts()[k]) != "", "no value for " + k)
	ok("rack_temp > 46.0" in src and "rack_temp < 34.0" in src and "rack_temp > 36.0" in src, "the heat limits in building.gd are no longer 46, 34 and 36"); ok("\"rvr_ft\": 600.0" in src, "CAT III is no longer 600 feet")
	var b := Building.new(); var i := 0
	while i < 400 and not b.live("radio_main"): b.step(0.2); i += 1
	for k in 100: b.step(0.2)
	b.fail_mains(); b.step(0.1); var t := 0.0
	while t < 60.0 and not b.live("lights_n"): b.step(0.1); t += 0.1
	ok(absf(t - float(Book.facts().gen_back)) < 2.0, "the generator needs %.1f s, the book says %s" % [t, Book.facts().gen_back])

func coverage(src: String) -> void:
	for id in Book.order(): for b in Book.page(id).blocks: if b.get("to", "") != "": ok(Book.pages().has(b.to), "%s links to '%s', which does not exist" % [id, b.to])
	for c in Book.CHAPTERS: ok(Book.chapter_pages(c[0]).size() >= 3, "chapter %s is empty" % c[0])
	for k in SystemTrouble.KINDS: ok(Book.pages().has("t_" + k), "no page for the trouble '%s'" % k)
	for k in FieldTrouble.KINDS: ok(Book.pages().has("f_" + k), "no page for the airport trouble '%s'" % k)
	var ft := FileAccess.get_file_as_string("res://field/trouble.gd")
	for id in Book.UNPAID: ok(('"%s": ok = false' % id.substr(2)) in ft, "%s can be solved now: take it out of Book.UNPAID" % id)
	for id in Book.order(): if id.begins_with("t_") or id.begins_with("f_"): ok(not Book.kind_of(id).is_empty() and Book.title(id) == Book.kind_of(id).get("title", ""), "page %s: the game calls this trouble '%s', the book '%s'" % [id, Book.kind_of(id).get("title", "nothing"), Book.title(id)])
	var all := ""
	for id in Book.order(): for b in Book.page(id).blocks: if b.k == "pic" and b.what == "plan": all += b.args + ","
	for c in TowerLayout.CHAIRS: ok(c[0] in NO_PAGE or "seat:" + str(c[0]) in all, "no page shows the station " + str(c[0]))
	var said := {}
	for g in Book.GROUP: for b in Book.page("s_" + g).blocks: if b.k == "step": said[b.id] = b.more
	for s in Startup.STEPS: ok(said.get(s[0], "") != "", "the start-up step '%s' has no explanation in dark.txt" % s[0])
	for s in said: ok(Startup.STEPS.any(func(x): return x[0] == s), "dark.txt explains the step '%s', which does not exist" % s)
	var rows: Array = Book.page("alarm_list").blocks.map(func(b): return str(b.get("a", "")).replace("*", ""))
	for m in RegEx.create_from_string("_alarm\\(\"(\\w+)\",.*?\"([A-Z][^\"]+)\"").search_all(FileAccess.get_file_as_string("res://systems/building.gd")):
		ok(Book.ALARM.has(m.get_string(1)), "alarm '%s' leads to no page" % m.get_string(1)); ok(m.get_string(2) in rows, "alarm '%s' is not in the list of alarms" % m.get_string(2))
	var windows: Array = Book.page("alarm_windows").blocks.map(func(b): return str(b.get("a", "")).replace("*", "")).filter(func(a: String) -> bool: return a != "")      # and the windows of the alarm panel, word for word
	ok(windows.size() == SystemPlaces.ALARM_WINDOWS.size(), "the guide lists %d windows, the panel has %d" % [windows.size(), SystemPlaces.ALARM_WINDOWS.size()])
	for k in SystemPlaces.ALARM_WINDOWS: var on: String = SystemPlaces.LAMPS["alarm_" + k].label; ok(on in windows, "the window '%s' is not in the guide" % on)
	for a in Book.ALARM: ok(Book.pages().has(Book.ALARM[a]) and "\"%s\"" % a in src, "alarm %s" % a)
	for k in AirportField.FAULTS: ok(Book.FAULT.has(k), "airport fault '%s' leads to no page" % k)
	for a in Book.FAULT.values() + Book.FIELD_ALARM.values(): ok(Book.pages().has(a), "no page " + a)
	for w in {"radio": "radios", "breaker": "breakers", "drone": "f_drone", "ice": "f_frost", "wake": "spacing", "squawk": ""}: ok(not Book.search(w).is_empty(), "search finds nothing for " + w)
	ok(Book.search("breakers")[0] == "breakers" and Book.search("microburst")[0] == "f_microburst" and Book.search("xyzzy").is_empty(), "search order: %s" % [Book.search("breakers").slice(0, 3)])

func troubles() -> void:
	var none := {"startup": Startup.new(null) if false else null, "tower": [], "field": [], "building": null, "airport": null}
	ok(Book.now(none).is_empty(), "something is wrong in an empty tower: %s" % [Book.now(none)])
	for k in SystemTrouble.KINDS:
		var n := none.duplicate(); n.tower = [{"kind": k, "title": SystemTrouble.KINDS[k].title, "large": SystemTrouble.KINDS[k].large, "phase": "on"}]; ok(Book.now(n).size() == 1 and Book.now(n)[0].id == "t_" + k, "trouble %s leads to %s" % [k, Book.now(n)])
	for k in FieldTrouble.KINDS:
		var n := none.duplicate(); n.field = [{"kind": k, "title": FieldTrouble.KINDS[k].title, "large": FieldTrouble.KINDS[k].large, "phase": "warning"}]; ok(Book.now(n).size() == 1 and Book.now(n)[0].id == "f_" + k, "trouble %s leads to %s" % [k, Book.now(n)])
	if ResourceLoader.exists(Book.NOTES):
		for k in load(Book.NOTES).INFO: ok(SystemTrouble.KINDS.has(k), "systems/machines/book.gd explains '%s', which does not exist" % k)
		for k in SystemTrouble.KINDS: if SystemTrouble.KINDS[k].has("part"): ok(Book.PART.has(SystemTrouble.KINDS[k].part), "no page explains the machine part '%s'" % SystemTrouble.KINDS[k].part)
	var b := Building.new(); for i in 200: b.step(0.2)
	b.break_part("radio_main"); for i in 10: b.step(0.2)
	var m := none.duplicate(); m.building = b; ok(Book.now(m).any(func(x): return x.id == "t_radio_down"), "a broken radio leads to %s" % [Book.now(m)])

func places() -> void:
	for id in Book.order():
		for b in Book.page(id).blocks:
			if b.k != "pic": continue
			ok(Pics.H.has(b.what), "%s: no picture '%s'" % [id, b.what])
			if b.what == "plan": for m in Pics.marks(b.args): var p := Pics.place(m[0]); ok(p != Vector3.INF and m[1] != "", "%s: the tower has no '%s'" % [id, m[0]]); ok(p == Vector3.INF or (p.y > 49.0) == b.args.begins_with("cab"), "%s: '%s' is on the other floor" % [id, m[0]])

func layout() -> void:
	var v := View.new(); v.own_keys = false; v.size = Vector2(1600, 1000); tree.root.add_child(v); var sheets := 0
	for id in Book.order():
		v.open(id); ok(v.page_id == id, "page %s does not open" % id)
		for i in v.spreads():
			v.spread = i; v._turn = 1.0; v.queue_redraw(); await tree.process_frame; await tree.process_frame; sheets += 1
			for c in v.cols.slice(i * 2, i * 2 + 2): for it in c: ok(it.y >= View.TOP - 0.1 and it.y + it.h <= View.BOTTOM + 0.6, "%s: text runs off the page (%.0f)" % [id, it.y + it.h])
	for c in v.clipped: f.append("cut off: " + c)
	v.open("c_start"); key(v, KEY_RIGHT); ok(v.page_id != "c_start" or v.spread == 1, "the right arrow does not turn the page"); key(v, KEY_LEFT); ok(v.page_id == "c_start", "the left arrow does not go back: " + v.page_id)
	key(v, KEY_DOWN); ok(v.page_id == "c_company", "down does not change the chapter"); key(v, KEY_UP); ok(v.page_id == "c_start", "up does not change the chapter")
	key(v, KEY_SLASH, "/"); for c in "fuel": key(v, KEY_F, c)
	ok(v.searching and v.query == "fuel" and not v.cols[0].is_empty(), "typing does not search: '%s'" % v.query); await tree.process_frame; await tree.process_frame; ok(v.clipped.is_empty(), "search results: %s" % [v.clipped]); key(v, KEY_ENTER); ok(not v.searching and v.page_id == Book.search("fuel")[0], "enter does not open the first result")
	key(v, KEY_BACKSPACE); ok(v.page_id == "c_start", "back does not go back: " + v.page_id); var shut := [false]; v.closed.connect(func(): shut[0] = true); key(v, KEY_SLASH); key(v, KEY_ESCAPE); ok(not shut[0] and not v.searching, "the first Escape only ends the search"); key(v, KEY_ESCAPE); ok(shut[0], "Escape does not close the book")
	ok(not key(v, KEY_W), "the book must leave other keys alone"); v.open("welcome"); v._turn = 1.0; v.queue_redraw(); await tree.process_frame; await tree.process_frame; var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = true
	e.position = Vector2(1530, 150 + View.tab_step() * 6); v._gui_input(e); ok(v.page_id == "c_trouble", "a click on the tab opens " + v.page_id); v.free(); print("guidebook: %d double pages looked at" % sheets)

func binder() -> void:
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); for i in 10: await tree.process_frame
	if Game.tower == null: f.append("the tower did not load"); return
	ok(Binder.SPOTS.size() >= 3, "binders have no place yet"); if Binder.all.is_empty(): Binder.place_all(Game.tower)
	Game.start_shift({"seed": 5, "hour": 12.0}); for i in 6: await tree.process_frame
	var p: Node = Game.player
	for id in Binder.SPOTS:
		var b: Node3D = Binder.all[id]; var c0: bool = p.cursor_mode; b.read(p); for i in 90: await tree.process_frame; if b._k >= 1.0: break
		ok(b.is_open() and b._k >= 1.0 and not p.is_physics_processing() and p.cursor_mode, "%s does not open" % id)
		press(KEY_E if id == "tower" else KEY_ESCAPE); ok(Game.state == Game.State.SHIFT, "Escape in the book also pauses the game"); for i in 90: await tree.process_frame; if b._sheet == null: break
		ok(not b.is_open() and b._sheet == null and p.is_physics_processing() and p.cursor_mode == c0, "%s does not go back" % id); ok(b._body.transform.is_equal_approx(Transform3D.IDENTITY), "%s lies crooked" % id)
	# from the pause menu: Escape goes back to the menu, not on into the game
	var menu: Node = main.mods.get("menu"); if menu == null or not menu.has_method("_page_guide"): print("guidebook: the menu has no page for it yet"); main.queue_free(); await tree.process_frame; return
	Game.set_paused(true); await tree.process_frame; menu.show_page("guide"); for i in 3: await tree.process_frame
	var v: Control = menu.page.get_child(0); ok(v.page_id != "" and not v.cols[0].is_empty(), "the book in the menu is empty"); press(KEY_SLASH); press(KEY_ESCAPE); await tree.process_frame; ok(menu._page_name == "guide" and not v.searching, "Escape in the search leaves the book")
	press(KEY_ESCAPE); await tree.process_frame; ok(menu._page_name == "pause" and Game.state == Game.State.PAUSED, "Escape goes from the book to '%s'" % menu._page_name)
	main.queue_free(); await tree.process_frame

func press(c: Key) -> void:
	var e := InputEventKey.new(); e.keycode = c; e.physical_keycode = c; e.pressed = true; tree.root.push_input(e)
