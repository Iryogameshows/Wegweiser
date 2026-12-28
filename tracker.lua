if WW_Blocked then return end -- multi api compat
local compat = pfQuestCompat

-- Performance: cache frequently-used globals
local pairs = pairs
local min, max = math.min, math.max
local getn, sort = table.getn, table.sort
local GetTime = GetTime

local fontsize = 12
local panelheight = 16
local entryheight = 20

-- The server and bundled database can use visually identical punctuation
-- with different byte sequences (for example straight versus curly
-- apostrophes). Use a display-independent key so one active quest cannot
-- occupy two tracker rows through its live and database titles.
local function TrackerTitleKey(title)
  -- Lua's %w classification depends on the client's character locale. A byte
  -- of a UTF-8 apostrophe can be treated as a letter in single-byte locales,
  -- so replace whole punctuation sequences before stripping other separators.
  title = string.gsub(title or "", "\226\128[\152\153]", "'")
  title = string.gsub(title, "\202\188", "'")
  title = string.gsub(title, "\239\188\135", "'")
  return string.lower(string.gsub(title, "[^%w]", ""))
end

-- Some clients omit collapsed quests from the list; others still return them.
-- Support both layouts without removing anything from pfQuest's quest cache.
local function ReadQuestLogVisibility()
  local visible, signature = {}, {}
  local hidden, hasCollapsed = false, false
  for i = 1, GetNumQuestLogEntries() do
    local title, _, _, header, collapsed = compat.GetQuestLogTitle(i)
    if title then
      if header then
        hidden = collapsed == true or collapsed == 1
        if hidden then hasCollapsed = true end
      elseif not hidden then
        visible[title] = true
      end
      table.insert(signature, title .. ":" .. tostring(header) .. ":" .. tostring(collapsed))
    end
  end
  return hasCollapsed and visible or nil, table.concat(signature, "\n")
end

local function HideTooltip()
  GameTooltip:Hide()
end

local function ShowTooltip()
  if this.tooltip then
    GameTooltip:ClearLines()
    GameTooltip_SetDefaultAnchor(GameTooltip, this)
    if this.text then
      GameTooltip:SetText(this.text:GetText())
      GameTooltip:SetText(this.text:GetText(), this.text:GetTextColor())
    else
      GameTooltip:SetText("|cff33ffccpf|cffffffffQuest")
    end

    if this.node and this.node.questid then
      if
        pfDB["quests"]
        and pfDB["quests"]["loc"]
        and pfDB["quests"]["loc"][this.node.questid]
        and pfDB["quests"]["loc"][this.node.questid]["O"]
      then
        GameTooltip:AddLine(pfDatabase:FormatQuestText(pfDB["quests"]["loc"][this.node.questid]["O"]), 1, 1, 1, 1)
        GameTooltip:AddLine(" ")
      end

      local qlogid = pfQuest.questlog[this.node.questid] and pfQuest.questlog[this.node.questid].qlogid
      if qlogid then
        local objectives = GetNumQuestLeaderBoards(qlogid)
        if objectives and objectives > 0 then
          for i = 1, objectives, 1 do
            local text, _, done = GetQuestLogLeaderBoard(i, qlogid)
            local _, _, obj, cur, req = strfind(gsub(text, "\239\188\154", ":"), "(.*):%s*([%d]+)%s*/%s*([%d]+)")
            if done then
              GameTooltip:AddLine(" - " .. text, 0, 1, 0)
            elseif cur and req then
              local r, g, b = pfMap.tooltip:GetColor(cur, req)
              GameTooltip:AddLine(" - " .. text, r, g, b)
            else
              GameTooltip:AddLine(" - " .. text, 1, 0, 0)
            end
          end
          GameTooltip:AddLine(" ")
        end
      end
    end

    GameTooltip:AddLine(this.tooltip, 1, 1, 1)
    GameTooltip:Show()
  end
end

local expand_states = {}
local manual_expand_states = {}

local SORT_MODES = { "level", "distance", "zone" }
local SORT_NAMES = { level = pfQuest_Loc["Level"], distance = pfQuest_Loc["Distance"], zone = pfQuest_Loc["Zone"] }

local function GetQuestSortMode()
  local mode = pfQuest_config["trackerquestsort"]
  return SORT_NAMES[mode] and mode or "level"
end

local function IsLevelSortAscending()
  return pfQuest_config["trackerquestsortreverse"] == "1"
end

local DIST_FAR = 99999999

local function IsLocked()
  return pfQuest_config["trackerlock"] == "1"
end

-- Zone je Quest aus den Ueberschriften des Questlogs. Eingeklappte Zonen
-- liefern keine Zeilen, deshalb bleibt der letzte Stand gemerkt.
local questZones = {}
local function ReadQuestZones()
  local zone
  for i = 1, GetNumQuestLogEntries() do
    local title, _, _, header = compat.GetQuestLogTitle(i)
    if header then zone = title elseif title then questZones[title] = zone end
  end
end

local function UpdateSortButton()
  if not tracker or not tracker.btnsort then return end
  if tracker.mode == "QUEST_TRACKING" then
    tracker.btnsort:Show()
    local mode = GetQuestSortMode()
    tracker.btnsort.label:SetText(string.sub(SORT_NAMES[mode], 1, 1))
    tracker.btnsort.tooltip = pfQuest_Loc["Sorted by"] .. ": |cffffffff" .. SORT_NAMES[mode] .. "|r\n|cff33ffcc<Click>|r "
      .. pfQuest_Loc["Next order"] .. (mode == "level" and "\n|cff33ffcc<Right-Click>|r " .. pfQuest_Loc["Reverse order"] or "")
  else
    tracker.btnsort:Hide()
  end
end

