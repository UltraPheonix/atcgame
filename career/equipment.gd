extends RefCounted
## The systems in the control rooms: models, wear, servicing, software, faults, and what all of that means at this moment.
## Company.s.equipment[kind] = {model, condition 0..100, software (release installed), bought_day, serviced_day}
##
## effects(faults) is the one thing other modules read. Keys (all always present):
##   radio_ok bool, radio_channels int (frequencies that can be used at the same time), radio_range_nm, radio_crackle 0..1, radio_dropout 0..1 (share of calls not understood)
##   display_ok bool, display_kind "laptop|small_radar|approach_radar|approach_radar_dual", display_update_s, display_delay_s (age of the position shown), display_frozen bool,
##   display_range_nm, display_altitudes, display_primary, display_weather, display_conflict_alert bool
##   surface_ok bool (false when there is none), surface_update_s, surface_labels 0..1 (share of targets with a callsign), surface_runway_warning bool
##   lights_ok bool (false when there are none), lights_max 0..5, lights_out 0..1 (share of lamps that are dark), papi, approach_lights, stopbars bool
##   ils_ok bool, ils_glide_path bool, ils_min_ceiling_ft, ils_min_vis_sm, ils_wobble 0..1 (unsteady signal: more go-arounds)
##   wind_update_s (0 = read by eye), wind_error_deg, wind_error_kt, wind_frozen bool, altimeter_ok, cloud_height, runway_visibility, wind_shear bool
##   emergency_call_s, recorder, crash_alarm bool, power_ok bool, power_gap_s, faults [ids of what is broken right now, "kind.id"]

const D := preload("res://career/data/equipment_models.gd")
const Ledger := preload("res://career/ledger.gd")
const Projects := preload("res://career/data/projects.gd")

var co

func setup(c) -> void:
	co = c

func st(kind: String) -> Dictionary:
	return co.s.equipment[kind]

func model(kind: String) -> Dictionary:
	return D.M[kind][st(kind).model]

func owned() -> Array:
	return D.KINDS.filter(func(k): return st(k).model > 0)

# ------------------------------------------------------------------ software
func has_software(kind: String) -> bool:
	return D.SOFTWARE.has(kind) and st(kind).model >= D.SOFTWARE[kind].from_model

func latest(kind: String, day := -1) -> int:
	if not D.SOFTWARE.has(kind): return 0
	var e: int = D.SOFTWARE[kind].every
	return ((co.s.day if day < 0 else day) + D.KINDS.find(kind) * 2) / e

func behind(kind: String) -> int:
	return maxi(0, latest(kind) - int(st(kind).software)) if has_software(kind) else 0

func version_text(kind: String, release := -1) -> String:
	if not has_software(kind): return ""
	return "%d.%d" % [st(kind).model, st(kind).software if release < 0 else release]

func update_price(kind: String) -> int:
	return co.ledger.price(D.SOFTWARE[kind].cost[st(kind).model]) if has_software(kind) else 0

func update(kind: String) -> Dictionary:
	if behind(kind) == 0: return _no("The newest software is already installed.")
	var c := update_price(kind)
	if not co.ledger.pay(c, "equipment", "Software update, %s" % Ledger.inside(D.NAMES[kind])): return _no(co.ledger.lack("This costs", c))
	st(kind).software = latest(kind); co.challenge_fixed(kind); co.count("update"); co.touch("equipment")
	return {"ok": true, "text": "%s now runs version %s." % [D.NAMES[kind], version_text(kind)]}

# ------------------------------------------------------------------ buying, servicing, selling
func price(kind: String, m: int) -> int: ## after trading in the old one
	return maxi(co.ledger.price(D.M[kind][m].price) - trade_in(kind), 0)

func trade_in(kind: String) -> int:
	return int(snappedf(co.ledger.price(model(kind).price) * 0.3 * st(kind).condition / 100.0, 5.0)) if st(kind).model > 0 else 0

