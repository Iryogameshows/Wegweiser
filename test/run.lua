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
check("Umstellung 1.3.0", pfQuest_config.showPartyProgress == "0" and pfQuest_config.trackerlock == "1")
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

-- [[ Klappen im Tracker ]]
for _, title in ipairs({ "Gold Dust Exchange", "Kobold Camp Cleanup", "Red Leather Bandanas" }) do
  local r = row(title)
  local before = r.fold.label:GetText()
  check("Klappzeichen da: " .. title, r.fold:IsVisible())
  check("Klappflaeche breit genug", r.fold:GetWidth() >= 30)
  WOW.click(r.fold); WOW.tick(0.2)
  local open = r.fold.label:GetText()
  check("Klick links klappt: " .. title, open ~= before, before)
  local lines = 0
  for _, o in pairs(r.objectives) do if o:IsShown() then lines = lines + 1 end end
  check("offen zeigt Zeilen, zu keine: " .. title, (open == "-") == (lines > 0), open .. " " .. lines)
  WOW.click(r.fold); WOW.tick(0.2)
  check("zweiter Klick klappt zurueck: " .. title, r.fold.label:GetText() == before)
end
WOW.click(row("Gold Dust Exchange").fold, "RightButton"); WOW.tick(0.1)
errors("Klappen")

-- [[ Questketten ]]
local qi = pfQuest.questinfo
local began = os.clock()
local tree = qi:GetZoneTree(12)
print(string.format("Questverzeichnis aufbauen: %.2f s", os.clock() - began))
began = os.clock(); qi:GetZoneTree(12)
print(string.format("Zone neu aufbauen: %.3f s", os.clock() - began))
local total, once, twice = 0, {}, nil
local function walk(nodes) for _, n in ipairs(nodes) do
  total = total + 1
  if once[n.id] then twice = n.id end
  once[n.id] = true
  assert(qi.states[n.state], n.state)
  walk(n.children)
end end
walk(tree)
check("Elwynn hat Quests", total > 40, total)
check("keine Quest doppelt", not twice, twice)
check("aktive Quest als aktiv", qi:GetState(11) == "active", qi:GetState(11))
check("erledigte Quest als erledigt", qi:GetState(33) == "done", qi:GetState(33))
for zone in pairs({ [12] = 1, [40] = 1, [10] = 1, [14] = 1, [33] = 1, [1519] = 1 }) do qi:GetZoneTree(zone) end
local prereq
for id in pairs(once) do if qi:GetState(id) == "prereq" and qi:GetNextStep(id) ~= id then prereq = id end end
check("Vorquest gefunden", prereq)
check("Vorquest ist machbar", prereq and qi:GetState(qi:GetNextStep(prereq)) ~= "prereq")
errors("Questketten")

-- Pfeil auf eine Quest, die man noch nicht hat
local open
for id in pairs(once) do
  local d = pfDB.quests.data[id]
  if qi:GetState(id) == "available" and d.start and d.start.U then open = id end
end
check("offene Quest in Elwynn", open)
pfQuest:PointToQuest(open); WOW.tick(1)
errors("Pfeil auf offene Quest")
check("Ziel gesetzt", route.target and route.target.questid == open)
check("Pfeil hat Ort", route.resolved and route.resolved.distance, qi:GetTitle(open))
local opentitle = qi:GetTitle(open)
WOW.tick(20)
check("Ziel bleibt", route.target and route.target.questid == open)
route:ClearTarget(); WOW.tick(0.5)
check("Hilfsmarke wieder weg", not (pfMap.titleIndex.PFDB and pfMap.titleIndex.PFDB[opentitle]))

