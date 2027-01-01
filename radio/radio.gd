extends Node
## Autoload `Radio`: one frequency per position, one speaker at a time.
##
## All timing comes from step(dt) in simulated seconds, so shifts play out the same headless, at 4x, or with speech switched off.
## Speech (RadioVoices + RadioSpeaker) only listens to the messages and plays them if it can.
##
## Life of an instruction: transmit() -> waits for a clear channel -> controller speaks -> pilot reacts -> Sim.execute() for each
## command -> pilot reads back what was accepted ("unable ..." for the rest). The channel stays reserved until the readback is over.
##
## Useful to other modules:
##   transmit(pos, ac, cmds, opts)      controller speaks (add {"t": "NEGATIVE"} or call correct(ac) to reject a wrong readback)
##                                      opts.book: the command screen's full sentences, said blank by blank (core/instruction_book.gd). The crew asks
##                                      about what was left out, see pending_question(ac); opts.answer: this is the answer to that question
##   pilot_call(ac, kind, data)         kinds: CLEARANCE PUSH TAXI TAKEOFF CROSS LANDING TAXI_IN CHECKIN HANDOFF GOING_AROUND MAYDAY PAN
##                                      POSITION CLEAR_OF_RUNWAY VECTORS STUCK REJECTED_TAKEOFF MIN_FUEL FIELD_IN_SIGHT TRAFFIC_IN_SIGHT BIRD_STRIKE
##                                      WINDSHEAR RADIO_CHECK, or anything with data.text. data: reason, text, runway, pos, souls, intentions
##   preview(pos, ac, cmds, opts)       exact words the controller will say
##   busy / queue_len / speaking / load_of   what a voice panel needs, by position
##   monitored(pos) / set_monitor(pos, on)   listen in on a position somebody else works; is_audible(pos) = staffed or monitored
##   pending_error(ac) / correct(ac)    a wrong readback waiting to be caught: {key, right, wrong, cmd, wrong_cmd, left}
##   needs_repeat(ac) / repeat_last(ac) the pilot asked "say again"
##   pending_question(ac)               {} or {pos, t, key, keys, cmd, done, text}: the crew asked about a blank; done = they are doing the rest already
##   play_atis() / stop_atis()          the recorded information broadcast
##   out_of_order(pos)                  "" while the desk's radio works, otherwise why not (power, transmitter: systems/building.gd). A dead desk neither
##                                      sends nor hears; calls wait and are made when it is back. on_standby(pos): the thinner spare set is in use
##   set_volume(pos, 0..10)             the knob at the desk, 7 = normal, 0 = silent. set_loudspeaker(pos, on, at): heard from the desk instead of the headset

signal readback_error(ac, info)       ## a pilot has just read something back wrong
signal readback_corrected(ac, info)   ## the controller caught it in time
signal readback_missed(ac, info)      ## nobody did; the aircraft now flies the wrong value
signal question_asked(ac, info)       ## something was left out and the crew wants to know, see pending_question()
signal no_answer(ac, pos)             ## the aircraft is not on this frequency, or its radio is dead
signal monitor_changed(pos, on)

const REQUESTS := [&"CLEARANCE", &"PUSH", &"TAXI", &"TAKEOFF", &"CROSS", &"LANDING", &"TAXI_IN", &"CHECKIN", &"HANDOFF", &"STUCK"]
const URGENT := [&"MAYDAY", &"PAN", &"GOING_AROUND", &"REJECTED_TAKEOFF", &"ABORT"]
const POSITION_KINDS := [&"LANDING", &"CHECKIN", &"POSITION", &"HANDOFF", &"TAXI_IN"]
const SOFT := ["ROGER", "STANDBY", "ASK", "TELL_GEAR", "WIND", "TRAFFIC", "SAY_AGAIN", "RADAR_CONTACT", "NEGATIVE"] ## do not settle a request
const CORRECTION_TIME := 8.0          ## seconds the player has after a wrong readback
## A newer instruction that makes a wrong readback pointless: nobody lands on the wrong runway after "go around".
const REPLACES := {"GO_AROUND": ["LAND", "APPROACH", "HEADING", "ALTITUDE", "SPEED"], "CANCEL_TAKEOFF": ["TAKEOFF"], "HOLD_POSITION": ["TAKEOFF"], "CANCEL_APPROACH": ["APPROACH", "LAND"], "DIRECT": ["HEADING"]}
const LOG_MAX := 500
const HOLD := 1.5                     ## s a call waits for its voice, see _hold
const STAY := 3.0                     ## s somebody may talk longer than his slot
## s until the crew answers, the middle of it: one waits for Tower and Ground with the thumb on the button; on Delivery and Center one writes it down first
const ANSWER_S := {&"TWR": 0.35, &"GND": 0.35, &"APP": 0.52}
const ANSWER_ELSE := 0.73
const ASK_AGAIN := 28.0               ## s before the crew repeats its question

class Channel:
	var pos: StringName
	var queue: Array = []             ## waiting items, see _enqueue
	var cur := {}                     ## message on the air, {} when quiet
	var item := {}                    ## the item it came from
	var left := 0.0                   ## s until the frequency is free again; with a voice it is free when he lets go of the button
	var stay := 0.0                   ## s he may still go on after that
	var reply := {}                   ## pilot answer being prepared; the channel is reserved for it
	var gap := 0.0
	var load := 0.0                   ## share of the last minute or so that was occupied
	var blocked_at := -999.0
	var worked := -999.0              ## when the controller last said something here
	var both := []                    ## clips of the two crews that pressed the button at once
	var speaker: RadioSpeaker
	var dead := ""                    ## why this desk has no radio, "" while it works
	var volume := 7.0                 ## 0..10, the knob at the desk
	var loud := false                 ## loudspeaker on the desk instead of the headset
	var desk := Vector3.ZERO          ## where that loudspeaker is
	var trim := 0.0                   ## dB that knob and distance add

