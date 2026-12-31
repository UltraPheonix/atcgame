class_name BossTruths
extends RefCounted
## What can hide behind one sign. Somebody says "The server hall gets warm": that is all anybody knows. Six things can be behind it, and each of
## them is a real fault in the simulated machines (boss/kinds.gd, boss/real.gd). Data and measuring only; who has found out what is in boss/found.gd.
##
##   SIGN    t the title until somebody knows more    say what is told first    causes kinds of boss/kinds.gd (or MORE below)    gauges, tries, ask: the ways to find out
##           helps the one order that helps whatever it is    story the deep emergency (boss/ops/) that begins with the same words: never both at once
##   NEEDLE  a gauge everybody may read. It says what it measures, never why
##   FITS    which readings go with which cause. tests/boss_machines_test.gd breaks the real machine and looks whether that is so
##   TRY     something one can switch from here and then watch the needle. good: the causes with which it does something. ends: the causes it settles
## Rules a sign has to pass, or it goes: one order helps for all its causes, and two needles tell the causes apart (the server hall needs three).

const SETTLE := 40.0                     ## s: before that a needle that stands well proves nothing yet

const SIGN := {
	"warm": {"t": "The server hall gets warm", "at": "Server hall, level 10", "place": "level:10", "team": "technicians", "sys": "computers", "story": "",
		"say": ["It's getting warm in the server hall.", "It's thirty degrees in there and climbing.", "Forty degrees up here, and the racks are howling.", "The server hall's so hot that the racks are switching off."],
		"causes": ["pump_stops", "chiller_trips", "water_leak", "water_air", "water_filter", "cooling_fails"], "gauges": ["water_flow", "water_bar", "water_c"], "tries": ["pump", "chiller", "bypass", "fresh", "unit"],
		"ask": {"who": "tech", "q": "What do you hear down there?", "a": {"pump_stops": "Nothing. It's quiet, and it shouldn't be.", "chiller_trips": "I hear water running, but one big hum is missing.", "water_leak": "Something's dripping. A lot.", "water_air": "It gurgles like a bathtub.", "water_filter": "It sounds like every other day.", "cooling_fails": "It sounds like every other day."}},
		"helps": {"id": "help:spares", "label": "Switch the spare computers off", "note": "Less heat, and no spare", "hold": 0.6}},
	"radar": {"t": "The radar picture hangs", "at": "Approach desk", "place": "level:10", "team": "controllers", "sys": "radar_head", "story": "deaf",
		"say": ["My radar picture isn't right.", "I'm seeing where they were, not where they are.", "I'm guiding them by what they tell me.", "I can't take one more plane like this."],
		"causes": ["radar_motor", "radar_ice", "radar_down", "radar_head", "fibre_cut"], "gauges": ["aerial_turns", "radar_power"], "tries": ["motor", "heat", "restart", "link"],
		"ask": {"who": "APP", "q": "What do you see?", "a": {"radar_motor": "The sweep stands still. It points at the bay and stays there.", "radar_ice": "It comes round, but late. I count seven seconds, not five.", "radar_down": "Everything's frozen, even the clock in the corner.", "radar_head": "The big picture's empty. The backup still shows me something.", "fibre_cut": "Empty. And something else went dark in the same second."}},
		"helps": {"id": "help:spacing", "label": "Tell Approach to keep them further apart", "note": "Safe, but slower", "hold": 0.5, "fx": "rate:20"}},
	"generator": {"t": "The tower runs on its generator", "at": "Plant hall, basement", "place": "level:B", "team": "technicians", "sys": "gen1", "story": "blackout",
		"say": ["The lights jumped. The generator's carrying us.", "Still on the generator, and it's getting hot.", "It only has so much fuel.", "It's coughing. It won't last much longer."],
		"causes": ["line_fails", "power_cut", "power_line", "transformer_hot"], "gauges": ["town_lines", "airfield_volts", "transformer_c"], "tries": ["line", "grid"],
		"ask": {"who": "TWR", "q": "What's dark out there?", "a": {"line_fails": "Nothing. The town's bright and the runways too.", "transformer_hot": "Nothing. The town's bright and the runways too.", "power_cut": "The whole town. The runways have light.", "power_line": "The runways. The town has light."}},
		"helps": {"id": "help:lights", "label": "Switch off lights outside that nobody needs", "note": "The fuel lasts longer. Taxiing gets slower", "hold": 0.5, "fx": "rate:26"}},
	"mute": {"t": "Pilots don't answer", "at": "Tower cab", "place": "level:10", "team": "controllers", "sys": "radio_main", "story": "deaf",
		"say": ["They don't answer me.", "I called one three times. Nothing.", "One's gone around because he never heard me.", "Nobody up there hears a word from me."],
		"causes": ["tx_stuck", "aerial_wet", "radio_down", "fibre_cut"], "gauges": ["radio_out", "radio_back"], "tries": ["key", "aerial", "radio_link"],
		"ask": {"who": "ops1", "q": "What do you hear in your car?", "a": {"tx_stuck": "One long noise on one frequency. It never stops.", "aerial_wet": "You, but in pieces.", "radio_down": "Nothing. Not even a click.", "fibre_cut": "Nothing. Not even a click."}},
		"helps": {"id": "help:spare_radios", "label": "All desks to the spare radios and the other aerial", "note": "Weaker, and there is no third", "hold": 0.3}},
	"winds": {"t": "The wind says two things", "at": "Runway", "place": "field", "team": "controllers", "sys": "wind", "story": "big_storm",
		"say": ["I've got two winds here, and they don't match.", "I don't know which one to read out.", "One landed long. He said the wind wasn't what I told him.", "The crews don't believe my wind any more."],
		"causes": ["mast_stuck", "wind_shear", "wind_turned"], "gauges": ["wind_moves", "wind_next"], "tries": ["shake"],
		"ask": {"who": "pilot", "q": "What was the wind on the way down?", "a": {"mast_stuck": "Smooth. Just what your other end says.", "wind_shear": "We lost fifteen knots right before the runway!", "wind_turned": "Behind us, the whole way down."}},
		"helps": {"id": "help:both_winds", "label": "Read both winds to every crew", "note": "They come in with more room", "hold": 0.4, "fx": "rate:26"}},
	"brakes": {"t": "Somebody braked badly", "at": "Runway", "place": "runway", "team": "airfield", "sys": "runway_n", "story": "skid",
		"say": ["He says he hardly slowed down out there.", "The next one says it too.", "One stopped with nothing left in front of him.", "The next one won't stop on that."],
		"causes": ["drain", "frost", "rubber_wet"], "gauges": ["ground_c", "water_mm"], "tries": ["sweep", "salt"],
		"ask": {"who": "pilot", "q": "Where did it slip?", "a": {"drain": "One spot. Fine, then nothing, then fine again.", "frost": "Everywhere, from the first meter to the last.", "rubber_wet": "Right where everybody touches down. After that it was fine."}},
		"helps": {"id": "help:braking", "label": "Tell the next crews that braking is poor", "note": "They brake early and need more room", "hold": 0.55, "fx": "rate:22"}},
}

