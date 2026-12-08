-- @noindex
-- Main recorder: compares this machine with the backup before recording.
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

local marks = { ok = "OK    ", warn = "CHECK ", error = "FIX   " }
local lines = {}
for _, r in ipairs(lib.preflight()) do lines[#lines + 1] = marks[r.level] .. r.text end
lib.report("pre-flight check", table.concat(lines, "\n"))
