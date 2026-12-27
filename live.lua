if WW_Blocked then return end
-- Laufende NPCs verfolgen. Der Client nennt Addons keine NPC-Positionen. Zwei
-- Erweiterungen helfen:
--   SuperWoW     liefert die Position selbst, auch ohne Ziel, per Kennung.
--   UnitXP_SP3   liefert nur die Entfernung zum Ziel oder Mauszeiger. Die
--                Richtung ergibt sich daraus, wie sich die Entfernung beim
--                Laufen aendert (Partikelfilter: viele vermutete Orte, von
--                denen die passenden ueberleben).
-- Ohne beide bleibt es bei den Orten aus der Datenbank.

local pairs, ipairs, pcall, type, tonumber = pairs, ipairs, pcall, type, tonumber
local sqrt, exp, sin, cos, random, pi = math.sqrt, math.exp, math.sin, math.cos, math.random, math.pi
local getn, insert = table.getn, table.insert
local L = pfQuest_Loc
local route = pfQuest.route

local COUNT = 300      -- vermutete Orte
local STEP = 0.1       -- Sekunden zwischen zwei Messungen
local KEEP = 30        -- so lange gilt der letzte bekannte Ort
local AUTO_RANGE = 90  -- Yards bis zum Ort aus der Datenbank
local AUTO_PAUSE = 60  -- Ruhe, nachdem der Spieler das Ziel abgewaehlt hat

local live = {}
pfQuest.live = live

-- [[ Erweiterungen ]]

local hasPosition, hasDistance
local function Detect()
  hasPosition = type(SUPERWOW_VERSION) ~= "nil" and type(UnitPosition) == "function"
  -- UnitXP_SP3 haengt sich in UnitXP; ohne sie scheitert der Aufruf.
  local ok, distance = pcall(UnitXP, "distanceBetween", "player", "player")
  hasDistance = pcall(UnitXP, "nop", "nop") and ok and type(distance) == "number" and distance >= 0 and distance < 5
end

function live:GetMethod()
  return hasPosition and "SuperWoW" or hasDistance and "UnitXP_SP3" or nil
end

local function GetDistance(unit)
  local ok, distance = pcall(UnitXP, "distanceBetween", "player", unit)
  if ok and type(distance) == "number" and distance > 0 and distance < 500 then return distance end
end

local function GetPosition(unit)
  local ok, north, west = pcall(UnitPosition, unit)
  if ok and type(north) == "number" and type(west) == "number" then return north, west end
end

-- Einheit mit dem gesuchten Namen: Ziel vor Mauszeiger
local function FindUnit(name)
  for _, unit in ipairs({ "target", "mouseover" }) do
    if UnitExists(unit) and UnitName(unit) == name and not UnitIsPlayer(unit) and not UnitIsDead(unit) then
      return unit
    end
  end
end

-- [[ Ort aus Entfernungen ]]
-- Gerechnet wird in Yards ab der linken oberen Ecke der Zone.

local cloud, spare, weights = {}, {}, {}
for index = 1, COUNT do cloud[index], spare[index] = {}, {} end
local cloudReady, misses

-- Orte, an denen der NPC laut Datenbank steht, sind wahrscheinlicher.
local knownCache = {}
local function GetKnownPlaces(name, map, width, height)
  local key = name .. ":" .. map
  if not knownCache[key] then
    local list = {}
    for id in pairs(pfDatabase:GetIDByName(name, "units") or {}) do
      local unit = pfDB["units"]["data"][id]
      for _, coord in pairs(unit and unit["coords"] or {}) do
        if coord[3] == map then insert(list, { coord[1] / 100 * width, coord[2] / 100 * height }) end
      end
    end
    knownCache[key] = list
  end
  return knownCache[key]
end

local function SetSpeed(p)
  -- NPCs stehen oder gehen, meist mit 2,5 Yards je Sekunde
  if random() < 0.4 then
    p.vx, p.vy = 0, 0
  else
    local angle, speed = random() * 2 * pi, 1 + random() * 3
    p.vx, p.vy = cos(angle) * speed, sin(angle) * speed
  end
end

