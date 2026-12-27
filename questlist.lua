if WW_Blocked then return end
-- Questliste auf der Weltkarte: alle Quests der gezeigten Zone, nach Ketten
-- eingerueckt. Liegt innerhalb der Karte, weil daneben bei Vollbild kein
-- Platz ist.

local getn, insert = table.getn, table.insert
local min, max = math.min, math.max
local L = pfQuest_Loc
local info = pfQuest.questinfo
local INDENT, MAX_INDENT = 12, 6

local toggle = CreateFrame("Button", "WegweiserQuestListButton", WorldMapFrame)
toggle:SetFrameStrata("FULLSCREEN_DIALOG")
toggle:SetPoint("BOTTOMRIGHT", WorldMapButton, "BOTTOMRIGHT", -6, 6)
toggle:SetWidth(90)
toggle:SetHeight(22)
toggle.text = toggle:CreateFontString(nil, "OVERLAY", "GameFontWhite")
toggle.text:SetFont(pfUI.font_default, 12)
toggle.text:SetAllPoints()
toggle.text:SetText(L["Quest List"])
pfUI.api.SkinButton(toggle)

local frame = CreateFrame("Frame", "WegweiserQuestList", WorldMapFrame)
frame:Hide()
frame:SetFrameStrata("FULLSCREEN_DIALOG")
frame:SetWidth(310)
frame:SetPoint("TOPRIGHT", WorldMapButton, "TOPRIGHT", -6, -46)
frame:SetPoint("BOTTOMRIGHT", WorldMapButton, "BOTTOMRIGHT", -6, 32)
info:SkinPanel(frame)
frame.count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
frame.count:SetFont(pfUI.font_default, 11)
frame.count:SetTextColor(0.65, 0.65, 0.65)
frame.count:SetPoint("TOPLEFT", 8, -25)

local folded = {} -- vom Spieler gesetzt: true zu, false offen

local function IsExpanded(node)
  if folded[node.id] ~= nil then return not folded[node.id] end
  -- von selbst offen: Ketten, an denen man gerade ist
  return node.active or (node.state == "done" and node.open)
end

local function RowTooltip()
  pfDatabase:ShowExtendedTooltip(this.entry.node.id, info:GetTooltip(), this, "ANCHOR_LEFT")
end

local function CreateRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.hover = row:CreateTexture(nil, "BACKGROUND")
  row.hover:SetTexture(1, 1, 1, 0.1)
  row.hover:SetAllPoints()
  row.hover:Hide()

  row.state = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.state:SetFont(pfUI.font_default, 10)
  row.state:SetPoint("RIGHT", -2, 0)
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.text:SetFont(pfUI.font_default, 12)
  row.text:SetJustifyH("LEFT")
  row.text:SetHeight(14)

  row.fold = CreateFrame("Button", nil, row)
  row.fold:SetPoint("TOPLEFT", 0, 0)
  row.fold:SetPoint("BOTTOMLEFT", 0, 0)
  row.fold.label = row.fold:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.fold.label:SetFont(pfUI.font_default, 13)
  row.fold.label:SetTextColor(0.85, 0.85, 0.85)
  row.fold.label:SetPoint("RIGHT", -4, 0)
  row.fold:SetScript("OnClick", function()
    local node = this:GetParent().entry.node
    folded[node.id] = IsExpanded(node) and true or false
    frame:Fill(true)
  end)

  row:SetScript("OnEnter", function()
    this.hover:Show()
    RowTooltip()
  end)
  row:SetScript("OnLeave", function()
    this.hover:Hide()
    info:GetTooltip():Hide()
  end)
  row:SetScript("OnClick", function()
    local id = this.entry.node.id
    if arg1 == "RightButton" then
      pfQuest:ShowQuestMenu(info:GetTitle(id), { questid = id, addon = "PFQUEST" }, function() pfQuest:PointToQuest(id) end)
    elseif this.entry.node.state == "done" then
      pfQuest:ShowQuestDetails(id)
    elseif pfQuest:PointToQuest(id) then
      local resolved = pfQuest.route.resolved
      local map = resolved and resolved.entry and resolved.entry.map
      if map and map ~= frame.zone then pfMap:ShowMapID(map) else pfMap:UpdateNodes() end
    end
  end)
  return row
end

