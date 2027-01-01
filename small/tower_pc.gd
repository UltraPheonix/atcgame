class_name TowerPc
extends OldKit
## The old Tower computer: who waits, where they said they are, and what one can answer. It has no radar, and it does not know whether the runway is free: that is seen out of the window.
## Click somebody, or press 1 to 9 in the list. Then 1 to 4 choose the answer, left and right a word in the sentence, up and down change it, Enter says it, Escape goes back.

const BG := Color("050607"); const INK := Color("d8d8d0"); const DIM := Color("84847e"); const DARK := Color("4a4a46"); const SEA := Color("3c5a68")
const COMES := Color("e6c35a"); const LEAVES := Color("6fb4d6"); const WAITS := Color("f08a3a"); const BAD := Color("e04a38"); const GOOD := Color("62b06a"); const WHITE := Color("ffffff")
const PAGES := ["Field", "Air", "Plans"]
var page := "Field"
var st: SmallStation
var chosen := ""                         ## who
var order := 0                           ## which answer
var more := 0                            ## the answers from this one on are shown
var word := -1                           ## which word of the sentence, -1 none
var _orders: Array = []
var _kind := ""
var _spots := {}                         ## who -> where he is drawn

func setup(_ctx := {}) -> void: pass
func _st() -> SmallStation: return st if st != null else SmallStation.it
func fld() -> SmallField: return (st if st != null else SmallStation.it).field if st != null or SmallStation.it != null else null

# ------------------------------------------------------------------ the map
## Metres to points. Along the runway the scale is right, across it the field is drawn wider than it is, and far away everything is pushed together.
static func spot(p: Vector2) -> Vector2:
	var x := 222.0 + p.x * 0.1652 if absf(p.x) <= 920.0 else 222.0 + signf(p.x) * (152.0 + minf((absf(p.x) - 920.0) * 0.0235, 44.0))
	if p.y > 125.0: x = 234.0 + (p.x - SmallField.GATEWAY) * 1.04           # the stands are drawn wider than they are: their names need the room
	var y := 246.0 + (p.y * 0.0558 if p.y > -1900.0 else -106.0 + maxf((p.y + 1900.0) * 0.0042, -72.0)) if p.y <= 0.0 else 246.0 + p.y * 0.44
	return Vector2(x, y).round()

func _paint() -> void:
	var f := fld(); box(0, 0, W, H, BG); if f == null: text(24, 24, "Waiting for the airfield", "mono15", DIM); return
	_top(f); _fresh(f)
	match page:
		"Field": _field(f); _side(f); _people(f); _ask(f)
		"Air": _air(f); _side(f); _ask(f)
		"Plans": _plans(f)
	_foot(f)

func _top(f: SmallField) -> void:
	box(0, 0, W, 22, Color("23272a")); var x := 6
	for p: String in PAGES:
		var w := wide(p, "mono15b") + 12; if p == page: box(x - 2, 2, w, 20, BG)
		text(x + 4, 4, p, "mono15b" if p == page else "mono15", WHITE if p == page else DIM); hit(x - 2, 0, w, 22, func() -> void: page = p; chosen = ""); x += w + 2
	text(186, 4, SmallField.clock(f.t, true), "mono15b", WHITE); text(274, 4, "Wind " + f.wind(), "mono15", INK); text(428, 4, "Runway " + f.rwy, "mono15", INK); text(634, 4, "118.300", "mono15", INK, "r")

