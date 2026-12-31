class_name BossEar
extends Node
## How the channels of the boss sound. The four frequencies are played by Radio itself, which gets its levels from here (Radio.mix); every other channel one listens to has its own loudspeaker.
## The channel in front is in the middle and loud, the others are quieter and stand to the left or to the right of it. When something important is said, everybody else steps back; when the boss
## presses his own button, they all do. A hand radio, a car, a telephone, an intercom: each has its own sound (SET).
##   levels() -> {id: {db, side}}      what is heard now and how loud, side -1 0 1; the same numbers with and without sound (tests)

const BACK := -7.5                       ## dB: a channel that is not in front
const DUCK := -11.0                      ## what the others lose while the important one speaks
const MIC := -15.0                       ## and while the boss himself speaks
const ROOM := 4.6                        ## m from the desk within which one hears it as if one sat there
const FAR := 15.0                        ## m: from here on there is nothing
## microphone and line of a channel: [kind, what stands behind the voice, dB of it, how far away 0..1, the set]
const SET := {
	"field": [&"radio", "air_car", -30.5, 0.10, {"lo": 290.0, "hi": 2900.0, "presence": 3.0, "box": 2.0, "drive": 0.42}], "ramp": [&"radio", "air_truck", -28.5, 0.14, {"lo": 310.0, "hi": 2700.0, "presence": 3.5, "box": 2.5, "drive": 0.45}],
	"fire": [&"radio", "air_truck", -27.0, 0.06, {"lo": 290.0, "hi": 3000.0, "presence": 2.5, "box": 2.0, "drive": 0.4}], "tech": [&"radio", "air_yard", -32.0, 0.18, {"lo": 330.0, "hi": 2650.0, "presence": 3.0, "box": 3.0, "drive": 0.43}],
	"security": [&"radio", "", -30.0, 0.12, {"lo": 310.0, "hi": 2800.0, "presence": 3.0, "box": 2.0, "drive": 0.42}], "guard": [&"radio", "air_jet", -33.0, 0.34, {"lo": 270.0, "hi": 2800.0, "presence": 2.5, "drive": 0.42}],
	"center": [&"clean", "", -40.0, 0.0, {"lo": 300.0, "hi": 3300.0, "presence": 2.0, "box": 1.5, "drive": 0.14}], "desks": [&"clean", "", -40.0, 0.0, {"lo": 150.0, "hi": 6500.0, "presence": 1.0, "box": 0.0, "drive": 0.04}],
	"all": [&"clean", "", -40.0, 0.0, {"lo": 260.0, "hi": 4200.0, "presence": 2.0, "box": 5.0, "drive": 0.2}]}

var c: BossChannels
var lanes := {}                          ## id -> RadioSpeaker, made when it is needed for the first time
var near := 1.0                          ## 1 at the desk .. 0 out of hearing
var _slow := 0.0
var _keys := {}                          ## what has been prepared: id + text -> key

func _ready() -> void: process_mode = Node.PROCESS_MODE_PAUSABLE
func _exit_tree() -> void: Radio.mix.clear()

# ------------------------------------------------------------------ the voice of a line
## The key of the clip: everybody has one voice, on the radio, on the telephone and at the desk
static func key_for(who: String, text: String, way: StringName, urgent := false, prio := 1) -> String:
	var v: RadioVoices = Radio.voices; if v == null or not v.enabled: return ""
	var p := RadioCast.player() if who == "boss" else (RadioCast.of_callsign(who) if Sim.find(who) != null else RadioCast.staff(who)); var l := RadioSpoken.line(VoiceText.say(text), RadioTalker.manner(p, way, urgent)); return v.prepare(l.text, v.resolve(l.who), prio)
## Two people can share a speaker: how high this one speaks
static func pitch_of(who: String) -> float: return 1.0 if who == "boss" else float((RadioCast.of_callsign(who) if Sim.find(who) != null else RadioCast.staff(who)).get("pitch", 1.0))
func _way(id: String) -> StringName: return &"phone" if BossChannels.kind(id) == "wire" else (&"room" if id in ["desks", "all"] else &"red")
## A line is on its way: its voice is made now, so that it is there in time
func coming(id: String, who: String, text: String, lvl: int) -> void:
	if not c.hears(id) or not RadioTalker.can_speak(): return
	_keys[id + text] = key_for(who, text, _way(id), lvl >= 2, 1 if id == c.front else 2); if _keys.size() > 200: _keys.clear()
## True while the voice of the next line of this channel is still being made (never longer than a moment)
func late(id: String, text: String) -> bool:
	var k: String = _keys.get(id + text, ""); return k != "" and RadioTalker.can_speak() and Radio.voices.clip(k).is_empty() and not Radio.voices.has_failed(k)
