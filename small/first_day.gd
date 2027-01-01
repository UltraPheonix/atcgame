class_name SmallFirstDay
extends Node
## The first day at the small airport: Vera from Bay Center stays on the phone and says what comes next, at the moment it is needed. She never presses anything for you, and she is gone in the evening.

var m: SmallMode
var said: Array = []                     ## which of her sentences were said, for tests
var _steps: Array = []                   ## [when: Callable, what she says]
var _wait := 2.5
func _init() -> void: name = "FirstDay"
func setup(mode: SmallMode) -> void:
	m = mode; var f := m.station.field; f._close_said = true          # the last word of the evening is hers today
	var near := func(w: Array) -> SmallPlane:
		for a in f.planes: if a.said.at >= 0.0 and (w.has(a.want) or w.has(String(a.phase)) and a.want == ""): return a
		return null
	var is_first := func() -> bool: return near.call(["first"]) != null
	_steps = [
		[func() -> bool: return true, "Good morning, Halden. This is Vera at Bay Center. It's your first day, so I'll stay on the phone. Sit down at your desk, please."],
		[func() -> bool: return Game.player.seated != null, "The old screen in front of you is your airfield. Nobody has a radar there. It shows where the pilots say they are."],
		[func() -> bool: return true, "The first one calls in a few minutes. When nobody needs you, click on Wait at the bottom of that screen. Then the time passes until somebody calls."],
		[is_first, "That's your first plane. Click its name on the screen, choose Join the circuit, and press Enter to say it.", true],
		[func() -> bool: return f.planes.any(func(a: SmallPlane) -> bool: return a.phase in [&"join", &"downwind"] and a.want == ""), "Good. Now it flies once around your field. Look out of the window, it passes right in front of you.", true],
		[func() -> bool: return near.call(["land"]) != null, "It wants to land. Look at the runway first. If it's empty, choose Cleared to land.", true],
		[func() -> bool: return f.marks.landings > 0, "Your first landing! That's 54 dollars. You find them in the book on the small desk, by the east window."],
		[func() -> bool: return near.call(["park"]) != null, "It asks where to park. Any free stand will do."],
		[func() -> bool: return f.planes.any(func(a: SmallPlane) -> bool: return a.phase == &"parked"), "That's all there is to it. Later they come two or three at once. Just remember: only one of them on the runway."],
		[func() -> bool: return near.call(["takeoff"]) != null, "This one wants to leave. Is the runway empty, and nobody about to land? Then clear it for take-off."],
		[func() -> bool: return f.t > f.sunset - 900.0, "It's getting dark. Turn the switch for the runway lamps, on the small box on your desk. Without them nobody can land." ],
		[func() -> bool: return f.over() and f.t > 15.0 * 3600.0, "That was the last one. You did well today. Read your letters on the laptop, somebody wants to fly here. And then go to bed, it's right behind you."]]
func _process(d: float) -> void:
	if _steps.is_empty() or m.station == null or Game.state == Game.State.PAUSED: return
	var f := m.station.field; if f.t < f.air_free + 1.0 or not f._queue.is_empty(): _wait = maxf(_wait, 0.6)
	_wait -= d; if _wait > 0.0: return
	# the first three in their order, the others whenever their moment comes; what has been done without her is not explained any more
	if f.marks.landings > 0: _steps = _steps.filter(func(q: Array) -> bool: return q.size() < 3)
	var n := -1; for i in (1 if said.size() < 3 else _steps.size()): if (_steps[i][0] as Callable).call(): n = i; break
	if n < 0: return
	var t: String = _steps.pop_at(n)[1]; if t.begins_with("It's getting dark") and f.lamps: return
	said.append(t); f._say(SmallField.CENTER, t, "phone"); _wait = 1.5
	if not Settings.get_v("game/subtitles"): Bus.toast.emit("Vera: " + t, "info")
