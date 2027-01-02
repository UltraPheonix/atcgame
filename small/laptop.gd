class_name SmallLaptop
extends OldKit
## The laptop beside the Tower computer: one program at a time, F1 to F8. The airport as a business: letters, money, the bank, building, weather, repairs. Everything on it comes from the company (career/company.gd)
## and from the airfield. While one reads here nobody looks out of the window.

const KEYS := ["Mail", "Money", "Bank", "Build", "Weather", "Planes", "Repairs", "Menu"]
const FREE_KEYS := ["Today", "Planes", "Weather", "Menu"]          ## free play has no letters, no bank and nothing to build
const TITLES := {"Menu": "Halden Airport", "Today": "Today on the island", "Planes": "Planes near you", "Bank": "Bay Credit Bank"}
## What the things are called on the page where they are repaired, and what one is without.
const THINGS := {"radio": ["Radio", "you hear nobody"], "lights": ["Runway lamps", "no planes after sunset"], "weather": ["Wind and weather mast", "you read the windsock"], "generator": ["Generator, started by hand", "a power cut stays dark"],
	"display": ["This laptop", "no mail, no bank"], "phones": ["Telephones", "help comes 25 s later"], "surface": ["Ground radar", "look out of the window"], "ils": ["Landing beam", "no landings in fog"]}
var page := "Menu"
var st: SmallStation
var boot := -1.0                         ## s since it was switched on, -1: it runs
var mail := 0                            ## the letter that is open
var pick := 0                            ## the building that is chosen
var loan := 1; var days := 1             ## the sums and times that are chosen at the bank
var note := ""                           ## the answer to the last button
var _note_t := 0.0
var _seen: Array = []                    ## the picture of the sky, 8 s old: [callsign, where, feet, comes, trail]
var _next_look := 0.0

func setup(_ctx := {}) -> void: pass
func s_() -> SmallStation: return st if st != null else SmallStation.it
func keys() -> Array: var s := s_(); return FREE_KEYS if s != null and s.carefree else KEYS
func start() -> void: boot = 0.0; page = "Menu"
func open(p: String) -> void: page = p; note = ""; queue_redraw()
func _process(d: float) -> void:
	super(d); _note_t -= d; if _note_t < 0.0: note = ""
	if boot >= 0.0: boot += d; if boot > 7.0: boot = -1.0
func key(k: int) -> bool:
	if boot >= 0.0: return true
	if k >= KEY_F1 and k <= KEY_F8: var l := keys(); if k - KEY_F1 < l.size(): open(l[k - KEY_F1])
	if k >= KEY_F1 and k <= KEY_F8: return true
	return false
func _answer(r: Dictionary) -> void: note = str(r.get("text", "")); _note_t = 9.0; queue_redraw()

func _paint() -> void:
	var s := s_()
	if boot >= 0.0: _starts(s); return
	box(0, 0, W, H, FACE); if s == null or s.co == null: text(20, 40, "No airport."); return
	_frame(s); call("_" + page.to_lower(), s)
	if note != "": var l := lines(note, 400, "sans12b"); var h := 20 + l.size() * 17; plate(110, 200 - h / 2, 420, h + 32, PAPER); para(122, 210 - h / 2, note, 400, "sans12b"); button(440, 200 + h / 2, 80, "All right", func() -> void: note = "", true)

static func m(v: float) -> String: return Ledger_.money(v)
const Ledger_ := preload("res://career/ledger.gd")
func _date(s: SmallStation) -> String: var q: PackedStringArray = s.co.calendar.date_text().split(" "); return "%s %s %s" % [q[0].left(3), q[1], q[2].left(3)]

func _frame(s: SmallStation) -> void:
	box(0, 0, W, 24, BLUE); text(8, 4, TITLES.get(page, page), "sans14b", Color.WHITE); var soft := Color("d5dfe6"); text(632, 5, SmallField.clock(s.field.t), "sans12b", Color.WHITE, "r"); text(586, 5, _date(s), "sans12", soft, "r")
	frame(472, 7, 21, 10, soft); box(493, 10, 2, 4, soft); box(474, 9, int(17 * s.battery), 6, soft); text(467, 5, "%d%%" % int(s.battery * 100), "sans12", soft, "r")
	var l := keys(); for i in l.size():
		var x := 3 + i * 80; var on: bool = l[i] == page; plate(x + 1, 453, 75, 23, PRESSED if on else FACE, on); text(x + 6, 457, "F%d" % (i + 1), "sans10", DK if on else LO); text(x + 25, 456, l[i], "sans12b" if on else "sans12"); hit(x, 452, 78, 26, open.bind(l[i]), true)
		if _new(s, l[i]) > 0 and not on: box(x + 68, 455, 6, 6, RED)