var log: Array = []
var channels := {}
var console := Callable()             ## (pos) -> why nobody hears this desk, "" = fine: frequency, warm-up, aerial (systems/startup)
var monitoring := {}                  ## pos -> bool: positions the player listens to without staffing them
var mix := {}                         ## pos -> {db, bus}: how loud and on which side a frequency is while somebody hears several at once (boss/ear.gd)
var hush_until := {}                  ## pos -> time in `now`: "all stations, stop transmitting". Until then only those in trouble call
var error_rate := 0.04
var now := 0.0                        ## simulated seconds since this shift began; within it, it never goes backwards
var execute := func(ac: Aircraft, cmd: Dictionary) -> Variant: return Sim.execute(ac, cmd)   ## how a pilot acts on a command; tests replace it
var voices: RadioVoices
var atis_playing := false
var _rng := RandomNumberGenerator.new()
var _errors := {}                     ## aircraft id -> pending wrong readback
var _waiting := {}                    ## aircraft id -> request the controller has not dealt with
var _stood := {}                      ## aircraft id -> [request, when it was told to stand by]
var _again := {}                      ## aircraft id -> {cmds, pos, t, n}: pilot asked "say again"
var _contacted := {}                  ## aircraft id -> position it has already called
var _greeted := {}                    ## aircraft id -> position that has already answered it
var _asked := {}                      ## aircraft id -> open question about a blank
var _last_cmds := {}                  ## aircraft id -> {pos, cmds}
var _last_call := {}                  ## aircraft id -> last item the pilot spoke
var _declared := {}                   ## aircraft ids that have declared an emergency on the radio
var _count := {}                      ## aircraft id -> number of transmissions, varies the wording
var _sim_time := 0.0
var _seq := 0
var _seed := -1
var _over := false                    ## the shift has ended; the next call belongs to a new one
var _preview := {"text": "", "t": 0.0}
var _atis_speaker: RadioSpeaker
var _atis_key := ""
var _atis_left := 0.0
var _live := false                    ## speech may be used in this run
var _static: AudioStreamPlayer
var _told_at := -99.0                 ## when the player was last told that the radio is dead

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for p in Airport.POSITIONS:
		var c := Channel.new(); c.pos = p; channels[p] = c
	Bus.aircraft_removed.connect(_on_removed)
	Bus.game_state_changed.connect(_on_state)
	Bus.settings_changed.connect(_on_settings)
	Bus.controller_changed.connect(func(ac, _o, _n): _waiting.erase(ac.id); _again.erase(ac.id); _asked.erase(ac.id))
	var args := OS.get_cmdline_user_args()
	_live = "--voice" in args or (DisplayServer.get_name() != "headless" and not "--no-voice" in args and not Array(args).any(func(a): return a.begins_with("--shot")))
	if "--voice" in args: start_voices(true)

## The airport stands and can be seen (core/main.gd): now the voices may take their share of the computer
func begin() -> void: if _live: start_voices()

## Builds the audible side. Called at start-up; tests call it with force = true to use espeak-ng on Linux.
func start_voices(force := false) -> void:
	if voices != null: return
	voices = RadioVoices.new(); voices.name = "Voices"; add_child(voices)
	voices.enabled = bool(Settings.get_v("audio/voices")); voices.start(force)
	for n in [&"RadioStby", &"RadioSpk", &"RadioL", &"RadioR"]: if AudioServer.get_bus_index(n) < 0: _add_bus(n)      # before the speakers take theirs: a bus can only send to an older one
	for p in channels:
		var s := RadioSpeaker.new(); s.name = "Speaker_" + String(p); s.voices = voices; s.by_itself = false; add_child(s); channels[p].speaker = s
	_atis_speaker = RadioSpeaker.new(); _atis_speaker.name = "Speaker_ATIS"; _atis_speaker.voices = voices; _atis_speaker.by_itself = false; add_child(_atis_speaker)

# ------------------------------------------------------------------ public: talking
## A controller transmission, by the player or an AI controller. opts.boss: the head of the tower speaks on a frequency where somebody else works.
func transmit(pos: StringName, ac: Aircraft, cmds: Array, opts := {}) -> void:
	_sync()
	if ac == null or cmds.is_empty() or not channels.has(pos): return
	var speech := []
	for c in cmds:
		if c.t == "LIGHT": _light_gun(pos, ac, c)
		elif c.t == "NEGATIVE" and _errors.has(ac.id): correct(ac)
		else: speech.append(c)
	if speech.is_empty(): return
	var player := Game.is_player(pos)
	if player:
		channels[pos].dead = out_of_order(pos)
		if channels[pos].dead != "": _dead_air(channels[pos], ac, speech); return
	var fixed := _settle_error(ac, speech) if player else {}
	_again.erase(ac.id)
	var told := []; var full := speech; var q: Dictionary = _asked.get(ac.id, {})
	if not q.is_empty() and speech.any(func(c): return c.t == q.t or c.t in ["GO_AROUND", "HOLD_POSITION", "CANCEL_TAKEOFF"]):
		if q.done and opts.get("answer", false): speech = _short_answer(ac, speech); told.append(q.t)
		_asked.erase(ac.id)
	var book: bool = opts.get("book", false)
	var me: StringName = &"BOSS" if opts.get("boss", false) else pos
	var r := Phraseology.controller(pos, ac, speech, {"first": _greeted.get(ac.id, &"") != me, "book": book, "boss": me == &"BOSS"})
	_greeted[ac.id] = me
	_enqueue(channels[pos], {"type": "ATC", "ac": ac, "cmds": r.cmds, "line": r, "player": player, "boss": opts.get("boss", false), "prio": 0 if opts.get("boss", false) else 1, "wait": 0.0 if player or opts.get("boss", false) else _rng.randf_range(0.2, 0.9), "fixed": fixed, "book": book, "told": told, "full": full})

## One sentence for everybody on a frequency ("all aircraft, hold position"). f is called when it has been said, with the planes that heard it; one of them answers.
func broadcast(pos: StringName, text: String, f := Callable(), boss := false) -> bool:
	_sync(); if not channels.has(pos) or out_of_order(pos) != "": return false
	var line := Phraseology.render(text, null, Phraseology.facility(pos)); line.kind = "ALL"; _seq += 1
	channels[pos].queue.append({"type": "ALL", "ac": null, "line": line, "player": Game.is_player(pos), "boss": boss, "prio": 0, "seq": _seq, "at": now, "wait": 0.0, "f": f})
	_prepare(channels[pos], line.spoken, _voice_for(pos, boss or Game.is_player(pos), null, false), 0); return true

func _say_all(c: Channel, it: Dictionary) -> void: c.item = it; _say(c, it.line, "ATC", null, {"player": it.player, "boss": it.boss})
func _heard_all(c: Channel, it: Dictionary) -> void:
	var l := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.controller == c.pos and a.emergency != "radio" and a.phase != Aircraft.Phase.CRASHED)
	if it.f.is_valid(): it.f.call(l)

## The crew is already doing it and only misses one detail: say just that ("wind 260 at 8, cleared to land").
func _short_answer(ac: Aircraft, cmds: Array) -> Array:
	var q: Dictionary = _asked.get(ac.id, {})
	if q.is_empty() or not q.done: return cmds
	return cmds.map(func(c):
		if c.t != q.t: return c
		var out := {"t": c.t}
		for k in q.keys: if c.has(k): out[k] = c[k]
		if c.t == "TAXI" and out.has("route") and c.has("via"): out.via = c.via
		return out)

## "" while this desk can talk and hear, otherwise one short reason.
func out_of_order(pos: StringName) -> String:
	if Game.building == null: return ""
	var r: Dictionary = Game.building.radio(pos)
	if r.ok and console.is_valid(): return console.call(pos)
	return "" if r.ok else str(r.why)

## Seconds since somebody told this crew to stand by with what it is asking for now.
func stood_by(ac: Aircraft) -> float: return now - _stood[ac.id][1] if _stood.has(ac.id) and _stood[ac.id][0] == ac.request else INF

func on_standby(pos: StringName) -> bool:
	return Game.building != null and Game.building.radio_sel.get(pos, "MAIN") == "STANDBY"

## The button is pressed and nothing goes out.
func _dead_air(c: Channel, ac: Aircraft, cmds: Array) -> void:
	_hiss()
	for cmd in cmds: Bus.command_rejected.emit(ac, cmd, "No answer: " + _low(c.dead))
	if Time.get_ticks_msec() / 1000.0 - _told_at < 3.0: return
	_told_at = Time.get_ticks_msec() / 1000.0
	var spare: bool = not Game.building.radio(c.pos).ok and not on_standby(c.pos) and not c.dead.contains("standby") and Game.building.live("radio_stby") and not Game.building.faults.has("radio_stby")
	Bus.toast.emit("Only static: the %s.%s" % [_low(c.dead), " Switch this desk to the standby radio." if spare else ""], "warn")

