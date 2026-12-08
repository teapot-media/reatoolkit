--[[
@description Teapot ReaToolkit: two-machine recording, backup takes and EDL tools
@author Maxim Gamble
@version 1.3.2
@changelog
  Main takes / Backup takes now carry the take settings over to the take you switch to:
  take volume, pan, phase, channel mode, pitch, and take volume, pan, mute and pitch envelopes.
  Show/hide inactive takes: new button on the editor toolbar (run Setup again to add it)
  and a checkbox in the panel. Uses REAPER's "Show all takes in lanes" option.
@provides
  [nomain] Teapot ReaToolkit/TeapotReaToolkit_lib.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Send project to backup.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Record on both machines.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Record on backup only.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Pre-flight check.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Backup agent (background).lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Open project sent from main.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Add backup takes from backup project.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Align backup takes by audio.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Switch to main takes.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Switch to backup takes.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Merge selected backup tracks into takes.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Copy backup takes to edited items.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Import EDL.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Export region EDL.lua
  [main] Teapot ReaToolkit/Teapot ReaToolkit - Setup.lua
  [nomain] Teapot ReaToolkit/icons/teapot_rt_add_takes.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_agent.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_align.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_take_lanes.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_take_lanes.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_take_lanes.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_backup_takes.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_export_edl.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_import_edl.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_main_takes.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_open_from_main.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_panel.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_preflight.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_record_backup.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_record_both.png
  [nomain] Teapot ReaToolkit/icons/teapot_rt_send.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_add_takes.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_agent.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_align.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_backup_takes.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_export_edl.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_import_edl.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_main_takes.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_open_from_main.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_panel.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_preflight.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_record_backup.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_record_both.png
  [nomain] Teapot ReaToolkit/icons/150/teapot_rt_send.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_add_takes.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_agent.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_align.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_backup_takes.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_export_edl.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_import_edl.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_main_takes.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_open_from_main.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_panel.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_preflight.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_record_backup.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_record_both.png
  [nomain] Teapot ReaToolkit/icons/200/teapot_rt_send.png
@about
  # Teapot ReaToolkit

  Tools for recording on a main and a backup Reaper machine at the same time
  (both chasing LTC, both on Dante), then editing with the backup available
  as a second take on every item.

  - Main recorder: send a BACKUP copy of the project to the backup Mac,
    run a pre-flight check, and start recording on both machines. Stop is
    never linked.
  - Backup recorder: publishes its settings for the pre-flight check and
    opens projects sent from the main Mac.
  - Editor: add backup takes to every source and edited item from the
    BACKUP project, align them by audio, switch between main and backup,
    import and export EDLs.

  The control panel needs ReaImGui (ReaTeam Extensions repository).
  Every function is also available as a separate action.
--]]

local DIR = ({ reaper.get_action_context() })[2]:match("^(.*[/\\])")
local SUB = DIR .. "Teapot ReaToolkit/"
local lib = dofile(SUB .. "TeapotReaToolkit_lib.lua")

if not reaper.ImGui_GetBuiltinPath then
  reaper.ShowMessageBox(
    "The Teapot ReaToolkit panel needs ReaImGui.\n\nExtensions > ReaPack > Browse packages, search for \"ReaImGui\", " ..
    "install it and restart Reaper.\n\nAll Teapot ReaToolkit functions are also in the Actions list.",
    "Teapot ReaToolkit", 0)
  return
end
package.path = reaper.ImGui_GetBuiltinPath() .. "/?.lua"
local ImGui = require "imgui" "0.9.3"

local ctx = ImGui.CreateContext("Teapot ReaToolkit")

local function openSetup()
  local ok, err = pcall(dofile, SUB .. "Teapot ReaToolkit - Setup.lua")
  if not ok then reaper.ShowMessageBox("Could not open setup:\n" .. tostring(err), "Teapot ReaToolkit", 0) end
end
-- first run on this machine: open setup alongside the panel
if lib.get("setup_done") ~= "1" then openSetup()
-- after an update, refresh the toolbar icons that setup installed
elseif lib.get("icons_version") ~= lib.VERSION and lib.get("setup_toolbar") ~= "0" then lib.installIcons() end
local GREEN, AMBER, RED, GREY = 0x6BCB77FF, 0xFFC857FF, 0xFF6B6BFF, 0x9A9A9AFF
local LEVEL_COL = { ok = GREEN, warn = AMBER, error = RED }

local st = {
  backup = nil, backupErr = nil, lastPoll = -10, lastPublish = -10,
  preflight = nil, logTitle = "", log = "", reportOnly = false,
}

-- results are shown in the panel, not the ReaScript console
local function show(title, text)
  st.logTitle, st.log = title, text or ""
end

