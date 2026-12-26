# tower/interior: what works inside the new cab and the operations centre

Geometry: `tools/make_interior.py`. Panel ids, sizes and contexts: `core/panel_registry.gd`. A panel is a Control: `setup(ctx)`, then `_ready()`; it lives in a
SubViewport of the registered size and gets real mouse events. Drawing helpers and colours: `UiKit`. Big type: these are read from 1 to 4 m away (wall screens 34 px and up).

- `wall_screen.gd` modes: wind, runways, arrivals, departures, field, systems, cctv, airspace, journal
- `cameras.gd` class `TowerCameras`: camera pictures of the real 3D world; `TowerCameras.it.view(name) -> Texture2D`, names in `NAMES`
- `live_table.gd`: the 2 m touch table on the deck: the airport from above plus orders to the airfield
- `flow.gd`: arrivals and departures on a time ladder per runway
- `ramp_map.gd`, `ramp_list.gd`: gates
- `power_screen.gd`, `network_screen.gd`: systems desk
- `interior.gd` class `TowerInterior`: everything that is not a screen (dials, timers, telescope, microphone, light scenes, replay button, board 2)

Every screen must survive `Game.building == null`, `Game.field == null` and an empty sky, and must cost under 0.3 ms per redraw on average.