static func _low(why: String) -> String: return why.substr(0, 1).to_lower() + why.substr(1)

func _hiss() -> void:
	if not Audio.live or Game.state != Game.State.SHIFT: return
	if _static == null:
		if not ResourceLoader.exists("res://assets/audio/sys_radio_static.wav"): return
		_static = AudioStreamPlayer.new(); _static.stream = load("res://assets/audio/sys_radio_static.wav"); _static.bus = &"Radio"; _static.volume_db = -11.0; add_child(_static)
	_static.play()

## Power or transmitter gone: whatever was on the air stops in the middle of the word.
func _go_dead(c: Channel) -> void:
	if is_audible(c.pos): _hiss()
	if c.cur.is_empty(): return
	var m: Dictionary = c.cur; var it: Dictionary = c.item
	c.cur = {}; c.item = {}; c.left = 0.0
	if c.speaker != null: c.speaker.hush()
	Bus.transmission_ended.emit(m)
	if it.is_empty(): return
	if it.type == "ANSWER" and _errors.has(it.ac.id): _errors[it.ac.id].left = CORRECTION_TIME      # nobody heard the mistake, but it will be flown
	if it.type == "ATC":
		for cmd in it.cmds: Bus.command_rejected.emit(it.ac, cmd, "No answer: " + _low(c.dead))
	elif it.type == "PILOT": it.at = now + _rng.randf_range(1.0, 3.0); c.queue.append(it)      # calls again when there is somebody to hear it

## A call started by the pilot, on the frequency the aircraft is tuned to (or data.pos).
func pilot_call(ac: Aircraft, kind: StringName, data := {}) -> void:
	_sync()
	if ac == null: return
	kind = StringName(kind)
	var pos := StringName(str(data.get("pos", ac.controller)))
	if kind == &"HANDOFF": pos = ac.controller
	if not channels.has(pos) or ac.emergency == "radio": return
	var ch: Channel = channels[pos]
	for q in ch.queue:
		if q.type == "PILOT" and q.ac == ac and q.kind == kind: return
	if kind == &"GOING_AROUND": ch.queue = ch.queue.filter(func(q): return not (q.type == "PILOT" and q.ac == ac)); _waiting.erase(ac.id)
	var w: Dictionary = _waiting.get(ac.id, {}); var rep := 0
	if not w.is_empty() and w.kind == kind and w.pos == pos:
		if now - w.said < 20.0: return
		rep = w.n + 1
	_enqueue(ch, {"type": "PILOT", "ac": ac, "kind": kind, "data": data, "rep": rep, "prio": 0 if kind in URGENT else (2 if kind == &"LANDING" else 3), "wait": _rng.randf_range(0.3, 0.7) if kind in URGENT else _rng.randf_range(0.9, 2.4)})

## The exact words transmit() would send.
func preview(pos: StringName, ac: Aircraft, cmds: Array, opts := {}) -> String:
	if ac == null or cmds.is_empty(): return ""
	if opts.get("answer", false): cmds = _short_answer(ac, cmds)
	var r := Phraseology.controller(pos, ac, cmds.filter(func(c): return c.t != "LIGHT"), {"first": _greeted.get(ac.id, &"") != pos, "book": opts.get("book", false)})
	if r.cmds.is_empty(): return "Signal lamp: " + str(cmds[0].get("signal", "")).replace("_", " ")
	if voices != null and Game.is_player(pos) and r.spoken != _preview.text: _preview = {"text": r.spoken, "t": 0.0, "pos": pos, "ac": ac, "cmds": r.cmds}
	return r.text

func busy(pos: StringName) -> bool:
	return channels.has(pos) and (not channels[pos].cur.is_empty() or not channels[pos].reply.is_empty())

func queue_len(pos: StringName) -> int:
	return channels[pos].queue.size() if channels.has(pos) else 0

## Message on the air right now, {} when the frequency is quiet.
func speaking(pos: StringName) -> Dictionary:
	return channels[pos].cur if channels.has(pos) else {}

## 0..1, how crowded the frequency has been lately.
func load_of(pos: StringName) -> float:
	return channels[pos].load if channels.has(pos) else 0.0

## True while the aircraft or the controller talking to it is on the air or about to answer.
func in_conversation(ac: Aircraft) -> bool:
	for p in channels:
		var c: Channel = channels[p]
		if c.cur.get("ac_id", -1) == ac.id or c.reply.get("ac") == ac: return true
	return false

## Seconds since the oldest unanswered request of this aircraft was made, -1 if there is none.
func waiting_time(ac: Aircraft) -> float:
	return now - _waiting[ac.id].since if _waiting.has(ac.id) else -1.0

func stop_all() -> void:
	now = 0.0      # everything that counts by this clock goes, so it begins again as well: the same shift stays the same, however long the game has been running
	for p in channels:
		var c: Channel = channels[p]; var m: Dictionary = c.cur
		c.dead = ""; c.queue.clear(); c.cur = {}; c.item = {}; c.reply = {}; c.left = 0.0; c.gap = 0.0; c.load = 0.0; c.blocked_at = -999.0; c.worked = -999.0
		if not m.is_empty(): Bus.transmission_ended.emit(m) # nobody may be left showing a lit transmit lamp
		if c.speaker != null: c.speaker.hush()
	for d in [_errors, _waiting, _stood, _again, _asked, _contacted, _greeted, _last_cmds, _last_call, _declared, _count, hush_until]: d.clear()
	log.clear(); _seq = 0; _sim_time = 0.0; _over = false
	_seed = int(Game.config.get("seed", 1)); _rng.seed = hash("radio%d" % _seed)
	if voices != null: voices.drop_waiting()
	stop_atis()

# ------------------------------------------------------------------ public: wrong readbacks, "say again"
## {} or {key, right, wrong, cmd, wrong_cmd, left (s, -1 until the readback is finished)}
func pending_error(ac: Aircraft) -> Dictionary:
	return _errors.get(ac.id, {}) if ac != null else {}

## The controller says "negative" and repeats the right value. False when there was nothing to correct.
func correct(ac: Aircraft) -> bool:
	if ac == null or not _errors.has(ac.id): return false
	var e: Dictionary = _errors[ac.id]
	channels[e.pos].dead = out_of_order(e.pos)
	if channels[e.pos].dead != "": _dead_air(channels[e.pos], ac, [e.cmd]); return true       # said, but nobody heard it
	_errors.erase(ac.id)
	_enqueue(channels[e.pos], {"type": "ATC", "ac": ac, "cmds": [e.cmd], "line": Phraseology.correction(e.pos, ac, e.cmd), "player": true, "prio": 1, "wait": 0.0, "fixed": e})
	readback_corrected.emit(ac, e)
	return true

func needs_repeat(ac: Aircraft) -> bool:
	return ac != null and _again.has(ac.id)

