extends RefCounted
## The bank: loans, repayments, the overdraft, and what happens when payments are missed. The airport can never go under:
## the overdraft has a floor, and with missed payments the bank stretches the debt and sets a condition instead of closing the field.
## loan: {id, amount, left (still owed today), rate (per working day), daily, days, days_left, purpose, missed, start_day, soft (0, or the debt on the day the bank set its conditions)}

const Ledger := preload("res://career/ledger.gd")
const NAME := "Bay Credit Bank"
const MOST_LOANS := 3                       ## at the same time
const TERMS := [12, 20, 32]                 ## working days
const OVERDRAFT_RATE := 0.008
const LATE_FEE := 0.05                      ## of the payment that was missed
const STRIKES := 3                          ## missed payments before the bank sets a condition
const WRITE_OFF := 0.02                     ## of a soft loan, for each worked shift after which there is still no money for the payment: the way out for everybody
const GOOD_NEEDED := 4                      ## payments on time before the condition ends

var co

func setup(c) -> void:
	co = c

func debt() -> int:
	var t := 0.0
	for l in co.s.loans: t += l.left
	return ceili(t)

func daily_total() -> int:
	var t := 0
	for l in co.s.loans: t += mini(int(l.daily), ceili(l.left * (1.0 + l.rate)))
	return t

func rate() -> float: ## per working day
	return clampf(0.0092 - 0.0035 * co.s.reputation / 100.0 + 0.0008 * co.s.bank.missed_ever, 0.005, 0.014)

static func annuity(amount: float, r: float, days: int) -> int:
	return ceili(amount * r / (1.0 - pow(1.0 + r, -days))) if r > 0.00001 else ceili(amount / maxi(days, 1))

func headroom() -> int: ## how much more the bank would lend today
	if not co.s.bank.condition.is_empty(): return 0
	var st: Dictionary = co.stage_data()
	var trust: float = clampf(0.55 + 0.45 * co.s.reputation / st.rep_cap - 0.12 * co.s.bank.missed, 0.2, 1.0)
	return maxi(0, int(floor((st.max_debt * trust - debt()) / 100.0)) * 100)

func terms(amount: int, days: int) -> Dictionary:
	var r := rate(); var d := annuity(amount, r, days)
	return {"amount": amount, "days": days, "rate": r, "daily": d, "interest": d * days - amount, "percent": snappedf(100.0 * float(d * days - amount) / maxf(amount, 1.0), 0.1),
		"text": "%s now. You repay %s a day for %d working days: %s interest in total." % [Ledger.money(amount), Ledger.money(d), days, Ledger.money(d * days - amount)]}

## Up to three offers that make sense today. `project`: price of something the player wants to buy; the first offer then covers what is missing.
func offers(need := 0) -> Array:
	var room := headroom(); var out := []
	if room < 200 or co.s.loans.size() >= MOST_LOANS: return out
	var amounts := []
	if need > 0: amounts.append(int(ceil(maxf(need - co.s.cash, 200.0) / 100.0)) * 100)
	for f in [0.3, 0.6, 1.0]: amounts.append(int(ceil(room * f / 100.0)) * 100)
	var seen := {}
	for i in amounts.size():
		var a: int = amounts[i]
		if a > room or seen.has(a) or out.size() >= 3: continue
		seen[a] = true
		var o := terms(a, TERMS[clampi(out.size(), 0, 2)]); o.id = "loan_%d" % a
		o.affordable = o.daily <= maxf(co.ledger.average_net(5) * 0.6, co.stage_data().service * 0.4)
		if not o.affordable: o.warning = "The repayments would take more than half of what you earn on an average day."
		out.append(o)
	return out

