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

## One-time setup

On each machine, run **Teapot ReaToolkit - Control panel**. The first time it runs,
the **Setup** window opens: choose the machine's role, fill in its connection
settings, and choose whether to install toolbars. Settings are saved per machine.
Run setup again any time from the panel (Settings > Run setup) or the Actions list
(**Teapot ReaToolkit - Setup**).

**Backup Mac**
- Preferences > Control/OSC/web > Add > Web browser interface. Set a port
  (8080 is the default in Teapot ReaToolkit) and, if you like, a username and password.
- Share the folder that will receive projects (System Settings > General >
  Sharing > File Sharing).
- In the Teapot ReaToolkit panel (role: Backup recorder), set **Inbox folder** to that
  folder's local path.
- Keep the control panel running (it can stay hidden; see Toolbars below). In the
  Backup recorder role it publishes this machine's sample rate, frame rate, start
  offset and project name for the pre-flight check, and offers to open projects
  sent from the main Mac. Without ReaImGui, run **Teapot ReaToolkit - Backup
  agent (background)** instead.

**Main Mac**
- Mount the backup's shared folder.
- In the panel (role: Main recorder), set **Backup host / IP**, **Web remote
  port**, the user and password if you set one, and **Send folder** (the mounted
  share, for example `/Volumes/Projects`).

**Windows editor**
- Nothing to set beyond choosing the Editor role.

## Toolbars

Setup can install toolbars for you (choose "Don't install a toolbar" to skip this).
After changing toolbars, restart REAPER. Setup:

- copies the Teapot icons into REAPER's toolbar icon folders (100%, 150% and 200%);
- fills the floating toolbar you choose (16 by default) with this machine's actions:

  | Machine | Buttons |
  |---|---|
  | Main recorder | Panel, Send project to backup, Pre-flight check, Record on BOTH, Record on backup only |
  | Backup recorder | Panel, Open project sent from main |
  | Editor | Panel, Add backup takes, Align backup takes, Main takes, Backup takes, Show/hide inactive takes, Import EDL, Export region EDL |

- adds the panel button to the end of the main toolbar, if you have customised the
  main toolbar before (otherwise it tells you how to add it by hand);
- on the recording Macs, can start the panel hidden when REAPER starts, so the
  status light works from launch;
- saves the toolbar as a `.ReaperMenu` file in `MenuSets` for importing by hand, and
  keeps your previous `reaper-menu.ini` as `reaper-menu.ini.teapot-backup`.

Show the floating toolbar with View > Toolbars > Toolbar 16. It can be docked.

**The panel button.** Clicking it shows or hides the panel. Closing the window
leaves the panel running in the background as a status monitor (use **Stop status
monitor and close** in the panel to end it). The button's light means:

| Machine | Lit | Blinking | Off |
|---|---|---|---|
| Main recorder | Backup reachable, armed tracks match, backup recording whenever main is | Backup unreachable, armed tracks differ, or main recording without the backup | Backup host not set, or status checks off |
| Backup recorder | Publishing status for the main Mac | A project from the main Mac is waiting to be opened | Panel not running |
| Editor | Panel open | | Panel closed |

The icons are drawn by `tools/make_icons.py` from `tools/teapot_logo.png` in the
Teapot Media colours (#394053, #848fa5, #fbfbff, #f4d4e9, #f51aa4).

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
  item when nothing is selected. The take you switch to gets the settings of the
  take you were on: take volume, pan, phase, channel mode, pitch, and take
  volume, pan, mute and pitch envelopes. Item volume, fades and splits belong to
  the item and are kept anyway. REAPER's own take switching (the T key, clicking a
  take) doesn't carry these over, so use these actions; you can give them shortcuts.
- **Show/hide inactive takes**: toolbar button and panel checkbox for REAPER's
  "Show all takes in lanes" option, so the backup take is visible under the main one.
- **Import EDL / Export region EDL**: your EDL scripts. Import now uses the
  project frame rate instead of a fixed 25 fps and accepts drop-frame
  timecode (`;`). Items keep all their takes, so imported edits carry the
  backup take too.
- **Older tools**: the earlier "merge selected backup tracks" and "copy backup
  takes to edited items" scripts, unchanged.

All editor actions are one undo step and print a report to the ReaScript console.

## Requirements

- REAPER 6.29 or later; 7.03 or later for the panel button to show and hide the panel
- ReaImGui 0.9 or later for the control panel
- `curl`, which is built into macOS and into Windows 10 and later
- BWF ("bext") chunks in the recorded WAV files, used to pair main and backup files

## Publishing updates

`.github/workflows/reapack-index.yml` runs `reapack-index` on every push to
`main` and commits the updated `index.xml`. To release a change, raise
`@version` in `Recording/Teapot ReaToolkit - Control panel.lua`, add a `@changelog`
line, and push. To build the index locally instead: `gem install
reapack-index`, then `reapack-index --commit` in the repo folder.