func _field(f: SmallField) -> void:
	poly([Vector2(6, 118), Vector2(60, 92), Vector2(190, 66), Vector2(330, 74), Vector2(440, 106)], SEA); poly([Vector2(6, 372), Vector2(90, 392), Vector2(230, 398), Vector2(350, 378), Vector2(440, 340)], SEA)
	dashed([Vector2(70, 246), Vector2(28, 246), Vector2(28, 140), Vector2(412, 140), Vector2(412, 246), Vector2(374, 246)], DARK, 5, 5)
	var busy := f.holder != ""; box(70, 238, 304, 16, Color("33301c") if busy else BG, COMES if busy else INK); box(40, 236, 27, 18, BG); text(64, 240, "09", "mono15b" if f.rwy == "09" else "mono13", INK if f.rwy == "09" else DIM, "r"); text(380, 256, "27", "mono15b" if f.rwy == "27" else "mono13", INK if f.rwy == "27" else DIM)
	dashed([Vector2(84, 246), Vector2(360, 246)], Color("8a8a82"), 8, 7)
	for k: String in SmallField.LINKS: var a := spot(Vector2(SmallField.LINKS[k], 0)); line(Vector2(a.x, 254), Vector2(a.x, 292), DIM); text(a.x - 5, 274, k, "mono13", DARK, "r")
	line(spot(Vector2(SmallField.LINKS.A1, SmallField.TAXI)), spot(Vector2(SmallField.LINKS.A2, SmallField.TAXI)), DIM); var g := spot(Vector2(SmallField.GATEWAY, 0)).x; line(Vector2(g, 292), Vector2(g, 312), DIM); line(Vector2(178, 312), Vector2(408 if "stands_ga" in f.built else 342, 312), DIM)
	for k: String in SmallField.STANDS: if int(k) < 6 or "stands_ga" in f.built: var x := spot(Vector2(SmallField.STANDS[k][0], SmallField.LANE)).x; line(Vector2(x, 312), Vector2(x, 320), DIM); if not f.planes.any(func(q: SmallPlane) -> bool: return q.stand == k): text(x, 322, k, "mono13", DARK, "c")
	var me := spot(SmallField.YOU); box(me.x - 4, me.y - 4, 9, 9, BG, INK); text(me.x, me.y + 8, "you", "mono13", INK, "c")
	if busy: text(222, 222, "%s has the runway" % f.holder, "mono13", COMES, "c")

func _colour(a: SmallPlane) -> Color: return BAD if a.want == "silent" else WAITS if a.want != "" else COMES if a.arriving else LEAVES

## Everybody at the place he spoke of last. The older the word, the wider the ring around it. Who is further out than this map stands at its edge.
func _people(f: SmallField) -> void:
	_spots = {}; var used: Array[Rect2] = [Rect2(spot(SmallField.YOU) - Vector2(16, 6), Vector2(32, 28)), Rect2(64, 236, 316, 20), Rect2(174, 272, 20, 16), Rect2(332, 272, 20, 16)]; if f.holder != "": used.append(Rect2(150, 220, 146, 16))
	for a in f.planes: if a.said.at >= 0.0: used.append(Rect2(_edge(spot(a.said.p)) - Vector2(4, 4), Vector2(9, 9)))
	for a in f.planes:
		if a.said.at < 0.0: continue
		var real := spot(a.said.p); var at := _edge(real); var c := _colour(a); var old := f.t - float(a.said.at); var moving: bool = a.phase not in [&"parked", &"holding", &"vacated", &"lineup", &"stuck"]; _spots[a.cs] = at
		if moving and old > 45.0 and at == real: ring(at, clampf(old * 0.09, 6.0, 30.0), DARK)
		box(at.x - 4, at.y - 4, 9, 9, c if old < 45.0 or not moving else BG, c); if a.cs == chosen: ring(at, 11, WHITE)
		hit(at.x - 12, at.y - 12, 24, 24, choose.bind(a.cs)); if a.cs == chosen and _orders.size() > 0: continue
		_tag(a, at, (str(a.said.what) + (", %s ago" % SmallField.ago(old) if moving and at == real else "")) if a.want == "" or old > 45.0 and moving else str(SmallField.WANTS[a.want][0]), used, at.y > 300)
