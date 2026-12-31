extends "res://panels/radar.gd"
## The air on the map glass of a desk (panels/work.gd): what the radar sees (panels/radar.gd: the turning antenna, the warnings, dragging a new heading out of a plane), drawn larger and with fewer
## lines. A plane is a plane here, its name stands beside it, below it the height, and only for a plane of this desk the speed or where it goes. The planes that another desk talks to are small.

const Answers := preload("res://panels/work_answers.gd")
const Out := preload("res://panels/departures.gd")
const Style := UiKit.Style
const LEFT := 352.0                      ## so much of the map lies under the list

var house: Control
var opt := {"tags": true, "routes": true}      ## the switches of the metal strip
var _ways := []                          ## what the card should not cover: [[Rect2, how bad], ...]

func _init() -> void: inside = true
func _ready() -> void: super(); labels = KitLabels.new(); labels.big = true; tags = labels.tags; map.ahead = 0.0
func home() -> void: map.mid = Vector2(LEFT + (map.size.x - LEFT) * 0.5, map.size.y * 0.5 + 6.0); _set_view(Vector2.ZERO, 10.0 if position_id == &"TWR" else 30.0)
func _wx_params() -> void: super(); (wx_rect.material as ShaderMaterial).set_shader_parameter("centre_nm", to_nm(map.size * 0.5))

# ------------------------------------------------------------------ what the glass asks its map
func spot(a: Aircraft) -> Vector2: return tracks[a.id].px if tracks.has(a.id) and tracks[a.id].get("vis", false) else Vector2.INF
func whole() -> bool: return false
## No radar, no planes: its computers, the cable to it, or the antenna itself (systems/startup).
static func blind() -> bool: var b: Building = Game.building; return b != null and (b.server_for("radar") == "" or not b.links.radar or Startup.it != null and Startup.it.b == b and not Startup.it.radar_ok())
func _seen(ac: Aircraft) -> bool: return not blind() and super(ac)
func ways() -> Array: return _ways
var danger: Dictionary:
	get: return {} if _alarm.is_empty() else {"text": _alarm.text if _alarm.bad else "", "ac": _alert_of}

# ------------------------------------------------------------------ words
func _full(ac: Aircraft) -> bool: return _own(ac) or ac == Game.selected or ac == Game.hovered or _alert_of.has(ac.id)
## Height, then what is not known already: the speed, or where it goes.
func _lines(t: Dictionary) -> Array:
	var ac: Aircraft = t.ac; var ft := UiKit.thousands(snappedi(roundi(t.alt), 100)); var l := "%s ft" % ft
	if absf(t.vs) >= 300.0: l = ("climbs, " if t.vs > 0.0 else "down, ") + ft
	if not _full(ac): return [ac.callsign, ""]
	if PanelCommon.sos(ac): return [ac.callsign, l + "\n" + PanelCommon.trouble(ac)]
	if _alert_of.has(ac.id): return [ac.callsign, l + "\n" + LEVEL[_alert_of[ac.id]].to_lower()]
	for q in _sep: if q.back.ac == ac and q.d < q.req * 1.25: return [ac.callsign, l + "\n%.1f miles behind" % q.d]
	if not ac.is_arrival: var to := Out.fix_of(ac); return [ac.callsign, l + ("\nto " + to if to != "" else "")]
	return [ac.callsign, l if StripLogic.gliding(ac) or ac.cleared_land else l + "\n%d kt" % snappedi(roundi(t.gs), 5)]

