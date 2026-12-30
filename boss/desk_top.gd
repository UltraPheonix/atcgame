class_name BossDeskTop
extends Node3D
## The boss desk as a thing in the room: walnut and black metal, twelve screens in one bent wall and in front of them the console, the sloped metal in which every button, dial
## and switch sits (boss/console.gd), three telephones, the microphone. The model comes from tools/make_boss_desk.py, the places from boss/desk_places.gd (generated), the plan
## is BOSS.md (last chapter) and BOSS_DESK.md 1. What the hand has chosen there: boss/desk_hand.gd.
## Every switch does the same as its twin elsewhere ("one state, two handles"): with boss mode on through the brain (BossMode.brain.desk), otherwise straight in the simulation.
## Loaded by tower/interior/interior.gd. BossDeskTop.it is the desk that stands; controls, screens, console and phones are its parts by name.

const P := preload("res://boss/desk_places.gd")
const MODEL := "res://assets/boss/boss_desk.glb"
const N := "09L/27R"
const S := "09R/27L"
const NEAR_NM := 2.0                     ## closing a runway asks first when a plane is nearer than this
const SURE_S := 7.0                      ## so long "Do you mean it?" waits for the second press
## key on the microphone: [channel of the brain, name]
const CHANNELS := [["all", "All"], ["tower", "Tower"], ["fire", "Fire"], ["airfield", "Ops"], ["ramp", "Ramp"], ["technicians", "Techs"], ["snow", "Snow"]]
const WHO_HEARS := {"all": "Everybody", "tower": "The controllers", "fire": "Fire and rescue", "airfield": "The airfield team", "ramp": "The ramp", "technicians": "The technicians", "snow": "The snow team"}
## our own surfaces: [taken from TowerMaterials, tint, {other values}]
const LOOK := {
	"walnut": ["oak_dark", Color(0.76, 0.495, 0.325), {"rough": 0.72, "bump": 0.8, "uv_scale": Vector2(1.35, 1.35), "spec": 0.42}], "black_metal": ["metal_dark", Color(0.085, 0.086, 0.090), {"rough": 0.80, "metal": 0.35}],
	"bezel": ["metal_dark", Color(0.052, 0.053, 0.056), {"rough": 0.62, "metal": 0.3}], "console": ["metal_dark", Color(0.165, 0.167, 0.174), {"rough": 0.70, "metal": 0.45}], "console_warm": ["metal_dark", Color(0.300, 0.284, 0.258), {"rough": 0.72, "metal": 0.35}],
	"leather": ["leather_tan", Color(0.40, 0.215, 0.115), {"rough": 0.80}], "leather_dark": ["leather_tan", Color(0.115, 0.066, 0.044), {"rough": 0.85}], "thread": ["print_white", Color(0.80, 0.68, 0.48), {}], "foam": ["rubber", Color(0.035, 0.035, 0.037), {}],
	"shadow": ["rubber", Color(0.012, 0.012, 0.013), {}], "phone_black": ["plastic_black", Color(0.055, 0.056, 0.060), {"rough": 0.52}], "phone_red": ["red", Color(0.56, 0.030, 0.026), {"rough": 0.42}], "paper": ["print_white", Color(0.90, 0.885, 0.84), {}],
	"cable_black": ["rubber", Color(0.060, 0.060, 0.064), {"rough": 1.0}], "cable_blue": ["rubber", Color(0.10, 0.22, 0.40), {"rough": 1.0}], "cable_amber": ["rubber", Color(0.62, 0.34, 0.06), {"rough": 1.0}], "cable_tie": ["fabric_dark", Color(0.10, 0.10, 0.11), {}],
	"lid_yellow": ["plastic_white", Color(0.90, 0.62, 0.04), {"rough": 0.45}], "lid_red": ["plastic_white", Color(0.66, 0.045, 0.035), {"rough": 0.45}], "lid_black": ["plastic_black", Color(0.09, 0.09, 0.095), {"rough": 0.5}], "mug_blue": ["ball_blue", Color(0.090, 0.165, 0.235), {"rough": 0.16}],
	"knob_black": ["plastic_black", Color(0.050, 0.051, 0.054), {"rough": 0.60}], "knob_base": ["plastic_black", Color(0.022, 0.022, 0.024), {"rough": 0.9}], "white_line": ["print_white", Color(0.92, 0.91, 0.88), {}], "rubber_soft": ["rubber", Color(0.045, 0.045, 0.047), {}], "stick_red": ["red", Color(0.50, 0.030, 0.026), {"rough": 0.45}],
	"opal": ["lamp_glow", Color(0.62, 0.60, 0.56), {}], "lamp_opal": ["lamp_glow", Color(0.66, 0.64, 0.60), {}], "print": ["print", Color(0.96, 0.96, 0.95), {}], "print_brass": ["print", Color(1.0, 0.98, 0.94), {"rough": 0.42, "metal": 0.72}],
}
const WARM := Vector3(1.0, 0.80, 0.56)