func _edge(p: Vector2) -> Vector2: return p.clamp(Vector2(12, 40), Vector2(432, 380)).round()
## Name and a line below it, beside the mark, where nothing else is written.
func _tag(a: SmallPlane, at: Vector2, say: String, used: Array[Rect2], below := false) -> void:
	var c := _colour(a); var w1 := wide(a.cs, "mono15b"); var w := maxi(w1, wide(say, "mono13")); var best := Vector2(clampf(at.x + 9, 3, 443 - w), clampf(at.y - 12, 25, 370))
	var near: Array = [Vector2(-w / 2, 10), Vector2(-w / 2, 38), Vector2(9, 3), Vector2(-9 - w, 3), Vector2(-w / 2, 66)] if below else []
	for q: Vector2 in near + [Vector2(9, -12), Vector2(-9 - w, -12), Vector2(9, 5), Vector2(-9 - w, 5), Vector2(-w / 2, 8), Vector2(-w / 2, -36), Vector2(12, -30), Vector2(-12 - w, -30), Vector2(-w / 2, 24), Vector2(-w / 2, -52), Vector2(-w / 2, 52), Vector2(-w / 2, -66), Vector2(-w / 2, -80), Vector2(w + 24, -12), Vector2(-2 * w - 24, -12), Vector2(w / 2 + 20, -40)]:
		var b := Vector2(clampf(at.x + q.x, 3, 443 - w), at.y + q.y); var r := Rect2(b, Vector2(w, 27))
		if b.y > 24 and b.y < 373 and not used.any(func(u: Rect2) -> bool: return u.intersects(r)): best = b; break
	used.append(Rect2(best, Vector2(w, 27))); box(best.x - 1, best.y + 1, w1 + 2, 13, BG); box(best.x - 1, best.y + 14, wide(say, "mono13") + 2, 13, BG); var left := best.x < at.x - w * 0.6; var tx := best.x + w if left else best.x
	text(tx, best.y, a.cs, "mono15b", c, "r" if left else "l"); text(tx, best.y + 14, say, "mono13", WAITS if a.want != "" and a.want != "silent" else DIM, "r" if left else "l"); hit(best.x, best.y, w, 27, choose.bind(a.cs))

# ------------------------------------------------------------------ the sky around
func _air(f: SmallField) -> void:
	_spots = {}; var c := Vector2(222, 219); var k := 15.5 / SmallField.NM; var used: Array[Rect2] = [Rect2(c.x - 24, c.y - 4, 48, 24)]; for s: String in SmallField.OUTSIDE: var q: Vector2 = c + SmallField.OUTSIDE[s] * k; used.append(Rect2(q.x - 2, q.y - 6, 12 + wide(s.trim_prefix("the "), "mono13"), 13))
	var up: Array = f.planes.filter(func(a: SmallPlane) -> bool: return a.said.at >= 0.0 and a.phase in [&"inbound", &"outside", &"join", &"downwind", &"base", &"final", &"climb"])
	for m: int in [3, 6, 11]: ring(c, m * 15.5, DARK); text(c.x + 3, c.y + m * 15.5 - 14, "%d" % m, "mono13", DARK)
	for s: String in SmallField.OUTSIDE: var q: Vector2 = c + SmallField.OUTSIDE[s] * k; box(q.x - 2, q.y - 2, 5, 5, SEA); text(q.x + 7, q.y - 6, s.trim_prefix("the "), "mono13", SEA)
	box(c.x - 8, c.y - 1, 17, 3, INK); text(c.x, c.y + 6, "Halden", "mono13", INK, "c"); text(10, 30, "As the pilots said it. Miles around the field.", "mono13", DIM)
	var where := func(a: SmallPlane) -> Vector2: return (c + (a.said.p * k).limit_length(182.0)).round()
	for a: SmallPlane in up: used.append(Rect2(where.call(a) - Vector2(4, 4), Vector2(9, 9)))
	for a: SmallPlane in up:
		var at: Vector2 = where.call(a); var old := f.t - float(a.said.at); _spots[a.cs] = at; var col := _colour(a); ring(at, clampf(old * 0.06, 5.0, 40.0), DARK); box(at.x - 4, at.y - 4, 9, 9, col if old < 45.0 else BG, col); hit(at.x - 12, at.y - 12, 24, 24, choose.bind(a.cs))
		if a.cs == chosen: ring(at, 11, WHITE); if _orders.size() > 0: continue
		_tag(a, at, str(SmallField.WANTS[a.want][0]) if a.want != "" else "%s ago" % SmallField.ago(old), used)

