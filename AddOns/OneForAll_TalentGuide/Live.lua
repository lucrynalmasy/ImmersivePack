-- What the character has actually spent, read from the game's talent API (Forever uses the trait system).
local _, ns = ...
local Live = {}
ns.Live = Live

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
end

function Live.Ready()
  return C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
    and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and true or false
end

function Live.ConfigID()
  if not Live.Ready() then return nil end
  return call(C_ClassTalents.GetActiveConfigID)
end

-- every node of the character's talent trees, and the tree IDs
function Live.Nodes(configID)
  local ci = call(C_Traits.GetConfigInfo, configID)
  if type(ci) ~= "table" or type(ci.treeIDs) ~= "table" then return nil end
  local out = {}
  for _, t in ipairs(ci.treeIDs) do
    local nodes = call(C_Traits.GetTreeNodes, t)
    if type(nodes) == "table" then for _, n in ipairs(nodes) do out[#out + 1] = n end end
  end
  return out, ci.treeIDs
end

-- { [nodeID] = points bought }, total, { [nodeID] = true } for every node,
-- { [nodeID] = entryID } for choice talents with points in them (which side was taken)
function Live.Spent(configID)
  local nodes = Live.Nodes(configID)
  if not nodes then return nil end
  local spent, total, set, chosen = {}, 0, {}, {}
  for _, id in ipairs(nodes) do
    set[id] = true
    local ni = call(C_Traits.GetNodeInfo, configID, id)
    if type(ni) == "table" then
      local r = ni.ranksPurchased or ni.currentRank or 0
      if type(r) == "number" and r > 0 then
        spent[id] = r; total = total + r
        if type(ni.entryIDs) == "table" and #ni.entryIDs > 1 then
          local a = ni.activeEntry
          local e = type(a) == "table" and a.entryID or (type(a) == "number" and a) or nil
          if e then chosen[id] = e end
        end
      end
    end
  end
  return spent, total, set, chosen
end

-- Unspent points: the game's count when it has one, else Forever's rule (one point a level from 10 to 60).
function Live.Unspent(configID, total)
  local lvl = (UnitLevel and UnitLevel("player")) or 1
  local byLevel = math.max(0, math.min(lvl, 60) - 9 - (total or 0))
  if C_Traits and C_Traits.GetTreeCurrencyInfo then
    local _, trees = Live.Nodes(configID)
    if trees and trees[1] then
      local info = call(C_Traits.GetTreeCurrencyInfo, configID, trees[1], false)
      if type(info) == "table" and type(info[1]) == "table" and type(info[1].quantity) == "number" then
        return math.max(0, info[1].quantity)
      end
    end
  end
  if UnitCharacterPoints then
    local n = call(UnitCharacterPoints, "player")
    if type(n) == "number" then return math.max(0, n) end
  end
  return byLevel
end

-- The entry IDs of a node (more than one for a choice talent), its max points, and whether the player can see it.
function Live.Entries(configID, nodeID)
  local ni = call(C_Traits.GetNodeInfo, configID, nodeID)
  if type(ni) == "table" and type(ni.entryIDs) == "table" then
    return ni.entryIDs, type(ni.maxRanks) == "number" and ni.maxRanks > 0 and ni.maxRanks or nil, ni.isVisible ~= false
  end
  return {}, nil, false
end

local names = {}
-- The talent's name, for the popup and chat lines. Cached per choice, so the two
-- sides of a choice talent keep their own names.
function Live.NodeName(configID, nodeID, entryID)
  local key = tostring(nodeID) .. ":" .. tostring(entryID or "")
  if names[key] then return names[key] end
  local ni = call(C_Traits.GetNodeInfo, configID, nodeID)
  if type(ni) == "table" then
    local e = entryID
    if not e and ni.activeEntry then e = type(ni.activeEntry) == "table" and ni.activeEntry.entryID or ni.activeEntry end
    if not e and type(ni.entryIDs) == "table" then e = ni.entryIDs[1] end
    local ei = e and C_Traits.GetEntryInfo and call(C_Traits.GetEntryInfo, configID, e)
    local di = type(ei) == "table" and ei.definitionID and C_Traits.GetDefinitionInfo and call(C_Traits.GetDefinitionInfo, ei.definitionID)
    if type(di) == "table" then
      local name = di.overrideName
      local sid = di.spellID or di.overriddenSpellID
      if not name and sid then
        name = (C_Spell and C_Spell.GetSpellName and call(C_Spell.GetSpellName, sid)) or (GetSpellInfo and call(GetSpellInfo, sid))
      end
      if name and name ~= "" then names[key] = name; return name end
    end
  end
  return "a talent"
end
