if WW_Blocked then return end
-- Questketten, Zonen, Zustand und Belohnungen. Ersetzt den Datenteil von
-- pfExtend. Die Verzeichnisse entstehen beim ersten Gebrauch im Speicher;
-- pfExtend schrieb sie bei jedem Abmelden mit 5,5 MB in den Spielstand.

local pairs, ipairs, type, tonumber = pairs, ipairs, type, tonumber
local getn, insert, sort = table.getn, table.insert, table.sort
local floor, mod, min, max = math.floor, math.mod, math.min, math.max
local strfind, format = string.find, string.format
local L = pfQuest_Loc

local info = {}
pfQuest.questinfo = info

-- Gegenstaende, die ueberall fallen, gehoeren in keine Zonenliste.
local MAX_ITEM_ZONES = 3

info.states = {
  active = { L["active"], 0.35, 0.9, 0.35 },
  available = { L["available"], 1, 0.82, 0 },
  item = { L["starts from an item"], 1, 0.82, 0 },
  event = { L["event"], 0.4, 0.7, 1 },
  level = { L["level"], 1, 0.4, 0.3 },
  prereq = { L["earlier quest first"], 1, 0.6, 0.35 },
  skill = { L["profession"], 0.6, 0.6, 0.6 },
  closed = { L["not available"], 0.6, 0.6, 0.6 },
  done = { L["done"], 0.5, 0.5, 0.5 },
}

function info:GetTitle(id)
  local loc = pfDB["quests"]["loc"][id]
  return loc and loc["T"]
end

local function GetPrerequisites(id)
  local data = pfDB["quests"]["data"][id]
  if type(data) ~= "table" then return nil end
  local all = data["preall"] or (pfDB["quests"]["preall"] and pfDB["quests"]["preall"][id])
  return all or data["pre"], all and true or nil
end

-- [[ Verzeichnisse ]]

local function AddZones(zones, kind, id)
  local data = pfDB[kind]["data"][id]
  for _, coord in pairs(type(data) == "table" and data["coords"] or {}) do
    if coord[3] then zones[coord[3]] = true end
  end
end

local function AddItemZones(zones, item)
  local data = pfDB["items"]["data"][item]
  if type(data) ~= "table" then return end
  for unit in pairs(data["U"] or {}) do AddZones(zones, "units", unit) end
  for unit in pairs(data["V"] or {}) do AddZones(zones, "units", unit) end
  for object in pairs(data["O"] or {}) do AddZones(zones, "objects", object) end
  for ref in pairs(data["R"] or {}) do
    local refs = pfDB["refloot"]["data"][ref]
    for unit in pairs(refs and refs["U"] or {}) do AddZones(zones, "units", unit) end
    for object in pairs(refs and refs["O"] or {}) do AddZones(zones, "objects", object) end
  end
end

-- Zonen, in denen eine Quest beginnt.
local zoneCache = {}
function info:GetZones(id)
  if zoneCache[id] then return zoneCache[id] end
  local list, zones = {}, {}
  local data = pfDB["quests"]["data"][id]
  local start = type(data) == "table" and data["start"]
  if start then
    for _, unit in pairs(start["U"] or {}) do AddZones(zones, "units", unit) end
    for _, object in pairs(start["O"] or {}) do AddZones(zones, "objects", object) end
    if start["I"] and not next(zones) then
      for _, item in pairs(start["I"]) do AddItemZones(zones, item) end
      local count = 0
      for _ in pairs(zones) do count = count + 1 end
      if count > MAX_ITEM_ZONES then zones = {} end
    end
  end
  for zone in pairs(zones) do insert(list, zone) end
  sort(list)
  zoneCache[id] = list
  return list
end

local zoneQuests, followups
local function BuildIndex()
  if zoneQuests then return end
  zoneQuests, followups = {}, {}
  for id, data in pairs(pfDB["quests"]["data"]) do
    if type(data) == "table" then
      for _, zone in ipairs(info:GetZones(id)) do
        zoneQuests[zone] = zoneQuests[zone] or {}
        insert(zoneQuests[zone], id)
      end
      for _, pre in pairs(GetPrerequisites(id) or {}) do
        followups[pre] = followups[pre] or {}
        insert(followups[pre], id)
      end
    end
  end
end

function info:GetFollowups(id)
  BuildIndex()
  return followups[id]
end

-- [[ Zustand ]]