# ------------------------------------------------------------------ the plan of the day
func _plans(f: SmallField) -> void:
	var x := [10, 88, 176, 268, 372, 436, 520]; var h := ["Time", "Plane", "Type", "", "Code", "Stand", "State"]
	for i in 7: text(x[i], 30, h[i], "mono13", DIM)
	line(Vector2(8, 46), Vector2(632, 46), DARK); var y := 51; var l: Array = f.planes.duplicate(); l.sort_custom(func(a: SmallPlane, b: SmallPlane) -> bool: return a.due < b.due); l.append_array(f.next_ones(16))
	if l.is_empty(): text(10, y, "Nobody has sent a flight plan.", "mono15", DIM)
	for a: SmallPlane in l.slice(0, 18):
		var here := a in f.planes; var c := (_colour(a) if here else DIM); text(x[0], y, SmallField.clock(a.due), "mono15", INK if here else DIM); text(x[1], y, a.cs, "mono15b" if here else "mono15", c); text(x[2], y, a.name, "mono15", DIM); text(x[3], y, ("from " if a.arriving else "to ") + a.place.get_slice(" ", 0), "mono13", DIM)
		text(x[4], y, a.squawk if a.ifr else "no", "mono15", INK if a.ifr and here else DARK); text(x[5], y, a.stand if a.stand != "" else "", "mono15", INK)
		var s := ("released until " + SmallField.clock(a.released) if a.released > f.t and not a.arriving else str(a.said.what)) if here else ("lands" if a.arriving else "leaves"); fit(x[6] if s.length() < 13 else 634, y + 1, s, 190, "mono13", INK if here else DIM, "l" if s.length() < 13 else "r")
		if here: hit(4, y - 1, 632, 18, func() -> void: page = "Field"; choose(a.cs))
		y += 19

# ------------------------------------------------------------------ who waits
func _side(f: SmallField) -> void:
	line(Vector2(446, 22), Vector2(446, 401), DARK); var w := f.waiting(); text(456, 30, "Waiting for you" if w.size() < 2 else "%d wait for you" % w.size(), "mono13", DIM if w.size() < 4 else WAITS); var y := 48; var n := 0
	for q: Dictionary in w.slice(0, 7):
		n += 1; var on: bool = q.id == chosen; if on: box(450, y - 3, 187, 35, INK)
		var c := BG if on else BAD if q.kind == "silent" else LEAVES if q.kind in ["phone", "car"] and f.t - q.at < 60.0 else WAITS; text(456, y, str(n), "mono15", BG if on else DIM); text(470, y, q.id, "mono15b", c); text(632, y, SmallField.ago(f.t - q.at), "mono15b", c, "r"); fit(470, y + 15, q.what, 164, "mono13", BG if on else INK); hit(450, y - 3, 187, 35, choose.bind(q.id)); y += 38
	if w.is_empty(): text(456, y, "nobody", "mono15", DIM); y += 24
	if w.size() > 7: text(470, y, "and %d more" % (w.size() - 7), "mono13", WAITS); y += 18
	y += 6; var quiet := f.planes.filter(func(a: SmallPlane) -> bool: return a.want == "" and a.phase != &"parked" and a.said.at >= 0.0)
	if not quiet.is_empty() and y < 320:
		text(456, y, "With you", "mono13", DIM); y += 16
		for a: SmallPlane in quiet: if y < 350: text(456, y, a.cs, "mono15", _colour(a)); fit(632, y + 1, str(a.said.what).replace(" miles", " mi") if str(a.said.what).length() > 12 else str(a.said.what), 166 - wide(a.cs, "mono15"), "mono13", DIM, "r"); hit(450, y - 1, 187, 17, choose.bind(a.cs)); y += 17
		y += 6
	if y < 352:
		text(456, y, "Next", "mono13", DIM); y += 16
		for a: SmallPlane in f.next_ones(6): if y < 388: text(456, y, a.cs, "mono15", COMES if a.arriving else LEAVES); text(632, y + 1, ("lands " if a.arriving else "leaves ") + SmallField.clock(a.due), "mono13", DIM, "r"); y += 17

