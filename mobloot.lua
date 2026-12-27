if WW_Blocked then return end
-- Beute von Gegnern: die besten Zeilen im Tooltip, die ganze Liste im Fenster
-- (Strg+Alt ueber dem Gegner oder /ww loot).

local getn, insert, sort = table.getn, table.insert, table.sort
local L = pfQuest_Loc
local info = pfQuest.questinfo

-- Zwei Reittiere fehlen in der Datenbank mit ihrer Quelle (aus pfExtend).
for item, unit in pairs({ [30017] = 10184, [30018] = 60748 }) do
  local data = pfDB["items"]["data"][item]
  if type(data) == "table" and not data["U"] then data["U"] = { [unit] = 2.5 } end
end

-- Ein Name kann fuer mehrere Gegner stehen. Es zaehlt, wer in der eigenen
-- Zone vorkommt; kennt die Datenbank dort keinen, gelten alle.
local cache, cached = {}, 0
local function GetLoot(name)
  local zone = pfQuest.route:GetPlayer()
  local key = name .. ":" .. (zone or 0)
  if cache[key] then return cache[key] end
  if cached > 60 then cache, cached = {}, 0 end

  local here, all = {}, {}
  for id in pairs(pfDatabase:GetIDByName(name, "units") or {}) do
    insert(all, id)
    local unit = pfDB["units"]["data"][id]
    for _, coord in pairs(unit and unit["coords"] or {}) do
      if coord[3] == zone then insert(here, id) break end
    end
  end

  local list, seen = {}, {}
  for _, id in ipairs(getn(here) > 0 and here or all) do
    for _, drop in ipairs(pfQuestLoot.GetDrops(id)) do
      local known = seen[drop.item]
      if not known then
        known = { item = drop.item, chance = drop.chance }
        seen[drop.item] = known
        insert(list, known)
      elseif drop.chance > known.chance then
        known.chance = drop.chance
      end
    end
  end
  cache[key] = list
  cached = cached + 1
  return list
end

local function IsFavorite(item)
  return pfBrowser_fav and pfBrowser_fav["items"] and pfBrowser_fav["items"][item] and true or nil
end

-- Favoriten immer zuerst
local function SortLoot(list, mode)
  for _, drop in ipairs(list) do
    drop.favorite = IsFavorite(drop.item)
    drop.name, drop.color, drop.texture, drop.quality = info:GetItem(drop.item)
  end
  sort(list, function(a, b)
    if a.favorite ~= b.favorite then return a.favorite and true or false end
    if mode == "quality" and (a.quality or -1) ~= (b.quality or -1) then return (a.quality or -1) > (b.quality or -1) end
    if mode ~= "name" and a.chance ~= b.chance then return a.chance > b.chance end
    if a.name ~= b.name then return a.name < b.name end
    return a.item < b.item
  end)
end

local function FormatChance(chance)
  if chance <= 0 then return "?" end
  return string.format(chance < 1 and "%.2f%%" or "%.1f%%", chance)
end

-- [[ Fenster ]]

local frame = CreateFrame("Frame", "WegweiserLoot", UIParent)
frame:Hide()
frame:SetWidth(330)
frame:SetHeight(420)
frame:SetPoint("CENTER", 260, 0)
frame:SetFrameStrata("DIALOG")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
info:SkinPanel(frame)
insert(UISpecialFrames, "WegweiserLoot")
frame:SetScript("OnMouseDown", function() this:StartMoving() end)
frame:SetScript("OnMouseUp", function() this:StopMovingOrSizing() end)

local modes = { { "chance", L["Chance"] }, { "quality", L["Quality"] }, { "name", L["Name"] } }
frame.mode = "chance"
frame.tabs = {}
for index, mode in ipairs(modes) do
  local key = mode[1]
  local tab = CreateFrame("Button", nil, frame)
  tab:SetPoint("TOPLEFT", 8 + (index - 1) * 76, -28)
  tab:SetWidth(72)
  tab:SetHeight(18)
  tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  tab.text:SetFont(pfUI.font_default, 11)
  tab.text:SetAllPoints()
  tab.text:SetText(mode[2])
  tab.key = key
  pfUI.api.SkinButton(tab)
  tab:SetScript("OnClick", function()
    frame.mode = key
    frame:Fill()
  end)
  frame.tabs[index] = tab
end

