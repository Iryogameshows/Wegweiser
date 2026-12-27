if WW_Blocked then return end -- Performance: cache frequently-used globals
local pairs = pairs
local floor, ceil, sqrt, abs = math.floor, math.ceil, math.sqrt, math.abs
local sin, cos, rad, pi = math.sin, math.cos, math.rad, math.pi
-- WoW's global atan2 returns degrees; fallback for clients without it
local atan2 = atan2 or function(x, y)
  return math.deg(math.atan2(x, y))
end
local min, max = math.min, math.max
local getn, insert, sort = table.getn, table.insert, table.sort
local GetTime = GetTime

-- table.getn doesn't return sizes on tables that
-- are using a named index on which setn is not updated
local function tablesize(tbl)
  local count = 0
  for _ in pairs(tbl) do
    count = count + 1
  end
  return count
end

local function modulo(val, by)
  return val - floor(val / by) * by
end

local function GetNearest(xstart, ystart, db, blacklist)
  local nearest = nil
  local best = nil

  for id, data in pairs(db) do
    if data[1] and data[2] and not blacklist[id] then
      local x, y = xstart - data[1], ystart - data[2]
      -- Use squared distance for comparison (avoid sqrt)
      local distSq = x * x + y * y

      local replace = not nearest or distSq < nearest
      if distSq == nearest and best then
        local previous = db[best]
        -- Keep equal-distance choices stable even when db was rebuilt through
        -- pairs(). Coordinates are sufficient; the index is a final tie-break.
        replace = data[1] < previous[1]
          or (data[1] == previous[1] and (data[2] < previous[2] or (data[2] == previous[2] and id < best)))
      end

      if replace then
        nearest = distSq
        best = id
      end
    end
  end

  if not best then
    return
  end

  blacklist[best] = true
  return db[best]
end

-- connection between objectives
local objectivepath = {}

-- connection between player and the first objective
local playerpath = {} -- worldmap
local mplayerpath = {} -- minimap

local function ClearPath(path)
  for id, tex in pairs(path) do
    tex.enable = nil
    tex:Hide()
  end
end

local function DrawLine(path, x, y, nx, ny, hl, minimap)
  local display = true
  local zoom = 1

  -- calculate minimap variables
  local xplayer, yplayer, xdraw, ydraw
  if minimap then
    -- player coords
    xplayer, yplayer = GetPlayerMapPosition("player")
    xplayer, yplayer = xplayer * 100, yplayer * 100

    -- query minimap zoom/size data
    local mZoom = pfMap.drawlayer:GetZoom()
    local mapID = pfMap:GetMapIDByName(GetRealZoneText())
    local mapZoom = pfMap.minimap_zoom[pfMap.minimap_indoor()][mZoom]
    local mapWidth = pfMap.minimap_sizes[mapID] and pfMap.minimap_sizes[mapID][1] or 0
    local mapHeight = pfMap.minimap_sizes[mapID] and pfMap.minimap_sizes[mapID][2] or 0

    -- calculate drawlayer size
    xdraw = pfMap.drawlayer:GetWidth() / (mapZoom / mapWidth) / 100
    ydraw = pfMap.drawlayer:GetHeight() / (mapZoom / mapHeight) / 100
    zoom = ((mapZoom / mapWidth) + (mapZoom / mapHeight)) * 3
  end

  -- general
  local dx, dy = x - nx, y - ny
  local dots = ceil(math.sqrt(dx * 1.5 * dx * 1.5 + dy * dy)) / zoom

  for i = (minimap and 1 or 2), dots - (minimap and 1 or 2) do
    local xpos = nx + dx / dots * i
    local ypos = ny + dy / dots * i

    if minimap then
      -- adjust values to minimap
      xpos = (xplayer - xpos) * xdraw
      ypos = (yplayer - ypos) * ydraw

      -- check if dot should be visible
      if pfUI.minimap then
        display = (abs(xpos) + 1 < pfMap.drawlayer:GetWidth() / 2 and abs(ypos) + 1 < pfMap.drawlayer:GetHeight() / 2)
            and true
          or nil
      else
        local distance = sqrt(xpos * xpos + ypos * ypos)
        display = (distance + 1 < pfMap.drawlayer:GetWidth() / 2) and true or nil
      end
    else
      -- adjust values to worldmap
      xpos = xpos / 100 * WorldMapButton:GetWidth()
      ypos = ypos / 100 * WorldMapButton:GetHeight()
    end

    if display then
      local nline = tablesize(path) + 1
      for id, tex in pairs(path) do
        if not tex.enable then
          nline = id
          break
        end
      end

      path[nline] = path[nline] or (minimap and pfMap.drawlayer or WorldMapButton.routes):CreateTexture(nil, "OVERLAY")
      path[nline]:SetWidth(6)
      path[nline]:SetHeight(6)
      path[nline]:SetTexture(pfQuestConfig.path .. "\\img\\route")
      if hl and minimap then
        path[nline]:SetVertexColor(0.6, 0.4, 0.2, 0.5)
      elseif hl then
        path[nline]:SetVertexColor(1, 0.8, 0.4, 1)
      else
        path[nline]:SetVertexColor(0.75, 0.6, 0.4, 0.8)
      end

      path[nline]:ClearAllPoints()

      if minimap then -- draw minimap
        path[nline]:SetPoint("CENTER", pfMap.drawlayer, "CENTER", -xpos, ypos)
      else -- draw worldmap
        path[nline]:SetPoint("CENTER", WorldMapButton, "TOPLEFT", xpos, -ypos)
      end

      path[nline]:Show()
      path[nline].enable = true
    end
  end
