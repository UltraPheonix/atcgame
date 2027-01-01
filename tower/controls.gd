class_name Controls
extends RefCounted
## Every key the player uses, in one place. install() adds them to the InputMap (the project file has none), label() names them for the ui.

const ACTIONS := {
	"walk_forward": ["Walk forward", [KEY_W, KEY_UP]], "walk_back": ["Walk back", [KEY_S, KEY_DOWN]], "walk_left": ["Step left", [KEY_A, KEY_LEFT]], "walk_right": ["Step right", [KEY_D, KEY_RIGHT]],
	"walk_fast": ["Walk faster", [KEY_SHIFT]], "use": ["Use / look closer / turn right", [KEY_E]], "turn_left": ["Turn a dial left", [KEY_Q]], "leave": ["Step back from a screen", [KEY_ESCAPE]],
	"cursor": ["Free the mouse pointer (tap or hold)", [KEY_TAB]], "binoculars": ["Binoculars", [KEY_B]], "bino_readout": ["Binoculars: heading and distance", [KEY_R]], "put_down": ["Put things down", [KEY_Q]],
	"desk_view": ["Boss desk: look down at the controls", [KEY_C]], "hand_radio": ["Boss: take out the hand radio", [KEY_Y]], "phone": ["Your company: answer the telephone", [KEY_P]],
	"zoom_in": ["Zoom in on a screen", [KEY_EQUAL, KEY_KP_ADD]], "zoom_out": ["Zoom out", [KEY_MINUS, KEY_KP_SUBTRACT]],
	"look_at": ["Look at the chosen plane (hold)", [KEY_V, KEY_ALT]],      # V is a letter of the order screen too while an order is being written: Option always works
	"goto_del": ["Go to Delivery", [KEY_1]], "goto_gnd": ["Go to Ground", [KEY_2]], "goto_twr": ["Go to Tower", [KEY_3]], "goto_app": ["Go to Approach", [KEY_4]],
}
const MOUSE := {"Select an aircraft, press a button": "Left button", "Binoculars (hold)": "Right button", "Zoom / scroll": "Wheel or two fingers", "Zoom in on a screen": "Pinch, or + and -", "Turn a dial": "Click its left or right side, hold to keep turning", "Free the mouse pointer": "Middle button"}
const GOTO := {"goto_del": &"DEL", "goto_gnd": &"GND", "goto_twr": &"TWR", "goto_app": &"APP"}

## Texts are written for a Mac with its trackpad and the Option key. here() makes them right for a PC, where the wheel does the work and the key is called Alt.
const ON_A_PC := [["[Pinch] or [+] [-] | Zoom in on a screen you lean in to. Two fingers move the picture.", "[Mouse wheel] or [+] [-] | Zoom in on a screen you lean in to. Move the mouse to look round it."],
	["Pinch, two fingers or the mouse wheel zooms.", "The mouse wheel zooms."], ["[Option]", "[Alt]"], ["Hold Option to", "Hold Alt to"], ["Pinch, + -", "Wheel, + -"], ["Pinch, or press + and -, to zoom", "Turn the mouse wheel, or press + and -, to zoom"],
	["Two fingers move it. Pinch zooms the binoculars (B) too.", "The mouse looks round it. The wheel zooms the binoculars (B) too."]]
static func here(text: String, pc := OS.get_name() == "Windows") -> String:
	if pc: for w in ON_A_PC: text = text.replace(w[0], w[1])
	return text

static func install() -> void:
	for a in ACTIONS:
		if InputMap.has_action(a): continue
		InputMap.add_action(a, 0.2)
		for k in ACTIONS[a][1]:
			var e := InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(a, e)

## The sign printed on a key of the player's keyboard, for example "]": the keys go by their place, and that is another sign on a German one.
static func sign_on(k: Key) -> String:
	var l: int = DisplayServer.keyboard_get_label_from_physical(k) if DisplayServer.get_name() != "headless" else KEY_NONE
	if l == KEY_NONE: l = k
	if k == KEY_EQUAL and l == KEY_EQUAL: return "+"
	return char(l) if l > 32 and l < 65536 else OS.get_keycode_string(l as Key)

## Name of the first key of an action as printed on the player's keyboard, for example "E".
static func label(action: String) -> String:
	if not ACTIONS.has(action): return "?"
	var k: int = ACTIONS[action][1][0]
	if DisplayServer.get_name() != "headless":
		var l := DisplayServer.keyboard_get_label_from_physical(k as Key)
		if l != KEY_NONE: k = l
	return OS.get_keycode_string(k as Key)
