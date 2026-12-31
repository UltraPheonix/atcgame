# Boss mode: the brain, and how screens, phones and people use it

Pure simulation. It draws nothing and knows no node. Screens, phones, desk hardware and the visible people read its questions, listen to its signals and give its orders.
`BOSS.md` says what it must feel like (one desk, many incidents at once, every system under control), `EMERGENCIES.md` how it speaks. No timer bars, no quiz. The world never waits for the boss; people act by themselves when they must, slower and with side effects.

**Incidents are the centre.** Everything that gets worse if nobody deals with it is one line in `b.incidents`. Every order in this file works whether you give it from the incident, from a system, a gate, a person, a phone or a real switch: the incident notices it by itself.

## Getting at it
```gdscript
Game.start_shift({"boss": true, "boss_level": "normal", "hour": 16.5, "weather": "fair", "traffic": 0.7})
var b := BossMode.brain          # BossBrain, or null when boss mode is off. A NEW object every start: read it again after Bus.shift_started
if b == null: return             # draw "Boss mode is off"
```
`BossMode` (`boss/boss_mode.gd`) is a module of `core/main.gd`. It makes the brain, steps it with simulated time and lets go of it. Keys of the config: `boss` true, `boss_level` "easy" | "normal" | "hard", `minutes` 0 = endless (the default here),
`boss_first` true = first evening (three teams and two systems report, the rest joins within 15 minutes), `boss_save` false = a fresh airport, nothing is saved.

Parts: `b.incidents` `b.systems` `b.staff` `b.trust` `b.gates` `b.runways` `b.upkeep` `b.phones` `b.desk` `b.day`.
Times called `t`, `t0`, `t1` are simulated seconds since the start (`b.time` is now); `b.clock(t)` gives "17:13" (it follows the clock of free play). Lengths are real seconds and end in `_s`, or minutes and end in `_min`.
Everything returned is a plain Dictionary or Array that you may read every frame; please do not write into it.

**Every order returns** `{"ok": bool, "text": String}`: what the person answers, ready to show and to speak ("On my way. Three minutes to the plant hall."). If somebody thinks the order is wrong, or it pulls people away from other work, it returns
`{"ok": false, "sure": true, "text": "Then nobody mends the pump. Do you mean it?"}`: give the same order again with `sure = true` as its last argument and it is done.

## Signals of BossBrain
| Signal | When |
|---|---|
| `opened(i)` / `staged(i, old, new)` / `closed(i)` | an incident begins / gets worse or better by a stage / is over. `i` is the incident (below) |
| `asked(d)` / `settled(d, option_id, by)` | somebody has a question that is no incident (a break, an airline, Center). `by` "boss", "team" (they had to do it themselves), "gone" |
| `line(who, text, how)` | somebody says something. `who` = person id or caller id. `how` "walk" (comes to you) / "radio" / "phone" / "desk" (across the room) |
| `moved(person_id, from, to, travel_s)` | somebody gets up and walks or drives. Places below |
| `rang(call)` / `hung_up(call_id, how)` | a phone rings / it stops: "answered", "gave up", "done" |
| `changed(what)` | redraw: "incidents" "systems" "staff" "trust" "gates" "runways" "upkeep" "calls" "desk" "day" "figures" |
| `event(e)` | one thing that happened, for the time line and the cameras: `{t, kind, text, place, pos, ref, incident, level "info"/"good"/"warn"/"bad"}` |
| `handed_over(station, person_id, text, to_boss)` | a desk or station changed hands, with the sentence that goes with it |
| `handover(report)` | twice a day: `b.day.report()`. The game goes on |

## Incidents: `b.incidents`
| Call | Gives |
|---|---|
| `open()` | every open one, **sorted: what gets worse first is on top**. Always complete. Those somebody is mending sink, but never vanish |
| `all()` / `get_one(id)` / `last_closed(n := 8)` | open and closed ones of today / one of them or {} / newest first |
| `orders(id)` | everything that can be ordered about it now (below) |
| `order(id, order_id, sure := false)` | do it |
| `hand_to(id, person, sure := false)` | "This is yours": he decides alone about this one, with his skill |
| `leave(id)` | you have seen it and let it wait. It stays in the list; nobody asks again until it gets worse |
| `counts()` | `{open, unowned, danger, today, closed_today}` |
| `at(place)`, `of_system(id)`, `of_person(id)` | the open ones there |
| `deputy()` | on easy: what your deputy would do first: `{incident, order, text}` or {} |
| `curve()` | `[{t, open, orders}]` one per minute |

