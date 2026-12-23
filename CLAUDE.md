# Claude in This Repository

- Call the user **Mahler**. Change this repository by pull request, never by a push to `main`.
- Read [README.md](README.md), [docs/DESIGN.md](docs/DESIGN.md), and [docs/STATUS.md](docs/STATUS.md) first.
- `Packages/ColorBook` is a copy of a package that several games share. Never edit it here; CI checks it against its checksums.
- Dealing is locked by `dealingNeverChanges` in `DealerTests`, because the letter of the day and saved seeds depend on it. Change it only on purpose.
- The bots and the screen work from a `SeatView`, which holds only what one seat can see. Never let a bot, or the screen before a letter is solved, read a rival's scraps.
- Everything in `Sources/` builds and is tested on Linux. Add a test with every change in behavior.
- This repository is public. Never commit secrets, signing files, `.env` contents, email addresses, or licensed color names. Every list of three or more takes a serial comma.
