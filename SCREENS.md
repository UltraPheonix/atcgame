# One look for every screen: a real control room, not a game

**Targets: `docs/screens/tower_station.jpg` and `docs/screens/boss_desk_busy.jpg`.** The HTML beside them (`pro.css`, `pro.js`, `hw.js`, `tower.html`, `boss.html`) holds the exact colours, sizes and distances.
Match them, then make them better.

What the owner said, newest first: "Can you make the buttons at the bottom **real dials and not digital**" - "The screens look a bit **too game like**, make it even better" - "I like 2 (black glass), each station can have
multiple screens" - about the old ones: "it's confusing and I don't like it, it looks sloppy."

## What makes it look real instead of like a game
- **Dense and exact, in a grid.** Rows with thin hairlines (`LINE`) and fixed columns with a small grey caption over each value, as in real strip systems. No floating rounded cards, no big coloured pills, no thick filled labels. Corners 0 to 3 px.
- **Colour is quiet:** arriving is a dull sand, departing a dull blue, both as a 6 px edge, as type or as a symbol, never as a filled block. Orange only for "needs you", red only for danger, with a dark tinted cell behind it instead of a glowing pill.
- **Maps like real radar:** taxiways with an edge line and a darker inside, centre lines, red stop bars, piano keys at the runway ends, compass ring with ticks, range rings with numbers, coast line, history dots, a one-minute line ahead, **labels without boxes**: callsign and one line, thin leader line, dark halo. A scale. A second small window for the busiest place and the approach seen from the side.
- **Facts a professional wants:** route, squawk, wake class, stand, time since the call, seconds on the clock, state of the sensors. Always true, never decoration.
- Nothing moves without a reason. No glow, no gradients on the glass, no icons where a word is clearer.

## Real controls: no key rows on the glass
Under every screen sits a **metal strip with real controls** of `systems/hardware` (`Hw`: knob, rotary, toggle, button, button_latch, key), screwed on, engraved in white, with lamps, shadow, weight and a click. They replace the row of keys at the bottom of the screens completely.
- One of several = a turn switch with engraved positions (range, view, whose planes). On or off = a small metal toggle. An action = a real key with a lamp. An amount = a ribbed knob (zoom, brightness, volume, heading, altitude, speed). Walk through a list = a big knob that moves the white frame (planes, incidents, people, systems); pressing it chooses.
- **Radio:** six keys for the usual orders with a lamp on the one that fits, a knob for the number that is missing (heading, altitude, speed: turning it fills the blank and the sentence), volume, and one long white key **Transmit**.
- What lies **on** the glass is still touched there: a plane, a place on the map, a blank in the sentence, a bar in the plan. Both ways lead to the same command.
- **They work in every way of playing:** walking up and pressing E or Q, sitting and pointing, and **leaning into a screen**: then the strip is in the picture too and can be clicked, dragged and turned with the wheel or two fingers; Q and E turn, Return presses. The number keys 1 to 6 press the six keys of a strip.
- The control always shows the truth: if the screen changes by itself, the switch follows (`Hw.bind`). In the dark the engraving is lit from behind, dimmed by the brightness knob. Without power the lamps are off and the screen is dead, but the switch still moves.
- **Boss desk: different.** Its screens have no strips; all its controls are on the console in front of the chair (BOSS.md, last chapter, `boss/console.gd`).
- A screen says what it wants in one table: `func controls() -> Array` returns `[{kind, id, text, values, read, write, at}]`; one shared part (`core/control_strip.gd`) builds the strip, places it under the glass and joins both. No screen builds hardware itself.

## The station
Every station has **two matching screens**, and the voice panel at the left: the **map** in front of the chair, 2400 x 1040, and the **radio** at the right, 860 x 1040, both with 0.45 mm per pixel. One plane is
chosen on both, wherever it was touched. ONE_SCREEN.md says what stands where; they are tilted up about 35 degrees from flat, and their top edge stays below the line from the seated eye to the near runway.
- **Map:** one line on top (time, wind, information, the one warning; a touch opens the rest), at the left edge who waits and who comes next, the map, the card with the usual answer beside the chosen plane, at the foot what you will say and the last call.
- **Tower:** the field with the last ten miles of each runway, or the air. **Ground:** the field with the ways. **Approach:** the air. **Delivery:** the gates and the four ways out.
- **Radio:** what was said, the chosen plane, every part of the order, the whole sentence, "Say it".
- **Ramp, Airfield, Flow, Systems, Monitoring:** the same frame with their own middle screens. **Boss:** as in its picture, at the owner's desk and, larger, on the wall of the operations room.
- Things used now and then (lights, runway direction, crash alarm, information recording, radio sets) stand on the side desks in the same look, never between the main screens. Real knobs and switches stay real.
- Papers, mugs and lamps keep clear of all screens.

## Rules
1. **One question per screen.** What the screen is for stands at the top left in one or two words. The most important thing is the largest. Everything else is one touch away or gone.
2. **Three parts, always:** top line (name, one fact, time), the glass, and the metal strip with the real controls under it (at most seven). Nothing else has a fixed place.
3. **Read from the chair** without leaning in: callsign, state and any warning have capitals of at least 5 mm, everything needed for work 3.2 mm, nothing under 2.6 mm. Three text sizes per screen, not seven.
4. **No boxes in boxes.** Group by headline rows and hairlines. Fill only the chosen row, a blank and a cell that needs you.
5. **Colour means one thing.** Dull sand = arriving, dull blue = departing, orange = needs you, red = danger, green = good, violet = vehicles, white = chosen. All else is black, three dark greys, white and two light greys.
6. **A thing to touch looks like it** (a dark cell with a light edge inside the sentence or the plan) and a fact never does. Everything else to press is real metal below.
7. **A fact has one home.** Other screens show it only when it is needed there to decide.
8. **Words:** whole words, plain English, sentence case. "Slowing", "6 miles out", "Ready 1:19". Codes only where real controllers use them and the player has learned them.
9. **Calm:** things keep their place. Only orange and red may pulse, slowly. A new strip slides in; nothing jumps.
10. All colours, sizes and shapes come from `ui/kit.gd`; no numbers of colour in the panels. What they look like stands in one file, `ui/style.gd`: another look is another file like it, named in one line at the top of `ui/kit.gd`.
11. Night and age: the brightness knob and the reflections of core/screen.gdshader still apply; day and night must both be readable.

Maps: see above. White numbers of the direction in use, planes as true silhouettes, the way ahead of the chosen plane as a white dashed line, a runway with a plane on it with a sand edge. The field may be stretched north to south so that it fills the screen.
