class_name Hotline
extends RefCounted
## The hotline telephone without the telephone: who is calling on which line, what they say, and the two or three answers a controller can give.
## The handset on the desk (field/desk/desk_phone.gd), its little screen (panels/airport_line.gd) and the airfield screen all show this one object: Hotline.main().
## Six lines: ops, fire, electric, fuel, terminal, met. The snow team calls through Ops.
##
## What rings: a team that wants to enter a runway, and everything urgent. What only lights the button: news that can wait. Readbacks of an order are heard, but never ring.

signal changed                        ## somebody calls, hangs up, says something new
signal ringing(line)                  ## a call has begun to ring
signal spoken(who, text, urgent)      ## words that come out of the handset now

const MESSAGE_S := 240.0              ## news nobody listens to goes away
const URGENT_S := 100.0               ## after this an urgent call stops ringing and waits as a message
const AGAIN_S := 150.0                ## a team told "not yet" asks again after this long when there is a gap, after twice as long in any case
const ECHO := ["Roger,", "We will do that next", "is already on it"]

var field: AirportField
var calls := []                       ## waiting: [{line, who, text, urgent, t, rings, topic, job}] oldest first
var on := ""                          ## the line the handset is on, "" = on the hook (or lifted without a line: see up)
var up := false                       ## the handset is off the hook
var said := ""                        ## the last sentence heard
var speaker := ""                     ## who said it: "ops", "winter", ...
var answers := []                     ## [{text, run: Callable -> String}] what the player can say now; an empty answer list means the talk is over
var asked := false                     ## they called or wait for a yes: the first answer is the expected one. When we call them, none is
var held := {}                        ## job id -> field time when it was told "not yet"
var bye := -1.0                       ## real seconds until the handset goes back by itself, < 0 = not
var _echo := ""                       ## what the field said while an answer was carried out
var _busy := false

static var _me: Hotline
## The hotline of the airfield in play, null when there is none.
static func main() -> Hotline:
	var f: AirportField = Game.field
	if f == null: _me = null; return null
	if _me == null or _me.field != f: _me = Hotline.new(f)
	return _me

func _init(f: AirportField) -> void:
	field = f; f.line.connect(_on_line); f.changed.connect(_on_changed)
	for j in f.asking(): _add({"line": AirportCommon.line_of(j.team), "who": j.team, "text": _asks(j), "urgent": false, "topic": "enter", "job": j.id})

static func _asks(j: Dictionary, again := false) -> String:
	return "Tower, %s, %s short of runway %s, request to enter for %s." % [j.name, "still holding" if again else "holding", j.pair, AirportField.JOBS[j.kind][0].to_lower()]

# ================================================================== calls come in
func _on_line(who: String, text: String, urgent: bool) -> void:
	if _busy: _echo = text; speaker = who; return                      # the answer to what we have just said
	if up and on == AirportCommon.line_of(who): _say(who, text, urgent); return
	for e in ECHO: if text.contains(e): return
	if text.contains(" entering runway ") or text.contains(" leaving the runway now"): return
	var c := {"line": AirportCommon.line_of(who), "who": who, "text": text, "urgent": urgent, "topic": "", "job": 0}
	if text.contains("request to enter"):
		for j in field.asking(): if j.team == who: c.topic = "enter"; c.job = j.id
	elif text.contains("drone") and urgent: c.topic = "drone"
	elif text.contains(", codes "): c.topic = "report"
	_add(c)

func _add(c: Dictionary) -> void:
	c.t = field.time; c.rings = c.urgent or c.topic == "life" or c.topic == "enter" and AirportCommon.asks_you(field)
	calls = calls.filter(func(o): return not (o.line == c.line and (o.topic == c.topic and (o.job == c.job or c.topic == "report") and c.topic != "" or not o.rings)))   # one piece of news a line, the newest
	calls.append(c); if c.rings: ringing.emit(c.line)
	changed.emit()

func _on_changed(what: String) -> void:
	if what == "job": prune()

## Forgets calls that have settled themselves.
func prune() -> void:
	var n := calls.size()
	calls = calls.filter(func(c): return field.time - c.t < MESSAGE_S or c.topic == "enter" if c.topic != "enter" else field.job(c.job).get("state", "") == "asks")
	for c in calls: if c.rings and c.topic != "enter" and field.time - c.t > URGENT_S: c.rings = false
	for id in held.keys(): if field.job(id).get("state", "") != "asks": held.erase(id)
	if calls.size() != n: changed.emit()

