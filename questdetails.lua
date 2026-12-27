if WW_Blocked then return end
-- Fenster zu einer Quest: Aufgaben, Text, Belohnungen und die ganze Kette.

local getn, insert = table.getn, table.insert
local L = pfQuest_Loc
local info = pfQuest.questinfo
local WIDTH = 330

local frame = CreateFrame("Frame", "WegweiserQuestDetails", UIParent)
frame:Hide()
frame:SetWidth(WIDTH + 30)
frame:SetHeight(480)
frame:SetPoint("CENTER", 0, 0)
frame:SetFrameStrata("FULLSCREEN_DIALOG")
frame:SetFrameLevel(100)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
info:SkinPanel(frame)
insert(UISpecialFrames, "WegweiserQuestDetails")
frame:SetScript("OnMouseDown", function() this:StartMoving() end)
frame:SetScript("OnMouseUp", function() this:StopMovingOrSizing() end)

frame.scroll = pfUI.api.CreateScrollFrame("WegweiserQuestDetailsScroll", frame)
frame.scroll:SetPoint("TOPLEFT", 10, -30)
frame.scroll:SetPoint("BOTTOMRIGHT", -6, 40)
frame.content = pfUI.api.CreateScrollChild("WegweiserQuestDetailsContent", frame.scroll)
frame.content:SetWidth(WIDTH)

frame.arrow = CreateFrame("Button", nil, frame)
frame.arrow:SetPoint("BOTTOMLEFT", 10, 10)
frame.arrow:SetWidth(150)
frame.arrow:SetHeight(22)
frame.arrow.text = frame.arrow:CreateFontString(nil, "OVERLAY", "GameFontWhite")
frame.arrow.text:SetFont(pfUI.font_default, 12)
frame.arrow.text:SetAllPoints()
frame.arrow.text:SetText(L["Point arrow here"])
pfUI.api.SkinButton(frame.arrow)
frame.arrow:SetScript("OnClick", function() pfQuest:PointToQuest(frame.questid) end)

local rows, used, y = {}, 0, 0

local function GetRow()
  used = used + 1
  local row = rows[used]
  if not row then
    row = CreateFrame("Button", nil, frame.content)
    row:SetWidth(WIDTH)
    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetTexture(1, 1, 1, 0.1)
    row.hover:SetAllPoints()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(24)
    row.icon:SetHeight(24)
    row.icon:SetPoint("LEFT", 2, 0)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.text:SetFont(pfUI.font_default, 12)
    row.text:SetJustifyH("LEFT")
    row.value = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.value:SetFont(pfUI.font_default, 10)
    row.value:SetPoint("RIGHT", -8, 0)

    row:SetScript("OnClick", function()
      if this.questid then
        pfQuest:ShowQuestDetails(this.questid)
      elseif this.item and IsShiftKeyDown() and ChatFrameEditBox:IsVisible() and GetItemInfo(this.item) then
        ChatFrameEditBox:Insert(info:GetItemLink(this.item))
      end
    end)
    row:SetScript("OnEnter", function()
      if not this.questid and not this.item then return end
      this.hover:Show()
      -- Nur bekannte Gegenstaende verlinken: eine Anfrage nach unbekannten
      -- kann den 1.12-Client vom Server trennen.
      if this.item and GetItemInfo(this.item) then
        local tooltip = info:GetTooltip()
        tooltip:SetOwner(this, "ANCHOR_RIGHT")
        tooltip:SetHyperlink("item:" .. this.item .. pfQuestCompat.itemsuffix)
        tooltip:Show()
      end
    end)
    row:SetScript("OnLeave", function()
      this.hover:Hide()
      info:GetTooltip():Hide()
    end)
    rows[used] = row
  end
  row.item, row.questid = nil, nil
  row.icon:Hide()
  row.hover:Hide()
  row.value:SetText("")
  row.text:ClearAllPoints()
  row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -y)
  row:Show()
  return row
end

local function AddText(text, r, g, b, gap)
  if not text or text == "" then return end
  local row = GetRow()
  row.text:SetPoint("TOPLEFT", 0, 0)
  row.text:SetWidth(WIDTH - 12)
  row.text:SetHeight(0) -- Hoehe ergibt sich aus dem Umbruch
  row.text:SetText(text)
  row.text:SetTextColor(r, g, b)
  local height = math.max(12, row.text:GetHeight())
  row:SetHeight(height)
  row:EnableMouse(false)
  y = y + height + (gap or 3)
