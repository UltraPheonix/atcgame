class_name SmallTalk
extends Node
## What is said on the one frequency of the small airport, and on its telephones: heard with a voice for everybody, and read at the edge of the picture if the player wants subtitles.

var st: SmallStation
var said: Array = []                     ## the last lines that were played, for tests
var _air: RadioSpeaker
var _still := false
var _who := ""                           ## who was on the telephone last, and when
var _rang := -999.0
var _next: Array = []                    ## [line, key, waits since]
const AIR := {"kind": &"radio", "behind": "air_prop", "behind_db": -27.0, "far": 0.14, "set": {"lo": 310.0, "hi": 2700.0, "presence": 3.0, "box": 2.5, "drive": 0.45}}
const WIRE := {"kind": &"clean", "behind": "", "behind_db": -40.0, "far": 0.0, "set": {"lo": 300.0, "hi": 3300.0, "presence": 2.0, "box": 1.5, "drive": 0.14}}

func _init() -> void: name = "Talk"
func setup(s: SmallStation) -> void: st = s; s.field.spoke.connect(_on_line)
func _ready() -> void: _air = RadioSpeaker.new(); _air.voices = Radio.voices; add_child(_air)

func _on_line(l: Dictionary) -> void:
	var me: bool = l.kind == "you"; var key := ""
	if RadioTalker.can_speak() and (not me or Settings.get_v("audio/controller_voice")): key = _key(l, me)
	var rings: bool = l.kind == "phone" and (str(l.who) != _who or l.t - _rang > 240.0) and not (_who != "" and Game.small != null and is_instance_valid(Game.small.guide)); if l.kind == "phone": _who = str(l.who); _rang = l.t
	_next.append([l, key, 0.0, 2.1 if rings else 0.0, rings]); if _next.size() > 3: _next.pop_front()
func _key(l: Dictionary, me: bool) -> String:
	var v: RadioVoices = Radio.voices; if v == null or not v.enabled: return ""
	var p := RadioCast.player() if me else RadioCast.staff(str(l.who)); var q := RadioSpoken.line(VoiceText.say(l.text), RadioTalker.manner(p, &"phone" if l.kind == "phone" else &"red")); return v.prepare(q.text, v.resolve(q.who), 0)

func _process(d: float) -> void:
	var still: bool = Game.state == Game.State.PAUSED; if still != _still: _still = still; _air.set_paused(still)
	if still: return
	if _next.is_empty() or _air.is_speaking(): return
	var n: Array = _next[0]
	if n[4]: n[4] = false; if Game.small != null: Audio.play_at("phone_ring", Game.small.place.room.phone_at())       # he picks it up after the first ring
	if n[3] > 0.0: n[3] -= d; return
	n[2] += d; var l: Dictionary = n[0]; var key: String = n[1]
	if key != "" and Radio.voices.clip(key).is_empty() and not Radio.voices.has_failed(key) and n[2] < 2.5: return      # its voice is still being made
	_next.pop_front(); said.append(l); if said.size() > 30: said.pop_front()
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null else null
	if hud != null: hud.lines.append({"msg": {"from": "ATC" if l.kind == "you" else "PILOT", "callsign": "You" if l.kind == "you" else l.who, "text": l.text, "player": l.kind == "you"}, "t": 8.0}); hud.lines = hud.lines.slice(-4)
	if key == "" or Radio.voices.has_failed(key) or Radio.voices.clip(key).is_empty(): return
	_air.open(key, 1.0 if l.kind == "you" else float(RadioCast.staff(str(l.who)).get("pitch", 1.0)), 1.2, l.kind == "you", l.kind != "phone", WIRE if l.kind == "phone" else AIR)