-- Entfernung jeder Quest, auch ueber Zonengrenzen (targets.lua).
local function UpdateQuestDistances()
  if tracker.mode ~= "QUEST_TRACKING" then return end

  local reorder, relayout
  local showDistance = pfQuest_config["trackerdistance"] ~= "0"
  for _, button in pairs(tracker.buttons) do
    if not button.empty and button.title then
      local info = pfQuest.route:Resolve({ title = button.title, questid = button.questid, addon = "PFQUEST" })
      local distance = info and info.distance
      if button.distance ~= distance then
        button.distance = distance
        reorder = GetQuestSortMode() == "distance"
      end
      local text = showDistance and pfQuest.route:FormatDistance(info) or ""
      if button.disttext ~= text then
        -- nur bei anderer Textlaenge neu anordnen, sonst zittert die Breite
        if string.len(button.disttext or "") ~= string.len(text) then relayout = true end
        button.disttext = text
        button.dist:SetText(text)
      end
    end
  end
  -- Zeilen duerfen nicht unter dem Mauszeiger wegspringen, sonst trifft der
  -- Klick eine andere Quest. Umsortiert wird, sobald die Maus weg ist.
  if reorder then tracker.reorderPending = true end
  if tracker.reorderPending and not MouseIsOver(tracker) then
    tracker.reorderPending = nil
    tracker.needsSort = true
    relayout = true
  end
  if relayout then tracker:ScheduleLayout() end
end

tracker = CreateFrame("Frame", "pfQuestMapTracker", UIParent)
tracker:Hide()
tracker:SetPoint("LEFT", UIParent, "LEFT", 0, 0)
tracker:SetWidth(200)
tracker:SetMovable(true)
tracker:EnableMouse(true)
tracker:SetClampedToScreen(true)

-- Die Karte meldet hier jeden Questpunkt. Entfernungen kommen inzwischen aus
-- targets.lua; der Aufruf bleibt fuer Erweiterungen erhalten.
function tracker.RegisterQuestPoint() end

tracker:RegisterEvent("PLAYER_ENTERING_WORLD")
tracker:SetScript("OnMouseDown", function()
  if arg1 == "RightButton" then
    tracker.ShowMenu()
  elseif not IsLocked() then
    this:StartMoving()
  end
end)

tracker:SetScript("OnMouseUp", function()
  this:StopMovingOrSizing()
  if IsLocked() then return end
  local anchor, x, y = pfUI.api.ConvertFrameAnchor(this, pfUI.api.GetBestAnchor(this))
  this:ClearAllPoints()
  this:SetPoint(anchor, x, y)

  -- save position
  pfQuest_config.trackerpos = { anchor, x, y }
end)

tracker:SetScript("OnUpdate", function()
  -- Native objective reads can emit more quest-log events. Keep those events
  -- read-only and coalesce row refreshes outside their dispatch stack.
  if (this.contentTick or 0) <= GetTime() then
    this.contentTick = GetTime() + 0.2
    for _, button in pairs(this.buttons or {}) do
      if button.contentPending then
        button.contentPending = nil
        tracker.ButtonEvent(button)
      end
    end
  end
  -- Objective updates can change an entry's height. Reflow the complete list
  -- once the QUEST_LOG_UPDATE burst settles so entries never retain old offsets.
  if this.layoutAt and this.layoutAt <= GetTime() then
    this.layoutAt = nil
    this:DoLayout()
  end

  if WorldMapFrame:IsShown() then
    if this.strata ~= "FULLSCREEN_DIALOG" then
      this:SetFrameStrata("FULLSCREEN_DIALOG")
      this.strata = "FULLSCREEN_DIALOG"
    end
  else
    if this.strata ~= "BACKGROUND" then
      this:SetFrameStrata("BACKGROUND")
      this.strata = "BACKGROUND"
    end
  end

  local alpha = this.backdrop:GetAlpha()
  local content = tracker.buttons[1] and not tracker.buttons[1].empty and true or nil
  local goal = (content and not MouseIsOver(this)) and 0 or not content and not MouseIsOver(this) and 0.5 or 1
  if ceil(alpha * 10) ~= ceil(goal * 10) then
    alpha = alpha + ((goal - alpha) > 0 and 0.1 or (goal - alpha) < 0 and -0.1 or 0)
    this.backdrop:SetAlpha(alpha)
    -- Kopfzeile und Knoepfe teilen sich den Platz
    this.header:SetAlpha(1 - alpha)
  end

  if pfQuestCompat.QuestWatchFrame:IsShown() then
    pfQuestCompat.QuestWatchFrame:Hide()
  end

  if (this.distanceTick or 0) < GetTime() then
    this.distanceTick = GetTime() + 0.5
    UpdateQuestDistances()
    tracker.UpdateHeader()
  end
end)

-- Section collapse/expand emits QUEST_LOG_UPDATE. Refresh on that event
-- instead of scanning the full quest log from the map tracker's OnUpdate.
tracker:RegisterEvent("QUEST_LOG_UPDATE")
tracker:SetScript("OnEvent", function()
  if event == "PLAYER_ENTERING_WORLD" then
    -- update font sizes according to config
    fontsize = tonumber(pfQuest_config["trackerfontsize"]) or 12
    entryheight = ceil(fontsize * 1.6)

    -- restore tracker state
    if pfQuest_config["showtracker"] and pfQuest_config["showtracker"] == "0" then
      this:Hide()
    else
      this:Show()
    end
    UpdateSortButton()
  elseif event == "QUEST_LOG_UPDATE" then
    this.sectionSignature = nil
    this:ScheduleLayout()
  end
end)

tracker:SetScript("OnShow", function()
  pfQuest_config["showtracker"] = "1"

  -- load tracker position if exists
  if pfQuest_config.trackerpos then
    this:ClearAllPoints()
    this:SetPoint(unpack(pfQuest_config.trackerpos))
  end
end)

tracker:SetScript("OnHide", function()
  pfQuest_config["showtracker"] = "0"
end)

tracker.buttons = {}
tracker.groups = {}
tracker.buttonByTitle = {} -- reverse map: title → button index, for O(1) duplicate detection
tracker.mode = "QUEST_TRACKING"

tracker.backdrop = CreateFrame("Frame", nil, tracker)
tracker.backdrop:SetAllPoints(tracker)
tracker.backdrop.bg = tracker.backdrop:CreateTexture(nil, "BACKGROUND")
tracker.backdrop.bg:SetTexture(0, 0, 0, 0.2)
tracker.backdrop.bg:SetAllPoints()