# ------------------------------------------------------------------ the answers
func choose(id: String) -> void:
	chosen = id if chosen != id else ""; order = 0; more = 0; word = -1; _kind = ""; queue_redraw()
	if st != null: st.selected = chosen
## The answers change when the plane gets somewhere else. Words that were already changed by hand stay.
func _fresh(f: SmallField) -> void:
	if chosen == "": _orders = []; return
	var a := f.find(chosen); var x := f.other(chosen); if a == null and x.is_empty(): chosen = ""; _orders = []; return
	var k := "%s %s %s %s %s" % [a.phase, a.clearance, a.long_way, a.released > f.t, a.want] if a != null else "%s %s" % [x.want, x.get("on", false)]
	if k == _kind: return
	var was: String = _orders[order].id if order < _orders.size() else ""; _kind = k; _orders = f.orders(chosen); order = 0; more = 0; word = -1
	for i in _orders.size(): if _orders[i].id == was: order = i; more = 0 if i < 4 else 4
func _slots() -> Array: return _orders[order].parts.filter(func(q: Variant) -> bool: return q is Dictionary and q.all.size() > 1) if order < _orders.size() else []
func turn(s: Dictionary, by := 1) -> void: s.v = s.all[posmod(s.all.find(s.v) + by, s.all.size())]; queue_redraw()
func say() -> void:
	if order >= _orders.size(): return
	var f := fld(); f.give(chosen, _orders[order]); chosen = ""; _orders = []; _kind = ""; word = -1; Bus.ui_sound.emit("confirm"); queue_redraw()

func _ask(f: SmallField) -> void:
	if _orders.is_empty(): return
	var a := f.find(chosen); var show := _orders.slice(more, more + 4); var extra := _orders.size() > 4; var h := 26 + 21 * (show.size() + (1 if extra else 0)); var at: Vector2 = _spots.get(chosen, Vector2(446, 60)); var w := 224
	var x := clampf(at.x - w - 26 if at.x > 230 else at.x + 26, 8, 444 - w - 8); var y := clampf(at.y - h / 2.0, 28, 396 - h); if not _spots.has(chosen): x = 444 - w - 8; y = 48
	if _spots.has(chosen): line(Vector2(x + w if at.x > x + w else x, at.y), Vector2(at.x + (-11 if at.x > x else 11), at.y), INK)
	box(x, y, w, h, BG, INK); text(x + 8, y + 6, chosen, "mono15b", WHITE)
	if a != null: fit(x + w - 8, y + 7, "%s, %d on board" % [a.name, a.on_board], w - 24 - wide(chosen, "mono15b"), "mono13", DIM, "r")
	for i in show.size():
		var n := more + i; var on := n == order; var yy := y + 25 + i * 21; if on: box(x + 4, yy - 2, w - 8, 20, INK)
		text(x + 10, yy, str(i + 1), "mono15b", BG if on else COMES); fit(x + 28, yy, show[i].label, w - 36, "mono15b" if on else "mono15", BG if on else INK); hit(x + 4, yy - 2, w - 8, 20, _pick.bind(n))
	if extra: var yy := y + 25 + show.size() * 21; text(x + 10, yy, "5", "mono15b", COMES); text(x + 28, yy, "Something else", "mono15", DIM); hit(x + 4, yy - 2, w - 8, 20, other_ones)
## The first click chooses the answer, the second says it.
func _pick(n: int) -> void:
	if order == n: say()
	else: order = n; word = -1
func other_ones() -> void: more = 0 if more + 4 >= _orders.size() else more + 4; order = more; word = -1