## Sends the last instruction to this aircraft once more.
func repeat_last(ac: Aircraft) -> bool:
	if ac == null or not _last_cmds.has(ac.id): return false
	var l: Dictionary = _last_cmds[ac.id]
	transmit(l.pos, ac, l.cmds.duplicate(true), {"book": l.get("book", false)})
	return true

# ------------------------------------------------------------------ public: blanks that were left open
func pending_question(ac: Aircraft) -> Dictionary:
	return _asked.get(ac.id, {}) if ac != null else {}

## What the crew has to ask about this instruction: {} or {t, key, keys, cmd, done, text}. done = false: they cannot start without it.
func _question(pos: StringName, ac: Aircraft, cmd: Dictionary) -> Dictionary:
	var keys := []; var need: Array = InstructionBook.ESSENTIAL.get(cmd.t, []); var stuck := false; var first := {}
	for i in InstructionBook.check(cmd, ac, pos):
		var w := InstructionBook.question(i)
		if w == "" and not (i.level == "missing" and i.key in need): continue
		var vital: bool = i.key in need or i.key == "freq"
		if first.is_empty() or (vital and not stuck): first = {"key": i.key, "text": w}
		stuck = stuck or vital; keys.append(i.key)
	for k in need: # a blank whose right answer is "nothing" is no question; a missing instruction is
		if not cmd.has(k) and not keys.has(k) and not InstructionBook.slots(cmd, ac, pos).is_empty(): keys.append(k); stuck = true; if first.is_empty(): first = {"key": k, "text": "say that again for {cs}?"}
	if first.is_empty(): return {}
	return {"t": cmd.t, "key": first.key, "keys": keys, "cmd": cmd, "done": not stuck, "text": first.text if first.text != "" else "say that again for {cs}?", "pos": pos, "left": ASK_AGAIN, "n": 0}

func _step_questions(dt: float) -> void:
	for id in _asked.keys():
		var q: Dictionary = _asked[id]; var ac := Phraseology.find_aircraft(id)
		if ac == null or ac.controller != q.pos: _asked.erase(id); continue
		if in_conversation(ac): continue
		q.left -= dt
		if q.left > 0.0: continue
		if q.n >= (1 if q.done else 4): _asked.erase(id); continue      # gives up on a detail, not on an instruction
		q.n += 1; q.left = ASK_AGAIN
		var line := Phraseology.readback(ac, [], {"seed": q.n, "ask": q.text}); var ch: Channel = channels[q.pos]
		pilot_call(ac, &"QUESTION", {"text": "question"})
		for it in ch.queue: if it.type == "PILOT" and it.ac == ac and it.kind == &"QUESTION": it.line = line

# ------------------------------------------------------------------ time
func step(dt: float) -> void:
	_sync(); _sim_time = Sim.time
	now += dt
	for p in channels: _step_channel(channels[p], dt)
	_step_errors(dt); _step_waiting(dt); _step_questions(dt)

## A new shift starts the clock again: everything still in the air belongs to the old one. The log survives until then.
func _sync() -> void:
	if _over or Sim.time < _sim_time - 0.5 or int(Game.config.get("seed", 1)) != _seed: stop_all()

func _step_channel(c: Channel, dt: float) -> void:
	c.load += ((1.0 if not c.cur.is_empty() else 0.0) - c.load) * minf(1.0, dt / 45.0)
	var why := out_of_order(c.pos)
	if why != c.dead:
		var was := c.dead; c.dead = why
		if why != "" and was == "": _go_dead(c)
		elif why == "": c.gap = maxf(c.gap, _rng.randf_range(0.6, 1.4))
	if c.dead != "":
		if not c.reply.is_empty():      # the instruction got through before the radio died: the crew follows it, but nobody hears the answer
			c.reply.delay -= dt
			if c.reply.delay <= 0.0: _answer(c)
		for q in c.queue.duplicate(): if q.type == "PILOT" and q.kind == &"GOING_AROUND" and now - q.at > 30.0: c.queue.erase(q)
		return
	if not c.cur.is_empty():
		c.left -= dt
		if c.speaker != null and c.speaker.is_done(): c.left = 0.0                                   # said, and the button is up: the frequency is free
		elif c.left <= 0.0 and c.stay > 0.0 and c.speaker != null and c.speaker.is_talking(): c.stay -= dt; return      # nobody is cut off in the middle of a word
		if c.left <= 0.0: _finish(c)
		return
	if not c.reply.is_empty():
		c.reply.delay -= dt
		if c.reply.delay <= 0.0 and not _hold(c, c.reply, c.reply.item.get("answer", {}), true, dt): _answer(c)
		return
	if c.gap > 0.0: c.gap -= dt; return
	var it := _next(c)
	if it.is_empty(): return
	if not it.get("player", false) and not it.get("boss", false) and _hold(c, it, it.line, it.type == "PILOT", dt): return
	if it.type == "PILOT" and _maybe_blocked(c, it): return
	c.queue.erase(it)
	if it.type == "ATC": _say_atc(c, it)
	elif it.type == "ALL": _say_all(c, it)
	else: _say_pilot(c, it)

## The voice of this line is still being made: they press the button a moment later instead of holding it in silence. Never more than HOLD seconds.
func _hold(c: Channel, it: Dictionary, line: Dictionary, pilot: bool, dt: float) -> bool:
	if line.is_empty() or c.speaker == null or it.get("held", 0.0) >= HOLD or not _speech_on(c.pos): return false
	var k := _prepare(c, line.spoken, _voice_for(c.pos, false, it.ac, pilot), 0)
	if k == "" or not voices.clip(k).is_empty() or voices.has_failed(k): return false
	it.held = it.get("held", 0.0) + dt; return true

func _enqueue(c: Channel, it: Dictionary) -> void:
	_seq += 1; it.seq = _seq; it.at = now + it.wait; it.built = -999.0
	c.queue.append(it)
	if it.type == "ATC":
		_prepare(c, it.line.spoken, _voice_for(c.pos, it.player or it.get("boss", false), it.ac, false), 0)
		if it.fixed.is_empty(): it.answer = _predict(it); _prepare(c, it.answer.spoken, _voice_for(c.pos, false, it.ac, true), 1)
	else: _build(c, it)

func _next(c: Channel) -> Dictionary:
	var best := {}
	for it in c.queue.duplicate():
		if _stale(c, it): c.queue.erase(it); continue
		if it.at > now or it.type != "ALL" and _talking_elsewhere(it.ac, c): continue
		if it.type == "PILOT" and now < hush_until.get(c.pos, -1.0) and not it.kind in URGENT and it.ac.emergency == "": continue
		if best.is_empty() or it.prio < best.prio or (it.prio == best.prio and it.seq < best.seq): best = it
	return best

## A request that was granted, or a pilot who changed frequency, no longer needs the call.
func _stale(c: Channel, it: Dictionary) -> bool:
	if it.type == "ALL": return false
	var ac: Aircraft = it.ac
	if ac.phase == Aircraft.Phase.CRASHED: return true
	if it.type == "ATC": return false
	if ac.controller != c.pos and (it.kind == &"HANDOFF" or not it.data.has("pos")): return true
	if it.kind in REQUESTS:
		if ac.request == it.kind: it.seen = true
		elif it.get("seen", false): return true
	if now - it.built > 6.0 and it.kind in POSITION_KINDS: _build(c, it)
	return false

