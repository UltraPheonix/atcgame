**An early test version.** If something looks wrong or stops, please say what you did just before.

## Install or update on a Mac
**The easy way:** download `HaldenTower-0.4.8.dmg` below, open it, and drag Halden Tower onto the Applications folder. **You already have an older version?** Quit the game, do exactly the same and press **Replace**. Your saved airport and your settings stay.

The game isn't registered with Apple, so your Mac blocks it the first time you open it. That's normal for a game like this. Open **System Settings**, go to **Privacy & Security**, scroll down and press **Open Anyway**. You only do this once.

**The other way** doesn't need that step, and it also updates the game. Open the **Terminal** (press Command and Space, type `Terminal`, press Return), paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/UltraPheonix/atcgame/main/install.sh | bash
```

A newer macOS may warn you the first time ("Possible malware, Paste blocked"), because the line comes from a web page. That is good to know in general: only paste lines from pages you trust. If you copied it from here, press "Paste Anyway".

It downloads the game, checks the file and puts it into your Applications folder. The same line updates it later, and from this version on the start page also shows an update button. Your saved airport stays as it is.

At every start the game asks GitHub once whether there is a newer version. It sends nothing about you. You can switch that off in the settings.

You need a Mac with an Apple chip (M1 or newer) and macOS 12 or newer.

## Install or update on Windows
Download `HaldenTower-0.4.8-Setup.exe` below and open it. Windows shows a blue window, **"Windows protected your PC"**, because the game isn't signed with a paid certificate. Press **More info**, then **Run anyway**. Do that only if you downloaded the file from this page. The setup needs no administrator, and the game is in the Start menu afterwards. For an update press the button on the start page of the game, or run the newer setup.

You need Windows 10 or 11 (64 bits, no ARM chip), about 3 GB of free space and a graphics card that knows Vulkan or Direct3D 12, with a driver from the last few years. If the picture is wrong, use "Halden Tower (if the picture is wrong)" in the Start menu.

**The Windows version has run on one PC so far.** Version 0.3.0 stuttered there and looked blurry in full screen. 0.4.0 and this version have many repairs for that, but nobody has measured them on a PC yet. Please say how it runs on yours.

## New in 0.4.8
**Your company: the small tower.** Press "Your company" on the start page. You own a tiny airport on an island in the bay, and you do everything yourself, from one desk in one room.
- **You talk to everybody.** Small planes join the circuit, airliners bring passengers, and Truck 1 wants to cross the runway. You give way, land them, send them to a stand and let them go.
- **Old equipment.** A grey computer with big letters, a tired laptop, paper strips, a radio with a battery, a phone, and a signal lamp for pilots who cannot hear you.
- **Your money.** Every landing, every liter of fuel and every parked plane earns something. Airlines write you letters with offers, the bank lends you money and wants it back, and things wear out and have to be repaired.
- **You build.** More stands, a cafe, a fuel station, a hangar for the flying club, runway lights and your own radar. You see them stand outside the window.
- **Trouble.** Gulls on the runway, morning mist, a pilot whose radio is dead, somebody who falls ill on board, a burst tire, an engine that stops on the way in. Lift the red phone in time, and the fire engine comes.
- **Days and nights.** In the evening you close, read the account book and lie down on your bed. The next morning goes on where you stopped. The airport is saved.
- **Vera helps you on the first day.** Afterwards you are on your own.
- Everything you do there counts for the big tower across the bay. Moving there, hiring people and paying wages come with one of the next versions. Free play and boss mode in the big tower are as before.

**Faster, too.** This version also holds the speed update that was planned as 0.4.5:
- **More pictures a second.** On a Mac with an M4 Max at "high", 2560 x 1440: 100 instead of 80 at the Tower desk, 88 instead of 68 in the middle of the top room, 105 instead of 87 at the boss desk.
- **Much less to draw.** The land, the towns and the woods are cut into pieces, and what you cannot see is left out. Planes, trucks, lamps and switches that are far away use simpler shapes.
- **Lighter screens.** A page on a screen works out its facts once for every drawing, and only when something has changed.
- **Fewer short stops:** when you send a call, when the first colleague walks, when an emergency starts, when the airport is saved and when you lift the binoculars.
- **Sharper in a larger window.** The game chooses its sharpness again when you enlarge the window or go to full screen, and remembers it for every size. After this update it looks for the best setting once more.
- **A quicker start,** with the loading picture at once instead of a dark window.
- **Repaired:** the game could get stuck when you closed it while it was still starting. Pilots in a second shift behaved as if you had already spoken to them. The crash alarm screen could show the plane chosen before for a moment. The kitchen sink flickered.
- **The installer for the Mac** says clearly when there is no internet.

## New in 0.4.0
- **New desk screens.** Every controller desk has one big map. Touch a plane on it, and the orders that fit appear right beside the plane.
- **A new radio screen.** You build the sentence you are going to say, word by word, and you see what is still missing. What you take back stays away.
- **Boss mode: people with a mind of their own.** They know different things, contradict each other, object with a reason and remember what you promised.
- **Boss mode: problems with a hidden cause.** Some begin as a small sign, and somebody has to find out what is behind it. Broken planes are towed away in front of you.
- **Boss mode: fairer points.** Careful decisions and trust in your team clearly pay off, pressing anything does not.
- **Clearer voices.** The radio is easier to understand, answers come quicker, everybody keeps one voice, and you can hear when a crew is afraid.
- **More to plan.** Take-off slots, fog that comes in steps, a quiet night and closer landings when the weather allows them.
- **Better traffic.** Planes on neighbouring approaches keep their height, departures climb before the hills, and a waiting plane no longer blocks the runway in fog.
- **Snowy mountains** stand on the horizon, farther away than before, so no plane can fly into them.
- **Repaired:** many smaller mistakes on the screens, in boss mode and in the traffic.

## New in 0.3.5
- **A clear gate screen.** One line for every gate: who is there, what is still missing, when it leaves and who comes next. When an airline calls, the screen turns to their plane and says what they want.
- **Calmer boss mode.** People say things once, talk less about small jobs and stop asking whether they may take care of something. Airlines always name the plane.
- **The job buttons work again** when you start free play.
- **The stairs.** The carpet no longer lies across the opening, and you cannot look through the walls on the way down.
- **Sharper and smoother.** The game picks the sharpness that fits your screen and tries again when you go to full screen. The short stop every few seconds at the boss desk is gone.
- **Lower floors:** the lift shows nothing without electricity, lightning reaches every floor with windows, and the table football really plays.
- **The guidebook** explains the new gate screen.

## New in 0.3.0
- **Every channel.** On the Talk screen of the boss desk you listen in on pilots, fire crews, technicians, fuel trucks, security and Bay Center, several at once. You can whisper to a controller or speak to the pilots yourself.
- **Deeper emergencies.** Twelve large ones, such as an engine that fails, smoke in the tower, a fuel spill or a total power cut. At first nobody knows what is wrong. You ask, look and send people, and somebody has to clear up afterwards.
- **Boss mode in the whole tower.** The people you send get up and walk there. A power cut makes the floor dark, and a broken machine stands still.
- **Faster.** The game finds the best setting for your computer by itself, loads its files while it starts, and draws the airport and the rooms with much less work. Nothing was taken out.
- **A smaller download.**
- **For Windows, too.**
- **Repaired:** the divider that stuck through the right desk, and other things that went through each other on every floor.

## New in 0.2.1
- **The boss desk is rebuilt.** You choose, plan and talk on the screens. The switches in front of you are only for the big machines.
- **Talk to anybody.** Ask how it's going, or tell them what you want. They answer from what's really happening, and they object when they think you're wrong.
- **Fuel, bags, cleaning and boarding.** There are only so many trucks and teams, and a late one keeps the gate full for the next plane.
- **Less predictable.** Reports can be wrong, work can take longer than expected, and no screen tells you what's best.
- **Fuller rooms.** The break room has a kitchen island and a reading corner, the radar room a green shelf in the middle, and the server hall is brighter. The dotted lines on the floors are gone.
- **A loading screen** instead of a black window at the start.

## New in 0.2.0
- **Boss mode:** you run the whole airport from one curved desk with twelve screens and real switches: people, gates, repairs, runways and emergencies.
- **Free play never ends:** the clock, the date and the weather move on, and the airport is saved.
- **New desks** for Delivery, Ground, Tower and Approach, each with five screens and real dials.
- **A rebuilt top room**, new light, new grass and woods.
- **Different days**, eight kinds of emergencies, pilots who remember you, and natural voices that work without the internet.

## Not finished
- The company in the big tower: employees, wages and an office. The very large airport after that.
- The sound of the voices and the speed on different computers have not been checked.
