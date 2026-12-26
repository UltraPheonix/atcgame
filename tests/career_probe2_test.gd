extends RefCounted
const B := preload("res://tests/career_balance_test.gd")
func run() -> Array:
	var b := B.new()
	for who in ["strong", "average", "weak"]:
		var l := []
		for sd in 14: l.append(b.career(who, sd + 1, {"days": 34, "stop": func(c): return c.s.stage > 1}))
		print("%s h2 %s d2 %s loans %.1f | h2 all %s" % [who, b._range(l, "h2"), b._range(l, "d2"), b._avg(l, "loans"), l.map(func(c): return snappedf(c.h2, 0.1))])
	return []
