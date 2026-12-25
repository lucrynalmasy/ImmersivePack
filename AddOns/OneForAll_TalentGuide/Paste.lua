-- Plans pasted from a guide: the talent order as text. Guides write it in different ways, all read here:
--   1. Level 10: Benediction 1/5        10 Deadly Aspects            Levels 10-14: Deadly Aspects (5/5)
--   Level 27-29 - 3/5 Ferocity          10 on one line and the name on the next (or the other way around)
--   Wowhead: 10, then "Efficient Strikes" and "Rank 1" on the same line or their own
-- The text is read here, each talent is matched by name against the character's own talent tree,
-- and the result is saved in our own saved data (ns.char.plans). Nothing is written to OneForAll.
local _, ns = ...
local Paste = {}
ns.Paste = Paste

Paste.MAX = 3      -- plans kept per character
Paste.BASE = 100   -- a pasted plan's index is BASE + its id, so it never clashes with OneForAll's Preset 1 and 2

-- "Champion of the Light" -> "championofthelight"; curly quotes and long dashes from web pages drop out too
local function norm(s) return (tostring(s):lower():gsub("\226\128[\128-\191]", ""):gsub("[%p%s]+", "")) end

local function trim(s) return (s:match("^%s*(.-)%s*$")) end

-- "Retribution leveling (Leveling): 12/8/31, points spent 51" -> "Retribution leveling 12/8/31". The split stays in
-- the name because a page can hold two builds with the same title. No title: named after the level 40 talent.
local function planName(header, text, steps)
  local name = header and trim((header:gsub("|", "")):match("^([^%(:]*)") or "") or ""
  if name == "" then name = steps[31] or steps[#steps]; name = name .. " build" end
  -- 36 bytes at most, never cut inside a UTF-8 letter
  if #name > 36 then name = trim((name:sub(1, 36):gsub("[\192-\255][\128-\191]*$", ""))) end
  local a, b, c = text:match("(%d+)%s*/%s*(%d+)%s*/%s*(%d+)")
  if a then name = name .. " " .. a .. "/" .. b .. "/" .. c end
  return name
end

-- One line -> { num = list number, lo, hi = levels, name, rank, max }, whatever of those it has.
local function readLine(l)
  local r = {}
  l = l:gsub("%[(.-)%]%b()", "%1") -- "[Efficient Strikes](https://...)" is a link
  local num, rest = l:match("^(%d+)[%.%)]%s+(.*)$")
  if num then r.num = tonumber(num) else rest = l end
  local word = rest:match("^[Ll]evels?%s*%f[%d](.*)$") or rest:match("^[Ll][Vv][Ll]?%.?%s*%f[%d](.*)$")
  rest = word or rest
  local lo, hi, after = rest:match("^(%d+)%s*%-%s*(%d+)%f[%D](.*)$")
  if lo and after:match("^%s*/") then lo = nil end -- "19 - 1/5 Name" is level 19, not 19 to 1
  if not lo then lo, hi, after = rest:match("^(%d+)%s+to%s+(%d+)%f[%D](.*)$") end
  if not lo then lo, after = rest:match("^(%d+)%f[%D](.*)$") end
  -- "3/5 Ferocity" and "12/8/31" start with a rank, not a level
  if lo and not after:match("^%s*/") then
    r.lo, r.hi = tonumber(lo), tonumber(hi or lo)
    rest = after
  end
  local k, m = rest:match("(%d+)%s*/%s*(%d+)")
  if k and not rest:find("/%s*%d+%s*/") then r.rank, r.max = tonumber(k), tonumber(m) end
  -- Wowhead: "Efficient StrikesRank 1", or "Rank 1" on its own line
  local before, wr = rest:match("^(.-)%s*Rank%s+(%d+)%s*$")
  if before then rest = before; r.rank = r.rank or tonumber(wr) end
  rest = rest:gsub("%(?%s*%d+%s*/%s*%d+%s*%)?", " ", 1)
  rest = rest:gsub("^[%s:%-]+", "")
  local name = trim((rest:gsub("[:;,%(%.].*$", "")))
  if name:find("%a") or name:find("[\128-\255]") then r.name = name end
  return r
end

-- Level and name pairs, in the order they stand in the text. A level alone on its line belongs to the name after it,
-- or with nameFirst to the name before it.
local function collect(lines, nameFirst)
  local pairs_, level, name = {}, nil, nil
  local function put(src, nm, rank, n)
    if src.lo >= 10 and src.hi <= 60 and src.hi >= src.lo then
      pairs_[#pairs_ + 1] = { lo = src.lo, hi = src.hi, name = nm, rank = rank, line = n }
    end
  end
  for _, r in ipairs(lines) do
    if r.lo and r.name then
      put(r, r.name, r.rank, r.n); level, name = nil, nil
    elseif r.lo then
      if nameFirst then
        if name then put(r, name, nil, r.n); name = nil end
      else
        level = r
      end
    elseif r.name then
      if nameFirst then name = r.name
      elseif level then put(level, r.name, level.rank or r.rank, r.n); level = nil end
    end
  end
  return pairs_
end

-- Numbered lines with no levels at all: "1. Benediction" is level 10, "10. Benediction" too.
local function numbered(lines)
  local out, off = {}, nil
  for _, r in ipairs(lines) do
    if r.num and r.name and not r.lo then
      off = off or (r.num == 1 and 9) or (r.num == 10 and 0)
      if not off then return {} end
      local l = r.num + off
      if l <= 60 then out[#out + 1] = { lo = l, hi = l, name = r.name, rank = r.rank, line = r.n } end
    end
  end
  return out
end

-- Pairs -> the unbroken run from level 10 up: { [i] = pair for level 9 + i }, how many of its names are talents we
-- know, and the first missing level when the list goes on after a hole.
local function run(list, known)
  local at, stop = {}, nil
  -- a second level 10 is another build on the same page: only the first one counts
  local tens = 0
  for i, p in ipairs(list) do
    if p.lo == 10 and known(p.name) then tens = tens + 1; if tens == 2 then stop = i; break end end
  end
  for i, p in ipairs(list) do
    if stop and i >= stop then break end
    for l = p.lo, p.hi do
      -- the first one wins, but a real talent beats a stray line that happens to start with a number
      if not at[l] or (known(p.name) and not known(at[l].name)) then at[l] = p end
    end
  end
  local seq, good, l = {}, 0, 10
  while at[l] do
    local p, before = at[l], at[l - 1]
    -- "60 is the cap", or a 60 that stood above the list: page text, not a point
    if not known(p.name) and (p.name:find("^%l") or (before and p.line < before.line)) then break end
    seq[#seq + 1] = at[l]
    if known(at[l].name) then good = good + 1 end
    l = l + 1
  end
  local hole
  for k = l + 1, 60 do if at[k] and known(at[k].name) then hole = l; break end end
  return seq, good, hole
end

-- text -> { name, steps = { "Benediction", ... one per point, in order } } or nil, why.
-- known(name) says whether a name is one of the character's talents; it settles which reading of the text is right.
function Paste.Parse(text, known)
  known = known or function() return true end
  if type(text) ~= "string" or text:match("^%s*$") then
    return nil, "Nothing to read yet. Paste the talent order from the guide."
  end
  if text:match("^%s*https?://%S+%s*$") then
    return nil, "That's a web address, and an addon can't open web pages. Paste the talent list itself."
  end
  -- web pages use hard spaces, tabs and long dashes
  text = text:gsub("\194\160", " "):gsub("\t", " "):gsub("\226\128[\144-\149]", "-"):gsub("\226\136\146", "-")

  local function read(t)
    local lines, n = {}, 0
    for line in (t .. "\n"):gmatch("(.-)\r?\n") do
      n = n + 1
      local l = trim(line)
      if l ~= "" then local r = readLine(l); r.n, r.text = n, l; lines[#lines + 1] = r end
    end
    local seq, good, hole = run(collect(lines, false), known)
    local function try(list)
      local s2, g2, h2 = run(list, known)
      if g2 > good or (g2 == good and #s2 > #seq) then seq, good, hole = s2, g2, h2 end
    end
    try(collect(lines, true))
    if #seq == 0 then try(numbered(lines)) end
    return lines, seq, hole
  end

  local lines, seq, hole = read(text)
  if #seq < 2 then
    -- everything on one line, the way some pages copy: break it before each level
    local l2, s2, h2 = read((text:gsub("%s+%d+%s*/%s*%d+", ""):gsub("(%a%)?)%s*(%d%d%s+%a)", "%1\n%2")))
    if #s2 > #seq then lines, seq, hole = l2, s2, h2 end
  end

  -- levels with no names, and only a page heading that landed on one of them, is the same as no list
  local totals, bare = false, 0
  for _, r in ipairs(lines) do if r.lo and not r.name then bare = bare + 1 end end
  if #seq == 0 or (#seq == 1 and bare >= 5 and not known(seq[1].name)) then
    for _, r in ipairs(lines) do
      if r.text:find("%d+%s*/%s*%d+%s*,") or (r.name and r.max and not r.lo) then totals = true end
    end
    if hole then return nil, "The list has to start at level 10. Is the top of it missing?" end
    if bare >= 5 then
      return nil, "That copied the levels but not the talent names (the page shows them as pictures). Look for a text version of the list."
    end
    if totals then
      return nil, "That build has no level order, only the totals, so there's no telling which point comes first. Pick one with a \"Talent order by level\" list."
    end
    return nil, "Couldn't find any lines with a level and a talent, like \"10 Deadly Aspects\" or \"Level 10: Benediction 1/5\"."
  end
  if hole then
    return nil, string.format("Level %d is missing from the list, but it goes on after that. Copy the whole list.", hole)
  end

  local steps, counts = {}, {}
  for i, p in ipairs(seq) do
    local key = norm(p.name)
    counts[key] = (counts[key] or 0) + 1
    steps[i] = p.name
    -- a rank says how many points the talent has once this line is done
    if p.rank and seq[i + 1] ~= p and p.rank ~= counts[key] then
      return nil, string.format("Line %d says %s is at %d by level %d, but the list only adds up to %d. Is a line missing?",
        p.line, p.name, p.rank, i + 9, counts[key])
    end
  end

  local header
  for _, r in ipairs(lines) do
    if r.n >= seq[1].line then break end
    if r.text:find("%a") and not r.lo and not known(r.name or "") and not r.text:lower():find("talent order") then header = r.text; break end
  end
  return { name = planName(header, text, steps), steps = steps, titled = header ~= nil }
end

-- every talent name in the character's trees: { [normalized name] = { node, entry, choice, max } }.
-- Two nodes with one name: the one the player can see wins.
local function nameMap(configID)
  local nodes = ns.Live.Nodes(configID)
  if not nodes then return nil end
  local map = {}
  for _, id in ipairs(nodes) do
    local entries, max, visible = ns.Live.Entries(configID, id)
    for _, e in ipairs(entries) do
      local nm = ns.Live.NodeName(configID, id, e)
      if nm ~= "a talent" then
        local key = norm(nm)
        if not map[key] or (visible and not map[key].visible) then
          map[key] = { node = id, entry = e, choice = #entries > 1, max = max, visible = visible }
        end
      end
    end
  end
  return map
end

-- a plan -> a preset the guide can follow ({ ranks, order, entries }), the names that matched nothing, and the
-- first talent that has fewer points in the game than the plan wants (a guide for another patch)
local function resolve(plan, configID)
  local map = nameMap(configID)
  if not map then return nil, { "(talent data isn't ready)" } end
  local over
  local ranks, order, entries, missing, seen = {}, {}, {}, {}, {}
  for _, nm in ipairs(plan.steps) do
    local hit = map[norm(nm)]
    if hit then
      ranks[hit.node] = (ranks[hit.node] or 0) + 1
      order[#order + 1] = hit.node
      if hit.choice then entries[hit.node] = hit.entry end
      if hit.max and ranks[hit.node] > hit.max and not over then over = { name = nm, max = hit.max } end
    elseif not seen[nm] then
      seen[nm] = true
      missing[#missing + 1] = nm
    end
  end
  local preset = { index = Paste.BASE + (plan.id or 0), name = plan.name, pasted = true, ranks = ranks, order = order,
    entries = entries, points = #order }
  return preset, missing, over
end

local cache = setmetatable({}, { __mode = "k" })

-- The saved plans as presets for this config. A plan that doesn't match is skipped, with one line saying so.
function Paste.Presets(configID)
  local out = {}
  for _, plan in ipairs((ns.char and ns.char.plans) or {}) do
    local c = cache[plan]
    local now = (GetTime and GetTime()) or 0
    if not c or (c.configID ~= configID) or (not c.preset and now >= (c.retryAt or 0)) then
      local preset, missing = resolve(plan, configID)
      c = { configID = configID, preset = (#missing == 0) and preset or nil, retryAt = now + 5,
        warned = c and c.warned, tries = ((c and c.tries) or 0) + 1 }
      -- right after login the game may not know every talent's name yet, so only the third miss counts
      if not c.preset and not c.warned and c.tries >= 3 and missing[1] ~= "(talent data isn't ready)" then
        c.warned = true
        ns.Print(string.format("Couldn't match %s from \"%s\" to your talents, so the guide skips that plan.", missing[1], plan.name))
      end
      cache[plan] = c
    end
    if c.preset then out[#out + 1] = c.preset end
  end
  return out
end

-- Adds (or replaces, same name) a plan from pasted text and follows it. Returns ok, message.
function Paste.Add(text)
  if ns.off then return false, "The guide is off: " .. tostring(ns.off) end
  local configID = ns.Live.ConfigID()
  local names = configID and nameMap(configID)
  if not names then return false, "The talent data isn't ready yet. Try again in a moment." end
  local plan, err = Paste.Parse(text, function(nm) return names[norm(nm)] ~= nil end)
  if not plan then return false, err end
  local _, missing, over = resolve(plan, configID)
  if #missing > 0 then
    local shown = {}
    for i = 1, math.min(3, #missing) do shown[i] = missing[i] end
    return false, "Couldn't find these in your talents: " .. table.concat(shown, ", ")
      .. (#missing > 3 and (" and " .. (#missing - 3) .. " more") or "") .. ". Is the list for your class?"
  end
  if over then
    return false, string.format("The list puts more points in %s than the game allows (%d). It may be for another patch.", over.name, over.max)
  end
  local plans = ns.char.plans
  local slot
  local function find(name) for i, p in ipairs(plans) do if p.name == name then return i end end end
  slot = find(plan.name)
  -- a list without a title gets its own name, so it can't quietly replace a different build
  if slot and not plan.titled and table.concat(plans[slot].steps, "|") ~= table.concat(plan.steps, "|") then
    local n = 2
    while find(plan.name .. " " .. n) do n = n + 1 end
    plan.name, slot = plan.name .. " " .. n, nil
  end
  plan.titled = nil
  if slot then
    plan.id = plans[slot].id
  else
    if #plans >= Paste.MAX then return false, Paste.MAX .. " plans are saved already. Delete one first." end
    ns.char.planSeq = (ns.char.planSeq or 0) + 1
    plan.id = ns.char.planSeq
    slot = #plans + 1
  end
  plans[slot] = plan
  ns.char.follow = Paste.BASE + plan.id
  ns.Core.Queue(0.05)
  local note = ""
  if #plan.steps < 51 then note = string.format(" The list stops at level %d, so nothing glows after that.", #plan.steps + 9) end
  return true, string.format("Added \"%s\" (%d points). The guide follows it now.%s", plan.name, #plan.steps, note)
end

function Paste.Remove(id)
  local plans = ns.char.plans
  for i, p in ipairs(plans) do
    if p.id == id then
      table.remove(plans, i)
      if ns.char.follow == Paste.BASE + id then ns.char.follow = "auto" end
      return true
    end
  end
  return false
end
