# Free play never stops

The owner: "Free play mode should be continuous, not 30 min shifts." "Time should move, weather should change, and stuff."

Free play is an airport that is open day and night. You arrive, work as long as you like, go home and come back. Nothing ends because a clock ran out.
Boss mode runs on the same endless clock (its report comes at each handover, the game goes on). Scenarios and the tutorial keep their length.

## Time
- One clock, `Sim.hour` plus a date and a weekday. Speed is a setting on the free play page and in the pause menu: **Real time**, **A day in 6 hours** (4 times, the default), **A day in 3 hours**.
  Aircraft, radio, crews and machines always move in real time; only the clock of the world (sun, weather, schedule of the day, colleagues' shifts) runs faster.
- One function turns simulation time into clock time (`Sim.clock_at(t)`); every screen, strip, log and guide text uses it. Never a clock time and a countdown side by side that contradict each other: waiting times and "minutes out" are real minutes, plans are clock times.
- Date and season: sunrise, sunset, temperature and the chance of snow follow the date; the moon has phases.

## Weather with causes
Weather systems move across the bay one after another for ever, and each explains the next: a high (clear, cool night, **fog at dawn that lifts by mid-morning**, fair-weather clouds and sea breeze in the afternoon) -> high cloud and a halo as a warm front nears -> hours of
steady rain and low cloud -> mild, damp, drizzle, south-westerly wind -> **the cold front**: a dark line on the radar, gusts, thunder, wind jumps, temperature falls, then washed clean air with showers and rainbows -> the next high. In winter the same with snow and ice. Lazy days exist too.
- Pressure, wind, temperature, dew point, cloud, rain and visibility belong together, as in nature. The day has its own rhythm: calm nights, gusty afternoons.
- The forecast comes from the same plan with honest errors: right about what, sometimes an hour wrong about when. You can see weather come: on the horizon, on the radar, in the pressure.
- Changes are slow enough to work with: a new runway direction at most about once in 25 real minutes, and never without a sign before it.
- Sky, light, puddles, snow, runway surface, visibility, traffic and calls all follow.

## A day has a shape
Dawn wave (06 to 09), quiet late morning, noon wave, slack, evening wave (16 to 20), last arrivals, night: few planes, heavy cargo, the mail plane, runway works, inspection, ploughing. Weekends differ. The player's traffic level is a multiplier, never the shape.
Desks are joined at night and split in the morning; colleagues change shift three times a day, greet you and hand over. Nights are calm on purpose, but something is always worth watching.

## No end, but rhythm
- No "Shift length". The page asks only: where you work, what time and weather to start with, traffic, difficulty, time speed, dark tower or running tower. The big key is **Open the tower**; if an airport is saved, the first key is **Continue** with day, time and weather.
- Goals are for the next hour and renew quietly. Score, statistics and the logbook run by the hour and by the day. Lists and logs that grow are cut (radio log, moments, replay film, alerts): after 12 hours the game must be as fast as after 10 minutes.
- **Going home** (pause menu, and the coat hook at the door): you hand over in a sentence, see your report, and choose: come back tomorrow morning, this evening, or carry on. The airport goes on without you: day, weather, machines, wear, repairs and people have moved on when you return.
- **A break:** sit down in the break room; a colleague takes your desk, and time may run faster until you get up or somebody calls you.
- **Saving** happens by itself every few minutes and when you leave: date, time, weather plan, machines, field, people, statistics. Planes are not saved one by one; when you continue, the airport is filled again as it would be at that hour.
- After a crash: the investigation as before, then the airport reopens later the same day, with its consequences.

## How we test it
A computer crew runs 72 clock hours without a player: no stuck plane, no error, no growing memory or step time, every hour has the right amount of traffic, at least one full change of weather, fog only when it can exist, forecast against truth with numbers.
A picture every two clock hours from the same window for one day.
