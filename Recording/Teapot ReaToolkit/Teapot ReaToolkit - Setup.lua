-- @noindex
--[[
  Teapot ReaToolkit: setup

  Sets up this machine: its role, the connection between the recording Macs,
  and (optionally) Teapot toolbars and starting the status monitor with REAPER.
  Opens automatically the first time the control panel runs; run it again any
  time from the panel or the Actions list.
]]

local HERE = debug.getinfo(1, "S").source:match("^@?(.*[/\\])")
local lib = dofile(HERE .. "TeapotReaToolkit_lib.lua")
local RES = reaper.GetResourcePath()
local S = "TeapotReaToolkit"
local TITLE = "Teapot ReaToolkit setup"

---------------------------------------------------------------- roles and toolbars
local ROLES = {
  { id = "main", name = "Main recorder",
    about = "Records the session and controls the backup Mac: sends it the project, checks it before " ..
            "recording, and starts recording on both machines." },
  { id = "backup", name = "Backup recorder",
    about = "Records the same sources as the main Mac. Receives the project from the main Mac and " ..
            "reports its settings back for the pre-flight check." },
  { id = "editor", name = "Editor",
    about = "Edits the recordings, with the backup available as a second take on every item." },
}

local PARENT = HERE:match("^(.*[/\\])[^/\\]+[/\\]$") or HERE
local PANEL = { path = PARENT .. "Teapot ReaToolkit - Control panel.lua", icon = "panel", text = "Teapot ReaToolkit" }
local SEP = "separator"
local function A(name, icon, text)
  return { file = "Teapot ReaToolkit - " .. name .. ".lua", icon = icon, text = text }
end

local LAYOUTS = {
  main = { title = "Teapot: main recorder", items = {
    PANEL, SEP,
    A("Send project to backup", "send", "Send project to backup"),
    A("Pre-flight check", "preflight", "Pre-flight check"),
    SEP,
    A("Record on both machines", "record_both", "Record on BOTH machines"),
    A("Record on backup only", "record_backup", "Record on backup only"),
  } },
  backup = { title = "Teapot: backup recorder", items = {
    PANEL, SEP,
    A("Open project sent from main", "open_from_main", "Open project sent from main"),
  } },
  editor = { title = "Teapot: editor", items = {
    PANEL, SEP,
    A("Add backup takes from backup project", "add_takes", "Add backup takes"),
    A("Align backup takes by audio", "align", "Align backup takes"),
    SEP,
    A("Switch to main takes", "main_takes", "Main takes"),
    A("Switch to backup takes", "backup_takes", "Backup takes"),
    { native = "take_lanes", icon = "take_lanes", text = "Show/hide inactive takes" },
    SEP,
    A("Import EDL", "import_edl", "Import EDL"),
    A("Export region EDL", "export_edl", "Export region EDL"),
  } },
}

---------------------------------------------------------------- reaper-menu.ini
local INI = RES .. "/reaper-menu.ini"

