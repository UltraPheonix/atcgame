class_name BossBots
extends RefCounted
## Five bosses that prove the balance. All have the same two hands: one order about every ten seconds.
##   nothing    never says a word      random  does anything that is on the list      queue  first come, first served
##   urgent     what gets worse first, people in danger before everything      trust  the same, and has told his people beforehand what they may decide alone

const HAND_S := 11.0
const RIGHTS := ["tech_water", "tech_power", "ops_runway", "elec_power", "guard_go", "chief_go", "chief_air", "ramp_go", "gates_5", "snow_go", "swap", "center", "turn"]

var b: BossBrain
var kind := ""
var orders := 0
var _t := 6.0
var _gave := false
var _seen := {}

func _init(brain: BossBrain, k: String) -> void: b = brain; kind = k
func tick(dt: float) -> void:
	if kind == "nothing": return
	if kind == "trust" and not _gave: _gave = true; for r in RIGHTS: b.trust.give(r)
	_t -= dt; if _t > 0.0: return
	_t = HAND_S * b.rng.randf_range(0.8, 1.25)
	var l: Array = b.incidents.list.duplicate()
	if kind == "random":
		if l.is_empty(): return
		var i: Dictionary = l[b.rng.randi() % l.size()]; var all: Array = b.incidents.orders(i.id).filter(func(x): return x.ok); if not all.is_empty(): b.incidents.order(i.id, all[b.rng.randi() % all.size()].id, true); orders += 1
		return
	if kind == "queue": l.sort_custom(func(x, y): return x.id < y.id)
	else: l.sort_custom(func(x, y): return _worth(x) > _worth(y))
	for i in l:
		if i._handed != "" and i.waits != "you": continue
		var o: String = b.incidents.best_order(i, 0.8 if kind == "queue" else 0.93); if _useful(i, o): _do(i, o); return
	if kind in ["urgent", "trust"] and not b.phones._wait.is_empty(): b.phones.pick_up(b.phones._wait[0].id); return
	if kind != "random" and not b.decisions.is_empty(): b.answer(b.decisions[0].id, b.decisions[0].options[0].id); orders += 1; return
	if kind in ["urgent", "trust"]: _quiet()
func _useful(i: Dictionary, o: String) -> bool:
	if o == "": return false
	if o.begins_with("send:"): var x: Dictionary = b.staff.p[o.trim_prefix("send:")]; return x.task.is_empty() or kind != "queue" and x.task.get("incident", 0) != 0 and _worth(i) > _worth(b.incidents.get_one(x.task.incident)) * 2.2 and b.incidents.task_left(x.task) > 60.0
	return i._needs.any(func(n): return not n.done and n.task == 0) or i._hold > 0.3 or o.begins_with("call:") or i.large
func _do(i: Dictionary, o: String) -> void: orders += 1; b.incidents.order(i.id, o, kind != "queue")
## How much it hurts to wait with this one
func _worth(i: Dictionary) -> float:
	if i.is_empty(): return 0.0
	var h := 0.0; for f in i._k.hurt: h += i._k.hurt[f] * (1.6 if f == "safety" else 1.0)
	return (h + 1.5) * (2.2 if i.large else 1.0) * (1.0 + 0.6 * i.stage) / (30.0 + minf(600.0, b.incidents.until_worse(i)))
## Nothing burns: look ahead
func _quiet() -> void:
	for d in ["TWR", "APP", "GND", "DEL"]:
		var who: String = b.staff.seat[d]; if b.staff.p.has(who) and b.staff.p[who].tired > 66.0: var r := b.staff.reserves(d).filter(func(c): return c.desk == "" and c.tired < 40.0); if not r.is_empty(): b.staff.relieve(d, r[0].id, true); orders += 1; return
	if b.incidents.list.size() > 3: return
	for m in b.upkeep.list(true).slice(0, 4):
		if m.slot != 0 or m.part_state == "ordered": continue
		if m.part_state == "missing":
			if b.upkeep.spent < b.upkeep.budget * 0.7: b.upkeep.order_part(m.part, true); orders += 1; return
		else: var who := b.incidents.best_free(m.crew, m.place); if who != "" and b.upkeep.now(m.id, who, true).ok: orders += 1; return
