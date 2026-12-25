-- Reads OneForAll's saved talent plans. Read only: nothing here writes to OneForAll's tables.
-- OneForAllDB.talentPresets[classID] = { [1] = preset, [2] = preset }, each { ranks, entries, order }.
-- OneForAllDB.talentPlans[classID] is the planner's working copy (what its Talent Trees tab shows).
-- Checked with OneForAll 6.8.0.
local _, ns = ...
local Source = {}
ns.Source = Source

local CHANGED = "OneForAll's saved talent presets look different after an update, so the guide can't read them."

local function points(p)
  local n = 0
  for _, r in pairs(p.ranks) do
    if type(r) ~= "number" then return nil end
    n = n + r
  end
  return n
end

local function valid(p)
  if type(p) ~= "table" or type(p.ranks) ~= "table" then return false end
  if p.order ~= nil and type(p.order) ~= "table" then return false end
  if p.entries ~= nil and type(p.entries) ~= "table" then return false end
  return points(p) ~= nil
end

-- The class's presets that have points: { { index = 1, ranks, order, entries, points }, ... }.
-- nil, reason when the saved data has a shape we don't know.
function Source.Presets(classID)
  local db = rawget(_G, "OneForAllDB")
  if type(db) ~= "table" then return {} end
  local all = db.talentPresets
  if all == nil then return {} end
  if type(all) ~= "table" then return nil, CHANGED end
  local list = all[classID]
  if list == nil then return {} end
  if type(list) ~= "table" then return nil, CHANGED end
  local out = {}
  for i, p in ipairs(list) do
    if not valid(p) then return nil, CHANGED end
    local n = points(p)
    if n > 0 then
      out[#out + 1] = { index = i, ranks = p.ranks, order = p.order or {}, entries = p.entries or {}, points = n }
    end
  end
  return out
end

-- The planner's working copy for a class, or nil.
function Source.WorkingCopy(classID)
  local db = rawget(_G, "OneForAllDB")
  local plans = type(db) == "table" and db.talentPlans
  local p = type(plans) == "table" and plans[classID]
  if p == nil then return nil end
  if not valid(p) then return nil, CHANGED end
  return { ranks = p.ranks, order = p.order or {}, entries = p.entries or {}, points = points(p) }
end
