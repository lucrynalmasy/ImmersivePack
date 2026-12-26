-- Who you've met, and who counts as met without asking.
local _, ns = ...
local P = {}
ns.People = P

local function met() return ns.char.met end

-- "First", "Last" for a unit. Forever's second name is a surname.
function P.Names(unit)
  local first, last = ns.Ask(UnitName, unit)
  if type(first) ~= "string" or first == "" then return nil end
  if type(last) ~= "string" or last == "" then
    local a, b = first:match("^(%S+)%s+(.+)$")
    if a then return a, b end
    return first
  end
  return first, last
end
function P.FullName(unit)
  local first, last = P.Names(unit)
  if not first then return nil end
  return last and (first .. " " .. last) or first
end

function P.IsPlayer(unit)
  return ns.Ask(rawget(_G, "UnitIsHumanPlayer") or UnitIsPlayer, unit) == true
end

function P.Record(guid) return guid and met()[guid] or nil end

-- true and why, or false
function P.Knows(guid, unit)
  if not guid then return false end
  if met()[guid] then return true, "met" end
  local db = ns.db
  if guid == ns.Ask(UnitGUID, "player") then return true, "you" end
  if db.group and unit then
    if ns.Ask(UnitInParty, unit) or ns.Ask(UnitInRaid, unit) then return true, "group" end
  end
  if db.group and ns.Ask(rawget(_G, "IsGUIDInGroup"), guid) then return true, "group" end
  if db.guild and ns.Ask(rawget(_G, "IsGuildMember"), guid) then return true, "guild" end
  if db.friends then
    local list = rawget(_G, "C_FriendList")
    if list and ns.Ask(list.IsFriend, guid) then return true, "friend" end
    local bnet = rawget(_G, "C_BattleNet")
    local info = bnet and ns.Ask(bnet.GetAccountInfoByGUID, guid)
    if type(info) == "table" and ns.Plain(info.isFriend) == true then return true, "friend" end
  end
  return false
end

-- What to write over someone you know.
function P.Label(guid, unit)
  local r = met()[guid]
  if r and r.nick then return r.nick end
  local first, last = P.Names(unit)
  if first and r then r.name = last and (first .. " " .. last) or first end
  if first then return (last and ns.db.surname) and (first .. " " .. last) or first end
  if r then return ns.db.surname and r.name or r.name:match("^%S+") end
end

local HOW = { menu = "introduced", said = "said their name", import = "from Acquainted", friend = "introduced", diary = "ran into them" }
P.HOW = HOW

function P.Meet(guid, name, how, nick)
  if type(guid) ~= "string" or guid:sub(1, 7) ~= "Player-" or type(name) ~= "string" or name == "" then return false end
  local r = met()[guid]
  local new = r == nil
  if new then
    r = { how = how, at = time(), where = ns.Ask(rawget(_G, "GetRealZoneText")) }
    met()[guid] = r
  end
  if type(ns.char.asked) == "table" then ns.char.asked[guid] = nil end
  r.name = name
  if nick then
    nick = nick:gsub("|", ""):match("^%s*(.-)%s*$"):sub(1, 40)
    r.nick = nick ~= "" and nick or nil
  end
  ns.Changed()
  return true, new
end
function P.Forget(guid)
  local r = met()[guid]
  if not r then return nil end
  met()[guid] = nil
  ns.Diary.NotNow(guid)          -- or it would ask about them right away
  ns.Changed()
  return r.name
end

function P.List()
  local list = {}
  for guid, r in pairs(met()) do list[#list + 1] = { guid = guid, r = r } end
  table.sort(list, function(a, b)
    if (a.r.at or 0) ~= (b.r.at or 0) then return (a.r.at or 0) > (b.r.at or 0) end
    return a.guid < b.guid
  end)
  return list
end

-- /meet and the menu
function P.MeetUnit(unit, nick)
  if not P.IsPlayer(unit) or ns.Ask(UnitIsUnit, unit, "player") then
    ns.Print("target another player first.")
    return false
  end
  local guid, name = ns.Ask(UnitGUID, unit), P.FullName(unit)
  local ok, new = P.Meet(guid, name, "menu", nick)
  if not ok then ns.Print("the game won't say who that is right now."); return false end
  local r = P.Record(guid)
  ns.Print((new and "you've met " or "you know ") .. name .. (r.nick and (", as " .. r.nick) or "") .. ".")
  return true
end
function P.ForgetUnit(unit)
  local name = P.Forget(ns.Ask(UnitGUID, unit))
  ns.Print(name and ("you've forgotten " .. name .. ".") or "you haven't met them.")
end

function P.InstallMenu()
  local menu = rawget(_G, "Menu")
  if not (menu and menu.ModifyMenu) then return end
  for _, tag in ipairs({ "PLAYER", "PARTY", "RAID_PLAYER" }) do
    ns.Try("the right-click menu", menu.ModifyMenu, "MENU_UNIT_" .. tag, function(_, root, context)
      if not ns.active then return end
      local unit = context and context.unit
      if type(unit) ~= "string" or not P.IsPlayer(unit) or ns.Ask(UnitIsUnit, unit, "player") then return end
      -- Who it is gets fixed now: the target can change while the menu is up.
      local guid, name = ns.Ask(UnitGUID, unit), P.FullName(unit)
      if not guid or not name then return end
      root:CreateDivider()
      if P.Record(guid) then
        root:CreateButton("Forget", function()
          if P.Forget(guid) then ns.Print("you've forgotten " .. name .. ".") end
        end)
      else
        root:CreateButton("Meet", function()
          if P.Meet(guid, name, "menu") then ns.Print("you've met " .. name .. ".") end
        end)
      end
    end)
  end
end

-- People met in Acquainted on this character. Reads its saved list only.
function P.Import()
  local other = rawget(_G, "AcquaintedDB")
  local known = type(other) == "table" and other.known
  if type(known) ~= "table" then return 0 end
  local count = 0
  for guid, r in pairs(known) do
    if type(guid) == "string" and type(r) == "table" and type(r.name) == "string" and not met()[guid] then
      if P.Meet(guid, r.name, "import", type(r.nickname) == "string" and r.nickname or nil) then count = count + 1 end
    end
  end
  return count
end