One incident:
```gdscript
{"id": 17, "kind": "water_leak", "title": "Water runs out of a cooling pipe", "where": "Plant hall, basement", "place": "level:B", "pos": Vector3(0, -8, 96),
 "team": "technicians",                                   # technicians airfield fire gates snow controllers security outside
 "stage": 1, "stage_word": "clear",                       # 0 "first sign", 1 "clear", 2 "serious", 3 "out of hand"
 "heat": 0.41, "trend": "worse",                          # 0..1 over all four stages; "worse" "held" "better"
 "level": "worse", "pulse": true,                         # colour: "danger" red, people are in danger / "worse" orange, it gets worse while it waits / "held" white, somebody is on it / "after" dim. pulse: only the most urgent one
 "next": "The server hall gets warm, then the radar slows down.",          # what comes if it waits, in words
 "owner": "olav", "status": "Olav is on the way, 3 minutes",               # one line for the list: who is on it, or what it waits for ("Waits for you", "Waits for a technician")
 "waits": "",                                             # "" "you" "person" "part" "runway" "weather" "outside"
 "tasks": [{"id": 3, "text": "Close pipe A and fill up", "who": "olav", "state": "going", "left_s": 180.0}],      # state waits going working done stopped
 "proposal": {"who": "bea", "text": "Let outside air blow through the hall, then send Olav to the pipe.", "order": "switch:fresh"},        # {} when nobody proposes. Yes = order(id, proposal.order)
 "told": {"who": "olav", "how": "phone", "text": "There is water on the floor down here."},
 "known": ["1.4 bar left", "Pipe A drips"], "story": [{"t": 1312.0, "clock": "17:13", "who": "olav", "text": "..."}],
 "from": [12], "led_to": [19],                            # chains: the incidents that caused it, and those it caused
 "system": "water", "ref": {"callsign": "", "ac_id": 0, "stand": "", "pair": "", "person": "", "machine": ""},
 "large": false, "services": [],                          # large: people in danger (EMERGENCIES.md). services: [{id "fire"|"ambulance"|"police"|"tug"|"bus", name, state "called"|"coming"|"there"|"working"|"leaving", left_s}]
 "t0": 1290.0, "state": "open", "outcome": "", "leaves": []}                    # state open | after (people are clearing up) | closed. leaves: what the airport keeps from it
```
`left_s` in tasks and services is what the person would say if asked. Please show it as words ("3 minutes"), never as a running countdown.

One order from `orders(id)`: `{"id": "send:olav", "group": "send", "who": "olav", "label": "Send Olav", "note": "3 minutes away, about 4 to mend it", "ok": true, "why": ""}`. With `ok` false `why` says what is missing. Groups, in this order:
| group | what it is | examples of `id` |
|---|---|---|
| "switch" | at once, from here, by remote control. Often only the way round, not the repair | `switch:fresh` `switch:pump` `switch:grid` |
| "send" | a person goes there and works. Every one who could do it, best first, also those who are busy | `send:bea` `send:chief` |
| "close" | stop using it, so that it cannot get worse: a gate, a runway, a taxiway, the fuel, a system | `close:runway:09L/27R` `close:stand:14` `close:fuel` |
| "call" | somebody from outside. Needs its real time, some cost money | `call:police` `call:firm` `call:ambulance` |
| "tell" | words: hold arrivals, ask the crew, tell the airline, speak to the hall | `tell:center:15` `tell:crew:fuel` |
| "hand" | hand the whole thing to somebody | `hand:noor` |
There is no right answer in the list. Several work, each costs something, more than one can be given. The free orders of the other parts do the same.

Serious emergencies (`BossKinds.STORY`): `b.ops.of(i)` gives the `BossOp` or null. `i.asks` are open questions, also in ordinary incidents: `[{id, who, text, opts [[id, sentence]], t, wait, other}]`; `b.ops.answer(i, question_id, option_id)`. `b.ops.units` says where the engines, ambulances, police and buses are. Orders have the group "say" and `who` is the one one speaks to.

