-- Social Diary (/sd) remembers who you grouped, traded and camped with. When
-- you've done that with a stranger a few times, this asks if you want to learn
-- their name. It only reads what Social Diary saves, never writes to it, and
-- steps back quietly if the shape isn't what it knows.
local _, ns = ...
local D = {}
ns.Diary = D

-- what counts as time spent with someone; talk nearby doesn't
local COUNTS = { group_join = true, trade = true, duel_series = true, campfire = true, saved_you = true, tried_to_help = true }
-- signs you were still out together, so one long evening stays one time
local STILL = { group_leave = true, party = true }
local APART = 3600                 -- seconds before it's another time

-- One diary for all your characters, or this one's own.
local function book()
  local all, own = rawget(_G, "SocialDiaryDB"), rawget(_G, "SocialDiaryCharDB")
  local b
  if type(all) == "table" and type(all.settings) == "table" and all.settings.shareDiary == true then b = all.shared
  elseif type(own) == "table" then b = own.data end
  local rows = type(b) == "table" and rawget(b, "interactions")
  return type(rows) == "table" and rows or nil
end
function D.Here() return book() ~= nil end

local seen = {}                    -- guid -> { rows, newest, times }: counted again only when there's more
function D.Times(guid)
  local all = book()
  local rows = all and guid and rawget(all, guid)
  if type(rows) ~= "table" or #rows == 0 then return 0 end
  local newest = type(rows[#rows]) == "table" and rows[#rows].time or 0
  local known = seen[guid]
  if known and known.rows == #rows and known.newest == newest then return known.times end
  local me = ns.Ask(UnitGUID, "player")
  local times, last = 0, nil
  for _, row in ipairs(rows) do
    if type(row) == "table" and type(row.time) == "number" and (row.me == nil or row.me == me) then
      if COUNTS[row.type] then
        if not last or row.time - last > APART then times = times + 1 end
        last = math.max(last or 0, row.time)
      elseif STILL[row.type] and last and row.time - last <= APART then
        last = math.max(last, row.time)
      end
    end
  end
  if not known then known = {}; seen[guid] = known end
  known.rows, known.newest, known.times = #rows, newest, times
  return times
end

-- A No is kept: it asks again after that many more times. So is forgetting someone.
function D.NotNow(guid)
  if not D.Here() then return end
  local times = D.Times(guid)
  if times == 0 then return end
  ns.char.asked = type(ns.char.asked) == "table" and ns.char.asked or {}
  ns.char.asked[guid] = times
end

local function inSight(guid)
  for unit, r in pairs(ns.Plates.byUnit) do
    if r.who == "stranger" and ns.Ask(UnitGUID, unit) == guid then return true end
  end
  return false
end

local asked = {}                   -- shown this session: not answering isn't asked again until the next
local function look(unit, guid)
  if asked[guid] then return end
  local times = D.Times(guid)
  local before = type(ns.char.asked) == "table" and tonumber(ns.char.asked[guid]) or 0
  if times - before < ns.db.diaryTimes then return end
  local name = ns.People.FullName(unit)
  if not name then return end
  local race = ns.Ask(UnitRace, unit)
  ns.Popup.Add({ key = "diary" .. guid,
    text = "You know this " .. (type(race) == "string" and race ~= "" and race or "stranger") .. "'s face by now. Want to learn their name?",
    yes = function()
      if not ns.People.Meet(guid, name, "diary") then return end
      ns.People.Record(guid).times = D.Times(guid)
      ns.Print("you've met " .. name .. ".")
    end,
    no = function() D.NotNow(guid) end,
    -- showing: it's about to come up, so they still have to be here
    stale = function(showing)
      if ns.People.Record(guid) or not ns.db.diary then return true end
      if showing then
        if not inSight(guid) then return true end
        asked[guid] = true
      end
      return false
    end })
end
-- A stranger just came into view, or someone from your group is one again.
function D.Seen(unit, guid)
  if ns.db.diary and guid and D.Here() then ns.Try("Social Diary", look, unit, guid) end
end
