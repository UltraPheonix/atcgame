# How the game should look

**One sentence:** a warm, quiet room high above a huge living landscape, where the light is always doing something.

## Principles
1. **Light first.** Low, warm sun and cool shade; at night small pools of warm light in a blue-black world. Noon is the exception, not the standard: shifts start at hours with good light unless the player chooses otherwise.
2. **Depth in layers.** Something near (mug, desk edge, window frame), something in the middle (apron, a taxiing jet), something far (bay, bridge, mountains, a line of landing lights). Haze separates the layers.
3. **A small palette.** Inside: oak, charcoal, wool grey, brass, one plant green. Outside: sea blue, dry-grass gold, warm concrete. Bright colours belong to aircraft, lights and signals, so the eye goes where the work is.
4. **Real materials.** Wood has grain and worn edges, metal has fine scratches, carpet has pile, concrete has stains, glass has reflections and drops. No surface is one flat colour.
5. **Everything moves a little.** Grass in the wind, flags, gulls, cloud shadows, heat over the runway, steam from a mug, rain running down the glass, the radar turning.
6. **The rush is a show.** Six sets of landing lights in the dusk like beads on a string, spray behind a heavy jet, strobes reflecting in wet concrete.
7. **Screens glow, they do not shout.** Dim, crisp, calm colours that light the desk and hands.

## Viewpoints to photograph
cab_door (first look on arriving), tower_desk (seated), desk_close (keyboard, mug and screen), radar_room, cab_back (kitchen and stairs), walkway, window_rain, window_night, runway_edge, gate_close, final_approach (from a landing jet), aerial, hut_door, hut_desk, small_tower_desk, regional_desk, menu.
Hours: 06:10 mist, 09:00, 13:00, 18:40 golden, 20:20 blue dusk, 23:00, plus rain, storm and fog.

## Measured on an Apple M4 Max (native app, 1920x1080, high, 90 % traffic)
112 frames a second at sunset, 108 on a rainy night. The target is 60, so there are about 7 ms a frame to spend on beauty. Spend them on, in this order: light inside the cab, clouds, grass, reflections, people.

## Known weak points (seen in the running game on a real graphics chip)
1. **The cab is nearly black at sunset and dusk**, even with the room lights full. The warm sky must light the ceiling and desks, the ceiling lights must be worth switching on, and the eye should adjust between inside and outside.
2. **Clouds:** a woven dot pattern on their lit edges, boxy shapes overhead. More steps, better noise and smoothing over time.
3. **Rainy night shows stars** between broken clouds. Rain needs a closed, low, softly lit cloud deck.
4. **Grass is one flat dark sheet** from the ground. Needs blades near the camera, mown stripes, patches of colour, flowers, worn edges beside the pavement.
5. **Orange markers and windsocks glow** as if lit from inside. They are painted, not lamps.
6. **Yellow signs are shapeless blobs** at night from the tower.
7. The tower roof has no top face when seen from above.
8. The cab reads grey and empty: no people, few personal things, flat floor.
9. Command screens on the desks are still blank.
10. The 747 title is cut by the wing.

Photograph with `tests/tour_test.gd` (film and stills) after every visual change.
