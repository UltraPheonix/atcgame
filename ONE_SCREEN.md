# Two glasses for each desk

The owner, 31 December: "the screens everywhere are too confusing, please find a way to integrate the radar and the comms screen, maybe make each station one long screen, i dont know, its up to you". Out of several
drawings he chose this one: the big map with the orders beside the chosen plane, and the full radio screen right next to it for complex calls. The drawings had a map glass of 2400 x 1040 and a radio glass of 860 x 1040.

## The map glass: `work_twr`, `work_gnd`, `work_app`, `work_del` (panels/work.gd)
    | time, wind, information ................................................ the one warning |  work_top.gd
    | Waiting for you |                                                                       |  work_list.gd
    | who, what, how  |   the map: work_field.gd (Tower, Ground), work_air.gd (Approach,      |
    | long            |   Tower on the switch Field | Air), work_gates.gd (Delivery)          |
    | then who comes  |   beside the chosen plane a card with at most four keys: work_card.gd |
    | next            |                                                                       |
    | what you will say ............................................ the last call on the radio |  work_foot.gd

## The radio glass: `talk_twr`, `talk_gnd`, `talk_app`, `talk_del` (panels/command.gd with the page panels/talk_page.gd)
Out of three drawings the owner chose "the sentence is the screen".

    | who else waits, two places; nobody: the last thing heard, faint                        |
    | THE PLANE  type, place                                             how long it waits   |
    | "its own words"                     or: You said 27R  They answered 27L  [Correct ...] |
    |----------------------------------------------------------------------------------------|
    | You will say on Tower 118.300                                    what speaks against it |
    | the sentence, large: a grey box is a word that can be changed, white the open one,     |
    | orange a missing one                                                                    |
    |----------------------------------------------------------------------------------------|
    | EITHER all orders of the desk, each always in its place, OR the choices for the word   |
    | that was touched. After a choice the orders come back.                                  |
    metal: Roger, Stand by, Say again, Light signal, Erase all, Volume, and the bar "Say it"

- The bar is the only way to send on this glass. It lights when something is chosen and nothing is missing. For the lamp it says "Show it".
- Which orders a desk has and where they stand, what everything is called, why something is not possible: panels/talk_words.gd. How the sentence is cut into words and lines: panels/talk_sentence.gd. The choices for a
  word: panels/talk_pick.gd. The orders come from `sim/commands.gd`, the words and blanks from `core/instruction_book.gd`; the suite `talk` proves that none of them is without a way to it.
- The page has five parts (panels/command_area.gd), and only a part whose content has changed is drawn again.

## What holds for both
- One plane is chosen on both glasses at the same moment, wherever one touches it: on the map, in the list, in the conversation. Touching a plane that calls opens the usual answer; its key is the white one.
- What is built on one glass shows on the other: both read `ui/composer.gd`.
- No fact twice on one glass. No label on another one or on a plane; a name that finds no room is left out.
- What speaks against an order stands there as a fact ("NTC272 is lined up on 27L"), never as advice.
- Orange is "somebody waits for you", red is danger, white is what is chosen and what happens next.
- A fault of one computer takes away the part it feeds, not the whole glass: without a radar the map says so and the list goes on.
- A glass is drawn again only when something on it has changed, planes that move at most ten times a second. `station_speed --play` measures it.

## Three different things
- **What it shows and how it works**: the parts named above. What a pilot usually gets as an answer: panels/work_answers.gd.
- **Where it stands**: the rectangles at the top of panels/work.gd.
- **What it looks like**: `ui/style.gd`, for every screen of the game.

A picture with real traffic: the suite `work` with `--desk=GND --out=DIR --shots=normal,talk,busy,trouble,nobody,orders,air,wind`.