## A mast that is stuck and a sensor that stands still are the same thing for everybody who looks at the numbers.
const SAME := {"wind_sensor": "mast_stuck"}

## Causes boss/kinds.gd does not have yet, in the same form. They join it when the signs are switched on.
const MORE := {
	"wind_shear": {"t": "Two winds meet over the runway", "at": "Runway", "place": "field", "team": "controllers", "sys": "wind", "src": "own", "grow": [120, 150, 180], "w": 0.0,
		"needs": [["desk", 60, "Warn every crew until it has passed"]], "ways": [], "say": ["The wind's changing between the hill and the runway."], "next": ["Planes drop in the last seconds.", "Planes go around.", "One lands hard."], "hurt": {"safety": 4}, "why": ["A shower over the bay"], "left": ""},
	"rubber_wet": {"t": "Wet rubber on the runway", "at": "Runway", "place": "runway", "team": "airfield", "sys": "runway_n", "src": "own", "grow": [140, 180, 220], "w": 0.0,
		"needs": [["airfield", 170, "Wash the rubber off", {"job": "rubber"}]], "ways": [], "say": ["It's black and shiny where they touch down."], "next": ["Planes need longer to stop.", "Planes slide.", "A plane slides off."], "hurt": {"safety": 3, "on_time": 1}, "why": ["A thousand landings, and then a little rain"], "left": ""},
}