-- Liste auf der Karte
SlashCmdList.PFDB("list"); WOW.tick(0.5)
errors("Questliste oeffnen")
local list = WegweiserQuestList
list.list.h = 400; WOW.tick(0.2)
check("Liste offen", list:IsVisible() and WorldMapFrame:IsShown())
check("Liste zeigt Zone", list.caption:GetText() == "Elwynn Forest", list.caption:GetText())
check("Liste gefuellt", getn(list.list.data) > 10 and getn(list.list.rows) == 22, getn(list.list.data) .. "/" .. getn(list.list.rows))
local n, fold = getn(list.list.data), nil
for _, r in ipairs(list.list.rows) do if r.fold:IsShown() and r.fold.label:GetText() == "+" then fold = fold or r end end
check("Kette zum Aufklappen", fold)
if fold then WOW.click(fold.fold); check("Kette klappt auf", getn(list.list.data) > n) end
local r1 = list.list.rows[1]
WOW.run(r1, "OnEnter"); WOW.run(r1, "OnLeave"); WOW.click(r1); WOW.tick(0.5); WOW.click(r1, "RightButton"); WOW.tick(0.2)
errors("Zeile der Questliste")
WOW.run(list.list, "OnMouseWheel", -1)
check("Mausrad blaettert", list.list.offset == 3, list.list.offset)
pfQuest_config.listdone = "0"; pfQuest:RefreshQuestList()
for _, e in ipairs(list.list.data) do if e.node.state == "done" and not e.node.open then check("Erledigte ausgeblendet", nil, e.node.id) end end
pfQuest_config.listdone = "1"
SetMapZoom(1, 1); WOW.fire("WORLD_MAP_UPDATE"); WOW.tick(0.5)
check("Liste folgt der Karte", list.caption:GetText() == "Durotar", list.caption:GetText())
SetMapZoom(1); WOW.fire("WORLD_MAP_UPDATE"); WOW.tick(0.5)
errors("Kontinentkarte mit Liste")
SetMapToCurrentZone(); SlashCmdList.PFDB("list"); check("Liste zu", not list:IsShown())
WorldMapFrame:Hide(); WOW.tick(0.5); route:ClearTarget()

-- Einzelheiten
local rewarded = 0
for id in pairs(WW_QuestRewards) do
  if rewarded < 300 and pfDB.quests.loc[id] and pfDB.quests.data[id] then rewarded = rewarded + 1; pfQuest:ShowQuestDetails(id) end
end
pfQuest:ShowQuestDetails(9); WOW.tick(0.1)
errors("Einzelheiten von " .. rewarded .. " Quests")
check("Fenster offen", WegweiserQuestDetails:IsVisible())
WOW.click(WegweiserQuestDetails.arrow); WegweiserQuestDetails:Hide()
WOW.click(pfQuestInfo)
GameTooltip.lines = {}
pfDatabase:ShowExtendedTooltip(9, GameTooltip, UIParent)
check("Belohnung im Tooltip", strfind(table.concat(GameTooltip.lines, "#"), "Experience | 110", 1, true))
errors("Belohnungen")
route:ClearTarget()

-- [[ Beute ]]
local mob = "Hogger"
local oldname, oldexists, olditem = UnitName, UnitExists, GetItemInfo
UnitName = function(u) if u == "mouseover" or u == "target" then return mob end return oldname(u) end
UnitExists = function(u) return u == "mouseover" and mob and 1 or nil end
UnitPlayerControlled = function() end
-- jeder zweite Gegenstand ist dem Client bekannt
GetItemInfo = function(id) if math.mod(id, 2) == 0 then return "Item" .. id, "item:" .. id, math.mod(id, 5), 1, "Armor", "Mail", 1, "", "tex" end end
local function hover() GameTooltip.lines = {}; GameTooltip:Show(); WOW.fire("UPDATE_MOUSEOVER_UNIT"); WOW.tick(0.2); return getn(GameTooltip.lines) end
local all = hover()
errors("Beute im Tooltip")
check("Beute im Tooltip: 5 Zeilen, Leerzeile, Rest", all == 7, all .. ": " .. table.concat(GameTooltip.lines, " # "))
pfQuest_config.loottips = "0"; check("Beute abschaltbar", hover() == 0); pfQuest_config.loottips = "1"
pfQuest_config.lootlines = "2"; check("Zeilenzahl einstellbar", hover() == 4); pfQuest_config.lootlines = "5"
WOW.ctrl, WOW.alt = 1, 1; WOW.tick(0.2); WOW.ctrl, WOW.alt = nil, nil
local loot = WegweiserLoot
check("Strg+Alt oeffnet Fenster", loot:IsVisible()); loot.list.h = 340; WOW.tick(1)
errors("Beutefenster")
check("Fenster nennt Gegner", strfind(loot.caption:GetText(), "Hogger"), loot.caption:GetText())
for _, tab in ipairs(loot.tabs) do WOW.click(tab) end
WOW.click(loot.tabs[1])
local last = loot.loot[getn(loot.loot)].item
pfBrowser_fav.items[last] = "x"; loot:Fill(); check("Favorit zuerst", loot.loot[1].item == last)
local first = loot.list.rows[1]
WOW.run(first, "OnEnter"); WOW.run(first, "OnLeave"); WOW.click(first, "RightButton")
check("Rechtsklick loest Favorit", not pfBrowser_fav.items[last])
WOW.click(loot.list.rows[1]); WOW.tick(0.5); WorldMapFrame:Hide(); SlashCmdList.PFDB("clean")
loot:Hide(); mob = "Gibt es nicht"; check("Gegner ohne Beute", hover() == 0)
mob = nil; hover(); SlashCmdList.PFDB("loot")
errors("Beute")
UnitName, UnitExists, GetItemInfo = oldname, oldexists, olditem
GameTooltip:Hide()
SlashCmdList.PFDB("arrow riverpaw"); WOW.tick(1)