local function readIni()
  local text = lib.readFile(INI) or ""
  local sections, cur = {}, { name = nil, lines = {} }
  sections[1] = cur
  for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    local name = line:match("^%[(.+)%]%s*$")
    if name then
      cur = { name = name, lines = {} }
      sections[#sections + 1] = cur
    elseif line ~= "" then
      cur.lines[#cur.lines + 1] = line
    end
  end
  return sections, text
end

local function findSection(sections, name)
  for _, s in ipairs(sections) do
    if s.name and s.name:lower() == name:lower() then return s end
  end
end

-- what is on floating toolbar n now: title, button count
local function toolbarContents(n)
  local s = findSection((readIni()), "Floating toolbar " .. n)
  if not s then return nil, 0 end
  local title, count = nil, 0
  for _, l in ipairs(s.lines) do
    title = l:match("^title=(.*)") or title
    if l:match("^item_%d+=") and not l:match("=%-1") then count = count + 1 end
  end
  return title, count
end

local mainCustomisedCache
local function mainToolbarCustomised()
  if mainCustomisedCache == nil then mainCustomisedCache = findSection((readIni()), "Main toolbar") ~= nil end
  return mainCustomisedCache
end

local contentsCache = {}
local function toolbarContentsCached(n)
  if not contentsCache[n] then contentsCache[n] = { toolbarContents(n) } end
  return table.unpack(contentsCache[n])
end

---------------------------------------------------------------- install
local function copyIcons()
  local copied = 0
  for _, sub in ipairs({ "", "150/", "200/" }) do
    local dst = RES .. "/Data/toolbar_icons/" .. sub
    reaper.RecursiveCreateDirectory(dst, 0)
    local i = 0
    while true do
      local fn = reaper.EnumerateFiles(HERE .. "icons/" .. sub, i)
      if not fn then break end
      if fn:match("^teapot_rt_.*%.png$") then
        local data = lib.readFile(HERE .. "icons/" .. sub .. fn)
        if data and lib.writeFile(dst .. fn, data) then copied = copied + 1 end
      end
      i = i + 1
    end
  end
  return copied
end

local function commandId(it)
  if it.native == "take_lanes" then
    local id = lib.takeLanesCommand()
    return id and tostring(id)
  end
  local path = it.path or (HERE .. it.file)
  if not reaper.file_exists(path) then return nil end
  local id = reaper.AddRemoveReaScript(true, 0, path, true)
  if not id or id == 0 then return nil end
  local named = reaper.ReverseNamedCommandLookup(id)
  return named and ("_" .. named:gsub("^_", "")) or tostring(id)
end

--[[ opts: role, toolbar (0 = none, 1-32), mainButton (bool), startup (bool)
     returns list of result lines, restartNeeded ]]
local function apply(opts)
  local out, restart = {}, false
  lib.set("role", opts.role)
  lib.set("setup_done", "1")
  out[#out + 1] = "This machine is set up as: " .. opts.roleName .. "."

  local panelCmd = commandId(PANEL)
  local wantIcons = opts.toolbar > 0 or opts.mainButton

  if wantIcons then
    local n = copyIcons()
    out[#out + 1] = n > 0 and ("Toolbar icons installed (" .. n .. " files).")
                           or "Toolbar icons could not be found in the package folder."
  end

  local sections, original = readIni()
  local changed = false

  if opts.toolbar > 0 then
    local layout = LAYOUTS[opts.role]
    local lines, n = {}, 0
    for _, it in ipairs(layout.items) do
      if it == SEP then
        lines[#lines + 1] = string.format("item_%d=-1", n); n = n + 1
      else
        local cmd = (it == PANEL) and panelCmd or commandId(it)
        if cmd then
          lines[#lines + 1] = string.format("icon_%d=teapot_rt_%s.png", n, it.icon)
          lines[#lines + 1] = string.format("item_%d=%s %s", n, cmd, it.text)
          n = n + 1
        end
      end
    end
    lines[#lines + 1] = "title=" .. layout.title
    local name = "Floating toolbar " .. opts.toolbar
    local s = findSection(sections, name)
    if s then s.lines = lines else sections[#sections + 1] = { name = name, lines = lines } end
    changed = true
    out[#out + 1] = string.format("Toolbar %d now holds the %s buttons. Show it with View > Toolbars > Toolbar %d; it can be docked.",
      opts.toolbar, opts.roleName:lower(), opts.toolbar)

    -- the same toolbar as a file for importing by hand
    local dir = RES .. "/MenuSets"
    reaper.RecursiveCreateDirectory(dir, 0)
    local file = dir .. "/" .. layout.title:gsub(":", " -") .. ".ReaperMenu"
    lib.writeFile(file, "[" .. name .. "]\n" .. table.concat(lines, "\n") .. "\n")
    opts.menuFile = file
  end

  if opts.mainButton and panelCmd then
    local m = findSection(sections, "Main toolbar")
    if m then
      local maxIdx, present = -1, false
      for _, l in ipairs(m.lines) do
        local idx = tonumber(l:match("^item_(%d+)="))
        if idx and idx > maxIdx then maxIdx = idx end
        if l:find(panelCmd, 1, true) then present = true end
      end
      if present then
        out[#out + 1] = "The Teapot button is already on the main toolbar."
      else
        table.insert(m.lines, string.format("icon_%d=teapot_rt_panel.png", maxIdx + 1))
        table.insert(m.lines, string.format("item_%d=%s %s", maxIdx + 1, panelCmd, PANEL.text))
        changed = true
        out[#out + 1] = "The Teapot button has been added to the end of the main toolbar."
      end
    else
      out[#out + 1] = "Your main toolbar still has REAPER's default buttons, so it was left unchanged. " ..
        "To add the Teapot button, right-click the main toolbar, choose Customize toolbar, click Add, " ..
        "find \"Teapot ReaToolkit - Control panel\", then set its icon to teapot_rt_panel.png."
    end
  end

  if changed then
    local nl = original:find("\r\n", 1, true) and "\r\n" or "\n"
    local text = {}
    for _, s in ipairs(sections) do
      if s.name then
        if #text > 0 then text[#text + 1] = "" end
        text[#text + 1] = "[" .. s.name .. "]"
      end
      for _, l in ipairs(s.lines) do text[#text + 1] = l end
    end
    if original ~= "" then lib.writeFile(INI .. ".teapot-backup", original) end
    if lib.writeFile(INI, table.concat(text, nl) .. nl) then
      restart = true
    else
      out[#out + 1] = "Could not write " .. INI .. "."
    end
  elseif opts.toolbar == 0 and not opts.mainButton then
    out[#out + 1] = "No toolbars were changed."
  end

  -- start the status monitor with REAPER
  local path = RES .. "/Scripts/__startup.lua"
  local before = lib.readFile(path) or ""
  local B0 = "-- Teapot ReaToolkit: status monitor (added by Setup)"
  local B1 = "-- Teapot ReaToolkit: end"
  local esc = function(s) return (s:gsub("%p", "%%%0")) end
  local su = before:gsub("\r?\n?" .. esc(B0) .. ".-" .. esc(B1) .. "\r?\n?", "\n")
  su = su:gsub("\r?\n?%-%- Teapot ReaToolkit: status monitor %(added by Install toolbars%).-" .. esc(B1) .. "\r?\n?", "\n")
  if opts.startup and panelCmd then
    su = su:gsub("%s+$", "") .. (su:match("%S") and "\n\n" or "") .. table.concat({
      B0,
      'reaper.SetExtState("' .. S .. '", "start_hidden", "1", false)',
      'reaper.Main_OnCommand(reaper.NamedCommandLookup("' .. panelCmd .. '"), 0)',
      B1,
    }, "\n") .. "\n"
    out[#out + 1] = "The status monitor will start, hidden, whenever REAPER starts."
  elseif opts.role ~= "editor" then
    out[#out + 1] = "The status monitor will not start with REAPER; open the control panel to start it."
  end
  if su:match("^%s*$") then su = "" end
  if su ~= before then lib.writeFile(path, su) end

  if restart then
    out[#out + 1] = ""
    out[#out + 1] = "Restart REAPER to load the toolbar changes."
    if opts.menuFile then
      out[#out + 1] = "If the toolbar doesn't appear after restarting, open Customize toolbars, choose Floating toolbar " ..
        opts.toolbar .. ", click Import and pick:\n" .. opts.menuFile
    end
    out[#out + 1] = "Your previous toolbar settings are saved as reaper-menu.ini.teapot-backup."
  end
  return out
end

---------------------------------------------------------------- state
local function roleIndex(id)
  for i, r in ipairs(ROLES) do if r.id == id then return i end end
  return 1
end

local ui = {
  role = roleIndex(lib.get("role")),
  toolbar = tonumber(lib.get("setup_toolbar")) or 16,
  mainButton = lib.get("setup_main_button") ~= "0",
  startup = nil,
  result = nil,
}
ui.startup = lib.get("setup_startup") ~= "0" and ROLES[ui.role].id ~= "editor"

local function runApply()
  local r = ROLES[ui.role]
  lib.set("setup_toolbar", ui.toolbar)
  lib.set("setup_main_button", ui.mainButton and "1" or "0")
  lib.set("setup_startup", ui.startup and "1" or "0")
  return apply({ role = r.id, roleName = r.name, toolbar = ui.toolbar,
                 mainButton = ui.mainButton, startup = ui.startup and r.id ~= "editor" })
end

---------------------------------------------------------------- fallback without ReaImGui
if not reaper.ImGui_GetBuiltinPath then
  local ok, csv = reaper.GetUserInputs(TITLE, 4,
    "Role: main / backup / editor,Floating toolbar (0 = none),Teapot button on main toolbar: y/n," ..
    "Start monitor with REAPER: y/n,extrawidth=60",
    table.concat({ ROLES[ui.role].id, ui.toolbar, ui.mainButton and "y" or "n", ui.startup and "y" or "n" }, ","))
  if not ok then return end
  local f = {}
  for v in (csv .. ","):gmatch("([^,]*),") do f[#f + 1] = lib.trim(v):lower() end
  local idx
  for i, r in ipairs(ROLES) do if r.id == f[1] then idx = i end end
  local tb = tonumber(f[2])
  if not idx or not tb or tb < 0 or tb > 32 then
    reaper.ShowMessageBox("Role must be main, backup or editor, and the toolbar 0 to 32.", TITLE, 0)
    return
  end
  ui.role, ui.toolbar, ui.mainButton, ui.startup = idx, tb, f[3] == "y", f[4] == "y"
  reaper.ShowMessageBox(table.concat(runApply(), "\n"), TITLE, 0)
  return
end

---------------------------------------------------------------- window
package.path = reaper.ImGui_GetBuiltinPath() .. "/?.lua"
local ImGui = require "imgui" "0.9.3"
local ctx = ImGui.CreateContext(TITLE)

local NAVY, SLATE, WHITE, PINK, MAGENTA = 0x394053FF, 0x848FA5FF, 0xFBFBFFFF, 0xF4D4E9FF, 0xF51AA4FF
local AMBER = 0xFFC857FF
local STYLE = {
  { "Col_Button", NAVY }, { "Col_ButtonHovered", SLATE }, { "Col_ButtonActive", MAGENTA },
  { "Col_CheckMark", MAGENTA }, { "Col_FrameBg", 0x2A2F3DFF }, { "Col_FrameBgHovered", NAVY },
  { "Col_FrameBgActive", NAVY }, { "Col_Header", NAVY }, { "Col_HeaderHovered", SLATE },
  { "Col_HeaderActive", MAGENTA }, { "Col_SeparatorHovered", MAGENTA },
}

local TOOLBAR_ITEMS = "Don't install a toolbar\0"
for i = 1, 32 do TOOLBAR_ITEMS = TOOLBAR_ITEMS .. "Floating toolbar " .. i .. "\0" end
local ROLE_ITEMS = ""
for _, r in ipairs(ROLES) do ROLE_ITEMS = ROLE_ITEMS .. r.name .. "\0" end

local LABEL_W = 170
local function label(text)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.Text(ctx, text)
  ImGui.SameLine(ctx, LABEL_W)
  ImGui.SetNextItemWidth(ctx, -1)
end

local function setting(text, key, hint, flags)
  label(text)
  local changed, v = ImGui.InputTextWithHint(ctx, "##" .. key, hint or "", lib.get(key), flags or 0)
  if changed then lib.set(key, v) end
end

local function folderSetting(text, key, hint)
  label(text)
  local browse = reaper.JS_Dialog_BrowseForFolder ~= nil
  if browse then ImGui.SetNextItemWidth(ctx, -80) end
  local changed, v = ImGui.InputTextWithHint(ctx, "##" .. key, hint or "", lib.get(key))
  if changed then lib.set(key, v) end
  if browse then
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Browse...##" .. key, -1, 0) then
      local ok, path = reaper.JS_Dialog_BrowseForFolder("Choose a folder", lib.get(key))
      if ok == 1 and path ~= "" then lib.set(key, path) end
    end
  end
end

local function hint(text)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, SLATE)
  ImGui.TextWrapped(ctx, text)
  ImGui.PopStyleColor(ctx)
end

local function drawForm()
  local role = ROLES[ui.role]
  hint("Set up how this machine is used. You can run setup again at any time from the control panel " ..
       "or the Actions list.")

  ImGui.SeparatorText(ctx, "This machine")
  label("Role")
  local rc, ri = ImGui.Combo(ctx, "##role", ui.role - 1, ROLE_ITEMS)
  if rc then
    ui.role = ri + 1
    role = ROLES[ui.role]
    ui.startup = role.id ~= "editor" and lib.get("setup_startup") ~= "0"
  end
  ImGui.Dummy(ctx, LABEL_W - 8, 0); ImGui.SameLine(ctx)
  ImGui.PushTextWrapPos(ctx, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, SLATE)
  ImGui.Text(ctx, role.about)
  ImGui.PopStyleColor(ctx)
  ImGui.PopTextWrapPos(ctx)

  ImGui.SeparatorText(ctx, "Connection")
  if role.id == "main" then
    setting("Backup Mac address", "backup_host", "IP address or name, e.g. 192.168.1.21")
    setting("Web remote port", "backup_port", "8080")
    setting("Web remote user", "web_user", "Leave empty if not set")
    setting("Web remote password", "web_pass", "Leave empty if not set", ImGui.InputTextFlags_Password)
    folderSetting("Send projects to", "send_folder", "The backup Mac's shared folder, e.g. /Volumes/Projects")
    hint("On the backup Mac, turn on the web remote in Preferences > Control/OSC/web > Add > " ..
         "Web browser interface, and share the folder that receives projects.")
  elseif role.id == "backup" then
    folderSetting("Receive projects in", "inbox_folder", "The shared folder on this Mac")
    hint("Turn on the web remote in Preferences > Control/OSC/web > Add > Web browser interface " ..
         "(port 8080 unless you change it on the main Mac too).")
  else
    hint("Nothing to connect. The editor works from the recordings and the BACKUP project.")
  end

  ImGui.SeparatorText(ctx, "Toolbars")
  label("Floating toolbar")
  local tc, ti = ImGui.Combo(ctx, "##toolbar", ui.toolbar, TOOLBAR_ITEMS)
  if tc then ui.toolbar = ti end
  if ui.toolbar > 0 then
    local names = {}
    for _, it in ipairs(LAYOUTS[role.id].items) do
      if it ~= SEP then names[#names + 1] = it.text end
    end
    ImGui.Dummy(ctx, LABEL_W - 8, 0); ImGui.SameLine(ctx)
    ImGui.PushTextWrapPos(ctx, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, SLATE)
    ImGui.Text(ctx, "Buttons: " .. table.concat(names, ", ") .. ".")
    ImGui.PopStyleColor(ctx)
    local title, count = toolbarContentsCached(ui.toolbar)
    if count > 0 and not (title or ""):match("^Teapot") then
      ImGui.PushStyleColor(ctx, ImGui.Col_Text, AMBER)
      ImGui.Text(ctx, string.format("Toolbar %d already has %d button%s%s. They will be replaced.",
        ui.toolbar, count, count == 1 and "" or "s", title and (" (\"" .. title .. "\")") or ""))
      ImGui.PopStyleColor(ctx)
    end
    ImGui.PopTextWrapPos(ctx)
  end
  local _, mb = ImGui.Checkbox(ctx, "Add the Teapot button to the main toolbar", ui.mainButton)
  ui.mainButton = mb
  if ui.mainButton and not mainToolbarCustomised() then
    hint("Your main toolbar still has REAPER's default buttons. Setup won't change it, and will tell " ..
         "you how to add the button yourself.")
  end
  hint("The Teapot button opens the control panel. On the recording Macs its light shows the " ..
       "connection: lit when all is well, blinking when something needs attention.")

  if role.id ~= "editor" then
    ImGui.SeparatorText(ctx, "Startup")
    local _, su = ImGui.Checkbox(ctx, "Start the status monitor when REAPER starts", ui.startup)
    ui.startup = su
    hint("Runs the control panel hidden in the background, so the status light works from the moment " ..
         "REAPER opens.")
  end

  ImGui.Spacing(ctx); ImGui.Separator(ctx); ImGui.Spacing(ctx)
  local w = (ImGui.GetContentRegionAvail(ctx) - 8) / 2
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, MAGENTA)
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, 0xFF4DBDFF)
  local applyIt = ImGui.Button(ctx, "Apply", w, 30)
  ImGui.PopStyleColor(ctx, 2)
  ImGui.SameLine(ctx)
  local cancel = ImGui.Button(ctx, "Cancel", w, 30)
  if applyIt then ui.result = runApply(); contentsCache, mainCustomisedCache = {}, nil end
  return not cancel
end

local function drawResult()
  ImGui.SeparatorText(ctx, "Setup complete")
  for _, line in ipairs(ui.result) do
    if line == "" then ImGui.Spacing(ctx) else ImGui.Bullet(ctx); ImGui.SameLine(ctx); ImGui.TextWrapped(ctx, line) end
  end
  ImGui.Spacing(ctx); ImGui.Separator(ctx); ImGui.Spacing(ctx)
  local w = (ImGui.GetContentRegionAvail(ctx) - 8) / 2
  local back = ImGui.Button(ctx, "Back", w, 30)
  ImGui.SameLine(ctx)
  local close = ImGui.Button(ctx, "Close", w, 30)
  if back then ui.result = nil end
  return not close
end

local function loop()
  for _, c in ipairs(STYLE) do ImGui.PushStyleColor(ctx, ImGui[c[1]], c[2]) end
  ImGui.SetNextWindowSize(ctx, 560, 0, ImGui.Cond_Always)
  local visible, open = ImGui.Begin(ctx, TITLE, true, ImGui.WindowFlags_NoCollapse | ImGui.WindowFlags_NoDocking)
  local keep = true
  if visible then
    if ui.result then keep = drawResult() else keep = drawForm() end
    ImGui.End(ctx)
  end
  ImGui.PopStyleColor(ctx, #STYLE)
  if open and keep then reaper.defer(loop) end
end

reaper.defer(loop)
