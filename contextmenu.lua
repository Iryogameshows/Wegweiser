if WW_Blocked then return end -- Rechtsklick-Menue fuer Tracker, Pfeil und Kartenmarker. Eigenes kleines
-- Fenster statt UIDropDownMenu: das bleibt in 1.12 unter der offenen
-- Weltkarte liegen und schneidet lange Questnamen ab.

local getn, insert = table.getn, table.insert
local max, min = math.max, math.min
local L = pfQuest_Loc
local route = pfQuest.route

local ROW, PADDING = 17, 6

-- faengt den Klick neben das Menue ab
local shield = CreateFrame("Button", nil, UIParent)
shield:Hide()
shield:SetAllPoints(UIParent)
shield:EnableMouse(true)
shield:RegisterForClicks("LeftButtonUp", "RightButtonUp")

local menu = CreateFrame("Frame", "WegweiserMenu", UIParent)
menu:Hide()
menu:EnableMouse(true)
menu:SetClampedToScreen(true)
menu:SetBackdrop({
  bgFile = "Interface\\BUTTONS\\WHITE8X8",
  edgeFile = "Interface\\BUTTONS\\WHITE8X8",
  edgeSize = 1,
  insets = { left = 0, right = 0, top = 0, bottom = 0 },
})
menu:SetBackdropColor(0.07, 0.07, 0.07, 0.95)
menu:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
menu.rows = {}
insert(UISpecialFrames, "WegweiserMenu")

menu:SetScript("OnHide", function() shield:Hide() end)
shield:SetScript("OnClick", function() menu:Hide() end)

local function CreateRow(index)
  local row = CreateFrame("Button", nil, menu)
  row:SetHeight(ROW)
  row:RegisterForClicks("LeftButtonUp")

  row.hover = row:CreateTexture(nil, "BACKGROUND")
  row.hover:SetTexture(1, 1, 1, 0.12)
  row.hover:SetAllPoints()
  row.hover:Hide()

  row.line = row:CreateTexture(nil, "ARTWORK")
  row.line:SetTexture(1, 1, 1, 0.15)
  row.line:SetHeight(1)
  row.line:SetPoint("LEFT", PADDING, 0)
  row.line:SetPoint("RIGHT", -PADDING, 0)

  row.mark = row:CreateTexture(nil, "ARTWORK")
  row.mark:SetWidth(12)
  row.mark:SetHeight(12)
  row.mark:SetPoint("LEFT", PADDING, 0)

  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  row.text:SetFont(pfUI.font_default, 12)
  row.text:SetJustifyH("LEFT")

  row.value = row:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  row.value:SetFont(pfUI.font_default, 11)
  row.value:SetTextColor(0.65, 0.65, 0.65)
  row.value:SetPoint("RIGHT", -PADDING, 0)

  row:SetScript("OnEnter", function() if this.func then this.hover:Show() end end)
  row:SetScript("OnLeave", function() this.hover:Hide() end)
  row:SetScript("OnClick", function()
    local func = this.func
    if not func then return end
    menu:Hide()
    func()
  end)
  menu.rows[index] = row
  return row
end

