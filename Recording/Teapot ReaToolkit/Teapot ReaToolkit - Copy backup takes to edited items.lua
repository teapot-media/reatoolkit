-- @noindex
-- Older workflow: copies backup takes from merged source items to edited copies.
--[[
  Copy backup takes to edited items
  ReaScript (Lua) for REAPER

  Use after "Merge backup tracks into takes".

  For every single-take item (selected items, or every item in the project
  if nothing is selected), the script looks for a multi-take item elsewhere
  that plays the same source file. It then adds that item's other takes to
  the single-take item, with start offsets worked out so each new take plays
  the same moment of the performance as the existing take.

  The existing take stays active, so nothing you hear changes until you
  switch takes. Everything is one undo step.
]]

local proj = 0

local function sourceFile(take)
  if not take or reaper.TakeIsMIDI(take) then return nil end
  local src = reaper.GetMediaItemTake_Source(take)
  if not src then return nil end
  local parent = reaper.GetMediaSourceParent(src)   -- section/reversed sources
  if parent then src = parent end
  local f = reaper.GetMediaSourceFileName(src)
  if f == "" then return nil end
  return f
end

local function tv(take, key) return reaper.GetMediaItemTakeInfo_Value(take, key) end

-- 1. Index every take of every multi-take item by its source file
local index = {}   -- file -> list of { offs, rate, srcStart, srcEnd, item }
local items = {}
for i = 0, reaper.CountMediaItems(proj) - 1 do
  local it = reaper.GetMediaItem(proj, i)
  items[#items + 1] = it
  local n = reaper.CountTakes(it)
  if n > 1 then
    local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
    for t = 0, n - 1 do
      local take = reaper.GetTake(it, t)
      local f = sourceFile(take)
      if f then
        local offs, rate = tv(take, "D_STARTOFFS"), tv(take, "D_PLAYRATE")
        index[f] = index[f] or {}
        table.insert(index[f], {
          offs = offs, rate = rate,
          srcStart = offs, srcEnd = offs + len * rate,
          item = it, takeIdx = t,
        })
      end
    end
  end
end

-- 2. Decide which items to process
local targets = {}
local nSel = reaper.CountSelectedMediaItems(proj)
if nSel > 0 then
  for i = 0, nSel - 1 do targets[#targets + 1] = reaper.GetSelectedMediaItem(proj, i) end
else
  targets = items
end

-- pick the multi-take item whose source range best covers the target's range
local function bestMatch(list, a, b)
  local best, bestOverlap = nil, -math.huge
  for _, e in ipairs(list) do
    local overlap = math.min(b, e.srcEnd) - math.max(a, e.srcStart)
    if overlap > bestOverlap then best, bestOverlap = e, overlap end
  end
  return best, bestOverlap >= (b - a) - 1e-6
end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

local updated, takesAdded, partial, noMatch = 0, 0, 0, 0
local copyKeys = { "D_PLAYRATE", "D_PITCH", "B_PPITCH", "D_VOL", "D_PAN",
                   "I_CHANMODE", "B_PHASE", "I_PITCHMODE" }

for _, it in ipairs(targets) do
  if reaper.CountTakes(it) == 1 then
    local take = reaper.GetTake(it, 0)
    local f = sourceFile(take)
    local list = f and index[f]
    if list then
      local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
      local offs, rate = tv(take, "D_STARTOFFS"), tv(take, "D_PLAYRATE")
      local match, full = bestMatch(list, offs, offs + len * rate)
      if not full then partial = partial + 1 end

      local srcItem = match.item
      local added = 0
      for t = 0, reaper.CountTakes(srcItem) - 1 do
        if t ~= match.takeIdx then
          local other = reaper.GetTake(srcItem, t)
          local otherFile = sourceFile(other)
          if otherFile then
            local newTake = reaper.AddTakeToMediaItem(it)
            local src = reaper.PCM_Source_CreateFromFile(otherFile)
            reaper.SetMediaItemTake_Source(newTake, src)
            -- same moment in the performance: shift by the difference
            -- between the two takes' offsets in the merged source item
            local newOffs = offs + (tv(other, "D_STARTOFFS") - match.offs)
            reaper.SetMediaItemTakeInfo_Value(newTake, "D_STARTOFFS", newOffs)
            for _, k in ipairs(copyKeys) do
              reaper.SetMediaItemTakeInfo_Value(newTake, k, tv(take, k))
            end
            local _, nm = reaper.GetSetMediaItemTakeInfo_String(other, "P_NAME", "", false)
            reaper.GetSetMediaItemTakeInfo_String(newTake, "P_NAME", nm, true)
            added = added + 1
          end
        end
      end

      reaper.SetActiveTake(take)        -- keep the original take playing
      if added > 0 then
        updated = updated + 1
        takesAdded = takesAdded + added
      end
    else
      noMatch = noMatch + 1
    end
  end
end

reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
reaper.Undo_EndBlock("Copy backup takes to edited items", -1)

reaper.ShowConsoleMsg(string.format(
  "Items updated: %d\nTakes added: %d\n" ..
  "Items where the backup does not cover the whole item (check these): %d\n" ..
  "Single-take items with no merged source found: %d\n",
  updated, takesAdded, partial, noMatch))
