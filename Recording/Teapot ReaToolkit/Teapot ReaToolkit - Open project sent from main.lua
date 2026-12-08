-- @noindex
-- Backup recorder: opens the BACKUP project most recently sent from the main Mac.
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local ok, msg = lib.openInboxProject(true)
if not ok then reaper.ShowMessageBox(msg, "Teapot ReaToolkit: open project from main", 0) end
