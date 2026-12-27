# Status

## Written

- Rules, dealing, and scraps, with tests
- Three levels of computer player: apprentice, clerk, and scholar
- The first lesson, which opens on the first launch
- Letters with one to five people sharing a device, and computer players in the empty seats
- A letter of the day, the same for everyone
- Saved letters, a notebook of what each rival could still hold, spoken descriptions, and color words on the chart
- Layouts for iPhone, iPad, and Mac
- Sounds for questions, answers, seals, and calls, with a setting to turn them off
- Online play for two to five people through Game Center, with computer players in the other seats and stand-ins for anyone who leaves
- Apple's age check at launch. The game asks, and changes nothing with the answer.

## Checked

- The rules, the bots, and the lesson: `swift test`, on Linux and on a Mac.
- The iPhone, the iPad, and the Mac: UI tests play the whole lesson, start a letter, and run an accessibility audit.
- Online play: package tests play whole letters between two to five people, with lost connections, people who leave, and people who run out of time. They use a stand-in for Game Center.

## Not Done

- **Play on a real device.** Only simulators have run the app.
- **Play with real people.** Only bots have finished whole letters. The lesson's length, the pace of the computer players, and how hard each level feels all need people.
- **Game Center itself.** Online play needs a try between two real accounts, in a signed build.
- **Release work.** The store page is still to come. Apple's age check has never been seen on a real device.
- **Color accuracy.** The colors were measured from a scan of one old copy of the book.