-- Ruhezustand der Kopfzeile: Zahl der Quests und wem der Pfeil folgt.
tracker.header = CreateFrame("Frame", nil, tracker)
tracker.header:SetPoint("TOPLEFT", 0, 0)
tracker.header:SetPoint("TOPRIGHT", 0, 0)
tracker.header:SetHeight(panelheight)
tracker.header.text = tracker.header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
tracker.header.text:SetFont(pfUI.font_default, 11, "OUTLINE")
tracker.header.text:SetPoint("LEFT", 4, 0)
tracker.header.text:SetJustifyH("LEFT")
tracker.header.text:SetTextColor(0.75, 0.75, 0.75)

function tracker.UpdateHeader()
  local text
  if tracker.mode == "QUEST_TRACKING" then
    local quests, ready = 0, 0
    for _, button in pairs(tracker.buttons) do
      if not button.empty then
        quests = quests + 1
        if button.perc == 100 then ready = ready + 1 end
      end
    end
    text = string.format("%s %d", pfQuest_Loc["Quests"], quests)
    if ready > 0 then text = text .. "  |cff55dd55" .. ready .. " " .. pfQuest_Loc["ready"] .. "|r" end
  elseif tracker.mode == "GIVER_TRACKING" then
    text = pfQuest_Loc["Quest Givers"]
  else
    text = pfQuest_Loc["Search Results"]
  end
  if tracker.header.shown ~= text then
    tracker.header.shown = text
    tracker.header.text:SetText(text)
  end
end

do -- button panel
  tracker.panel = CreateFrame("Frame", nil, tracker.backdrop)
  tracker.panel:SetPoint("TOPLEFT", 0, 0)
  tracker.panel:SetPoint("TOPRIGHT", 0, 0)
  tracker.panel:SetHeight(panelheight)

  local anchors = {}
  local buttons = {}
  local function CreateButton(icon, anchor, tooltip, func)
    anchors[anchor] = anchors[anchor] and anchors[anchor] + 1 or 0
    local pos = 1 + (panelheight + 1) * anchors[anchor]
    pos = anchor == "TOPLEFT" and pos or pos * -1
    local func = func

    local b = CreateFrame("Button", nil, tracker.panel)
    b.tooltip = tooltip
    b.icon = b:CreateTexture(nil, "BACKGROUND")
    b.icon:SetAllPoints()
    b.icon:SetTexture(pfQuestConfig.path .. "\\img\\tracker_" .. icon)
    if table.getn(buttons) == 0 then
      b.icon:SetVertexColor(0.2, 1, 0.8)
    end

    b:SetPoint(anchor, pos, -1)
    b:SetWidth(panelheight - 2)
    b:SetHeight(panelheight - 2)

    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", HideTooltip)

    if anchor == "TOPLEFT" then
      table.insert(buttons, b)
      b:SetScript("OnClick", function()
        if func then
          func()
        end
        for id, button in pairs(buttons) do
          button.icon:SetVertexColor(1, 1, 1)
        end
        this.icon:SetVertexColor(0.2, 1, 0.8)
      end)
    else
      b:SetScript("OnClick", func)
    end

    return b
  end

  tracker.btnquest = CreateButton("quests", "TOPLEFT", pfQuest_Loc["Show Current Quests"], function()
    tracker.mode = "QUEST_TRACKING"
    UpdateSortButton()
    pfMap:UpdateNodes()
  end)

  tracker.btndatabase = CreateButton("database", "TOPLEFT", pfQuest_Loc["Show Database Results"], function()
    tracker.mode = "DATABASE_TRACKING"
    UpdateSortButton()
    pfMap:UpdateNodes()
  end)

  tracker.btngiver = CreateButton("giver", "TOPLEFT", pfQuest_Loc["Show Quest Givers"], function()
    tracker.mode = "GIVER_TRACKING"
    UpdateSortButton()
    pfMap:UpdateNodes()
  end)

  tracker.btnsort = CreateFrame("Button", nil, tracker.panel)
  tracker.btnsort:SetPoint("TOPRIGHT", -69, -1)
  tracker.btnsort:SetWidth(panelheight - 2)
  tracker.btnsort:SetHeight(panelheight - 2)
  tracker.btnsort.tooltip = pfQuest_Loc["Quest Sort"]
  tracker.btnsort.bg = tracker.btnsort:CreateTexture(nil, "BACKGROUND")
  tracker.btnsort.bg:SetAllPoints()
  tracker.btnsort.bg:SetTexture(0, 0, 0, 0)
  tracker.btnsort.label = tracker.btnsort:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  tracker.btnsort.label:SetAllPoints()
  tracker.btnsort.label:SetFont(pfUI.font_default, 11)
  tracker.btnsort.label:SetTextColor(0.9, 0.9, 0.9, 1)
  tracker.btnsort:SetScript("OnEnter", ShowTooltip)
  tracker.btnsort:SetScript("OnLeave", HideTooltip)
  tracker.btnsort:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  tracker.btnsort:SetScript("OnClick", function()
    if arg1 == "RightButton" then
      if GetQuestSortMode() == "level" then
        pfQuest_config["trackerquestsortreverse"] = IsLevelSortAscending() and "0" or "1"
      end
      tracker.ApplySort()
      return
    end
    local current = GetQuestSortMode()
    for index, mode in ipairs(SORT_MODES) do
      if mode == current then
        pfQuest_config["trackerquestsort"] = SORT_MODES[math.mod(index, getn(SORT_MODES)) + 1]
        break
      end
    end
    tracker.ApplySort()
  end)

  tracker.btnclose = CreateButton("close", "TOPRIGHT", pfQuest_Loc["Close Tracker"], function()
    DEFAULT_CHAT_FRAME:AddMessage(
      "|cffffcc00Wegweiser|r: " .. pfQuest_Loc["Tracker hidden. Type /ww tracker to show it again."]
    )
    tracker:Hide()
  end)

  tracker.btnsettings = CreateButton("settings", "TOPRIGHT", pfQuest_Loc["Open Settings"], function()
    if pfQuestConfig then
      pfQuestConfig:Show()
    end
  end)

  tracker.btnclean = CreateButton("clean", "TOPRIGHT", pfQuest_Loc["Clean Database Results"], function()
    pfMap:DeleteNode("PFDB")
    pfMap:UpdateNodes()
  end)

  tracker.btnsearch = CreateButton("search", "TOPRIGHT", pfQuest_Loc["Open Database Browser"], function()
    if pfBrowser then
      pfBrowser:Show()
    end
  end)