static var it: BossDeskTop = null
signal spoken(who: String, text: String, how: String)      ## somebody says something at this desk
signal channel_changed(id: String)       ## the key pressed on the microphone; the Phone screen then shows what one can say

var controls := {}                       ## name -> Hw or HwLamp
var screens := {}                        ## id -> PanelScreen
var console: BossConsole                 ## the metal in front of the chair, with the groups of the screens
var hand: BossHand                       ## what is chosen: incident, person, plane, system ...
var phones := {}                         ## "phone_1" (outside) "phone_2" (inside) "red_line" -> BossTelephone
var lids := {}                           ## "crash" "evacuate" "fuel" -> {node, open, at, edge, over}
var channel := ""                        ## whom the microphone speaks to, "" = nobody
var quiet := false                       ## the bells are silenced until somebody new calls
var dim := 0.72                          ## brightness of this desk, 0..1: screens, the light under the shelf, the reading lamp
var lamp_on := true
var volume := 0.7                        ## of the loudspeaker in the corners
var chair: Node3D
var mats := TowerMaterials.new()
var _parts := {}                         ## group in the model -> [[material, mesh], ...]
var _sure := {}                          ## order -> ms until which the second press counts
var _knew := {}                          ## calls that rang when Quiet was pressed
var _spot := SpotLight3D.new()
var _brain: BossBrain
var _slow := 0.0
var _glow := -1.0
var _voice := {}                         ## "ear" "room" -> player
var _say: Array = []                     ## [key, where, text]

# ================================================================== building
func _ready() -> void:
	name = "BossDesk"; it = self; transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	if TowerLayout.SPOTS.has("boss_desk") and is_instance_valid(Game.tower): transform = TowerLayout.xf(TowerLayout.SPOTS.boss_desk[0])
	_load(); add_child(piece("desk")); hand = BossHand.new(self); _screens(); console = BossConsole.new().setup(self); add_child(console); _switches(); _phones(); _things(); _voices(); _solid(); _light(); _join.call_deferred()

func _exit_tree() -> void:
	if it == self: it = null
	var t: Object = Game.tower
	if is_instance_valid(t) and "panels" in t: for id in screens: if t.panels.get(id) == screens[id]: t.panels.erase(id)

static func place(a: Array) -> Transform3D: return P.at(a)

func _mat(n: String) -> Material:
	if n == "clear_glass": return mats.get_mat(n, false)
	if not LOOK.has(n): return mats.get_mat(n, false)
	if mats.inner.has("boss_" + n): return mats.inner["boss_" + n]
	var d: Array = LOOK[n]; var m: ShaderMaterial = mats.get_mat(d[0], false).duplicate(); m.set_shader_parameter("tint", d[1])
	for k in d[2]: m.set_shader_parameter(k, d[2][k])
	if n.begins_with("print"): m.set_shader_parameter("tex_a", load("res://assets/boss/atlas.png"))
	mats.inner["boss_" + n] = m; return m

func _load() -> void:
	var g: Node = load(MODEL).instantiate()
	for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false): _parts.get_or_add(String(m.name).get_slice("__", 0), []).append([String(m.name).get_slice("__", 1), m.mesh])
	g.free()

## One part of the model with our materials on it.
func piece(n: String) -> Node3D:
	var r := Node3D.new(); r.name = n.to_pascal_case()
	for q: Array in _parts.get(n, []):
		var m := MeshInstance3D.new(); m.mesh = q[1]; m.name = q[0]; m.material_override = _mat(q[0]); r.add_child(m)
		if q[0] in ["shadow", "thread", "opal", "lamp_opal", "clear_glass", "print", "print_brass", "brass", "cable_tie", "white_line"]: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return r

func _screens() -> void:
	for id: String in P.SCREENS:
		if not PanelRegistry.P.has(id): continue
		var p := PanelScreen.new().setup(id); add_child(p); p.transform = place(P.SCREENS[id]); screens[id] = p; p.content.set_meta("position", &"BOSS")
		var f := StaticBody3D.new(); f.collision_layer = 8; f.collision_mask = 0; f.set_meta("panel_frame", p); p.add_child(f); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(p.size_m.x + 0.012, p.size_m.y + 0.012, 0.006); c.shape = b; c.position.z = -0.0045; f.add_child(c)

# ================================================================== the switches
static func b() -> BossBrain: return BossMode.brain
static func building() -> Building: return Game.building
static func field() -> AirportField: return Game.field
static func interior() -> Node: return Game.main.mods.get("interior") if Game.main != null and "mods" in Game.main else null
static func room() -> Node: var s: Object = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null; return s.room if s != null and "room" in s and is_instance_valid(s.room) else null

func put(key: String, n: Node3D, group: String, x: float, y: float, k := 1.0) -> Node3D:
	n.transform = console.at(group, x, y); n.scale = Vector3.ONE * k; n.name = key.to_pascal_case(); console.add_child(n); controls[key] = n; if n.has_method("set_level"): n.set_level(BossConsole.level(group))
	return n