Large ones and planes: `alarm(level)` 0 stand down, 1 engines stand ready, 2 all engines - `call(service, id := 0)` "ambulance" "police" "firm" "buses" - `stop_arrivals(minutes)` - `reopen(pair, how "at once"|"quick look"|"full inspection")`.

## Systems: `b.systems` (tower and airport)
| Call | Gives |
|---|---|
| `list(side := "", only_bad := false)` | rows in a fixed order, `side` "tower" | "airport" | "": `{id, name, side, group, state "good"|"watch"|"bad"|"off", text "1.4 bar, it should be 2", trend "steady"|"worse"|"better", level 0..1, history [0..1, one every 10 s, the last 10 minutes], feeds [ids], fed_by [ids], feeds_text "server hall, radar computers", incident (id or 0), who "" or person, place, remote bool, remote_why "", worn 0..100}` |
| `one(id)` | the same row and `controls`: `[{id, label, kind "switch"|"choice"|"press", value, options [{value, label}], note, ok, why, danger bool}]` and `parts` (for boards: every breaker; for computers: every server) `[{id, name, state, text, control}]` |
| `worst(n := 5)` | what needs a look, worst first |
| `chain(id)` | what goes down with it, in order: `[{id, name, after "in about 6 minutes"}]` |
Orders: `control(system, control, value, sure := false)` the real switch, at once - `send(system, person := "")` somebody goes there and puts it right ("" = whoever is free) - `service(system, t0 := now)` plan its service.
Remote control lives on network, power and the remote unit. When one is gone `remote` is false, `remote_why` says why, and the controls answer no: somebody has to go there.
Ids, tower: `mains lines transformer gen1 gen2 fuel_store batteries board_main board_ess board_ups` `chillers water cooling_unit` `computers network radar_computers flight_data recorder clocks` `radio_main radio_standby aerials phones` `fire_alarm hoses` `doors lifts cameras desks lights heating`.
Airport: `grid runway_lights approach_lights taxi_lights stop_bars` `ils_27R ils_27L ils_09L ils_09R radar_head surface_radar wind visibility cloud links` `runway_n runway_s drains birds` `fuel_farm deice_store bridges ground_power baggage fire_station vehicles fence`.

## People: `b.staff`
| Call | Gives |
|---|---|
| `list()` | cards in the order of the board: `{id, name, short, role "controller"|"technician"|"airfield"|"electrician"|"security"|"fire"|"ramp"|"snow"|"liaison", place, place_name, pos, state "work"|"way"|"break"|"free"|"aside"|"away", desk "TWR" or "", doing "mending a pipe", left_s (-1 = open end), incident (id or 0), queue [incident ids], load 0..1, load_word "busy", tired 0..100, tired_word "needs a break", mood 0..100, bond 0..100 (trust in you), since_min, skill 0..1, skills {DEL,GND,TWR,APP}, rated ["DEL"..], voice int, tone 0 calm .. 1 breathless, rights (how many are given), note}` |
| `person(id)` | one card |
| `desks()` | for DEL GND TWR APP: `{pos, name, who, helper, joined (other desk of the same person or ""), load 0..1, planes, waiting, longest_wait_s, reaction_s, error (share), slips, boss bool, state "good"|"watch"|"bad"}` |
| `reserves(pos)` | people who could take this desk now, best first: cards with `fit` 0..1 and `why` |
| `who_can(incident_id)` | people who could go, best first: cards with `eta_s`, `work_s`, `why` |
| `slips` | mistakes and missed calls today: `[{t, pos, who, text, callsign}]` |
Ids: `walter ingrid samuel noor` (Tower, Approach, Ground, Delivery) `elif jonas` (reserves) `bea olav` (technicians) `ops1` (airfield car) `electric` (airfield electrician) `guard` (security) `chief` (fire and rescue) `ramp` `tug` (ramp chief, tow team) `snow` `liaison`. Names come from `person(id).name`. "deputy" speaks only on easy.

