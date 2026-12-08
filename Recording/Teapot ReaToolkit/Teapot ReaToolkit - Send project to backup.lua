-- @noindex
-- Main recorder: saves the project, then writes a copy with MAIN changed to
-- BACKUP in the name into the backup Mac's shared project folder.
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local ok, msg = lib.sendProjectToBackup()
reaper.ShowMessageBox(msg, "Teapot ReaToolkit: send project to backup", 0)