-- run one of the package's scripts, capturing anything it prints to the console
local function runFile(name, title)
  local captured = {}
  local consoleMsg = reaper.ShowConsoleMsg
  reaper.ShowConsoleMsg = function(s) captured[#captured + 1] = tostring(s) end
  local ok, err = pcall(dofile, SUB .. name)
  reaper.ShowConsoleMsg = consoleMsg
  local text = table.concat(captured):gsub("^%s+", ""):gsub("%s+$", "")
  if not ok then text = text .. (text ~= "" and "\n\n" or "") .. "Error: " .. tostring(err) end
  if text ~= "" then show(title or name, text) end
end

local function button(label, w)
  return ImGui.Button(ctx, label, w or -1, 0)
end

---------------------------------------------------------------- sections
local function drawMain()
  -- backup status
  ImGui.SeparatorText(ctx, "Backup machine")
  if lib.get("backup_host") == "" then
    ImGui.TextColored(ctx, AMBER, "Set the backup host in Settings.")
  elseif st.backup then
    local b = st.backup
    local col = b.recording and RED or GREEN
    ImGui.TextColored(ctx, col, "Connected, " .. (lib.PLAYSTATE[b.playstate] or "?"))
    local localArmed = #lib.localArmedTracks()
    local armedCol = (#b.armed == localArmed) and GREEN or AMBER
    ImGui.TextColored(ctx, armedCol, string.format("Armed tracks: backup %d, main %d", #b.armed, localArmed))
    if b.agent and b.agent.proj then ImGui.Text(ctx, "Project: " .. b.agent.proj)
    else ImGui.TextColored(ctx, GREY, "Agent not running on backup") end
  elseif st.backupErr then
    ImGui.TextColored(ctx, RED, "Not reachable: " .. st.backupErr)
  else
    ImGui.TextColored(ctx, GREY, "Checking...")
  end

  ImGui.SeparatorText(ctx, "Before recording")
  if button("Send project to backup") then
    local _, msg = lib.sendProjectToBackup()
    show("Send project to backup", msg)
  end
  if button("Pre-flight check") then
    st.preflight = lib.preflight()
  end
  if st.preflight then
    for _, r in ipairs(st.preflight) do
      ImGui.TextColored(ctx, LEVEL_COL[r.level] or GREY, (r.level == "ok" and "OK  " or "!!  ") .. r.text)
    end
  end

  ImGui.SeparatorText(ctx, "Recording (stop is never linked)")
  local recLocal = lib.localIsRecording()
  local recBackup = st.backup and st.backup.recording
  ImGui.BeginDisabled(ctx, recLocal and recBackup)
  if button("Record on BOTH machines") then
    local ok, msg = lib.recordBoth()
    show("Record on both", msg)
    st.lastPoll = -10
  end
  ImGui.EndDisabled(ctx)
  ImGui.BeginDisabled(ctx, recBackup)
  if button("Record on backup only") then
    local _, msg = lib.recordBackup()
    show("Record on backup", msg)
    st.lastPoll = -10
  end
  ImGui.EndDisabled(ctx)
end

local function drawBackup()
  ImGui.SeparatorText(ctx, "This is the backup machine")
  ImGui.TextColored(ctx, GREEN, "Publishing settings for the main machine while this panel is open.")
  ImGui.TextWrapped(ctx, "Run \"Teapot ReaToolkit - Backup agent (background)\" to do this with the panel closed.")

  ImGui.SeparatorText(ctx, "Projects from the main machine")
  local path, key = lib.pendingInboxProject()
  if not path then
    ImGui.TextColored(ctx, GREY, lib.get("inbox_folder") == "" and "Set the inbox folder in Settings."
      or "Nothing received yet.")
  else
    local opened = reaper.GetExtState("TeapotReaToolkit", "last_opened") == key
    ImGui.TextColored(ctx, opened and GREY or AMBER, (opened and "Opened: " or "New: ") .. lib.baseName(path))
    ImGui.BeginDisabled(ctx, lib.localIsRecording())
    if button(opened and "Open it again" or "Open project from main") then
      local _, msg = lib.openInboxProject(true)
      show("Open project from main", msg)
    end
    ImGui.EndDisabled(ctx)
  end
end

local function drawEditor()
  local nSel = reaper.CountSelectedMediaItems(0)
  ImGui.TextColored(ctx, GREY, nSel > 0 and string.format("Working on %d selected items", nSel)
    or "Working on every item (nothing selected)")

  ImGui.SeparatorText(ctx, "Backup takes")
  if button("Add backup takes from BACKUP project...") then
    local lastDir = reaper.GetExtState("TeapotReaToolkit", "last_backup_dir")
    local ok, path = reaper.GetUserFileNameForRead(lastDir, "Choose the BACKUP project (.rpp)", "rpp")
    if ok then
      reaper.SetExtState("TeapotReaToolkit", "last_backup_dir", lib.dirOf(path), true)
      local added, msg = lib.addBackupTakesFromProject(path)
      if added then
        local _, amsg = lib.alignBackupTakes({ apply = true })
        msg = msg .. "\n\n" .. amsg
      end
      show("Add backup takes", msg)
    end
  end
  if button(st.reportOnly and "Measure offset (report only)" or "Align backup takes by audio") then
    local _, msg = lib.alignBackupTakes({ apply = not st.reportOnly })
    show("Align backup takes", msg)
  end
  local _, ro = ImGui.Checkbox(ctx, "Report only", st.reportOnly)
  st.reportOnly = ro

  local half = (ImGui.GetContentRegionAvail(ctx) - 8) / 2
  if button("Main takes", half) then show("Main takes", lib.setActiveTakeIndex(0) .. " items on main") end
  ImGui.SameLine(ctx)
  if button("Backup takes", half) then show("Backup takes", lib.setActiveTakeIndex(1) .. " items on backup") end

  local lanesCmd = lib.takeLanesCommand()
  if lanesCmd then
    local on = reaper.GetToggleCommandState(lanesCmd) == 1
    if ImGui.Checkbox(ctx, "Show inactive takes", on) then reaper.Main_OnCommand(lanesCmd, 0) end
  end

  ImGui.SeparatorText(ctx, "EDL")
  if button("Import EDL...", half) then runFile("Teapot ReaToolkit - Import EDL.lua", "Import EDL") end
  ImGui.SameLine(ctx)
  if button("Export region EDL", half) then runFile("Teapot ReaToolkit - Export region EDL.lua", "Export region EDL") end

  if ImGui.CollapsingHeader(ctx, "Older tools") then
    if button("Merge selected backup tracks into takes") then runFile("Teapot ReaToolkit - Merge selected backup tracks into takes.lua", "Merge backup tracks") end
    if button("Copy backup takes to edited items") then runFile("Teapot ReaToolkit - Copy backup takes to edited items.lua", "Copy backup takes") end
  end
end

local function inputSetting(label, key, flags)
  local changed, v = ImGui.InputText(ctx, label, lib.get(key), flags or 0)
  if changed then lib.set(key, v) end
end

local function drawSettings()
  if not ImGui.CollapsingHeader(ctx, "Settings (this machine)") then return end
  if button("Run setup (role, connection, toolbars)...") then openSetup() end
  ImGui.Spacing(ctx)
  ImGui.TextColored(ctx, GREY, "Main recorder")
  inputSetting("Backup host / IP", "backup_host")
  inputSetting("Web remote port", "backup_port")
  inputSetting("Web remote user", "web_user")
  inputSetting("Web remote password", "web_pass", ImGui.InputTextFlags_Password)
  inputSetting("Send folder", "send_folder")
  local _, poll = ImGui.Checkbox(ctx, "Show backup status (checks every 2 s)", lib.get("poll_backup") == "1")
  lib.set("poll_backup", poll and "1" or "0")
  ImGui.TextColored(ctx, GREY, "Backup recorder")
  inputSetting("Inbox folder", "inbox_folder")
  ImGui.TextColored(ctx, GREY, "Naming and alignment")
  inputSetting("Replace in name", "rename_from")
  inputSetting("With", "rename_to")
  inputSetting("Max offset searched (s)", "max_lag")
  inputSetting("Readings must agree within (ms)", "tolerance_ms")
end

---------------------------------------------------------------- status light
--[[
  The panel keeps running after its window is closed, as a status monitor.
  Its toolbar button is lit (toggle on) when all is well and blinks when
  something needs attention:
    Main recorder:   lit = backup reachable, armed tracks match, and the backup
                     is recording whenever this machine is. Blinks otherwise.
    Backup recorder: lit = publishing status for the main machine. Blinks when
                     a project from the main machine is waiting to be opened.
    Editor:          lit while the panel is open.
  Clicking the toolbar button shows or hides the window.
]]
local _, _, SEC, CMD = reaper.get_action_context()
local S = "TeapotReaToolkit"
local toggleNow = -1

local function setToggle(v)
  if v ~= toggleNow then
    toggleNow = v
    reaper.SetToggleCommandState(SEC, CMD, v)
    reaper.RefreshToolbar2(SEC, CMD)
  end
end

local function statusLevel(role)
  if role == "main" then
    if lib.get("backup_host") == "" or lib.get("poll_backup") ~= "1" then return "off" end
    if not st.backup then return st.backupErr and "problem" or "off" end
    if lib.localIsRecording() and not st.backup.recording then return "problem" end
    if #st.backup.armed ~= #lib.localArmedTracks() then return "problem" end
    return "ok"
  elseif role == "backup" then
    local path, key = lib.pendingInboxProject()
    if path and reaper.GetExtState(S, "last_opened") ~= key then return "problem" end
    return "ok"
  end
  return "off"
end

-- re-running the action stops this instance and starts a new one (Reaper 7.03+);
-- the new instance flips the window instead of opening a second panel
if reaper.set_action_options then reaper.set_action_options(1 | 2) end
local showWindow = true
do
  local t, v = reaper.GetExtState(S, "panel_exit"):match("^([%d%.]+)|(%d)$")
  if t and math.abs(reaper.time_precise() - tonumber(t)) < 3 then showWindow = (v ~= "1") end
  if reaper.GetExtState(S, "start_hidden") == "1" then showWindow = false end
  reaper.DeleteExtState(S, "panel_exit", false)
  reaper.DeleteExtState(S, "start_hidden", false)
end
local quit = false

---------------------------------------------------------------- main loop
local ROLES = { { "main", "Main recorder" }, { "backup", "Backup recorder" }, { "editor", "Editor" } }
local BRAND = {
  { "Col_Button", 0x394053FF }, { "Col_ButtonHovered", 0x848FA5FF }, { "Col_ButtonActive", 0xF51AA4FF },
  { "Col_CheckMark", 0xF51AA4FF }, { "Col_Header", 0x394053FF }, { "Col_HeaderHovered", 0x848FA5FF },
}

local function drawWindow(role)
  if not ImGui.ValidatePtr(ctx, "ImGui_Context*") then ctx = ImGui.CreateContext("Teapot ReaToolkit") end
  for _, c in ipairs(BRAND) do ImGui.PushStyleColor(ctx, ImGui[c[1]], c[2]) end
  ImGui.SetNextWindowSize(ctx, 440, 620, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, "Teapot ReaToolkit", true)
  if visible then
    for i, r in ipairs(ROLES) do
      if i > 1 then ImGui.SameLine(ctx) end
      if ImGui.RadioButton(ctx, r[2], role == r[1]) then lib.set("role", r[1]) end
    end
    ImGui.Spacing(ctx)

    if role == "main" then drawMain()
    elseif role == "backup" then drawBackup()
    else drawEditor() end

    ImGui.Spacing(ctx)
    drawSettings()
    if role ~= "editor" then
      ImGui.Spacing(ctx)
      if button("Stop status monitor and close") then quit = true end
    end

    if st.log ~= "" then
      ImGui.SeparatorText(ctx, st.logTitle)
      ImGui.TextWrapped(ctx, st.log)
    end
    ImGui.End(ctx)
  end
  ImGui.PopStyleColor(ctx, #BRAND)
  if not open then showWindow = false end
end

local function loop()
  local role = lib.get("role")
  local now = reaper.time_precise()

  if role == "backup" and now - st.lastPublish >= 1 then
    st.lastPublish = now
    lib.publishStatus()
    -- with the window hidden, ask before opening a project sent from main
    if not showWindow then
      local path, key = lib.pendingInboxProject()
      if path and not lib.localIsRecording()
         and reaper.GetExtState(S, "last_opened") ~= key
         and reaper.GetExtState(S, "last_prompted") ~= key then
        reaper.SetExtState(S, "last_prompted", key, true)
        if reaper.ShowMessageBox("Open the project sent from the main Mac?\n\n" .. path, "Teapot ReaToolkit", 4) == 6 then
          lib.openInboxProject(true)
        end
      end
    end
  end
  if role == "main" and lib.get("poll_backup") == "1" and lib.get("backup_host") ~= ""
     and now - st.lastPoll >= 2 then
    st.lastPoll = now
    st.backup, st.backupErr = lib.fetchBackupState(0.4)
  end

  if showWindow then drawWindow(role) end

  -- toolbar light
  local level = statusLevel(role)
  if role == "editor" then setToggle(showWindow and 1 or 0)
  elseif level == "ok" then setToggle(1)
  elseif level == "problem" then setToggle(math.floor(now * 2) % 2)
  else setToggle(0) end

  -- the editor has nothing to monitor, so closing the window ends the script
  if quit or (role == "editor" and not showWindow) then return end
  reaper.defer(loop)
end

reaper.atexit(function()
  if not quit then reaper.SetExtState(S, "panel_exit", string.format("%.3f|%d", reaper.time_precise(), showWindow and 1 or 0), false) end
  reaper.SetToggleCommandState(SEC, CMD, 0)
  reaper.RefreshToolbar2(SEC, CMD)
  if lib.get("role") == "backup" then reaper.DeleteExtState(S, "status", false) end
end)

reaper.defer(loop)