## Real time; call it a few times a second.
func tick(dt: float) -> void:
	prune()
	for id in held.keys():
		var j := field.job(id); var w: float = field.time - held[id]
		if w > AGAIN_S * 2.0 or w > AGAIN_S and AirportCommon.gap(field, j.pair, j).verdict in ["free", "fits"]:
			held.erase(id); _add({"line": AirportCommon.line_of(j.team), "who": j.team, "text": _asks(j, true), "urgent": false, "topic": "enter", "job": id})
	if up and bye >= 0.0:
		bye -= dt
		if bye <= 0.0: hang_up()

## What the button of a line shows: "talk" steady bright, "ring" blinks, "message" glows, "" dark
func state(line: String) -> String:
	if up and on == line: return "talk"
	var s := ""
	for c in calls: if c.line == line: s = "ring" if c.rings or s == "ring" else "message"
	return s
func anybody_rings() -> bool: return calls.any(func(c): return c.rings)
## The call to take first: ringing before news, urgent before the rest, then the oldest
func first() -> Dictionary:
	var best := {}
	for c in calls:
		var v := (4 if c.urgent and c.rings else 2 if c.rings else 0); var w: int = -1 if best.is_empty() else (4 if best.urgent and best.rings else 2 if best.rings else 0)
		if v > w: best = c
	return best

# ================================================================== talking
## Takes the handset off the hook. Without a line: whoever has waited longest and rings; nobody rings: a dial tone.
func lift(line := "") -> void:
	prune(); up = true; bye = -1.0; var c := {}
	if line == "": c = first(); line = c.get("line", "")
	else:
		for o in calls: if o.line == line and (c.is_empty() or o.rings and not c.rings): c = o
	on = line
	if line == "": said = "Nobody is calling. Press the line you want."; speaker = ""; answers = []; changed.emit(); return
	asked = not c.is_empty()
	if c.is_empty(): _greet(line)
	else: calls.erase(c); _say(c.who, c.text, c.urgent); answers = _answers_to(c)
	changed.emit()

## A line button: calls that line, or ends the talk with it.
func press(line: String) -> void:
	if up and on == line: hang_up()
	else: lift(line)

func hang_up() -> void:
	up = false; on = ""; answers = []; bye = -1.0; changed.emit()

func _say(who: String, text: String, urgent := false) -> void:
	said = text; speaker = who; spoken.emit(who, text, urgent); changed.emit()

## The player says answer i. The other side replies and, when there is nothing more to say, the handset goes back after a moment.
func answer(i: int) -> void:
	if i < 0 or i >= answers.size(): return
	var a: Dictionary = answers[i]; var who := speaker; _busy = true; _echo = ""
	var r: Variant = a.run.call() if a.run.is_valid() else ""
	_busy = false; var text: String = r if r is String and r != "" else _echo
	if text == "": text = "Roger, tower."
	if speaker == "": speaker = who
	_say(speaker if _echo != "" else who, text)
	answers = a.get("then", []); bye = 3.2 + text.length() * 0.045 if answers.is_empty() else -1.0
	changed.emit()

func not_yet(job: int) -> void:
	held[job] = field.time; calls = calls.filter(func(c): return c.job != job); AirportCommon.hold(field, job); changed.emit()
func let_on(job: int) -> bool:
	calls = calls.filter(func(c): return c.job != job); return AirportCommon.let_on(field, job)

func _a(text: String, run := Callable(), then := []) -> Dictionary: return {"text": text, "run": run, "then": then}
func _thanks() -> Dictionary: return _a("Thank you", func(): return "You are welcome.")
func _order(text: String, kind: String, pair := "", target := "") -> Dictionary:
	return _a(text, func():
		var r := field.order_job(kind, pair, target); return "" if r.ok else r.text)
static func _side(pair: String) -> String: return AirportCommon.SIDE_NAME[pair]

func _answers_to(c: Dictionary) -> Array:
	if c.has("says"): return c.says                                                # a colleague with something to agree (life/calls.gd)
	match c.topic:
		"enter": return _enter_answers(c.job)
		"drone": return [_a("Where is it now?", _where_drone, [_thanks()]), _a("Tell me when it is gone", func(): return "Will do, tower.")]
		"report":
			var out := [_thanks()]; var other := ""
			for p in AirportField.PAIRS: if not c.text.contains(p): other = p
			var way := AirportCommon.cleaning(field, other)
			if way != "" and not field.jobs.any(func(j): return j.pair == other and j.kind == way): out.append(_order("Do the %s next" % _side(other), way, other))
			elif field.report_wrong(other) or field.report_age(other) > 1500.0: out.append(_order("Look at the %s too" % _side(other), "inspect", other))
			return out
	match c.line:
		"fuel":
			if field.fuel_stop: return [_a("Start the pumps again", func(): field.set_fuel_stop(false)), _a("Keep them off for now", func(): return "Pumps stay off. Call me when it is safe.")]
		"fire": return [_thanks(), _a("How many are ready?", _fire_words, [_thanks()])]
		"electric":
			var n := AirportCommon.next_fault(field)
			if n != "": return [_thanks(), _order("Next: " + AirportCommon.fault_name(field, n), "repair", "", n)]
	return [_thanks()] if not c.urgent else [_a("Understood", func(): return "Good luck up there."), _a("Say that again", func(): return c.text, [_a("Understood", func(): return "Thank you, tower.")])]