Orders: `send(person, incident_id, sure := false)` - `call_off(person)` leaves what he is doing - `assign(person, pos)` (walks there, sits beside the other for 40 s, then takes over; the other one is free) - `relieve(pos, by)` the same, and the one who leaves goes on a break -
`rest(person, minutes := 8)` - `recall(person)` ends a break - `help(pos, person)` splits the desk - `unhelp(pos)` - `join(pos, with)` the person at `with` also takes `pos` - `split(pos)` gives it back to a free person - `teach(person, pos)` sits in and learns, both are slower meanwhile -
`talk(person)` a kind word; costs you nothing but works once in a while - `extra(role)` somebody comes from home: money, and 15 to 20 minutes.
Everybody does one thing at a time. A second order goes into his queue; `sure` pulls him away at once.

## Trust: `b.trust` ("what they may decide alone")
| Call | Gives |
|---|---|
| `rights(person)` | `[{id "gates_5", who, text "Moves planes to another gate if nobody waits longer than 5 minutes", on bool, used int, mistakes int, last "17:05 moved MBA52 to gate 9", kinds [incident kinds it covers]}]` |
| `given()` / `all()` | those that are on / all |
| `book` | what they did without asking: `[{t, clock, who, text, good bool, incident}]` |
Orders: `give(right_id, on := true)` - `give_all(person, on := true)`.
With a right they start at the first sign and do not ask. Without it they propose, and wait for you for a while. Trust costs mistakes: fewer with skill and rest, more with tiredness.

## Gates: `b.gates`
| Call | Gives |
|---|---|
| `rows(kind := "")` | the 37 stands: `{id, name "Gate 4", kind "gate"|"remote"|"cargo"|"ga", size 1..4, closed "" or why, bridge "ok"|"stuck"|"", visits [visit], free_until, incident}`; `kind` "terminal" "remote" "cargo" "ga" or "" for all |
| `visit(key)` | `{key, callsign, ac_id (0 = not here yet), type, size, airline, airline_name, people, kind "arrival"|"departure", stand, t0, t1, planned0, planned1, late_s, state "planned"|"inbound"|"landed"|"waiting"|"here"|"leaving"|"gone", ready 0..1, holds [why it is late], clash (key of the other) or "", tow {}, deice "none"|"needed"|"queued"|"now"|"done", connection "38 people for Albatross 12" or ""}` |
| `clashes(minutes := 60)` | `[{a, b, stand, t, gap_s (negative = overlap)}]` |
| `can_use(key, stand)` | `{ok, why, late_s, walk_min}` while a plane is dragged over another row |
| `best(key, n := 3)` | the best other stands: `[{stand, score, note}]` |
| `deicing()` | `{needed bool, order [key], working [key], fluid_l, minutes_each}` |
| `free_stands(kind := "terminal")` | `{free, of}` |
Orders: `move(key, stand)` - `tow(key, stand)` a parked plane, with the tow team - `hurry(key)` leaves sooner, some bags stay - `hold(key, minutes)` waits for passengers - `close(stand, minutes, why)` - `open(stand)` - `deice_first(key)`.
These are the stands the simulation really uses: what you move here is where the plane goes.

## Runways: `b.runways`
`state()` = `{flow "WEST"|"EAST", landing ["27R"], departing ["27L"], turning bool, rate (agreed), wish (what you asked Center for, 0 = nothing open), possible (what the weather, people and beams allow), why_not [reasons], demand [{t, n} for every 10 min], waiting_out (planes Center holds for us),
runways {pair: {pair, name, state "open"|"closed"|"works"|"inspection", why, until_t, surface "Wet", braking "good", codes, inspected_min (minutes ago), due bool, beam "Ready for fog", lights 0..1, tail_kt (tailwind now), rubber 0..1, busy_with (team on it or "")}}, low_vis bool, wind {dir, kt, gust}, turn_t (when the wind will favour the other direction, -1), snow_mm}`
Orders: `turn(flow)` - `set_rate(n)` 10..36 landings an hour; Center answers after about 40 s and it works from the next planes - `inspect(pair)` - `clean(pair, how "sweep"|"plough"|"deice"|"rubber")` - `birds(pair)` - `close(pair, minutes, why)` (0 = until you open it) - `open(pair)` - `one_runway(pair, on)` everything uses the other one - `low_vis(on)`.

