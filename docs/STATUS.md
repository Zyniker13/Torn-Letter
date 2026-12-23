# Status

## Written

- Rules, dealing, and scraps, with tests
- Three levels of computer player: apprentice, clerk, and scholar
- The first lesson, which opens on the first launch
- Letters with one to five people sharing a device, and computer players in the empty seats
- A letter of the day, the same for everyone
- Saved letters, a notebook of what each rival could still hold, spoken descriptions, and color words on the chart
- Layouts for iPhone, iPad, and Mac

## Checked

- The rules, the bots, and the lesson: `swift test`, on Linux and on a Mac.
- The iPhone and the iPad: UI tests in the simulator play the whole lesson, start a letter, and run an accessibility audit.
- The Mac: unit tests run in the app and draw the menu and the table, but nothing clicks through the Mac app yet.

## Not Done

- **Play on a real device.** Only simulators have run the app.

- **Play with real people.** Only bots have finished whole letters. The lesson's length, the pace of the computer players, and how hard each level feels all need people.
- **Online play.** It needs an App Store record for Game Center.
- **Sound.**
- **Release work.** The bundle ID in `App/project.yml` is a placeholder. Signing, the store page, and the age check are still to come.
- **Color accuracy.** The colors were measured from a scan of one old copy of the book.
