# Torn Letter

A deduction game for three to five players on iPhone, iPad, and Mac. Computer players can fill any of the seats. People can share one device, or play from their own through Game Center.

An artist wrote to order one last color, and the letter was torn up. The table shows 24 colors and 24 names. One color and its real name are the answer. Each player holds two scraps of the letter: one true fact about the color, and one about the name. Together, all the scraps fit only one answer.

- **Ask.** Show a rival one color and one name. They say it could be, or they put their seal on the half that their scraps rule out. If both halves are wrong they admit only one, and they choose which.
- **Owe.** Whoever you ask then asks you a question in return.
- **Call.** Name the color and its name. If no rival can refuse your call, you win.

The colors and names come from Robert Ridgway's *Color Standards and Color Nomenclature* (1912), which is in the public domain in the United States.

See [docs/DESIGN.md](docs/DESIGN.md) for the rules and the reasons for them, and [docs/STATUS.md](docs/STATUS.md) for what is done and what is left.

## Building

| Task | Command |
| --- | --- |
| Test the rules, the bots, and the lesson (Linux or Mac) | `swift test` |
| Lint | `scripts/lint.sh` |
| Play many letters between bots | `swift run -c release torn-letter-sim 100` |
| Print one letter, answer included | `swift run torn-letter-sim deal 3 6` |
| Make the Xcode project (needs [XcodeGen](https://github.com/yonaskolb/XcodeGen)) | `cd App && xcodegen generate` |
| Run every Mac check | `scripts/test-apple.sh` |

## Layout

| Folder | Contents |
| --- | --- |
| `Sources/TornLetterCore` | The board, the scraps, dealing, and the rules |
| `Sources/TornLetterBots` | The computer players, who see only what a person in their seat would |
| `Sources/TornLetterPlay` | A table of people and bots, the lesson, letters between devices, and the words the screen shows |
| `Sources/torn-letter-sim` | The command-line simulator |
| `Packages/ColorBook` | Colors, names, and the seeded random generator, shared by several games: never edit it here |
| `App` | The SwiftUI app for iPhone, iPad, and Mac |

## Web Pages

This game has no public web page yet. When it gets one, list its address here (one line for each site that has a page). Update every page on the list whenever a release or another change that visitors can see goes public. That includes its release notes.

## License

All rights reserved. See [LICENSE](LICENSE).