func borrow(amount: int, days: int, purpose := "") -> Dictionary:
	if not co.s.bank.condition.is_empty(): return _no("The bank lends nothing more until %s." % _still_due())
	if co.s.loans.size() >= MOST_LOANS: return _no("You already have %d loans. Repay one first." % MOST_LOANS)
	if amount < 100: return _no("The bank does not lend less than $100.")
	if amount > headroom(): return _no("The bank would lend at most %s at the moment." % Ledger.money(headroom()))
	days = clampi(days, 6, 40)
	var t := terms(amount, days)
	co.s.loans.append({"id": co.new_id(), "amount": amount, "left": float(amount), "rate": t.rate, "daily": t.daily, "days": days, "days_left": days, "purpose": purpose, "missed": 0, "start_day": co.s.day, "soft": 0.0})
	co.s.stats.loans += 1; co.s.stats.borrowed += amount
	co.ledger.book(amount, "loan", "Loan from %s" % NAME)
	co.touch("bank"); return {"ok": true, "text": "%s is in the account." % Ledger.money(amount), "terms": t}

## Paying back early costs nothing extra and saves the interest that has not been charged yet. amount 0 = everything.
func repay(id: int, amount := 0) -> Dictionary:
	var l := _loan(id)
	if l.is_empty(): return _no("This loan has been repaid.")
	var a := ceili(l.left) if amount <= 0 else mini(amount, ceili(l.left))
	if not co.ledger.can_pay(a): return _no(co.ledger.lack("Repaying this costs", a))
	var saved := maxi(0, int(l.daily) * int(l.days_left) - ceili(l.left))
	co.ledger.book(-a, "repayment", "Early repayment"); l.left -= a
	if l.left < 1.0: co.s.loans.erase(l); co.touch("bank"); return {"ok": true, "text": "The loan is repaid.%s" % (" You save %s in interest." % Ledger.money(saved) if saved > 0 else "")}
	l.daily = annuity(l.left, l.rate, maxi(int(l.days_left), 1)); co.touch("bank")
	return {"ok": true, "text": "%s is still owed. The daily payment falls to %s." % [Ledger.money(l.left), Ledger.money(l.daily)]}

func _loan(id: int) -> Dictionary:
	for l in co.s.loans:
		if int(l.id) == id: return l
	return {}

func _no(t: String) -> Dictionary:
	return {"ok": false, "text": t}

func _still_due() -> String:
	var n: int = co.s.bank.condition.left
	return "%s arrived on time" % ("one more payment has" if n == 1 else "%d payments have" % n)

# ------------------------------------------------------------------ the evening
## Takes today's repayments. Returns {paid, missed, forgiven, notes}. Called by settle.gd after income and wages. worked: there was a shift today.
func collect(worked := false) -> Dictionary:
	var b: Dictionary = co.s.bank; var notes := []; var paid := 0; var missed := 0; var forgiven := 0
	if co.s.cash < 0:
		var i := mini(maxi(1, ceili(-co.s.cash * OVERDRAFT_RATE)), can_cover())
		if i > 0: co.ledger.book(-i, "interest", "Interest on the overdraft")
	for l in co.s.loans.duplicate():
		l.left *= 1.0 + l.rate
		var due := mini(int(l.daily), ceili(l.left))
		if co.s.cash >= due:
			co.ledger.book(-due, "repayment", "Loan repayment, %d of %d" % [int(l.days) - int(l.days_left) + 1, int(l.days)]); l.left -= due; l.days_left = maxi(int(l.days_left) - 1, 0); paid += due
			if l.left < 1.0: co.s.loans.erase(l); notes.append("A loan is fully repaid.")
			elif l.days_left == 0: l.days_left = 1
		elif l.soft > 0.0:
			missed += 1; l.missed += 1
			if worked:
				var w := minf(l.left, l.soft * WRITE_OFF); l.left -= w; forgiven += roundi(w)
				if l.left < 1.0: co.s.loans.erase(l); notes.append("The rest of an old loan is written off.")
		else: missed += 1; l.missed += 1; l.left += due * LATE_FEE
	if missed > 0:
		b.missed += 1; b.missed_ever += 1; b.good = 0
		if b.condition.is_empty() and b.missed >= STRIKES: _set_condition(); notes.append("The bank has set conditions. Read its letter.")
		else: notes.append("A loan repayment was missed: %d of %d before the bank sets conditions." % [mini(b.missed, STRIKES), STRIKES] if b.condition.is_empty() else "There was no money for the repayment. The bank waits.%s" % (" Because you worked today it writes off %s." % Ledger.money(forgiven) if forgiven > 0 else " It writes off a little of the debt for every shift you work."))
	elif paid > 0:
		b.good += 1
		if b.missed > 0 and b.good >= 2: b.missed -= 1
		if not b.condition.is_empty():
			b.condition.left -= 1
			if b.condition.left <= 0: b.condition = {}; b.missed = 0; notes.append("The bank is satisfied. Its conditions no longer apply.")
	if not b.condition.is_empty() and b.condition.chosen == "" and co.s.day > int(b.condition.since): notes.append(answer_condition("flights").text)
	if co.s.loans.is_empty(): b.condition = {}; b.missed = 0        # nothing owed, nothing held against the player
	return {"paid": paid, "missed": missed, "forgiven": forgiven, "notes": notes}

