if WW_Blocked then return end -- Der Richtungspfeil. Zeigt auf das gewaehlte Ziel (targets.lua) oder im
-- Automatikbetrieb auf den ersten Punkt der Route (route.lua).

local floor, sqrt, mod, pi = math.floor, math.sqrt, math.mod, math.pi
local min, max = math.min, math.max
local GetTime = GetTime
local L = pfQuest_Loc
local route = pfQuest.route

local arrow = CreateFrame("Button", "pfQuestRouteArrow", UIParent)
route.arrow = arrow
arrow.parent = route
arrow:Hide()
arrow:SetPoint("CENTER", 0, -100)
arrow:SetWidth(48)
arrow:SetHeight(36)
arrow:SetClampedToScreen(true)
arrow:SetMovable(true)
arrow:EnableMouse(true)
arrow:EnableMouseWheel(true)
arrow:RegisterForDrag("LeftButton")
arrow:RegisterForClicks("LeftButtonUp", "RightButtonUp")

arrow.model = arrow:CreateTexture(nil, "ARTWORK")
arrow.model:SetTexture(pfQuestConfig.path .. "\\img\\arrow")
arrow.model:SetTexCoord(0, 0.109375, 0, 0.08203125)
arrow.model:SetAllPoints()

arrow.texture = arrow:CreateTexture(nil, "OVERLAY")
arrow.texture:SetWidth(28)
arrow.texture:SetHeight(28)
arrow.texture:SetPoint("BOTTOM", 0, 0)

local function Line(anchor, offset, size)
  local line = arrow:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  line:SetPoint("TOP", anchor, "BOTTOM", 0, offset)
  line:SetFont(pfUI.font_default, pfUI_config.global.font_size + size, "OUTLINE")
  line:SetJustifyH("CENTER")
  return line
end

arrow.title = Line(arrow.model, -8, 1)
arrow.distance = Line(arrow.title, -2, 0)
arrow.description = Line(arrow.distance, -2, 0)
arrow.description:SetTextColor(1, 0.9, 0.7)

-- [[ Bedienung ]]

arrow:SetScript("OnDragStart", function()
  if IsShiftKeyDown() and pfQuest_config["trackerlock"] ~= "1" then
    this:StartMoving()
    this.moving = true
  end
end)

arrow:SetScript("OnDragStop", function()
  if not this.moving then return end
  this.moving = nil
  this:StopMovingOrSizing()
  local anchor, x, y = pfUI.api.ConvertFrameAnchor(this, pfUI.api.GetBestAnchor(this))
  this:ClearAllPoints()
  this:SetPoint(anchor, x, y)
  pfQuest_config["arrowpos"] = { anchor, x, y }
end)

arrow:SetScript("OnMouseWheel", function()
  route:Cycle(arg1 > 0 and -1 or 1)
end)

arrow:SetScript("OnClick", function()
  if arg1 == "RightButton" then
    pfQuest:ShowArrowMenu()
  elseif this.entry then
    pfMap:ShowMapID(this.entry.map)
  end
end)

arrow:SetScript("OnEnter", function()
  if pfQuest_config["tooltiphelp"] ~= "1" then return end
  GameTooltip_SetDefaultAnchor(GameTooltip, this)
  GameTooltip:SetText(L["Arrow"], 1, 0.82, 0)
  GameTooltip:AddDoubleLine(L["Mouse Wheel"], L["Next / previous quest"], 1, 1, 1, 0.8, 0.8, 0.8)
  GameTooltip:AddDoubleLine(L["Right-Click"], L["Choose a quest"], 1, 1, 1, 0.8, 0.8, 0.8)
  GameTooltip:AddDoubleLine(L["Left-Click"], L["Show on map"], 1, 1, 1, 0.8, 0.8, 0.8)
  if pfQuest_config["trackerlock"] ~= "1" then GameTooltip:AddDoubleLine(L["Shift-Drag"], L["Move"], 1, 1, 1, 0.8, 0.8, 0.8) end
  GameTooltip:Show()
end)

arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)

function ResizeArrow()
  local scale = tonumber(pfQuest_config["arrowscale"]) or 1
  scale = max(0.5, min(3, scale))
  arrow:SetScale(floor(scale * 10 + 0.5) / 10)
end

-- [[ Ziel ]]