local function IsWrongFaction(data)
  local faction = UnitFactionGroup("player") == "Horde" and "H" or "A"
  local start = data["start"]
  if not start or not (start["U"] or start["O"]) then return nil end
  for key, db in pairs({ ["U"] = "units", ["O"] = "objects" }) do
    for _, id in pairs(start[key] or {}) do
      local giver = pfDB[db]["data"][id]
      local side = giver and giver["fac"]
      if not side or strfind(side, faction) then return nil end
    end
  end
  return true
end

-- nil: Quest gibt es fuer diesen Charakter nicht
function info:GetState(id)
  local data = pfDB["quests"]["data"][id]
  if type(data) ~= "table" or not self:GetTitle(id) then return nil end
  if pfQuest.questlog[id] then return "active" end
  local repeatable = pfDB["quests"]["repeatable"] and pfDB["quests"]["repeatable"][id]
  if pfQuest_history[id] and not repeatable then return "done" end
  if pfDatabase.staticRejectSet[id] or IsWrongFaction(data) then return nil end
  if pfDatabase:IsQuestOfferExcluded(id) then return nil end
  if pfDatabase:IsBreadcrumbBlocked(id) or pfDatabase:IsQuestExclusiveBlocked(id) then return "closed" end
  if not pfDatabase:MeetsQuestProfession(id, data["skill"]) then return "skill" end

  local pre, all = GetPrerequisites(id)
  if pre and next(pre) then
    local met = all and true or nil
    for _, quest in pairs(pre) do
      if pfQuest_history[quest] then
        if not all then met = true end
      elseif all then
        met = nil
      end
    end
    if not met then return "prereq" end
  end
  if data["min"] and data["min"] > UnitLevel("player") then return "level" end
  if data["event"] then return "event" end
  local start = data["start"]
  if start and start["I"] and not start["U"] and not start["O"] then return "item" end
  return "available"
end

-- Naechste Quest, die man tun kann, um diese hier zu erreichen.
function info:GetNextStep(id)
  local seen = {}
  while self:GetState(id) == "prereq" and not seen[id] do
    seen[id] = true
    local nextid
    for _, pre in pairs((GetPrerequisites(id))) do
      local state = self:GetState(pre)
      if state and state ~= "done" and state ~= "closed" and not seen[pre] then
        nextid = pre
        if state ~= "prereq" then break end
      end
    end
    if not nextid then return id end
    id = nextid
  end
  return id
end

-- [[ Baeume ]]

local ORDER = { active = 1, available = 2, item = 2, event = 3, prereq = 4, level = 4, skill = 5, closed = 6, done = 7 }
local function Compare(a, b)
  if a.open ~= b.open then return a.open and true or false end
  local ao, bo = ORDER[a.state], ORDER[b.state]
  if ao ~= bo then return ao < bo end
  if a.level ~= b.level then return a.level < b.level end
  return a.id < b.id
end

local function BuildNode(id, seen)
  if seen[id] then return nil end
  seen[id] = true
  local state = info:GetState(id)
  if not state then return nil end

  local node = { id = id, state = state, level = tonumber(pfDB["quests"]["data"][id]["lvl"]) or 0, children = {} }
  -- open: hier oder weiter hinten in der Kette ist noch etwas zu tun
  node.open = state ~= "done" and state ~= "closed" and state ~= "skill" and true or nil
  node.active = state == "active" and true or nil
  for _, nextid in ipairs(followups[id] or {}) do
    local child = BuildNode(nextid, seen)
    if child then
      insert(node.children, child)
      node.open = node.open or child.open
      node.active = node.active or child.active
    end
  end
  sort(node.children, Compare)
  return node
end

function info:GetZoneTree(zone)
  BuildIndex()
  pfDatabase:BuildSkillCache()
  local inZone, roots, seen = {}, {}, {}
  for _, id in ipairs(zoneQuests[zone] or {}) do inZone[id] = true end
  local function Add(id)
    local node = BuildNode(id, seen)
    if node then insert(roots, node) end
  end
  local late = {}
  for _, id in ipairs(zoneQuests[zone] or {}) do
    local parent
    for _, pre in pairs(GetPrerequisites(id) or {}) do
      if inZone[pre] and self:GetState(pre) then parent = true end
    end
    if parent then insert(late, id) else Add(id) end
  end
  -- Uebrig bleiben nur Quests, die im Kreis voneinander abhaengen.
  for _, id in ipairs(late) do Add(id) end
  sort(roots, Compare)
  return roots
end

-- ganze Kette, zu der eine Quest gehoert
function info:GetChain(id)
  BuildIndex()
  pfDatabase:BuildSkillCache()
  local seen, root = {}, id
  while not seen[root] do
    seen[root] = true
    for _, pre in pairs(GetPrerequisites(root) or {}) do
      if not seen[pre] and self:GetState(pre) then root = pre break end
    end
  end
  return BuildNode(root, {})