const NEEDLE := {
	"water_flow": ["Water flow", "%", {"ok": "The water flows as it should: %d %%.", "low": "Only %d %% of the water gets through.", "none": "No water flows.", "shakes": "The needle shakes around %d %%.", "blank": "The gauge is dark."}],
	"water_bar": ["Water pressure", "bar", {"ok": "%.1f bar, as it should be.", "falls": "%.1f bar. It should be 2.", "none": "%.1f bar. That's almost nothing.", "blank": "The gauge is dark."}],
	"water_c": ["Water going up", "°C", {"ok": "The water goes up at %d degrees, cold enough.", "warm": "The water goes up at %d degrees. It should be 7.", "blank": "The gauge is dark."}],
	"aerial_turns": ["Radar aerial", "turns a minute", {"ok": "It turns %d times a minute.", "slow": "It turns %d times a minute. It should be 12.", "none": "It doesn't turn.", "blank": "No numbers come from out there."}],
	"radar_power": ["Radar power", "%", {"ok": "It sends with %d %%.", "weak": "It sends with only %d %%.", "none": "It sends nothing.", "blank": "No numbers come from out there."}],
	"town_lines": ["Town lines", "of 2", {"both": "Both lines from the town are alive.", "one": "One of the two lines from the town is alive.", "none": "Both lines from the town are dead."}],
	"airfield_volts": ["Power of the airfield", "V", {"ok": "The airfield has its electricity.", "none": "The airfield has none either."}],
	"transformer_c": ["Transformer", "°C", {"ok": "%d degrees, that's normal.", "hot": "%d degrees. That's far too much."}],
	"radio_out": ["Radio power sent", "W", {"ok": "%d watts while somebody talks, nothing in between.", "always": "%d watts, all the time.", "none": "Nothing goes out, whoever talks.", "blank": "No numbers come from the radio site."}],
	"radio_back": ["Radio power that comes back", "%", {"ok": "%d %% comes back. Under 20 is good.", "high": "%d %% comes back. It should be under 20.", "none": "Nothing comes back, because nothing goes out.", "blank": "No numbers come from the radio site."}],
	"wind_moves": ["Wind at this end", "kt", {"moves": "%d knots, and the needle moves.", "still": "%d knots. The needle hasn't moved for minutes."}],
	"wind_next": ["Wind at the other ends", "kt", {"same": "The other masts say about the same.", "other": "The other masts say something else: %d knots apart."}],
	"ground_c": ["Runway surface", "°C", {"ok": "The surface has %d degrees.", "cold": "The surface is below zero."}],
	"water_mm": ["Water on the runway", "mm", {"dry": "Dry.", "wet": "Wet, less than a millimeter or two.", "deep": "%d millimeters of water in one place."}],
}

## What the needles may show with each cause, once it has had SETTLE seconds. Several words: it can be either
const FITS := {
	"warm": {"pump_stops": {"water_flow": "none", "water_bar": "ok", "water_c": "ok warm"}, "chiller_trips": {"water_flow": "ok", "water_bar": "ok", "water_c": "warm"}, "water_leak": {"water_flow": "ok none", "water_bar": "falls none", "water_c": "ok warm"},
		"water_air": {"water_flow": "shakes", "water_bar": "ok", "water_c": "ok"}, "water_filter": {"water_flow": "low", "water_bar": "ok", "water_c": "ok"}, "cooling_fails": {"water_flow": "ok", "water_bar": "ok", "water_c": "ok"}},
	"radar": {"radar_motor": {"aerial_turns": "none", "radar_power": "ok"}, "radar_ice": {"aerial_turns": "slow", "radar_power": "ok"}, "radar_down": {"aerial_turns": "ok", "radar_power": "ok"}, "radar_head": {"aerial_turns": "none", "radar_power": "none"}, "fibre_cut": {"aerial_turns": "blank", "radar_power": "blank"}},
	"generator": {"line_fails": {"town_lines": "one", "airfield_volts": "ok", "transformer_c": "ok"}, "power_cut": {"town_lines": "none", "airfield_volts": "ok", "transformer_c": "ok"}, "power_line": {"town_lines": "none", "airfield_volts": "none", "transformer_c": "ok"}, "transformer_hot": {"town_lines": "both", "airfield_volts": "ok", "transformer_c": "hot ok"}},
	"mute": {"tx_stuck": {"radio_out": "always", "radio_back": "ok"}, "aerial_wet": {"radio_out": "ok", "radio_back": "high"}, "radio_down": {"radio_out": "none", "radio_back": "none"}, "fibre_cut": {"radio_out": "blank", "radio_back": "blank"}},
	"winds": {"mast_stuck": {"wind_moves": "still", "wind_next": "same other"}, "wind_shear": {"wind_moves": "moves", "wind_next": "other"}, "wind_turned": {"wind_moves": "moves", "wind_next": "same"}},
	"brakes": {"drain": {"ground_c": "ok", "water_mm": "deep"}, "frost": {"ground_c": "cold", "water_mm": "dry wet"}, "rubber_wet": {"ground_c": "ok", "water_mm": "wet"}},
}

