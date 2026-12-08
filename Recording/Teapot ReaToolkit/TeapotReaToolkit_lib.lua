-- @noindex
--[[
  Teapot ReaToolkit shared library
  Loaded by every Teapot ReaToolkit action and by the control panel:
    local lib = dofile(<script folder> .. "TeapotReaToolkit_lib.lua")
]]

local lib = {}
lib.VERSION = "1.3.2"
local SECTION = "TeapotReaToolkit"

---------------------------------------------------------------- settings
lib.defaults = {
  role         = "main",     -- main | backup | editor
  backup_host  = "",         -- IP or hostname of the backup Mac
  backup_port  = "8080",     -- port of the backup's Reaper web remote
  web_user     = "",
  web_pass     = "",
  send_folder  = "",         -- main: folder on the backup Mac (mounted share)
  inbox_folder = "",         -- backup: local path of that same folder
  rename_from  = "MAIN",
  rename_to    = "BACKUP",
  max_lag      = "3",        -- seconds searched when aligning
  tolerance_ms = "0.5",
  poll_backup  = "1",
}

function lib.get(key)
  local v = reaper.GetExtState(SECTION, key)
  if v == "" then return lib.defaults[key] or "" end
  return v
end

function lib.set(key, value)
  reaper.SetExtState(SECTION, key, tostring(value), true)
end

---------------------------------------------------------------- helpers
local IS_WIN = reaper.GetOS():match("^Win") ~= nil
lib.IS_WIN = IS_WIN

function lib.joinPath(a, b)
  if a:sub(-1) == "/" or a:sub(-1) == "\\" then return a .. b end
  return a .. "/" .. b
end

function lib.dirOf(path) return path:match("^(.*)[/\\]") or "" end
function lib.baseName(path) return path:match("([^/\\]+)$") or path end

local function isAbsolute(p)
  return p:match("^/") or p:match("^%a:[/\\]") or p:match("^\\\\")
end

function lib.readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

function lib.writeFile(path, text)
  local f, err = io.open(path, "wb")
  if not f then return false, err end
  f:write(text)
  f:close()
  return true
end

