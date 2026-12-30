# Boss mode: you run the tower, other people hold the microphones

**Emergencies: `EMERGENCIES.md` stands above everything here. Real situations that are solved with the tools of every day and that matter afterwards, never mini games.**

You are the duty manager. Four controllers, two technicians, the airfield crew, the ramp and the fire station work for you. You never have to clear a plane;
you make sure that the people who do can. You may still sit down at any desk, but while you do, nobody is running the airport.

## The loop, every 20 to 40 seconds
Something needs you: a person walks over, a phone rings, a board changes, or you see it out of the window. You decide **who, when, and what it costs**. Then you
**see it happen**: the technician gets up and takes the lift, the van drives out, the lights of the runway go dark, the gate empties. No floating menus: you use the
owner's desk, phones, the whiteboard, the boards in the rooms, or you walk over and talk to somebody.

## Six jobs that pull against each other
| Job | What you decide | What goes wrong if you do not |
|---|---|---|
| **People** | Who works which desk, breaks, splitting and joining desks, who gets trained | Tired or overloaded people miss calls, then make mistakes |
| **Upkeep** | When each machine is serviced, by whom, with which part | Worn machines fail, usually at the busiest moment |
| **Gates** | Which plane gets which of the 37 stands, tows, late planes, de-icing order | Landed planes wait with engines running, block the taxiway, miss connections |
| **Runways and rate** | Direction, landings an hour agreed with Center, inspection and snow windows | Holding, diversions, or empty runways |
| **Emergencies** | Alarm level, closing the runway, ambulance and police, where the others go, towing, reopening | Every minute closed fills the sky and the gates |
| **The outside** | Airlines, Center, police, the press: short phone calls with a real choice | Less trust: worse slots, louder complaints |

## Rules that keep it honest
- Every trouble has a cause that could be seen before (a trend on a board, a noise, a forecast, a tired voice) and a consequence that can be seen after.
- One technician can only be in one place. Walking takes real time. Parts are in the workshop or they are not.
- A planned job always costs something: servicing the landing beam needs 20 quiet minutes in good weather. Putting it off is allowed and is written down.
- Never more than one large trouble at a time unless one causes the other.
- Orders can be wrong. People tell you once if they think so, then they do it.
- Real life first: categories, wake, fire cover, stand sizes and tow times come from real airports.

## A day
Briefing on level 9 (weather, planned works, who is on, one thing to watch) -> the shift, with a forecast you can plan by -> handover: four figures (safety, on time,
people, machines), the best decision, the most expensive one, and what tomorrow inherits. Machines, parts and people carry over to the next day.

## Built from what exists
`systems/` (building, startup, machines with `works.status()`), `field/` (teams, surfaces, troubles), `sim/` (AI controllers, traffic, stands), `people/`, `floors/` (rooms).
New code goes to `boss/`. The controllers of the AI get a skill, a tiredness and a load that change their reaction time and error rate.

## Many screens, one voice (owner: "a bunch of screens, super immersive with a lot to think about, but not overwhelming")
Targets: `docs/screens/operations_room.jpg` (an ordinary evening) and `operations_room_emergency.jpg` (the same wall during an emergency). `BOSS_ROOMS.md`, when present, has the details and goes before this section.
- The wall holds many screens, each with one question; together they make the room alive. **Only one thing at a time is orange** and asks for the player; it is the same thing on every screen that shows it. Everything else waits in one short list, "For you: 1 now, 2 later".
- People sort and speak: whoever knows makes a proposal in one sentence; the player says do it, show me, leave it, or calls them.
- **What they may decide:** the player gives each colleague trust in one sentence ("Noor moves gates if nobody waits over 5 minutes"). More trust, fewer questions, their own mistakes.
- Most thinking is about the next three hours: planes, weather, runway checks, repairs and people on one time line, where clashes can be seen long before they hurt.
- In an emergency the ordinary screens go dim by themselves. What stays bright: the map, the sky, the cameras, what has been said (with times), what is not known yet, who is on the way. The keys are **people to talk to**, never answers.
- Boss mode runs on the endless clock of `FREEPLAY.md`; the report comes at each handover and the game goes on.

## What the boss sees and touches (owner: "incredibly immersive, many screens, many different teams, see what's going on, take over any station at any point")
- **Home** is the owner's desk on its platform in the cab, with the whole field below; the **operations room** is the monitoring centre on level 9 with its video wall, where the teams' stations are. Both show the same boards; cameras follow what is happening.
- **Boards**, all in the look of SCREENS.md: *Today* (what comes next, one line each, on a time line of three hours), *People* (who is where, load, tiredness, breaks), *Upkeep* (each machine: condition, due, parts, a slot you can drag), *Gates* (stands against time, conflicts in orange, drag a plane to another stand), *Runways* (direction, rate, surface, works), *Incident* (only during an emergency: clock, who has been called, what is closed, the next three decisions).
- **Teams** (each with named, visible people or vehicles, a voice and a radio channel): controllers, technicians, airfield, fire and rescue, ramp and gates, snow and de-icing in winter, the liaison to Center and airlines.
- **Take over:** sit down at any desk or station at any time; that person hands over in one sentence and steps aside, and you do the job with the same screens as in a controller's shift. Stand up and they take it back, telling you what changed.
- **You hear it before you read it:** a voice that gets faster, two phones at once, the generator, rain on the glass, somebody calling your name.
