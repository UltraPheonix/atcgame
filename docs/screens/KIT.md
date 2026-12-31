# The kit: how to build a screen

`ui/kit.gd` (`UiKit`), `ui/kit_field.gd` (`KitField`) and `ui/kit_labels.gd` (`KitLabels`). Every colour, size and shape comes from here: **no `Color("...")` in a panel.** What they look like (letters, colours, sizes, thickness of lines, the shape of a row, a key, a blank, a plane and its label) stands in `ui/style.gd` alone; a new look is a copy of that file, named in the line `const Style` of `ui/kit.gd`. The rules are in `SCREENS.md`,
the targets are `tower_station.jpg` and `boss_desk_busy.jpg` beside this file, all parts in one picture: `kit.jpg` (made by the suite `kit_look`, `--out=dir`).
The look: grids with 2 px hairlines, a small grey caption with its value, no round corners, no coloured buttons. Orange only for what needs the player now, red only for danger.

## Station screens
All four stations have the same frame. **0.45 mm per pixel**, every main screen is 1040 pixels high, so all text has the same size everywhere. Sizes and ids are in `core/panel_registry.gd`:

| | map 2400 x 1040 | radio 860 x 1040 | voice panel |
|---|---|---|---|
| Delivery | `work_del` | `talk_del` | `voice_del` |
| Ground | `work_gnd` | `talk_gnd` | `voice_gnd` |
| Tower | `work_twr` | `talk_twr` | `voice_twr` |
| Approach | `work_app` | `talk_app` | `voice_app` |

The parts of a map glass are files of their own (`panels/work_*.gd`), put together by `panels/work.gd`. The radio glass is `panels/command.gd` with the page `panels/talk_page.gd`. The screens from before (`strips_*`, `asde_*`,
`radar_*`, ...) stand on no desk any more; some of their scripts are what the new ones are built on.

A script that does not exist yet shows black glass with its name, so just create the file. Other desks (ramp, airfield, flow, systems, boss): use the same frame and the same scale if you can;
with another scale pass `k = 0.45 / your millimetres per pixel` as the last argument of every part.

## Colours (one table at the top of ui/style.gd)
`BG` glass, `UP` top line and headlines, `UP2` the chosen row, `UP3` on or under the pointer, `LINE` the hairline, `LINE2` edges and scales, `ON` white (callsigns, titles, chosen), `TEXT`, `DIM` captions, `FAINT`.
`ARR` arriving, `DEP` departing, `CAR` vehicles, `WAIT` needs you (ground `WAIT_BG`), `BAD` danger (`BAD_BG`), `GO` free or good. Maps: `M_...`.
The old names (`RAISED`, `ACCENT`, `WARN`, `ALERT`, `GOOD`, ...) still work and point at these.

## Text sizes
`S_TITLE` 23, `S_CALL` 31, `S_VALUE` 27, `S_SAY` 25, `S_HEARD` 23, `S_KEY` 22, `S_FACT` 21, `S_HEAD` 20, `S_SMALL` 19 (captions), on maps 17 to 21, `S_STAT` 36, `S_CLOCK` 46.
Heights: `TOP_H` 50, `BAY_H` 36, `STRIP_H` 82, `FIELD_H` 58. Text starts `SIDE` 18 from the edge.

## A whole screen
```gdscript
extends PanelCommon                       # calm refresh, sleeps when nobody looks, position_id
func controls() -> Array: return [...]    # the metal under the glass, see below. No keys on the glass.
func paint() -> void:                     # the glass is already there
    UiKit.top(self, size.x, "Tower", "3 on your frequency")
    UiKit.headline(self, 50, size.x, "27R arrivals", "next in 2:46", "spacing 4.1 miles")
    UiKit.row(self, Rect2(0, 86, size.x, UiKit.STRIP_H), [{"head": true, "w": 186, "val": "VTX616", "cap": "Boeing 747-8"},
        {"w": 92, "cap": "Stand", "val": "52"}, {"w": 104, "cap": "Wake", "val": "Heavy"}, {"cap": "Rolling out", "val": "74 kt"}], {"side": "arr"})
```