end

pfQuest.route = CreateFrame("Frame", "pfQuestRoute", WorldFrame)
pfQuest.route.firstnode = nil
pfQuest.route.coords = {}

-- Declared here (ahead of its later re-declaration below, which now just
-- reuses this upvalue) so Reset() can drop a stale automatic-target lock.
-- Without this, a target picked before a map/zone change could keep winning
-- the "stay put" tie-break in OnUpdate even after it stopped being the
-- nearest candidate, since Reset() only ever cleared self.coords/firstnode.
local automaticTargetKey = nil

pfQuest.route.Reset = function(self)
  self.coords = {}
  self.firstnode = nil
  self.recalculate = true
  self.lastDrawX = nil
  self.lastDrawY = nil
  self.lastDrawNode = nil
  automaticTargetKey = nil
end

pfQuest.route.Clear = function(self)
  self:Reset()
  -- Raw objective candidates are kept outside coords so movement can select
  -- the nearest spawn cheaply. A full clear must discard that cache as well,
  -- otherwise OnUpdate immediately restores the route and re-shows the arrow.
  self.rawObjectiveCandidates = nil
  ClearPath(objectivepath)
  ClearPath(playerpath)
  ClearPath(mplayerpath)
end

pfQuest.route.AddPoint = function(self, tbl)
  table.insert(self.coords, tbl)
  self.firstnode = nil
  self.recalculate = true
end

