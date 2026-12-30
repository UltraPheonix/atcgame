# Boss mode: one desk, the whole airport, everything at once

> **Newest rules of the owner: see BOSS_DESK.md.** Where this file speaks of metal keys for orders, microphones, numbers of incidents, proposals or "Trust" on the desk, that is over: talking, choosing
> and planning are on the screens, and nothing marks the best order (only on *easy* a team may say what it would do).

The owner, newest first (the newest words win):
- "The boss mode should all be able to be controlled from **one desk**, it should **not be calm**, you should have to **manage many incidents at once**, and have to **manage all the systems in the airport and the tower**."
- "Make boss mode have a bunch of screens, make it super immersive with a lot to think about, but not overwhelming." - "The emergencies should not feel like weird mini games but like real situations that are immersive and that you need to solve and matter."
- "incredibly immersive, many screens, many different teams, you should be able to see what's going on, take over any station at any point" - "everything besides controlling: working on the tower, systems, maintenance, coordinating responses to emergencies, managing all the systems, and also managing tight gates and stuff".

You are the duty manager. Everybody works for you: four controllers and reserves, technicians, the airfield crew, fire and rescue, the ramp, snow and de-icing, the liaison to Center and the airlines. You do not clear planes; you keep the airport alive.

## The feeling: a full house on a bad evening
Phones ring while the radio talks. A technician waits for an answer, a gate is blocked, the wind is turning, a pump has stopped, and a plane reports smoke. You know what each thing is, you know what it costs, and **you cannot do all of them now**. That choice is the game.
Busy and hard, never confusing. The pressure comes from the airport, never from the screens.

## Many incidents at once
- An **incident** is anything that gets worse if nobody deals with it: blocked gate, sick controller, lost radar computer, birds, burst pipe, fuel spill, power dip, bomb threat at a bag, plane with a flat tyre on a taxiway, closed neighbour airport, smoke in a cabin.
- **Open at the same time:** easy 2 to 3, normal 3 to 5, hard 5 to 8. A new one about every 60 to 100 seconds at normal, in waves: build-up, peak of 4 to 6 minutes, then 60 to 90 seconds to breathe and repair. At the peak something always has to wait; the player chooses what.
- Incidents have **stages** (first sign, clear, serious, out of hand), an owner, a place, people and machines they need, and effects on each other. They compete for the same few people, vehicles, runways, gates and minutes. That competition makes the decisions, not a quiz.
- **They cause each other.** Lightning trips the city power -> the generator does not take the cooling -> the server hall warms up -> the radar computer slows down -> Approach needs wider spacing -> planes hold -> gates clash. A good boss cuts the chain early; a slow one meets all of it.
- Large emergencies (people in danger) follow `EMERGENCIES.md` in tone. In boss mode they happen **on top of** the running incidents, about one in 25 to 40 minutes; two at once only when one causes the other, or on hard. While one runs, ordinary incidents do not pause; the boss must hand them to somebody.
- Unsolved things do not vanish. People do what they can without you, slower and with side effects that you will see again.
- Every incident can be prevented, shortened or made cheaper by something seen before, and leaves something behind (a repair, a tired man, less trust, a scratch in the figures).

## One desk that controls everything
The owner's desk on the platform in the cab, with the whole field below. **You can run the complete airport without leaving the chair.** Walking is a choice (see it yourself, repair with your own hands, take over a desk), never a must.
A curved desk with two rows, all in the look of SCREENS.md:
- **Upper row (look):** Airport (live map with all teams, planes, incidents), Sky, Cameras (jump by themselves to the newest trouble, and by one touch to any incident), Next three hours.
- **Lower row (act):** **Incidents** in the middle, the heart: every open one in one line, sorted by what gets worse first: what, where, stage, who is on it, what it waits for. Touch one: its story, the people to talk to, everything you can order, and all other screens show its place. Left of it People and Teams, Gates; right of it **Systems** and Phone.
- **On the desk top (real things):** two telephones and a red line, a hand microphone with a channel for each team and one for all, the crash alarm under its cover, runway close switches 27L and 27R with keys, all-runway-lights knob, generator start, building evacuation, a lamp that lights when somebody calls. They are the same functions that exist at the side desks, wired here too.
- A status bar over all: time, weather now and next, both runways, landings against agreed rate, fire cover, power, money of the day.
- **Two touches to anything.** From any incident to the order that solves it: at most two touches. From any screen back: one.

## All systems of the airport and the tower
From **Systems** the boss sees and controls each one: what it feeds, its state, its trend, who is on it, and the real controls (on, off, change over, start, stop, reset, send somebody, plan service):
| Tower | Airport |
|---|---|
| City power A and B, generators, fuel, batteries, every board and breaker | Runway, taxiway, approach and stop-bar lights and their power |
| Cooling, water, fire alarm and extinguishing, doors, lifts | Landing beams and their spare transmitters, radar head, weather sensors |
| Radar computers, network, recorder, clocks, radios main and spare, phones | Runway surface: water, ice, snow, rubber, debris, birds; drainage pumps |
| Cameras, desks and their screens, room lights and heating | Fuel for planes, de-icing fluid, gate bridges and ground power, baggage hall, fire station, vehicles, fences and gates |
Existing simulations: `systems/building.gd`, `systems/machines/`, `field/`; what is missing (fuel farm, bridges, baggage, fence) is added in `boss/` as simple honest models with the same interface.
Remote control works while network, power and the remote unit live. If they do not, the button says why, and somebody has to go there: a technician, or you.