const TRY := {
	"pump": {"label": "Change over to the other water pump", "go": "I'm changing to the other pump. Give the water a minute.", "s": 25.0, "good": ["pump_stops"], "ends": ["pump_stops"], "yes": "The water flows again.", "no": "The other pump runs. Nothing gets better."},
	"chiller": {"label": "Change over to the other chiller", "go": "I'm changing to the other chiller. That takes a minute to show.", "s": 45.0, "good": ["chiller_trips"], "ends": ["chiller_trips"], "yes": "The water gets colder.", "no": "The other chiller runs. The hall's as warm as before."},
	"bypass": {"label": "Lead the water round the filter", "go": "I'm leading the water round the filter. Let's see.", "s": 25.0, "good": ["water_filter"], "ends": ["water_filter"], "yes": "There it is, the water's at full flow again.", "no": "The water takes the other way. Nothing gets better."},
	"fresh": {"label": "Blow outside air through the hall", "go": "The flaps are opening. Let's see what the hall does.", "s": 30.0, "good": ["pump_stops", "chiller_trips", "water_leak", "water_air", "water_filter"], "ends": [], "yes": "Outside air's blowing in. That buys us time.", "no": "I've opened it, but nothing blows."},
	"unit": {"label": "Switch the cooling unit off and on", "go": "I'm switching the cooling unit off. Now I count to twenty.", "s": 30.0, "good": ["cooling_fails"], "ends": ["cooling_fails"], "yes": "The cooling unit rattles, and now it blows cold.", "no": "The cooling unit's been off and on. It's as warm as before."},
	"motor": {"label": "Change over to the other radar motor", "go": "I'm putting the aerial on its other motor.", "s": 30.0, "good": ["radar_motor"], "ends": ["radar_motor"], "yes": "The aerial turns again.", "no": "The other motor's in. The picture's no better."},
	"heat": {"label": "Switch the aerial heating on by hand", "go": "The aerial's heating is on. If it's ice, that takes a minute.", "s": 60.0, "good": ["radar_ice"], "ends": ["radar_ice"], "yes": "The ice is going. The aerial's getting faster.", "no": "The aerial's warm now. The picture's no better."},
	"restart": {"label": "Restart the radar computers", "go": "I'm restarting the radar computers. Less than a minute.", "s": 50.0, "good": ["radar_down"], "ends": ["radar_down"], "yes": "The picture's back.", "no": "The computers are back up. The picture's no better."},
	"link": {"label": "Send the radar picture by the radio link", "go": "I'm putting the radar on the radio link.", "s": 20.0, "good": ["fibre_cut"], "ends": [], "yes": "There's the picture. Slow, but it's there.", "no": "The link's on. The picture's no better."},
	"line": {"label": "Change over to the other town line", "go": "I'm changing to the other town line.", "s": 15.0, "good": ["line_fails"], "ends": ["line_fails"], "yes": "We're back on the town.", "no": "The other town line's no better. Still on the generator."},
	"grid": {"label": "Change the airport to its other line", "go": "I'm putting the field on its other line.", "s": 15.0, "good": ["power_line"], "ends": ["power_line"], "yes": "The lights are back out there, and here too.", "no": "The field's on its other line. Still on the generator."},
	"key": {"label": "Switch the main transmitters off and on", "go": "I'm switching the transmitters off and on again.", "s": 20.0, "good": ["tx_stuck"], "ends": ["tx_stuck"], "yes": "They're answering!", "no": "Off and on again. Still nobody answers."},
	"aerial": {"label": "Change over to the other aerial", "go": "I'm changing to the other aerial.", "s": 15.0, "good": ["aerial_wet"], "ends": ["aerial_wet"], "yes": "I hear them, loud and clear.", "no": "The other aerial's in. Still nobody answers."},
	"radio_link": {"label": "Send the radios by the radio link", "go": "I'm putting the radios on the radio link.", "s": 20.0, "good": ["fibre_cut"], "ends": [], "yes": "They answer. A bit late, but they answer.", "no": "The link's on. Still nobody answers."},
	"shake": {"label": "Heat and shake the wind mast from here", "go": "I'm heating the mast and giving it a shake.", "s": 20.0, "good": ["mast_stuck"], "ends": ["mast_stuck"], "yes": "The mast moves, and now both winds agree.", "no": "The mast was moving before. The winds still don't agree."},
	"sweep": {"label": "Let the snow team sweep it dry", "go": "The brooms go out between two landings.", "s": 120.0, "good": ["drain", "rubber_wet"], "ends": [], "yes": "The runway's dry, for now.", "no": "They've swept it. It's as slippery as before."},
	"salt": {"label": "Spread de-icer", "go": "The de-icer truck goes out between two landings.", "s": 150.0, "good": ["frost"], "ends": ["frost"], "yes": "The ice is letting go. You can hear it crack.", "no": "It's all wet with de-icer now, and no better."},
}

