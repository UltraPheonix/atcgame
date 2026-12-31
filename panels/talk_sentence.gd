extends RefCounted
## The sentence on the radio glass of a desk (panels/talk_page.gd): cut into plain words and words that can be changed, and laid into lines. The words are those of core/instruction_book.gd, so what
## stands here is what the pilot hears. Only the part that can be changed gets a box: "turn [left] heading [240]", "traffic on a [3] mile final".

## What stands before and behind the part of a value that can be changed, by key
const BEFORE := {"turn": ["turn "], "reason": ["vectors to ", "for your ", "for ", "around "], "then": ["then resume the ", "expect ", "then "], "final": ["traffic on a "], "wake": ["caution wake turbulence, departing heavy "], "sequence": ["number "], "traffic": ["traffic "], "heading": ["fly heading ", "fly "],
	"after": ["hold short of ", "contact "], "short": ["hold short of runway "], "side": ["from your "], "sight": ["you have the ", "follow the "], "stand": ["stand ", "gate "]}
const BEHIND := {"way": [" and maintain", " speed to"], "final": [" mile final"], "traffic": [" ahead of you", " the runway"], "nm": [" miles", " mile"], "kt": [" knots"], "sight": [" in sight", " ahead"], "after": [" on the other side"]}
## A part that is still missing: before it, in the orange box, behind it
const OPEN := {"at": ["", "where?", ""], "CROSS/after": ["then ", "what?", ""], "final": ["traffic on final, ", "how far?", ""], "TAKEOFF/wake": ["wake turbulence of ", "whom?", ""], "TAKEOFF/heading": ["fly ", "which heading?", ""], "sequence": ["number ", "what?", ""], "follow": ["", "whom?", ""], "follow_nm": ["", "how many?", ""],
	"approach": ["", "which approach?", ""], "traffic": ["on the runway ", "who?", ""], "HEADING/reason": ["vectors for ", "what?", ""], "turn": ["turn ", "which way?", ""], "ALTITUDE/way": ["", "up or down?", " to"], "SPEED/way": ["", "faster or slower?", " to"], "nm": ["", "how many?", " miles"], "RADAR_CONTACT/dir": ["", "where?", ""],
	"TRAFFIC/dir": ["", "flying where?", ""], "id": ["", "which plane?", ""], "TRAFFIC/alt": ["", "how high?", ""], "ASK/what": ["", "which question?", ""], "gear": ["", "how do the wheels look?", ""], "then": ["then ", "what?", ""], "kind": ["", "which?", ""], "sight": ["", "what is in sight?", ""], "route": ["", "which way?", ""],
	"TAXI_GATE/short": ["hold short of ", "what?", ""], "GIVE_WAY/side": ["from ", "where?", ""], "EXIT/side": ["", "which way?", ""], "freq": ["", "which frequency?", ""], "pos": ["", "whom?", ""], "to": ["", "whom?", ""], "dest": ["", "which?", ""], "sid": ["", "which?", ""], "CLEARANCE/after": ["", "how many?", ""], "face": ["", "which way?", ""],
	"stand": ["stand ", "which?", ""], "name": ["", "which exit?", ""], "fix": ["to ", "where?", ""], "TAXI/entry": ["", "where?", ""]}

## The call in pieces, one list for each order, and first the name: [{s (words), t, k (what a touch opens, "" = nothing), st ("" | "set" | "open")}]. b is the brain (ui/composer.gd)
static func pieces(b: Node) -> Array:
	var out := [[_p(b.head())]]; if b.stack.is_empty(): out.append([{"s": "what?", "t": "", "k": "", "st": "open"}]); return out
	var all: Array = b.sentence()
	for i in all.size():
		var l := _order(b, str(all[i].t), all[i].words); if l.is_empty(): continue
		l.append(_p("." if i == all.size() - 1 else ",")); out.append(l)
	return out
static func _p(s: String) -> Dictionary: return {"s": s.replace("takeoff", "take-off"), "t": "", "k": "", "st": ""}

static func _order(b: Node, t: String, words: Array) -> Array:
	var out := []; var c: Dictionary = b.cmd_of(t); var said := words.filter(func(w): return not w.state in ["quiet", "extra"])
	if b.slots(c).is_empty() or said.all(func(w): return w.key == ""): # nothing in it can be changed: its words are one box, and a touch takes it out
		var s := "".join(said.map(func(w): return w.text)); var n := s.find(","); if n < 0: n = s.length()
		out = [{"s": s.left(n).replace("takeoff", "take-off"), "t": t, "k": "*", "st": "set"}]; if n < s.length(): out.append(_p(s.substr(n)))
		return out
	for i in said.size():
		var w: Dictionary = said[i]; var k: String = w.key; var typed: String = b.entry if k != "" and b.editing == t and b.blank == k else ""
		if k == "":
			var s: String = w.text; if t == "LIGHT": s = s.trim_prefix("signal lamp: ")
			if i > 0 and said[i - 1].key == "dir" and said[i - 1].state == "open": s = s.trim_prefix("bound")
			if i > 0 and said[i - 1].key == "dir" and said[i - 1].state == "set" and s.begins_with("bound"): out[-1].s += "bound"; s = s.trim_prefix("bound")
			if s != "": out.append(_p(s))
			continue
		if t == "CONTACT" and k == "freq" and c.has("pos") and c.has("freq") and out.size() > 1 and typed == "" and out[-2].k == "pos": # whom and where are one thought
			out.pop_back(); out[-1].s += " " + full(w.text); continue
		if w.state == "open" and out.size() > 0 and not out[-1].s.right(1) in [" ", ","]: out.append(_p(", "))
		var q: Array = OPEN.get("%s/%s" % [t, k], OPEN.get(k, ["", "what?", ""])) if w.state == "open" else cut(k, w.text)
		if typed != "": q = [q[0], typed + "_", q[2]]
		if t == "LIGHT": q[2] = " light"
		if q[0] != "": out.append(_p(q[0]))
		out.append({"s": q[1].replace("takeoff", "take-off"), "t": t, "k": k, "st": str(w.state) if typed == "" else "set"}); if q[2] != "": out.append(_p(q[2]))
	return out