end

function tracker.ApplySort()
  UpdateSortButton()
  UpdateQuestDistances()
  tracker.needsSort = true
  tracker.DoLayout()
end

local function SetAllExpanded(state)
  for _, button in pairs(tracker.buttons) do
    if not button.empty and button.title then
      expand_states[button.title] = state
      manual_expand_states[button.title] = true
      tracker.ButtonEvent(button)
    end
  end
end

-- Rechtsklick auf Rand oder Kopfzeile
function tracker.ShowMenu()
  local entries = { { text = pfQuest_Loc["Sorted by"], header = true } }
  for _, mode in ipairs(SORT_MODES) do
    local mode = mode
    table.insert(entries, { text = SORT_NAMES[mode], checked = GetQuestSortMode() == mode, func = function()
      pfQuest_config["trackerquestsort"] = mode
      tracker.ApplySort()
    end })
  end
  table.insert(entries, "-")
  table.insert(entries, { text = pfQuest_Loc["Expand all"], func = function() SetAllExpanded(1) end })
  table.insert(entries, { text = pfQuest_Loc["Collapse all"], func = function() SetAllExpanded(0) end })
  table.insert(entries, { text = pfQuest_Loc["Lock position"], checked = IsLocked(), func = function()
    pfQuest_config["trackerlock"] = IsLocked() and "0" or "1"
  end })
  table.insert(entries, "-")
  table.insert(entries, { text = pfQuest_Loc["Choose arrow quest"], func = function() pfQuest:ShowArrowMenu() end })
  table.insert(entries, { text = pfQuest_Loc["Settings"], func = function() pfQuestConfig:ShowPage("tracker") end })
  pfQuest:ShowMenu(entries)
end

-- Zeile der Pfeil-Quest kennzeichnen
function tracker.UpdateTargets()
  for _, button in pairs(tracker.buttons) do
    if not button.empty and button.title then tracker.ButtonUpdate(button) end
  end
end

function tracker.ButtonEnter()
  pfMap.highlight = this.title
  tracker.ButtonUpdate(this)
  ShowTooltip()
end

function tracker.ButtonLeave()
  pfMap.highlight = nil
  tracker.ButtonUpdate(this)
  HideTooltip()
end

function tracker.ButtonUpdate(button)
  local button = button or this
  local alpha = tonumber((pfQuest_config["trackeralpha"] or 0.2)) or 0.2

  -- Farbstreifen in der Markerfarbe, Pfeilsymbol fuer das aktuelle Ziel
  local target = pfQuest.route.target
  if target and target.title == button.title then
    button.mark:Show()
    button.icon:SetAlpha(0)
  else
    button.mark:Hide()
    button.icon:SetAlpha(1)
  end
  if button.node then
    button.strip:SetTexture(pfMap.str2rgb(button.title))
  end

  if not button.alpha or button.alpha ~= alpha then
    button.bg:SetTexture(0, 0, 0, alpha)
    button.bg:SetAlpha(alpha)
    button.alpha = alpha
  end

  if pfMap.highlight and pfMap.highlight == button.title then
    if not button.highlight then
      button.bg:SetTexture(1, 1, 1, math.max(0.2, alpha))
      button.bg:SetAlpha(math.max(0.5, alpha))
      button.highlight = true
    end
  elseif button.highlight then
    button.bg:SetTexture(0, 0, 0, alpha)
    button.bg:SetAlpha(alpha)
    button.highlight = nil
  end
end

function tracker.ToggleExpand(button)
  expand_states[button.title] = expand_states[button.title] == 1 and 0 or 1
  manual_expand_states[button.title] = true
  tracker.ButtonEvent(button)
end

function tracker.ButtonClick()
  if arg1 == "RightButton" then
    pfQuest:ShowQuestMenu(this.title, this.node)
  elseif IsShiftKeyDown() then
    -- mark as done if node is quest and not in questlog
    if this.node.questid and not this.node.qlogid and tracker.mode == "GIVER_TRACKING" then
      -- mark as done in history
      pfQuest_history[this.node.questid] = { time(), UnitLevel("player") }
      UIErrorsFrame:AddMessage(
        string.format("The Quest |cffffcc00[%s]|r (id:%s) is now marked as done.", this.title, this.node.questid),
        1,
        1,
        1
      )
    end

    pfMap:DeleteNode(this.node.addon, this.title)
    pfMap:UpdateNodes()

    pfQuest.updateQuestGivers = true
  elseif IsControlKeyDown() then
    -- Karte in der Zone oeffnen, in der die Quest wirklich liegt
    pfQuest:ShowQuestOnMap(this.questid, this.title, this.node.addon)
  elseif pfQuest.route.target and pfQuest.route.target.title == this.title then
    pfQuest.route:ClearTarget()
  elseif tracker.mode == "QUEST_TRACKING" then
    pfQuest.route:SetQuest(this.questid, this.title)
  else
    pfQuest.route.SetTarget({ title = this.title, questid = this.node.questid, addon = this.node.addon })
  end
end

