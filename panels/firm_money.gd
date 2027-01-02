extends FirmPanel
## Office on floor 7: the money of the company. Left what the account has done today, in the middle yesterday and the last two weeks, on the right the airlines and the bank; below it where he works tomorrow.

var side := "air"
var loan := 1
var days := 1
func _title() -> String: return "Money"
func setup(ctx := {}) -> void: side = str(ctx.get("side", side))

func page() -> void:
	var s: Dictionary = co.s; var t: Dictionary = Ledger_.sum_up(s.today); var per := Places.rate(co, Places.seats(co).size()); top("Money", "%s in the bank" % m(s.cash), UiKit.BAD if s.cash < 0 else UiKit.DIM)
	_today(s, t, per); _past(s); _right(s); _tomorrow(s)

func _today(s: Dictionary, t: Dictionary, per: float) -> void:
	var x := EDGE; var w := 590.0; var y := head(x, 84, w, "Today so far", "%s%s" % ["+" if t.net >= 0 else "", m(t.net)]); put(x, y, w, 82, m(s.cash), 66, UiKit.BAD if s.cash < 0 else UiKit.ON, true); y += 84
	var d: Dictionary = s.bay; var n: int = d.get("moves", []).size(); var ok: int = d.get("moves", []).filter(func(q: Dictionary) -> bool: return q.on_time).size()
	fit(x, y, w, 34, ("No plane yet. " if n == 0 else ("One plane, %s. " % ("on time" if ok == 1 else "late") if n == 1 else "%d planes, %d of them on time. " % [n, ok])) + "About %d an hour come now." % roundi(per), C, UiKit.DIM); y += 50
	if t.groups.is_empty(): fit(x, y, w, 70, "Nothing yet. The first plane that lands pays.", M, UiKit.DIM); return
	for g: Dictionary in t.groups.slice(0, 9): fit(x, y, w - 170, 44, g.name, 26, UiKit.TEXT); put(x, y, w, 44, "%s%s" % ["+" if g.total > 0 else "", m(g.total)], 26, UiKit.GO if g.total > 0 else UiKit.WAIT, false, UiKit.RIGHT); UiKit.hline(self, x, x + w, y + 46); y += 48

func _past(s: Dictionary) -> void:
	var x := 668.0; var w := 560.0; var p: Dictionary = s.last_page; var y := head(x, 84, w, "Yesterday", str(p.get("date", "")))
	if p.is_empty(): fit(x, y, w, 76, "No day is over yet. Go to bed on this floor, and the books are closed.", M, UiKit.DIM); y += 200
	else:
		var a: Dictionary = p.get("away", {}); var o: Dictionary = p.get("other", {})
		for q: Array in [["Planes", "%d, %d on time" % [p.movements, p.ok], UiKit.TEXT], ["Came in", m(p.income), UiKit.GO], ["Went out", m(p.costs), UiKit.WAIT], ["Left over", m(p.net), UiKit.GO if p.net >= 0 else UiKit.BAD], ["While you slept", "%d planes, %s" % [a.get("n", 0), m(a.get("money", 0))] if not a.is_empty() else "nothing", UiKit.TEXT], ["The island", "%d planes, %s" % [o.planes, m(o.net)] if not o.is_empty() else "nothing", UiKit.TEXT]]:
			put(x, y, 250, 42, q[0], 26, UiKit.DIM); fit(x + 220, y, w - 220, 42, q[1], 26, q[2], q[0] == "Left over", UiKit.RIGHT); UiKit.hline(self, x, x + w, y + 44); y += 46
	_bars(Rect2(x, 498, w, 290), s.history.slice(-14))
## What was left of each of the last days: up is money won, down is money lost
func _bars(r: Rect2, l: Array) -> void:
	if l.is_empty(): return
	put(r.position.x, r.position.y, r.size.x, 36, "What the last days left over", C, UiKit.DIM)
	var top_y := r.position.y + 52.0; var h := r.size.y - 100.0; var hi := 1.0; var lo := 0.0; for q: Dictionary in l: hi = maxf(hi, float(q.income) - float(q.costs)); lo = minf(lo, float(q.income) - float(q.costs))
	var zero := top_y + h * hi / (hi - lo); var step := r.size.x / 14.0; UiKit.hline(self, r.position.x, r.end.x, zero, UiKit.LINE2)
	for i in l.size():
		var v := float(l[i].income) - float(l[i].costs); var px := r.position.x + i * step; var e := zero - v / (hi - lo) * h; draw_rect(Rect2(px + 6, minf(zero, e), step - 12, maxf(absf(e - zero), 2.0)), UiKit.GO if v >= 0 else UiKit.BAD)
		put(px, r.end.y - 42, step, 30, str(int(l[i].day)), 20, UiKit.FAINT, false, UiKit.CENTER)
	put(r.position.x, top_y - 8, r.size.x, 28, m(hi), 20, UiKit.FAINT, false, UiKit.RIGHT)

func _right(s: Dictionary) -> void:
	var x := 1274.0; var w := size.x - x - EDGE; var x0 := x; tabs(x0, 84, [["air", "Airlines", not s.offers.is_empty()], ["bank", "Bank", false]], side, func(v: String) -> void: side = v, 44, 27); UiKit.hline(self, x, x + w, 130, UiKit.LINE2)
	if side == "bank": _bank(x, 146, w, s)
	else: _airlines(x, 146, w)