## Parts (all static, first argument = the Control that draws, last one = scale k)
| Part | Call |
|---|---|
| Top line | `var free := top(ci, width, "Ground radar", "Whole field, 6 moving")`; the clock stands at the right, another word: `..., 1.0, UiKit.DIM, Color.TRANSPARENT, "Receiving", UiKit.DEP)` |
| Lights with a word | `lights(ci, free[1], 25, [["Primary", UiKit.GO], ["Transponder", UiKit.BAD]])` from right to left |
| Headline of a group | `headline(ci, y, width, "27L departures", "next slot now", "3 waiting")` |
| Row of a grid | `row(ci, rect, [{head, w, val, cap}, {w, cap, val, wait, bad, col}, ...], {side, on, hot, dim})` widths in pixels, the last cell takes the rest |
| Short row | `strip(ci, rect, {"call": "MBA385", "side": "arr", "a": "Airbus A320", "b": "Holding at M", "pill": "0:53"})` |
| Row of a form | `var rects := field(ci, y, width, "Heading", "choose", {"wait": true, "choices": ["runway", "250", "290"], "picked": -1, "hot": -1})` |
| Blank in a sentence | `blank(ci, baseline, "heading ___", UiKit.KEY_WAIT)` returns its rect |
| A choice on the glass | `key(ci, rect, "Off", UiKit.KEY_ON)` (`KEY_OFF ON DEAD WAIT BAD HOT DOWN`); working by itself: `UiKit.Btn.new("Open", UiKit.Btn.NORMAL, UiKit.S_KEY)` |
| Bar | `bar(ci, rect, 0.6, UiKit.TEXT)` |
| Caption and large value | `status(ci, top_left, "Altimeter", "30.01", UiKit.ON, 1.0, true, "falling")` returns the width |
| Wind | `wind(ci, centre, 46, from_degrees, knots, 1.0, runway_degrees)` |
| Compass | `compass(ci, centre, radius, inside)` ticks and numbers, only what lies inside the rect |
| Distance rings | `rings(ci, centre, pixels_per_mile, [2, 4, 6, 8, 10], inside)` |
| Where it has been | `trail(ci, [newest, ..., oldest], colour)` |
| Target on a radar | `target(ci, p, colour, 1.0, chosen)` |
| Scale | `scale_bar(ci, left_end, field.s)` finds the length itself |
| Second window | draw a map in a child Control with `clip_contents`, then `inset(ci, rect, "27L, east end")` |
| Final from the side | `final_view(ci, rect, "Final 27R, miles", 10)`, a plane at its true height: `final_at(rect, miles, feet, 10)` |
| Plane | `plane(ci, centre, degrees, UiKit.ARR, 30.0, ac.type)` true outline, `plane_px(type)` a good length |
| Dashed line | `dash(ci, points, colour, 2.0, 7.0, 6.0)`; the way ahead: `field.way(...)` |
| Voice | `wave(ci, rect, levels, heard)` |
| Soft movement | `y = UiKit.glide(y, goal, delta)` |
| Hairlines | `hline(ci, x0, x1, y)`, `vline(ci, x, y0, y1)` |

`UiKit.text` and `UiKit.label` draw words (`label` shrinks and trims to fit its rect: if it does, choose shorter words). Always use them, the audit listens there.

## Map of the field
```gdscript
var field := KitField.new()
field.fit(Rect2(0, 50, size.x, 690))                     # whole field, stretched north to south
field.look(rect, Vector2(1550, -350), 600.0)             # or 600 m around one place, true to scale
field.draw(self, {"busy": {"09L/27R": true}, "use": ["27R", "27L"]})   # also closed, bad {pair: true}, letters, stands, numbers, terminal
field.plane(self, ac, UiKit.ac_color(ac), 30.0, ac == Game.selected)   # the right place, direction, type and size
field.car(self, vehicle.pos)                             # an open violet square
field.way(self, ["H_A1", Vector3(0, 0, -220)])           # nodes or places in the world as a dashed line
field.stop_bar(self, "H_A1", UiKit.GO, 4.0)              # one holding point in another colour
var world := field.back(mouse)                           # and back
```
The field does not change while you look at it: draw it in a child Control of its own and redraw that only when a runway changes.

## Labels that never overlap (ui/kit_labels.gd)
```gdscript
var labels := KitLabels.new()
func paint() -> void:
    labels.begin()
    for ac in planes: labels.add(ac.id, field.m(ac.pos), ac.callsign, "B748 74 kt", UiKit.ac_color(ac), {"on": ac == Game.selected, "r": 16.0})
    labels.solve(field.rect.grow(-6), step, field.solid())           # step = seconds since the last time; labels glide
    labels.draw(self)                                                # thin leader lines first, then the words
var id = labels.at(mouse)                                            # which label is under the pointer
```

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
Several keys in a block: `{"kind": "keys", "cols": 3, "keys": [{"id", "text", "press", "lamp"}, ...]}`. The long white key at the foot: `{"kind": "wide", "id": "send", "text": "Send", "press": send}`.
The bar under the radio glass: `{"kind": "bar", "id": "say_it", "text": "Say it", "note": "Space key", "ready": can_send, "press": send}`; it is lit while `ready` says so, and `text` may be a function.
`read` is asked five times a second, so the control follows when the screen changes by itself. Room: a knob 40 mm, a turn switch 60 to 80 mm, a toggle 25 mm, a key 22 mm or more; the suite `strip_look` finds what
does not fit and makes a picture (`--out=dir`). In the program: `panel.strip.control("zoom")` is a `Hw`, `.turn(1)`, `.push()`, `.value`.

## The desk under the screens (tools/make_station_desk.py)
One curved desk for all four stations: `assets/tower/station_desk_two.glb`, with the voice panel at the left, the map in the middle and the radio at the right. `STAND` says where each desk stands. After a change of a place
only: `python3 tools/make_station_desk.py --places` writes `tower/station_places.gd` and the screens in `tower/layout.gd`; without `--places` it also makes the model with its light. Never change those by hand.

| Check | Suite |
|---|---|
| no glass over another one or over a metal strip, the order of A and D | `station_order` |
| nothing in front of a screen or a switch | `clear_view` |
| what both glasses do, no label on another one | `work --desk=GND` |
| the radio glass: every order and every word can be reached and read, the longest sentences | `talk --desk=GND` |
| words | `station_look --pos=gnd`, `panels_audit --only=... --states=calm,busy,picked,storm,fault,night` |

## Check your screen
`tests/panels_audit_test.gd` photographs any screen in the running game and finds text that overlaps, is cut off or too small:
`godot --path . --audio-driver Dummy --fixed-fps 10 --resolution 320x180 --rendering-method forward_plus res://tests/runner.tscn -- --suite=panels_audit --mods=airfield,aircraft,tower,systems,field,interior,startup --states=picked,storm --only=gates_gnd --out=/some/dir`
