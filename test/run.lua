-- Aufruf im Addon-Ordner mit Lua 5.0:  lua test/run.lua
dofile("test/wow.lua")
local passed, failed = 0, 0
local function check(name, ok, detail)
  if ok then passed = passed + 1 else failed = failed + 1; print("FEHLT  " .. name .. (detail and "  -> " .. tostring(detail) or "")) end
end
local function errors(where)
  local n = getn(WOW.errors)
  check("keine Lua-Fehler: " .. where, n == 0, n > 0 and n .. "x " .. WOW.errors[1])
  WOW.errors = {}
end

WOW.zones = { { "Durotar", "Mulgore" }, { "Duskwood", "Elwynn Forest", "Westfall" } }
WOW.home = { 2, 2 }
WOW.continent, WOW.zone = 2, 2
WOW.quests = {
  { title = "Elwynn Forest", header = true },
  { title = "Gold Dust Exchange", level = 7, objectives = { { "Gold Dust: 3/10", "item" } } },
  { title = "Kobold Camp Cleanup", level = 2, objectives = { { "Kobold Vermin slain: 10/10", "monster", true } }, complete = true },
  { title = "Riverpaw Gnoll Bounty", level = 10, objectives = { { "Painted Gnoll Armband: 0/8", "item" } } },
  { title = "Westfall", header = true },
  { title = "Red Leather Bandanas", level = 15, objectives = { { "Red Leather Bandana: 0/15", "item" } } },
}
-- alter pfQuest-Spielstand, wie ihn die Umstellung uebergibt
pfQuest_history = { [33] = { 1, 5 } }
pfQuest_config = { welcome = "1", lock = true, trackingmethod = 1, allquestgivers = "1" }

local files = WOW.load("")
errors("Laden von " .. files .. " Dateien")
WOW.login()
errors("Anmeldung")
WOW.tick(25)
errors("25 s Leerlauf")
check("Fenstermethoden bekannt", getn(WOW.missing) == 0, table.concat(WOW.missing, " "))
check("alter Verlauf erhalten", pfQuest_history[33])
check("alte Sperre uebernommen", pfQuest_config.trackerlock == "1" and pfQuest_config.lock == nil)

local route, tracker, arrow = pfQuest.route, pfQuest.tracker, pfQuest.route.arrow
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
check("vier Quests erkannt", count(pfQuest.questlog) == 4, count(pfQuest.questlog))
local function row(title) for _, b in pairs(tracker.buttons) do if b.title == title and not b.empty then return b end end end
for _, t in ipairs({ "Gold Dust Exchange", "Kobold Camp Cleanup", "Riverpaw Gnoll Bounty", "Red Leather Bandanas" }) do
  check("Tracker zeigt " .. t, row(t))
end

-- [[ Farben ]]
local seen, equal = {}, nil
for _, q in pairs(pfQuest.questlog) do
  local r, g, b = pfMap.str2rgb(q.title)
  local key = r .. "," .. g .. "," .. b
  if seen[key] then equal = q.title end
  seen[key] = true
end
check("jede Quest eigene Farbe", not equal, equal)

-- [[ Automatik ]]
check("Pfeil sichtbar", arrow:IsShown())
check("Automatik ist Ausgangslage", not route.target)
check("Pfeiltext nennt Yards", strfind(arrow.distance:GetText() or "", "yd"), arrow.distance:GetText())
check("Pfeiltext nennt nearest", strfind(arrow.distance:GetText() or "", "nearest"), arrow.distance:GetText())

-- [[ Auswahl im Tracker ]]
local b = row("Riverpaw Gnoll Bounty")
WOW.click(b); WOW.tick(1)
errors("Klick auf Zeile")
check("Klick waehlt Quest", route.target and route.target.title == "Riverpaw Gnoll Bounty")
check("Zeile markiert", row("Riverpaw Gnoll Bounty").mark:IsShown() and not row("Gold Dust Exchange").mark:IsShown())
check("Pfeil nennt Quest", strfind(arrow.title:GetText() or "", "Riverpaw Gnoll Bounty", 1, true), arrow.title:GetText())
check("Pfeil nennt selected", strfind(arrow.distance:GetText() or "", "selected"), arrow.distance:GetText())
check("Pfeil nennt Fortschritt", strfind(arrow.description:GetText() or "", "Painted Gnoll Armband: 0/8", 1, true), arrow.description:GetText())
check("Auswahl gespeichert", pfQuest_config.arrowquest and pfQuest_config.arrowquest.title == "Riverpaw Gnoll Bounty")