## Third missed payment: smaller payments over a longer time, nothing new until some have arrived, and one of two conditions.
func _set_condition() -> void:
	for l in co.s.loans:
		l.soft = l.left; l.rate = 0.0; l.days_left = clampi(int(l.days_left) * 2, 16, 60); l.days = l.days_left; l.daily = annuity(l.left, l.rate, l.days_left)
	var sale: Dictionary = co.equipment.best_sale()
	var opts := [{"id": "flights", "name": "Take the bank's post flights", "text": "Two post flights in every shift for 10 working days. For every day you work, half a payment is taken off your debt."}]
	if not sale.is_empty(): opts.append({"id": "sell", "name": "Sell the %s" % Ledger.inside(sale.name), "text": "The bank finds a buyer for %s. You go back to the %s." % [Ledger.money(sale.value), Ledger.inside(sale.back_to)], "kind": sale.kind})
	co.s.bank.condition = {"since": co.s.day, "left": GOOD_NEEDED, "chosen": "", "options": opts,
		"letter": "Three repayments are missing. We do not want to close your airport. These loans cost no more interest, and we have cut the daily payment to %s, over a longer time. Until %d payments have arrived on time you cannot start building projects or buy better equipment. We also ask for one of the following." % [Ledger.money(daily_total()), GOOD_NEEDED]}
	co.news("The bank has set conditions for your loans.", "bank")

func answer_condition(id: String) -> Dictionary:
	var c: Dictionary = co.s.bank.condition
	if c.is_empty() or c.chosen != "": return _no("There is nothing to answer.")
	var o: Array = c.options.filter(func(x): return x.id == id)
	if o.is_empty(): return _no("The bank did not offer that.")
	var text := ""
	if id == "sell":
		var sold: Dictionary = co.equipment.sell(o[0].kind)          # the player may have sold it already
		if not sold.ok: return _no("There is no buyer for this any more. Take the post flights instead.")
		text = "The equipment is sold for %s." % Ledger.money(sold.value)
	else: co.contracts.add_bank_flights(); text = "The bank's post flights begin with your next shift."
	c.chosen = id; co.touch("bank"); return {"ok": true, "text": text}

## While the bank's conditions apply only repairs and servicing are allowed. "" = free to buy.
func blocks_buying() -> String:
	if not co.s.bank.condition.is_empty(): return "The bank allows no new purchases until %s." % _still_due()
	return ""

func overdraft_limit() -> int:
	return co.stage_data().overdraft

## The most that can still be taken from the account for wages and upkeep today.
func can_cover() -> int:
	return maxi(0, co.s.cash + overdraft_limit())
