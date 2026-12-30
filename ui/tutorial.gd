extends Control
## The guided first shift on Tower. Each step waits for the player to really do the thing; nothing is scripted to happen on a timer.

var steps: Array = []
var i := -1
var t := 0.0                  # seconds in this step
var seen := {}                # facts collected from signals
var _done_t := -1.0
var _yaw := INF; var _turned := 0.0; var _from := Vector3.INF
var card := Rect2()            # where it was last drawn; the hud keeps its own texts out of it

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; theme = UiKit.theme()
	Bus.command_executed.connect(_on_command)
	Bus.player_focus_changed.connect(func(id): if str(id) != "": seen["focus"] = str(id))
	Bus.phase_changed.connect(func(ac, _o, n):
		if n == Aircraft.Phase.CLIMB: seen["airborne"] = ac
		elif n == Aircraft.Phase.LANDING_ROLL: seen["landed"] = ac)

## What the player did. The other desks send planes on as well, so of those only the two count that nobody but Tower gives.
func _on_command(ac: Aircraft, cmd: Dictionary) -> void:
	var k := String(cmd.t)
	if k == "CONTACT":
		if ac.is_arrival and str(cmd.get("pos", "")) == "GND": k = "to_ground"
		elif not ac.is_arrival and str(cmd.get("pos", "")) == "APP": k = "to_approach"
		else: return
	seen[k] = true

func start(_id: String) -> void:
	var P := Aircraft.Phase
	steps = [
		{"title": "Welcome to Halden Tower", "body": "You are on Tower. The two runways are in front of you and they belong to you. Move the mouse to look around.",
			"done": func(): return _turned > 100.0},
		{"title": "Stretch your legs", "body": "Walk with W A S D. The catwalk door is behind you and the radar room is down the stairs, but stay up here for now.",
			"done": func(): return _from != Vector3.INF and Game.player and Game.player.global_position.distance_to(_from) > 2.0},
		{"title": "Read a screen", "body": "Look at the surface radar on the Tower desk and press E to lean in. Yellow is arriving, blue is leaving. Press Esc to lean back.",
			"done": func(): return seen.has("focus")},
		{"title": "Pick a plane", "body": "Someone will call when they are ready. Click a plane out of the window, on a screen, or press F for the most urgent caller.",
			"wait": func(): return _mine().is_empty(), "waiting": "Nobody needs you yet. Watch the final approach to the right, or press ] to speed up time.",
			"done": func(): return Game.selected != null and Game.is_player(Game.selected.controller)},
		{"title": "Give your first landing clearance", "body": "An arrival is on final. Select it, lean in to the command screen on your desk with E, touch \"Cleared to land\", read the words, then press Transmit, the wide key on the metal below. You can only talk to pilots from a desk, so stay close.",
			"wait": func(): return _find(func(a): return a.phase == P.FINAL and not a.cleared_land) == null and not seen.has("LAND"), "waiting": "The next arrival is still with Approach. It will call you about ten miles out.",
			"done": func(): return seen.has("LAND")},
		{"title": "Check the readback", "body": "The pilot repeats what you said. If the runway or a number is wrong, press Correct. This is the most important habit in the job.",
			"done": func(): return t > 9.0},
		{"title": "Watch it land", "body": "Try the binoculars with B and the mouse wheel. A landing plane owns the runway until it has turned off completely.",
			"done": func(): return seen.has("landed")},
		{"title": "Across the south runway", "body": "The arrival leaves the north runway and stops before the south one. When nothing is rolling there, select it and send \"Cross runway\".",
			"wait": func(): return _find(func(a): return a.request == &"CROSS") == null and not seen.has("CROSS"), "waiting": "It is still slowing down and turning off.",
			"done": func(): return seen.has("CROSS")},
		{"title": "Pass it on", "body": "Once it is across, send it to Ground with \"Contact Ground\". Every plane is handed from desk to desk like this.",
			"done": func(): return seen.has("to_ground")},
		{"title": "Now a departure", "body": "Select the plane holding short of the south runway. If the runway is empty and nobody is crossing, clear it for takeoff.",
			"wait": func(): return _find(func(a): return a.phase == P.HOLD_SHORT or a.phase == P.LINED_UP) == null and not seen.has("TAKEOFF"), "waiting": "Ground is still bringing the next departure out to you.",
			"done": func(): return seen.has("TAKEOFF")},
		{"title": "Wheels up", "body": "When it is climbing, hand it over with \"Contact Approach\". Behind a heavy jet, wait two minutes before the next takeoff: the air is still spinning.",
			"done": func(): return seen.has("airborne") and seen.has("to_approach")},
		{"title": "The tower is yours", "body": "Keep going until the shift ends. Press H whenever you want a second opinion, and Esc when you have had enough.",
			"done": func(): return t > 16.0},
	]
	i = 0; t = 0.0
	# the simulation leaves a guided shift empty: parked aircraft and calm traffic, the first landing after about five minutes
	if Sim.traffic != null and Sim.traffic.paused: Sim.traffic._fleet(); Sim.traffic.open_airport()

