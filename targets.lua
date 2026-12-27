if WW_Blocked then return end -- Pfeilziele: Der Pfeil folgt entweder dem naechsten Ziel (Automatik) oder
-- einer gewaehlten Quest. Gewaehlt wird immer die ganze Quest, nicht ein
-- einzelner Kartenpunkt: Aendert sich der Fortschritt oder die Zone, sucht
-- der Pfeil die naechste passende Stelle selbst.

local pairs, ipairs, type, tostring, tonumber = pairs, ipairs, type, tostring, tonumber
local getn, insert, sort = table.getn, table.insert, table.sort
local sqrt, max = math.sqrt, math.max
local strfind = string.find
local GetTime = GetTime

local route = pfQuest.route

local function Message(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. text)
end

-- Jede Aenderung am Knotenbestand macht die gemerkten Kandidaten ungueltig.
pfMap.nodeRevision = 0
local AddNode, DeleteNode = pfMap.AddNode, pfMap.DeleteNode
function pfMap:AddNode(meta, cluster)
  pfMap.nodeRevision = pfMap.nodeRevision + 1
  return AddNode(self, meta, cluster)
end
function pfMap:DeleteNode(addon, title)
  pfMap.nodeRevision = pfMap.nodeRevision + 1
  return DeleteNode(self, addon, title)
end

-- [[ Position ]]

-- GetMapID durchsucht die ganze Zonentabelle; hier zwanzigmal je Sekunde
-- gebraucht, deshalb gemerkt, solange die Kartenansicht gleich bleibt.
local seenContinent, seenZone, seenInfo, seenMap
function route:GetDisplayedMap()
  local continent, zone, info = GetCurrentMapContinent(), GetCurrentMapZone(), GetMapInfo()
  if continent ~= seenContinent or zone ~= seenZone or info ~= seenInfo or not seenMap then
    seenContinent, seenZone, seenInfo = continent, zone, info
    seenMap = pfMap:GetMapID(continent, zone)
  end
  return seenMap
end

local player = {}
function route:GetPlayer()
  local map = self:GetDisplayedMap()
  local x, y = GetPlayerMapPosition("player")
  if map and (x ~= 0 or y ~= 0) then
    player.map, player.x, player.y = map, x * 100, y * 100
  elseif not WorldMapFrame:IsShown() then
    player.map = nil -- Instanz oder Karte ohne Position
  end
  -- Waehrend eine fremde Karte offen ist, gilt die letzte bekannte Position.
  return player.map, player.x, player.y
end

-- Abstand nach Osten und Sueden, in Yards sofern die Zonengroesse bekannt ist.
local function Offset(map, x, y, entry, continent, wx, wy)
  if entry.map == map then
    local size = pfMap.minimap_sizes[map]
    if size and (size[1] or 0) > 0 and (size[2] or 0) > 0 then
      return (entry[1] - x) / 100 * size[1], (entry[2] - y) / 100 * size[2], true
    end
    return (entry[1] - x) * 1.5, entry[2] - y, nil
  end
  if continent and entry.continent == continent then
    return wx - entry.wx, wy - entry.wy, true
  end
end

-- [[ Kandidaten ]]

local function Rank(node)
  local texture = node.texture
  if node.cluster then
    return pfQuest_config["arrowpoint"] == "spawn" and 3 or 4
  elseif not texture then
    return pfQuest_config["arrowpoint"] == "spawn" and 4 or 3
  elseif strfind(texture, "complete_c", 1, true) then
    return 6
  elseif strfind(texture, "complete", 1, true) then
    return 1 -- Abgabe, solange die Quest noch laeuft
  end
  return 5
end