# ------------------------------------------------------------------ questions about the data
## The sign this kind of incident would show, "" when it says at once what it is.
static func sign_of(kind: String) -> String:
	for s in SIGN: if SIGN[s].causes.has(SAME.get(kind, kind)): return s
	return ""
static func kind(cause: String) -> Dictionary: return BossKinds.K[cause] if BossKinds.K.has(cause) else MORE.get(cause, {})
## Can this reading go with this cause? Early a needle that stands well proves nothing, one that does not proves something at once.
static func fits(sign: String, cause: String, gauge: String, band: String, age := 1e9) -> bool:
	var l: PackedStringArray = String(FITS[sign][cause].get(gauge, band)).split(" "); return band in l or age < SETTLE and band in ["ok", "same", "both", "moves"]

# ------------------------------------------------------------------ the needles
## {id, name, value, unit, band, text}. ref: {pair, end, desk} of the incident
static func read(b: BossBrain, gauge: String, ref := {}) -> Dictionary:
	var v := 0.0; var s := "ok"; var d: Building = b.w.bld; var k: TowerWorks = b.w.works; var f: AirportField = b.w.f; var st: Startup = k.st if k != null else null; var e: String = ref.get("end", ""); if e == "": e = b.w.landing()
	match gauge:
		"water_flow": v = k.water.flow * 100.0; s = "blank" if not k.water.power() else ("none" if v < 5.0 else ("shakes" if k.water.air > 0.3 else ("low" if v < 72.0 else "ok")))
		"water_bar": v = k.water.bar; s = "blank" if not k.water.power() else ("none" if v < 0.7 else ("falls" if v < 1.9 else "ok"))
		"water_c": v = k.water.supply; s = "blank" if not k.water.power() else ("warm" if v > 9.0 else "ok")
		"aerial_turns", "radar_power":
			var head: bool = f != null and f.faults.has("radar"); if st != null: v = st.rpm if gauge == "aerial_turns" else st.kv / Startup.KV * 100.0
			if head: v = 0.0
			s = "blank" if not d.links.radar else ("none" if v < 1.0 else (("slow" if gauge == "aerial_turns" else "weak") if v < (Startup.RPM * 0.88 if gauge == "aerial_turns" else 60.0) else "ok"))
		"town_lines": v = float(k.power.volts("A") > 1.0) + float(k.power.volts("B") > 1.0); s = ["none", "one", "both"][int(v)]
		"airfield_volts": s = "ok" if f == null or f.has_power() else "none"; v = 400.0 if s == "ok" else 0.0
		"transformer_c": v = k.power.oil; s = "hot" if v > 85.0 else "ok"
		"radio_out", "radio_back":
			var stuck: Array = k.radio.stuck.keys().filter(func(p): return k.radio.stuck[p]); var dead: bool = d.faults.has("radio_main") or not d.live("radio_main")
			v = (50.0 if not stuck.is_empty() else 25.0) if gauge == "radio_out" else k.radio.returned()
			s = "blank" if not d.links.radio else ("none" if dead else (("always" if not stuck.is_empty() else "ok") if gauge == "radio_out" else ("high" if v > 20.0 else "ok"))); if s == "none": v = 0.0
		"wind_moves": v = f.wind[e].kt; s = "still" if f.faults.has("wind_" + e) else "moves"
		"wind_next": v = _apart(f, e); s = "other" if v > 9.0 else "same"
		"ground_c": v = 99.0; for q in f.surface[_pair(b, ref)]: v = minf(v, q.temp); s = "cold" if v < 0.0 or f.surface[_pair(b, ref)].any(func(q): return q.ice > 0.1) else "ok"
		"water_mm": for q in f.surface[_pair(b, ref)]: v = maxf(v, q.water); s = "deep" if v > 3.0 else ("wet" if v > 0.1 else "dry")
	var n: Array = NEEDLE[gauge]; var t: String = n[2][s]; return {"id": gauge, "name": n[0], "value": v, "unit": n[1], "band": s, "text": t % ([v] if ".1f" in t else [roundi(v)]) if "%" in t else t}
