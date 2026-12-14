# Publishing checklist (not shipped in the zip)

## Before the first upload
1. Run `.\build.ps1 -Install`, then `/reload` in game and make sure everything still works.
2. Gallery images are in `art\screenshots\` (1280x720 feature images, made with `art\screens.html`).
   A real in-game screenshot or two is still worth adding.

## Create the project
On https://authors.curseforge.com, choose Create Project → World of Warcraft → Addon.

| Field | Value |
| --- | --- |
| Name | Turn-In Tracker |
| Summary | Shows only the quests ready to turn in. Click one to see where to hand it in. |
| Primary category | Quests & Leveling |
| Other categories | Map & Minimap (optional) |
| License | MIT License |
| Description | Paste the contents of CURSEFORGE_DESCRIPTION.md (switch the editor to Markdown first) |
| Logo | `art\logo-400.png` (source: `art\logo.svg`) |

New projects are reviewed by CurseForge moderators before they go public.

## Upload a file
1. Run `.\build.ps1` and upload `dist\TurnInTracker-<version>.zip`.
2. Game version: choose the WoW Forever version (client 1.60.x / interface 16001).
3. Release type: Release.
4. Changelog: paste that version's section from CHANGELOG.md.
5. Related projects: Questie, as an optional dependency.

## After the project exists
Add this line to `TurnInTracker.toc`, using the project ID shown on your project page:

    ## X-Curse-Project-ID: 1234567

It lets the CurseForge app recognise copies installed by hand.

## Releasing an update
1. Bump `## Version:` in the TOC.
2. Add a section to CHANGELOG.md.
3. Run `.\build.ps1` and upload the new zip.