func _key(key: String, group: String, x: float, y: float, size: Vector2, cap: String, say: Variant, press: Callable, lamp := Callable(), more := {}) -> Hw:
	var o := {"strip": size, "cap": cap, "color": "charcoal", "lamp": lamp.is_valid(), "what": cap.replace("|", " "), "cap_size": BossConsole.CAP}; o.merge(more, true)
	if say is Callable: o.say = func(_v: Variant) -> String: return str((say as Callable).call())
	else: o.what = str(say); o.say = func(_v: Variant) -> String: return str(say) + ". Press the key"
	var h := Hw.make("button", o); put(key, h, group, x, y); h.moved.connect(func(_v: Variant) -> void: press.call()); if lamp.is_valid(): h.lamp = func() -> String: return str(lamp.call())
	return h

## The controls that belong to no screen: microphone, alarms, runways, power, light. The rest makes boss/console.gd out of its table.
func _switches() -> void:
	# ---- the light in the room and on this desk
	put("scene", Hw.make("rotary", {"strip": "m", "label": "", "positions": ["Day", "Evening", "Night", "Red"], "values": [0, 1, 2, 3], "what": "Room light", "place_size": 0.0035}).bind(func() -> int: return maxi(0, ["day", "evening", "night", "red"].find(interior().scene)) if interior() != null else 0, func(v: Variant) -> void: if interior() != null: interior().set_scene(int(v))), "room", 0, -0.0060, 1.15)
	var br := Hw.make("knob", {"strip": "m", "label": "Bright", "min": 0.05, "max": 1.0, "step": 0.05, "drop": 0.0290, "cap_size": 0.0044, "what": "Brightness of this desk", "say": func(v: Variant) -> String: return "Brightness of this desk: %d percent" % roundi(float(v) * 100.0)}).bind(func() -> float: return dim, func(v: Variant) -> void: set_dim(float(v)))
	put("dim", br, "room", 0, 0); br.transform = place(P.CORNERS.bright)
	# ---- everybody out
	_guarded("evacuate", "evacuate", "lid_red", Hw.make("mushroom", {"plate": false, "color": "red", "what": "Everybody out", "say": func(v: Variant) -> String: return "Everybody out: the bells ring. Pull it out when all is well" if v else "Everybody out. Press to clear the tower"}).bind(evacuated, func(v: Variant) -> void: set_evacuate(bool(v))), "evacuate")
	# ---- the microphone
	for i in 7:
		var c: String = CHANNELS[i][0]
		var h := _key("mic_" + c, "mic", -0.0760 + (i % 3) * 0.0445, 0.0300 - (i / 3) * 0.0320, Vector2(0.0410, 0.0285), CHANNELS[i][1], func() -> String: return "%s hear you. Press to switch off" % WHO_HEARS[c] if channel == c else "Speak to: %s" % WHO_HEARS[c].to_lower(), func() -> void: set_channel(c), func() -> String: return "green" if channel == c else "", {"hold": 0.7, "hold_action": "ask for a report"})
		h.long_press.connect(func() -> void: report(c))
	_key("report", "mic", -0.00925, -0.0340, Vector2(0.0855, 0.0285), "Report", func() -> String: return "Report: %s say what is wrong" % WHO_HEARS[channel if channel != "" else "all"].to_lower(), func() -> void: report(channel if channel != "" else "all"))
	put("volume", Hw.make("knob", {"strip": "m", "label": "Volume", "min": 0.0, "max": 1.0, "step": 0.05, "drop": 0.0300, "cap_size": 0.0056, "what": "Volume of the loudspeaker"}).bind(func() -> float: return volume, func(v: Variant) -> void: volume = float(v)), "mic", 0.0690, 0.0030)
	# ---- the runways
	for i in 2:
		var pair: String = [N, S][i]; var n: String = ["27R", "27L"][i]; var x := -0.0335 + i * 0.0670; var id: String = ["close_n", "close_s"][i]
		put(id, Hw.make("key", {"plate": false, "label": "", "positions": ["Open", "Closed"], "values": [false, true], "what": "Runway " + n, "say": func(v: Variant) -> String: return "Runway %s is closed. Turn the key to open it" % n if v else "Runway %s is open. Turn the key to close it at once" % n}).bind(func() -> bool: return Sim.closed_runways.has(pair), func(v: Variant) -> void: set_closed(pair, bool(v))), "runways", x, -0.0190)
		put("lamp_" + ["n", "s"][i], HwLamp.make("led", {"size": 0.0100, "color": "red", "label": "", "tell": func() -> String: return "Runway %s: %s" % [n, "closed. " + str(Sim.closed_runways[pair]) if Sim.closed_runways.has(pair) else "open"]}).bind(func() -> bool: return Sim.closed_runways.has(pair)), "runways", x + 0.0150, 0.0340)
		var pr := HwKit.Print.new(); pr.z = 0.00015; pr.text(n, Vector2(x - 0.0060, 0.0340), 0.0080, BossConsole.INK)
		for q: float in [-1.0, 1.0]: var a := Vector2(sin(0.393 * q), cos(0.393 * q)); pr.line(Vector2(x, -0.0190) + a * 0.0165, Vector2(x, -0.0190) + a * 0.0205, 0.0009, BossConsole.INK); pr.text("Open" if q < 0.0 else "Closed", Vector2(x + 0.0145 * q, -0.0455), 0.0042, BossConsole.INK)
		console.print_on("runways", pr)
	# ---- the big buttons under their covers
	_guarded("crash_alarm", "crash", "lid_yellow", Hw.make("mushroom", {"plate": false, "color": "red", "what": "Crash alarm", "say": func(v: Variant) -> String: return "Crash alarm is given. Twist it out to stand down" if v else "Crash alarm. Press to send all fire engines"}).bind(crash, func(v: Variant) -> void: set_crash(bool(v))), "crash alarm")
	_guarded("fuel_stop", "fuel", "lid_black", Hw.make("button_latch", {"plate": false, "shape": "square", "color": "yellow", "what": "Fuel stop", "say": func(v: Variant) -> String: return "Fuel stop is on. Press to let the pumps run again" if v else "Fuel stop. Press to stop every pump"}).bind(func() -> bool: return field() != null and field().fuel_stop, func(v: Variant) -> void: if field() != null: field().set_fuel_stop(bool(v))), "fuel stop")
	# ---- bells, at the right end of the incidents
	_key("quiet", "incidents", 0.2360, -0.0350, Vector2(0.106, 0.034), "Quiet", func() -> String: return "The bells are quiet. Whoever rings is still waiting" if quiet else "Quiet. Stops every bell and buzzer, not the cause", func() -> void: hush(), func() -> String: return "amber" if quiet else "")
	put("call_lamp", HwLamp.make("tile", {"lines": ["SOMEBODY", "CALLS"], "w": 0.104, "h": 0.048, "color": "amber", "tell": func() -> String: return calls_words()}).bind(func() -> Variant: return _call_lamp()), "incidents", 0.2360, 0.0290)
	# ---- runway lights and generators
	put("lights", Hw.make("rotary", {"strip": "m", "label": "Both runways", "positions": ["0", "1", "2", "3", "4", "5"], "values": [0, 1, 2, 3, 4, 5], "drop": 0.0295, "cap_size": 0.0045, "place_size": 0.0042, "what": "Lights of both runways", "say": func(v: Variant) -> String: return "Lights of both runways: %s" % ("off" if int(v) == 0 else "step %d of 5" % int(v))}).bind(func() -> int: return light_step(), func(v: Variant) -> void: set_light_step(int(v))), "power", -0.0650, 0.0010, 1.25)
	for q: Array in [["gen1", "Start 1", 0.0230], ["gen2", "Start 2", 0.0800]]:
		var g: String = q[0]; _key(g, "power", q[2], 0.0230, Vector2(0.0530, 0.034), q[1], func() -> String: return gen_words(g), func() -> void: start_gen(g), func() -> String: return gen_lamp(g))
	_key("gen_auto", "power", 0.0515, -0.0190, Vector2(0.110, 0.034), "Auto", func() -> String: return "Both generators watch the mains by themselves" if gens_auto() else "Auto. The generators start by themselves when the mains fail", func() -> void: gens_to_auto(), func() -> String: return "green" if gens_auto() else "")

