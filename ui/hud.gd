extends CanvasLayer
## What floats over the view: crosshair and prompts, callsign tags, status strip, callers waiting, radio subtitles, alerts, toasts, tips.

const SHORT_REQ := {"CLEARANCE": "clearance", "PUSH": "pushback", "TAXI": "taxi", "TAKEOFF": "ready to go", "CROSS": "crossing", "LANDING": "landing", "TAXI_IN": "taxi to stand", "CHECKIN": "checking in", "HANDOFF": "ready to switch", "VECTOR": "needs a heading", "STUCK": "blocked", "MAYDAY": "MAYDAY"}
var view: View
var tutorial: Node
var toasts: Array = []        # {text, kind, t}
var lines: Array = []         # recent radio messages for subtitles {msg, t}
var pops: Array = []          # score pops {text, points, t}
var tip := {}                 # {title, body, t}
var callers: Array = []
var _scan := 0.0

func _ready() -> void:
	layer = 5
	view = View.new(); view.hud = self; view.set_anchors_preset(Control.PRESET_FULL_RECT); view.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(view)
	Bus.toast.connect(toast)
	Bus.radio_message.connect(_on_msg)
	Bus.score_event.connect(func(e): if absf(float(e.get("points", 0))) >= 1.0 and Game.state == Game.State.SHIFT and not Sim.aircraft.any(func(a): return a.emergency != ""): pops.push_front({"text": e.get("text", ""), "points": int(e.get("points", 0)), "t": 5.0}); pops = pops.slice(0, 4))
	Bus.weather_changed.connect(func(_w): if Sim.time > 5.0 and Game.state == Game.State.SHIFT: toast("Weather update: wind %s, visibility %s" % [Sim.wx.wind_text(), _vis()], "info"))
	Bus.shift_started.connect(_on_start)
	Bus.game_state_changed.connect(func(s): visible = s == Game.State.SHIFT)
	visible = Game.state == Game.State.SHIFT

func _on_start(cfg: Dictionary) -> void:
	toasts.clear(); lines.clear(); pops.clear(); tip = {}
	if tutorial: tutorial.queue_free(); tutorial = null
	if cfg.get("tutorial", "") != "" and ResourceLoader.exists("res://ui/tutorial.gd"):
		tutorial = load("res://ui/tutorial.gd").new(); tutorial.name = "Tutorial"; add_child(tutorial); tutorial.start(cfg.tutorial)

func _vis() -> String:
	return "%d miles" % int(Sim.wx.vis_sm) if Sim.wx.vis_sm >= 3.0 else "%.1f miles" % Sim.wx.vis_sm

func toast(text: String, kind := "info") -> void:
	for t in toasts:
		if t.text == text: t.t = 5.0; return
	toasts.push_front({"text": text, "kind": kind, "t": 5.0 if kind != "bad" else 8.0}); toasts = toasts.slice(0, 4)

func _on_msg(m: Dictionary) -> void:
	if Game.state != Game.State.SHIFT or not heard(m.get("pos", &"")): return
	if at_boss_desk() and not (m.get("player", false) or m.get("boss", false)): return      # his Talk screen writes down what is said on the channels: over the glass it would only be in the way
	lines.append({"msg": m, "t": float(m.get("dur", 3.0)) + 5.0}); lines = lines.slice(-4)
static func at_boss_desk() -> bool: var c: Variant = Game.player.get("seated") if Game.player != null else null; return is_instance_valid(c) and c.pos_id == &"BOSS"

## Is the player listening to this position's frequency?
func heard(pos: StringName) -> bool:
	if Game.is_player(pos): return true
	return Radio.has_method("monitored") and Radio.monitored(pos)

