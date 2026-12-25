# Library Run

The user's own addon, for WoW Forever only (16001). Many of their characters are missing library books, so it works out which books each one needs for the rewards at its level, and routes them with Shortest Path Forever. README.md has the rules and commands.

## Rules the user asked for

- Collect only books of the character's level or lower, and only enough for the reward.
- Split the books by faction and leave out the ones the other faction can't get.
- Use Shortest Path Forever for the route. It is a required dependency in the .toc (since 0.1.1), so the no-Shortest-Path fallback in `Route.lua` is only a safety net.

## Data

- `Data.lua` was generated from OneForAll 6.20.0's `Data.lua` and is now kept by hand. OneForAll is GPL-3.0-or-later and its notes are copied, so this addon is GPL-3.0-or-later too. Keep the credit in README.md.
- OneForAll marks two books `not-in-forever` (A Luddite's Guide, The Liminal and the Arcane). They are left out.
- Books on Map Forever has older positions for Magma or Lava? and Scourge. OneForAll's come from later player reports.
- `level` below 20 and `town` are our own judgement, not game data. The game puts the whole first set at 20.
- Each faction has exactly 35 books outside enemy towns, which is what the last reward needs. Marking another book as unavailable makes that reward unreachable; `tests/run.lua` catches it.
- The reward levels and book counts come from OneForAll/QuestieDB. The 35-book tier hasn't been seen in game.

## Pitfalls

- Handing in the last book fires BAG_UPDATE_DELAYED before QUEST_TURNED_IN. Updates are queued for a second so the library stop doesn't end while a reward is still due.
- `UnitName("player")` already includes the surname on Forever. The second return is the surname, not a realm.
- Shortest Path refuses routes in combat, so `Navigate` waits for PLAYER_REGEN_ENABLED.
- Stops are sent with `hold = true`: Shortest Path stays on a stop until we resend the route without it.

## Checks

- `lua tests/run.lua` from this folder (planning rules and stop order).
- `luac -p` and lua-language-server as in the workspace CLAUDE.md.
- Not tested in game yet (0.1.1, 2026-12-25).

Deploy to `_forever_\Interface\AddOns\LibraryRun`, without `.git` and `tests`.
