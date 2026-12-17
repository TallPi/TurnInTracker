# Turn-In Tracker

![Turn-In Tracker](art/screenshots/1-overview.png)

**A small, dedicated window that shows only the quests you can hand in right now, and where to hand them in.**

The normal quest tracker mixes finished quests in with everything you're still working on. Turn-In Tracker gives the finished ones their own list, so you can see at a glance what to turn in before you head back to town.
Sure you can go through your questlog by hand, and you can.. but now you dont have to!
Vibecoded with Claude because i have access, and couldnt find what i wanted in an addon.

## Features

- **Only quests ready to turn in.** Nothing else clutters the list.
- **Click to find the turn-in.** Left-click a quest to open the world map on the turn-in NPC; with Questie installed, the NPC's icon flashes so you can't miss it.
- **Turn-in NPC and zone on every row**, for example *Marshal Dughan - Elwynn Forest*.
- **XP reward on every row**, adjusted for your level (needs Questie).
- **Completion sound.** A sound plays and a chat message appears the moment a quest's objectives are done. Choose from 5 game sounds, or turn it off.
- **Sorting:**
  - Level, low to high or high to low
  - Zone, grouped by continent and then zone, starting with where you are
  - XP, high to low or low to high
- **Stays out of the way.** The window hides itself when nothing is ready and pops up when something is. It can be moved, locked and collapsed.

## Usage

| Action | What it does |
| --- | --- |
| Left-click a quest | Open the map at its turn-in location |
| Right-click a quest | Focus / unfocus the quest |
| Click the sort button | Change the sort order |
| Right-click the title bar | Options: sort, sound, chat message, hide when empty, lock, collapse |
| Drag the title bar | Move the window |

### Slash commands

- `/turnin`: show or hide the window
- `/turnin sort level | leveldesc | zone | xp | xpasc`
- `/turnin sound quest | ready | warning | levelup | ping | none`
- `/turnin lock` / `/turnin unlock`
- `/turnin empty`: always show the window, even when nothing is ready
- `/turnin reset`: move the window back to its starting position
- `/turnin test`: play the completion sound

`/tit` works as a short alias.

## Requirements

- Made for **World of Warcraft Forever**.
- **Questie is optional but recommended.** It provides the turn-in NPC names, the flashing map icon and the XP values. Without it, the addon uses the game's own quest information.

## Notes

- The map can't be opened during combat; you'll get a chat message instead.

## License

MIT