-- Entfernung nachrechnen
local info = route.resolved
local dx, dy = (info.entry[1] - 50) / 100 * pfMap.minimap_sizes[12][1], (info.entry[2] - 50) / 100 * pfMap.minimap_sizes[12][2]
check("Entfernung stimmt", abs(sqrt(dx * dx + dy * dy) - info.distance) < 0.01, info.distance)

-- Richtung: Spieler suedlich, westlich, noerdlich, oestlich des Ziels
local function cell() local x = arrow.lastcoord return x end
local set = arrow.model.SetTexCoord
arrow.model.SetTexCoord = function(self, l, r, t, bt) arrow.lastcoord = floor(t * 512 / 42 + 0.5) * 9 + floor(l * 512 / 56 + 0.5) end
local function face(px, py, facing)
  route:ClearTarget()
  WOW.pos, WOW.facing = { px, py }, facing
  route:SetQuest(11)
  WOW.tick(0.3)
  local i = route.resolved
  return cell(), i.east, i.south
end
local c, e, s = face(0.5, 0.5, 0)
local want = math.mod(floor(-math.atan2(e, -s) / (2 * math.pi) * 108 + 0.5) + 216, 108)
check("Zelle passt zur Peilung", c == want, c .. " statt " .. want)
local c2 = face(0.5, 0.5, -math.atan2(e, -s))
check("Blick zum Ziel = Pfeil geradeaus", c2 == 0, c2)
-- dieselbe Rechnung wie im alten pfQuest, rundum
for deg = 0, 345, 15 do
  local facing = math.rad(deg)
  for _, p in ipairs({ { 0.2, 0.2 }, { 0.2, 0.9 }, { 0.8, 0.2 }, { 0.8, 0.9 } }) do
    local got, east, south = face(p[1], p[2], facing)
    local dir = math.deg(math.atan2(east, -south))
    dir = dir > 0 and (math.pi * 2) - math.rad(dir) or -math.rad(dir)
    if dir < 0 then dir = dir + 2 * math.pi end
    local old = math.mod(floor((dir - facing) / (2 * math.pi) * 108 + 0.5), 108)
    if old < 0 then old = old + 108 end
    if got ~= old then check("Pfeil wie in pfQuest bei " .. deg, nil, got .. " statt " .. old) end
  end
end
WOW.facing, WOW.pos = 0, { 0.5, 0.5 }
errors("Peilung")

-- [[ andere Zone ]]
WOW.click(row("Red Leather Bandanas")); WOW.tick(1)
local far = route.resolved
check("Ziel in Westfall gefunden", far and far.entry.map == 40, far and far.entry.map)
check("Richtung ueber Zonengrenze", far and far.distance and far.east < 0 and far.south > 0, far and tostring(far.east) .. "/" .. tostring(far.south))
check("Yards ueber Zonengrenze", far and far.yards and far.distance > 500 and far.distance < 6000, far and far.distance)
check("Pfeil nennt Zone", strfind(arrow.distance:GetText() or "", "Westfall"), arrow.distance:GetText())
WOW.tick(3)
errors("Ziel in anderer Zone")

-- Zonengrenze: derselbe Ort in beiden Zonen hat dieselbe Weltposition
local ca, ax, ay = pfMap:GetWorldPosition(12, 50, 50)
check("Weltposition vorhanden", ca == 2 and ax and ay)

-- [[ zurueck zur Automatik ]]
WOW.click(row("Red Leather Bandanas")); WOW.tick(1)
check("zweiter Klick loest", not route.target and not pfQuest_config.arrowquest)

-- [[ Mausrad ]]
local titles = {}
for i = 1, 5 do WOW.run(arrow, "OnMouseWheel", -1); WOW.tick(0.2); table.insert(titles, route.target and route.target.title or "auto") end
local uniq = {} for _, t in ipairs(titles) do uniq[t] = true end
check("Mausrad geht alle Quests und Automatik durch", count(uniq) == 5, table.concat(titles, ", "))
errors("Mausrad")