-- entries: { text, func, header, checked, arrow, value, color } oder "-"
function pfQuest:ShowMenu(entries)
  menu:Hide()

  -- Die Vollbildkarte blendet UIParent aus; dann haengt das Menue an ihr.
  local parent = UIParent
  if WorldMapFrame:IsShown() and not UIParent:IsVisible() then parent = WorldMapFrame end
  for _, frame in ipairs({ shield, menu }) do
    frame:SetParent(parent)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
  end
  shield:SetFrameLevel(300)
  menu:SetFrameLevel(310)

  local width, height = 120, PADDING
  local count = getn(entries)
  for index = 1, count do
    local entry = entries[index]
    local row = menu.rows[index] or CreateRow(index)
    row:SetFrameLevel(311)
    row.hover:Hide()
    row.mark:Hide()
    row.line:Hide()
    row.text:SetText("")
    row.value:SetText("")
    row.func = nil
    row.size = ROW

    if entry == "-" then
      row.line:Show()
      row.size = 7
    else
      row.func = not entry.header and entry.func or nil
      row.text:ClearAllPoints()
      row.text:SetPoint("LEFT", entry.header and PADDING or PADDING + 17, 0)
      row.text:SetText(entry.text)
      row.value:SetText(entry.value or "")
      if entry.header then
        row.text:SetTextColor(1, 0.82, 0)
      elseif entry.color then
        row.text:SetTextColor(entry.color.r, entry.color.g, entry.color.b)
      elseif entry.func then
        row.text:SetTextColor(1, 1, 1)
      else
        row.text:SetTextColor(0.5, 0.5, 0.5)
      end
      if entry.arrow then
        row.mark:SetTexture(pfQuestConfig.path .. "\\img\\tracker_arrow")
        row.mark:SetVertexColor(1, 0.82, 0)
        row.mark:Show()
      elseif entry.checked then
        row.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.mark:SetVertexColor(1, 1, 1)
        row.mark:Show()
      end
      local value = entry.value and entry.value ~= "" and row.value:GetStringWidth() + 16 or 0
      width = max(width, row.text:GetStringWidth() + value + PADDING * 2 + 20)
    end

    row:SetHeight(row.size)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", menu, "TOPLEFT", 1, -height)
    row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -1, -height)
    row:Show()
    height = height + row.size
  end
  for index = count + 1, getn(menu.rows) do menu.rows[index]:Hide() end

  menu:SetWidth(width)
  menu:SetHeight(height + PADDING)

  -- am Mauszeiger, nach der freien Seite hin
  local scale = menu:GetEffectiveScale()
  local x, y = GetCursorPosition()
  x, y = x / scale, y / scale
  local right = parent:GetWidth() * parent:GetEffectiveScale() / scale
  if x + width > right then x = max(0, x - width) end
  if y - height - PADDING < 0 then y = height + PADDING end
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", x, y)

  shield:Show()
  menu:Show()
end

-- [[ Bausteine ]]

local function FindQuest(questid, title)
  for id, data in pairs(pfQuest.questlog or {}) do
    if id == questid or data.title == title then return id, data end
  end
end

function pfQuest:OpenQuestLog(questid, title)
  local _, data = FindQuest(questid, title)
  if not data or not data.qlogid then return end
  HideUIPanel(QuestLogFrame)
  SelectQuestLogEntry(data.qlogid)
  ShowUIPanel(QuestLogFrame)
end

function pfQuest:ShowQuestOnMap(questid, title, addon)
  local info = route:Resolve({ title = title, questid = questid, addon = addon or "PFQUEST" })
  if info and info.entry then
    pfMap:ShowMapID(info.entry.map)
  end
end

local function MarkDone(questid, title)
  pfQuest_history[questid] = { time(), UnitLevel("player") }
  if pfJournal then pfJournal.dirty = true end
  pfMap:DeleteNode("PFQUEST", title)
  pfQuest.updateQuestGivers = true
end

-- Alle Aktionen zu einer Quest, ueberall dieselbe Reihenfolge.
local function AddQuestEntries(entries, title, node, target)
  local id, data = FindQuest(node.questid, title)
  local questid = id or node.questid
  local addon = node.addon or "PFQUEST"
  local selected = route.target and route.target.title == title

  if selected then
    insert(entries, { text = L["Release arrow"], arrow = true, func = function() route:ClearTarget() end })
  else
    insert(entries, { text = L["Point arrow here"], func = function()
      if target then target() elseif data then route:SetQuest(questid, title) else route.SetTarget({ title = title, questid = questid, addon = addon }) end
    end })
  end
  if data then
    local skipped = route:IsSkipped({ questid = questid, title = title })
    insert(entries, { text = L["Skip when arrow picks the nearest"], checked = skipped, func = function()
      if not skipped and selected then route:ClearTarget() end
      route:Skip(questid, title, not skipped)
    end })
  end

  insert(entries, "-")
  local info = route:Resolve({ title = title, questid = questid, addon = addon })
  local place = info and info.entry.map or tonumber(questid) and pfQuest.questinfo:GetZones(tonumber(questid))[1]
  insert(entries, {
    text = L["Show on map"],
    value = place and pfMap:GetMapNameByID(place) or L["no known location"],
    func = place and function() pfMap:ShowMapID(place) end or nil,
  })
  if tonumber(questid) then
    insert(entries, { text = L["Details, rewards and quest chain"], func = function() pfQuest:ShowQuestDetails(tonumber(questid)) end })
  end
  if data then
    insert(entries, { text = L["Open in quest log"], func = function() pfQuest:OpenQuestLog(questid, title) end })
  end
  insert(entries, { text = L["Change color"], func = function() pfMap:ChangeColor(title) end })
  if pfQuest_colors[title] then
    insert(entries, { text = L["Reset color"], func = function()
      pfQuest_colors[title] = nil
      pfMap:RefreshPinColor(title)
      pfMap.queue_update = GetTime()
    end })
  end

  insert(entries, "-")
  if not data and addon == "PFQUEST" and tonumber(questid) then
    insert(entries, { text = L["Mark as done"], func = function() MarkDone(tonumber(questid), title) end })
  end
  insert(entries, { text = L["Hide markers"], func = function()
    if selected then route:ClearTarget() end
    pfMap:DeleteNode(addon, title)
    pfMap:UpdateNodes()
  end })
