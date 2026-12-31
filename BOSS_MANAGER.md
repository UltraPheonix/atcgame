# Boss Mode, the deeper version: the plan

The plan as it was written. What is in the game now is described in `BOSS_DESK.md`; where the two differ, that file is right. In the game: people who say only what they can know, signs that somebody has to look into, spares and services with a price, requests with a date, the page "Agreed", and two promises that need the same person. Built and tested but not in the evening: the change-over at 18:00 (`boss/handover.gd`), because five people would get another name and voice at once.

## 1. What is missing today

The base is good and stays: the desk, the calls, the waves, the four figures, people who object in their own voice. But the evening does not hold up when you look closely. Two moments, both from the same logged evening (normal, careful play):

> **The electricity company** rings: "We want to test one of your two lines, ten minutes, now or never." Seven seconds later Bea: "The lights jumped. Line A is dead, and it didn't switch over." You change over to the last line, and then tell the company "Go ahead". Nothing happens to the power. You get one point for "machines" (`phones.gd:16`).

> **Gulls.** Ops 1 at 17:02: "Gulls are landing in the grass." You send her. She says it again. You ask her "What do you see?" She says: "Gulls are landing in the grass."

| What is wrong | How we know |
|---|---|
| **Nothing has to be found out.** The first report is almost always true, looking gives the same sentence, and the screen prints the cause before anybody was there. | `incidents.gd:125, 255`, `real.gd:366`. Only 3 in 100 first reports are wrong, and always as "there was nothing" |
| **A quick fix has no price.** After a change to the spare the same fault cannot even come back while the first machine is still broken. | `real.gd:39, 44`; true for 16 of 17 kinds tried. 46 of 100 orders have a price in the code, 5 of 100 show it |
| **It hardly matters whom you send, or whether you read.** Always pressing the first button of the top line gives 73 points, careful play 82, handing over 13 of the 16 rights in the first second 83. | `play.md` 1.3, six evenings each |
| **Nobody remembers, and nobody is held to his word.** A caller's wish names no real plane, gate or machine. Of the five parties whose trust is counted, only Bay Center's ever has an effect. | `phones.gd:7-17`, `:20`; `runways.gd:92` |
| **Problems stand side by side.** For a careful player about 4 in 100 come from another one. | `incidents.md` 1.1 |
| **The screens lose words and give advice.** "Switch it off and on from here" is shown as "Switch it off". Another line says "It will fail soon if nobody looks after it". | 62 of 119 order buttons; `panels/systems.gd:86`, `panels/next_hours.gd:148` |

## 2. The idea

Today you match a sentence to a button. In the new version **you decide on what people tell you, and you live with what you agreed to.** Somebody reports a sign, not a cause. You choose: act on it now, ask a second person, look at the gauge, or send somebody and wait. A quick fix buys time and leaves you with one machine less. What you promise a pilot, a builder or your own technician is written down, comes due, and may collide with the next thing. You are still in the control room, still in the middle of several problems, and nobody tells you which way is right.

## 3. The changes, in order

Four parts carry almost everything. Information moves in one direction only: **the machine knows the truth, a person knows a piece of it, you know what you were told, and the screens show only that** (plus gauges, which measure, and can be broken). Today the Systems screen breaks this rule: it prints "Water pump 1 has stopped" in the first second.

- **The book** (`book.gd`) is the one memory of the desk. It has two kinds of entry. A *fact* is what somebody says is so: who, when, and how he knows it (seen, read from a gauge, heard, told). It is marked reported, confirmed or wrong, the words `ops/op.gd` already uses. A *word* is what somebody said will happen: "Olav, there at 17:01", "closed until 17:41", "SKL1412 leaves first". It is open, kept, late, broken or taken back. People, incidents, requests and all screens use the same book.
- **Minds** (`minds/`) decides who can know what, how good his work is, and what he remembers.
- **Truths** (`found.gd`, `truths.gd`, `spare.gd`) hold the hidden cause and the state of the spare machine. The incident is the real one from the start; only its *title* is the sign until somebody has found the cause. It has to be the title itself, because the title is copied into the log, closures, late planes, landing rate, score and rights (over 20 places).
- **One doorman** (`brain.may_ask()`, a few lines) lets only so many things ask for you at once. Today a fourth question is silently dropped (`brain.gd:159`); it will wait instead.