static func cut(k: String, s: String) -> Array:
	var a := ""; var z := ""; if k == "freq": s = full(s)
	for x: String in BEFORE.get(k, []): if a == "" and s.begins_with(x) and s.length() > x.length(): a = x
	s = s.substr(a.length()); for x: String in BEHIND.get(k, []): if z == "" and s.ends_with(x) and s.length() > x.length(): z = x
	return [a, s.left(s.length() - z.length()), z]
## "124.350": a frequency has three places after the point, as on the dial
static func full(f: String) -> String: return f + "0".repeat(3 - f.get_slice(".", 1).length()) if f.is_valid_float() and "." in f and f.get_slice(".", 1).length() < 3 else f

# ------------------------------------------------------------------ into lines
const PAD := 10.0                        ## from the edge of a box to its word
## Letters, from line to line, how the lines are broken: the largest that fits. One size smaller and no more; a very long call then only gets narrower lines.
const WAYS := [[48, 76.0, "clauses"], [48, 70.0, "clauses"], [32, 54.0, "clauses"], [32, 54.0, "orders"], [32, 54.0, "flow"], [32, 46.0, "flow"], [32, 40.0, "flow"], [32, 35.0, "flow"]]

## {fs, lh, rows: [[{s, x, w, t, k, st}]], over (it does not fit even so)}
static func lay(groups: Array, w: float, room: float) -> Dictionary:
	var units := groups.map(_units)
	for q: Array in WAYS:
		var rows := _break(units, w, q[0], q[2]); if rows.size() * q[1] <= room + 0.5 or q == WAYS[-1]: return {"fs": q[0], "lh": q[1], "rows": rows, "over": rows.size() * q[1] > room + 0.5}
	return {}

## Words that must stay together: a comma stays with its word. A box is one word unless it is very long.
static func _units(g: Array) -> Array:
	var out := []; var gap := false
	for i in g.size():
		var p: Dictionary = g[i]; var box: bool = p.k != "" or p.st == "open"; var words: Array = [p.s] if box and UiKit.width(p.s, 32, true) < 420.0 else Array(p.s.split(" ", false))
		if not box and p.s.begins_with(" "): gap = true
		for j in words.size():
			var a := {"s": words[j], "box": box, "i": i, "p": p}; if out.is_empty() or gap or j > 0: out.append([a])
			else: out[-1].append(a)
		if not words.is_empty(): gap = false
		if not box and p.s.ends_with(" "): gap = true
	return out

static func _w(u: Array, fs: int) -> float: return u.reduce(func(s, a): return s + UiKit.width(a.s, fs, a.box) + (PAD * 2.0 if a.box else 0.0), 0.0)
static func _break(groups: Array, w: float, fs: int, how: String) -> Array:
	var rows := [[]]; var x := 0.0; var sp := UiKit.width(" ", fs)
	for g: Array in groups:
		if how != "flow" and not rows[-1].is_empty(): rows.append([]); x = 0.0
		var i := 0
		while i < g.size():
			var n := 1
			if how == "clauses": # as far as the next comma, when that fits into one line
				while i + n < g.size() and not str(g[i + n - 1][-1].s).ends_with(","): n += 1
				var sum := -sp; for j in n: sum += _w(g[i + j], fs) + sp
				if sum > w: pass # too long for one line: word by word
				elif x > 0.0 and x + sp + sum > w: rows.append([]); x = 0.0
			for j in n:
				var u: Array = g[i + j]; var uw := _w(u, fs); if x > 0.0 and x + sp + uw > w: rows.append([]); x = 0.0
				if x > 0.0: x += sp
				for a: Dictionary in u: x = _put(rows[-1], a, x, fs)
			i += n
	return rows
## Two parts of one long box that stand beside each other are one again, and so are plain words
static func _put(row: Array, a: Dictionary, x: float, fs: int) -> float:
	var last: Dictionary = row[-1] if not row.is_empty() else {}
	if not last.is_empty() and a.box == last.box and (not a.box or is_same(last.p, a.p)): last.s += (" " if a.box or x > last.x + last.w + 1.0 else "") + a.s; last.w = UiKit.width(last.s, fs, a.box) + (PAD * 2.0 if a.box else 0.0); return last.x + last.w
	var w := UiKit.width(a.s, fs, a.box) + (PAD * 2.0 if a.box else 0.0); row.append({"s": a.s, "x": x, "w": w, "box": a.box, "p": a.p, "t": a.p.t, "k": a.p.k, "st": a.p.st}); return x + w