func _mine() -> Array:
	return Sim.aircraft.filter(func(a): return a.request != &"" and Game.is_player(a.controller))

func _find(f: Callable) -> Aircraft:
	for a in Sim.aircraft:
		if Game.is_player(a.controller) and f.call(a): return a
	return null

func _process(d: float) -> void:
	if i < 0 or i >= steps.size() or Game.state != Game.State.SHIFT: visible = false; return
	visible = true; t += d
	var cam := get_viewport().get_camera_3d()
	if cam:
		var y := cam.global_rotation_degrees.y
		if _yaw != INF: _turned += absf(Units.turn(_yaw, y))
		_yaw = y
	if Game.player and _from == Vector3.INF and i >= 1: _from = Game.player.global_position
	if _done_t >= 0.0:
		_done_t -= d
		if _done_t < 0.0:
			i += 1; t = 0.0
			if i >= steps.size(): Settings.set_v("game/tutorial_done", true); queue_free(); return
	elif t > 1.2 and steps[i].done.call():
		_done_t = 1.1; Bus.ui_sound.emit("confirm")
	queue_redraw()

func _draw() -> void:
	if i < 0 or i >= steps.size(): return
	var s: Dictionary = steps[i]
	var waiting: bool = s.has("wait") and s.wait.call() and _done_t < 0.0
	var body := UiKit.wrap(s.body, 392.0, 17)
	var wait_l := UiKit.wrap(s.waiting, 392.0, 15) if waiting else PackedStringArray()
	var h := 62.0 + body.size() * 24.0 + (wait_l.size() * 21.0 + 10.0 if waiting else 0.0) + 12.0
	var r := Rect2(18, size.y - h - 30.0, 432, h); card = r
	var ok := _done_t >= 0.0
	UiKit.box(self, r, Color(UiKit.BG, 0.92), 5, UiKit.GOOD if ok else UiKit.LINE2, 1)
	for k in steps.size(): # progress ticks along the top edge
		draw_rect(Rect2(r.position.x + 20.0 + k * 33.0, r.position.y + 12.0, 28.0, 3.0), UiKit.GOOD if k < i or (k == i and ok) else (UiKit.ACCENT if k == i else UiKit.LINE))
	UiKit.text(self, r.position + Vector2(20, 45), s.title, 20, UiKit.GOOD if ok else UiKit.TEXT, true)
	var y := r.position.y + 72.0
	for l in body: UiKit.text(self, Vector2(r.position.x + 20, y), l, 17, UiKit.TEXT); y += 24.0
	y += 6.0
	for l in wait_l: UiKit.text(self, Vector2(r.position.x + 20, y), l, 15, UiKit.WARN); y += 21.0