func _letters(s: SmallStation) -> Array:
	var o := []
	for q: Dictionary in s.co.contracts.open_offers(): o.append({"id": "offer%d" % int(q.id), "from": q.party, "about": _about(q), "when": "today", "offer": q, "text": q.notice})
	if s.co.s.loans.size() > 0: o.append({"id": "loan", "from": "Bay Credit Bank", "about": "Your loan", "when": "Sun", "text": "Your loan is in the account. We take %s on every working day. If there is not enough in it, we write again. After three letters the bank decides what you may build." % m(s.co.bank.daily_total())})
	if s.days: o.append_array(s.letters()); return o
	o.append({"id": "center", "from": "Bay Center", "about": "Who sends whom", "when": "Sat", "text": "Planes that fly by instruments come from us. We ring you before we send one.\n\nYou may keep us waiting, but not for long. And nobody of them leaves without a release: ring us, we give you ten minutes."})
	o.append({"id": "club", "from": "Flying Club", "about": "Saturday circuits", "when": "Fri", "text": "Our pupils would like to practise again. Small planes, slow, and not all of them speak clearly. If one does not answer, look out of the window. Maybe the radio has failed."}); return o
func _about(q: Dictionary) -> String: return "%d flights a day?" % q.flights if q.get("flights", 0) > 0 else "An offer"
func _new(s: SmallStation, p: String) -> int:
	if s.carefree: return 0
	match p:
		"Mail": return _letters(s).filter(func(l: Dictionary) -> bool: return not s.letters_read.has(l.id)).size()
		"Repairs": return s.co.equipment.list().filter(func(e: Dictionary) -> bool: return e.model > 0 and e.condition < 50 or e.behind > 0).size()
	return 0

# ------------------------------------------------------------------ it starts
func _starts(s: SmallStation) -> void:
	box(0, 0, W, H, Color("0a0a0a")); var g := Color("c9c9c2"); var rows := [["Memory", "32 MB, good"], ["Disk", "2.1 GB, 310 MB free"], ["Battery", "%d%%, charging" % int((s.battery if s else 0.6) * 100)], ["Phone line", "found"], ["Clock", (_date(s) + ", " + SmallField.clock(s.field.t)) if s and s.co else "08:00"]]
	text(24, 22, "Halvard 340C", "mono15b", Color.WHITE); var y := 62
	for i in rows.size(): if boot > 0.5 + i * 0.55: text(24, y, rows[i][0], "mono15", g); text(150, y, rows[i][1], "mono15", g); y += 21
	if boot > 3.4 and s and s.co: var late: bool = not s.carefree and s.co.equipment.list().any(func(e: Dictionary) -> bool: return e.behind > 0); text(24, 180, "An update is waiting." if late else "No updates are waiting.", "mono15", YELLOW if late else g); text(24, 201, "You find it under Repairs (F7)." if late else "", "mono15", g)
	if boot > 3.8: text(24, 250, "Starting Halvard Desk 2.1", "mono15b", Color.WHITE); box(24, 276, 400, 16, Color("0a0a0a"), g); for i in int(clampf((boot - 3.8) / 3.0, 0.0, 1.0) * 22.0): box(28 + i * 18, 280, 14, 8, g)
	text(24, 446, "Made for one program at a time.", "mono15", Color("77776f"))

# ------------------------------------------------------------------ F8
func _menu(s: SmallStation) -> void:
	plate(10, 34, 306, 408); text(20, 42, "Programs", "sans14b"); var about := {"Mail": "Letters and offers", "Money": "What came in, what went out", "Bank": "Borrow and pay back", "Build": "Make the airport bigger", "Weather": "Today and two days ahead", "Planes": "Who is near you", "Repairs": "Keep things working", "Today": "Who landed, who left"}; var l := keys()
	for i in l.size() - 1:
		var k: String = l[i]; var y := 66 + i * 53; var h := hit(14, y - 2, 298, 50, open.bind(k)); var on := over == h; var n := _new(s, k); if on: box(14, y - 2, 298, 50, BLUE)
		_icon(22, y + 8, k); text(66, y + 6, k, "sans14b", Color.WHITE if on else DK); text(66, y + 25, about[k], "sans12", Color("dfe7ec") if on else SOFT)
		if n > 0: box(268, y + 12, 36, 20, RED, DK); text(286, y + 14, str(n), "sans12b", Color.WHITE, "c")
	plate(326, 34, 304, 408, PAPER, true); text(338, 42, "Good morning." if s.field.t < 43200.0 else "Good afternoon." if s.field.t < 64800.0 else "Good evening.", "sans18b"); var y := 76
	for q: Array in [["The field closes", "21:00"], ["Landed and left today", str(s.field.marks.landings + s.field.marks.takeoffs)], ["Wind", s.field.wind()], ["Runway", s.field.rwy]]: text(338, y, q[0]); text(618, y, q[1], "sans12b", DK, "r"); box(338, y + 18, 280, 1, Color("cfcfc4")); y += 24
	if s.carefree: text(338, y + 14, "Free play", "sans14b"); para(338, y + 38, "Nobody counts the money here. Everything on the island works, and it stays as you leave it.\n\nWhen the field has closed, your bed takes you to the next morning. Every day brings other planes and other weather.", 280); return
	text(338, y + 14, "In the bank"); text(338, y + 30, m(s.co.s.cash), "sans24b", RED if s.co.s.cash < 0 else DK); text(618, y + 38, "You owe " + m(s.co.bank.debt()), "sans12", DK, "r"); y += 78
	text(338, y, "Not done yet", "sans14b"); y += 24; var w := _to_do(s)
	for q: Array in w.slice(0, 5): box(338, y + 1, 13, 13, Color.WHITE, DK); fit(360, y, q[0], 258, "sans12b", RED if q[1] else DK); hit(334, y - 2, 290, 20, open.bind(q[2])); y += 22
	if w.is_empty(): text(338, y, "Everything is done.", "sans12", SOFT)
