# One company, two airports (version 0.4.9)

The premise, in the owner's words: "you're running an ATC company. You start in the small one, and then eventually you buy the bigger tower [...] the more you build, the more money you make in the
smaller one, and then make the building feature in the medium one too, so that eventually you can move to the bigger one. [...] players actually have to do things, and [...] it matters how many
planes you're landing and how many planes you're turning around, while keeping the simulation accurate for all the towers." His answers stand in DESIGN.md.

## The way up
1. **The island** (small tower, alone). Everybody who lands pays by weight, pays again when leaving, and extra when on time. Every building brings planes or money.
2. **Buying the big tower**: $12,000, a good name of 45, 90 planes, five things built on the island. He pays it on the laptop, with the button under the goal. In the night the boat takes him over, and he wakes in the bedroom on floor 7.
3. **The big airport** is partly closed: runway 09R/27L, gates 14 to 21, a few stands. He opens the rest (BAY in career/data/projects.gd), hires people, signs airlines.
4. **The next goal**, always in sight: the massive tower for $150,000, a good name of 65, 200 planes he was there for at the big airport. Reaching it brings a letter; the money stays his until that version comes.

## What a plane brings (both airports)
- Landing: $42 + $11 a tonne. Leaving: half of it. Parking by size.
- On time at the big airport: 40% more (Places.QUICK). More than 25 minutes late: a quarter of the fee stays with the airline (LATE). Seven minutes with running engines and not moving: a bill (HELD_S). $6 for
  every passenger while he is there.
- Hours without him (asleep, or in the other tower): at the big airport 55% of the planes come and 35% of the fee is his, without the extras; the island brings half under Vera.
- Mistakes of his cost what they cost in career/settle.gd FINES.

## The big airport, by day
- 06:00 to 22:00, the clock runs eight times as fast as the planes: a whole day is two hours. The cargo apron opens the night.
- Traffic grows with what is open and signed (Places.rate), and shrinks with every desk where nobody sits.
- **Desks**: Delivery, Ground, Tower, Approach. At each sits he, one of his people, or nobody: then Bay Center works it from far away, for money per plane, slowly, and sends fewer planes.
- **People** (career/data/bay_people.gd): the controllers one knows from boss mode, with their faces, voices and skills. A day wage plus a bonus for every plane. They tire, rest, learn, want things;
  two unpaid days and they leave.
- **The boss table** is his own job as well: trouble comes as in boss mode, fewer at a time (level "company"), and what it costs is booked. Sitting at another desk he is called on the telephone there.
- **The manager** sits at that table when he does not: decides alone up to the limit he sets, and rings him above it. A good one costs more and chooses better.
- **The office on floor 7**: money (account, bank, airlines), people (hiring, desks, manager), and the wall with the whole airport, where he buys the closed parts. The bedroom beside it.
- **Sleep**: the day ends at 22:00 without him if he goes earlier, the books close, the report lies in the diary, he wakes at 06:00.

## Two places, one purse
`career/places.gd`. What belongs to a place (buildings, contracts, equipment, people at desks, its airfield) is swapped in and out of `co.s`; cash, loans, name, calendar and books are one.
Every place knows until which hour of the day it is accounted for (`done_until`): hours lived are booked live, the others by `absent()`. The boat across the bay takes an hour.

## Files
`career/places.gd` the two places. `career/firm.gd` the big airport while he is there. `career/manager.gd` who can be hired as manager, `career/firm_chief.gd` the manager at work and the telephone at his own desk. `career/firm_staff.gd` the people at the desks and the
handover. `career/firm_night.gd` the night. `career/firm_guide.gd` what Grace tells him in the first days. `tests/firm_trip_test.gd` walks the whole journey. `panels/firm_*.gd` the office. `small/` the island. Files of the player:
`user://company_/career.json` (the company) and `user://company_bay.json` (the big airport as it stood, written by core/freeplay.gd).

## Measured
- The island until the big tower (`--suite=small_company --until=5`): 7 to 8 days, 3.4 to 4.1 hours for somebody who makes no mistakes. Who builds nothing may not buy it, however long he saves.
- The big airport until $150,000 (`--suite=career_bay --way`): 6.4 to 7.6 hours of play. Thirty days only in bed: about $38,000 and a name of 30, so no shortcut.
- One runway: what blocks it for long (a plane in the grass, a stuck gear) only happens with two runways; the rest is rarer and cleared faster (Firm.seldom, Firm.rush).