local cache, cacheRevision, cacheMode = {}, nil, nil
local function GetCandidates(target)
  local mode = pfQuest_config["arrowpoint"]
  if cacheRevision ~= pfMap.nodeRevision or cacheMode ~= mode then
    cache, cacheRevision, cacheMode = {}, pfMap.nodeRevision, mode
  end

  local addon = target.addon or "PFQUEST"
  local key = addon .. ":" .. tostring(target.questid) .. ":" .. target.title
  if cache[key] then return cache[key] end

  local list, best = {}, 0
  local function Collect(title)
    local maps = title and pfMap.titleIndex[addon] and pfMap.titleIndex[addon][title]
    for map, coords in pairs(maps or {}) do
      local nodes = pfMap.nodes[addon] and pfMap.nodes[addon][map]
      for coord in pairs(coords) do
        local node = nodes and nodes[coord] and nodes[coord][title]
        if node then
          local rank = Rank(node)
          if rank > best then
            list, best = {}, rank
          end
          if rank == best then
            local _, _, x, y = strfind(coord, "(.*)|(.*)")
            x, y = tonumber(x), tonumber(y)
            if x and y then
              local entry = { x, y, node, map = map, title = title, coord = coord }
              if pfMap.GetWorldPosition then
                entry.continent, entry.wx, entry.wy = pfMap:GetWorldPosition(map, x, y)
              end
              insert(list, entry)
            end
          end
        end
      end
    end
  end

  Collect(target.title)
  -- Der Server kann einen anderen Titel liefern als die Datenbank.
  local known = target.questid and pfDB["quests"]["loc"][target.questid]
  if known and known["T"] and known["T"] ~= target.title then
    Collect(known["T"])
  end

  cache[key] = list
  return list
end

-- Naechste Stelle eines Ziels. Rueckgabe: { entry, east, south, distance,
-- yards, units } oder nur { entry } wenn das Ziel nicht erreichbar ist.
function route:Resolve(target)
  local list = GetCandidates(target)
  local map, x, y = self:GetPlayer()
  local continent, wx, wy
  if map and pfMap.GetWorldPosition then
    continent, wx, wy = pfMap:GetWorldPosition(map, x, y)
  end

  -- Ein angeklickter Punkt bleibt Ziel, solange es ihn gibt.
  if target.coord then
    local nodes = pfMap.nodes[target.addon or "PFQUEST"]
    nodes = nodes and nodes[target.map] and nodes[target.map][target.coord]
    if nodes and nodes[target.title] then
      local _, _, cx, cy = strfind(target.coord, "(.*)|(.*)")
      local entry = { tonumber(cx), tonumber(cy), nodes[target.title], map = target.map, title = target.title, coord = target.coord }
      if pfMap.GetWorldPosition then
        entry.continent, entry.wx, entry.wy = pfMap:GetWorldPosition(entry.map, entry[1], entry[2])
      end
      list = { entry }
    end
  end

  local best, bestScore
  local result = {}
  for _, entry in ipairs(list) do
    local east, south, yards
    if map and (entry.map == map or pfQuest_config["arrowzones"] ~= "0") then
      east, south, yards = Offset(map, x, y, entry, continent, wx, wy)
    end
    if east then
      local distance = sqrt(east * east + south * south)
      -- Ziele in der eigenen Zone bevorzugen: Luftlinie ueber eine
      -- Zonengrenze ist selten der kuerzere Weg.
      local score = entry.map == map and distance or distance * 1.4 + 100
      if not bestScore or score < bestScore then
        best, bestScore = entry, score
        result.east, result.south, result.distance, result.yards = east, south, distance, yards
      end
    end
  end

  if best then
    result.entry = best
    if best.map == map then
      local dx, dy = (best[1] - x) * 1.5, best[2] - y
      result.units = sqrt(dx * dx + dy * dy)
    end
    return result
  end

  -- nicht erreichbar: Zone mit den meisten Stellen nennen
  local count, bestCount = {}, 0
  for _, entry in ipairs(list) do
    count[entry.map] = (count[entry.map] or 0) + 1
    if count[entry.map] > bestCount then
      best, bestCount = entry, count[entry.map]
    end
  end
  if best then
    result.entry = best
    return result
  end
end

function route.SwitchMargin(distance)
  return max(1, distance * 0.15)
end

-- [[ Auswahl ]]

function route:IsQuestActive(questid)
  return questid and pfQuest.questlog and pfQuest.questlog[questid] and true or nil
end

