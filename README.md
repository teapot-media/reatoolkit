# Teapot ReaToolkit for REAPER

Teapot ReaToolkit is a set of tools for recording on two REAPER machines at once, a main
and a backup. Both machines chase the same LTC and record the same Dante
streams. In the edit, the backup recording sits on every item as a second take,
so you can switch an item, a selection or the whole edit to the backup without
redoing anything.

## Install with ReaPack

1. Install ReaImGui: Extensions > ReaPack > Browse packages, search "ReaImGui".
   The control panel needs it. Every function also works as a plain action
   without it.
2. Extensions > ReaPack > Import repositories, and paste:
   `https://github.com/teapot-media/reatoolkit/raw/main/index.xml`
3. Browse packages, search "Teapot ReaToolkit", install.

Do this on all three machines (the main Mac, the backup Mac and the Windows
editor), then run **Teapot ReaToolkit - Control panel** on each one and pick its role at
the top. Settings are saved per machine.

## One-time setup

**Backup Mac**
- Preferences > Control/OSC/web > Add > Web browser interface. Set a port
  (8080 is the default in Teapot ReaToolkit) and, if you like, a username and password.
- Share the folder that will receive projects (System Settings > General >
  Sharing > File Sharing).
- In the Teapot ReaToolkit panel (role: Backup recorder), set **Inbox folder** to that
  folder's local path.
- Run **Teapot ReaToolkit - Backup agent (background)**. It publishes this machine's
  sample rate, frame rate, start offset and project name for the pre-flight
  check, and offers to open projects sent from the main Mac. To start it with
  REAPER, add it to SWS startup actions or to `__startup.lua`.

**Main Mac**
- Mount the backup's shared folder.
- In the panel (role: Main recorder), set **Backup host / IP**, **Web remote
  port**, the user and password if you set one, and **Send folder** (the mounted
  share, for example `/Volumes/Projects`).

**Windows editor**
- Nothing to set beyond choosing the Editor role.

## Session workflow

| Step | Before | With Teapot ReaToolkit |
|---|---|---|
| Build the project | Template on the main Mac | Same |
| Copy to the backup | Copy by hand, rename MAIN to BACKUP | **Send project to backup**. The backup agent asks to open it |
| Check both machines | By eye | **Pre-flight check**: armed tracks, sample rate, frame rate, project start offset, project name |
| Start recording | Both by hand | **Record on BOTH machines**, only when you click it. **Record on backup only** if the main is already rolling |
| Stop | Both by hand | Both by hand. Stop is never linked |
| Edit | Main only, scripts when needed | **Add backup takes from BACKUP project** once, then **Main takes** / **Backup takes** whenever you need them |

## Editor actions

- **Add backup takes from backup project**: choose the BACKUP `.rpp`. Each
  item that plays a main recording (source items and edited copies) gets the
  matching backup recording as take 2. Main and backup files are paired by
  track name and by overlapping BWF time, and the new take starts at the same
  moment of the performance. Then the backup takes are aligned by audio. If
  the backup's media paths don't exist on this machine, files are found by name
  in the backup project folder and its subfolders.
- **Align backup takes by audio**: measures the offset on the five longest
  recordings, checks the readings agree within 0.5 ms, and shifts every backup
  take by that one amount. It changes nothing if the readings disagree.
- **Switch to main takes / Switch to backup takes**: selected items, or every
  item when nothing is selected.
- **Import EDL / Export region EDL**: your EDL scripts. Import now uses the
  project frame rate instead of a fixed 25 fps and accepts drop-frame
  timecode (`;`). Items keep all their takes, so imported edits carry the
  backup take too.
- **Older tools**: the earlier "merge selected backup tracks" and "copy backup
  takes to edited items" scripts, unchanged.

All editor actions are one undo step and print a report to the ReaScript console.

## Requirements

- REAPER 6.29 or later (7.03 or later for the agent to stop when run a second time)
- ReaImGui 0.9 or later for the control panel
- `curl`, which is built into macOS and into Windows 10 and later
- BWF ("bext") chunks in the recorded WAV files, used to pair main and backup files

## Publishing updates

`.github/workflows/reapack-index.yml` runs `reapack-index` on every push to
`main` and commits the updated `index.xml`. To release a change, raise
`@version` in `Recording/Teapot ReaToolkit - Control panel.lua`, add a `@changelog`
line, and push. To build the index locally instead: `gem install
reapack-index`, then `reapack-index --commit` in the repo folder.