function lib.trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- plain (non-pattern) replace of every occurrence
function lib.replacePlain(s, from, to)
  if from == "" then return s, 0 end
  local out, n, i = {}, 0, 1
  while true do
    local a, b = s:find(from, i, true)
    if not a then break end
    out[#out + 1] = s:sub(i, a - 1)
    out[#out + 1] = to
    i = b + 1
    n = n + 1
  end
  out[#out + 1] = s:sub(i)
  return table.concat(out), n
end

function lib.sourceFile(take)
  if not take or reaper.TakeIsMIDI(take) then return nil end
  local src = reaper.GetMediaItemTake_Source(take)
  while src and reaper.GetMediaSourceParent(src) do
    src = reaper.GetMediaSourceParent(src)
  end
  if not src then return nil end
  local f = reaper.GetMediaSourceFileName(src)
  if not f or f == "" then return nil end
  return f
end

-- items to work on: selected items, or every item when nothing is selected
function lib.scopeItems()
  local items = {}
  local n = reaper.CountSelectedMediaItems(0)
  if n > 0 then
    for i = 0, n - 1 do items[#items + 1] = reaper.GetSelectedMediaItem(0, i) end
  else
    for i = 0, reaper.CountMediaItems(0) - 1 do items[#items + 1] = reaper.GetMediaItem(0, i) end
  end
  return items, n > 0
end

function lib.normaliseName(name)
  local n = lib.trim(name:lower())
  for _, tok in ipairs({ lib.get("rename_to"), "backup", "bk" }) do
    tok = tok:lower()
    for _, sep in ipairs({ " ", "_", "-" }) do
      local s = sep .. tok
      if #n > #s and n:sub(-#s) == s then n = n:sub(1, -#s - 1) end
    end
  end
  return lib.trim(n)
end

---------------------------------------------------------------- web remote
-- Talks to Reaper's built-in web browser interface on the backup machine
-- (Preferences > Control/OSC/web > Add > Web browser interface).

local function shellQuote(s)
  if IS_WIN then return '"' .. s:gsub('"', '') .. '"' end
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

function lib.webRequest(path, timeout_s)
  local host, port = lib.get("backup_host"), lib.get("backup_port")
  if host == "" then return nil, "backup host not set" end
  timeout_s = timeout_s or 1
  local url = string.format("http://%s:%s/_/%s", host, port, path)
  local parts = {
    IS_WIN and "curl.exe" or "/usr/bin/curl",
    "-s", "--connect-timeout", string.format("%.2f", math.min(timeout_s, 0.5)),
    "--max-time", string.format("%.2f", timeout_s),
  }
  local user = lib.get("web_user")
  if user ~= "" then
    parts[#parts + 1] = "-u"
    parts[#parts + 1] = shellQuote(user .. ":" .. lib.get("web_pass"))
  end
  parts[#parts + 1] = shellQuote(url)
  local cmd = table.concat(parts, " ")
  local code, out
  if IS_WIN then
    -- ExecProcess avoids a console window flashing up on Windows
    local res = reaper.ExecProcess(cmd, math.floor(timeout_s * 1000) + 500)
    if not res then return nil, "could not run curl" end
    code, out = res:match("^(%-?%d+)\n(.*)$")
  else
    local h = io.popen(cmd .. " ; printf '\\n__RC=%s' $?")
    if not h then return nil, "could not run curl" end
    local all = h:read("*a") or ""
    h:close()
    out, code = all:match("^(.*)\n__RC=(%d+)$")
  end
  if code ~= "0" then return nil, "no response from backup (curl exit " .. tostring(code) .. ")" end
  if not out or out == "" then return nil, "empty response (is the web remote enabled?)" end
  return out
end

-- playstate codes used by the web remote
lib.PLAYSTATE = { [0] = "stopped", [1] = "playing", [2] = "paused", [5] = "RECORDING", [6] = "record paused" }

local function unescape(v)
  return (v:gsub("\\t", "\t"):gsub("\\n", "\n"):gsub("\\\\", "\\"))
end

-- parse the agent's "k=v|k=v" status string
local function parseStatus(s)
  local t = {}
  for pair in s:gmatch("[^|]+") do
    local k, v = pair:match("^([^=]+)=(.*)$")
    if k then t[k] = v end
  end
  return t
end

-- returns a table describing the backup machine, or nil, err
function lib.fetchBackupState(timeout_s)
  local out, err = lib.webRequest("TRANSPORT;NTRACK;TRACK;GET/EXTSTATE/TeapotReaToolkit/status", timeout_s)
  if not out then return nil, err end
  local st = { tracks = {}, armed = {}, playstate = nil, agent = nil }
  for line in out:gmatch("[^\r\n]+") do
    local f = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = field end
    if f[1] == "TRANSPORT" then
      st.playstate = tonumber(f[2])
    elseif f[1] == "TRACK" then
      local idx, name, flags = tonumber(f[2]), unescape(f[3] or ""), tonumber(f[4]) or 0
      if idx and idx > 0 then
        st.tracks[#st.tracks + 1] = name
        if flags & 64 ~= 0 then st.armed[#st.armed + 1] = name end
      end
    elseif f[1] == "EXTSTATE" and f[3] == "status" and f[4] and f[4] ~= "" then
      st.agent = parseStatus(unescape(f[4]))
    end
  end
  if not st.playstate then return nil, "unexpected response (is this a Reaper web remote?)" end
  st.recording = (st.playstate == 5 or st.playstate == 6)
  return st
end

---------------------------------------------------------------- local state
function lib.localSampleRate()
  local use = reaper.GetSetProjectInfo(0, "PROJECT_SRATE_USE", 0, false)
  if use == 1 then return math.floor(reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false)) end
  local ok, sr = reaper.GetAudioDeviceInfo("SRATE")
  return ok and tonumber(sr) or 0
end

function lib.localArmedTracks()
  local armed = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 then
      local _, name = reaper.GetTrackName(tr)
      armed[#armed + 1] = name
    end
  end
  return armed
end

function lib.projectFileName()
  local _, fn = reaper.EnumProjects(-1)
  return fn or ""
end

-- status string the backup machine publishes for the main machine to read
function lib.buildStatus()
  local fps, drop = reaper.TimeMap_curFrameRate(0)
  local name = lib.baseName(lib.projectFileName()):gsub("%.[Rr][Pp][Pp]$", "")
  local clean = function(s) return tostring(s):gsub("[|=\r\n\t]", " ") end
  return table.concat({
    "ver=" .. lib.VERSION,
    "proj=" .. clean(name),
    "srate=" .. lib.localSampleRate(),
    "fps=" .. string.format("%.3f", fps) .. (drop and "DF" or ""),
    "offset=" .. string.format("%.4f", reaper.GetProjectTimeOffset(0, false)),
    "armed=" .. #lib.localArmedTracks(),
    "time=" .. os.time(),
  }, "|")
end

function lib.publishStatus()
  reaper.SetExtState(SECTION, "status", lib.buildStatus(), false)
end

---------------------------------------------------------------- pre-flight
-- returns list of { level = "ok"|"warn"|"error", text = ... }
function lib.preflight(backupState)
  local r = {}
  local function add(level, text) r[#r + 1] = { level = level, text = text } end

  local st, err = backupState, nil
  if not st then st, err = lib.fetchBackupState(1.5) end
  if not st then
    add("error", "Backup not reachable: " .. tostring(err))
    return r
  end
  add("ok", "Backup reachable, transport " .. (lib.PLAYSTATE[st.playstate] or tostring(st.playstate)))

  -- project name
  local localName = lib.baseName(lib.projectFileName()):gsub("%.[Rr][Pp][Pp]$", "")
  local expected = lib.replacePlain(localName, lib.get("rename_from"), lib.get("rename_to"))
  if st.agent then
    if st.agent.proj == expected then
      add("ok", "Backup project: " .. st.agent.proj)
    else
      add("warn", string.format("Backup has \"%s\" open, expected \"%s\"", st.agent.proj or "?", expected))
    end
    local sr = lib.localSampleRate()
    if tonumber(st.agent.srate) == sr then add("ok", "Sample rate " .. sr)
    else add("error", string.format("Sample rate differs: main %s, backup %s", sr, st.agent.srate or "?")) end

    local fps, drop = reaper.TimeMap_curFrameRate(0)
    local lf = string.format("%.3f", fps) .. (drop and "DF" or "")
    if st.agent.fps == lf then add("ok", "Frame rate " .. lf)
    else add("error", string.format("Frame rate differs: main %s, backup %s", lf, st.agent.fps or "?")) end

    local lo = string.format("%.4f", reaper.GetProjectTimeOffset(0, false))
    if st.agent.offset == lo then add("ok", "Project start offset " .. lo .. " s")
    else add("error", string.format("Project start offset differs: main %s s, backup %s s", lo, st.agent.offset or "?")) end

    local age = os.time() - (tonumber(st.agent.time) or 0)
    if age > 10 then add("warn", "Backup status is " .. age .. " s old; is the agent or panel running on the backup?") end
  else
    add("warn", "Teapot ReaToolkit agent not running on the backup, so sample rate, frame rate and start offset were not checked")
  end

  -- armed tracks
  local mainArmed = lib.localArmedTracks()
  local set = {}
  for _, n in ipairs(st.armed) do set[lib.normaliseName(n)] = true end
  local missing = {}
  for _, n in ipairs(mainArmed) do
    if not set[lib.normaliseName(n)] then missing[#missing + 1] = n end
  end
  if #missing == 0 and #st.armed == #mainArmed then
    add("ok", string.format("Armed tracks match (%d)", #mainArmed))
  else
    add("error", string.format("Armed tracks: main %d, backup %d", #mainArmed, #st.armed))
    if #missing > 0 then add("error", "Not armed on backup: " .. table.concat(missing, ", ")) end
  end
  return r
end

---------------------------------------------------------------- recording
function lib.localIsRecording()
  return reaper.GetPlayState() & 4 ~= 0
end

-- start recording on the backup machine; returns true or false, message
function lib.recordBackup()
  local st, err = lib.fetchBackupState(1.5)
  if not st then return false, "Backup not reachable: " .. tostring(err) end
  if st.recording then return true, "Backup was already recording" end
  local out, err2 = lib.webRequest("1013", 1.5)   -- Transport: Record
  if not out then return false, "Record command failed: " .. tostring(err2) end
  local t0 = reaper.time_precise()
  while reaper.time_precise() - t0 < 0.4 do end   -- give the backup a moment to start
  local st2 = lib.fetchBackupState(1.5)
  if st2 and st2.recording then return true, "Backup recording" end
  return false, "Record command sent, but the backup does not report recording"
end

function lib.recordBoth()
  local okB, msgB = lib.recordBackup()
  local msgM
  if lib.localIsRecording() then
    msgM = "Main was already recording"
  else
    reaper.Main_OnCommand(1013, 0)                  -- Transport: Record
    msgM = "Main recording"
  end
  return okB, msgM .. "\n" .. msgB
end

---------------------------------------------------------------- send project
-- main machine: save, then write a BACKUP copy of the .rpp to the send folder
function lib.sendProjectToBackup()
  local folder = lib.get("send_folder")
  if folder == "" then return false, "Set the send folder first (the backup Mac's shared project folder)." end
  reaper.Main_SaveProject(0, false)
  local path = lib.projectFileName()
  if path == "" then return false, "Save the project first." end
  local text = lib.readFile(path)
  if not text then return false, "Could not read " .. path end

  local base = lib.baseName(path):gsub("%.[Rr][Pp][Pp]$", "")
  local newBase, n = lib.replacePlain(base, lib.get("rename_from"), lib.get("rename_to"))
  if n == 0 then newBase = base .. " " .. lib.get("rename_to") end

  local destDir = lib.joinPath(folder, newBase)
  reaper.RecursiveCreateDirectory(destDir, 0)
  local destPath = lib.joinPath(destDir, newBase .. ".RPP")
  if reaper.file_exists(destPath) then
    local ok = reaper.ShowMessageBox(destPath .. "\nalready exists. Overwrite it?", "Teapot ReaToolkit", 4)
    if ok ~= 6 then return false, "Cancelled." end
  end
  local ok, err = lib.writeFile(destPath, text)
  if not ok then return false, "Could not write " .. destPath .. ": " .. tostring(err) end
  lib.writeFile(lib.joinPath(folder, "teapot_reatoolkit_latest.txt"), newBase .. "/" .. newBase .. ".RPP\n" .. os.time())

  local notes = {}
  local rp = text:match("\n%s*RECORD_PATH%s+([^\r\n]+)")
  if rp then
    local first = rp:match('^"([^"]*)"') or rp:match("^(%S+)")
    if first and isAbsolute(first) then
      notes[#notes + 1] = "Note: the project records to an absolute path (" .. first ..
        "). The backup will record there too unless that path exists only on the main Mac."
    end
  end
  return true, "Sent to backup:\n" .. destPath .. (#notes > 0 and ("\n\n" .. table.concat(notes, "\n")) or "")
end

-- backup machine: check the inbox for a project sent from main
function lib.pendingInboxProject()
  local inbox = lib.get("inbox_folder")
  if inbox == "" then return nil end
  local txt = lib.readFile(lib.joinPath(inbox, "teapot_reatoolkit_latest.txt"))
  if not txt then return nil end
  local rel, stamp = txt:match("^([^\r\n]+)\r?\n?(%d*)")
  if not rel then return nil end
  local key = rel .. "@" .. (stamp or "")
  return lib.joinPath(inbox, rel), key
end

function lib.openInboxProject(force)
  local path, key = lib.pendingInboxProject()
  if not path then return false, "Nothing in the inbox (check the inbox folder setting)." end
  if not reaper.file_exists(path) then return false, "Missing: " .. path end
  if lib.localIsRecording() then return false, "Not opening a project while recording." end
  if not force and reaper.GetExtState(SECTION, "last_opened") == key then
    return false, "Already opened: " .. path
  end
  reaper.Main_openProject("noprompt:" .. path)
  lib.set("last_opened", key)
  return true, "Opened " .. path
end

---------------------------------------------------------------- .rpp parsing
local function firstToken(s)
  s = s:gsub("^%s+", "")
  local q = s:sub(1, 1)
  if q == '"' or q == "'" or q == "`" then
    local e = s:find(q, 2, true)
    return e and s:sub(2, e - 1) or s:sub(2)
  end
  return s:match("^(%S+)") or ""
end

-- returns { {name=..., files={path,...}} ... } with paths as written in the file
function lib.parseRppTracks(text)
  local tracks, stack, cur = {}, {}, nil
  for line in text:gmatch("[^\r\n]+") do
    local open = line:match("^%s*<(%S+)")
    if open then
      stack[#stack + 1] = open
      if open == "TRACK" and #stack == 2 then
        cur = { name = "", files = {}, seen = {} }
        tracks[#tracks + 1] = cur
      end
    elseif line:match("^%s*>%s*$") then
      if stack[#stack] == "TRACK" and #stack == 2 then cur = nil end
      stack[#stack] = nil
    elseif cur then
      local top = stack[#stack]
      if top == "TRACK" and #stack == 2 then
        local v = line:match("^%s*NAME%s+(.*)$")
        if v then cur.name = firstToken(v) end
      elseif top == "SOURCE" then
        local v = line:match("^%s*FILE%s+(.*)$")
        if v then
          local p = firstToken(v)
          if p ~= "" and not cur.seen[p] then
            cur.seen[p] = true
            cur.files[#cur.files + 1] = p
          end
        end
      end
    end
  end
  for _, t in ipairs(tracks) do t.seen = nil end
  return tracks
end

-- index audio files under dir (two levels) by lower-case file name
local function indexFolder(dir, depth, idx)
  idx = idx or {}
  local i = 0
  while true do
    local f = reaper.EnumerateFiles(dir, i)
    if not f then break end
    idx[f:lower()] = idx[f:lower()] or lib.joinPath(dir, f)
    i = i + 1
  end
  if depth > 0 then
    i = 0
    while true do
      local d = reaper.EnumerateSubdirectories(dir, i)
      if not d then break end
      indexFolder(lib.joinPath(dir, d), depth - 1, idx)
      i = i + 1
    end
  end
  return idx
end

local function resolveMedia(p, projDir, idx)
  if not isAbsolute(p) then
    local c = lib.joinPath(projDir, p)
    if reaper.file_exists(c) then return c end
  elseif reaper.file_exists(p) then
    return p
  end
  return idx[lib.baseName(p):lower()]       -- copied from another machine
end

---------------------------------------------------------------- BWF
local function fileInfo(path)
  local src = reaper.PCM_Source_CreateFromFile(path)
  if not src then return nil end
  local sr = reaper.GetMediaSourceSampleRate(src)
  local len = reaper.GetMediaSourceLength(src)
  local ok, ref = reaper.GetMediaFileMetadata(src, "BWF:TimeReference")
  reaper.PCM_Source_Destroy(src)
  if ok ~= 1 or ref == "" or not sr or sr <= 0 then return { len = len } end
  return { start = (tonumber(ref) or 0) / sr, len = len }
end

---------------------------------------------------------------- add backup takes
--[[
  Adds the backup recording as an extra take to every item (source and edited
  copies alike) that plays a main recording. Pairs main and backup files by
  track name plus overlapping BWF time, and offsets each new take so it plays
  the same moment as the main take. The main take stays active.
]]
function lib.addBackupTakesFromProject(rppPath)
  local text = lib.readFile(rppPath)
  if not text then return false, "Could not read " .. rppPath end
  local projDir = lib.dirOf(rppPath)
  local idx = indexFolder(projDir, 2)

  -- backup files by normalised track name
  local backupByTrack, missing, noBwf = {}, {}, {}
  for _, t in ipairs(lib.parseRppTracks(text)) do
    local key = lib.normaliseName(t.name)
    for _, p in ipairs(t.files) do
      local real = resolveMedia(p, projDir, idx)
      if not real then
        missing[#missing + 1] = p
      else
        local info = fileInfo(real)
        if info and info.start then
          backupByTrack[key] = backupByTrack[key] or {}
          table.insert(backupByTrack[key], { path = real, start = info.start, len = info.len })
        else
          noBwf[#noBwf + 1] = lib.baseName(real)
        end
      end
    end
  end

  -- every main file in scope, with the track it mostly sits on
  local items = lib.scopeItems()
  local mainFiles = {}          -- path -> { votes = {trackKey = n}, entries = {...} }
  for _, it in ipairs(items) do
    local take = reaper.GetTake(it, 0)
    local f = lib.sourceFile(take)
    if f then
      local m = mainFiles[f]
      if not m then m = { votes = {}, entries = {} }; mainFiles[f] = m end
      local _, tn = reaper.GetTrackName(reaper.GetMediaItemTrack(it))
      local k = lib.normaliseName(tn)
      m.votes[k] = (m.votes[k] or 0) + 1
      m.entries[#m.entries + 1] = { item = it, take = take }
    end
  end

  local backupSet = {}
  for _, list in pairs(backupByTrack) do for _, b in ipairs(list) do backupSet[b.path] = true end end

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)

  local paired, added, unpaired, mainNoBwf = 0, 0, {}, {}
  local copyKeys = { "D_PLAYRATE", "D_PITCH", "B_PPITCH", "D_VOL", "D_PAN", "I_CHANMODE", "B_PHASE", "I_PITCHMODE" }

  for f, m in pairs(mainFiles) do
    if not backupSet[f] then
      local trackKey, best = nil, -1
      for k, n in pairs(m.votes) do if n > best then trackKey, best = k, n end end
      local info = fileInfo(f)
      if not info or not info.start then
        mainNoBwf[#mainNoBwf + 1] = lib.baseName(f)
      else
        local choice, overlap = nil, 0
        for _, b in ipairs(backupByTrack[trackKey] or {}) do
          local o = math.min(info.start + info.len, b.start + b.len) - math.max(info.start, b.start)
          if o > overlap then choice, overlap = b, o end
        end
        if not choice then
          unpaired[#unpaired + 1] = lib.baseName(f)
        else
          paired = paired + 1
          local delta = info.start - choice.start
          for _, e in ipairs(m.entries) do
            -- skip items that already carry this backup file
            local has = false
            for t = 0, reaper.CountTakes(e.item) - 1 do
              if lib.sourceFile(reaper.GetTake(e.item, t)) == choice.path then has = true end
            end
            if not has then
              local active = reaper.GetActiveTake(e.item)
              local nt = reaper.AddTakeToMediaItem(e.item)
              reaper.SetMediaItemTake_Source(nt, reaper.PCM_Source_CreateFromFile(choice.path))
              for _, k in ipairs(copyKeys) do
                reaper.SetMediaItemTakeInfo_Value(nt, k, reaper.GetMediaItemTakeInfo_Value(e.take, k))
              end
              local o = reaper.GetMediaItemTakeInfo_Value(e.take, "D_STARTOFFS")
              reaper.SetMediaItemTakeInfo_Value(nt, "D_STARTOFFS", o + delta)
              reaper.GetSetMediaItemTakeInfo_String(nt, "P_NAME", lib.baseName(choice.path), true)
              if active then reaper.SetActiveTake(active) end
              added = added + 1
            end
          end
        end
      end
    end
  end

  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock("Teapot ReaToolkit: add backup takes", -1)

  local lines = { string.format("Main files paired with a backup file: %d\nBackup takes added: %d", paired, added) }
  local function list(title, t)
    if #t > 0 then lines[#lines + 1] = title .. " (" .. #t .. "): " .. table.concat(t, ", ") end
  end
  list("No backup file on the same track and time", unpaired)
  list("Main files without BWF time", mainNoBwf)
  list("Backup files without BWF time", noBwf)
  list("Backup files not found", missing)
  return added > 0, table.concat(lines, "\n")
end

---------------------------------------------------------------- take switching
-- Take settings that follow the edit when switching between main and backup
local TAKE_KEYS = { "D_VOL", "D_PAN", "D_PANLAW", "B_PHASE", "I_CHANMODE", "D_PITCH", "B_PPITCH", "I_PITCHMODE" }
local ENV_BLOCKS = { VOLENV = true, PANENV = true, MUTEENV = true, PITCHENV = true }

-- split an item chunk into lines and find each take's line range
-- (take 0 starts after the item's own settings; later takes start at "TAKE")
local function takeSections(lines)
  local sections, depth, firstTakeLine = {}, 0, nil
  local cur = nil
  for i, l in ipairs(lines) do
    local t = l:match("^%s*(.-)%s*$")
    if depth == 1 and (t == "TAKE" or t:match("^TAKE%s")) then
      if cur then cur.last = i - 1 end
      cur = { first = i + 1 }
      sections[#sections + 1] = cur
    elseif depth == 1 and not cur and (t:match("^NAME%s") or t:match("^VOLPAN%s") or t:match("^<SOURCE")) then
      cur = { first = i }
      sections[#sections + 1] = cur
    end
    if t:sub(1, 1) == "<" then depth = depth + 1
    elseif t == ">" then
      depth = depth - 1
      if depth == 0 and cur then cur.last = i - 1 end
    end
  end
  return sections
end

-- depth-1 blocks inside a section: list of { name, first, last }
local function blocksIn(lines, sec)
  local out, depth, open = {}, 0, nil
  for i = sec.first, sec.last do
    local t = lines[i]:match("^%s*(.-)%s*$")
    if t:sub(1, 1) == "<" then
      if depth == 0 then open = { name = t:match("^<(%S+)"), first = i } end
      depth = depth + 1
    elseif t == ">" then
      depth = depth - 1
      if depth == 0 and open then open.last = i; out[#out + 1] = open; open = nil end
    end
  end
  return out
end

-- copy take volume, pan, phase, channel mode, pitch and take envelopes
-- from one take to another take of the same item
function lib.syncTake(item, fromIdx, toIdx)
  local from, to = reaper.GetTake(item, fromIdx), reaper.GetTake(item, toIdx)
  if not from or not to or from == to then return end
  for _, k in ipairs(TAKE_KEYS) do
    reaper.SetMediaItemTakeInfo_Value(to, k, reaper.GetMediaItemTakeInfo_Value(from, k))
  end

  local ok, chunk = reaper.GetItemStateChunk(item, "", false)
  if not ok then return end
  local lines = {}
  for l in (chunk .. "\n"):gmatch("([^\r\n]*)\r?\n") do lines[#lines + 1] = l end
  local secs = takeSections(lines)
  local sf, st = secs[fromIdx + 1], secs[toIdx + 1]
  if not sf or not st then return end

  local srcEnv, dstEnv, dstSourceEnd = {}, {}, nil
  for _, b in ipairs(blocksIn(lines, sf)) do
    if ENV_BLOCKS[b.name] then
      for i = b.first, b.last do
        local l = lines[i]
        if l:match("^%s*EGUID%s") then l = l:gsub("{.-}", reaper.genGuid("")) end
        srcEnv[#srcEnv + 1] = l
      end
    end
  end
  for _, b in ipairs(blocksIn(lines, st)) do
    if ENV_BLOCKS[b.name] then dstEnv[#dstEnv + 1] = b end
    if b.name == "SOURCE" then dstSourceEnd = b.last end
  end
  if #srcEnv == 0 and #dstEnv == 0 then return end
  if not dstSourceEnd then return end

  local drop = {}
  for _, b in ipairs(dstEnv) do for i = b.first, b.last do drop[i] = true end end
  local out = {}
  for i, l in ipairs(lines) do
    if not drop[i] then out[#out + 1] = l end
    if i == dstSourceEnd then for _, e in ipairs(srcEnv) do out[#out + 1] = e end end
  end
  reaper.SetItemStateChunk(item, table.concat(out, "\n"), false)
end

-- set active take: 0 = main, 1 = backup. Settings of the take you were on
-- (volume, pan, envelopes...) carry over to the take you switch to.
function lib.setActiveTakeIndex(index)
  local items = lib.scopeItems()
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local n = 0
  for _, it in ipairs(items) do
    if reaper.CountTakes(it) > index then
      local cur = math.floor(reaper.GetMediaItemInfo_Value(it, "I_CURTAKE"))
      if cur ~= index then lib.syncTake(it, cur, index) end
      reaper.SetActiveTake(reaper.GetTake(it, index))
      n = n + 1
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(index == 0 and "Teapot ReaToolkit: main takes" or "Teapot ReaToolkit: backup takes", -1)
  return n
end

---------------------------------------------------------------- audio alignment
local SR = 48000
local BLOCK = math.floor(SR * 0.004)
local FINE_LEN = math.floor(SR * 0.25)
local FINE_RANGE = math.floor(SR * 0.010)
local CHUNK = SR

local function readRaw(acc, start, n)
  local out, done = {}, 0
  local buf = reaper.new_array(CHUNK)
  while done < n do
    local m = math.min(CHUNK, n - done)
    buf.clear()
    reaper.GetAudioAccessorSamples(acc, SR, 1, start + done / SR, m, buf)
    local t = buf.table(1, m)
    for i = 1, m do out[done + i] = t[i] end
    done = done + m
  end
  return out
end

local function envelope(acc, start, dur)
  local raw = readRaw(acc, start, math.floor(dur * SR))
  local env = {}
  for b = 0, math.floor(#raw / BLOCK) - 1 do
    local s = 0
    for i = b * BLOCK + 1, b * BLOCK + BLOCK do s = s + math.abs(raw[i]) end
    env[b + 1] = s / BLOCK
  end
  return env
end

local function xcorr(a, b)
  local N, lags = #a, #b - #a
  if lags < 0 or N == 0 then return nil, 0 end
  local ma = 0
  for i = 1, N do ma = ma + a[i] end
  ma = ma / N
  local a2, na = {}, 0
  for i = 1, N do a2[i] = a[i] - ma; na = na + a2[i] * a2[i] end
  if na == 0 then return nil, 0 end
  na = math.sqrt(na)
  local ps, ps2 = { [0] = 0 }, { [0] = 0 }
  for i = 1, #b do ps[i] = ps[i - 1] + b[i]; ps2[i] = ps2[i - 1] + b[i] * b[i] end
  local best, bestScore = nil, -2
  for k = 0, lags do
    local s = 0
    for i = 1, N do s = s + a2[i] * b[i + k] end
    local sb, sb2 = ps[k + N] - ps[k], ps2[k + N] - ps2[k]
    local var = sb2 - sb * sb / N
    if var > 0 then
      local score = s / (na * math.sqrt(var))
      if score > bestScore then best, bestScore = k, score end
    end
  end
  return best, bestScore
end

-- offset (s, item time) of take tb relative to ta; positive = tb late
function lib.measureOffset(item, ta, tb, maxLag, window)
  maxLag, window = maxLag or 3, window or 20
  local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local W = math.min(window, len - 2 * maxLag - 0.1)
  if W < 2 then return nil, 0, "item too short to measure" end
  local w0 = (len - W) / 2
  local accA, accB = reaper.CreateTakeAudioAccessor(ta), reaper.CreateTakeAudioAccessor(tb)

  local envA = envelope(accA, w0, W)
  local envB = envelope(accB, w0 - maxLag, W + 2 * maxLag)
  local k, score = xcorr(envA, envB)
  if not k then
    reaper.DestroyAudioAccessor(accA); reaper.DestroyAudioAccessor(accB)
    return nil, 0, "no usable audio"
  end
  local coarse = k * BLOCK / SR - maxLag

  local span = math.floor(FINE_LEN / BLOCK)
  local bestI, bestE, run = 1, -1, 0
  for i = 1, #envA do
    run = run + envA[i]
    if i > span then run = run - envA[i - span] end
    if i >= span and run > bestE then bestE, bestI = run, i - span + 1 end
  end
  local fStart = w0 + (bestI - 1) * BLOCK / SR
  local rawA = readRaw(accA, fStart, FINE_LEN)
  local rawB = readRaw(accB, fStart + coarse - FINE_RANGE / SR, FINE_LEN + 2 * FINE_RANGE)
  local kf, fineScore = xcorr(rawA, rawB)
  reaper.DestroyAudioAccessor(accA); reaper.DestroyAudioAccessor(accB)
  if not kf then return coarse, score, "coarse only" end
  return coarse + (kf - FINE_RANGE) / SR, fineScore, nil
end

--[[
  Measures the main/backup offset on the longest few file pairs, checks they
  agree, and shifts every backup take (take index >= 1) by that one amount.
  opts: apply (bool), manual_ms (number|nil), pairs (n), tolerance_ms, max_lag, min_conf
]]
function lib.alignBackupTakes(opts)
  opts = opts or {}
  local apply = opts.apply ~= false
  local pairsN = opts.pairs or 5
  local tol = opts.tolerance_ms or tonumber(lib.get("tolerance_ms")) or 0.5
  local maxLag = opts.max_lag or tonumber(lib.get("max_lag")) or 3
  local minConf = opts.min_conf or 0.5

  local groups, order = {}, {}
  for _, it in ipairs(lib.scopeItems()) do
    local n = reaper.CountTakes(it)
    if n > 1 then
      local main = reaper.GetTake(it, 0)
      local mf = lib.sourceFile(main)
      for t = 1, n - 1 do
        local bt = reaper.GetTake(it, t)
        local bf = lib.sourceFile(bt)
        if mf and bf and mf ~= bf then
          local key = mf .. "|" .. bf
          if not groups[key] then
            groups[key] = { main = mf, backup = bf, entries = {} }
            order[#order + 1] = key
          end
          table.insert(groups[key].entries, { item = it, take = bt, main = main })
        end
      end
    end
  end
  if #order == 0 then return false, "No items with backup takes found." end

  local lines, offset = {}, nil
  if opts.manual_ms then
    offset = opts.manual_ms / 1000
    lines[#lines + 1] = string.format("Manual offset: %+.3f ms", opts.manual_ms)
  else
    local refs = {}
    for _, key in ipairs(order) do
      local g = groups[key]
      local ref, refLen = nil, -1
      for _, e in ipairs(g.entries) do
        local len = reaper.GetMediaItemInfo_Value(e.item, "D_LENGTH")
        if len > refLen then ref, refLen = e, len end
      end
      refs[#refs + 1] = { e = ref, len = refLen,
        label = lib.baseName(g.main) .. "  <-  " .. lib.baseName(g.backup) }
    end
    table.sort(refs, function(a, b) return a.len > b.len end)

    local readings = {}
    for i = 1, math.min(pairsN, #refs) do
      local r = refs[i]
      local d, conf, note = lib.measureOffset(r.e.item, r.e.main, r.e.take, maxLag)
      if d and conf >= minConf then
        readings[#readings + 1] = d
        lines[#lines + 1] = string.format("%+10.3f ms  (match %.2f)  %s", d * 1000, conf, r.label)
      else
        lines[#lines + 1] = string.format("   no reading (%s, match %.2f)  %s", note or "weak match", conf or 0, r.label)
      end
    end
    if #readings == 0 then
      return false, "No reliable measurement, nothing changed.\n" .. table.concat(lines, "\n")
    end
    table.sort(readings)
    local spread = (readings[#readings] - readings[1]) * 1000
    offset = readings[math.floor((#readings + 1) / 2)]
    lines[#lines + 1] = string.format("Median %+.3f ms, spread %.3f ms, %d readings", offset * 1000, spread, #readings)
    if spread > tol then
      return false, "Readings disagree by more than " .. tol .. " ms, nothing changed.\n" .. table.concat(lines, "\n")
    end
  end

  local count = 0
  if apply and offset ~= 0 then
    reaper.Undo_BeginBlock()
    reaper.PreventUIRefresh(1)
    for _, key in ipairs(order) do
      for _, e in ipairs(groups[key].entries) do
        local rate = reaper.GetMediaItemTakeInfo_Value(e.take, "D_PLAYRATE")
        local o = reaper.GetMediaItemTakeInfo_Value(e.take, "D_STARTOFFS")
        reaper.SetMediaItemTakeInfo_Value(e.take, "D_STARTOFFS", o + offset * rate)
        count = count + 1
      end
    end
    reaper.PreventUIRefresh(-1)
    reaper.UpdateArrange()
    reaper.Undo_EndBlock(string.format("Teapot ReaToolkit: align backup takes (%+.3f ms)", offset * 1000), -1)
  end
  lines[#lines + 1] = apply and string.format("Shifted %d backup takes by %+.3f ms.", count, offset * 1000)
                             or "Report only, nothing changed."
  return true, table.concat(lines, "\n"), offset
end

---------------------------------------------------------------- toolbar icons
lib.DIR = debug.getinfo(1, "S").source:match("^@?(.*[/\\])")

-- copies the Teapot icons into REAPER's toolbar icon folders; returns file count
function lib.installIcons()
  local res = reaper.GetResourcePath()
  local copied = 0
  for _, sub in ipairs({ "", "150/", "200/" }) do
    local dst = res .. "/Data/toolbar_icons/" .. sub
    reaper.RecursiveCreateDirectory(dst, 0)
    local i = 0
    while true do
      local fn = reaper.EnumerateFiles(lib.DIR .. "icons/" .. sub, i)
      if not fn then break end
      if fn:match("^teapot_rt_.*%.png$") then
        local data = lib.readFile(lib.DIR .. "icons/" .. sub .. fn)
        if data and lib.writeFile(dst .. fn, data) then copied = copied + 1 end
      end
      i = i + 1
    end
  end
  if copied > 0 then lib.set("icons_version", lib.VERSION) end
  return copied
end

---------------------------------------------------------------- native actions
local function actionName(id)
  if reaper.CF_GetCommandText then return reaper.CF_GetCommandText(0, id) or "" end
  local ok, name = pcall(reaper.kbd_getTextFromCmd, id, 0)
  if ok and name then return name end
  ok, name = pcall(reaper.kbd_getTextFromCmd, id, nil)
  return ok and name or ""
end

-- finds a main-section action whose name contains `fragment` (case-insensitive);
-- checks `guess` first, then scans the native ID range
local nativeCache = {}
function lib.findNativeAction(fragment, guess)
  if nativeCache[fragment] then return nativeCache[fragment] end
  local frag = fragment:lower()
  local function hit(id) return actionName(id):lower():find(frag, 1, true) ~= nil end
  local found
  if guess and hit(guess) then found = guess
  else
    for id = 40000, 43999 do
      if hit(id) then found = id; break end
    end
  end
  nativeCache[fragment] = found or guess
  return nativeCache[fragment]
end

-- "show all takes in lanes": inactive takes visible above/below the active one
function lib.takeLanesCommand()
  return lib.findNativeAction("show all takes in lanes", 40435)
end

---------------------------------------------------------------- output
function lib.report(title, text)
  reaper.ShowConsoleMsg("\n== Teapot ReaToolkit: " .. title .. " ==\n" .. text .. "\n")
end

return lib