local function SetTargetData(target)
  if target and route:IsQuestActive(target.questid) then target.seen = true end
  -- eigens fuer den Pfeil gesetzte Questgeber wieder entfernen
  local old = route.target
  if old and old.temporary and (not target or target.title ~= old.title) then
    pfMap:DeleteNode("PFDB", old.title)
  end
  route.target = target
  -- sofort bestimmen: im Stand rechnet die Route sonst nur einmal je Sekunde
  route.resolved = target and route:Resolve(target) or nil
  route.tick = 0
  route.targetKey = nil
  route.targetMissing = target and true or nil
  route.targetGone = nil
  route.recalculate = true
  route.firstnode = nil
  -- nur Quests ueberdauern die Sitzung, Suchtreffer und Questgeber nicht
  pfQuest_config["arrowquest"] = target and route:IsQuestActive(target.questid)
    and { id = target.questid, title = target.title } or nil
  pfMap.queue_update = GetTime()
  route:RefreshTargetMarks()
  if pfQuest.tracker and pfQuest.tracker.UpdateTargets then pfQuest.tracker.UpdateTargets() end
end

function route:SetQuest(questid, title)
  title = title or (pfQuest.questlog[questid] and pfQuest.questlog[questid].title)
  if not title then return end
  self:Skip(questid, title, nil)
  SetTargetData({ title = title, questid = questid, addon = "PFQUEST" })
end

function route:ClearTarget()
  SetTargetData(nil)
end

-- Ziel aus einem Kartenpunkt. Nimmt auch die Aufrufe alter Erweiterungen an:
-- SetTarget(nil) schaltet zurueck auf die Automatik.
route.SetTarget = function(node, title)
  if type(node) ~= "table" then
    SetTargetData(nil)
    return
  end
  if type(title) ~= "string" then title = node.title end
  if not title then return end

  local meta = node.node and node.node[title] or node
  local target = {
    title = title,
    questid = tonumber(meta.questid) or meta.questid,
    addon = meta.addon or node.addon or "PFQUEST",
    map = node.mapid,
    coord = node.mapcoord,
    temporary = node.temporary,
  }
  route:Skip(target.questid, title, nil)
  SetTargetData(target)
end

route.IsTarget = function(node)
  local target = route.target
  if not target or not node then return nil end
  if node.title == target.title or (type(node.node) == "table" and node.node[target.title]) then
    return true
  end
  return nil
end

-- genau dieser Punkt?
function route:IsPin(frame)
  local target = self.target
  return target and target.coord and target.coord == frame.mapcoord and target.map == frame.mapid
    and self.IsTarget(frame) or nil
end

function route:Skip(questid, title, state)
  local key = tonumber(questid) or title
  if not key then return end
  pfQuest_config["arrowskip"] = pfQuest_config["arrowskip"] or {}
  local before = pfQuest_config["arrowskip"][key]
  pfQuest_config["arrowskip"][key] = state and true or nil
  if before ~= pfQuest_config["arrowskip"][key] then
    self.recalculate = true
    if pfQuest.tracker and pfQuest.tracker.UpdateTargets then pfQuest.tracker.UpdateTargets() end
  end
end

function route:IsSkipped(node)
  local skip = pfQuest_config["arrowskip"]
  if not skip or not node then return nil end
  return skip[tonumber(node.questid) or node.title] or nil
end

-- [[ Kartenmarker hervorheben ]]

function route:RefreshTargetMarks()
  for frame in pairs(pfMap.highlightdb) do
    if frame.hl then
      if self.IsTarget(frame) and (frame.texture or self:IsPin(frame)) then
        frame.hl:Show()
      else
        frame.hl:Hide()
      end
    end
  end
end

-- Solange eine Quest gewaehlt ist, treten die uebrigen Questmarker zurueck.
function route:Dims(frame)
  return self.target and frame.worldmap and frame.addon == "PFQUEST"
    and pfQuest_config["arrowdim"] ~= "0" and not self.IsTarget(frame) or nil
end

-- [[ Laufende Pflege ]]

function route:UpdateTarget()
  local target = self.target
  if not target then return end

  self.resolved = self:Resolve(target)
  local entry = self.resolved and self.resolved.entry
  local key = entry and (entry.map .. ":" .. entry.coord) or nil
  if key ~= self.targetKey then
    self.targetKey = key
    self.recalculate = true
  end
end

