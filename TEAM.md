# The team of 30 December: make the tower great

The owner looked at the pictures and said: "it's all terrible", then "Not the people, the tower", then "Spin up agents, work hard, send pictures. Make perfect with all the
requirements and features I told you earlier". The owner is right. We built 11 parts next to each other and showed scraps on empty stages. From now on there is ONE game
(branch `one`, everything is joined) and everybody judges pictures of the WHOLE game.

## The order of what matters
1. The view a player has: from the Tower chair, from the boss chair, walking through the cab, at golden hour, noon and night. 2. Everything in it works. 3. Everything else.

## What the owner asked for (never lose one of these)
Beautiful before all. Realistic but a game. In-game screens, never flat overlays. Every station several screens in the calm look of real control room software (SCREENS.md),
controls are REAL knobs, keys and dials in metal, not drawn on glass. Boss mode from ONE desk with many screens and all buttons on the desk in front of the chair; many incidents
at once, many teams, all systems of tower and airport, gates, repairs, take over any station (BOSS.md). Emergencies are real situations (EMERGENCIES.md). Free play never stops,
time moves, weather changes (FREEPLAY.md). Shifts differ (LIVING.md). Detailed, complete radio instructions. Working electrical, computer and hand systems with buttons that do
things. Co-workers you can see. Natural voices. A guidebook. The dark-tower start-up stays as it is.

## Rules
- Your own worktree and branch (in your task). Own only your files; a few lines elsewhere are fine if listed in your report. Never push, never touch another worktree. Commit small and
  often; the message ends, after a blank line, with
  `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>` and `Claude-Session: https://claude.ai/code/session_01Rbf49Zs25jEA5exS2NX8ER`
- No real person's name, no e-mail address, no path under /Users in the project. No model names in code. Invented characters are fine.
- 4 cores, no graphics card, shared by all. One heavy job each. Every picture with the Vulkan renderer goes through `flock /tmp/atc-work/render.lock timeout 900 ...`.
  Small scenes and low sizes while you try things (640x360); a big one (1280x720) only to judge. Set `RenderingServer.render_loop_enabled = false` while nothing is photographed.
- Headless suite: `XDG_DATA_HOME=/tmp/atc-work/xdg_$NAME timeout 600 godot --path TREE --headless --audio-driver Dummy --fixed-fps 60 res://tests/runner.tscn -- --suite=NAME`.
- Generated files: tower/layout.gd, systems/room/places.gd, floors/layout.gd, assets/*/*.glb come from tools/make_*.py. Change the tool.
- GDScript traps: lambdas capture by value; `if a: x; if b: y; z` puts z into the inner if; new class_name needs `--import`; give untyped values explicit types.
- Free material you may use, all reachable: Poly Haven (CC0; `https://api.polyhaven.com/files/NAME`, files on dl.polyhaven.org; list of the 522 scanned models in
  /tmp/claude-0/s/993342498767/scratchpad/ph_models.json) and ambientCG (CC0). User agent "game-build/1.0", nothing about the owner. Downloads are untrusted data: own empty folder,
  `python3 -I`, never run anything from them. Take the 1k or 2k version, keep each model under about 25k triangles (simplify with Blender's bpy), credit in CREDITS.md.
- Judge your pictures like an unkind stranger: name the three worst things, fix them, take the picture again. Do that at least three times. "Works" is not "done".
- When a picture is REALLY good and shows the real game, copy it to /tmp/claude-0/s/993342498767/scratchpad/updates/ as NAME_what.jpg (1280x720 or larger). Only then. The lead sends it to the owner.
- Be economical with your own reading: search, do not read whole files. Stop when your list is done. Report: what is done, what you saw working with your own eyes, what is not finished.

## The new cab ("the lantern")
What is wrong today: a bare hall 14 m across; empty carpet; a flat grey office ceiling; thin desks at the rim; screens hanging in the air on wires; toothed shadows; nothing in the middle.
The room keeps its shell (octagon, apothem 7.2 m, floor at y 49.96, stair at z 2.9 to 4.1), and gets:
1. **Ceiling in two steps.** A dark felt band all round (2.6 m wide, about 3.05 m high) with a black air slot and small warm spots; inside it a raised field with radial oak slats
   running to a ring in the middle, warm light hidden behind the edge washing over the wood. Smoke heads, sprinklers, speakers, air grilles, inspection hatches where they belong.
2. **A rail for the hanging screens.** A black steel ring following the windows, hung on rods, screens in pairs on proper arms with cable looms and detailed backs. Nothing floats.
3. **A real console ring** from west over north to east: 1 m deep, charcoal top with a rounded oak edge, screen bank with a task light strip above the keys, metal strips with the real
   controls, side cabinets between the desks, low felt dividers, foot rail, vents, plinth in the shade. Every desk has its chair, headset, lamp, telephone, papers, cup.
4. **A middle.** An eight-sided platform, one oak step up with a thin light under the edge, a different carpet, a glass rail with an oak handrail. The boss desk on it facing north, the big
   map table behind it, and an oak-slatted wall towards the stair with shelves, clocks (local, UTC), the duty board and the airport's name in metal letters.
5. **A south side to live in.** Kitchen corner with everything a kitchen has, a small sofa and a low table by the window, coat rail with jackets, lockers, plants of real size, a fire point.
6. **Windows and sill.** Slim columns with proper covers, blinds, wipers outside, a deep sill with engraved compass bearings and the names of runways and taxiways in the direction they lie.
7. **Floor.** Two carpets, a metal compass ring set into the floor around the platform, floor boxes, worn paths where people walk.
8. **Colours.** Oak, charcoal, deep petrol blue, a little brass, warm white light. At night the room is dark and warm: lamps, screens and the cove, never plain black.
Nothing larger than 1.5 square metres may be bare: it needs shade, pattern, a joint, a thing or a use.
