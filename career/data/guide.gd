extends RefCounted
## The first three days: one new thing a day. cfg goes into the shift, steps are ticked off from what happens, office is the one thing to do afterwards.
## done: {event: count}; events are counted by company.gd: takeoff, landing, parked, answered, wind_read, and office actions.

const DAYS := {
	1: {"title": "Day 1: Departures", "goal": "Send two aircraft on their way.", "minutes": 15.0,
		"cfg": {"rate": 12.0, "arrival_share": 0.0, "weather": "clear", "hour": 9.0, "events": false, "dynamic_weather": false},
		"intro": ["You own a small airstrip: one runway, two stands, a laptop and a handheld radio.", "Pilots call you when they want something. Answer, and tell them exactly what to do.", "Today aircraft only leave. Look out of the window before you clear anyone for takeoff."],
		"steps": [{"id": "answer", "text": "Answer the first pilot who calls", "done": {"command": 1}}, {"id": "taxi", "text": "Give a taxi route to the runway", "done": {"TAXI": 1}}, {"id": "takeoff", "text": "Clear two aircraft for takeoff", "done": {"takeoff": 2}}],
		"office": {"text": "Read the day's statement on the laptop. Every landing and takeoff pays a fee.", "done": {"statement": 1}}},
	2: {"title": "Day 2: Landings", "goal": "Bring two aircraft in and park them.", "minutes": 18.0,
		"cfg": {"rate": 12.0, "arrival_share": 1.0, "weather": "clear", "hour": 10.0, "events": false, "dynamic_weather": false},
		"intro": ["Today aircraft arrive.", "Read the wind from the windsock and give it with every landing clearance.", "One aircraft on the runway at a time: the next one lands only when the first has left it."],
		"steps": [{"id": "land", "text": "Clear two aircraft to land", "done": {"landing": 2}}, {"id": "park", "text": "Send one of them to its stand", "done": {"parked": 1}}],
		"office": {"text": "Have the radio serviced. Neglected equipment fails when you need it.", "done": {"service": 1}}},
	3: {"title": "Day 3: Both at once", "goal": "Fit takeoffs between landings.", "minutes": 20.0,
		"cfg": {"rate": 13.0, "arrival_share": 0.5, "weather": "fair", "hour": 9.0, "events": false, "dynamic_weather": false},
		"intro": ["Now they come and go at the same time.", "Decide who goes first. A landing aircraft cannot wait, one on the ground can.", "After the shift, choose what to build first."],
		"steps": [{"id": "land", "text": "Two landings", "done": {"landing": 2}}, {"id": "takeoff", "text": "Two takeoffs", "done": {"takeoff": 2}}],
		"office": {"text": "Start your first building project. Runway lights let you work until 21:00.", "done": {"project": 1}}},
}
const AFTER := "From today you plan your own days: choose the shift, look at the outlook, and prepare for what is coming. The bank lends money if you do not want to wait."