func _to_do(s: SmallStation) -> Array:
	var o := []
	for e: Dictionary in s.co.equipment.list(): if e.model > 0 and e.condition < 60: o.append(["%s: %d%%" % [THINGS[e.kind][0].get_slice(",", 0), e.condition], e.condition < 45, "Repairs"])
	for l: Dictionary in _letters(s): if l.has("offer"): o.append(["%s waits for an answer" % l.from, false, "Mail"])
	if s.co.growth.list().any(func(g: Dictionary) -> bool: return g.status == "open" and g.affordable): o.append(["You have money to build", false, "Build"])
	return o

# ------------------------------------------------------------------ free play: F1, who landed and who left
func _today(s: SmallStation) -> void:
	plate(10, 34, 408, 408, PAPER, true); text(22, 42, "Landed and left", "sans18b"); var l: Array = s.field.moves; var y := 74.0
	for q: Dictionary in l.slice(-17): text(22, y, str(q.clock).left(5), "sans12", SOFT); text(76, y, q.callsign, "sans12b"); text(190, y, "landed" if q.landing else "took off"); text(406, y, "on time" if q.on_time else "%d minutes late" % maxi(roundi(float(q.late_s) / 60.0), 1), "sans12", GREEN if q.on_time else RED, "r"); y += 21
	if l.is_empty(): text(22, y, "Nobody yet.", "sans12", SOFT)
	plate(428, 34, 202, 408); text(440, 42, "The day so far", "sans14b"); y = 72.0; var k: Dictionary = s.field.marks
	for q: Array in [["Landed", k.landings], ["Took off", k.takeoffs], ["On time", l.filter(func(m_: Dictionary) -> bool: return m_.on_time).size()], ["Flew around again", k.around], ["Too close", k.close], ["Still to come", s.still_to_come()]]: text(440, y, q[0]); text(618, y, str(int(q[1])), "sans12b", RED if q[0] == "Too close" and int(q[1]) > 0 else DK, "r"); box(440, y + 18, 178, 1, LO); y += 25
	text(440, y + 16, "Day %d" % int(s.co.s.day), "sans14b"); para(440, y + 40, "%d planes on this island since you came." % (int(s.co.s.stats.movements) + l.size()), 176)

# ------------------------------------------------------------------ F1
func _mail(s: SmallStation) -> void:
	var l := _letters(s); mail = clampi(mail, 0, l.size() - 1); plate(10, 34, 196, 408, PAPER, true)
	for i in l.size():
		var y := 36 + i * 46; var on := i == mail; if on: box(12, y, 192, 45, BLUE)
		var c := Color.WHITE if on else DK; var unread: bool = not s.letters_read.has(l[i].id); text(198, y + 5, l[i].when, "sans10", c, "r"); fit(20, y + 5, l[i].from, 138, "sans12b" if unread or on else "sans12", c); fit(20, y + 23, l[i].about, 176, "sans12", c); box(12, y + 45, 192, 1, Color("cfcfc4")); hit(12, y, 192, 45, func() -> void: mail = i)
	plate(216, 34, 414, 408, PAPER, true); if l.is_empty(): text(230, 44, "No letters.", "sans18b"); return
	var q: Dictionary = l[mail]; s.letters_read[q.id] = true; fit(230, 44, q.about, 388, "sans18b"); text(230, 70, "From %s, %s" % [q.from, q.when], "sans12", Color("5c5c55")); var y := para(230, 98, q.text, 386)
	if not q.has("offer"): return
	var o: Dictionary = q.offer; y += 8; box(230, y, 386, 1, LO); y += 10
	for r: Array in [["They bring", [o.they, "for %d working days" % o.days]], ["They pay", o.money], ["You give", [o.you_text]], ["If not", ["You pay %s for a bad day" % m(o.penalty)]]]:
		text(230, y, r[0], "sans12b"); for t: String in r[1]: y = para(318, y, t, 298, "sans12", DK, 17) + 2
		y += 7
	box(230, y, 386, 1, LO); var big: int = s.co.growth.stands().filter(func(k: String) -> bool: return int(k) < 40).size(); text(230, y + 9, "You have %d large stands." % big, "sans12", SOFT)
	var c: Array = s.co.contracts.choices(int(o.id)); var x := 232.0; var name := {"accept": "Sign it", "ask_more": "Ask for more", "promise_more": "Promise more", "decline": "Say no"}
	for i in c.size(): var id: String = c[i].id; var w := 92.0 if c.size() > 3 else 120.0; button(x, 406, w - 6, name[id], func() -> void: _answer(s.co.contracts.answer(int(o.id), id)), i == 0); x += w + 4

