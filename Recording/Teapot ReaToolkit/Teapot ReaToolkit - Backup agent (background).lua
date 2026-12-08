-- @noindex
--[[
  Backup recorder: runs in the background so the main Mac can read this
  machine's sample rate, frame rate, start offset and project name for the
  pre-flight check, and offers to open projects sent from the main Mac.
  Run it again to stop it. Add it to SWS startup actions (or __startup.lua)
  to have it start with Reaper.
]]
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local _, _, sec, cmd = reaper.get_action_context()
if reaper.set_action_options then reaper.set_action_options(1) end -- re-run to stop (Reaper 7.03+)
reaper.SetToggleCommandState(sec, cmd, 1)
reaper.RefreshToolbar2(sec, cmd)

local last = 0
local function loop()
  local now = reaper.time_precise()
  if now - last >= 1 then
    last = now
    lib.publishStatus()
    local path, key = lib.pendingInboxProject()
    if path and not lib.localIsRecording()
       and reaper.GetExtState("TeapotReaToolkit", "last_opened") ~= key
       and reaper.GetExtState("TeapotReaToolkit", "last_prompted") ~= key then
      reaper.SetExtState("TeapotReaToolkit", "last_prompted", key, true)
      if reaper.ShowMessageBox("Open the project sent from the main Mac?\n\n" .. path,
          "Teapot ReaToolkit", 4) == 6 then
        lib.openInboxProject(true)
      end
    end
  end
  reaper.defer(loop)
end

reaper.atexit(function()
  reaper.DeleteExtState("TeapotReaToolkit", "status", false)
  reaper.SetToggleCommandState(sec, cmd, 0)
  reaper.RefreshToolbar2(sec, cmd)
end)
loop()