-- Aus den gewichteten Orten in cloud neu ziehen.
local function Resample(total)
  local pick, sum, index = random() / COUNT, weights[1] / total, 1
  for i = 1, COUNT do
    while pick > sum and index < COUNT do
      index = index + 1
      sum = sum + weights[index] / total
    end
    local from, to = cloud[index], spare[i]
    to.x, to.y, to.vx, to.vy = from.x, from.y, from.vx, from.vy
    pick = pick + 1 / COUNT
  end
  cloud, spare = spare, cloud
  for i = 1, COUNT do weights[i] = 1 / COUNT end
end

local function StartCloud(x, y, distance, places)
  local total = 0
  for index = 1, COUNT do
    local p, angle = cloud[index], (index + random()) / COUNT * 2 * pi
    p.x, p.y = x + cos(angle) * distance, y + sin(angle) * distance
    SetSpeed(p)
    local weight = 0.1
    for _, place in ipairs(places) do
      local dx, dy = p.x - place[1], p.y - place[2]
      weight = weight + exp(-(dx * dx + dy * dy) / 800)
    end
    weights[index] = weight
    total = total + weight
  end
  Resample(total)
  cloudReady, misses = true, 0
end

-- Anteil und Mitte der vermuteten Orte um einen Punkt
local function Gather(x, y, radius)
  local share, sx, sy = 0, 0, 0
  for index = 1, COUNT do
    local p = cloud[index]
    local dx, dy = p.x - x, p.y - y
    if dx * dx + dy * dy < radius * radius then
      local weight = weights[index]
      share, sx, sy = share + weight, sx + p.x * weight, sy + p.y * weight
    end
  end
  if share == 0 then return 0 end
  return share, sx / share, sy / share
end

-- Wer geradeaus laeuft, kann links und rechts nicht unterscheiden: Es bleiben
-- zwei Haeufungen uebrig. Der Mittelwert laege dazwischen und waere falsch,
-- deshalb gilt die groessere. Geht der Spieler auf sie zu, faellt die falsche
-- weg. lastX, lastY halten die Wahl fest, sonst springt der Pfeil.
-- Rueckgabe: Ort und Anteil der Haeufung
local function UpdateCloud(x, y, distance, elapsed, lastX, lastY)
  local total, error, square = 0, 0, 0
  for index = 1, COUNT do
    local p = cloud[index]
    if random() < elapsed * 0.3 then SetSpeed(p) end
    p.x = p.x + p.vx * elapsed + (random() - 0.5) * 0.3
    p.y = p.y + p.vy * elapsed + (random() - 0.5) * 0.3
    local dx, dy = p.x - x, p.y - y
    local range = sqrt(dx * dx + dy * dy)
    local off = range - distance
    local weight = weights[index] * (exp(-off * off / 0.32) + 1e-6)
    weights[index] = weight
    total = total + weight
    error = error + weight * (off < 0 and -off or off)
    -- die gemessene Entfernung stimmt immer, also auf den Kreis ziehen
    if range > 0.1 then
      p.x, p.y = x + dx / range * distance, y + dy / range * distance
    end
  end
  -- Passt fast nichts mehr (NPC springt oder rennt), neu ansetzen.
  misses = error / total > 1.5 and misses + 1 or 0
  if misses >= 3 then cloudReady = nil return end
  for index = 1, COUNT do
    weights[index] = weights[index] / total
    square = square + weights[index] * weights[index]
  end
  -- Nur neu ziehen, wenn wenige Orte das ganze Gewicht tragen. Bei jedem
  -- Schritt gezogen, stirbt eine der beiden Seiten rein zufaellig aus, und
  -- der Pfeil waere sich der falschen sicher.
  if 1 / square < COUNT / 3 then Resample(1) end

  local radius = math.max(4, distance * 0.35)
  local share, bx, by = 0, nil, nil
  if lastX then
    share, bx, by = Gather(lastX, lastY, radius)
    share = share + 0.15
  end
  for index = 1, COUNT, 15 do
    local p = cloud[index]
    local other, ox, oy = Gather(p.x, p.y, radius)
    if other > share then share, bx, by = other, ox, oy end
  end
  if not bx then return end
  return bx, by, (Gather(bx, by, radius))
end

-- [[ Verfolgung ]]

local fix = {}       -- letzter bekannter Ort: name, map, x, y (Prozent), at
local wanted, guid   -- gesuchter NPC, Kennung (SuperWoW)
local measured       -- Entfernung, solange die Richtung noch offen ist
local lastStep