-- [[ Laufende NPCs ]]
local live = pfQuest.live
SlashCmdList.PFDB("live")
check("ohne Erweiterung aus", not live:GetMethod() and not live:Apply({ entry = { 1, 1, { spawn = "x" } } }).live)

local W, H = pfMap.minimap_sizes[12][1], pfMap.minimap_sizes[12][2]
local npc, giver -- NPC-Ort in Yards
for id in pairs(once) do
  local d = pfDB.quests.data[id]
  if qi:GetState(id) == "available" and d.start and d.start.U and getn(d.start.U) == 1 then
    local u = pfDB.units.data[d.start.U[1]]
    local c = u and u.coords and getn(u.coords) == 1 and u.coords[1]
    if c and c[3] == 12 and c[1] > 30 and c[1] < 70 and c[2] > 40 and c[2] < 80 and (not giver or id < giver) then giver = id end
  end
end
local unitid = pfDB.quests.data[giver].start.U[1]
local npcname, base = pfDB.units.loc[unitid], pfDB.units.data[unitid].coords[1]
local target, tries, cleared = nil, 0, 0
local o = { UnitName, UnitExists, UnitXP, UnitIsPlayer, UnitIsDead }
UnitName = function(u) if u == "target" then return target end return o[1](u) end
UnitExists = function(u) return u == "target" and target and 1 or nil end
UnitIsDead = function(u) return nil end
UnitIsPlayer = function() return nil end
local function dist() local dx, dy = WOW.pos[1] * W - npc[1], WOW.pos[2] * H - npc[2] return sqrt(dx * dx + dy * dy) end
UnitXP = function(what, a, b)
  if what ~= "distanceBetween" then return 100 end
  if b == "player" then return 0 end
  return target == npcname and dist() or nil
end
TargetByName = function(n, exact) tries = tries + 1; if n == npcname and dist() < 100 then target = n end end
ClearTarget = function() cleared = cleared + 1; target = nil end
WOW.fire("PLAYER_ENTERING_WORLD"); WOW.tick(1)
check("UnitXP_SP3 erkannt", live:GetMethod() == "UnitXP_SP3", live:GetMethod())

