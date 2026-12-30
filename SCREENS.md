# One look for every screen (docs/screens/tower_desk.jpg is the target)

The owner about the old ones: "it's confusing and I don't like it, it looks sloppy." What was wrong: dark navy cards of equal weight everywhere, a different arrangement on every screen,
text too small to read from the chair, orange for "arriving" and also for "warning", the same fact on four screens, five screens of five sizes pushed together on one desk.

## The desk
Every desk has the same three main screens in the same order: **Planes** (left) - **Map** (middle, wider) - **Talk** (right). Same height, top and bottom edges in one line, 15 mm apart,
turned a little towards the chair, tilted up enough (about 35 degrees from flat) that they are not seen edge-on; the top edge stays below the line from the seated eye to the near runway.
Things used now and then (radio box, weather, lights, runways, alarm) stand on the side desks in the same style, never squeezed between the main three. The papers, mugs and lamps keep clear of all of them.
- **Planes**: strips. Groups in the order things happen (Tower: runway for landing, runway for take-off, crossing). A strip: callsign, type and one line of where or what, and at the right the one thing that matters now.
- **Map**: Ground / Air switch at the bottom (Approach: Air only, with a closer view), wind, altimeter and time at the top, the miles to the runway along the bottom edge.
- **Talk**: who, what the pilot said, the sentence with its blanks, two or three other things to say, Transmit. The radio (frequency, other desks, log, backup set) is one key away in the same place.

## Rules
1. **One question per screen.** What the screen is for stands at the top left in one or two words. The most important thing is the largest. Everything else is one touch away or gone.
2. **Three parts, always:** top line (name, one fact, time where it helps), body, one row of at most five keys at the bottom. Nothing else has a fixed place.
3. **Read from the chair** without leaning in: callsign, state and any warning have capitals of at least 5 mm, everything needed for work 3.2 mm, nothing under 2.6 mm. Three text sizes per screen, not seven.
4. **No boxes in boxes.** Group by space and a headline; at most one hairline. Fill only what is a plane (strip), a key, a blank or a warning.
5. **Colour means one thing.** Buff = arriving, blue = departing, orange fill = waits for you, red fill = danger, green = go or free, white outline = selected. All else is graphite and warm white. No glow, no cyan, no gradients.
6. **A key looks like a key** (raised, lighter) and a fact never does. The key that is on is light with dark text.
7. **A fact has one home.** Other screens show it only when it is needed there to decide.
8. **Words:** whole words, plain English, sentence case. "Slowing", "6 miles out", "Ready 1:19". Codes only where real controllers use them and the player has learned them.
9. **Calm:** things keep their place. Only orange and red may pulse, slowly. A new strip slides in; nothing jumps.
10. All colours, sizes and shapes come from `ui/kit.gd`; no numbers of colour in the panels. The palette is one table, so the look can be changed in one place.
11. Night and age: the brightness knob and the reflections of core/screen.gdshader still apply; day and night must both be readable.

Real systems this follows: electronic flight strips (buff and blue strips on grey), surface radar (dark map, light pavement), voice panels with large keys.
