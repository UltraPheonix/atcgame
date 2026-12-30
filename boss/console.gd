class_name BossConsole
extends Node3D
## Everything one can press, turn and push on the desk of the boss: about seventy real controls (systems/hardware) in groups on the sloped metal in front of the chair, in the
## order of the screens above them. The metal itself comes from tools/make_boss_desk.py, the places of the groups from boss/desk_places.gd, what is where on a plate from TABLE
## below. What a control means stands in boss/desk_hand.gd, until the screen it belongs to has a func controls() of its own: then the entry with the same id counts.
## A group that belongs to a screen is that screen's `strip` too, so the keys 1 to 6, Return, E, Q and the wheel work the same controls while one leans into the glass.
## BossDeskTop.it.console is the one that stands; of("incidents") a group, control("incidents", "send") one control, urgent the one that pulses.

const P := preload("res://boss/desk_places.gd")
const INK := HwLook.ENGRAVING
const TITLE := 0.0070                    ## capitals of the names of the groups
const FRAME := 0.0100                    ## from the edge of a plate to the engraved line
const CAP := 0.0074                      ## on the keys
const NAME := 0.0056                     ## under a dial or a switch
const BIG := 1.3                         ## dials here are so much larger than those under a screen: a hand works them, not two fingers

## group: {screen, under: it lies right below that glass, name, main (Return), list (E, Q, wheel while leaning in), c: [[id, kind, x, y, more], ...], lines: [[from, to], ...]}. x, y from the middle of the plate, m; y runs away from the user.
## kind "white": the light key that does what the group is there for; "order": the six large ones; "big": the 60 mm knob; "stick": the joystick; the rest as in core/control_strip.gd
## more: size (keys), text, scale, names, cap. Keys of screens are counted 1 to 6 in this order when they have an n.
const TABLE := {
	"people": {"screen": "boss_people", "under": true, "name": "People", "main": "call", "list": "pick", "c": [
		["pick", "list", -0.1460, 0.0040, {"text": "Pick", "scale": 1.40}], ["page", "turn", -0.0530, 0.0040, {"text": "Show", "names": ["Now", "Trust", "Shifts"], "scale": 1.25}],
		["call", "key", 0.0400, 0.0270, {"text": "Call", "size": Vector2(0.056, 0.040), "n": 1}], ["send", "key", 0.1000, 0.0270, {"text": "Send", "size": Vector2(0.056, 0.040), "n": 2}], ["take", "key", 0.1600, 0.0270, {"text": "Take|over", "size": Vector2(0.056, 0.040), "n": 3}],
		["break", "key", 0.0400, -0.0260, {"text": "Break", "size": Vector2(0.056, 0.040), "n": 4}], ["kind", "key", 0.1000, -0.0260, {"text": "Kind|word", "size": Vector2(0.056, 0.040), "n": 5}], ["trust", "key", 0.1600, -0.0260, {"text": "Trust", "size": Vector2(0.056, 0.040), "n": 6}]]},
	"gates": {"screen": "boss_gates", "under": true, "name": "Gates", "main": "confirm", "list": "plane", "c": [
		["plane", "list", -0.1360, 0.0040, {"text": "Pick a plane", "scale": 1.30}], ["stand", "list", -0.0530, 0.0040, {"text": "Move to stand", "scale": 1.30}], ["page", "turn", 0.0430, 0.0040, {"text": "Show", "names": ["Terminal", "Cargo", "Remote"], "scale": 1.20}],
		["confirm", "white", 0.1360, 0.0270, {"text": "Confirm", "size": Vector2(0.066, 0.040), "n": 1}], ["tow", "key", 0.1360, -0.0260, {"text": "Tow", "size": Vector2(0.066, 0.040), "n": 2}]]},
	"incidents": {"screen": "boss_incidents", "under": true, "name": "Incidents", "main": "send", "list": "pick", "c": [
		["pick", "big", -0.2500, 0.0060, {"text": "Pick incident"}],
		["order1", "order", -0.1615, 0.0290, {"n": 1}], ["order2", "order", -0.1035, 0.0290, {"n": 2}], ["order3", "order", -0.0455, 0.0290, {"n": 3}], ["order4", "order", 0.0125, 0.0290, {"n": 4}], ["order5", "order", 0.0705, 0.0290, {"n": 5}], ["order6", "order", 0.1285, 0.0290, {"n": 6}],
		["call", "key", -0.1475, -0.0350, {"text": "Call", "size": Vector2(0.080, 0.034)}], ["send", "white", -0.0605, -0.0350, {"text": "Send", "size": Vector2(0.080, 0.034)}], ["all", "key", 0.0265, -0.0350, {"text": "Talk to all", "size": Vector2(0.080, 0.034)}], ["wait", "key", 0.1135, -0.0350, {"text": "Let it wait", "size": Vector2(0.080, 0.034)}]],
		"lines": [[-0.2010, 0.048, -0.2010, -0.052], [0.1670, 0.048, 0.1670, -0.052]]},
	"systems": {"screen": "boss_systems", "under": true, "name": "Systems", "main": "auto", "list": "pick", "c": [
		["pick", "list", -0.1390, 0.0040, {"text": "Pick", "scale": 1.40}], ["page", "turn", -0.0330, 0.0040, {"text": "Show", "names": ["All", "Power", "Building", "Runways", "Ramp"], "scale": 1.20}],
		["start", "key", 0.0660, 0.0270, {"text": "Start", "size": Vector2(0.064, 0.040), "n": 1}], ["stop", "key", 0.1370, 0.0270, {"text": "Stop", "size": Vector2(0.064, 0.040), "n": 2}],
		["reset", "key", 0.0660, -0.0260, {"text": "Reset", "size": Vector2(0.064, 0.040), "n": 3}], ["auto", "key", 0.1370, -0.0260, {"text": "Auto", "size": Vector2(0.064, 0.040), "n": 4}]]},
	"sky": {"screen": "boss_sky", "name": "Sky", "main": "", "list": "range", "c": [
		["range", "turn", -0.0530, 0.0010, {"text": "Range", "names": ["30", "60"], "scale": 1.15}], ["rain", "switch", -0.0060, 0.0010, {"text": "Rain", "names": ["", ""], "n": 1}], ["holding", "switch", 0.0290, 0.0010, {"text": "Holding", "names": ["", ""], "n": 2}], ["fuel", "switch", 0.0640, 0.0010, {"text": "Fuel", "names": ["", ""], "n": 3}]]},
	"cameras": {"screen": "boss_camera", "name": "Cameras", "main": "follow", "list": "zoom", "c": [
		["picture1", "key", -0.1160, 0.0220, {"text": "1", "size": Vector2(0.030, 0.034), "n": 1, "cap": 0.0100}], ["picture2", "key", -0.0820, 0.0220, {"text": "2", "size": Vector2(0.030, 0.034), "n": 2, "cap": 0.0100}], ["picture3", "key", -0.0480, 0.0220, {"text": "3", "size": Vector2(0.030, 0.034), "n": 3, "cap": 0.0100}],
		["picture4", "key", -0.1160, -0.0200, {"text": "4", "size": Vector2(0.030, 0.034), "n": 4, "cap": 0.0100}], ["picture5", "key", -0.0820, -0.0200, {"text": "5", "size": Vector2(0.030, 0.034), "n": 5, "cap": 0.0100}], ["picture6", "key", -0.0480, -0.0200, {"text": "6", "size": Vector2(0.030, 0.034), "n": 6, "cap": 0.0100}],
		["stick", "stick", 0.0060, 0.0010, {}], ["zoom", "knob", 0.0700, 0.0010, {"text": "Zoom", "scale": 1.0}], ["follow", "switch", 0.1150, 0.0010, {"text": "Follow", "names": ["", ""]}]]},
	"airport": {"screen": "boss_airport", "name": "Airport", "main": "next", "list": "zoom", "c": [
		["show", "turn", -0.0340, -0.0020, {"text": "Show", "names": ["Teams", "All", "Lights", "Surface"], "scale": 1.15}], ["zoom", "knob", 0.0460, 0.0220, {"text": "Zoom", "size_": "s", "scale": 1.0}], ["next", "key", 0.0460, -0.0350, {"text": "Next|incident", "size": Vector2(0.056, 0.034), "n": 1, "cap": 0.0056}]]},
	"next": {"screen": "boss_next", "name": "Next hours", "main": "confirm", "list": "pick", "c": [
		["hours", "turn", -0.0960, 0.0010, {"text": "Hours", "names": ["3", "6", "12"], "scale": 1.15}], ["pick", "list", -0.0320, 0.0010, {"text": "Pick a bar", "scale": 1.20}],
		["earlier", "key", 0.0390, 0.0230, {"text": "Earlier", "size": Vector2(0.056, 0.034), "n": 1}], ["later", "key", 0.1000, 0.0230, {"text": "Later", "size": Vector2(0.056, 0.034), "n": 2}], ["confirm", "white", 0.0695, -0.0190, {"text": "Confirm", "size": Vector2(0.117, 0.034), "n": 3}]]},
	"mic": {"name": "Microphone"}, "crash": {"name": "Crash alarm"}, "runways": {"name": "Runways"}, "fuel": {"name": "Fuel stop"}, "power": {"name": "Runway lights and generators"}, "room": {"name": "Room light"}, "evacuate": {"name": "Evacuate"},
}
## Which lamp speaks first when several would like to: only that one pulses, the others burn quietly. [group, control]
const URGENT := [["incidents", "order1"], ["incidents", "order2"], ["incidents", "order3"], ["incidents", "order4"], ["incidents", "order5"], ["incidents", "order6"], ["incidents", "send"], ["airport", "next"], ["people", "send"], ["gates", "confirm"], ["next", "confirm"], ["systems", "reset"], ["systems", "start"], ["people", "break"]]

