class_name RadioSpeaker
extends Node
## The loudspeaker of one voice on the air: the words, what stands behind them, the radio they go through, and the noise around them.
## One transmission at a time. It follows Radio's messages in real time and never decides anything; the radio works the same without it.
##
## open(key, pitch, slot, own, blip, scene). scene comes from RadioCast.scene() and says how this one sounds, every field may be left out:
##   behind  sound behind the voice ("air_jet", "air_piston", "air_car", ... see audio/sounds.gd), behind_db how much of it (dB, -33 = a jet, 14 to 20 dB under the words)
##   alarm   true: the warning panel chimes in the cockpit
##   far     0 next to the tower .. 1 at the edge of the range: hiss, fading, torn words, a longer noise when the button is released
##   shake   0..1 the voice trembles with the rotor
##   level   dB: not everybody comes in equally loud
##   button  [s before the first word, s after the last one]: the middle of what this one does
##   set     microphone and transmitter, see Audio.tune_way(): lo hi presence box drive
##   kind    &"radio" | &"clean" (another desk of the tower, the recorded airport information: no carrier, no noise)
## Two crews at once: clash([key, key], slot, scene).

const MAX_FIT := 1.03            ## fastest a clip may be sped up to fit its slot; more than this and people squeak. The radio waits for him instead (Radio.STAY)
const LATE_OK := 0.45            ## a clip that is not ready by this part of the slot is skipped
const LEAD := 0.18               ## s between the button and the first word, and between the last word and the button: the middle of what people do,
const RELEASE := 0.14            ## drawn anew for every line. In a rush and in an emergency the scene brings other middles (RadioSpoken.BUTTON)
const LONGER := 3.0              ## s somebody may go on talking after his slot, when nobody closes it for him (by_itself)
const OVERRUN := 0.8             ## s the last words may go on after the radio has closed the message

var voices: RadioVoices
var level_db := 0.0              ## volume of this frequency (the one the player works is loudest)
var by_itself := true            ## ends when its slot is over; false = whoever opened it calls close(), as Radio does
var out: StringName = &""        ## bus of the receiver; "" = RadioRx
var _voice := AudioStreamPlayer.new()
var _noise := AudioStreamPlayer.new()
var _click := AudioStreamPlayer.new()
var _behind := AudioStreamPlayer.new()
var _alarm := AudioStreamPlayer.new()
var _tear := AudioStreamPlayer.new()
var _second: AudioStreamPlayer   ## the other crew when two press the button at once
var _way: StringName = &""       ## bus of this speaker's transmitter
var _key := ""
var _pitch := 1.0
var _t := 0.0
var _slot := 0.0
var _on := false                 ## the button is down
var _up := false                 ## the carrier is in the air
var _own := false
var _tail := 0.0
var _paused := false
var _scene := {}
var _far := 0.0
var _voice_db := 0.0
var _said := -1.0                ## s since the last word, -1 before and during the words
var _words := false              ## the clip has begun (a tone in its place does not count)
var _lead := LEAD
var _release_s := RELEASE
var _phase := 0.0

func _ready() -> void:
	for p in [_voice, _noise, _click, _behind, _alarm, _tear]: add_child(p)
	_noise.stream = Audio.sound("radio_noise"); _tear.stream = Audio.sound("air_crackle"); _alarm.stream = Audio.sound("air_chime")
	_way = Audio.take_way(); route(&"RadioRx")

func _exit_tree() -> void:
	hush()
	if _way != &"": Audio.free_way(_way); _way = &""

## The receiver this frequency comes out of: RadioRx, or the spare set or loudspeaker of the desk.
func route(rx: StringName) -> void:
	if out == rx: return
	out = rx if AudioServer.get_bus_index(rx) >= 0 else &"Radio"
	Audio.send_way(_way, out)
	for p in [_noise, _click, _tear]: p.bus = Audio.set_of(_way)
	for p in [_behind, _alarm]: p.bus = _way