func _talking_elsewhere(ac: Aircraft, c: Channel) -> bool:
	for p in channels:
		if p != c.pos and channels[p].cur.get("ac_id", -1) == ac.id: return true
	return false

func _build(c: Channel, it: Dictionary) -> void:
	var ac: Aircraft = it.ac; var w: Dictionary = _waiting.get(ac.id, {})
	if it.kind in REQUESTS and ac.request == it.kind: it.seen = true
	it.line = Phraseology.pilot(ac, it.kind, c.pos, it.data, {"seed": _count.get(ac.id, 0), "repeat": it.rep, "first": _contacted.get(ac.id, &"") != c.pos, "waited": now - w.since if not w.is_empty() else 0.0, "alive": now - c.worked < 60.0, "declared": _declared.has(ac.id)})
	if Life.it != null and it.rep == 0: it.line = Life.it.pilots.dress(ac, it.kind, it.line)      # crews who know you (life/pilots.gd)
	it.built = now
	_prepare(c, it.line.spoken, _voice_for(c.pos, false, ac, true), 1)

# ------------------------------------------------------------------ speaking
func _say(c: Channel, line: Dictionary, from: String, ac: Aircraft, extra := {}) -> Dictionary:
	if from == "ATC" and c.dead == "": c.worked = now
	var m := {"time": Sim.time, "pos": c.pos, "freq": Airport.FREQ.get(c.pos, ""), "from": from, "callsign": ac.callsign if ac != null else "", "ac_id": ac.id if ac != null else -1,
		"text": line.text, "spoken": line.spoken, "dur": Phraseology.duration(line.spoken), "kind": line.kind, "player": false, "error": false, "heard": is_audible(c.pos)}
	m.merge(extra, true)
	if c.dead != "": c.item = {}; return m
	c.cur = m; c.left = air_time(line.spoken) if not extra.has("dur") else m.dur; c.stay = m.dur - c.left + STAY * maxf(Sim.time_scale, 1.0)
	if ac != null: _count[ac.id] = _count.get(ac.id, 0) + 1
	log.append(m)
	if log.size() > LOG_MAX: log = log.slice(log.size() - LOG_MAX + 50)
	Bus.radio_message.emit(m); Bus.transmission_started.emit(m)
	_present(c, m, ac)
	return m

## s the frequency is taken when nobody is heard: as long as people really need for these words, so that a shift runs alike with and without sound.
## (m.dur is a little longer: the time a line may take. The log and the screens use that one.)
static func air_time(spoken: String) -> float: return 0.32 + spoken.split(" ", false).size() / 3.3 + maxi(spoken.count(".") - 1, 0) * 0.25

func _finish(c: Channel) -> void:
	var m: Dictionary = c.cur; var it: Dictionary = c.item
	c.cur = {}; c.item = {}; c.gap = _rng.randf_range(0.25, 0.9)
	if c.speaker != null: c.speaker.close()
	Bus.transmission_ended.emit(m)
	if it.is_empty(): return
	if it.type == "ALL": _heard_all(c, it)
	elif it.type == "ATC":
		var quick: bool = m.kind in ["GO_AROUND", "CANCEL_TAKEOFF", "HOLD_POSITION"]
		c.reply = {"ac": it.ac, "item": it, "delay": _rng.randf_range(0.15, 0.40) if quick else clampf(ANSWER_S.get(c.pos, ANSWER_ELSE) * exp(0.70 * _rng.randfn()), 0.15, 1.6)}
	elif it.type == "PILOT" and it.kind in REQUESTS: _start_waiting(c, it)
	elif it.type == "ANSWER" and _errors.has(it.ac.id) and _errors[it.ac.id].left < 0.0: _errors[it.ac.id].left = CORRECTION_TIME

func _say_atc(c: Channel, it: Dictionary) -> void:
	c.item = it; _last_cmds[it.ac.id] = {"pos": c.pos, "cmds": it.get("full", it.cmds) if not it.get("told", []).is_empty() else it.cmds, "book": it.get("book", false)}      # after a short answer the whole instruction is still the last one
	_say(c, it.line, "ATC", it.ac, {"player": it.player, "boss": it.get("boss", false)})

func _say_pilot(c: Channel, it: Dictionary) -> void:
	var ac: Aircraft = it.ac
	c.item = it; _last_call[ac.id] = it
	if it.kind in [&"MAYDAY", &"PAN"]: _declared[ac.id] = true
	if not it.line.kind in ["GOING_AROUND"]: _contacted[ac.id] = c.pos
	_say(c, it.line, "PILOT", ac, {"repeat": it.rep})

## Two crews press the button at once: both calls are lost and both try again.
func _maybe_blocked(c: Channel, it: Dictionary) -> bool:
	if not Game.is_player(c.pos) or not Settings.get_v("game/readback_errors") or now - c.blocked_at < 150.0 or it.kind in URGENT: return false
	var other := {}
	for q in c.queue:
		if q != it and q.type == "PILOT" and q.at <= now and not q.kind in URGENT and q.ac != it.ac: other = q; break
	if other.is_empty() or _rng.randf() > 0.05 + 0.15 * c.load: return false
	c.blocked_at = now; it.at = now + _rng.randf_range(3.5, 5.0); other.at = now + _rng.randf_range(7.5, 11.0)
	c.both = [it, other].map(func(q): return _prepare(c, q.line.spoken, _voice_for(c.pos, false, q.ac, true), 1))
	_say(c, {"text": "(two aircraft calling at once, unreadable)", "spoken": "blocked", "kind": "BLOCKED"}, "PILOT", null, {"dur": 1.5})
	return true

# ------------------------------------------------------------------ the pilot's answer
func _predict(it: Dictionary) -> Dictionary:
	return Phraseology.readback(it.ac, it.cmds, {"seed": _count.get(it.ac.id, 0)})

func _answer(c: Channel) -> void:
	var ac: Aircraft = c.reply.ac; var it: Dictionary = c.reply.item; c.reply = {}
	if ac.phase == Aircraft.Phase.CRASHED or not Sim.aircraft.has(ac): return
	if ac.controller != c.pos or ac.emergency == "radio":
		no_answer.emit(ac, c.pos)
		for cmd in it.cmds: Bus.command_rejected.emit(ac, cmd, "No answer on this frequency")
		return
	if Phraseology.has_cmd(it.cmds, "SAY_AGAIN") and it.cmds.size() == 1: _repeat_call(c, ac); return
	if c.dead == "" and _wants_say_again(it): _ask_again(c, ac, it); return
	_contacted[ac.id] = c.pos
	var cmds: Array = it.cmds.duplicate(); var err := _roll_error(ac, it) if c.dead == "" else {}
	var line: Dictionary = it.get("answer", {})
	var refused := []; var done := []; var ask := {}
	for cmd in cmds:
		if it.get("told", []).has(cmd.t): continue                       # they were doing it already, this only filled a gap
		if it.get("book", false) and (err.is_empty() or cmd != err.cmd):
			var q := _question(c.pos, ac, cmd)
			if not q.is_empty() and (ask.is_empty() or (ask.done and not q.done)): ask = q
			if not q.is_empty() and not q.done: continue                 # nothing happens until they know
		if not err.is_empty() and cmd == err.cmd: done.append(err.wrong_cmd); continue
		var res: Variant = execute.call(ac, cmd)
		if res is Dictionary and not res.get("ok", true): refused.append({"cmd": cmd, "reason": res.get("reason", "")})
		else: done.append(cmd)
	_after_execute(ac, done)
	if not it.fixed.is_empty(): line = Phraseology.corrected_readback(ac, cmds[0], _count.get(ac.id, 0)) if refused.is_empty() and cmds.size() == 1 else {}
	if not refused.is_empty() and ask.get("done", false): ask = {}
	if not err.is_empty() or not refused.is_empty() or not ask.is_empty() or line.is_empty() or not it.get("told", []).is_empty():
		line = Phraseology.readback(ac, done, {"seed": _count.get(ac.id, 0), "refused": refused, "ask": ask.get("text", "") if c.dead == "" else ""})
	c.item = {"type": "ANSWER", "ac": ac}
	if not err.is_empty(): err.pos = c.pos; err.left = -1.0; _errors[ac.id] = err
	_prepare(c, line.spoken, _voice_for(c.pos, false, ac, true), 0)
	_say(c, line, "PILOT", ac, {"error": not err.is_empty()})
	if not err.is_empty(): readback_error.emit(ac, err)
	if not ask.is_empty(): _asked[ac.id] = ask; question_asked.emit(ac, ask)

