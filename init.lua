-- Erste Datei der TOC. Laeuft das alte pfQuest noch, laedt Wegweiser nichts:
-- beide benutzen dieselben globalen Namen und Spielstaende und wuerden sich
-- gegenseitig ueberschreiben. Jede weitere Datei bricht dann in ihrer ersten
-- Zeile ab.
--
-- Die Uebernahme der Daten ergibt sich daraus von selbst: pfQuest hat seine
-- Tabellen (Questverlauf, Einstellungen, Farben) schon geladen, und Wegweiser
-- speichert beim Neuladen Tabellen mit denselben Namen in seine eigene Datei.

if IsAddOnLoaded("pfQuest") then
  WW_Blocked = true

  StaticPopupDialogs["WEGWEISER_SWITCH"] = {
    text = "Wegweiser replaces pfQuest.\n\nYour quest history and settings are taken over. pfQuest gets disabled for this character and the interface reloads.",
    button1 = "Switch now",
    button2 = "Later",
    OnAccept = function()
      DisableAddOn("pfQuest")
      DisableAddOn("pfQuest-turtle")
      DisableAddOn("pfExtend") -- haengt an pfQuest, Ersatz ist eingebaut
      ReloadUI()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
  }

  local frame = CreateFrame("Frame")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:SetScript("OnEvent", function()
    this:UnregisterAllEvents()
    StaticPopup_Show("WEGWEISER_SWITCH")
  end)
end