var desk: BossDeskTop
var groups := {}                         ## name -> Group (those of a screen)
var urgent: Hw = null
var _plates := {}                        ## name -> transform in the desk
var _t := 0.0
var _beat := 0.0
var _night := -1.0
var _letters: Array[MeshInstance3D] = []

# ================================================================== one group that belongs to a screen
class Group extends ControlStrip:
	var id := ""
	var console: BossConsole
	var hint := ""                       ## control that E, Q and the wheel turn while one leans into the screen

	func setup(id_: String, c: BossConsole, p: PanelScreen) -> Group:
		id = id_; console = c; panel = p; framed = TABLE[id_].get("under", false); name = id.to_pascal_case() + "Group"; var t: Dictionary = TABLE[id]; var size: Array = P.GROUPS[id]; width = size[1]; high = size[2]
		var mean := {}; for d in c.desk.hand.of(t.screen): mean[d.id] = d
		if p.content != null and p.content.has_method("controls"):
			for d: Dictionary in p.content.controls():
				var k := str(d.get("id", "")); if mean.has(k): mean[k] = d
				elif k == "" or d.get("kind", "") != "bright": push_warning("BossConsole: %s has no place on the desk for the control \"%s\"" % [t.screen, k])
		for q: Array in t.c:
			var d: Dictionary = (mean.get(q[0], {}) as Dictionary).duplicate(); var more: Dictionary = q[4]; d.id = q[0]; d.kind = {"order": "key", "white": "key", "big": "list"}.get(q[1], q[1]); d.text = more.get("text", ""); if more.has("n"): d.n = more.n
			if more.has("names"): d.names = more.names
			if d.kind == "stick": _stick(d, Vector2(q[2], q[3])); continue
			var o := {}; var k: float = more.get("scale", 1.0)
			match q[1]:
				"key", "white": o = {"strip": more.size, "cap_size": more.get("cap", CAP)}; if q[1] == "white": o.color = "white"; o.lamp = d.has("lamp")
				"order": o = {"strip": Vector2(0.052, 0.050), "cap_size": 0.0110}; d.text = str(more.n)
				"knob": o = {"strip": str(more.get("size_", "m")), "drop": 0.0280 if more.get("size_", "m") == "s" else 0.0310, "cap_size": NAME / k}
				"list": o = {"strip": "l", "drop": 0.0310, "cap_size": NAME / k}
				"big": o = {"strip": "l", "drop": 0.0520, "cap_size": 0.0048}
				"turn": o = {"strip": "m", "drop": 0.0295, "cap_size": NAME / k, "place_size": 0.0048 / k}
				"switch": o = {"strip": "m", "drop": 0.0275, "cap_size": NAME / 1.12}
			if d.has("hold"): o.hold = 0.7
			var h := _build(d, o); if d.has("hold"): h.long_press.connect(func() -> void: if _alive(): d.hold.call())
			h.position = Vector3(q[2], q[3], 0.0); h.scale = Vector3.ONE * k
			if q[1] == "order": _wide_lamp(h, Vector2(0.052, 0.050))
			if q[1] == "big": _heavy(h)
			else: _low(h)
			if h.kind == "toggle": h.scale = Vector3.ONE * 1.12
		for k in items: if info[k].has("n"): keys.append(k)
		keys.sort_custom(func(a: String, b: String) -> bool: return info[a].n < info[b].n); main_id = t.main; list_id = t.list; hint = t.list
		var f := StaticBody3D.new(); f.collision_layer = 8; f.collision_mask = 0; f.set_meta("strip", self); add_child(f)          # the metal: a click on it is no click on the glass
		var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(width, high, 0.020); cs.shape = b; cs.position.z = -0.0125; f.add_child(cs); return self

	## The large keys 1 to 6: a wide lens over the number instead of a small one.
	func _wide_lamp(h: Hw, s: Vector2) -> void:
		h.look.body.mesh = HwKit.mesh([["s_key", Transform3D.IDENTITY, s - Vector2(0.0218, 0.0198), HwKit.PLATES.charcoal], ["s_lamp", Transform3D(Basis(), Vector3(0, s.y * 0.5 - 0.0085, 0)), Vector2(0.0240, 0.0030), -1]])
	## Seen from the side a high lever would stand in front of its neighbour and take the click: what the hand can touch lies low.
	func _low(h: Hw) -> void:
		var c: CollisionShape3D = h.get_child(0); var x: BoxShape3D = c.shape; var foot: float = c.position.z - x.size.z * 0.5; var deep := minf(x.size.z, 0.0075); x.size.z = deep; c.position.z = foot + deep * 0.5
	## The 60 mm knob: our own model turns, the small one of the kit is only its bearing.
	func _heavy(h: Hw) -> void:
		var m := console.desk.piece("knob60"); h.look.body.mesh = null; h.look.letters.mesh = _ring(); h.look.foot = 0.030; h.set_meta("turns", m); m.transform.basis = Basis(Vector3.RIGHT, PI * 0.5); var a := Node3D.new(); a.name = "Axle"; a.add_child(m); h.add_child(a)
		var c: CollisionShape3D = h.get_child(0); (c.shape as BoxShape3D).size = Vector3(0.063, 0.063, 0.024); c.position = Vector3(0, 0, 0.012); h.look.box = AABB(Vector3(-0.0315, -0.0315, 0), Vector3(0.063, 0.063, 0.024)); h.look.set_meta("rect", Rect2(-0.0400, -0.0560, 0.080, 0.0960)); console.heavy.append([h, a])
	func _ring() -> ArrayMesh:
		var pr := HwKit.Print.new(); pr.z = 0.0001; pr.shadow(Vector2(0, -0.0030), Vector2.ONE * 0.0305, 0.0305, 0.85)
		for i in 48: var d := Vector2.from_angle(TAU * i / 48.0); var big := i % 8 == 0; pr.line(d * 0.0342, d * (0.0395 if big else 0.0370), 0.0009 if big else 0.0005, INK)
		pr.text(TABLE.incidents.c[0][4].text, Vector2(0, -0.0520), 0.0060, INK); return pr.commit()
	func _stick(d: Dictionary, at: Vector2) -> void:
		var h := DeskStick.make_stick(console.desk.piece("stick"), {"what": "Joystick", "level": Vector3(0.45, 0.45, 0.2), "say": func(_v: Variant) -> String: return "Joystick: turns the camera. Hold and move the mouse"})
		h.steer = d.get("steer", console.desk.hand.steer); h.position = Vector3(at.x, at.y, 0); add_child(h); items[d.id] = h; info[d.id] = d; h.name = "Stick"; var base := console.desk.piece("stick_base"); base.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), h.position); add_child(base); console.metal.append(base); console.metal.append(h._arm)

	## Also when the screen is dark: a real key can always be pressed. It just says why nothing comes of it.
	func _alive() -> bool:
		if is_instance_valid(panel) and (panel.machine.dark() or panel.machine.busy()): Bus.toast.emit("%s: this screen has no power." % TABLE[id].name if panel.machine.dark() else "%s: this screen is still starting." % TABLE[id].name, "info"); return false
		return true
	func _ready() -> void: relight(BossConsole.level(id))
	func relight(l: Vector3) -> void: for k in items: items[k].set_level(l)
	func _process(_d: float) -> void: pass                          # the console looks after the light behind the letters
	## Turned from the keyboard or with the wheel while leaning into the screen: +1 right, -1 left
	func hand_turn(way: int) -> bool:
		var h: Hw = items.get(hint); return h != null and h.turn(way)
	## What the hands can do now, for the line at the foot of the picture
	func hand_words(left: String, right: String) -> String:
		var h: Hw = items.get(hint); if h == null: return ""
		var s := h.sides(); return "%s ‹ %s        %s        %s › %s" % [left, s[0], h.prompt, s[1], right] if not h.opts.get("endless", false) else "%s ‹        %s        › %s" % [left, h.prompt, right]

