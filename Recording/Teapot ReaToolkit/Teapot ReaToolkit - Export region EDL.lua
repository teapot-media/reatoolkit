-- @noindex
--[[
  Export region EDL (BWF source TC).lua

  Exports a CMX 3600-style EDL for the selected region:
    - Uses the current TIME SELECTION if one exists,
      otherwise the REGION under the edit cursor.
    - Takes clips from the FIRST track in the project that contains media.
    - Source IN/OUT (HMSF) = BWF TimeReference of the source file
      + take start offset (+ playrate-adjusted offset into the item).
    - Record IN/OUT = relative to the region start (region begins at 00:00:00:00).
      Project start time offset is ignored.

  Install: Actions > Show action list > New action > Load ReaScript...
  Requires REAPER 6.29+ (for GetMediaFileMetadata). No extensions needed.
  Output: <project folder>/EDL Export/<project> - <region>.edl
  (the folder is created automatically if it doesn't exist).
]]

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local function alert(s)
  reaper.ShowMessageBox(tostring(s), "EDL Export", 0)
end

local fps, is_drop = reaper.TimeMap_curFrameRate(0)
local nominal = math.floor(fps + 0.5) -- 24, 25, 30, 60 ...

-- Non-drop HMSF from absolute seconds
local function tc_ndf(t)
  if t < 0 then t = 0 end
  local total = math.floor(t * fps + 0.5)
  local f = total % nominal
  local s = math.floor(total / nominal)
  local h = math.floor(s / 3600); s = s % 3600
  local m = math.floor(s / 60);   s = s % 60
  return string.format("%02d:%02d:%02d:%02d", h, m, s, f)
end

-- Drop-frame HMSF (29.97 / 59.94)
local function tc_df(t)
  if t < 0 then t = 0 end
  local drop  = nominal / 15                          -- 2 or 4
  local fp10m = math.floor(fps * 600 + 0.5)           -- 17982 @29.97
  local fp1m  = nominal * 60 - drop                   -- 1798  @29.97
  local frame = math.floor(t * fps + 0.5)
  local d = math.floor(frame / fp10m)
  local m = frame % fp10m
  if m > drop then
    frame = frame + (drop * 9 * d) + drop * math.floor((m - drop) / fp1m)
  else
    frame = frame + drop * 9 * d
  end
  local f  = frame % nominal
  local s  = math.floor(frame / nominal)
  local h  = math.floor(s / 3600); s = s % 3600
  local mi = math.floor(s / 60);   s = s % 60
  return string.format("%02d:%02d:%02d;%02d", h, mi, s, f)
end

local tc = is_drop and tc_df or tc_ndf

-- BWF start offset (seconds) + filename for a take's source
local function get_bwf_offset(take)
  local src = reaper.GetMediaItemTake_Source(take)
  -- Unwrap section/reversed sources down to the real file
  while src and reaper.GetMediaSourceParent(src) do
    src = reaper.GetMediaSourceParent(src)
  end
  if not src then return 0, "" end

  local fn = reaper.GetMediaSourceFileName(src, "")
  local sr = reaper.GetMediaSourceSampleRate(src)
  local offset = 0
  local retval, ref = reaper.GetMediaFileMetadata(src, "BWF:TimeReference")
  if retval == 1 and ref ~= "" and sr and sr > 0 then
    offset = (tonumber(ref) or 0) / sr
  end
  return offset, fn
end

---------------------------------------------------------------------
-- 1) Determine the region bounds
---------------------------------------------------------------------
local reg_start, reg_end = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
local reg_name = "Time selection"

if reg_end <= reg_start then
  local cur = reaper.GetCursorPosition()
  local _, region_idx = reaper.GetLastMarkerAndCurRegion(0, cur)
  if region_idx >= 0 then
    local _, _, rpos, rend, rname = reaper.EnumProjectMarkers(region_idx)
    reg_start, reg_end = rpos, rend
    reg_name = (rname ~= "" and rname) or ("Region " .. tostring(region_idx))
  end
