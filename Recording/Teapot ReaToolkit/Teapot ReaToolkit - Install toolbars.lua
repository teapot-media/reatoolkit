-- @noindex
--[[
  Teapot ReaToolkit: install toolbars

  - Copies the Teapot icons into REAPER's toolbar icon folders.
  - Fills a floating toolbar with the actions for this machine's role.
  - Adds the control panel button (Teapot logo with status light) to the
    main toolbar, if the main toolbar has been customised before.
  - Optionally starts the status monitor (the panel, hidden) with REAPER.
  - Also saves the toolbar as a .ReaperMenu file you can import by hand.

  Changes to toolbars take effect after REAPER restarts.
]]

local HERE = ({ reaper.get_action_context() })[2]:match("^(.*[/\\])")
local lib = dofile(HERE .. "TeapotReaToolkit_lib.lua")
local RES = reaper.GetResourcePath()
local S = "TeapotReaToolkit"
local TITLE = "Teapot ReaToolkit: install toolbars"

---------------------------------------------------------------- toolbars per role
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
    SEP,
    A("Import EDL", "import_edl", "Import EDL"),
    A("Export region EDL", "export_edl", "Export region EDL"),
  } },
}

---------------------------------------------------------------- ask
local role = lib.get("role")
local defaults = table.concat({ role, "16", "y", role == "editor" and "n" or "y" }, ",")
local ok, csv = reaper.GetUserInputs(TITLE, 4,
  "Machine (main / backup / editor),Floating toolbar number (1-32),Add panel to main toolbar (y/n)," ..
  "Start status monitor with REAPER (y/n),extrawidth=80", defaults)