## A button that must not be pressed by accident: its flap has to be lifted first.
func _guarded(key: String, group: String, lid: String, h: Hw, words: String) -> void:
	put(key, h, group, 0, -0.0020); h.enabled = false
	var n := piece(lid); add_child(n); var home := console.at(group, 0, 0.0290) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO); n.transform = home
	var over := _touch(group + "_lid", Vector3(0.066, 0.066, 0.046), home * Vector3(0, 0.023, 0.031), func() -> void: lift_lid(key, true)); over.prompt = "Lift the cover: " + words
	var edge := _touch(group + "_edge", Vector3(0.066, 0.018, 0.066), home * Vector3(0, 0.038, -0.012), func() -> void: lift_lid(key, false)); edge.prompt = "Close the cover"; edge.enabled = false
	lids[key] = {"node": n, "open": false, "at": 0.0, "home": home, "over": over, "edge": edge}; _solid_touch(edge, false)

func _touch(n: String, size: Vector3, at: Vector3, run: Callable) -> Interactable:
	var t := Interactable.new(""); t.name = n.to_pascal_case(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = size; c.shape = x; t.add_child(c); var g := n.get_slice("_", 0); t.transform = Transform3D(console.place(g).basis if P.GROUPS.has(g) else Basis.IDENTITY, at); add_child(t); t.used.connect(func(_p: Variant) -> void: run.call()); return t
static func _solid_touch(t: Interactable, on: bool) -> void: t.collision_layer = 8 if on else 0

func lift_lid(key: String, open: bool) -> void:
	var l: Dictionary = lids[key]; if l.open == open: return
	l.open = open; (controls[key] as Hw).enabled = open; (l.over as Interactable).enabled = not open; (l.edge as Interactable).enabled = open; _solid_touch(l.over, not open); _solid_touch(l.edge, open); HwHub.click("cover", "on" if open else "off", (l.node as Node3D).global_position)
	if b() != null: b().desk.lift(key, open)

# ================================================================== what the switches mean
## Gives an order to the brain. When it asks "Do you mean it?", the same order within a few seconds is meant.
func _order(id: String, value: Variant, sure := false) -> bool:
	if b() == null: return false
	b().desk.lift(id, true); var key := id + str(value); var r: Dictionary = b().desk.use(id, value, sure or means(key)); return answer(key, r)
func means(key: String) -> bool: var yes: bool = _sure.get(key, 0) > Time.get_ticks_msec(); _sure.erase(key); return yes
func _ask(key: String, text: String) -> void: _sure[key] = Time.get_ticks_msec() + int(SURE_S * 1000.0); Bus.toast.emit(text, "warn")
func answer(key: String, r: Dictionary) -> bool:
	if r.get("sure", false) and not r.get("ok", true): _ask(key, str(r.text) + " Then do it once more."); return false
	if str(r.get("text", "")) not in ["", "Done."]: Bus.toast.emit(str(r.text), "info" if r.get("ok", true) else "warn")
	return r.get("ok", true)

func set_closed(pair: String, on: bool) -> void:
	var id := "close_n" if pair == N else "close_s"; var name_ := "27R" if pair == N else "27L"
	if on:                                                        # somebody on final? Then he has to go around, so ask first
		var near := nearest(pair)
		if near.d < NEAR_NM and not means(id + "near"): _ask(id + "near", "%s is %.1f miles from this runway. Do you mean it? Then turn the key once more." % [near.ac.callsign, near.d]); return
	if b() != null: _order(id, on, on); return
	PanelCommon.set_closed(pair, on, "closed from the boss desk"); Bus.toast.emit("Tower: runway %s is %s." % [name_, "closed" if on else "open again"], "warn" if on else "good")

static func nearest(pair: String) -> Dictionary:
	var best := {"d": INF, "ac": null}
	for a: Aircraft in Sim.aircraft:
		if a.on_ground or a.phase != Aircraft.Phase.ARRIVAL: continue
		var rw := a.approach_runway if a.approach_runway != "" else a.assigned_runway; if AirportField.SIDE.get(rw, "") != pair: continue
		var d := PanelCommon.final_nm(a); if d >= 0.0 and d < best.d: best = {"d": d, "ac": a}
	return best

func crash() -> bool: return b().desk.alarm_level > 0 if b() != null else (room() != null and room().state.get("crash", false))
func set_crash(v: bool) -> void:
	if b() != null: _order("crash_alarm", 2 if v else 0)
	if room() != null and room().state.get("crash", false) != v: room().set_crash(v)

var _out := false
func evacuated() -> bool: return b().desk.evacuated if b() != null else _out
func set_evacuate(v: bool) -> void:
	var brain_ := b() != null
	if brain_ and not _order("evacuate", v): return
	if not brain_ and v and not means("out"): _ask("out", "Everybody leaves the tower then. Do you mean it? Press once more."); return
	_out = v
	if room() != null and (str(room().state.get("fire", "")) != "") != v: room().set_fire("boss", v)
	if v and is_instance_valid(Game.tower) and Game.tower.has_method("open_door"): Game.tower.open_door(true)

## 0..5: what both runways burn at; the brighter one counts when they differ
static func light_step() -> int:
	var s := 0; for p: String in Game.lighting.rwy: s = maxi(s, _burns(p))
	return s
static func _burns(p: String) -> int:
	if not Game.lighting.get("auto", true): return int(Game.lighting.rwy[p])
	if Sim.wx == null: return 0
	return 5 if Sim.wx.vis_sm < 1.0 else (4 if Sim.wx.vis_sm < 3.0 or Sim.wx.ceiling_ft < 1000.0 else (3 if PanelCommon.night() > 0.12 or Sim.wx.vis_sm < 5.0 else 0))
static func set_light_step(v: int) -> void:
	if Game.lighting.get("auto", true):                           # by hand from now on: the rest stays as it burns
		var s := light_step(); for k in ["als"]: for p in Game.lighting[k]: Game.lighting[k][p] = s
		Game.lighting.auto = false
	for p in Game.lighting.rwy: Game.lighting.rwy[p] = v
	Game.set_lighting("rwy", v, N)

func _gen(g: String) -> int: return building().gen if g == "gen1" else building().gen2
func start_gen(g: String) -> void:
	var u := building(); if u == null: return
	if _gen(g) == Building.Gen.FAILED: (u.reset_gen if g == "gen1" else u.reset_gen2).call()
	(u.set_gen_mode if g == "gen1" else u.set_gen2_mode).call("RUN")
func gen_lamp(g: String) -> String:
	if building() == null: return ""
	var s := _gen(g); return "red" if s == Building.Gen.FAILED else ("green" if Building.turning(s) else ("amber" if s != Building.Gen.OFF else ""))
func gen_words(g: String) -> String: return "Generator %s: %s" % [g.right(1), {"red": "it did not start. Press to try again", "green": "it runs", "amber": "it is starting", "": "off. Press to start it"}[gen_lamp(g)]]
static func gens_auto() -> bool: return building() != null and building().gen_mode == "AUTO" and building().gen2_mode == "AUTO"
static func gens_to_auto() -> void: if building() != null: building().set_gen_mode("AUTO"); building().set_gen2_mode("AUTO")

## The microphone: a key chooses who hears you. What you say stands on the Phone screen (it reads `channel`).
func set_channel(id: String) -> void:
	channel = "" if channel == id else id; channel_changed.emit(channel); if channel == "": return
	if is_instance_valid(Game.tower): Game.tower.sound("caution_chime", to_global(Vector3(-0.46, 0.75, -0.42)), -14.0 + 8.0 * volume)
	if b() == null:
		if id == "technicians" and interior() != null: interior().call_technician()
	else: Bus.toast.emit("%s: what you can say stands on the Phone screen." % WHO_HEARS[id], "info")
## Held down: each of them says his own trouble in one sentence.
func report(id: String) -> void:
	if channel != id: set_channel(id)
	if b() == null: Bus.toast.emit(BossHand.NOBODY, "info"); return
	for c in b().desk.channels(): if c.id == id and c.says.any(func(s: Dictionary) -> bool: return s.id == "report"): answer("report", b().desk.speak(id, "report")); return
	var n := 0
	for i in b().incidents.open():
		var team := str(i.get("team", "")); if id != "all" and team != {"tower": "controllers"}.get(id, id): continue
		var who: String = i.owner if b().staff.p.has(i.owner) else str(i.told.get("who", "")); b().say(who, b().incidents.report(i), "radio"); n += 1; if n >= 3: break
	if n == 0: b().say({"tower": b().tower(), "fire": "chief", "airfield": "ops1", "ramp": "ramp", "technicians": "bea", "snow": "snow"}.get(id, "liaison"), "Nothing new from us.", "radio")

func hush() -> void:
	quiet = not quiet; _knew = {}
	if not quiet: return
	for c in waiting(): _knew[c.id] = true
	if room() != null: room().acknowledge()
	elif building() != null: building().acknowledge()
static func waiting() -> Array: return b().phones.waiting() if b() != null else []
func calls_words() -> String:
	var w := waiting(); if w.is_empty(): return "Nobody is calling"
	return "%s calls: %s%s" % [w[0].name, w[0].about, "" if w.size() == 1 else ". And %d more" % (w.size() - 1)]
func _call_lamp() -> Variant:
	var w := waiting(); if w.is_empty(): return "off"
	return "on fast" if w.any(func(c: Dictionary) -> bool: return c.line == "red") else ("on blink" if console.urgent == null else "on")          # one lamp at a time asks for the eye

func set_dim(v: float) -> void:
	dim = clampf(v, 0.05, 1.0); for id in screens: screens[id].bright = dim
	_glow = -1.0

# ================================================================== telephones, lamp, chair, book
func _phones() -> void:
	for id: String in P.PHONES:
		var t := BossTelephone.new().setup({"phone_1": "outside", "phone_2": "inside", "red_line": "red"}[id], piece("handset_red" if id == "red_line" else "handset")); t.transform = place(P.PHONES[id]); add_child(t); phones[id] = t
		t.lifted.connect(func(_l: String, on: bool) -> void: if on: for o in phones.values(): if o != t: o.put_down())
		if id != "red_line": continue
		var p := HwKit.Print.new(); p.z = 0.0004; p.text("CENTER", Vector2(0.0315, -0.0580), 0.0044, Color(0.92, 0.90, 0.86), 0.0); var m := HwKit.show_mesh(p.commit(), HwKit.printing(), false); m.sorting_offset = 0.01; t.add_child(m)

func _things() -> void:
	var h := place(P.THINGS.lamp_head); _spot.transform = h * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, -0.012, 0)); _spot.spot_range = 1.1; _spot.spot_angle = 62.0; _spot.spot_attenuation = 1.1; _spot.spot_angle_attenuation = 0.7; _spot.light_color = Color(1.0, 0.85, 0.66); _spot.light_specular = 0.5; _spot.shadow_enabled = false; _spot.distance_fade_enabled = true; _spot.distance_fade_begin = 9.0; _spot.distance_fade_length = 3.0; add_child(_spot)
	var l := _touch("lamp", Vector3(0.050, 0.030, 0.200), h.origin, func() -> void: lamp_on = not lamp_on; HwHub.click("toggle", "on" if lamp_on else "off", _spot.global_position); _glow = -1.0); l.transform.basis = h.basis; l.prompt = "Reading lamp"; controls["lamp"] = l
	var k := _touch("book", Vector3(0.205, 0.140, 0.020), place(P.THINGS.book) * Vector3(0, 0, 0.010), func() -> void: read_book()); k.transform.basis = place(P.THINGS.book).basis; k.prompt = "Read the logbook"; controls["book"] = k
	var m := _touch("cup", Vector3(0.090, 0.090, 0.095), place(P.THINGS.mug) * Vector3(0, 0, 0.050), func() -> void: if is_instance_valid(Game.player) and Game.player.has_method("drink_coffee"): Game.player.drink_coffee()); m.prompt = "Drink some coffee"; controls["mug"] = m