end

local function AddCaption(text)
  y = y + 8
  AddText(text, 1, 0.82, 0, 4)
end

local function AddItem(entry)
  local item, count = info:UnpackReward(entry)
  local name, color, texture = info:GetItem(item)
  local row = GetRow()
  row:SetHeight(28)
  row:EnableMouse(true)
  row.item = item
  row.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.icon:Show()
  row.text:SetPoint("LEFT", 32, 0)
  row.text:SetWidth(WIDTH - 60)
  row.text:SetHeight(14)
  row.text:SetText(name .. (count > 1 and " x" .. count or ""))
  row.text:SetTextColor(color.r, color.g, color.b)
  y = y + 28
end

local function AddChain(node, depth)
  if used > 150 then return end
  local row = GetRow()
  local state = info.states[node.state]
  row:SetHeight(17)
  row:EnableMouse(true)
  row.questid = node.id
  row.value:SetText(state[1])
  row.value:SetTextColor(state[2], state[3], state[4])
  local left = math.min(depth, 6) * 10
  row.text:SetPoint("LEFT", left, 0)
  row.text:SetWidth(WIDTH - left - row.value:GetStringWidth() - 20)
  row.text:SetHeight(14)
  row.text:SetText((node.level > 0 and "[" .. node.level .. "] " or "") .. info:GetTitle(node.id))
  if node.id == frame.questid then
    row.text:SetTextColor(1, 0.82, 0)
  else
    row.text:SetTextColor(0.85, 0.85, 0.85)
  end
  y = y + 17
  for _, child in ipairs(node.children) do AddChain(child, depth + 1) end
end

function pfQuest:ShowQuestDetails(id)
  local loc, data = pfDB["quests"]["loc"][id], pfDB["quests"]["data"][id]
  if not loc or type(data) ~= "table" then return end
  frame.questid = id
  used, y = 0, 0

  frame.caption:SetText((data["lvl"] and "[" .. data["lvl"] .. "] " or "") .. (loc["T"] or UNKNOWN))
  local state = info.states[info:GetState(id) or "closed"]
  AddText(state[1] .. (data["min"] and "   |cffaaaaaa" .. L["Required Level"] .. " " .. data["min"] .. "|r" or ""), state[2], state[3], state[4])
  AddText(loc["O"] and pfDatabase:FormatQuestText(loc["O"]), 1, 1, 1)

  local active = pfQuest.questlog[id]
  for index = 1, active and GetNumQuestLeaderBoards(active.qlogid) or 0 do
    local text, _, done = GetQuestLogLeaderBoard(index, active.qlogid)
    if done then AddText(text, 0.45, 0.75, 0.45) else AddText(text, 1, 0.9, 0.6) end
  end

  local rewards = WW_QuestRewards[id]
  if rewards then
    AddCaption(L["Rewards"])
    if (rewards.xp or 0) > 0 then AddText(L["Experience"] .. ": " .. rewards.xp, 1, 1, 1) end
    if (rewards.mml or 0) > 0 then AddText(L["Money at max level"] .. ": " .. info:FormatMoney(rewards.mml), 1, 1, 1) end
    if rewards.reward then
      AddText(L["You receive"], 0.75, 0.75, 0.75)
      for _, entry in ipairs(rewards.reward) do AddItem(entry) end
    end
    if rewards.choice then
      AddText(L["Choose one"], 0.75, 0.75, 0.75)
      for _, entry in ipairs(rewards.choice) do AddItem(entry) end
    end
  end

  local chain = info:GetChain(id)
  if chain and getn(chain.children) > 0 then
    AddCaption(L["Quest chain"])
    AddChain(chain, 0)
  end

  if loc["D"] and loc["D"] ~= "" then
    AddCaption(L["Description"])
    AddText(pfDatabase:FormatQuestText(loc["D"]), 0.75, 0.75, 0.75)
  end

  for index = used + 1, getn(rows) do rows[index]:Hide() end
  frame.content:SetHeight(math.max(1, y))
  frame.scroll:SetVerticalScroll(0)

  frame:SetParent(info:GetWindowParent())
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetFrameLevel(100)
  if info:GetState(id) == "done" then frame.arrow:Hide() else frame.arrow:Show() end
  frame:Show()
end