end

-- [[ Pfeil auf eine Quest, die man noch nicht hat ]]

function pfQuest:PointToQuest(id)
  local step = info:GetNextStep(id)
  local title = info:GetTitle(step)
  if not title then return end
  if step ~= id then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. format(L["\"%s\" has to be done before \"%s\"."], title, info:GetTitle(id)))
  end
  if pfQuest.questlog[step] then
    pfQuest.route:SetQuest(step, pfQuest.questlog[step].title)
    return step
  end

  local data = pfDB["quests"]["data"][step]
  local start = data["start"] or {}
  local function Meta(kind, texture)
    return { ["addon"] = "PFDB", ["quest"] = title, ["questid"] = step, ["QTYPE"] = kind,
      ["texture"] = texture, ["qlvl"] = data["lvl"], ["qmin"] = data["min"], ["layer"] = 4 }
  end
  local icon = pfQuestConfig.path .. "\\img\\available_c"
  pfMap:DeleteNode("PFDB", title)
  for _, unit in pairs(start["U"] or {}) do pfDatabase:SearchMobID(unit, Meta("NPC_START", icon), {}, 0) end
  for _, object in pairs(start["O"] or {}) do pfDatabase:SearchObjectID(object, Meta("OBJECT_START", icon), {}, 0) end
  if not start["U"] and not start["O"] then
    for _, item in pairs(start["I"] or {}) do
      pfDatabase:SearchItemID(item, Meta("ITEM_OBJECTIVE_LOOT"), {}, { ["U"] = true, ["O"] = true, ["V"] = true })
    end
  end

  if not (pfMap.titleIndex["PFDB"] and pfMap.titleIndex["PFDB"][title]) then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. format(L["No known location for \"%s\"."], title))
    return
  end
  pfQuest.route.SetTarget({ title = title, questid = step, addon = "PFDB", temporary = true })
  return step
end

-- [[ Belohnungen ]]

function info:FormatMoney(copper)
  local gold, silver, rest = floor(copper / 10000), floor(mod(copper, 10000) / 100), mod(copper, 100)
  local text = gold > 0 and gold .. "g " or ""
  if silver > 0 then text = text .. silver .. "s " end
  if rest > 0 then text = text .. rest .. "c" end
  return text
end

-- Name, Farbe, Bild und Link eines Gegenstands. Was der Client noch nie
-- gesehen hat, bleibt weiss und ohne Bild.
function info:GetItem(id)
  local name, link, quality = GetItemInfo(id)
  local _, _, texture = pfQuestLoot.GetItemVisualInfo(id)
  local color = quality and ITEM_QUALITY_COLORS[quality]
  name = name or pfDB["items"]["loc"][id] or (UNKNOWN .. " " .. id)
  return name, color or { r = 1, g = 1, b = 1 }, texture, quality, link
end

function info:GetItemLink(id)
  local name, color = self:GetItem(id)
  return format("|cff%02x%02x%02x|Hitem:%d%s|h[%s]|h|r", color.r * 255, color.g * 255, color.b * 255, id,
    pfQuestCompat.itemsuffix, name)
end

function info:UnpackReward(entry)
  if type(entry) == "table" then return entry[1], entry[2] or 1 end
  return entry, 1
end

local function AddRewards(tooltip, id)
  local rewards = pfQuest_config["rewardtips"] ~= "0" and WW_QuestRewards[id]
  if not rewards then return end
  tooltip:AddLine(" ")
  if (rewards.xp or 0) > 0 then tooltip:AddDoubleLine(L["Experience"], rewards.xp, 1, 0.82, 0, 1, 1, 1) end
  if (rewards.mml or 0) > 0 then tooltip:AddDoubleLine(L["Money at max level"], info:FormatMoney(rewards.mml), 1, 0.82, 0, 1, 1, 1) end
  for _, key in ipairs({ "reward", "choice" }) do
    if rewards[key] then
      tooltip:AddLine(key == "reward" and L["You receive"] or L["Choose one"], 1, 0.82, 0)
      for _, entry in ipairs(rewards[key]) do
        local item, count = info:UnpackReward(entry)
        local name, color = info:GetItem(item)
        tooltip:AddLine("  " .. name .. (count > 1 and " x" .. count or ""), color.r, color.g, color.b)
      end
    end
  end
  tooltip:Show()
end

