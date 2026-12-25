-- The game's own talent window. Forever's newer talent frame (Blizzard_PlayerSpells or Blizzard_ClassTalentUI) has
-- one button per node; the older Classic frames (PlayerTalentFrame / TalentFrame) are matched by talent name.
local _, ns = ...
local GW = {}
ns.GameWindow = GW

local group = ns.Glow.NewGroup()
local hooked = {}

local function newFrame()
  local f = rawget(_G, "PlayerSpellsFrame")
  if f and f.TalentsFrame then return f.TalentsFrame end
  f = rawget(_G, "ClassTalentFrame")
  if f and f.TalentsTab then return f.TalentsTab end
end

local function newButtons(tf)
  local map = {}
  if type(tf.EnumerateAllTalentButtons) ~= "function" then return map end
  local ok, f, s, v = pcall(tf.EnumerateAllTalentButtons, tf)
  if not ok or type(f) ~= "function" then return map end
  for b in f, s, v do
    if type(b) == "table" and b.GetNodeID then
      local okID, id = pcall(b.GetNodeID, b)
      if okID and id and b:IsShown() then map[id] = b end
    end
  end
  return map
end

local function oldFrame()
  local f = rawget(_G, "PlayerTalentFrame")
  if f then return f, "PlayerTalentFrameTalent" end
  f = rawget(_G, "TalentFrame")
  if f then return f, "TalentFrameTalent" end
end

local function oldButtons(frame, prefix, state)
  local map = {}
  if not GetTalentInfo then return map end
  local byName = {}
  local function add(node) byName[string.lower(ns.Live.NodeName(state.configID, node))] = node end
  for node in pairs(state.labels) do add(node) end
  for _, o in ipairs(state.result.off) do add(o.node) end
  local tab = 1
  if PanelTemplates_GetSelectedTab then
    local ok, t = pcall(PanelTemplates_GetSelectedTab, frame)
    if ok and t then tab = t end
  end
  for i = 1, 40 do
    local b = rawget(_G, prefix .. i)
    if b and b:IsShown() then
      local ok, name = pcall(GetTalentInfo, tab, (b.GetID and b:GetID()) or i)
      local node = ok and name and byName[string.lower(name)]
      if node then map[node] = b end
    end
  end
  return map
end

local function queue() ns.Core.Queue(0.05) end

function GW.TryHook()
  local tf = newFrame()
  if tf and not hooked[tf] then
    hooked[tf] = true
    tf:HookScript("OnShow", function() queue(); ns.Core.Queue(0.4) end)
  end
  local of = oldFrame()
  if of and not hooked[of] then
    hooked[of] = true
    of:HookScript("OnShow", queue)
    for _, fn in ipairs({ "PlayerTalentFrame_Update", "TalentFrame_Update" }) do
      if type(rawget(_G, fn)) == "function" and not hooked[fn] then hooked[fn] = true; hooksecurefunc(fn, queue) end
    end
  end
end

function GW.Apply(state)
  if not state or not ns.db.gameGlow then group:Clear(); return end
  local tf = newFrame()
  if tf and tf:IsShown() then
    group:Apply(ns.Glow.Map(state, newButtons(tf)))
    return
  end
  local of, prefix = oldFrame()
  if of and of:IsShown() then
    group:Apply(ns.Glow.Map(state, oldButtons(of, prefix, state)))
    return
  end
  group:Clear()
end

function GW.Clear() group:Clear() end