func blockers(kind: String, m: int) -> Array:
	var d: Dictionary = D.M[kind][m]; var r := []
	if m <= st(kind).model: return ["You already have this or something better."]
	if d.get("stage", 1) > co.s.stage: r.append("Possible from stage %d." % d.stage)
	if d.has("project") and not co.growth.has(d.project): r.append("Comes with the building project: %s." % Projects.P[d.project].name)
	if d.has("needs_project") and not co.growth.has(d.needs_project): r.append("First: %s." % Projects.P[d.needs_project].name)
	if kind in ["surface", "ils"] and m > 1 and st(kind).model < 1: r.append("First: %s." % D.M[kind][1].name)
	var b: String = co.bank.blocks_buying()
	if b != "": r.append(b)
	return r

func buy(kind: String, m: int) -> Dictionary:
	if not D.M.has(kind) or m < 1 or m >= D.M[kind].size(): return _no("There is no such model.")
	var b := blockers(kind, m)
	if not b.is_empty(): return _no(b[0])
	var c := price(kind, m)
	if not co.ledger.pay(c, "equipment", D.M[kind][m].name): return _no(co.ledger.lack("This costs", c)).merged({"need": c, "loan": co.bank.offers(c)})
	install(kind, m); co.count("equipment")
	return {"ok": true, "text": "%s: installed and ready for the next shift." % D.M[kind][m].name}

func install(kind: String, m: int) -> void:
	if st(kind).model >= m: return
	co.s.equipment[kind] = {"model": m, "condition": 100.0, "software": latest(kind), "bought_day": co.s.day, "serviced_day": co.s.day}
	co.challenge_fixed(kind); co.touch("equipment")

func service_price(kind: String) -> int:
	var d := model(kind)
	return co.ledger.price(d.get("service", 0) * (0.6 if co.contracts.has_effect("maintenance") else 1.0))

## A service brings it back to nearly new. Old machines never get quite there: 1 point less for every 12 working days of age.
func best_condition(kind: String) -> float:
	return clampf(100.0 - (co.s.day - int(st(kind).bought_day)) / 12.0, 82.0, 100.0)

func service(kind: String) -> Dictionary:
	if st(kind).model == 0: return _no("You do not own this.")
	if st(kind).condition >= best_condition(kind) - 2.0: return _no("It does not need a service yet.")
	var c := service_price(kind)
	if not co.ledger.pay(c, "equipment", "Service, %s" % Ledger.inside(model(kind).name)): return _no(co.ledger.lack("This costs", c))
	st(kind).condition = best_condition(kind); st(kind).serviced_day = co.s.day
	co.challenge_fixed(kind); co.count("service"); co.touch("equipment")
	return {"ok": true, "text": "%s: serviced, condition %d%%." % [model(kind).name, roundi(st(kind).condition)]}

## Goes back one model for money. Only for things the airport can do without for a while.
func sale(kind: String) -> Dictionary:
	var m: int = st(kind).model
	if m < 2: return {}
	return {"kind": kind, "name": D.M[kind][m].name, "back_to": D.M[kind][m - 1].name, "value": int(snappedf(co.ledger.price(D.M[kind][m].price) * 0.5 * (0.4 + 0.6 * st(kind).condition / 100.0), 5.0))}

func best_sale() -> Dictionary:
	var best := {}
	for k in ["generator", "phones", "weather", "display", "radio", "lights"]:
		var x := sale(k)
		if not x.is_empty() and (best.is_empty() or x.value > best.value): best = x
	return best

func sell(kind: String) -> Dictionary:
	var x := sale(kind)
	if x.is_empty(): return _no("This cannot be sold: you would have nothing left to work with.")
	co.ledger.book(x.value, "sale", x.name)
	var m: int = st(kind).model - 1
	co.s.equipment[kind] = {"model": m, "condition": 70.0, "software": maxi(latest(kind) - 1, 0), "bought_day": co.s.day - 40, "serviced_day": co.s.day - 10}
	co.touch("equipment"); return {"ok": true, "text": "Sold for %s. You are back to the %s." % [Ledger.money(x.value), Ledger.inside(x.back_to)], "value": x.value}

func _no(t: String) -> Dictionary:
	return {"ok": false, "text": t}

