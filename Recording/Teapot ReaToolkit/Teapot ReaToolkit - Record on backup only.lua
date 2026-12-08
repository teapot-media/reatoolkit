-- @noindex
-- Main recorder: starts recording on the backup Mac only.
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local ok, msg = lib.recordBackup()
if not ok then reaper.ShowMessageBox(msg, "Teapot ReaToolkit: record on backup", 0) end
