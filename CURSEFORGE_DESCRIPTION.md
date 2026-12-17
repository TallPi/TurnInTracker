# Turn-In Tracker

**Stop digging through your quest log. Turn-In Tracker shows only the quests you can hand in right now, and where to hand them in.**

Your normal quest tracker mixes finished quests in with everything you're still working on. Turn-In Tracker gives the finished ones their own small window, so before you head back to town you know exactly who to visit and what it's worth.

---

## Features

### Only quests ready to turn in
A quest appears the moment its last objective is done and disappears when you hand it in. Every row shows:
- the quest's **level and name**
- the **turn-in NPC and zone**, for example *Marshal Dughan - Elwynn Forest*
- the **XP reward**, adjusted for your level

### Click to find the turn-in
**Left-click** a quest and the world map opens on the zone where you hand it in. With **Questie** installed, the turn-in NPC's icon flashes so you spot it immediately.
**Right-click** a quest to focus it.

### Hear it the moment a quest is done
A sound plays and a chat message appears the instant a quest becomes ready, so you never miss a completion in the middle of a pull. Choose from five game sounds, or turn the sound off.

### Sort it your way
- **Level:** low to high, or high to low
- **Zone:** grouped by continent and then zone, with the continent and zone you are in listed first, so you can plan one route instead of bouncing between continents
- **XP:** biggest rewards first, or smallest first

### Stays out of your way
- Hides itself when nothing is ready and pops up when something is
- Move it, lock it, or collapse it to just the title bar
- Remembers its position and settings

---

## How to use

| Action | Result |
| --- | --- |
| **Left-click** a quest | Open the map at its turn-in |
| **Right-click** a quest | Focus / unfocus the quest |
| **Click the sort button** | Change the sort order |
| **Right-click the title bar** | Options: sort, sound, chat message, hide when empty, lock, collapse |
| **Drag the title bar** | Move the window |

### Slash commands
- `/turnin`: show or hide the window
- `/turnin sort level | leveldesc | zone | xp | xpasc`
- `/turnin sound quest | ready | warning | levelup | ping | none`
- `/turnin lock` / `/turnin unlock`
- `/turnin empty`: keep the window visible even when nothing is ready
- `/turnin reset`: move the window back to its starting position
- `/turnin test`: preview your completion sound

`/tit` works as a shortcut for `/turnin`.

---

## Requirements
- **World of Warcraft Forever** (1.60.x)
- **Questie: optional, but recommended.** It provides the turn-in NPC names, the flashing map icon and the XP values. Without Questie, Turn-In Tracker falls back to the game's own quest information.

## Good to know
- The map can't be opened during combat; you'll get a chat message instead.
- No settings to configure out of the box: install it and it starts working.

---

## Feedback
Found a bug or have an idea? Leave a comment on this page or open an issue on [GitHub](https://github.com/TallPi/TurnInTracker/issues). If you're reporting an error, please include the message from BugSack or BugGrabber.
