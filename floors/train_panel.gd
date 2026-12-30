extends PanelCommon
## The desk in the training room: starts the guided shift or a short exercise, and explains the ten calls everybody needs. Panel "train_desk" (1280 x 800).

const Touch := preload("res://tower/interior/power_screen.gd").Touch
const LESSONS := [
	{"title": "Your first shift", "sub": "Guided, on Tower. Somebody explains every step.", "time": "25 min", "cfg": {"hour": 9.2, "weather": "fair", "traffic": 0.22, "minutes": 25.0, "events": false, "dynamic_weather": false, "tutorial": "tower", "seed": 4107, "scenario": "learn"}},
	{"title": "Landings, one after another", "sub": "Only Tower, good weather, a steady stream.", "time": "15 min", "cfg": {"hour": 10.0, "weather": "fair", "traffic": 0.55, "minutes": 15.0, "events": false, "dynamic_weather": false, "seed": 5201}},
	{"title": "Fog", "sub": "You see nothing. Ground radar and exact words.", "time": "15 min", "cfg": {"hour": 7.0, "weather": "fog", "traffic": 0.4, "minutes": 15.0, "events": false, "dynamic_weather": false, "seed": 5310}},
	{"title": "Rush hour", "sub": "Everybody wants something at the same time.", "time": "20 min", "cfg": {"hour": 17.2, "weather": "fair", "traffic": 1.0, "minutes": 20.0, "events": true, "dynamic_weather": true, "seed": 5422}}]
const CALLS := [["Cleared to land", "The runway is theirs. Say the runway and the wind."], ["Go around", "Climb away and come back. Always allowed, never wrong."], ["Line up and wait", "Onto the runway, but do not roll yet."], ["Cleared for take-off", "Only when the runway is free to its end."], ["Hold short", "Stop before the line. They must repeat it to you."], ["Say again", "You did not understand. Ask, do not guess."]]

var touch := Touch.new()
var picked := 0
var sure := false                       ## a running shift ends: ask once

func build() -> void: rate = 0.5; mouse_exited.connect(func() -> void: touch.leave(); queue_redraw())
func fresh() -> void: sure = false
func _gui_input(e: InputEvent) -> void:
	if touch.input(e): queue_redraw()
	if e is InputEventMouseButton: accept_event()

func start() -> void:
	if not sure and Sim.time > 20.0: sure = true; queue_redraw(); return
	sure = false; var c: Dictionary = LESSONS[picked].cfg.duplicate(true); c.title = LESSONS[picked].title
	if Game.free != null: Game.free.save_now()       # the airport the player leaves for the lesson
	Game.start_shift.call_deferred(c)

func paint() -> void:
	touch.begin(); var y := title_bar("Training", "practise here, nobody is watching") + 20.0
	for i in LESSONS.size():
		var l: Dictionary = LESSONS[i]; var r := Rect2(20, y + i * 118.0, 600, 106); var hot := touch.area(r, func() -> void: picked = i; sure = false, l.title); var on := picked == i
		UiKit.box(self, r, UiKit.ACCENT.darkened(0.76) if on else (UiKit.RAISED2 if hot else CARD), 8, UiKit.ACCENT if on else UiKit.LINE, 2 if on else 1); UiKit.label(self, Rect2(r.position + Vector2(22, 12), Vector2(450, 42)), l.title, 28, UiKit.TEXT, UiKit.LEFT, true)
		UiKit.label(self, Rect2(r.position + Vector2(22, 54), Vector2(560, 36)), l.sub, 20, UiKit.DIM); UiKit.label(self, Rect2(r.end.x - 130, r.position.y + 12, 108, 42), l.time, 20, UiKit.DIM, UiKit.RIGHT)
	var b := Rect2(20, size.y - 178, 600, 90); touch.button(self, b, "End this shift and start?" if sure else "Start", start, {"on": true, "fs": 30, "accent": UiKit.WARN if sure else UiKit.GOOD}); UiKit.label(self, Rect2(20, size.y - 78, 600, 40), "The shift that is running now ends and is not counted." if sure or Sim.time > 20.0 else "It begins at once.", 19, UiKit.WARN if sure else UiKit.DIM, UiKit.CENTER)
	var c := Rect2(644, y, size.x - 664, size.y - y - 20); card(c, "Six calls you need"); var yy := c.position.y + 52.0
	for q in CALLS: UiKit.text(self, Vector2(c.position.x + 20, yy + 26), q[0], 25, UiKit.ACCENT, true); yy = para(Vector2(c.position.x + 20, yy + 36), c.size.x - 40, q[1], 20, UiKit.TEXT, 1.3, 2) + 20.0