## Upkeep: `b.upkeep`
| Call | Gives |
|---|---|
| `list(only_due := false)` | worst first: `{id (= system id), name, place, place_name, condition 0..100, trend (points an hour, negative), state "good"|"worn"|"due"|"failing"|"broken"|"working", word "Runs warm", due_t (when it reaches 25), risk 0..1 in the next hour, needs_min, crew "tech"|"electric"|"fire"|"snow"|"ramp", part, part_state "none needed"|"in stock"|"ordered"|"missing", part_t, closes "Runway 27R" or "", cost "20 min without the landing beam 27R", weather_ok bool, slot (id or 0), late_days, used "31 landings today"}` |
| `machine(id)` | one of them |
| `slots` | `[{id, machine, name, who, t0, t1, state "planned"|"walking"|"working"|"done"|"off", closes, cost, late bool}]` |
| `check(id, t0, who)` | what a slot would cost before you order it: `{ok, text, clash "weather"|"traffic"|"part"|"person"|"", landings_hit int, t1}` |
| `parts()`, `budget`, `spent` | `[{id, name, stock, coming int, eta_t, price, express_price}]`, thousands for this day |
| `notes` | what was put off, by whom, when: `[{t, text}]` |
Orders: `plan(machine, t0, who := "")` - `move(slot, t0)` - `cancel(slot)` - `now(machine, who := "")` - `put_off(machine, why := "")` - `order_part(part, express := false)` - `test_generator()`.
Worn machines are the ones that fail. Drag a slot: call `check()` while it moves, `move()` when it is let go.

## Questions that are no incident
`b.decisions`, most urgent first: `{id, kind, team, who, via "walk"|"phone"|"radio"|"desk", title, text, facts [["Elif", "rested"]], options [{id, label, note, ok}], by_itself "what they do without you", urgent, t, place, ref, call}`. `b.answer(id, option_id)`, `b.decision(id)`. Never more than three. They are requests of people; "something else" is any free order. Nothing has to be answered.

## Phones: `b.phones`
`waiting()` = `[{id, who "center", name "Bay Center", about "wants to know your landing rate", line "red"|"outside"|"inside", rings_s, incident, decision}]`, `log` `[{t, name, text, how "answered"|"missed"|"made"}]`, `book()` `[{id, name, can [{id, label, ok}]}]`.
Orders: `pick_up(id)` the caller speaks, and what he knows or wants is there (new incident, new fact, or a decision) - `ring(who, what)` from the phone book - `hang_up(id)`. `trust` `{center, airlines, police, press, town}` 0..100, `trust_words(who)`.

## Channels: `b.channels`
`TWR GND DEL APP guard desks field ramp fire tech security center atis all`. Everything that comes with `line`, `Bus.radio_message` or the `line` of the field is sorted by itself; people from outside say things only here with `say(id, who, text, {lvl 0..2, ac, how})` (`lvl` 2 = serious: the lamp turns red). Signal `said(id, entry)`; entry `{t, who, name, text, me, how "air"|"set"|"wire"|"room"|"low"|"hall"|"tape", lvl, ac}`.
`lines(id)` `last(id)` `lamp(id)` `speaks(id)` `alerts()` - `listen(id, on)` `set_volume(id, 0..10)` `take(id)` in front - `open(id)` `shut()` the microphone.
`air.ways(id)` `air.targets(id, way)` `air.says(id, way, key)` `air.say(id, way, key, what, sure)`: ways "whisper" "step" "all" "hall". `air.mine` = planes that listen to the boss now, by id.
New hints: a line in `BossChatter.TIPS`: `{kind of incident: [channel, who, conversations, button, answer, minutes until it happens]}`.

## The desk top: `b.desk` (the real things; the same functions, wired here)
`items()` = `[{id, name, kind "phone"|"mic"|"cover"|"key"|"knob"|"lamp", value, ok, why, covered bool, note}]`: `phone_1 phone_2 red_line mic crash_alarm close_n close_s lights gen_start evacuate call_lamp`.
`use(id, value, sure := false)`: `close_n` true/false, `lights` 0..5 for all runway lights, `gen_start` "RUN"|"AUTO"|"OFF", `crash_alarm` 0..2 (cover up first: `lift(id, on)`), `evacuate` true/false. `channels()` = `[{id "all"|"technicians"|"airfield"|"fire"|"ramp"|"snow"|"tower", name, says [{id, label, note}]}]` and `speak(channel, say_id)` for the hand microphone: words to a whole team ("Everybody: storm in ten minutes, secure the ramp").