-- Der NPC geht hin und her, der Spieler laeuft dem Pfeil nach (7 yd/s).
math.randomseed(7)
local late, reached, runs, share, within = 0, 0, 12, 0, 0
for run = 1, runs do
  target = nil
  local a, b = run * 2.1, run * 1.3
  npc = { base[1] / 100 * W + math.cos(b) * 35, base[2] / 100 * H + math.sin(b) * 35 }
  WOW.pos = { (base[1] / 100 * W + math.cos(a) * 80) / W, (base[2] / 100 * H + math.sin(a) * 80) / H }
  route:ClearTarget(); WOW.tick(62); pfQuest:PointToQuest(giver); WOW.tick(0.2)
  local heading, first, near = run, nil, nil
  for i = 1, 600 do
    if math.mod(i, 160) == 0 then heading = heading + 1.8 end
    npc[1], npc[2] = npc[1] + math.cos(heading) * 0.125, npc[2] + math.sin(heading) * 0.125
    local info = route:GetNavigation()
    if dist() > 5 and info.distance > 0.1 then
      WOW.pos = { WOW.pos[1] + info.east / sqrt(info.east ^ 2 + info.south ^ 2 + 0.01) * 0.35 / W, WOW.pos[2] + info.south / sqrt(info.east ^ 2 + info.south ^ 2 + 0.01) * 0.35 / H }
    end
    WOW.tick(0.05)
    if info.live == "(live)" and dist() > 10 then
      first = first or i / 20
      local tx, ty = npc[1] - WOW.pos[1] * W, npc[2] - WOW.pos[2] * H
      share = share + 1; within = within + (tx * info.east + ty * info.south > 0.7 * dist() * sqrt(info.east ^ 2 + info.south ^ 2) and 1 or 0)
    end
    if dist() < 6 then near = near or i / 20 end
  end
  if near then reached = reached + 1; late = max(late, near) else print("nicht erreicht, Lauf " .. run, dist()) end
end
print(string.format("Verfolgung: %d von %d erreicht, laengster Lauf %.1f s, bei \"live\" zu %.0f %% unter 45 Grad daneben", reached, runs, late, within / share * 100))
errors("Verfolgung per Entfernung")
local spent = os.clock(); WOW.tick(20); spent = os.clock() - spent
print(string.format("Verfolgung laeuft mit: %.1f ms je Sekunde Spielzeit (ganzes Addon)", spent / 20 * 1000))
check("laufender NPC wird erreicht", reached == runs, reached)
check("Richtung stimmt meistens", within / share > 0.9, within / share)
check("hat selbst anvisiert", tries > 0 and target == npcname)
check("Pfeil sagt live", strfind(arrow.distance:GetText(), "(live)", 1, true), arrow.distance:GetText())
check("Punkt auf der Minimap", live.miniDot:IsShown())
ToggleWorldMap(); WOW.tick(0.5); check("Punkt auf der Karte", live.worldDot:IsVisible()); WorldMapFrame:Hide()
-- abgewaehlt: eine Minute Ruhe, letzter Ort bleibt kurz stehen
target = nil; tries = 0; WOW.tick(10)
check("nach dem Abwaehlen Ruhe", tries == 0 and not target, tries)
check("Pfeil sagt gesehen", strfind(arrow.distance:GetText(), "seen", 1, true), arrow.distance:GetText())
WOW.tick(30); check("danach Datenbankort", not strfind(arrow.distance:GetText(), "seen", 1, true))
WOW.tick(30); check("spaeter wieder anvisiert", target == npcname)
-- im Kampf und mit eigenem Ziel nie
target = nil; pfQuest_config.livetarget = "0"; tries = 0; WOW.tick(70); check("Anvisieren abschaltbar", tries == 0)
pfQuest_config.livetarget = "1"; target = "Anderer"; WOW.tick(5); check("eigenes Ziel bleibt", target == "Anderer" and cleared == 0)

-- SuperWoW: genaue Position, auch nachdem das Ziel weg ist
target = npcname
SUPERWOW_VERSION = "1.4"
UnitExists = function(u) if u == "target" and target then return 1, "0xABC" end end
UnitPosition = function(u)
  if u == "player" then return 5000 - WOW.pos[2] * H, 9000 - WOW.pos[1] * W, 0 end
  if u == "0xABC" or u == "target" then return 5000 - npc[2], 9000 - npc[1], 0 end