if not ok then return end
local f = {}
for v in (csv .. ","):gmatch("([^,]*),") do f[#f + 1] = lib.trim(v):lower() end
role = f[1]
local layout = LAYOUTS[role]
local tbNum = tonumber(f[2])
if not layout or not tbNum or tbNum < 1 or tbNum > 32 then
  reaper.ShowMessageBox("Machine must be main, backup or editor, and the toolbar number 1 to 32.", TITLE, 0)
  return
end
local addMain, startup = f[3] == "y", f[4] == "y"
lib.set("role", role)

---------------------------------------------------------------- icons
local function copyFile(src, dst)
  local data = lib.readFile(src)
  if not data then return false end
  return lib.writeFile(dst, data)
end

local copied, failed = 0, {}
for _, sub in ipairs({ "", "150/", "200/" }) do
  local dstDir = RES .. "/Data/toolbar_icons/" .. sub
  reaper.RecursiveCreateDirectory(dstDir, 0)
  local i = 0
  while true do
    local fn = reaper.EnumerateFiles(HERE .. "icons/" .. sub, i)
    if not fn then break end
    if fn:match("^teapot_rt_.*%.png$") then
      if copyFile(HERE .. "icons/" .. sub .. fn, dstDir .. fn) then copied = copied + 1
      else failed[#failed + 1] = sub .. fn end
    end
    i = i + 1
  end
end
if copied == 0 then
  reaper.ShowMessageBox("No icons found in\n" .. HERE .. "icons", TITLE, 0)
  return
end

---------------------------------------------------------------- command IDs
local function commandId(it)
  local path = it.path or (HERE .. it.file)
  if not reaper.file_exists(path) then return nil, path end
  local id = reaper.AddRemoveReaScript(true, 0, path, true)
  if not id or id == 0 then return nil, path end
  local named = reaper.ReverseNamedCommandLookup(id)
  return named and ("_" .. named:gsub("^_", "")) or tostring(id), path
end

local lines, missing = {}, {}
local n = 0
for _, it in ipairs(layout.items) do
  if it == SEP then
    lines[#lines + 1] = string.format("item_%d=-1", n)
    n = n + 1
  else
    local cmd, path = commandId(it)
    if cmd then
      lines[#lines + 1] = string.format("icon_%d=teapot_rt_%s.png", n, it.icon)
      lines[#lines + 1] = string.format("item_%d=%s %s", n, cmd, it.text)
      n = n + 1
      if it == PANEL then PANEL.cmd = cmd end
    else
      missing[#missing + 1] = path
    end
  end
end
lines[#lines + 1] = "title=" .. layout.title

---------------------------------------------------------------- reaper-menu.ini
local iniPath = RES .. "/reaper-menu.ini"
local ini = lib.readFile(iniPath) or ""
local nl = ini:find("\r\n", 1, true) and "\r\n" or "\n"

-- split into { name = section or nil, lines = {...} }
local sections, cur = {}, { name = nil, lines = {} }
sections[1] = cur
for line in (ini .. "\n"):gmatch("([^\r\n]*)\r?\n") do
  local name = line:match("^%[(.+)%]%s*$")
  if name then
    cur = { name = name, lines = {} }
    sections[#sections + 1] = cur
  elseif line ~= "" then
    cur.lines[#cur.lines + 1] = line
  end
end
local function find(name)
  for _, s in ipairs(sections) do if s.name and s.name:lower() == name:lower() then return s end end
end

local floatName = "Floating toolbar " .. tbNum
local existing = find(floatName)
if existing then
  local title, hasItems = "", false
  for _, l in ipairs(existing.lines) do
    title = l:match("^title=(.*)") or title
    if l:match("^item_") then hasItems = true end
  end
  if hasItems and not title:match("^Teapot") then
    local r = reaper.ShowMessageBox(string.format("Toolbar %d already has buttons (\"%s\").\nReplace them?", tbNum,
      title ~= "" and title or "untitled"), TITLE, 4)
    if r ~= 6 then return end
  end
  existing.lines = lines
else
  sections[#sections + 1] = { name = floatName, lines = lines }
end

local mainNote
if addMain and PANEL.cmd then
  local mainTb = find("Main toolbar")
  if mainTb then
    local maxIdx, present = -1, false
    for _, l in ipairs(mainTb.lines) do
      local idx = tonumber(l:match("^item_(%d+)="))
      if idx and idx > maxIdx then maxIdx = idx end
      if l:find(PANEL.cmd, 1, true) then present = true end
    end
    if present then
      mainNote = "The main toolbar already has the Teapot button."
    else
      local k = maxIdx + 1
      table.insert(mainTb.lines, string.format("icon_%d=teapot_rt_panel.png", k))
      table.insert(mainTb.lines, string.format("item_%d=%s %s", k, PANEL.cmd, PANEL.text))
      mainNote = "Added the Teapot button to the end of the main toolbar."
    end
  else
    mainNote = "Your main toolbar still has REAPER's default buttons, so it was left alone. To add the " ..
      "Teapot button: right-click the main toolbar > Customize toolbar > Add, search \"Teapot ReaToolkit - " ..
      "Control panel\", then Icon > teapot_rt_panel.png."
  end
end

local out = {}
for _, s in ipairs(sections) do
  if s.name then
    if #out > 0 then out[#out + 1] = "" end
    out[#out + 1] = "[" .. s.name .. "]"
  end
  for _, l in ipairs(s.lines) do out[#out + 1] = l end
end
if ini ~= "" then lib.writeFile(iniPath .. ".teapot-backup", ini) end
local wrote, err = lib.writeFile(iniPath, table.concat(out, nl) .. nl)
if not wrote then
  reaper.ShowMessageBox("Could not write " .. iniPath .. ": " .. tostring(err), TITLE, 0)
  return
end

-- the same toolbar as an importable file
local menuDir = RES .. "/MenuSets"
reaper.RecursiveCreateDirectory(menuDir, 0)
local menuFile = menuDir .. "/" .. layout.title:gsub(":", " -") .. ".ReaperMenu"
lib.writeFile(menuFile, "[" .. floatName .. "]" .. nl .. table.concat(lines, nl) .. nl)

---------------------------------------------------------------- startup
local startNote
local startupPath = RES .. "/Scripts/__startup.lua"
local su = lib.readFile(startupPath) or ""
local B0, B1 = "-- Teapot ReaToolkit: status monitor (added by Install toolbars)", "-- Teapot ReaToolkit: end"
su = su:gsub("\r?\n?" .. B0:gsub("%p", "%%%0") .. ".-" .. B1:gsub("%p", "%%%0") .. "\r?\n?", "\n")
if startup and PANEL.cmd and role ~= "editor" then
  su = su:gsub("%s+$", "") .. (su ~= "" and "\n\n" or "") .. table.concat({
    B0,
    'reaper.SetExtState("' .. S .. '", "start_hidden", "1", false)',
    'reaper.Main_OnCommand(reaper.NamedCommandLookup("' .. PANEL.cmd .. '"), 0)',
    B1,
  }, "\n") .. "\n"
  startNote = "The status monitor will start (hidden) with REAPER."
else
  startNote = "The status monitor will not start with REAPER."
end
if su ~= (lib.readFile(startupPath) or "") then lib.writeFile(startupPath, su) end

---------------------------------------------------------------- done
local msg = {
  string.format("Toolbar %d is now \"%s\" (%d buttons).", tbNum, layout.title, n),
  "Icons copied: " .. copied .. (#failed > 0 and (" (failed: " .. table.concat(failed, ", ") .. ")") or ""),
}
if mainNote then msg[#msg + 1] = mainNote end
msg[#msg + 1] = startNote
if #missing > 0 then msg[#msg + 1] = "Scripts not found: " .. table.concat(missing, ", ") end
msg[#msg + 1] = ""
msg[#msg + 1] = "Restart REAPER to load the toolbars. Then show it with View > Toolbars > Toolbar " .. tbNum ..
  " (you can dock it)."
msg[#msg + 1] = "If it doesn't appear, open Customize toolbars, pick Floating toolbar " .. tbNum ..
  ", Import, and choose:\n" .. menuFile
msg[#msg + 1] = "\nYour previous reaper-menu.ini is saved as reaper-menu.ini.teapot-backup."
reaper.ShowMessageBox(table.concat(msg, "\n"), TITLE, 0)
