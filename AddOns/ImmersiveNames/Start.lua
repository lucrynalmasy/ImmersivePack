-- Turning on and off, and the commands.
local ADDON, ns = ...

function ns.Loaded(name)
  local api = rawget(_G, "C_AddOns")
  return api and ns.Ask(api.IsAddOnLoaded, name) and true or false
end

-- Who you know or how names look changed: show it now.
function ns.Changed()
  if ns.active then ns.Plates.Refresh() end
  ns.Try("the target frame", ns.Glance.Sign)
  ns.Tooltip.Bar()
  if ns.Options then ns.Options.Sync() end
end
-- The game's friend, guild and group events come in bursts.
local soon
function ns.Soon()
  if soon or not ns.active then return end
  soon = true
  C_Timer.After(0.2, ns.Timed("timers", function() soon = nil; if ns.active then ns.Changed() end end))
end

-- Why it's off right now, or nil
function ns.Why()
  if not ns.db.enabled then return "turned off" end
  if ns.Loaded("Acquainted") then return "Acquainted is on too" end
  if ns.Ask(IsInInstance) then return "in an instance, addons can't touch friendly nameplates here" end
end
function ns.Update()
  if ns.Why() then
    if ns.active then ns.Plates.Stop() end
    ns.active = false
    ns.Glance.Reset()
    ns.Popup.Clear()
    ns.Game.Restore()
  else
    local was = ns.active
    ns.active = true
    ns.Game.Apply()
    if not was then ns.Plates.Start(); ns.Glance.Reset() end
  end
end

function ns.Fix()
  if InCombatLockdown() then ns.Print("finish the fight first, then try again."); return end
  if ns.Loaded("Acquainted") then ns.Print("Acquainted is on too. /names switch moves you over."); return end
  ns.db.enabled = true
  ns.Game.said = nil
  ns.Update()
  ns.Changed()
  if ns.active then ns.Print("set up and running.") else ns.Print("waiting: " .. ns.Why() .. ".") end
end

function ns.Switch()
  if not ns.Loaded("Acquainted") then ns.Print("Acquainted isn't on, nothing to move."); return end
  if InCombatLockdown() then ns.Print("finish the fight first, then try again."); return end
  ns.People.Import()
  -- Only on this character, so your others can bring their people over too.
  local me = ns.Ask(UnitGUID, "player")
  local ok = ns.Try("turning Acquainted off", C_AddOns.DisableAddOn, "Acquainted", me)
  if ok and (ns.Ask(C_AddOns.GetAddOnEnableState, "Acquainted", me) or 0) > 0 then
    ok = ns.Try("turning Acquainted off", C_AddOns.DisableAddOn, "Acquainted")
  end
  if ok then ReloadUI() end
end

