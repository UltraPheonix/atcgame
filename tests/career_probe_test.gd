extends RefCounted
const B := preload("res://tests/career_balance_test.gd")
const Company := preload("res://career/company.gd")
const Sample := preload("res://career/sample_report.gd")
func run() -> Array:
	var b := B.new(); var st := int(OS.get_environment("ST")); var who := OS.get_environment("WHO")
	var c: Node = Company.new(); c.autosave = false; c.new_game(3, {"seed": 77, "guide": st == 0})
	if st > 0: b._ruin(c, st)
	for i in int(OS.get_environment("N")):
		b._manage(c, {"loans": st == 0})
		var cfg: Dictionary = c.begin_shift(); var r: Dictionary = c.apply_report(Sample.make(cfg, who, c.rng("player", c.s.day), -1 if st > 0 else c.s.stats.shifts))
		var miss: Array = c.growth.stage_progress().items.filter(func(x): return not x.done).map(func(x): return x.text)
		if st == 0 or i % 6 == 0: print("d%d q%.0f mv %d/%d earned %d cash %d debt %d rep %.0f st %d | building %s | open: %s | %s" % [r.day, r.percent, r.movements, cfg.expected, r.earned, c.s.cash, c.bank.debt(), c.s.reputation, c.s.stage, c.s.projects_active.map(func(p): return "%s:%d" % [p.id, p.days_left]), miss, r.money.by_kind if st == 0 and i < 9 else ""])
	c.free(); return []