func _layout_blocks(dt: float) -> void:
	var box := Rect2(LEFT, 0, map.size.x - LEFT, map.size.y).grow(-6.0); labels.begin(); var slip: Rect2 = house.card_on(self) if house != null else Rect2(); _ways = []; var solid := []
	for id in tracks:
		var t: Dictionary = tracks[id]; var p := _px(t.pos); t.px = p; t.vis = box.has_point(p); if not t.vis: continue
		var ac: Aircraft = t.ac; var sel := ac == Game.selected; var bad := _bad(ac); var hot := ac == Game.hovered; if slip.has_point(p) and not sel and not bad: continue      # it is under the card
		if sel and slip.has_area() or not opt.tags and not (sel or hot or bad): solid.append([Rect2(p, Vector2.ZERO).grow(26.0), 60.0]); continue
		var l := _lines(t); var o := {"on": sel or hot, "far": l[1] == "", "r": _len(ac) * 0.5, "prio": 3.0 if sel or bad else 2.0 if _own(ac) else 1.0, "pref": 0 if t.track > 180.0 else 1, "col2": UiKit.BAD if bad else UiKit.DIM if l[1] == "" else UiKit.WAIT if ac.request != &"" and _own(ac) else UiKit.ac_color(ac)}
		if sel: o.r += 9.0; solid.append([Rect2(p, Vector2.ZERO).grow(o.r), 60.0])      # its ring
		if t.gs > 40.0: o.to = _ahead(t)
		labels.add(id, p, l[0], l[1], UiKit.ac_color(ac), o)
	for q in (house.keeps(self) if house != null else []): solid.append([q, 90.0])
	if slip.has_area(): solid.append([slip.grow(6.0), 90.0])
	var under: Array[Rect2] = []
	for w in map.words: solid.append([w.r, w.w])
	for f in Airport.FIXES: solid.append([Rect2(map.px(Airport.FIXES[f]), Vector2.ZERO).grow(9.0), 5.0])
	for id in Sim.rwy_config.arr: solid.append([map.final_course(id).grow(7.0), 26.0]); _ways.append([map.final_course(id).grow(20.0), 20.0])
	for k in Airport.PAIRS: solid.append([map.runway(k).grow(6.0), 40.0]); _ways.append([map.runway(k).grow(20.0), 30.0])
	labels.view = [map.ctr, map.range_nm]; labels.solve(box, dt, solid, [14.0, 34.0, 60.0, 90.0, 130.0]); blocks = labels.rects
	for id in blocks: under.append(blocks[id].grow(3.0)); under.append(Rect2(tracks[id].px, Vector2.ZERO).grow(16.0))
	if slip.has_area(): under.append(slip)
	map.give_way(under)
func _shown_now() -> int: return hash([super(), Game.hovered, opt, blind(), UiKit.composer().stack if UiKit.composer() != null and UiKit.composer().pos == position_id else []])

# ------------------------------------------------------------------ drawing
func _len(a: Aircraft) -> float: return UiKit.plane_px(a.type, Style.MAP_PLANE_BIG if _full(a) else Style.MAP_PLANE_FAR)
func _ahead(t: Dictionary) -> Vector2: return _px(t.pos + Units.dir(t.track) * t.gs * Units.MS_PER_KT * 60.0)

func _draw_targets() -> void:
	var sel := Game.selected; _draw_spacing()
	if blind(): var y := map.size.y * 0.5 - 90.0; UiKit.label(tl, Rect2(LEFT, y, map.size.x - LEFT, 50), "No picture from the radar", Style.S_NAME, UiKit.BAD, UiKit.CENTER, true); UiKit.label(tl, Rect2(LEFT, y + 50, map.size.x - LEFT, 40), "You can still talk to everybody. Ask the crews how high they are.", Style.S_LIST, UiKit.TEXT, UiKit.CENTER)
	for id in tracks:
		var t: Dictionary = tracks[id]; if not t.get("vis", false): continue
		var ac: Aircraft = t.ac; var p: Vector2 = t.px; var mine := _own(ac); var c := UiKit.BAD if _bad(ac) else UiKit.WAIT if mine and ac.request != &"" else UiKit.ac_color(ac); if not _full(ac) and not _bad(ac): c = Color(c, 0.6)
		var old := []; for i in range(t.hist.size() - 1, maxi(-1, t.hist.size() - 4), -1): old.append(_px(t.hist[i]))
		UiKit.trail(tl, old, c, 1.4); if t.gs > 40.0: tl.draw_line(p, _ahead(t), Color(c, 0.8), 2.0, true)
		UiKit.plane(tl, p, t.hdg, c, _len(ac), ac.type)
		if ac == sel: Style.ring(tl, p, _len(ac) * 0.5)
		elif ac == Game.hovered: tl.draw_arc(p, _len(ac) * 0.5 + 6.0, 0, TAU, 40, UiKit.DIM, 2.0, true)
	labels.draw(tl); _draw_vector(); _draw_ruler()