function ns.ReportLines()
  local out = { ns.VERSION .. ", " .. (ns.active and "on" or "off: " .. (ns.Why() or "starting")) .. ". Threat Plates "
    .. (ns.Loaded("BlizzThreatPlates-Forever") and "on" or "not loaded") .. ". Total RP 3 "
    .. (ns.Tooltip.trpHooked and (ns.Tooltip.barHooked and "found" or "found, no target bar") or "not loaded")
    .. ". Social Diary " .. (ns.Diary.Here() and "found" or "not loaded") .. "." }
  local c = ns.Plates.Count()
  out[#out + 1] = #ns.People.List() .. " met. Around you: " .. c.met .. " known, " .. c.strangers .. " strangers, " .. c.hurt
    .. " hurt. Showing when they shouldn't: " .. c.showing .. "."
  for _, l in ipairs(ns.Game.Lines()) do out[#out + 1] = l end
  local prof, metric = rawget(_G, "C_AddOnProfiler"), Enum and Enum.AddOnProfilerMetric
  local ms = prof and metric and ns.Ask(prof.GetAddOnMetric, ADDON, metric.RecentAverageTime)
  if ms then out[#out + 1] = string.format("%.3f ms a frame.", ms) end
  if ns.People.IsPlayer("target") then
    local who = ns.Plates.Who("target")
    local plate = ns.Ask(C_NamePlate.GetNamePlateForUnit, "target")
    local r
    for _, x in pairs(ns.Plates.byUnit) do if x.plate == plate then r = x end end
    out[#out + 1] = "Target: " .. (who or "not friendly") .. ", nameplate " .. (plate and "yes" or "no")
      .. (r and (", hurt " .. tostring(r.hurt) .. ", our name " .. (r.label:IsShown() and "showing" or "hidden")) or "") .. "."
  end
  out[#out + 1] = "Target frame: " .. ns.Glance.Describe() .. "."
  if #ns.missingEvents > 0 then out[#out + 1] = "Events this client doesn't have: " .. table.concat(ns.missingEvents, ", ") end
  if ns.lastError then out[#out + 1] = "Last error: " .. ns.lastError end
  return out
end

ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  ImmersiveNamesDB = ns.FillDB(type(ImmersiveNamesDB) == "table" and ImmersiveNamesDB or {})
  ImmersiveNamesCharDB = ns.FillCharDB(type(ImmersiveNamesCharDB) == "table" and ImmersiveNamesCharDB or {})
  ns.db, ns.char = ImmersiveNamesDB, ImmersiveNamesCharDB
end)
ns.On("PLAYER_LOGIN", function()
  local n = ns.People.Import()
  ns.Options.Build()
  ns.People.InstallMenu()
  ns.Tooltip.Install()
  ns.Tooltip.HookTRP()
  ns.Update()
  if n > 0 then ns.Print("brought over " .. n .. (n == 1 and " person" or " people") .. " you met in Acquainted.") end
  if ns.db.enabled and ns.Loaded("Acquainted") then
    ns.Print("Acquainted is on too, so this is waiting. Type /names switch to turn it off and use this one.")
  end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
  if not ns.db then return end
  ns.Update()
  C_Timer.After(1, ns.Tooltip.HookTRP)   -- once Total RP 3 has started too
end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.Game.AfterCombat(); ns.Popup.Resume() end)
ns.On("PLAYER_REGEN_DISABLED", function() ns.Popup.Fight() end)
ns.On("PLAYER_LOGOUT", function() ns.Game.Restore() end)
ns.On("CVAR_UPDATE", function(key, value) ns.Game.Changed(key, value) end)
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) if ns.active then ns.Plates.Added(unit) end end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(unit) ns.Plates.Removed(unit) end)
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "FRIENDLIST_UPDATE",
  "BN_FRIEND_INFO_CHANGED" }) do ns.On(event, ns.Soon) end
ns.Hearing.Install()
ns.Glance.Install()

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
SLASH_IMMERSIVENAMESMEET1 = "/meet"
SlashCmdList.IMMERSIVENAMESMEET = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  ns.People.MeetUnit("target", msg ~= "" and msg or nil)
end
SLASH_IMMERSIVENAMES1 = "/names"
SLASH_IMMERSIVENAMES2 = "/inames"
SlashCmdList.IMMERSIVENAMES = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "forget" then ns.People.ForgetUnit("target")
  elseif msg == "fix" then ns.Fix()
  elseif msg == "switch" then ns.Switch()
  elseif msg == "on" or msg == "off" then
    ns.Options.Set("enabled", msg == "on", ns.Update)
    ns.Print(ns.active and "on." or ns.db.enabled and "waiting: " .. ns.Why() .. "." or "off. Everyone's nameplates are back to how you had them.")
  elseif msg == "report" or msg == "debug" then for _, l in ipairs(ns.ReportLines()) do ns.Print(l) end
  elseif msg:match("^perf%f[%A]") then ns.StartPerf(tonumber(msg:match("%d+")))
  elseif msg == "bar" and ns.bar and ns.bar.kind then ns.bar.SetShown(not ns.bar.Shown())
  elseif msg == "" and ns.Options.Open() then return
  else ns.Print("/meet or /meet nickname (your target), /names forget, /names fix, /names on, /names off, /names report, /names perf [seconds], /names bar") end
end

local function click(button)
  if button == "RightButton" then ns.People.MeetUnit("target")
  elseif not ns.Options.Open() then ns.Print("the settings are under Esc, Options, AddOns, ImmersiveNames.") end
end
if ns.BarButton then
  ns.bar = ns.BarButton.New({
    name = "ImmersiveNames", title = "ImmersiveNames",
    icon = "Interface\\AddOns\\ImmersiveNames\\Art\\BarIcon", angle = 200,
    store = function()
      if type(ImmersiveNamesDB) ~= "table" then ImmersiveNamesDB = {} end
      if type(ImmersiveNamesDB.minimap) ~= "table" then ImmersiveNamesDB.minimap = {} end
      return ImmersiveNamesDB.minimap
    end,
    click = function(_, button) click(button) end,
    tooltip = function(tt)
      tt:AddLine("Click: settings and people you've met.", 1, 1, 1)
      tt:AddLine("Right-click: meet your target.", 1, 1, 1)
    end,
  })
end
function ImmersiveNames_OnAddonCompartmentClick(_, button) click(button) end