# ------------------------------------------------------------------ F2
func _money(s: SmallStation) -> void:
	var d: Dictionary = s.co.ledger.sum_up(s.co.s.today); plate(10, 34, 330, 408, PAPER, true); text(22, 42, "Today", "sans18b"); var y := 74
	if d.groups.is_empty(): y = para(22, y, "Nothing yet. A small plane pays %s when it lands, an ATR %s. Half of that again when it leaves." % [m(Ledger_.fee("C172", true)), m(Ledger_.fee("AT76", true))], 306, "sans12", SOFT)
	for side: int in [1, -1]:
		var g: Array = d.groups.filter(func(q: Dictionary) -> bool: return signf(q.total) == side); if g.is_empty(): continue
		text(22, y, "Came in" if side > 0 else "Went out", "sans12b"); y += 20
		for q: Dictionary in g: fit(22, y, _what(q), 226, "sans12", RED if q.kind in ["fine", "penalty"] else DK); text(328, y, m(absf(q.total)), "sans12", RED if q.kind in ["fine", "penalty"] else DK, "r"); y += 20
		y += 8
	box(22, y, 306, 1, DK); y += 8; text(22, y, "Left over", "sans14b", GREEN if d.net >= 0 else RED); text(328, y, m(d.net), "sans14b", GREEN if d.net >= 0 else RED, "r"); y += 30; text(22, y, "Tonight also", "sans12b"); y += 20
	for q: Array in [["Keeping it running", s.co.growth.upkeep() + s.co.equipment.upkeep()], ["Bank", s.co.bank.daily_total()]]: if q[1] > 0: text(22, y, q[0], "sans12", SOFT); text(328, y, m(q[1]), "sans12", SOFT, "r"); y += 20
	text(22, 420, "On time: %d of %d" % [s.field.marks.on_time, s.field.marks.on_time + s.field.marks.late], "sans12", SOFT)
	plate(350, 34, 280, 408); text(362, 42, "In the bank"); text(362, 58, m(s.co.s.cash), "sans24b"); text(362, 100, "The last ones who paid", "sans12b"); plate(362, 120, 256, 312, PAPER, true); y = 126; var l: Array = s.co.s.today.duplicate(); l.reverse()
	for q: Dictionary in l.slice(0, 15): text(370, y, q.t if q.t != "" else "-", "sans12", SOFT); fit(412, y, q.text, 146, "sans12", RED if q.amount < 0 else DK); text(610, y, m(q.amount), "sans12b", RED if q.amount < 0 else DK, "r"); y += 20
	if l.is_empty(): text(370, y, "Nobody yet.", "sans12", SOFT)
func _what(q: Dictionary) -> String: return {"fee": "%d landings and take-offs" % q.count if q.count != 1 else "1 landing or take-off", "fine": "Close calls", "loan": "From the bank", "start": "Your savings", "equipment": "Repairs and new things", "project": "Building"}.get(q.kind, q.name)

# ------------------------------------------------------------------ F3
func _bank(s: SmallStation) -> void:
	plate(10, 34, 620, 408, PAPER, true); text(26, 44, "Borrow money", "sans18b"); var owe: int = s.co.bank.debt(); text(26, 72, "You owe %s and pay %s a day." % [m(owe), m(s.co.bank.daily_total())] if owe > 0 else "You owe nothing.", "sans12", SOFT)
	var most: int = s.co.bank.headroom(); var sums := [0.12, 0.28, 0.55, 1.0].map(func(k: float) -> int: return maxi(int(most * k / 100.0) * 100, 100)); var times := [12, 20, 32]; text(26, 104, "How much", "sans12b")
	for i in 4: _choice(28 + i * 92, 124, 82, m(sums[i]), i == loan, func() -> void: loan = i)
	text(26, 168, "Pay it back in", "sans12b"); for i in 3: _choice(28 + i * 92, 188, 82, "%d days" % times[i], i == days, func() -> void: days = i)
	var t: Dictionary = s.co.bank.terms(sums[loan], times[days]); plate(28, 238, 386, 134, Color("e9e9df"), true); text(42, 248, "You get"); text(42, 264, m(t.amount), "sans24b"); text(172, 248, "You pay a day"); text(172, 264, m(t.daily), "sans24b"); text(300, 248, "In the end"); text(300, 264, m(t.daily * t.days), "sans24b")
	text(42, 308, "So the loan costs you %s." % m(t.interest), "sans12b"); text(42, 328, "With what you owe already: %s a day." % m(t.daily + s.co.bank.daily_total())); var earn: float = s.co.ledger.average_net(); text(42, 346, "A usual day leaves %s." % m(earn) if s.co.s.statements.size() > 2 else "Nobody knows yet what a usual day leaves.", "sans12", SOFT)
	button(30, 396, 150, "Take the loan", func() -> void: _answer(s.co.bank.borrow(t.amount, t.days, "office")), true, most >= 100); if owe > 0: button(196, 396, 150, "Pay back the oldest", func() -> void: _answer(s.co.bank.repay(int(s.co.s.loans[0].id))), false, s.co.s.cash > 0)
	box(438, 104, 1, 324, LO); text(456, 104, "What the bank sees", "sans12b"); var y := 128; var rep: float = s.co.s.reputation
	for q: Array in [["Your name", "good" if rep > 45 else "fair" if rep > 25 else "nobody knows you"], ["Missed payments", str(int(s.co.s.bank.missed_ever)) if s.co.s.bank.missed_ever > 0 else "none"], ["You may still borrow", m(most)], ["Loans at once", "%d of 3" % s.co.s.loans.size()]]: text(456, y, q[0], "sans12", SOFT); text(456, y + 16, q[1], "sans12b"); y += 42
	para(456, y + 6, "If you miss three payments, the bank decides what you may build.", 160, "sans12", SOFT)