end
WOW.pos = { base[1] / 100 + 0.02, base[2] / 100 }
WOW.fire("PLAYER_ENTERING_WORLD"); WOW.tick(0.5); target = nil; WOW.tick(0.5)
local info = route:GetNavigation()
check("SuperWoW erkannt", live:GetMethod() == "SuperWoW")
check("SuperWoW Ort genau", info.live == "(live)" and abs(info.east - (npc[1] - WOW.pos[1] * W)) < 0.1 and abs(info.south - (npc[2] - WOW.pos[2] * H)) < 0.1, info.live)
errors("Verfolgung per SuperWoW")
SUPERWOW_VERSION, UnitPosition, TargetByName, ClearTarget = nil, nil, nil, nil
UnitName, UnitExists, UnitXP, UnitIsPlayer, UnitIsDead = unpack(o)
WOW.fire("PLAYER_ENTERING_WORLD"); route:ClearTarget(); WOW.pos = { 0.5, 0.5 }
SlashCmdList.PFDB("arrow riverpaw"); WOW.tick(1)

-- [[ Gruppe ]]
local sent, group = 0, 0
local oldsend, oldgroup, oldunit = SendAddonMessage, GetNumPartyMembers, UnitName
SendAddonMessage = function() sent = sent + 1 end
GetNumPartyMembers = function() return group end
UnitName = function(u) if u == "party1" then return "Freund" end return oldunit(u) end
group = 1
local friend
local fire = WOW.fire
friend = function()
  for _, f in ipairs(WOW.frames) do if f.events.CHAT_MSG_ADDON then
    event = "CHAT_MSG_ADDON"; WOW.run(f, "OnEvent", "pfqt", "V1I782Q11:5:8:Painted Gnoll Armband;", "PARTY", "Freund")
  end end
end
local gnoll
for id in pairs(pfDB.items.data[782].U) do gnoll = gnoll or pfDB.units.loc[id] end
local function hint()
  GameTooltip.lines = {}
  pfMap:ShowTooltip({ quest = "Riverpaw Gnoll Bounty", title = "Riverpaw Gnoll Bounty", questid = 11, spawn = gnoll, item = { "Painted Gnoll Armband" }, addon = "PFQUEST" }, GameTooltip)
  return table.concat(GameTooltip.lines, "#")
end
fire("PARTY_MEMBERS_CHANGED"); fire("QUEST_LOG_UPDATE"); friend(); WOW.tick(2)
check("Gruppe: nichts gesendet", sent == 0, sent)
local own = hint()
check("Gruppe: nur eigene Quests im Tooltip", not strfind(own, "Freund") and strfind(own, "Riverpaw"), own)
pfQuest_config.showPartyProgress = "1"; pfMap:ApplyPartySettings({ showPartyProgress = true }); WOW.tick(1); friend(); WOW.tick(1)
check("Teilen an: gesendet", sent > 0)
local both = hint()
check("Teilen an: eigene Quest bleibt", string.sub(both, 1, string.len(own)) == own, both)
check("Teilen an: Freund darunter", strfind(both, "Freund") and strfind(both, "5/8"), both)
pfQuest_config.showPartyProgress = "0"; pfMap:ApplyPartySettings({ showPartyProgress = true }); sent = 0
fire("QUEST_LOG_UPDATE"); friend(); WOW.tick(2)
check("Teilen wieder aus", sent == 0 and hint() == own)
SendAddonMessage, GetNumPartyMembers, UnitName = oldsend, oldgroup, oldunit
errors("Gruppe")

-- [[ Verschieben ]]
local moved = 0
local function drag()
  moved = 0; WOW.shift = 1
  for _, f in ipairs({ tracker, arrow, pfQuestIcon }) do
    f.StartMoving = function() moved = moved + 1 end
    WOW.run(f, "OnMouseDown", "LeftButton"); WOW.run(f, "OnDragStart"); WOW.run(f, "OnDragStop"); WOW.run(f, "OnMouseUp", "LeftButton")
  end
  WOW.shift = nil
  return moved
end
pfQuest_config.trackerlock = "1"; pfQuest_config.trackerpos = nil
check("gesperrt bewegt sich nichts", drag() == 0 and not pfQuest_config.trackerpos, moved)
SlashCmdList.PFDB("lock"); check("/ww lock loest", drag() == 3, moved)
SlashCmdList.PFDB("lock"); check("und sperrt wieder", drag() == 0, moved)
errors("Verschieben")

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
