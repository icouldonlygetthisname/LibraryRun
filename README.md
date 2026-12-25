# Library Run

Collects the library books each of your WoW Forever characters needs for the library rewards at its level, with the route planned and guided by Shortest Path Forever.

## What it collects

| Level | Books needed | Reward |
| --- | --- | --- |
| up to 20 | 10 | Necklace |
| 35 | 20 | Ring (quest from level 20) |
| 45 | 25 | Bow, shield or off-hand (quest from level 35) |
| 60 | 35 | Shield or necklace (quest from level 50) |

- It aims for the highest reward the character can finish at its level, and picks only as many books as that needs.
- Books above the character's level wait. Unfinished lower sets are always included.
- Your own faction's and contested areas come before the other faction's.
- Books the other faction can't take are left out: *Rumi of Gnomeregan* for Horde, *The Lessons of Ta'zo* for Alliance.
- Books in the other faction's guarded towns are listed but never routed. No reward needs them. They still count if you have them.

## Commands

| Command | What it does |
| --- | --- |
| `/lrun` | Opens the window: all your characters, and the books by faction territory |
| `/lrun go` | Plans and starts the route |
| `/lrun stop` | Ends the route |

In the window, click a character to see its books, or click one of your current character's books to go straight there.

The arrow stays on each book until it's in your bags. The route ends at the library (Stormwind or Undercity) when the trip earns a reward.

## Needs

**[Shortest Path Forever](https://github.com/cjber/shortest-path-forever)** is required: it supplies the travel times and the arrow. Install and enable it too, or the game won't load Library Run.

## Limits

- A character appears in the window after you log it in once with the addon on.
- Below level 20 the level for each book is an estimate from its zone.
- It can't tell whether a mob camp around a book is too hard for you.

## Credits

Book locations and notes come from OneForAll by Smoergi (GPL-3.0-or-later).

## Licence

GPL-3.0-or-later. See [LICENSE](LICENSE).
