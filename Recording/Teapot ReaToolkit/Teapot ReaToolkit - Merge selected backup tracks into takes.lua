-- @noindex
-- Older workflow: select pasted backup tracks, then run to implode them into takes.
--[[
  Merge backup tracks into takes
  ReaScript (Lua) for REAPER

  What it does
    1. Treats the SELECTED tracks as backup tracks and every unselected track
       that has items as a main track.
    2. Pairs each backup track with a main track, by track name (default) or
       by order.
    3. Optionally nudges the backup items by a fixed offset.
    4. Runs "Implode items across tracks into takes" on each pair, so each
       main item gets the backup recording as a second take.
    5. Makes sure the merged items sit on the main track with the main
       recording as the active take.
    6. Deletes backup tracks that end up empty.

  Everything is one undo step. Run it on a copy of the project first.
]]

------------------------------------------------------------------ settings
local MATCH_MODE = "name"   -- "name" or "order"
-- Suffixes stripped from backup track names before matching (case-insensitive)
local BACKUP_SUFFIXES = { " bk", " backup", "_bk", "_backup", "-bk", "-backup" }
-- Fixed offset applied to backup items before merging, in milliseconds.
-- Positive moves backup later. One sample at 48 kHz is about 0.0208 ms.
local OFFSET_MS = 0
local DELETE_EMPTY_BACKUP_TRACKS = true
local IMPLODE_CMD = 40438   -- Take: Implode items across tracks into takes
---------------------------------------------------------------------------

local proj = 0
local log = {}
local function say(s) log[#log + 1] = s end

local function trackName(tr)
  local _, name = reaper.GetTrackName(tr)
  return name or ""
end

local function normalise(name)
  local n = name:lower()
  n = n:gsub("%.[%w]+$", "")                  -- file extension
  for _, s in ipairs(BACKUP_SUFFIXES) do
    if #n > #s and n:sub(-#s) == s then n = n:sub(1, -#s - 1) end
  end
  n = n:gsub("[%-_]%d+$", "")                 -- "-001" style record counters
  n = n:gsub("^%s+", ""):gsub("%s+$", "")
  return n
end

local function trackItems(tr)
  local t = {}
  for i = 0, reaper.CountTrackMediaItems(tr) - 1 do
    t[#t + 1] = reaper.GetTrackMediaItem(tr, i)
  end
  return t
end

local function sourceFile(take)
  if not take then return nil end
  local src = reaper.GetMediaItemTake_Source(take)
  if not src then return nil end
  return reaper.GetMediaSourceFileName(src)
end

-- Check the action ID really is the implode action in this REAPER version
local ok, cmdName = pcall(reaper.kbd_getTextFromCmd, IMPLODE_CMD, 0)
if ok and cmdName and cmdName ~= "" and
   not cmdName:lower():find("implode items across tracks into takes", 1, true) then
  reaper.ShowMessageBox(
    "Action " .. IMPLODE_CMD .. " is \"" .. cmdName .. "\", not the implode action.\n" ..
    "Look up the ID of \"Take: Implode items across tracks into takes\" in the\n" ..
    "Actions list and set IMPLODE_CMD at the top of the script.",
    "Merge backup tracks", 0)
  return
end

-- Collect tracks
local mains, backups = {}, {}
for i = 0, reaper.CountTracks(proj) - 1 do
  local tr = reaper.GetTrack(proj, i)
  if reaper.IsTrackSelected(tr) then
    backups[#backups + 1] = tr
  elseif reaper.CountTrackMediaItems(tr) > 0 then
    mains[#mains + 1] = tr
  end
end

if #backups == 0 then
  reaper.ShowMessageBox("Select the backup tracks first, then run the script.",
    "Merge backup tracks", 0)
  return
end

-- Build pairs
local pairsList = {}
if MATCH_MODE == "order" then
  if #backups ~= #mains then
    reaper.ShowMessageBox(string.format(
      "Order mode needs equal counts: %d backup tracks, %d main tracks with items.",
      #backups, #mains), "Merge backup tracks", 0)
    return
  end
  for i = 1, #backups do pairsList[#pairsList + 1] = { main = mains[i], backup = backups[i] } end
else
  local byKey, clash = {}, {}
  for _, tr in ipairs(mains) do
    local k = normalise(trackName(tr))
    if byKey[k] then clash[k] = true else byKey[k] = tr end
  end
  for _, tr in ipairs(backups) do
    local k = normalise(trackName(tr))
    if clash[k] then
      say("Skipped (several main tracks share this name): " .. trackName(tr))
    elseif byKey[k] then
      pairsList[#pairsList + 1] = { main = byKey[k], backup = tr }
      byKey[k] = nil                            -- one backup per main track
    else
      say("No matching main track: " .. trackName(tr))
    end
  end
end

if #pairsList == 0 then
  reaper.ShowMessageBox("No track pairs found.\n\n" .. table.concat(log, "\n"),
    "Merge backup tracks", 0)
  return
end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

local merged, leftover = 0, 0
local offset = OFFSET_MS / 1000

for _, p in ipairs(pairsList) do
  local mainItems = trackItems(p.main)
  local backupItems = trackItems(p.backup)

  -- remember the main recordings so they can be made the active take
  local mainFiles = {}
  for _, it in ipairs(mainItems) do
    local f = sourceFile(reaper.GetActiveTake(it))
    if f then mainFiles[f] = true end
  end

  if offset ~= 0 then
    for _, it in ipairs(backupItems) do
      local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
      reaper.SetMediaItemInfo_Value(it, "D_POSITION", pos + offset)
    end
  end

  reaper.SelectAllMediaItems(proj, false)
  for _, it in ipairs(mainItems) do reaper.SetMediaItemSelected(it, true) end
  for _, it in ipairs(backupItems) do reaper.SetMediaItemSelected(it, true) end
  reaper.Main_OnCommand(IMPLODE_CMD, 0)

  -- anything with several takes left on the backup track goes to the main track
  for _, it in ipairs(trackItems(p.backup)) do
    if reaper.CountTakes(it) > 1 then
      reaper.MoveMediaItemToTrack(it, p.main)
    else
      leftover = leftover + 1
    end
  end

  -- make the main recording the active take
  for _, it in ipairs(trackItems(p.main)) do
    local n = reaper.CountTakes(it)
    if n > 1 then
      merged = merged + 1
      for t = 0, n - 1 do
        local take = reaper.GetTake(it, t)
        if mainFiles[sourceFile(take) or ""] then
          reaper.SetActiveTake(take)
          break
        end
      end
    end
  end
end

local deleted = 0
if DELETE_EMPTY_BACKUP_TRACKS then
  for _, p in ipairs(pairsList) do
    if reaper.ValidatePtr(p.backup, "MediaTrack*") and
       reaper.CountTrackMediaItems(p.backup) == 0 then
      reaper.DeleteTrack(p.backup)
      deleted = deleted + 1
    end
  end
end

reaper.SelectAllMediaItems(proj, false)
reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
reaper.Undo_EndBlock("Merge backup tracks into takes", -1)

local summary = string.format(
  "Pairs merged: %d\nItems with backup takes: %d\nBackup items with no overlapping main item (left in place): %d\nEmpty backup tracks deleted: %d",
  #pairsList, merged, leftover, deleted)
if #log > 0 then summary = summary .. "\n\n" .. table.concat(log, "\n") end
reaper.ShowConsoleMsg(summary .. "\n")
