extends "res://panels/command_area.gd"
## The sentence: it grows while the player builds it. Every value and every open blank is a key. Without a call in the making it
## shows what the pilot said last.

const PAD := 18.0
var _grow := {}                          ## "t/key" -> seconds since that value appeared

func paint() -> void:
	surface(Rect2(Vector2.ZERO, size), WELL, Color(UiKit.LINE, 0.9))
	var a: Aircraft = panel.ac()
	if a == null: return
	if brain.stack.is_empty(): _heard(a); return
	var items := _items(a); var fs := 42; var lines := []
	while true:
		lines = _flow(items, fs, size.x - PAD * 2.0)
		if lines.size() * fs * 1.62 <= size.y - 22.0 or fs <= 24: break
		fs -= 1
	var lh := fs * 1.62; var y := maxf(10.0, (size.y - lines.size() * lh) * 0.5 if lines.size() < 3 else 12.0)
	for l in lines:
		for it in l: _item(it, y, fs, lh)
		y += lh

func _items(a: Aircraft) -> Array:
	var out := [{"s": Phraseology.callsign_text(a) + ",", "k": "", "t": "", "st": "head", "sp": false}]
	var s: Array = brain.sentence()
	for i in s.size():
		var c: Dictionary = s[i]; var tail := []; var fresh := true
		for w in c.words:
			if w.state in ["quiet", "extra"] or (w.state == "open" and w.text == "" and not _spoken(c.words, w)): tail.append(w); continue
			if w.state == "":
				var parts: PackedStringArray = w.text.split(" ", false)
				for j in parts.size(): _word(out, parts[j], c.t, j > 0 or w.text.begins_with(" ") or fresh)
				if not parts.is_empty(): fresh = false
			else: out.append({"s": w.text, "k": w.key, "t": c.t, "st": w.state, "sp": true}); fresh = false
		_word(out, "," if i < s.size() - 1 else ".", c.t, false)
		for w in tail: out.append({"s": w.text, "k": w.key, "t": c.t, "st": w.state, "sp": true})
	return out

## Blanks that belong into the running text come from the phrase itself; those behind the last word (exit, "nothing to say") go to the end.
func _spoken(words: Array, w: Dictionary) -> bool:
	var i := words.find(w); return i < words.size() - 1 and words.slice(i).any(func(x): return x.state == "" or x.state == "set") or i > 0 and words[i - 1].state == "" and str(words[i - 1].text).ends_with(" ")

func _word(out: Array, s: String, t: String, sp: bool) -> void:
	if s in [",", "."] and not out.is_empty(): # punctuation clings to what stands before it
		if out[-1].st in ["", "head"]:
			if not str(out[-1].s).right(1) in [",", "."]: out[-1].s += s
		else: out[-1].post = s
		return
	out.append({"s": s, "k": "", "t": t, "st": "", "sp": sp})

func _hint(it: Dictionary) -> String:
	var s: Dictionary = brain.slot(brain.cmd_of(it.t), it.k); return str(s.get("label", it.k)).to_lower() if it.st == "open" else ("+ " + str(s.get("label", it.k)).to_lower())

func _flow(items: Array, fs: int, w: float) -> Array:
	var lines := [[]]; var x := 0.0; var gap := fs * 0.27
	for it in items:
		var pill: bool = it.k != ""
		it.text = it.s if it.s != "" else _hint(it)
		it.fs = fs if it.st in ["", "head", "set"] else maxi(24, int(fs * 0.76))
		it.pad = fs * 0.34 if pill else 0.0
		it.w = UiKit.width(it.text, it.fs, it.st == "head" or it.st == "set") + it.pad * 2.0
		var post := UiKit.width(it.get("post", ""), fs)
		if x > 0.0 and x + (gap if it.sp else 0.0) + it.w + post > w: lines.append([]); x = 0.0
		if x > 0.0 and it.sp: x += gap
		it.x = x + PAD; x += it.w + post
		lines[-1].append(it)
	return lines

func _item(it: Dictionary, y: float, fs: int, lh: float) -> void:
	var base := y + lh * 0.5 + fs * 0.36
	if it.k == "":
		UiKit.text(self, Vector2(it.x, base), it.text, fs, UiKit.TEXT if it.st == "head" else Color("c3d3dc"), it.st == "head"); return
	var id := "word_%s_%s" % [it.t, it.k]; var active: bool = brain.editing == it.t and brain.blank == it.k; var hover := hot == id
	var r := Rect2(it.x, y + lh * 0.07, minf(it.w, size.x - PAD * 2.0), lh * 0.86); var ink := UiKit.TEXT
	match it.st:
		"set":
			var mine: bool = brain.by(brain.cmd_of(it.t), it.k) != "game"; var bg := MINE if mine else GIVEN
			UiKit.box(self, r, bg.lightened(0.08) if hover else bg, 6, UiKit.ACCENT if active else (Color("2f7f98") if mine else Color("35536a")), 2 if active else 1); ink = Color("f0fbff") if mine else Color("d5e4ec")
		"open":
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006) if active else 0.0
			UiKit.box(self, r, Color("0f2a36").lightened(0.06 * pulse + (0.05 if hover else 0.0)), 6); dashed(r.grow(-1), Color(UiKit.ACCENT, 0.75 + 0.25 * pulse) if active else Color(UiKit.ACCENT, 0.55)); ink = Color("9fe2f6") if active else Color("6fbdd4")
		_:
			UiKit.box(self, r.grow_individual(0, -2, 0, -2), Color(KEY, 0.65 if hover else 0.3), 6, UiKit.ACCENT if active else Color(EDGE, 0.7), 2 if active else 1); ink = SOFT if it.st == "quiet" else Color("7d98a6")
	txt(r.grow_individual(-it.pad * 0.6, 0, -it.pad * 0.6, 0), it.text, it.fs, ink, UiKit.CENTER, it.st == "set")
	if it.get("post", "") != "": UiKit.text(self, Vector2(r.end.x + 1, base), it.post, fs, Color("c3d3dc"))
	target(id, r.grow_individual(2, 3, 2, 3), brain.open_blank.bind(it.t, it.k))

func _heard(a: Aircraft) -> void:
	var m := {}
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 120), -1):
		if Radio.log[i].ac_id == a.id and Radio.log[i].from == "PILOT": m = Radio.log[i]; break
	var said := str(m.get("text", "")); var col := Color("ffe9c4")
	if said == "": said = UiKit.request_text(a) if a.request != &"" else "Nothing heard from %s yet." % a.callsign; col = SOFT
	txt(Rect2(PAD, 10, size.x - PAD * 2, 32), "The pilot said, %s ago" % UiKit.mmss(Sim.time - float(m.time)) if not m.is_empty() else ("Request" if a.request != &"" else "Radio"), 24, UiKit.DIM)
	var fs := 38
	while UiKit.wrap(said, size.x - PAD * 2.0, fs).size() * fs * 1.34 > size.y - 58.0 and fs > 24: fs -= 1
	var y := 48.0
	for l in UiKit.wrap(said, size.x - PAD * 2.0, fs): UiKit.text(self, Vector2(PAD, y + fs), l, fs, col); y += fs * 1.34

func lively() -> bool: return brain != null and brain.blank != "" and not brain.stack.is_empty() and not brain.cmd_of(brain.editing).has(brain.blank) and panel.awake()
