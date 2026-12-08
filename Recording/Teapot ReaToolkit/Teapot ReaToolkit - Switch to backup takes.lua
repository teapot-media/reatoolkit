-- @noindex
-- Editor: makes take 2 (backup) active. Selected items, or all when nothing is selected.
local LIB = ({reaper.get_action_context()})[2]:match("^(.*[/\\])") .. "TeapotReaToolkit_lib.lua"
local lib = dofile(LIB)

lib.setActiveTakeIndex(1)
