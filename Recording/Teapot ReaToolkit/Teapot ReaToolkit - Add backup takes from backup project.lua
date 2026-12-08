-- @noindex
--[[
  Editor: choose the BACKUP .rpp. Every item that plays a main recording
  (source items and edited copies) gets the matching backup recording as an
  extra take, paired by track name and BWF time. The backup takes are then
  aligned to the main takes by audio. Works on selected items, or on every
  item when nothing is selected.
]]
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local lastDir = reaper.GetExtState("TeapotReaToolkit", "last_backup_dir")
local ok, path = reaper.GetUserFileNameForRead(lastDir, "Choose the BACKUP project (.rpp)", "rpp")
if not ok then return end
reaper.SetExtState("TeapotReaToolkit", "last_backup_dir", lib.dirOf(path), true)

local added, msg = lib.addBackupTakesFromProject(path)
lib.report("add backup takes", msg)
if added then
  local _, amsg = lib.alignBackupTakes({ apply = true })
  lib.report("align backup takes", amsg)
end