local started
local keeper = CreateFrame("Frame")
keeper:RegisterEvent("PLAYER_ENTERING_WORLD")
keeper:SetScript("OnEvent", function()
  if started then return end
  started = GetTime()
  local saved = pfQuest_config["arrowquest"]
  if type(saved) == "table" and saved.title then
    route.target = { title = saved.title, questid = saved.id, addon = "PFQUEST" }
    route.targetMissing, route.recalculate = true, true
  end
end)
keeper:SetScript("OnUpdate", function()
  if (this.tick or 0) > GetTime() then return end
  this.tick = GetTime() + 1

  local target = route.target
  if not target or not started then return end

  if route:IsQuestActive(target.questid) then
    -- Ein angenommener Questgeber wird zur Quest und dann auch gespeichert.
    if not target.seen then
      target.seen = true
      target.coord = nil
      if target.temporary then
        pfMap:DeleteNode("PFDB", target.title)
        target.temporary, target.addon = nil, "PFQUEST"
        pfMap.queue_update = GetTime()
      end
      pfQuest_config["arrowquest"] = { id = target.questid, title = target.title }
      if pfQuest.tracker and pfQuest.tracker.UpdateTargets then pfQuest.tracker.UpdateTargets() end
    end
    route.targetGone = nil
    return
  end

  -- Quest abgegeben, abgebrochen oder Suchtreffer geloescht. Kurz warten,
  -- weil das Questlog beim Neuladen einen Moment leer sein kann.
  local busy = pfQuest.queueCount and pfQuest.queueCount > 0 or pfQuest.updateQuestLog
  if busy or started + 30 > GetTime() then return end
  if target.seen or getn(GetCandidates(target)) == 0 then
    route.targetGone = route.targetGone or GetTime()
    if route.targetGone + 4 < GetTime() then
      Message("\"" .. target.title .. "\" is no longer in your quest log. The arrow points to the nearest objective again.")
      route:ClearTarget()
    end
  else
    route.targetGone = nil
  end
end)

-- [[ Uebersicht aller Quests ]]

-- Alle Quests aus dem Log, die naechste zuerst.
function route:GetQuestList()
  local list = {}
  for questid, data in pairs(pfQuest.questlog or {}) do
    local title, level, _, _, _, complete = pfQuestCompat.GetQuestLogTitle(data.qlogid)
    if title == data.title then
      local id = type(questid) == "number" and questid or nil
      local info = self:Resolve({ title = data.title, questid = questid, addon = "PFQUEST" })
      insert(list, {
        questid = questid,
        title = data.title,
        level = tonumber(level),
        complete = complete,
        info = info,
        distance = info and info.distance,
        skipped = self:IsSkipped({ questid = id, title = data.title }),
      })
    end
  end
  sort(list, function(a, b)
    local ad, bd = a.distance or 1e9, b.distance or 1e9
    if ad ~= bd then return ad < bd end
    return a.title < b.title
  end)
  return list
end

function route:FormatDistance(info)
  if not info then return "" end
  local entry = info.entry
  if not info.distance then
    return entry and pfMap:GetMapNameByID(entry.map) or ""
  end
  if not info.yards then
    return string.format("%.1f", info.distance)
  elseif info.distance >= 1000 then
    return string.format("%.1fk yd", info.distance / 1000)
  end
  return string.format("%d yd", info.distance + 0.5)
end

-- Eine Quest weiter oder zurueck. Vor der ersten steht die Automatik.
function route:Cycle(step)
  local list, names = {}, self:GetQuestList()
  for _, quest in ipairs(names) do
    if quest.info then insert(list, quest) end
  end
  local current = 0
  for index, quest in ipairs(list) do
    if self.target and self.target.questid == quest.questid then current = index end
  end
  local count = getn(list) + 1
  local nextIndex = math.mod(current + step + count, count)
  if nextIndex == 0 then
    self:ClearTarget()
  else
    self:SetQuest(list[nextIndex].questid, list[nextIndex].title)
  end
end

-- Quest nach Textteil waehlen (Chatbefehl).
function route:SelectByName(text)
  text = string.lower(text or "")
  for _, quest in ipairs(self:GetQuestList()) do
    if strfind(string.lower(quest.title), text, 1, true) then
      self:SetQuest(quest.questid, quest.title)
      Message("Arrow follows \"" .. quest.title .. "\".")
      return true
    end
  end
  Message("No quest in your log matches \"" .. text .. "\".")
end