# ------------------------------------------------------------------ wear and faults
## One working day. ctx: {weather, temp_c, neglect (bills not paid), minutes}
func wear(ctx := {}) -> void:
	var f := 0.55 if co.contracts.has_effect("maintenance") else 1.0
	if ctx.get("neglect", false): f *= 1.5
	if ctx.get("weather", "") == "storm": f *= 1.7
	elif ctx.get("weather", "") == "snow": f *= 1.4
	if ctx.get("temp_c", 15.0) >= 32.0 and not ctx.get("cooled", false): f *= 1.6
	for k in owned(): st(k).condition = maxf(5.0, st(k).condition - model(k).wear * f)
	if co.contracts.has_effect("software"):
		for k in D.SOFTWARE: st(k).software = latest(k, co.s.day + 1)

## Chance of a fault in the coming shift, 0..0.5.
func risk(kind: String, ctx := {}) -> float:
	var m := model(kind)
	if st(kind).model == 0 or D.FAULTS[kind].is_empty(): return 0.0
	var worn: float = (100.0 - st(kind).condition) / 30.0
	var p: float = m.fault * (1.0 + pow(worn, 2.2)) * (1.0 + 0.3 * behind(kind))
	if ctx.get("weather", "") == "storm": p *= 1.8
	elif ctx.get("weather", "") == "snow": p *= 1.3
	if ctx.get("temp_c", 15.0) >= 32.0 and not ctx.get("cooled", false): p *= 1.9
	return minf(p, 0.5)

func word(kind: String) -> String:
	var c: float = st(kind).condition
	return "good" if c >= 75.0 else ("worn" if c >= 50.0 else ("poor" if c >= 25.0 else "failing"))

func make_fault(kind: String, d: Dictionary, at_s: float, rng: RandomNumberGenerator) -> Dictionary:
	var lasts := rng.randf_range(d.min, d.max)
	if co.contracts.has_effect("maintenance"): lasts *= 0.5
	if model(kind).get("backup", false): lasts = minf(lasts, 4.0)
	return {"id": "%s.%s" % [kind, d.id], "kind": kind, "at_s": at_s, "lasts_s": roundf(lasts), "title": d.title, "text": d.text, "fallback": d.fallback, "effects": d.effects.duplicate(), "parts": _parts(kind, d.effects), "mains_off_s": 0.0}

## Decides before the shift what will fail and when. forced: kinds that fail for certain.
func roll_faults(rng: RandomNumberGenerator, ctx: Dictionary, forced := []) -> Array:
	var out := []; var span: float = ctx.get("minutes", 25.0) * 60.0
	for k in D.KINDS:
		var r := rng.randf(); var at := rng.randf_range(0.2, 0.8) * span; var pick := rng.randf()
		if st(k).model == 0 or D.FAULTS[k].is_empty() or not (r < risk(k, ctx) or forced.has(k)): continue
		var tot := 0.0
		for d in D.FAULTS[k]: tot += d.weight
		for d in D.FAULTS[k]:
			pick -= d.weight / tot
			if pick <= 0.0: out.append(make_fault(k, d, roundf(at), rng)); break
	out.sort_custom(func(a, b): return a.at_s < b.at_s)
	if out.size() > 2 and forced.is_empty(): out.resize(2)   # a bad day, not an impossible one
	return out

const MAINS_OFF := 300.0                 ## s until the electricity company is done
## What a complete failure means for the machine in systems/building.gd: names for Building.break_part() and fix_part().
const PARTS := {"radio": ["radio_ok", ["radio_main"]], "display": ["display_ok", ["radar_a", "radar_b"]], "surface": ["surface_ok", ["surface"]], "phones": ["recorder", ["record"]]}

func _parts(kind: String, fx: Dictionary) -> Array:
	if fx.get("wind_frozen", false): return ["wx"]
	if not PARTS.has(kind) or fx.get(PARTS[kind][0], true): return []
	return PARTS[kind][1].slice(0, 1) if model(kind).get("backup", false) else PARTS[kind][1].duplicate()