-- Automatik ohne Ziel in dieser Zone: naechste Quest auf dem Kontinent.
local farQuest, farQuestAt = nil, 0
local function GetFarQuest()
  if pfQuest_config["arrowzones"] == "0" then return nil end
  if farQuestAt < GetTime() then
    farQuestAt = GetTime() + 1
    farQuest = nil
    for _, quest in ipairs(route:GetQuestList()) do
      if quest.distance and not quest.skipped then
        farQuest = quest
        break
      end
    end
  end
  return farQuest and farQuest.info
end

local automatic = {}
function route:GetNavigation()
  if self.target then return self.resolved, true end

  local point = self.coords[1]
  local map, x, y = self:GetPlayer()
  if not map then return nil end
  if point and point[4] and not self:IsSkipped(point[3]) then
    if self:GetDisplayedMap() ~= map or pfMap.lastRouteMap ~= map then
      -- Waehrend eine andere Karte offen ist, gehoeren die Routenpunkte zu
      -- ihr. Der Pfeil bleibt beim letzten eigenen Ziel.
      return automatic.entry and automatic.entry.map == map and automatic or nil
    end
    local entry = { point[1], point[2], point[3], map = map }
    local size = pfMap.minimap_sizes[map]
    local width, height, yards = 150, 100, nil
    if size and (size[1] or 0) > 0 and (size[2] or 0) > 0 then
      width, height, yards = size[1], size[2], true
    end
    automatic.entry = entry
    automatic.east, automatic.south = (point[1] - x) / 100 * width, (point[2] - y) / 100 * height
    automatic.distance = sqrt(automatic.east * automatic.east + automatic.south * automatic.south)
    automatic.yards, automatic.units = yards, point[4]
    return automatic
  end
  return GetFarQuest()
end

-- Offene Aufgaben der Quest, die zum angezeigten Punkt gehoeren; passt keine,
-- dann alle offenen (hoechstens drei).
local function GetObjectives(node, title)
  local quest
  for questid, data in pairs(pfQuest.questlog or {}) do
    if questid == node.questid or data.title == title then quest = data break end
  end
  if not quest or not quest.qlogid then return nil end

  local names = {}
  if type(node.item) == "table" then
    for _, name in pairs(node.item) do table.insert(names, name) end
  end
  if node.spawn then table.insert(names, node.spawn) end

  local open, matching = {}, {}
  for index = 1, GetNumQuestLeaderBoards(quest.qlogid) or 0 do
    local text, _, done = GetQuestLogLeaderBoard(index, quest.qlogid)
    if text and not done then
      table.insert(open, text)
      for _, name in ipairs(names) do
        if string.find(string.lower(text), string.lower(name), 1, true) then
          table.insert(matching, text)
          break
        end
      end
    end
  end
  if table.getn(matching) > 0 then open = matching end
  while table.getn(open) > 3 do table.remove(open) end
  return table.getn(open) > 0 and table.concat(open, "\n") or nil
end

local function SetLine(line, text)
  if line.shown ~= text then
    line.shown = text
    line:SetText(text)
  end
end

-- [[ Zeichnen ]]

local function Rotate(east, south)
  -- Peilung im Uhrzeigersinn ab Norden; die Blickrichtung zaehlt dagegen.
  local angle = -math.atan2(east, -south) - (pfQuestCompat.GetPlayerFacing() or 0)
  local cell = mod(floor(angle / (2 * pi) * 108 + 0.5), 108)
  if cell < 0 then cell = cell + 108 end
  local column = mod(cell, 9)
  local row = floor(cell / 9)
  arrow.model:SetTexCoord(column * 56 / 512, (column + 1) * 56 / 512, row * 42 / 512, (row + 1) * 42 / 512)
  -- 1 = genau voraus, 0 = im Ruecken
  local turn = cell / 108
  return math.abs(1 - 2 * turn)
end

