# One screen for each desk

The owner, 31 December: "the screens everywhere are too confusing, please find a way to integrate the radar and the comms screen, maybe make each station one long screen, i dont know, its up to you". He has played the game for a week. He is right: a desk has eight pieces of glass, and the list of planes, the map and the radio stand on three different ones. One leans in to the map, sees who wants something, leans back, leans in to Talk, and has lost the map.

## What it becomes
One long glass per desk, `work_twr`, `work_gnd`, `work_app`, `work_del`: 2400 x 1040 points, 1.08 x 0.468 m, no taller than now (the runway above it must stay in view from the chair). Leaned in, it fills a usual monitor from side to side, and everything one needs for a plane is in one view:

    | time, wind, runways, the one warning ............................................. one line across, 56 |
    | Planes 470      | the map 1290                                   | Talk 640                          |
    | who calls first | Tower, Ground: the field from above, the final | the plane that is chosen: who it  |
    | then the others | Approach: the radar                            | is, what it said, what it wants   |
    | one line: who,  | Delivery: the flight plan of the chosen plane  | what you can say, the blanks, the |
    | what it wants,  | the plane that speaks has its words beside it  | sentence as it will be spoken     |
    | since when      | the plane that is chosen is the brightest      | "Say it"; below: last three lines |

- One plane is chosen in all three parts at the same moment, wherever one touches it. Touching a plane that calls chooses it AND opens the answer to what it asked.
- What is said on the radio stands beside the plane on the map for as long as it is spoken, and in the three lines under Talk. Nobody has to look for who spoke.
- What an order needs from the map is taken from the map: a taxi route by touching taxiways, a holding point, a gate, a heading by pulling from the plane. The blank in the sentence fills while one does it.
- Quiet: hairlines between the parts, no boxes in boxes, one accent colour, orange only for "somebody waits for you", red only for danger. Every word can be read leaned in on a 1920 x 1080 monitor. No abbreviation that the game has not explained.
- Nothing is lost: every order, page, option and key that exists today must still be reachable (the plane's details, all pages of Talk, cocking a strip, blocking a runway, Air for the Tower: a switch Field | Air over its map, routes, ranges, layers). Rarely used things may go one touch deeper.

## The rest of the desk
- The three status bars above go: their content is the top line. The glass beside it (right face) stays for looking only: Tower: Air. Ground: Gates. Approach: Landing order. Delivery: Departures. The radio panel with its real knobs (left face) stays and becomes what it looks like: volumes, the other frequencies, the standby radio.
- The middle face of the desk becomes wide enough for the long glass, the side faces narrower (tools/make_station_desk.py makes desk, places and light). The real controls under the glass (knobs for zoom, brightness ...) stay under it.
- Boss mode, the tutorial, the guidebook, the start-up, faults, cameras and tests know the screens by their names (strips_x, asde_x, radar_x, command_x, bar_x ...). Look for all of them. A fault of one computer darkens the part it feeds, not the whole glass.

## Content, places and look are three different things
- **What it shows and how it works**: the parts. `panels/work.gd` holds them together (one plane chosen everywhere, the answer that opens by itself, the words beside the plane) and knows no place and no colour. The parts: `top` (work_top.gd), `planes` and, if wanted apart, `waiting` (strips.gd), the map `field` / `air` (surface.gd, radar.gd), `order` and, if wanted apart, `say` (command_long.gd: any of the pieces who, said, answer, say), `radio` (work_radio.gd), `desks` (work_desks.gd), `modes`.
- **Where it stands**: a layout. `panels/work_layout.gd` is the one with three columns; `panels/work_layout_map.gd` has the map from edge to edge with the answer beside the chosen plane. A layout is a file with rectangles; `place()` is asked again when something changes, or ten times a second when a part goes with a plane. `need("order")` says how high a part wants to be, `spot(plane)` where a plane is, `beside(...)` finds the place next to it that covers least. The layout is named in the panel registry (`ctx.layout`).
- **What it looks like**: `ui/style.gd`, for every screen of the game: letters, colours, sizes, lines, the shape of a row, a key, a blank, a plane and its label. Another look is a copy of it, named in the line `const Style` of `ui/kit.gd`.

A picture of a layout: the suite `work` with `--out=DIR --shots=speak --layout=res://panels/work_layout_map.gd`.