## The logbook tells the evening as a story.
func read_book() -> void:
	if b() == null: Bus.toast.emit("The logbook. Its pages fill when you are the boss of a whole evening.", "info"); return
	var r: Dictionary = b().day.report(); var s: Variant = r.get("story", ""); var l: Array = s if s is Array else [s]; var t := ""
	for q in l.slice(-3): t += (" " if t != "" else "") + str(q.get("text", "") if q is Dictionary else q)
	Bus.toast.emit(t if t != "" else "The page of today is still empty.", "info")

func _solid() -> void:
	var inside := []; for n in find_children("*", "Interactable", true, false): inside.append(transform.affine_inverse() * (transform * _in_desk(n)))
	var boxes := []; for q: Array in P.BOXES: boxes.append([Vector3(q[0][0], 0.66, 0.24), Transform3D(Basis(Vector3.UP, deg_to_rad(q[2])), Vector3(q[1][0], 0.33, q[1][2]))])
	for f: Array in [["cameras", 0.84, -0.09], ["airport", 0.66, 0.171], ["next", 0.84, -0.055]]:            # the metal itself: a slab under each of the three slopes, so that a click ends there
		var a := console.place(f[0]); boxes.append([Vector3(f[1], 0.335, 0.012), a * Transform3D(Basis.IDENTITY, Vector3(f[2], 0.092, -0.016))])
	for s in [-1.0, 1.0]: var w := Vector3(s * 0.96, P.TOP - 0.020, -0.02); boxes.append([Vector3(0.24, 0.028, 0.34), Transform3D(Basis(Vector3.UP, deg_to_rad(-42.0 * s)), w)])
	Cabinets.build(self, boxes, inside)