local function Forget()
  cloudReady, guid, measured, lastStep = nil, nil, nil, nil
end

local function GetSize(map)
  local size = map and pfMap.minimap_sizes[map]
  if size and (size[1] or 0) > 0 and (size[2] or 0) > 0 then return size[1], size[2] end
end

local function SetFix(map, x, y, width, height, share)
  fix.name, fix.map, fix.at = wanted, map, GetTime()
  fix.x, fix.y, fix.share = x / width * 100, y / height * 100, share
end

local function Track()
  measured = nil
  local map, px, py = route:GetPlayer()
  local width, height = GetSize(map)
  -- Zeigt die Karte eine andere Zone, ist die eigene Position nicht aktuell.
  if not wanted or not width or route:GetDisplayedMap() ~= map then
    lastStep = nil
    return
  end
  local x, y = px / 100 * width, py / 100 * height
  local unit = FindUnit(wanted)

  if hasPosition then
    if unit then
      local _, id = UnitExists(unit)
      guid = type(id) == "string" and id or guid
    end
    local north, west = GetPosition(unit or guid)
    local ownNorth, ownWest = GetPosition("player")
    if north and ownNorth then
      SetFix(map, x + ownWest - west, y + ownNorth - north, width, height, 1)
      return
    end
  end

  local distance = hasDistance and unit and GetDistance(unit)
  if not distance then
    cloudReady, lastStep = nil, nil
    return
  end
  local now = GetTime()
  if not cloudReady or not lastStep or now - lastStep > 1 then
    local places = GetKnownPlaces(wanted, map, width, height)
    if fix.name == wanted and fix.map == map and now - fix.at < 60 then
      places = { { fix.x / 100 * width, fix.y / 100 * height } }
    end
    StartCloud(x, y, distance, places)
    lastStep = now
    measured = distance
    return
  end
  local lastX, lastY
  if fix.name == wanted and fix.map == map and now - fix.at < 1 then
    lastX, lastY = fix.x / 100 * width, fix.y / 100 * height
  end
  local nx, ny, share = UpdateCloud(x, y, distance, now - lastStep, lastX, lastY)
  lastStep = now
  measured = distance
  if not nx then return end
  -- Bei schwacher Haeufung ist der Ort aus der Datenbank die bessere Richtung,
  -- ausser die Entfernung schliesst ihn aus: Dort steht der NPC dann nicht, und
  -- wer hinlaeuft, wuerde nur stehen bleiben.
  local plausible
  for _, place in ipairs(GetKnownPlaces(wanted, map, width, height)) do
    local dx, dy = place[1] - x, place[2] - y
    if math.abs(sqrt(dx * dx + dy * dy) - distance) < 8 then plausible = true end
  end
  if share >= 0.4 or not plausible then
    SetFix(map, nx, ny, width, height, share)
  end
end

-- [[ NPC von selbst anvisieren ]]
-- Nur Questgeber und Abgaben, nur ohne eigenes Ziel und ausserhalb des
-- Kampfes. Wer das Ziel abwaehlt, hat eine Minute Ruhe.

local autoName, autoPause, autoNext = nil, {}, 0
local function AutoTarget(node, info)
  if pfQuest_config["livetarget"] == "0" or not live:GetMethod() then return end
  local now = GetTime()
  if UnitExists("target") then
    if autoName and UnitName("target") ~= autoName then autoName = nil end
    return
  end
  if autoName then
    autoPause[autoName] = now + AUTO_PAUSE
    autoName = nil
  end
  if node.QTYPE ~= "NPC_START" and node.QTYPE ~= "NPC_END" then return end
  if guid or now < autoNext or now < (autoPause[wanted] or 0) then return end
  if not info.yards or not info.distance or info.distance > AUTO_RANGE then return end
  if UnitAffectingCombat("player") or UnitIsDead("player") or UnitIsGhost("player") then return end
  autoNext = now + 1.5

  -- TargetByName meldet jeden Fehlversuch rot auf dem Bildschirm
  UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
  TargetByName(wanted, true)
  UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
  if UnitExists("target") then
    if UnitName("target") == wanted and not UnitIsPlayer("target") and not UnitIsDead("target") then
      autoName = wanted
    else
      ClearTarget()
      autoPause[wanted] = now + 10
    end
  end
end

-- [[ Einbau in den Pfeil ]]