func _enter_answers(id: int) -> Array:
	var j := field.job(id); var out := []
	if j.is_empty(): return [_thanks()]
	out.append(_a("Yes, enter now", _enter.bind(id)))
	out.append(_a("Not yet, hold there", func(): not_yet(id); return "Holding short of runway %s." % j.pair))
	out.append(_a("Come back, not needed", func(): field.recall(id); return "%s is going home." % j.name))
	return out

func _enter(id: int) -> String:
	let_on(id); var j := field.job(id); return "" if j.is_empty() or j.state != "asks" else "We look both ways and go."

# ------------------------------------------------------------------ when we call them
func _greet(line: String) -> void:
	var g := ""; var out := []; var f := field
	match line:
		"ops":
			var a := f.asking().filter(func(j): return j.team in ["ops", "winter"])
			if not a.is_empty(): asked = true; _say(a[0].team, _asks(a[0], true)); answers = _enter_answers(a[0].id); return
			var w := f.jobs.filter(func(j): return j.team in ["ops", "winter"]); g = "Ops, go ahead." if w.is_empty() else "Ops here. %s: %s." % [w[0].name, AirportCommon.low(AirportCommon.job_words(f, w[0]))]
			for p in f.debris: if f.debris[p].known: out.append(_order("Clear the debris, %s" % _side(p), "debris", p))
			for p in AirportField.PAIRS:
				if f.strike_risk(p) > 0.05: out.append(_order("Chase the birds, %s" % _side(p), "birds", p))
				var way := AirportCommon.cleaning(f, p)
				if way != "": out.append(_order("%s the %s" % [{"plough": "Clear snow from", "deice": "De-ice", "sweep": "Sweep"}[way], _side(p)], way, p))
			var l := AirportField.PAIRS.duplicate(); l.sort_custom(func(a_, b_): return f.report_age(a_) > f.report_age(b_))
			for p in l: out.append(_order("Inspect the %s" % _side(p), "inspect", p))
			out = out.filter(func(o): return true)
		"fire":
			g = "Fire station. " + _fire_words()
			if f.trucks_ready() > 0: out.append(_a("Send %s, just in case" % ("one engine" if f.trucks_ready() == 1 else "two engines"), func(): return "One engine is rolling to the runway." if f.call_fire(2) == 1 else "Two engines are rolling to the runway."))
			if f.trucks.any(func(t): return t.state == "out"): out.append(_a("You can go home again", func(): f.fire_return(0.0); return "Engines are going home. They fill up first."))
			if f.trucks.any(func(t): return t.state == "refill"): out.append(_a("How long until you are full?", func(): return "The next one needs %s." % AirportCommon.about(f.trucks.filter(func(t): return t.state == "refill").map(func(t): return t.t).min())))
		"electric":
			var j := AirportCommon.team_job(f, "electric")
			if not j.is_empty() and j.state == "asks": asked = true; _say("electric", _asks(j, true)); answers = _enter_answers(j.id); return
			g = "Electrician. " + ("Nothing is broken that I know of." if f.faults.is_empty() else "%s." % ("One thing is broken" if f.faults.size() == 1 else "%d things are broken" % f.faults.size()))
			if not j.is_empty():
				g = "Electrician. I am on it: %s." % (AirportCommon.fault_name(f, j.target) if j.kind == "repair" else AirportCommon.low(AirportField.JOBS[j.kind][0]))
				if j.state == "working": out.append(_a("How long will it take?", func(): var t := AirportCommon.about(AirportCommon.job_need(f, j)); return "Less than a minute." if t.begins_with("under") else "About %s more." % t))
			var ids := f.faults.keys().filter(func(id): return not f.faults[id].fixing); ids.sort_custom(func(a_, b_): return AirportCommon.FIRST.find(a_.get_slice("_", 0)) < AirportCommon.FIRST.find(b_.get_slice("_", 0)))
			for id in ids.slice(0, 2): out.append(_order("Repair: " + AirportCommon.fault_name(f, id), "repair", "", id))
			for p in AirportField.PAIRS: if minf(f.lamps[p], f.lamps["als_" + AirportCommon.active_end(f, p)]) < 0.97: out.append(_order("Change lamps, %s" % _side(p), "lamps", p))
		"fuel":
			g = "Fuel. " + ("The emergency stop is pressed." if f.fuel_stop else "No electricity here." if not f.has_power() else "The pumps run at %d percent." % roundi(f.fuel_flow() * 100.0))
			out.append(_a("Start the pumps again", func(): f.set_fuel_stop(false)) if f.fuel_stop else _a("Stop all fuelling now", func(): f.set_fuel_stop(true)))
			for p in ["pump_A", "pump_B"]: if f.faults.has(p) and not f.faults[p].fixing: out.append(_order("I will send the electrician", "repair", "", p)); break
			out.append(_a("How much is left?", func(): return "%d thousand liters. That is enough for %d big aircraft." % [roundi(f.tank_l / 1000.0), int(f.tank_l / 60000.0)]))
		"terminal":
			var stuck := f.faults.keys().filter(func(id): return id.begins_with("bridge_")); var shut := f.stands.keys().filter(func(id): return f.stands[id].closed != "")
			g = "Terminal. " + ("Everything runs." if stuck.is_empty() and shut.is_empty() and f.bags_flow() >= 1.0 else ("Jet bridge %s is stuck." % f._part(stuck[0]) if not stuck.is_empty() else "Stand %s is closed." % shut[0] if not shut.is_empty() else "Bags are slow today."))
			if not stuck.is_empty():
				var s: String = f._part(stuck[0])
				if f.stands.has(s) and f.stands[s].closed == "": out.append(_a("Close stand %s" % s, func(): f.close_stand(s, "jet bridge stuck"); return "Stand %s is closed." % s))
				if not f.faults[stuck[0]].fixing: out.append(_order("I will send the electrician", "repair", "", stuck[0]))
			for s in shut: if f.stand_ok(s) or not f.faults.has("bridge_" + s): out.append(_a("Open stand %s again" % s, func(): f.close_stand(s, ""); return "Stand %s is open." % s)); break
			out.append(_a("Who waits for de-icing?", _deice_words))
		"met":
			g = "Weather office. " + _now_words()
			out = [_a("What is coming?", _forecast_words, [_a("Which wind can I trust?", _wind_words), _thanks()]), _a("Which wind can I trust?", _wind_words), _a("Any wind shear?", _shear_words)]
	out = out.slice(0, 3)
	if out.size() < 3: out.append(_a("Nothing, thank you", func(): return "Bye, tower."))
	_say(line, g); answers = out