## Key-down. slot = real seconds the transmission lasts; own = the player's own voice (sidetone, no squelch).
func open(key: String, pitch: float, slot: float, own: bool, blip := true, scene := {}) -> void:
	hush()
	_key = key; _pitch = pitch; _t = 0.0; _slot = slot; _on = true; _own = own; _tail = 0.0; _said = -1.0; _words = false; _scene = scene; _far = clampf(float(scene.get("far", 0.12)), 0.0, 1.0)
	var b: Array = scene.get("button", [LEAD, RELEASE]); _lead = clampf(float(b[0]) * exp(randfn(0.0, 0.4)), 0.08, 0.45); _release_s = clampf(float(b[1]) * exp(randfn(0.0, 0.4)), 0.05, 0.35)
	if not own: Audio.tune_way(_way, scene.get("set", {}))
	_loud()
	_up = true; _play_click("mic_click" if own else ("" if _clean() else "air_key"), -10.0 if own else -15.0)
	if not own and not _clean(): _carrier()
	if key == "" and blip: _blip()

func _clean() -> bool: return _scene.get("kind", &"radio") == &"clean"

func _carrier() -> void:
	if _noise.stream != null: _noise.play(randf() * 2.0)
	if _far > 0.45 and _tear.stream != null: _tear.play(randf() * 5.0)
	var b: String = _scene.get("behind", "air_jet")
	if b != "": _behind.stream = Audio.sound(b); if _behind.stream != null: _behind.play(randf() * _behind.stream.get_length() * 0.9)
	if _scene.get("alarm", false) and _alarm.stream != null: _alarm.play(randf() * 3.0)
	_levels()

## Two crews on the button at the same moment: both voices torn to pieces under the tone of their carriers.
func clash(keys: Array, slot: float, scene := {}) -> void:
	var s := scene.duplicate(); s.kind = &"radio"; s.behind = "air_squeal"; s.behind_db = 1.0; s.far = 0.5; s.set = {"lo": 420.0, "hi": 2600.0, "presence": 6.0, "drive": 0.5}
	open(keys[0] if keys.size() > 0 else "", 1.0, slot, false, false, s)
	if _second == null: _second = AudioStreamPlayer.new(); add_child(_second); _second.bus = _way
	var c: Dictionary = voices.clip(keys[1]) if keys.size() > 1 and voices != null else {}
	if not c.is_empty(): _second.stream = c.stream; _second.volume_db = float(c.gain_db) + float(c.get("radio_db", 0.0)); _second.pitch_scale = 1.03; _second.play(0.4)

## How well the voices keep up: lines spoken, lines that were only a short tone because no clip came in time, seconds after the button.
static var tally := {"said": 0, "tone": 0, "wait": 0.0, "worst": 0.0}

func _blip() -> void:
	tally.tone += 1
	_voice.stream = Audio.sound("radio_blip"); _voice.bus = _bus(); _voice.pitch_scale = 1.0; _voice_db = -9.0; _voice.volume_db = _voice_db + (level_db if _own else 0.0)
	if _voice.stream != null: _voice.play()

func _bus() -> StringName:
	if _own: return &"RadioTx" if AudioServer.get_bus_index(&"RadioTx") >= 0 else &"Radio"
	return _way

## The button goes up. Last words that began late may still be said.
func close() -> void:
	if not _on: return
	_on = false; _key = ""; _tail = OVERRUN
	if not _voice.playing: _release()

func _release() -> void:
	if _up and not (_clean() and not _own): _play_click("mic_click" if _own else "air_tail", -10.0 if _own else lerpf(-17.0, -8.0, _far))
	_tail = 0.0; _up = false
	for p in [_noise, _behind, _alarm, _tear, _second]: if p != null: p.stop()

func hush() -> void:
	_on = false; _up = false; _key = ""; _tail = 0.0
	for p in [_voice, _noise, _click, _behind, _alarm, _tear, _second]: if p != null: p.stop()

func is_speaking() -> bool:
	return _voice.playing and _voice.stream is AudioStreamWAV

