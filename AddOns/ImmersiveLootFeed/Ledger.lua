-- The ledger: two ways to see an item come in, one row in the feed.
--
-- Loot chat says exactly what you got, but Forever seals it inside instances.
-- The bag check (compare bag contents on BAG_UPDATE_DELAYED) works anywhere,
-- but outside instances it would also catch bank, mail and vendor moves. So:
--   * chat that arrives plain is shown, and remembered as "owed" for a few
--     seconds, so the bag check that sees the same items shows nothing;
--   * the bag check shows gains inside instances (or right after a sealed loot
--     line anywhere), and remembers them as "credit", so a plain chat line for
--     the same items arriving late shows nothing;
--   * outside instances a bag gain is held for a moment: a plain chat line
--     takes it, a sealed one lets it through, otherwise it's dropped.
-- Either order, any mix: each item shows once, with the right count.
local _, ns = ...
local L = {}
ns.Ledger = L

L.WINDOW = 5     -- seconds chat and bag sightings are matched against each other
L.HOLD = 3       -- seconds an outside-instance bag gain waits for its chat line
L.SEALED = 5     -- seconds after a sealed loot line that the bag check may show

local owed, credit, pending = {}, {}, {}
local sealedAt = -100
L.inInstance = false

local function live(t, id, now, span)
  local e = t[id]
  if e and (now - e.t > span or e.n <= 0) then t[id] = nil; e = nil end
  return e
end
local function add(t, id, n, now)
  local e = t[id]
  if e then e.n = e.n + n; e.t = now else t[id] = { n = n, t = now } end
end

local function emit(id, n, link, q, made)
  if ns.debug then ns.Trace("row: item " .. tostring(id) .. " x" .. tostring(n)) end
  if ns.Feed and n > 0 then ns.Feed.AddItem(id, n, link, q, made) end
end

function L.BagMayShow(now)
  return L.inInstance or (now - sealedAt) <= L.SEALED
end

-- A plain loot chat line: n of item id (made: "You create").
function L.FromChat(id, n, link, q, now, made)
  now = now or ns.Now()
  if not id or not n or n <= 0 then return end
  local show, rest = n, n
  local c = live(credit, id, now, L.WINDOW)
  if c then
    local take = math.min(c.n, rest)
    c.n = c.n - take; rest = rest - take; show = show - take
  end
  local p = live(pending, id, now, L.HOLD)
  if p then
    local take = math.min(p.n, rest)
    p.n = p.n - take; rest = rest - take  -- bag saw these too: shown now, nothing more owed
  end
  if rest > 0 then add(owed, id, rest, now) end
  emit(id, show, link, q, made)
end

-- A gain the bag check saw.
function L.FromBag(id, n, link, q, now)
  now = now or ns.Now()
  if not id or not n or n <= 0 then return end
  local o = live(owed, id, now, L.WINDOW)
  if o then
    local take = math.min(o.n, n)
    o.n = o.n - take; n = n - take
  end
  if n <= 0 then return end
  if L.BagMayShow(now) then
    add(credit, id, n, now)
    emit(id, n, link, q)
  else
    local p = live(pending, id, now, L.HOLD)
    if p then p.n = p.n + n; p.t = now; p.link = link or p.link; p.q = q or p.q
    else pending[id] = { n = n, t = now, link = link, q = q } end
  end
end

-- A loot line arrived sealed: we can't read it, but it means the bags will
-- tell. Anything held back right now goes out.
function L.Sealed(now)
  now = now or ns.Now()
  sealedAt = now
  for id, p in pairs(pending) do
    pending[id] = nil
    if now - p.t <= L.HOLD and p.n > 0 then
      add(credit, id, p.n, now)
      emit(id, p.n, p.link, p.q)
    end
  end
end

function L.Reset()
  wipe(owed); wipe(credit); wipe(pending)
  sealedAt = -100
end

function L.Debug() return owed, credit, pending end
