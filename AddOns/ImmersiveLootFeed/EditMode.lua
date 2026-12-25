-- The game's Edit Mode, when the client has it.
-- Checked at login, never assumed: Edit Mode's manager frame, C_EditMode and
-- LibEditMode (bundled in Libs) must all be there. If any is missing, the feed
-- keeps its own unlock-and-drag and /ilf move shows a labeled box instead.
local _, ns = ...
local E = {}
ns.EditMode = E
E.active = false

local LEM
local layout   -- the active Edit Mode layout's name

local function db() return ns.db end

function E.Available()
  if not rawget(_G, "EditModeManagerFrame") then return false end
  local ce = rawget(_G, "C_EditMode")
  if not (ce and ce.GetLayouts) then return false end
  local ls = rawget(_G, "LibStub")
  if not ls then return false end
  local ok, lib = ns.Try("looking for LibEditMode", ls, "LibEditMode", true)
  if not ok or type(lib) ~= "table" or not lib.AddFrame then return false end
  return true, lib
end

-- Position saved for the active layout (each layout keeps its own).
function E.LayoutPos()
  local d = db()
  if not (d and layout and d.layouts) then return nil end
  return d.layouts[layout]
end

function E.SaveLayoutPos(p)
  local d = db()
  if not (d and layout) then return end
  d.layouts = d.layouts or {}
  d.layouts[layout] = p
end

function E.Open()
  local f = rawget(_G, "EditModeManagerFrame")
  if not (E.active and f) then return false end
  if rawget(_G, "InCombatLockdown") and InCombatLockdown() then return false end
  local show = rawget(_G, "ShowUIPanel")
  if show then ns.Try("opening Edit Mode", show, f) else f:Show() end
  return true
end

function E.Setup()
  if E.active then return end
  local ok, lib = E.Available()
  if not ok then return end
  LEM = lib
  local F = ns.Feed
  local frame = F.Frame
  if not frame then return end

  local default = F.DefaultPos()
  local okAdd = ns.Try("registering with Edit Mode", LEM.AddFrame, LEM, frame, function(_, layoutName, point, x, y)
    layout = layoutName or layout
    E.SaveLayoutPos({ point = point, x = x, y = y })
  end, default, "Loot Feed")
  if not okAdd then return end
  E.active = true

  local T = LEM.SettingType or {}
  local d = db()
  ns.Try("adding the Edit Mode settings", LEM.AddFrameSettings, LEM, frame, {
    {
      name = "Grow", kind = T.Dropdown, default = "up",
      desc = "Up: newest on top, the oldest leaves from the bottom. Down: flipped, for a feed at the top of the screen.",
      values = { { text = "Up", value = "up" }, { text = "Down", value = "down" } },
      get = function() return d.grow end,
      set = function(_, v) d.grow = (v == "down") and "down" or "up"; F.Apply() end,
    },
    {
      name = "Flip for left side", kind = T.Checkbox, default = false,
      desc = "Mirrors the rows: icon on the right, count on the left, sliding in from the left edge.",
      get = function() return d.flip end,
      set = function(_, v) d.flip = v and true or false; F.Apply() end,
    },
    {
      name = "Size", kind = T.Slider, default = 100, minValue = 50, maxValue = 200, valueStep = 5,
      formatter = function(v) return math.floor(v + 0.5) .. "%" end,
      get = function() return math.floor(d.scale * 100 + 0.5) end,
      set = function(_, v) d.scale = math.max(0.5, math.min(2, v / 100)); F.Apply() end,
    },
    {
      name = "Max rows", kind = T.Slider, default = 6, minValue = 1, maxValue = 12, valueStep = 1,
      get = function() return d.maxRows end,
      set = function(_, v) d.maxRows = math.floor(v + 0.5); F.Apply() end,
    },
  })

  ns.Try("Edit Mode layout callback", LEM.RegisterCallback, LEM, "layout", function(name)
    layout = name
    F.ApplyPosition()
  end)
  -- sample rows while Edit Mode is open, so there's something to line up
  ns.Try("Edit Mode enter callback", LEM.RegisterCallback, LEM, "enter", function() F.Test() end)
  ns.Try("Edit Mode exit callback", LEM.RegisterCallback, LEM, "exit", function() F.ApplyPosition() end)
end

ns.On("PLAYER_LOGIN", function() E.Setup() end)