func _where_drone() -> String:
	return "It is %s. The police are looking for its owner." % AirportCommon.where(field.drone.pos) if not field.drone.is_empty() else "It has gone."
func _fire_words() -> String:
	var n := field.trucks_ready(); return "%s ready. That is category %d." % [["No engine is", "One engine is", "Two engines are", "All three engines are"][n], field.fire_category()]
func _deice_words() -> String:
	var q: int = field.deicing.queue.size(); var b: int = field.deicing.busy.size()
	return "Nobody." if q + b == 0 else "%d %s being sprayed, %d %s waiting." % [b, "is" if b == 1 else "are", q, "is" if q == 1 else "are"]
func _now_words() -> String:
	if field.thunder: return "There is a thunderstorm about."
	if field.vis_sm < 1.0: return "It is foggy, %s feet of visibility on the runway." % PanelCommon.thousands(int(snappedf(field.true_rvr(AirportField.PAIRS[1], 1), 100.0)))
	if field.snow > 0.05: return "It is snowing, %d degrees." % roundi(field.temp_c)
	if field.rain > 0.05: return "It is raining, %d degrees." % roundi(field.temp_c)
	return "Dry, %d degrees." % roundi(field.temp_c)
func _forecast_words() -> String:
	var l := AirportCommon.forecast()
	return "No change in the next %s." % ("hours" if Sim.cfg.get("endless", false) else "hour") if l.is_empty() else "%s: %s." % [AirportCommon.up(AirportCommon.when(l[0])), l[0].words] + (" Then, %s: %s." % [AirportCommon.when(l[1]), l[1].words] if l.size() > 1 else "")
func _wind_words() -> String:
	var bad := AirportField.ENDS.filter(func(e): return field.faults.has("wind_" + e))
	if bad.is_empty(): return "All four sensors agree. Use the one at your runway."
	var w := AirportCommon.wind_for(field, bad[0]); return "Sensor %s is stuck. Use %s: %s." % [" and ".join(bad), w.end, AirportCommon.wind_text(w)]
func _shear_words() -> String:
	for e in field.active.get("arr", []) + field.active.get("dep", []): if AirportField.SIDE.has(e) and field.shear_words(e) != "": return field.shear_words(e) + ". Tell the crews."
	return "A burst of wind is building over the field. Watch the arrows." if not field.burst.is_empty() else "No, the wind is even everywhere."