func _after_execute(ac: Aircraft, cmds: Array) -> void:
	if Phraseology.has_cmd(cmds, "STANDBY"): _stood[ac.id] = [ac.request, now]
	if not _waiting.has(ac.id): return
	var w: Dictionary = _waiting[ac.id]
	if Phraseology.has_cmd(cmds, "STANDBY"): w.t = _rng.randf_range(100.0, 140.0); w.n = 0; return
	var settled: bool = cmds.any(func(c): return not c.t in SOFT) or (w.kind == &"CHECKIN" and Phraseology.has_cmd(cmds, "RADAR_CONTACT"))
	if settled and ac.request != w.kind: _waiting.erase(ac.id)
	else: w.t = maxf(w.t, _rng.randf_range(40.0, 60.0) if w.kind != &"LANDING" else 14.0)

func _repeat_call(c: Channel, ac: Aircraft) -> void:
	var l: Dictionary = _last_call.get(ac.id, {})
	if l.is_empty(): l = {"line": Phraseology.pilot(ac, &"RADIO_CHECK", c.pos)}
	c.item = {"type": "REPEAT", "ac": ac}
	_say(c, l.line, "PILOT", ac)

func _wants_say_again(it: Dictionary) -> bool:
	if not it.fixed.is_empty() or it.get("tries", 0) > 0 or not it.get("told", []).is_empty(): return false
	if it.cmds.any(func(c): return c.t in ["GO_AROUND", "CANCEL_TAKEOFF", "SAY_AGAIN", "ROGER", "STANDBY"]): return false
	if not it.player: return _rng.randf() < 0.004
	if not _realism(): return false
	var often := 0.12 if it.cmds.size() >= 5 else 0.008
	return _rng.randf() < (Life.it.pilots.ask_again_rate(it.ac, often, it.cmds.size()) if Life.it != null else often)

func _ask_again(c: Channel, ac: Aircraft, it: Dictionary) -> void:
	c.item = {"type": "REPEAT", "ac": ac}
	_say(c, Phraseology.say_again(ac, _count.get(ac.id, 0), it.cmds.size() >= 5), "PILOT", ac)
	if it.player: _again[ac.id] = {"cmds": it.cmds, "pos": c.pos, "t": 16.0, "n": 0}
	else:
		var r: Dictionary = it.duplicate(); r.tries = 1; r.wait = _rng.randf_range(0.8, 1.5); r.prio = 0
		_enqueue(c, r)

func _light_gun(pos: StringName, ac: Aircraft, cmd: Dictionary) -> void:
	var sig := str(cmd.get("signal", "")).replace("_", " ")
	var m := {"time": Sim.time, "pos": pos, "freq": "", "from": "ATC", "callsign": ac.callsign, "ac_id": ac.id, "text": "Signal lamp to %s: %s." % [ac.callsign, sig], "spoken": "", "dur": 0.0, "kind": "LIGHT", "player": Game.is_player(pos), "error": false, "heard": false}
	log.append(m); Bus.radio_message.emit(m)
	execute.call(ac, cmd)

# ------------------------------------------------------------------ wrong readbacks
func _realism() -> bool:
	return bool(Settings.get_v("game/readback_errors")) and str(Game.config.get("tutorial", "")) == ""

func _roll_error(ac: Aircraft, it: Dictionary) -> Dictionary:
	if not it.player or not it.fixed.is_empty() or not _realism() or _errors.has(ac.id): return {}
	for c: Dictionary in it.cmds: if c.t == "CONTACT" and not c.has("freq") and not c.is_read_only(): c.freq = str(Airport.FREQ.get(StringName(str(c.get("pos", ""))), ""))      # the frequency the player has just said, so that it can be misheard
	var leaves := Phraseology.has_cmd(it.cmds, "CONTACT")        # gone to the next frequency: only a wrong frequency can still be put right here
	var can: Array = it.cmds.filter(func(c): return (c.t == "CONTACT" or not leaves) and not _wrong(c, 0).is_empty())
	if Life.it != null: can = Life.it.pilots.likes(ac, can)                                    # everybody has his own favourite mistake
	if can.is_empty() or _rng.randf() >= (Life.it.pilots.slip_rate(ac, error_rate) if Life.it != null else error_rate): return {}
	return _wrong(can[_rng.randi() % can.size()], _rng.randi())

## A mistake a tired crew could make: {key, right, wrong, cmd, wrong_cmd}. {} when the command has nothing that can be misheard.
## Taxi routes, line-ups and crossings are left out: there the aircraft physically cannot follow the wrong runway.
static func _wrong(cmd: Dictionary, r: int) -> Dictionary:
	var key := ""; var v: Variant; var step := [10, -10, 20, -20, 10, -10][r % 6] as int
	match String(cmd.t):
		"HEADING": key = "hdg"; v = float(posmod(roundi(float(cmd.hdg)) + step, 360)); if v == 0.0: v = 360.0
		"ALTITUDE":
			var up := (r & 1) == 0 or float(cmd.ft) <= 2500.0
			key = "ft"; v = cmd.ft + (1000 if up else -1000)
		"SPEED":
			if float(cmd.get("kt", -1)) < 0.0: return {}
			key = "kt"; v = cmd.kt + (step if cmd.kt + step >= 140 else 10)
		"LAND", "APPROACH":
			key = "runway"; var rw := str(cmd.get("runway", ""))
			if rw.length() != 3 or not rw[2] in ["L", "R"]: return {}
			v = rw.substr(0, 2) + ("R" if rw[2] == "L" else "L")
		"TAKEOFF":
			if float(cmd.get("heading", -1)) < 0.0: return {}
			key = "heading"; v = float(posmod(roundi(float(cmd.heading)) + step, 360)); if v == 0.0: v = 360.0
		"CONTACT":                     # two digits the wrong way round, or one misheard
			var fq := str(cmd.get("freq", "")); var dot := fq.find(".")
			if dot < 3 or fq.length() < dot + 2: return {}
			key = "freq"; v = fq.substr(0, dot + 1) + str((int(fq[dot + 1]) + 1 + r % 3) % 10) + fq.substr(dot + 2)
			while Airport.FREQ.values().any(func(q): return str(q) == str(v)): v = fq.substr(0, dot + 1) + str((int(str(v)[dot + 1]) + 1) % 10) + fq.substr(dot + 2)
		"CLEARANCE":
			var sq := str(cmd.get("squawk", ""))
			if sq.length() == 4:
				key = "squawk"
				for i in 3: # swapped digits are the classic mistake
					var k := (r + i) % 3
					if sq[k] != sq[k + 1]: v = sq.substr(0, k) + sq[k + 1] + sq[k] + sq.substr(k + 2); break
				if v == null: v = sq.substr(0, 3) + str((int(sq[3]) + 1) % 8)
			elif cmd.has("alt"): key = "alt"; v = cmd.alt + 1000
	if key == "": return {}
	if cmd[key] is int: v = int(v)
	var w := cmd.duplicate(); w[key] = v
	return {"key": key, "right": cmd[key], "wrong": v, "cmd": cmd, "wrong_cmd": w}