## For the radio, which keeps the frequency for as long as somebody really talks: his words are still to come or in the air ...
func is_talking() -> bool: return _on and (_key != "" or _words and _voice.playing)
## ... or he has said everything and let go of the button. Never true when only a tone was heard, or nothing.
func is_done() -> bool: return _on and _words and not _up

## Somebody holds the button here, or his last words are still in the air.
func is_on_air() -> bool: return _up or _voice.playing

func set_paused(p: bool) -> void:
	_paused = p
	for x in [_voice, _noise, _click, _behind, _alarm, _tear, _second]: if x != null: x.stream_paused = p

func _play_click(n: String, db: float) -> void:
	if n == "": return
	_click.stream = Audio.sound(n); _click.volume_db = db
	if _click.stream != null: _click.play()

## How loud this frequency is: behind the automatic level, so that the words, the cockpit and the hiss all follow the knob. The own voice has no receiver.
func _loud() -> void: Audio.level_way(_way, level_db + (0.0 if _own else float(_scene.get("level", 0.0))))

## A far transmitter is not steady: the carrier swells and sinks, and the noise comes up where it sinks.
func _levels() -> void:
	var slow := sin(_phase * 5.7) * 0.6 + sin(_phase * 2.3 + 1.0) * 0.4; var fade := (0.4 + 3.4 * _far * _far) * (slow - 0.5) if not _own and not _clean() else 0.0
	if _far > 0.6: fade -= 3.0 * (_far - 0.6) * (1.0 + sin(_phase * 41.0))
	var shake: float = _scene.get("shake", 0.0)
	if shake > 0.0: fade -= 3.5 * shake * (0.5 + 0.5 * sin(_phase * 71.0))
	_loud(); _vol(_voice, _voice_db + fade + (level_db if _own else 0.0))
	_vol(_behind, float(_scene.get("behind_db", -32.0)) + fade); _vol(_alarm, -34.0 + fade)
	_vol(_noise, lerpf(-35.0, -19.0, _far) - fade * 0.6); _vol(_tear, lerpf(-28.0, -15.0, _far))

## Only what can be heard. Every change of a playing sound makes the engine replace a small object that its sound thread may just be reading; on a
## computer that is far too busy that ended the game once in half an hour of dense traffic, so it is not done sixty times a second for nothing.
static func _vol(p: AudioStreamPlayer, db: float) -> void:
	if absf(p.volume_db - db) > 0.4: p.volume_db = db

func _process(delta: float) -> void:
	if _paused: return                   # the slot stands still with the game
	_t += delta; _phase += delta
	if not _on:
		# a clip that started late may finish in the pause before the answer, but is never left hanging
		if _tail > 0.0:
			_tail -= delta
			if _tail < 0.2: _voice_db -= 90.0 * delta
			_levels()
			if _tail <= 0.0 or not _voice.playing: _voice.stop(); _release()
		return
	_levels()
	if by_itself and _slot > 0.0 and _t > _slot and (not is_talking() or _t > _slot + LONGER): close(); return
	if _said >= 0.0:
		_said += delta
		if _said > _release_s and _up: _release()      # said everything: nobody holds the button in silence
	elif _key == "" and _t > _lead + 0.1 and not _voice.playing: _said = 0.0
	if _key == "" or voices == null: return
	var c := voices.clip(_key)
	if not c.is_empty():
		if _t < _lead: return
		var room := maxf(_slot - _t + OVERRUN * 0.4, 0.4)
		_voice.stream = c.stream; _voice.bus = _bus(); _voice_db = float(c.gain_db) + (0.0 if _clean() else float(c.get("radio_db", 0.0))) - (3.0 if _own else 0.0)
		_voice.pitch_scale = clampf(float(c.length) / _pitch / room, 1.0, MAX_FIT) * _pitch
		_levels(); _voice.play(); _key = ""; _words = true; tally.said += 1; tally.wait += _t - _lead; tally.worst = maxf(tally.worst, _t - _lead)
	elif voices.has_failed(_key) or _t > _slot * LATE_OK + 0.3:
		_key = ""; _blip()