local function trackersort(a, b)
  if a.empty then
    return false
  elseif b.empty then
    return true
  elseif tracker.mode == "QUEST_TRACKING" and GetQuestSortMode() == "zone" and a.zonekey ~= b.zonekey then
    return (a.zonekey or "") < (b.zonekey or "")
  elseif (a.tracked and 1 or -1) ~= (b.tracked and 1 or -1) then
    return (a.tracked and 1 or -1) > (b.tracked and 1 or -1)
  elseif tracker.mode == "QUEST_TRACKING" and GetQuestSortMode() == "distance"
      and (a.distance or DIST_FAR) ~= (b.distance or DIST_FAR) then
    return (a.distance or DIST_FAR) < (b.distance or DIST_FAR)
  elseif (a.level or -1) ~= (b.level or -1) then
    if tracker.mode == "QUEST_TRACKING" and IsLevelSortAscending() then
      return (a.level or -1) < (b.level or -1)
    end
    return (a.level or -1) > (b.level or -1)
  elseif tracker.mode == "QUEST_TRACKING" and (a.distance or DIST_FAR) ~= (b.distance or DIST_FAR) then
    return (a.distance or DIST_FAR) < (b.distance or DIST_FAR)
  elseif (a.perc or -1) ~= (b.perc or -1) then
    return (a.perc or -1) > (b.perc or -1)
  elseif (a.title or "") ~= (b.title or "") then
    return (a.title or "") < (b.title or "")
  else
    return false
  end
end

-- Reusable cache for GetQuestLogLeaderBoard results within a single ButtonEvent
-- call. Avoids calling the API twice per objective (once for progress, once for
-- display). Cleared at the start of each ButtonEvent invocation.
local board_cache = {}

local function GetQuestEnder(questid)
  local data = pfDB["quests"]["data"][questid]
  local names = {}
  for key, db in pairs({ ["U"] = "units", ["O"] = "objects" }) do
    for _, id in pairs(data and data["end"] and data["end"][key] or {}) do
      table.insert(names, pfDB[db]["loc"][id])
    end
  end
  return getn(names) > 0 and table.concat(names, ", ") or UNKNOWN
end

