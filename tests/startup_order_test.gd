extends "res://tests/startup_test.gd"
## The cold start by somebody who presses everything first and reads afterwards: many switches at random, then only what the hint says, step by step.
## The hint must always name something that can be done now, and doing it must get the tower open, whatever was touched before and whatever fails on the way.
const PRESSES := 45
const SEEDS := 6
var rnd := RandomNumberGenerator.new()
var log_ := []
var last := ""

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "player", "world", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Game.player = null; s = main.mods.systems; fi = main.mods.field; Bus.toast.connect(func(x, _k): toasts.append(x); last = x)
	for i in 5: await tree.process_frame
	bo = s.boards; s.set_process(false); fi.set_process(false); Game.tower.set_process(false)
	for part in ["words", "tripped_radar", "two_beams", "change_over", "radio_off", "power_fails", "racks", "half_way", "refused"]:
		var was := f.size(); call("_" + part); print("  %-14s %s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was)])
	for n in SEEDS: _everything(n + 1)
	Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame
	return f

func hint() -> Dictionary: return u.status().next
func text() -> String: return str(hint().get("text", ""))

# ------------------------------------------------------------------ somebody who only does what the hint says
## One try at the present step, taken from its words. Returns false when it knows nothing to do.
func obey() -> void:
	var h := hint(); var id: String = h.id; var w: String = h.text; last = ""
	if w.begins_with("Open the door"): s.room.parts["rack_a_door" if "rack A" in w else ("rack_b_door" if "rack B" in w else "board_door")].open(true); return
	if "red Reset" in w: put("radar_reset"); return
	if w.begins_with("Switch beam") and "off" in w: put("beam_on_" + AirportField.OTHER[Startup.landing()], false); return
	match id:
		"isolator": put("isolator")
		"main": put("main_breaker", "on")
		"ups": put("ups_switch")
		"gen": put("gen_key", "RUN"); go(10.0)
		"gen_auto": put("gen_key", "AUTO")
		"breakers":
			for c in s.b.breakers: if s.b.breakers[c] != "on" and Building.CIRCUITS[c][0] in w: _push(c)
		"cooling": put("cool_switch")
		"net": for x in ["net_a", "net_b"]: _start(x)
		"servers": for x in Building.SERVERS: if s.room.controls.has("srv_" + x): _start(x)
		"sets": for x in ["del", "gnd", "twr", "app", "emg"]: put(x + "_on")
		"freq":
			for x in Startup.SETS:
				if u.act[x] == Startup.right_freq(x): continue
				var r: String = Startup.right_freq(x); var l: String = x.to_lower(); put(l + "_mhz", r.get_slice(".", 0).to_int()); put(l + "_khz", r.get_slice(".", 1).to_int()); put(l + "_swap")
		"squelch": put("squelch", 4)
		"tx": put("tx_power", "HIGH")
		"aerial": put("aerial", "MAST" if u.aerial == "ROOF" else "ROOF")
		"check": put("twr_test")
		"sensors": put("sensors")
		"mast": put("wind_sel", Startup.landing())
		"alt": put("alt1_set", Startup.qnh()); put("alt2_set", Startup.qnh())
		"atis": put("atis_rec"); go(3.0)
		"turn": put("radar_turn")
		"warm": put("radar_tx", "WARM"); go(12.0)
		"air": put("radar_tx", "AIR")
		"echo":
			put("radar_gain", 6)
			for i in 10: if u.echo() > 65.0: put("radar_rain", u.rain_filter + 1.0)
		"regs": lights()
		"beam": put("beam_on_" + Startup.landing())
		"monitor": if u.monitor < 80.0 and u.monitor_goal(Startup.landing()) < 80.0 and u.weak_tx.get(Startup.landing(), 0) == u.beam_tx(Startup.landing()): put("beam_tx_" + Startup.landing(), 3 - u.beam_tx(Startup.landing()))
		"ident": put("listen"); go(4.0)
		"clock": put("sync")
		"recorder": put("recorder")
		"lamps": put("lamps")
		"red": put("obstruction")
		"open": put("open")

func _push(c: String) -> void:
	var h := hw("brk_" + c) if s.room.controls.has("brk_" + c) or bo.controls.has("brk_" + c) else null
	if h == null: return
	put("brk_" + c, "on")
func _start(x: String) -> void:
	var st: int = s.b.servers[x].state
	if st == Building.Srv.OFF: put("srv_" + x, true) if not s.b.server_switch[x] else null
	elif st == Building.Srv.FAULT: s.room.controls["srv_" + x].long_press.emit()

func follow(what: String) -> bool:
	var before := ""; var same := 0
	for i in 160:
		if u.is_open: return true
		var h := hint(); var k: String = "%s: %s" % [h.id, h.text]
		same = same + 1 if k == before else 0; before = k
		if same > 14: check(false, "%s: the hint is stuck at \"%s\" (%s), last word: \"%s\"" % [what, h.text, _state(), last]); return false
		obey(); go(4.0)
	check(false, "%s: 160 tries and the tower is not open: %s" % [what, hint()]); return false
func _state() -> String: return "mains %s, isolator %s, main %s, change-over %s, generator %s %s, ESS %s, UPS %s, radar %s %s" % [s.b.mains, u.isolator, s.b.main_breaker, s.b.transfer, s.b.gen_mode, s.b.gen, s.b.board.ESS, s.b.board.UPS, u.radar_tx, u.radar_trip != ""]

func _everything(n: int) -> void:
	fresh({"seed": n}); rnd.seed = 1000 + n; var all: Array = []
	for id in bo.controls: if bo.controls[id] is Hw: all.append(id)
	for id in s.room.controls: if s.room.controls[id] is Hw and not id in ["lift_call"]: all.append(id)
	var done_ := []
	for i in PRESSES:
		var id: String = all[rnd.randi() % all.size()]; var h := hw(id)
		if rnd.randf() < 0.35: h = hw(["transfer", "main_breaker", "ups_switch", "gen_key", "radar_tx", "radar_turn", "beam_on_27R", "beam_on_09L", "sensors", "isolator", "listen", "twr_on", "twr_swap"][rnd.randi() % 13])
		for k in 1 + rnd.randi() % 3: if h.dial(): h.turn(1 if rnd.randf() < 0.5 else -1)
		else: h.use_at(); h.release()
		done_.append(h.name); go(rnd.randf_range(0.0, 3.0))
	var ok := follow("after %d switches at random, day %d" % [PRESSES, n])
	print("  day %d: %s after %d s" % [n, "open" if ok else "NOT OPEN, touched " + ", ".join(done_), int(u.time)])

# ------------------------------------------------------------------ single cases
func _words() -> void:
	fresh(); u.clock_off = 61.0; power(); computers(); toasts.clear(); u.sync_clock(); check(not toasts.any(func(x): return "1 minutes" in x or "1 seconds" in x), "wrong plural: %s" % [toasts])
	u.radio_power("TWR", true); u.warm.TWR = 0.6; check(not "1 seconds" in u.radio_words("TWR"), "wrong plural: " + u.radio_words("TWR"))

func _tripped_radar() -> void:
	fresh(); power(); computers(); radios(); weather(); put("radar_turn"); go(10.0); put("radar_tx", "AIR"); go(1.0); check(u.radar_trip != "", "the cold radar does not trip")
	check("Reset" in text(), "the radar has tripped and the hint says \"%s\"" % text())

func _two_beams() -> void:
	var e := Startup.landing(); fresh(); e = Startup.landing(); var o: String = AirportField.OTHER[e]; power(); computers(); radios(); weather(); radar(); lights()
	put("beam_on_" + o); go(1.0); check(hint().id == "beam", "the step is %s" % hint().id); put("beam_on_" + e); check(not u.beam(e), "both beams"); check(o in text(), "beam %s blocks %s and the hint says \"%s\"" % [o, e, text()]); put("beam_on_" + o, false)
	# the beam of the other runway was touched last
	put("beam_on_" + e); go(1.0); if u.weak_tx.get(e, 0) == 1: put("beam_tx_" + e, 2)
	var third: String = "27L" if e in ["27R", "09L"] else "27R"; go(30.0); put("beam_on_" + third); go(30.0)
	for i in 4: put("listen"); go(5.0)
	check(u.done("ident"), "beam %s was switched on after %s: Listen never plays %s, heard %s" % [third, e, e, u.heard.keys()])
	check(u.done("monitor"), "the monitor watches the wrong beam")

## The buttons of the computers sit behind glass doors, and one that has crashed wants a long press.
func _racks() -> void:
	fresh(); power(); for c in s.b.breakers: _push(c)
	put("cool_switch"); go(3.0); for d in ["rack_a_door", "rack_b_door"]: s.room.parts[d].open(false)
	check(hint().id == "net", "the step is %s" % hint().id); check("door" in text(), "the racks are shut and the hint says \"%s\"" % text()); s.room.parts.rack_a_door.open(true); s.room.parts.rack_b_door.open(true)
	for x in Building.SERVERS: if s.room.controls.has("srv_" + x): _start(x)
	go(70.0); s.b.servers.radar_a.state = Building.Srv.FAULT; go(1.0); check(hint().id != "servers" or "Hold" in text() and "Radar" in text(), "a crashed computer and the hint says \"%s\"" % text())

func _change_over() -> void:
	fresh(); power(); put("transfer", "GEN"); go(400.0); print("    change-over on Generator: ", _state()); check(s.b.board.ESS or "hange-over" in text() or "enerator" in text(), "nothing carries the essential board and the hint says \"%s\"" % text()); var ok := follow("change-over on Generator"); check(ok, "dead end")

func _radio_off() -> void:
	fresh(); power(); computers(); toasts.clear(); put("twr_swap"); check(not toasts.is_empty(), "the swap button of a radio that is off does nothing and says nothing")
	put("twr_on"); go(21.0); put("twr_khz", 300); put("twr_mhz", 118); put("aerial", "MAST" if u.returned() > 20.0 else u.aerial); put("squelch", 4); put("tx_power", "HIGH")
	if u.act.TWR != Startup.right_freq("TWR"): put("twr_swap")
	put("twr_test"); go(0.5); put("twr_on", false); toasts.clear(); go(4.0); check(not said("five by five") and not u.checked.has("TWR"), "a radio that was switched off gets an answer: %s" % [toasts])

func _power_fails() -> void:
	for when in ["power", "computers", "radios", "weather", "radar", "beams"]:
		fresh(); for part in ["power", "computers", "radios", "weather", "radar", "lights", "beams"]:
			call(part); if part == when: break
		s.b.fail_mains(25.0, "town"); go(60.0); put("isolator"); follow("the town fails after the %s" % when)

## Off to the menu in the middle of it, an ordinary shift, and then a dark tower again.
func _half_way() -> void:
	fresh(); power(); put("radar_turn"); put("twr_on"); put("sensors"); go(3.0); Game.to_menu(); go(1.0)
	Game.start_shift({"seed": 4, "hour": 9.0, "events": false}); Sim.running = false; u = s.startup; go(2.0)
	check(u.is_open and not u.quiet() and hint().is_empty(), "an ordinary shift after a start that was left half-way: open %s, next step %s" % [u.is_open, hint()]); check(s.b.board.ESS and s.b.board.UPS and u.radar_ok() and u.radio_on.values().all(func(x): return x), "something is still off in the ordinary shift")
	fresh(); check(not u.is_open and hint().id == "isolator" and not u.turning and not u.radio_on.TWR and not u.sensors, "the second dark tower remembers the first one: %s" % hint())

## The cover of the last switch lifted too early: the reason must be the same step as the hint.
func _refused() -> void:
	fresh(); power(); computers(); radios(); weather(); put("radar_turn"); go(10.0); put("radar_tx", "AIR"); go(1.0); toasts.clear(); u.open_tower(true); check(not u.is_open and toasts.any(func(x): return text() in x), "the hint says \"%s\", the switch says %s" % [text(), toasts])
