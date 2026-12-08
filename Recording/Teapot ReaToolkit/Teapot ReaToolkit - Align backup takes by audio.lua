-- @noindex
--[[
  Editor: measures the offset between main and backup on the longest few
  recordings, checks the readings agree, and shifts every backup take by that
  one amount. Selected items, or every item when nothing is selected.
]]
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local _, msg = lib.alignBackupTakes({ apply = true })
lib.report("align backup takes", msg)
