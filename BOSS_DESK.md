# The desk of the boss

The owner: "The entire boss mode station is weird, please clean it up." "Physical buttons should not be used for communications." "The incident screen is a bit too much hand holding, the entire
experience feels very scripted and easy." "I like the phones and calls." "Not that type of manager, I like what we have now generally." "Also revamp the entire desk design."

## Rules
1. **The metal is only for big machines.** Two runway keys, runway lights, generators, crash alarm, fuel stop, evacuate, camera joystick, room light, loudspeaker. A keyboard and a trackpad lie in the middle.
2. **Choosing, planning and talking happen on the screens**, with buttons that look the same everywhere (`BossPanel.button`, `tabs`).
3. **No screen says what is best.** It says what is known, who is where, what somebody would have to leave. Whoever wants to know more asks the people who are there.
4. **People talk like people.** They answer from what is really going on, disagree, come by themselves, and are sometimes wrong.
5. **Everything hangs together.** A slow fuel truck keeps a gate full, so the next plane waits, so fewer can land.

## Screens (`boss/panels/`), from the chair
| Where | Screen | What one does there |
|---|---|---|
| Middle, low | Incidents | Left: what needs you, and what somebody is on. Right: what is known, what was said, whom you can send, what else you can do. A serious emergency gets a page of its own: facts with name, time and certainty, who is there and who is coming, open questions, sentences to people, the log |
| Middle, high | Airport | Map with four pages. Two runway cards: inspect, birds, sweep, close, reopen. Landings an hour, turning the runways |
| Left, low | People, Gates | Send, break, take over. Timeline of the gates; fuel, bags, cleaning and boarding of the chosen plane; trucks and teams |
| Right, low | Talk, Systems | Every channel of the airport to listen to and to speak on; one person, the telephones, a whole team. Machines and what hangs on them |
| Left, high | What comes | The next hours; push a job earlier or later and plan it |
| Right, high | Sky, Cameras | Radar picture; four pictures that follow the incidents |
| Top | Three bars | Weather, runways, planes, money, incidents |

Keys while one leans into a screen: click, `1` to `6` for a button with a number, `E` and `Q` through the list, wheel to zoom, `Esc` to lean back.

## Around the tower (`boss/around/`)
The building answers to the desk. Everything is read from the brain, nothing is a show, and nobody in the brain waits for a figure: with nobody watching, the evening runs the same.

| File | What |
|---|---|
| `around.gd` (`BossAround`) | Lives as long as the brain. Who is heard where: from the mouth when he stands near, from the desk in the top room, else from the hand radio; the loudspeaker in every ceiling; telephones that ring on floors 8 and 9; talking face to face; a chair of a station; what one sees for oneself (`saw(i)`); who wants the boss back (`important()`) |
| `crew.gd` (`BossCrew`) | The figures of `people/` follow `b.staff`: `spot(id)` says where somebody belongs, `at(machine)` where one stands or kneels at it, `lead()` when he must step out of the lift so that he arrives with the brain. Five more people for the evening, gone again afterwards |
| `words.gd` (`BossWords`) | The few lines beside a person or a telephone. No panel over the picture |
| `rooms.gd` (`BossRooms`) | Turning lamps in the server hall, the plant hall and the equipment room, and the thermometer of the server hall |
| `board.gd` (`BossBoard`) | What the briefing wall, the status wall and the logbook on the wall tell on an evening with a boss. The status screens send the people of the brain |
| `vans.gd` (`BossVans`) | Technicians and the electrician on the road, where no other vehicle shows them |

- A line is heard once. `BossAround.takes(who, how)`: he says it himself, so the desk stays silent.
- Whoever is new in `b.staff` needs a face in `people/look.gd` and a role in `BossCrew.ROLE`, else he works unseen. A new machine needs a line in `BossCrew.WORK`.
- Test: `boss_around`. Pictures: `boss_around_shots`.

## Code
- `boss/desk_top.gd` puts screens, telephones and switches together; `boss/desk_places.gd` (written by `tools/make_boss_desk.py`) knows where.
- `boss/console.gd` has the plates and their names, and hands the keyboard to the screens (`Keys`).
- `boss/desk_hand.gd` (`BossHand`) is what the boss has chosen. `give(key, f)` gives an order; when somebody asks back, the same button says "Yes, do it" for nine seconds.
- `boss/lines.gd` (`BossLines`, `brain.lines`): the one place that picks what somebody says. New sentences go into `boss/minds/phrases.gd` (a table: act -> person -> sentences) and come out with `b.lines.by(who, act, {values})` or `b.lines.pick(list, {values})`, never with `b.rng`: it has its own dice, so a new sentence does not change the evening. No sentence of five words or more comes back while others are left. Not a cause nobody has found, not a joke while something serious goes on.
- What is said aloud (`BossLines.aloud`): what the boss has to decide, what has clearly got worse, how something serious ended, and the answer to somebody he has spoken to. A small job is heard once at most: that it is there. The rest of it (on the way, there, done, a snag, a truck of the ramp) is written down in the incident, in the talk of that person and in the answer on the screen. Nobody offers to take care of things. To make a new sentence of `boss/talk.gd` heard, use `_says`; a question over a small job goes through `ask` and stays silent.
- `boss/minds/minds.gd` (`BossMinds`): what somebody can know, how good his work is, what he remembers, how he disagrees. Tested alone (`boss_minds`), not switched on yet.
- `boss/talk.gd` (`BossTalk`): `can(id)`, `speak(id, what)`, `waiting`, `decide(id, option)`, `lines(id)`. `boss/ramp.gd` (`BossRamp`): fuel, bags, cleaning, boarding, their crews.
- `boss/ops/` has the serious emergencies: `ops.gd` (`BossOps`, `b.ops`: engines, ambulances, police, buses, Port Alder, questions), `op.gd` (`BossOp`, the frame: facts, questions, orders, people, telephones, the end), `around.gd` (newspaper, relatives, hospital, traffic) and one file per story. A story says only what is special: `SAY` (order -> to whom, the sentence, after how many seconds they do it alone, what they say then), `look` (may it be said now), `done`, `when` (what comes later), `ending`, `lessons`. `page.gd` draws the page, `map.gd` the scene on the airport map, `scene.gd` the cars and people outside, `small.gd` gives the ordinary incidents a question now and then.
- Channels, first page of the Talk screen: `boss/channels.gd` (`BossChannels`) sorts everything anybody says into its channel and knows what he listens to; `boss/chatter.gd` is what people say to each other, from what is really going on, with hints of what will break; `boss/on_air.gd` is what the boss can say, to whom, and what comes of it; `boss/ear.gd` is how it sounds (front, sides, who steps back); `boss/panels/channels.gd` the page; `boss/hand_radio.gd` the small card for the hand radio (Y) and the telephones on the floors.
- Tests: `boss_ops` plays every story well, slowly and not at all (`--ops_story` prints them to read), `boss_ops_glass` takes pictures of the page, `boss_channels` the channels (`--read` prints half an hour of talk), `boss_controls` presses every button and switch, `boss_desk` checks reach and sight, `boss_glass` text and pictures, `boss_evening` the balance, `boss_session` menu, first evening, saving.