## How long the line really takes, 0 = nobody will hear it
func length(id: String, text: String) -> float: var k: String = _keys.get(id + text, ""); return float(Radio.voices.clip(k).get("length", 0.0)) if k != "" and Radio.voices != null else 0.0
func play(id: String, e: Dictionary) -> void:
	if c.hears(id) and not e.me and not c.away and (id == c.front or e.lvl >= 2): _caption(e)
	if not SET.has(id) or not c.hears(id) or not RadioTalker.can_speak() or e.me and not Settings.get_v("audio/controller_voice"): return
	var k: String = _keys.get(id + e.text, ""); if k == "": k = key_for(e.who, e.text, _way(id), e.lvl >= 2, 0)
	if k == "": return
	var s: Array = SET[id]; var l := _lane(id); var n := levels(); _level(id, n.get(id, {"db": -80.0, "side": 0}))
	l.open(k, pitch_of(e.who), maxf(1.2, (e.until - e.t) / maxf(1.0, Sim.time_scale)), e.me, false, {"kind": s[0], "behind": s[1], "behind_db": s[2], "far": s[3] + (0.12 if e.who.begins_with("engine") else 0.0), "set": s[4]})
## What he hears on a channel can be read like the radio (Settings: radio subtitles). The four frequencies do that themselves
func _caption(e: Dictionary) -> void:
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null and "mods" in Game.main else null; if hud == null: return
	hud.lines.append({"msg": {"from": "PILOT", "callsign": e.name, "text": e.text}, "t": e.until - e.t + 3.0}); hud.lines = hud.lines.slice(-4)
func _lane(id: String) -> RadioSpeaker:
	if not lanes.has(id): var s := RadioSpeaker.new(); s.name = "Channel_" + id; s.voices = Radio.voices; add_child(s); lanes[id] = s
	return lanes[id]

# ------------------------------------------------------------------ how loud
func levels() -> Dictionary:
	var o := {}; var lead := ""; var heard := BossChannels.LIST.keys().filter(func(id: String) -> bool: return c.hears(id))
	for id: String in heard: var e: Dictionary = c.ch[id].cur; if not e.is_empty() and c.b.time < e.until and e.lvl >= 2 and lead != c.front: lead = id
	if lead == "" and heard.has(c.front) and c.speaks(c.front) != "": lead = c.front
	var side := -1; for id: String in heard:
		var db := 40.0 * log(maxf(c.volume(id) if not id in BossChannels.AIR else 7.0, 0.01) / 7.0) / log(10.0); var s := 0          # a frequency has its own volume knob in Radio
		if id != c.front: db += BACK; s = side; side = -side
		if c.mic != "" and id != c.mic: db += MIC
		elif lead != "" and id != lead: db += DUCK
		elif id == lead and id != c.front: db -= BACK * 0.6; s = 0       # the important one comes forward
		o[id] = {"db": maxf(-60.0, db + (0.0 if c.far else linear_to_db(maxf(near, 0.001)))), "side": s}
	return o
func _bus(side: int) -> StringName: return &"RadioRx" if side == 0 else (&"RadioL" if side < 0 else &"RadioR")
func _level(id: String, n: Dictionary) -> void: var l := _lane(id); l.level_db = n.db; l.route(_bus(n.side))
func _process(dt: float) -> void:
	_slow -= dt; if _slow > 0.0 or c == null or c.b == null: return
	_slow = 0.1; near = _near(); c.away = near <= 0.0 and not c.far; var n := levels()
	for p: String in BossChannels.AIR:
		var pos := StringName(p); if n.has(p) and not Game.is_player(pos): Radio.put_mix(pos, n[p].db, _bus(n[p].side))
		else: Radio.mix.erase(pos)
	for id: String in lanes: if n.has(id): _level(id, n[id])
	elif lanes[id].is_speaking(): lanes[id].hush()
	var tape: bool = c.hears("atis") and not c.away; if tape != Radio.atis_playing and (tape or _tape): _tape = tape and Radio.play_atis(); if not tape: Radio.stop_atis()
	if _tape and n.has("atis"): Radio._atis_speaker.level_db = -4.0 + n.atis.db
var _tape := false
## The loudspeakers stand on the boss desk. In the room one hears them faintly, on other floors not at all
func _near() -> float:
	if BossDeskTop.it == null or not is_instance_valid(BossDeskTop.it) or not BossDeskTop.it.is_inside_tree(): return 1.0
	return 1.0 - smoothstep(ROOM, FAR, Audio.listener.distance_to(BossDeskTop.it.global_position))