func _in_desk(n: Node3D) -> Vector3:
	var t := Transform3D.IDENTITY; var k: Node = n
	while k != self and k is Node3D: t = (k as Node3D).transform * t; k = k.get_parent()
	return t.origin

## The tower knows our screens, so that the player can look closely at them, and the chair of the boss is ours.
func _join() -> void:
	var t: Object = Game.tower
	if is_instance_valid(t):
		if "panels" in t: for id in screens: t.panels[id] = screens[id]; t.panel_seat[id] = &"BOSS"
		if "chairs" in t and t.chairs.has(&"BOSS"):
			var c: Node3D = t.chairs[&"BOSS"]; var old: Node3D = c.get_child(0); chair = piece("chair"); chair.rotation.y = old.rotation.y; c.add_child(chair); c.move_child(chair, 0); c.remove_child(old); old.queue_free()
	else: chair = piece("chair"); chair.transform = place(P.THINGS.chair); add_child(chair)
	_level(chair, HwKit.level_at(self))
	for k: String in phones: _level(phones[k], BossConsole.level(k))
	for k: String in lids: _level(lids[k].node, BossConsole.level({"crash_alarm": "crash", "fuel_stop": "fuel"}.get(k, k)))
	console.finish(); console.metal.append_array(console.heavy.map(func(q: Array) -> Node: return q[1]))
	if is_instance_valid(t) and "extra_seats" in t and TowerLayout.SPOTS.has("boss_desk"): t.extra_seats["BOSS"] = seat()