local result = {}
function live:Apply(info)
  local entry = info and info.entry
  local node = entry and entry[3]
  local name = pfQuest_config["livetrack"] ~= "0" and node and node.spawn or nil
  if name ~= wanted then
    wanted = name
    Forget()
  end
  if not name then return info end
  AutoTarget(node, info)

  local map, px, py = route:GetPlayer()
  local width, height = GetSize(map)
  local age = fix.name == name and fix.map == map and GetTime() - fix.at
  if not width or not age or age > KEEP or (measured and age > 1.5) then
    -- Richtung noch offen, die Entfernung ist aber schon echt
    if measured and info.distance then
      for key, value in pairs(info) do result[key] = value end
      result.distance, result.yards = measured, true
      result.live = L["(live, keep walking)"]
      return result
    end
    return info
  end

  result.entry, result.yards = entry, true
  result.east, result.south = (fix.x - px) / 100 * width, (fix.y - py) / 100 * height
  result.distance = measured or sqrt(result.east * result.east + result.south * result.south)
  local dx, dy = (fix.x - px) * 1.5, fix.y - py
  result.units = sqrt(dx * dx + dy * dy)
  result.live = age < 1.5 and ((fix.share > 0.8 or result.distance < 10) and L["(live)"] or L["(live, side unclear)"]) or string.format(L["(seen %d s ago)"], age)
  return result
end

local GetNavigation = route.GetNavigation
function route:GetNavigation()
  local info, chosen = GetNavigation(self)
  return live:Apply(info), chosen
end

-- [[ Punkt auf Karte und Minimap ]]

local function CreateDot(parent, size)
  local dot = CreateFrame("Frame", nil, parent)
  dot:SetWidth(size)
  dot:SetHeight(size)
  dot:SetFrameLevel(parent:GetFrameLevel() + 20)
  dot.icon = dot:CreateTexture(nil, "OVERLAY")
  dot.icon:SetTexture(pfQuestConfig.path .. "\\img\\target")
  dot.icon:SetVertexColor(1, 0.82, 0)
  dot.icon:SetAllPoints()
  dot:Hide()
  return dot
end
local worldDot, miniDot = CreateDot(WorldMapButton, 26), CreateDot(Minimap, 18)
live.worldDot, live.miniDot = worldDot, miniDot

local function UpdateDots()
  local shown = wanted and fix.name == wanted and GetTime() - fix.at < KEEP
  if shown and WorldMapFrame:IsShown() and route:GetDisplayedMap() == fix.map then
    worldDot:ClearAllPoints()
    worldDot:SetPoint("CENTER", WorldMapButton, "TOPLEFT",
      fix.x / 100 * WorldMapButton:GetWidth(), -fix.y / 100 * WorldMapButton:GetHeight())
    worldDot:Show()
  else
    worldDot:Hide()
  end

  local map, px, py = route:GetPlayer()
  local width, height = GetSize(map)
  local zoom = pfMap.minimap_zoom[pfMap.minimap_indoor()][Minimap:GetZoom()]
  if shown and width and map == fix.map and zoom and not pfQuestCompat.rotateMinimap then
    local east = (fix.x - px) / 100 * width * Minimap:GetWidth() / zoom
    local south = (fix.y - py) / 100 * height * Minimap:GetHeight() / zoom
    if sqrt(east * east + south * south) < Minimap:GetWidth() / 2 - 8 then
      miniDot:ClearAllPoints()
      miniDot:SetPoint("CENTER", Minimap, "CENTER", east, -south)
      miniDot:Show()
      return
    end
  end
  miniDot:Hide()
end

function live:PrintStatus()
  local method = self:GetMethod()
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. (method
    and string.format(L["Live tracking works through %s."], method)
    or L["Live tracking is not available. It needs UnitXP_SP3 or SuperWoW, loaded through VanillaFixes."]))
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function()
  Detect()
  this.ready = true
end)
driver:SetScript("OnUpdate", function()
  if not this.ready or (this.tick or 0) > GetTime() then return end
  this.tick = GetTime() + STEP
  -- Ohne Pfeil fragt niemand nach einem Ziel.
  if pfQuest_config["arrow"] ~= "1" or pfQuest_config["livetrack"] == "0" then wanted = nil end
  if live:GetMethod() then
    Track()
    UpdateDots()
  end
end)