func _process(d: float) -> void:
	if not visible: return
	for l in [toasts, lines, pops]:
		for x in l: x.t -= d
	toasts = toasts.filter(func(x): return x.t > 0.0); lines = lines.filter(func(x): return x.t > 0.0); pops = pops.filter(func(x): return x.t > 0.0)
	if not tip.is_empty():
		tip.t -= d
		if tip.t <= 0.0: tip = {}
	_scan -= d
	if _scan <= 0.0:
		_scan = 0.25
		callers = Sim.aircraft.filter(func(a): return a.request != &"" and Game.is_player(a.controller) and a.phase != Aircraft.Phase.CRASHED)
		callers.sort_custom(func(a, b): return a.request_time < b.request_time)
	view.queue_redraw()

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.pressed or e.echo: return
	match e.physical_keycode:
		KEY_F: next_caller()
		KEY_H: ask_supervisor()
		KEY_BRACKETRIGHT: set_speed(Sim.time_scale * 2.0)
		KEY_BRACKETLEFT: set_speed(Sim.time_scale * 0.5)
		_: return
	get_viewport().set_input_as_handled()

func set_speed(s: float) -> void:
	if DayCurve.on(Sim.cfg): toast("In free play time always runs as in real life", "info"); return      # planes and people of an airport that goes on for days keep one pace
	Sim.time_scale = clampf(s, 1.0, 4.0); toast("Time runs at %d×" % int(Sim.time_scale), "info")

## The next one in the order of the desks, most urgent first.
func next_caller() -> void:
	var brain := UiKit.composer()
	if callers.is_empty() and (brain == null or not brain.has_method("next_caller") or brain.next_caller() == null): toast("Nobody is waiting on you", "good"); return
	if brain != null and brain.has_method("select_next"): brain.select_next(); return
	var i := callers.find(Game.selected)
	var ac: Aircraft = callers[(i + 1) % callers.size()]
	Game.set_active_position(ac.controller); Game.select(ac)

## Plain-words advice from the same brain that runs the AI positions.
func ask_supervisor() -> void:
	var s := {}
	if "ai" in Sim and Sim.ai and Sim.ai.has_method("suggest"): s = Sim.ai.suggest(Game.active_position)
	if s.is_empty() or s.get("ac") == null: tip = {"title": "Supervisor", "body": "Nothing pressing at %s. Keep scanning the runway and the final." % Airport.POSITION_NAMES[Game.active_position], "t": 9.0}; return
	var words := ""
	if Radio.has_method("preview") and not s.get("cmds", []).is_empty(): words = Radio.preview(Game.active_position, s.ac, s.cmds)
	tip = {"title": "Supervisor", "body": str(s.get("why", "")), "say": words, "t": 16.0}
	Game.select(s.ac)