## The tower's power and computers at this size of airport, for whoever sets up systems/building.gd. simple: the hut and the small tower have no switchboard or server racks.
## generator none | manual (somebody starts it by hand) | auto; start_s without power; batteries carry the screens over the gap; spare_servers: rack B exists; worn: chance 0..1 that the generator refuses to start
func machine() -> Dictionary:
	var g: int = st("generator").model
	return {"simple": co.s.stage < 3, "generator": ["none", "manual", "auto", "auto"][g], "start_s": roundf(power_gap() * 10.0) / 10.0, "batteries": g >= 3, "spare_servers": co.growth.has("radar_room"), "standby_radio": st("radio").model >= 3, "worn": snappedf(risk("generator"), 0.01) if g > 0 else 0.0}

## The mains fail. With a generator the gap is short, without one it lasts until the electricity company is done.
func power_fault(at_s: float, tested: bool) -> Dictionary:
	var gap := power_gap() * (0.5 if tested else 1.0)
	var p: Dictionary = D.POWER_CUT
	return {"id": "power.cut", "kind": "power", "at_s": at_s, "lasts_s": gap, "title": p.title, "text": p.text + " " + ("It will be back in about %s." % Ledger.count(maxi(1, roundi(gap / 60.0)), "minute") if st("generator").model == 0 else ("The batteries carry everything until the generator runs." if gap < 1.0 else "The generator starts in %s." % Ledger.count(roundi(gap), "second"))), "fallback": p.fallback, "effects": p.effects.duplicate(), "parts": [], "mains_off_s": MAINS_OFF}

func power_gap() -> float:
	if st("generator").model == 0: return MAINS_OFF
	return model("generator").gap_s * (1.0 + maxf(0.0, 60.0 - st("generator").condition) / 20.0)

# ------------------------------------------------------------------ what it means
func effects(faults := []) -> Dictionary:
	var e := {}
	var rad := model("radio"); var w := _wornness("radio")
	e.radio_ok = st("radio").model > 0; e.radio_channels = rad.get("channels", 0); e.radio_range_nm = rad.get("range_nm", 0.0) * (1.0 - 0.3 * w)
	e.radio_crackle = clampf(rad.get("crackle", 0.0) + 0.55 * w, 0.0, 1.0); e.radio_dropout = 0.14 * maxf(0.0, w - 0.35)
	var dis := model("display"); w = _wornness("display")
	e.display_ok = st("display").model > 0; e.display_kind = dis.get("object", ""); e.display_frozen = false
	e.display_update_s = snappedf(dis.get("update_s", 0.0) + 5.0 * w + 0.7 * behind("display"), 0.1); e.display_delay_s = snappedf(dis.get("delay_s", 0.0) + 3.0 * w, 0.1); e.display_range_nm = dis.get("range_nm", 0.0)
	for k in ["altitudes", "primary", "weather", "conflict_alert"]: e["display_" + k] = dis.get(k, false)
	if behind("display") >= 3: e.display_conflict_alert = false
	var sur := model("surface"); w = _wornness("surface")
	e.surface_ok = st("surface").model > 0; e.surface_update_s = snappedf(sur.get("update_s", 0.0) + 3.0 * w, 0.1); e.surface_labels = clampf(sur.get("labels", 0.0) - 0.45 * w - 0.05 * behind("surface"), 0.0, 1.0); e.surface_runway_warning = sur.get("runway_warning", false)
	var li := model("lights"); w = 0.0 if co.calendar.prepared("lamps") else _wornness("lights")
	e.lights_ok = st("lights").model > 0; e.lights_out = snappedf(0.4 * w, 0.01); e.lights_max = maxi(li.get("levels", 0) - int(w > 0.4) - int(w > 0.75), 0)
	e.papi = li.get("papi", false); e.approach_lights = li.get("approach", false); e.stopbars = li.get("stopbars", false)
	var il := model("ils")
	e.ils_ok = st("ils").model > 0; e.ils_glide_path = e.ils_ok; e.ils_min_ceiling_ft = il.get("min_ceiling_ft", 1000.0); e.ils_min_vis_sm = il.get("min_vis_sm", 3.0); e.ils_wobble = snappedf(_wornness("ils"), 0.01)
	var we := model("weather"); w = _wornness("weather")
	e.wind_update_s = snappedf(we.get("update_s", 0.0) * (1.0 + 3.0 * w), 0.1); e.wind_error_deg = roundf(we.get("error_deg", 30.0) + 15.0 * w); e.wind_error_kt = snappedf(we.get("error_kt", 5.0) + 4.0 * w, 0.1); e.wind_frozen = false
	e.altimeter_ok = we.get("altimeter", false); e.cloud_height = we.get("cloud_height", false); e.runway_visibility = we.get("runway_visibility", false); e.wind_shear = we.get("wind_shear", false)
	var ph := model("phones")
	e.emergency_call_s = roundf(ph.get("call_s", 90.0) * (1.0 + _wornness("phones"))); e.recorder = ph.get("recorder", false); e.crash_alarm = ph.get("crash_alarm", false)
	e.power_ok = true; e.power_gap_s = roundf(power_gap() * 10.0) / 10.0; e.faults = []
	for f in faults:
		e.faults.append(f.id)
		for k in f.effects:
			match k: # never make something better by breaking it
				"display_update_s", "emergency_call_s", "radio_crackle", "radio_dropout", "lights_out": e[k] = maxf(e[k], f.effects[k])
				"lights_max": e[k] = mini(e[k], f.effects[k])
				"surface_labels": e[k] = minf(e[k], f.effects[k])
				_: e[k] = f.effects[k]
	return e