## People and trust
Each person has skill, tiredness, a place and a voice. They propose in one sentence; you say do it, no, or something else. **What they may decide alone** is set per person ("Noor moves gates if nobody waits over 5 minutes"): the only way to survive the peak is to have given trust before it, and trust costs mistakes. A person can do one thing at a time; walking and driving take real time.

## Taking over
Sit down at any desk or station, or press **Take over** on the desk: the screens of that station open right here on two of your screens and you do the job yourself, with the same tools as in a controller's shift. The rest of the airport keeps running without its boss. Give it back with one key; the person tells you what changed.

## Why it is not confusing (the only calm thing is the design)
1. Everything keeps its place. One question per screen. Whole words. Colours as in SCREENS.md; red only for danger to people, orange for "gets worse while it waits", the most urgent one pulses.
2. The Incidents screen is always complete and always sorted; whoever is lost looks there. No pop-ups, nothing hidden in a page.
3. Every order answers at once by voice and in the line of its incident ("Bea is on the way, 3 minutes"), and is seen happening: vehicle, light, person, camera.
4. Help levels change number and speed, never the rules. Easy: a deputy says what she would do first.
5. The first evening starts with three teams and two systems reporting; the rest joins within the first 15 minutes, or at once on request.

## Rhythm of the endless day
Boss mode runs on the clock of `FREEPLAY.md`. Handover twice a day: four figures (safety, on time, people, machines), the best and the most expensive decision, what the next day inherits. Then it goes on. Money is a budget of the day (overtime, express parts, diversions, compensation), not a shop.

## How we test it
Bots over 8 evenings of 60 minutes at each level: nothing, random, first come first served, sorts by urgency, sorts by urgency and gives trust beforehand. The last must do clearly best, the first clearly worst; the third must visibly drown at normal. Show open incidents and decisions per minute over time as a curve. No incident may end by a timer. Then a script plays 30 minutes through the real screens only, from the chair.

## All controls lie on the desk in front of the boss (owner, newest wish, stands above everything older)
His words: "**The boss station buttons should be physical buttons on the desk in front of him, not on screen dials.**" Before that: "real dials and not digital", "a bunch of screens at one desk".
- **The screens are pure glass:** pictures and facts. No key rows, no metal strips between or under them, nothing that looks like a drawn button. What lies on the glass can still be touched (a plane, an incident, a bar), because that is quick, but every order can be given from the desk alone.
- **The desk top is one large console** in front of the chair, bent round it like the screens: a leather hand rest at the front edge, behind it a sloped panel 32 to 40 cm deep and about 12 degrees steep, in black metal set into the walnut. Everything is a real object with height, weight, shadow, engraving, lamp, click and travel: finger-thick keys, ribbed knobs, metal toggles, keys with covers, a joystick, telephones, a microphone.
- **Groups, each with an engraved frame and name**, in the same order as the screens above them, so that the hand finds them:
  - left wing: **People** (Pick a person, Call, Send, Trust), **Gates** (Pick a plane, Move to stand, Confirm), **Sky** (Range 30 60, Rain, Holding, Fuel), microphone with its seven team keys and volume;
  - middle, straight ahead, largest: **Incidents** (a heavy 60 mm knob Pick incident that clicks from line to line, six large lit keys **1 to 6** for the orders on the screen, Call, Send, Talk to all), **Runways** (27R and 27L keys with red lamps), crash alarm under its yellow cover, Quiet, fuel stop, light "Somebody calls"; **Airport** (Zoom, Show, Next incident);
  - right wing: **Systems** (Pick a system, Stop, Start, Reset, Auto), **Power and lights** (generators Start 1, Start 2, Auto; all runway lights 0 to 5), **Next hours** (Pick a bar, Earlier, Later, Confirm), **Cameras** (six picture keys, a joystick for pan and tilt, Zoom, Follow), two telephones, the red line, building alarm.
- **It leads the eye:** a key that would help now has its lamp on; only the most urgent one pulses. Keys that can do nothing now are dark. At night the engraving glows softly.
- **It works in every way of playing:** the pointer from the chair, E and Q when looking at a control, a look down at the desk (one key, the picture bows over the console and shows it large, the screens stay in the upper third), and while leaning into a screen the same real knobs turn from the keyboard, the wheel and the number keys 1 to 6 (they are seen and heard to move).
- **One source:** a screen names its controls in `func controls()`; the console builds and places them (`boss/console.gd`), joined both ways. The other stations keep their metal strips at the front edge of the desk (`core/control_strip.gd`).
- If the desk becomes deeper, the screens move back: the runway must stay visible above them and the type readable; check both.
