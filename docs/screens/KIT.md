# The kit: how to build a screen

`ui/kit.gd` (`UiKit`) and `ui/kit_field.gd` (`KitField`). Every colour, size and shape comes from here: **no `Color("...")` in a panel.** The rules are in `SCREENS.md`, the target pictures beside this file,
all parts in one picture: `kit.jpg` (made by the suite `kit_look`, `--out=dir`).

## Station screens
All four stations have the same frame. **0.45 mm per pixel**, every main screen is 1040 pixels high, so all text has the same size everywhere. Sizes and ids are in `core/panel_registry.gd`:

| | Planes 600 | large 1180 | middle 760 | Talk 640 | status bar 3270 x 140 |
|---|---|---|---|---|---|
| Delivery | `strips_del` | `delivery` Flight plan | `departures_del` (panels/departures.gd) | `command_del` | `bar_del` |
| Ground | `strips_gnd` | `asde_gnd` Ground | `gates_gnd` (panels/gates.gd) | `command_gnd` | `bar_gnd` |
| Tower | `strips_twr` | `asde_twr` Ground | `radar_twr` Air | `command_twr` | `bar_twr` |
| Approach | `strips_app` | `radar_app` Air | `order_app` Landing order (panels/landing_order.gd) | `command_app` | `bar_app` |

A script that does not exist yet shows black glass with its name, so just create the file. Other desks (ramp, airfield, flow, systems, boss): use the same frame and the same scale if you can;
with another scale pass `k = 0.45 / your millimetres per pixel` as the last argument of every part.

## Colours (one table at the top of ui/kit.gd)
`BG` glass, `UP` `UP2` `UP3` three greys above it (dead key, key or filled blank, under the pointer), `LINE` the hairline, `LINE2` marks and tracks, `TEXT` `DIM` `FAINT`.
`ARR` arriving, `DEP` departing, `WAIT` waits for you, `BAD` danger, `GO` free or good, `ON` selected or on. Text on a filled colour: `UiKit.ink(colour)`. Maps: `M_...`.
The old names (`RAISED`, `ACCENT`, `WARN`, `ALERT`, `GOOD`, ...) still work and point at these.

## Text sizes
`S_TITLE` 33, `S_CALL` 36, `S_VALUE` 31, `S_FACT` 27, `S_KEY` 26, `S_HEAD` 25, `S_SMALL` 23 (nothing smaller), `S_SAY` 35 and `S_HEARD` 29 for speech, `S_BIG` 54, `S_STAT` 38, `S_CLOCK` 62. Three per screen.

## A whole screen
```gdscript
extends PanelCommon                       # calm refresh, sleeps when nobody looks, position_id
var keys: UiKit.Keys
func build() -> void:
    keys = UiKit.Keys.new([{"id": "mine", "text": "Mine"}, {"id": "all", "text": "All"}], "mine"); keys.place(self)
    keys.picked.connect(func(id): queue_redraw())
func paint() -> void:                     # the black glass is already there
    UiKit.top(self, size.x, "Planes", "3 with you")
    UiKit.headline(self, 84, size.x, "27R", "landing", "VTX616 on it", UiKit.ARR)
    UiKit.strip(self, Rect2(16, 130, size.x - 32, UiKit.STRIP_H), {"call": "VTX616", "side": "arr", "a": "Boeing 747-8", "b": "heavy, to stand 52", "value": "74 kt"})
    # body from y = UiKit.TOP_H to size.y - UiKit.KEYS_H
```

