-- @noindex
-- Main recorder: starts recording on the backup Mac (via its web remote),
-- then on this machine. There is deliberately no linked stop.
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local ok, msg = lib.recordBoth()
if not ok then
  reaper.ShowMessageBox(msg .. "\n\nThe main machine IS recording. Start the backup by hand if needed.",
    "Teapot ReaToolkit: backup did not start", 0)
end
