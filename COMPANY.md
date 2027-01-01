# One company, two airports (version 0.4.9)

The premise, in the owner's words: "you're running an ATC company. You start in the small one, and then eventually you buy the bigger tower [...] the more you build, the more money you make in the
smaller one, and then make the building feature in the medium one too, so that eventually you can move to the bigger one. [...] players actually have to do things, and [...] it matters how many
planes you're landing and how many planes you're turning around, while keeping the simulation accurate for all the towers." His answers stand in DESIGN.md.

## The way up
1. **The island** (small tower, alone). Everybody who lands pays by weight, pays again when leaving, and extra when on time. Every building brings planes or money.
2. **Buying the big tower**: $12,000, a good name of 45, 90 planes. He pays it on the laptop, with the button under the goal.
3. **The big airport** is partly closed: runway 09R/27L, gates 14 to 21, a few stands. He opens the rest (BAY in career/data/projects.gd), hires people, signs airlines.
4. **The next goal**, always in sight: the massive tower for $150,000, a good name of 70, 500 planes at the big airport. Reaching it brings a letter; the money stays his until that version comes.

## What a plane brings (both airports)
- Landing: $42 + $11 a tonne. Leaving: half of it. Parking by size. On time (landing within 4 minutes of the plan, in the air within 14 minutes after the planned push): 15% more at the island, 35% at
  the big airport, where a quick turnaround is the business.
- Hours without him (asleep, or in the other tower) bring 35% of it at the big airport and 50% at the island: others do the work and keep their share.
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
`career/places.gd` the two places. `career/firm.gd` the big airport while he is there. `career/manager.gd` the hired manager. `panels/firm_*.gd` the office. `small/` the island. Files of the player:
`user://company_/career.json` (the company) and `user://company_bay.json` (the big airport as it stood, written by core/freeplay.gd).