func _choice(x: float, y: float, w: float, t: String, on: bool, f: Callable) -> void: plate(x, y, w, 28, BLUE if on else FACE, on); text(x + w / 2, y + 6, t, "sans12b" if on else "sans12", Color.WHITE if on else DK, "c"); hit(x, y, w, 28, f, true)

# ------------------------------------------------------------------ F4
const PLACE := {"stands_remote": Rect2(262, 206, 58, 38), "stands_ga": Rect2(250, 253, 34, 28), "waiting_room": Rect2(212, 292, 16, 14), "fuel_farm": Rect2(262, 288, 20, 16), "isl_hangar": Rect2(290, 284, 26, 20), "isl_approach": Rect2(317, 186, 17, 14), "isl_radar": Rect2(82, 246, 14, 16), "ground_desk": Rect2(64, 244, 28, 28), "runway_long": Rect2(18, 180, 20, 26), "surface_radar": Rect2(108, 214, 26, 20), "ils_south": Rect2(304, 180, 26, 26), "terminal": Rect2(140, 282, 84, 24)}
func _build(s: SmallStation) -> void:
	plate(10, 34, 330, 408, WATER, true); fill(PackedVector2Array([Vector2(14, 172), Vector2(60, 128), Vector2(150, 112), Vector2(260, 116), Vector2(330, 140), Vector2(334, 250), Vector2(318, 312), Vector2(220, 334), Vector2(120, 326), Vector2(44, 300), Vector2(16, 252)]), LAND, Color("6c7a52"))
	box(40, 184, 276, 18, Color("6d6d68"), DK); for i in 12: box(54 + i * 21, 192, 10, 2, Color("e8e8e0"))
	for x: int in [150, 292]: box(x, 202, 9, 40, Color("85857e"))
	box(150, 236, 151, 9, Color("85857e")); box(188, 245, 9, 8, Color("85857e")); box(140, 253, 110, 28, Color("85857e"), DK); for i in 6: box(150 + i * 18, 256, 1, 20, Color("e8e8e0"))
	box(106, 258, 16, 16, PAPER, DK); box(110, 262, 8, 8, BLUE); text(114, 276, "Tower", "sans10", DK, "c"); box(166, 292, 44, 14, RED, DK); text(188, 308, "Hall", "sans10", DK, "c"); text(20, 44, "Halden", "sans14b"); text(20, 62, "Runway 1,840 m", "sans12", Color("34454e"))
	for id: String in PLACE: if s.co.growth.has(id): var r: Rect2 = PLACE[id]; box(r.position.x, r.position.y, r.size.x, r.size.y, Color("85857e") if id == "stands_ga" else PAPER if id != "isl_hangar" else GREEN, DK)
	var l: Array = s.co.growth.list().filter(func(g: Dictionary) -> bool: return g.status != "done"); l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.status == "locked") < (b.status == "locked") if (a.status == "locked") != (b.status == "locked") else a.price < b.price); l = l.slice(0, 6); pick = clampi(pick, 0, l.size() - 1)
	plate(350, 34, 280, 408, PAPER, true); text(362, 42, "You can build", "sans14b"); var y := 66
	for i in l.size():
		var g: Dictionary = l[i]; var on := i == pick; if on: box(352, y - 3, 276, 38, BLUE)
		var c: Color = Color.WHITE if on else DK if g.status != "locked" and g.affordable else FAINT; text(620, y, m(g.price), "sans12b", c, "r"); fit(362, y, g.name, 196, "sans12b", c); fit(362, y + 16, "%d day%s%s" % [g.days, "" if g.days == 1 else "s", ", is being built" if g.status in ["active", "building"] else (", " + str(g.reasons[0]).trim_suffix(".").left(1).to_lower() + str(g.reasons[0]).trim_suffix(".").substr(1)) if not g.reasons.is_empty() else ""], 256, "sans10", c); hit(352, y - 3, 276, 38, func() -> void: pick = i); y += 40
	if s.days: y = _goal(s, 20.0, 366.0, 310.0) if l.is_empty() else y; if not l.is_empty(): _goal(s, 20.0, 366.0, 310.0)
	if l.is_empty(): para(362, 70, "Everything that fits on this island is built.", 256, "sans12", SOFT); return
	var g: Dictionary = l[pick]; if PLACE.has(g.id): var r: Rect2 = PLACE[g.id]; box(r.position.x, r.position.y, r.size.x, r.size.y, Color("d8c987")); dashed([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y), r.position], RED, 4, 3, 2)
	box(362, y + 2, 256, 1, LO); y = para(362, y + 10, "%s It costs %s a day to keep." % [g.text, m(g.upkeep)] if g.upkeep > 0 else g.text, 256, "sans12", DK, 17, 4); var work: bool = g.status in ["active", "building"]; text(362, mini(int(y) + 4, 384), "The builders are at work. It is paid." if work else "After paying you have %s." % m(s.co.s.cash - g.price) if g.affordable else "You are %s short." % m(g.price - s.co.s.cash), "sans12b", GREEN if work else DK if g.affordable else RED)
	button(364, 408, 126, "Build it", func() -> void: _answer(s.co.growth.start(g.id)), true, g.status == "open" and g.affordable); if not g.affordable: button(506, 408, 112, "Ask the bank", open.bind("Bank"))