| | Change | What you notice | One moment |
|---|---|---|---|
| 1 | **Clean ground** | One order, one answer that fits what happened. Full sentences on buttons. Late planes have a name and a reason. The same number on every screen. No small talk right after a disaster. | "Line B's carrying it now" instead of "That did not work." and "It is done." in the same second |
| 2 | **The book, and an Incidents screen that shows it** | Behind each fact: who, when, seen or only heard. Behind each order: what became of it. Also what is over, and a log. | "Fuel on the apron, 40 m. *Una, from the tug, 17:09.* Correction 17:12, Marta, seen: it is water." |
| 3 | **First reports are only part of it** | At most 1 in 4 is wrong in place, thing, size or time. Map, cameras and "4 min away" follow what was told, not what is so. Whoever looks corrects it within a minute, also without being asked. Asking a second person costs 10 seconds, a wrong trip one to two minutes. | "How should I know? I'm still on six. Ask Bea, she can hear it." |
| 4 | **One sign, several causes** | "The water's coming up warm" can be six things. You find out by going, asking, reading a gauge, or trying something and watching the needle. There is always an order that helps whatever the cause is, sending somebody always finds out, and a wrong try costs little and tells you something. Systems shows the needle, not the cause. Six signs first: warm water, frozen radar, on the generator, pilots don't answer, two winds, braked badly. | You change the pump. The water still gets warmer. So it was not the pump. |
| 5 | **The spare can fail too** | "Running without a spare" becomes a real state. The person says the price while doing it. Later the button is there, but there is nothing left to change to. A service really takes the machine away, and one in four takes longer. Idle technicians no longer repair such things in silence; they offer it. | "Hear that? No. Me neither. That was the second one." |
| 6 | **Who goes matters** | Work ends clean, "holds for now", "wrong cause", or not checked. It depends on skill for *this* machine, tiredness, mood and hurry. The good one is visibly good: he finds the cause faster, brings the right part, sees what is wrong next to it. You can send a good tired one, a fresh one, or both. | "It runs. I wouldn't lean on it." |
| 7 | **Requests about real things** | Callers want something with this plane, this gate, this line, in these ten minutes. You can ask back, say "yes, but", ring back, hand it to Tomas, Grace or Bea, or say no. A yes still has to be *done*. They leave things out. What you did for them decides what they do for you: Center warns ten minutes early or doubts your number, the police tell you why or just shut the gate. | "Ten minutes, you said." "I know what I said. The switch is stuck." |
| 8 | **People act by themselves, remember and disagree** | They come to you: offer a job on the way, warn, ask for a part or a closure, or just go, each by character. An objection has a reason and a counter-offer, and is wrong as often as that person is. New third answer: "Ask the other one". A promised break is a real promise. Whoever has a right from you uses it his own way, and you hear of it late. | Bea: "Repair it." Olav: "Patch it, I've got two more waiting." |
| 9 | **The plan for the evening** | Works, services and visitors have a window, and windows collide. Two people want the same electrician and both say why. You start in the middle of a shift, and at 18:00 there is a change-over: who takes over knows only what was passed on. | The landing beam is open on the bench. The fog comes an hour early. |
| 10 | **Things that belong together** | One hidden root under two to four faults: a damp cable duct, a bad box of relays, dirt in the pipes. One thing leads to the next more often, along what really hangs together. Words follow the real gauge. Five new problems. | Pavel: "It's wet in here. It was wet at the camera too." |
| 11 | **The other working screens** | Systems puts the dead supply on top and what hangs on it folded below, along the lines that are printed on the plan anyway; never a cause nobody has found. Gates, Airport and What comes show state, reason and "until when, says who". See section 4. | One line "City power, dark" and "7 more", not eleven orange ones |

The first round is small on purpose. 9 of 28 requests come first, each from another corner: a tight connection and a captain's last hour (airlines), first at the fuel truck (ground, and Tomas objects), eleven horses (cargo), "park that one outside, away from the others" (police, who never ring today), the power line (electricity company), the builder who is early, the weather hunch, Bea's twelve minutes (your own maintenance). Of twelve new problems five come first (picture comes late, spare computer not ready, one slid, water in the fuel sample, fog with something missing).

