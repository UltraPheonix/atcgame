# Boss mode: the brain, and how screens, phones and people use it

Pure simulation. It draws nothing and knows no node. Boards, phones, the whiteboard and the visible people read its questions, listen to its signals and give its orders.
`EMERGENCIES.md` stands above this file: no timer bars, no quiz. Waiting for the boss never stops the world; people act by themselves when they must.

## Getting at it
```gdscript
Game.start_shift({"boss": true, "minutes": 60, "weather": "fair", "hour": 16.5, "traffic": 0.7})   # every desk is staffed by people
var b := BossMode.brain          # BossBrain, or null when boss mode is off. A NEW object every shift: read it again after Bus.shift_started
if b == null: return             # draw "Boss mode is off"
```
`BossMode` (`boss/boss_mode.gd`) is a module of `core/main.gd`. It makes the brain, steps it with simulated time and lets go of it. Optional keys of the config: `boss_day` ("sea fog", see `BossDay.DAYS`),
`boss_help` "trainee" | "normal" | "expert" (at most one new decision every 22 / 15 / 9 s), `boss_save` false = start with a fresh airport and save nothing.

Parts: `b.staff` people, `b.upkeep` machines, `b.gates` stands, `b.runways` runways and landing rate, `b.incidents`, `b.phones`, `b.day` briefing, forecast, figures.
Times called `t`, `t0`, `t1` are simulated seconds since the shift began (`b.time` is now). `b.clock(t)` gives "17:13". Durations are seconds and end in `_s`, or minutes and end in `_min`.
Everything returned is a plain Dictionary or Array you may read every frame; please do not write into it.

**Every order returns** `{"ok": bool, "text": String}`: what the person answers, ready to show or speak ("On my way. Four minutes to the plant hall."). If somebody thinks the order is wrong it returns
`{"ok": false, "sure": true, "text": "Then nobody works Ground. Do you mean it?"}`: give the same order again with `sure = true` as its last argument and it is done.

## Signals of BossBrain
| Signal | When |
|---|---|
| `asked(d)` | a new decision waits for the boss (Dictionary, below) |
| `settled(d, option_id, by)` | it is decided. `by` "boss", or "team" when they had to do it themselves (`option_id` then says what they did), or "gone" when it solved itself |
| `line(who, text, how)` | somebody says something. `who` = person id, or a caller id. `how` "walk" (comes to you) / "radio" / "phone" / "desk" (across the room) |
| `moved(person_id, from, to, walk_s)` | somebody gets up and walks. Places below |
| `rang(call)` / `hung_up(call_id, how)` | a phone rings / it stops: "answered", "gave up", "done" |
| `changed(what)` | redraw: "staff" "upkeep" "gates" "runways" "incident" "calls" "day" "figures" |
| `event(e)` | one thing that happened, for the time line and cameras: `{t, kind, text, place, ref, level "info"/"good"/"warn"/"bad"}` |
| `handed_over(station, person_id, text, to_boss)` | a desk or station changed hands, with the sentence that goes with it |
| `finished(report)` | the day is over: `b.day.report()` |

## Decisions
`b.decisions` holds those that are open, most urgent first (never more than three at normal help).
```gdscript
{"id": 41, "kind": "gate_clash", "team": "gates", "who": "ramp", "via": "walk",      # who asks and how: "walk" "phone" "radio" "desk"
 "title": "Gate 4 is still taken", "text": "Meridian 52 lands in 6 minutes. Northcoast 1154 needs 9 more minutes at gate 4.",
 "facts": [["Gate 6", "free until 18:05"], ["Gate 33", "free, by bus"]],
 "options": [{"id": "move:6", "label": "Send it to gate 6", "note": "Passengers walk 4 minutes", "ok": true},
			 {"id": "wait", "label": "Let it wait", "note": "About 5 minutes on the taxiway", "ok": true}],
 "by_itself": "The ramp looks for another gate when it has waited 4 minutes.",         # what people do without you; show it small
 "urgent": false, "t": 1312.0, "until": 1430.0,                                       # when they stop waiting for you. NEVER draw this as a countdown
 "place": "stand:4", "ref": {"visit": "MBA52", "stand": "4"}, "incident": 0, "call": 0}
```
`b.answer(id, option_id)`. An option with `ok` false is shown grey, its `note` says why. `b.decision(id)`, `b.waiting() -> int`. The same things can always be done by the free orders below; doing nothing is allowed.
`team` is one of "controllers" "technicians" "airfield" "fire" "gates" "snow" "outside" and says on which board the decision belongs: People, Upkeep, Runways, Incident, Gates, Runways, Calls.

## Status bar: `b.bar()`
`{clock "17:13", landings 28, rate 34, late 3, in_air 9, gates_free 6, gates 21, tired 1, machines {text "All running", state "good"|"watch"|"bad"}, weather {text "Rain from 18:20", state}, worst {text, state, ref} or {} }`

## Today: `b.today(hours := 3.0)`
The time line, sorted: `[{t, clock, kind "weather"|"slot"|"break"|"gate"|"runway"|"part"|"incident"|"call"|"note", text, state "done"|"now"|"next"|"at risk", ref, movable bool}]`