end

if reg_end <= reg_start then
  alert("No time selection found, and the edit cursor is not inside a region.")
  return
end

---------------------------------------------------------------------
-- 2) First track with media
---------------------------------------------------------------------
local track
for i = 0, reaper.CountTracks(0) - 1 do
  local tr = reaper.GetTrack(0, i)
  if reaper.CountTrackMediaItems(tr) > 0 then
    track = tr
    break
  end
end

if not track then
  alert("No track with media items found in this project.")
  return
end

---------------------------------------------------------------------
-- 3) Collect clips intersecting the region
---------------------------------------------------------------------
local events = {}

for i = 0, reaper.CountTrackMediaItems(track) - 1 do
  local item = reaper.GetTrackMediaItem(track, i)
  local ipos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local iend = ipos + reaper.GetMediaItemInfo_Value(item, "D_LENGTH")

  if iend > reg_start and ipos < reg_end then
    local take = reaper.GetActiveTake(item)
    if take and not reaper.TakeIsMIDI(take) then
      local soffs = reaper.GetMediaItemTakeInfo_Value(take, "D_STARTOFFS")
      local rate  = reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")
      local bwf, fn = get_bwf_offset(take)

      local clip_in  = math.max(ipos, reg_start)
      local clip_out = math.min(iend, reg_end)

      local src_in  = bwf + soffs + (clip_in - ipos) * rate
      local src_out = src_in + (clip_out - clip_in) * rate

      events[#events + 1] = {
        src_in  = src_in,
        src_out = src_out,
        rec_in  = clip_in  - reg_start,
        rec_out = clip_out - reg_start,
        name    = fn:match("[^/\\]+$") or fn,
      }
    end
  end
end

if #events == 0 then
  alert("The first track with media has no audio items inside the selected region.")
  return
end

table.sort(events, function(a, b) return a.rec_in < b.rec_in end)

---------------------------------------------------------------------
-- 4) Build the EDL text
---------------------------------------------------------------------
local proj_name = reaper.GetProjectName(0, ""):gsub("%.[Rr][Pp][Pp]$", "")
if proj_name == "" then proj_name = "Untitled" end

local lines = {
  string.format("TITLE: %s - %s", proj_name, reg_name),
  "FCM: " .. (is_drop and "DROP FRAME" or "NON-DROP FRAME"),
  "",
}

for i, ev in ipairs(events) do
  lines[#lines + 1] = string.format(
    "%03d  AX       AA/V  C        %s %s %s %s",
    i, tc(ev.src_in), tc(ev.src_out), tc(ev.rec_in), tc(ev.rec_out))
  lines[#lines + 1] = "* FROM CLIP NAME: " .. ev.name
  lines[#lines + 1] = ""
end

---------------------------------------------------------------------
-- 5) Save
---------------------------------------------------------------------
local safe_reg = reg_name:gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", "")
if safe_reg == "" then safe_reg = "region" end
local safe_proj = proj_name:gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", "")
if safe_proj == "" then safe_proj = "Untitled" end

local sep = package.config:sub(1, 1) -- '\\' on Windows, '/' elsewhere

-- Folder containing the .rpp (falls back to media path if project is unsaved)
local _, proj_fn = reaper.EnumProjects(-1, "")
local base_dir
if proj_fn and proj_fn ~= "" then
  base_dir = proj_fn:match("^(.*)[/\\]") or reaper.GetProjectPath("")
else
  base_dir = reaper.GetProjectPath("")
end

local out_dir = base_dir .. sep .. "EDL Export"
reaper.RecursiveCreateDirectory(out_dir, 0)

local out_path = out_dir .. sep .. safe_proj .. " - " .. safe_reg .. ".edl"

local f, err = io.open(out_path, "w")
if not f then
  alert("Could not write file:\n" .. tostring(err))
  return
end
f:write(table.concat(lines, "\n"))
f:close()

alert(string.format("EDL exported (%d event%s):\n%s",
  #events, #events == 1 and "" or "s", out_path))