## Where one sits here, as TowerLayout.SEATS has it: a high chair, so that the whole console, the screens and the runways above them are in one picture.
func seat() -> Dictionary:
	var pitch := deg_to_rad(P.LOOK); var look := Basis(Vector3.RIGHT, -pitch); var out := {}
	for k: Array in [["sit", Vector3(0, P.EYE, 0)], ["stand", Vector3(0, 1.73, 0.15)]]: var x := Transform3D(transform.basis * look, transform * (k[1] as Vector3)); out[k[0]] = [x.origin.x, x.origin.y, x.origin.z, x.basis.x.x, x.basis.x.y, x.basis.x.z, x.basis.y.x, x.basis.y.y, x.basis.y.z, x.basis.z.x, x.basis.z.y, x.basis.z.z]
	out["desk"] = {"eye": transform * Vector3(0, 1.185, -0.10), "turn": rad_to_deg(transform.basis.get_euler().y), "pitch": 45.0, "fov": 56.0, "side": 66.0, "slide": 0.30, "strip": console.of("incidents")}          # the look down (tower/player.gd)
	return out

static func _level(n: Node, l: Vector3) -> void:
	if n is Hw or n is HwLamp or n is ControlStrip: return
	if n is MeshInstance3D: n.set_instance_shader_parameter("level", l)
	for c in n.get_children(): _level(c, l)