## Parts (all static, first argument = the Control that draws)
| Part | Call |
|---|---|
| Top line | `top(ci, width, "Talk", "118.300", 1.0, UiKit.TEXT, UiKit.GO)` the last one is a small light before the fact |
| Headline of a group | `headline(ci, y, width, "27L", "take-off", "Free", UiKit.GO)` takes 44 px |
| Key row | `UiKit.Keys.new([{id, text}], "on_id").place(self)`; `picked(id)`, `keys.on = id`, `keys.key(id)`; a switch: `{"radio": false}` and `keys.light(id, true)` |
| Key by itself | `UiKit.Btn.new("Open", UiKit.Btn.NORMAL, UiKit.S_KEY)`, `PRIMARY` = white; only drawn: `key(ci, rect, "Off", UiKit.KEY_ON)` (`KEY_OFF ON DEAD WAIT BAD HOT DOWN`) |
| Plane in a list | `strip(ci, rect, {call, side, a, b, value or quiet or pill, on, hot, dim})` 96 px high, 100 px apart |
| Waits for you | `pill(ci, Vector2(right_edge, middle), "0:53")` returns its rect; `UiKit.BAD` as 5th argument for danger |
| Blank in a sentence | `blank(ci, baseline, "heading ?", UiKit.KEY_WAIT)`, filled: `KEY_OFF`; returns its rect |
| Bar | `bar(ci, rect, 0.6, UiKit.TEXT)` 12 px high |
| Caption and value | `status(ci, top_left, "Wind", "270 at 9")` returns the width |
| Wind arrow | `wind(ci, centre, 46, from_degrees, knots)` |
| Plane | `plane(ci, centre, degrees, UiKit.ARR, 40.0, ac.type)` true outline of the type, `plane_px(type)` a good length |
| Label on a map | `tag(ci, Rect2(p, UiKit.tag_size("BLW769", "ready")), "BLW769", "ready", "dep", true)` |
| The way ahead | `dots(ci, points)` |
| Voice | `wave(ci, rect, levels, heard)` |
| Soft movement | `y = UiKit.glide(y, goal, delta)` |

`UiKit.text` and `UiKit.label` draw words (`label` shrinks and trims to fit its rect: if it does, choose shorter words). Always use them, the audit listens there.

## Map of the field
```gdscript
var field := KitField.new()
field.fit(Rect2(0, 78, size.x, 760))                     # whole field, stretched north to south
field.look(rect, Vector2(1350, -330), 900.0)             # or 900 m around one place, true to scale (put it in a Control with clip_contents)
field.draw(self, {"busy": {"09L/27R": true}, "use": ["27R", "27L"]})   # also closed {pair: true}, letters, stands, terminal
field.plane(self, ac, UiKit.ac_color(ac), 40.0, ac == Game.selected)   # the right place, direction, type and size
field.way(self, ["H_A1", Vector3(0, 0, -220)])           # nodes or places in the world as dots
var world := field.back(mouse)                           # and back
```
The field does not change while you look at it: draw it in a child Control of its own and redraw that only when a runway changes.

## The metal strip with real controls (core/control_strip.gd)
No keys at the bottom of the glass. A screen says which controls it wants, and gets a real metal strip under it: engraved, screwed on, lit, with weight and a click. It works walking up (E, Q), sitting with the
pointer and leaning in (the picture shows glass and strip; the pointer drags and turns, the wheel turns, Return presses, 1 to 6 press the keys). Nothing else to do: `PanelScreen` builds it from this table.
```gdscript
func controls() -> Array:
    return [
        {"kind": "list", "id": "pick", "text": "Turn: next plane", "write": step, "press": choose},          # step(+1 or -1), a push or Return calls choose
        {"kind": "turn", "id": "show", "text": "Show", "names": ["Mine", "All", "Later"], "values": ["mine", "all", "later"], "read": func(): return show, "write": set_show},
        {"kind": "switch", "id": "labels", "text": "Labels", "read": func(): return labels, "write": set_labels},
        {"kind": "knob", "id": "zoom", "text": "Zoom", "min": 1.0, "max": 6.0, "step": 0.25, "read": func(): return zoom, "write": set_zoom},
        {"kind": "key", "id": "sort", "text": "Sort", "press": sort, "lamp": func(): return "wait" if unsorted else ""},   # "" "on" "wait" "bad"
        {"kind": "bright"}]                                                                                  # the brightness knob is ready made
```
Several keys in a block: `{"kind": "keys", "cols": 3, "keys": [{"id", "text", "press", "lamp"}, ...]}`. The long white key at the foot: `{"kind": "wide", "id": "send", "text": "Transmit", "press": send}`.
`read` is asked five times a second, so the control follows when the screen changes by itself. Room: a knob 40 mm, a turn switch 60 to 80 mm, a toggle 25 mm, a key 22 mm or more; the suite `strip_look` finds what
does not fit and makes a picture (`--out=dir`). In the program: `panel.strip.control("zoom")` is a `Hw`, `.turn(1)`, `.push()`, `.value`.

## Check your screen
`tests/panels_audit_test.gd` photographs any screen in the running game and finds text that overlaps, is cut off or too small:
`godot --path . --audio-driver Dummy --fixed-fps 10 --resolution 320x180 --rendering-method forward_plus res://tests/runner.tscn -- --suite=panels_audit --mods=airfield,aircraft,tower,systems,field,interior,startup --states=picked,storm --only=gates_gnd --out=/some/dir`
