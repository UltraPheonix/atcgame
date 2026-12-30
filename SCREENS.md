# One look for every screen

**Targets, chosen by the owner ("I like 2, but make it much better, each station can have multiple screens"): `docs/screens/tower_station.jpg` and `docs/screens/boss_station.jpg`.** Black glass, white type,
colour only where it means something. The HTML beside them (`kit.css`, `lib.js`, `tower.html`, `boss.html`) holds the exact colours, sizes and distances: match them, then make them better.

The owner about the old ones: "it's confusing and I don't like it, it looks sloppy." What was wrong: dark navy cards of equal weight everywhere, a different arrangement on every screen,
text too small to read from the chair, orange for "arriving" and also for "warning", the same fact on four screens, five screens of five sizes pushed together on one desk.

## The station
Every station has **several matching screens** in the same order: **Planes** - **Ground** - **Air** - **Talk** in one row, and one long low **status bar** above them (time, wind, altimeter, visibility,
clouds, both runways, information letter, the one warning that matters). Same height, edges in one line, 12 to 15 mm apart, same slim black bezel, the row bent a little around the chair and tilted up
about 35 degrees from flat so that no screen is seen edge-on; the top edge of the bar stays below the line from the seated eye to the near runway. Widths follow the target picture.
- **Tower:** Planes, Ground, Air (10 miles), Talk. **Ground:** Planes, Ground (large, with route drawing), Gates, Talk. **Delivery:** Planes, Flight plan, Map of departures, Talk. **Approach:** Planes, Air (large), Weather and landing order, Talk.
- **Ramp, Airfield, Flow, Systems, Monitoring:** the same frame with their own middle screens. **Boss:** as in its picture, at the owner's desk and, larger, on the wall of the operations room.
- Things used now and then (lights, runway direction, crash alarm, information recording, radio sets) stand on the side desks in the same look, never between the main screens. Real knobs and switches stay real.
- Papers, mugs and lamps keep clear of all screens.

## Rules
1. **One question per screen.** What the screen is for stands at the top left in one or two words. The most important thing is the largest. Everything else is one touch away or gone.
2. **Three parts, always:** top line (name, one fact, time where it helps), body, one row of at most five keys at the bottom. Nothing else has a fixed place.
3. **Read from the chair** without leaning in: callsign, state and any warning have capitals of at least 5 mm, everything needed for work 3.2 mm, nothing under 2.6 mm. Three text sizes per screen, not seven.
4. **No boxes in boxes.** Group by space and a headline; at most one hairline. Fill only what is a plane (strip), a key, a blank or a warning.
5. **Colour means one thing.** Sand = arriving, light blue = departing, orange fill = waits for you, red fill = danger, green = free or good, white = selected or the key that is on. All else is black, two dark greys, white and two light greys. No glow, no gradients, no cyan, no outlines round groups.
6. **A key looks like a key** (dark grey, rounded, all in the bottom row or clearly in the sentence) and a fact never does. The key that is on is white with black text; Transmit is the largest white key.
7. **A fact has one home.** Other screens show it only when it is needed there to decide.
8. **Words:** whole words, plain English, sentence case. "Slowing", "6 miles out", "Ready 1:19". Codes only where real controllers use them and the player has learned them.
9. **Calm:** things keep their place. Only orange and red may pulse, slowly. A new strip slides in; nothing jumps.
10. All colours, sizes and shapes come from `ui/kit.gd`; no numbers of colour in the panels. The palette is one table, so the look can be changed in one place.
11. Night and age: the brightness knob and the reflections of core/screen.gdshader still apply; day and night must both be readable.

Maps: black ground, dark grey taxiways, lighter runways, white numbers of the direction in use, planes as true silhouettes, the way ahead of the selected plane as white dots, a runway in use tinted sand. The field may be stretched north to south so that it fills the screen.
