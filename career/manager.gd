class_name Manager
extends RefCounted
## Who can sit at the boss table of the big airport when he does not. skill: how often the best way is chosen; hand: how fast.
const WHO := {
	"emil": {"name": "Emil Sand", "short": "Emil", "skill": 0.62, "hand": 1.5, "wage": 360, "hire": 700, "look": "extra_controller", "voice": 21, "text": "Young and careful. Asks you more often, and takes longer."},
	"grace": {"name": "Grace Tan", "short": "Grace", "skill": 0.80, "hand": 1.0, "wage": 620, "hire": 1500, "look": "liaison", "voice": 1, "text": "Knows everybody here, and everybody knows her."},
	"helena": {"name": "Helena Marsh", "short": "Helena", "skill": 0.94, "hand": 0.75, "wage": 1100, "hire": 3200, "look": "helena", "voice": 6, "text": "Has run three airports. Sees trouble before it comes."}}
const LIMITS := [0, 1000, 2000, 5000, 10000]
static func of(co) -> Dictionary: return WHO.get(str(co.s.manager.get("who", "")), {})
static func skill(co) -> float: return float(of(co).get("skill", 0.0))
static func wage(co) -> int: return co.ledger.price(float(of(co).get("wage", 0))) if not of(co).is_empty() else 0
static func hire(co, id: String) -> Dictionary:
	if not WHO.has(id): return {"ok": false, "text": "Nobody by that name."}
	if str(co.s.manager.who) == id: return {"ok": false, "text": "%s works for you already." % WHO[id].short}
	var c: int = co.ledger.price(WHO[id].hire); if not co.ledger.pay(c, "staff", "%s, manager" % WHO[id].name): return {"ok": false, "text": co.ledger.lack("The first month costs", c)}
	co.s.manager.who = id; co.touch("staff"); return {"ok": true, "text": "%s takes the boss table whenever you are not at it." % WHO[id].name}
static func dismiss(co) -> Dictionary:
	if of(co).is_empty(): return {"ok": false, "text": "You have no manager."}
	var n: String = of(co).short; co.s.manager.who = ""; co.touch("staff"); return {"ok": true, "text": "%s has left the table. Trouble comes to you again." % n}
static func limit(co, v: int) -> Dictionary: co.s.manager.limit = clampi(v, 0, 20000); co.touch("staff"); return {"ok": true, "text": "Up to %s without asking." % co.Ledger.money(v) if v > 0 else "Asks you before spending anything."}