function tracker.ButtonEvent(self)
  local self = self or this
  local title = self.title
  local node = self.node
  local id = self.id
  local qid = self.questid

  self:SetHeight(0)

  -- we got an event on a hidden button
  if not title then
    return
  end
  if self.empty then
    return
  end

  self:SetHeight(entryheight)

  -- initialize and hide all objectives
  self.objectives = self.objectives or {}
  for id, obj in pairs(self.objectives) do
    obj:Hide()
  end

  -- update button icon
  if node.texture then
    self.icon:SetTexture(node.texture)

    local r, g, b = unpack(node.vertex or { 0, 0, 0 })
    if r > 0 or g > 0 or b > 0 then
      self.icon:SetVertexColor(unpack(node.vertex))
    else
      self.icon:SetVertexColor(1, 1, 1, 1)
    end
  elseif pfQuest_config["spawncolors"] == "1" then
    self.icon:SetTexture(pfQuestConfig.path .. "\\img\\available_c")
    self.icon:SetVertexColor(1, 1, 1, 1)
  else
    self.icon:SetTexture(pfQuestConfig.path .. "\\img\\node")
    self.icon:SetVertexColor(pfMap.str2rgb(title))
  end
  self.fold:Hide()

  if tracker.mode == "QUEST_TRACKING" then
    local qlogid = pfQuest.questlog[qid] and pfQuest.questlog[qid].qlogid or 0
    local qtitle, level, tag, header, collapsed, complete = compat.GetQuestLogTitle(qlogid)
    if not qlogid or not qtitle then
      return
    end
    local objectives = GetNumQuestLeaderBoards(qlogid)
    -- A quest button can retain the node texture captured before the client
    -- reports its final state. Refresh the completion icon from the current
    -- quest log on every event; objective-free talk/report quests are ready
    -- by the same rule used by pfQuest's map tooltip and objective state.
    if complete or objectives == 0 then
      self.icon:SetTexture(pfQuestConfig.path .. "\\img\\complete_c")
      self.icon:SetVertexColor(1, 1, 1, 1)
    end
    local watched = IsQuestWatched(qlogid)
    local color = pfQuestCompat.GetDifficultyColor(level)
    local cur, max = 0, 0
    local percent = 0

    -- write expand state
    if not expand_states[title] then
      expand_states[title] = pfQuest_config["trackerexpand"] == "1" and 1 or 0
    end

    local expanded = expand_states[title] == 1 and true or nil

    if objectives and objectives > 0 then
      -- populate cache and compute progress in one pass
      for i = 1, objectives, 1 do
        local text, type, done = GetQuestLogLeaderBoard(i, qlogid)
        board_cache[i] = { text, type, done }
        local _, _, obj, objNum, objNeeded = strfind(gsub(text, "\239\188\154", ":"), "(.*):%s*([%d]+)%s*/%s*([%d]+)")
        if objNum and objNeeded then
          max = max + objNeeded
          cur = cur + objNum
        elseif not done then
          max = max + 1
        end
      end
      -- clear stale entries beyond current objective count
      for i = objectives + 1, table.getn(board_cache) do
        board_cache[i] = nil
      end
    end

    if cur == max or complete then
      cur, max = 1, 1
      percent = 100
    else
      percent = cur / max * 100
    end

    -- Angefangene Quests stehen von selbst offen, bis man sie zuklappt.
    if not manual_expand_states[title] and percent > 0 and percent < 100 then
      expanded = true
      expand_states[title] = 1
    elseif not manual_expand_states[title] and percent == 100 then
      expanded = pfQuest_config["trackerexpand"] == "1"
      expand_states[title] = expanded and 1 or 0
    end
    self.fold.label:SetText(expanded and "-" or "+")
    self.fold:Show()

    -- Fertige Quests und solche ohne Aufgaben nennen die Abgabe. So klappt
    -- bei jeder Quest etwas auf; frueher blieb der Klick dort ohne Wirkung.
    objectives = objectives or 0
    if percent == 100 then
      objectives = objectives + 1
      board_cache[objectives] = { pfQuest_Loc["Turn in"] .. ": " .. GetQuestEnder(qid), nil, nil }
    end

    -- expand button to show objectives
    if expanded then
      self:SetHeight(entryheight + objectives * fontsize)

      for i = 1, objectives, 1 do
        -- read from cache instead of calling GetQuestLogLeaderBoard again
        local entry = board_cache[i]
        local text, _, done = entry[1], entry[2], entry[3]
        local _, _, obj, objNum, objNeeded = strfind(gsub(text, "\239\188\154", ":"), "(.*):%s*([%d]+)%s*/%s*([%d]+)")

        if not self.objectives[i] then
          self.objectives[i] = self:CreateFontString(nil, "HIGH", "GameFontNormal")
          self.objectives[i]:SetFont(pfUI.font_default, fontsize)
          self.objectives[i]:SetJustifyH("LEFT")
          self.objectives[i]:SetPoint("TOPLEFT", 36, -fontsize * i - 6)
          self.objectives[i]:SetPoint("TOPRIGHT", -6, -fontsize * i - 6)
        end

        if done then
          -- Erledigtes tritt zurueck, Offenes bleibt hell
          self.objectives[i]:SetTextColor(0.45, 0.62, 0.45)
          self.objectives[i]:SetText(text)
        elseif objNum and objNeeded then
          local r, g, b = pfMap.tooltip:GetColor(objNum, objNeeded)
          self.objectives[i]:SetTextColor(min(1, r + 0.2), min(1, g + 0.2), min(1, b + 0.2))
          self.objectives[i]:SetText(string.format("%s/%s |cffffffff%s|r", objNum, objNeeded, obj))
        else
          self.objectives[i]:SetTextColor(1, 1, 1)
          self.objectives[i]:SetText(text)
        end

        self.objectives[i]:Show()
      end
    end

    local r, g, b = pfMap.tooltip:GetColor(cur, max)
    local colorperc = string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
    local showlevel = pfQuest_config["trackerlevel"] == "1" and "[" .. (level or "??") .. (tag and "+" or "") .. "] "
      or ""

    self.tracked = watched
    -- The tracker sort uses the numeric quest level. Keep it on the quest
    -- button just as giver entries do, otherwise level-first compares every
    -- quest as an unset value.
    self.level = tonumber(level)
    self.perc = percent
    if percent == 100 then
      self.text:SetText(showlevel .. (title or "") .. " |cff55dd55" .. pfQuest_Loc["ready"] .. "|r")
    elseif percent > 0 then
      self.text:SetText(string.format("%s%s %s%d%%|r", showlevel, title or "", colorperc or "", ceil(percent)))
    else
      self.text:SetText(showlevel .. (title or ""))
    end
    local zone = questZones[title] or ""
    -- die eigene Zone zuerst, danach alphabetisch
    self.zone = zone
    self.zonekey = (zone == GetRealZoneText() and "0" or "1") .. zone
    self.text:SetTextColor(color.r, color.g, color.b)
    self.tooltip =
      pfQuest_Loc["|cff33ffcc<Click>|r Point Arrow Here\n|cff33ffcc<Right-Click>|r All Actions\n|cff33ffcc<Ctrl-Click>|r Show On Map\n|cff33ffcc<Shift-Click>|r Hide Markers"]
  elseif tracker.mode == "GIVER_TRACKING" then
    local level = node.qlvl or node.level or UnitLevel("player")
    local color = pfQuestCompat.GetDifficultyColor(level)

    -- red quests
    if node.qmin and node.qmin > UnitLevel("player") then
      color = { r = 1, g = 0, b = 0 }
    end

    -- detect daily quests
    if node.qmin and node.qlvl and math.abs(node.qmin - node.qlvl) >= 30 then
      level, color = 0, { r = 0.2, g = 0.8, b = 1 }
    end

    local showlevel = pfQuest_config["trackerlevel"] == "1" and "[" .. (level or "??") .. "] " or ""
    self.text:SetTextColor(color.r, color.g, color.b)
    self.text:SetText(showlevel .. title)
    self.level = tonumber(level)
    self.tooltip =
      pfQuest_Loc["|cff33ffcc<Click>|r Point Arrow Here\n|cff33ffcc<Right-Click>|r All Actions\n|cff33ffcc<Ctrl-Click>|r Show On Map\n|cff33ffcc<Shift-Click>|r Mark As Done"]
  elseif tracker.mode == "DATABASE_TRACKING" then
    self.text:SetText(title)
    self.text:SetTextColor(1, 1, 1, 1)
    self.text:SetTextColor(pfMap.str2rgb(title))
    self.tooltip = pfQuest_Loc["|cff33ffcc<Click>|r Point Arrow Here\n|cff33ffcc<Right-Click>|r All Actions\n|cff33ffcc<Ctrl-Click>|r Show On Map\n|cff33ffcc<Shift-Click>|r Hide Markers"]
  end

  -- Mark for sort instead of sorting immediately (deferred)
  tracker.needsSort = true
  tracker:ScheduleLayout()
  if tracker.mode == "QUEST_TRACKING" and tracker.visibleQuests and not tracker.visibleQuests[title] then
    self:Hide()
  else
    self:Show()
  end
end

-- Separate function for layout (only called when needed)
-- Apply tracker presentation once, outside quest-event dispatch. Rows retain
-- their bindings; changing appearance never reloads quest or map data.
function tracker.ApplyAppearance(changes)
  if changes.trackerfontsize then
    local requested = tonumber(pfQuest_config.trackerfontsize)
    fontsize = requested and requested > 0 and requested or 12
    entryheight = ceil(fontsize * 1.6)
  end
  if changes.trackerexpand then
    local expanded = pfQuest_config.trackerexpand == "1" and 1 or 0
    for title in pairs(expand_states) do
      if not manual_expand_states[title] then expand_states[title] = expanded end
    end
  end
  local refreshContent = changes.trackerfontsize or changes.trackerlevel or changes.trackerexpand
  for _, button in pairs(tracker.buttons or {}) do
    if not button.empty and button.title then
      if changes.trackerfontsize then
        button.text:SetFont(pfUI.font_default, fontsize)
        button.dist:SetFont(pfUI.font_default, fontsize - 1)
        for index, objective in pairs(button.objectives or {}) do
          objective:SetFont(pfUI.font_default, fontsize)
          objective:ClearAllPoints()
          objective:SetPoint("TOPLEFT", button, "TOPLEFT", 36, -fontsize * index - 6)
          objective:SetPoint("TOPRIGHT", button, "TOPRIGHT", -6, -fontsize * index - 6)
        end
      end
      if refreshContent then
        button.contentPending = nil
        tracker.ButtonEvent(button)
      end
      tracker.ButtonUpdate(button)
    end
  end
  tracker.DoLayout()
