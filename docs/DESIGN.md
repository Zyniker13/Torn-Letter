# Torn Letter: Design

## The Idea

An artist wrote to order one last color, and the letter was torn to pieces. No player has seen the color, but together the table knows exactly what it is.

The board holds 24 colors and 24 names. Every name truly belongs to one of the colors, and the board doesn't say which. The answer is one color and its real name.

## The Rules

1. Each player holds two scraps: one true fact about the color, and one about the name. All the scraps together fit one color and one name, and no scrap is idle: without any one of them, more than one answer would be left.
2. On your turn, show any player one color and one name, and ask whether that could be it.
3. They say it could be if both of their scraps allow it. If not, they put their seal on the color or on the name. If both are wrong they admit only one, and they choose which.
4. The player you asked now asks you a question in return. Then the next player takes a turn.
5. On your turn you may call the color and the name instead. Every rival answers the call. If nobody can refuse it, it is right, and you win. If somebody refuses it, your turn ends.

### Details

| Situation | Ruling |
| --- | --- |
| Asking about something already under that player's seal | Not allowed: the answer would teach nothing |
| Asking about a color and a name that player has already allowed | Not allowed, for the same reason |
| Calling something your own scraps rule out, or something sealed | Not allowed: it can't be right |
| After a call | The table learns that both of the caller's scraps allow it |
| Nothing is left to ask in return | The owed question is skipped |

Every question and every wrong call must teach the table something new, so a letter always ends.

## What Sets It Apart

The board game [Cryptid](https://gamerules.com/rules/cryptid/) also gives each player one clue to a hidden place. Torn Letter keeps its own identity in five ways: the answer has two parts, a player who is wrong on both parts chooses which to admit, every question is owed back, a call is judged by the rivals' own answers, and the name is a real one. A player who knows that the answer is a pale yellow can suspect Ivory.

## Scraps

A color scrap is about lightness ("one of the 9 lightest colors"), boldness ("one of the 13 boldest colors"), or hue ("a yellow, a green, or a blue"). A name scrap is about what the color is named after ("named after a plant or a food"), its first letter, its length, or its spelling ("a name without an R").

- A scrap allows between 20% and 67% of the board.
- A lightness or boldness scrap is cut at a visible gap, so nobody has to split hairs.
- Colors near gray, and colors on the border between two hue words, are never dealt.
- Each family of scraps is equally likely, however many scraps it holds.
- The list of scraps for a board is open to everyone. Working out which of them a rival holds is the heart of the game, and the notebook does the bookkeeping.

## Playing Without Relying on Color

Every color can be described in words: how light, how bold, which hue, and its rank on the board. Tapping any scrap shows exactly which colors it allows. Seals differ by symbol as well as by color, and ruled-out colors shrink. The whole game can be played from the descriptions, so a player who can't tell some colors apart loses only the hint that a color's look gives about its name.

## Computer Players

Bots are given only what a person in their seat could see.

| Level | How It Reasons |
| --- | --- |
| Apprentice | Goes by the seals and its own scraps |
| Clerk | Also weighs which scraps each rival could hold, one rival at a time |
| Scholar | Weighs every combination of the rivals' scraps, knowing how letters are dealt |

## What the Simulations Show

`torn-letter-sim 100` plays 100 letters for each row. Bots are not people: this shows that the rules work and that letters end, not that they are fun.

| Table | Rounds, Median (Most) | Questions | Wins by Seat |
| --- | --- | --- | --- |
| 3 clerks | 3 (5) | 16 | 31, 40, 29 |
| 4 clerks | 3 (4) | 20 | 28, 22, 25, 25 |
| 5 clerks | 3 (4) | 25 | 19, 20, 20, 19, 22 |
| 3 apprentices | 8 (10) | 40 | 31, 33, 36 |
| 3 scholars | 2 (3) | 8 | 33, 37, 30 |

No seat has a steady advantage. At a table with one bot of each level, the scholar wins about nine letters in ten.

## Changes from the First Sketch

- **The answer's name is now the color's real name.** In the sketch the color and the name were unrelated. Linking them lets a player's own sense of a word like Honey or Peacock count.
- **A call is settled by the rivals' answers,** with no hidden check. It works because the scraps fit only one answer.
- **More kinds of scrap,** and lightness and boldness scraps with exact counts.

## Parts from Elsewhere

The seeded random generator, and the rule that players and bots see only a filtered view of the game, come from Parlor, a card-table app by the same owner. The colors and names come from ColorBook (`Packages/ColorBook`).

## The Age Check

Some places have laws that make every app ask Apple, at launch, whether an age check applies. The game asks, and changes nothing with the answer: it has no servers, accounts, or age-limited content. It never sees, stores, or sends an age. In the United States it asks everyone, because Apple can't yet say on every system who has to be asked.

## Online Play

People elsewhere play by Game Center's turn-based matches, a move at a time, whenever it suits them.

- **What travels.** The deal's seed and the list of moves. Every device deals the letter again and replays the moves by the rules, so a damaged or altered letter is refused.
- **What a cheat could do.** The seed gives away the whole letter, so someone who took the app apart could read it. There is no server to keep it from them. The screen and the computer players still see only one seat.
- **Computer players.** Whoever holds the turn makes their moves. The choices depend only on the letter so far, so every device would make the same ones.
- **Leaving.** A week without a move, or giving up, hands the seat to a computer player called a stand-in. The others play on.
- **No answers on their own.** The app never answers for a person, even when only one answer is true. A pause only ever before some answers would tell the table that both scraps had ruled the guess out.
- **Versions.** `FarLetter.version` goes up whenever dealing, the rules, or the computer players change, because two versions must never play one letter differently. An older app asks for an update.