## People: `b.staff`
| Call | Gives |
|---|---|
| `list()` | cards in the order of the board: `{id, name, role "controller"|"technician"|"airfield"|"fire"|"ramp"|"snow"|"liaison", place, place_name "Server hall", state "work"|"walk"|"break"|"free"|"aside", desk "TWR" or "", doing "changing a fan", left_s (-1 = open end), load 0..1, load_word "busy", tired 0..100, tired_word "needs a break", mood 0..100, since_min, skill 0..1, skills {DEL,GND,TWR,APP}, rated ["DEL"..], voice int, tone 0 calm .. 1 breathless, note}` |
| `person(id)` | one card |
| `desks()` | for DEL GND TWR APP: `{pos, name, who, helper, joined (other desk of the same person or ""), load 0..1, planes, waiting, longest_wait_s, reaction_s, error (share), slips, boss bool, state "good"|"watch"|"bad"}` |
| `reserves(pos)` | people who could take this desk now, best first: cards with `fit` 0..1 and `why` |
| `slips` | mistakes and missed calls today: `[{t, pos, who, text, callsign}]` |
Ids: `walter ingrid samuel noor` (the four desks) `elif jonas` (reserves) `bea olav` (technicians) `ops1 electric` (airfield crew) `chief` (fire and rescue) `ramp` `snow` `liaison`. Names come from `person(id).name`.

Orders: `assign(person, pos)` (walks there, sits beside the other for 40 s, then takes over; the other one is free) - `relieve(pos, by)` the same, and the one who leaves goes on a break - `rest(person, minutes := 8)` - `recall(person)` ends a break -
`help(pos, person)` splits the desk: a second person beside the first - `unhelp(pos)` - `join(pos, with)` the person at `with` also takes `pos` - `split(pos)` gives it back to a free person - `teach(person, pos)` sits in and learns, both are slower meanwhile - `talk(person)` a kind word; costs you nothing but works once in a while.

## Upkeep: `b.upkeep`
| Call | Gives |
|---|---|
| `list(only_due := false)` | worst first: `{id, name, place, place_name, condition 0..100, trend (points an hour, negative), state "good"|"worn"|"due"|"failing"|"broken"|"working", word "Runs warm", due_t (when it reaches 25), risk 0..1 in the next hour, needs_min, crew "tech"|"electric"|"fire"|"snow", part, part_state "none needed"|"in stock"|"ordered"|"missing", part_t, closes "Runway 27R" or "", cost "20 min without the landing beam 27R", weather_ok bool, slot (id or 0), late_days, used "31 landings today"}` |
| `machine(id)` | one of them |
| `slots` | `[{id, machine, name, who, t0, t1, state "planned"|"walking"|"working"|"done"|"off", closes, cost, late bool}]` |
| `check(id, t0, who)` | what a slot would cost before you order it: `{ok, text, clash "weather"|"traffic"|"part"|"person"|"", landings_hit int, t1}` |
| `parts()` | `[{id, name, stock, coming int, eta_t, price, express_price}]`, `budget`, `spent` (thousands) |
| `notes` | what was put off, by whom, when: `[{t, text}]` |
Orders: `plan(machine, t0, who := "")` ("" = whoever is free) - `move(slot, t0)` - `cancel(slot)` - `now(machine, who := "")` service or repair at once - `put_off(machine, why := "")` written down - `order_part(part, express := false)` - `test_generator()`.
Drag a slot: call `check()` while it moves, `move()` when it is let go.

## Gates: `b.gates`
| Call | Gives |
|---|---|
| `rows(kind := "")` | the 37 stands: `{id, name "Gate 4", kind "gate"|"remote"|"cargo"|"ga", size 1..4, closed "" or why, visits [visit], free_until}`; `kind` "terminal" "remote" "cargo" "ga" or "" for all |
| `visit(key)` | `{key, callsign, ac_id (0 = not here yet), type, size, airline, airline_name, people, kind "arrival"|"departure", stand, t0, t1, planned0, planned1, late_s, state "planned"|"inbound"|"landed"|"waiting"|"here"|"leaving"|"gone", ready 0..1, holds [why it is late], clash (key of the other) or "", tow {} , deice "none"|"needed"|"queued"|"now"|"done", connection "38 people for Albatross 12" or ""}` |
| `clashes(minutes := 60)` | `[{a, b, stand, t, gap_s (negative = overlap)}]` |
| `can_use(key, stand)` | `{ok, why, late_s, walk_min}` while a plane is dragged over another row |
| `best(key, n := 3)` | the best other stands: `[{stand, score, note}]` |
| `deicing()` | `{needed bool, order [key], working [key], fluid_l, minutes_each}` |
| `free(kind := "terminal")` | `{free, of}` |
Orders: `move(key, stand)` - `tow(key, stand)` a parked plane, about 7 minutes with the tug - `hurry(key)` leaves sooner, some bags stay - `hold(key, minutes)` waits for passengers - `close(stand, minutes, why)` - `open(stand)` - `deice_first(key)`.