end

function tracker.DoLayout()
  -- Sort all tracker entries if needed
  local grouped = tracker.mode == "QUEST_TRACKING" and GetQuestSortMode() == "zone"
  if tracker.needsSort then
    sort(tracker.buttons, trackersort)
    tracker.needsSort = nil

    -- Sorting moves frame objects between numeric slots. Rebuild the reverse
    -- lookup so later updates address the frame that now owns each title.
    for title in pairs(tracker.buttonByTitle) do
      tracker.buttonByTitle[title] = nil
    end
    for id = 1, getn(tracker.buttons) do
      local button = tracker.buttons[id]
      if button and not button.empty and button.title then
        tracker.buttonByTitle[TrackerTitleKey(button.title)] = id
      end
    end
  end

  local visibleQuests = tracker.mode == "QUEST_TRACKING" and ReadQuestLogVisibility() or nil
  tracker.UpdateHeader()
  tracker.visibleQuests = visibleQuests

  -- resize window and align buttons
  local height = panelheight
  local width = 130
  local limit = max(150, tonumber(pfQuest_config["trackerwidth"]) or 300)
  local group, groups = nil, 0

  for bid = 1, getn(tracker.buttons) do
    local button = tracker.buttons[bid]

    -- Zonenueberschrift
    if grouped and not button.empty and (not visibleQuests or visibleQuests[button.title]) and button.zone ~= group then
      group = button.zone
      groups = groups + 1
      local caption = tracker.groups[groups]
      if not caption then
        caption = tracker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        caption:SetJustifyH("LEFT")
        tracker.groups[groups] = caption
      end
      caption:SetFont(pfUI.font_default, fontsize)
      caption:SetTextColor(1, 0.82, 0)
      caption:SetText(group ~= "" and group or pfQuest_Loc["Other"])
      caption:ClearAllPoints()
      caption:SetPoint("TOPLEFT", tracker, "TOPLEFT", 4, -height - 4)
      caption:Show()
      height = height + fontsize + 6
    end
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", 0, -height)
    button:SetPoint("TOPLEFT", tracker, "TOPLEFT", 0, -height)
    if not button.empty and (not visibleQuests or visibleQuests[button.title]) then
      button:Show()
      height = height + button:GetHeight()

      -- Cache GetStringWidth result (avoid calling twice)
      local distWidth = button.dist:GetText() and button.dist:GetStringWidth() or 0
      local textWidth = button.text:GetStringWidth() + distWidth + 48
      if textWidth > width then
        width = textWidth
      end
      -- Titel endet vor der Entfernung, sonst ueberlappen beide
      button.text:SetPoint("TOPRIGHT", -distWidth - 10, -4)

      for id, objective in pairs(button.objectives) do
        if objective:IsShown() then
          local objWidth = objective:GetStringWidth() + 44
          if objWidth > width then
            width = objWidth
          end
        end
      end
    else
      button:Hide()
    end
  end

  for id = groups + 1, getn(tracker.groups) do tracker.groups[id]:Hide() end

  width = min(width, limit)
  tracker:SetHeight(height)
  tracker:SetWidth(width)
end

function tracker:ScheduleLayout()
  self.layoutAt = GetTime() + 0.05
end