func _airlines(x: float, y: float, w: float) -> void:
	var l: Array = co.contracts.open_offers(); var on: Array = co.contracts.list()
	if l.is_empty(): fit(x, y, w, 40, "No new offer today.", M, UiKit.DIM); y += 52
	for o: Dictionary in l.slice(0, 2):
		fit(x, y, w, 40, "%s wants to fly here" % o.party if o.flights > 0 else "%s has an offer" % o.party, 28, UiKit.WAIT, true); y += 42; var line: String = ("%d flights a day. " % o.flights if o.flights > 0 else "") + ", ".join(PackedStringArray(o.money)) + "."
		fit(x, y, w, 66, line, C, UiKit.TEXT); y += 68; fit(x, y, w, 34, "They expect: %s%s" % [o.you, ", else %s a day" % m(o.penalty) if o.penalty > 0 else ""], C, UiKit.DIM); y += 42
		var c: Array = co.contracts.choices(o.id); var bw := (w - 10.0 * (c.size() - 1)) / c.size()
		for i in c.size(): var ch: Dictionary = c[i]; button(Rect2(x + i * (bw + 10), y, bw, 62), {"accept": "Sign", "ask_more": "Ask for more", "promise_more": "Promise more", "decline": "No"}[ch.id], func() -> void: answer(co.contracts.answer(o.id, ch.id)), {"sz": 22, "tint": UiKit.GO if ch.id == "accept" else UiKit.LINE2})
		y += 82
	y += 6; y = head(x, y, w, "Flying for you", "%d" % on.size())
	if on.is_empty(): fit(x, y, w, 70, "Nobody has signed yet. Single planes come anyway, and pay for each landing.", C, UiKit.DIM)
	for c: Dictionary in on:
		if y > 790.0: break
		fit(x, y, w - 190, 36, c.party, 26, UiKit.TEXT, true); put(x, y, w, 36, "%d days left" % c.days_left, C, UiKit.DIM, false, UiKit.RIGHT); y += 36
		fit(x, y, w, 34, "%s%s" % ["%d%% on time" % roundi(c.share * 100.0) if c.handled > 0 else "First flights today", ", earned %s" % m(c.earned) if c.earned > 0 else ""], C, UiKit.BAD if c.below > 0 else UiKit.DIM); y += 44
func _bank(x: float, y: float, w: float, s: Dictionary) -> void:
	var b: Node = null; var bank: RefCounted = co.bank; var owe: int = bank.debt(); fit(x, y, w, 38, "You owe %s and pay %s a day." % [m(owe), m(bank.daily_total())] if owe > 0 else "You owe nothing.", M, UiKit.TEXT); y += 54; var most: int = bank.headroom()
	if most < 100: fit(x, y, w, 76, "The bank lends you nothing more today. Pay back a part, or wait for a better name.", C, UiKit.DIM); y += 96
	else:
		var sums := [0.12, 0.28, 0.55, 1.0].map(func(k: float) -> int: return maxi(int(most * k / 100.0) * 100, 100)); var times := [12, 20, 32]; var bw := (w - 30.0) / 4.0
		put(x, y, w, 32, "How much", C, UiKit.DIM); y += 36; for i in 4: button(Rect2(x + i * (bw + 10), y, bw, 54), m(sums[i]), func() -> void: loan = i, {"on": i == loan, "sz": 23})
		y += 68; put(x, y, w, 32, "Pay it back in", C, UiKit.DIM); y += 36; var tw := (w - 20.0) / 3.0; for i in 3: button(Rect2(x + i * (tw + 10), y, tw, 54), "%d days" % times[i], func() -> void: days = i, {"on": i == days, "sz": 23})
		y += 72; var t: Dictionary = bank.terms(sums[loan], times[days])
		for q: Array in [["You pay a day", m(t.daily)], ["It costs you", m(t.interest)], ["A usual day leaves", m(co.ledger.average_net()) if s.history.size() > 1 else "not known yet"]]: put(x, y, w, 40, q[0], 26, UiKit.DIM); put(x, y, w, 40, q[1], 26, UiKit.TEXT, false, UiKit.RIGHT); UiKit.hline(self, x, x + w, y + 41); y += 43
		y += 14; twice(Rect2(x, y, w, 62), "Take the loan, %s" % m(t.amount), "Sign for %s" % m(t.amount), func() -> void: answer(bank.borrow(t.amount, t.days, "office")), {"tint": UiKit.GO}); y += 78
	if owe > 0: twice(Rect2(x, y, w, 56), "Pay back the oldest loan", "Yes, pay it back", func() -> void: answer(bank.repay(int(s.loans[0].id))), {"dead": s.cash <= 0})

func _tomorrow(s: Dictionary) -> void:
	var y := 832.0; UiKit.hline(self, 0, size.x, y - 14, UiKit.LINE2); var bay: bool = s.tomorrow != "small"; put(EDGE, y, 620, 44, "Tomorrow you work", 30, UiKit.TEXT, true)
	button(Rect2(EDGE, y + 56, 290, 74), "Here", func() -> void: s.tomorrow = ""; Firm.it.store(), {"on": bay, "sz": 28}); button(Rect2(EDGE + 306, y + 56, 290, 74), "On the island", func() -> void: s.tomorrow = "small"; Firm.it.store(), {"on": not bay, "sz": 28})
	var k := "You wake up on this floor, and the island goes on without you." if bay else "The evening boat takes you over while you sleep. This airport goes on without you, and earns less."
	fit(668, y + 6, 560, 130, k, 27, UiKit.DIM); fit(1274, y + 6, size.x - 1274 - EDGE, 130, "%s of wages are due tonight%s." % [m(co.people.wages() + Manager.wage(co)), ", and %s for each plane they work" % m(Places.BONUS_PLANE) if not s.staff.is_empty() else ""], 27, UiKit.DIM)
