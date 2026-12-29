-- The game settings this needs. Yours are written down first and put back when
-- you log out, turn the addon off or walk into an instance, where addons can't
-- touch friendly nameplates.
local _, ns = ...
local G = {}
ns.Game = G

-- first name that exists on this client, what it has to be, and what it is
G.NEEDS = {
  { { "nameplateShowFriendlyPlayers", "nameplateShowFriends" }, "1", "friendly player nameplates", vital = true },
  { { "nameplateShowAll" }, "1", "always show nameplates", vital = true },
  { { "nameplateShowOnlyNameForFriendlyPlayerUnits", "nameplateShowOnlyNames" }, "0", "names without bars", threat = true },
  { { "UnitNameFriendlyPlayerName" }, "0", "the game's own player names" },
  { { "nameplateShowFriendlyNPCs", "nameplateShowFriendlyNpcs" }, "0", "friendly NPC nameplates", npc = true },
}

local function get(key) return ns.Ask(C_CVar.GetCVar, key) end
local function put(key, value)
  G.writing = true
  local ok, r = ns.Try("the setting " .. key, C_CVar.SetCVar, key, value)
  G.writing = nil
  if ok and r == false then ns.Report("the setting " .. key, "the game would not change it") end
  return ok and r ~= false
end
function G.Key(need)
  for _, key in ipairs(need[1]) do if get(key) ~= nil then return key end end
end
local function wanted(need)
  if need.npc and ns.db.npcPlates then return false end
  if need.threat and ns.Loaded("BlizzThreatPlates-Forever") then return false end   -- it runs that one itself
  return true
end

-- true when done, false when it has to wait for combat to end
function G.Apply()
  if InCombatLockdown() then G.waiting = "apply"; return false end
  G.waiting = nil
  local mine = ns.db.game
  for _, need in ipairs(G.NEEDS) do
    local key = G.Key(need)
    if key then
      if wanted(need) then
        if mine[key] == nil then mine[key] = get(key) end
        if get(key) ~= need[2] then put(key, need[2]) end
      elseif mine[key] ~= nil then
        if put(key, mine[key]) then mine[key] = nil end
      end
    end
  end
  return true
end
function G.Restore()
  if InCombatLockdown() then G.waiting = "restore"; return false end
  G.waiting = nil
  local mine = ns.db.game
  for key, value in pairs(mine) do
    if get(key) == value or put(key, value) then mine[key] = nil end
  end
  return true
end
function G.AfterCombat()
  if G.waiting == "apply" then G.Apply() elseif G.waiting == "restore" then G.Restore() end
end

-- You changed one yourself: that's yours now. Say it once if names need it.
function G.Changed(key, value)
  key, value = ns.Plain(key), ns.Plain(value)
  if G.writing or not ns.active or type(key) ~= "string" then return end
  for _, need in ipairs(G.NEEDS) do
    local mine = G.Key(need)
    if mine and mine:lower() == key:lower() then
      value = value ~= nil and tostring(value) or get(mine)
      -- what gets put back at logout is what you just picked
      if value ~= need[2] and ns.db.game[mine] ~= nil then ns.db.game[mine] = value end
      if value ~= need[2] and need.vital and not G.said then
        G.said = true
        ns.Print("nobody's name can show with " .. need[3] .. " off. /inames fix turns it back on.")
      end
      return
    end
  end
end

function G.Lines()
  local out = {}
  for _, need in ipairs(G.NEEDS) do
    local key = G.Key(need)
    local v = key and get(key)
    local state = not key and "not on this client" or not wanted(need) and v .. " (left alone)"
      or v == need[2] and v .. " (good)" or tostring(v) .. " (should be " .. need[2] .. ")"
    out[#out + 1] = need[3] .. ": " .. state
  end
  return out
end