function tracker.ButtonAdd(title, node)
  if not title or not node then
    return
  end

  -- O(1) questid lookup: node.questid is set for all PFQUEST nodes from the DB.
  -- For the rare case it's missing or not in questlog (title-keyed quests), fall
  -- back to the linear scan so correctness is preserved.
  local questid = node.questid
  -- Reset() creates dummy entries without a database node. Resolve those by
  -- title too; otherwise the QUEST_TRACKING guard below rejects every dummy
  -- entry before it can display (notably client-unwatched quests).
  if not questid or not pfQuest.questlog[questid] then
    questid = title
    for qid, data in pairs(pfQuest.questlog) do
      if data.title == title then
        questid = qid
        break
      end
    end
  end

  if tracker.mode == "QUEST_TRACKING" then -- skip everything that isn't in questlog
    if node.addon ~= "PFQUEST" then
      return
    end
    if not pfQuest.questlog or not pfQuest.questlog[questid] then
      return
    end
  elseif tracker.mode == "GIVER_TRACKING" then -- skip everything that isn't a questgiver
    if node.addon ~= "PFQUEST" then
      return
    end
    -- break on already taken quests
    if not pfQuest.questlog or pfQuest.questlog[questid] then
      return
    end
    -- every layer above 2 is not a questgiver
    if not node.layer or node.layer > 2 then
      return
    end
  elseif tracker.mode == "DATABASE_TRACKING" then -- skip everything that isn't db query
    if node.addon ~= "PFDB" then
      return
    end
  end

  local id

  -- O(1) duplicate check via reverse map (replaces linear scan of tracker.buttons)
  local existing = tracker.buttonByTitle[TrackerTitleKey(title)]
  if existing then
    local button = tracker.buttons[existing]
    if node.dummy or not node.texture then
      id = existing -- node icon takes slot
    elseif node.cluster and (not button.node or button.node.texture) then
      id = existing -- cluster icon, acceptable
    else
      return -- no icon update needed
    end
  end

  if not id then
    -- use maxcount + 1 as default id
    id = table.getn(tracker.buttons) + 1

    -- detect a reusable button
    for bid, button in pairs(tracker.buttons) do
      if button.empty then
        id = bid
        break
      end
    end
  end

  -- Das Questlog passt immer ganz hinein, Questgeber und Suchtreffer nicht.
  if id > (tracker.mode == "QUEST_TRACKING" and 40 or 25) then
    return
  end

  -- create one if required
  if not tracker.buttons[id] then
    tracker.buttons[id] = CreateFrame("Button", "pfQuestMapButton" .. id, tracker)
    tracker.buttons[id]:SetHeight(entryheight)

    tracker.buttons[id].bg = tracker.buttons[id]:CreateTexture(nil, "BACKGROUND")
    tracker.buttons[id].bg:SetTexture(1, 1, 1, 0.2)
    tracker.buttons[id].bg:SetAllPoints()
    tracker.buttons[id].bg:SetAlpha(0)

    local row = tracker.buttons[id]
    row.text = row:CreateFontString("pfQuestIDButton", "OVERLAY", "GameFontNormal")
    row.text:SetFont(pfUI.font_default, fontsize)
    row.text:SetJustifyH("LEFT")
    row.text:SetPoint("TOPLEFT", 32, -4)
    row.text:SetPoint("TOPRIGHT", -10, -4)

    row.icon = row:CreateTexture(nil, "BORDER")
    row.icon:SetPoint("TOPLEFT", 17, -4)
    row.icon:SetWidth(12)
    row.icon:SetHeight(12)

    row.strip = row:CreateTexture(nil, "BORDER")
    row.strip:SetPoint("TOPLEFT", 0, -2)
    row.strip:SetPoint("BOTTOMLEFT", 0, 2)
    row.strip:SetWidth(2)

    -- Der Pfeil ersetzt das Symbol der Zeile. Links ausserhalb waere er
    -- unsichtbar, wenn der Tracker am Bildschirmrand steht.
    row.mark = row:CreateTexture(nil, "OVERLAY")
    row.mark:SetTexture(pfQuestConfig.path .. "\\img\\tracker_arrow")
    row.mark:SetVertexColor(1, 0.82, 0)
    row.mark:SetPoint("TOPLEFT", 16, -3)
    row.mark:SetWidth(14)
    row.mark:SetHeight(14)
    row.mark:Hide()

    row.dist = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.dist:SetFont(pfUI.font_default, fontsize - 1)
    row.dist:SetJustifyH("RIGHT")
    row.dist:SetPoint("TOPRIGHT", -4, -4)
    row.dist:SetTextColor(0.75, 0.75, 0.75)

    -- Der ganze linke Streifen klappt, nicht nur das kleine Zeichen: bis zum
    -- Beginn des Titels und auch neben den Aufgaben.
    row.fold = CreateFrame("Button", nil, row)
    row.fold:SetPoint("TOPLEFT", 0, 0)
    row.fold:SetPoint("BOTTOMLEFT", 0, 0)
    row.fold:SetWidth(32)
    row.fold:SetFrameLevel(row:GetFrameLevel() + 2)
    row.fold.label = row.fold:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.fold.label:SetFont(pfUI.font_default, 13)
    row.fold.label:SetTextColor(0.8, 0.8, 0.8)
    row.fold.label:SetPoint("TOPLEFT", 3, -2)
    row.fold.label:SetWidth(14)
    row.fold.label:SetHeight(16)
    row.fold:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.fold:SetScript("OnClick", function()
      local row = this:GetParent()
      if arg1 == "RightButton" then
        pfQuest:ShowQuestMenu(row.title, row.node)
      else
        tracker.ToggleExpand(row)
      end
    end)
    row.fold:SetScript("OnEnter", function() this.label:SetTextColor(1, 0.82, 0) end)
    row.fold:SetScript("OnLeave", function() this.label:SetTextColor(0.8, 0.8, 0.8) end)

    tracker.buttons[id]:RegisterEvent("QUEST_WATCH_UPDATE")
    tracker.buttons[id]:RegisterEvent("QUEST_LOG_UPDATE")
    tracker.buttons[id]:RegisterEvent("QUEST_FINISHED")

    tracker.buttons[id]:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    tracker.buttons[id]:SetScript("OnEnter", tracker.ButtonEnter)
    tracker.buttons[id]:SetScript("OnLeave", tracker.ButtonLeave)
    tracker.buttons[id]:SetScript("OnEvent", function() this.contentPending = true end)
    tracker.buttons[id]:SetScript("OnClick", tracker.ButtonClick)
  end

  -- set required data
  tracker.buttons[id].empty = nil
  tracker.buttons[id].title = title
  tracker.buttons[id].node = node
  tracker.buttons[id].questid = questid

  -- keep reverse map in sync
  tracker.buttonByTitle[TrackerTitleKey(title)] = id

  -- reload button data
  tracker.ButtonEvent(tracker.buttons[id])
  tracker.ButtonUpdate(tracker.buttons[id])
end

function tracker.Reset()
  tracker:SetHeight(panelheight)
  ReadQuestZones()
  for id, button in pairs(tracker.buttons) do
    button.level = nil
    button.title = nil
    button.perc = nil
    button.disttext = nil
    button.dist:SetText("")
    button.empty = true
    button:SetHeight(0)
    button:Hide()
  end
  -- reverse map is only valid while buttons hold titles; clear on full reset
  for k in pairs(tracker.buttonByTitle) do
    tracker.buttonByTitle[k] = nil
  end

  -- add tracked quests
  local _, numQuests = GetNumQuestLogEntries()
  local found = 0

  -- iterate over all quests
  for qlogid = 1, 40 do
    local title, level, tag, header, collapsed, complete = compat.GetQuestLogTitle(qlogid)
    if title and not header then
      local watched = IsQuestWatched(qlogid)
      -- "All Quests" must not depend on the client marking a quest as watched.
      -- Turtle leaves some normal item/object quests (for example Hilary's
      -- Necklace) unwatched, which previously made them disappear after the
      -- tracker reset even though they were active in the quest log.
      local trackingmethod = tonumber(pfQuest_config["trackingmethod"])
      if trackingmethod ~= 5 and (watched or trackingmethod == 1) then
        -- Objective rows can briefly be absent while the client reindexes the
        -- quest log after a turn-in. Use the authoritative completion flag.
        local img = complete
          and pfQuestConfig.path .. "\\img\\complete_c"
          or pfQuestConfig.path .. "\\img\\complete"
        pfQuest.tracker.ButtonAdd(title, { dummy = true, addon = "PFQUEST", texture = img })
      end

      found = found + 1
      if found >= numQuests then
        break
      end
    end
  end
  UpdateQuestDistances()
  -- Note: DoLayout is called by UpdateNodes after all ButtonAdd calls complete
end

-- make global available
pfQuest.tracker = tracker