## The screens without a group of their own (Phone, the bars): the keys and the knob of the incidents work for them too. Nothing of it can be seen under them.
class Link extends ControlStrip:
	var to: Group
	func press_key(n: int) -> bool: return to.press_key(n)
	func hand_turn(way: int) -> bool: return to.hand_turn(way)
	func hand_words(left: String, right: String) -> String: return to.hand_words(left, right)
	func _ready() -> void: pass
	func _process(_d: float) -> void: pass

# ================================================================== building
var heavy: Array = []                    ## [[Hw, axle], ...] knobs with a model of their own
var metal: Array[Node3D] = []            ## pieces that need the light of the room

func setup(d: BossDeskTop) -> BossConsole:
	desk = d; name = "Console"
	for id: String in P.GROUPS: _plates[id] = P.at(P.GROUPS[id][0]); _engrave(id)
	for id: String in TABLE:
		var s: String = TABLE[id].get("screen", ""); if s == "" or not desk.screens.has(s): continue
		var p: PanelScreen = desk.screens[s]; if p.strip != null: p.strip.get_parent().remove_child(p.strip); p.strip.free(); p.strip = null
		var g := Group.new().setup(id, self, p); g.transform = p.transform.affine_inverse() * (_plates[id] as Transform3D); p.strip = g; p.add_child(g); groups[id] = g
	for s: String in ["boss_phone", "boss_bar_l", "boss_bar", "boss_bar_r"]:
		var p: PanelScreen = desk.screens[s]; if p.strip != null: p.remove_child(p.strip); p.strip.free()
		var k := Link.new(); k.to = groups.incidents; k.panel = p; k.framed = false; p.strip = k; p.add_child(k)
	return self

