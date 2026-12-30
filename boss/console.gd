class_name BossConsole
extends Node3D
## The sloped metal in front of the chair of the boss: only what a hand really works in a tower. Runway keys, runway lights, generators, crash alarm, fuel stop, evacuation, the joystick
## of the cameras, the light and the loudspeaker of this room, a keyboard and a trackpad for the screens. Talking, choosing and planning happen on the screens (boss/panels/).
## The metal comes from tools/make_boss_desk.py, the places of the plates from boss/desk_places.gd, the switches from boss/desk_top.gd, the stick from here.
## Every screen has a Keys as its `strip`: nothing one can see, it only hands the number keys, E, Q and the wheel to the glass while one leans into it.

const P := preload("res://boss/desk_places.gd")
const INK := HwLook.ENGRAVING
const CAP := 0.0072                      ## on the keys
const NAME := 0.0058                     ## under a dial or a switch
const TITLE := 0.0062                    ## the name of a plate
const NAMES := {"evacuate": "Evacuate", "fuel": "Fuel stop", "cameras": "Camera", "lights": "Runway lights", "runways": "Runways", "crash": "Crash alarm", "power": "Generators", "room": "Room"}

var desk: BossDeskTop
var strips := {}                         ## id of a screen -> Keys
var metal: Array[Node3D] = []            ## pieces that need the light of the room
var _plates := {}                        ## name -> transform in the desk
var _t := 0.0
var _night := -1.0
var _letters: Array[MeshInstance3D] = []

## Hands the keys of the keyboard to a screen.
class Keys extends ControlStrip:
	func _glass() -> Object: return panel.content if is_instance_valid(panel) and panel.content != null and not (panel.machine.dark() or panel.machine.busy()) else null
	func press_key(n: int) -> bool: var c := _glass(); return c != null and c.has_method("key") and c.key(n)
	func hand_turn(way: int) -> bool: var c := _glass(); return c != null and c.has_method("turn") and c.turn(way)
	func wheel(at: Vector2, way: int) -> bool: var c := _glass(); return c != null and c.has_method("wheel") and c.wheel(at, way)
	func enter() -> void: var c := _glass(); if c != null and c.has_method("enter"): c.enter()
	## What the line at the bottom of the picture says while one leans into the screen
	func hand_words(l: String, r: String) -> String: var c := _glass(); return "%s  %s   Next one in the list        Esc   Lean back" % [l, r] if c != null and c.has_method("turn") else "Esc   Lean back"
	func _ready() -> void: pass
	func _process(_d: float) -> void: pass

func setup(d: BossDeskTop) -> BossConsole:
	desk = d; name = "Console"
	for id: String in P.GROUPS: _plates[id] = P.at(P.GROUPS[id][0]); if NAMES.has(id): _engrave(id)
	for s: String in desk.screens:
		var p: PanelScreen = desk.screens[s]; if p.strip != null: p.strip.get_parent().remove_child(p.strip); p.strip.free()
		var k := Keys.new(); k.panel = p; k.framed = false; k.name = "Keys"; p.strip = k; p.add_child(k); strips[s] = k
	return self

func place(id: String) -> Transform3D: return _plates[id]
## Where a thing on a plate is in the desk
func at(id: String, x: float, y: float, up := 0.0) -> Transform3D: return (_plates[id] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(x, y, up))

## The joystick with its zoom knob
func stick() -> DeskStick:
	var h := DeskStick.make_stick(desk.piece("stick"), {"what": "Joystick", "level": level("cameras"), "say": func(_v: Variant) -> String: return "Joystick: turns the camera. Hold and move the mouse"})
	h.steer = desk.hand.steer; var foot := desk.piece("stick_base"); foot.transform = at("cameras", -0.036, 0.0) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO); add_child(foot); metal.append(foot); metal.append(h._arm); return h

## The name of a plate, small, over a hairline
func _engrave(id: String) -> void:
	var w: float = P.GROUPS[id][1] * 0.5 - 0.012; var h: float = P.GROUPS[id][2] * 0.5; var pr := HwKit.Print.new(); pr.z = 0.00015; var t := str(NAMES[id]); var cap := TITLE; var low := id in ["crash", "fuel", "evacuate"]      # behind an open cover nobody can read, so there the name stands in front
	var y := -h + 0.0150 if low else h - 0.0150; var tw := HwKit.width(t, cap); if tw > w * 2.0: cap *= w * 2.0 / tw
	pr.text(t, Vector2(0, y), cap, INK); var yl := y + 0.0090 if low else y - 0.0090; pr.line(Vector2(-w, yl), Vector2(w, yl), 0.0004, INK * Color(0.55, 0.55, 0.55)); print_on(id, pr)
func print_on(id: String, pr: HwKit.Print) -> void: var m := HwKit.show_mesh(pr.commit(), HwKit.printing(), false); m.transform = _plates[id]; m.sorting_offset = 0.01; add_child(m)

## The light that lies on a plate (day, room, desk lamp), as the bake of the desk found it: metal, controls and lettering agree
static func level(id: String) -> Vector3: var l: Array = P.LEVELS.get(id, P.LEVELS.crash); return Vector3(l[0], l[1], l[2])

## Everything stands: the letters that do not move become one mesh, and the light of the room is known.
func finish() -> void:
	var m := HwKit.merge_prints(self); if m: m.set_instance_shader_parameter("level", level("crash")); _letters.append(m)
	for h in find_children("*", "Hw", true, false): if (h as Hw).look.letters.has_meta("moves"): _letters.append((h as Hw).look.letters)
	for n in metal: BossDeskTop._level(n, level("cameras"))

func _process(dt: float) -> void:
	_t -= dt; if _t > 0.0: return
	_t = 0.2; var n: float = Game.tower.night if is_instance_valid(Game.tower) and "night" in Game.tower else 0.0; var v := snappedf(n * lerpf(0.05, 0.9, desk.dim), 0.01) if desk.alive() else 0.0
	if v != _night: _night = v; for m in _letters: m.set_instance_shader_parameter("back", Vector4(1.0, 0.88, 0.70, v))