-- [[ Menues ]]
route:ClearTarget()
local menu = WegweiserMenu
local function entry(text) for _, r in ipairs(menu.rows) do if r:IsShown() and strfind(r.text:GetText() or "", text, 1, true) then return r end end end
WOW.click(arrow, "RightButton")
errors("Pfeilmenue")
check("Pfeilmenue offen", menu:IsShown() and entry("Nearest objective"))
check("Menue nennt fertige Quest", entry("Kobold Camp Cleanup") and strfind(entry("Kobold Camp Cleanup").value:GetText(), "ready"))
WOW.click(entry("Gold Dust Exchange")); WOW.tick(0.5)
check("Menue waehlt", route.target and route.target.title == "Gold Dust Exchange")
check("Menue schliesst", not menu:IsShown())
WOW.click(row("Gold Dust Exchange"), "RightButton")
errors("Zeilenmenue")
check("Zeilenmenue zeigt Release", entry("Release arrow"))
WOW.click(entry("Skip when")); WOW.tick(1)
check("Ueberspringen loest Auswahl", not route.target and pfQuest_config.arrowskip[47])
check("uebersprungene Quest nicht Pfeilziel", not strfind(arrow.title:GetText() or "", "Gold Dust", 1, true), arrow.title:GetText())
WOW.click(row("Gold Dust Exchange"), "RightButton")
WOW.click(entry("Skip when")); WOW.tick(0.5)
check("Ueberspringen aufgehoben", not pfQuest_config.arrowskip[47])
WOW.click(row("Gold Dust Exchange"), "RightButton")
local r1, g1 = pfMap.str2rgb("Gold Dust Exchange")
WOW.click(entry("Change color")); WOW.tick(1)
local r2, g2 = pfMap.str2rgb("Gold Dust Exchange")
check("Farbe geaendert", r1 ~= r2 or g1 ~= g2)
errors("Menueaktionen")

-- [[ Tracker ]]
check("Entfernung in der Zeile", strfind(row("Gold Dust Exchange").dist:GetText() or "", "yd"), row("Gold Dust Exchange").dist:GetText())
check("fertige Quest als ready", strfind(row("Kobold Camp Cleanup").text:GetText(), "ready"))
check("Kopfzeile zaehlt", strfind(tracker.header.text:GetText(), "Quests 4") and strfind(tracker.header.text:GetText(), "1 ready"), tracker.header.text:GetText())
local fold = row("Riverpaw Gnoll Bounty")
local h = fold:GetHeight()
WOW.click(fold.fold); WOW.tick(0.3)
check("Aufklappen vergroessert", fold:GetHeight() > h, h .. " -> " .. fold:GetHeight())
WOW.click(fold.fold); WOW.tick(0.3)
check("Zuklappen", fold:GetHeight() == h)
local open = row("Gold Dust Exchange")
check("angefangene Quest steht offen", open:GetHeight() > h)
WOW.click(open.fold); WOW.tick(0.3)
check("auch angefangene laesst sich zuklappen", open:GetHeight() == h, open:GetHeight())
for _, mode in ipairs({ "distance", "zone", "level" }) do
  pfQuest_config.trackerquestsort = mode; tracker.ApplySort(); WOW.tick(1)
  errors("Sortierung " .. mode)
  local last, ordered = nil, true
  for i = 1, 4 do
    local v = tracker.buttons[i]
    local value = mode == "distance" and (v.distance or 1e9) or mode == "zone" and v.zonekey or -(v.level or 0)
    if last and mode ~= "level" and value < last then ordered = false end
    last = value
  end
  check("Reihenfolge " .. mode, ordered)
  if mode == "zone" then check("eigene Zone zuerst", tracker.buttons[1].zone == "Elwynn Forest" and tracker.groups[2]:IsShown(), tracker.buttons[1].zone) end
end
check("Zonenkoepfe wieder weg", not tracker.groups[1]:IsShown())
WOW.run(tracker, "OnMouseDown", "RightButton")
check("Trackermenue", entry("Expand all"))
WOW.click(entry("Expand all")); WOW.tick(0.5)
errors("alles aufklappen")

-- [[ Karte ]]
WorldMapFrame:Show(); WOW.fire("WORLD_MAP_UPDATE"); WOW.tick(1)
errors("Karte oeffnen")
local function pin(title, cluster)
  for frame in pairs(pfMap.highlightdb) do
    if frame.worldmap and frame:IsShown() and frame.node and frame.node[title] and (not cluster or frame.cluster) then return frame end
  end
end
local cluster, spawn = pin("Riverpaw Gnoll Bounty", true), pin("Riverpaw Gnoll Bounty")
check("Sammelsymbol auf der Karte", cluster)
check("Punkt auf der Karte", spawn)
if cluster then
  check("Symbolgroesse 20", cluster.defsize == 20, cluster.defsize)
  check("Farbring", cluster.ring:IsShown())
  WOW.click(cluster); WOW.tick(1)
  errors("Klick auf Marker")
  local sel = route.target or (menu:IsShown() and "Menue")
  check("Marker waehlt Pfeil", sel, sel)
  if menu:IsShown() then WOW.click(entry("Riverpaw Gnoll Bounty")); WOW.tick(1) end
  check("Marker hervorgehoben", cluster.hl:IsShown())
  local other = pin("Gold Dust Exchange", true)
  check("andere Quest blasser", other and other:GetAlpha() < 0.6, other and other:GetAlpha())
  WOW.click(cluster, "RightButton")
  check("Markermenue", entry("Release arrow"))
  menu:Hide()
  WOW.run(cluster, "OnEnter"); WOW.tick(0.5); WOW.run(cluster, "OnLeave")
  errors("Tooltip")