local function CreateRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.hover = row:CreateTexture(nil, "BACKGROUND")
  row.hover:SetTexture(1, 1, 1, 0.1)
  row.hover:SetAllPoints()
  row.hover:Hide()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("LEFT", 2, 0)
  row.icon:SetWidth(20)
  row.icon:SetHeight(20)
  row.chance = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.chance:SetFont(pfUI.font_default, 11)
  row.chance:SetPoint("RIGHT", -4, 0)
  row.fav = row:CreateTexture(nil, "ARTWORK")
  row.fav:SetTexture(pfQuestConfig.path .. "\\img\\fav")
  row.fav:SetPoint("RIGHT", -52, 0)
  row.fav:SetWidth(12)
  row.fav:SetHeight(12)
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.text:SetFont(pfUI.font_default, 12)
  row.text:SetJustifyH("LEFT")
  row.text:SetHeight(14)
  row.text:SetPoint("LEFT", 28, 0)
  row.text:SetPoint("RIGHT", -68, 0)

  row:SetScript("OnEnter", function()
    this.hover:Show()
    GameTooltip:SetOwner(this, "ANCHOR_LEFT")
    if GetItemInfo(this.entry.item) then
      GameTooltip:SetHyperlink("item:" .. this.entry.item .. pfQuestCompat.itemsuffix)
    else
      GameTooltip:SetText(this.entry.name, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click: all sources on the map"], 0.6, 0.6, 0.6)
    GameTooltip:AddLine(L["Right-Click: mark as favorite"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function()
    this.hover:Hide()
    GameTooltip:Hide()
  end)
  row:SetScript("OnClick", function()
    local drop = this.entry
    if arg1 == "RightButton" then
      pfBrowser_fav["items"][drop.item] = not IsFavorite(drop.item) and drop.name or nil
      frame:Fill(true)
    elseif IsShiftKeyDown() then
      if ChatFrameEditBox:IsVisible() and GetItemInfo(drop.item) then
        ChatFrameEditBox:Insert(info:GetItemLink(drop.item))
      end
    else
      local maps = pfDatabase:SearchItemID(drop.item, { ["addon"] = "PFDB" }, {}, { ["U"] = true, ["O"] = true, ["V"] = true })
      pfMap:ShowMapID(pfDatabase:GetBestMap(maps))
    end
  end)
  return row
end

local function UpdateRow(row, drop)
  row.icon:SetTexture(drop.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
  row.text:SetText(drop.name)
  row.text:SetTextColor(drop.color.r, drop.color.g, drop.color.b)
  row.chance:SetText(FormatChance(drop.chance))
  row.chance:SetTextColor(pfMap.tooltip:GetColor(math.min(100, drop.chance), 100))
  if drop.favorite then row.fav:Show() else row.fav:Hide() end
end

frame.list = info:CreateList(frame, 23, CreateRow, UpdateRow)
frame.list:SetPoint("TOPLEFT", 6, -52)
frame.list:SetPoint("BOTTOMRIGHT", -4, 6)

function frame:Fill(keep)
  SortLoot(self.loot, self.mode)
  for _, tab in ipairs(self.tabs) do
    if tab.key == self.mode then tab.text:SetTextColor(1, 0.82, 0) else tab.text:SetTextColor(1, 1, 1) end
  end
  self.caption:SetText(self.unit .. "  |cffaaaaaa" .. getn(self.loot) .. " " .. L["items"] .. "|r")
  self.list:SetData(self.loot, keep)
end

-- Sichtbare, noch unbekannte Gegenstaende nach und nach beim Server
-- erfragen, damit Name, Farbe und Bild nachkommen (hoechstens 2 je Sekunde).
frame:SetScript("OnUpdate", function()
  if (this.tick or 0) > GetTime() then return end
  this.tick = GetTime() + 0.5
  local learned, asked
  for _, row in ipairs(this.list.rows) do
    if row:IsShown() and not row.entry.quality then
      if GetItemInfo(row.entry.item) then
        learned = true
      elseif not asked then
        asked = pfQuestLoot.RequestItemData(row.entry.item)
      end
    end
  end
  if learned then
    for _, drop in ipairs(this.loot) do
      drop.name, drop.color, drop.texture, drop.quality = info:GetItem(drop.item)
    end
    this.list:Refresh()
  end
end)

local function ShowLoot(name)
  local loot = GetLoot(name)
  if getn(loot) == 0 then return nil end
  -- eigene Kopie: der Tooltip sortiert dieselbe Liste anders
  frame.unit, frame.loot = name, {}
  for _, drop in ipairs(loot) do insert(frame.loot, { item = drop.item, chance = drop.chance }) end
  frame:Fill()
  frame:Show()
  return true
end

function pfQuest:ShowUnitLoot(unit)
  local name = UnitName(unit)
  if not name or UnitIsPlayer(unit) or not ShowLoot(name) then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. L["No known loot. Target a creature first."])
  end
end

-- [[ Tooltip ]]

local pending, current
local function AddLoot(name)
  local loot = GetLoot(name)
  local minimum = tonumber(pfQuest_config["lootquality"]) or 0
  local limit = tonumber(pfQuest_config["lootlines"]) or 5
  if getn(loot) == 0 then return end
  SortLoot(loot, "chance")

  local shown, more = 0, 0
  for _, drop in ipairs(loot) do
    -- unbekannte Qualitaet nicht verschweigen
    if not drop.quality or drop.quality >= minimum or drop.favorite then
      if shown < limit then
        if shown == 0 then GameTooltip:AddLine(" ") end
        shown = shown + 1
        GameTooltip:AddDoubleLine((drop.favorite and "* " or "") .. drop.name, FormatChance(drop.chance),
          drop.color.r, drop.color.g, drop.color.b, 0.8, 0.8, 0.8)
      else
        more = more + 1
      end
    end
  end
  if more > 0 then
    GameTooltip:AddLine(string.format(L["%d more: Ctrl+Alt"], more), 0.55, 0.55, 0.55)
  end
  if shown > 0 then GameTooltip:Show() end
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
watcher:SetScript("OnEvent", function()
  pending, current = nil, nil
  if not UnitExists("mouseover") or UnitIsPlayer("mouseover") or UnitPlayerControlled("mouseover") then return end
  pending = UnitName("mouseover")
  current = pending
end)
-- Der Client fuellt den Tooltip erst nach der Meldung, deshalb ein Bild
-- spaeter anhaengen.
watcher:SetScript("OnUpdate", function()
  if not current then return end
  if not GameTooltip:IsVisible() or not UnitExists("mouseover") then return end
  if pending then
    local name = pending
    pending = nil
    if pfQuest_config["loottips"] ~= "0" then AddLoot(name) end
  end
  if IsControlKeyDown() and IsAltKeyDown() then
    if not this.held then ShowLoot(current) end
    this.held = true
  else
    this.held = nil
  end
end)