local function UpdateCorpse()
  if not GetCorpseMapPosition or not (UnitIsDead("player") or UnitIsGhost("player")) then return nil end
  local cx, cy = GetCorpseMapPosition()
  local x, y = GetPlayerMapPosition("player")
  if not cx or (cx == 0 and cy == 0) or (x == 0 and y == 0) then return nil end

  local size = pfMap.minimap_sizes[route:GetDisplayedMap() or 0]
  local yards = size and (size[1] or 0) > 0
  local east, south = (cx - x) * (yards and size[1] or 150), (cy - y) * (yards and size[2] or 100)
  local r, g, b = pfUI.api.GetColorGradient(Rotate(east, south))
  arrow.entry = nil
  arrow.model:SetVertexColor(r, g, b)
  arrow.model:SetAlpha(1)
  arrow.texture:SetAlpha(0)
  SetLine(arrow.title, "|cffffffff" .. L["Your corpse"])
  SetLine(arrow.distance, "|cffcccccc" .. string.format(yards and "%d yd" or "%.1f", sqrt(east * east + south * south)))
  SetLine(arrow.description, "")
  return true
end

local invalid, detailsAt, detailsNode
local function UpdateArrow()
  if pfQuest_config["arrow"] ~= "1" then
    if arrow:IsShown() then arrow:Hide() end
    return
  end

  if UpdateCorpse() then
    detailsNode = nil
    arrow:Show()
    return
  end

  local info, chosen = route:GetNavigation()
  local entry = info and info.entry
  if not entry then
    -- Beim Neuaufbau der Karte fehlen die Punkte kurz: nicht flackern.
    invalid = invalid or GetTime() + 1
    if invalid < GetTime() and arrow:IsShown() then arrow:Hide() end
    return
  end
  invalid = nil

  local node = entry[3]
  local title = entry.title or node.title or ""
  if chosen then title = route.target.title end
  arrow.entry = entry

  if info.distance then
    local r, g, b = pfUI.api.GetColorGradient(floor(Rotate(info.east, info.south) * 100) / 100)

    -- Am Ziel weicht der Pfeil dem Symbol. Der Radius haengt an der Groesse
    -- des Gebiets.
    local radius = min(20, max(1, node.priority or 1)) / 10 + 1
    local alpha = info.units and max(0.5, min(1, info.units - radius)) or 1
    local near = max(0, min(1, (1 - alpha) * 2))
    arrow.model:SetVertexColor(min(1, r + near), min(1, g + near), min(1, b + near))
    arrow.model:SetAlpha(alpha)
    arrow.texture:SetAlpha(near)
  else
    -- anderer Kontinent oder Instanz: keine Richtung, nur der Ort
    arrow.model:SetAlpha(0)
    arrow.texture:SetAlpha(1)
  end

  if detailsNode ~= node or (detailsAt or 0) < GetTime() then
    detailsNode, detailsAt = node, GetTime() + 0.5

    if node.texture then
      arrow.texture:SetTexture(node.texture)
      local v = node.vertex
      if v and (v[1] > 0 or v[2] > 0 or v[3] > 0) then
        arrow.texture:SetVertexColor(v[1], v[2], v[3])
      else
        arrow.texture:SetVertexColor(1, 1, 1)
      end
    else
      arrow.texture:SetTexture(pfQuestConfig.path .. "\\img\\node")
      arrow.texture:SetVertexColor(pfMap.str2rgb(title))
    end

    local level = node.qlvl and "[" .. node.qlvl .. "] " or ""
    SetLine(arrow.title, (node.qlvl and pfMap:HexDifficultyColor(node.qlvl) or "|cffffcc00") .. level .. title)
    SetLine(arrow.description, GetObjectives(node, title) or node.description or "")
  end

  local place = pfMap:GetMapNameByID(entry.map)
  local text = "|cffffffff" .. route:FormatDistance(info)
  if info.distance and entry.map ~= route:GetPlayer() and place then
    text = text .. "|r  |cffcccccc" .. place
  end
  SetLine(arrow.distance, text .. "|r  |cff999999" .. (info.live or chosen and L["(selected)"] or L["(nearest)"]))

  if not arrow:IsShown() then arrow:Show() end
end
route.UpdateArrow = UpdateArrow

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function()
  this.ready = true
  ResizeArrow()
  local pos = pfQuest_config["arrowpos"]
  if type(pos) == "table" and pos[1] then
    arrow:ClearAllPoints()
    arrow:SetPoint(pos[1], pos[2], pos[3])
  end
end)
driver:SetScript("OnUpdate", function()
  if not this.ready or (this.tick or 0) > GetTime() then return end
  this.tick = GetTime() + 0.05
  UpdateArrow()
end)