# ================================================================== light, voices, every frame
func alive() -> bool: return building() == null or building().live("desk_boss")

## Our surfaces get the light of the tower, and the strips and the lamp of this desk on top.
func _light() -> void:
	var from: ShaderMaterial = null; var t: Object = Game.tower
	if is_instance_valid(t) and "mats" in t and t.mats != null: from = t.mats.inner.get("oak_dark", t.mats.inner.get("oak"))
	var on := (dim if alive() else 0.0); var day := Vector3(0.62, 0.68, 0.76); var room_ := Vector3(0.30, 0.27, 0.22); var fl := 0.0
	if from != null: day = from.get_shader_parameter("sky_l"); room_ = from.get_shader_parameter("room_l"); var f: Variant = from.get_shader_parameter("flash"); fl = float(f) if f != null else 0.0
	mats.set_in("sky_l", day); mats.set_in("room_l", room_); mats.set_in("room_l2", room_); mats.set_in("flash", fl); mats.set_in("lamp_l", WARM * (0.10 + 0.70 * on * on) if on > 0.0 else Vector3.ZERO); mats.lit_like(from)
	if on == _glow: return
	_glow = on; _mat("opal").set_shader_parameter("glow", WARM * 2.6 * on * on); _mat("lamp_opal").set_shader_parameter("glow", Vector3(1.0, 0.86, 0.68) * 3.4 * on if lamp_on else Vector3.ZERO); _spot.light_energy = 0.9 * on if lamp_on else 0.0; _spot.visible = _spot.light_energy > 0.0

func _voices() -> void:
	var ear := AudioStreamPlayer.new(); ear.bus = &"RadioRx" if AudioServer.get_bus_index("RadioRx") >= 0 else &"Master"; add_child(ear); _voice.ear = ear
	var r := AudioStreamPlayer3D.new(); r.bus = ear.bus; r.unit_size = 1.6; r.max_distance = 14.0; r.position = Vector3(-0.49, 1.0, -0.98); add_child(r); _voice.room = r

## Somebody speaks: at the ear when he is on the telephone, else from the loudspeaker in the corner of the desk.
func say(who: String, text: String, how: String) -> void:
	if how not in ["phone", "radio"] or who == "boss" or text == "": return
	spoken.emit(who, text, how)
	var where := "ear" if how == "phone" and phones.values().any(func(p: BossTelephone) -> bool: return p.up) else "room"; var v: Object = Radio.voices; var key := ""
	if v != null and v.has_method("prepare"): key = str(v.prepare(DeskPhone.spoken(text), v.resolve(RadioVoices.profile(int(b().staff.p[who].voice) if b() != null and b().staff.p.has(who) else absi(hash(who)) % 23)), 1))
	if key != "": _say.append([key, where]); if _say.size() > 4: _say.pop_front()

func _speak() -> void:
	if _say.is_empty() or _voice.ear.playing or _voice.room.playing: return
	var v: Object = Radio.voices; var q: Array = _say[0]
	if v == null or v.has_failed(q[0]): _say.pop_front(); return
	var c: Dictionary = v.clip(q[0]); if c.is_empty() or c.get("stream") == null: return
	_say.pop_front(); var p: Node = _voice[q[1]]; p.stream = c.stream; p.volume_db = float(c.get("gain_db", 0.0)) + (-4.0 if q[1] == "ear" else linear_to_db(maxf(volume, 0.001)) - 2.0); p.play()

func _process(dt: float) -> void:
	if b() != _brain:
		_brain = b(); channel = ""; quiet = false; _say.clear(); for l in lids: lift_lid(l, false)
		if hand != null: hand.forget()
		if _brain != null: _brain.line.connect(say); _brain.asked.connect(func(d: Dictionary) -> void: if int(d.get("call", 0)) != 0 or phones.values().any(func(p: BossTelephone) -> bool: return p.up): hand.take("question", d.id)); _brain.hung_up.connect(func(id: int, how: String) -> void: for p in phones.values(): p.gone(id, how)); _brain.rang.connect(func(c: Dictionary) -> void: if not _knew.has(c.get("id", -1)): quiet = false)
	for l: Dictionary in lids.values():
		var to := 1.0 if l.open else 0.0
		if l.at != to: l.at = move_toward(l.at, to, dt * 5.0); (l.node as Node3D).transform = (l.home as Transform3D) * Transform3D(Basis(Vector3.RIGHT, -smoothstep(0.0, 1.0, l.at) * deg_to_rad(104.0)), Vector3.ZERO)
	_speak(); _slow -= dt
	if _slow <= 0.0: _slow = 0.1; _light()