end

function pfMap:NodeMenu(frame)
  local titles = {}
  for title in pairs(frame.node or {}) do insert(titles, title) end
  if getn(titles) == 0 then return end
  table.sort(titles)

  -- `this` und die Bindung des Markers koennen sich bis zum Klick aendern
  local pins = {}
  for _, title in ipairs(titles) do
    local pinned = { node = frame.node, addon = frame.addon, mapid = frame.mapid, mapcoord = frame.mapcoord, title = title }
    pins[title] = function() route.SetTarget(pinned, title) end
  end

  local entries = {}
  if getn(titles) == 1 then
    insert(entries, { text = titles[1], header = true })
    AddQuestEntries(entries, titles[1], frame.node[titles[1]], pins[titles[1]])
  else
    insert(entries, { text = L["Point arrow here"], header = true })
    for _, title in ipairs(titles) do
      insert(entries, {
        text = title,
        arrow = route.target and route.target.title == title,
        func = pins[title],
      })
    end
    if route.target then
      insert(entries, "-")
      insert(entries, { text = L["Release arrow"], func = function() route:ClearTarget() end })
    end
  end
  pfQuest:ShowMenu(entries)
end

function pfQuest:ShowQuestMenu(title, node, target)
  local entries = { { text = title, header = true } }
  AddQuestEntries(entries, title, node, target)
  pfQuest:ShowMenu(entries)
end

function pfQuest:ShowArrowMenu()
  local entries = { { text = L["Arrow follows"], header = true } }
  insert(entries, {
    text = L["Nearest objective"],
    arrow = not route.target,
    func = function() route:ClearTarget() end,
  })
  insert(entries, "-")

  local listed
  for _, quest in ipairs(route:GetQuestList()) do
    local quest = quest
    local selected = route.target and (route.target.questid == quest.questid or route.target.title == quest.title)
    listed = listed or selected
    insert(entries, {
      text = quest.title .. (quest.skipped and " |cff888888(" .. L["skipped"] .. ")|r" or ""),
      arrow = selected,
      color = pfQuestCompat.GetDifficultyColor(quest.level or 1),
      value = (quest.complete and "|cff55dd55" .. L["ready"] .. "|r  " or "") .. route:FormatDistance(quest.info),
      func = quest.info and function() route:SetQuest(quest.questid, quest.title) end or nil,
    })
  end
  if route.target and not listed then
    insert(entries, { text = route.target.title, arrow = true, func = function() end })
  end

  insert(entries, "-")
  if next(pfQuest_config["arrowskip"] or {}) then
    insert(entries, { text = L["Stop skipping quests"], func = function()
      pfQuest_config["arrowskip"] = {}
      route.recalculate = true
      if pfQuest.tracker.UpdateTargets then pfQuest.tracker.UpdateTargets() end
    end })
  end
  insert(entries, { text = L["Hide arrow"], func = function()
    pfQuest_config["arrow"] = "0"
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. L["Arrow hidden. Type /ww arrow to show it again."])
  end })
  insert(entries, { text = L["Settings"], func = function() pfQuestConfig:ShowPage("arrow") end })
  pfQuest:ShowMenu(entries)
end