## Status bar: `b.bar()`
`{clock "17:13", landings 28, rate 34, late 3, in_air 9, gates_free 6, gates 21, tired 1, open 4, danger 0, calls 2, runways {pair: {name, state, text}}, fire {category 9, engines 3, state}, power {text "City line A", state}, machines {text "All running", state}, weather {now "Rain, 14 knots", text "Fog from 18:20", state}, money {spent, budget}, worst {incident, text} or {}}`

## Next hours: `b.today(hours := 3.0)`
`[{t, clock, kind "weather"|"slot"|"break"|"gate"|"runway"|"part"|"incident"|"call"|"note", text, state "done"|"now"|"next"|"at risk", ref, movable bool}]`, sorted.

## The day: `b.day`
`briefing()` = `{day 4, title "Sea fog that lifts at ten", lines [..], weather, works [..], people [..], watch "The landing beam 27R is due"}`; `forecast(hours := 3.0)` = every 15 min `{t, clock, wind_dir, wind_kt, gust_kt, vis_sm, ceiling_ft, rain, snow, thunder, temp_c, sure 0..1, words "Rain", flow}`. The further away, the less exact.
`figures()` = `{safety, on_time, people, machines, total}` 0..100 now; `why(figure)` = `[{t, text, points}]` the entries behind it.
`report()` = `{figures, best {text, points}, worst {text, points}, tomorrow [..], landed, departed, late, diverted, incidents, by_kind, orders, story}`. Machines, parts, people, trust and budget are saved (`user://boss_airport.json`) and are there the next day.

## Taking over
`b.stations()` = `[{id, name, who, panels [two panel ids to open on your own screens], ok, why, boss bool}]`. `b.take(station)`: "DEL" "GND" "TWR" "APP" (the controllers' desks, `Game.staffing` changes), "TECH" (you mend it: `b.mend(incident_id)` or your own hands down there), "FIELD" "GATES" "FIRE" "SNOW" (their people do only what you order, at that station).
`b.give_back(station := "")` ("" = all). Both return the sentence of the person ("Four on final, Skylark 77 is number one, wind is turning. All yours."). `b.holding` = stations the boss has. The rest keeps running without its boss.

## First evening
`b.reporting()` = `{teams [..], systems [..], next_t}`; `b.all_hands()` = everybody reports at once. Teams that do not report yet look after their own things.

## Places
"desk:TWR" "beside:TWR" "boss" (in front of your desk) "ops" (operations room, level 9) "break" "stairs" "level:10" "level:B" "level:11" "level:12" "workshop" "station" (fire station) "terminal" "bags" (baggage hall) "farm" (fuel farm) "gate:west" (fence gate) "field" "runway:09L/27R" "stand:4" "taxi:A3" "out" (off the airport).
`b.place_name(place)` gives the words, `b.place_pos(place)` a point in the world for cameras and maps. `person(id).place` is where somebody is now (on the way: where he goes), `pos` where he really is. Vehicles that drive are in `Sim.vehicles` (with `who` = person id) and `Game.field.jobs`.

## Example: the incident list
```gdscript
func setup(_ctx: Dictionary) -> void:
	Bus.shift_started.connect(func(_c): _follow.call_deferred()); _follow()
func _follow() -> void:
	b = BossMode.brain
	if b != null: b.changed.connect(func(w): if w in ["incidents", "staff"]: queue_redraw())
func _draw() -> void:
	for i in b.incidents.open(): row(i.title, i.where, i.stage_word, i.status, i.level, i.pulse)
func _pressed(incident: Dictionary, order: Dictionary) -> void:
	var a := b.incidents.order(incident.id, order.id)
	say(a.text); if a.has("sure"): ask_again(order)
```
For pictures and tests without waiting: `BossMode.demo(seconds := 1500.0, cfg := {})` starts boss mode, runs it on with nobody deciding and returns the brain (`{"boss_bot": "trust"}` = a good boss plays meanwhile).
