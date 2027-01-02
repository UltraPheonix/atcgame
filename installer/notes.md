**This is a beta, an early test version.** If something looks wrong or stops, please say what you did just before.

## Install or update on a Mac
**The easy way:** download `HaldenTower-0.4.10.dmg` below, open it, and drag Halden Tower onto the Applications folder. **You already have an older version?** Quit the game, do exactly the same and press **Replace**. Your saved airport and your settings stay.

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
Download `HaldenTower-0.4.10-Setup.exe` below and open it. Windows shows a blue window, **"Windows protected your PC"**, because the game isn't signed with a paid certificate. Press **More info**, then **Run anyway**. Do that only if you downloaded the file from this page. The setup needs no administrator, and the game is in the Start menu afterwards. For an update press the button on the start page of the game, or run the newer setup.

You need Windows 10 or 11 (64 bits, no ARM chip), about 3 GB of free space and a graphics card that knows Vulkan or Direct3D 12, with a driver from the last few years. If the picture is wrong, use "Halden Tower (if the picture is wrong)" in the Start menu.

**The Windows version has run on one PC so far.** Version 0.3.0 stuttered there and looked blurry in full screen. 0.4.0 and this version have many repairs for that, but nobody has measured them on a PC yet. Please say how it runs on yours.

## New in 0.4.9B
A small update for 0.4.9. Mac and Windows need a number here, so the files are called 0.4.10.

- **Free play on the small island.** Choose *Free play* and touch *Small island* at the top. You run the whole airfield from one desk, without money and without bills.
- **You choose how it begins:** how many planes come, the weather, the hour, emergencies or not, and whether everything is built already or the island is as on the first day.
- **It goes on.** When the field has closed, your bed takes you to the next morning, with other planes and other weather. The island is saved, apart from your company. Nothing you do there changes your money.

## New in 0.4.9
**Your company grows: from the island to the big tower.** The first stage of the company is complete. If you have a company from 0.4.8, it simply goes on.

**The way there**
- **You buy the big tower** for $12,000, on the Build page of your laptop. The county also wants to see that you can do it: a good name, 90 planes, and five things you have built on the island. The page shows how far you are.
- **Building pays.** In a trial run, an island with four more buildings earned about $3,400 a day, and one without about $2,200.
- **In the night the boat takes you over.** You wake up in your own bedroom on floor 7, next to your office.
- **You can go back and forth.** Every evening you choose where you work the next day. The other airport goes on without you and brings in less.

**The big airport**
- **It starts small.** One runway and the eastern gates are open. You open the rest yourself: the western gates, more stands, shops, the cargo apron, the second runway. Every step brings more planes, and you see it outside the window.
- **Every plane counts.** It pays when it lands and again when it leaves, by its size. A quick turnaround pays 40% more. A plane that is very late pays less, and airlines send you a bill when their planes wait too long with running engines.
- **You hire people.** They get a wage for every day and a bonus for every plane. They have names, faces, strong and weak sides, and they quit if you don't pay them for some days.
- **Work wherever you want.** Sit down at any desk. Whoever works there tells you what is going on, gets up, and takes over again when you leave. Where nobody sits, Bay Center helps out, slowly and for more money.
- **The boss table belongs to your company now.** When you sit at another desk, its problems ring on your telephone.
- **Or hire a manager** for that table. There are three, and you say how much money they may spend without asking you.
- **The office on floor 7** has three screens: your money and airlines, your people, and a wall with the whole airport, where you build. The bedroom is next door. Sleep, and the next morning you read what happened.
- **The next goal** is always in sight: a massive tower for $150,000. That one isn't built yet. Your money waits for it.

**Also new**
- The start page shows your company first. Free play stays as it was, without money, and you can sit down at the boss table there, too. An evening you saved in boss mode is still there.
- The guidebook has new pages about the company and the office.

Not finished yet: the massive tower, and more small airports.