# ------------------------------------------------------------------ F5
func _weather(s: SmallStation) -> void:
	var w: Dictionary = s.field.wx; plate(10, 34, 368, 408, PAPER, true); text(22, 42, "Now at Halden", "sans18b"); var y := 74.0
	for q: Array in [["Wind", "%d degrees, %d knots" % [w.dir, w.kt]], ["You can see", "more than 10 miles" if w.vis >= 10.0 else "%d miles" % w.vis], ["Clouds", w.clouds], ["Temperature", "%d degrees" % w.temp], ["Air pressure", "%.2f" % w.qnh]]: text(22, y, q[0], "sans12", SOFT); text(140, y, q[1], "sans12b"); y += 21
	box(22, y + 4, 344, 1, LO); y += 14; var o: Array = s.co.calendar.outlook(3); var words := ["Today", "Next day", "The day after"]
	for i in 3: text(22, y, words[i], "sans14b", RED if o[i].weather in ["fog", "storm", "snow", "gale"] else DK); y = maxf(para(140, y + 1, "%s, %d degrees. %s" % [o[i].text, o[i].temp_c, "" if i == 0 else "%d of 10 such forecasts are right." % roundi(o[i].sure / 10.0)], 226), y + 20.0) + 12
	text(22, 416, "From the radio station, sent 06:50", "sans10", Color("77776f"))
	plate(388, 34, 242, 408); text(400, 42, "Wind on the field", "sans12b"); var c := Vector2(509, 160); draw_circle(c, 86.0, PAPER); ring(c, 86.0, DK)
	for i in 36: var a := deg_to_rad(i * 10.0); var u := Vector2(sin(a), -cos(a)); line((c + u * (70.0 if i % 9 == 0 else 78.0)).round(), (c + u * 84.0).round(), DK)
	for q: Array in [["N", 0], ["E", 90], ["S", 180], ["W", 270]]: var a := deg_to_rad(q[1]); text(c.x + sin(a) * 59, c.y - cos(a) * 59 - 8, q[0], "sans12b", DK, "c")
	box(c.x - 44, c.y - 5, 88, 10, FAINT, DK); var a := deg_to_rad(w.dir); var u := Vector2(sin(a), -cos(a)); var n := Vector2(-u.y, u.x); line((c + u * 52).round(), (c - u * 30).round(), RED, 3); fill(PackedVector2Array([c - u * 46, c - u * 26 + n * 8, c - u * 26 - n * 8]), RED)
	var along: float = cos(deg_to_rad(w.dir - 270.0)) * w.kt; var across: float = absf(sin(deg_to_rad(w.dir - 270.0)) * w.kt); var into := "27" if along >= 0.0 else "09"
	y = para(400, 262, "Planes land into the wind. With this one that is runway %s, with %d knots from the side." % [into, roundi(across)] if w.kt >= 3.0 else "There is no wind. Both directions are as good.", 222)
	if into != s.field.rwy and w.kt >= 5.0: y = para(400, y + 4, "You use runway %s." % s.field.rwy, 222, "sans12b", RED)
	y += 14; text(400, y, "Lamps", "sans12b"); para(400, y + 20, "The sun sets at %s. After that nobody can land without the runway lamps. The switch is beside you." % SmallField.clock(s.field.sunset), 222, "sans12", SOFT)

# ------------------------------------------------------------------ F6
func _planes(s: SmallStation) -> void:
	var f := s.field
	if "isl_radar" in f.built: _look_up(f, true)
	elif f.t > _next_look or _seen.is_empty() and f.planes.size() > 0: _next_look = f.t + 14.0; _look_up(f)
	plate(10, 34, 432, 408, WATER, true); fill(PackedVector2Array([Vector2(12, 36), Vector2(150, 36), Vector2(120, 80), Vector2(60, 96), Vector2(12, 120)]), LAND, Color("6c7a52")); fill(PackedVector2Array([Vector2(12, 440), Vector2(12, 350), Vector2(110, 330), Vector2(220, 352), Vector2(300, 410), Vector2(310, 440)]), LAND, Color("6c7a52"))
	var c := Vector2(230, 238); draw_colored_polygon(PackedVector2Array(range(24).map(func(i: int) -> Vector2: return c + Vector2(cos(i * TAU / 24) * 34, sin(i * TAU / 24) * 21))), LAND); box(c.x - 24, c.y - 4, 48, 4, Color("55554f")); text(c.x, c.y + 22, "Halden", "sans10", DK, "c")
	for q: float in [5.0, 10.0]: ring(c, q * 17.0, Color("7f9dab")); text(c.x, c.y - q * 17.0 + 3, "%d miles" % q, "sans10", Color("4d6b79"), "c")
	var used: Array[Rect2] = []
	for q: Array in _seen:
		var at: Vector2 = (c + (q[1] as Vector2) / SmallField.NM * 17.0).round(); if not Rect2(16, 40, 420, 396).has_point(at): continue
		for p: Vector2 in q[4]: box(roundf(c.x + p.x / SmallField.NM * 17.0), roundf(c.y + p.y / SmallField.NM * 17.0), 3, 3, Color("4d6b79"))
		box(at.x - 4, at.y - 1, 9, 3, RED); box(at.x - 1, at.y - 4, 3, 9, RED); var r := at.x > 330; while used.any(func(u: Rect2) -> bool: return u.intersects(Rect2(at.x, at.y - 9, 90, 26))) and at.y < 400.0: at.y += 7
		used.append(Rect2(at.x, at.y - 9, 90, 26)); text(at.x + (-9 if r else 9), at.y - 9, q[0], "sans12b", DK, "r" if r else "l"); text(at.x + (-9 if r else 9), at.y + 6, "%s ft, %s" % [q[2], q[3]], "sans10", DK, "r" if r else "l")
	if "isl_radar" in f.built: _own_radar(f); return
	plate(452, 34, 178, 408); var old := 8.0 + 14.0 - (_next_look - f.t); text(462, 42, "Old picture", "sans14b", RED); text(462, 62, "The planes were here"); text(462, 78, "%d seconds ago." % maxi(int(old), 0)); text(462, 106, "Next picture"); meter(462, 126, 156, 1.0 - (_next_look - f.t) / 14.0); text(462, 142, "in %d seconds" % maxi(ceili(_next_look - f.t), 0), "sans10")
	box(462, 166, 156, 1, LO); var flying := f.planes.filter(func(a: SmallPlane) -> bool: return a.alt > 5.0); var missing := flying.filter(func(a: SmallPlane) -> bool: return _silent(a)); text(462, 176, "In this picture", "sans12b"); text(618, 176, str(_seen.size()), "sans12b", DK, "r"); var y := 204.0
	if not missing.is_empty(): y = para(462, y, "Some small planes send nothing and are not here. Look out of the window, or ask on the radio.", 158, "sans12", RED)
	box(462, 340, 156, 1, LO); para(462, 350, "Do not use this page to keep planes apart.", 158, "sans12b"); button(464, 406, 152, "Load again", func() -> void: _next_look = 0.0)