## The player sends a new instruction while a wrong readback is pending: if it addresses the same thing it counts as a correction.
func _settle_error(ac: Aircraft, cmds: Array) -> Dictionary:
	if not _errors.has(ac.id): return {}
	var e: Dictionary = _errors[ac.id]
	for c in cmds:
		if c.t == e.cmd.t:
			_errors.erase(ac.id); readback_corrected.emit(ac, e)
			return e
	if cmds.any(func(c): return e.cmd.t in REPLACES.get(c.t, [])): _errors.erase(ac.id)
	return {}

func _step_errors(dt: float) -> void:
	for id in _errors.keys():
		var e: Dictionary = _errors[id]
		if e.left < 0.0: continue
		e.left -= dt
		if e.left > 0.0: continue
		_errors.erase(id)
		var ac := Phraseology.find_aircraft(id)
		if ac == null: continue
		var fix := Phraseology.corrected_readback(ac, e.cmd, id)
		var res: Variant = execute.call(ac, e.wrong_cmd)
		if res is Dictionary and not res.get("ok", true):
			# the wrong version is impossible to fly, so the crew notices by themselves (and says so here, even if it leaves this frequency now)
			execute.call(ac, e.cmd)
			pilot_call(ac, &"CORRECTION", {"text": "correction", "pos": e.pos})
			for q in channels[e.pos].queue:
				if q.type == "PILOT" and q.ac == ac and q.kind == &"CORRECTION": q.line = fix; _prepare(channels[e.pos], fix.spoken, _voice_for(e.pos, false, ac, true), 1)
		else: readback_missed.emit(ac, e)

# ------------------------------------------------------------------ pilots who are kept waiting
func _start_waiting(c: Channel, it: Dictionary) -> void:
	var ac: Aircraft = it.ac; var w: Dictionary = _waiting.get(ac.id, {})
	var since: float = w.since if not w.is_empty() and w.kind == it.kind else now
	if ac.request != it.kind and it.get("seen", false): return
	var t := _rng.randf_range(30.0, 45.0)
	if it.kind == &"LANDING": t = _rng.randf_range(20.0, 28.0)
	else:
		if it.rep >= 4: t = _rng.randf_range(70.0, 100.0)
		var others := _waiting.values().filter(func(o): return o.pos == c.pos and o.ac != ac).size()
		t *= 1.0 + 0.3 * maxi(0, others - 2) # they can hear that the controller is swamped
	_waiting[ac.id] = {"ac": ac, "kind": it.kind, "pos": c.pos, "t": t, "n": it.rep, "since": since, "said": now, "seen": it.get("seen", false), "data": it.data}

func _step_waiting(dt: float) -> void:
	for id in _waiting.keys():
		var w: Dictionary = _waiting[id]; var ac: Aircraft = w.ac
		if ac.request == w.kind: w.seen = true
		elif w.seen: _waiting.erase(id); continue
		if ac.controller != w.pos: _waiting.erase(id); continue
		w.t -= dt
		if w.t > 0.0 or in_conversation(ac): continue
		if _patient(w): w.t = 8.0; continue
		w.t = 60.0; w.said = -999.0
		pilot_call(ac, w.kind, w.data)
	for id in _again.keys():
		var a: Dictionary = _again[id]; a.t -= dt
		if a.t > 0.0: continue
		a.t = 25.0; a.n += 1
		var ac := Phraseology.find_aircraft(id)
		if ac == null or a.n > 3 or ac.controller != a.pos: _again.erase(id); continue
		pilot_call(ac, &"RADIO_CHECK")

## Crews listen: while the controller is busy with others nobody presses him every half minute, least of all from the second place in the line.
func _patient(w: Dictionary) -> bool:
	if w.kind == &"LANDING" or w.ac.emergency != "" or now - channels[w.pos].worked > 40.0: return false
	var most := 100.0 + 40.0 * mini(w.n, 3)
	if w.kind == &"TAKEOFF" and _waiting.values().any(func(o): return o.kind == w.kind and o.pos == w.pos and o.since < w.since): most += 120.0
	return now - w.said < most

func _on_removed(ac: Aircraft) -> void:
	for p in channels:
		var c: Channel = channels[p]
		c.queue = c.queue.filter(func(q): return q.ac != ac)
		if c.reply.get("ac") == ac: c.reply = {}
		if c.item.get("ac") == ac: c.item = {}         # its last words may finish, but nothing follows from them
	for d in [_errors, _waiting, _stood, _again, _asked, _contacted, _greeted, _last_cmds, _last_call, _declared, _count]: d.erase(ac.id)

# ------------------------------------------------------------------ sound (real time, optional)
## Does the player hear this frequency?
func is_audible(pos: StringName) -> bool:
	return Game.is_player(pos) or monitoring.get(pos, false)

## Is the monitor switch for this position on? (Positions the player staffs are always heard, see is_audible.)
func monitored(pos: StringName) -> bool:
	return monitoring.get(pos, false)

func set_monitor(pos: StringName, on: bool) -> void:
	if monitoring.get(pos, false) == on: return
	monitoring[pos] = on
	if not is_audible(pos) and channels.has(pos) and channels[pos].speaker != null: channels[pos].speaker.hush()
	monitor_changed.emit(pos, on)

func _voice_for(pos: StringName, player: bool, ac: Aircraft, pilot: bool) -> Dictionary:
	if pilot: return RadioSpoken.feel(RadioCast.pilot(ac), ac, load_of(pos), waiting_time(ac))
	return RadioSpoken.feel(RadioCast.player() if player else RadioCast.desk(pos), null, load_of(pos))

func _speech_on(pos: StringName) -> bool:
	return voices != null and voices.ready_to_speak and voices.enabled and is_audible(pos) and Sim.time_scale < 3.0

func _fast() -> float:
	return 1.85 if Sim.time_scale > 1.5 else 1.0

func _spoken_now(s: String) -> String:
	return s if Sim.time_scale < 1.5 else s.replace(", ", " ")

