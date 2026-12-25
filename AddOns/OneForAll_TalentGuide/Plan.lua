-- The plan logic, with no game calls in it (the tests run it as is).
-- A preset is { ranks = { [nodeID] = points }, order = { nodeID, nodeID, ... } }: OneForAll saves one order entry
-- per point, level 10 first. Spent is { [nodeID] = points } read from the game.
local _, ns = ...
local Plan = {}
ns.Plan = Plan

-- queue: every planned point not spent yet, in plan order ({ node, rank }).
-- off: talents with more points than the plan has there ({ node, spent, planned }), and choice talents
-- where the other side was taken ({ node, spent, planned, choice = true, entry = taken, want = planned entry }).
-- Points a preset has without an order (older plans, imports) go after the ordered ones, marked unordered.
-- chosen (optional): { [nodeID] = entryID } for choice talents with points in them.
function Plan.Compute(preset, spent, chosen)
  local ranks = preset.ranks or {}
  spent = spent or {}
  local queue, seen, off = {}, {}, {}
  for _, node in ipairs(preset.order or {}) do
    local k = (seen[node] or 0) + 1
    if k <= (ranks[node] or 0) then
      seen[node] = k
      if (spent[node] or 0) < k then queue[#queue + 1] = { node = node, rank = k } end
    end
  end
  local extra = {}
  for node, r in pairs(ranks) do
    if type(r) == "number" and (seen[node] or 0) < r then extra[#extra + 1] = node end
  end
  table.sort(extra)
  local unordered = 0
  for _, node in ipairs(extra) do
    for k = (seen[node] or 0) + 1, ranks[node] do
      unordered = unordered + 1
      if (spent[node] or 0) < k then queue[#queue + 1] = { node = node, rank = k, unordered = true } end
    end
  end
  local isOff = {}
  for node, s in pairs(spent) do
    local p = ranks[node] or 0
    if s > p then off[#off + 1] = { node = node, spent = s, planned = p }; isOff[node] = true end
  end
  local entries = preset.entries or {}
  for node, e in pairs(chosen or {}) do
    local want = entries[node]
    if not isOff[node] and want and e ~= want and (ranks[node] or 0) > 0 then
      off[#off + 1] = { node = node, spent = spent[node] or 0, planned = ranks[node], choice = true, entry = e, want = want }
    end
  end
  table.sort(off, function(a, b) return a.node < b.node end)
  return { queue = queue, off = off, unordered = unordered }
end

-- The next n points: the steps, and per talent the numbers it gets ({ [node] = { 1, 2 } }).
function Plan.Next(result, n)
  local list, labels = {}, {}
  for i = 1, math.min(n or 0, #result.queue) do
    local s = result.queue[i]
    list[i] = s
    labels[s.node] = labels[s.node] or {}
    table.insert(labels[s.node], i)
  end
  return list, labels
end

-- { 1 } -> "1", { 1, 2, 3 } -> "1-3", { 1, 3 } -> "1,3"
function Plan.Label(nums)
  if #nums == 1 then return tostring(nums[1]) end
  local run = true
  for i = 2, #nums do if nums[i] ~= nums[i - 1] + 1 then run = false end end
  if run then return nums[1] .. "-" .. nums[#nums] end
  return table.concat(nums, ",")
end

-- How well the spent points fit a preset: points that fit, minus points that don't.
function Plan.Score(preset, spent)
  local ranks = preset.ranks or {}
  local score = 0
  for node, s in pairs(spent or {}) do
    local p = ranks[node] or 0
    score = score + math.min(s, p) - math.max(0, s - p)
  end
  return score
end

-- Same talents, same points, same order.
function Plan.Same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  local ra, rb = a.ranks or {}, b.ranks or {}
  for k, v in pairs(ra) do if (rb[k] or 0) ~= v then return false end end
  for k, v in pairs(rb) do if (ra[k] or 0) ~= v then return false end end
  local oa, ob = a.order or {}, b.order or {}
  if #oa ~= #ob then return false end
  for i = 1, #oa do if oa[i] ~= ob[i] then return false end end
  return true
end

-- The same points in the same talents, whatever the order.
function Plan.SameRanks(a, b)
  for k, v in pairs(a.ranks or {}) do if ((b.ranks or {})[k] or 0) ~= v then return false end end
  for k, v in pairs(b.ranks or {}) do if ((a.ranks or {})[k] or 0) ~= v then return false end end
  return true
end

-- Filling a plan into OneForAll's planner, click by click. wc is the planner's working copy ({ ranks, order, entries }).
-- nil when it isn't being filled in: the plan is already one of the saved presets, or the planner shows another build.
-- Else { result, nextList, labels, done, total, all = every point is in, outOfOrder = first point that doesn't match }.
function Plan.Fill(plan, wc, saved)
  local ranks = wc and wc.ranks or {}
  local isSaved = false
  for _, p in ipairs(saved) do
    if Plan.SameRanks(p, plan) then return nil end
    if wc and Plan.SameRanks(p, wc) then isSaved = true end
  end
  local chosen = {}
  for node, e in pairs(wc and wc.entries or {}) do if (ranks[node] or 0) > 0 then chosen[node] = e end end
  local r = Plan.Compute(plan, ranks, chosen)
  local over, fit = 0, 0
  for node, n in pairs(ranks) do
    local p = plan.ranks[node] or 0
    over, fit = over + math.max(0, n - p), fit + math.min(n, p)
  end
  -- a few wrong clicks get pointed out; a whole other build is left alone
  if over > 0 and (isSaved or over > math.max(3, fit / 2)) then return nil end
  local f = { result = r, done = fit, total = #plan.order, all = #r.queue == 0 and #r.off == 0 }
  f.nextList, f.labels = Plan.Next(r, 3)
  local order = wc and wc.order or {}
  if #r.off == 0 and #order == fit then
    for i = 1, #order do if order[i] ~= plan.order[i] then f.outOfOrder = i; break end end
  end
  return f
end