func _own_radar(f: SmallField) -> void:
	plate(452, 34, 178, 408); text(462, 42, "Your own radar", "sans14b", GREEN); text(462, 64, "Everybody in the air,"); text(462, 80, "and where they are now."); box(462, 108, 156, 1, LO); var y := 118.0
	var l := f.planes.filter(func(a: SmallPlane) -> bool: return a.alt > 5.0); l.sort_custom(func(a: SmallPlane, b: SmallPlane) -> bool: return a.p.length() < b.p.length()); text(462, y, "Nearest first", "sans12b"); y += 22
	for a: SmallPlane in l.slice(0, 11): text(462, y, a.cs, "sans12b"); text(618, y, "%.1f miles" % (a.p.length() / SmallField.NM), "sans12", DK, "r"); y += 20
	if l.is_empty(): text(462, y, "Nobody is flying.", "sans12", SOFT)
## What the company works towards, under the map of the island.
func _goal(s: SmallStation, x: float, y: float, w: float) -> float:
	if s.co.s.bought > 0: return _two(s, x, y, w)
	if Places.can_buy(s.co).is_empty():
		y -= 8.0; plate(x - 4, y - 4, w, 82, PAPER, true); text(x + 4, y + 2, "The big airport is for sale", "sans12b"); para(x + 4, y + 20, "One runway and the eastern gates are open. The island stays yours.", w - 20)
		button(x + 4, y + 50, 130, "Buy it, %s" % m(Places.goal(s.co).price), func() -> void: _buy(s), true); return y + 76.0
	var g: Dictionary = preload("res://career/data/projects.gd").NEXT; y -= 17.0; plate(x - 4, y - 4, w, 92, PAPER, true); text(x + 4, y + 2, g.name, "sans12b"); y += 3.0; var rep: float = s.co.s.reputation
	for q: Array in [["A good name", clampf(rep / g.reputation, 0.0, 1.0)], ["%d of %d planes" % [mini(s.co.s.stats.movements + s.field.moves.size(), g.planes), g.planes], clampf(float(s.co.s.stats.movements + s.field.moves.size()) / g.planes, 0.0, 1.0)], ["%s of %s" % [m(maxi(s.co.s.cash, 0)), m(g.cash)], clampf(float(s.co.s.cash) / g.cash, 0.0, 1.0)], ["%d of %d things built" % [mini(Places.built(s.co), g.built), g.built], clampf(float(Places.built(s.co)) / g.built, 0.0, 1.0)]]: y += 17.0; text(x + 4, y, q[0], "sans12", SOFT); meter(x + 150, y + 2, w - 166, q[1], GREEN if q[1] >= 1.0 else BLUE, 10)
	return y
func _buy(s: SmallStation) -> void: var r := Places.buy(s.co); if r.ok: s.co.s.tomorrow = "bay"; s.store(); _answer(r)
## Two airports: what the other one brought yesterday, and where he works tomorrow
func _two(s: SmallStation, x: float, y: float, w: float) -> float:
	y -= 8.0; plate(x - 4, y - 4, w, 82, PAPER, true); var p: Dictionary = s.co.s.last_page.get("other", {}); text(x + 4, y + 2, "The big airport", "sans12b")
	text(x + 4, y + 20, "It is yours from tomorrow on." if p.is_empty() else "Yesterday, without you: %d planes, %s" % [p.planes, m(p.net)], "sans12", SOFT); text(x + 4, y + 51, "Tomorrow you work", "sans12b"); var t: String = s.co.s.tomorrow
	button(x + 122, y + 46, 76, "here", func() -> void: s.co.s.tomorrow = ""; s.store(), t != "bay"); button(x + 202, y + 46, 98, "over there", func() -> void: s.co.s.tomorrow = "bay"; s.store(), t == "bay"); return y + 76.0
