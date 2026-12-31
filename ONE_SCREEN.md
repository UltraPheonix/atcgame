# Two glasses for each desk

The owner, 31 December: "the screens everywhere are too confusing, please find a way to integrate the radar and the comms screen, maybe make each station one long screen, i dont know, its up to you". Out of several
drawings he chose this one: the big map with the orders beside the chosen plane, and the full radio screen right next to it for complex calls. The drawings had a map glass of 2400 x 1040 and a radio glass of 860 x 1040.

## The map glass: `work_twr`, `work_gnd`, `work_app`, `work_del` (panels/work.gd)
    | time, wind, information ................................................ the one warning |  work_top.gd
    | Waiting for you |                                                                       |  work_list.gd
    | who, what, how  |   the map: work_field.gd (Tower, Ground), work_air.gd (Approach,      |
    | long            |   Tower on the switch Field | Air), work_gates.gd (Delivery)          |
    | then who comes  |   beside the chosen plane a card with at most four keys: work_card.gd |
    | next            |                                                                       |
    | what you will say ............................................ the last call on the radio |  work_foot.gd

## The radio glass: `talk_twr`, `talk_gnd`, `talk_app`, `talk_del` (panels/command.gd with talk_page.gd, talk_gnd.gd, talk_app.gd, talk_del.gd)
What was said, the chosen plane, one row for each part of the order, the sentence in full, "Say it". Every order and every part of it can be reached here. Its look will be exchanged: a new page is one file, named in
`core/panel_registry.gd` ("ctx": {"page": ...}).

## What holds for both
- One plane is chosen on both glasses at the same moment, wherever one touches it: on the map, in the list, in the conversation. Touching a plane that calls opens the usual answer; its key is the white one.
- What is built on one glass shows on the other: both read `ui/composer.gd`.
- No fact twice on one glass. No label on another one or on a plane; a name that finds no room is left out.
- What speaks against an order stands there as a fact ("NTC272 is lined up on 27L"), never as advice.
- Orange is "somebody waits for you", red is danger, white is what is chosen and what happens next.
- A fault of one computer takes away the part it feeds, not the whole glass: without a radar the map says so and the list goes on.
- A glass is drawn again only when something on it has changed, planes that move at most ten times a second. `station_speed --play` measures it.

## Three different things
- **What it shows and how it works**: the parts named above. What a pilot usually gets as an answer: panels/work_answers.gd.
- **Where it stands**: the rectangles at the top of panels/work.gd.
- **What it looks like**: `ui/style.gd`, for every screen of the game.

A picture with real traffic: the suite `work` with `--desk=GND --out=DIR --shots=normal,talk,busy,trouble,nobody,orders,air,wind`.