# ------------------------------------------------------------------ the sentence, and what was heard last
func _foot(f: SmallField) -> void:
	box(0, 402, W, 78, Color("14171a")); var on := not _orders.is_empty(); text(8, 406, "You say", "mono13", DIM)
	if on:
		text(70, 406, "click a marked word to change it" if not _slots().is_empty() else "", "mono13", DARK); box(506, 420, 126, 26, INK); text(569, 426, "Enter: say it", "mono15b", BG, "c"); hit(506, 420, 126, 26, say); _sentence(_orders[order])
	elif f.air_free > f.t and not f.log.is_empty() and f.log[-1].kind == "you": para(8, 420, f.log[-1].text, 620, "mono15b", WHITE, 15, 2)
	else:
		var s := _st(); var go := s != null and s.can_wait()
		text(8, 420, "Click somebody, or press 1 to 9." if not f.waiting().is_empty() else "The time passes until somebody calls." if s != null and s.passing else "Nobody needs you right now.", "mono15b", WHITE)
		if s != null and s.days and f.over(): text(8, 437, "Nobody else comes today. Time to go to bed.", "mono13", DIM)
		elif go and not s.passing: box(506, 420, 126, 26, INK); text(569, 426, "Enter: wait", "mono15b", BG, "c"); hit(506, 420, 126, 26, s.wait); var n := f.next_call(); if n > 0.0 and f.idle(): text(8, 437, "The next one should call at about %s." % SmallField.clock(ceilf(n / 300.0) * 300.0), "mono13", DIM)
	line(Vector2(0, 455), Vector2(640, 455), Color("33373a")); var heard := f.log.filter(func(l: Dictionary) -> bool: return l.kind != "you")
	if heard.is_empty(): return
	var l: Dictionary = heard[-1]; var a := f.find(l.who); var x := text(8, 461, l.who, "mono15b", (COMES if a.arriving else LEAVES) if a != null else LEAVES); fit(x + 12, 461, l.text, 620 - x, "mono15", INK)

## The words of the sentence one after the other. Those that can be changed have a line under them.
func _sentence(o: Dictionary) -> void:
	var x := 8; var y := 420; var n := 0; var list := _slots()
	for q: Variant in o.parts:
		if q is Dictionary and q.all.size() > 1:
			var s: String = q.v.strip_edges().trim_suffix(",") if q.v != "" else "(no warning)"; var w := wide(s, "mono15b"); if x + w > 494: x = 8; y += 16
			var i := list.find(q); var picked := i == word; if picked: box(x - 2, y - 1, w + 4, 16, COMES)
			text(x, y, s, "mono15b", BG if picked else COMES if q.v != "" else DIM); box(x, y + 14, w, 1, COMES); hit(x - 2, y - 2, w + 4, 18, func() -> void: word = i; turn(q)); x += w; if q.v.ends_with(", "): x = text(x, y, ",", "mono15b", WHITE) + 9
			elif q.v == "": x += 9
			n += 1; continue
		var words: PackedStringArray = (q.v if q is Dictionary else str(q)).split(" ")
		for i in words.size():
			var s := words[i] + (" " if i < words.size() - 1 else ""); var w := wide(s, "mono15b"); if x + wide(words[i], "mono15b") > 494: x = 8; y += 16
			if s != "" and not (x == 8 and s == " "): text(x, y, s, "mono15b", WHITE); x += w

# ------------------------------------------------------------------ keys
func key(k: int) -> bool:
	var f := fld(); if f == null: return false
	queue_redraw(); _fresh(f)
	match k:
		KEY_TAB: page = PAGES[(PAGES.find(page) + 1) % 3]; return true
		KEY_ESCAPE:
			if chosen == "": return false
			chosen = ""; _orders = []; return true
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _orders.is_empty():
				var s := _st(); if s == null or not s.can_wait(): return false
				s.wait(); return true
			say(); return true
		KEY_LEFT, KEY_RIGHT:
			var n := _slots().size(); if n == 0: return false
			word = posmod(word + (1 if k == KEY_RIGHT else -1), n) if word >= 0 else (0 if k == KEY_RIGHT else n - 1); return true
		KEY_UP, KEY_DOWN:
			if _slots().is_empty(): return false
			word = maxi(word, 0); turn(_slots()[word], 1 if k == KEY_UP else -1); return true
	if k >= KEY_1 and k <= KEY_9:
		var n := k - KEY_1
		if _orders.is_empty():
			var w := f.waiting(); if n >= w.size(): return false
			choose(w[n].id); return true
		if n == 4 and _orders.size() > 4: other_ones(); return true
		if more + n < mini(_orders.size(), more + 4): order = more + n; word = -1; return true
	return false