## Runways: `b.runways`
`state()` = `{flow "WEST"|"EAST", landing ["27R"], departing ["27L"], turning bool, rate (agreed), wish (what you asked Center for, 0 = nothing open), possible (what the weather, people and beams allow), why_not [reasons], demand [{t, n} for every 10 min], waiting_out (planes Center holds for us),
runways {pair: {pair, name, state "open"|"closed"|"works"|"inspection", why, until_t, surface "Wet", braking "good", codes, inspected_min (minutes ago), due bool, beam "Ready for fog", lights 0..1, tail_kt (tailwind now), rubber 0..1}}, low_vis bool, wind {dir, kt, gust}, turn_t (when the wind will favour the other direction, -1), snow_mm}`
Orders: `turn(flow)` - `set_rate(n)` 10..36 landings an hour; Center answers after about 40 s and it works from the next planes - `inspect(pair, t0 := -1)` - `clean(pair, how "sweep"|"plough"|"deice"|"rubber", t0 := -1)` - `birds(pair)` - `close(pair, minutes, why)` - `open(pair)` - `one_runway(pair, on)` everything uses the other one - `low_vis(on)`.

## Emergencies: `b.incidents`
`current()` the one that matters most or {}, `list()` open and closed ones of today:
`{id, title "Bellwether 441, smoke in the cabin", large, t0, clock_s, state "open"|"recovery"|"closed", callsign, ac_id, place, known [facts that have become clear, newest last], done [{t, who, text}], services [{id "fire"|"ambulance"|"police"|"tug"|"bus"|"inspection", name, state "called"|"coming"|"there"|"working"|"leaving"|"gone", there_t}], closed ["09L/27R"], effects ["5 planes are holding"], decisions [ids], story [{t, text}], outcome ""}`
Its choices are ordinary decisions with `incident` = its id, written as orders to people. More at any time: `alarm(level)` 0 stand down, 1 engines stand ready, 2 all engines and ambulances - `call(service)` - `stop_arrivals(minutes)` - `reopen(pair, how "at once"|"quick look"|"full inspection")`.

## Calls: `b.phones`
`waiting()` = `[{id, who "center", name "Bay Center", about "wants to know your landing rate", line "red"|"outside"|"inside", rings_s, decision (id, 0 before you answer)}]`, `log` `[{t, name, text, how "answered"|"missed"|"made"}]`, `book()` `[{id, name, can [{id, label}]}]`.
Orders: `pick_up(id)` the caller speaks and the decision appears (`d.via` "phone") - `call(who, what)` from the phone book - `trust` `{center, airlines, police, press, town}` 0..100, `trust_words(who)`.
Boards without a phone may simply `answer()` the decision: a call rings with its decision already in `b.decisions`.

## The day: `b.day`
`briefing()` = `{day 4, title "Sea fog that lifts at ten", lines [..], weather, works [..], people [..], watch "The landing beam 27R is due"}`; `forecast(hours := 3.0)` = every 15 min `{t, clock, wind_dir, wind_kt, gust_kt, vis_sm, ceiling_ft, rain, snow, thunder, temp_c, sure 0..1, words "Rain", flow}`. It is a forecast: the further away, the less exact.
`figures()` = `{safety, on_time, people, machines, total}` 0..100 now; `why(figure)` = `[{t, text, points}]` the entries behind it.
`report()` = `{figures, best {text, points}, worst {text, points}, tomorrow [..], landed, departed, late, diverted, decisions, by_team, story}`. Machines, parts, people, trust and budget are saved (`user://boss_airport.json`) and are there the next day.

## Taking over
`b.take(station)`: "DEL" "GND" "TWR" "APP" (sit down at the desk, `Game.staffing` changes), "TECH" (you repair with your own hands: nobody is sent for you), "FIELD", "GATES", "FIRE", "SNOW" (their matters are not asked, you do them at that station), "" is not a station.
`b.give_back(station := "")` ("" = all). Both return the sentence of the person ("Four on final, Skylark 77 is number one, wind is turning. All yours."). `b.holding` = stations the boss has. The brain keeps running: who is not asked decides alone.

## Places
"desk:TWR" "beside:TWR" "boss" (in front of the boss's desk) "ops" (operations room, level 9) "break" (break room) "stairs" "level:10" "level:B" "level:11" "level:12" "workshop" "station" (fire station) "field" "runway:09L/27R" "stand:4" "out" (off the airport). `b.place_name(place)` gives the words.
`b.staff.person(id).place` is where somebody is now (while walking: where he goes). Vehicles that really drive are in `Sim.vehicles` and `Game.field.jobs`.

## Example: a small board
```gdscript
func setup(_ctx: Dictionary) -> void:
	Bus.shift_started.connect(func(_c): _follow.call_deferred()); _follow()
func _follow() -> void:
	b = BossMode.brain
	if b != null: b.changed.connect(func(w): if w in ["gates", "day"]: queue_redraw()); b.asked.connect(func(d): if d.team == "gates": show_question(d))
func _pressed(option: Dictionary) -> void:
	say(b.answer(question.id, option.id).text)
```
For pictures and tests without waiting: `BossMode.demo(seconds := 1500.0, cfg := {})` starts a shift, runs it on with nobody deciding and returns the brain.