-- A party-quest pin never gets a "cluster" pin (that only happens inside
-- pfDatabase:SearchQuestID, tied to the player's own qlogid), so it stays a
-- raw, un-clustered spawn candidate here instead of going through AddPoint.
-- Ported from pfQuest-HDB's route.lua, where the same mechanism handles its
-- closed-map item objectives.
pfQuest.route.SetRawObjectiveCandidates = function(self, candidates)
  if candidates and next(candidates) then
    self.rawObjectiveCandidates = candidates
    return
  end

  if not self.rawObjectiveCandidates then return end
  self.rawObjectiveCandidates = nil
  for index = table.getn(self.coords), 1, -1 do
    if self.coords[index][5] then table.remove(self.coords, index) end
  end
  self.firstnode = nil
  self.recalculate = true
end

-- Update point distances on demand. The route's OnUpdate normally calls this
-- while the player moves, but consumers such as the tracker can request an
-- immediate, consistent snapshot when changing sort modes.
pfQuest.route.UpdateDistances = function(self)
  local xplayer, yplayer = GetPlayerMapPosition("player")
  if xplayer == 0 and yplayer == 0 then return nil end

  for id, data in ipairs(self.coords) do
    if data[1] and data[2] then
      local x, y = (xplayer * 100 - data[1]) * 1.5, yplayer * 100 - data[2]
      self.coords[id][4] = ceil(math.sqrt(x * x + y * y) * 100) / 100
    end
  end
  return true
end

local lastpos, completed = 0, 0
local function TargetKey(data)
  if not data then return nil end
  local node = data[3]
  return tostring(data[1]) .. ":" .. tostring(data[2]) .. ":" .. tostring(node and (node.title or node.spawn) or "")
end
local function sortfunc(a, b)
  -- Im Menue uebersprungene Quests kommen im Automatikbetrieb zuletzt.
  local askip, bskip = pfQuest.route:IsSkipped(a[3]), pfQuest.route:IsSkipped(b[3])
  if askip ~= bskip then
    return bskip and true or false
  end
  -- Distances are rounded to two decimals, so ties are common.  UpdateNodes
  -- rebuilds its list through pairs(), whose order is undefined; without a
  -- deterministic tie-breaker the first route target can flip every refresh.
  -- Some legacy map pins have no coordinate pair, so UpdateDistances leaves
  -- their distance nil. Keep those incomplete points after usable targets.
  local adistance = tonumber(a[4]) or math.huge
  local bdistance = tonumber(b[4]) or math.huge
  if adistance ~= bdistance then
    return adistance < bdistance
  end
  local ax, bx = tonumber(a[1]) or math.huge, tonumber(b[1]) or math.huge
  if ax ~= bx then
    return ax < bx
  end
  local ay, by = tonumber(a[2]) or math.huge, tonumber(b[2]) or math.huge
  if ay ~= by then
    return ay < by
  end

  local an = a[3] and (a[3].title or a[3].spawn or "") or ""
  local bn = b[3] and (b[3].title or b[3].spawn or "") or ""
  return tostring(an) < tostring(bn)
end
pfQuest.route:SetScript("OnUpdate", function()
  local xplayer, yplayer = GetPlayerMapPosition("player")
  local wrongmap = xplayer == 0 and yplayer == 0 and true or nil
  local curpos = xplayer + yplayer

  -- limit distance and route updates to once per .1 seconds
  if (this.tick or 5) > GetTime() and lastpos == curpos then
    return
  else
    this.tick = GetTime() + 1
  end

  -- limit to a maxium of each .05 seconds even on position change
  if (this.throttle or 0.2) > GetTime() then
    return
  else
    this.throttle = GetTime() + 0.05
  end

  -- save current position
  lastpos = curpos

  -- update distances to player
  this:UpdateDistances()

  -- Gewaehltes Ziel neu bestimmen (naechste Stelle dieser Quest).
  this:UpdateTarget()

  -- Automatik: beim Laufen auf ein deutlich naeheres Ziel wechseln. Der
  -- Abstand verhindert, dass zwei aehnlich nahe Ziele staendig tauschen.
  if not this.target and pfQuest_config["arrowswitch"] ~= "0" and this.coords[1] and this.coords[1][4] then
    local current = this.coords[1][4]
    for _, data in ipairs(this.coords) do
      if data[4] and data[4] + this.SwitchMargin(current) < current and not this:IsSkipped(data[3]) then
        this.recalculate = true
        break
      end
    end
  end

  -- Keep a single raw party-objective route point, but choose it on every
  -- movement tick, mirroring pfQuest-HDB's route.lua.
  if not this.target and this.rawObjectiveCandidates then
    local nearest, nearestDistance
    for _, candidate in ipairs(this.rawObjectiveCandidates) do
      local dx, dy = (xplayer * 100 - candidate[1]) * 1.5, yplayer * 100 - candidate[2]
      candidate[4] = ceil(math.sqrt(dx * dx + dy * dy) * 100) / 100
      if not nearestDistance or candidate[4] < nearestDistance then
        nearest, nearestDistance = candidate, candidate[4]
      end
    end
    if nearest and TargetKey(nearest) ~= automaticTargetKey then
      for index = table.getn(this.coords), 1, -1 do
        if this.coords[index][5] then table.remove(this.coords, index) end
      end
      table.insert(this.coords, nearest)
      this.firstnode = nil
      this.recalculate = true
      -- Update the lock immediately: the "stay near current pick" stability
      -- check below still reads the pre-swap key on this same tick otherwise.
      automaticTargetKey = TargetKey(nearest)
    end
  end

  -- Reorder only when the available route nodes or an explicit target change.
  -- Re-sorting every second while the player moves causes route flicker and
  -- expensive map redraws without improving the selected objective.
  if this.recalculate then
    table.sort(this.coords, sortfunc)

    -- Map-position updates have slight jitter. Keep the current automatic
    -- target while it remains close to the best candidate, otherwise two
    -- nearby objectives can continuously trade places and redraw the route.
    if not this.target and automaticTargetKey and this.coords[1] then
      local previousIndex
      for id, data in ipairs(this.coords) do
        if TargetKey(data) == automaticTargetKey then
          previousIndex = id
          break
        end
      end
      if previousIndex and previousIndex > 1 then
        local previous = this.coords[previousIndex]
        if previous[4] and this.coords[1][4] and not this:IsSkipped(previous[3])
          and previous[4] <= this.coords[1][4] + this.SwitchMargin(previous[4]) then
          table.remove(this.coords, previousIndex)
          table.insert(this.coords, 1, previous)
        end
      end
    end

    -- Das gewaehlte Ziel steht immer vorn. Liegt es nicht auf der gerade
    -- angezeigten Karte, wird keine Wegstrecke gezeichnet; der Pfeil selbst
    -- arbeitet unabhaengig davon (arrow.lua).
    for index = table.getn(this.coords), 1, -1 do
      if this.coords[index][6] then table.remove(this.coords, index) end
    end
    this.targetMissing = nil
    if this.target then
      local entry = this.resolved and this.resolved.entry
      if entry and entry.map == this:GetDisplayedMap() then
        table.insert(this.coords, 1, { entry[1], entry[2], entry[3], this.resolved.units or 0, nil, true })
      else
        this.targetMissing = true
      end
    end

    automaticTargetKey = not this.target and TargetKey(this.coords[1]) or nil

    this.recalculate = nil
  end

  -- abort without any nodes or distances
  if this.targetMissing or not this.coords[1] or not this.coords[1][4] or pfQuest_config["routes"] == "0"
    or (not this.target and this:IsSkipped(this.coords[1][3])) then
    this.firstnode = nil
    ClearPath(objectivepath)
    ClearPath(playerpath)
    ClearPath(mplayerpath)
    return
  end

  -- check first node for changes
  if this.firstnode ~= tostring(this.coords[1][1] .. this.coords[1][2]) then
    this.firstnode = tostring(this.coords[1][1] .. this.coords[1][2])

    -- recalculate objective paths
    local route = { [1] = this.coords[1] }
    local blacklist = { [1] = true }
    for i = 2, table.getn(this.coords) do
      if route[i - 1] then -- make sure the route was not blacklisted
        route[i] = GetNearest(route[i - 1][1], route[i - 1][2], this.coords, blacklist)
      end

      -- remove other item requirement gameobjects of same type from route
      if route[i] and route[i][3] and route[i][3].itemreq then
        for id, data in ipairs(this.coords) do
          if
            not blacklist[id]
            and data[1]
            and data[2]
            and data[3]
            and data[3].itemreq
            and data[3].itemreq == route[i][3].itemreq
          then
            blacklist[id] = true
          end
        end
      end
    end

    ClearPath(objectivepath)
    for i, data in pairs(route) do
      if i > 1 then
        DrawLine(objectivepath, route[i - 1][1], route[i - 1][2], route[i][1], route[i][2])
      end
    end

    -- route calculation timestamp
    completed = GetTime()
  end

  if wrongmap then
    -- hide player-to-object path
    ClearPath(playerpath)
    ClearPath(mplayerpath)
    this.lastDrawX = nil
    this.lastDrawY = nil
  else
    -- only redraw player-to-object path when position has changed enough to
    -- produce a visible difference — DrawLine places one dot-texture per unit
    -- of distance, so sub-threshold redraws are pure waste.
    -- also invalidate when the target node changed (firstnode flip).
    local px, py = xplayer * 100, yplayer * 100
    local dx = (this.lastDrawX or px + 1) - px
    local dy = (this.lastDrawY or py + 1) - py
    local moved = dx * dx + dy * dy
    local targetChanged = this.lastDrawNode ~= this.firstnode

    if moved > 0.09 or targetChanged then -- threshold: 0.3 map units squared
      this.lastDrawX = px
      this.lastDrawY = py
      this.lastDrawNode = this.firstnode

      -- draw player-to-object path
      ClearPath(playerpath)
      ClearPath(mplayerpath)
      DrawLine(playerpath, px, py, this.coords[1][1], this.coords[1][2], true)

      -- also draw minimap path if enabled
      if pfQuest_config["routeminimap"] == "1" then
        DrawLine(mplayerpath, px, py, this.coords[1][1], this.coords[1][2], true, true)
      end
    end
  end
end)

pfQuest.route.drawlayer = CreateFrame("Frame", "pfQuestRouteDrawLayer", WorldMapButton)
pfQuest.route.drawlayer:SetFrameLevel(113)
pfQuest.route.drawlayer:SetAllPoints()

WorldMapButton.routes = CreateFrame("Frame", "pfQuestRouteDisplay", pfQuest.route.drawlayer)
WorldMapButton.routes:SetAllPoints()