static func _pair(b: BossBrain, ref: Dictionary) -> String: var p: String = ref.get("pair", ""); return p if p != "" else b.w.pair_of(b.w.landing())
## How far, in knots, the other masts are from this one
static func _apart(f: AirportField, e: String) -> float:
	var at := func(x: String) -> Vector2: var a := deg_to_rad(f.wind[x].dir); return Vector2(sin(a), cos(a)) * f.wind[x].kt
	var most := 0.0; for x in AirportField.ENDS: if x != e and not f.faults.has("wind_" + x): most = maxf(most, (at.call(x) as Vector2).distance_to(at.call(e)))
	return most

# ------------------------------------------------------------------ switches
## Does it for real. x: what the simulation knows about the incident (i._x)
static func act(b: BossBrain, id: String, ref := {}, _x := {}) -> void:
	var d: Building = b.w.bld; var k: TowerWorks = b.w.works; var f: AirportField = b.w.f; var e: String = ref.get("end", ""); if e == "": e = b.w.landing()
	match id:
		"pump": k.water.set_pick("pump", str(k.water.pumps.other()))
		"chiller": k.water.set_pick("chiller", str(k.water.chillers.other()))
		"bypass": k.water.set_bypass(true)
		"fresh": k.water.set_fresh(true)
		"unit": d.set_breaker("cooling", true); d.set_knob("cooling_on", true); d.fix_part("cooling")
		"motor": k.radar.pick("motor", str(k.radar.motors.other()))
		"heat": k.radar.set_heat("ON")
		"restart": for s in ["radar_a", "radar_b"]: d.restart_server(s)
		"link": k.fibre.set_backup("radar")
		"radio_link": k.fibre.set_backup("radio")
		"line": k.power.set_pick("B" if k.power.now == "A" else "A")
		"grid": f.set_grid("south" if f.grid == "north" else "north")
		"key": for p in k.radio.stuck: if k.radio.stuck[p]: k.radio.stop_sending(p)
		"aerial": k.radio.other_aerial()
		"shake": f.fix_part("wind_" + e)
		"sweep": for q in f.surface[_pair(b, ref)]: q.water = 0.0; q.snow = 0.0; q.slush = 0.0
		"salt": for q in f.surface[_pair(b, ref)]: q.ice = minf(q.ice, 0.02); q.chem = maxf(q.chem, 0.6)
		"help:spares": for s in BossReal.SPARE: d.set_server(s, false)
		"help:lights": for c in ["lights_twy", "lights_als"]: d.set_breaker(c, false)
		"help:spare_radios":
			for p in d.radio_sel: d.set_radio(p, "STANDBY")
			if k.radio.wet() != "" and k.radio.wet() == k.radio.aerial(): k.radio.other_aerial()
		"help:braking": var pr := _pair(b, ref); f.reported[pr].codes = range(3).map(func(i): return mini(f.code(pr, i), 3)); f.reported[pr].t = f.time; f.reported[pr].by = "a pilot"
		"help:spacing", "help:both_winds": pass                   # words to people, no switch: the landing rate does it (fx)

## The causes that are not in boss/kinds.gd yet: make them happen, see whether they are over
static func begin_more(b: BossBrain, cause: String, ref: Dictionary) -> void:
	var f: AirportField = b.w.f; var e: String = ref.get("end", b.w.landing()); var p := _pair(b, ref)
	match cause:
		"wind_shear": f.start_burst(AirportField.end_pos(e) + Vector2(500.0 if e.begins_with("27") else -500.0, 200.0), 34.0, 900.0)
		"rubber_wet": var t: int = AirportField.order(e)[0]; f.surface[p][t].rubber = 0.92; for q in f.surface[p]: q.water = maxf(q.water, 0.8)
static func over_more(b: BossBrain, cause: String, ref: Dictionary) -> bool:
	match cause:
		"wind_shear": return b.w.f.burst.is_empty()
		"rubber_wet": return b.w.f.surface[_pair(b, ref)].all(func(q): return q.rubber < 0.75)
	return true
