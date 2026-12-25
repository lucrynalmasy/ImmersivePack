-- Item facts for a row: id, name, quality, icon, and item level for gear only.
local _, ns = ...
local I = {}
ns.Item = I

local CI = rawget(_G, "C_Item") or {}

function I.ID(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

function I.NameFromLink(link)
  if type(link) ~= "string" then return nil end
  return link:match("%[(.-)%]")
end

-- Forever's links carry quality as |cnIQ2: ; older ones as a hex color.
local HEX = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5, e6cc80 = 6 }
function I.QualityFromLink(link)
  if type(link) ~= "string" then return nil end
  local q = link:match("|cnIQ(%d+):")
  if q then return tonumber(q) end
  local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
  if hex then return HEX[hex:lower()] end
end

local function info(x)
  local f = CI.GetItemInfo or rawget(_G, "GetItemInfo")
  return ns.Call(f, x)
end
local function instant(x)
  local f = CI.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
  return ns.Call(f, x)
end

function I.Quality(id, link)
  local q = ns.Call(CI.GetItemQualityByID, id or link)
  if type(q) == "number" then return q end
  local _, _, q2 = info(link or id)
  if type(q2) == "number" then return q2 end
  return I.QualityFromLink(link)
end

function I.Icon(id, link)
  local tex = ns.Call(CI.GetItemIconByID, id)
  if tex then return tex end
  local _, _, _, _, icon = instant(link or id)
  if icon then return icon end
  return ns.Call(rawget(_G, "GetItemIcon"), id)
end

-- Gear is anything worn: armor and weapons. Bags, ammo, ore, cloth, potions
-- and so on are not, so they never get an item level on the icon.
local NOT_GEAR = { [""] = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true,
  INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true, INVTYPE_TABARD = true, INVTYPE_BODY = true }
function I.IsGear(id, link)
  local _, _, _, equipLoc = instant(link or id)
  if type(equipLoc) ~= "string" then
    local f = CI.IsEquippableItem or rawget(_G, "IsEquippableItem")
    return ns.Call(f, link or id) and true or false
  end
  return not NOT_GEAR[equipLoc]
end

function I.Level(id, link)
  if not I.IsGear(id, link) then return nil end
  local lvl = ns.Call(CI.GetDetailedItemLevelInfo, link or id)
  if type(lvl) ~= "number" or lvl <= 0 then
    local _, _, _, l = info(link or id)
    lvl = l
  end
  if type(lvl) == "number" and lvl > 0 then return math.floor(lvl + 0.5) end
end

---------------------------------------------------------------------------
-- The green arrow: a higher item level than what you're wearing in that spot.
-- Only for gear you can put on now. Anything the game won't say (a sealed
-- slot, an item level it hasn't got) means no arrow, never a guess.
---------------------------------------------------------------------------
local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
-- heaviest armor per class (1 cloth, 2 leather, 3 mail, 4 plate), before and from level 40
local ARMOR = { MAGE = { 1, 1 }, PRIEST = { 1, 1 }, WARLOCK = { 1, 1 }, ROGUE = { 2, 2 }, DRUID = { 2, 2 },
  HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, WARRIOR = { 3, 4 }, PALADIN = { 3, 4 } }
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local function canWear(id, link, loc)
  local level = ns.Call(rawget(_G, "UnitLevel"), "player")
  local _, _, _, _, need = info(link or id)
  if type(level) ~= "number" or type(need) ~= "number" or need > level then return false end
  local PI = rawget(_G, "C_PlayerInfo")
  local can = ns.Call(PI and PI.CanUseItem, id)
  if can == false then return false end
  local _, _, _, _, _, class, sub = instant(link or id)
  if class == 4 then
    local _, me = ns.Call(rawget(_G, "UnitClass"), "player")
    if sub == 6 then return SHIELD[me or ""] or false end
    local most = ARMOR[me or ""]
    if loc ~= "INVTYPE_CLOAK" and type(sub) == "number" and sub >= 1 and sub <= 4 then
      return most ~= nil and sub <= most[level >= 40 and 2 or 1]
    end
    return true
  end
  return can == true   -- weapons: only when the game says you have the skill
end

-- The item level it beats (0 = nothing worn there), or nil for no arrow.
function I.Beats(id, link, ilvl)
  if not ilvl then return nil end
  local _, _, _, loc = instant(link or id)
  local slots = type(loc) == "string" and SLOTS[loc]
  if not slots or not canWear(id, link, loc) then return nil end
  local low
  for _, slot in ipairs(slots) do
    local ok, worn = pcall(GetInventoryItemID, "player", slot)
    if not ok or ns.Secret(worn) then return nil end
    local lvl
    if worn == nil then
      if slot >= 16 then return nil end   -- an empty hand can mean a two-hander
      lvl = 0
    else
      local l = ns.Call(rawget(_G, "GetInventoryItemLink"), "player", slot)
      lvl = l and I.Level(worn, l)
      if not lvl then return nil end
    end
    if not low or lvl < low then low = lvl end
  end
  if low and ilvl > low then return low end
end

-- Everything a row needs. done = false when the client hasn't got the item's
-- info yet (GET_ITEM_INFO_RECEIVED fills it in later).
function I.Describe(id, link)
  local name, l2 = info(link or id)
  if type(l2) == "string" and not link then link = l2 end
  local d = {
    id = id,
    link = link or (id and ("item:" .. id)),
    name = (type(name) == "string" and name) or I.NameFromLink(link) or (id and ("Item " .. id)) or "?",
    quality = I.Quality(id, link) or 1,
    icon = I.Icon(id, link),
    ilvl = I.Level(id, link),
    done = type(name) == "string",
  }
  d.beats = d.done and I.Beats(id, d.link, d.ilvl) or nil
  return d
end

function I.QualityColor(q)
  local c = rawget(_G, "ITEM_QUALITY_COLORS")
  c = c and c[q or 1]
  if c and c.r then return c.r, c.g, c.b end
  local fallback = { [0] = { .62, .62, .62 }, { 1, 1, 1 }, { .12, 1, 0 }, { 0, .44, .87 }, { .64, .21, .93 }, { 1, .5, 0 }, { .9, .8, .5 } }
  local t = fallback[q or 1] or fallback[1]
  return t[1], t[2], t[3]
end