| | Files (new in **bold**) | Size | Needs | Test |
|---|---|---|---|---|
| 1 | **lines.gd**, `voice talk incidents after director .gd`, `panels/boss_panel.gd`, `ui/kit.gd`; dice for events, director and words apart | medium | the three running jobs | `boss_glass` fails when a word is cut; new `boss_lines`: of the sentences with five words or more fewer than 1 in 10 comes twice in an evening (today 4 in 10); the same start number (it decides all the dice of an evening) gives the same evening, also after a sentence was changed |
| 2 | **book.gd**, **panels/boss_table.gd**, `panels/incidents.gd`, `memory.gd` | medium | 1 | new `boss_book`: words stay as first said, survive saving; `boss_glass --pages=all` |
| 3 | **minds/minds who phrases .gd**, `incidents.gd` teller, arrival, told place and time, `talk.gd` | medium | 2 | new `boss_minds`: nobody says what he cannot know; no screen, map or driving time knows better than the report; every wrong report is corrected within 60 s of looking |
| 4 | **found.gd**, **truths.gd**, `incidents kinds real .gd`, `systems.gd` (measured value apart from cause), one line each in `chatter.gd` hints, `around.gd` `saw()`, `ops/small.gd` | large | 2, 3 | new `boss_machines`: each cause can be found in two ways; until then its name stands on no screen, in no log and in no button; one order helps for all causes |
| 5 | **spare.gd**, **window.gd**, `real incidents upkeep .gd` | large | 2 | `boss_machines`: 11 machines fail twice and can be saved; never in a breather; during a service the machine is really out, afterwards really back, also after saving |
| 6 | **service.gd**, `minds/`, `staff incidents .gd`, `ops/small.gd` | medium | 3, 5 | the chance of extra work stays at today's average, 16 in 100 on normal, all sources together; the best half of the people is better than today |
| 7 | **requests.gd**, **requests/**, **panels/agreed.gd**, `phones.gd` | large | 2; the power line and Bea also 5 | new `boss_requests`: each asks about something that exists; each promise can be kept; saved in the middle; plane gone, no crash |
| 8 | `minds/`, `talk trust .gd`, the hints of `chatter.gd` | medium | 3, 6 | `boss_minds`: at most one unasked question in 75 s; each unanswered one has a "then he does this"; giving away 13 rights in the first second is no better than careful play |
| 9 | **claims.gd**, **handover.gd**, `window.gd` for runways and gates, `upkeep gates runways day .gd` | medium | 5, 7 | `boss_requests`: two claims on one person are both heard; a change-over played in the test (today only 1 of 8 test evenings crosses 18:00) |
| 10 | **roots.gd**, **gauges.gd**, `kinds real incidents director .gd` | medium | 4, 5 | a root adds no incident; no sentence contradicts its gauge; for a careful player 10 to 15 in 100 problems come from another one (today 4) |
| 11 | `panels/*.gd`, `systems.gd`, `desk_hand.gd` | medium | 2 | `boss_glass`, `panels_speed` before and after |

Small is up to about 150 new lines, medium up to 400, large more. `lines.gd` must not be called `BossWords`; that class exists in `around/words.gd`.

**Three rules for all eleven.** *One surprise per incident:* wrong report, hidden cause, false alarm, wrong repair and dead spare never meet in the same one. *One budget for what comes back:* a quick way that breaks again, a debt and the "quickly or properly?" of the deep emergencies already roll for it on their own, and the repair and the spare would be two more; they share one count per hour. *Everything can be saved:* each new thing is plain data with a time, has `save()` and `lay()`, and no waiting function, because those are lost today.

## 4. The twelve screens

One mark everywhere, a small numbered square: orange and slowly blinking = new, orange = waits for you, grey edge = somebody is on it, dashed = only told, red = danger. Times are always "says who", never exact. A time that has passed turns white, not orange, so the list does not become a to-do list.

| Screen | What it gets | What goes |
|---|---|---|
| **Incidents** | Pages Open, Over today, Log. Facts with source and age, orders with their result, one column of full-sentence orders, "put aside until". Filters: all, mine, no news, put aside. Beside a large emergency the list shrinks to number and title, as it does now | "Reason" and the machine's own words before anybody looked |
| **Systems** | The measured value first ("Water 12 degrees, should be 7"); what is wrong with it only when somebody has found it. Page Now: dead supply on top, since when, who is on it, a curve with numbers and its limit. Page Work: jobs, parts, what a job takes out, what was done before, what runs without a spare | "It will fail soon ..." |
| **What comes** | Every incident at the time somebody gave. Promises, parts and visitors in one lane, unsure weather dashed, "9 come, 7 can land", also as a list | the advice line |
| **Gates** | Page Turnarounds: planned, now, late, fuel, bags, cabin, "waits for". Empty gates by name | the best gate already chosen (`desk_hand.gd:48`) |
| **Airport** | Page Restrictions: everything closed or limited, since when, until when, why, who said so. Below the landing rate: why it is low | |
| **People** | What comes next for each, when last heard from, what he is good at | |
| **Talk** | Page Agreed: by when, with whom, what, how it stands now. The history of that caller | the last six events (they move to Log) |
| **Sky** | Landing list beside the radar: order, fuel, gate | |
| **Cameras** | Only what a camera can see, the rest in one line. A frozen picture says since when | empty "No camera there" pictures |
| **Left bar** | When the wind turns, how sure the weather is, sunset | |
| **Middle bar** | Next hour: how many come, how many can land; longest wait on the ground and in the air | |
| **Right bar** | "9 open, 1 waits for you", power source, latest plane by name, people free | money (moves to Work) |

## 5. Balance and load

Today, normal, six evenings each: nobody 47, anything 54, first button 73, the test's careful player 79, a more careful one 82, 13 of 16 rights given away 83. Almost everything new hits only the careful player: he makes 9 to 12 quick fixes an hour, whoever does nothing makes none. Without a counterweight the gap would close from above. So:

1. **Replace, never add.** A failed spare, a root, returned work and a request nobody keeps each take the place of the next problem the director would have started.
2. **Give back.** A real repair, a service in good time and a kept promise return points to machines, on time or people. Requests: at most +0.6 kept, -1.0 broken, together at most 3 points an hour. This is weak: +0.6 on one of four figures is 0.15 of the score, and it fades within 25 minutes (`day.gd`). If the careful player falls, first make the new trouble rarer, not the praise bigger.
3. **Teach the test players** what a person would do: no spare when there is none, skill against distance, answer a question, keep a promise. Otherwise we measure their blindness.
4. **Measure after every slice**, `boss_evening`, 16 evenings before and after, on normal and on hard. First two things must be mended, or "before and after" compares nothing: the unseeded shuffles (`director.gd:30`, and in the deep emergencies `op.gd:377`, `storm.gd:101`; today the same evening differs by about 4 points), and the one row of dice that decides events *and* words (`incidents.gd:186`, `talk.gd:90`), so that one changed sentence gives another evening. **Goal: nothing 45 to 50, the test's careful player 78 to 84. New: "first button" (a new test player) at least 12 below him (today 6), "rights given away" no better than him (today 5 better).** All limits the suite has today stay. A slice outside these goals is not joined.

| Load on you | Easy | Normal | Hard |
|---|---|---|---|
| Open at once (as in the test today) | 2 to 3 | 3 to 5 | 5 to 8 |
| Wrong first reports, at most | 1 in 10 | 1 in 4 | 1 in 4 |
| Unasked questions, at most | one in 2 min | one in 75 s | one in 75 s |
| Agreements open | 2 | 4 | 5 |
| New requests an hour (today about 22 thin calls) | 5 to 7 | 8 to 12 | 11 to 14 |
| Second failures an hour | 1, not in the first half hour | 2 | 3 |
| Somebody speaks at your desk, careful play (today about 25 to 30 % of the time) | 30 % | 35 % | 35 % |

Nothing of this starts in a breather, and small requests wait during a large emergency. Every new sentence is spoken by a real voice, so the limit is time, not the number of lines: an answer with a reason is 12 words where "Done" was one. Room comes from the empty "Done" (one line in six) and from a rule: said aloud is what is new or asks something, the rest is only written. What was only spoken must also be readable, because the desk speaker keeps four lines and throws the oldest away (`desk_top.gd:313`). On hard the list is at 8 or more for about 40 % of the time after minute 15. You asked for many at once, so the director's limit there stays (it stops at 10, `director.gd:24`); what is new on hard takes a place, it adds none.

## 6. How it is built

Every slice ends with a game that works, all `boss_*` suites, `boss_evening`, one evening played, and **pictures of the changed screens for the owner**.

| Slice | A People | B Machines | C Requests | D Screens |
|---|---|---|---|---|
| **0**, once you have seen this plan; new files only, needs no join | `minds/`, sentences | `spare found truths .gd` | `requests/` with its nine kinds | `book.gd` first of all, `boss_table.gd` |
| **1 Clean ground** (1, 2) | words fit | three rows of dice, the doorman, small faults, Port Alder's "no" has a result | requests run in the test only | no word lost, marks, Incidents |
| **2 Find it out** (3, 4) | partial reports | six signs; Systems shows values, not causes | first three live: connection, captain's hours, fuel truck (they need only gates and ramp); page Agreed | sources, corrections, log |
| **3 It bites back** (5, 6) | skill in the result | spare, services with a window, not checked | asking back, handing over, trust of each caller with effects | Systems Now and Work |
| **4 They want something** (7, 8) | initiative, memory, disagreement, rights | windows for runways and gates | all nine requests live | What comes, Gates, Airport |
| **5 The plan** (9, 10, 11) | two who want the same | roots, new problems | claims, change-over at 18:00 | People, Sky, Cameras, bars |

**Who owns what.** A: `minds/ lines staff trust talk voice`. B: `spare found truths service window roots gauges incidents kinds real director after runways upkeep systems`. C: `requests/ claims handover phones gates ramp day panels/agreed`. D: `book`, all other `panels/`, `ui/kit desk_hand`. The lead alone: `bots.gd` and the balance. Shared, only small additions: `brain memory channels console desk_top`, `BOSS_DESK.md`, the guide. D writes the form of the book on the first day, because the other three build on it. On the same day B puts A's hooks into `incidents.gd`. Only B changes `systems.gd`; only C changes `phones.gd`.

**Saving.** An evening can be left at any moment and opened days later. Today everything that waits is lost then (`incidents._soon`, `brain._later`, open questions), and incidents get new numbers. So each new thing is saved with its time; numbers are kept; the book writes nothing while an evening is being loaded; what came due while you were away was settled by the team and stands in the log.

**What waits for the three running jobs.** Slices 1 to 5 start when all three are joined.
- *Channels* (`o_comms`, committed): we use its page, its signal `said` and its list of voices. New callers are added to that list. Its hints ("pump two sounds like a coffee grinder") become the first clue to a hidden cause: whoever listened knows more.
- *Deep emergencies* (`o_depth`, not yet committed): its nine stories stay as they are. We use its questions (`ops.ask`), its three words for facts, and its "quickly or properly?": the answer decides how the repair ends, nobody rolls a second time. `op.fact()` gets one line that also writes into the book. Three of its stories begin with the same words as our signs (still radar, no electricity, slippery runway): there the sign may turn out to *be* the story, never both.
- *People you see* (`o_boss`, committed): we give it no new walks. What the boss sees with his own eyes (`around.saw`) counts as "seen"; it must then say what one can see there, not the name of the cause.

## 7. Left out on purpose

- Personnel and office work: rosters, reviews, budgets, forms, private stories. You said "not that type of manager".
- Mood bars, chances in per cent, "best choice", sorting by importance, a hint that two problems belong together. People may say it; screens show only what hangs on which supply line.
- The other 19 requests (two flights that swap first among them) and 7 new problems. They come when the first ones hold the balance.
- New switches, new mini-games, a separate screen for requests, a new phone.
- Shared vans, and faults that come and go. Good ideas, but the first round has enough moving parts.

## 8. What needs your yes

| | Question | We recommend | If no |
|---|---|---|---|
| 1 | May a quick button sometimes *not* help, because the cause is another one or the spare is gone? (`incidents kinds real .gd`) | Yes. This is the main cure for "scripted and easy". One order always helps, so it is no riddle | 4 and 5 fall away, half of the depth |
| 2 | May people be partly wrong at first, at most 1 in 4, never about danger to life once somebody is there? (`incidents talk .gd`) | Yes | Reports stay true, only later and shorter |
| 3 | May the Incidents screen, just rebuilt for the deep emergencies, change again: sources and log in, "Reason" and exact times out? | Yes, its page for large emergencies stays | Only cut words and marks are repaired |
| 4 | You like the calls. May the nine fixed ones become 8 to 12 real requests an hour: about half as many rings, but each goes on? (`phones.gd`) | Yes. Listening and talking on the channels stays as it is | Old calls stay, requests come on top, at most 4 an hour |
| 5 | May skill, tiredness and mood decide how good a repair is? (`staff incidents .gd`) | Yes, and the good ones get better than today | People differ only in speed and words |
| 6 | May "give away the rights in the first second" stop being the best way to play? (`trust.gd`, change 8) | Yes. It should still save work, but whoever is tired or not good at it makes mistakes you hear of late | The test goal in section 5 is dropped |

The advice lines (`panels/next_hours.gd:148-151`, `panels/systems.gd:86`) and the gate that is already chosen go without asking, because your own rule forbids them.

## 9. Not checked

- No suite was run for this document. All numbers come from the studies, on the light test setup where planes are only clocks. Effects on the score are guesses until measured, and so is the share of time somebody speaks (counted from the words in the logs, 2.7 words a second).
- No person has played it; "today" comes from logs and test players. No picture was looked at and no voice heard.
- `ops/`, `chatter.gd`, `on_air.gd` and `around/` were read only in part, and `ops/` still changes. Line numbers will move when they are joined.
- Not proved for each of the six signs that one order helps for all causes and that two needles tell them apart. That is the first work of slice 0 for B; a sign that fails is dropped, not bent.
- I read parts of all eight logged evenings, filtered, and only one of them from start to end. The studies read more.
- Whether 8 to 12 requests feel like too much together with the new channels can only be told by playing slice 4.