func of(id: String) -> Group: return groups.get(id)
func control(group: String, id: String) -> Hw: var g: Group = groups.get(group); return g.control(id) if g != null else null
func place(id: String) -> Transform3D: return _plates[id]
## Where a thing on a plate is in the desk
func at(id: String, x: float, y: float, up := 0.0) -> Transform3D: return (_plates[id] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(x, y, up))

## The engraved frame of a group and its name in the upper line of it.
func _engrave(id: String) -> void:
	var w: float = P.GROUPS[id][1] * 0.5 - FRAME; var h: float = P.GROUPS[id][2] * 0.5 - FRAME; var pr := HwKit.Print.new(); pr.z = 0.00015; var t: String = str(TABLE[id].name).to_upper(); var cap := TITLE * (1.25 if TABLE[id].get("under", false) else 1.0); var tw := HwKit.width(t, cap)
	if tw > w * 2.0 - 0.016: cap *= (w * 2.0 - 0.016) / tw; tw = HwKit.width(t, cap)
	var x0 := -w + 0.0080; var x1 := x0 + tw + 0.0072; var lw := 0.00055; var r := 0.0040
	if w < 0.05: x0 = -tw * 0.5 - 0.0036; x1 = -x0                  # small groups carry their name in the middle
	var up := -1.0 if id in ["crash", "fuel", "evacuate"] else 1.0                # behind an open cover nobody can read, so there the name stands in front
	for q: Array in [[Vector2(-w + r, h * up), Vector2(x0, h * up)], [Vector2(x1, h * up), Vector2(w - r, h * up)], [Vector2(-w, h - r), Vector2(-w, -h + r)], [Vector2(w, h - r), Vector2(w, -h + r)], [Vector2(-w + r, -h * up), Vector2(w - r, -h * up)]]: if (q[0] as Vector2).distance_to(q[1]) > 0.001: pr.line(q[0], q[1], lw, INK)
	for q: Array in [[Vector2(-w + r, h - r), 0.5], [Vector2(w - r, h - r), 0.0], [Vector2(-w + r, -h + r), 1.0], [Vector2(w - r, -h + r), 1.5]]: pr.arc(q[0], r, PI * q[1], PI * (q[1] + 0.5), lw, INK)
	pr.text(t, Vector2((x0 + x1) * 0.5, h * up), cap, INK)
	for q: Array in TABLE[id].get("lines", []): pr.line(Vector2(q[0], q[1]), Vector2(q[2], q[3]), 0.0004, INK * Color(0.6, 0.6, 0.6))
	print_on(id, pr)

