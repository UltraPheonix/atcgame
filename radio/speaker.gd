class_name RadioSpeaker
extends Node
## The loudspeaker of one frequency: speech clip, squelch clicks and noise bed. One transmission at a time.
## It follows Radio's messages in real time and never decides anything; the radio works the same without it.

const MAX_FIT := 1.24            ## fastest a clip may be sped up to fit its slot
const LATE_OK := 0.45            ## a clip that is not ready by this part of the slot is skipped

var voices: RadioVoices
var level_db := 0.0              ## volume of this frequency (the one the player works is loudest)
var by_itself := true            ## ends when its slot is over; false = whoever opened it calls close(), as Radio does
var _voice := AudioStreamPlayer.new()
var _noise := AudioStreamPlayer.new()
var _click := AudioStreamPlayer.new()
var _key := ""
var _pitch := 1.0
var _t := 0.0
var _slot := 0.0
var _on := false
var _own := false
var _tail := 0.0
var _paused := false

func _ready() -> void:
	for p in [_voice, _noise, _click]: add_child(p)
	_noise.stream = Audio.sound("radio_noise"); _noise.bus = _bus(false); _click.bus = _bus(false)

static func _bus(own: bool) -> StringName:
	var b := &"RadioTx" if own else &"RadioRx"
	return b if AudioServer.get_bus_index(b) >= 0 else (&"Radio" if AudioServer.get_bus_index(&"Radio") >= 0 else &"Master")

## Key-down. slot = real seconds the transmission lasts; own = the player's own voice (sidetone, no squelch).
func open(key: String, pitch: float, slot: float, own: bool, blip := true) -> void:
	_voice.stop(); _key = key; _pitch = pitch; _t = 0.0; _slot = slot; _on = true; _own = own; _tail = 0.0
	_play_click("mic_click" if own else "squelch_in")
	if not own:
		_noise.volume_db = level_db - 25.0
		if _noise.stream != null: _noise.play(randf() * 2.0)
	if key == "" and blip: _blip()

func _blip() -> void:
	_voice.stream = Audio.sound("radio_blip"); _voice.bus = _bus(_own); _voice.volume_db = level_db - 9.0; _voice.pitch_scale = 1.0
	if _voice.stream != null: _voice.play()

func close() -> void:
	if not _on: return
	_on = false; _key = ""; _noise.stop(); _tail = 1.1
	_play_click("mic_click" if _own else "squelch_out")

func hush() -> void:
	_on = false; _key = ""; _voice.stop(); _noise.stop(); _click.stop()

func is_speaking() -> bool:
	return _voice.playing and _voice.stream is AudioStreamWAV

func set_paused(p: bool) -> void:
	_paused = p
	for x in [_voice, _noise, _click]: x.stream_paused = p

func _play_click(n: String) -> void:
	_click.stream = Audio.sound(n); _click.volume_db = level_db - 10.0
	if _click.stream != null: _click.play()

func _process(delta: float) -> void:
	if _paused: return                   # the slot stands still with the game
	_t += delta
	if not _on:
		# a clip that started late may finish in the pause before the answer, but is never left hanging
		if _voice.playing:
			_tail -= delta
			if _tail < 0.25: _voice.volume_db -= 90.0 * delta
			if _tail <= 0.0: _voice.stop()
		return
	if by_itself and _t > _slot: close(); return
	if _key == "" or voices == null: return
	var c := voices.clip(_key)
	if not c.is_empty():
		var lead := maxf(0.0, 0.12 - _t)
		if lead > 0.0: return
		var room := maxf(_slot - _t + 0.35, 0.4)
		_voice.stream = c.stream; _voice.bus = _bus(_own)
		_voice.volume_db = level_db + float(c.gain_db) - (3.0 if _own else 0.0)
		_voice.pitch_scale = clampf(float(c.length) / _pitch / room, 1.0, MAX_FIT) * _pitch
		_voice.play(); _key = ""
	elif voices.has_failed(_key) or _t > _slot * LATE_OK + 0.3:
		_key = ""; _blip()