func _wornness(kind: String) -> float: ## 0 like new .. 1 falling apart; nothing is noticed above 70%
	return clampf((70.0 - st(kind).condition) / 65.0, 0.0, 1.0) if st(kind).model > 0 else 0.0

## What the player would notice today, in plain words.
func symptoms(kind: String) -> Array:
	var out := []; var w := _wornness(kind); var e := effects()
	if st(kind).model == 0: return out
	if behind(kind) > 0: out.append("%s behind" % Ledger.count(behind(kind), "software update"))
	if w <= 0.02: return out
	match kind:
		"radio": out.append("More crackle; about %d of 100 calls are not understood" % roundi(e.radio_dropout * 100.0) if e.radio_dropout > 0.005 else "More crackle than there should be")
		"display": out.append("A new position only every %.0f seconds" % e.display_update_s)
		"surface": out.append("%d of 10 aircraft show a callsign" % roundi(e.surface_labels * 10.0))
		"lights" when e.lights_out > 0.005: out.append("%d of 100 lamps are dark" % roundi(e.lights_out * 100.0))
		"ils": out.append("The landing signal wanders: more aircraft go around")
		"weather": out.append("The wind reading is up to %d degrees off" % int(e.wind_error_deg))
		"phones": out.append("Reaching the fire service takes %d seconds" % int(e.emergency_call_s))
		"generator": out.append("Takes %s to start" % Ledger.count(maxi(1, roundi(power_gap())), "second"))
	return out

## Everything for the equipment page.
func list() -> Array:
	var out := []
	for k in D.KINDS:
		var x := st(k); var models := []
		for m in range(1, D.M[k].size()):
			var d: Dictionary = D.M[k][m]; var b := blockers(k, m)
			models.append({"model": m, "name": d.name, "maker": d.maker, "text": d.text, "price": price(k, m), "full_price": co.ledger.price(d.price), "upkeep": d.upkeep, "owned": m == x.model, "status": "owned" if m == x.model else ("older" if m < x.model else ("open" if b.is_empty() else "locked")), "reasons": b if m > x.model else []})
		out.append({"kind": k, "name": D.NAMES[k], "model": x.model, "model_name": model(k).name, "object": model(k).get("object", ""), "condition": roundi(x.condition) if x.model > 0 else 0, "word": word(k) if x.model > 0 else "", "version": version_text(k), "latest": version_text(k, latest(k)), "behind": behind(k),
			"upkeep": model(k).get("upkeep", 0), "service_price": service_price(k), "update_price": update_price(k), "risk": snappedf(risk(k) * 100.0, 0.1), "trade_in": trade_in(k), "symptoms": symptoms(k), "fallback": D.FAULTS[k][0].fallback if not D.FAULTS[k].is_empty() else "", "models": models})
	return out

func upkeep() -> int:
	var t := 0
	for k in owned(): t += int(model(k).upkeep)
	return t
