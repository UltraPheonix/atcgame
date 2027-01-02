class_name FirmNight
extends SmallNight
## The night at the big airport: the same diary by the same small lamp (small/night.gd), with another day in it.

func begin(s: Node) -> SmallNight: st = s; return self
func _process(d: float) -> void:
	super(d); if not out.is_empty() and not _up and Sim.running: Sim.running = false      # nobody lands while he reads
func up() -> void:
	if _up: return
	if st != null and is_instance_valid(st) and st.leaves(): st.sail()
	elif Game.state == Game.State.SHIFT: Sim.running = true; Audio.play_ui("sys_alarm")
	super()
func words() -> Array:
	var o := []; var n: int = out.on_time.all; var a: Dictionary = out.get("away", {"n": 0, "ok": 0}); var g: Dictionary = out.get("other", {})
	if n > 0: o.append(["I was there for %d plane%s, and %d of them were on time." % [n, "" if n == 1 else "s", out.on_time.ok], INK])
	else: o.append(["I saw no plane today.", INK])
	if int(a.n) > 0: o.append(["%d more came and went without me, %d of them on time." % [a.n, a.ok], INK if a.ok >= a.n * 0.6 else RED])
	if not g.is_empty(): o.append(["%s %s %s." % ["The island sent" if g.place == "small" else "The big airport brought", "me" if g.net >= 0 else "me a bill of", _money(absi(int(g.net)))], GREEN if g.net >= 0 else RED])
	if int(out.get("trouble", 0)) > 0: o.append(["Repairs and trouble cost %s." % _money(out.trouble), RED])
	for h: Dictionary in out.highlights.slice(0, 3): o.append([h.text + ("" if str(h.text).ends_with(".") else "."), GREEN if h.good else RED])
	for c: Dictionary in out.contracts: o.append(["%s %s." % [c.party, str(c.text).trim_suffix(".")], GREEN if c.good else RED])
	for p: Dictionary in out.projects: o.append(["The builders are done: %s." % (str(p.name).left(1).to_lower() + str(p.name).substr(1)), GREEN])
	if bool(out.get("goal", false)): o.append(["I have everything for the massive tower. Now it has to be built.", GREEN])
	for p: Dictionary in out.staff: o.append(["%s %s." % [p.name, str(p.text).trim_suffix(".")], RED if p.get("left", false) else INK])
	for b: String in out.bank: o.append([b, RED])
	return o