static func _silent(a: SmallPlane) -> bool: return not a.ifr and hash(a.cs) % 3 == 0
func _look_up(f: SmallField, own := false) -> void:
	_seen = []
	for a in f.planes: if a.alt > 5.0 and (own or not _silent(a)): var was: Vector2 = a.p if own else a.p - a.dir * a.v * 8.0; _seen.append([a.cs, was, f._feet(a), "comes" if a.arriving else "leaves", [was - a.dir * 900.0, was - a.dir * 1800.0, was - a.dir * 2700.0]])

# ------------------------------------------------------------------ F7
func _repairs(s: SmallStation) -> void:
	plate(10, 34, 620, 274, PAPER, true); text(22, 42, "Your things", "sans14b"); text(236, 44, "Condition", "sans12", SOFT); text(390, 44, "If it fails", "sans12", SOFT); text(589, 44, "Repair it", "sans12", SOFT, "c"); var y := 68; var late := {}
	for e: Dictionary in s.co.equipment.list():
		if e.model <= 0: continue
		var bad: bool = e.condition < 50; var c := RED if bad else DK; fit(22, y, THINGS[e.kind][0], 208, "sans12b" if bad else "sans12", c); meter(236, y + 2, 110, e.condition / 100.0, RED if bad else BLUE, 12); text(352, y, str(int(e.condition)), "sans10"); fit(390, y, THINGS[e.kind][1], 160, "sans12")
		button(560, y - 2, 58, m(e.service_price) if e.condition < 97 else "good", func() -> void: _answer(s.co.equipment.service(e.kind)), false, e.condition < 97, 20); box(16, y + 22, 608, 1, Color("dadad0")); y += 31
		if e.behind > 0: late = e
	plate(10, 318, 620, 124)
	if late.is_empty(): text(22, 326, "All programs are up to date.", "sans14b")
	if not late.is_empty():
		text(22, 326, "An update is waiting: %s %s" % [THINGS[late.kind][0], late.latest], "sans14b"); para(22, 350, "While it runs, this machine is off for a few minutes. Best done while nobody waits for you.", 596); button(24, 406, 170, "Update now, %s" % m(late.update_price), func() -> void: _answer(s.co.equipment.update(late.kind)), true)
	else:
		var b := {}; for e: Dictionary in s.co.equipment.list(): for q: Dictionary in e.models: if b.is_empty() and q.status == "open" and not q.owned: b = {"kind": e.kind, "q": q}
		if not b.is_empty(): para(22, 352, "You could buy something better: %s, %s. %s" % [b.q.name, m(b.q.price), b.q.text], 596); button(24, 406, 170, "Buy it, %s" % m(b.q.price), func() -> void: _answer(s.co.equipment.buy(b.kind, b.q.model)), true, s.co.s.cash >= b.q.price)

func _icon(x: float, y: float, k: String) -> void:
	match k:
		"Today": box(x + 5, y + 4, 22, 24, PAPER, DK); for i in 4: box(x + 9, y + 9 + i * 4, 14, 1, DK)
		"Mail": box(x + 2, y + 6, 28, 19, PAPER, DK); poly([Vector2(x + 2, y + 6), Vector2(x + 16, y + 17), Vector2(x + 29, y + 6)], DK)
		"Money": box(x + 3, y + 8, 26, 16, Color("a9c29b"), DK); ring(Vector2(x + 16, y + 16), 5, DK)
		"Bank": fill(PackedVector2Array([Vector2(x + 3, y + 11), Vector2(x + 16, y + 3), Vector2(x + 29, y + 11)]), PAPER, DK); box(x + 3, y + 23, 27, 4, PAPER, DK); for i in 3: box(x + 6 + i * 7, y + 12, 4, 11, PAPER, DK)
		"Build": box(x + 5, y + 14, 22, 13, YELLOW, DK); fill(PackedVector2Array([Vector2(x + 3, y + 14), Vector2(x + 16, y + 4), Vector2(x + 29, y + 14)]), RED, DK); box(x + 13, y + 19, 6, 8, DK)
		"Weather": draw_circle(Vector2(x + 11, y + 10), 7, YELLOW); ring(Vector2(x + 11, y + 10), 7, DK); for q: Vector2 in [Vector2(14, 18), Vector2(22, 17)]: draw_circle(Vector2(x, y) + q, 7, PAPER); ring(Vector2(x, y) + q, 7, DK)
		"Planes": box(x + 14, y + 3, 4, 25, BLUE); fill(PackedVector2Array([Vector2(x + 2, y + 17), Vector2(x + 15, y + 9), Vector2(x + 17, y + 9), Vector2(x + 30, y + 17), Vector2(x + 30, y + 19), Vector2(x + 2, y + 19)]), BLUE); box(x + 10, y + 25, 12, 3, BLUE)
		"Repairs": line(Vector2(x + 6, y + 25), Vector2(x + 20, y + 11), DK, 4); line(Vector2(x + 7, y + 25), Vector2(x + 20, y + 12), Color("b9b9b0"), 2); draw_circle(Vector2(x + 23, y + 9), 6, Color("b9b9b0")); ring(Vector2(x + 23, y + 9), 6, DK); box(x + 22, y + 2, 4, 7, FACE)
