-- Umstieg und Neustart: lua test/start.lua
dofile("test/wow.lua")
local bad = 0
local function check(name, ok, d) if not ok then bad = bad + 1; print("FEHLT  " .. name .. " " .. tostring(d or "")) end end
WOW.zones = { { "Durotar" }, { "Elwynn Forest", "Westfall" } }
WOW.home, WOW.continent, WOW.zone = { 2, 1 }, 2, 1

-- 1. altes pfQuest laeuft noch: nichts laden, Umstieg anbieten
WOW.addons.pfQuest = 1
pfQuest, pfQuest_history = "alt", { [7] = { 1, 1 } }
WOW.load("")
WOW.fire("PLAYER_ENTERING_WORLD")
check("nichts geladen", pfQuest == "alt" and not pfDB and getn(WOW.errors) == 0, WOW.errors[1])
check("Umstieg angeboten", WOW.popup == "WEGWEISER_SWITCH")
StaticPopupDialogs.WEGWEISER_SWITCH.OnAccept()
check("pfQuest aus, Oberflaeche neu", WOW.disabled.pfQuest and WOW.disabled["pfQuest-turtle"] and WOW.reloaded)
check("Verlauf unberuehrt", pfQuest_history[7])

-- 2. Neustart ohne pfQuest, mit gespeicherter Pfeil-Quest
WOW.addons.pfQuest, WW_Blocked, pfQuest, pfQuest_history = nil, nil, nil, nil
WOW.quests = { { title = "Elwynn Forest", header = true }, { title = "Gold Dust Exchange", level = 7, objectives = { { "Gold Dust: 3/10", "item" } } }, { title = "Riverpaw Gnoll Bounty", level = 10, objectives = { { "Painted Gnoll Armband: 0/8", "item" } } } }
local undefined = {}
setmetatable(_G, { __index = function(_, k)
  local i = debug.getinfo(2, "Sl")
  local src = i and i.source or ""
  for _, f in ipairs({ "targets", "arrow", "contextmenu", "tracker", "config.lua", "route", "init" }) do
    if string.find(src, f, 1, true) then undefined[k .. " (" .. src .. ":" .. i.currentline .. ")"] = true end
  end
end })
WOW.load("")
-- der Client laedt den Spielstand NACH den Dateien und ersetzt die Tabellen
pfQuest_config = { welcome = "1", arrowquest = { id = 11, title = "Riverpaw Gnoll Bounty" }, arrowpos = { "CENTER", 10, 20 }, exploredareas = { [12] = { { 1, 2 } } }, arrowscale = "1.3" }
pfQuest_history, pfQuest_colors = { [33] = { 1, 1 } }, {}
WOW.login(); WOW.tick(45)
check("keine Fehler", getn(WOW.errors) == 0, WOW.errors[1])
check("Pfeil-Quest ueberlebt Neustart", pfQuest.route.target and pfQuest.route.target.title == "Riverpaw Gnoll Bounty")
check("Pfeil zeigt sie", string.find(pfQuest.route.arrow.title:GetText() or "", "Riverpaw", 1, true))
check("Pfeilgroesse uebernommen", pfQuest.route.arrow:GetScale() == 1.3)
check("erkundete Gebiete neu gebunden", pfMap.exploredAreas == pfQuest_config.exploredareas and pfMap.exploredAreas[12])
-- pfUI nicht vorhanden, frischer Charakter
for k in pairs(undefined) do print("global nil: " .. k) end
print(bad == 0 and "Start: alles bestanden" or bad .. " fehlgeschlagen")
os.exit(bad == 0 and 0 or 1)
