class_name BossHearsay
extends RefCounted
## First words that are not quite right, and what the one who gets there finds instead. Data only: which of them is said, and how often, decides boss/minds/minds.gd (first_word).
## kind -> [[what, the first word, what he finds, "where" it was said to be]]. One entry is used once in an evening. A kind that is not in here is always told the way it is in boss/kinds.gd.
##   what    "less"   it sounded smaller than it is: more work      "more"   it sounded worse than it is: less work
##           "what"   it is something else, close by: he has come with the wrong tools       "where"  it is not where they said: he has to go on
##   {rw} the runway   {stand} the stand   {cs} the plane. An entry whose word is not known for this one is not taken
## Rules: nobody is ever wrong about people in danger except about the place. Both sentences name the thing or the place, short, the way one says it.
## Nothing in here may contradict what can be ordered (boss/kinds.gd, ways), and no numbers that the machines know better.

const WORK := {"less": 1.12, "more": 0.8, "what": 1.15, "where": 1.0, "": 1.0}      ## what it does to the work that is left. In the middle nothing: whoever orders cannot know it
const LOUD := ["less", "what", "where"]                                          ## these he calls in; that it is only half as bad he writes down

## For things whose usual words are those of somebody who stands there: what he says who only has it on a panel, or from a call. Each once in an evening
const AFAR := {
	"breaker_trips": ["Half the lights on level 11 are off. It looks like a breaker.", "The panel says a breaker's out on level 11.", "Level 11 called. They're in the dark again.", "There goes a breaker on level 11. My panel just blinked.", "Another breaker on level 11. The panel's red."],
	"water_leak": ["The leak alarm in the plant hall has gone off.", "The panel says there's water on the plant hall floor."],
	"hall_smoke": ["The smoke alarm on level 10 has gone off.", "The panel says smoke in the server hall, level 10."],
	"lone_bag": ["Somebody called about a bag without an owner, in the terminal."],
}
const W := {
	# ---- the tower's own machines
	"line_fails": [["less", "The lights blinked. A short dip on line A, I think.", "That was no dip. Line A is dead, and the switch is stuck."]],
	"gen_stops": [["less", "The generator coughed once.", "It didn't cough, it quit. The generator's off."]],
	"transformer_hot": [["less", "The transformer's a bit warm. It's a warm evening.", "It's not the evening. The fan on the transformer has stopped."], ["more", "The transformer's burning up, the panel says.", "The panel reads too high. The transformer's hot because its fan has stopped, that's all."]],
	"fuel_pump": [["less", "Generator 1 has lost a little fuel. Probably just the gauge.", "It isn't the gauge. The fuel really is running out of generator 1's tank."]],
	"battery_string": [["more", "All the backup batteries are weak.", "It's one set of batteries. The others are fine."]],
	"breaker_trips": [["more", "The whole of level 11 is dark.", "It's one breaker on level 11. The rest has power."], ["where", "Something went dark on level 10. I think it's a breaker.", "Level 10 is fine. The breaker's out on level 11.", "Telecom room, level 10", "level:10"]],
	"cooling_fails": [["less", "The cooling on level 11 went quiet. It does that.", "It hasn't come back this time. The cooling unit's off."]],
	"pump_stops": [["less", "Pump 1 is running a bit slow.", "Pump 1 isn't slow. It's standing still."]],
	"chiller_trips": [["what", "The cooling water's getting warm. It'll be the pump.", "The pump's fine. It's chiller 1, it has switched itself off."]],
	"water_leak": [["less", "There's a puddle in the plant hall. Somebody's spilled something.", "Nobody's spilled anything. A pipe in the plant hall is leaking."], ["more", "The plant hall's under water!", "It's a puddle, not a flood. One pipe in the plant hall is dripping."]],
	"water_air": [["what", "One of the water pumps sounds broken.", "The pump isn't broken. There's air in the water pipes."]],
	"water_filter": [["what", "One of the water pumps is getting weak.", "The pump's as good as ever. The water filter in front of it is blocked."]],
	"hose_pressure": [["less", "There's a yellow lamp on the fire panel. It'll be the lamp.", "It's not the lamp. There's hardly any pressure in the fire hoses."]],
	"server_hang": [["more", "The whole server hall is red.", "It's one computer in the server hall. The others are green."], ["what", "The network's slow on two desks.", "The network's fine. A computer on level 10 has frozen."]],
	"card_fails": [["what", "There's a loose cable in cabinet C.", "It isn't a cable. One of the cards in cabinet C has burned out."]],
	"fibre_cut": [["what", "Two computers on the north side have died.", "The computers are fine. The cable to the north side is cut."]],
	"phones_dead": [["less", "One of the phones is dead.", "It isn't one phone. The whole telephone cabinet is down."]],
	"tx_stuck": [["what", "My headset's broken. All I get is noise.", "The headset's fine. A transmitter is stuck on that frequency."]],
	"radio_down": [["less", "My radio cuts out now and then.", "It's not one radio. The main radio's dead, for all four desks."]],
	"aerial_wet": [["what", "I think it's my microphone. They ask for everything twice.", "The microphone's fine. There's water in the plug of the aerial."]],
	"radar_motor": [["less", "My radar picture stutters.", "It doesn't stutter, it stands. The motor on the radar mast has stopped."]],
	"radar_channel": [["less", "I've lost one small plane on the radar.", "It's not just one. The radar transmitter's too weak for the small ones."]],
	"radar_air": [["less", "The radar wants dry air again. That's nothing.", "It is something. The air dryer on the radar is broken."]],
	"radar_ice": [["what", "The radar's turning slowly. That motor's getting old.", "The motor's fine. There's ice on the radar."]],
	"camera_dirty": [["more", "One of the cameras has died.", "The camera's alive. Its window's just filthy."]],
	"mast_stuck": [["what", "No wind at all out there, it says.", "There's wind. It's the mast that's stuck."]],
	"cloud_dirty": [["more", "The cloud meter's broken.", "The cloud meter works. Its window's dirty."]],
	"lift_stuck": [["less", "The elevator stopped for a second.", "It hasn't started again. There are two people in the elevator."], ["more", "Somebody's screaming in the elevator!", "Nobody's screaming. Two people in the elevator, and they'd like to get out."]],
	# ---- outside
	"drain": [["less", "There's a puddle next to {rw}.", "That's no puddle. The drain at {rw} is blocked, and the water's rising."]],
	"frost": [["less", "{rw} looks a bit wet.", "It isn't wet, it's ice. {rw} is slick in the middle."]],
	"birds": [["less", "There's a bird or two next to {rw}.", "One or two? The grass at {rw} is full of gulls."], ["more", "There are hundreds of birds on {rw}!", "Not hundreds. A few dozen, in the grass next to {rw}."]],
	"lights": [["less", "One of the approach lights on {rw} is out.", "It isn't one. Every second approach light on {rw} is out."], ["more", "The approach lights on {rw} are all out.", "Half of them still burn. It's every second light on {rw}."]],
	"ils": [["less", "A crew says the landing beam on {rw} jumps.", "It doesn't jump, it's off. The landing beam on {rw} is dead."]],
	"debris": [["less", "A crew saw a plastic bag on {rw}.", "That's no plastic bag on {rw}. It's a piece of tire, as long as my arm."]],
	"fire_engine": [["what", "Engine 2 won't start. The battery's flat.", "The battery's fine. It's the starter on engine 2."]],
	"wind_sensor": [["less", "The wind reading's a bit slow.", "It's not slow, it's stuck. The wind sensor doesn't turn."]],
	"vis_sensor": [["what", "The sensor says there's fog on the runway.", "There's no fog. The fog sensor's dirty."]],
	"radar_head": [["less", "The big radar turns slower than it should.", "The big radar doesn't turn at all. Something's jammed up on the mast."]],
	"flat_tyre": [["more", "One of them has lost a wheel on the taxiway!", "The wheel's still on. It's a flat tire."]],
	# ---- apron and terminal
	"fuel_pump_farm": [["less", "The fuel farm's a bit slow tonight.", "It isn't a bit slow. Pump A at the fuel farm has stopped."], ["more", "There's no fuel coming from the fuel farm at all.", "There's fuel. Pump B at the fuel farm still runs, it's pump A that's stopped."]],
	"bags": [["more", "The whole baggage hall has stopped.", "It's one belt in the baggage hall. The rest runs."], ["less", "The baggage belt's squeaking.", "It's past squeaking. There's a suitcase stuck in the baggage belt."]],
	"bridge": [["more", "The bridge at {stand} has hit a plane!", "It hasn't hit anything. The bridge at {stand} is stuck, that's all."], ["less", "The bridge at {stand} is slow.", "The bridge at {stand} isn't slow. It doesn't move."]],
	"tow_broken": [["less", "The pushback at {stand} is taking a while.", "It'll take longer. The tow bar at {stand} has snapped."]],
	"ground_power": [["less", "One gate on the west pier has no power.", "It isn't one gate. Four of them on the west pier have no power."]],
	"crowd": [["more", "They're fighting at the counters in hall 1!", "Nobody's fighting in hall 1. They're loud, and they want an answer."], ["less", "A few people are grumbling in hall 1.", "A few? Everybody in hall 1 is angry."]],
	"ill_person": [["where", "There's a man on the floor in hall 2.", "He isn't in hall 2, he's in hall 1.", "Terminal, hall 2"]],
	"water_terminal": [["less", "The floor's wet in hall 3. Somebody should put up a sign.", "A sign won't do. The water's coming through the roof of hall 3."]],
	"flight_crew": [["less", "The crew of {cs} say they can fly for another hour.", "They don't have an hour. The crew of {cs} are nearly out of time."]],
}