class View extends Control:
	var hud: CanvasLayer
	var _blocked := {}       # ac id -> [occluded, recheck time]

	func _process(_d: float) -> void: pass

	func _draw() -> void:
		var p := Game.player
		var cursor: bool = p != null and (p.get("cursor_mode") == true or p.get("bow") == true)
		var focus: bool = p != null and str(p.get("focused_panel_id") if p.get("focused_panel_id") != null else "") != ""
		if not focus: _tags()
		if not cursor and not focus: _dot()
		var helpers: bool = Settings.get_v("game/helpers") and Game.small == null      # the small airport shows its callers on its own computer only
		desk = focus and str(p.get("focused_panel_id")).get_slice("_", 0) in ["command", "talk", "work"]; seat = p != null and p.get("seated") != null
		if helpers:
			if not desk: _status(); _callers()      # the glasses of the desk show the time and the callers themselves
			_alerts()
		_corner = 0.0
		if hud.tutorial != null and is_instance_valid(hud.tutorial) and hud.tutorial.visible and hud.tutorial.card.size.y > 0.0: _corner = size.y - 22.0 - hud.tutorial.card.position.y
		_foot = 0.0; _hint(p, cursor or focus)
		_tip(); _toasts(); _subtitles()
		if Settings.get_v("gfx/show_fps"): UiKit.text(self, Vector2(size.x - 90, size.y - 14), "%d fps" % Engine.get_frames_per_second(), 15, UiKit.DIM, false, true)

	var seat := false        # in a chair the foot of the picture is full of glass and switches: what is said stands at the top, against the sky
	var _head := 0.0         # height taken at the top
	var desk := false        # leaning over the radio screen: nothing may lie on its keys, so messages move into the free space beside it
	func _mid() -> float: return size.x * 0.5 if not desk else maxf(160.0, (size.x - size.y * 0.72) * 0.25)
	var _corner := 0.0       # height taken in the lower left corner: the card of the guided shift, then the supervisor's tip on top of it
	func _room() -> float: return 660.0 if not desk else maxf(240.0, (size.x - size.y * 0.72) * 0.5 - 130.0)

	func _shadow_text(p: Vector2, s: String, sz: int, c: Color, bold := false, mono := false) -> void:
		UiKit.text(self, p + Vector2(1, 1), s, sz, Color(0, 0, 0, 0.75 * c.a), bold, mono); UiKit.text(self, p, s, sz, c, bold, mono)

	func _dot() -> void:
		var c := size * 0.5; draw_circle(c, 3.0, Color(0, 0, 0, 0.35), true, -1.0, true); draw_circle(c, 2.0, Color(1, 1, 1, 0.85), true, -1.0, true)

	var _foot := 0.0         # height taken at the foot of the picture by words for the hands
	## What a key or a click does now: under the dot, above the pointer when it rests on something, else at the foot of the picture (the boss's glass, a chair one has just taken).
	func _hint(p: Node, pointer: bool) -> void:
		var t := str(p.get("prompt_text")) if p != null and p.get("prompt_text") != null else ""
		if t == "": return
		var thing: Variant = p.get("_thing"); var on: bool = pointer and is_instance_valid(thing) and thing is Object
		var glass: bool = p.get("_panel") != null and not is_instance_valid(thing)      # the name of a screen does not stand on the screen
		if glass and not pointer: _foot = 38.0
		var r := hint_rect(size, UiKit.width(t, 17) + 28.0, not pointer and not glass, get_local_mouse_position() if on else Vector2.INF)
		if pointer and not on: _foot = 38.0
		UiKit.box(self, r, Color(UiKit.BG, 0.8), 4, UiKit.LINE2, 1); UiKit.label(self, r, t, 17, UiKit.TEXT, UiKit.CENTER)
	static func hint_rect(s: Vector2, w: float, dot: bool, pointer := Vector2.INF) -> Rect2:
		if dot: return Rect2(s.x * 0.5 - w * 0.5, s.y * 0.5 + 26.0, w, 32)
		if pointer == Vector2.INF: return Rect2(s.x * 0.5 - w * 0.5, s.y - 42.0, w, 32)
		var y := pointer.y - 58.0 if pointer.y > 66.0 else pointer.y + 34.0      # clear of the pointer itself, and of what it points at
		return Rect2(clampf(pointer.x - w * 0.5, 8.0, maxf(8.0, s.x - w - 8.0)), clampf(y, 8.0, s.y - 40.0), w, 32)

	func _tags() -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null: return
		var now := Time.get_ticks_msec()
		var space := cam.get_world_3d().direct_space_state
		var used: Array[Rect2] = []
		var list := Sim.aircraft.duplicate() if Settings.get_v("game/tags") else [Game.selected, Game.hovered].filter(func(a): return a != null)
		if list.size() == 2 and list[0] == list[1]: list.pop_back()
		list.sort_custom(func(a, b): return (a == Game.selected) or (b != Game.selected and a.pos.distance_squared_to(cam.global_position) < b.pos.distance_squared_to(cam.global_position)))
		for ac: Aircraft in list:
			var wp: Vector3 = ac.pos + Vector3(0, ac.perf().height + 3.0, 0)
			var dist := cam.global_position.distance_to(wp)
			var sel := ac == Game.selected or ac == Game.hovered
			if cam.is_position_behind(wp) or (dist > 16000.0 and not sel): continue
			if ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED] and ac.request == &"" and not sel: continue
			if dist > minf(Sim.wx.vis_sm * 1609.0, 30000.0) * 1.15: continue
			var b: Array = _blocked.get(ac.id, [false, 0])
			if now > b[1]:
				var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + (wp - cam.global_position).limit_length(40.0), 1 | 4)
				if Game.player is CollisionObject3D: q.exclude = [Game.player.get_rid()]
				var hit := space.intersect_ray(q)
				b = [not hit.is_empty() and not hit.collider.has_meta("glass"), now + 180 + ac.id % 60]; _blocked[ac.id] = b
			if b[0]: continue
			var sp := cam.unproject_position(wp) * (size / Vector2(get_viewport().get_visible_rect().size))
			if not Rect2(Vector2.ZERO, size).grow(-10).has_point(sp): continue
			var mine := Game.is_player(ac.controller)
			var col := UiKit.ac_color(ac) if mine or sel else Color(UiKit.DIM, 0.85)
			var t := ac.callsign; var t2 := ""
			if sel or ac.request != &"" and mine: t2 = "%s  %s" % [ac.type, hud.SHORT_REQ.get(String(ac.request), ac.phase_name().to_lower()) if mine else UiKit.pos_name(ac.controller)]
			elif ac.is_airborne(): t2 = "%s  %.1f nm" % [ac.type, Units.nm(dist)]
			var w := maxf(UiKit.width(t, 15, true, true), UiKit.width(t2, 13)) + 12.0; var h := 36.0 if t2 != "" else 21.0
			var r := Rect2(sp.x - w * 0.5, sp.y - h - 16, w, h)
			for tries in 6:
				var clash := false
				for u in used:
					if u.intersects(r): r.position.y = u.position.y - h - 3; clash = true; break
				if not clash: break
			used.append(r)
			draw_line(Vector2(sp.x, r.end.y), sp - Vector2(0, 2), Color(col, 0.6), 1.0, true)
			UiKit.box(self, r, Color(UiKit.BG, 0.82 if sel else 0.6), 3, col if sel else Color(col, 0.0), 1 if sel else 0)
			if mine and ac.request != &"" and UiKit.blink(1.2): draw_rect(Rect2(r.position.x, r.position.y, 3, r.size.y), UiKit.WARN)
			UiKit.label(self, Rect2(r.position.x + 6, r.position.y + 1, w - 10, 19), t, 15, col, UiKit.LEFT, true, true)
			if t2 != "": UiKit.label(self, Rect2(r.position.x + 6, r.position.y + 18, w - 10, 17), t2, 13, UiKit.TEXT)

	func _status() -> void:
		var x := 18.0; var y := 16.0
		var wx := Sim.wx
		var items := [[UiKit.clock(), UiKit.TEXT, true], ["Info " + str(Sim.atis.get("letter", "A")), UiKit.WARN if Sim.atis.get("stale", false) else UiKit.DIM, false], ["Wind " + wx.wind_text(), UiKit.DIM, false], ["Land " + ", ".join(Sim.rwy_config.arr), UiKit.ARR, false], ["Depart " + ", ".join(Sim.rwy_config.dep), UiKit.DEP, false]]
		if Sim.time_scale > 1.0: items.append(["%d×" % int(Sim.time_scale), UiKit.ACCENT, true])
		var w := 20.0
		for i in items: w += UiKit.width(i[0], 16, i[2]) + 20.0
		UiKit.box(self, Rect2(x, y, w, 34), Color(UiKit.BG, 0.72), 4)
		var cx := x + 14.0
		for i in items:
			UiKit.text(self, Vector2(cx, y + 23), i[0], 16, i[1], i[2]); cx += UiKit.width(i[0], 16, i[2]) + 20.0
		var py: float = y + 62.0 + hud.callers.slice(0, 6).size() * 30.0 + (26.0 if not hud.callers.is_empty() else 0.0)
		for p in hud.pops:
			var a := clampf(p.t, 0.0, 1.0); var c: Color = UiKit.GOOD if p.points > 0 else UiKit.ALERT
			_shadow_text(Vector2(x + 4, py), "%+d" % p.points if not p.get("money", false) else "%s$%s" % ["+" if p.points >= 0 else "-", UiKit.thousands(absi(p.points))], 16, Color(c, a), true, true); _shadow_text(Vector2(x + (58 if not p.get("money", false) else 78), py), p.text, 15, Color(UiKit.TEXT, a)); py += 23.0

	func _callers() -> void:
		var l: Array = hud.callers.slice(0, 6)
		if l.is_empty(): return
		var y := 64.0
		_shadow_text(Vector2(20, y + 12), "Waiting on you (F)", 14, UiKit.DIM); y += 20.0
		for ac: Aircraft in l:
			var wait: float = Sim.time - ac.request_time
			var c := UiKit.ALERT if wait > 120.0 or ac.emergency != "" else (UiKit.WARN if wait > 60.0 else UiKit.LINE2)
			var r := Rect2(18, y, 300, 27)
			UiKit.box(self, r, Color(UiKit.RAISED2 if ac == Game.selected else UiKit.BG, 0.85 if ac == Game.selected else 0.68), 3)
			draw_rect(Rect2(18, y, 4, 27), c)
			UiKit.label(self, Rect2(30, y, 86, 27), ac.callsign, 15, UiKit.ac_color(ac), UiKit.LEFT, true, true)
			UiKit.label(self, Rect2(118, y, 126, 27), hud.SHORT_REQ.get(String(ac.request), String(ac.request).to_lower()), 15, UiKit.TEXT)
			UiKit.label(self, Rect2(240, y, 70, 27), UiKit.mmss(wait), 14, c if wait > 60.0 else UiKit.DIM, UiKit.RIGHT, false, true)
			y += 30.0

	## In a chair: the last two lines, the newest below, under the messages at the top.
	func _said_above() -> void:
		var y := maxf(_head, 12.0)
		for l: Dictionary in hud.lines.slice(-2):
			var m: Dictionary = l.msg; var a := clampf(l.t, 0.0, 1.0); var who := _who(m); var ls := UiKit.wrap(str(m.get("text", "")), _room(), 17); var ww := 0.0
			for s in ls: ww = maxf(ww, UiKit.width(s, 17))
			var hw := UiKit.width(who, 15, true) + 14.0; var h := ls.size() * 23.0 + 8.0; var x := maxf(8.0, _mid() - (ww + hw + 28.0) * 0.5)
			UiKit.box(self, Rect2(x, y, ww + hw + 28.0, h - 3), Color(UiKit.BG, 0.72 * a), 4); UiKit.text(self, Vector2(x + 12, y + 21), who, 15, _who_col(m, a), true)
			for k in ls.size(): UiKit.text(self, Vector2(x + 14 + hw, y + 21 + k * 23), ls[k], 17, Color(UiKit.TEXT, a))
			y += h
	func _who(m: Dictionary) -> String: return ("You" if m.get("player", false) or m.get("boss", false) else str(Airport.POSITION_NAMES.get(m.get("pos"), "Tower"))) if m.get("from") == "ATC" else str(m.get("callsign", ""))
	func _who_col(m: Dictionary, a: float) -> Color: return Color(UiKit.ACCENT if m.get("player", false) else (UiKit.TEXT if m.get("from") == "ATC" else UiKit.ARR), a)

	func _subtitles() -> void:
		if not Settings.get_v("game/subtitles"): return
		if seat and not desk: _said_above(); return
		var y := size.y - 34.0 - _foot; var left := 8.0
		if _corner > 0.0: # beside the corner, or above it when there is no room beside it
			if desk: y -= _corner
			else: left = 462.0
		for i in range(hud.lines.size() - 1, -1, -1):
			var l: Dictionary = hud.lines[i]; var m: Dictionary = l.msg; var a := clampf(l.t, 0.0, 1.0)
			var who := _who(m)
			var ls := UiKit.wrap(str(m.get("text", "")), _room(), 17)
			var h := ls.size() * 23.0 + 8.0
			var ww := 0.0
			for s in ls: ww = maxf(ww, UiKit.width(s, 17))
			var hw := UiKit.width(who, 15, true) + 14.0
			var x := maxf(left, _mid() - (ww + hw + 28.0) * 0.5)
			y -= h
			UiKit.box(self, Rect2(x, y, ww + hw + 28.0, h - 3), Color(UiKit.BG, 0.78 * a), 4)
			UiKit.text(self, Vector2(x + 12, y + 21), who, 15, _who_col(m, a), true)
			for k in ls.size(): UiKit.text(self, Vector2(x + 14 + hw, y + 21 + k * 23), ls[k], 17, Color(UiKit.TEXT, a))
			y -= 3.0

	func _alerts() -> void:
		var y := 16.0
		var list: Array = Sim.alerts.values()
		for al in list.slice(0, 3):
			var hot: bool = str(al.get("level", "caution")) in ["warning", "alert", "critical"]
			var t := str(al.get("text", al.get("kind", "Alert"))); var w := UiKit.width(t, 19, true) + 60.0
			w = minf(w, _room() + 110.0); var r := Rect2(maxf(8.0, _mid() - w * 0.5), y, w, 38)
			var on := not hot or UiKit.blink(2.0)
			UiKit.box(self, r, Color("5a1512") if hot and on else (Color("2a1210") if hot else Color("33280f")), 4, UiKit.ALERT if hot else UiKit.WARN, 2)
			UiKit.label(self, r, t, 19, Color("ffe9e5") if hot else UiKit.WARN, UiKit.CENTER, true); y += 44.0

	func _toasts() -> void:
		var y := 16.0 + (minf(Sim.alerts.size(), 3) * 44.0 if Settings.get_v("game/helpers") else 0.0)
		for t in hud.toasts:
			var a := clampf(t.t, 0.0, 1.0); var c: Color = {"good": UiKit.GOOD, "warn": UiKit.WARN, "bad": UiKit.ALERT}.get(t.kind, UiKit.ACCENT)
			var ls := UiKit.wrap(t.text, _room() + 70.0, 16); var w := 0.0
			for s in ls: w = maxf(w, UiKit.width(s, 16) + 40.0)
			var r := Rect2(maxf(8.0, _mid() - w * 0.5), y, w, 10.0 + ls.size() * 22.0)
			UiKit.box(self, r, Color(UiKit.BG, 0.82 * a), 4); draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(c, a))
			for k in ls.size(): UiKit.label(self, Rect2(r.position + Vector2(0, 5.0 + k * 22.0), Vector2(w, 22)), ls[k], 16, Color(UiKit.TEXT, a), UiKit.CENTER)
			y += r.size.y + 5.0
		_head = y if y > 16.0 else 12.0

	func _tip() -> void:
		if hud.tip.is_empty(): return
		var tp: Dictionary = hud.tip; var a := clampf(tp.t, 0.0, 1.0)
		var body := UiKit.wrap(tp.body, 380.0, 16); var say := UiKit.wrap(tp.get("say", ""), 380.0, 16)
		var h := 46.0 + body.size() * 22.0 + (say.size() * 22.0 + 12.0 if not say.is_empty() else 0.0)
		var r := Rect2(18, size.y - 30 - h - _corner, 416, h); _corner += h + 8.0
		UiKit.box(self, r, Color(UiKit.BG, 0.9 * a), 5, Color(UiKit.LINE2, a), 1)
		UiKit.text(self, r.position + Vector2(18, 28), tp.title, 15, Color(UiKit.GOOD, a), true)
		var y := r.position.y + 52.0
		for s in body: UiKit.text(self, Vector2(r.position.x + 18, y), s, 16, Color(UiKit.TEXT, a)); y += 22.0
		y += 8.0
		for s in say: UiKit.text(self, Vector2(r.position.x + 18, y), s, 16, Color(UiKit.ACCENT, a)); y += 22.0
