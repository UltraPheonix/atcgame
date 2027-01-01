extends RefCounted
## All money of the airport: every change of the balance is a line {t: clock text, kind, text, amount}. Lines of a day become a statement.
## kinds: fee parking service bonus fuel rent contract sale loan | wages upkeep supplies repayment interest project equipment staff prepare penalty fine tax

const INCOME_KINDS := ["fee", "parking", "service", "bonus", "fuel", "rent", "contract", "place"]
const KIND_NAMES := {"fee": "Landing and takeoff fees", "parking": "Parking", "service": "Region's payment for a controlled airfield", "bonus": "Bonuses for good control", "fuel": "Fuel", "rent": "Rent", "contract": "Contracts",
	"sale": "Equipment sold", "loan": "Loans received", "wages": "Wages", "upkeep": "Upkeep", "supplies": "Suppliers", "repayment": "Loan repayments", "interest": "Overdraft interest", "project": "Building projects", "equipment": "Equipment", "staff": "Hiring and training",
	"prepare": "Preparations", "penalty": "Contract penalties", "fine": "Deductions for mistakes", "start": "Starting capital", "place": "Your other airport", "trouble": "Trouble at the airport", "region": "Bay Center, for empty desks"}
## Takeoff weight in tonnes.
const TONNES := {"C172": 1.1, "C56X": 9.0, "AT76": 23.0, "CRJ9": 38.0, "E190": 48.0, "A320": 78.0, "B738": 79.0, "A321": 97.0, "B763": 187.0, "A333": 242.0, "B789": 254.0, "B77W": 351.0, "B748": 448.0}
const SEATS := {"C172": 2, "C56X": 5, "AT76": 58, "CRJ9": 63, "E190": 84, "A320": 140, "B738": 145, "A321": 172, "A333": 245, "B789": 238, "B77W": 296, "B763": 0, "B748": 0}
const FEE_BASE := 42.0          ## $ per landing
const FEE_TONNE := 11.0         ## $ per tonne of takeoff weight
const TAKEOFF_SHARE := 0.5      ## a takeoff pays half a landing
const PARKING := {1: 14, 2: 48, 3: 95, 4: 260}
const KEEP_DAYS := 21           ## statements older than this are kept as totals only

var co

func setup(c) -> void:
	co = c

static func money(v: float) -> String:
	var n := roundi(absf(v)); var t := str(n); var out := ""
	while t.length() > 3: out = "," + t.right(3) + out; t = t.left(-3)
	return ("-$" if v < -0.5 else "$") + t + out

## "1 flight", "3 flights".
static func count(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "s"]

## A name in the middle of a sentence: "Desk radio" -> "desk radio", but "LED lights" and "ILS" stay as they are.
static func inside(name: String) -> String:
	return name if name.length() < 2 or name[1] == name[1].to_upper() else name[0].to_lower() + name.substr(1)

## Why something cannot be paid. what: "This costs", "The course costs" ..
func lack(what: String, amount: int) -> String:
	return "%s %s and %s." % [what, money(amount), "the account is overdrawn" if co.s.cash < 0 else "you have %s" % money(co.s.cash)]

static func fee(type: String, landing: bool) -> int:
	return roundi((FEE_BASE + FEE_TONNE * TONNES.get(type, 50.0)) * (1.0 if landing else TAKEOFF_SHARE))

static func parking_fee(type: String) -> int:
	return PARKING[int(AircraftTypes.get_type(type).size)]

## Books a line and changes the balance.
func book(amount: int, kind: String, text: String, clock := "") -> void:
	if amount == 0: return
	co.s.cash += amount
	co.s.today.append({"t": clock, "kind": kind, "text": text, "amount": amount})
	co.money_changed.emit(co.s.cash, amount, text)

## Costs nobody chose: fines and penalties. What the account and the overdraft cannot cover is let off, so the balance never falls
## below the bank's floor. Returns what was taken.
func charge(amount: int, kind: String, text: String) -> int:
	var a: int = clampi(amount, 0, co.bank.can_cover()); book(-a, kind, text); return a

func can_pay(amount: int) -> bool:
	return amount <= 0 or co.s.cash >= amount

## For things the player chooses to buy. False when there is not enough money: choices never go into the overdraft.
func pay(amount: int, kind: String, text: String) -> bool:
	if not can_pay(amount): return false
	book(-amount, kind, text); co.touch("money"); return true

func price(base: float) -> int:
	var v: float = base * co.price_factor()
	return int(snappedf(v, 5.0 if v < 1000.0 else (50.0 if v < 20000.0 else 500.0)))

## {lines, income, costs, net, by_kind: {kind: sum}, groups: [{kind, name, total, count}]} for a list of lines.
static func sum_up(lines: Array) -> Dictionary:
	var by := {}; var n := {}; var inc := 0; var cost := 0
	for l in lines:
		by[l.kind] = by.get(l.kind, 0) + int(l.amount); n[l.kind] = n.get(l.kind, 0) + 1
		if l.amount > 0: inc += int(l.amount)
		else: cost -= int(l.amount)
	var groups := []
	for k in by: groups.append({"kind": k, "name": KIND_NAMES.get(k, String(k).capitalize()), "total": by[k], "count": n[k]})
	groups.sort_custom(func(a, b): return a.total > b.total)
	return {"lines": lines, "income": inc, "costs": cost, "net": inc - cost, "by_kind": by, "groups": groups}

## The statement of a day still kept in detail; today's running one with day = 0.
func statement(day := 0) -> Dictionary:
	if day == 0 or day == co.s.day: return sum_up(co.s.today).merged({"day": co.s.day})
	for d in co.s.statements:
		if int(d.day) == day: return sum_up(d.lines).merged({"day": day})
	return sum_up([]).merged({"day": day})

## The newest statement that is finished: what the player reads in the morning.
func last_statement() -> Dictionary:
	return statement(co.s.statements[-1].day) if not co.s.statements.is_empty() else statement()

func close_day() -> void:
	co.s.statements.append({"day": co.s.day, "lines": co.s.today})
	co.s.today = []
	while co.s.statements.size() > KEEP_DAYS: co.s.statements.pop_front()

## Average result of the last n worked days, before building projects and loans: what the airport really earns.
func average_net(n := 5) -> float:
	var h: Array = co.s.history.filter(func(x): return x.worked).slice(-n)
	if h.is_empty(): return 0.0
	var t := 0.0
	for x in h: t += x.earned
	return t / h.size()