func print_on(id: String, pr: HwKit.Print) -> void: var m := HwKit.show_mesh(pr.commit(), HwKit.printing(), false); m.transform = _plates[id]; m.sorting_offset = 0.01; add_child(m)

## The light that lies on a group (day, room, desk lamp), as the bake of the desk found it: metal, controls and lettering agree
static func level(id: String) -> Vector3: var l: Array = P.LEVELS.get(id, P.LEVELS.incidents); return Vector3(l[0], l[1], l[2])

## Everything stands: the letters that do not move become one mesh, and the light of the room is known.
func finish() -> void:
	var l := level("incidents"); var m := HwKit.merge_prints(self); if m: m.set_instance_shader_parameter("level", l); _letters.append(m)
	for n in find_children("*", "Hw", true, false): _moving(n)
	for g: Group in groups.values(): var q := HwKit.merge_prints(g); if q: q.set_instance_shader_parameter("level", level(g.id)); _letters.append(q); for h in g.items.values(): _moving(h)
	for n in metal: BossDeskTop._level(n, level("cameras"))                                     # the joystick
	for q in heavy: BossDeskTop._level(q[1], l)
func _moving(h: Hw) -> void: if h.look.letters.has_meta("moves"): _letters.append(h.look.letters)

# ================================================================== lamps and light
func _process(dt: float) -> void:
	for q in heavy: (q[1] as Node3D).rotation.z = -(q[0] as Hw)._a.v * (q[0] as Hw).look.spread()
	_t -= dt; _beat += dt
	if _t <= 0.0:
		_t = 0.2; var u := _first(); if u != urgent: _still(); urgent = u; _beat = 0.0
		var n: float = Game.tower.night if is_instance_valid(Game.tower) and "night" in Game.tower else 0.0; var v := snappedf(n * lerpf(0.05, 0.9, desk.dim), 0.01) if desk.alive() else 0.0
		if v != _night: _night = v; for m in _letters: m.set_instance_shader_parameter("back", Vector4(1.0, 0.88, 0.70, v))
	if is_instance_valid(urgent): var g := HwKit.glow(urgent.look._lamp if urgent.look._lamp in ["amber", "red", "green", "white"] else "white", Color.WHITE); urgent.look.body.set_instance_shader_parameter("lit", Vector4(g.x, g.y, g.z, 0.20 + 1.35 * (0.5 - 0.5 * cos(_beat * TAU * 0.9))))
func _first() -> Hw:
	var l: BossLesson = BossMode.brain.lesson if BossMode.brain != null else null
	if l != null and l.on and not l.help.is_empty(): var t := control(l.help[0], l.help[1]); if t != null: return t                       # Grace points at it
	for q: Array in URGENT: var h := control(q[0], q[1]); if h != null and h.look._lamp in ["amber", "red"]: return h
	return null
func _still() -> void: if is_instance_valid(urgent): var c := urgent.look._lamp; urgent.look._lamp = "-"; urgent.look.lamp(c)