local function UpdateRow(row, entry)
  local node = entry.node
  local state = info.states[node.state]
  local left = min(entry.depth, MAX_INDENT) * INDENT + 16
  row.fold:SetWidth(left)
  if getn(node.children) > 0 then
    row.fold.label:SetText(IsExpanded(node) and "-" or "+")
    row.fold:Show()
  else
    row.fold:Hide()
  end

  local label = state[1]
  if node.state == "level" then label = label .. " " .. pfDB["quests"]["data"][node.id]["min"] end
  row.state:SetText(label)
  row.state:SetTextColor(state[2], state[3], state[4])
  row.text:ClearAllPoints()
  row.text:SetPoint("LEFT", left, 0)
  row.text:SetPoint("RIGHT", -row.state:GetStringWidth() - 8, 0)
  row.text:SetText((node.level > 0 and "[" .. node.level .. "] " or "") .. info:GetTitle(node.id))
  if node.state == "done" or node.state == "closed" or node.state == "skill" then
    row.text:SetTextColor(0.5, 0.5, 0.5)
  else
    local color = pfQuestCompat.GetDifficultyColor(node.level)
    row.text:SetTextColor(color.r, color.g, color.b)
  end
end

frame.list = info:CreateList(frame, 18, CreateRow, UpdateRow)
frame.list:SetPoint("TOPLEFT", 6, -42)
frame.list:SetPoint("BOTTOMRIGHT", -4, 6)

function frame:Fill(keep)
  local rows, total, done = {}, 0, 0
  local showdone = pfQuest_config["listdone"] ~= "0"
  local function Add(nodes, depth, visible)
    for _, node in ipairs(nodes) do
      total = total + 1
      if node.state == "done" then done = done + 1 end
      -- Ist noch etwas offen, bleibt die Vorgaengerin als Ast stehen.
      local show = visible and (showdone or node.open)
      if show then insert(rows, { node = node, depth = depth }) end
      Add(node.children, depth + 1, show and IsExpanded(node))
    end
  end
  Add(self.tree or {}, 0, true)
  self.count:SetText(total > 0 and string.format(L["%d of %d quests done"], done, total) or L["No quests known here"])
  self.list:SetData(rows, keep)
end

local function Load()
  local zone = pfQuest.route:GetDisplayedMap()
  local keep = zone == frame.zone
  frame.zone = zone
  frame.dirty = nil
  frame.tree = zone and info:GetZoneTree(zone) or {}
  frame.caption:SetText(zone and pfMap:GetMapNameByID(zone) or L["Choose a zone"])
  frame:Fill(keep)
end

function pfQuest:RefreshQuestList()
  if pfQuest_config["maplist"] == "0" then
    toggle:Hide()
    frame:Hide()
  else
    toggle:Show()
  end
  if frame:IsShown() then frame:Fill(true) end
end

function pfQuest:ToggleQuestList()
  if WorldMapFrame:IsShown() and frame:IsShown() then
    pfQuest_config["maplistopen"] = nil
    frame:Hide()
    return
  end
  if not WorldMapFrame:IsShown() then ToggleWorldMap() end
  pfQuest_config["maplistopen"] = "1"
  frame:Show()
end

toggle:SetScript("OnClick", function() pfQuest:ToggleQuestList() end)
frame.close:SetScript("OnClick", function() pfQuest:ToggleQuestList() end)
frame:SetScript("OnShow", function() this.dirty = 0 end)

-- Questlog- und Kartenmeldungen kommen gebuendelt; gebaut wird einmal danach
-- und nur, solange die Liste offen ist.
frame:RegisterEvent("WORLD_MAP_UPDATE")
frame:RegisterEvent("QUEST_LOG_UPDATE")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function()
  if event == "PLAYER_ENTERING_WORLD" then
    pfQuest:RefreshQuestList()
    if pfQuest_config["maplistopen"] == "1" and pfQuest_config["maplist"] ~= "0" then this:Show() end
  elseif event == "WORLD_MAP_UPDATE" then
    if this:IsShown() and pfQuest.route:GetDisplayedMap() ~= this.zone then this.dirty = 0 end
  elseif this:IsShown() then
    this.dirty = this.dirty or GetTime() + 0.5
  end
end)
frame:SetScript("OnUpdate", function()
  if this.dirty and this.dirty <= GetTime() then Load() end
end)