func _prepare(c: Channel, spoken: String, prof: Dictionary, prio: int) -> String:
	if not _speech_on(c.pos): return ""
	var l := RadioSpoken.line(_spoken_now(spoken), prof, _fast() > 1.0)
	return voices.prepare(l.text, voices.resolve(l.who, _fast()), prio)

## The sentence the player is putting together, and what the crew will most likely answer: both are spoken into a drawer already, so that they come
## at once when he presses the button. The next version of the sentence replaces them; what is no longer right is thrown away.
func _foresee(p: Dictionary) -> void:
	if not _speech_on(p.pos): return
	var ac: Aircraft = p.ac; var says := []
	if Settings.get_v("audio/controller_voice"): says.append([p.text, _voice_for(p.pos, true, null, false)])
	if is_instance_valid(ac) and ac.controller == p.pos and ac.emergency != "radio": says.append([_predict(p).spoken, _voice_for(p.pos, false, ac, true)])
	voices.foresee(&"composer", says.map(func(x): var l := RadioSpoken.line(_spoken_now(x[0]), x[1], _fast() > 1.0); return [l.text, voices.resolve(l.who, _fast())]))

func _present(c: Channel, m: Dictionary, ac: Aircraft) -> void:
	if c.speaker == null or not is_audible(c.pos) or Game.state != Game.State.SHIFT: return
	var slot: float = m.dur / maxf(Sim.time_scale, 0.1)
	c.speaker.level_db = (0.0 if c.pos == Game.active_position or mix.has(c.pos) else -8.0) + c.trim
	if m.kind == "BLOCKED": c.speaker.clash(c.both, slot, RadioCast.scene(null)); return
	var own: bool = m.player or m.get("boss", false)
	var prof := _voice_for(c.pos, own, ac, m.from == "PILOT")
	var mute: bool = own and not Settings.get_v("audio/controller_voice")
	var key := "" if mute else _prepare(c, m.spoken, prof, 0)
	var s := RadioCast.scene(ac, m.from != "PILOT"); if RadioSpoken.BUTTON.has(prof.get("mood")): s.button = RadioSpoken.BUTTON[prof.mood]
	c.speaker.open(key, float(prof.pitch), slot, own, not mute, s)

# ------------------------------------------------------------------ the radio box at each desk
func set_volume(pos: StringName, v: float) -> void: if channels.has(pos): channels[pos].volume = clampf(v, 0.0, 10.0)
func set_loudspeaker(pos: StringName, on: bool, at := Vector3.ZERO) -> void: if channels.has(pos): channels[pos].loud = on; channels[pos].desk = at

## dB for the volume knob and, with the loudspeaker, for the way from the desk to the ear.
func trim_db(pos: StringName) -> float:
	var c: Channel = channels[pos]; var db := maxf(-80.0, 40.0 * log(maxf(c.volume, 0.01) / 7.0) / log(10.0))
	if mix.has(pos): db += float(mix[pos].db)
	if c.loud: db -= 2.0 + 14.0 * log(maxf(c.desk.distance_to(Audio.listener), 1.0)) / log(10.0)
	return maxf(db, -80.0)
func put_mix(pos: StringName, db: float, bus := &"RadioRx") -> void: mix[pos] = {"db": db, "bus": bus}

## Which way a frequency sounds: normal, the spare radio (an older, smaller set: less bass, less treble) or the loudspeaker (small and boxy, in a room).
func _colour(c: Channel) -> void:
	if c.speaker == null: return
	var db := trim_db(c.pos)
	if absf(db - c.trim) > 0.05: c.speaker.level_db += db - c.trim; c.trim = db
	var rx := &"RadioStby" if on_standby(c.pos) else (&"RadioSpk" if c.loud else StringName(mix.get(c.pos, {}).get("bus", &"RadioRx")))
	c.speaker.route(rx)

func _add_bus(n: StringName) -> void:
	var i := AudioServer.bus_count; AudioServer.add_bus(); AudioServer.set_bus_name(i, n); AudioServer.set_bus_send(i, &"RadioRx")
	if n in [&"RadioL", &"RadioR"]:                     # a channel in the background: to one side, and a little duller than the one in front
		var pan := AudioEffectPanner.new(); pan.pan = -0.62 if n == &"RadioL" else 0.62; AudioServer.add_bus_effect(i, pan); var soft := AudioEffectLowPassFilter.new(); soft.cutoff_hz = 2700.0; soft.db = AudioEffectFilter.FILTER_6DB; AudioServer.add_bus_effect(i, soft); return
	var hp := AudioEffectHighPassFilter.new(); hp.cutoff_hz = 720.0 if n == &"RadioStby" else 380.0; hp.db = AudioEffectFilter.FILTER_12DB; hp.resonance = 0.5
	var lp := AudioEffectLowPassFilter.new(); lp.cutoff_hz = 2300.0 if n == &"RadioStby" else 3600.0; lp.db = AudioEffectFilter.FILTER_12DB; lp.resonance = 0.6
	for e in [hp, lp]: AudioServer.add_bus_effect(i, e)
	if n == &"RadioSpk": var r := AudioEffectReverb.new(); r.room_size = 0.22; r.damping = 0.7; r.wet = 0.10; r.dry = 0.95; r.predelay_msec = 12.0; AudioServer.add_bus_effect(i, r)

func _process(delta: float) -> void:
	if voices == null: return
	if Game.building != null: for p in channels: _colour(channels[p])
	# speech for the line in the composer is rendered while the player is still deciding
	if _preview.text != "":
		_preview.t += delta
		if _preview.t > 0.3:
			_foresee(_preview)
			_preview = {"text": "", "t": 0.0}
	if atis_playing:
		var c := voices.clip(_atis_key)
		_atis_left -= delta
		if _atis_left <= 0.0 and not c.is_empty(): _atis_left = c.length + 2.5; _atis_speaker.open(_atis_key, RadioCast.ATIS.pitch, c.length + 0.6, false, false, RadioCast.scene(null, true))
		elif voices.has_failed(_atis_key): stop_atis()

func _on_state(s: int) -> void:
	for p in channels:
		if channels[p].speaker == null: continue
		channels[p].speaker.set_paused(s == Game.State.PAUSED)
		if s == Game.State.MENU or s == Game.State.REPORT: channels[p].speaker.hush()
	if s == Game.State.REPORT: _over = true
	if s != Game.State.SHIFT: stop_atis()

func _on_settings() -> void:
	if voices == null: return
	voices.enabled = bool(Settings.get_v("audio/voices"))
	if not voices.enabled:
		voices.drop_waiting()
		for p in channels: channels[p].speaker.hush()

## Listen to the recorded airport information until stop_atis(). False when this computer cannot speak it.
func play_atis() -> bool:
	if voices == null or not voices.ready_to_speak or not voices.enabled: return false
	var s := str(Sim.atis.get("spoken", ""))
	if s == "": s = Phraseology.atis(str(Sim.atis.get("letter", "A"))).spoken
	var l := RadioSpoken.line(s, RadioCast.desk(&"ATIS")); _atis_key = voices.prepare(l.text, voices.resolve(l.who), 1)
	_atis_speaker.level_db = -4.0; _atis_left = 0.0; atis_playing = _atis_key != ""
	return atis_playing

func stop_atis() -> void:
	atis_playing = false
	if _atis_speaker != null: _atis_speaker.hush()
