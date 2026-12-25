-- Someone tells you their name and you know it. Only the speaker's own name
-- counts, and only when it reads like an introduction, so a man called Will
-- asking "will you help me" stays a stranger.
local _, ns = ...
local H = {}
ns.Hearing = H

local LEADS = {
  "i'm", "im", "i am", "name's", "names", "name is", "name be", "name", "call me", "calls me", "called", "known as",
  "this is", "it's", "the name's", "i be", "i go by", "ich bin", "me llamo", "soy", "je suis", "je m'appelle",
}
local function clean(text)
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("\226\128\153", "'")
  return text
end
-- letters (plain or accented) right beside a match mean it's part of a word
local function wordAt(text, a, b)
  local before, after = text:sub(a - 1, a - 1), text:sub(b + 1, b + 1)
  return not (a > 1 and before:match("[%w\128-\255]")) and not after:match("[%w\128-\255]")
end

function H.IsIntroduction(text, first, last)
  if #first < 2 then return false end
  text = clean(text)
  local low, name = text:lower(), first:lower()
  local full = last and (name .. " " .. last:lower())
  -- the message is just the name
  local bare = low:gsub("[%.,!%?%*\"~%-]", ""):match("^%s*(.-)%s*$")
  if bare == name or bare == full then return true end
  -- first and last name together
  if full then
    local a, b = low:find(full, 1, true)
    if a and wordAt(low, a, b) then return true end
  end
  local from = 1
  while true do
    local a, b = low:find(name, from, true)
    if not a then return false end
    if wordAt(low, a, b) then
      -- "I'm Malakor", "name's Malakor", "they call me Malakor"
      local lead = low:sub(1, a - 1):gsub("[%s,:%.]+$", "")
      for _, l in ipairs(LEADS) do
        if lead:sub(-#l) == l and wordAt(lead, #lead - #l + 1, #lead) then return true end
      end
      -- "Malakor, at your service." "Malakor here."
      local exact = text:sub(a, b) == first
      local rest = text:sub(b + 1)
      if exact and text:sub(1, a - 1):match("^[%s\"%*]*$")
        and (rest:match("^%s*[,%.!]") or rest:lower():match("^%s+here%f[%W]")) then return true end
    end
    from = b + 1
  end
end

---------------------------------------------------------------------------
-- Right after you introduce yourself (or ask someone's name) people answer in
-- any old way: "hey, Malakor", "nice to meet you, Malakor". For a while their
-- own name anywhere in the line is enough. Names that are also plain words
-- still need a capital and can't just be starting a sentence.
---------------------------------------------------------------------------
H.WINDOW = 90        -- seconds
local openUntil = 0
function H.Open() openUntil = GetTime() + H.WINDOW end
function H.IsOpen() return GetTime() < openUntil end

local WORDS = {}
for w in ([[will hope may grace mark bill rob drew chase hunter rose dawn faith joy art ray gale storm ash rain raven wolf bear hawk fox stone
  red gray grey rusty sandy dusty lucky angel star sky river brook glen heath cliff dale reed clay flint chance ace duke king prince earl baron
  hunter mage priest rogue warrior druid shaman warlock paladin dusk blade shade ember willow ivy lily daisy violet hazel june april august summer
  autumn winter frost don pat sue gene dean guy miles rich frank ernest major max victor pearl ruby jade amber crystal misty stormy shadow ghost
  spirit moon sun night day light dark silver gold iron copper steel arrow archer smith baker cook tank heal healer bank]]):gmatch("%a+") do WORDS[w] = true end

function H.SaysOwnName(text, first, last)
  if #first < 2 then return false end
  text = clean(text)
  local low, name = text:lower(), first:lower()
  local from = 1
  while true do
    local a, b = low:find(name, from, true)
    if not a then return false end
    if wordAt(low, a, b) then
      if not WORDS[name] then return true end
      local starts = text:sub(1, a - 1):match("^[%s\"%*]*$") or text:sub(1, a - 1):match("[%.!%?][%s\"]*$")
      local ends = text:sub(b + 1):match("^[%s\"%*]*$") or text:sub(b + 1):match("^%s*[,%.!]")
      if text:sub(a, b) == first and (not starts or ends) then return true end
    end
    from = b + 1
  end
end

---------------------------------------------------------------------------
-- A stranger's own name taken out of something they wrote: "Malakor leans on
-- the bar" is "The stranger leans on the bar". names: any names they go by.
---------------------------------------------------------------------------
local SMALL = {}
for w in ("the of von van de der la le and sir lady lord dame master mistress captain brother sister father mother"):gmatch("%a+") do SMALL[w] = true end
local function startsHere(before)
  return before:match("^[%s\"%*%(]*$") or before:match("[%.!%?][%s\"%*]*$") or before:match("\n[%s\"%*]*$")
end
local function hide(text, name)
  local low, find, from, out = text:lower(), name:lower(), 1, {}
  while true do
    local a, b = low:find(find, from, true)
    if not a then break end
    local found = text:sub(a, b)
    -- a capital is needed: "a sunny day" stays when her name is Sunny
    local named = found == name or found == found:upper()
    if (find == "will" or find == "may") and low:match("^ be%f[%W]", b + 1) then named = false end
    if named and wordAt(text, a, b) then
      out[#out + 1] = text:sub(from, a - 1) .. (startsHere(text:sub(1, a - 1)) and "The stranger" or "the stranger")
    else out[#out + 1] = text:sub(from, b) end
    from = b + 1
  end
  return table.concat(out) .. text:sub(from)
end
function H.WithoutName(text, names)
  local list, seen = {}, {}
  local function add(name)
    if #name > 1 and not seen[name] and not SMALL[name:lower()] then seen[name] = true; list[#list + 1] = name end
  end
  for _, name in ipairs(names) do
    name = clean(name):match("^%s*(.-)%s*$")
    add(name)
    for word in name:gmatch("[%w\128-\255'%-]+") do
      if word:match("^[%u\194-\244]") then add(word) end
    end
  end
  -- whole names before their parts
  table.sort(list, function(a, b) if #a ~= #b then return #a > #b end return a < b end)
  for _, name in ipairs(list) do text = hide(text, name) end
  return text
end

local ASKING = { "your name", "who are you", "who might you be", "call you", "didn't catch your", "didnt catch your" }
local function youSaid(text, isEmote)
  local low = clean(text):lower()
  if isEmote then
    if low:find("introduce yourself", 1, true) then H.Open() end
    return
  end
  for _, ask in ipairs(ASKING) do if low:find(ask, 1, true) then H.Open(); return end end
  local first, last = ns.People.Names("player")
  if first and (H.IsIntroduction(text, first, last) or H.SaysOwnName(text, first, last) or H.RPName(text, first, last)) then H.Open() end
end

---------------------------------------------------------------------------
-- "Call me Red": a name they go by that isn't the one the game knows. Only
-- after words that can't mean anything else, and only with a capital, so
-- "call me later" and "I'm Tired" are nothing.
---------------------------------------------------------------------------
local RP_LEADS = { "call me", "calls me", "name's", "name is", "go by", "known as", "i'm called", "i am called" }
local NOT_NAMES = { I = true, If = true, When = true, Not = true, No = true, On = true, In = true, At = true, Maybe = true, Later = true, Crazy = true }
function H.RPName(text, first, last)
  text = clean(text)
  if text == text:upper() then return nil end
  local low = text:lower()
  for _, lead in ipairs(RP_LEADS) do
    local from = 1
    while true do
      local a, b = low:find(lead, from, true)
      if not a then break end
      if wordAt(low, a, b) then
        local rest = text:sub(b + 1):gsub("^[%s,:%.\"]+", "")
        local words = {}
        for gap, word in rest:gmatch("(%s*)([%a\128-\255'%-]+)") do
          local joins = (word == "the" or word == "of" or word == "von" or word == "de")
          if #words == 0 and gap ~= "" then break end
          if not (word:match("^[%u\194-\244]") or (joins and #words > 0)) or #words >= 4 then break end
          words[#words + 1] = word
          -- a comma or full stop ends the name
          local at = rest:find(word, 1, true)
          if rest:sub(at + #word, at + #word):match("[^%s]") then break end
        end
        while words[#words] and words[#words]:match("^%l") do words[#words] = nil end
        local one = words[1]
        local name = table.concat(words, " ")
        local real = first:lower()
        if one and #one > 1 and not NOT_NAMES[one] and name:lower() ~= real and one:lower() ~= real
          and not (last and name:lower() == last:lower()) and #name <= 40 then return name end
      end
      from = b + 1
    end
  end
end

---------------------------------------------------------------------------
-- "This is my friend Kira." Someone you know names someone standing near you.
-- people: { { first =, last =, ... } } strangers in sight. Gives back the ones
-- introduced. A few plain words may sit between ("my old friend"), and
-- "Kira and Ana" is both.
---------------------------------------------------------------------------
local FRIEND_LEADS = {
  "this is", "this here is", "this be", "meet", "her name is", "her name's", "his name is", "his name's", "their name is", "their name's",
  "introduce you to", "introduce to you", "introduce", "say hello to", "say hi to", "she's called", "he's called", "that's", "that is",
}
local FILLER = {}
for w in ([[my our the a an and also good old dear new best fellow brave young friend friends companion companions brother sister cousin
  mate guildmate guildmates partner wife husband apprentice mentor captain master mistress lady lord sir here both to everyone]]):gmatch("%a+") do FILLER[w] = true end
function H.Introduced(text, people)
  local low = clean(text):lower()
  local out, done = {}, {}
  for _, lead in ipairs(FRIEND_LEADS) do
    local from = 1
    while true do
      local a, b = low:find(lead, from, true)
      if not a then break end
      if wordAt(low, a, b) then
        local rest = low:sub(b + 1):match("^[^%.!%?]*")
        local skip = nil
        for raw in rest:gmatch("[%a\128-\255'%-]+") do
          local word = raw:gsub("'s?$", "")
          local hit
          for _, p in ipairs(people) do if p.first and p.first:lower() == word then hit = p; break end end
          if hit then
            if not done[hit] then done[hit] = true; out[#out + 1] = hit end
            skip = hit.last and hit.last:lower()
          elseif word ~= skip and not FILLER[word] then break end
        end
      end
      from = b + 1
    end
  end
  return out
end

local function speaker(sender)
  sender = sender:gsub("%-[^%s%-]+$", function(realm) return realm:match("^%-%u") and "" or realm end)
  local first, last = sender:match("^(%S+)%s+(.+)$")
  return first or sender, last
end

local function strangers(but)
  local out = {}
  for unit, r in pairs(ns.Plates.byUnit) do
    if r.who == "stranger" then
      local guid = ns.Ask(UnitGUID, unit)
      local first, last = ns.People.Names(unit)
      if guid and first and guid ~= but then out[#out + 1] = { guid = guid, first = first, last = last } end
    end
  end
  table.sort(out, function(x, y) return x.guid < y.guid end)
  return out
end

-- What came of one thing said. told: they said their own name.
local function learn(guid, unit, first, last, told, text)
  local P, db = ns.People, ns.db
  local name = last and (first .. " " .. last) or first
  local record = P.Record(guid)
  local known = record ~= nil or P.Knows(guid, unit)
  local nick = db.rpNames and text and H.RPName(text, first, last)
  if nick and record and record.nick == nick then nick = nil end

  if told and db.hear and not record and not db.askFirst then
    if P.Meet(guid, name, "said") then ns.Print("you've met " .. name .. ".") end
    known = true
  end
  if nick then
    -- a stranger's real name isn't given away by the question
    local who = (known or told) and (P.Label(guid, unit) or name) or ns.Tooltip.Text(unit)
    ns.Popup.Add({ key = "nick" .. guid .. nick, text = who .. " goes by " .. nick .. ". Remember them as " .. nick .. "?",
      yes = function() if P.Meet(guid, name, "said", nick) then ns.Print("you know them as " .. nick .. " now.") end end,
      stale = function() local r = P.Record(guid); return r ~= nil and r.nick == nick end })
  elseif told and db.hear and db.askFirst and not record then
    ns.Popup.Add({ key = "name" .. guid, text = name .. " told you their name. Remember them?",
      yes = function() if P.Meet(guid, name, "said") then ns.Print("you've met " .. name .. ".") end end,
      stale = function() return P.Record(guid) ~= nil end })
  end
  if text and known and db.friendIntros then
    for _, p in ipairs(H.Introduced(text, strangers(guid))) do
      local full = p.last and (p.first .. " " .. p.last) or p.first
      local by = P.Label(guid, unit) or name
      ns.Popup.Add({ key = "friend" .. p.guid, text = by .. " introduced " .. full .. ". Remember them?",
        yes = function()
          if P.Meet(p.guid, full, "friend") then
            local r = P.Record(p.guid)
            if r.how == "friend" then r.by = by end
            ns.Print("you've met " .. full .. ".")
          end
        end,
        stale = function() return P.Record(p.guid) ~= nil end })
    end
  end
end

-- text, sender, then the speaker's GUID as the twelfth thing
local function heard(isEmote, group)
  return function(text, sender, ...)
    if not ns.active then return end
    local db = ns.db
    if not (db.hear or db.rpNames or db.friendIntros) or (group and not db.hearGroup) then return end
    local guid = ns.Plain((select(10, ...)))
    text, sender = ns.Plain(text), ns.Plain(sender)
    if type(text) ~= "string" or type(sender) ~= "string" or type(guid) ~= "string" then return end
    if guid == ns.Ask(UnitGUID, "player") then youSaid(text, isEmote); return end
    -- The person themselves spells it best, when they're in sight.
    local unit = ns.Ask(rawget(_G, "UnitTokenFromGUID"), guid)
    local first, last
    if type(unit) == "string" then first, last = ns.People.Names(unit) else unit = nil end
    if not first then first, last = speaker(sender) end
    if isEmote then                                                        -- /introduce
      if text:lower():find("introduces %a+self") then learn(guid, unit, first, last, true) end
    else
      learn(guid, unit, first, last, H.IsIntroduction(text, first, last) or (H.IsOpen() and H.SaysOwnName(text, first, last)), text)
    end
  end
end
H.Heard = heard

function H.Install()
  for _, event in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_WHISPER" }) do ns.On(event, heard(false)) end
  -- Group members only count as met while you're grouped. An introduction in
  -- group chat is what makes it stick.
  for _, event in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER" }) do ns.On(event, heard(false, true)) end
  ns.On("CHAT_MSG_TEXT_EMOTE", heard(true))
end