local ShowExtendedTooltip = pfDatabase.ShowExtendedTooltip
function pfDatabase:ShowExtendedTooltip(id, tooltip, parent, anchor, offx, offy)
  ShowExtendedTooltip(self, id, tooltip, parent, anchor, offx, offy)
  AddRewards(tooltip or GameTooltip, id)
end

-- [[ gemeinsame Bausteine der Fenster ]]

-- Ueber der Vollbildkarte ist UIParent ausgeblendet, samt GameTooltip.
function info:GetTooltip()
  return WorldMapFrame:IsShown() and not UIParent:IsVisible() and WorldMapTooltip or GameTooltip
end

function info:GetWindowParent()
  return WorldMapFrame:IsShown() and not UIParent:IsVisible() and WorldMapFrame or UIParent
end

function info:SkinPanel(frame)
  frame:SetBackdrop({ bgFile = "Interface\\BUTTONS\\WHITE8X8", edgeFile = "Interface\\BUTTONS\\WHITE8X8", edgeSize = 1,
    insets = { left = 0, right = 0, top = 0, bottom = 0 } })
  frame:SetBackdropColor(0.07, 0.07, 0.07, 0.95)
  frame:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
  frame:EnableMouse(true)

  frame.caption = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.caption:SetFont(pfUI.font_default, 13)
  frame.caption:SetTextColor(1, 0.82, 0)
  frame.caption:SetPoint("TOPLEFT", 8, -8)
  frame.caption:SetPoint("TOPRIGHT", -28, -8)
  frame.caption:SetHeight(14)
  frame.caption:SetJustifyH("LEFT")

  frame.close = CreateFrame("Button", nil, frame)
  frame.close:SetPoint("TOPRIGHT", -5, -5)
  frame.close:SetWidth(18)
  frame.close:SetHeight(18)
  frame.close.icon = frame.close:CreateTexture(nil, "ARTWORK")
  frame.close.icon:SetTexture(pfQuestConfig.path .. "\\compat\\close")
  frame.close.icon:SetPoint("TOPLEFT", 4, -4)
  frame.close.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  frame.close:SetScript("OnClick", function() this:GetParent():Hide() end)
end

-- Liste mit fester Zeilenhoehe: gezeichnet werden nur sichtbare Zeilen, so
-- bleibt auch eine Zone mit 300 Quests leicht.
function info:CreateList(parent, height, create, update)
  local list = CreateFrame("Frame", nil, parent)
  list.rows, list.data, list.offset = {}, {}, 0
  list:EnableMouseWheel(true)

  local slider = CreateFrame("Slider", nil, list)
  slider:SetOrientation("VERTICAL")
  slider:SetPoint("TOPRIGHT", 0, 0)
  slider:SetPoint("BOTTOMRIGHT", 0, 0)
  slider:SetWidth(8)
  slider:SetThumbTexture("Interface\\BUTTONS\\WHITE8X8")
  slider:GetThumbTexture():SetWidth(6)
  slider:GetThumbTexture():SetHeight(36)
  slider:GetThumbTexture():SetVertexColor(0.45, 0.45, 0.45)
  slider:SetValueStep(1)

  function list:Refresh()
    local visible = max(1, floor((self:GetHeight() or 0) / height))
    local last = max(0, getn(self.data) - visible)
    self.offset = max(0, min(last, self.offset))
    self.moving = true
    slider:SetMinMaxValues(0, last)
    slider:SetValue(self.offset)
    self.moving = nil
    if last > 0 then slider:Show() else slider:Hide() end

    for index = 1, max(visible, getn(self.rows)) do
      local entry = index <= visible and self.data[index + self.offset]
      local row = self.rows[index]
      if entry and not row then
        row = create(self)
        row:SetHeight(height)
        row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(index - 1) * height)
        row:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, -(index - 1) * height)
        self.rows[index] = row
      end
      if entry then
        row.entry = entry
        update(row, entry)
        row:Show()
      elseif row then
        row:Hide()
      end
    end
  end

  function list:SetData(data, keep)
    self.data = data
    if not keep then self.offset = 0 end
    self:Refresh()
  end

  slider:SetScript("OnValueChanged", function()
    if list.moving then return end
    list.offset = floor(this:GetValue() + 0.5)
    list:Refresh()
  end)
  list:SetScript("OnMouseWheel", function()
    list.offset = list.offset - arg1 * 3
    list:Refresh()
  end)
  -- Die Hoehe steht beim ersten Anzeigen erst nach einem Bild fest.
  list:SetScript("OnUpdate", function()
    local size = this:GetHeight()
    if this.size ~= size then
      this.size = size
      this:Refresh()
    end
  end)
  return list
end