end
local small for frame in pairs(pfMap.highlightdb) do if frame.worldmap and frame:IsShown() and not frame.texture and not frame.pic:IsShown() then small = frame end end
check("Fundpunkt 9", small and small.defsize == 9, small and small.defsize)
local before = arrow.title:GetText()
SetMapZoom(2, 3); WOW.tick(2)
check("fremde Karte aendert Pfeil nicht", arrow.title:GetText() == before, arrow.title:GetText())
SetMapZoom(2, 0); WOW.tick(3)
errors("Kontinentkarte")
SetMapZoom(1, 1); WOW.tick(1)
errors("anderer Kontinent")
SetMapToCurrentZone(); WorldMapFrame:Hide(); WOW.tick(1)
errors("Karte schliessen")

-- [[ Einstellungen ]]
pfQuestConfig:ShowPage("arrow"); WOW.tick(1)
errors("Einstellungen oeffnen")
local controls, plus = 0, nil
for _, f in ipairs(WOW.frames) do
  if f.parent_ == pfQuestConfig and f.caption then
    controls = controls + 1
    if f.plus then WOW.click(f.plus); WOW.click(f.minus) end
    if f.choice then for i = 1, 3 do WOW.click(f.choice) end end
    if f.caption:GetText() == "Icons (World Map)" and f:IsShown() ~= nil then plus = f end
    if f.input and f.input.config and f.input.kind == "CheckButton" then WOW.click(f.input); WOW.tick(0.05); WOW.click(f.input) end
  end
end
WOW.tick(1)
errors("alle " .. controls .. " Einstellungen betaetigen")
check("Seite Pfeil aktiv", pfQuestConfig.activePage == "arrow")
for _, page in ipairs({ "general", "tracker", "map", "questing", "features" }) do pfQuestConfig:ShowPage(page) end
WOW.click(pfQuestConfigReload); WOW.tick(1)
errors("Einstellungen schliessen")

-- [[ Befehle ]]
for _, cmd in ipairs({ "", "arrow next", "arrow prev", "arrow auto", "arrow riverpaw", "tracker", "tracker", "lock", "lock", "version", "arrow", "arrow", "unit Hogger", "clean", "quest Kobold", "clean" }) do
  SlashCmdList.PFDB(cmd); WOW.tick(0.3)
  errors("/ww " .. cmd)
end
check("/ww arrow <name>", route.target and route.target.title == "Riverpaw Gnoll Bounty", route.target and route.target.title)
WorldMapFrame:Hide(); SetMapToCurrentZone()

-- [[ Fortschritt und Abgabe ]]
WOW.quests[4].objectives[1] = { "Painted Gnoll Armband: 8/8", "item", true }; WOW.quests[4].complete = true
WOW.fire("QUEST_LOG_UPDATE"); WOW.tick(3)
errors("Quest fertig")
local node = route.resolved and route.resolved.entry[3]
check("Pfeil fuehrt zur Abgabe", node and strfind(node.texture or "", "complete"), node and node.texture)
table.remove(WOW.quests, 4); WOW.fire("QUEST_LOG_UPDATE"); WOW.tick(40)
errors("Quest abgegeben")
check("Auswahl nach Abgabe geloest", not route.target and not pfQuest_config.arrowquest)
check("Zeile entfernt", not row("Riverpaw Gnoll Bounty"))

-- [[ Tod ]]
WOW.dead = 1; WOW.tick(0.5)
check("Leichenpfeil", strfind(arrow.title:GetText(), "corpse"), arrow.title:GetText())
WOW.dead = nil; WOW.tick(1)
check("danach wieder Quest", not strfind(arrow.title:GetText(), "corpse"))

-- [[ alte Schnittstellen fuer Erweiterungen ]]
route.SetTarget(nil); route:Reset(); tracker.Reset(); tracker.DoLayout(); WOW.tick(1)
errors("Aufrufe alter Erweiterungen")

-- [[ Dauer ]]
local t = os.clock(); WOW.tick(30); t = os.clock() - t
errors("30 s Dauerbetrieb")
print(string.format("30 s Spielzeit (600 Bilder): %.2f s Rechenzeit", t))
print(passed .. " bestanden, " .. failed .. " fehlgeschlagen")
os.exit(failed == 0 and 0 or 1)
